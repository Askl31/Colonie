extends Node
## Test des menaces avancées (vague 7) : sapeurs (explosifs), tireurs d'élite,
## siège au mortier, pods de largage, mécanoïdes, sauvegarde v10.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			var v := start + Vector2i(dx, dy)
			if w.building_at(v) != null:
				w.remove_building(v)

	# --- 1. Sapeur : pose une charge sur un mur bloquant et le fait sauter
	var wall_t := start + Vector2i(3, 0)
	w.add_building(wall_t, Defs.B_WALL_WOOD, false)
	Game.start_raid(2, "sappers")
	var sapper: Raider = null
	for r: Raider in Game.raiders:
		if r.role == "sappers" and r.explosives > 0:
			sapper = r
			break
	check(sapper != null and sapper.explosives >= 1, "sapeur généré avec explosifs")
	if sapper != null:
		sapper.pos = Vector2(wall_t.x + 1.5, wall_t.y + 0.5)
		sapper.breach_tile = wall_t
		sapper.attack_cd = 1
		var exp0 := sapper.explosives
		Game.sim_tick_for(120)
		check(sapper.explosives < exp0 and w.building_at(wall_t) == null,
			"sapeur a fait exploser le mur (explosifs %d → %d)" % [exp0, sapper.explosives])
	for r: Raider in Game.raiders.duplicate():
		r.die(false)

	# --- 2. Tireurs d'élite : tire à distance sans mêlée
	for p: Pawn in Game.pawns:
		p.drafted = true
	var target_p: Pawn = Game.pawns[0]
	target_p.pos = Vector2(start.x + 0.5, start.y + 0.5)
	# le tireur re-cible le colon le plus proche : on mesure les dégâts sur
	# toute la colonie et on s'arrête au premier impact (les colons mobilisés
	# tiennent leur poste au lieu de charger, ils ne doivent pas tous mourir ici)
	var colony_hp := func() -> float:
		var s := 0.0
		for p: Pawn in Game.pawns:
			s += p.hp
		return s
	var hp0: float = colony_hp.call()
	Game.start_raid(2, "snipers")
	var sniper: Raider = Game.raiders[0]
	check(not sniper.weapon.is_empty(), "tireur équipé d'une arme à distance (%s)" % sniper.weapon)
	sniper.weapon = Defs.W_SNIPER
	sniper.pos = Vector2(start.x + 12.5, start.y + 0.5)
	sniper.shoot_cd = 1
	sniper.target = target_p
	for i in 25:
		if colony_hp.call() < hp0:
			break
		sniper.shoot_cd = 1
		Game.sim_tick_for(30)
	var hp1: float = colony_hp.call()
	check(hp1 < hp0, "tireur d'élite inflige des dégâts à distance (%.1f → %.1f)" % [hp0, hp1])
	for r: Raider in Game.raiders.duplicate():
		r.die(false)

	# --- 3. Siège au mortier : bombarde la base avant d'attaquer
	var s_wall := start + Vector2i(0, 2)
	w.add_building(s_wall, Defs.B_WALL_STONE, false)
	Game.start_raid(2, "siege")
	var sieger: Raider = Game.raiders[0]
	check(sieger.role == "siege" and sieger.siege_until > Game.tick, "siège initialisé")
	sieger.mortar_cd = Game.tick + 10
	Game.sim_tick_for(30)
	check(sieger.mortar_cd > Game.tick + 100, "mortier de siège a tiré une salve")
	for r: Raider in Game.raiders.duplicate():
		r.die(false)

	# --- 4. Pods de largage : spawn près du camp
	Game.start_raid(2, "drop_pods")
	check(Game.raiders.size() == 2 and Game.raiders[0].pos.distance_to(Vector2(start)) <= 18.0,
		"pods de largage atterrissent près de la base")
	for r: Raider in Game.raiders.duplicate():
		r.die(false)

	# --- 5. Mécanoïdes : vaisseau, immunité reddition, butin acier
	var mspot := Game.start_mech_ship(start + Vector2i(-8, 0), 2)
	check(mspot != Vector2i(-1, -1) and Game.raiders.size() == 2, "vaisseau mécanoïde spawné")
	var scyther: Raider = Game.raiders[0]
	var lancer: Raider = Game.raiders[1]
	check(scyther.mech and lancer.mech, "mécanoïdes faucheur et lancier créés")
	scyther.take_damage(scyther.max_hp() * 0.85, target_p)
	check(not scyther.surrendered and not scyther.fleeing,
		"mécanoïde ne se rend pas et ne fuit pas")
	var steel0 := w.total_item(Defs.STEEL)
	scyther.die(true)
	check(w.total_item(Defs.STEEL) > steel0, "mécanoïde détruit laisse de l'acier")

	# --- 6. Sauvegarde / chargement v10 (lancier + rôle + arme)
	var path := "user://test_raid_types_v10.save"
	check(SaveLoad.save_game(path, "Test v10"), "sauvegarde v10 écrite")
	check(SaveLoad.load_game(path), "chargement v10 OK")
	check(Game.raiders.size() == 1 and Game.raiders[0].mech and Game.raiders[0].mech_type == "lancer",
		"mécanoïde lancier restauré après load v10")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
