extends Node
## Test des bills de fabrication : production quotas (mode « until »),
## arrêt au quota, verrouillage par recherche, qualité des objets fabriqués.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _quality_of(item_id: String) -> int:
	## Qualité du premier exemplaire au sol (aucun = -2, sans qualité = -1).
	for idx in Game.world.items:
		for s: ItemStack in Game.world.items[idx]:
			if s.id == item_id:
				return s.quality
	return -2

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start

	# --- postes installés d'office, dans une zone de stock pour que les
	# manœuvres ne déplacent pas les ingrédients posés sur la tuile du poste
	w.add_stock_zone(Rect2i(start + Vector2i(2, 2), Vector2i(3, 3)))
	var fire_t := start + Vector2i(3, 3)
	var table_t := start + Vector2i(2, 3)
	var fire: Building = w.add_building(fire_t, Defs.B_FIRE, false)
	var table: Building = w.add_building(table_t, Defs.B_TABLE, false)
	check(fire != null and not fire.blueprint, "feu de camp installé")
	check(table != null and not table.blueprint, "table installée")

	# fabrication en priorité, pas de cuisine « à l'ancienne » en parallèle,
	# et des colons repus pour ne pas grignoter la production
	for p in Game.pawns:
		p.priorities[Defs.WORK_CRAFT] = 1
		p.priorities[Defs.WORK_COOK] = 1
		p.needs.food = 100.0

	# --- 1. bill verrouillé par la recherche
	table.bills.append({"recipe": "bow", "mode": "until", "target_n": 1,
		"done_n": 0, "paused": false})
	check(table.active_bill() == "", "recette d'arc inactive sans la recherche")
	Game.research.done["bowmaking"] = true
	check(table.active_bill() == "bow", "recette d'arc active après « arcourerie »")

	# --- 2. bill de repas en mode quota : produire exactement 3 puis stop
	fire.bills.append({"recipe": "meal", "mode": "until", "target_n": 3,
		"done_n": 0, "paused": false})
	w.add_item(fire_t, Defs.RICE, 20)
	var craft_on_meal := Game.jobs.find_job_for(Game.pawns[0], Defs.WORK_CRAFT)
	check(craft_on_meal.get("recipe", "") != "meal",
		"le métier Fabrication ne prend pas les bills culinaires")
	var cook_on_meal := Game.jobs.find_job_for(Game.pawns[0], Defs.WORK_COOK)
	check(cook_on_meal.get("recipe", "") == "meal",
		"le métier Cuisine exécute les bills culinaires")
	Game.sim_tick_for(9000)
	var bill: Dictionary = fire.bills[0]
	check(int(bill.get("done_n", 0)) == 3, "3 repas fabriqués (done_n=%d)"
		% int(bill.get("done_n", 0)))
	check(w.total_item(Defs.MEAL) == 3, "exactement 3 repas produits (%d)"
		% w.total_item(Defs.MEAL))
	check(fire.active_bill() == "", "quota atteint : le bill ne produit plus")
	# le riz posé (20 - 3x3 consommés) n'a pas été entamé davantage
	var rice_left := 0
	for s: ItemStack in w.items_at(fire_t):
		if s.id == Defs.RICE:
			rice_left += s.n
	# vague 4 : les manœuvres peuvent entreposer du riz sur le poste (zone de
	# stock) pendant la fenêtre de test — l'invariant est la consommation
	check(rice_left >= 11, "9 riz consommés, >= 11 restent sur le poste (%d)" % rice_left)

	# stabilité : aucune production supplémentaire
	Game.sim_tick_for(3000)
	check(int(fire.bills[0].get("done_n", 0)) == 3, "done_n stable à 3")
	check(w.total_item(Defs.MEAL) == 3, "aucun repas de plus (%d)" % w.total_item(Defs.MEAL))

	# --- 3. bill en pause : rien ne se produit
	fire.bills[0]["paused"] = true
	w.add_item(fire_t, Defs.RICE, 9)
	Game.sim_tick_for(2000)
	check(int(fire.bills[0].get("done_n", 0)) == 3, "un bill en pause ne produit pas")

	# --- 4. arc fabriqué avec qualité (compétence + inspiration)
	Game.sim_tick_for(9000)
	check(int(table.bills[0].get("done_n", 0)) == 1, "arc fabriqué (done_n=%d)"
		% int(table.bills[0].get("done_n", 0)))
	var bow_q := _quality_of("weapon_bow")
	var equipped := false
	for p in Game.pawns:
		if p.weapon == Defs.W_BOW and p.weapon_quality >= 0:
			equipped = true
	check(bow_q >= 0 or equipped,
		"l'arc porte une qualité (sol q=%d, équipé=%s)" % [bow_q, equipped])
	if equipped and bow_q == -2:
		print("OK   (l'arc a été équipé par un colon, qualité portée par le pion)")

	# --- 5. persistance : les bills survivent à un aller-retour (save v6)
	var path := "user://test_bills_v6.save"
	check(SaveLoad.save_game(path, "Test bills v6"), "sauvegarde écrite")
	check(SaveLoad.load_game(path), "rechargement de la sauvegarde")
	var fire2: Building = Game.world.building_at(fire_t)
	check(fire2 != null and fire2.bills.size() == 1
		and int(fire2.bills[0].get("done_n", 0)) == 3
		and bool(fire2.bills[0].get("paused", false)),
		"bill du feu restauré (quota 3 atteint, en pause)")
	var table2: Building = Game.world.building_at(table_t)
	check(table2 != null and int(table2.bills[0].get("done_n", 0)) == 1,
		"bill de la table restauré (arc fabriqué)")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	_finish()

func _finish() -> void:
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
