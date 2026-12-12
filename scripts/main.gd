extends Node2D
## Point d'entrée : monde, caméra, éclairage jour/nuit, interface, entrées joueur.
## Vague 16 : écran de démarrage (MainMenu) — la partie ne démarre plus
## automatiquement au lancement ; le HUD reste caché jusqu'au premier monde,
## puis le menu se referme sur chaque world_changed (nouvelle partie/chargement).
## Pendant le tutoriel guidé, les entrées monde sont filtrées (input_locked).

## Alias de touches du tutoriel (Defs.TUTORIAL_STEPS "allow_keys" → Key).
const KEY_ALIASES := {
	"SPACE": KEY_SPACE, "R": KEY_R, "F5": KEY_F5, "F9": KEY_F9,
	"1": KEY_1, "2": KEY_2, "3": KEY_3, "ESC": KEY_ESCAPE, "F1": KEY_F1,
}

var cam: CameraRig
var view: WorldView
var hud: HUD
var main_menu: MainMenu
var day_night: CanvasModulate
var tutorial_marker: TutorialMarker
var dragging := false
var _last_cam_pos := Vector2.ZERO
var _last_cam_zoom := Vector2.ZERO

func _ready() -> void:
	cam = CameraRig.new()
	add_child(cam)
	view = WorldView.new()
	add_child(view)
	day_night = CanvasModulate.new()
	day_night.name = "DayNight"
	add_child(day_night)
	hud = HUD.new()
	hud.view = view
	add_child(hud)
	# la caméra ne défile pas quand un menu ou la carte du monde est ouvert
	cam.ui_blocked = func() -> bool:
		return hud.is_menu_open() or hud.world_map_panel.is_open()
	tutorial_marker = TutorialMarker.new()
	add_child(tutorial_marker)
	main_menu = MainMenu.new()
	add_child(main_menu)
	# pas encore de monde : HUD invisible, l'écran de démarrage prend la main
	hud.ui_root.visible = false
	Game.world_changed.connect(_on_world_changed)
	if Game.tutorial != null:
		Game.tutorial.step_changed.connect(_on_tutorial_step)
	# modes de capture automatisés (tests/screenshot) : partie libre immédiate,
	# sans passer par l'écran de démarrage
	var args := OS.get_cmdline_user_args()
	if "--screenshot" in args or "--screenshot-menu" in args or "--screenshot-zoom" in args:
		Game.new_game()
	if "--screenshot" in args:
		_screenshot_setup()
	elif "--screenshot-menu" in args:
		_screenshot_menu_setup()
	elif "--screenshot-zoom" in args:
		_screenshot_zoom_setup()
	elif "--screenshot-start" in args:
		# vague 16 : capture de l'écran de démarrage (aucune partie lancée)
		_screenshot_start_setup()
	elif "--screenshot-tutorial" in args:
		# vague 16 : partie tutorée, panneau + anneau + highlight visibles
		Game.new_game()
		Game.tutorial.start()
		_screenshot_tutorial_setup()

func _on_world_changed() -> void:
	## Vague 16 : le menu de démarrage disparaît dès qu'une partie existe
	## (nouvelle partie ou chargement) ; le HUD et la caméra suivent.
	main_menu.hide()
	hud.ui_root.visible = Game.world != null
	if Game.world != null:
		cam.center_on(Game.world.cam_start * Defs.TILE)

func _on_tutorial_step(step: Dictionary) -> void:
	## Vague 16 : anneau pulsant sur la tuile cible de l'étape courante.
	if Game.tutorial == null:
		return
	if step.is_empty() or Game.world == null:
		tutorial_marker.hide_marker()
		return
	var tw: String = String(step.get("target_world", ""))
	if tw == "cam_start":
		tutorial_marker.target_px = Vector2(Game.world.cam_start) * Defs.TILE \
			+ Vector2(Defs.TILE * 0.5, Defs.TILE * 0.5)
		cam.center_on(tutorial_marker.target_px)
	else:
		tutorial_marker.hide_marker()

