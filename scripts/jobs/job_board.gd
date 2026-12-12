class_name JobBoard
extends RefCounted
## Recherche de tâches par type de métier, pour un pion donné.
## Stratégie : candidats directs (désignations, piles, zones) triés par distance,
## puis vérification de réservation. L'accessibilité est tranchée par le pion
## (échec de chemin → mark_unreachable → candidat suivant au scan suivant).

var world: GWorld
var _equip_scan_cd := -1   # throttle du scan armes/munitions (coût O(items))
var _fire_scan_cd := -1    # throttle du scan incendies (vague 4)
var _bench_cache: Array = []   # postes de travail (bills/recettes), rafraîchi
var _bench_cache_tick := -1
var _clean_scan_cd := -1       # throttle du scan saletés (vague 11)
# caches de scans O(items)/O(buildings) partagés entre pions (fenêtre 30 ticks,
# même compromis que _equip_scan_cd) : manutention et cuisine
var _haul_cands: Array[Vector2i] = []
var _haul_cands_tick := -1
var _meals_cache := -1
var _meals_cache_tick := -1
var _cook_fires: Array[Vector2i] = []
var _cook_fires_tick := -1

func _init(w: GWorld) -> void:
	world = w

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

func find_job_for(pawn: Pawn, work: String) -> Dictionary:
	if not pawn.outfit_allows(work):
		return {}
	match work:
		Defs.WORK_DEFENSE:
			return _defense(pawn)
		Defs.WORK_DOCTOR:
			return _doctor(pawn)
		Defs.WORK_FIREFIGHT:
			return _firefight(pawn)
		Defs.WORK_HAUL:
			return _haul(pawn)
		Defs.WORK_CLEAN:
			return _clean(pawn)
		Defs.WORK_BUILD:
			return _build_or_deconstruct(pawn)
		Defs.WORK_GROW:
			return _grow(pawn)
		Defs.WORK_CUT:
			return _cut(pawn)
		Defs.WORK_MINE:
			return _mine(pawn)
		Defs.WORK_DRILL:
			return _deep_drill(pawn)
		Defs.WORK_COOK:
			return _cook(pawn)
		Defs.WORK_HUNT:
			return _hunt(pawn)
		Defs.WORK_RESEARCH:
			return _research(pawn)
		Defs.WORK_CRAFT:
			return _craft(pawn, false)
		Defs.WORK_ANIMALS:
			return _animal_work(pawn)
	return {}

func _rkey(t: Vector2i) -> String:
	return "t%d" % world.idx_of(t)

## Restrictions (vague 6) : un colon à zones autorisées ne travaille que
## dedans. Renvoie false si la tuile lui est interdite.
func _zone_ok(pawn: Pawn, t: Vector2i) -> bool:
	return pawn.zone_allows(t)

func _stand_near(pawn: Pawn, t: Vector2i, allow_self := true) -> Vector2i:
	## Tuile où se poster pour travailler sur t : t si franchissable, sinon le
	## voisin franchissable le plus proche du pion. Vector2i(-1,-1) si aucun.
	## Pour un plan de construction, allow_self = false : le bâtiment terminé
	## rendrait la tuile infranchissable (bâtisseur emmuré).
	if allow_self and world.walkable(t):
		return t
	var best := Vector2i(-1, -1)
	var best_d := -1.0
	for d: Vector2i in GWorld.DIRS8:
		var n: Vector2i = t + d
		if world.walkable(n):
			var dd: float = n.distance_squared_to(pawn.tile())
			if best_d < 0.0 or dd < best_d:
				best_d = dd
				best = n
	return best

func _block_candidate(t: Vector2i) -> void:
	## Cible momentanément sans poste de travail accessible : bloquée pour tous.
	var key := _rkey(t)
	if not (world.reservations.get(key) is int and world.reservations.get(key) > 0):
		world.reservations[key] = -(Game.tick + 1800)

func mark_unreachable(_pawn: Pawn, j: Dictionary) -> void:
	## Une cible dont le chemin a échoué : bloquée 30 s in-game pour tous.
	var kind: String = j.get("kind", "")
	var key := ""
	if kind == "fight":
		var foe = j.get("foe", null)
		if foe != null:
			key = foe.res_key()
	else:
		var t: Vector2i = j.get("target", j.get("source", j.get("stand", Vector2i(-1, -1))))
		if t.x >= 0:
			key = _rkey(t)
			if kind == "clean":
				key = "clean_%d" % world.idx_of(t)  # clé de réservation du nettoyage
	if key.is_empty():
		return
	var cur = world.reservations.get(key)
	if cur != null and cur is int and cur > 0:
		return  # réservé par un pion actif
	world.reservations[key] = -(Game.tick + 1800)

## Candidats triés par distance : [Vector2i, ...]

func _sorted_candidates(pawn: Pawn, tiles: Array) -> Array:
	var with_d := []
	for t: Vector2i in tiles:
		with_d.append({"t": t, "d": t.distance_squared_to(pawn.tile())})
	with_d.sort_custom(func(a, b): return a.d < b.d)
	var out := []
	for e in with_d:
		out.append(e.t)
	return out

