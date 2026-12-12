class_name JobsBuild
extends RefCounted
## Chantiers : lutte anti-incendie, construction / démolition, nettoyage, minage, forage profond.
## Module de JobBoard : le code est déplacé tel quel depuis job_board.gd (état propre au
## module conservé ici ; JobBoard garde des méthodes de délégation pour l'API publique).
## Les modules ne référencent jamais JobBoard (pas de cycle RefCounted) : ils reçoivent
## le noyau (JobsCore) et, au besoin, des modules de niveau inférieur.

var world: GWorld
var core: JobsCore
var _fire_scan_cd := -1    # throttle du scan incendies (vague 4)
var _clean_scan_cd := -1   # throttle du scan saletés (vague 11)
## Plans triés par distance au pion. Le tri (instable) ne dépend que de la liste
## des plans et de la tuile du pion : mis en cache par pion tant que ni l un ni
## l autre ne changent (les pions à zones restreintes ne sont pas cachés).
var _bp_sorted: Dictionary = {}   # pawn.id -> {ver, tile, world, list}

func _init(c: JobsCore) -> void:
	core = c
	world = c.world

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
		if world.reserved(core._rkey(v)):
			continue
		var d: float = v.distance_squared_to(pawn.tile())
		if d < best_d:
			best_d = d
			best = v
	if best == Vector2i(-1, -1):
		return {}
	var stand := core._stand_near(pawn, best)
	if stand == Vector2i(-1, -1):
		return {}
	if not world.reserve(core._rkey(best), pawn.id):
		return {}
	return {"kind": "firefight", "stand": stand, "target": best, "work_left": 1.0}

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
		if core._zone_ok(pawn, bt):
			bps.append(bt)
	var sorted := core._sorted_candidates(pawn, bps)
	if cacheable:
		_bp_sorted[pawn.id] = {"ver": world.bp_ver, "tile": pt, "world": world, "list": sorted}
	return sorted

func _build_or_deconstruct(pawn: Pawn) -> Dictionary:
	# démolitions désignées en priorité (bâtiments, puis sols — vague 11)
	var tiles: Array = core._desig_tiles("deconstruct")
	for t: Vector2i in core._sorted_candidates(pawn, tiles):
		if not core._zone_ok(pawn, t):
			continue
		var b: Building = world.building_at(t)
		if b == null:
			if world.floor_at(t) >= 0:
				var fstand := core._stand_near(pawn, t)
				if fstand == Vector2i(-1, -1):
					core._block_candidate(t)
					continue
				if not world.reserve(core._rkey(t), pawn.id):
					continue
				return {"kind": "deconstruct_floor", "stand": fstand, "target": t,
						"work_left": 220.0}
			continue
		if b.natural or b.blueprint:
			continue
		var stand := core._stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			core._block_candidate(t)
			continue
		if not world.reserve(core._rkey(t), pawn.id):
			continue
		return {"kind": "deconstruct", "stand": stand, "target": t, "work_left": 300.0}
	# plans de construction
	for t: Vector2i in _sorted_blueprints(pawn):
		# déjà réservé par un colon actif : ni poste ni blocage à calculer
		# (ni _block_candidate ni reserve n auraient d effet)
		var held = world.reservations.get(core._rkey(t))
		if held is int and held > 0:
			continue
		var stand := core._stand_near(pawn, t, false)
		if stand == Vector2i(-1, -1):
			core._block_candidate(t)
			continue
		if not world.reserve(core._rkey(t), pawn.id):
			continue
		return {"kind": "build", "stand": stand, "target": t, "work_left": 1.0}
	# chantiers de sol (vague 11)
	if not world.floor_plans.is_empty():
		var fps: Array = []
		for idx in world.floor_plans:
			var ft := world.xy(idx)
			if core._zone_ok(pawn, ft):
				fps.append(ft)
		for t: Vector2i in core._sorted_candidates(pawn, fps):
			var stand := core._stand_near(pawn, t)
			if stand == Vector2i(-1, -1):
				core._block_candidate(t)
				continue
			if not world.reserve(core._rkey(t), pawn.id):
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
		if not core._zone_ok(pawn, v):
			continue
		if float(v.distance_squared_to(pt)) < 70.0 * 70.0:
			cands.append(v)
	# on essaie les 8 plus proches : réservées/bloquées ignorées, sans stand → bloquées
	var tried := 0
	for best: Vector2i in core._sorted_candidates(pawn, cands):
		if tried >= 8:
			break
		var key := "clean_%d" % world.idx_of(best)
		if world.reserved(key):
			continue
		tried += 1
		var stand := core._stand_near(pawn, best)
		if stand == Vector2i(-1, -1):
			world.reservations[key] = -(Game.tick + 1800)
			continue
		if not world.reserve(key, pawn.id):
			continue
		return {"kind": "clean", "stand": stand, "target": best,
				"work_left": float(world.filth_at(best).get("amt", 15.0))}
	return {}

## ---------------------------------------------------------------- minage

func _mine(pawn: Pawn) -> Dictionary:
	var tiles: Array = core._desig_tiles("mine")
	for t: Vector2i in core._sorted_candidates(pawn, tiles):
		if not core._zone_ok(pawn, t):
			continue
		var b: Building = world.building_at(t)
		if b == null or not b.natural:
			continue
		var stand := core._stand_near(pawn, t)
		if stand == Vector2i(-1, -1):
			core._block_candidate(t)
			continue
		if not world.reserve(core._rkey(t), pawn.id):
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
		if not core._zone_ok(pawn, v) or world.reserved(core._rkey(v)):
			continue
		var stand := core._stand_near(pawn, v)
		if stand == Vector2i(-1, -1):
			core._block_candidate(v)
			continue
		if not world.reserve(core._rkey(v), pawn.id):
			continue
		return {"kind": "deep_drill", "stand": stand, "target": v, "work_left": 600.0}
	return {}
