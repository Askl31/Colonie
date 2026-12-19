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
		return main_menu.visible or hud.is_menu_open() or hud.world_map_panel.is_open()
	# lettres du panneau Ordres : réservées aux ordres (A et D ne font plus défiler)
	cam.key_reserved = func(keycode: int) -> bool:
		return _orders_hotkeys_active() and ORDER_KEYS.has(keycode)
	tutorial_marker = TutorialMarker.new()
	add_child(tutorial_marker)
	main_menu = MainMenu.new()
	add_child(main_menu)
	add_child(FpsOverlay.new())   # compteur FPS autonome (option « show_fps »)
	# pas encore de monde : HUD invisible, l'écran de démarrage prend la main
	hud.ui_root.visible = false
	hud.system_menu.home_requested.connect(show_start_screen)
	Game.world_changed.connect(_on_world_changed)
	if Game.tutorial != null:
		Game.tutorial.step_changed.connect(_on_tutorial_step)
	# modes de capture automatisés (tests/screenshot) : partie libre immédiate,
	# sans passer par l'écran de démarrage
	var args := OS.get_cmdline_user_args()
	if "--bench-render" in args:
		_bench_render_setup()
		return
	var want_size := _capture_size_arg(args)
	if want_size != Vector2i.ZERO:
		DisplayServer.window_set_size(want_size)
		get_window().size = want_size
	if "--screenshot" in args or "--screenshot-menu" in args or "--screenshot-zoom" in args \
			or "--screenshot-hud" in args:
		Game.new_game()
	if "--screenshot" in args:
		_screenshot_setup()
	elif "--screenshot-hud" in args:
		_screenshot_hud_setup(args)
	elif "--screenshot-menu" in args:
		_screenshot_menu_setup()
	elif "--screenshot-zoom" in args:
		_screenshot_zoom_setup()
	elif "--screenshot-graphics" in args:
		_screenshot_graphics_setup(false)
	elif "--screenshot-graphics-game" in args:
		Game.new_game()
		_screenshot_graphics_setup(true)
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

func show_start_screen() -> void:
	## Retour à l'écran de démarrage depuis le menu système : simulation en pause,
	## panneaux/outils/tutoriel fermés, HUD caché. Le monde reste figé derrière
	## l'écran (opaque) ; les entrées monde sont bloquées tant qu'il est visible
	## (cam.ui_blocked, _input, _unhandled_input). Continuer / Charger /
	## Nouvelle partie / Tutoriel referment l'écran via world_changed.
	hud.close_menu()
	hud.world_map_panel.close()
	if not hud.active_menu.is_empty():
		hud._toggle_menu(hud.active_menu)
	hud.cancel_tool()
	dragging = false
	view.drag_start = Vector2i(-1, -1)
	Game.deselect()
	if Game.tutorial != null:
		Game.tutorial.reset()   # pas stop() : ne marque pas le tutoriel comme terminé
	Game.set_speed(0)
	hud.ui_root.visible = false
	main_menu.show_view("main")
	main_menu.show()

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

## ---------------------------------------------------------------- banc de rendu
## `-- --bench-render [--bench-seconds=N]` : grosse base sur graine fixe, vitesse x2,
## caméra sur un trajet fixe (pan + zoom). Imprime ms/frame moyen et p95, draw calls.
var _bench_on := false
var _bench_t := 0.0
var _bench_dur := 20.0
var _bench_warm := 2.0
var _bench_frames: Array = []     # delta (ms)
var _bench_proc: Array = []       # Performance.TIME_PROCESS (ms)
var _bench_calls: Array = []
var _bench_cpu: Array = []      # temps CPU de rendu (ms)
var _bench_gpu: Array = []
var _bench_center := Vector2.ZERO
var _bench_stats := 0