func _desig_tiles(type: String) -> Array:
	var out := []
	for idx in world.designations.get(type, {}):
		out.append(world.xy(idx))
	return out

## ---------------------------------------------------------------- lutte anti-incendie

func _firefight(pawn: Pawn) -> Dictionary:
	## Éteindre l'incendie le plus proche (désignation implicite : tout feu
	## non réservé est un chantier). Seuls les feux proches de la colonie
	## sont pris en charge — au-delà, ils s'éteignent d'eux-mêmes. Scan
	## throttlé.
	if Game.tick < _fire_scan_cd:
		return {}
	_fire_scan_cd = Game.tick + 30
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for idx in world.fires:
		var v := world.xy(idx)
		# rayon d'action : la lutte ne dessert pas la colonie au fin fond de la carte
		if v.distance_to(world.cam_start) > 45.0:
			continue
		if world.reserved(_rkey(v)):
			continue
		var d: float = v.distance_squared_to(pawn.tile())
		if d < best_d:
			best_d = d
			best = v
	if best == Vector2i(-1, -1):
		return {}
	var stand := _stand_near(pawn, best)
	if stand == Vector2i(-1, -1):
		return {}
	if not world.reserve(_rkey(best), pawn.id):
		return {}
	return {"kind": "firefight", "stand": stand, "target": best, "work_left": 1.0}

## ---------------------------------------------------------------- fouille (ruines)

func _loot(pawn: Pawn) -> Dictionary:
	## Fouiller un sarcophage désigné : trésor garanti… piège possible.
	var tiles: Array = _desig_tiles("loot")
	for t: Vector2i in _sorted_candidates(pawn, tiles):
		if not _zone_ok(pawn, t):
			continue
		var b: Building = world.building_at(t)
		if b == null or not b.def().get("loot", false):
			continue
		var stand := _stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			_block_candidate(t)
			continue
		if not world.reserve(_rkey(t), pawn.id):
			continue
		return {"kind": "loot", "stand": stand, "target": t,
			"work_left": float(Defs.BUILDINGS[Defs.B_SARCOPHAGUS].work)}
	return {}

## ---------------------------------------------------------------- manutention

func _haul_candidate_tiles() -> Array[Vector2i]:
	## Tuiles d'items hors stockage (cache 30 ticks : le scan coûte O(items)
	## et _haul est consulté à chaque pensée de chaque colon).
	if Game.tick - _haul_cands_tick > 30 or _haul_cands_tick < 0:
		_haul_cands_tick = Game.tick
		_haul_cands.clear()
		for idx in world.items:
			var v := world.xy(idx)
			if not world.in_stock(v) and not world.tile_forbidden(v):
				_haul_cands.append(v)
	return _haul_cands

func _haul(pawn: Pawn) -> Dictionary:
	## Priorités : capturer un prisonnier > nourrir les prisonniers >
	## nourrir les visiteurs > fouiller les ruines désignées > s'équiper
	## d'une meilleure arme > recharger > ranger les objets.
	var j := _capture(pawn)
	if not j.is_empty():
		return j
	j = _feed_prisoner(pawn)
	if not j.is_empty():
		return j
	j = _feed_visitor(pawn)
	if not j.is_empty():
		return j
	j = _loot(pawn)
	if not j.is_empty():
		return j
	j = _refuel(pawn)
	if not j.is_empty():
		return j
	j = _equip_or_ammo(pawn)
	if not j.is_empty():
		return j
	var cands: Array = []
	for t: Vector2i in _haul_candidate_tiles():
		if not _zone_ok(pawn, t):
			continue
		cands.append(t)
	for t: Vector2i in _sorted_candidates(pawn, cands):
		if world.reserved(_rkey(t)):
			continue
		var best_id := ""
		var best_n := 0
		for s: ItemStack in world.items_at(t):
			if s.n > best_n:
				best_n = s.n
				best_id = s.id
		if best_id.is_empty():
			continue
		var dest := _stock_dest_for(t, best_id, pawn)
		if dest == Vector2i(-1, -1):
			continue
		if world.reserved(_rkey(t)) or world.reserved(_rkey(dest)):
			continue
		if not world.reserve(_rkey(t), pawn.id):
			continue
		if not world.reserve(_rkey(dest), pawn.id):
			world.unreserve(_rkey(t))
			continue
		return {"kind": "haul", "stand": t, "source": t,
				"item_id": best_id, "take": best_n, "dest": dest, "work_left": 1.0}
	return {}

## ---------------------------------------------------------------- prisonniers

func _free_prison_bed() -> Vector2i:
	## Un lit de prison libre (pas un plan, pas déjà occupé, pas réservé).
	var occupied := {}
	for r in Game.raiders:
		if r.prisoner and r.bed_tile != Vector2i(-1, -1):
			occupied[r.bed_tile] = true
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for idx in world.bcat("prison"):
		var b: Building = world.buildings.get(idx)
		if b == null or b.blueprint or not b.def().get("prison", false):
			continue
		var v := world.xy(idx)
		if occupied.has(v) or world.reserved(_rkey(v)):
			continue
		# distance depuis la colonie (point de départ) pour un lit stable
		var d: float = v.distance_squared_to(world.cam_start)
		if d < best_d:
			best_d = d
			best = v
	return best

