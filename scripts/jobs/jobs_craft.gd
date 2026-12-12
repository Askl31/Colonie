class_name JobsCraft
extends RefCounted
## Postes de travail : recherche, fabrication (bills) et cuisine.
## Module de JobBoard : le code est déplacé tel quel depuis job_board.gd (état propre au
## module conservé ici ; JobBoard garde des méthodes de délégation pour l'API publique).
## Les modules ne référencent jamais JobBoard (pas de cycle RefCounted) : ils reçoivent
## le noyau (JobsCore) et, au besoin, des modules de niveau inférieur.

var world: GWorld
var core: JobsCore
var queries: JobsQueries
var _bench_cache: Array = []   # postes de travail (bills/recettes), rafraîchi
var _bench_cache_tick := -1
# caches de scans O(items)/O(buildings) partagés entre pions (fenêtre 30 ticks,
# même compromis que _equip_scan_cd) : cuisine
var _meals_cache := -1
var _meals_cache_tick := -1
var _cook_fires: Array[Vector2i] = []
var _cook_fires_tick := -1

func _init(c: JobsCore, queries_m: JobsQueries) -> void:
	core = c
	world = c.world
	queries = queries_m

func _bench_list() -> Array:
	## Bâtiments pouvant servir de poste de travail (bills ou recettes),
	## cachés 60 ticks (le scan brut coûte O(bâtiments) ~2000 roches).
	if Game.tick - _bench_cache_tick > 60 or _bench_cache_tick < 0:
		_bench_cache_tick = Game.tick
		_bench_cache.clear()
		for idx in world.bcat("bench"):
			var b: Building = world.buildings.get(idx)
			if b == null or b.blueprint or b.natural:
				continue
			if not b.bills.is_empty() or b.def().get("research", false) \
					or b.def().get("cook", false) or b.def().get("joy", false) \
					or _has_recipes(b):
				_bench_cache.append({"idx": idx, "b": b})
	return _bench_cache

func _has_recipes(b: Building) -> bool:
	for rid in Defs.RECIPES:
		if Defs.RECIPES[rid].bench == b.def_id:
			return true
	return false

## ---------------------------------------------------------------- recherche

func _research(pawn: Pawn) -> Dictionary:
	## Travailler au banc de recherche sur le projet sélectionné (Intellect).
	if Game.research == null or Game.research.current.is_empty():
		return {}
	for e in _bench_list():
		var b: Building = e.b
		if not b.def().get("research", false):
			continue
		var t: Vector2i = world.xy(e.idx)
		if world.reserved(core._rkey(t)) or not core._zone_ok(pawn, t):
			continue
		var stand := core._stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			continue
		if not world.reserve(core._rkey(t), pawn.id):
			continue
		return {"kind": "research", "stand": stand, "target": t, "work_left": 1.0}
	return {}

## ---------------------------------------------------------------- fabrication (bills)

func _craft_missing_at(bench_t: Vector2i, rid: String) -> Dictionary:
	## Ingrédients encore manquants sur la tuile du poste pour cette recette.
	var have := {}
	for s: ItemStack in world.items_at(bench_t):
		have[s.id] = have.get(s.id, 0) + s.n
	var out := {}
	for item_id in Defs.RECIPES[rid].in:
		var need: int = Defs.RECIPES[rid].in[item_id]
		var miss: int = need - int(have.get(item_id, 0))
		if miss > 0:
			out[item_id] = miss
	return out

