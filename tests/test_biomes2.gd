extends Node
## Biomes ajoutés (taïga, marécage, savane, glacier) et flore par biome :
## carte jouable (camp dégagé, bois à portée), flore connue, sauvegarde.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	for bid in Defs.BIOMES:
		for sd in [3, 77, 2024]:
			Game.new_game(sd, bid)
			var w := Game.world
			var cs := w.cam_start
			var water := 0
			var trees_near := 0
			var unknown := 0
			for idx in w.plants:
				var p: Plant = w.plants[idx]
				if not Defs.PLANTS.has(p.def_id):
					unknown += 1
				elif p.def().kind == "tree" and w.xy(idx).distance_to(cs) < 40.0:
					trees_near += 1
			for dy in range(-5, 6):
				for dx in range(-5, 6):
					if w.t_at(cs + Vector2i(dx, dy)) == Defs.WATER:
						water += 1
			check(water == 0 and w.walkable(cs), "%s/%d : camp dégagé et praticable" % [bid, sd])
			check(trees_near >= 8, "%s/%d : bois à portée (%d arbres)" % [bid, sd, trees_near])
			check(unknown == 0, "%s/%d : toute la flore est définie" % [bid, sd])
	# nouvelles essences : bois, sauvegarde/chargement
	for pid in ["pine", "spruce", "palm", "acacia", "willow", "cypress", "bamboo", "dead_tree"]:
		check(Defs.PLANTS[pid].kind == "tree" and Defs.PLANTS[pid].yield.has(Defs.WOOD), "%s : arbre à bois" % pid)
	Game.new_game(5, "swamp")
	var v := Game.world.cam_start + Vector2i(3, 3)
	Game.world.remove_plant(v)
	Game.world.add_plant(v, "cypress", 0.9)
	check(SaveLoad.save_game("user://_t_biomes2.json", "t"), "sauvegarde marécage")
	Game.new_game(6, "temperate")
	check(SaveLoad.load_game("user://_t_biomes2.json"), "chargement marécage")
	check(Game.biome == "swamp", "biome marécage restauré")
	var pl: Plant = Game.world.plant_at(v)
	check(pl != null and pl.def_id == "cypress", "cyprès restauré")
	DirAccess.remove_absolute("user://_t_biomes2.json")
	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC (%d)" % failures))
	get_tree().quit(1 if failures > 0 else 0)
