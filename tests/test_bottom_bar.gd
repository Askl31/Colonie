extends Node
## Barre du bas (noms complets, groupes, icônes distinctes), raccourcis des onglets, Architecte à
## catégories coexistant avec l'inspecteur, bandeau MODE positionné selon le panneau ouvert.

var failures := 0
var main: Node2D

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _press(key: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = true
	main._unhandled_input(ev)

func _ready() -> void:
	main = (load("res://scripts/main.gd") as GDScript).new()
	add_child(main)
	await get_tree().process_frame
	GameOptions.set_value("seed", "4242")
	main.main_menu._on_new_game(false)
	Game.tutorial.stop(false)
	await get_tree().process_frame
	var hud = main.hud

	# --- clés et conteneur conservés
	var keys := ["orders", "zones", "work", "schedule", "assign", "animals", "restrictions",
			"research", "factions", "quests", "history", "stats", "world"]
	var same: bool = hud.menu_buttons.size() == keys.size()
	for k in keys:
		same = same and hud.menu_buttons.has(k)
	check(same, "menu_buttons : les 13 clés d'origine")
	check(hud.tab_dock != null and hud.architect_button != null, "tab_dock et architect_button présents")

	# --- noms complets, sans abréviation
	var names := {"schedule": "Planning", "research": "Recherche", "factions": "Factions",
			"history": "Historique", "assign": "Tenues", "restrictions": "Accès"}
	for k in names:
		check((hud.menu_buttons[k] as Button).text == names[k], "onglet %s : nom complet « %s »" % [k, names[k]])
	for k in keys:
		check(not (hud.menu_buttons[k] as Button).text.ends_with("."), "onglet %s : pas d'abréviation avec point" % k)

	# --- 3 groupes séparés
	var seps := 0
	for c in hud.tab_bar.get_children():
		if c is VSeparator:
			seps += 1
	check(seps == 2, "deux séparateurs : trois groupes d'onglets")

	# --- icônes distinctes
	var t_fac: Texture2D = (hud.menu_buttons["factions"] as Button).icon
	var t_wor: Texture2D = (hud.menu_buttons["world"] as Button).icon
	var t_que: Texture2D = (hud.menu_buttons["quests"] as Button).icon
	check(t_fac != t_wor and t_que != TexGen.ui_icon("help") and t_fac != t_que,
			"icônes Factions, Monde et Quêtes distinctes (et Quêtes ≠ Aide)")

	# --- raccourcis : jamais une touche déjà prise
	var taken := [KEY_A, KEY_D, KEY_C, KEY_T, KEY_B, KEY_F, KEY_X, KEY_M, KEY_R, KEY_H, KEY_P, KEY_TAB,
			KEY_SPACE, KEY_1, KEY_2, KEY_3, KEY_ESCAPE, KEY_F1, KEY_F5, KEY_F9, KEY_W, KEY_Z, KEY_S, KEY_Q]
	var free := true
	for k in main.TAB_HOTKEYS:
		free = free and not (k in taken) and not main.ORDER_KEYS.has(k)
	check(free, "TAB_HOTKEYS n'écrase aucune touche existante")
	var consistent := true
	for k in main.TAB_HOTKEYS:
		consistent = consistent and HUD.TAB_KEYS.get(main.TAB_HOTKEYS[k], "") == OS.get_keycode_string(k)
	check(consistent, "touches affichées (HUD.TAB_KEYS) = touches actives (main.TAB_HOTKEYS)")
	for k in main.TAB_HOTKEYS:
		var menu: String = main.TAB_HOTKEYS[k]
		if hud.active_menu != "":
			hud._toggle_menu(hud.active_menu)
		_press(k)
		check(hud.active_menu == menu, "%s ouvre « %s »" % [OS.get_keycode_string(k), menu])
		_press(k)
		check(hud.active_menu == "", "%s referme « %s »" % [OS.get_keycode_string(k), menu])
	var tip: String = (hud.menu_buttons["work"] as Button).tooltip_text
	check(tip.contains("F6"), "infobulle de Travail : raccourci F6")

	# --- Architecte + inspecteur coexistent
	Game.select(Game.pawns[0])
	await get_tree().process_frame
	hud._toggle_menu("architect")
	await get_tree().process_frame
	check(hud.architect_panel.visible and hud.inspect_panel.visible, "Architecte et inspecteur visibles ensemble")
	check(hud.architect_panel.offset_left >= 332.0, "Architecte à droite de l'inspecteur (x=%.0f)" % hud.architect_panel.offset_left)
	check(hud.architect_panel.offset_left >= hud.inspect_panel.offset_right, "aucun chevauchement des deux panneaux")

	# --- catégories
	var arch: HudArchitect = hud._m_architect
	check(arch._tabs_row.get_child_count() == Defs.BUILD_MENU.size(), "une rangée d'onglets de catégories")
	var first_count: int = hud.arch_list.get_child_count()
	(arch._tabs_row.get_child(1) as Button).pressed.emit()
	check(arch.arch_cat == 1, "clic sur l'onglet de catégorie : catégorie 1")
	hud.arch_filter = "lit"
	hud._rebuild_architect_menu()
	check(hud.arch_list.get_child_count() >= 1, "recherche : résultats toutes catégories")
	hud.arch_filter = ""
	arch.arch_cat = 0
	hud._rebuild_architect_menu()
	check(hud.arch_list.get_child_count() >= 1 and first_count >= 1, "catégorie sans recherche : cartes affichées")

	# --- bandeau MODE
	hud._set_tool({"kind": "build", "def_id": Defs.B_WALL_WOOD})
	check(hud.hint_panel.visible and hud.tool_hint.text.begins_with("MODE") and hud.tool_hint.text.contains("Échap"),
			"bandeau MODE visible avec l'Architecte")
	# (comportement voulu : le bandeau se place AU-DESSUS de l'Architecte, pas à sa droite, pour ne pas
	# recouvrir le journal / le survol bas-droite)
	check(hud.hint_panel.offset_left >= hud.architect_panel.offset_left and hud.hint_panel.offset_bottom <= hud.architect_panel.offset_top,
			"bandeau MODE au-dessus de l'Architecte")
	hud._toggle_menu("work")
	check(hud.hint_panel.visible and hud.tool_hint.text.contains("Échap"), "bandeau MODE (compact) visible avec un grand panneau")
	check(hud.hint_panel.anchor_top == 0.0, "bandeau compact ancré en haut")
	hud._toggle_menu("work")
	hud.cancel_tool()
	check(not hud.hint_panel.visible, "outil annulé : bandeau masqué")

	# --- adaptation de la barre : jamais de nom rogné
	hud._layout_tabs()
	var clipped := false
	for k in keys:
		clipped = clipped or (hud.menu_buttons[k] as Button).clip_text
	check(not clipped, "aucun onglet en clip_text")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
