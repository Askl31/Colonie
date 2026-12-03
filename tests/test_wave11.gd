extends Node
## Test de la vague 11 : sols construisibles (chantier, coût, cultures),
## saleté + métier Nettoyage, salles (rôles & statistiques), besoins
## d'environnement (confort/beauté/extérieur/espace), sauvegarde v14.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func clear_area(w: GWorld, center: Vector2i, radius: int) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var v := center + Vector2i(dx, dy)
			if w.building_at(v) != null:
				w.remove_building(v)
			if w.plant_at(v) != null:
				w.remove_plant(v)

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start
	clear_area(w, start, 10)
	var p0: Pawn = Game.pawns[0]

	# --- 1. Sol : chantier -> livraison -> construction
	var st := start + Vector2i(3, 3)
	w.set_floor_plan(st, Defs.FLOOR_WOOD)
	check(w.floor_plan_at(st).get("floor_id", -1) == Defs.FLOOR_WOOD, "chantier de sol posé")
	w.add_item(st, Defs.WOOD, 8)
	p0.cancel_job()
	p0.pos = Vector2(st.x + 0.5, st.y + 0.5)
	var built := false
	for i in 60:
		Game.sim_tick_for(120)
		if w.floor_at(st) == Defs.FLOOR_WOOD:
			built = true
			break
	check(built, "sol en bois bâti par un colon (livraison + chantier)")
	check(w.floor_plan_at(st).is_empty(), "chantier de sol supprimé une fois bâti")
	check(w.move_cost(st) < w.move_cost(start + Vector2i(6, 6)),
		"le sol bois accélère le déplacement")
	check(not w.can_plant_at(st), "un sol artificiel bloque les cultures")

	# --- 2. Démolition de sol (remboursement partiel)
	var wood_before := w.total_item(Defs.WOOD)
	w.designate("deconstruct", st)
	var removed := false
	for i in 60:
		Game.sim_tick_for(120)
		if w.floor_at(st) == Defs.FLOOR_NONE:
			removed = true
			break
	check(removed, "sol démoli (désignation de démolition)")
	check(w.total_item(Defs.WOOD) > wood_before, "la démolition rembourse des matériaux")

	# --- 3. Saleté & métier Nettoyage
	var vt := start + Vector2i(4, 4)
	w.add_filth(vt, Defs.FILTH_BLOOD)
	check(not w.filth_at(vt).is_empty(), "sang déposé sur une tuile")
	check(w.cleanliness_of_tile(vt) < 1.0, "la propreté de la tuile baisse")
	p0.cancel_job()
	p0.pos = Vector2(vt.x + 0.5, vt.y + 0.5)
	Game.tick += 200   # débloque le throttle de scan du nettoyage
	var jc: Dictionary = Game.jobs.find_job_for(p0, Defs.WORK_CLEAN)
	check(not jc.is_empty() and jc.get("kind", "") == "clean",
		"job de nettoyage trouvé par le cerveau")
	w.unreserve("clean_%d" % w.idx_of(vt))   # libère la cible réservée par le test
	var cleaned := false
	for i in 60:
		Game.sim_tick_for(120)
		if w.filth_at(vt).is_empty():
			cleaned = true
			break
	check(cleaned, "saleté nettoyée par un colon")

	# --- 4. Salles : détection, taille, rôle, cloisonnement
	var box := start + Vector2i(-6, -6)
	for y in 6:
		for x in 6:
			if x == 0 or y == 0 or x == 5 or y == 5:
				w.add_building(box + Vector2i(x, y), Defs.B_WALL_STONE, false)
	w.add_building(box + Vector2i(2, 5), Defs.B_DOOR, false)
	w.recompute_rooms()
	var room: Room = w.room_at(box + Vector2i(2, 2))
	check(room != null, "salle détectée dans une pièce fermée")
	check(room != null and room.size_tiles() == 16,
		"taille de la salle 6×6 (4×4 intérieur) = %d" %
		(room.size_tiles() if room != null else -1))
	check(room != null and room.cleanliness() > 0.9, "propreté initiale de la salle")
	if room != null:
		w.set_room_role(room, "bedroom")
		check(room.role == "bedroom", "rôle de salle assigné")
	w.add_building(box + Vector2i(2, 2), Defs.B_WALL_STONE, false)
	w.recompute_rooms()
	var r_low: Room = w.room_at(box + Vector2i(2, 4))
	check(r_low != null and r_low.size_tiles() < 16, "un mur cloisonne la salle en deux")

	# --- 5. Besoins d'environnement
	# Extérieur : baisse à l'intérieur
	var out_before: float = p0.needs.get("outdoors", 70.0)
	p0.cancel_job()
	p0.pos = Vector2(box.x + 2.5, box.y + 4.5)
	p0.state = 0
	p0._update_env_needs(false)
	check(p0.needs.get("outdoors", 70.0) < out_before,
		"le besoin Extérieur baisse dans une pièce fermée")
	# Confort : un bon lit le fait monter
	var bed := w.add_building(box + Vector2i(1, 4), Defs.B_BED, false)
	bed.quality = 5
	p0.pos = Vector2(box.x + 1.5, box.y + 4.5)
	p0.state = Pawn.ST_SLEEP
	var conf_before: float = p0.needs.get("comfort", 70.0)
	p0._update_env_needs(true)
	check(p0.needs.get("comfort", 70.0) > conf_before,
		"un lit de qualité augmente le confort")
	# Repas sans table
	check(not p0._near_table(), "aucune table à proximité (pensée « sans table »)")
	w.add_building(box + Vector2i(2, 4), Defs.B_TABLE, false)
	check(p0._near_table(), "table détectée à proximité")
	# Espace : une pièce minuscule donne « à l'étroit »
	var tiny := start + Vector2i(7, 7)
	for y in 3:
		for x in 3:
			if x == 0 or y == 0 or x == 2 or y == 2:
				w.add_building(tiny + Vector2i(x, y), Defs.B_WALL_STONE, false)
	w.recompute_rooms()
	p0.cancel_job()
	p0.state = 0
	p0.pos = Vector2(tiny.x + 1.5, tiny.y + 1.5)
	p0._update_env_needs(false)
	check(p0.thoughts.has("cramped_space"), "pensée « à l'étroit » dans une pièce de 1 tuile")

	# --- 6. Sauvegarde v14 (sols, saleté, rôles) et restauration
	check(TexGen.floor(Defs.FLOOR_WOOD, 0) != null
			and TexGen.floor(Defs.FLOOR_WOOD, 0).get_width() == 16,
		"texture de sol générée (16×16)")
	check(TexGen.filth(Defs.FILTH_BLOOD, 0) != null, "texture de saleté générée")
	w.set_floor(st, Defs.FLOOR_STONE)
	w.add_filth(start + Vector2i(1, 1), Defs.FILTH_DIRT)
	check(SaveLoad.save_game(), "sauvegarde v14 écrite")
	Game.new_game(778)
	check(SaveLoad.load_game(), "sauvegarde v14 chargée")
	var w2 := Game.world
	check(w2.floor_at(st) == Defs.FLOOR_STONE, "sol restauré au chargement")
	check(not w2.filth_at(start + Vector2i(1, 1)).is_empty(), "saleté restaurée au chargement")
	w2.recompute_rooms()
	var r_saved: Room = w2.room_at(box + Vector2i(1, 1))
	check(r_saved != null and r_saved.role == "bedroom", "rôle de salle restauré")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
