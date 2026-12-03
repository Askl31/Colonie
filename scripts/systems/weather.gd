class_name WeatherSystem
extends RefCounted
## Météo courante : transitions aléatoires pondérées par biome et saison
## (vague 4). La logique tourne par ticks espacés ; le rendu (particules,
## teintes) vit dans WorldView et ne pèse pas sur la simulation.

var current := "clear"
var until_tick := 0          # fin de la météo courante
var next_check := 0          # prochain tirage autorisé
var lightning_flash := -1    # tick du dernier éclair (rendu)

func def() -> Dictionary:
	return Defs.WEATHERS.get(current, Defs.WEATHERS["clear"])

func name() -> String:
	return def().name

## Multiplicateur de vitesse de déplacement (pluie/neige).
func move_mult() -> float:
	return def().move

## Écart de température ambiant (°C).
func temp_offset() -> float:
	return def().temp

## Portée de vue maximale en tuiles (0 = illimitée) — brouillard/orage.
func vision_limit() -> float:
	var v: float = def().vision
	return v

func is_raining() -> bool:
	return def().rain > 0.1

## Force une météo (tests + débogage). duration_ticks < 0 = durée standard.
func set_current(w: String, duration_ticks := -1) -> void:
	if not Defs.WEATHERS.has(w):
		return
	if current != w:
		var msg := "La météo change : %s." % Defs.WEATHERS[w].name
		if Game.world != null:
			Game.toast_requested.emit(msg)
	current = w
	if duration_ticks >= 0:
		until_tick = Game.tick + duration_ticks
	else:
		until_tick = Game.tick + _default_duration(w)

func _default_duration(w: String) -> int:
	match w:
		"clear":
			return Game.rng_event.randi_range(60, 110) * 1000
		"rain":
			return Game.rng_event.randi_range(30, 70) * 1000
		"snow":
			return Game.rng_event.randi_range(40, 90) * 1000
		"fog":
			return Game.rng_event.randi_range(25, 50) * 1000
		"storm":
			return Game.rng_event.randi_range(18, 40) * 1000
		"heat_wave", "cold_snap":
			return Game.rng_event.randi_range(60, 110) * 1000
	return Defs.TICKS_PER_DAY

func tick() -> void:
	## Appelé tous les 500 ticks depuis Game.sim_tick.
	if Game.tick >= until_tick and Game.tick >= next_check:
		_transition()
	# effets périodiques : pluie qui éteint, foudre et sécheresse qui allument
	var d := def()
	if d.rain > 0.0 and not Game.world.fires.is_empty() \
			and Game.rng_event.randf() < d.rain:
		# une averse écrase un feu au hasard (extinction en quelques passes)
		var keys := Game.world.fires.keys()
		var idx: int = keys[Game.rng_event.randi() % keys.size()]
		Game.world.fires[idx] -= 900
		if Game.world.fires[idx] <= 0:
			Game.world.fires.erase(idx)
			Game.world.dirty[idx] = true
	var risk: float = d.strike
	if risk > 0.0 and Game.rng_event.randf() < risk:
		_lightning_or_drought(d.get("lightning", false))

func _transition() -> void:
	## Tire la prochaine météo selon les poids du biome et de la saison.
	var b: Dictionary = Defs.BIOMES.get(Game.biome, Defs.BIOMES[Defs.BIOME_TEMPERATE])
	var weights: Dictionary = b.weather[Game.season()]
	var roll := Game.rng_event.randf()
	var acc := 0.0
	var picked := "clear"
	for w in weights:
		acc += weights[w]
		if roll <= acc:
			picked = w
			break
	next_check = Game.tick + 20000   # pas de nouveau tirage avant 10 h
	set_current(picked)

func _lightning_or_drought(is_lightning: bool) -> void:
	## Un départ de feu : foudre d'orage ou végétation desséchée par la canicule.
	var world := Game.world
	for i in 30:
		var v := Vector2i(Game.rng_event.randi_range(2, world.w - 3),
			Game.rng_event.randi_range(2, world.h - 3))
		if world.ignite(v, 3600 + Game.rng_event.randi_range(0, 2400)):
			lightning_flash = Game.tick
			Game.spawn_float_text(Vector2(v.x + 0.5, v.y) * Defs.TILE,
				"FOUDRE !" if is_lightning else "FEU !", Color(1.0, 0.72, 0.3))
			# seuls les feux menaçant la colonie sonnent l'alarme (les autres
			# s'éteindront seuls au fin fond de la carte)
			if v.distance_to(world.cam_start) <= 45.0:
				Game.toast_requested.emit(("La foudre a mis le feu près de la colonie !"
					if is_lightning else "La sécheresse a allumé un incendie !")
					+ " Vos colons lutteront contre les flammes.")
			Game.raid_changed.emit()   # réveille l'alerte HUD
			return

# ---------------------------------------------------------------- sérialisation

func serialize() -> Dictionary:
	return {"current": current, "until": until_tick, "next": next_check}

static func deserialize(d: Dictionary) -> WeatherSystem:
	var w := WeatherSystem.new()
	w.current = d.get("current", "clear")
	w.until_tick = d.get("until", 0)
	w.next_check = d.get("next", 0)
	return w