func _capture(pawn: Pawn) -> Dictionary:
	## Capturer un pillard qui s'est rendu : le porter jusqu'à un lit de prison.
	## (Recherche du prisonnier d'abord — le scan de lit coûte O(bâtiments).)
	var best: Raider = null
	var best_d := 1e9
	for r in Game.raiders:
		if r.dead or not r.surrendered or r.prisoner or r.carried_by != null:
			continue
		if world.reserved(r.res_key()):
			continue
		var d: float = r.tile().distance_squared_to(pawn.tile())
		if d < best_d:
			best_d = d
			best = r
	if best == null:
		return {}
	var bed := _free_prison_bed()
	if bed == Vector2i(-1, -1):
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	if not world.reserve(_rkey(bed), pawn.id):
		world.unreserve(best.res_key())
		return {}
	return {"kind": "capture", "stand": best.tile(), "target": best.tile(),
		"foe": best, "bed": bed, "work_left": 1.0}

func _feed_prisoner(pawn: Pawn) -> Dictionary:
	## Nourrir un prisonnier affamé avec la meilleure nourriture à portée.
	var best: Raider = null
	for r in Game.raiders:
		if r.dead or not r.prisoner or r.food > 35.0:
			continue
		if world.reserved(r.res_key()):
			continue
		best = r
		break
	if best == null:
		return {}
	# pile de nourriture saine la plus proche (les repas avant le cru)
	var cands: Array = []
	for idx in world.items:
		var item_id := ""
		for s: ItemStack in world.items[idx]:
			if s.n > 0 and not s.forbidden and Defs.is_food(s.id) and s.id != Defs.ROTTEN:
				item_id = s.id
				break
		if not item_id.is_empty():
			cands.append({"t": world.xy(idx), "id": item_id})
	var food: Dictionary = {}
	var best_q := -1
	for c in cands:
		if world.reserved(_rkey(c.t)):
			continue
		var q := Defs.food_quality(c.id)
		if q > best_q:
			best_q = q
			food = c
	if food.is_empty():
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	if not world.reserve(_rkey(food.t), pawn.id):
		world.unreserve(best.res_key())
		return {}
	return {"kind": "feed", "stand": food.t, "src": food.t, "target": food.t,
		"item_id": food.id, "prisoner": best, "work_left": 1.0}

## ---------------------------------------------------------------- armes & munitions

func _feed_visitor(pawn: Pawn) -> Dictionary:
	## Nourrir un visiteur affamé (quête d'hospitalité) — même mécanique
	## d'apport que pour les prisonniers.
	var best: Visitor = null
	for v in Game.visitors:
		if v.dead or v.state == "leave" or v.food > 35.0:
			continue
		if world.reserved(v.res_key()):
			continue
		best = v
		break
	if best == null:
		return {}
	var cands: Array = []
	for idx in world.items:
		var item_id := ""
		for s: ItemStack in world.items[idx]:
			if s.n > 0 and not s.forbidden and Defs.is_food(s.id) and s.id != Defs.ROTTEN:
				item_id = s.id
				break
		if not item_id.is_empty():
			cands.append({"t": world.xy(idx), "id": item_id})
	var food: Dictionary = {}
	var best_q := -1
	for c in cands:
		if world.reserved(_rkey(c.t)):
			continue
		var q := Defs.food_quality(c.id)
		if q > best_q:
			best_q = q
			food = c
	if food.is_empty():
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	if not world.reserve(_rkey(food.t), pawn.id):
		world.unreserve(best.res_key())
		return {}
	return {"kind": "feed", "stand": food.t, "src": food.t, "target": food.t,
		"item_id": food.id, "visitor": best, "work_left": 1.0}

## Ravitaillement des bâtiments (vague 5, étendu vague 13) : bois aux
## générateurs, munitions aux tourelles, charges aux éteigneurs, obusiers aux
## mortiers. Le dépôt se fait via le champ fuel_to du job.
func _refuel(pawn: Pawn) -> Dictionary:
	var needs: Array = []
	if Game.power != null:
		needs.append_array(Game.power.resupply_needs())
	needs.append_array(DefenseSystem.mortar_supply_needs())
	for need in needs:
		var found := nearest_stack(pawn, need.item_id, 1)
		if found.is_empty():
			continue
		var src: Vector2i = found.target
		var avail := 0
		for s: ItemStack in world.items_at(src):
			if s.id == need.item_id:
				avail = s.n
				break
		var take: int = int(minf(avail, need.want))
		if take <= 0:
			continue
		var dest := _stand_near(pawn, world.xy(need.idx), false)
		if dest == Vector2i(-1, -1):
			continue
		if world.reserved(_rkey(src)) or world.reserved(_rkey(dest)):
			continue
		if not world.reserve(_rkey(src), pawn.id):
			continue
		if not world.reserve(_rkey(dest), pawn.id):
			world.unreserve(_rkey(src))
			continue
		return {"kind": "haul", "stand": src, "source": src,
			"item_id": need.item_id, "take": take, "dest": dest,
			"fuel_to": need.idx, "work_left": 1.0}
	return {}