func _bench_render_setup() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bench-seconds="):
			_bench_dur = float(a.substr(16))
	Game.new_game(4242)
	var w := Game.world
	var s := w.cam_start
	var kinds: Array = [Defs.B_BED, Defs.B_TABLE, Defs.B_STOOL, Defs.B_CHESS, Defs.B_TV,
			Defs.B_WALL_WOOD, Defs.B_FIRE, Defs.B_WALL_STONE, Defs.B_SHELF]
	var n := 0
	for dy in range(-22, 23):
		for dx in range(-22, 23):
			var v := s + Vector2i(dx, dy)
			if not w.in_bounds(v) or w.buildings.has(w.idx_of(v)) or w.t_at(v) == Defs.WATER:
				continue
			var m := (dx * 7 + dy * 3 + 1000) % 5
			if m == 0:
				w.add_building(v, kinds[n % kinds.size()], n % 11 == 0)
				n += 1
			elif m == 2 and (dx + dy) % 3 == 0:
				w.add_item(v, Defs.WOOD if n % 2 == 0 else Defs.STEEL, 5 + n % 40)
				n += 1
	# réseau électrique : câbles, éoliennes, lampes (halos)
	for dx in range(-20, 21):
		var v := s + Vector2i(dx, 24)
		if w.in_bounds(v) and not w.buildings.has(w.idx_of(v)):
			w.add_building(v, Defs.B_CABLE, false)
			if dx % 4 == 0:
				var vl := v + Vector2i(0, -1)
				if not w.buildings.has(w.idx_of(vl)):
					w.add_building(vl, Defs.B_LAMP, false)
				var vw := v + Vector2i(0, 1)
				if not w.buildings.has(w.idx_of(vw)):
					w.add_building(vw, Defs.B_WIND, false)
	w.add_stock_zone(Rect2i(s + Vector2i(-3, 5), Vector2i(8, 6)))
	w.add_stock_zone(Rect2i(s + Vector2i(-30, -30), Vector2i(10, 8)))
	w.add_grow_zone(Rect2i(s + Vector2i(8, -10), Vector2i(10, 8)), "rice")
	w.add_pen_zone(Rect2i(s + Vector2i(-18, 8), Vector2i(8, 6)))
	var d := 0
	for idx in w.plants:
		var p: Plant = w.plants[idx]
		if p.def().kind == "tree" and d < 200 and w.xy(idx).distance_to(s) < 45:
			w.designate("chop" if d % 2 == 0 else "harvest", w.xy(idx))
			d += 1
	for idx in w.buildings:
		var b: Building = w.buildings[idx]
		if b.natural and d < 400 and w.xy(idx).distance_to(s) < 40 and idx % 3 == 0:
			w.designate("mine", w.xy(idx))
			d += 1
	view.prof_enabled = true
	Game.stats_changed.connect(func(): _bench_stats += 1)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	Game.set_speed(0 if "--bench-pause" in OS.get_cmdline_user_args() else 2)
	_bench_center = Vector2(s) * float(Defs.TILE)
	cam.center_on(_bench_center)
	cam.zoom_target = 1.75
	cam.zoom = Vector2(1.75, 1.75)
	hud.ui_root.visible = true
	main_menu.hide()
	print("BENCH-RENDER base : bâtiments=%d zones=%d désignations=%d piles=%d" % [
			w.buildings.size(), w.stock_zones.size() + w.grow_zones.size() + w.pen_zones.size(), d, w.items.size()])
	if "--bench-shot" in OS.get_cmdline_user_args():
		_bench_shots()
		return
	_bench_on = true

## `--bench-shot` : captures déterministes (graine fixe) jour/nuit, pour comparer deux versions du rendu.
func _bench_shots() -> void:
	Game.set_speed(0)
	var s := Vector2(Game.world.cam_start) * float(Defs.TILE)
	Game.select(Game.pawns[0])
	var views: Array = [
		[15000, Vector2.ZERO, 1.75], [15000, Vector2(0, 20), 3.5],
		[42500, Vector2.ZERO, 1.75], [42500, Vector2(0, 22), 2.5], [42500, Vector2(-8, -4), 3.0],
		[15000, Vector2(10, 5), 0.6], [15000, Vector2(-20, -15), 1.2]]
	var i := 0
	for v in views:
		Game.tick = int(v[0])
		cam.center_on(s + v[1] * float(Defs.TILE))
		cam.zoom_target = v[2]
		cam.zoom = Vector2(v[2], v[2])
		await get_tree().create_timer(1.0).timeout
		await _capture("user://bench_shot_%d.png" % i)
		i += 1
	get_tree().quit(0)

