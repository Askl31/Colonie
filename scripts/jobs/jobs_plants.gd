class_name JobsPlants
extends RefCounted
## Agriculture (semis, récolte) et coupe / récolte sauvage.
## Module de JobBoard : le code est déplacé tel quel depuis job_board.gd (état propre au
## module conservé ici ; JobBoard garde des méthodes de délégation pour l'API publique).
## Les modules ne référencent jamais JobBoard (pas de cycle RefCounted) : ils reçoivent
## le noyau (JobsCore) et, au besoin, des modules de niveau inférieur.

var world: GWorld
var core: JobsCore

func _init(c: JobsCore) -> void:
	core = c
	world = c.world

## ---------------------------------------------------------------- agriculture

func _grow(pawn: Pawn) -> Dictionary:
	var ripe: Array = []
	var empty: Array = []
	for z: Dictionary in world.grow_zones:
		var rect: Rect2i = z.rect
		for y in range(rect.position.y, rect.position.y + rect.size.y):
			for x in range(rect.position.x, rect.position.x + rect.size.x):
				var v := Vector2i(x, y)
				if not core._zone_ok(pawn, v):
					continue
				var p: Plant = world.plant_at(v)
				if p != null and p.def_id != Defs.P_GRASS and p.is_mature():
					ripe.append(v)
				elif (p == null or p.def_id == Defs.P_GRASS) \
						and Defs.T[world.t_at(v)].fert >= 0.5 \
						and world.can_plant_at(v):   # un sol artificiel bloque les cultures
					empty.append(v)
	# récolter d'abord, semer ensuite
	for t: Vector2i in core._sorted_candidates(pawn, ripe):
		# bassin hydroponique : la tuile porte un bâtiment, se poster à côté
		var stand := t if world.walkable(t) else core._stand_near(pawn, t, false)
		if stand == Vector2i(-1, -1):
			continue
		if not world.reserve(core._rkey(t), pawn.id):
			continue
		return {"kind": "harvest_crop", "stand": stand, "target": t, "work_left": 200.0}
	for t: Vector2i in core._sorted_candidates(pawn, empty):
		var stand := t if world.walkable(t) else core._stand_near(pawn, t, false)
		if stand == Vector2i(-1, -1):
			continue
		if not world.reserve(core._rkey(t), pawn.id):
			continue
		var z: Dictionary = world.grow_zone_at(t)
		return {"kind": "sow", "stand": stand, "target": t,
				"plant_id": z.get("plant", Defs.P_RICE), "work_left": 160.0}
	return {}

## ---------------------------------------------------------------- coupe / récolte sauvage

func _cut(pawn: Pawn) -> Dictionary:
	var tiles: Array = core._desig_tiles("chop") + core._desig_tiles("harvest")
	for t: Vector2i in core._sorted_candidates(pawn, tiles):
		if not core._zone_ok(pawn, t):
			continue
		var p: Plant = world.plant_at(t)
		if p == null:
			continue
		var is_tree: bool = p.def().kind == "tree"
		if world.reserved(core._rkey(t)):
			continue
		if is_tree and not world.is_designated("chop", t):
			continue
		if not is_tree and not world.is_designated("harvest", t):
			continue
		if is_tree and p.growth < 0.3:
			continue
		if not is_tree and p.growth < 0.8:
			continue
		var stand := core._stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			core._block_candidate(t)
			continue
		if not world.reserve(core._rkey(t), pawn.id):
			continue
		var kind := "chop" if is_tree else "harvest"
		return {"kind": kind, "stand": stand, "target": t,
				"work_left": (420.0 if is_tree else 250.0)}
	return {}