func _equip_or_ammo(pawn: Pawn) -> Dictionary:
	## S'équiper d'une meilleure arme, ou recharger la poche de munitions.
	## Scan throttlé : cette passe coûteuse ne tourne qu'une fois par 30 ticks.
	if Game.tick < _equip_scan_cd:
		return {}
	_equip_scan_cd = Game.tick + 30
	var weapon_cands: Array = []
	var ammo_cands: Array = []
	for idx in world.items:
		for s: ItemStack in world.items[idx]:
			if s.n <= 0 or s.forbidden:
				continue
			var w_id: String = Defs.ITEMS[s.id].get("weapon", "")
			if not w_id.is_empty() and pawn.weapon_is_better(w_id, s.quality):
				weapon_cands.append(world.xy(idx))
			elif s.id == Defs.AMMO:
				ammo_cands.append(world.xy(idx))
	# meilleure arme d'abord
	for t: Vector2i in _sorted_candidates(pawn, weapon_cands):
		if world.reserved(_rkey(t)):
			continue
		var item_id := ""
		var quality := -1
		for s: ItemStack in world.items_at(t):
			var w_id: String = Defs.ITEMS[s.id].get("weapon", "")
			if s.n > 0 and not s.forbidden and not w_id.is_empty() and pawn.weapon_is_better(w_id, s.quality):
				item_id = s.id
				quality = s.quality
				break
		if item_id.is_empty():
			continue
		if not world.reserve(_rkey(t), pawn.id):
			continue
		return {"kind": "equip", "stand": t, "target": t,
			"item_id": item_id, "quality": quality, "work_left": 1.0}
	# munitions : arme à feu équipée et poche clairsemée
	var ammo_id: String = pawn.weapon_def().get("ammo", "")
	if ammo_id.is_empty() or pawn.ammo_pouch >= 10:
		return {}
	for t: Vector2i in _sorted_candidates(pawn, ammo_cands):
		if world.reserved(_rkey(t)):
			continue
		if not world.reserve(_rkey(t), pawn.id):
			continue
		return {"kind": "fetch_ammo", "stand": t, "target": t,
			"take": 20, "work_left": 1.0}
	return {}

func _stock_dest_for(from: Vector2i, item_id: String, pawn: Pawn = null) -> Vector2i:
	## Case de stock acceptant l'objet (vide, ou pile du même objet non pleine).
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for zone in world.stock_zones:
		for y in range(zone.position.y, zone.position.y + zone.size.y):
			for x in range(zone.position.x, zone.position.x + zone.size.x):
				var v := Vector2i(x, y)
				if not world.walkable(v) or world.reserved(_rkey(v)):
					continue
				if pawn != null and not _zone_ok(pawn, v):
					continue
				var stacks: Array = world.items_at(v)
				var ok := stacks.is_empty()
				if not ok and _shelf_at(v) and stacks.size() < 3:
					ok = true   # vague 15 : étagère avec place pour une pile
				if not ok:
					for s: ItemStack in stacks:
						if s.id == item_id and s.n < Defs.ITEMS[item_id].stack:
							ok = true
				if ok:
					var d: float = v.distance_squared_to(from)
					if d < best_d:
						best_d = d
						best = v
	return best

func _shelf_at(v: Vector2i) -> bool:
	## Vague 15 : étagère posée sur la tuile (3 piles distinctes acceptées).
	var b: Building = world.building_at(v)
	return b != null and not b.blueprint and b.def().get("shelf", false)

## ---------------------------------------------------------------- construction / démolition

## Plans triés par distance au pion. Le tri (instable) ne dépend que de la liste
## des plans et de la tuile du pion : mis en cache par pion tant que ni l un ni
## l autre ne changent (les pions à zones restreintes ne sont pas cachés).
var _bp_sorted: Dictionary = {}   # pawn.id -> {ver, tile, world, list}

func _sorted_blueprints(pawn: Pawn) -> Array:
	var pt := pawn.tile()
	var cacheable: bool = pawn.allowed_zones.is_empty()
	if cacheable:
		var c: Dictionary = _bp_sorted.get(pawn.id, {})
		if not c.is_empty() and c.ver == world.bp_ver and c.tile == pt and c.world == world:
			return c.list
	var bps: Array = []
	for idx in world.blueprint_tiles():
		var bt := world.xy(idx)
		if _zone_ok(pawn, bt):
			bps.append(bt)
	var sorted := _sorted_candidates(pawn, bps)
	if cacheable:
		_bp_sorted[pawn.id] = {"ver": world.bp_ver, "tile": pt, "world": world, "list": sorted}
	return sorted

