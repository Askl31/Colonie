extends Node
## Test du menu système (sauvegardes multi-emplacements, commandes, aide, options) et du HUD.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(4242)
	var hud := HUD.new()
	add_child(hud)
	await get_tree().process_frame

	# 1. Sauvegardes multi-emplacements
	var p1 := SaveLoad.slot_path("Test Base Alpha")
	var p2 := SaveLoad.slot_path("Test Base Beta")
	SaveLoad.delete_save(p1)
	SaveLoad.delete_save(p2)

	check(SaveLoad.save_game(p1, "Base Alpha"), "sauvegarde nommée Base Alpha écrite")
	Game.sim_tick_for(300)
	check(SaveLoad.save_game(p2, "Base Beta"), "sauvegarde nommée Base Beta écrite")

	var list := SaveLoad.list_saves()
	var found_a := false
	var found_b := false
	for s in list:
		if s.label == "Base Alpha" and s.pawns == 4:
			found_a = true
		if s.label == "Base Beta" and s.pawns == 4:
			found_b = true
	check(found_a and found_b, "list_saves() retrouve les deux emplacements nommés (%d)" % list.size())

	check(SaveLoad.load_game(p1), "chargement de Base Alpha réussi")
	check(Game.tick == 0, "tick restauré depuis Base Alpha (0)")

	check(SaveLoad.delete_save(p1), "suppression de Base Alpha réussie")
	SaveLoad.delete_save(p2)

	# 2. Ouverture / navigation / fermeture du menu système
	Game.set_speed(2)
	hud.open_menu("saves")
	await get_tree().process_frame
	check(hud.is_menu_open(), "menu système ouvert sur l'onglet Sauvegardes")
	check(Game.speed == 0, "la simulation est mise en pause à l'ouverture du menu")

	for tab in ["controls", "help", "colony", "saves"]:
		hud.open_menu(tab)
		await get_tree().process_frame
		check(hud.system_menu.active_tab == tab, "onglet %s affiché sans erreur" % tab)

	hud.close_menu()
	await get_tree().process_frame
	check(not hud.is_menu_open(), "menu système fermé proprement")
	check(Game.speed == 2, "vitesse x2 restaurée à la fermeture du menu")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