func _screenshot_setup() -> void:
	## Mode capture : quelques actions visibles, 2 captures, puis arrêt.
	var w := Game.world
	var start := w.cam_start
	w.add_stock_zone(Rect2i(start + Vector2i(-3, 5), Vector2i(5, 4)))
	var put := 0
	for idx in w.plants:
		var p: Plant = w.plants[idx]
		if p.def().kind == "tree" and put < 12:
			var v := w.xy(idx)
			if v.distance_to(start) < 30:
				w.designate("chop", v)
				put += 1
		if put >= 12:
			break
	await get_tree().create_timer(5.0).timeout
	# capture 1 : architecte ouvert + colon sélectionné (HUD complet visible)
	Game.select(Game.pawns[0])
	hud._toggle_menu("architect")
	await get_tree().create_timer(1.0).timeout
	await _capture("user://screenshot_1.png")
	hud._toggle_menu("architect")
	# capture 2 : raid au plus près de l'action (attendre peu : le raid doit
	# être encore en cours au moment de la capture, sinon la bannière disparaît)
	Game.start_raid(4)
	var raider_pos := Game.world.cam_start * Defs.TILE
	for r in Game.raiders:
		r.pos = Vector2(Game.world.cam_start) + Vector2(Game.rng.randf_range(-14.0, -9.0),
				Game.rng.randf_range(-8.0, 8.0))
		raider_pos = r.pos * Defs.TILE
	await get_tree().create_timer(2.0).timeout
	cam.center_on(raider_pos)
	await get_tree().create_timer(1.0).timeout
	await _capture("user://screenshot_2.png")
	# capture 3 : panneau Recherche ouvert, un projet en cours (vague 3)
	Game.research.set_current("fine_cooking")
	Game.research.progress = 420.0
	hud._toggle_menu("research")
	await get_tree().create_timer(0.5).timeout
	await _capture("user://screenshot_3.png")
	# captures vague 8 : Historique, Stats, Assign (fermés entre chaque)
	hud._toggle_menu("research")
	Game.sim_tick_for(15000)
	Game.log_event("Raid repoussé par la colonie.", "raid")
	Game.log_event("Recherche « Cuisine raffinée » achevée.", "research")
	hud._toggle_menu("history")
	await get_tree().create_timer(0.3).timeout
	await _capture("user://screenshot_history.png")
	hud._toggle_menu("stats")
	await get_tree().create_timer(0.3).timeout
	await _capture("user://screenshot_stats.png")
	hud._toggle_menu("assign")
	await get_tree().create_timer(0.3).timeout
	await _capture("user://screenshot_assign.png")
	get_tree().quit(0)

func _screenshot_menu_setup() -> void:
	await get_tree().create_timer(1.0).timeout
	SaveLoad.save_game(SaveLoad.PATH, "Sauvegarde rapide")
	SaveLoad.save_game(SaveLoad.slot_path("Colonie du Fleuve"), "Colonie du Fleuve")
	hud.open_menu("saves")
	await get_tree().create_timer(0.3).timeout
	await _capture("user://screenshot_menu.png")
	get_tree().quit(0)

func _screenshot_zoom_setup() -> void:
	cam.zoom_target = 4.2
	cam.zoom = Vector2(4.2, 4.2)
	await get_tree().create_timer(0.6).timeout
	await _capture("user://screenshot_zoom.png")
	get_tree().quit(0)

func _screenshot_start_setup() -> void:
	## Vague 16 : écran de démarrage seul (le monde n'existe pas encore).
	await get_tree().create_timer(0.8).timeout
	await _capture("user://screenshot_start.png")
	get_tree().quit(0)

func _screenshot_tutorial_setup() -> void:
	## Vague 16 : tutoriel guidé — panneau d'étape, anneau au départ,
	## cadre autour de la barre des colons (étape 1), jeu en pause.
	Game.tutorial.skip_step()   # étape 2 « explorer » (marqueur + pastilles)
	await get_tree().create_timer(0.8).timeout
	await _capture("user://screenshot_tutorial.png")
	get_tree().quit(0)

func _capture(path: String) -> void:
	# Sans pilote de rendu réel (mode --headless), frame_post_draw ne survient
	# jamais : on abandonne la capture au lieu d'attendre indéfiniment.
	if DisplayServer.get_name() == "headless":
		push_warning("capture impossible en mode headless : " + path)
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("capture : ", path)