func _build_or_deconstruct(pawn: Pawn) -> Dictionary:
	# démolitions désignées en priorité (bâtiments, puis sols — vague 11)
	var tiles: Array = _desig_tiles("deconstruct")
	for t: Vector2i in _sorted_candidates(pawn, tiles):
		if not _zone_ok(pawn, t):
			continue
		var b: Building = world.building_at(t)
		if b == null:
			if world.floor_at(t) >= 0:
				var fstand := _stand_near(pawn, t)
				if fstand == Vector2i(-1, -1):
					_block_candidate(t)
					continue
				if not world.reserve(_rkey(t), pawn.id):
					continue
				return {"kind": "deconstruct_floor", "stand": fstand, "target": t,
						"work_left": 220.0}
			continue
		if b.natural or b.blueprint:
			continue
		var stand := _stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			_block_candidate(t)
			continue
		if not world.reserve(_rkey(t), pawn.id):
			continue
		return {"kind": "deconstruct", "stand": stand, "target": t, "work_left": 300.0}
	# plans de construction
	for t: Vector2i in _sorted_blueprints(pawn):
		# déjà réservé par un colon actif : ni poste ni blocage à calculer
		# (ni _block_candidate ni reserve n auraient d effet)
		var held = world.reservations.get(_rkey(t))
		if held is int and held > 0:
			continue
		var stand := _stand_near(pawn, t, false)
		if stand == Vector2i(-1, -1):
			_block_candidate(t)
			continue
		if not world.reserve(_rkey(t), pawn.id):
			continue
		return {"kind": "build", "stand": stand, "target": t, "work_left": 1.0}
	# chantiers de sol (vague 11)
	if not world.floor_plans.is_empty():
		var fps: Array = []
		for idx in world.floor_plans:
			var ft := world.xy(idx)
			if _zone_ok(pawn, ft):
				fps.append(ft)
		for t: Vector2i in _sorted_candidates(pawn, fps):
			var stand := _stand_near(pawn, t)
			if stand == Vector2i(-1, -1):
				_block_candidate(t)
				continue
			if not world.reserve(_rkey(t), pawn.id):
				continue
			return {"kind": "build_floor", "stand": stand, "target": t, "work_left": 1.0}
	return {}

## ---------------------------------------------------------------- nettoyage (vague 11)

func _clean(pawn: Pawn) -> Dictionary:
	## Saleté la plus proche de la colonie (scan throttlé 120 ticks, rayon 70).
	if Game.tick - _clean_scan_cd < 120:
		return {}
	_clean_scan_cd = Game.tick
	var pt := pawn.tile()
	var cands: Array = []
	for idx in world.filth:
		var v := world.xy(idx)
		if not _zone_ok(pawn, v):
			continue
		if float(v.distance_squared_to(pt)) < 70.0 * 70.0:
			cands.append(v)
	# on essaie les 8 plus proches : réservées/bloquées ignorées, sans stand → bloquées
	var tried := 0
	for best: Vector2i in _sorted_candidates(pawn, cands):
		if tried >= 8:
			break
		var key := "clean_%d" % world.idx_of(best)
		if world.reserved(key):
			continue
		tried += 1
		var stand := _stand_near(pawn, best)
		if stand == Vector2i(-1, -1):
			world.reservations[key] = -(Game.tick + 1800)
			continue
		if not world.reserve(key, pawn.id):
			continue
		return {"kind": "clean", "stand": stand, "target": best,
				"work_left": float(world.filth_at(best).get("amt", 15.0))}
	return {}

## ---------------------------------------------------------------- agriculture

func _grow(pawn: Pawn) -> Dictionary:
	var ripe: Array = []
	var empty: Array = []
	for z: Dictionary in world.grow_zones:
		var rect: Rect2i = z.rect
		for y in range(rect.position.y, rect.position.y + rect.size.y):
			for x in range(rect.position.x, rect.position.x + rect.size.x):
				var v := Vector2i(x, y)
				if not _zone_ok(pawn, v):
					continue
				var p: Plant = world.plant_at(v)
				if p != null and p.def_id != Defs.P_GRASS and p.is_mature():
					ripe.append(v)
				elif (p == null or p.def_id == Defs.P_GRASS) \
						and Defs.T[world.t_at(v)].fert >= 0.5 \
						and world.can_plant_at(v):   # un sol artificiel bloque les cultures
					empty.append(v)
	# récolter d'abord, semer ensuite
	for t: Vector2i in _sorted_candidates(pawn, ripe):
		# bassin hydroponique : la tuile porte un bâtiment, se poster à côté
		var stand := t if world.walkable(t) else _stand_near(pawn, t, false)
		if stand == Vector2i(-1, -1):
			continue
		if not world.reserve(_rkey(t), pawn.id):
			continue
		return {"kind": "harvest_crop", "stand": stand, "target": t, "work_left": 200.0}
	for t: Vector2i in _sorted_candidates(pawn, empty):
		var stand := t if world.walkable(t) else _stand_near(pawn, t, false)
		if stand == Vector2i(-1, -1):
			continue
		if not world.reserve(_rkey(t), pawn.id):
			continue
		var z: Dictionary = world.grow_zone_at(t)
		return {"kind": "sow", "stand": stand, "target": t,
				"plant_id": z.get("plant", Defs.P_RICE), "work_left": 160.0}
	return {}

## ---------------------------------------------------------------- coupe / récolte sauvage

