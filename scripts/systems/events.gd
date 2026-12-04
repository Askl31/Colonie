class_name EventSystem
extends RefCounted
## Événements aléatoires du conteur (vague 14) : tirage pondéré selon le jour,
## le biome et le conteur, effets persistants (aurore, éclipse, éruption
## solaire, retombées toxiques, hiver volcanique, bourdonnements psychiques)
## et événements instantanés (vagabond, pod, débris, troupeau, bétail, épidémie,
## grappe mécanoïde).
## Appelé toutes les 600 ticks depuis Game.sim_tick.

var storyteller := "equilibre"
var next_tick := -1
var effects: Dictionary[String, int] = {}   # id -> tick de fin de l'effet

func setup(storyteller_id: String) -> void:
	storyteller = storyteller_id if Defs.STORYTELLERS.has(storyteller_id) else "equilibre"
	effects.clear()
	# premier événement après quelques jours (grâce pour s'installer)
	var gap: Array = Defs.STORYTELLERS[storyteller].event_gap
	next_tick = floori(float(maxi(1, int(gap[0])) * Defs.TICKS_PER_DAY) / 2.0)

func is_active(id: String) -> bool:
	return effects.get(id, -1) > Game.tick

## Pour les tests et la console : déclenche immédiatement un événement connu.
func force_event(id: String) -> bool:
	if not Defs.EVENTS.has(id):
		return false
	_apply(id)
	return true

func tick() -> void:
	if Game.world == null:
		return
	# purge des effets expirés
	for id in effects.keys():
		if Game.tick >= effects[id]:
			effects.erase(id)
	if Game.tick < next_tick:
		return
	_plan_next()
	_pick_and_fire()

func _plan_next() -> void:
	var st: Dictionary = Defs.STORYTELLERS.get(storyteller, Defs.STORYTELLERS["equilibre"])
	var gap: Array = st.event_gap
	var n := Game.rng_event.randi_range(int(gap[0]), int(gap[1]))
	var mult: float = maxf(0.3, float(st.event_mult))
	next_tick = Game.tick + maxi(1, int(round(float(n) / mult))) * Defs.TICKS_PER_DAY

func _pick_and_fire() -> void:
	var pool: Array[String] = []
	var total := 0.0
	for id in Defs.EVENTS:
		var e: Dictionary = Defs.EVENTS[id]
		if Game.day() < int(e.get("min_day", 1)):
			continue
		if effects.has(id):
			continue   # pas deux fois le même effet persistant en parallèle
		if e.has("biomes") and not (Game.biome in e.biomes):
			continue
		pool.append(id)
		total += float(e.get("weight", 1))
	if pool.is_empty():
		return
	var roll := Game.rng_event.randf() * total
	var acc := 0.0
	for id in pool:
		acc += float(Defs.EVENTS[id].get("weight", 1))
		if roll <= acc:
			_apply(id)
			return

func _apply(id: String) -> void:
	var e: Dictionary = Defs.EVENTS.get(id, {})
	var days := float(e.get("duration_days", 0.0))
	var until := Game.tick + int(days * Defs.TICKS_PER_DAY) if days > 0.0 else -1
	var msg: String = e.get("desc", e.get("name", id))
	match id:
		"aurora":
			effects[id] = until
			for p: Pawn in Game.pawns:
				if not p.dead:
					p.add_thought("aurora", 1.0)
		"eclipse":
			effects[id] = until
			for p: Pawn in Game.pawns:
				if not p.dead:
					p.add_thought("eclipse", 1.0)
		"solar_flare":
			effects[id] = until
			if Game.power != null:
				Game.power.flare_until = until
		"toxic_fallout":
			effects[id] = until
		"volcanic_winter":
			effects[id] = until
		"psychic_drone", "psychic_soothe":
			effects[id] = until
			for p: Pawn in Game.pawns:
				if not p.dead:
					p.add_thought(id, 1.0)
		"mech_cluster":
			Game.start_mech_ship()
		"wanderer_joins":
			Game.spawn_wanderer()
		"transport_pod_crash":
			_drop_pod()
		"ship_chunk":
			_drop_ship_chunk()
		"herd_migration":
			_migrate_herd()
		"animal_self_tamed":
			_self_tame()
		"farm_animals_join":
			_farm_animals()
		"disease_outbreak":
			Game.trigger_plague_outbreak(2)
	Game.toast_requested.emit("ÉVÉNEMENT — %s : %s" % [e.get("name", id), msg])
	Game.log_event("Événement : %s — %s" % [e.get("name", id), msg], "event", "event")