func _process(_d: float) -> void:
	if Game.world == null:
		return
	# vague 16 : la caméra a bougé → action « explorer » du tutoriel guidé
	if Game.tutorial != null and Game.tutorial.is_active() \
			and (cam.position != _last_cam_pos or cam.zoom != _last_cam_zoom):
		Game.tutorial.action_seen("camera")
	_last_cam_pos = cam.position
	_last_cam_zoom = cam.zoom
	# teinte jour/nuit (aube rosée, jour lumineux, crépuscule ambré, nuit bleu nuit)
	var f := WorldView.day_factor()
	var night := Color(0.36, 0.41, 0.58)
	var day := Color(1.0, 0.99, 0.96)
	var col := night.lerp(day, f)
	if f > 0.03 and f < 0.97:
		col = col.lerp(Color(1.0, 0.78, 0.56), 0.38 * (1.0 - absf(f - 0.5) * 2.0))
	day_night.color = col

func _mouse_tile() -> Vector2i:
	return (get_global_mouse_position() / float(Defs.TILE)).floor()

func _event_tile(screen_pos: Vector2) -> Vector2i:
	return (get_canvas_transform().affine_inverse() * screen_pos / float(Defs.TILE)).floor()

## Vague 16 — tutoriel guidé : Échap/F1, la pause/vitesse (Espace, 1-3) et les
## touches de l'étape courante passent ; les clics souris passent toujours ;
## tout autre événement clavier est avalé tant que l'étape bloque.
func _tutorial_input_allowed(event: InputEvent) -> bool:
	if event is InputEventKey:
		var kev := event as InputEventKey
		var key := kev.keycode
		var phys := kev.physical_keycode
		if key == KEY_ESCAPE or key == KEY_F1 \
				or key == KEY_SPACE or phys == KEY_SPACE \
				or key in [KEY_1, KEY_2, KEY_3, KEY_KP_1, KEY_KP_2, KEY_KP_3] \
				or phys in [KEY_1, KEY_2, KEY_3]:
			return true
		for k in Game.tutorial.allowed_keys():
			if String(k) in KEY_ALIASES and KEY_ALIASES[String(k)] == key:
				return true
		return false
	return true

func _input(event: InputEvent) -> void:
	# Termine un glisser en cours même si le relâchement survient au-dessus d'un panneau HUD.
	if dragging and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			dragging = false
			if Game.world != null and not hud.is_menu_open() and not hud.world_map_panel.is_open():
				hud.apply_tool_rect(view.drag_start, _event_tile(mb.position))
			view.drag_start = Vector2i(-1, -1)
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if Game.world == null:
		return
	# vague 16 : verrouillage des entrées monde pendant le tutoriel
	if Game.tutorial != null and Game.tutorial.input_locked() \
			and not _tutorial_input_allowed(event):
		return
	if hud.is_menu_open() or hud.world_map_panel.is_open():
		if event is InputEventKey and event.pressed and not event.is_echo():
			var mk := (event as InputEventKey).keycode
			var typing := get_viewport().gui_get_focus_owner() is LineEdit
			if mk == KEY_ESCAPE:
				if hud.world_map_panel.is_open():
					hud.world_map_panel.close()
				else:
					hud.close_menu()
			elif mk == KEY_M and not typing and hud.world_map_panel.is_open():
				hud.world_map_panel.close()
			elif mk == KEY_F5 and not typing:
				_quick_save()
			elif mk == KEY_F9 and not typing:
				_quick_load()
		return
	if event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		var tile := _event_tile(e.position)
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				get_viewport().gui_release_focus()
				if hud.get_tool().is_empty():
					_select_at(tile)
				elif not hud.apply_tool_click(tile):
					dragging = true
					view.drag_start = tile
			elif dragging:
				dragging = false
				hud.apply_tool_rect(view.drag_start, tile)
				view.drag_start = Vector2i(-1, -1)
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			get_viewport().gui_release_focus()
			if not hud.get_tool().is_empty():
				hud.cancel_tool()
			elif Game.selected is Pawn and (Game.selected as Pawn).drafted:
				_draft_order_at(tile)
			else:
				Game.deselect()
	elif event is InputEventKey and event.pressed and not event.is_echo():
		var kev := event as InputEventKey
		if get_viewport().gui_get_focus_owner() is LineEdit:
			return
		if hud.active_menu == "orders":
			var order_keys := {
				# R (mobiliser) et M (carte du monde) restent réservés aux raccourcis globaux
				KEY_A: "chop",
				KEY_D: "deconstruct", KEY_C: "hunt", KEY_T: "tame",
				KEY_B: "slaughter", KEY_F: "loot", KEY_X: "cancel",
			}
			if order_keys.has(kev.keycode):
				hud._set_tool({"kind": order_keys[kev.keycode]})
				hud._rebuild_panels()
				return
		match kev.keycode:
			KEY_X:
				hud._set_tool({"kind": "cancel"})
				hud._rebuild_panels()
			KEY_ESCAPE:
				if not hud.get_tool().is_empty():
					hud.cancel_tool()
				elif not hud.active_menu.is_empty():
					hud._toggle_menu(hud.active_menu)
				elif Game.selected != null:
					Game.deselect()
				else:
					hud.open_menu("saves")
			KEY_R:
				# mobiliser / démobiliser le colon (ou l'escouade) sélectionné (comme RimWorld)
				if Game.selected_pawns.size() > 1:
					var any_undrafted := false
					for sp: Pawn in Game.selected_pawns:
						if not sp.dead and not sp.drafted:
							any_undrafted = true
							break
					Game.draft_squad(any_undrafted)
				elif Game.selected is Pawn:
					Game.toggle_draft(Game.selected)
			KEY_F1:
				hud.open_menu("help")
			KEY_H:
				# journal historique de la colonie (vague 8)
				hud._toggle_menu("history")
			KEY_F5:
				_quick_save()
			KEY_F9:
				_quick_load()
			KEY_TAB:
				_cycle_colonist()
			KEY_M:
				# carte du monde (vague 4)
				hud._toggle_menu("world")
			KEY_P:
				# aperçu du réseau électrique (vague 5)
				view.show_power = not view.show_power
				view.power_layer.visible = view.show_power
				if view.show_power:
					view.power_layer.queue_redraw()
			KEY_SPACE:
				Game.set_speed(0 if Game.speed > 0 else 1)
			KEY_1, KEY_KP_1:
				Game.set_speed(1)
			KEY_2, KEY_KP_2:
				Game.set_speed(2)
			KEY_3, KEY_KP_3:
				Game.set_speed(3)
			_:
				# Support AZERTY (touches 1/2/3 du haut sans Maj : physical_keycode)
				match kev.physical_keycode:
					KEY_1:
						Game.set_speed(1)
					KEY_2:
						Game.set_speed(2)
					KEY_3:
						Game.set_speed(3)