func _cut(pawn: Pawn) -> Dictionary:
	var tiles: Array = _desig_tiles("chop") + _desig_tiles("harvest")
	for t: Vector2i in _sorted_candidates(pawn, tiles):
		if not _zone_ok(pawn, t):
			continue
		var p: Plant = world.plant_at(t)
		if p == null:
			continue
		var is_tree: bool = p.def().kind == "tree"
		if world.reserved(_rkey(t)):
			continue
		if is_tree and not world.is_designated("chop", t):
			continue
		if not is_tree and not world.is_designated("harvest", t):
			continue
		if is_tree and p.growth < 0.3:
			continue
		if not is_tree and p.growth < 0.8:
			continue
		var stand := _stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			_block_candidate(t)
			continue
		if not world.reserve(_rkey(t), pawn.id):
			continue
		var kind := "chop" if is_tree else "harvest"
		return {"kind": kind, "stand": stand, "target": t,
				"work_left": (420.0 if is_tree else 250.0)}
	return {}

## ---------------------------------------------------------------- minage

func _mine(pawn: Pawn) -> Dictionary:
	var tiles: Array = _desig_tiles("mine")
	for t: Vector2i in _sorted_candidates(pawn, tiles):
		if not _zone_ok(pawn, t):
			continue
		var b: Building = world.building_at(t)
		if b == null or not b.natural:
			continue
		var stand := _stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			_block_candidate(t)
			continue
		if not world.reserve(_rkey(t), pawn.id):
			continue
		return {"kind": "mine", "stand": stand, "target": t, "work_left": 400.0}
	return {}

## ---------------------------------------------------------------- forage profond (vague 12)

func _deep_drill(pawn: Pawn) -> Dictionary:
	## Foreuse profonde alimentée posée sur un filon révélé : le colon vient
	## l'actionner et extrait un minerai du filon. Réservation de la tuile.
	if Game.power == null:
		return {}
	for idx in world.bcat("drill"):
		var b: Building = world.buildings.get(idx)
		if b == null or b.blueprint or b.def_id != Defs.B_DEEP_DRILL:
			continue
		if not Game.power.is_on(idx):
			continue
		var d: Dictionary = world.deep.get(idx, {})
		if d.is_empty() or not d.get("revealed", false) or int(d.get("qty", 0)) <= 0:
			continue
		var v := world.xy(idx)
		if not _zone_ok(pawn, v) or world.reserved(_rkey(v)):
			continue
		var stand := _stand_near(pawn, v)
		if stand == Vector2i(-1, -1):
			_block_candidate(v)
			continue
		if not world.reserve(_rkey(v), pawn.id):
			continue
		return {"kind": "deep_drill", "stand": stand, "target": v, "work_left": 600.0}
	return {}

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
		if fb != null and fb.bills.is_empty() and _zone_ok(pawn, ft):
			fires.append(ft)
	fires = _sorted_candidates(pawn, fires)
	var fire := Vector2i(-1, -1)
	for t: Vector2i in fires:
		if not world.reserved(_rkey(t)):
			fire = t
			break
	if fire == Vector2i(-1, -1):
		return {}
	# matière première : pile d'au moins 3, la plus proche du pion
	for raw_id in [Defs.RICE, Defs.MEAT]:
		var cands: Array = []
		for idx in world.items:
			var it := world.xy(idx)
			if not _zone_ok(pawn, it):
				continue
			for s: ItemStack in world.items[idx]:
				if s.id == raw_id and s.n >= 3 and not s.forbidden:
					cands.append(it)
					break
		for t: Vector2i in _sorted_candidates(pawn, cands):
			if world.reserved(_rkey(t)):
				continue
			if not world.reserve(_rkey(t), pawn.id):
				continue
			if not world.reserve(_rkey(fire), pawn.id):
				world.unreserve(_rkey(t))
				return {}
			return {"kind": "cook", "mode": "fetch", "stand": t,
					"src": t, "item_id": raw_id, "take": 3,
					"fire": fire, "work_left": 650.0}
	return {}

## ---------------------------------------------------------------- défense

func _defense(pawn: Pawn) -> Dictionary:
	if pawn.hp < 30.0:
		return {}
	var best = null
	var best_d := 1e9
	for r in Game.raiders:
		if r.dead or r.fleeing or r.surrendered or r.prisoner:
			continue
		var d: float = pawn.tile().distance_squared_to(r.tile())
		if d < best_d:
			best_d = d
			best = r
	if best == null:
		for a: Animal in Game.animals:
			if a.dead or (not a.manhunter and not a.is_insect()):
				continue
			var d: float = pawn.tile().distance_squared_to(a.tile())
			if d < best_d:
				best_d = d
				best = a
	if best != null and sqrt(best_d) <= 60.0:
		# pas de réservation exclusive : plusieurs colons peuvent cibler le même ennemi
		return {"kind": "fight", "foe": best, "work_left": 1.0}
	# détruire les ruches d'insectes proches
	for idx in world.bcat("hive"):
		var b: Building = world.buildings.get(idx)
		if b != null and not b.blueprint and b.def().get("hive", false):
			var ht := world.xy(idx)
			if ht.distance_to(pawn.tile()) <= 60.0 and not world.reserved(_rkey(ht)):
				var stand := _stand_near(pawn, ht, false)
				if stand != Vector2i(-1, -1) and world.reserve(_rkey(ht), pawn.id):
					return {"kind": "destroy_hive", "stand": stand, "target": ht, "work_left": 180.0}
	return {}

## ---------------------------------------------------------------- médecine