# ---------------------------------------------------------------- effets instantanés

func _random_spot_near_camp(radius: int) -> Vector2i:
	var w := Game.world
	for attempt in 40:
		var v := w.cam_start + Vector2i(Game.rng_event.randi_range(-radius, radius),
			Game.rng_event.randi_range(-radius, radius))
		if w.in_bounds(v) and w.walkable(v):
			return v
	return w.cam_start

func _drop_pod() -> void:
	var v := _random_spot_near_camp(8)
	Game.spawn_explosion(Vector2(v.x + 0.5, v.y + 0.5) * Defs.TILE, 24.0)
	Game.world.add_item(v, Defs.STEEL, Game.rng_event.randi_range(20, 40))
	Game.world.add_item(v, Defs.COMPONENT, Game.rng_event.randi_range(2, 4))
	Game.world.add_item(v, Defs.MED, Game.rng_event.randi_range(2, 6))

func _drop_ship_chunk() -> void:
	var v := _random_spot_near_camp(9)
	Game.spawn_explosion(Vector2(v.x + 0.5, v.y + 0.5) * Defs.TILE, 20.0)
	Game.world.add_item(v, Defs.STEEL, Game.rng_event.randi_range(40, 80))
	Game.world.add_item(v, Defs.PLASTEEL, Game.rng_event.randi_range(2, 5))

func _migrate_herd() -> void:
	var kinds := ["deer", "boar", "muskox", "camel", "rabbit"]
	var n := Game.rng_event.randi_range(3, 5)
	for i in n:
		var spot := Game.edge_spot(Game.rng_event)
		if spot == Vector2i(-1, -1):
			return
		Game.spawn_animal(kinds[Game.rng_event.randi() % kinds.size()], spot)

func _self_tame() -> void:
	var best: Animal = null
	var best_d := 1e9
	for a: Animal in Game.animals:
		if a.dead or a.tamed or not Defs.ANIMALS.get(a.def_id, {}).get("tameable", false):
			continue
		var d: float = a.pos.distance_to(Vector2(Game.world.cam_start))
		if d < best_d:
			best_d = d
			best = a
	if best == null:
		return
	best.tamed = true
	best.aname = Defs.ANIMAL_NAMES[Game.rng_event.randi() % Defs.ANIMAL_NAMES.size()]
	best.product_cd = Game.tick + 100
	best.master = null
	Game.toast_requested.emit("%s s'est apprivoisé de lui-même !" % best.def().name)

func _farm_animals() -> void:
	var kinds := ["cow", "chicken", "sheep"]
	var n := Game.rng_event.randi_range(1, 2)
	for i in n:
		Game.spawn_event_animal(kinds[Game.rng_event.randi() % kinds.size()], true)

# ---------------------------------------------------------------- sauvegarde

func serialize() -> Dictionary:
	return {"storyteller": storyteller, "next_tick": next_tick,
		"effects": effects.duplicate()}

static func deserialize(data: Dictionary) -> EventSystem:
	var ev := EventSystem.new()
	ev.storyteller = data.get("storyteller", "equilibre")
	ev.next_tick = int(data.get("next_tick", -1))
	ev.effects.assign(data.get("effects", {}))
	return ev