func _bench_step(delta: float) -> void:
	_bench_t += delta
	var u := maxf(0.0, _bench_t - _bench_warm) / _bench_dur
	# trajet fixe : cercle large + oscillation de zoom
	var ang := u * TAU * 1.5
	var rad := 14.0 * float(Defs.TILE) * (0.5 + 0.5 * sin(u * TAU))
	cam.position = _bench_center + Vector2(cos(ang), sin(ang)) * (rad + 6.0 * float(Defs.TILE))
	var z := 1.9 + 1.1 * sin(u * TAU * 2.0)
	cam.zoom_target = z
	cam.zoom = Vector2(z, z)
	if _bench_t < _bench_warm:
		return
	if _bench_frames.is_empty():
		view.prof_us.clear()
		view.prof_calls.clear()
	_bench_frames.append(delta * 1000.0)
	_bench_proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_bench_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu())
	_bench_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	_bench_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if u >= 1.0:
		_bench_on = false
		_bench_report()
		get_tree().quit(0)

func _bench_report() -> void:
	var fr := _bench_frames.duplicate()
	fr.sort()
	var pr := _bench_proc.duplicate()
	pr.sort()
	var cl := _bench_calls.duplicate()
	cl.sort()
	var cpu := _bench_cpu.duplicate()
	cpu.sort()
	var gpu := _bench_gpu.duplicate()
	gpu.sort()
	var sc := 0.0
	var sg := 0.0
	for i in cpu.size():
		sc += cpu[i]
		sg += gpu[i]
	var n := fr.size()
	print("BENCH-RENDER rendu CPU ms moy=%.2f p95=%.2f | GPU ms moy=%.2f p95=%.2f" % [sc / n, cpu[mini(n - 1, int(float(n) * 0.95))], sg / n, gpu[mini(n - 1, int(float(n) * 0.95))]])
	var sum := 0.0
	var sump := 0.0
	var sumc := 0.0
	for i in n:
		sum += fr[i]
		sump += pr[i]
		sumc += cl[i]
	var i95 := mini(n - 1, int(float(n) * 0.95))
	print("BENCH-RENDER frames=%d  frame ms moy=%.2f p95=%.2f | process ms moy=%.2f p95=%.2f | draw calls moy=%.0f p95=%.0f max=%.0f" % [
			n, sum / n, fr[i95], sump / n, pr[i95], sumc / n, cl[i95], cl[n - 1]])
	print("BENCH-RENDER stats_changed émis : %d fois" % _bench_stats)
	var h0 := Time.get_ticks_usec()
	for i in 30:
		hud._on_stats()
	var h1 := Time.get_ticks_usec()
	for i in 30:
		hud._refresh_colony_alerts()
	var h2 := Time.get_ticks_usec()
	print("BENCH-RENDER HUD _on_stats=%.3f ms  _refresh_colony_alerts=%.3f ms" % [float(h1 - h0) / 30000.0, float(h2 - h1) / 30000.0])
	print("BENCH-RENDER noeuds=%d" % [get_tree().get_node_count()])
	for k in view.prof_us:
		print("BENCH-RENDER prof %s : %.3f ms/frame (%d appels)" % [k,
				float(view.prof_us[k]) / 1000.0 / maxf(1.0, float(n)), view.prof_calls.get(k, 0)])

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

func _screenshot_graphics_setup(in_game: bool) -> void:
	## Capture du panneau Graphismes : écran de démarrage (options) ou menu système en jeu.
	var fps_before: bool = bool(GameOptions.get_value("show_fps"))
	GameOptions.set_value("show_fps", true)
	if in_game:
		hud.open_menu("graphics")
		await get_tree().create_timer(0.6).timeout
		await _capture("user://screenshot_graphics_game.png")
	else:
		main_menu.show_view("graphics")
		await get_tree().create_timer(0.8).timeout
		await _capture("user://screenshot_graphics.png")
	GameOptions.set_value("show_fps", fps_before)   # ne pas laisser la capture modifier les options du joueur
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
	if _bench_on:
		_bench_step(_d)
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

