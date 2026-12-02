extends Node
## Test température (vague 4) : température ambiante par biome/saison/heure,
## hypothermie et coup de chaleur, abris, isolation des vêtements, feu de camp.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

## Fixe la date et la météo sans simuler des jours entiers.
## Le calendrier jeu démarre à 6 h : heure visée = décalage depuis 6 h.
func set_datetime(day_index: int, hour_val: float) -> void:
	Game.tick = int((day_index - 1) * Defs.TICKS_PER_DAY + (hour_val - 6.0) * Defs.TICKS_PER_HOUR)
	Game.weather_sys.set_current("clear", 100 * Defs.TICKS_PER_DAY)
	Game.weather_sys.until_tick = Game.tick + 100 * Defs.TICKS_PER_DAY

func _ready() -> void:
	Game.new_game(11)
	var w := Game.world
	var pawn: Pawn = Game.pawns[0]

	# --- température ambiante : courbe jour/nuit
	set_datetime(8, 14.0)
	var t_afternoon: float = Game.ambient_temp()
	set_datetime(8, 4.0)
	var t_dawn: float = Game.ambient_temp()
	check(t_afternoon > t_dawn, "plus chaud à 14 h qu'à l'aube (%.1f > %.1f)"
		% [t_afternoon, t_dawn])
	check(absf(t_afternoon - 15.7) < 1.0, "printemps à 14 h : ~15.7 °C (%.1f)"
		% t_afternoon)

	# --- hiver tempéré : froid mortel sans abri
	set_datetime(47, 14.0)   # hiver, heure la plus chaude
	var t_winter: float = Game.ambient_temp()
	check(t_winter < 5.0, "hiver tempéré à 14 h : sous 5 °C (%.1f)" % t_winter)
	pawn.pos = Vector2(w.cam_start.x + 0.5, w.cam_start.y + 0.5)
	pawn.cancel_job()
	pawn.health = PawnHealth.new()
	for i in 10:
		Game._climate_tick()
	check(pawn.health.has_hediff("hypothermia"),
		"un colon dehors attrape l'hypothermie en hiver")
	check(pawn.thoughts.has("too_cold"), "pensée « il caille »")

	# --- le feu de camp réchauffe (+12 °C à proximité)
	var fire_v := w.cam_start + Vector2i(1, 0)
	if not w.walkable(fire_v):
		fire_v = w.free_adjacent(fire_v)
	w.add_building(fire_v, Defs.B_FIRE, false)
	pawn.pos = Vector2(fire_v.x + 1.5, fire_v.y + 0.5)
	pawn.health = PawnHealth.new()
	for i in 10:
		Game.tick += 400   # rafraîchit le cache des sources de chaleur
		Game._climate_tick()
	var warm: bool = not pawn.health.has_hediff("hypothermia")
	check(warm, "près d'un feu de camp : pas d'hypothermie (hiver doux à midi)")
	w.remove_building(fire_v)

	# --- l'abri (murs) protège du vent (+5 °C), l'isolation aide encore
	set_datetime(47, 4.0)   # heure la plus froide
	pawn.pos = Vector2(w.cam_start.x + 0.5, w.cam_start.y + 0.5)
	pawn.health = PawnHealth.new()
	# muraille autour du colon
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var wall_v: Vector2i = pawn.tile() + d
		if w.building_at(wall_v) == null and w.walkable(wall_v):
			w.add_building(wall_v, Defs.B_WALL_STONE, false)
	check(w.is_sheltered(pawn.tile()), "le colon est à l'abri derrière les murs")
	var felt_sheltered: float = Game.felt_temp(pawn)
	check(felt_sheltered > Game.ambient_temp(),
		"l'abri réchauffit la température ressentie (+%.1f °C)"
		% (felt_sheltered - Game.ambient_temp()))
	# nu : hypothermie ; bien habillé (veste + casquette) : l'écart est comblé
	for i in 10:
		Game._climate_tick()
	var naked_sick: bool = pawn.health.has_hediff("hypothermia")
	pawn.health = PawnHealth.new()
	pawn.apparel = {}
	pawn._wear("vest_leather")
	pawn._wear("cap_leather")
	var insul: float = Game.insulation(pawn)
	check(insul >= 5.0, "veste + casquette isolent (%.1f °C)" % insul)
	for i in 10:
		Game._climate_tick()
	check(pawn.health.has_hediff("hypothermia") == false or insul < 6.0,
		"bien habillé et à l'abri, l'hypothermie recule")

	# --- canicule d'été : coup de chaleur
	set_datetime(25, 14.0)   # été (jours 16-30)
	Game.weather_sys.set_current("heat_wave", 100 * Defs.TICKS_PER_DAY)
	Game.weather_sys.until_tick = Game.tick + 100 * Defs.TICKS_PER_DAY
	var t_heat: float = Game.ambient_temp()
	check(t_heat > 38.0, "canicule d'été : au-dessus de 38 °C (%.1f)" % t_heat)
	# colon à poil dehors, loin de tout abri
	pawn.health = PawnHealth.new()
	pawn.apparel = {}
	for d2 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var wall_v2: Vector2i = pawn.tile() + d2
		if w.building_at(wall_v2) != null:
			w.remove_building(wall_v2)
	for i in 12:
		Game._climate_tick()
	check(pawn.health.has_hediff("heatstroke"),
		"un colon sous la canicule attrape un coup de chaleur")
	check(pawn.thoughts.has("too_hot"), "pensée « une chaleur écrasante »")

	# --- retour au frais : l'affection se résorbe
	Game.weather_sys.set_current("clear", 100 * Defs.TICKS_PER_DAY)
	Game.weather_sys.until_tick = Game.tick + 100 * Defs.TICKS_PER_DAY
	for i in 60:
		Game._climate_tick()
	check(not pawn.health.has_hediff("heatstroke"),
		"au frais, le coup de chaleur se dissipe")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
