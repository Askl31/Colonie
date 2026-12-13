extends Node
## Test du retour à l'écran d'accueil depuis le menu système : confirmation
## en deux temps, écran de démarrage visible, HUD caché, jeu en pause,
## tutoriel arrêté, puis nouvelle partie qui referme l'écran et rend le HUD.

var failures := 0
var main: Node2D

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _find_button(node: Node, txt: String) -> Button:
	for c in node.get_children():
		if c is Button and (c as Button).text.begins_with(txt):
			return c
		var r := _find_button(c, txt)
		if r != null:
			return r
	return null

func _ready() -> void:
	main = (load("res://scripts/main.gd") as GDScript).new()
	add_child(main)
	await get_tree().process_frame
	check(main.main_menu.visible and not main.hud.ui_root.visible,
		"démarrage : écran d'accueil visible, HUD caché")

	GameOptions.set_value("seed", "4242")
	main.main_menu._on_new_game(true)   # partie tutorée : couvre l'arrêt du tutoriel
	check(Game.world != null and not main.main_menu.visible and main.hud.ui_root.visible,
		"nouvelle partie : écran fermé, HUD visible")
	check(Game.tutorial.is_active(), "tutoriel en cours avant le retour")
	Game.tutorial.stop(false)
	Game.tutorial.start()
	Game.set_speed(2)
	GameOptions.set_value("tutorial_done", false)

	# bouton + confirmation en deux temps
	main.hud.open_menu("colony")
	var btn := _find_button(main.hud.system_menu, "Écran d'accueil")
	check(btn != null and btn.visible, "bouton « Écran d'accueil » présent dans l'en-tête")
	var sm: SystemMenu = main.hud.system_menu
	var visible_all := true
	for tab in ["saves", "controls", "help", "colony"]:
		sm.open(tab)
		visible_all = visible_all and btn.is_visible_in_tree() and btn.text == "Écran d'accueil"
	check(visible_all, "bouton visible sur chaque onglet")
	btn.pressed.emit()
	sm.open("help")
	check(btn.text == "Écran d'accueil", "changement d'onglet : confirmation réarmée")
	btn.pressed.emit()
	check(main.main_menu.visible == false and main.hud.system_menu.is_open(),
		"1er clic : demande de confirmation, rien ne change")
	check(btn.text.begins_with("Confirmer"), "1er clic : le bouton demande confirmation")
	btn.pressed.emit()
	check(main.main_menu.visible, "confirmation : écran d'accueil visible")
	check(not main.hud.ui_root.visible, "confirmation : HUD caché")
	check(not main.hud.system_menu.is_open(), "confirmation : menu système fermé")
	check(Game.speed == 0, "confirmation : jeu en pause")
	check(not Game.tutorial.is_active(), "confirmation : tutoriel arrêté")
	check(main.main_menu.active_view == "main", "écran d'accueil sur la vue principale")
	check(main.cam.ui_blocked.call() == true, "caméra bloquée derrière l'écran d'accueil")
	check(not bool(GameOptions.get_value("tutorial_done")),
		"tutoriel interrompu non compté comme terminé")

	# nouvelle partie depuis l'écran d'accueil
	main.main_menu._on_new_game(false)
	check(not main.main_menu.visible, "nouvelle partie : écran d'accueil fermé")
	check(main.hud.ui_root.visible, "nouvelle partie : HUD visible")
	check(main.cam.ui_blocked.call() == false, "caméra libérée")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
