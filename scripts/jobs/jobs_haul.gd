class_name JobsHaul
extends RefCounted
## Manutention : rangement, fouille de ruines, ravitaillement des bâtiments, destinations de stock.
## Module de JobBoard : le code est déplacé tel quel depuis job_board.gd (état propre au
## module conservé ici ; JobBoard garde des méthodes de délégation pour l'API publique).
## Les modules ne référencent jamais JobBoard (pas de cycle RefCounted) : ils reçoivent
## le noyau (JobsCore) et, au besoin, des modules de niveau inférieur.

var world: GWorld
var core: JobsCore
var queries: JobsQueries
var care: JobsCare
var combat: JobsCombat
# cache de scan O(items) partagé entre pions (fenêtre 30 ticks)
var _haul_cands: Array[Vector2i] = []
var _haul_cands_tick := -1

func _init(c: JobsCore, queries_m: JobsQueries, care_m: JobsCare, combat_m: JobsCombat) -> void:
	core = c
	world = c.world
	queries = queries_m
	care = care_m
	combat = combat_m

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
	var j := care._capture(pawn)
	if not j.is_empty():
		return j
	j = care._feed_prisoner(pawn)
	if not j.is_empty():
		return j
	j = care._feed_visitor(pawn)
	if not j.is_empty():
		return j
	j = _loot(pawn)
	if not j.is_empty():
		return j
	j = _refuel(pawn)
	if not j.is_empty():
		return j
	j = combat._equip_or_ammo(pawn)
	if not j.is_empty():
		return j
	var cands: Array = []
	for t: Vector2i in _haul_candidate_tiles():
		if not core._zone_ok(pawn, t):
			continue
		cands.append(t)
	for t: Vector2i in core._sorted_candidates(pawn, cands):
		if world.reserved(core._rkey(t)):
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
		if world.reserved(core._rkey(t)) or world.reserved(core._rkey(dest)):
			continue
		if not world.reserve(core._rkey(t), pawn.id):
			continue
		if not world.reserve(core._rkey(dest), pawn.id):
			world.unreserve(core._rkey(t))
			continue
		return {"kind": "haul", "stand": t, "source": t,
				"item_id": best_id, "take": best_n, "dest": dest, "work_left": 1.0}
	return {}

## ---------------------------------------------------------------- fouille (ruines)

func _loot(pawn: Pawn) -> Dictionary:
	## Fouiller un sarcophage désigné : trésor garanti… piège possible.
	var tiles: Array = core._desig_tiles("loot")
	for t: Vector2i in core._sorted_candidates(pawn, tiles):
		if not core._zone_ok(pawn, t):
			continue
		var b: Building = world.building_at(t)
		if b == null or not b.def().get("loot", false):
			continue
		var stand := core._stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			core._block_candidate(t)
			continue
		if not world.reserve(core._rkey(t), pawn.id):
			continue
		return {"kind": "loot", "stand": stand, "target": t,
			"work_left": float(Defs.BUILDINGS[Defs.B_SARCOPHAGUS].work)}
	return {}

## Ravitaillement des bâtiments (vague 5, étendu vague 13) : bois aux
## générateurs, munitions aux tourelles, charges aux éteigneurs, obusiers aux
## mortiers. Le dépôt se fait via le champ fuel_to du job.
func _refuel(pawn: Pawn) -> Dictionary:
	var needs: Array = []
	if Game.power != null:
		needs.append_array(Game.power.resupply_needs())
	needs.append_array(DefenseSystem.mortar_supply_needs())
	for need in needs:
		var found := queries.nearest_stack(pawn, need.item_id, 1)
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
		var dest := core._stand_near(pawn, world.xy(need.idx), false)
		if dest == Vector2i(-1, -1):
			continue
		if world.reserved(core._rkey(src)) or world.reserved(core._rkey(dest)):
			continue
		if not world.reserve(core._rkey(src), pawn.id):
			continue
		if not world.reserve(core._rkey(dest), pawn.id):
			world.unreserve(core._rkey(src))
			continue
		return {"kind": "haul", "stand": src, "source": src,
			"item_id": need.item_id, "take": take, "dest": dest,
			"fuel_to": need.idx, "work_left": 1.0}
	return {}

func _stock_dest_for(from: Vector2i, item_id: String, pawn: Pawn = null) -> Vector2i:
	## Case de stock acceptant l'objet (vide, ou pile du même objet non pleine).
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for zone in world.stock_zones:
		for y in range(zone.position.y, zone.position.y + zone.size.y):
			for x in range(zone.position.x, zone.position.x + zone.size.x):
				var v := Vector2i(x, y)
				if not world.walkable(v) or world.reserved(core._rkey(v)):
					continue
				if pawn != null and not core._zone_ok(pawn, v):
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
