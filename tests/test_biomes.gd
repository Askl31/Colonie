extends Node
## Test biomes (vague 4) : la génération module terrains, végétation, roches,
## faune et températures selon le biome choisi.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func count_terrain(w: GWorld, t: int) -> int:
	var n := 0
	for i in Defs.TILES:
		if w.terrain[i] == t:
			n += 1
	return n

func count_trees(w: GWorld) -> int:
	var n := 0
	for idx in w.plants:
		if w.plants[idx].def().kind == "tree":
			n += 1
	return n

func _ready() -> void:
	# --- désert : sable dominant, arbres rares, faune clairsemée
	Game.new_game(7, "desert")
	check(Game.biome == "desert", "biome désert sélectionné")
	var w := Game.world
	var sand := count_terrain(w, Defs.SAND)
	var trees_d := count_trees(w)
	var water := count_terrain(w, Defs.WATER)
	print("désert : sable=%d arbres=%d eau=%d" % [sand, trees_d, water])
	check(sand > 6000, "désert : sable dominant (%d tuiles)" % sand)
	check(trees_d < 400, "désert : végétation rare (%d arbres)" % trees_d)
	check(Game.animals.size() <= 12, "désert : faune clairsemée (%d)" % Game.animals.size())
	# jour 25 à 14 h (été = jours 16-30 ; le calendrier démarre à 6 h)
	Game.tick = 24 * Defs.TICKS_PER_DAY + 8 * Defs.TICKS_PER_HOUR
	Game.weather_sys.set_current("clear", 10 * Defs.TICKS_PER_DAY)
	Game.weather_sys.until_tick = Game.tick + 10 * Defs.TICKS_PER_DAY
	var t_desert: float = Game.ambient_temp()
	check(t_desert > 30.0, "désert en été : torride (%.1f °C)" % t_desert)

	# --- toundra : froid polaire, peu d'arbres
	Game.new_game(7, "tundra")
	w = Game.world
	var trees_t := count_trees(w)
	print("toundra : arbres=%d" % trees_t)
	check(trees_t < 500, "toundra : arbres épars (%d)" % trees_t)
	check(Game.animals.size() <= 10, "toundra : faune rare (%d)" % Game.animals.size())
	Game.tick = 46 * Defs.TICKS_PER_DAY + 8 * Defs.TICKS_PER_HOUR
	Game.weather_sys.set_current("clear", 10 * Defs.TICKS_PER_DAY)
	Game.weather_sys.until_tick = Game.tick + 10 * Defs.TICKS_PER_DAY
	var t_tundra: float = Game.ambient_temp()
	check(t_tundra < -10.0, "toundra en hiver : glacial (%.1f °C)" % t_tundra)

	# --- jungle : végétation exubérante, terre riche abondante
	Game.new_game(7, "jungle")
	w = Game.world
	var trees_j := count_trees(w)
	var rich := count_terrain(w, Defs.RICH)
	print("jungle : arbres=%d riche=%d" % [trees_j, rich])
	check(trees_j > 1500, "jungle : forêt dense (%d arbres)" % trees_j)
	check(rich > 200, "jungle : sols fertiles (%d tuiles riches)" % rich)
	check(Game.animals.size() >= 24, "jungle : faune abondante (%d)" % Game.animals.size())

	# --- tempéré (référence) : équilibre
	Game.new_game(7, "temperate")
	w = Game.world
	var trees_c := count_trees(w)
	check(trees_c > 500 and trees_c < 3500, "forêt tempérée équilibrée (%d arbres)" % trees_c)

	# --- déterminisme : même graine → même monde
	Game.new_game(7, "desert")
	var sand2 := count_terrain(Game.world, Defs.SAND)
	var trees_d2 := count_trees(Game.world)
	Game.new_game(7, "desert")
	var sand3 := count_terrain(Game.world, Defs.SAND)
	var trees_d3 := count_trees(Game.world)
	check(sand2 == sand3 and trees_d2 == trees_d3,
		"génération déterministe par biome (sable %d/%d)" % [sand2, sand3])

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
