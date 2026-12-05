extends Node
## Test de la vague 15 (domaines 3 & 4) : allow/forbid (objets au sol et
## portes), bâtiments minifiables (dépose/réinstallation avec qualité),
## étagères (3 piles/tuile), salle d'hôpital (soins ×1.5 / ×2) et ventilation
## (relais thermique), save v18.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func spawn_pawn() -> Pawn:
	var p := Pawn.new()
	p.id = 9100 + Game.pawns.size()
	p.pname = "Cobaye QoL"
	p.pos = Vector2(Game.world.cam_start.x + 0.5, Game.world.cam_start.y + 0.5)
	Game.add_child(p)
	return p

func clear_area(w: GWorld, center: Vector2i, radius: int) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var v := center + Vector2i(dx, dy)
			if w.building_at(v) != null:
				w.remove_building(v)
			if w.plant_at(v) != null:
				w.remove_plant(v)

func _ready() -> void:
	Game.new_game(616)
	var w := Game.world
	var start := w.cam_start
	clear_area(w, start, 10)
	var p0 := spawn_pawn()
	p0.priorities[Defs.WORK_HAUL] = 1

	# --- 1. Allow/Forbid : une pile interdite n'est ni rangée ni mangée
	var loot := start + Vector2i(1, 0)
	w.add_item(loot, Defs.STEEL, 10)
	w.stock_zones.append(Rect2i(start + Vector2i(5, 0), Vector2i(2, 2)))
	var job := Game.jobs.find_job_for(p0, Defs.WORK_HAUL)
	check(not job.is_empty() and job.get("kind", "") == "haul" and job.get("source", Vector2i(-9, -9)) == loot,
		"la pile d'acier propose un job de rangement")
	# libère les réservations du job noté (le test reste maître des candidats)
	if not job.is_empty():
		w.unreserve(Game.jobs._rkey(loot))
		var dest0: Vector2i = job.get("dest", Vector2i(-9, -9))
		if dest0 != Vector2i(-9, -9):
			w.unreserve(Game.jobs._rkey(dest0))
	w.set_tile_forbidden(loot, true)
	check(w.tile_forbidden(loot), "la tuile est interdite")
	Game.jobs._haul_cands_tick = -1   # force le rafraîchissement du cache (≤30 ticks en jeu)
	job = Game.jobs.find_job_for(p0, Defs.WORK_HAUL)
	check(job.is_empty() or job.get("source", Vector2i(-9, -9)) != loot,
		"la pile interdite n'est plus candidate au rangement")
	# les repas interdits ne sont pas mangés
	var meal_t := start + Vector2i(-4, 0)
	w.add_item(meal_t, Defs.MEAL, 2)
	w.set_tile_forbidden(meal_t, true)
	p0.needs.food = 10.0
	var food := Game.jobs.nearest_food(p0)
	check(food.is_empty() or food.get("target", Vector2i(-9, -9)) != meal_t,
		"le repas interdit n'est pas visé pour manger")
	w.set_tile_forbidden(meal_t, false)
	check(not w.has_forbidden(meal_t), "ré-autorisation de la pile")
	food = Game.jobs.nearest_food(p0)
	check(not food.is_empty() and food.get("target", Vector2i(-9, -9)) == meal_t,
		"le repas ré-autorisé redevient comestible")

	# --- 2. Porte interdite : passage bloqué, A* contourne
	var wall_y := start.y + 6
	var door_t := start + Vector2i(0, 6)
	for dx in range(-4, 5):
		var v := start + Vector2i(dx, 6)
		if dx == 0:
			w.add_building(v, Defs.B_DOOR)
		else:
			w.add_building(v, Defs.B_WALL_WOOD)
	var door: Building = w.building_at(door_t)
	check(w.walkable(door_t), "porte franchissable par défaut")
	door.forbidden = true
	check(not w.walkable(door_t), "porte interdite : infranchissable")
	door.forbidden = false
	check(w.walkable(door_t), "porte ré-autorisée : franchissable")

	# --- 3. Minifiable : dépose puis réinstallation avec la qualité d'origine
	var tbl := start + Vector2i(6, 4)
	var table := w.add_building(tbl, Defs.B_TABLE)
	table.quality = 4   # excellente
	var view := WorldView.new()
	add_child(view)
	var hud := HUD.new()
	hud.view = view
	add_child(hud)
	hud._set_tool({"kind": "deconstruct"})
	w.designations["deconstruct"] = {} if not w.designations.has("deconstruct") else w.designations["deconstruct"]
	w.designations["deconstruct"][w.idx_of(tbl)] = true
	var djob := Game.jobs.find_job_for(p0, Defs.WORK_BUILD)
	check(djob.get("kind", "") == "deconstruct" and djob.get("target", Vector2i(-9, -9)) == tbl,
		"la désignation Déconstruire propose la table")
	p0.job = djob
	p0.pos = Vector2(tbl.x + 0.5, tbl.y + 0.5)
	p0.state = Pawn.ST_WORK
	p0.finish_job()
	check(w.building_at(tbl) == null, "table démontée")
	check(not w.is_designated("deconstruct", tbl), "désignation de démolition effacée après démontage")
	var minified_n := w.total_item("minified_table")
	check(minified_n >= 1, "la dépose produit un item minified_table")
	var quality_kept := -2
	for s: ItemStack in w.items_at(tbl):
		if s.id == "minified_table":
			quality_kept = s.quality
	check(quality_kept == 4, "la qualité du meuble démonté est conservée (%d)" % quality_kept)
	# réinstallation : le plan devient minifié et consomme l'item démonté
	var new_t := start + Vector2i(6, 5)
	hud._place_blueprint(new_t, Defs.B_TABLE)
	var plan: Building = w.building_at(new_t)
	check(plan != null and plan.blueprint, "plan de réinstallation posé")
	check(plan.minified, "le plan est en mode installation (item démonté)")
	check(plan.cost_missing().has("minified_table"), "l'item minifié remplace les matériaux")
	check(plan.work_left < float(Defs.BUILDINGS[Defs.B_TABLE].work),
		"l'installation demande moins de travail")
	plan.delivered["minified_table"] = 1
	plan.minified_quality = quality_kept
	plan.work_left = 0.1
	var builder := spawn_pawn()
	builder.pos = Vector2(new_t.x + 0.5, new_t.y + 0.5)
	builder.job = {"kind": "build", "target": new_t, "work_left": 0.1}
	builder.state = Pawn.ST_WORK
	builder._build_work_tick()
	var rebuilt: Building = w.building_at(new_t)
	check(rebuilt != null and not rebuilt.blueprint, "la table est réinstallée")
	check(rebuilt != null and rebuilt.quality == 4,
		"la qualité d'origine est conservée à la réinstallation")

	# --- 4. Étagère : 3 piles distinctes par tuile
	var shelf_t := start + Vector2i(7, 6)
	w.add_building(shelf_t, Defs.B_SHELF)
	w.add_item(shelf_t, Defs.WOOD, 10)
	w.add_item(shelf_t, Defs.STEEL, 5)
	w.add_item(shelf_t, Defs.STONE, 7)
	check(w.items_at(shelf_t).size() == 3, "étagère : 3 piles distinctes posées")
	# une étagère pleine n'est plus choisie pour un objet d'un autre type
	var dest_med := Game.jobs._stock_dest_for(shelf_t, Defs.MED, p0)
	check(dest_med != shelf_t, "l'étagère pleine n'accepte pas une 4ᵉ pile")
	var steel_pile: ItemStack = null
	for s: ItemStack in w.items_at(shelf_t):
		if s.id == Defs.STEEL:
			steel_pile = s
	steel_pile.n = 70   # presque pleine
	w.add_item(shelf_t, Defs.STEEL, 10)
	check(steel_pile.n == 75, "le dépôt en excès complète la pile existante")

	# --- 5. Salle d'hôpital : soins ×1.5 (rôle) et ×2 (lit médical + moniteur)
	var med_p := spawn_pawn()
	med_p.health.set_total_hp(50.0)
	# sans salle : multiplicateur neutre
	check(med_p._hospital_care_mult(med_p) == 1.0, "hors hôpital : soins ×1")
	# salle 5×3 fermée : murs au périmètre (le générateur fait office de mur
	# droit — bloquant), intérieur de 3 tuiles : lit, moniteur, câble
	var ox := start.x + 12
	var oy := start.y + 8
	for dy in 3:
		for dx in 5:
			var v := Vector2i(ox + dx, oy + dy)
			clear_area(w, v, 0)
			if dy == 0 or dy == 2 or dx == 0:
				w.add_building(v, Defs.B_WALL_WOOD)
			elif dx == 4:
				w.add_building(v, Defs.B_GENERATOR)   # bloquant : ferme la salle
	# remplace le mur du bas central par une porte
	w.remove_building(Vector2i(ox + 2, oy + 2))
	w.add_building(Vector2i(ox + 2, oy + 2), Defs.B_DOOR)
	w.recompute_rooms()
	var room := w.room_at(Vector2i(ox + 1, oy + 1))
	check(room != null and room.size_tiles() == 3, "salle d'hôpital détectée (3 tuiles)")
	room.role = "hospital"
	var bed_v := Vector2i(ox + 1, oy + 1)
	w.add_building(bed_v, Defs.B_BED_MEDICAL)
	med_p.pos = Vector2(bed_v.x + 0.5, bed_v.y + 0.5)
	check(med_p._hospital_care_mult(med_p) == 1.5,
		"salle d'hôpital avec lit médical : soins ×1.5")
	# moniteur alimenté dans la salle → ×2 (réseau : générateur-câble-moniteur)
	w.add_building(Vector2i(ox + 3, oy + 1), Defs.B_CABLE)
	var mon_b: Building = w.add_building(Vector2i(ox + 2, oy + 1), Defs.B_VITALS_MONITOR)
	var gen_med: Building = w.building_at(Vector2i(ox + 4, oy + 1))
	gen_med.fuel = 25.0   # bois chargé : le générateur produit
	Game.power.recompute()
	Game.power.tick()
	check(Game.power.is_on(w.idx_of(Vector2i(ox + 2, oy + 1))),
		"le moniteur de vitaux est alimenté")
	check(med_p._hospital_care_mult(med_p) == 2.0,
		"lit médical + moniteur alimenté : soins ×2")

	# --- 6. Ventilation : relais du chauffage à travers la distance
	var heater_t := start + Vector2i(-10, -8)
	clear_area(w, heater_t, 0)
	clear_area(w, heater_t + Vector2i(0, 6), 0)
	var gen_h: Building = w.add_building(heater_t, Defs.B_GENERATOR)
	gen_h.fuel = 25.0   # bois chargé : le chauffage produira sa chaleur
	w.add_building(heater_t + Vector2i(1, 0), Defs.B_CABLE)
	w.add_building(heater_t + Vector2i(2, 0), Defs.B_HEATER)
	Game.power.recompute()
	Game.power.tick()
	var warm_p := spawn_pawn()
	# à 3 tuiles du vent (relais actif) mais à > 4 du chauffage (hors rayon
	# direct : distance euclidienne (1,4) ≈ 4.12)
	warm_p.pos = Vector2(heater_t.x + 1.5, heater_t.y + 4.5)
	var t_far := Game.felt_temp(warm_p)
	var t_base := Game.ambient_temp()
	check(absf(t_far - t_base) < 9.0,
		"hors rayon du chauffage : température proche de l'ambiante (%.1f vs %.1f)" % [t_far, t_base])
	w.add_building(heater_t + Vector2i(1, 1), Defs.B_VENT)
	Game.power.recompute()
	Game.power.tick()
	Game._vent_cache_tick = -1000000   # invalide le cache des vents
	var t_relais := Game.felt_temp(warm_p)
	check(t_relais > t_far + 2.0,
		"la ventilation relaya la chaleur au loin (%.1f → %.1f)" % [t_far, t_relais])

	# --- 7. Régression : un clic sur une tuile met un Vector2i dans
	#     Game.selected — les comparaisons `selected == Object` dans les
	#     _process des entités plantaient (Vector2i == Object invalide)
	Game.select(Vector2i(3, 3))
	check(not Game.is_selected(p0), "tuile sélectionnée : is_selected(colony) faux")
	p0._r_sel = true   # valeur fausse de départ : sera corrigée par _process
	p0._process(0.016)
	check(p0._r_sel == false,
		"Pawn._process tourne jusqu'au bout avec une tuile sélectionnée (pas d'erreur)")
	var r0 := Raider.new()
	r0.id = Game.raider_seq
	Game.raider_seq += 1
	r0.pos = Vector2(start.x + 2.5, start.y + 2.5)
	r0.weapon = Defs.W_PISTOL   # arme équipée : passe par le bloc statique
	Game.add_child(r0)
	Game.raiders.append(r0)
	r0._r_sel = true
	r0._process(0.016)
	check(r0._r_sel == false, "Raider._process sans erreur avec tuile sélectionnée")
	var a0 := Game.spawn_animal("deer", start + Vector2i(-5, -5))
	a0._r_sel = true
	a0._process(0.016)
	check(a0._r_sel == false, "Animal._process sans erreur avec tuile sélectionnée")
	Game.select(p0)
	check(Game.is_selected(p0), "colon sélectionné : is_selected vrai")
	Game.deselect()
	check(not Game.is_selected(p0), "après désélection : is_selected faux")

	# --- 8. Save v19 : forbidden, minifiables, étagères restaurés
	check(SaveLoad.VERSION == 19, "version de sauvegarde 19")
	check(SaveLoad.save_game("user://test_qol_v18.save", "QoL v18"), "save v18 écrite")
	check(SaveLoad.load_game("user://test_qol_v18.save"), "save v18 rechargée")
	w = Game.world
	check(w.tile_forbidden(loot), "la pile interdite est restaurée après save/load")
	var restored_shelf := w.items_at(shelf_t)
	check(restored_shelf.size() >= 3, "les piles de l'étagère sont restaurées")
	var restored_door: Building = w.building_at(door_t)
	check(restored_door != null and not restored_door.forbidden, "porte restaurée non interdite")

	# --- 9. Désignations, annulation de plans et arrêt des tâches annulées
	p0 = Game.pawns[0]
	var view2 := WorldView.new()
	add_child(view2)
	var hud2 := HUD.new()
	hud2.view = view2
	add_child(hud2)

	# 9a. chop effacé après abattage + harvest effacé sur buisson regrow
	var tree_t := start + Vector2i(-4, 4)
	w.remove_plant(tree_t)
	w.add_plant(tree_t, Defs.P_OAK, 1.0)
	w.designate("chop", tree_t)
	p0.job = {"kind": "chop", "target": tree_t, "work_left": 10.0}
	p0.finish_job()
	check(w.plant_at(tree_t) == null and not w.is_designated("chop", tree_t),
		"abattage terminé : plante supprimée et icône chop effacée")

	var bush_t := start + Vector2i(-5, 4)
	w.remove_plant(bush_t)
	w.add_plant(bush_t, Defs.P_BERRY, 1.0)
	w.designate("harvest", bush_t)
	p0.job = {"kind": "harvest", "target": bush_t, "work_left": 10.0}
	p0.finish_job()
	check(w.plant_at(bush_t) != null and not w.is_designated("harvest", bush_t),
		"récolte d'un buisson regrow : désignation harvest effacée")

	# 9b. mine effacé à la destruction/minage du rocher
	var rock_t := start + Vector2i(-6, 4)
	w.remove_building(rock_t)
	w.add_building(rock_t, Defs.ROCK, false, true)
	w.designate("mine", rock_t)
	w.remove_building(rock_t)
	check(not w.is_designated("mine", rock_t),
		"rocher détruit/miné : désignation mine effacée")

	# 9c. démolition refusée sur un plan (blueprint), annulation possible avec restitution
	var bp_t := start + Vector2i(-7, 4)
	w.remove_building(bp_t)
	var bp := w.add_building(bp_t, Defs.B_WALL_WOOD, true)
	bp.delivered[Defs.WOOD] = 3
	hud2._set_tool({"kind": "deconstruct"})
	hud2.apply_tool_rect(bp_t, bp_t)
	check(not w.is_designated("deconstruct", bp_t),
		"l'outil Démolir ignore les plans de construction")
	w.designate("deconstruct", bp_t)
	var bp_job := Game.jobs.find_job_for(p0, Defs.WORK_BUILD)
	check(not (bp_job.get("kind", "") == "deconstruct" and bp_job.get("target", Vector2i(-9, -9)) == bp_t),
		"JobBoard refuse de démolir un plan")
	w.undesignate("deconstruct", bp_t)

	var wood_before_cancel := w.total_item(Defs.WOOD)
	hud2._set_tool({"kind": "cancel"})
	hud2.apply_tool_rect(bp_t, bp_t)
	check(w.building_at(bp_t) == null and w.total_item(Defs.WOOD) == wood_before_cancel + 3,
		"Annuler supprime le plan et restitue les matériaux livrés (+3 bois)")

	# 9d. annulation d'un chantier de sol avec restitution
	var fp_t := start + Vector2i(-8, 4)
	w.remove_building(fp_t)
	w.set_floor_plan(fp_t, Defs.FLOOR_WOOD)
	w.floor_plan_at(fp_t).delivered[Defs.WOOD] = 2
	hud2._set_tool({"kind": "cancel"})
	hud2.apply_tool_rect(fp_t, fp_t)
	check(w.floor_plan_at(fp_t).is_empty() and w.total_item(Defs.WOOD) == wood_before_cancel + 5,
		"Annuler supprime le chantier de sol et restitue les matériaux (+2 bois)")

	# 9e. arrêt d'un travail en cours quand l'ordre est annulé + drapeaux animal nettoyés au décès
	var tree2_t := start + Vector2i(-4, 5)
	w.remove_plant(tree2_t)
	w.add_plant(tree2_t, Defs.P_OAK, 1.0)
	w.designate("chop", tree2_t)
	p0.job = {"kind": "chop", "target": tree2_t, "work_left": 100.0}
	p0.state = Pawn.ST_WORK
	w.undesignate("chop", tree2_t)
	p0._work_step()
	check(p0.state == Pawn.ST_IDLE and p0.job.is_empty(),
		"le colon interrompt sa coupe si la désignation chop est annulée")

	var deer := Game.spawn_animal("deer", start + Vector2i(-3, 5))
	deer.hunt_flag = true
	p0.job = {"kind": "fight", "foe": deer, "cd": 10}
	p0.state = Pawn.ST_MOVE
	deer.hunt_flag = false
	p0._fight_step()
	check(p0.state == Pawn.ST_IDLE and p0.job.is_empty(),
		"le chasseur s'arrête si le drapeau de chasse est retiré")
	deer.hunt_flag = true
	deer.tame_flag = true
	deer.die()
	check(not deer.hunt_flag and not deer.tame_flag and not deer.slaughter_flag,
		"les drapeaux d'ordre d'un animal mort sont nettoyés")

	# 9f. purge des désignations orphelines au chargement d'une sauvegarde
	var ghost_t := start + Vector2i(-9, 5)
	w.remove_plant(ghost_t)
	w.remove_building(ghost_t)
	w.designate("chop", ghost_t)
	w.designate("mine", ghost_t)
	check(SaveLoad.save_game("user://test_qol_orphan.save", "Orphan"), "save avec orphelins écrite")
	check(SaveLoad.load_game("user://test_qol_orphan.save"), "save avec orphelins rechargée")
	check(not Game.world.is_designated("chop", ghost_t) and not Game.world.is_designated("mine", ghost_t),
		"désignations orphelines purgées au chargement")

	# 9g. suppression / réduction de zones et priorités intelligentes
	var zw := Game.world
	zw.stock_zones.clear()
	zw.add_stock_zone(Rect2i(start + Vector2i(0, 8), Vector2i(4, 4)))
	check(zw.in_stock(start + Vector2i(1, 9)), "tuile dans la zone de stock avant réduction")
	zw.erase_zone_rect(Rect2i(start + Vector2i(0, 8), Vector2i(2, 4)))
	check(not zw.in_stock(start + Vector2i(1, 9)) and zw.in_stock(start + Vector2i(3, 9)),
		"erase_zone_rect réduit la zone proprement")
	zw.erase_zone_rect(Rect2i(start + Vector2i(0, 8), Vector2i(4, 4)))
	check(zw.stock_zones.is_empty(), "erase_zone_rect supprime toute la zone couverte")

	var sp := Game.pawns[0]
	sp.skills[Defs.SK_COOK] = {"lv": 12, "xp": 0.0, "passion": 2}
	sp.skills[Defs.SK_MINE] = {"lv": 2, "xp": 0.0, "passion": 0}
	sp.assign_smart_priorities()
	check(sp.priorities[Defs.WORK_COOK] == 1 and sp.priorities[Defs.WORK_MINE] == 3,
		"assign_smart_priorities aligne les priorités sur compétences et passions")

	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC"))
	get_tree().quit(1 if failures > 0 else 0)
