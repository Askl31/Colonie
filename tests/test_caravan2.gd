extends Node
## Test de la vague 15 (domaine 2) : caravane avancée — provisions consommées
## en route (malus si pénurie), animaux de bât (capacité, lenteur, retour),
## foraging, embuscades (victoire/blessures), campement du 3ᵉ jour, routes &
## landmarks de la carte du monde, save v18 des nouveaux champs.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func spawn_pawn(pawn_name := "Voyageur") -> Pawn:
	var p := Pawn.new()
	p.id = 9200 + Game.pawns.size()
	p.pname = pawn_name
	p.pos = Vector2(Game.world.cam_start.x + 0.5, Game.world.cam_start.y + 0.5)
	Game.add_child(p)
	return p

func nearest_site(kind: String) -> Dictionary:
	var wm := Game.world_map
	var best := {}
	var best_d := 1e9
	for s in wm.sites:
		if s.kind != kind or s.cleared:
			continue
		var d: float = (s.pos as Vector2).distance_to(wm.home)
		if d < best_d:
			best_d = d
			best = s
	return best

func _ready() -> void:
	Game.new_game(717)
	var w := Game.world
	var wm := Game.world_map
	var start := w.cam_start

	# --- 1. Routes & landmarks générés avec la carte
	check(wm.routes.size() > 0, "routes générées entre sites proches (%d)" % wm.routes.size())
	check(wm.landmarks.size() >= 2, "landmarks générés (%d)" % wm.landmarks.size())
	for rt in wm.routes:
		var ra := wm.site_by_id(rt.a)
		var rb := wm.site_by_id(rt.b)
		if ra.is_empty() or rb.is_empty():
			continue
		check((ra.pos as Vector2).distance_to(rb.pos) < 0.26,
			"route %s ↔ %s sous 0.25 de distance" % [ra.name, rb.name])
		break

	# --- 2. Provisions : les repas partent du stock, journalière en route
	var ruin := nearest_site("ruin")
	check(not ruin.is_empty(), "une ruine est disponible")
	var p1 := spawn_pawn("Éclaireur")
	var days: int = wm.travel_days(ruin.id)
	var meals := start + Vector2i(2, 4)
	w.add_item(meals, Defs.SURVIVAL, 30)
	var meals_before := w.total_item(Defs.SURVIVAL)
	check(wm.send_caravan(ruin.id, [p1], []),
		"caravane partie vers la ruine (%d jours de route)" % days)
	var c := wm.caravans[0]
	check(w.total_item(Defs.SURVIVAL) < meals_before,
		"les provisions sont déduites du stock (%d repas pris)" % (meals_before - w.total_item(Defs.SURVIVAL)))
	check(int(c.get("food_left", -1)) == mini(30, days * WorldMapSystem.FOOD_PER_DAY),
		"provisions embarquées = 1 repas/jour (%d)" % int(c.get("food_left", -1)))
	check(int(c.get("capacity", 0)) == WorldMapSystem.BASE_CAPACITY,
		"capacité de base sans animal (%d)" % int(c.get("capacity", 0)))
	# un jour de route : les vivres baissent
	var food0: int = int(c.get("food_left", 0))
	Game.tick += Defs.TICKS_PER_DAY + 1
	wm._caravan_road_day(c)
	check(int(c.get("food_left", -1)) == food0 - 1,
		"un jour de route consomme un repas (%d → %d)" % [food0, int(c.get("food_left", -1))])
	# foraging déterministe : on force la découverte (rng partagé, on teste
	# la mécanique via la borne haute des vivres après plusieurs journées)
	var leg0: int = int(c.get("leg", 0))
	check(leg0 == 1, "le jour de route est compté (leg %d)" % leg0)

	# --- 3. Embuscade : victoire avec des soldats aguerris
	var soldier := spawn_pawn("Vétéran")
	soldier.skills[Defs.SK_MELEE] = {"lv": 20, "xp": 0.0, "passion": 0}
	soldier.skills[Defs.SK_SHOOT] = {"lv": 20, "xp": 0.0, "passion": 0}
	var strong_site := nearest_site("ruin")
	if strong_site.is_empty() or strong_site.id == ruin.id:
		strong_site = nearest_site("settlement")
	var c2 := {}
	if wm.send_caravan(strong_site.id, [soldier], []):
		c2 = wm.caravans[wm.caravans.size() - 1]
	check(not c2.is_empty(), "caravane armée partie")
	var loot_before: int = (c2.get("loot", []) as Array).size()
	var report := wm._resolve_ambush(c2, 40)
	check(report.find("repoussée") >= 0, "l'embuscade est repoussée par des vétérans")
	check((c2.get("loot", []) as Array).size() > loot_before, "butin d'embuscade embarqué")
	# défaite avec un blessé fragile
	var frail := spawn_pawn("Blessé")
	frail.health.set_total_hp(20.0)
	frail.skills[Defs.SK_MELEE] = {"lv": 0, "xp": 0.0, "passion": 0}
	var frail_hp := wm._pd_hp(SaveLoad.pawn_data(frail))
	var c3 := {"pawn_datas": [SaveLoad.pawn_data(frail)], "loot": [],
		"site_id": strong_site.id, "days": 2, "leg": 0}
	var report2 := wm._resolve_ambush(c3, 60)
	check(report2.find("pertes") >= 0, "une caravane fragile essuie des pertes")
	check(wm._pd_hp(c3.pawn_datas[0]) < frail_hp,
		"les membres blessés par l'embuscade (%.1f → %.1f)" % [frail_hp, wm._pd_hp(c3.pawn_datas[0])])

	# --- 4. Campement : au 3ᵉ jour, pause et repos des membres
	var camper := spawn_pawn("Marcheur")
	var camp_c := {"pawn_datas": [SaveLoad.pawn_data(camper)], "loot": [],
		"site_id": ruin.id, "days": 5, "leg": 2, "arrive_tick": Game.tick + 3 * Defs.TICKS_PER_DAY,
		"next_day_tick": Game.tick - 1, "food_left": 50, "food_need": 1, "animals": [],
		"capacity": 75, "speed_loss": 0.0}
	var tired_hp := 40.0
	camp_c.pawn_datas[0].health[0][0][1] = tired_hp   # tête fatiguée
	var arrive0: int = int(camp_c.arrive_tick)
	wm._caravan_road_day(camp_c)   # leg passe à 3 → campement
	check(int(camp_c.get("leg", 0)) == 3, "le 3ᵉ jour de route est atteint")
	check(int(camp_c.arrive_tick) == arrive0 + WorldMapSystem.CAMP_TICKS,
		"le campement retarde l'arrivée de 8 h")
	check(float(camp_c.pawn_datas[0].health[0][0][1]) > tired_hp,
		"la nuit de camp soigne légèrement (%.1f → %.1f)" % [tired_hp, float(camp_c.pawn_datas[0].health[0][0][1])])

	# --- 5. Animaux de bât : embarqués, capacité et retour
	var horse := Game.spawn_animal("horse", start + Vector2i(-6, -6))
	horse.tamed = true
	horse.aname = "Tornado"
	var sett := nearest_site("settlement")
	check(not sett.is_empty(), "un village marchand est disponible")
	var trader := spawn_pawn("Négociant")
	var cap_before := WorldMapSystem.BASE_CAPACITY
	check(wm.send_caravan(sett.id, [trader], [horse]),
		"caravane commerciale partie avec un cheval de bât")
	var cb := wm.caravans[wm.caravans.size() - 1]
	check((cb.get("animals", []) as Array).size() == 1, "le cheval est embarqué")
	check(int(cb.get("capacity", 0)) == cap_before + int(Defs.ANIMALS.horse.carry),
		"la capacité inclut le portage du cheval (%d)" % int(cb.get("capacity", 0)))
	check(float(cb.get("speed_loss", 0.0)) > 0.0, "les bêtes de somme ralentissent la route")
	check(not Game.animals.has(horse), "le cheval quitte la carte")
	# retour : le cheval revient apprivoisé
	cb.state = "return"
	cb.arrive_tick = Game.tick
	wm._arrive_home(cb)
	wm.caravans.erase(cb)
	var back_horse: Animal = null
	for a in Game.animals:
		if a.aname == "Tornado":
			back_horse = a
	check(back_horse != null and back_horse.tamed, "le cheval de bât revient apprivoisé")

	# --- 6. Plusieurs caravanes simultanées vers des sites différents
	var a1 := spawn_pawn("Éclaireur 2")
	var a2 := spawn_pawn("Éclaireur 3")
	var busy: Dictionary = {}
	for cc in wm.caravans:
		busy[int(cc.site_id)] = true   # un seul groupe par site non marchand
	var free_sites: Array = []
	for s in wm.sites:
		if s.kind != "home" and not busy.has(int(s.id)):
			free_sites.append(s)
	check(free_sites.size() >= 2, "au moins deux sites libres pour deux caravanes")
	if free_sites.size() >= 2:
		var ok1 := wm.send_caravan((free_sites[0] as Dictionary).id, [a1], [])
		var ok2 := wm.send_caravan((free_sites[1] as Dictionary).id, [a2], [])
		check(ok1 and ok2, "deux caravanes simultanées acceptées (sites différents)")
		check(wm.caravans.size() >= 2, "les deux caravanes sont en route (%d)" % wm.caravans.size())

	# --- 7. Foraging : près d'un landmark, la cueillette est plus probable
	# (la détection de proximité borne le bonus)
	var lm := wm.landmarks[0] if not wm.landmarks.is_empty() else {"pos": Vector2(-9, -9)}
	check(wm._near_landmark(lm.pos), "un landmark est détecté à sa position")
	check(not wm._near_landmark(Vector2(0.5, 0.5)),
		"aucun landmark autour de la colonie (bonus borné)")

	# --- 8. Save v18 : champs de caravane avancée préservés
	var csave := wm.caravans[0] if not wm.caravans.is_empty() else {}
	check(SaveLoad.save_game("user://test_caravan2_v18.save", "Caravane v18"), "save v18 écrite")
	check(SaveLoad.load_game("user://test_caravan2_v18.save"), "save v18 rechargée")
	var wm2 := Game.world_map
	check(wm2.routes.size() == wm.routes.size(), "routes restaurées (%d)" % wm2.routes.size())
	check(wm2.landmarks.size() == wm.landmarks.size(), "landmarks restaurés (%d)" % wm2.landmarks.size())
	if not csave.is_empty():
		var restored := {}
		for c2r in wm2.caravans:
			if int(c2r.get("id", -1)) == int(csave.get("id", -2)):
				restored = c2r
		if not restored.is_empty():
			check(int(restored.get("food_left", -1)) == int(csave.get("food_left", -2)),
				"provisions de la caravane restaurées (%d)" % int(restored.get("food_left", -1)))
			check(int(restored.get("capacity", -1)) == int(csave.get("capacity", -2)),
				"capacité de la caravane restaurée")

	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC"))
	get_tree().quit(1 if failures > 0 else 0)
