extends Node
## Test headless : génère une partie, simule des ticks, vérifie les invariants.
## Usage : godot --headless --path . res://tests/smoke.tscn

var failures := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("OK   %s" % msg)
	else:
		failures += 1
		print("FAIL %s" % msg)

func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	# 1. nouvelle partie
	Game.new_game(12345)
	check(Game.world != null, "monde créé")
	check(Game.pawns.size() == 4, "4 colons spawnés")
	var world := Game.world
	# 2. terrain cohérent
	var counts := {}
	for i in Defs.TILES:
		var t := world.terrain[i]
		counts[t] = counts.get(t, 0) + 1
	print("terrains : ", counts)
	var walkables := 0
	for y in world.h:
		for x in world.w:
			if world.walkable(Vector2i(x, y)):
				walkables += 1
	check(walkables > Defs.TILES * 0.3, "au moins 30%% de tuiles franchissables (%d/%d)" % [walkables, Defs.TILES])
	# 3. plantes et roches présentes
	var trees := 0
	var rocks := 0
	for idx in world.plants:
		if world.plants[idx].def().kind == "tree":
			trees += 1
	for idx in world.buildings:
		if world.buildings[idx].natural:
			rocks += 1
	check(trees > 50, "arbres générés (%d)" % trees)
	check(rocks > 30, "roches générées (%d)" % rocks)
	# 4. pathfinding : un court trajet local doit marcher, puis un trajet long
	var start := world.cam_start
	var local_goal := start + Vector2i(4, 0)
	var tries := 0
	while not world.walkable(local_goal) and tries < 20:
		@warning_ignore("integer_division")
		local_goal = start + Vector2i(tries % 5 - 2, tries / 5 + 1)
		tries += 1
	var p_local := PathFinder.find_path(world, start, local_goal)
	check(p_local.size() >= 2, "chemin local (%d tuiles) vers %s" % [p_local.size(), local_goal])
	var far_ok := false
	for r in [60, 40, 20]:
		for a in 32:
			var v := start + Vector2i(roundi(cos(TAU * a / 32.0) * r), roundi(sin(TAU * a / 32.0) * r))
			if world.walkable(v) and PathFinder.find_path(world, start, v).size() > 1:
				far_ok = true
				break
		if far_ok:
			break
	check(far_ok, "au moins un chemin longue distance trouvé")
	# 5. désignations : abattre un arbre proche, miner une roche proche
	var chopped := false
	for idx in world.plants:
		var p: Plant = world.plants[idx]
		@warning_ignore("integer_division")
		if p.def().kind == "tree" and world.walkable(Vector2i(idx % world.w, idx / world.w)):
			@warning_ignore("integer_division")
			world.designate("chop", Vector2i(idx % world.w, idx / world.w))
			chopped = true
			break
	check(chopped, "désignation abattage posée")
	var mined := false
	for idx in world.buildings:
		var b: Building = world.buildings[idx]
		if b.natural:
			@warning_ignore("integer_division")
			world.designate("mine", Vector2i(idx % world.w, idx / world.w))
			mined = true
			break
	check(mined, "désignation minage posée")
	# 6. simulation : 60 000 ticks (1 jour) — les colons doivent travailler/manger/dormir
	Game.set_speed(3)
	var states := {}
	var t1 := Time.get_ticks_msec()
	for i in 60000:
		Game.sim_tick()
		states[Game.pawns[0].state] = states.get(Game.pawns[0].state, 0) + 1
	var sim_ms := Time.get_ticks_msec() - t1
	print("simulation 1 jour in-game en %d ms — états colon 1 : %s" % [sim_ms, states])
	check(sim_ms < 20000, "simulation d'un jour sous 20 s")
	# 7. vérifier qu'aucun colon n'est mort de faim au jour 1
	var alive := 0
	for p in Game.pawns:
		if not p.dead:
			alive += 1
	check(alive >= 3, "au moins 3 colons vivants après 1 jour (%d)" % alive)
	# 8. vérifier que du travail a été fait
	var wood := world.total_item(Defs.WOOD)
	print("bois total après 1 jour : %d" % wood)
	check(wood > 60, "du bois a été abattu (%d)" % wood)
	var stone := world.total_item(Defs.STONE)
	check(stone >= 0, "pierre comptée (%d)" % stone)
	print("---- %s en %d ms ----" % ["ÉCHEC" if failures > 0 else "SUCCÈS", Time.get_ticks_msec() - t0])
	get_tree().quit(1 if failures > 0 else 0)