## Raccourcis du panneau « ORDRES DE COLONIE » (lettre affichée -> outil), actifs panneau ouvert.
const ORDER_KEYS := {
	KEY_A: "chop", KEY_M: "mine", KEY_R: "harvest", KEY_D: "deconstruct",
	KEY_C: "hunt", KEY_T: "tame", KEY_B: "slaughter", KEY_F: "loot", KEY_X: "cancel",
}

## Raccourcis des onglets du bas (touches libres : F2-F4, F6-F8) ; H et M existent déjà plus bas.
## Affichés dans les badges/infobulles via HUD.TAB_KEYS.
const TAB_HOTKEYS := {
	KEY_F2: "architect", KEY_F3: "orders", KEY_F4: "zones",
	KEY_F6: "work", KEY_F7: "schedule", KEY_F8: "research",
}

## Vrai si le panneau Ordres est ouvert et qu'aucune saisie de texte n'a le focus.
func _orders_hotkeys_active() -> bool:
	return hud != null and hud.active_menu == "orders" \
		and not (get_viewport().gui_get_focus_owner() is LineEdit)

func _input(event: InputEvent) -> void:
	# Termine un glisser en cours même si le relâchement survient au-dessus d'un panneau HUD.
	if dragging and not main_menu.visible and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			dragging = false
			if Game.world != null and not hud.is_menu_open() and not hud.world_map_panel.is_open():
				hud.apply_tool_rect(view.drag_start, _event_tile(mb.position))
			view.drag_start = Vector2i(-1, -1)
			get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if Game.world == null or main_menu.visible:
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
		# Panneau Ordres ouvert : ses lettres priment sur la caméra et les raccourcis globaux (R, M).
		if _orders_hotkeys_active() and ORDER_KEYS.has(kev.keycode) \
				and not kev.ctrl_pressed and not kev.alt_pressed and not kev.meta_pressed:
			hud._set_tool({"kind": ORDER_KEYS[kev.keycode]})
			hud._rebuild_panels()
			get_viewport().set_input_as_handled()
			return
		if TAB_HOTKEYS.has(kev.keycode) and not kev.ctrl_pressed and not kev.alt_pressed \
				and not kev.meta_pressed:
			hud._toggle_menu(TAB_HOTKEYS[kev.keycode])
			get_viewport().set_input_as_handled()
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

## `-- --screenshot-hud [--capture-size=1600x900] [--capture-prefix=hud]` :
## base, colon sélectionné, panneau Travail, Architecte → user://<prefix>_<WxH>_*.png
func _capture_size_arg(args: PackedStringArray) -> Vector2i:
	for a in args:
		if a.begins_with("--capture-size="):
			var p := a.substr(15).to_lower().split("x")
			if p.size() == 2 and p[0].is_valid_int() and p[1].is_valid_int():
				return Vector2i(int(p[0]), int(p[1]))
	return Vector2i.ZERO

func _screenshot_hud_setup(args: PackedStringArray) -> void:
	for i in 8:
		await get_tree().process_frame   # laisse la fenêtre se redimensionner
	var sz := get_viewport().get_visible_rect().size
	var tag := "%dx%d" % [int(sz.x), int(sz.y)]
	print("taille viewport : ", tag)
	await get_tree().create_timer(2.0).timeout
	await _capture("user://hud_%s_1_base.png" % tag)
	Game.select(Game.pawns[0])
	await get_tree().create_timer(0.4).timeout
	await _capture("user://hud_%s_2_inspecteur.png" % tag)
	hud._toggle_menu("work")
	await get_tree().create_timer(0.5).timeout
	await _capture("user://hud_%s_3_travail.png" % tag)
	hud._toggle_menu("work")
	hud._toggle_menu("architect")
	await get_tree().create_timer(0.5).timeout
	await _capture("user://hud_%s_4_architecte.png" % tag)
	get_tree().quit(0)
