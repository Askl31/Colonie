class_name InfestationSystem
extends RefCounted
## Infestations d'insectes (vague 7) : une ruche souterraine perce le sol et
## engendre spélopèdes, mégascarabées et mégaraignées tant qu'elle n'est pas
## détruite.

const INSECT_KINDS := ["megabeetle", "spelopede", "spelopede", "megaspider"]

var spawn_cd := 0

func spawn_infestation(center := Vector2i(-1, -1), count := 5) -> Vector2i:
	## Fait surgir une ruche et `count` insectes près de `center` (ou d'une zone
	## rocheuse à 14–28 tuiles du camp). Renvoie la tuile de la ruche.
	var w := Game.world
	if w == null:
		return Vector2i(-1, -1)
	var hive_v := center
	if hive_v == Vector2i(-1, -1) or not w.walkable(hive_v) or w.building_at(hive_v) != null:
		hive_v = _pick_spot(w)
	if hive_v == Vector2i(-1, -1):
		return Vector2i(-1, -1)
	w.add_building(hive_v, Defs.B_HIVE, false, true)
	for i in count:
		var spot := _free_near(w, hive_v)
		if spot == Vector2i(-1, -1):
			continue
		var kind: String = INSECT_KINDS[Game.rng_event.randi() % INSECT_KINDS.size()]
		var ins := Game.spawn_animal(kind, spot)
		ins.manhunter = true
		ins.food = 10.0
	spawn_cd = Game.tick + Defs.TICKS_PER_HOUR
	for p: Pawn in Game.pawns:
		if not p.dead:
			p.add_thought("infestation_fear", 1.0)
	Game.toast_requested.emit("INFESTATION : une ruche d'insectes perce le sol !")
	Game.log_event("Infestation : une ruche d'insectes perce le sol (%d) !" % count, "raid")
	Game.stats_changed.emit()
	return hive_v

func tick() -> void:
	## Tant qu'une ruche survit, elle engendre périodiquement de nouveaux insectes.
	var w := Game.world
	if w == null or Game.tick < spawn_cd:
		return
	spawn_cd = Game.tick + Defs.TICKS_PER_HOUR
	var hives: Array = []
	for idx in w.bcat("hive"):
		var b: Building = w.buildings.get(idx)
		if b != null and not b.blueprint and b.def().get("hive", false):
			hives.append(w.xy(idx))
	if hives.is_empty():
		return
	var insect_count := 0
	for a: Animal in Game.animals:
		if not a.dead and a.is_insect():
			insect_count += 1
	if insect_count >= 18:
		return
	var hv: Vector2i = hives[Game.rng_event.randi() % hives.size()]
	var spot := _free_near(w, hv)
	if spot != Vector2i(-1, -1):
		var kind: String = INSECT_KINDS[Game.rng_event.randi() % INSECT_KINDS.size()]
		var ins := Game.spawn_animal(kind, spot)
		ins.manhunter = true
		ins.food = 10.0

func _pick_spot(w: GWorld) -> Vector2i:
	for attempt in 80:
		var ang := Game.rng_event.randf() * TAU
		var dist := Game.rng_event.randi_range(12, 26)
		var v := w.cam_start + Vector2i(roundi(cos(ang) * dist), roundi(sin(ang) * dist))
		if w.in_bounds(v) and w.walkable(v) and w.building_at(v) == null:
			return v
	return Vector2i(-1, -1)

func _free_near(w: GWorld, origin: Vector2i) -> Vector2i:
	for r in range(1, 5):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var v := origin + Vector2i(dx, dy)
				if w.in_bounds(v) and w.walkable(v):
					return v
	return Vector2i(-1, -1)

func serialize() -> Dictionary:
	return {"spawn_cd": spawn_cd}

static func deserialize(d: Dictionary) -> InfestationSystem:
	var s := InfestationSystem.new()
	s.spawn_cd = d.get("spawn_cd", 0)
	return s
