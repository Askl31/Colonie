extends Node
## Test carte du monde (vague 4) : sites procéduraux, caravanes du joueur
## (départ, résolution sur site, retour avec butin), avant-postes à rente,
## quête de camp de bandits, sérialisation.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(99)
	var wm := Game.world_map
	var w := Game.world

	# --- sites générés
	check(not wm.sites.is_empty(), "sites générés (%d)" % wm.sites.size())
	var homes := 0
	var settlements := 0
	var camps_n := 0
	var ruins := 0
	for s in wm.sites:
		match s.kind:
			"home":
				homes += 1
			"settlement":
				settlements += 1
			"camp":
				camps_n += 1
			"ruin":
				ruins += 1
	check(homes == 1, "une seule colonie (maison)")
	check(settlements >= 2, "villages alliés présents (%d)" % settlements)
	check(camps_n >= 2, "camps de bandits présents (%d)" % camps_n)
	check(ruins >= 2, "ruines anciennes présentes (%d)" % ruins)
	var days_ok := true
	for s in wm.sites:
		var d: int = wm.travel_days(s.id)
		if d < 1 or d > 6:
			days_ok = false
	check(days_ok, "tous les trajets font 1 à 6 jours")

	# --- caravane vers une ruine : départ des colons
	var ruin_site: Dictionary = {}
	for s in wm.sites:
		if s.kind == "ruin":
			ruin_site = s
			break
	var members: Array = [Game.pawns[0], Game.pawns[1]]
	var names_before := [members[0].pname, members[1].pname]
	check(wm.send_caravan(ruin_site.id, members), "caravane partie vers la ruine")
	check(Game.pawns.size() == 2, "les colons embarqués quittent la carte (4 → 2)")
	check(wm.caravans.size() == 1, "une caravane enregistrée")
	var car: Dictionary = wm.caravans[0]
	check(car.state == "travel", "état : en route")
	check(wm.caravan_to(ruin_site.id), "destination tracée")
	check(not wm.send_caravan(ruin_site.id, [Game.pawns[0]]),
		"pas de seconde caravane vers le même site")

	# --- arrivée (arrivée accélérée pour le test) : fouille de la ruine
	car.arrive_tick = Game.tick + 600
	Game.sim_tick_for(1200)
	check(car.state == "return", "site résolu, la caravane revient")
	check(ruin_site.cleared, "la ruine a été fouillée")
	check(car.report != "", "rapport de fouille rédigé")
	check(not car.loot.is_empty(), "butin dans la soute")

	# --- retour au bercail : colons et butin
	car.arrive_tick = Game.tick + 600
	var silver_before: int = Game.silver_count()
	Game.sim_tick_for(1200)
	check(wm.caravans.is_empty(), "la caravane est rentrée")
	check(Game.pawns.size() == 4, "les colons sont de retour (2 → 4)")
	var names_after := []
	for p in Game.pawns:
		names_after.append(p.pname)
	check(names_after.has(names_before[0]) and names_after.has(names_before[1]),
		"ce sont bien les mêmes colons qui reviennent")
	check(Game.silver_count() > silver_before, "le butin a été débarqué (+%d argent)"
		% (Game.silver_count() - silver_before))

	# --- quête de camp de bandits : génération puis assaut victorieux
	Game.quests.active.clear()
	Game.quests._gen_bandit_camp()
	var q: Dictionary = Game.quests.active[0] if not Game.quests.active.is_empty() else {}
	check(q.get("type", "") == "bandit_camp" and not q.is_empty(),
		"quête « raser le camp » générée")
	var camp_site := wm.site_by_id(q.site_id)
	check(not camp_site.is_empty() and camp_site.kind == "camp",
		"la quête cible bien un camp")
	# colons d'élite : l'assaut ne peut qu'aboutir
	for p in Game.pawns:
		p.skills[Defs.SK_MELEE].lv = 20
		p.skills[Defs.SK_SHOOT].lv = 20
	check(wm.send_caravan(camp_site.id, [Game.pawns[0], Game.pawns[1], Game.pawns[2]]),
		"caravane armée partie vers le camp")
	var car2: Dictionary = wm.caravans[0]
	car2.arrive_tick = Game.tick + 600
	Game.sim_tick_for(1200)
	check(camp_site.cleared, "le camp de bandits est rasé")
	check(Game.quests.active.is_empty(), "la quête est accomplie automatiquement")
	car2.arrive_tick = Game.tick + 600
	Game.sim_tick_for(1200)
	check(Game.pawns.size() == 4, "les soldats sont rentrés")

	# --- avant-poste : fondation sur site épuisé, rente quotidienne
	w.add_item(w.cam_start, Defs.WOOD, 200)
	w.add_item(w.cam_start, Defs.STONE, 200)
	Game.add_silver(500)
	check(wm.found_outpost(ruin_site.id), "avant-poste fondé sur la ruine fouillée")
	check(ruin_site.kind == "outpost", "le site est un avant-poste")
	var silver_pre: int = Game.silver_count()
	wm._outpost_tick = Game.tick - Defs.TICKS_PER_DAY - 1
	wm.tick()
	check(Game.silver_count() >= silver_pre + WorldMapSystem.OUTPOST_INCOME,
		"la rente de l'avant-poste tombe (+%d)" % (Game.silver_count() - silver_pre))

	# --- sérialisation : sites, caravanes en cours, colons embarqués
	var m3: Array = [Game.pawns[0]]
	wm.send_caravan(ruin_site.id, m3)
	var path := "user://test_worldmap_v7.save"
	check(SaveLoad.save_game(path, "Test carte v7"), "sauvegarde v7 écrite")
	check(SaveLoad.load_game(path), "chargement de la sauvegarde v7")
	check(Game.world_map.caravans.size() == 1, "caravane en cours restaurée")
	check(Game.world_map.sites.size() == wm.sites.size(), "sites restaurés (%d)"
		% Game.world_map.sites.size())
	check(Game.pawns.size() == 3, "le colon embarqué est absent de la colonie (3)")
	Game.world_map.caravans[0].arrive_tick = Game.tick + 600
	Game.sim_tick_for(1200)
	Game.world_map.caravans[0].arrive_tick = Game.tick + 600
	Game.sim_tick_for(1200)
	check(Game.pawns.size() == 4, "le colon revient après le chargement (4)")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