func _doctor(pawn: Pawn) -> Dictionary:
	if pawn.hp < 35.0:
		return {}
	var best: Pawn = null
	var best_d := 1e9
	for p in Game.pawns:
		if p == pawn or p.dead or p.hp >= 70.0:
			continue
		if Game.tick < p.tended_until:
			continue
		var d: float = pawn.tile().distance_squared_to(p.tile())
		if d < best_d and d < 3600.0:  # dans un rayon de 60 tuiles
			best_d = d
			best = p
	if best == null:
		return {}
	if not world.reserve("p%d" % best.id, pawn.id):
		return {}
	# médicament à portée ? (le meilleur d'abord : propre, bandage, herbale)
	var med: Dictionary = {}
	var med_item := ""
	for med_id in [Defs.MED2, Defs.BANDAGE, Defs.MED]:
		med = nearest_stack(pawn, med_id, 1)
		if not med.is_empty() and pawn.tile().distance_to(med.target) <= 30.0:
			med_item = med_id
			break
		med = {}
	if not med.is_empty() and pawn.tile().distance_to(med.target) <= 30.0 \
			and world.reserve(_rkey(med.target), pawn.id):
		return {"kind": "tend", "mode": "fetch", "stand": med.stand, "src": med.target, "med": med_item,
				"patient": best, "work_left": 500.0}
	return {"kind": "tend", "mode": "direct", "stand": pawn.tile(),
			"patient": best, "work_left": 500.0}

## ---------------------------------------------------------------- chasse

func _hunt(pawn: Pawn) -> Dictionary:
	var best: Animal = null
	var best_d := 1e9
	for a in Game.animals:
		if a.dead or not a.hunt_flag or not _zone_ok(pawn, a.tile()):
			continue
		var d: float = pawn.tile().distance_to(a.tile())
		if d < best_d and d < 90.0:
			best_d = d
			best = a
	if best == null:
		return {}
	if not world.reserve("a%d" % best.id, pawn.id):
		return {}
	return {"kind": "fight", "foe": best, "work_left": 1.0}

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
		if world.reserved(_rkey(t)) or not _zone_ok(pawn, t):
			continue
		var stand := _stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			continue
		if not world.reserve(_rkey(t), pawn.id):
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
		if world.reserved(_rkey(bench_t)) or not _zone_ok(pawn, bench_t):
			continue
		var stand := _stand_near(pawn, bench_t)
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
			if not world.reserve(_rkey(bench_t), pawn.id):
				continue
			return {"kind": "craft", "mode": "work", "recipe": rid,
				"stand": c.stand, "target": bench_t,
				"work_left": float(Defs.RECIPES[rid].work)}
		# apporter le premier ingrédient manquant disponible
		for item_id in missing:
			var src: Dictionary = nearest_stack(pawn, item_id, 1)
			if src.is_empty():
				continue
			if not world.reserve(_rkey(bench_t), pawn.id):
				return {}
			if not world.reserve(_rkey(src.target), pawn.id):
				world.unreserve(_rkey(bench_t))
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

## ---------------------------------------------------------------- lits (pour le cerveau du pion)

func nearest_bed(pawn: Pawn) -> Dictionary:
	var cands: Array = []
	for idx in world.bcat("bed"):
		var b: Building = world.buildings.get(idx)
		if b != null and not b.blueprint and b.def().get("bed", false):
			cands.append(world.xy(idx))
	for t: Vector2i in _sorted_candidates(pawn, cands):
		if not world.reserved(_rkey(t)):
			return {"stand": t, "target": t}
	return {}

## ---------------------------------------------------------------- loisir (joie)

func find_joy(pawn: Pawn) -> Dictionary:
	## Le bâtiment de loisir libre le plus proche (billard, échiquier, TV…).
	var cands: Array = []
	for idx in world.bcat("joy"):
		var b: Building = world.buildings.get(idx)
		if b != null and not b.blueprint and b.def().get("joy", false):
			cands.append(world.xy(idx))
	for t: Vector2i in _sorted_candidates(pawn, cands):
		if world.reserved(_rkey(t)):
			continue
		var stand := _stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			continue
		if not world.reserve(_rkey(t), pawn.id):
			continue
		return {"kind": "joy", "stand": stand, "target": t, "work_left": 1600.0}
	return {}

## ---------------------------------------------------------------- pile d'objets la plus proche

func nearest_stack(pawn: Pawn, item_id: String, min_count := 1) -> Dictionary:
	var cands: Array = []
	for idx in world.items:
		for s: ItemStack in world.items[idx]:
			if s.id == item_id and s.n >= min_count and not s.forbidden:
				cands.append(world.xy(idx))
				break
	for t: Vector2i in _sorted_candidates(pawn, cands):
		if not world.reserved(_rkey(t)):
			return {"stand": t, "target": t}
	return {}

## ---------------------------------------------------------------- nourriture la plus proche

