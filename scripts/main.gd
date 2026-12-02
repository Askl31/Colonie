extends Node2D
## Point d'entrée : monde, caméra, éclairage jour/nuit, interface, entrées joueur.

var cam: CameraRig
var view: WorldView
var hud: HUD
var day_night: CanvasModulate
var dragging := false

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
	Game.new_game()
	cam.center_on(Game.world.cam_start * Defs.TILE)
	if "--screenshot" in OS.get_cmdline_user_args():
		_screenshot_setup()
	elif "--screenshot-menu" in OS.get_cmdline_user_args():
		_screenshot_menu_setup()
	elif "--screenshot-zoom" in OS.get_cmdline_user_args():
		_screenshot_zoom_setup()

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

func _unhandled_input(event: InputEvent) -> void:
	if Game.world == null:
		return
	if hud.is_menu_open() or hud.world_map_panel.is_open():
		if event is InputEventKey and event.pressed and not event.is_echo():
			if (event as InputEventKey).keycode == KEY_ESCAPE:
				if hud.world_map_panel.is_open():
					hud.world_map_panel.close()
				else:
					hud.close_menu()
		return
	if event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		var tile := _mouse_tile()
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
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
			if not hud.get_tool().is_empty():
				hud.cancel_tool()
			elif Game.selected is Pawn and (Game.selected as Pawn).drafted:
				_draft_order_at(tile)
			else:
				Game.deselect()
	elif event is InputEventKey and event.pressed and not event.is_echo():
		match (event as InputEventKey).keycode:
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
				hud._on_save()
			KEY_F9:
				hud._on_load()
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
			KEY_1:
				Game.set_speed(1)
			KEY_2:
				Game.set_speed(2)
			KEY_3:
				Game.set_speed(3)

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
