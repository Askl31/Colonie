class_name JobsQueries
extends RefCounted
## Requêtes simples pour le cerveau du pion : lit, loisir, pile d'objets et nourriture les plus proches.
## Module de JobBoard : le code est déplacé tel quel depuis job_board.gd (état propre au
## module conservé ici ; JobBoard garde des méthodes de délégation pour l'API publique).
## Les modules ne référencent jamais JobBoard (pas de cycle RefCounted) : ils reçoivent
## le noyau (JobsCore) et, au besoin, des modules de niveau inférieur.

var world: GWorld
var core: JobsCore
var _food_ids: Array = []   # ids d'objets comestibles (statique, rempli à la demande)

func _init(c: JobsCore) -> void:
	core = c
	world = c.world

## ---------------------------------------------------------------- lits (pour le cerveau du pion)

func nearest_bed(pawn: Pawn) -> Dictionary:
	var cands: Array = []
	for idx in world.bcat("bed"):
		var b: Building = world.buildings.get(idx)
		if b != null and not b.blueprint and b.def().get("bed", false):
			cands.append(world.xy(idx))
	for t: Vector2i in core._sorted_candidates(pawn, cands):
		if not world.reserved(core._rkey(t)):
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
	for t: Vector2i in core._sorted_candidates(pawn, cands):
		if world.reserved(core._rkey(t)):
			continue
		var stand := core._stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			continue
		if not world.reserve(core._rkey(t), pawn.id):
			continue
		return {"kind": "joy", "stand": stand, "target": t, "work_left": 1600.0}
	return {}

## ---------------------------------------------------------------- pile d'objets la plus proche

func nearest_stack(pawn: Pawn, item_id: String, min_count := 1) -> Dictionary:
	var cands: Array = []
	# index des piles par id (même ordre qu'un scan complet de world.items)
	for idx in world.item_tiles_ordered([item_id]):
		for s: ItemStack in world.items[idx]:
			if s.id == item_id and s.n >= min_count and not s.forbidden:
				cands.append(world.xy(idx))
				break
	for t: Vector2i in core._sorted_candidates(pawn, cands):
		if not world.reserved(core._rkey(t)):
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
	if _food_ids.is_empty():
		for fid: String in Defs.ITEMS:
			if Defs.is_food(fid):
				_food_ids.append(fid)
	for idx in world.item_tiles_ordered(_food_ids):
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
			if world.reserved(core._rkey(e.t)):
				continue
			var q := Defs.food_quality(food_id)
			if q > best_q:
				best_q = q
				found = {"stand": e.t, "target": e.t, "item_id": food_id}
				break  # la plus proche pile de ce type suffit
	return found
