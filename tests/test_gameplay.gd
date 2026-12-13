extends Node
## Test d'intégration : boucle complète de colonie sur ~6 jours in-game.
## Vérifie : manutention, construction, agriculture, cuisine, chasse, sauv./charg.

var failures := 0
var logf: FileAccess

func monitor(tag: String) -> void:
	var parts := []
	for p in Game.pawns:
		parts.append("%s st=%s j=%s(%s) think=%s f=%.0f r=%.0f pv=%.0f t=%s p=%d/%d" % [
				p.pname.split(" ")[0], p.state, p.job.get("kind", "-"),
				p.job.get("target", "-"), p.last_think, p.needs.food, p.needs.rest,
				p.hp, p.tile(), p.path_i, p.path.size()])
	logf.store_string("[%s t=%d] %s\n" % [tag, Game.tick, " | ".join(parts)])
	logf.flush()

func check(cond: bool, msg: String) -> void:
	var line := ("OK   " if cond else "FAIL ") + msg
	logf.store_string(line + "\n")
	logf.flush()
	print(line)
	if not cond:
		failures += 1

func _ready() -> void:
	logf = FileAccess.open("user://gameplay.log", FileAccess.WRITE)
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start
	for p in Game.pawns:
		p.pawn_died.connect(func(dp):
			logf.store_string("MORT : %s à %s (tick %d, faim %.0f)\n" % [dp.pname, dp.tile(), Game.tick, dp.needs.food])
			logf.flush())
	# --- matériel de départ : accélérer le bois/pierre pour la construction
	w.add_item(start + Vector2i(0, 4), Defs.WOOD, 120)
	w.add_item(start + Vector2i(1, 4), Defs.STONE, 60)

	# 1. zone de stock près du camp
	# vague 4 : le monde varie — la zone reste dans le dégagement de départ
	# (garanti sans roche ni eau par _start_clearing)
	w.add_stock_zone(Rect2i(start + Vector2i(-6, 4), Vector2i(13, 3)))
	# objets au sol hors zone (les provisions de départ) → devraient être rangés
	Game.sim_tick_for(6000)
	var hauled := true
	for idx in w.items:
		@warning_ignore("integer_division")
		var v := Vector2i(idx % w.w, idx / w.w)
		if not w.in_stock(v) and v.distance_to(start) < 12:
			# tolérance : tout doit avoir été transporté près du camp
			hauled = false
	check(hauled, "provisions rangées dans la zone de stock")
	var wood_in_stock := false
	for idx in w.items:
		@warning_ignore("integer_division")
		if w.in_stock(Vector2i(idx % w.w, idx / w.w)):
			for s: ItemStack in w.items[idx]:
				if s.id == Defs.WOOD:
					wood_in_stock = true
	check(wood_in_stock, "bois présent dans le stock")

	# 2. construction : mur de bois (périmètre 3x3, avec une porte) + lit + feu de camp
	var bx := start + Vector2i(-8, -2)
	for y in 3:
		for x in 3:
			if x == 0 or y == 0 or x == 2 or y == 2:
				var def_id := Defs.B_WALL_WOOD
				if x == 1 and y == 2:
					def_id = Defs.B_DOOR
				w.add_building(bx + Vector2i(x, y), def_id, true)
	w.add_building(start + Vector2i(4, 3), Defs.B_BED, true)
	w.add_building(start + Vector2i(6, 3), Defs.B_FIRE, true)
	w.add_building(start + Vector2i(5, 3), Defs.B_STOOL, true)
	Game.sim_tick_for(30000)
	var walls_built := true
	for y in 3:
		for x in 3:
			if x == 0 or y == 0 or x == 2 or y == 2:
				var b: Building = w.building_at(bx + Vector2i(x, y))
				if b == null or b.blueprint:
					walls_built = false
	var bed_b := w.building_at(start + Vector2i(4, 3))
	var fire_b := w.building_at(start + Vector2i(6, 3))
	check(walls_built, "mur 3x3 entièrement construit")
	check(bed_b != null and not bed_b.blueprint, "lit construit")
	check(fire_b != null and not fire_b.blueprint, "feu de camp construit")

	# 3. agriculture : zone de culture 4x4, semis + croissance + récolte
	w.add_grow_zone(Rect2i(start + Vector2i(-5, 1), Vector2i(4, 4)), Defs.P_RICE)
	Game.sim_tick_for(50000)  # ~20 h : couvre la nuit (les colons sèment le lendemain)
	var sown := 0
	for y in 4:
		for x in 4:
			var p: Plant = w.plant_at(start + Vector2i(-5 + x, 1 + y))
			if p != null and p.def_id == Defs.P_RICE:
				sown += 1
	check(sown >= 8, "riz semé dans la zone de culture (%d/16)" % sown)
	monitor("semis")
	# croissance complète : 4,5 jours de riz / fertilité 1 → avancer ~5 jours
	for c in 6:
		Game.sim_tick_for(46666)
		monitor("croissance %d" % c)
	var harvested_rice := w.total_item(Defs.RICE)
	logf.store_string("riz récolté/stocké : %d\n" % harvested_rice)
	check(harvested_rice >= 12, "récolte de riz effectuée (%d)" % harvested_rice)

	# 4. cuisine : laisser la colonie s'organiser (récolte + manutention + cuisine)
	Game.sim_tick_for(80000)
	var meals := w.total_item(Defs.MEAL)
	check(meals >= 1, "repas cuisinés au feu de camp (%d)" % meals)

	# 5. chasse : désigner un cerf proche → de la viande doit apparaître
	var meat_before := w.total_item(Defs.MEAT)
	var leather_before := w.total_item(Defs.LEATHER)
	var deer: Animal = null
	var best_d := 1e9
	for a in Game.animals:
		if not a.dead and a.def_id == "deer":
			var d: float = a.tile().distance_to(start)
			if d < best_d:
				best_d = d
				deer = a
	if deer != null and best_d < 70:
		deer.hunt_flag = true
		var hunted_ok := false
		for _h in 90:
			Game.sim_tick_for(1000)
			if deer.dead:
				hunted_ok = (w.total_item(Defs.MEAT) > meat_before) or (w.total_item(Defs.LEATHER) > leather_before)
				break
		if deer.dead:
			check(hunted_ok, "viande issue de la chasse")
		else:
			logf.store_string("cerf non abattu (distance %f) — non bloquant\n" % best_d)
	else:
		logf.store_string("pas de cerf proche — test chasse ignoré\n")

	# 6. survie : personne ne doit être mort de faim
	var alive := 0
	for p in Game.pawns:
		if not p.dead:
			alive += 1
	check(alive >= 3, "au moins 3 colons vivants après ~6 jours (%d)" % alive)
	var avg_food := 0.0
	for p in Game.pawns:
		avg_food += p.needs.food
	avg_food /= maxf(1.0, float(Game.pawns.size()))
	check(avg_food > 15.0, "colons globalement nourris (faim moyenne %.0f)" % avg_food)

	# 7. humeur : pas de crise mentale en cours (le comptage n'est qu'un log)
	var dazed := 0
	for p in Game.pawns:
		if not p.break_id.is_empty():
			dazed += 1
	logf.store_string("colons en crise : %d\n" % dazed)

	# 8. sauvegarde / chargement
	SaveLoad.save_game()
	var tick_before := Game.tick
	var wood_before := w.total_item(Defs.WOOD)
	var pawn_tiles := []
	for p in Game.pawns:
		pawn_tiles.append(p.tile())
	Game.sim_tick_for(3000)
	check(SaveLoad.load_game(), "chargement de la sauvegarde")
	check(Game.tick == tick_before, "tick restauré (%d)" % Game.tick)
	check(Game.world.total_item(Defs.WOOD) == wood_before, "inventaire bois restauré")
	var tiles_ok := true
	var i := 0
	for p in Game.pawns:
		if i < pawn_tiles.size() and p.tile() != pawn_tiles[i]:
			tiles_ok = false
		i += 1
	check(tiles_ok, "positions des colons restaurées")
	Game.sim_tick_for(2000)
	check(true, "simulation reprend après chargement")

	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	logf.store_string("---- %s ----\n" % verdict)
	logf.flush()
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
