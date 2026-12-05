extends Node
## Test de la sauvegarde : migration v2 -> v3 (piles en dicts, hp global)
## puis aller-retour v3 complet (qualité, péremption, santé modulaire).

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	# blesser un colon pour avoir un état de santé à migrer
	var p0: Pawn = Game.pawns[0]
	p0.take_damage(12.0, null, "torso", "cut")
	var hp_before := p0.hp
	var tick_before := Game.tick

	# ------------------------------------------------------------ fabrique une sauvegarde v2 à la main
	var items_v2 := []
	for idx in w.items:
		var stacks := []
		for s: ItemStack in w.items[idx]:
			stacks.append({"id": s.id, "n": s.n})
		items_v2.append([idx, stacks])
	var pawns_v2 := []
	for p in Game.pawns:
		pawns_v2.append({
			"id": p.id, "name": p.pname, "pos": [p.pos.x, p.pos.y], "facing": p.facing,
			"shirt": p.shirt, "skin": p.skin, "hair": p.hair, "hair_style": p.hair_style,
			"speed": p.speed_mult, "needs": p.needs, "skills": p.skills,
			"priorities": p.priorities, "hp": p.hp, "thoughts": p.thoughts,
			"tended": p.tended_until,
		})
	var animals_v2 := []
	for a in Game.animals:
		animals_v2.append({"id": a.id, "def_id": a.def_id, "pos": [a.pos.x, a.pos.y],
			"hp": a.hp, "hunt": a.hunt_flag})
	var plants_v2 := []
	for idx in w.plants:
		plants_v2.append([idx, w.plants[idx].def_id, w.plants[idx].growth])
	var buildings_v2 := []
	for idx in w.buildings:
		var b: Building = w.buildings[idx]
		buildings_v2.append([idx, b.def_id, b.hp, b.blueprint, b.natural, b.delivered, b.work_left])
	var desig_v2 := {}
	for type in w.designations:
		var arr := []
		for idx in w.designations[type]:
			arr.append(idx)
		desig_v2[type] = arr
	var data_v2 := {
		"version": 2, "tick": Game.tick, "next_id": w.next_id, "cam_start": w.cam_start,
		"terrain": w.terrain, "plants": plants_v2, "buildings": buildings_v2,
		"items": items_v2, "stock_zones": w.stock_zones, "grow_zones": w.grow_zones,
		"designations": desig_v2, "pawns": pawns_v2, "animals": animals_v2, "raiders": [],
		"pawn_seq": Game.pawn_seq, "animal_seq": Game.animal_seq, "raider_seq": Game.raider_seq,
		"next_raid_tick": Game.next_raid_tick, "raid_count": Game.raid_count,
	}
	var f := FileAccess.open(SaveLoad.PATH, FileAccess.WRITE)
	f.store_var(data_v2)
	f.close()

	# ------------------------------------------------------------ chargement de la v2 (migration)
	check(SaveLoad.load_game(), "chargement d'une sauvegarde v2")
	check(Game.tick == tick_before, "tick restauré depuis la v2 (%d)" % Game.tick)
	check(Game.pawns.size() == 4, "4 colons restaurés depuis la v2")
	var loaded0: Pawn = Game.pawns[0]
	check(absf(loaded0.hp - hp_before) < 0.5,
		"hp global v2 migré vers la santé modulaire (%.1f vs %.1f)" % [loaded0.hp, hp_before])
	check(Game.world.total_item(Defs.WOOD) > 0, "inventaire restauré depuis la v2")
	# les piles sont des ItemStack, la viande migrée est périssable
	var stacks_are_items := true
	var meat_perishable := false
	for idx in Game.world.items:
		for s in Game.world.items[idx]:
			if not (s is ItemStack):
				stacks_are_items = false
			if s.id == Defs.MEAT and s.is_perishable():
				meat_perishable = true
	check(stacks_are_items, "les piles v2 (dicts) sont migrées en ItemStack")
	check(Game.world.total_item(Defs.MEAT) == 0 or meat_perishable,
		"la viande migrée est de nouveau périssable")
	Game.sim_tick_for(120)
	check(true, "la simulation reprend après une migration v2")

	# ------------------------------------------------------------ aller-retour v3 complet
	# qualité + péremption + santé détaillée
	var vq := Vector2i(10, 10)
	Game.world.add_item(vq, Defs.WOOD, 15, 3)
	Game.world.add_item(vq, Defs.MEAT, 4)
	Game.world.items_at(vq)[1].rot = 480  # viande presque périmée
	var victim: Pawn = Game.pawns[1]
	victim.take_damage(9.0, null, "leg_l", "cut")
	var wound_sev := 0.0
	for h in victim.health.hediffs:
		if h.id == "wound" and h.part == "leg_l":
			wound_sev = h.severity
	var victim_hp := victim.hp  # capturer AVANT le rechargement (l'ancien pawn est libéré)

	check(SaveLoad.save_game(), "sauvegarde v3 écrite")
	check(SaveLoad.load_game(), "rechargement de la v3")
	# pile avec qualité
	var found_q := false
	var found_rot := false
	for idx in Game.world.items:
		for s in Game.world.items[idx]:
			if s.id == Defs.WOOD and s.quality == 3 and s.n == 15:
				found_q = true
			if s.id == Defs.MEAT and s.rot == 480:
				found_rot = true
	check(found_q, "pile avec qualité conservée (bois qualité 3)")
	check(found_rot, "péremption conservée (viande rot=480)")
	# santé détaillée
	var victim2: Pawn = Game.pawns[1]
	var wound_kept := false
	for h in victim2.health.hediffs:
		if h.id == "wound" and h.part == "leg_l" and absf(h.severity - wound_sev) < 0.01:
			wound_kept = true
	check(wound_kept, "blessure localisée conservée après save/load v3")
	check(absf(victim2.hp - victim_hp) < 0.01, "hp affiché identique après save/load")
	# la viande presque périmée pourrit dans la sim, preuve que rot vit
	Game.sim_tick_for(600)  # >= 8 appels de tick_items pour écouler rot=480
	var meat_rotted := false
	for idx in Game.world.items:
		for s in Game.world.items[idx]:
			if s.id == Defs.ROTTEN:
				meat_rotted = true
	check(meat_rotted, "la viande rechargée pourrit à son échéance")

	# ------------------------------------------------------------ aller-retour v6 :
	# personnalité (traits, backstory, passions, âge, planning, vêtements) +
	# relations sociales + incendies
	var persona: Pawn = Game.pawns[0]
	persona.traits = ["brave", "kind"]
	persona.backstory = "soldier"
	persona.age = 41.5
	persona.schedule[22] = 2
	persona.schedule[23] = 2
	persona.apparel = {"torso": {"id": "vest_leather", "hp": 55.0}}
	persona.skills[Defs.SK_SHOOT]["passion"] = 2
	var pal: Pawn = Game.pawns[2]
	Game.social.relations["%d_%d" % [mini(persona.id, pal.id), maxi(persona.id, pal.id)]] \
		= {"opinion": 66.0, "tags": {"friend": true}}
	var fire_v := Game.world.free_adjacent(persona.tile())
	Game.world.remove_plant(fire_v)
	Game.world.remove_building(fire_v)
	Game.world.add_plant(fire_v, Defs.P_OAK, 0.9)
	check(Game.world.ignite(fire_v, 3600), "incendie allumé pour le test")
	check(SaveLoad.save_game(), "sauvegarde v6 écrite")
	check(SaveLoad.load_game(), "rechargement de la v6")
	var restored: Pawn = Game.pawns[0]
	check(restored.traits == ["brave", "kind"] and restored.backstory == "soldier",
		"traits + backstory conservés (%s / %s)" % [str(restored.traits), restored.backstory])
	check(absf(restored.age - 41.5) < 0.01, "âge conservé (%.1f)" % restored.age)
	check(restored.schedule[22] == 2 and restored.schedule[23] == 2,
		"planning conservé (22h→sommeil)")
	check(restored.apparel.get("torso", {}).get("id", "") == "vest_leather",
		"vêtement équipé conservé")
	check(int(restored.skills.get(Defs.SK_SHOOT, {}).get("passion", 0)) == 2,
		"passion conservée (Tir ×2)")
	check(Game.social.opinion(restored, Game.pawns[2]) == 66.0,
		"relation sociale conservée (opinion 66)")
	check(not Game.world.fires.is_empty(), "incendies conservés (%d)" % Game.world.fires.size())
	Game.sim_tick_for(200)
	check(true, "la simulation reprend après un aller-retour v6")

	# ------------------------------------------------------------ migration v4 -> v6 :
	# une v6 dont on retire les champs nouveaux et qu'on requalifie en v4 :
	# la personnalité manquante doit être régénérée, le planning par défaut
	# être « tout travail » et les relations repartir de zéro
	SaveLoad.save_game()
	var f4 := FileAccess.open(SaveLoad.PATH, FileAccess.READ)
	var data_v4: Dictionary = f4.get_var()
	f4.close()
	for pd in data_v4["pawns"]:
		for k in ["traits", "backstory", "age", "schedule", "apparel"]:
			pd.erase(k)
		for sk in pd["skills"]:
			pd["skills"][sk].erase("passion")
		pd["needs"].erase("joy")
	data_v4["version"] = 4
	data_v4.erase("social")
	data_v4.erase("fires")
	var f5 := FileAccess.open(SaveLoad.PATH, FileAccess.WRITE)
	f5.store_var(data_v4)
	f5.close()
	check(SaveLoad.load_game(), "chargement d'une sauvegarde v4 (migration v6)")
	var mig: Pawn = Game.pawns[0]
	check(not mig.backstory.is_empty() and not mig.traits.is_empty(),
		"personnalité régénérée pour un colon v4 (%s, %d traits)" % [mig.backstory, mig.traits.size()])
	check(mig.schedule.size() == 24 and mig.schedule.count(1) == 24,
		"planning par défaut « tout travail » pour un v4")
	check(mig.needs.has("joy"), "besoin de joie ajouté aux v4 (%.0f)" % mig.needs.get("joy", -1.0))
	var passions_v4 := 0
	for sk in mig.skills:
		passions_v4 += int(mig.skills[sk].get("passion", 0))
	check(passions_v4 >= 1, "passions régénérées pour un v4 (%d)" % passions_v4)
	check(Game.social.relations.is_empty(), "relations sociales absentes d'une v4 (repartent à zéro)")
	Game.sim_tick_for(200)
	check(true, "la simulation reprend après une migration v4 → v6")

	# ------------------------------------------------------------ migration v8 -> v9 :
	SaveLoad.save_game()
	var f8 := FileAccess.open(SaveLoad.PATH, FileAccess.READ)
	var data_v8: Dictionary = f8.get_var()
	f8.close()
	data_v8["version"] = 8
	data_v8.erase("pen_zones")
	for pd in data_v8["pawns"]:
		pd.erase("allowed_zones")
		pd["priorities"].erase(Defs.WORK_ANIMALS)
	var f8w := FileAccess.open(SaveLoad.PATH, FileAccess.WRITE)
	f8w.store_var(data_v8)
	f8w.close()
	check(SaveLoad.load_game(), "chargement d'une sauvegarde v8 (migration v9)")
	check(Game.pawns[0].priorities.has(Defs.WORK_ANIMALS),
		"priorité Animaux ajoutée lors de la migration v8 → v9")
	check(Game.world.pen_zones.is_empty(), "pen_zones vierge sur une v8 migrée")
	Game.sim_tick_for(120)
	check(true, "la simulation reprend après une migration v8 → v9")

	# ------------------------------------------------------------ migration v9 -> v10 :
	Game.start_raid(2, "snipers")
	if not Game.raiders.is_empty():
		Game.raiders[0].weapon = Defs.W_SNIPER
	Game.infestation.spawn_infestation(w.cam_start + Vector2i(8, 0), 1)
	SaveLoad.save_game()
	var f9 := FileAccess.open(SaveLoad.PATH, FileAccess.READ)
	var data_v9: Dictionary = f9.get_var()
	f9.close()
	data_v9["version"] = 9
	data_v9.erase("infestation")
	for rd in data_v9["raiders"]:
		for k in ["role", "weapon", "explosives", "mech", "mech_type", "siege_until", "mortar_cd"]:
			rd.erase(k)
	var f9w := FileAccess.open(SaveLoad.PATH, FileAccess.WRITE)
	f9w.store_var(data_v9)
	f9w.close()
	check(SaveLoad.load_game(), "chargement d'une sauvegarde v9 (migration v10)")
	check(Game.infestation != null and Game.infestation.spawn_cd == 0,
		"infestation vierge sur une v9 migrée")
	check(Game.raiders.is_empty() or Game.raiders[0].role == "melee",
		"rôle par défaut 'melee' sur pillard v9 migré")
	Game.sim_tick_for(120)
	check(true, "la simulation reprend après une migration v9 → v10")

	# ------------------------------------------------------------ aller-retour & migration v10 -> v11 :
	Game.pawns[0].outfit = "soldier"
	Game.log_event("Test historique v11", "info")
	Game.record_stats_point()
	Game.sim_tick_for(15000)
	Game.set_default_speed(3)
	Game.set_audio_volume(65.0)
	SaveLoad.save_game()
	check(SaveLoad.load_game(), "rechargement d'une sauvegarde v11")
	check(Game.pawns[0].outfit == "soldier" and Game.default_speed == 3,
		"tenue Assign et vitesse défaut restaurées (v11)")
	check(not Game.history.is_empty() and Game.stats_history.size() >= 2,
		"historique (%d) et courbes stats (%d) restaurés (v11)" % [Game.history.size(), Game.stats_history.size()])
	var f10 := FileAccess.open(SaveLoad.PATH, FileAccess.READ)
	var data_v10: Dictionary = f10.get_var()
	f10.close()
	data_v10["version"] = 10
	for k in ["history", "stats_history", "outfits", "default_speed", "audio_volume"]:
		data_v10.erase(k)
	for pd in data_v10["pawns"]:
		pd.erase("outfit")
	var f10w := FileAccess.open(SaveLoad.PATH, FileAccess.WRITE)
	f10w.store_var(data_v10)
	f10w.close()
	check(SaveLoad.load_game(), "chargement d'une sauvegarde v10 (migration v11)")
	check(Game.pawns[0].outfit == "anything" and Game.history.is_empty(),
		"valeurs par défaut appliquées sur v10 migrée")
	Game.sim_tick_for(120)
	check(true, "la simulation reprend après une migration v10 → v11")

	# ------------------------------------------------------------ migration v11 -> v12 :
	var w12 := Game.world
	var sc12 := w12.add_building(w12.cam_start + Vector2i(4, 4), Defs.B_SCULPTURE, false)
	sc12.quality = 4
	var dr12 := w12.add_building(w12.cam_start + Vector2i(4, 5), Defs.B_DOOR, false)
	dr12.locked = true
	SaveLoad.save_game()
	var f11 := FileAccess.open(SaveLoad.PATH, FileAccess.READ)
	var data_v11: Dictionary = f11.get_var()
	f11.close()
	data_v11["version"] = 11
	for be in data_v11["buildings"]:
		while be.size() > 10:
			be.pop_back()
	var f11w := FileAccess.open(SaveLoad.PATH, FileAccess.WRITE)
	f11w.store_var(data_v11)
	f11w.close()
	check(SaveLoad.load_game(), "chargement d'une sauvegarde v11 (migration v12)")
	var sc12_loaded := Game.world.building_at(Game.world.cam_start + Vector2i(4, 4))
	var dr12_loaded := Game.world.building_at(Game.world.cam_start + Vector2i(4, 5))
	check(sc12_loaded != null and sc12_loaded.quality == -1
			and dr12_loaded != null and not dr12_loaded.locked,
		"valeurs par défaut qualité (-1) et serrure (false) sur v11 migrée")

	# ------------------------------------------------------------ migration v12 -> v13 :
	SaveLoad.save_game()
	var f12 := FileAccess.open(SaveLoad.PATH, FileAccess.READ)
	var data_v12: Dictionary = f12.get_var()
	f12.close()
	data_v12["version"] = 12
	data_v12.erase("complex_sites")
	var f12w := FileAccess.open(SaveLoad.PATH, FileAccess.WRITE)
	f12w.store_var(data_v12)
	f12w.close()
	check(SaveLoad.load_game(), "chargement d'une sauvegarde v12 (migration v13)")
	check(Game.world.complex_sites.is_empty(), "complex_sites vierge sur une v12 migrée")

	# ------------------------------------------------------------ migration v13 -> v14 :
	# sols, saleté, rôles de salle : absents d'une v13 → valeurs par défaut
	var w13 := Game.world
	var s13 := w13.cam_start + Vector2i(2, 2)
	w13.set_floor(s13, Defs.FLOOR_WOOD)
	w13.add_filth(w13.cam_start + Vector2i(3, 2), Defs.FILTH_DIRT)
	SaveLoad.save_game()
	var f13 := FileAccess.open(SaveLoad.PATH, FileAccess.READ)
	var data_v13: Dictionary = f13.get_var()
	f13.close()
	data_v13["version"] = 13
	data_v13.erase("floors")
	data_v13.erase("floor_plans")
	data_v13.erase("filth")
	data_v13.erase("room_roles")
	var f13w := FileAccess.open(SaveLoad.PATH, FileAccess.WRITE)
	f13w.store_var(data_v13)
	f13w.close()
	check(SaveLoad.load_game(), "chargement d'une sauvegarde v13 (migration v14)")
	check(Game.world.floor_at(s13) == Defs.FLOOR_NONE, "sols nus sur une v13 migrée")
	check(Game.world.filth_at(w13.cam_start + Vector2i(3, 2)).is_empty(),
		"aucune saleté sur une v13 migrée")
	# aller-retour v14 : les sols et saletés reviennent
	Game.world.set_floor(s13, Defs.FLOOR_STONE)
	Game.world.add_filth(w13.cam_start + Vector2i(3, 2), Defs.FILTH_BLOOD)
	SaveLoad.save_game()
	check(SaveLoad.load_game(), "aller-retour v14")
	check(Game.world.floor_at(s13) == Defs.FLOOR_STONE, "sol restauré (v14)")
	check(not Game.world.filth_at(w13.cam_start + Vector2i(3, 2)).is_empty(),
		"saleté restaurée (v14)")

	# ------------------------------------------------------------ vague 15 :
	# armure fine, allow/forbid, minifiables, caravane avancée — v18
	var v18_tile := Game.world.cam_start + Vector2i(4, 4)
	if Game.world.building_at(v18_tile) != null:
		Game.world.remove_building(v18_tile)
	Game.world.add_item(v18_tile, Defs.STEEL, 12)
	Game.world.set_tile_forbidden(v18_tile, true)
	var door_v18 := Game.world.cam_start + Vector2i(0, 8)
	if Game.world.building_at(door_v18) == null:
		Game.world.add_building(door_v18, Defs.B_DOOR)
	(Game.world.building_at(door_v18) as Building).forbidden = true
	var plan_v18 := Game.world.cam_start + Vector2i(6, 6)
	if Game.world.building_at(plan_v18) != null:
		Game.world.remove_building(plan_v18)
	var minplan := Game.world.add_building(plan_v18, Defs.B_TABLE, true)
	minplan.minified = true
	Game.world.add_item(Game.world.cam_start + Vector2i(1, 1), "minified_table", 1, 3)
	# un colon porte la ceinture bouclier
	var belt_p: Pawn = Game.pawns[0]
	belt_p._wear("shield_belt")
	SaveLoad.save_game("user://mig_v18.save", "v18")
	check(SaveLoad.load_game("user://mig_v18.save"), "aller-retour v18")
	check(Game.world.tile_forbidden(v18_tile), "pile interdite restaurée (v18)")
	var door18: Building = Game.world.building_at(door_v18)
	check(door18 != null and door18.forbidden, "porte interdite restaurée (v18)")
	var plan18: Building = Game.world.building_at(plan_v18)
	check(plan18 != null and plan18.minified, "plan minifié restauré (v18)")
	var belt_p2: Pawn = null
	for p in Game.pawns:
		if p.pname == belt_p.pname:
			belt_p2 = p
	check(belt_p2 != null and belt_p2.belt_id() == "shield_belt",
		"ceinture bouclier restaurée sur le colon (v18)")
	# migration v17 → v18 : les champs v18 absents repartent aux défauts
	var f18 := FileAccess.open("user://mig_v18.save", FileAccess.READ)
	var data_v18: Dictionary = f18.get_var()
	f18.close()
	data_v18.version = 17
	var blds17: Array = []
	for e in data_v18.buildings:
		if e.size() > 15:
			e.resize(15)   # format bâtiment ≤ v17 (15 champs)
		blds17.append(e)
	data_v18.buildings = blds17
	var items17: Array = []
	for it in data_v18.items:
		var stacks17: Array = []
		for st in it[1]:
			if st.size() > 4:
				st.resize(4)   # pile ≤ v17 (4 champs, pas de forbid)
			stacks17.append(st)
		items17.append([it[0], stacks17])
	data_v18.items = items17
	var wmap: Dictionary = data_v18.get("world_map", {})
	wmap.erase("routes")
	wmap.erase("landmarks")
	data_v18.world_map = wmap
	var f17w := FileAccess.open(SaveLoad.PATH, FileAccess.WRITE)
	f17w.store_var(data_v18)
	f17w.close()
	check(SaveLoad.load_game(), "chargement d'une sauvegarde v17 (migration v18)")
	check(not Game.world.tile_forbidden(v18_tile),
		"v17 migrée : pile autorisée par défaut (pas de forbid)")
	var door17: Building = Game.world.building_at(door_v18)
	check(door17 != null and not door17.forbidden, "v17 migrée : porte non interdite")
	check(Game.world_map.routes.is_empty() and Game.world_map.landmarks.is_empty(),
		"v17 migrée : pas de routes ni landmarks (défauts)")
	check(Game.world.total_item("minified_table") >= 1,
		"les items minifiés d'une v17 restent utilisables")

	# ------------------------------------------------------------ vague 16 : tutoriel guidé — v19
	Game.tutorial.start()
	check(Game.tutorial.is_active() and Game.speed == 0,
		"tutoriel démarré : actif et jeu en pause")
	Game.tutorial.next()
	check(Game.tutorial.step_index == 1, "tutoriel : étape 2 (camera) atteinte")
	SaveLoad.save_game("user://mig_v19.save", "v19")
	check(SaveLoad.load_game("user://mig_v19.save"), "aller-retour v19")
	check(Game.tutorial.is_active() and Game.tutorial.step_index == 1,
		"tutoriel repris à son étape après chargement (v19)")
	check(Game.speed == 0, "tutoriel : toujours en pause après chargement (v19)")
	Game.tutorial.stop(false)
	check(not Game.tutorial.is_active() and Game.speed > 0,
		"fin du tutoriel : vitesse restaurée")
	check(bool(GameOptions.get_value("tutorial_done")),
		"tutoriel terminé noté dans les options globales")
	# migration v18 → v19 : pas de clé tutorial → tutoriel inactif
	var f19 := FileAccess.open("user://mig_v19.save", FileAccess.READ)
	var data_v19: Dictionary = f19.get_var()
	f19.close()
	data_v19.erase("tutorial")
	var f19w := FileAccess.open(SaveLoad.PATH, FileAccess.WRITE)
	f19w.store_var(data_v19)
	f19w.close()
	check(SaveLoad.load_game(), "chargement d'une save sans clé tutorial (v18 → v19)")
	check(not Game.tutorial.is_active(), "migration v18 : tutoriel inactif par défaut")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