func nearest_food(pawn: Pawn) -> Dictionary:
	## Renvoie la meilleure nourriture accessible : {"stand", "target", "item_id"}.
	## La nourriture avariée n'est envisagée que si le colon a faim (sinon il
	## la laisse sur place).
	## Optim : un seul scan des tuiles d'items (au lieu d'un scan par type de
	## nourriture), puis la même sélection — qualité max d'abord, la plus
	## proche pile ensuite.
	var skip_rotten: bool = pawn.needs.food > 20.0
	var by_type := {}   # food_id -> Array[{t: Vector2i, d: float}]
	for idx in world.items:
		var v := world.xy(idx)
		var d := v.distance_squared_to(pawn.tile())
		for s: ItemStack in world.items[idx]:
			if s.forbidden:
				continue   # vague 15 : nourriture interdite au colon
			if not Defs.is_food(s.id):
				continue
			if s.id == Defs.ROTTEN and skip_rotten:
				continue
			if not by_type.has(s.id):
				by_type[s.id] = []
			(by_type[s.id] as Array).append({"t": v, "d": d})
	var best_q := -1
	var found: Dictionary = {}
	for food_id: String in Defs.ITEMS:
		var piles: Array = by_type.get(food_id, [])
		if piles.is_empty():
			continue
		piles.sort_custom(func(a, b): return a.d < b.d)
		for e in piles:
			if world.reserved(_rkey(e.t)):
				continue
			var q := Defs.food_quality(food_id)
			if q > best_q:
				best_q = q
				found = {"stand": e.t, "target": e.t, "item_id": food_id}
				break  # la plus proche pile de ce type suffit
	return found

## ---------------------------------------------------------------- animaux (vague 6)

func _animal_work(pawn: Pawn) -> Dictionary:
	## Priorités du métier Animaux : abattage > traite/tonte/œufs >
	## apprivoisement > dressage.
	var j := _slaughter_animal(pawn)
	if not j.is_empty():
		return j
	j = _collect_product(pawn)
	if not j.is_empty():
		return j
	j = _tame_animal(pawn)
	if not j.is_empty():
		return j
	return _train_animal(pawn)

func _slaughter_animal(pawn: Pawn) -> Dictionary:
	var best: Animal = null
	var best_d := 1e9
	for a in Game.animals:
		if a.dead or not a.slaughter_flag or not _zone_ok(pawn, a.tile()):
			continue
		if world.reserved(a.res_key()):
			continue
		var d: float = pawn.tile().distance_squared_to(a.tile())
		if d < best_d:
			best_d = d
			best = a
	if best == null:
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	return {"kind": "slaughter", "animal": best, "stand": best.tile(),
		"target": best.tile(), "work_left": 140.0}

func _collect_product(pawn: Pawn) -> Dictionary:
	var best: Animal = null
	var best_d := 1e9
	for a in Game.animals:
		if a.dead or not a.tamed or a.product_ready.is_empty() or not _zone_ok(pawn, a.tile()):
			continue
		if world.reserved(a.res_key()):
			continue
		var d: float = pawn.tile().distance_squared_to(a.tile())
		if d < best_d:
			best_d = d
			best = a
	if best == null:
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	return {"kind": "collect_product", "animal": best, "stand": best.tile(),
		"target": best.tile(), "work_left": 160.0}

func _tame_animal(pawn: Pawn) -> Dictionary:
	var best: Animal = null
	var best_d := 1e9
	for a in Game.animals:
		if a.dead or a.tamed or a.manhunter or not a.tame_flag:
			continue
		if not a.def().get("tameable", false) or not _zone_ok(pawn, a.tile()):
			continue
		if world.reserved(a.res_key()):
			continue
		var d: float = pawn.tile().distance_squared_to(a.tile())
		if d < best_d:
			best_d = d
			best = a
	if best == null:
		return {}
	var diet: String = best.def().get("diet", "herb")
	var foods: Array = Defs.ANIMAL_FOOD_CARN if diet == "carn" else (
		Defs.ANIMAL_FOOD_HERB + Defs.ANIMAL_FOOD_CARN if diet == "omni" else Defs.ANIMAL_FOOD_HERB)
	var src: Dictionary = {}
	var food_id := ""
	for fid in foods:
		var found := nearest_stack(pawn, fid, 1)
		if not found.is_empty() and _zone_ok(pawn, found.target):
			src = found
			food_id = fid
			break
	if src.is_empty():
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	if not world.reserve(_rkey(src.target), pawn.id):
		world.unreserve(best.res_key())
		return {}
	return {"kind": "tame", "mode": "fetch", "animal": best, "stand": src.stand,
		"src": src.target, "target": src.target, "item_id": food_id, "work_left": 180.0}

func _train_animal(pawn: Pawn) -> Dictionary:
	var best: Animal = null
	var best_action := ""
	var best_d := 1e9
	for a in Game.animals:
		if a.dead or not a.tamed or not _zone_ok(pawn, a.tile()):
			continue
		if world.reserved(a.res_key()):
			continue
		var next_act := ""
		for act in a.def().get("trainable", []):
			if not a.trained(act):
				next_act = act
				break
		if next_act.is_empty():
			continue
		var d: float = pawn.tile().distance_squared_to(a.tile())
		if d < best_d:
			best_d = d
			best = a
			best_action = next_act
	if best == null:
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	return {"kind": "train_animal", "animal": best, "action": best_action,
		"stand": best.tile(), "target": best.tile(), "work_left": 200.0}