## Sauvegarde rapide (F5), utilisable aussi menu ouvert.
func _quick_save() -> void:
	hud._on_save()

## Chargement rapide (F9) : ferme d'abord menu et carte du monde pour garder un état cohérent.
func _quick_load() -> void:
	hud.world_map_panel.close()
	hud.close_menu()
	hud._on_load()

func _cycle_colonist() -> void:
	if Game.pawns.is_empty():
		return
	var idx := Game.pawns.find(Game.selected)
	var next_p: Pawn = Game.pawns[(idx + 1) % Game.pawns.size()]
	Game.select(next_p)
	cam.center_on(next_p.pos * Defs.TILE)

func _draft_order_at(tile: Vector2i) -> void:
	## Clic droit sur colon(s) mobilisé(s) : délègue à Game.draft_squad_order.
	var primary := Game.draft_squad_order(tile)
	if primary != null:
		cam.center_on(primary.pos * Defs.TILE)

func _select_at(tile: Vector2i) -> void:
	var shift := Input.is_key_pressed(KEY_SHIFT)
	# pion sous le curseur ?
	for p in Game.pawns:
		if p.tile() == tile or (p.pos - (Vector2(tile) + Vector2(0.5, 0.5))).length() < 0.7:
			if shift:
				Game.select_add(p)
			else:
				Game.select(p)
			return
	for a in Game.animals:
		if a.tile() == tile or (a.pos - (Vector2(tile) + Vector2(0.5, 0.5))).length() < 0.7:
			Game.select(a)
			return
	for r in Game.raiders:
		if r.tile() == tile or (r.pos - (Vector2(tile) + Vector2(0.5, 0.5))).length() < 0.7:
			Game.select(r)
			return
	for cv in Game.caravans:
		if cv.tile() == tile or (cv.pos - (Vector2(tile) + Vector2(0.5, 0.5))).length() < 0.7:
			Game.select(cv)
			return
	for vis in Game.visitors:
		if vis.tile() == tile or (vis.pos - (Vector2(tile) + Vector2(0.5, 0.5))).length() < 0.7:
			Game.select(vis)
			return
	# quelque chose d'intéressant sur la tuile ?
	var w := Game.world
	if w.building_at(tile) != null or w.plant_at(tile) != null \
			or not w.items_at(tile).is_empty():
		Game.select(tile)
		return
	Game.deselect()
