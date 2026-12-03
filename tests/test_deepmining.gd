extends Node
## Test de la vague 12 : minage profond (filons cachés, scanner géologique,
## foreuse), géothermie (geyser + turbine), moulin à eau, pompe à humidité,
## ponts franchissables, culture de coton et sauvegarde v15 (+ migration v14).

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
	var base := w.cam_start
	clear_area(w, base, 12)
	var p0: Pawn = Game.pawns[0]
	p0.needs.food = 100.0
	p0.needs.rest = 100.0

	# --- 1. Génération : filons cachés et geysers
	check(w.geysers.size() >= 2, "au moins deux geysers générés (%d)" % w.geysers.size())
	check(not w.deep.is_empty(), "filons profonds générés (%d)" % w.deep.size())
	var kinds := {}
	for idx in w.deep:
		kinds[w.deep[idx].id] = true
	check(not kinds.is_empty(), "les filons portent un minerai (%d types)" % kinds.size())
	check(Defs.DEEP_ORES.size() >= 6, "6 minerais avancés pondérés définis")

	# --- 2. Réseau : générateur -> câbles -> scanner / foreuse / pompe
	var gen_v := base + Vector2i(-8, 6)
	var c1 := gen_v + Vector2i(1, 0)
	var scan_v := gen_v + Vector2i(2, 0)
	var c2 := gen_v + Vector2i(3, 0)
	var drill_v := gen_v + Vector2i(4, 0)
	var c3 := gen_v + Vector2i(3, 1)
	var pump_v := gen_v + Vector2i(3, 2)
	# le filon est posé AVANT la foreuse : elle recouvre la même tuile
	w.deep[w.idx_of(drill_v)] = {"id": Defs.PLASTEEL, "qty": 30, "revealed": false}
	w.add_building(gen_v, Defs.B_GENERATOR, false)
	(w.building_at(gen_v) as Building).fuel = 25.0
	w.add_building(c1, Defs.B_CABLE, false)
	w.add_building(scan_v, Defs.B_GROUND_SCANNER, false)
	w.add_building(c2, Defs.B_CABLE, false)
	w.add_building(c3, Defs.B_CABLE, false)
	w.add_building(pump_v, Defs.B_MOISTURE_PUMP, false)
	w.add_building(drill_v, Defs.B_DEEP_DRILL, false)
	Game.power.recompute()
	Game.power.tick()
	check(Game.power.is_on(w.idx_of(scan_v)), "scanner géologique alimenté")
	check(Game.power.is_on(w.idx_of(drill_v)), "foreuse profonde alimentée")
	check(Game.power.is_on(w.idx_of(pump_v)), "pompe à humidité alimentée")

	# --- 3. Scanner : révèle le filon caché dans son rayon
	check(not w.deep_at(drill_v).get("revealed", false), "filon caché au départ")
	Game._deep_tick()
	check(w.deep_at(drill_v).get("revealed", false), "scanner : filon révélé")

	# --- 4. Foreuse : le cerveau propose le job, le colon le mène et extrait
	var jd: Dictionary = Game.jobs.find_job_for(p0, Defs.WORK_DRILL)
	check(not jd.is_empty() and jd.get("kind", "") == "deep_drill",
		"job de forage trouvé par le cerveau")
	w.unreserve("t%d" % w.idx_of(drill_v))   # libère la réservation du scan
	var qty_before: int = int(w.deep_at(drill_v).get("qty", 0))
	var steel_before := w.total_item(Defs.PLASTEEL)
	p0.cancel_job()
	p0.pos = Vector2(jd.stand.x + 0.5, jd.stand.y + 0.5)
	p0.take_job(jd)
	var mined := false
	for i in 80:
		Game.sim_tick_for(120)
		if int(w.deep_at(drill_v).get("qty", qty_before)) < qty_before:
			mined = true
			break
	check(mined, "foreuse : un minerai extrait du filon par le colon")
	check(int(w.deep_at(drill_v).get("qty", 0)) == qty_before - 1,
		"la quantité du filon décroît (qty %d -> %d)" % [qty_before,
			int(w.deep_at(drill_v).get("qty", 0))])
	check(w.total_item(Defs.PLASTEEL) > steel_before, "le plasteel extrait tombe au sol")

	# --- 5. Géothermie : turbine productive seulement sur un geyser
	var turb_v := base + Vector2i(-8, 9)
	w.geysers.erase(w.idx_of(turb_v))
	w.add_building(turb_v, Defs.B_STEAM_TURBINE, false)
	check(Game.power.unit_output(w.idx_of(turb_v), w.building_at(turb_v)) == 0.0,
		"turbine hors geyser : aucune production")
	w.geysers[w.idx_of(turb_v)] = true
	check(Game.power.unit_output(w.idx_of(turb_v), w.building_at(turb_v)) >= 1200.0,
		"turbine sur geyser : 1200 W")
	w.add_building(turb_v + Vector2i(0, 1), Defs.B_CABLE, false)
	Game.power.recompute()
	var tinfo: Dictionary = Game.power.comp_info(w.idx_of(turb_v))
	check(tinfo.get("produce", 0.0) >= 1200.0,
		"la composante géothermique produit (%.0f W)" % tinfo.get("produce", 0.0))

	# --- 6. Moulin à eau : productive près de l'eau courante
	var mill_v := base + Vector2i(-8, 12)
	w.add_building(mill_v, Defs.B_WATERMILL, false)
	w.set_terrain(mill_v + Vector2i(1, 0), Defs.SOIL)
	check(Game.power.unit_output(w.idx_of(mill_v), w.building_at(mill_v)) == 0.0,
		"moulin loin de l'eau : aucune production")
	w.set_terrain(mill_v + Vector2i(1, 0), Defs.WATER)
	check(Game.power.unit_output(w.idx_of(mill_v), w.building_at(mill_v)) >= 600.0,
		"moulin au bord de l'eau : 600 W")

	# --- 7. Pompe à humidité : assèche l'eau proche
	var pump_c := pump_v
	# ne laisser que notre tuile d'eau dans le rayon de la pompe
	for dy in range(-8, 9):
		for dx in range(-8, 9):
			var v := pump_c + Vector2i(dx, dy)
			if w.t_at(v) == Defs.WATER:
				w.set_terrain(v, Defs.SOIL)
	var water_v := pump_c + Vector2i(0, 1)
	w.set_terrain(water_v, Defs.WATER)
	check(w.t_at(water_v) == Defs.WATER, "tuile d'eau posée pour la pompe")
	Game._deep_tick()
	check(w.t_at(water_v) == Defs.SOIL, "la pompe à humidité assèche l'eau")

	# --- 8. Pont : franchit l'eau, coût de terre
	var br_v := base + Vector2i(-5, -9)
	w.remove_building(br_v)
	w.set_terrain(br_v, Defs.WATER)
	check(not w.walkable(br_v), "l'eau est infranchissable sans pont")
	w.add_building(br_v, Defs.B_BRIDGE, false)
	check(w.walkable(br_v), "le pont rend la tuile d'eau franchissable")
	check(absf(w.move_cost(br_v) - 1.0) < 0.01, "le pont se traverse au coût de la terre")
	check(w.region_at(br_v) > 0, "le pont appartient à une région franchissable")

	# --- 9. Coton : recherche, récolte -> tissu
	check(not Game.research.plant_unlocked(Defs.P_COTTON), "coton verrouillé sans recherche")
	Game.research.done["cotton_cultivation"] = true
	check(Game.research.plant_unlocked(Defs.P_COTTON), "coton débloqué par la recherche")
	var cv := base + Vector2i(9, 9)
	clear_area(w, cv, 1)
	w.add_grow_zone(Rect2i(cv, Vector2i(1, 1)), Defs.P_COTTON)
	w.add_plant(cv, Defs.P_COTTON, 1.0)
	Game.tick += 200
	var cloth_before := w.total_item(Defs.CLOTH)
	var gj: Dictionary = Game.jobs.find_job_for(p0, Defs.WORK_GROW)
	check(not gj.is_empty() and gj.get("kind", "") == "harvest_crop"
		and gj.get("target", Vector2i(-1, -1)) == cv, "job de récolte du coton trouvé")
	p0.job = gj
	p0.finish_job()
	check(w.total_item(Defs.CLOTH) >= cloth_before + 6,
		"la récolte du coton produit du tissu (+%d)" % (w.total_item(Defs.CLOTH) - cloth_before))
	check(TexGen.item(Defs.CLOTH) != null, "texture du tissu générée")

	# --- 10. Textures des bâtiments et vapeur
	check(TexGen.building(Defs.B_DEEP_DRILL, false) != null, "texture de la foreuse générée")
	check(TexGen.building(Defs.B_STEAM_TURBINE, false) != null, "texture de la turbine générée")
	check(TexGen.building(Defs.B_BRIDGE, false) != null, "texture du pont générée")
	check(TexGen.vapor() != null, "texture de vapeur générée")

	# --- 11. Sauvegarde v15 : filons et geysers restaurés
	check(SaveLoad.save_game("user://test_deepmining_v15.save", "Test deep"), "sauvegarde v15 écrite")
	Game.new_game(778)
	check(SaveLoad.load_game("user://test_deepmining_v15.save"), "sauvegarde v15 chargée")
	var w2 := Game.world
	check(w2.deep_at(drill_v).get("id", "") == Defs.PLASTEEL, "filon restauré au chargement")
	check(w2.deep_at(drill_v).get("revealed", false), "état révélé du filon restauré")
	check(w2.geyser_at(turb_v), "geyser restauré au chargement")
	var turb2: Building = w2.building_at(turb_v)
	check(turb2 != null and Game.power.unit_output(w2.idx_of(turb_v), turb2) >= 1200.0,
		"turbine géothermique encore productive après chargement")

	# --- 12. Migration v14 : deep/geysers absents -> vides, sans erreur
	var f := FileAccess.open("user://test_deepmining_v15.save", FileAccess.READ)
	var data = f.get_var()
	f.close()
	data["version"] = 14
	data.erase("deep")
	data.erase("geysers")
	var f2 := FileAccess.open("user://test_deepmining_v14.save", FileAccess.WRITE)
	f2.store_var(data)
	f2.close()
	check(SaveLoad.load_game("user://test_deepmining_v14.save"), "sauvegarde v14 migrée")
	check(Game.world.deep.is_empty() and Game.world.geysers.is_empty(),
		"v14 : filons et geysers par défaut (vides)")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
