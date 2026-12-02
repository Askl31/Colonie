extends Node
## Test météo (vague 4) : transitions saisonnières, effets de déplacement et
## température, pluie qui éteint, foudre qui allume, portée de vue (brouillard),
## sérialisation v7.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(42)
	var w := Game.world
	check(Game.weather_sys != null, "système météo créé")
	check(Game.weather_sys.current == "clear", "ciel dégagé au départ")
	check(Game.season_name() == "Printemps", "saison de départ : printemps")

	# --- saison dérivée du jour (jour 16 → été, jour 46 → hiver)
	Game.tick = 15 * Defs.TICKS_PER_DAY
	check(Game.season() == 1 and Game.season_name() == "Été",
		"jour 16 : été (index %d)" % Game.season())
	Game.tick = 45 * Defs.TICKS_PER_DAY
	check(Game.season() == 3 and Game.season_name() == "Hiver",
		"jour 46 : hiver (index %d)" % Game.season())

	# --- effets de la pluie : déplacement ralenti, température abaissée
	var pawn: Pawn = Game.pawns[0]
	var speed_clear: float = pawn.move_speed()
	Game.weather_sys.set_current("rain", 60000)
	check(Game.weather_sys.move_mult() == 0.9, "pluie : vitesse x0.9")
	check(is_equal_approx(pawn.move_speed(), speed_clear * 0.9),
		"le colon se déplace ralenti sous la pluie")
	check(Game.weather_sys.temp_offset() == -3.0, "pluie : -3 °C")
	check(Game.weather_sys.is_raining(), "il pleut effectivement")

	# --- brouillard : vision limitée
	Game.weather_sys.set_current("fog", 60000)
	check(Game.weather_sys.vision_limit() == 12.0, "brouillard : vision 12 tuiles")
	Game.weather_sys.set_current("clear", 60000)
	check(Game.weather_sys.vision_limit() <= 0.0, "ciel dégagé : vision illimitée")

	# --- la pluie éteint les incendies
	var v := w.cam_start + Vector2i(8, 8)
	if not w.walkable(v):
		v = w.free_adjacent(v)
	w.add_plant(v, Defs.P_OAK, 1.0)
	check(w.ignite(v, 3600), "un feu prend sur un arbre")
	Game.weather_sys.set_current("rain", 600000)
	for i in 200:
		Game.weather_sys.tick()
		if not w.fire_at(v):
			break
	check(not w.fire_at(v), "la pluie a éteint l'incendie")

	# --- la foudre d'orage allume un feu (déclenchement forcé)
	var fires_before: int = w.fires.size()
	Game.weather_sys._lightning_or_drought(true)
	check(w.fires.size() == fires_before + 1, "la foudre a allumé un incendie")
	check(Game.weather_sys.lightning_flash >= 0, "l'éclair est enregistré (rendu)")
	for idx in w.fires.keys():
		w.extinguish(w.xy(idx))

	# --- transition pondérée par biome et saison (identifiants valides)
	Game.tick = 45 * Defs.TICKS_PER_DAY   # hiver tempéré : neige probable
	Game.weather_sys.until_tick = 0
	Game.weather_sys.next_check = 0
	Game.weather_sys.tick()
	check(Defs.WEATHERS.has(Game.weather_sys.current),
		"météo tirée valide : %s" % Game.weather_sys.current)

	# --- l'orage / canicule sont bien dans les poids d'hiver/été
	var wts: Array = []
	for s in Defs.BIOMES[Defs.BIOME_TEMPERATE].weather:
		for k in s:
			if not wts.has(k):
				wts.append(k)
	check(wts.has("snow") and wts.has("cold_snap") and wts.has("storm")
		and wts.has("heat_wave"), "les 7 météos sont pondérées sur l'année")

	# --- sérialisation v7 (biome + météo)
	Game.weather_sys.set_current("snow", 12345)
	var path := "user://test_weather_v7.save"
	check(SaveLoad.save_game(path, "Test météo v7"), "sauvegarde v7 écrite")
	check(SaveLoad.load_game(path), "chargement de la sauvegarde v7")
	check(Game.biome == Defs.BIOME_TEMPERATE, "biome conservé au chargement")
	check(Game.weather_sys.current == "snow", "météo conservée au chargement (%s)"
		% Game.weather_sys.current)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
