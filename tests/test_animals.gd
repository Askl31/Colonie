extends Node
## Test des animaux avancés (vague 6) : apprivoisement, production (lait/laine/œufs),
## dressage & garde, reproduction, prédation, enclos/clôtures, restrictions de zones,
## achat caravane, sauvegarde v9.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start

	# dégager une aire sûre pour les animaux et colons
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var v := start + Vector2i(dx, dy)
			if w.building_at(v) != null:
				w.remove_building(v)

	# --- 1. Apprivoisement d'un cerf
	var p0: Pawn = Game.pawns[0]
	p0.priorities[Defs.WORK_ANIMALS] = 1
	p0.skills[Defs.SK_ANIMALS] = {"lv": 14, "xp": 0.0, "passion": 1}
	w.add_item(start + Vector2i(1, 0), Defs.RICE, 40)
	var deer := Game.spawn_animal("deer", start + Vector2i(2, 1))
	deer.tame_flag = true
	for i in 45:
		if deer.tamed:
			break
		# garder le cerf à portée de test si errant
		if deer.pos.distance_to(Vector2(start)) > 8.0:
			deer.pos = Vector2(start.x + 2.5, start.y + 1.5)
		Game.sim_tick_for(500)
	check(deer.tamed and deer.tame_progress >= 100.0,
		"cerf apprivoisé par le dresseur (progrès %.0f)" % deer.tame_progress)
	check(not deer.aname.is_empty(), "nom attribué à l'animal apprivoisé (%s)" % deer.aname)

	# --- 2. Production animale (vache → lait, mouton → laine, poule → œufs)
	var cow := Game.spawn_animal("cow", start + Vector2i(-2, 1))
	cow.tamed = true
	cow.product_cd = Game.tick + 10
	var sheep := Game.spawn_animal("sheep", start + Vector2i(-2, 2))
	sheep.tamed = true
	sheep.product_cd = Game.tick + 10
	var hen := Game.spawn_animal("chicken", start + Vector2i(-1, 2))
	hen.tamed = true
	hen.product_cd = Game.tick + 10
	Game.sim_tick_for(120)
	check(int(cow.product_ready.get(Defs.MILK, 0)) > 0, "vache produit du lait prêt à traire")
	check(int(sheep.product_ready.get(Defs.WOOL, 0)) > 0, "mouton produit de la laine prête à tondre")
	check(int(hen.product_ready.get(Defs.EGG, 0)) > 0, "poule pond des œufs")
	for i in 20:
		if w.total_item(Defs.MILK) > 0 and w.total_item(Defs.WOOL) > 0 and w.total_item(Defs.EGG) > 0:
			break
		Game.sim_tick_for(300)
	check(w.total_item(Defs.MILK) > 0, "lait collecté au sol (%d)" % w.total_item(Defs.MILK))
	check(w.total_item(Defs.WOOL) > 0, "laine tondue au sol (%d)" % w.total_item(Defs.WOOL))
	check(w.total_item(Defs.EGG) > 0, "œufs ramassés au sol (%d)" % w.total_item(Defs.EGG))

	# --- 3. Reproduction : 2 lapins adultes apprivoisés → portée de bébés
	var r1 := Game.spawn_animal("rabbit", start + Vector2i(0, -2))
	r1.tamed = true
	var r2 := Game.spawn_animal("rabbit", start + Vector2i(1, -2))
	r2.tamed = true
	var count_before := Game.animals.size()
	r1.pregnant_until = Game.tick + 100
	Game.sim_tick_for(150)
	var babies := 0
	for a: Animal in Game.animals:
		if not a.dead and a.def_id == "rabbit" and a.baby and a.tamed:
			babies += 1
	check(Game.animals.size() > count_before and babies >= 1,
		"reproduction : naissance de %d lapereau(x) apprivoisé(s)" % babies)

	# --- 4. Prédation & chien de garde
	var wolf := Game.spawn_animal("wolf", start + Vector2i(5, 0))
	wolf.food = 10.0   # affamé → chasse
	var prey_rab := Game.spawn_animal("rabbit", start + Vector2i(6, 0))
	var prey_hp0 := prey_rab.hp
	for i in 12:
		if prey_rab.dead or prey_rab.hp < prey_hp0:
			break
		Game.sim_tick_for(150)
	check(prey_rab.dead or prey_rab.hp < prey_hp0,
		"prédation : le loup affamé attaque sa proie")
	wolf.die()
	if not prey_rab.dead:
		prey_rab.die()

	var dog := Game.spawn_animal("dog", start + Vector2i(-3, 0))
	dog.tamed = true
	dog.train_flags["guard"] = 100.0
	var rdr := Raider.new()
	rdr.id = Game.raider_seq
	Game.raider_seq += 1
	rdr.pos = Vector2(start.x - 4.5, start.y + 0.5)
	rdr.spawn_edge = start + Vector2i(-10, 0)
	rdr.died.connect(Game._on_raider_died)
	Game.add_child(rdr)
	Game.raiders.append(rdr)
	var rdr_hp0 := rdr.hp
	for i in 15:
		if rdr.dead or rdr.hp < rdr_hp0:
			break
		Game.sim_tick_for(120)
	check(rdr.dead or rdr.hp < rdr_hp0, "chien dressé « garde » attaque un pillard proche")
	if not rdr.dead:
		rdr.die(false)

	# --- 5. Enclos & clôtures
	var fence_t := start + Vector2i(0, 5)
	var gate_t := start + Vector2i(1, 5)
	w.add_building(fence_t, Defs.B_FENCE, false)
	w.add_building(gate_t, Defs.B_FENCE_GATE, false)
	check(not w.walkable(fence_t), "clôture bloque le passage")
	check(w.walkable(gate_t), "porte de clôture franchissable")
	var pen_rect := Rect2i(start + Vector2i(-4, -4), Vector2i(5, 5))
	w.add_pen_zone(pen_rect)
	check(w.pen_zone_at(start + Vector2i(-2, -2)).has_area(), "enclos enregistré sur la carte")

	# --- 6. Restrictions de zones par colon
	var p1: Pawn = Game.pawns[1]
	p1.cancel_job()
	p1.priorities = {Defs.WORK_MINE: 1}
	for wk in Defs.WORK_ORDER:
		if wk != Defs.WORK_MINE:
			p1.priorities[wk] = 4
	var far_rock := start + Vector2i(14, 0)
	w.remove_building(far_rock)
	w.add_building(far_rock, Defs.ROCK, false, true)
	w.designate("mine", far_rock)
	p1.allowed_zones = [Rect2i(start + Vector2i(-3, -3), Vector2i(6, 6))]
	check(Game.jobs.find_job_for(p1, Defs.WORK_MINE).is_empty(),
		"restrictions : colon ignore un chantier hors de sa zone autorisée")
	p1.allowed_zones.append(Rect2i(far_rock - Vector2i(1, 1), Vector2i(3, 3)))
	check(not Game.jobs.find_job_for(p1, Defs.WORK_MINE).is_empty(),
		"restrictions : colon prend le chantier dans sa zone autorisée")
	p1.allowed_zones.clear()

	# --- 7. Achat de bétail à une caravane
	Game.spawn_caravan()
	var cv: Caravan = Game.caravans[0]
	cv.pos = Vector2(start.x + 2.5, start.y + 2.5)
	cv.state = "trade"
	cv.trade_until = Game.tick + 10000
	Game.add_silver(500)
	if not cv.animals.is_empty():
		var bought := Game.buy_animal_from_caravan(cv, 0)
		check(bought != null and bought.tamed, "animal acheté à la caravane et apprivoisé")

	# --- 8. Sauvegarde / chargement v9
	dog.train_flags["obey"] = 42.0
	p1.allowed_zones = [Rect2i(start, Vector2i(4, 4))]
	var path := "user://test_animals_v9.save"
	check(SaveLoad.save_game(path, "Test animaux v9"), "sauvegarde v9 écrite")
	check(SaveLoad.load_game(path), "chargement v9 OK")
	check(Game.world.pen_zones.size() >= 1, "enclos restaurés après load v9")
	check(Game.pawns[1].allowed_zones.size() == 1, "restrictions de zones restaurées")
	var found_dog := false
	for a: Animal in Game.animals:
		if a.def_id == "dog" and a.tamed and absf(a.train_level("obey") - 42.0) < 0.1:
			found_dog = true
	check(found_dog, "animal apprivoisé et dressage restaurés")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
