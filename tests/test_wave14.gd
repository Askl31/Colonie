extends Node
## Test de la vague 14 : conteurs & scénarios de départ, drogues (tolérance,
## overdose, dépendance, sevrage), maladies contagieuses & immunité,
## événements aléatoires, learning helper, sauvegarde v17 + migration v16.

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
			w.extinguish(v)

func _ready() -> void:
	# ------------------------------------------------------------ A. conteurs & scénarios
	Game.new_game(4242)
	check(Game.storyteller == "equilibre" and Game.scenario == "crashlanded",
		"valeurs par défaut : conteur Équilibré, scénario Rescapés")
	check(Game.pawns.size() == 4, "crashlanded : 4 colons de départ")
	check(Game.silver_count() == 250, "crashlanded : 250 argent de départ")
	var tp0 := Game.threat_points()
	check(tp0 > 0.0, "points de menace > 0 dès le départ (%.1f)" % tp0)
	Game.tick += 10 * Defs.TICKS_PER_DAY
	check(Game.threat_points() > tp0, "les points de menace montent avec les jours")
	var eq_size := Game.raid_size()
	Game.storyteller = "paisible"
	var pais_size := Game.raid_size()
	Game.storyteller = "aleatoire"
	var alea_size := Game.raid_size()
	Game.storyteller = "equilibre"
	check(pais_size <= eq_size and alea_size >= eq_size,
		"tailles de raid : paisible %d ≤ équilibré %d ≤ aléatoire %d" % [pais_size, eq_size, alea_size])

	Game.new_game(4242, "", "naked_brutality", "paisible")
	check(Game.pawns.size() == 1, "naked_brutality : un seul colon")
	check(Game.silver_count() == 0, "naked_brutality : aucune richesse")
	check(Game.pawns[0].apparel.is_empty(), "naked_brutality : colon nu")
	check(Game.storyteller == "paisible", "conteur personnalisé appliqué")
	Game.new_game(4242, "", "lost_tribe")
	check(Game.pawns.size() == 5, "lost_tribe : 5 colons")
	Game.new_game(4242, "", "rich_explorer")
	check(Game.pawns.size() == 1 and Game.silver_count() >= 1200,
		"rich_explorer : un colon fortuné (%d argent)" % Game.silver_count())
	# scénario inconnu : retombe sur les valeurs par défaut
	Game.new_game(4242, "", "inconnu", "inconnu")
	check(Game.scenario == "crashlanded" and Game.storyteller == "equilibre",
		"scénario/conteur inconnus → valeurs par défaut")

	# ------------------------------------------------------------ B. drogues
	Game.new_game(4242)
	var p0: Pawn = Game.pawns[0]
	var beer_v := Game.world.cam_start + Vector2i(5, 4)
	Game.world.add_item(beer_v, Defs.BEER, 5)
	check(p0.take_drug(Defs.BEER), "consommation de bière")
	check(p0.health.has_hediff("beer_high"), "hediff de bière actif")
	check(p0.tolerance.get(Defs.BEER, 0.0) > 0.0, "la tolérance monte")
	var joy_before: float = p0.needs.get("joy", 0.0)
	check(joy_before >= 0.0, "joie présente (%.0f)" % joy_before)
	# dépendance : go-juice
	Game.world.add_item(beer_v, Defs.GO_JUICE, 5)
	check(p0.take_drug(Defs.GO_JUICE), "consommation de go-juice")
	check(p0.addictions.has(Defs.GO_JUICE), "dépendance au go-juice installée")
	# sevrage : au-delà de la dose due, le manque s'installe
	Game.tick = p0.addictions[Defs.GO_JUICE] + Defs.TICKS_PER_DAY
	p0._drug_step()
	check(p0.health.has_hediff("withdrawal_go_juice"), "sevrage installé à la dose manquée")
	# une nouvelle prise repousse l'échéance et fait taire le manque
	p0.take_drug(Defs.GO_JUICE)
	p0._drug_step()
	check(Game.tick < p0.addictions[Defs.GO_JUICE], "la prise repousse la prochaine dose")
	check(not p0.health.has_hediff("withdrawal_go_juice"),
		"le manque se résorbe à la prise suivante")
	# overdose : tolérance forte → risque élevé
	p0.tolerance[Defs.GO_JUICE] = 30.0
	var overdosed := false
	for i in 300:
		p0.take_drug(Defs.GO_JUICE)
		if p0.health.has_hediff("overdose"):
			overdosed = true
			break
	check(overdosed, "overdose possible avec une tolérance élevée")
	# job de prise d'une drogue du stock
	Game.world.add_item(beer_v + Vector2i(1, 0), Defs.BEER, 1)
	var p1: Pawn = Game.pawns[1]
	check(p1._try_start_drug(Defs.BEER), "job « drug » créé vers une pile de bière")
	check(p1.job.get("kind", "") == "drug", "le job est de type drug")
	p1.cancel_job()

	# ------------------------------------------------------------ C. maladies & immunité
	Game.new_game(4242)
	var w := Game.world
	clear_area(w, w.cam_start, 6)
	var a: Pawn = Game.pawns[0]
	var b: Pawn = Game.pawns[1]
	a.pos = Vector2(w.cam_start) + Vector2(0.5, 0.5)
	b.pos = a.pos + Vector2(1.0, 0.0)
	a.health.add_disease("plague")
	check(a.health.has_hediff("plague"), "peste inoculée")
	var infected := false
	for i in 4000:
		Game._disease_tick()
		if b.health.has_hediff("plague"):
			infected = true
			break
	check(infected, "la peste se transmet entre colons proches")
	# immunité : bloque la contagion (on repart d'un colon sain)
	var c: Pawn = Game.pawns[2]
	c.pos = a.pos + Vector2(0.0, 1.0)
	for i in range(c.health.hediffs.size() - 1, -1, -1):
		if c.health.hediffs[i].id == "plague":
			c.health.hediffs.remove_at(i)
	c.health.grant_immunity("plague", 10.0)
	check(c.health.is_immune("plague"), "immunité accordée")
	for i in 4000:
		Game._disease_tick()
	check(not c.health.has_hediff("plague"), "l'immunité bloque la contamination")
	# guérison → immunité acquise (hediff à 1 tick restant)
	var d: Pawn = Game.pawns[3]
	d.health.add_hediff("malaria", "torso", 3.0, 1)
	d.health.tick(Game.rng_event)
	check(d.health.is_immune("malaria"), "la guérison d'une maladie confère l'immunité")
	# la peste progresse et finit par se résoudre avec sa durée
	a.health.add_hediff("plague", "torso", 1.0, 3)
	a.health.tick(Game.rng_event)
	check(a.health.is_immune("plague") or a.health.has_hediff("plague"),
		"la maladie progresse ou se résout (durée)")

	# ------------------------------------------------------------ D. événements
	Game.new_game(4242)
	check(Game.events != null, "EventSystem présent")
	check(Defs.EVENTS.size() >= 12, "au moins 12 définitions d'événements")
	check(Game.events.force_event("aurora"), "aurore déclenchée")
	check(Game.events.is_active("aurora"), "aurore active")
	check(Game.pawns[0].thoughts.has("aurora"), "pensée d'aurore appliquée")
	check(Game.events.force_event("solar_flare"), "éruption solaire déclenchée")
	check(Game.power.flare_until > Game.tick, "réseau coupé par l'éruption solaire")
	Game.events.force_event("volcanic_winter")
	Game.events.effects.erase("volcanic_winter")
	var temp_clear := Game.ambient_temp()
	Game.events.force_event("volcanic_winter")
	check(Game.ambient_temp() < temp_clear + 0.01, "hiver volcanique : température abaissée")
	var pawns_before := Game.pawns.size()
	Game.events.force_event("wanderer_joins")
	check(Game.pawns.size() == pawns_before + 1, "vagabond : un colon supplémentaire")
	var steel_before := Game.world.total_item(Defs.STEEL)
	Game.events.force_event("transport_pod_crash")
	check(Game.world.total_item(Defs.STEEL) > steel_before, "pod écrasé : de l'acier apparaît")
	var raiders_before := Game.raiders.size()
	Game.events.force_event("mech_cluster")
	check(Game.raiders.size() > raiders_before, "grappe mécanoïde : des automates arrivent")
	Game.events.force_event("disease_outbreak")
	var any_plague := false
	for p in Game.pawns:
		if p.health.has_hediff("plague"):
			any_plague = true
	check(any_plague, "épidémie : au moins un colon pestiféré")
	check(not Game.events.force_event("inconnu"), "événement inconnu refusé")
	# tirage automatique : l'échéance atteinte déclenche un événement et la suit
	Game.events.effects.clear()
	Game.events.next_tick = Game.tick
	Game.tick += 1
	Game.events.tick()
	check(Game.events.next_tick > Game.tick, "l'échéance suivante est planifiée")

	# ------------------------------------------------------------ E. learning helper
	Game.new_game(4242)
	check(Defs.LESSONS.size() >= 8, "au moins 8 leçons définies")
	check(Game.current_lesson().get("id", "") == "start", "leçon de départ affichée")
	Game.log_event("Un raid de test approche.", "raid")
	check(Game.lessons_seen.has("raid"), "leçon du premier raid débloquée")
	Game.dismiss_lesson()
	check(Game.current_lesson().get("id", "") == "raid", "la leçon suivante s'affiche")
	Game.log_event("Un prisonnier est capturé.", "info", "prisoner")
	check(Game.lessons_seen.has("prisoner"), "leçon des prisonniers débloquée par tag")
	# une leçon déjà vue ne se rejoue pas
	var seen_before := Game.lessons_seen.size()
	Game.log_event("Encore un raid.", "raid")
	check(Game.lessons_seen.size() == seen_before, "les leçons ne se répètent pas")
	Game.dismiss_lesson()
	Game.dismiss_lesson()
	Game.dismiss_lesson()
	check(Game.current_lesson().is_empty(), "file de leçons épuisée")

	# ------------------------------------------------------------ F. sauvegarde v17 + migration v16
	Game.new_game(4242)
	Game.storyteller = "aleatoire"
	Game.scenario = "lost_tribe"
	Game.events.force_event("toxic_fallout")
	Game.lessons_seen["drug"] = true
	var sp: Pawn = Game.pawns[0]
	Game.world.add_item(Game.world.cam_start + Vector2i(3, 3), Defs.GO_JUICE, 3)
	sp.take_drug(Defs.GO_JUICE)
	sp.health.grant_immunity("malaria", 5.0)
	check(SaveLoad.save_game(), "sauvegarde v17 écrite")
	check(SaveLoad.load_game(), "rechargement de la v17")
	check(Game.storyteller == "aleatoire" and Game.scenario == "lost_tribe",
		"conteur et scénario restaurés")
	check(Game.events.is_active("toxic_fallout"), "événement persistant restauré")
	check(Game.lessons_seen.has("drug"), "leçons vues restaurées")
	var lp: Pawn = Game.pawns[0]
	check(lp.addictions.has(Defs.GO_JUICE), "dépendance restaurée")
	check(lp.health.is_immune("malaria"), "immunité restaurée")
	# --- migration v16 → v17 : on retire les champs de la vague 14
	SaveLoad.save_game()
	var f := FileAccess.open(SaveLoad.PATH, FileAccess.READ)
	var data: Dictionary = f.get_var()
	f.close()
	data["version"] = 16
	for k in ["storyteller", "scenario", "events", "lessons_seen", "lesson_queue", "active_lesson"]:
		data.erase(k)
	for pd in data["pawns"]:
		pd.erase("addictions")
		pd.erase("tolerance")
		pd.erase("drug_policy")
	var fw := FileAccess.open(SaveLoad.PATH, FileAccess.WRITE)
	fw.store_var(data)
	fw.close()
	check(SaveLoad.load_game(), "chargement d'une sauvegarde v16 (migration v17)")
	check(Game.storyteller == "equilibre" and Game.scenario == "crashlanded",
		"valeurs par défaut du conteur/scénario sur v16")
	check(Game.events != null and Game.events.next_tick > Game.tick,
		"échéance d'événement planifiée après migration")
	check(Game.pawns[0].drug_policy.get(Defs.BEER, false),
		"politique de drogues par défaut restaurée (bière autorisée)")
	check(not Game.pawns[0].addictions.has(Defs.GO_JUICE), "aucune dépendance sur v16")
	Game.sim_tick_for(120)
	check(true, "la simulation reprend après migration v16 → v17")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