func _craft(pawn: Pawn, only_cook := false) -> Dictionary:
	## Bills actifs : fabriquer quand tout est sur le poste, sinon apporter
	## l'ingrédient manquant (dépôt sur la tuile du poste, réservée pendant
	## le job — les manœuvres n'y touchent pas). Les bills culinaires (SK_COOK)
	## relèvent du métier Cuisine (only_cook = true), les autres de Fabrication.
	var cands: Array = []
	for e in _bench_list():
		var b: Building = e.b
		var rid := b.active_bill()
		if rid.is_empty():
			continue
		var is_cook_recipe: bool = Defs.RECIPES.get(rid, {}).get("skill", "") == Defs.SK_COOK
		if is_cook_recipe != only_cook:
			continue
		var bench_t := world.xy(e.idx)
		if world.reserved(core._rkey(bench_t)) or not core._zone_ok(pawn, bench_t):
			continue
		var stand := core._stand_near(pawn, bench_t)
		if stand == Vector2i(-1, -1):
			continue
		cands.append({"bench": bench_t, "recipe": rid, "stand": stand})
	if cands.is_empty():
		return {}
	for c in _sorted_by_dict(cands, pawn):
		var bench_t: Vector2i = c.bench
		var rid: String = c.recipe
		var missing := _craft_missing_at(bench_t, rid)
		if missing.is_empty():
			# tout est prêt : phase travail (réserve le poste)
			if not world.reserve(core._rkey(bench_t), pawn.id):
				continue
			return {"kind": "craft", "mode": "work", "recipe": rid,
				"stand": c.stand, "target": bench_t,
				"work_left": float(Defs.RECIPES[rid].work)}
		# apporter le premier ingrédient manquant disponible
		for item_id in missing:
			var src: Dictionary = queries.nearest_stack(pawn, item_id, 1)
			if src.is_empty():
				continue
			if not world.reserve(core._rkey(bench_t), pawn.id):
				return {}
			if not world.reserve(core._rkey(src.target), pawn.id):
				world.unreserve(core._rkey(bench_t))
				return {}
			return {"kind": "craft", "mode": "fetch", "recipe": rid,
				"bench": bench_t, "stand": src.stand, "target": src.target,
				"item_id": item_id, "take": int(missing[item_id]), "work_left": 1.0}
	return {}

func _sorted_by_dict(arr: Array, pawn: Pawn) -> Array:
	## Candidats {bench, ...} triés par distance du poste au pion.
	var with_d := []
	for e in arr:
		with_d.append({"e": e, "d": e.bench.distance_squared_to(pawn.tile())})
	with_d.sort_custom(func(a, b): return a.d < b.d)
	var out := []
	for x in with_d:
		out.append(x.e)
	return out

## ---------------------------------------------------------------- cuisine

func _cooked_meal_count() -> int:
	## Repas simples + repas de survie prêts (cache 30 ticks : deux scans
	## complets des piles d'items sinon, à chaque pensée de cuisinier).
	if Game.tick - _meals_cache_tick > 30 or _meals_cache_tick < 0:
		_meals_cache_tick = Game.tick
		_meals_cache = world.total_item(Defs.MEAL) + world.total_item(Defs.SURVIVAL)
	return _meals_cache

func _cook_fire_tiles() -> Array[Vector2i]:
	## Feux de camp construits (cache 30 ticks : le scan brut coûte
	## O(bâtiments), ~2000 roches comprises).
	if Game.tick - _cook_fires_tick > 30 or _cook_fires_tick < 0:
		_cook_fires_tick = Game.tick
		_cook_fires.clear()
		for idx in world.bcat("cook"):
			var b: Building = world.buildings.get(idx)
			if b != null and not b.blueprint and b.def().get("cook", false):
				_cook_fires.append(world.xy(idx))
	return _cook_fires

func _cook(pawn: Pawn) -> Dictionary:
	# 1. Commandes explicites (bills) de recettes culinaires (skill = SK_COOK)
	var bill_job := _craft(pawn, true)
	if not bill_job.is_empty():
		return bill_job
	# 2. Cuisine automatique de secours (repas simples jusqu'à 12) sur un feu sans commandes
	if _cooked_meal_count() >= 12:
		return {}
	# un feu de camp libre (sans bills configurés), le plus proche
	var fires: Array = []
	for ft: Vector2i in _cook_fire_tiles():
		var fb: Building = world.building_at(ft)
		if fb != null and fb.bills.is_empty() and core._zone_ok(pawn, ft):
			fires.append(ft)
	fires = core._sorted_candidates(pawn, fires)
	var fire := Vector2i(-1, -1)
	for t: Vector2i in fires:
		if not world.reserved(core._rkey(t)):
			fire = t
			break
	if fire == Vector2i(-1, -1):
		return {}
	# matière première : pile d'au moins 3, la plus proche du pion
	for raw_id in [Defs.RICE, Defs.MEAT]:
		var cands: Array = []
		for idx in world.items:
			var it := world.xy(idx)
			if not core._zone_ok(pawn, it):
				continue
			for s: ItemStack in world.items[idx]:
				if s.id == raw_id and s.n >= 3 and not s.forbidden:
					cands.append(it)
					break
		for t: Vector2i in core._sorted_candidates(pawn, cands):
			if world.reserved(core._rkey(t)):
				continue
			if not world.reserve(core._rkey(t), pawn.id):
				continue
			if not world.reserve(core._rkey(fire), pawn.id):
				world.unreserve(core._rkey(t))
				return {}
			return {"kind": "cook", "mode": "fetch", "stand": t,
					"src": t, "item_id": raw_id, "take": 3,
					"fire": fire, "work_left": 650.0}
	return {}
