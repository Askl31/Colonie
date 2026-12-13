extends Node
## Raccourcis de l'onglet Ordres : chaque lettre affichée active son outil et
## prime sur la caméra (A, D) et sur les raccourcis globaux (R, M) tant que le
## panneau est ouvert ; panneau fermé, comportement inchangé.

var failures := 0
var main: Node2D

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _key_event(key: Key, pressed: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = pressed
	return ev

## Appuie sur la touche (événement + état Input), laisse la caméra traiter une image, relâche.
func _press(key: Key) -> Vector2:
	var before: Vector2 = main.cam.position
	Input.parse_input_event(_key_event(key, true))
	Input.flush_buffered_events()
	main.cam._process(0.1)
	var moved: Vector2 = main.cam.position - before
	Input.parse_input_event(_key_event(key, false))
	Input.flush_buffered_events()
	return moved

func _ready() -> void:
	main = (load("res://scripts/main.gd") as GDScript).new()
	add_child(main)
	await get_tree().process_frame
	GameOptions.set_value("seed", "4242")
	main.main_menu._on_new_game(false)
	Game.tutorial.stop(false)
	await get_tree().process_frame
	var hud = main.hud
	main.cam.center_on(Game.world.cam_start * Defs.TILE)
	main.cam.zoom_target = 1.0
	main.cam.zoom = Vector2.ONE

	# --- panneau fermé : comportement actuel
	hud.close_menu()
	if hud.active_menu != "":
		hud._toggle_menu(hud.active_menu)
	check(hud.active_menu == "", "panneau fermé au départ")
	var mv := _press(KEY_D)
	check(mv.x > 0.0, "panneau fermé : D fait défiler la caméra")
	main.cam.center_on(Game.world.cam_start * Defs.TILE)
	mv = _press(KEY_A)
	check(mv.x < 0.0, "panneau fermé : A fait défiler la caméra")
	check(hud.get_tool().is_empty(), "panneau fermé : A/D ne sélectionnent aucun outil")
	var pawn: Pawn = Game.pawns[0]
	Game.select(pawn)
	var was: bool = pawn.drafted
	_press(KEY_R)
	check(pawn.drafted != was, "panneau fermé : R mobilise toujours")
	_press(KEY_R)
	check(pawn.drafted == was, "panneau fermé : R démobilise")
	check(hud.get_tool().is_empty(), "panneau fermé : R ne sélectionne pas Récolter")
	_press(KEY_M)
	check(hud.active_menu == "world", "panneau fermé : M ouvre la carte du monde")
	hud._toggle_menu("world")

	# --- panneau Ordres ouvert
	hud._toggle_menu("orders")
	check(hud.active_menu == "orders", "panneau Ordres ouvert")
	var expected := {
		KEY_A: "chop", KEY_M: "mine", KEY_R: "harvest", KEY_D: "deconstruct",
		KEY_C: "hunt", KEY_T: "tame", KEY_B: "slaughter", KEY_F: "loot", KEY_X: "cancel",
	}
	for key in expected:
		hud.cancel_tool()
		hud.active_menu = "orders"
		main.cam.center_on(Game.world.cam_start * Defs.TILE)
		var d_before: bool = pawn.drafted
		mv = _press(key)
		var label := OS.get_keycode_string(key)
		check(hud.get_tool().get("kind", "") == expected[key],
			"%s -> outil « %s »" % [label, expected[key]])
		check(mv == Vector2.ZERO, "%s : la caméra ne bouge pas" % label)
		check(hud.active_menu == "orders", "%s : le panneau reste ouvert (comme un clic)" % label)
		check(pawn.drafted == d_before, "%s : pas de mobilisation parasite" % label)
	check(hud.active_menu == "orders", "M/R n'ont pas ouvert la carte ni changé de panneau")

	# les autres touches de défilement restent actives
	main.cam.center_on(Game.world.cam_start * Defs.TILE)
	mv = _press(KEY_LEFT)
	check(mv.x < 0.0, "panneau ouvert : flèche gauche défile toujours")
	mv = _press(KEY_Q)
	check(mv.x < 0.0, "panneau ouvert : Q (AZERTY) défile toujours")
	mv = _press(KEY_RIGHT)
	check(mv.x > 0.0, "panneau ouvert : flèche droite défile toujours")

	# saisie de texte : pas de raccourci
	var le := LineEdit.new()
	add_child(le)
	le.grab_focus()
	hud.cancel_tool()
	hud.active_menu = "orders"
	_press(KEY_A)
	check(hud.get_tool().is_empty(), "LineEdit focus : A n'active pas l'ordre")
	le.queue_free()

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
