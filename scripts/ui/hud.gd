class_name HUD
extends CanvasLayer
## Interface façon RimWorld (ardoise sombre, liserés laiton, portraits HD, icônes dédiées) :
##   haut-gauche : barre des colons · haut-droite : ressources + alertes
##   bas-droite : temps/vitesse/sauvegarde · bas-gauche : Architecte + inspection
##   bas-centre : onglets Ordres / Zones / Travail (grande table)

const C_BG := Color(0.105, 0.115, 0.130, 0.95)
const C_CARD := Color(0.155, 0.168, 0.190, 0.96)
const C_CARD_HOVER := Color(0.225, 0.240, 0.265, 0.98)
const C_CARD_ACT := Color(0.255, 0.225, 0.155, 0.98)
const C_BORDER := Color(0.39, 0.36, 0.30, 0.95)
const C_BORDER_HOVER := Color(0.66, 0.58, 0.42, 1.0)
const C_GOLD := Color(0.92, 0.76, 0.34, 1.0)
const C_TEXT := Color(0.94, 0.91, 0.86)
const C_MUTED := Color(0.66, 0.64, 0.59)

var view: WorldView = null

# --- éléments
var ui_root: Control
var colonist_bar: HBoxContainer
var draft_bar: HBoxContainer
var right_column: VBoxContainer
var resource_panel: PanelContainer
var resource_rows := {}
var alert_panel: Button
var alert_label: Label
var colony_alerts_box: VBoxContainer
var lesson_panel: PanelContainer
var lesson_title: Label
var lesson_body: Label
var tutorial_panel: TutorialPanel     # vague 16 : tutoriel guidé
var hover_panel: PanelContainer
var hover_label: Label
var system_menu: SystemMenu
var world_map_panel: WorldMapPanel
var time_panel: PanelContainer
var day_icon: TextureRect
var date_label: Label
var weather_label: Label
var speed_buttons: Array = []
var architect_button: Button
var bottom_bar: HBoxContainer
var tab_dock: PanelContainer
var tab_bar: HBoxContainer
var architect_panel: PanelContainer
var sub_panel: PanelContainer
var sub_content: VBoxContainer
var work_panel: PanelContainer
var work_content: VBoxContainer
var schedule_panel: PanelContainer
var schedule_content: VBoxContainer
var research_panel: PanelContainer
var research_content: VBoxContainer
var faction_panel: PanelContainer
var faction_content: VBoxContainer
var quest_panel: PanelContainer
var quest_content: VBoxContainer
var animals_panel: PanelContainer
var animals_content: VBoxContainer
var restrictions_panel: PanelContainer
var restrictions_content: VBoxContainer
var assign_panel: PanelContainer
var assign_content: VBoxContainer
var history_panel: PanelContainer
var history_content: VBoxContainer
var stats_panel: PanelContainer
var stats_content: VBoxContainer
var trade_panel: PanelContainer
var trade_content: VBoxContainer
var trade_caravan: Caravan = null
var inspect_panel: PanelContainer
var inspect_content: VBoxContainer
var toast_panel: PanelContainer
var toast_label: Label
var hint_panel: PanelContainer
var tool_hint: Label

var active_menu := ""        # "", "architect", "zones", "orders", "work", "schedule",
                             # "assign", "animals", "restrictions", "research",
                             # "factions", "quests", "history", "stats", "world"
var menu_buttons := {}
var tool := {}
var toast_until := 0  # échéance en ms réelles (Time.get_ticks_msec)
var _inspect_next_ms := 0
var _prev_raider_count := 0
# vague 8 : filtres de recherche & arborescence Travail
var _arch_filter := ""
var _arch_search: LineEdit = null
var _arch_list: VBoxContainer = null
var _animals_filter := ""
var _animals_search: LineEdit = null
var _trade_filter := ""
var _trade_search: LineEdit = null
var _bills_filter := ""
var _history_filter := "all"
var _expanded_pawns := {}
var _last_work_sig := ""

class StatsGraph extends Control:
	## Tracé multi-séries de l'évolution de la colonie (nourriture, pop, argent, réputation).
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.075, 0.085, 0.10, 0.96))
		draw_rect(r, Color(0.39, 0.36, 0.30, 0.8), false, 1.0)
		var pad_l := 12.0
		var pad_r := 12.0
		var pad_t := 12.0
		var pad_b := 18.0
		var gw := maxf(20.0, size.x - pad_l - pad_r)
		var gh := maxf(20.0, size.y - pad_t - pad_b)
		for g in 5:
			var gy := pad_t + gh * float(g) / 4.0
			draw_line(Vector2(pad_l, gy), Vector2(pad_l + gw, gy), Color(0.30, 0.32, 0.36, 0.45), 1.0)
		var pts: Array = Game.stats_history
		if pts.is_empty():
			draw_string(ThemeDB.fallback_font, Vector2(pad_l + 8, size.y * 0.5),
				"En attente d'échantillons (collecte toutes les 6 h).", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.66, 0.64, 0.59))
			return
		var series := [
			["food", Color(0.42, 0.86, 0.46), 10.0],
			["pop", Color(0.45, 0.78, 0.98), 4.0],
			["silver", Color(0.95, 0.80, 0.34), 100.0],
			["goodwill", Color(0.94, 0.52, 0.48), 50.0],
		]
		for s in series:
			var key: String = s[0]
			var col: Color = s[1]
			var min_v := 0.0 if key != "goodwill" else -100.0
			var max_v := float(s[2])
			for pt: Dictionary in pts:
				max_v = maxf(max_v, float(pt.get(key, 0)))
				min_v = minf(min_v, float(pt.get(key, 0)))
			var span := maxf(1.0, max_v - min_v)
			if pts.size() == 1:
				var ny := pad_t + gh * (1.0 - clampf((float(pts[0].get(key, 0)) - min_v) / span, 0.0, 1.0))
				draw_circle(Vector2(pad_l + 4.0, ny), 3.5, col)
			else:
				var line := PackedVector2Array()
				for i in pts.size():
					var nx := pad_l + gw * float(i) / float(pts.size() - 1)
					var ny := pad_t + gh * (1.0 - clampf((float(pts[i].get(key, 0)) - min_v) / span, 0.0, 1.0))
					line.append(Vector2(nx, ny))
				draw_polyline(line, col, 2.0, true)

# ================================================================ fabrique de style

static func style_panel(bg := C_BG, border := C_BORDER, radius := 5, pad := 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.shadow_color = Color(0, 0, 0, 0.52)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 2)
	return sb

static func style_button(bg: Color, border: Color, pad_x := 10, pad_y := 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(4)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

func _apply_button_styles(b: Button, active := false) -> void:
	b.focus_mode = Control.FOCUS_NONE
	var px: int = int(b.get_meta("pad_x", 10))
	var py: int = int(b.get_meta("pad_y", 5))
	b.add_theme_stylebox_override("normal", style_button(
			C_CARD_ACT if active else C_CARD, C_GOLD if active else C_BORDER, px, py))
	b.add_theme_stylebox_override("hover", style_button(C_CARD_HOVER, C_BORDER_HOVER, px, py))
	b.add_theme_stylebox_override("pressed", style_button(C_CARD_ACT, C_GOLD, px, py))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _button(text: String, cb: Callable, fs := 13) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = text
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", C_GOLD)
	_apply_button_styles(b)
	b.pressed.connect(cb)
	return b

func _tab_button(text: String, icon_name: String, cb: Callable, fs := 14) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = text
	b.icon = TexGen.ui_icon(icon_name)
	b.expand_icon = false
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_constant_override("h_separation", 8)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.94, 0.72))
	_apply_button_styles(b)
	b.custom_minimum_size = Vector2(0, 38)
	b.pressed.connect(cb)
	return b

func _label(text: String, fs := 13, col := C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l

func _hint(text: String) -> Label:
	var l := _label(text, 12, C_MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(460, 0)
	return l

func _divider() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 1)
	r.color = Color(0.45, 0.42, 0.36, 0.35)
	return r

func _anchored(control: Control, l: float, t: float, r: float, b: float,
		ol := 0, ot := 0, orr := 0, ob := 0) -> void:
	control.anchor_left = l
	control.anchor_top = t
	control.anchor_right = r
	control.anchor_bottom = b
	control.offset_left = ol
	control.offset_top = ot
	control.offset_right = orr
	control.offset_bottom = ob

# ================================================================ construction

func _search_box(placeholder: String, initial: String, on_changed: Callable) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.text = initial
	le.clear_button_enabled = true
	le.add_theme_font_size_override("font_size", 11)
	le.add_theme_color_override("font_color", C_TEXT)
	le.add_theme_stylebox_override("normal", style_button(Color(0.07, 0.08, 0.095), C_BORDER, 8, 4))
	le.add_theme_stylebox_override("focus", style_button(Color(0.08, 0.09, 0.11), C_GOLD, 8, 4))
	le.text_changed.connect(on_changed)
	return le

func _ready() -> void:
	layer = 10
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Thème global pour infobulles soignées façon RimWorld
	var theme := Theme.new()
	theme.set_stylebox("panel", "TooltipPanel", style_panel(Color(0.08, 0.09, 0.105, 0.97), C_GOLD, 4, 7))
	theme.set_color("font_color", "TooltipLabel", C_TEXT)
	theme.set_font_size("font_size", "TooltipLabel", 12)
	ui_root.theme = theme
	add_child(ui_root)

	_build_colonist_bar()
	_build_draft_bar()
	_build_right_column()
	_build_toast()
	_build_tool_hint()
	_build_hover_readout()
	_build_bottom_tabs()
	_build_time_panel()
	_build_architect_panel()
	_build_sub_panel()
	_build_work_panel()
	_build_schedule_panel()
	_build_research_panel()
	_build_faction_panel()
	_build_quest_panel()
	_build_animals_panel()
	_build_restrictions_panel()
	_build_assign_panel()
	_build_history_panel()
	_build_stats_panel()
	_build_trade_panel()
	_build_inspect()

	system_menu = SystemMenu.new()
	system_menu.toast_requested.connect(show_toast)
	ui_root.add_child(system_menu)

	world_map_panel = WorldMapPanel.new()
	ui_root.add_child(world_map_panel)
	world_map_panel.closed.connect(_on_world_map_closed)

	# vague 16 : panneau du tutoriel guidé (plein écran, filtre IGNORE —
	# n'intercepte que les clics sur ses propres boutons)
	tutorial_panel = TutorialPanel.new()
	ui_root.add_child(tutorial_panel)
	if Game.tutorial != null:
		Game.tutorial.step_changed.connect(_on_tutorial_step)

	Game.stats_changed.connect(_on_stats)
	Game.selection_changed.connect(_refresh_inspect)
	Game.speed_changed.connect(_refresh_speed)
	Game.raid_changed.connect(_on_raid_changed)
	Game.quest_changed.connect(func():
		if quest_panel.visible:
			_rebuild_quest_panel())
	Game.history_logged.connect(func(_entry):
		if history_panel.visible:
			_rebuild_history_panel())
	Game.toast_requested.connect(show_toast)
	Game.lesson_unlocked.connect(func(_lesson): _refresh_lesson())
	Game.draft_changed.connect(func():
		_refresh_colonist_bar()
		_refresh_draft_bar()
		_refresh_inspect())
	Game.world_changed.connect(func():
		active_menu = ""
		sub_panel.visible = false
		work_panel.visible = false
		schedule_panel.visible = false
		assign_panel.visible = false
		research_panel.visible = false
		faction_panel.visible = false
		quest_panel.visible = false
		animals_panel.visible = false
		restrictions_panel.visible = false
		history_panel.visible = false
		stats_panel.visible = false
		trade_panel.visible = false
		trade_caravan = null
		architect_panel.visible = false
		architect_button.button_pressed = false
		_apply_button_styles(architect_button, false)
		for m in menu_buttons:
			menu_buttons[m].button_pressed = false
			_apply_button_styles(menu_buttons[m], false)
		if world_map_panel.is_open():
			world_map_panel.close()
		_clear_tool()
		_on_stats())

# La carte du monde a été fermée (Échap / bouton Fermer) : resynchronise l'onglet.
# (Si la fermeture vient de _toggle_menu, active_menu n'est déjà plus "world".)
func _on_world_map_closed() -> void:
	if active_menu != "world":
		return
	active_menu = ""
	for m in menu_buttons:
		menu_buttons[m].button_pressed = false
		_apply_button_styles(menu_buttons[m], false)
	_refresh_tool_hint()

func _process(_d: float) -> void:
	# le toast suit le temps réel (le tick n'avance pas en pause)
	if toast_panel.visible and Time.get_ticks_msec() > toast_until:
		toast_panel.visible = false
	# inspecteur : rafraîchissement léger ~2 fois/s (jeu non en pause)
	if Game.selected != null and Game.speed > 0 and inspect_panel.visible:
		var now := Time.get_ticks_msec()
		if now >= _inspect_next_ms:
			_inspect_next_ms = now + 500
			# pas de reconstruction sous la souris : évite de perdre un clic en cours
			var over := inspect_panel.get_global_rect().has_point(inspect_panel.get_global_mouse_position())
			if not over and (Game.selected is Pawn or Game.selected is Animal):
				_refresh_inspect()
	if Game.world != null and day_icon != null:
		var is_day := WorldView.day_factor() >= 0.45
		day_icon.texture = TexGen.ui_icon("sun" if is_day else "moon")
	_refresh_hover_readout()

func open_menu(tab := "saves") -> void:
	if system_menu != null:
		system_menu.open(tab)

func close_menu() -> void:
	if system_menu != null:
		system_menu.close()

func is_menu_open() -> bool:
	return system_menu != null and system_menu.is_open()

func show_toast(text: String) -> void:
	toast_label.text = text
	var lower := Game.pawns.size() >= 8
	toast_panel.offset_top = 80 if lower else 8
	toast_panel.offset_bottom = 114 if lower else 42
	toast_panel.visible = true
	toast_until = Time.get_ticks_msec() + 5000

func _on_raid_changed() -> void:
	refresh_alert()
	if Game.raiders.size() > _prev_raider_count:
		show_toast("RAID : %d pillard%s approchent !" % [Game.raiders.size(),
				"s" if Game.raiders.size() > 1 else ""])
	_prev_raider_count = Game.raiders.size()

func refresh_alert() -> void:
	var count := Game.raiders.size()
	alert_panel.visible = count > 0
	if count > 0:
		alert_label.text = "RAID : %d pillard%s" % [count, "s" if count > 1 else ""]
	_refresh_colony_alerts()

# ---------------------------------------------------------------- barre des colons (haut-gauche)

func _build_colonist_bar() -> void:
	colonist_bar = HBoxContainer.new()
	colonist_bar.add_theme_constant_override("separation", 6)
	_anchored(colonist_bar, 0.0, 0.0, 0.7, 0.0, 10, 6, 0, 0)
	ui_root.add_child(colonist_bar)

func _build_draft_bar() -> void:
	## Barre de mobilisation : portraits des colons draftés (sous la barre des colons).
	draft_bar = HBoxContainer.new()
	draft_bar.add_theme_constant_override("separation", 5)
	_anchored(draft_bar, 0.0, 0.0, 0.7, 0.0, 10, 80, 0, 0)
	draft_bar.visible = false
	ui_root.add_child(draft_bar)

func _refresh_draft_bar() -> void:
	if draft_bar == null:
		return
	for c in draft_bar.get_children():
		c.queue_free()
	var drafted := Game.drafted_pawns()
	draft_bar.visible = not drafted.is_empty()
	for p: Pawn in drafted:
		var is_sel: bool = Game.is_selected(p) or Game.selected_pawns.has(p)
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(52, 52)
		btn.tooltip_text = "%s — mobilisé%s\nClic droit sur la carte : ordre de déplacement/attaque\nR : démobiliser" % [
			p.pname, " · " + p.weapon_name() if p.has_ranged_weapon() else ""]
		btn.add_theme_stylebox_override("normal", style_button(
			Color(0.16, 0.22, 0.34, 0.96) if is_sel else Color(0.12, 0.15, 0.22, 0.95),
			Color(0.55, 0.72, 0.98) if is_sel else Color(0.38, 0.52, 0.72), 4, 3))
		btn.add_theme_stylebox_override("hover", style_button(Color(0.2, 0.28, 0.42, 0.98), Color(0.7, 0.82, 1.0), 4, 3))
		btn.add_theme_stylebox_override("pressed", style_button(C_CARD_ACT, C_GOLD, 4, 3))
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var pawn_ref: Pawn = p
		btn.pressed.connect(func():
			Game.select(pawn_ref)
			if view != null:
				view.get_viewport().get_camera_2d().position = pawn_ref.pos * Defs.TILE)
		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.set_anchors_preset(Control.PRESET_FULL_RECT)
		vb.offset_left = 3
		vb.offset_right = -3
		vb.offset_top = 2
		vb.offset_bottom = -2
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 3)
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style())
		icon.custom_minimum_size = Vector2(24, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(icon)
		var sw := TextureRect.new()
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.texture = TexGen.ui_icon("sword")
		sw.custom_minimum_size = Vector2(13, 13)
		sw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sw.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(sw)
		vb.add_child(hb)
		var nl := _label(p.pname.split(" ")[0], 10, Color(0.78, 0.88, 1.0))
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.clip_text = true
		vb.add_child(nl)
		btn.add_child(vb)
		draft_bar.add_child(btn)
	if drafted.size() >= 2:
		var undraft_all := _button("Libérer\ntout", func(): Game.draft_squad(false), 10)
		undraft_all.custom_minimum_size = Vector2(56, 52)
		undraft_all.tooltip_text = "Démobiliser toute l'escouade"
		draft_bar.add_child(undraft_all)

func _refresh_colonist_bar() -> void:
	for c in colonist_bar.get_children():
		c.queue_free()
	for p in Game.pawns:
		var is_sel: bool = Game.is_selected(p) or Game.selected_pawns.has(p)
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(68, 68)
		btn.tooltip_text = "%s\nSanté : %d%% · Humeur : %d%%\nClic : sélectionner · Maj+Clic : multi-sélection (escouade)." % [
			p.pname, roundi(p.hp), roundi(p.mood)]
		var mood_bg := Color(0.17, 0.19, 0.24, 0.96) if is_sel else (
				Color(0.22, 0.11, 0.11, 0.95) if p.mood < 30.0 else Color(0.115, 0.125, 0.145, 0.94))
		btn.add_theme_stylebox_override("normal", style_button(
				mood_bg, C_GOLD if is_sel else C_BORDER, 4, 3))
		btn.add_theme_stylebox_override("hover", style_button(C_CARD_HOVER, C_BORDER_HOVER, 4, 3))
		btn.add_theme_stylebox_override("pressed", style_button(C_CARD_ACT, C_GOLD, 4, 3))
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var pawn_ref: Pawn = p
		btn.pressed.connect(func():
			if Input.is_key_pressed(KEY_SHIFT):
				Game.select_add(pawn_ref)
			else:
				Game.select(pawn_ref)
			if view != null:
				view.get_viewport().get_camera_2d().position = pawn_ref.pos * Defs.TILE)

		var vbox := VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_theme_constant_override("separation", 2)
		vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox.offset_left = 4
		vbox.offset_right = -4
		vbox.offset_top = 3
		vbox.offset_bottom = -3

		# Portrait + badge d'état
		var port_box := Control.new()
		port_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		port_box.custom_minimum_size = Vector2(60, 38)
		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style())
		icon.set_anchors_preset(Control.PRESET_CENTER)
		icon.custom_minimum_size = Vector2(36, 36)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.offset_left = -18
		icon.offset_top = -18
		icon.offset_right = 18
		icon.offset_bottom = 18
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		port_box.add_child(icon)

		# Icône d'état (mobilisé / combat / blessé / crise / sommeil)
		var status_ic := ""
		if p.job.get("kind", "") == "fight":
			status_ic = "sword"
		elif p.drafted:
			status_ic = "sword"
		elif not p.break_id.is_empty():
			status_ic = "warning"
		elif not p.health.hediffs.is_empty():
			status_ic = "med"
		elif p.state == Pawn.ST_SLEEP:
			status_ic = "sleep"
		if not status_ic.is_empty():
			var st := TextureRect.new()
			st.mouse_filter = Control.MOUSE_FILTER_IGNORE
			st.texture = TexGen.ui_icon(status_ic)
			st.custom_minimum_size = Vector2(14, 14)
			st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			st.position = Vector2(45, 0)
			st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			port_box.add_child(st)
		vbox.add_child(port_box)

		# Prénom bien cadré
		var name_l := _label(p.pname.split(" ")[0], 11, C_GOLD if is_sel else C_TEXT)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.clip_text = true
		vbox.add_child(name_l)

		# Barres humeur & santé
		var mood_col := Color(0.42, 0.84, 0.45) if p.mood > 65 else (
				Color(0.90, 0.76, 0.30) if p.mood > 35 else Color(0.90, 0.32, 0.28))
		vbox.add_child(_mini_bar(58, 4, p.mood / 100.0, mood_col))
		vbox.add_child(_mini_bar(58, 4, p.hp / 100.0,
				Color(0.38, 0.80, 0.44) if p.hp > 50 else Color(0.92, 0.44, 0.24)))

		btn.add_child(vbox)
		colonist_bar.add_child(btn)
	_refresh_draft_bar()

func _mini_bar(width: float, height: float, frac: float, col: Color) -> Panel:
	var bg := Panel.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.custom_minimum_size = Vector2(width, height)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.055, 0.065, 0.95)
	sb.border_color = Color(0.25, 0.24, 0.22, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	bg.add_theme_stylebox_override("panel", sb)
	var fg := Panel.new()
	fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fg.anchor_left = 0.0
	fg.anchor_right = 0.0
	fg.anchor_top = 0.0
	fg.anchor_bottom = 1.0
	fg.offset_left = 1
	fg.offset_top = 1
	fg.offset_bottom = -1
	fg.offset_right = 1 + maxf(0.0, (width - 2.0) * clampf(frac, 0.0, 1.0))
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = col
	fsb.set_corner_radius_all(1)
	fg.add_theme_stylebox_override("panel", fsb)
	bg.add_child(fg)
	return bg

# ---------------------------------------------------------------- colonne droite : ressources + alertes

func _build_right_column() -> void:
	right_column = VBoxContainer.new()
	right_column.add_theme_constant_override("separation", 4)
	_anchored(right_column, 1.0, 0.0, 1.0, 0.0, -170, 6, -10, 0)
	ui_root.add_child(right_column)

	resource_panel = PanelContainer.new()
	resource_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 5, 5))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	for res in [["food", "Nourriture"], [Defs.WOOD, "Bois"], [Defs.STONE, "Pierre"],
			[Defs.STEEL, "Acier"], [Defs.MED, "Médecine"], [Defs.SILVER, "Argent"]]:
		var hb := HBoxContainer.new()
		hb.custom_minimum_size = Vector2(0, 18)
		hb.add_theme_constant_override("separation", 5)
		hb.tooltip_text = res[1]
		var icon := TextureRect.new()
		icon.texture = TexGen.item(res[0])
		icon.custom_minimum_size = Vector2(16, 16)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(icon)
		var name_l := _label(res[1], 11, C_MUTED)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(name_l)
		var val_l := _label("0", 12, C_TEXT)
		val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_l.custom_minimum_size = Vector2(30, 0)
		hb.add_child(val_l)
		resource_rows[res[0]] = val_l
		rows.add_child(hb)
	resource_panel.add_child(rows)
	right_column.add_child(resource_panel)

	# Alerte raid cliquable (saute vers les pillards)
	alert_panel = Button.new()
	alert_panel.focus_mode = Control.FOCUS_NONE
	alert_panel.tooltip_text = "Cliquez pour centrer la caméra sur les pillards"
	alert_panel.custom_minimum_size = Vector2(160, 36)
	var alert_sb := style_button(Color(0.48, 0.08, 0.06, 0.98), Color(0.92, 0.28, 0.22), 8, 5)
	alert_panel.add_theme_stylebox_override("normal", alert_sb)
	alert_panel.add_theme_stylebox_override("hover",
			style_button(Color(0.58, 0.12, 0.09, 0.98), Color(1.0, 0.42, 0.34), 8, 5))
	alert_panel.add_theme_stylebox_override("pressed", alert_sb)
	alert_panel.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	alert_panel.pressed.connect(func():
		if not Game.raiders.is_empty() and view != null:
			view.get_viewport().get_camera_2d().position = Game.raiders[0].pos * Defs.TILE)
	var ahb := HBoxContainer.new()
	ahb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ahb.add_theme_constant_override("separation", 6)
	ahb.set_anchors_preset(Control.PRESET_FULL_RECT)
	ahb.offset_left = 8
	ahb.offset_right = -6
	var wicon := TextureRect.new()
	wicon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wicon.texture = TexGen.ui_icon("warning")
	wicon.custom_minimum_size = Vector2(16, 16)
	wicon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wicon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ahb.add_child(wicon)
	alert_label = _label("", 12, Color(1.0, 0.85, 0.80))
	ahb.add_child(alert_label)
	alert_panel.add_child(ahb)
	alert_panel.visible = false
	right_column.add_child(alert_panel)

	colony_alerts_box = VBoxContainer.new()
	colony_alerts_box.add_theme_constant_override("separation", 4)
	right_column.add_child(colony_alerts_box)

	# vague 14 : learning helper — leçon contextuelle en haut-droite
	lesson_panel = PanelContainer.new()
	lesson_panel.add_theme_stylebox_override("panel", style_panel(
			Color(0.14, 0.13, 0.10, 0.96), C_GOLD, 6, 6))
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 3)
	var lh := HBoxContainer.new()
	lh.add_theme_constant_override("separation", 5)
	var lic := TextureRect.new()
	lic.texture = TexGen.ui_icon("help")
	lic.custom_minimum_size = Vector2(16, 16)
	lic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lh.add_child(lic)
	lesson_title = _label("", 11, C_GOLD)
	lesson_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lesson_title.clip_text = true
	lh.add_child(lesson_title)
	var lb_close := Button.new()
	lb_close.focus_mode = Control.FOCUS_NONE
	lb_close.text = "✓"
	lb_close.tooltip_text = "Compris — masquer la leçon"
	lb_close.custom_minimum_size = Vector2(22, 20)
	lb_close.add_theme_font_size_override("font_size", 11)
	lb_close.add_theme_stylebox_override("normal", style_button(C_CARD, C_BORDER, 4, 1))
	lb_close.add_theme_stylebox_override("hover", style_button(C_CARD_HOVER, C_GOLD, 4, 1))
	lb_close.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	lb_close.pressed.connect(func():
		Game.dismiss_lesson()
		_refresh_lesson())
	lh.add_child(lb_close)
	lv.add_child(lh)
	lesson_body = _label("", 10, C_TEXT)
	lesson_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lesson_body.custom_minimum_size = Vector2(146, 0)
	lv.add_child(lesson_body)
	lesson_panel.add_child(lv)
	lesson_panel.visible = false
	right_column.add_child(lesson_panel)
	_refresh_lesson()

func _refresh_lesson() -> void:
	if lesson_panel == null:
		return
	# vague 16 : le learning helper s'efface pendant le tutoriel guidé
	if Game.tutorial != null and Game.tutorial.is_active():
		lesson_panel.visible = false
		return
	var l: Dictionary = Game.current_lesson()
	lesson_panel.visible = not l.is_empty()
	if l.is_empty():
		return
	lesson_title.text = l.get("title", "Leçon")
	lesson_body.text = l.get("text", "")

## vague 16 : le panneau du tutoriel suit l'étape courante (cible UI encadrée).
func _on_tutorial_step(_step: Dictionary) -> void:
	if tutorial_panel == null or Game.tutorial == null:
		return
	var tname: String = String(Game.tutorial.current_step().get("target_ui", ""))
	tutorial_panel.refresh(Game.tutorial.step_index, tutorial_target(tname))
	_refresh_lesson()

## Résout une cible UI d'étape de tutoriel ("tab:zones", "architect_button"…).
func tutorial_target(tname: String) -> Control:
	if tname.is_empty():
		return null
	if tname.begins_with("tab:"):
		var key := tname.substr(4)
		if menu_buttons.has(key):
			return menu_buttons[key] as Control
		return null
	match tname:
		"colonist_bar":
			return colonist_bar
		"draft_bar":
			return draft_bar
		"resource_panel":
			return resource_panel
		"time_panel":
			return time_panel
		"architect_button":
			return architect_button
		"tab_dock":
			return tab_dock
	return null

func _refresh_colony_alerts() -> void:
	if colony_alerts_box == null or Game.world == null:
		return
	for c in colony_alerts_box.get_children():
		c.queue_free()
	var alerts := []
	var wounded_pawn: Pawn = null
	var wounded_n := 0
	var stressed_pawn: Pawn = null
	var hungry_pawn: Pawn = null
	for p: Pawn in Game.pawns:
		if p.dead:
			continue
		if not p.health.hediffs.is_empty():
			wounded_n += 1
			if wounded_pawn == null:
				wounded_pawn = p
		if p.mood < 30.0 and stressed_pawn == null:
			stressed_pawn = p
		if p.needs.food < 15.0 and hungry_pawn == null:
			hungry_pawn = p
	if wounded_n > 0:
		alerts.append(["Colon blessé (%d)" % wounded_n, "med", Color(0.38, 0.14, 0.12, 0.94),
				Color(0.86, 0.36, 0.30), wounded_pawn])
	if stressed_pawn != null:
		alerts.append(["Humeur critique", "warning", Color(0.32, 0.22, 0.08, 0.94),
				Color(0.88, 0.66, 0.24), stressed_pawn])
	if hungry_pawn != null:
		alerts.append(["Famine : %s" % hungry_pawn.pname.split(" ")[0], "warning",
				Color(0.36, 0.13, 0.09, 0.94), Color(0.90, 0.40, 0.26), hungry_pawn])
	elif Game.resource_counts().get("food", 0) == 0 and Game.tick > 12000:
		alerts.append(["Plus de nourriture", "warning", Color(0.32, 0.20, 0.08, 0.94),
				Color(0.88, 0.58, 0.22), null])
	if not Game.world.fires.is_empty():
		var first_fire: Vector2i = Game.world.xy(Game.world.fires.keys()[0])
		alerts.append(["Incendie ! (%d)" % Game.world.fires.size(), "fire",
				Color(0.42, 0.14, 0.05, 0.94), Color(0.95, 0.45, 0.25), first_fire])
	if Game.power != null and Game.power.blackout_tile != Vector2i(-1, -1):
		alerts.append(["Panne de courant", "power",
				Color(0.30, 0.24, 0.06, 0.94), Color(0.98, 0.82, 0.28),
				Game.power.blackout_tile])
	var manhunter_a: Animal = null
	var manhunter_n := 0
	for a: Animal in Game.animals:
		if not a.dead and a.manhunter:
			manhunter_n += 1
			if manhunter_a == null:
				manhunter_a = a
	if manhunter_n > 0:
		alerts.append(["Bête enragée (%d)" % manhunter_n, "warning",
				Color(0.42, 0.10, 0.08, 0.94), Color(0.95, 0.34, 0.28),
				manhunter_a.tile()])
	var hive_tile := Vector2i(-1, -1)
	var hive_n := 0
	for idx in Game.world.buildings:
		var b: Building = Game.world.buildings[idx]
		if not b.blueprint and b.def().get("hive", false):
			hive_n += 1
			if hive_tile == Vector2i(-1, -1):
				hive_tile = Game.world.xy(idx)
	if hive_n > 0:
		alerts.append(["Infestation (%d ruche%s)" % [hive_n, "s" if hive_n > 1 else ""], "warning",
				Color(0.38, 0.28, 0.06, 0.94), Color(0.92, 0.72, 0.24),
				hive_tile])
	for i in mini(alerts.size(), 3):
		var a: Array = alerts[i]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(160, 26)
		b.tooltip_text = "Cliquez pour inspecter"
		b.add_theme_stylebox_override("normal", style_button(a[2], a[3], 6, 3))
		b.add_theme_stylebox_override("hover", style_button(a[2].lightened(0.12), C_GOLD, 6, 3))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var target = a[4]
		if target is Pawn:
			var target_p: Pawn = target
			b.pressed.connect(func():
				Game.select(target_p)
				if view != null:
					view.get_viewport().get_camera_2d().position = target_p.pos * Defs.TILE)
		elif target is Vector2i:
			var target_t: Vector2i = target
			b.pressed.connect(func():
				if view != null:
					view.get_viewport().get_camera_2d().position = Vector2(target_t) * Defs.TILE)
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 5)
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 7
		hb.offset_right = -5
		var ic := TextureRect.new()
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.texture = TexGen.ui_icon(a[1])
		ic.custom_minimum_size = Vector2(14, 14)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		hb.add_child(_label(a[0], 11, Color(1.0, 0.90, 0.80)))
		b.add_child(hb)
		colony_alerts_box.add_child(b)

func _refresh_resources() -> void:
	var counts := Game.resource_counts()
	for id in resource_rows:
		var n: int = counts.get(id, 0)
		var l: Label = resource_rows[id]
		l.text = str(n)
		l.add_theme_color_override("font_color",
				Color(0.90, 0.45, 0.38) if (n == 0 and (id == "food" or id == Defs.MED)) else C_TEXT)

# ---------------------------------------------------------------- toast + indication d'outil

func _build_toast() -> void:
	toast_panel = PanelContainer.new()
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.add_theme_stylebox_override("panel",
			style_panel(Color(0.11, 0.115, 0.13, 0.94), C_GOLD, 6, 8))
	_anchored(toast_panel, 0.5, 0.0, 0.5, 0.0, -240, 8, 240, 42)
	toast_label = _label("", 14, Color(1.0, 0.92, 0.62))
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_panel.add_child(toast_label)
	toast_panel.visible = false
	ui_root.add_child(toast_panel)

func _build_tool_hint() -> void:
	hint_panel = PanelContainer.new()
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_panel.add_theme_stylebox_override("panel",
			style_panel(Color(0.09, 0.10, 0.115, 0.92), C_BORDER, 4, 5))
	_anchored(hint_panel, 0.5, 1.0, 0.5, 1.0, -300, -84, 300, -58)
	tool_hint = _label("", 12, Color(0.96, 0.86, 0.48))
	tool_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tool_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hint_panel.add_child(tool_hint)
	hint_panel.visible = false
	ui_root.add_child(hint_panel)

func _refresh_tool_hint() -> void:
	var panel_blocks_center := (work_panel != null and work_panel.visible) \
			or (schedule_panel != null and schedule_panel.visible) \
			or (assign_panel != null and assign_panel.visible) \
			or (animals_panel != null and animals_panel.visible) \
			or (restrictions_panel != null and restrictions_panel.visible) \
			or (research_panel != null and research_panel.visible) \
			or (faction_panel != null and faction_panel.visible) \
			or (quest_panel != null and quest_panel.visible) \
			or (history_panel != null and history_panel.visible) \
			or (stats_panel != null and stats_panel.visible) \
			or (trade_panel != null and trade_panel.visible)
	if tool.is_empty() or panel_blocks_center:
		hint_panel.visible = false
		return
	if architect_panel != null and architect_panel.visible:
		_anchored(hint_panel, 0.0, 1.0, 0.0, 1.0, 628, -84, 1188, -58)
	else:
		_anchored(hint_panel, 0.5, 1.0, 0.5, 1.0, -300, -84, 300, -58)
	hint_panel.visible = true
	match tool.get("kind", ""):
		"build":
			var d: Dictionary = Defs.BUILDINGS[tool.def_id]
			var cost := ""
			for item_id in d.get("cost", {}):
				cost += ", %d %s" % [d.cost[item_id], Defs.ITEMS[item_id].name]
			tool_hint.text = "Construire : %s%s — clic ou glisser (murs) · Clic droit : annuler" % [d.name, cost]
		"zone_stock":
			tool_hint.text = "Zone de stock — glisser un rectangle sur la carte · Clic droit : annuler"
		"zone_grow":
			tool_hint.text = "Zone de culture — glisser un rectangle sur la carte · Clic droit : annuler"
		"zone_pen":
			tool_hint.text = "Enclos à bétail — glisser un rectangle sur la carte · Clic droit : annuler"
		"zone_restrict":
			var rp: Pawn = tool.get("pawn", null)
			tool_hint.text = "Zone autorisée (%s) — glisser un rectangle · Clic droit : annuler" % (rp.pname.split(" ")[0] if rp != null else "?")
		"zone_erase":
			tool_hint.text = "Effacer / réduire une zone — glisser un rectangle sur la zone · Clic droit : annuler"
		"chop":
			tool_hint.text = "Abattre — glisser sur des arbres · Clic droit : annuler"
		"mine":
			tool_hint.text = "Miner — glisser sur la roche · Clic droit : annuler"
		"harvest":
			tool_hint.text = "Récolter — glisser sur les buissons et plantes sauvages · Clic droit : annuler"
		"deconstruct":
			tool_hint.text = "Démolir — glisser sur des bâtiments · Clic droit : annuler"
		"hunt":
			tool_hint.text = "Chasser — clic sur un animal · Clic droit : annuler"
		"tame":
			tool_hint.text = "Apprivoiser — clic sur un animal sauvage · Clic droit : annuler"
		"slaughter":
			tool_hint.text = "Abattre (bétail) — clic sur un animal apprivoisé · Clic droit : annuler"
		"loot":
			tool_hint.text = "Fouiller — clic sur un sarcophage ancien · Clic droit : annuler"
		"cancel":
			tool_hint.text = "Annuler les désignations et plans — glisser un rectangle · Clic droit : quitter"
		"bombard":   # vague 13 : tir indirect du mortier
			tool_hint.text = "Bombarder — clic sur la zone cible (portée 15–80, sans ligne de vue) · Clic droit : annuler"
		_:
			hint_panel.visible = false

func _build_hover_readout() -> void:
	hover_panel = PanelContainer.new()
	hover_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_panel.add_theme_stylebox_override("panel", style_panel(Color(0.08, 0.09, 0.11, 0.90), C_BORDER, 4, 5))
	hover_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hover_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_anchored(hover_panel, 1.0, 1.0, 1.0, 1.0, -10, -84, -10, -58)
	hover_label = _label("", 11, C_TEXT)
	hover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hover_panel.add_child(hover_label)
	hover_panel.visible = false
	ui_root.add_child(hover_panel)

func _refresh_hover_readout() -> void:
	if hover_panel == null or view == null or Game.world == null or is_menu_open():
		if hover_panel != null:
			hover_panel.visible = false
		return
	var vp := ui_root.get_viewport()
	if vp == null:
		return
	var mp := vp.get_mouse_position()
	var vs := vp.get_visible_rect().size
	if mp.y < 80 or mp.y > vs.y - 60:
		hover_panel.visible = false
		return
	var t := view.mouse_tile()
	var w := Game.world
	if not w.in_bounds(t):
		hover_panel.visible = false
		return
	var td: Dictionary = Defs.T[w.t_at(t)]
	var parts: Array[String] = ["%s (%d%%)" % [td.name, roundi(td.fert * 100.0)]]
	for p: Pawn in Game.pawns:
		if not p.dead and p.tile() == t:
			parts.append(p.pname)
			break
	for a: Animal in Game.animals:
		if not a.dead and a.tile() == t:
			var tag := " (enragé)" if a.manhunter else (" (apprivoisé)" if a.tamed else "")
			parts.append(a.display_name() + tag)
			break
	var b: Building = w.building_at(t)
	if b != null:
		parts.append(("Plan : " + b.def().name) if b.blueprint else b.def().name)
	else:
		var pl: Plant = w.plant_at(t)
		if pl != null and pl.def().kind != "grass":
			parts.append("%s (%d%%)" % [pl.def().name, roundi(pl.growth * 100.0)])
	var stacks: Array = w.items_at(t)
	if not stacks.is_empty():
		parts.append("%d %s" % [stacks[0].n, Defs.ITEMS[stacks[0].id].name])
	hover_label.text = " · ".join(parts)
	hover_panel.visible = true

# ---------------------------------------------------------------- temps & contrôles (bas-droite)

func _build_time_panel() -> void:
	time_panel = PanelContainer.new()
	time_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 5, 5))
	time_panel.size_flags_vertical = Control.SIZE_FILL
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER

	day_icon = TextureRect.new()
	day_icon.texture = TexGen.ui_icon("sun")
	day_icon.custom_minimum_size = Vector2(18, 18)
	day_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	day_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	day_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(day_icon)

	var date_vb := VBoxContainer.new()
	date_vb.add_theme_constant_override("separation", 0)
	date_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	date_vb.custom_minimum_size = Vector2(126, 0)
	date_label = _label("", 11, C_TEXT)
	date_label.clip_text = true
	date_vb.add_child(date_label)
	weather_label = _label("", 10, C_MUTED)
	weather_label.clip_text = true
	date_vb.add_child(weather_label)
	hb.add_child(date_vb)

	hb.add_child(VSeparator.new())

	var speed_icons := ["pause", "play1", "play2", "play3"]
	var speed_tips := ["Pause (Espace)", "Vitesse x1 (1)", "Vitesse x2 (2)", "Vitesse x3 (3)"]
	for i in 4:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.icon = TexGen.ui_icon(speed_icons[i])
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 16)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = speed_tips[i]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(28, 28)
		b.set_meta("pad_x", 4)
		b.set_meta("pad_y", 4)
		_apply_button_styles(b, false)
		b.pressed.connect(func(): Game.set_speed(i))
		speed_buttons.append(b)
		hb.add_child(b)

	hb.add_child(VSeparator.new())

	var b_help := Button.new()
	b_help.focus_mode = Control.FOCUS_NONE
	b_help.icon = TexGen.ui_icon("help")
	b_help.expand_icon = true
	b_help.add_theme_constant_override("icon_max_width", 16)
	b_help.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_help.tooltip_text = "Aide & Commandes (F1 / H)"
	b_help.custom_minimum_size = Vector2(28, 28)
	b_help.set_meta("pad_x", 4)
	b_help.set_meta("pad_y", 4)
	_apply_button_styles(b_help, false)
	b_help.pressed.connect(func(): open_menu("help"))
	hb.add_child(b_help)

	var b_menu := Button.new()
	b_menu.focus_mode = Control.FOCUS_NONE
	b_menu.text = "Menu"
	b_menu.icon = TexGen.ui_icon("menu")
	b_menu.expand_icon = true
	b_menu.add_theme_constant_override("icon_max_width", 16)
	b_menu.tooltip_text = "Sauvegardes, Commandes, Aide et Options (Échap)"
	b_menu.custom_minimum_size = Vector2(64, 28)
	b_menu.add_theme_font_size_override("font_size", 11)
	b_menu.add_theme_constant_override("h_separation", 4)
	b_menu.add_theme_color_override("font_color", C_TEXT)
	b_menu.add_theme_color_override("font_hover_color", Color.WHITE)
	b_menu.add_theme_stylebox_override("normal", style_button(C_CARD, C_BORDER, 6, 4))
	b_menu.add_theme_stylebox_override("hover", style_button(C_CARD_HOVER, C_GOLD, 6, 4))
	b_menu.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b_menu.pressed.connect(func(): open_menu("saves"))
	hb.add_child(b_menu)

	time_panel.add_child(hb)
	bottom_bar.add_child(time_panel)

func _refresh_speed() -> void:
	for i in speed_buttons.size():
		var active: bool = Game.speed == i
		speed_buttons[i].button_pressed = active
		_apply_button_styles(speed_buttons[i], active)
	var h := Game.hour()
	date_label.text = "J%d, %02dh%02d · %s" % [Game.day(), int(h), int(fmod(h, 1.0) * 60.0), Game.season_name()]
	var wname := Game.weather_sys.name() if Game.weather_sys != null else "Clair"
	weather_label.text = "%.0f°C · %s" % [Game.ambient_temp(), wname]
	time_panel.tooltip_text = "%s\nTempérature extérieure : %.1f°C" % [Game.date_string(), Game.ambient_temp()]

# ---------------------------------------------------------------- onglets du bas

func _build_bottom_tabs() -> void:
	bottom_bar = HBoxContainer.new()
	bottom_bar.add_theme_constant_override("separation", 6)
	_anchored(bottom_bar, 0.0, 1.0, 1.0, 1.0, 10, -52, -10, -8)
	ui_root.add_child(bottom_bar)

	architect_button = _tab_button("Architecte", "architect", func(): _toggle_menu("architect"), 12)
	architect_button.toggle_mode = true
	architect_button.set_meta("pad_x", 6)
	architect_button.expand_icon = true
	architect_button.add_theme_constant_override("icon_max_width", 18)
	architect_button.add_theme_constant_override("h_separation", 4)
	_apply_button_styles(architect_button, false)
	architect_button.custom_minimum_size = Vector2(106, 44)
	architect_button.size_flags_vertical = Control.SIZE_FILL
	bottom_bar.add_child(architect_button)

	tab_dock = PanelContainer.new()
	tab_dock.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 4, 3))
	tab_dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_dock.size_flags_vertical = Control.SIZE_FILL
	bottom_bar.add_child(tab_dock)

	tab_bar = HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 2)
	tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_dock.add_child(tab_bar)
	for entry in [["orders", "Ordres", "orders", "Ordres de colonie"],
			["zones", "Zones", "zones", "Zones de stockage, culture et enclos"],
			["work", "Travail", "work", "Priorités des métiers et arborescence"],
			["schedule", "Plan.", "schedule", "Planning horaire 24 h"],
			["assign", "Tenues", "assign", "Tenues / uniformes des colons"],
			["animals", "Animaux", "animals", "Bétail apprivoisé, dressage et production"],
			["restrictions", "Accès", "restrictions", "Restrictions de zones autorisées par colon"],
			["research", "Rech.", "target", "Arbre de recherche"],
			["factions", "Fact.", "map", "Relations et diplomatie"],
			["quests", "Quêtes", "help", "Quêtes actives"],
			["history", "Hist.", "history", "Journal historique de la colonie (H)"],
			["stats", "Stats", "stats", "Courbes et statistiques dans le temps"],
			["world", "Monde", "map", "Carte du monde et caravanes (M)"]]:
		var b := _tab_button(entry[1], entry[2], func(): _toggle_menu(entry[0]), 11)
		b.toggle_mode = true
		b.tooltip_text = entry[3]
		b.clip_text = true
		b.set_meta("pad_x", 3)
		b.set_meta("pad_y", 4)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 14)
		b.add_theme_constant_override("h_separation", 2)
		_apply_button_styles(b, false)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(38, 36)
		menu_buttons[entry[0]] = b
		tab_bar.add_child(b)

func _toggle_menu(menu: String) -> void:
	if active_menu == menu:
		active_menu = ""
		_clear_tool()
		if menu == "trade":
			trade_panel.visible = false
			trade_caravan = null
	else:
		active_menu = menu
	sub_panel.visible = active_menu == "zones" or active_menu == "orders"
	work_panel.visible = active_menu == "work"
	schedule_panel.visible = active_menu == "schedule"
	assign_panel.visible = active_menu == "assign"
	animals_panel.visible = active_menu == "animals"
	restrictions_panel.visible = active_menu == "restrictions"
	research_panel.visible = active_menu == "research"
	faction_panel.visible = active_menu == "factions"
	quest_panel.visible = active_menu == "quests"
	history_panel.visible = active_menu == "history"
	stats_panel.visible = active_menu == "stats"
	architect_panel.visible = active_menu == "architect"
	# la carte du monde est un panneau plein écran (pause auto à l'ouverture)
	var want_world: bool = active_menu == "world"
	if want_world and not world_map_panel.is_open():
		world_map_panel.open()
	elif not want_world and world_map_panel.is_open():
		world_map_panel.close()
	architect_button.button_pressed = active_menu == "architect"
	_apply_button_styles(architect_button, active_menu == "architect")
	for m in menu_buttons:
		menu_buttons[m].button_pressed = m == active_menu
		_apply_button_styles(menu_buttons[m], m == active_menu)
	_rebuild_panels()
	_refresh_tool_hint()

func _rebuild_panels() -> void:
	for c in sub_content.get_children():
		c.queue_free()
	match active_menu:
		"zones":
			_build_zones_menu()
		"orders":
			_build_orders_menu()
	if work_panel.visible:
		_rebuild_work_panel()
	if schedule_panel.visible:
		_rebuild_schedule_panel()
	if assign_panel.visible:
		_rebuild_assign_panel()
	if animals_panel.visible:
		_rebuild_animals_panel()
	if restrictions_panel.visible:
		_rebuild_restrictions_panel()
	if research_panel.visible:
		_rebuild_research_panel()
	if faction_panel.visible:
		_rebuild_faction_panel()
	if quest_panel.visible:
		_rebuild_quest_panel()
	if history_panel.visible:
		_rebuild_history_panel()
	if stats_panel.visible:
		_rebuild_stats_panel()
	_refresh_inspect()

# ---------------------------------------------------------------- Architecte (bas-gauche)

func _build_architect_panel() -> void:
	architect_panel = PanelContainer.new()
	architect_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 5, 10))
	architect_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_anchored(architect_panel, 0.0, 1.0, 0.0, 1.0, 10, -486, 620, -58)
	architect_panel.visible = false
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	_arch_search = _search_box("Filtrer les bâtiments…", _arch_filter, func(txt: String):
		_arch_filter = txt
		_rebuild_architect_menu())
	outer.add_child(_arch_search)
	var arch_scroll := ScrollContainer.new()
	arch_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	arch_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arch_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arch_scroll.custom_minimum_size = Vector2(588, 376)
	_arch_list = VBoxContainer.new()
	_arch_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arch_list.add_theme_constant_override("separation", 8)
	arch_scroll.add_child(_arch_list)
	outer.add_child(arch_scroll)
	architect_panel.add_child(outer)
	ui_root.add_child(architect_panel)
	architect_panel.visibility_changed.connect(func():
		if architect_panel.visible:
			_rebuild_architect_menu())

func _rebuild_architect_menu() -> void:
	if _arch_list == null:
		return
	for c in _arch_list.get_children():
		_arch_list.remove_child(c)
		c.queue_free()
	var q := _arch_filter.strip_edges().to_lower()
	var counts := Game.resource_counts()
	for cat: Dictionary in Defs.BUILD_MENU:
		var visible_defs: Array = []
		for def_id: String in cat.get("items", []):
			# filtrage par recherche (bâtiments verrouillés : absents du menu)
			if Game.research != null and not Game.research.building_unlocked(def_id):
				continue
			if not q.is_empty() and Defs.BUILDINGS[def_id].name.to_lower().find(q) < 0:
				continue
			visible_defs.append(def_id)
		var visible_floors: Array = []
		for fl_id: int in cat.get("floors", []):
			var fdef: Dictionary = Defs.FLOORS[fl_id]
			var node_id: String = fdef.get("research", "")
			if Game.research != null and not node_id.is_empty() and not Game.research.is_done(node_id):
				continue
			if not q.is_empty() and fdef.name.to_lower().find(q) < 0:
				continue
			visible_floors.append(fl_id)
		if visible_defs.is_empty() and visible_floors.is_empty():
			continue
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		var hdr := HBoxContainer.new()
		hdr.add_theme_constant_override("separation", 8)
		hdr.add_child(_label(cat.label.to_upper(), 11, C_GOLD))
		var line := ColorRect.new()
		line.custom_minimum_size = Vector2(0, 1)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.color = Color(0.48, 0.43, 0.34, 0.4)
		hdr.add_child(line)
		row.add_child(hdr)

		var items := HFlowContainer.new()
		items.add_theme_constant_override("h_separation", 6)
		items.add_theme_constant_override("v_separation", 6)
		items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for def_id: String in visible_defs:
			items.add_child(_build_item_button(def_id, counts))
		for fl_id: int in visible_floors:
			items.add_child(_build_floor_button(fl_id, counts))
		row.add_child(items)
		_arch_list.add_child(row)
	_arch_list.add_child(_divider())
	var hint := _hint("Clic : placer · Glisser : périmètre pour les murs · Clic droit : annuler")
	hint.custom_minimum_size = Vector2(460, 0)
	_arch_list.add_child(hint)

func _build_floor_button(floor_id: int, counts: Dictionary) -> Button:
	## Bouton d'outil « sol » (vague 11) : pose un chantier de sol au drag.
	var fdef: Dictionary = Defs.FLOORS[floor_id]
	var is_cur: bool = tool.get("kind", "") == "build_floor" and tool.get("floor_id", -1) == floor_id
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	var cost_txt := ""
	var affordable := true
	for item_id in fdef.cost:
		var need: int = fdef.cost[item_id]
		cost_txt += "%d %s  " % [need, Defs.ITEMS[item_id].name]
		if counts.get(item_id, 0) < need:
			affordable = false
	b.tooltip_text = "%s\nCoût : %s" % [fdef.name, cost_txt.trim_suffix("  ")]
	b.custom_minimum_size = Vector2(108, 64)
	b.clip_contents = true
	b.add_theme_stylebox_override("normal", style_button(
			C_CARD_ACT if is_cur else C_CARD, C_GOLD if is_cur else C_BORDER, 4, 4))
	b.add_theme_stylebox_override("hover", style_button(C_CARD_HOVER, C_BORDER_HOVER, 4, 4))
	b.add_theme_stylebox_override("pressed", style_button(C_CARD_ACT, C_GOLD, 4, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 4
	v.offset_right = -4
	v.offset_top = 3
	v.offset_bottom = -3
	var swatch := ColorRect.new()
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.color = fdef.c
	swatch.custom_minimum_size = Vector2(22, 22)
	swatch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(swatch)
	var name_l := _label(fdef.name, 11, C_GOLD if is_cur else C_TEXT)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	v.add_child(name_l)
	var cost_hb := HBoxContainer.new()
	cost_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	cost_hb.add_theme_constant_override("separation", 3)
	for item_id in fdef.cost:
		var ci := TextureRect.new()
		ci.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ci.texture = TexGen.item(item_id)
		ci.custom_minimum_size = Vector2(12, 12)
		ci.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ci.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cost_hb.add_child(ci)
		cost_hb.add_child(_label(str(fdef.cost[item_id]), 10,
				Color(0.84, 0.80, 0.70) if affordable else Color(0.95, 0.42, 0.36)))
	v.add_child(cost_hb)
	b.add_child(v)
	b.pressed.connect(func():
		_set_tool({"kind": "build_floor", "floor_id": floor_id,
				"hint": "Glisser pour poser un sol (%s)" % fdef.name})
		_rebuild_architect_menu())
	return b

func _build_item_button(def_id: String, counts: Dictionary) -> Button:
	var d: Dictionary = Defs.BUILDINGS[def_id]
	var is_cur: bool = tool.get("kind", "") == "build" and tool.get("def_id", "") == def_id
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	var cost_txt := ""
	var affordable := true
	for item_id in d.get("cost", {}):
		var need: int = d.cost[item_id]
		cost_txt += "%d %s  " % [need, Defs.ITEMS[item_id].name]
		if counts.get(item_id, 0) < need:
			affordable = false
	var power_txt := ""
	var pw: Dictionary = d.get("power", {})
	if pw.has("produce"):
		power_txt += "\nProduit : %d W" % pw.produce
		if d.has("fuel_max"):
			power_txt += " (bois)"
	if pw.has("consume"):
		power_txt += "\nConsomme : %d W" % pw.consume
	if pw.has("battery"):
		power_txt += "\nRéserve : %d W·h" % pw.battery
	if pw.has("cable"):
		power_txt += "\nRelie les bâtiments électriques"
	if d.has("ammo_max"):
		power_txt += "\nMunitions : %s" % Defs.ITEMS[d.ammo_item].name
	b.tooltip_text = "%s\nPV : %d\nCoût : %s%s" % [
		d.name, d.hp, cost_txt.trim_suffix("  "), power_txt]
	b.custom_minimum_size = Vector2(108, 64)
	b.clip_contents = true
	b.add_theme_stylebox_override("normal", style_button(
			C_CARD_ACT if is_cur else C_CARD, C_GOLD if is_cur else C_BORDER, 4, 4))
	b.add_theme_stylebox_override("hover", style_button(C_CARD_HOVER, C_BORDER_HOVER, 4, 4))
	b.add_theme_stylebox_override("pressed", style_button(C_CARD_ACT, C_GOLD, 4, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 4
	v.offset_right = -4
	v.offset_top = 3
	v.offset_bottom = -3

	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = TexGen.building(def_id, false)
	icon.custom_minimum_size = Vector2(22, 22)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	v.add_child(icon)

	var name_l := _label(d.name, 11, C_GOLD if is_cur else C_TEXT)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	v.add_child(name_l)

	var cost_hb := HBoxContainer.new()
	cost_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	cost_hb.add_theme_constant_override("separation", 3)
	for item_id in d.get("cost", {}):
		var ci := TextureRect.new()
		ci.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ci.texture = TexGen.item(item_id)
		ci.custom_minimum_size = Vector2(12, 12)
		ci.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ci.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cost_hb.add_child(ci)
		var cl := _label(str(d.cost[item_id]), 10,
				Color(0.84, 0.80, 0.70) if affordable else Color(0.95, 0.42, 0.36))
		cost_hb.add_child(cl)
	v.add_child(cost_hb)

	b.add_child(v)
	var id_ref: String = def_id
	b.pressed.connect(func():
		_set_tool({"kind": "build", "def_id": id_ref})
		_rebuild_architect_menu())
	return b

# ---------------------------------------------------------------- Zones / Ordres (bas-centre)

func _build_sub_panel() -> void:
	sub_panel = PanelContainer.new()
	sub_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 5, 10))
	_anchored(sub_panel, 0.5, 1.0, 0.5, 1.0, -300, -240, 300, -54)
	sub_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	sub_panel.visible = false
	sub_content = VBoxContainer.new()
	sub_content.add_theme_constant_override("separation", 8)
	sub_panel.add_child(sub_content)
	ui_root.add_child(sub_panel)

func _build_zones_menu() -> void:
	sub_content.add_child(_label("ZONES", 13, C_GOLD))
	sub_content.add_child(_divider())
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var b1 := _tab_button("Zone de stock", "stock", func():
		_set_tool({"kind": "zone_stock"})
		_rebuild_panels(), 13)
	b1.custom_minimum_size = Vector2(160, 38)
	_apply_button_styles(b1, tool.get("kind", "") == "zone_stock")
	hb.add_child(b1)
	var b_pen := _tab_button("Enclos", "pen", func():
		_set_tool({"kind": "zone_pen"})
		_rebuild_panels(), 13)
	b_pen.custom_minimum_size = Vector2(130, 38)
	_apply_button_styles(b_pen, tool.get("kind", "") == "zone_pen")
	hb.add_child(b_pen)
	var grow_btns: Array = [[Defs.P_RICE, "Zone riz"]]
	if Game.research.plant_unlocked(Defs.P_POTATO_PLANT):
		grow_btns.append([Defs.P_POTATO_PLANT, "Zone pommes de terre"])
	if Game.research.plant_unlocked(Defs.P_CORN_PLANT):
		grow_btns.append([Defs.P_CORN_PLANT, "Zone maïs"])
	if Game.research.plant_unlocked(Defs.P_COTTON):
		grow_btns.append([Defs.P_COTTON, "Zone coton"])
	var b_erase := _tab_button("Effacer zone", "cancel", func():
		_set_tool({"kind": "zone_erase"})
		_rebuild_panels(), 13)
	b_erase.custom_minimum_size = Vector2(145, 38)
	_apply_button_styles(b_erase, tool.get("kind", "") == "zone_erase")
	hb.add_child(b_erase)
	var added := 3
	for g in grow_btns:
		var plant_id: String = g[0]
		var b := _tab_button(g[1], "grow", func():
			_set_tool({"kind": "zone_grow", "plant": plant_id})
			_rebuild_panels(), 13)
		b.custom_minimum_size = Vector2(180, 38)
		_apply_button_styles(b, tool.get("kind", "") == "zone_grow" and tool.get("plant", "") == plant_id)
		hb.add_child(b)
		added += 1
		if added >= 3:
			added = 0
			sub_content.add_child(hb)
			hb = HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
	if hb.get_child_count() > 0:
		sub_content.add_child(hb)
	else:
		hb.free()
	sub_content.add_child(_hint("Glissez un rectangle sur la carte. Les colons y rangeront les objets, sèmeront ou y garderont le bétail."))

func _build_orders_menu() -> void:
	sub_content.add_child(_label("ORDRES DE COLONIE", 13, C_GOLD))
	sub_content.add_child(_divider())
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	var entries := [
		["chop", "A", "Abattre", "Couper les arbres désignés."],
		["mine", "M", "Miner", "Extraire la roche et le minerai."],
		["harvest", "R", "Récolter", "Récolter baies et guimauve."],
		["deconstruct", "D", "Démolir", "Démonter les bâtiments (50% remboursé)."],
		["hunt", "C", "Chasser", "Marquer un animal pour la chasse."],
		["tame", "T", "Apprivoiser", "Désigner un animal sauvage à apprivoiser."],
		["slaughter", "B", "Abattre bétail", "Abattre un animal apprivoisé."],
		["loot", "F", "Fouiller", "Fouiller les sarcophages des ruines anciennes."],
		["cancel", "X", "Annuler", "Effacer les désignations et plans d'une zone."],
	]
	for e in entries:
		var kind_ref: String = e[0]
		var active: bool = tool.get("kind", "") == kind_ref
		var b := Button.new()
		b.tooltip_text = e[3]
		b.custom_minimum_size = Vector2(184, 38)
		_apply_button_styles(b, active)
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 7)
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.offset_left = 8
		hb.offset_right = -6
		var ic := TextureRect.new()
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ic.texture = TexGen.ui_icon(kind_ref)
		ic.custom_minimum_size = Vector2(20, 20)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var lbl := _label(e[2], 13, C_GOLD if active else C_TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(lbl)
		var badge := _label(e[1], 11, C_MUTED)
		hb.add_child(badge)
		b.add_child(hb)
		b.pressed.connect(func():
			_set_tool({"kind": kind_ref})
			_rebuild_panels())
		grid.add_child(b)
	sub_content.add_child(grid)

# ---------------------------------------------------------------- Travail : grande table centrale

func _build_work_panel() -> void:
	work_panel = PanelContainer.new()
	work_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 6, 12))
	_anchored(work_panel, 0.5, 1.0, 0.5, 1.0, -380, -450, 380, -54)
	work_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	work_panel.visible = false
	work_content = VBoxContainer.new()
	work_content.add_theme_constant_override("separation", 4)
	work_panel.add_child(work_content)
	ui_root.add_child(work_panel)

func _work_panel_sig() -> String:
	var parts: Array[String] = []
	for p: Pawn in Game.pawns:
		var sk_sum := 0
		for sk in p.skills:
			sk_sum += int(p.skills[sk].get("lv", 0))
		parts.append("%d:%s:%d:%s" % [p.id, "D" if p.dead else "A", sk_sum, p.outfit])
	return "|".join(parts)

func _rebuild_work_panel() -> void:
	if not work_panel.visible:
		return
	_last_work_sig = _work_panel_sig()
	for c in work_content.get_children():
		c.queue_free()
	var work_hdr := HBoxContainer.new()
	work_hdr.add_theme_constant_override("separation", 10)
	var wtitle := _label("TRAVAIL — PRIORITÉS MANUELLES", 14, C_GOLD)
	wtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	work_hdr.add_child(wtitle)
	var auto_b := _button("Auto (compétences)", func():
		for p: Pawn in Game.pawns:
			if not p.dead:
				p.assign_smart_priorities()
		_rebuild_work_panel()
		show_toast("Priorités alignées sur les compétences et passions."), 11)
	auto_b.set_meta("pad_x", 8)
	auto_b.set_meta("pad_y", 2)
	_apply_button_styles(auto_b, false)
	auto_b.tooltip_text = "Recalculer automatiquement les priorités selon les compétences et passions."
	work_hdr.add_child(auto_b)
	work_content.add_child(work_hdr)
	var hint := _hint("1 = priorité max · 4 = jamais · Flamme = passion (XP ×1.5 / ×2.25) · + = compétences du colon.")
	hint.custom_minimum_size = Vector2(720, 0)
	work_content.add_child(hint)
	work_content.add_child(_divider())

	var grid := GridContainer.new()
	grid.columns = 1 + Game.pawns.size()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 2)
	grid.add_child(_label("Métier", 11, C_MUTED))
	for p in Game.pawns:
		var p_col_ref: Pawn = p
		var exp_on: bool = _expanded_pawns.get(p.id, false)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		var icon := TextureRect.new()
		icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style())
		icon.custom_minimum_size = Vector2(20, 20)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(icon)
		hb.add_child(_label(p.pname.split(" ")[0], 12, C_TEXT))
		var exp_b := _button("▾" if exp_on else "+", func():
			_expanded_pawns[p_col_ref.id] = not _expanded_pawns.get(p_col_ref.id, false)
			_rebuild_work_panel(), 10)
		exp_b.set_meta("pad_x", 4)
		exp_b.set_meta("pad_y", 1)
		exp_b.custom_minimum_size = Vector2(22, 20)
		exp_b.tooltip_text = "Déplier / replier l'arborescence détaillée de %s" % p.pname
		_apply_button_styles(exp_b, exp_on)
		hb.add_child(exp_b)
		grid.add_child(hb)

	for work in Defs.WORK_ORDER:
		var wl := _label(Defs.WORKS[work].name, 12, C_TEXT)
		wl.custom_minimum_size = Vector2(130, 0)
		grid.add_child(wl)
		for p in Game.pawns:
			var pawn_ref: Pawn = p
			var work_ref: String = work
			var pri: int = p.priorities.get(work, 4)
			var col := Color(0.42, 0.92, 0.48) if pri == 1 else (
					Color(0.68, 0.88, 0.42) if pri == 2 else (
					Color(0.92, 0.78, 0.34) if pri == 3 else Color(0.48, 0.46, 0.42)))
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.text = str(pri)
			b.tooltip_text = "%s — %s : priorité %d" % [p.pname, Defs.WORKS[work].name, pri]
			b.add_theme_font_size_override("font_size", 12)
			b.add_theme_color_override("font_color", col)
			b.add_theme_color_override("font_hover_color", Color.WHITE)
			b.custom_minimum_size = Vector2(54, 21)
			b.add_theme_stylebox_override("normal", style_button(Color(0.08, 0.09, 0.105, 0.95), Color(0.30, 0.28, 0.24), 4, 1))
			b.add_theme_stylebox_override("hover", style_button(C_CARD_HOVER, C_BORDER_HOVER, 4, 1))
			b.add_theme_stylebox_override("pressed", style_button(C_CARD_ACT, C_GOLD, 4, 1))
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			b.pressed.connect(func():
				var cur: int = pawn_ref.priorities.get(work_ref, 4)
				pawn_ref.priorities[work_ref] = (cur + 1) if cur < 4 else 1
				_rebuild_panels())
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 2)
			cell.add_child(b)
			# flamme(s) de passion pour la compétence de ce métier
			var sk_id = Defs.WORKS[work].get("skill", null)
			if sk_id != null and not str(sk_id).is_empty():
				var pas: int = p.passion(sk_id)
				for i in pas:
					var fic := TextureRect.new()
					fic.texture = TexGen.passion_icon(pas >= 2)
					fic.custom_minimum_size = Vector2(9, 11)
					fic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					fic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					fic.tooltip_text = "Passion « %s » : apprentissage accéléré" % Defs.SKILLS[sk_id]
					cell.add_child(fic)
			grid.add_child(cell)
	work_content.add_child(grid)
	# arborescence détaillée des colons dépliés (vague 8)
	var expanded_list: Array = []
	for p: Pawn in Game.pawns:
		if not p.dead and _expanded_pawns.get(p.id, false):
			expanded_list.append(p)
	if not expanded_list.is_empty():
		work_content.add_child(_divider())
		var tree_scroll := ScrollContainer.new()
		tree_scroll.custom_minimum_size = Vector2(730, 175)
		tree_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 6)
		for p: Pawn in expanded_list:
			var p_ref: Pawn = p
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", style_panel(C_CARD, C_BORDER, 4, 6))
			var cv := VBoxContainer.new()
			cv.add_theme_constant_override("separation", 4)
			var hdr := HBoxContainer.new()
			hdr.add_theme_constant_override("separation", 8)
			hdr.add_child(_label("Arborescence — %s (%d ans · tenue : %s)" % [
				p.pname, int(p.age), Game.outfits.get(p.outfit, {}).get("name", p.outfit)], 12, C_GOLD))
			cv.add_child(hdr)
			var tgrid := GridContainer.new()
			tgrid.columns = 3
			tgrid.add_theme_constant_override("h_separation", 8)
			tgrid.add_theme_constant_override("v_separation", 3)
			for work in Defs.WORK_ORDER:
				var w_ref: String = work
				var wd: Dictionary = Defs.WORKS[work]
				var sk_id = wd.get("skill", null)
				var sk_txt: String = wd.name
				if sk_id != null and not str(sk_id).is_empty():
					sk_txt += " (%s %d)" % [Defs.SKILLS[sk_id], p.skill_lv(sk_id)]
				var row_hb := HBoxContainer.new()
				row_hb.add_theme_constant_override("separation", 4)
				var pri: int = p.priorities.get(work, 4)
				var pb := _button("%d" % pri, func():
					var cpri: int = p_ref.priorities.get(w_ref, 4)
					p_ref.priorities[w_ref] = (cpri + 1) if cpri < 4 else 1
					_rebuild_work_panel(), 10)
				pb.set_meta("pad_x", 4)
				pb.set_meta("pad_y", 1)
				pb.custom_minimum_size = Vector2(24, 20)
				_apply_button_styles(pb, false)
				row_hb.add_child(pb)
				var lbl := _label(sk_txt, 10, C_TEXT if p.outfit_allows(work) else Color(0.92, 0.50, 0.35))
				lbl.custom_minimum_size = Vector2(195, 0)
				lbl.clip_text = true
				row_hb.add_child(lbl)
				tgrid.add_child(row_hb)
			cv.add_child(tgrid)
			card.add_child(cv)
			tv.add_child(card)
		tree_scroll.add_child(tv)
		work_content.add_child(tree_scroll)

# ---------------------------------------------------------------- Planning : grille 24 h par colon

const SCHED_COLORS := [Color(0.34, 0.34, 0.36), Color(0.38, 0.66, 0.34),
	Color(0.30, 0.50, 0.85), Color(0.80, 0.45, 0.72)]
const SCHED_NAMES := ["Libre", "Travail", "Sommeil", "Loisir"]

func _build_schedule_panel() -> void:
	schedule_panel = PanelContainer.new()
	schedule_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 6, 12))
	_anchored(schedule_panel, 0.5, 1.0, 0.5, 1.0, -470, -330, 470, -54)
	schedule_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	schedule_panel.visible = false
	schedule_content = VBoxContainer.new()
	schedule_content.add_theme_constant_override("separation", 6)
	schedule_panel.add_child(schedule_content)
	ui_root.add_child(schedule_panel)

func _rebuild_schedule_panel() -> void:
	if not schedule_panel.visible:
		return
	for c in schedule_content.get_children():
		c.queue_free()
	schedule_content.add_child(_label("PLANNING — 24 HEURES", 14, C_GOLD))
	var hint := _hint("Cliquez sur un bloc d'heure : Libre → Travail → Sommeil → Loisir.")
	hint.custom_minimum_size = Vector2(840, 0)
	schedule_content.add_child(hint)
	# légende
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 12)
	for i in 4:
		var lh := HBoxContainer.new()
		lh.add_theme_constant_override("separation", 4)
		var sw := ColorRect.new()
		sw.color = SCHED_COLORS[i]
		sw.custom_minimum_size = Vector2(12, 12)
		lh.add_child(sw)
		lh.add_child(_label(SCHED_NAMES[i], 11, C_MUTED))
		legend.add_child(lh)
	schedule_content.add_child(legend)
	schedule_content.add_child(_divider())

	var grid := GridContainer.new()
	grid.columns = 2 + 24
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 3)
	# en-têtes d'heures
	grid.add_child(_label("", 10, C_MUTED))
	grid.add_child(_label("", 10, C_MUTED))
	for h in 24:
		var hl := _label("%02d" % h, 9, C_GOLD if h in [0, 6, 12, 18, 22] else C_MUTED)
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hl.custom_minimum_size = Vector2(26, 0)
		grid.add_child(hl)
	# une ligne par colon
	for p in Game.pawns:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		var icon := TextureRect.new()
		icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style())
		icon.custom_minimum_size = Vector2(20, 20)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(icon)
		hb.add_child(_label(p.pname.split(" ")[0], 11, C_TEXT))
		grid.add_child(hb)
		# indicateur de la tranche en cours
		var now_l := _label("▶", 10, C_GOLD)
		now_l.visible = false
		grid.add_child(now_l)
		for h in 24:
			var pawn_ref: Pawn = p
			var hour_ref := h
			var val: int = p.schedule[h] if h < p.schedule.size() else 1
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(26, 22)
			b.tooltip_text = "%s — %02dh : %s" % [p.pname, h, SCHED_NAMES[val]]
			b.add_theme_stylebox_override("normal", style_button(
				SCHED_COLORS[val].darkened(0.25), SCHED_COLORS[val], 2, 1))
			b.add_theme_stylebox_override("hover", style_button(
				SCHED_COLORS[val].lightened(0.18), C_GOLD, 2, 1))
			b.add_theme_stylebox_override("pressed", style_button(
				SCHED_COLORS[val].lightened(0.10), C_GOLD, 2, 1))
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			b.pressed.connect(func():
				var cur: int = pawn_ref.schedule[hour_ref] if hour_ref < pawn_ref.schedule.size() else 1
				pawn_ref.schedule[hour_ref] = (cur + 1) % 4
				_rebuild_panels())
			grid.add_child(b)
			if h == int(Game.hour()):
				now_l.visible = true
	schedule_content.add_child(grid)

# ---------------------------------------------------------------- Animaux (vague 6)

func _build_animals_panel() -> void:
	animals_panel = PanelContainer.new()
	animals_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 6, 12))
	_anchored(animals_panel, 0.5, 1.0, 0.5, 1.0, -450, -430, 450, -54)
	animals_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	animals_panel.visible = false
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	hdr.add_child(_label("ANIMAUX DE LA COLONIE", 14, C_GOLD))
	_animals_search = _search_box("Filtrer par nom ou espèce…", _animals_filter, func(txt: String):
		_animals_filter = txt
		_rebuild_animals_panel())
	_animals_search.custom_minimum_size = Vector2(240, 26)
	hdr.add_child(_animals_search)
	outer.add_child(hdr)
	animals_content = VBoxContainer.new()
	animals_content.add_theme_constant_override("separation", 6)
	outer.add_child(animals_content)
	animals_panel.add_child(outer)
	ui_root.add_child(animals_panel)

func _rebuild_animals_panel() -> void:
	if not animals_panel.visible:
		return
	for c in animals_content.get_children():
		c.queue_free()
	var q := _animals_filter.strip_edges().to_lower()
	var tamed_list: Array = []
	for a: Animal in Game.animals:
		if not a.dead and a.tamed:
			if q.is_empty() or a.display_name().to_lower().find(q) >= 0 or a.def().name.to_lower().find(q) >= 0:
				tamed_list.append(a)
	if tamed_list.is_empty():
		var hint := _hint("Aucun animal correspondant — utilisez Ordres → Apprivoiser sur la faune sauvage ou achetez du bétail aux caravanes.")
		hint.custom_minimum_size = Vector2(820, 0)
		animals_content.add_child(hint)
		return
	animals_content.add_child(_hint("Bétail & compagnons (%d) — les animaux de garde protègent le camp ; créez un Enclos (Zones) pour contenir les troupeaux." % tamed_list.size()))
	animals_content.add_child(_divider())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(860, 260)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 5)
	for hdr in ["Animal", "Espèce", "Santé", "Faim", "Dressage", "Statut", "Actions"]:
		grid.add_child(_label(hdr, 11, C_MUTED))
	for a: Animal in tamed_list:
		var a_ref: Animal = a
		var nhb := HBoxContainer.new()
		nhb.add_theme_constant_override("separation", 5)
		var ic := TextureRect.new()
		ic.texture = TexGen.animal(a.def_id)
		ic.custom_minimum_size = Vector2(22, 18)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		nhb.add_child(ic)
		var nb := _button(a.display_name(), func():
			Game.select(a_ref)
			if view != null:
				view.get_viewport().get_camera_2d().position = a_ref.pos * Defs.TILE, 11)
		nb.custom_minimum_size = Vector2(105, 24)
		nhb.add_child(nb)
		grid.add_child(nhb)
		grid.add_child(_label(a.def().name + (" (petit)" if a.baby else ""), 11, C_TEXT))
		grid.add_child(_label("%d%%" % roundi(a.hp / float(a.def().hp) * 100.0), 11,
			Color(0.45, 0.85, 0.45) if a.hp > float(a.def().hp) * 0.5 else Color(0.95, 0.45, 0.35)))
		grid.add_child(_label("%d%%" % roundi(a.food), 11,
			Color(0.45, 0.72, 0.92) if a.food > 30.0 else Color(0.95, 0.52, 0.28)))
		# dressage
		var tr_parts: Array = []
		for act in a.def().get("trainable", []):
			var lv := roundi(a.train_level(act))
			tr_parts.append("%s %d%%" % [Defs.TRAINABLE[act].name.substr(0, 5), lv])
		grid.add_child(_label(", ".join(PackedStringArray(tr_parts)) if not tr_parts.is_empty() else "—", 11,
			Color(0.70, 0.88, 1.0) if not tr_parts.is_empty() else C_MUTED))
		# statut (gestation / produit / enclos)
		var st_parts: Array = []
		if a.pregnant_until > Game.tick:
			var gd := maxf(0.1, (a.pregnant_until - Game.tick) / float(Defs.TICKS_PER_DAY))
			st_parts.append("Pleine (%.1f j)" % gd)
		if not a.product_ready.is_empty():
			for pid in a.product_ready:
				st_parts.append("%d %s" % [int(a.product_ready[pid]), Defs.ITEMS[pid].name])
		if Game.world.pen_zone_at(a.tile()).has_area():
			st_parts.append("Enclos")
		grid.add_child(_label(", ".join(PackedStringArray(st_parts)) if not st_parts.is_empty() else "Libre", 11, C_TEXT))
		# actions
		var ahb := HBoxContainer.new()
		ahb.add_theme_constant_override("separation", 4)
		var sb := _button("Annuler abatt." if a.slaughter_flag else "Abattre", func():
			a_ref.slaughter_flag = not a_ref.slaughter_flag
			_rebuild_animals_panel(), 10)
		if a.slaughter_flag:
			_apply_button_styles(sb, true)
		ahb.add_child(sb)
		var rb := _button("Relâcher", func():
			a_ref.release_to_wild()
			_rebuild_animals_panel(), 10)
		ahb.add_child(rb)
		grid.add_child(ahb)
	scroll.add_child(grid)
	animals_content.add_child(scroll)

# ---------------------------------------------------------------- Restrictions de zones (vague 6)

func _build_restrictions_panel() -> void:
	restrictions_panel = PanelContainer.new()
	restrictions_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 6, 12))
	_anchored(restrictions_panel, 0.5, 1.0, 0.5, 1.0, -340, -340, 340, -54)
	restrictions_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	restrictions_panel.visible = false
	restrictions_content = VBoxContainer.new()
	restrictions_content.add_theme_constant_override("separation", 6)
	restrictions_panel.add_child(restrictions_content)
	ui_root.add_child(restrictions_panel)

func _rebuild_restrictions_panel() -> void:
	if not restrictions_panel.visible:
		return
	for c in restrictions_content.get_children():
		c.queue_free()
	restrictions_content.add_child(_label("RESTRICTIONS DE ZONES", 14, C_GOLD))
	var hint := _hint("Définissez une zone autorisée pour confiner le travail d'un colon (dormir, manger et défendre restent prioritaires).")
	hint.custom_minimum_size = Vector2(620, 0)
	restrictions_content.add_child(hint)
	restrictions_content.add_child(_divider())
	for p: Pawn in Game.pawns:
		if p.dead:
			continue
		var p_ref: Pawn = p
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style())
		ic.custom_minimum_size = Vector2(22, 22)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var nl := _label(p.pname, 12, C_TEXT)
		nl.custom_minimum_size = Vector2(150, 0)
		hb.add_child(nl)
		var ztxt := "Partout" if p.allowed_zones.is_empty() else ("%d zone%s autorisée%s" % [
			p.allowed_zones.size(), "s" if p.allowed_zones.size() > 1 else "",
			"s" if p.allowed_zones.size() > 1 else ""])
		var zl := _label(ztxt, 11, C_MUTED if p.allowed_zones.is_empty() else Color(0.55, 0.85, 1.0))
		zl.custom_minimum_size = Vector2(145, 0)
		hb.add_child(zl)
		var set_b := _button("+ Zone autorisée", func():
			Game.select(p_ref)
			_set_tool({"kind": "zone_restrict", "pawn": p_ref})
			_toggle_menu("restrictions"), 11)
		hb.add_child(set_b)
		var clr_b := _button("Tout autoriser", func():
			p_ref.allowed_zones.clear()
			_rebuild_restrictions_panel()
			if view != null:
				view.zones_layer.queue_redraw(), 11)
		clr_b.disabled = p.allowed_zones.is_empty()
		hb.add_child(clr_b)
		restrictions_content.add_child(hb)

# ---------------------------------------------------------------- Assign / Tenues (vague 8)

func _build_assign_panel() -> void:
	assign_panel = PanelContainer.new()
	assign_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 6, 12))
	_anchored(assign_panel, 0.5, 1.0, 0.5, 1.0, -420, -420, 420, -54)
	assign_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	assign_panel.visible = false
	assign_content = VBoxContainer.new()
	assign_content.add_theme_constant_override("separation", 6)
	assign_panel.add_child(assign_content)
	ui_root.add_child(assign_panel)

func _rebuild_assign_panel() -> void:
	if not assign_panel.visible:
		return
	for c in assign_content.get_children():
		c.queue_free()
	assign_content.add_child(_label("TENUES & UNIFORMES (ASSIGN)", 14, C_GOLD))
	var hint := _hint("Assignez une tenue à chaque colon. Certains profils bloquent un métier si les pièces requises manquent.")
	hint.custom_minimum_size = Vector2(780, 0)
	assign_content.add_child(hint)
	assign_content.add_child(_divider())
	var oids := Game.outfits.keys()
	var grid := GridContainer.new()
	grid.columns = 2 + oids.size()
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	grid.add_child(_label("Colon", 11, C_MUTED))
	for oid in oids:
		grid.add_child(_label(Game.outfits[oid].name, 11, C_GOLD))
	grid.add_child(_label("État", 11, C_MUTED))
	for p: Pawn in Game.pawns:
		if p.dead:
			continue
		var p_ref: Pawn = p
		var nhb := HBoxContainer.new()
		nhb.add_theme_constant_override("separation", 5)
		var ic := TextureRect.new()
		ic.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style())
		ic.custom_minimum_size = Vector2(20, 20)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		nhb.add_child(ic)
		var nl := _label(p.pname.split(" ")[0], 12, C_TEXT)
		nl.custom_minimum_size = Vector2(85, 0)
		nhb.add_child(nl)
		grid.add_child(nhb)
		for oid in oids:
			var oid_ref: String = oid
			var active: bool = p.outfit == oid
			var b := _button("✓" if active else "·", func():
				p_ref.outfit = oid_ref
				_rebuild_assign_panel()
				if work_panel.visible:
					_rebuild_work_panel(), 11)
			b.custom_minimum_size = Vector2(72, 24)
			b.tooltip_text = Game.outfits[oid].get("desc", "")
			if active:
				_apply_button_styles(b, true)
			grid.add_child(b)
		var ok := p.outfit_satisfied()
		var st_l := _label("Conforme" if ok else "Incomplet", 11,
			Color(0.45, 0.88, 0.48) if ok else Color(0.95, 0.62, 0.28))
		grid.add_child(st_l)
	assign_content.add_child(grid)
	assign_content.add_child(_divider())
	assign_content.add_child(_label("ÉDITION DES TENUES (PIÈCES REQUISES)", 12, C_GOLD))
	var piece_ids := ["shirt_cloth", "pants_cloth", "cap_leather", "vest_leather"]
	for oid in oids:
		if oid == "anything":
			continue
		var oid_ref: String = oid
		var od: Dictionary = Game.outfits[oid]
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		var ol := _label(od.name, 11, C_TEXT)
		ol.custom_minimum_size = Vector2(95, 0)
		hb.add_child(ol)
		for pid in piece_ids:
			var pid_ref: String = pid
			var has_p: bool = pid in od.get("req", [])
			var pb := _button(("✓ " if has_p else "") + Defs.APPAREL[pid].name, func():
				var req: Array = Game.outfits[oid_ref].get("req", [])
				if pid_ref in req:
					req.erase(pid_ref)
				else:
					req.append(pid_ref)
				Game.outfits[oid_ref]["req"] = req
				_rebuild_assign_panel(), 10)
			if has_p:
				_apply_button_styles(pb, true)
			hb.add_child(pb)
		var gw: String = od.get("gate_work", "")
		if not gw.is_empty():
			hb.add_child(_label("→ %s" % Defs.WORKS.get(gw, {}).get("name", gw), 10, C_MUTED))
		assign_content.add_child(hb)
	if Game.world != null:
		var eq_btn := _button("Équiper les tenues depuis le stock", func():
			var tot := 0
			for p: Pawn in Game.pawns:
				tot += Game.equip_outfit_from_stock(p)
			show_toast("%d vêtement(s) équipé(s) depuis le stock." % tot if tot > 0 else "Aucune pièce disponible en stock.")
			_rebuild_assign_panel(), 11)
		assign_content.add_child(eq_btn)

	# vague 14 : politique de drogues par colon (usage automatique)
	assign_content.add_child(_divider())
	assign_content.add_child(_label("POLITIQUE DE DROGUES", 12, C_GOLD))
	var dhint := _hint("Cochez les drogues que chaque colon peut consommer de lui-même (manque, humeur). Les produits marqués « dépendance » créent un sevrage.")
	dhint.custom_minimum_size = Vector2(780, 0)
	assign_content.add_child(dhint)
	for p: Pawn in Game.pawns:
		if p.dead:
			continue
		var p_ref: Pawn = p
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		var nl := _label(p.pname.split(" ")[0], 11, C_TEXT)
		nl.custom_minimum_size = Vector2(85, 0)
		hb.add_child(nl)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("separation", 4)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for drug_id in Defs.DRUGS:
			var did: String = drug_id
			var active: bool = p_ref.drug_policy.get(did, false)
			var pb := _button(("✓ " if active else "") + Defs.DRUGS[did].name, func():
				p_ref.drug_policy[did] = not p_ref.drug_policy.get(did, false)
				_rebuild_assign_panel(), 10)
			if active:
				_apply_button_styles(pb, true)
			pb.tooltip_text = "%s — dépendance : %s" % [Defs.DRUGS[did].name,
				"oui" if Defs.DRUGS[did].get("addictive", false) else "non"]
			flow.add_child(pb)
		hb.add_child(flow)
		assign_content.add_child(hb)

# ---------------------------------------------------------------- Historique (vague 8)

func _build_history_panel() -> void:
	history_panel = PanelContainer.new()
	history_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 6, 12))
	_anchored(history_panel, 0.5, 1.0, 0.5, 1.0, -420, -420, 420, -54)
	history_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	history_panel.visible = false
	history_content = VBoxContainer.new()
	history_content.add_theme_constant_override("separation", 6)
	history_panel.add_child(history_content)
	ui_root.add_child(history_panel)

func _rebuild_history_panel() -> void:
	if not history_panel.visible:
		return
	for c in history_content.get_children():
		c.queue_free()
	history_content.add_child(_label("HISTORIQUE DE LA COLONIE (H)", 14, C_GOLD))
	var fbar := HBoxContainer.new()
	fbar.add_theme_constant_override("separation", 5)
	for fe in [["all", "Tout"], ["raid", "Raids"], ["death", "Morts"], ["quest", "Quêtes"],
			["research", "Recherche"], ["animal", "Animaux"], ["trade", "Commerce"], ["info", "Colonie"]]:
		var fid: String = fe[0]
		var fb := _button(fe[1], func():
			_history_filter = fid
			_rebuild_history_panel(), 11)
		if _history_filter == fid:
			_apply_button_styles(fb, true)
		fbar.add_child(fb)
	history_content.add_child(fbar)
	history_content.add_child(_divider())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(780, 270)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 4)
	var shown := 0
	for i in range(Game.history.size() - 1, -1, -1):
		var e: Dictionary = Game.history[i]
		if _history_filter != "all" and e.get("type", "info") != _history_filter:
			continue
		var d_num: int = 1 + int((int(e.get("tick", 0)) + 6.0 * Defs.TICKS_PER_HOUR) / Defs.TICKS_PER_DAY)
		var tcol := C_TEXT
		match e.get("type", "info"):
			"raid":
				tcol = Color(0.96, 0.45, 0.38)
			"death":
				tcol = Color(0.92, 0.30, 0.30)
			"quest":
				tcol = Color(0.95, 0.80, 0.34)
			"research":
				tcol = Color(0.50, 0.80, 0.98)
			"animal":
				tcol = Color(0.58, 0.88, 0.50)
			"trade":
				tcol = Color(0.90, 0.78, 0.45)
		var rl := _label("Jour %d · %s" % [d_num, e.get("text", "")], 12, tcol)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.custom_minimum_size = Vector2(750, 0)
		lv.add_child(rl)
		shown += 1
	if shown == 0:
		lv.add_child(_hint("Aucun événement enregistré dans cette catégorie."))
	scroll.add_child(lv)
	history_content.add_child(scroll)

# ---------------------------------------------------------------- Stats (vague 8)

func _build_stats_panel() -> void:
	stats_panel = PanelContainer.new()
	stats_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 6, 12))
	_anchored(stats_panel, 0.5, 1.0, 0.5, 1.0, -420, -410, 420, -54)
	stats_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stats_panel.visible = false
	stats_content = VBoxContainer.new()
	stats_content.add_theme_constant_override("separation", 6)
	stats_panel.add_child(stats_content)
	ui_root.add_child(stats_panel)

func _rebuild_stats_panel() -> void:
	if not stats_panel.visible:
		return
	for c in stats_content.get_children():
		c.queue_free()
	stats_content.add_child(_label("STATISTIQUES DANS LE TEMPS", 14, C_GOLD))
	var rc := Game.resource_counts()
	var gw := 0.0
	if Game.factions != null:
		for fid in ["tribe", "merchants", "empire"]:
			gw += float(Game.factions.goodwill.get(fid, 0.0))
		gw /= 3.0
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 16)
	legend.add_child(_label("● Nourriture : %d" % int(rc.get("food", 0)), 12, Color(0.42, 0.86, 0.46)))
	legend.add_child(_label("● Population : %d" % Game.pawns.size(), 12, Color(0.45, 0.78, 0.98)))
	legend.add_child(_label("● Argent : %d" % Game.silver_count(), 12, Color(0.95, 0.80, 0.34)))
	legend.add_child(_label("● Réputation : %+d" % roundi(gw), 12, Color(0.94, 0.52, 0.48)))
	stats_content.add_child(legend)
	stats_content.add_child(_divider())
	var graph := StatsGraph.new()
	graph.custom_minimum_size = Vector2(780, 230)
	stats_content.add_child(graph)
	graph.queue_redraw()
	stats_content.add_child(_hint("Échantillons relevés toutes les 6 heures (%d points enregistrés)." % Game.stats_history.size()))

# ---------------------------------------------------------------- Recherche

func _build_research_panel() -> void:
	research_panel = PanelContainer.new()
	research_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 6, 12))
	_anchored(research_panel, 0.5, 1.0, 0.5, 1.0, -420, -430, 420, -54)
	research_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	research_panel.visible = false
	research_content = VBoxContainer.new()
	research_content.add_theme_constant_override("separation", 5)
	research_panel.add_child(research_content)
	ui_root.add_child(research_panel)

func _rebuild_research_panel() -> void:
	if not research_panel.visible or Game.research == null:
		return
	for c in research_content.get_children():
		c.queue_free()
	research_content.add_child(_label("RECHERCHE", 14, C_GOLD))
	# projet en cours
	if Game.research.current.is_empty():
		var hint := _hint("Sélectionnez un projet : un colon au métier Recherche y travaillera sur un Banc de recherche.")
		hint.custom_minimum_size = Vector2(800, 0)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		research_content.add_child(hint)
	else:
		var node: Dictionary = Defs.RESEARCH_TREE[Game.research.current]
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		hb.add_child(_label("Projet : %s" % node.name, 13, C_TEXT))
		var frac := clampf(Game.research.progress / float(node.cost), 0.0, 1.0)
		hb.add_child(_mini_bar(200, 10, frac, Color(0.45, 0.72, 0.95)))
		var pct := _label("%d %%" % roundi(frac * 100.0), 12, C_GOLD)
		pct.custom_minimum_size = Vector2(48, 0)
		hb.add_child(pct)
		research_content.add_child(hb)
	research_content.add_child(_divider())
	# arbre par branches
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(820, 300)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	var branches := {}
	for nid in Defs.RESEARCH_TREE:
		var br: String = Defs.RESEARCH_TREE[nid].branch
		if not branches.has(br):
			branches[br] = []
		branches[br].append(nid)
	for br in branches:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 5)
		col.add_child(_label(br.to_upper(), 11, C_GOLD))
		for nid in branches[br]:
			col.add_child(_research_node_button(nid))
		grid.add_child(col)
	scroll.add_child(grid)
	research_content.add_child(scroll)

func _research_node_button(nid: String) -> Button:
	var node: Dictionary = Defs.RESEARCH_TREE[nid]
	var done_n: bool = Game.research.is_done(nid)
	var avail: bool = Game.research.can_research(nid)
	var cur: bool = Game.research.current == nid
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	var txt := "✔ " if done_n else ("▶ " if cur else "• ")
	txt += node.name
	b.text = txt
	b.tooltip_text = "%s\nCoût : %d points%s\n%s" % [node.name, node.cost,
		("\nRequiert : %s" % ", ".join(PackedStringArray(node.get("requires", [])))) if node.has("requires") else "",
		node.get("desc", "")]
	b.add_theme_font_size_override("font_size", 12)
	var col := C_MUTED if done_n else (Color(0.62, 0.84, 1.0) if avail else Color(0.40, 0.38, 0.35))
	b.add_theme_color_override("font_color", C_GOLD if cur else col)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", style_button(Color(0.075, 0.085, 0.10, 0.95), C_BORDER, 6, 3))
	b.add_theme_stylebox_override("hover", style_button(C_CARD_HOVER, C_GOLD if avail else C_BORDER, 6, 3))
	b.add_theme_stylebox_override("pressed", style_button(C_CARD_ACT, C_GOLD, 6, 3))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if avail:
		var nid_ref := nid
		b.pressed.connect(func():
			Game.research.set_current(nid_ref)
			_rebuild_research_panel())
	return b

# ---------------------------------------------------------------- Factions

func _build_faction_panel() -> void:
	faction_panel = PanelContainer.new()
	faction_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 6, 12))
	_anchored(faction_panel, 0.5, 1.0, 0.5, 1.0, -330, -340, 330, -54)
	faction_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	faction_panel.visible = false
	faction_content = VBoxContainer.new()
	faction_content.add_theme_constant_override("separation", 6)
	faction_panel.add_child(faction_content)
	ui_root.add_child(faction_panel)

func _rebuild_faction_panel() -> void:
	if not faction_panel.visible or Game.factions == null:
		return
	for c in faction_content.get_children():
		c.queue_free()
	faction_content.add_child(_label("FACTIONS & DIPLOMATIE", 14, C_GOLD))
	faction_content.add_child(_label("Trésorerie : %d argent" % Game.silver_count(), 12, C_GOLD))
	faction_content.add_child(_divider())
	for fid in Defs.FACTIONS:
		var d: Dictionary = Defs.FACTIONS[fid]
		var gw: float = Game.factions.get_goodwill(fid)
		var hostile: bool = Game.factions.is_hostile(fid)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", style_panel(Color(0.13, 0.14, 0.165, 0.95), C_BORDER, 4, 7))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var dot := ColorRect.new()
		dot.color = d.c
		dot.custom_minimum_size = Vector2(12, 12)
		hb.add_child(dot)
		hb.add_child(_label(d.name, 13, C_TEXT))
		var tag := "HOSTILE" if hostile else ("Alliée" if gw > 60 else "Neutre")
		hb.add_child(_label(tag, 11, Color(0.94, 0.42, 0.36) if hostile else Color(0.55, 0.85, 0.55)))
		v.add_child(hb)
		var gwb := HBoxContainer.new()
		gwb.add_theme_constant_override("separation", 6)
		var gl := _label("Opinion", 10, C_MUTED)
		gl.custom_minimum_size = Vector2(50, 0)
		gwb.add_child(gl)
		gwb.add_child(_mini_bar(140, 8, clampf((gw + 100.0) / 200.0, 0.0, 1.0),
			Color(0.94, 0.42, 0.36) if gw < 0 else Color(0.55, 0.85, 0.55)))
		gwb.add_child(_label("%+.0f" % gw, 10, C_TEXT))
		v.add_child(gwb)
		if not hostile:
			var hb2 := HBoxContainer.new()
			hb2.add_theme_constant_override("separation", 6)
			var fid_ref: String = fid
			var gift_b := _button("Cadeau (−50 argent, +10)", func():
				if not Game.factions.send_gift(fid_ref):
					show_toast("Pas assez d'argent pour un cadeau.")
				_rebuild_faction_panel(), 11)
			hb2.add_child(gift_b)
			if fid == "merchants":
				var rein_b := _button("Renforts (−200)", func():
					if not Game.factions.request_reinforcements():
						show_toast("Renforts refusés (opinion ≥ 20 et 200 argent requis).")
					_rebuild_faction_panel(), 11)
				hb2.add_child(rein_b)
			v.add_child(hb2)
		card.add_child(v)
		faction_content.add_child(card)
	faction_content.add_child(_divider())
	# marchand orbital (recherche)
	var orbital_ok: bool = Game.research.is_done("orbital_beacon")
	var orb := _button(("Appeler le marchand orbital (−100 argent)" if orbital_ok
			else "Marchand orbital : recherche « Balise orbitale » requise"), func():
		if not Game.call_orbital_trader():
			show_toast("Impossible d'appeler le marchand orbital (recherche ou argent).")
		_rebuild_faction_panel(), 12)
	if not orbital_ok:
		orb.disabled = true
	faction_content.add_child(orb)

# ---------------------------------------------------------------- Quêtes

func _build_quest_panel() -> void:
	quest_panel = PanelContainer.new()
	quest_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 6, 12))
	_anchored(quest_panel, 0.5, 1.0, 0.5, 1.0, -330, -340, 330, -54)
	quest_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	quest_panel.visible = false
	quest_content = VBoxContainer.new()
	quest_content.add_theme_constant_override("separation", 6)
	quest_panel.add_child(quest_content)
	ui_root.add_child(quest_panel)

func _rebuild_quest_panel() -> void:
	if not quest_panel.visible or Game.quests == null:
		return
	for c in quest_content.get_children():
		c.queue_free()
	quest_content.add_child(_label("QUÊTES", 14, C_GOLD))
	if Game.quests.active.is_empty():
		var hint := _hint("Aucune quête en cours — de nouvelles offres arrivent tous les 2 à 4 jours.")
		hint.custom_minimum_size = Vector2(600, 0)
		quest_content.add_child(hint)
		return
	quest_content.add_child(_divider())
	for q in Game.quests.active:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", style_panel(Color(0.13, 0.14, 0.165, 0.95), C_BORDER, 4, 7))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		v.add_child(_label(q.title, 13, C_GOLD))
		var desc := _label(q.desc, 11, C_MUTED)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(580, 0)
		v.add_child(desc)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var days_left: float = (q.deadline - Game.tick) / float(Defs.TICKS_PER_DAY)
		hb.add_child(_label("Récompense : %d argent · opinion +%d" % [q.reward_silver, q.reward_goodwill], 11, C_TEXT))
		hb.add_child(_label("Délai : %.1f j" % maxf(0.0, days_left), 11,
			Color(0.92, 0.72, 0.35) if days_left < 1.5 else C_MUTED))
		v.add_child(hb)
		if q.type == "delivery":
			var have: int = Game.world.total_item(q.item)
			var q_ref: Dictionary = q
			var del_b := _button("Livrer (%d/%d)" % [have, q.n], func():
				if not Game.quests.try_deliver(q_ref):
					show_toast("Pas assez de %s en stock." % Defs.ITEMS[q_ref.item].name)
				_rebuild_quest_panel(), 11)
			if have >= q.n:
				_apply_button_styles(del_b, true)
			del_b.disabled = have < q.n
			v.add_child(del_b)
		elif q.type == "hospitality":
			var fed := 0
			for r in q.refs:
				for vis in Game.visitors:
					if vis.id == r.vid and vis.food > 35.0:
						fed += 1
			v.add_child(_label("Visiteurs nourris : %d/%d" % [fed, q.refs.size()], 11, C_MUTED))
		elif q.type == "refugee":
			for p in Game.pawns:
				if p.id == q.pawn:
					v.add_child(_label("Santé du réfugié : %d %% (soigner à 70 %%)" % roundi(p.hp), 11, C_MUTED))
		card.add_child(v)
		quest_content.add_child(card)

# ---------------------------------------------------------------- Commerce

func _build_trade_panel() -> void:
	trade_panel = PanelContainer.new()
	trade_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 6, 12))
	_anchored(trade_panel, 0.5, 1.0, 0.5, 1.0, -420, -445, 420, -54)
	trade_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	trade_panel.visible = false
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 5)
	_trade_search = _search_box("Filtrer les articles à acheter ou vendre…", _trade_filter, func(txt: String):
		_trade_filter = txt
		_rebuild_trade_panel())
	outer.add_child(_trade_search)
	trade_content = VBoxContainer.new()
	trade_content.add_theme_constant_override("separation", 5)
	outer.add_child(trade_content)
	trade_panel.add_child(outer)
	ui_root.add_child(trade_panel)

func open_trade(caravan: Caravan) -> void:
	## Panneau d'échange avec une caravane présente (appelé depuis l'inspection).
	trade_caravan = caravan
	for m in menu_buttons:
		menu_buttons[m].button_pressed = false
		_apply_button_styles(menu_buttons[m], false)
	active_menu = "trade"
	sub_panel.visible = false
	work_panel.visible = false
	schedule_panel.visible = false
	assign_panel.visible = false
	animals_panel.visible = false
	restrictions_panel.visible = false
	research_panel.visible = false
	faction_panel.visible = false
	quest_panel.visible = false
	history_panel.visible = false
	stats_panel.visible = false
	architect_panel.visible = false
	architect_button.button_pressed = false
	trade_panel.visible = true
	_rebuild_trade_panel()

func _rebuild_trade_panel() -> void:
	if not trade_panel.visible:
		return
	for c in trade_content.get_children():
		c.queue_free()
	var c := trade_caravan
	if c == null or not c.is_trading():
		trade_panel.visible = false
		return
	var q := _trade_filter.strip_edges().to_lower()
	trade_content.add_child(_label("COMMERCE — %s" % Defs.FACTIONS[c.faction].name, 14, C_GOLD))
	var gw: float = Game.factions.get_goodwill(c.faction)
	trade_content.add_child(_label("Trésorerie de la colonie : %d argent · opinion de la faction : %+.0f"
		% [Game.silver_count(), gw], 12, C_TEXT))
	var left_label := _label("En caisse du marchand : %d argent" % int(c.silver), 11, C_MUTED)
	trade_content.add_child(left_label)
	trade_content.add_child(_divider())
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	# colonne achat
	var buy_col := VBoxContainer.new()
	buy_col.add_theme_constant_override("separation", 4)
	buy_col.add_child(_label("ACHAT (stock du marchand)", 12, C_GOLD))
	var buy_scroll := ScrollContainer.new()
	buy_scroll.custom_minimum_size = Vector2(400, 260)
	var buy_v := VBoxContainer.new()
	buy_v.add_theme_constant_override("separation", 3)
	for s: ItemStack in c.stock:
		if s.n <= 0:
			continue
		if not q.is_empty() and Defs.ITEMS[s.id].name.to_lower().find(q) < 0:
			continue
		buy_v.add_child(_trade_row(s, c, true))
	for ai in c.animals.size():
		var ae: Dictionary = c.animals[ai]
		if not q.is_empty() and Defs.ANIMALS[ae.def_id].name.to_lower().find(q) < 0:
			continue
		var aprice: int = maxi(10, roundi(float(ae.price) * Game.factions.price_mult(c.faction)))
		var arow := PanelContainer.new()
		arow.add_theme_stylebox_override("panel", style_panel(Color(0.12, 0.13, 0.155, 0.95), C_BORDER, 3, 4))
		var ahb := HBoxContainer.new()
		ahb.add_theme_constant_override("separation", 6)
		var aic := TextureRect.new()
		aic.texture = TexGen.animal(ae.def_id)
		aic.custom_minimum_size = Vector2(20, 18)
		aic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		aic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ahb.add_child(aic)
		var albl := _label("%s (apprivoisé)" % Defs.ANIMALS[ae.def_id].name, 11, C_TEXT)
		albl.custom_minimum_size = Vector2(160, 0)
		ahb.add_child(albl)
		var apl := _label("%d ⟡" % aprice, 11, C_GOLD)
		apl.custom_minimum_size = Vector2(44, 0)
		ahb.add_child(apl)
		var ai_ref: int = ai
		var c_ref := c
		var abuy := _button("Acheter", func():
			if Game.buy_animal_from_caravan(c_ref, ai_ref) == null:
				show_toast("Pas assez d'argent.")
			_rebuild_trade_panel(), 11)
		ahb.add_child(abuy)
		arow.add_child(ahb)
		buy_v.add_child(arow)
	buy_scroll.add_child(buy_v)
	buy_col.add_child(buy_scroll)
	cols.add_child(buy_col)
	# colonne vente
	var sell_col := VBoxContainer.new()
	sell_col.add_theme_constant_override("separation", 4)
	sell_col.add_child(_label("VENTE (stock de la colonie)", 12, C_GOLD))
	var sell_scroll := ScrollContainer.new()
	sell_scroll.custom_minimum_size = Vector2(400, 260)
	var sell_v := VBoxContainer.new()
	sell_v.add_theme_constant_override("separation", 3)
	for item_id in _sellable_items():
		var n: int = Game.world.total_item(item_id)
		if n <= 0:
			continue
		if not q.is_empty() and Defs.ITEMS[item_id].name.to_lower().find(q) < 0:
			continue
		var fake := ItemStack.new()
		fake.id = item_id
		fake.n = n
		fake.quality = -1
		sell_v.add_child(_trade_row(fake, c, false))
	sell_scroll.add_child(sell_v)
	sell_col.add_child(sell_scroll)
	cols.add_child(sell_col)
	trade_content.add_child(cols)
	trade_content.add_child(_divider())
	var close_b := _button("Fermer le comptoir", func():
		trade_panel.visible = false
		trade_caravan = null
		active_menu = ""
	, 12)
	trade_content.add_child(close_b)

func _sellable_items() -> Array:
	## Objets de la colonie négociables (par valeur décroissante d'intérêt).
	return [Defs.WOOD, Defs.STONE, Defs.STEEL, Defs.LEATHER, Defs.WOOL, Defs.CLOTH,
		Defs.COMPONENT, Defs.GOLD, Defs.JADE, Defs.PLASTEEL, Defs.URANIUM, Defs.CHEMFUEL,
		Defs.APPAREL_SHIRT, Defs.APPAREL_PANTS, Defs.APPAREL_CAP, Defs.APPAREL_VEST,
		Defs.BIONIC_PART, Defs.MILK, Defs.EGG, Defs.RICE, Defs.POTATO, Defs.CORN,
		Defs.BERRIES, Defs.MEAT, Defs.MEAL, Defs.SURVIVAL, Defs.FINE_MEAL,
		Defs.LUXURY_MEAL, Defs.MED, Defs.BANDAGE, Defs.MED2, Defs.AMMO,
		"weapon_bow", "weapon_crossbow", "weapon_pistol", "weapon_rifle",
		"weapon_sniper", "weapon_grenade_launcher"]

func _trade_row(s: ItemStack, c: Caravan, is_buy: bool) -> PanelContainer:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", style_panel(Color(0.12, 0.13, 0.155, 0.95), C_BORDER, 3, 4))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var ic := TextureRect.new()
	ic.texture = TexGen.item(s.id, s.quality)
	ic.custom_minimum_size = Vector2(18, 18)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(ic)
	var name_txt: String = Defs.ITEMS[s.id].name
	if s.quality >= 0:
		name_txt += " (%s)" % Defs.quality_name(s.quality)
	var lbl := _label("%d × %s" % [s.n, name_txt], 11, C_TEXT)
	lbl.custom_minimum_size = Vector2(160, 0)
	lbl.clip_text = true
	hb.add_child(lbl)
	var unit: float = c.price_of(s.id, s.quality) if is_buy else c.sale_price(s.id, s.quality)
	var price := _label("%d ⟡" % maxi(1, roundi(unit)), 11, C_GOLD)
	price.custom_minimum_size = Vector2(44, 0)
	hb.add_child(price)
	for count in [1, 10, s.n]:
		if count <= 0 or (count == 10 and s.n <= 10 and count != s.n):
			continue
		var n_ref: int = count
		var b := Button.new()
		b.text = "×1" if count == 1 else ("×10" if count == 10 else "tout")
		b.add_theme_font_size_override("font_size", 11)
		_apply_button_styles(b, false)
		var c_ref := c
		var s_ref: ItemStack = s
		var buy_ref := is_buy
		b.pressed.connect(func():
			if buy_ref:
				Game.buy_from_caravan(c_ref, s_ref.id, n_ref)
			else:
				Game.sell_to_caravan(c_ref, s_ref.id, n_ref)
			_rebuild_trade_panel())
		hb.add_child(b)
	row.add_child(hb)
	return row

# ---------------------------------------------------------------- inspection (bas-gauche)

func _build_inspect() -> void:
	inspect_panel = PanelContainer.new()
	inspect_panel.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 5, 10))
	_anchored(inspect_panel, 0.0, 1.0, 0.0, 1.0, 10, -455, 322, -54)
	inspect_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	inspect_panel.visible = false
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inspect_content = VBoxContainer.new()
	inspect_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspect_content.add_theme_constant_override("separation", 4)
	scroll.add_child(inspect_content)
	inspect_panel.add_child(scroll)
	ui_root.add_child(inspect_panel)

func _refresh_inspect() -> void:
	for c in inspect_content.get_children():
		c.queue_free()
	var sel = Game.selected
	if sel == null or Game.world == null:
		inspect_panel.visible = false
		return
	inspect_panel.visible = not architect_panel.visible
	if sel is Pawn:
		_inspect_pawn(sel)
	elif sel is Animal:
		var a: Animal = sel
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.animal(a.def_id)
		ic.custom_minimum_size = Vector2(36, 32)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var title := a.display_name()
		if not a.aname.is_empty():
			title += " (%s)" % a.def().name
		if a.baby:
			title += " · Petit"
		var nl := _label(title, 15, Color(0.95, 0.38, 0.30) if a.manhunter else C_GOLD)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(nl)
		hb.add_child(_center_btn(a.pos))
		inspect_content.add_child(hb)
		_bar("Santé", a.hp / float(a.def().hp) * 100.0, Color(0.75, 0.52, 0.35))
		_bar("Faim", a.food, Color(0.45, 0.72, 0.92) if a.food > 30 else Color(0.92, 0.5, 0.24))
		if a.manhunter:
			inspect_content.add_child(_label("Bête enragée — attaque à vue !", 11, Color(0.96, 0.42, 0.35)))
		elif a.tamed:
			var status := "Apprivoisé"
			if is_instance_valid(a.master) and not a.master.dead:
				status += " · Maître : %s" % a.master.pname.split(" ")[0]
			inspect_content.add_child(_label(status, 11, Color(0.55, 0.85, 0.95)))
			if a.pregnant_until > Game.tick:
				var gd := maxf(0.1, (a.pregnant_until - Game.tick) / float(Defs.TICKS_PER_DAY))
				inspect_content.add_child(_label("Gestation : %.1f j avant mise bas" % gd, 11, Color(0.92, 0.78, 0.42)))
			if not a.product_ready.is_empty():
				var pp := []
				for pid in a.product_ready:
					pp.append("%d %s" % [int(a.product_ready[pid]), Defs.ITEMS[pid].name])
				inspect_content.add_child(_label("À collecter : %s" % ", ".join(PackedStringArray(pp)), 11, Color(0.60, 0.92, 0.60)))
			var trainable: Array = a.def().get("trainable", [])
			if not trainable.is_empty():
				inspect_content.add_child(_divider())
				inspect_content.add_child(_label("DRESSAGE", 11, C_GOLD))
				for act in trainable:
					_bar(Defs.TRAINABLE[act].name, a.train_level(act), Color(0.55, 0.80, 0.96))
			var abtns := HBoxContainer.new()
			abtns.add_theme_constant_override("separation", 6)
			abtns.add_child(_button("Annuler abattage" if a.slaughter_flag else "Abattre", func():
				a.slaughter_flag = not a.slaughter_flag
				_refresh_inspect(), 11))
			abtns.add_child(_button("Relâcher", func():
				a.release_to_wild()
				_refresh_inspect(), 11))
			inspect_content.add_child(abtns)
		else:
			if a.tame_progress > 0.0 or a.tame_flag:
				_bar("Appriv.", a.tame_progress, Color(0.45, 0.78, 0.95))
			var wbtns := HBoxContainer.new()
			wbtns.add_theme_constant_override("separation", 6)
			wbtns.add_child(_button("Annuler chasse" if a.hunt_flag else "Chasser", func():
				a.hunt_flag = not a.hunt_flag
				_refresh_inspect(), 11))
			if a.def().get("tameable", false):
				wbtns.add_child(_button("Annuler appriv." if a.tame_flag else "Apprivoiser", func():
					a.tame_flag = not a.tame_flag
					_refresh_inspect(), 11))
			inspect_content.add_child(wbtns)
	elif sel is Raider:
		var r: Raider = sel
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.mechanoid(r.mech_type) if r.mech else TexGen.pawn(r.shirt, r.skin, r.hair, r.hair_style, true)
		ic.custom_minimum_size = Vector2(28, 36)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var title := r.pname if r.mech else ("Pillard" if not (r.surrendered or r.prisoner) else ("Prisonnier" if r.prisoner else "Pillard rendu"))
		if r.friendly:
			title = "Renfort allié"
		elif not r.mech and not r.prisoner and not r.surrendered and r.role != "melee":
			title += " (%s)" % Defs.RAID_TYPES.get(r.role, {}).get("name", r.role)
		var nl := _label(title, 15, Color(0.96, 0.45, 0.38) if not r.prisoner else Color(0.62, 0.78, 1.0))
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(nl)
		hb.add_child(_center_btn(r.pos))
		inspect_content.add_child(hb)
		_bar("Santé", r.hp / r.max_hp() * 100.0, Color(0.88, 0.30, 0.25))
		if not r.weapon.is_empty() and Defs.WEAPONS.has(r.weapon):
			inspect_content.add_child(_label("Arme : %s" % Defs.WEAPONS[r.weapon].name, 11, C_MUTED))
		if r.role == "sappers" and r.explosives > 0:
			inspect_content.add_child(_label("Explosifs : %d charge(s)" % r.explosives, 11, Color(0.96, 0.68, 0.30)))
		if r.role == "siege" and r.siege_until > Game.tick:
			inspect_content.add_child(_label("Bombardement au mortier en cours !", 11, Color(0.96, 0.48, 0.28)))
		if r.friendly:
			var days_left: float = maxf(0.0, (r.leave_at - Game.tick) / float(Defs.TICKS_PER_DAY))
			inspect_content.add_child(_label("Combat pour la colonie — repart dans %.1f j" % days_left, 11, Color(0.55, 0.75, 0.95)))
		if r.prisoner:
			_bar("Faim", r.food, Color(0.45, 0.72, 0.92) if r.food > 30 else Color(0.92, 0.5, 0.24))
			inspect_content.add_child(_divider())
			inspect_content.add_child(_label("Captivité", 11, C_GOLD))
			var info := "Repas reçus : %d — chance de recrutement : %d %%"
			var chance := 0.30 + 0.10 * mini(r.feedings, 3) + (0.15 if r.food > 60.0 else 0.0)
			inspect_content.add_child(_label(info % [r.feedings, roundi(chance * 100.0)], 11, C_MUTED))
			var raider_ref: Raider = r
			var btns := HBoxContainer.new()
			btns.add_theme_constant_override("separation", 5)
			var recruit_b := _button("Recruter", func():
				if not Game.recruit_prisoner(raider_ref):
					show_toast("Refuse pour l'instant… (une tentative toutes les 5 h)")
				_refresh_inspect(), 11)
			btns.add_child(recruit_b)
			var ransom_b := _button("Rançon (+75)", func():
				Game.ransom_prisoner(raider_ref)
				Game.deselect(), 11)
			btns.add_child(ransom_b)
			var release_b := _button("Libérer", func():
				Game.release_prisoner(raider_ref)
				Game.deselect()
				show_toast("Le prisonnier a été libéré, il s'en va."), 11)
			btns.add_child(release_b)
			inspect_content.add_child(btns)
			var btns2 := HBoxContainer.new()
			btns2.add_theme_constant_override("separation", 5)
			var exec_b := _button("Exécuter", func():
				Game.execute_prisoner(raider_ref)
				Game.deselect(), 11)
			btns2.add_child(exec_b)
			var car := Game.trading_caravan()
			if car != null:
				var sell_b := _button("Vendre à caravane", func():
					Game.sell_prisoner_to_caravan(car, raider_ref)
					Game.deselect(), 11)
				btns2.add_child(sell_b)
			inspect_content.add_child(btns2)
		elif r.surrendered:
			inspect_content.add_child(_label("S'est rendu — capturable.", 12, Color(0.9, 0.88, 0.8)))
			var has_bed := false
			for idx in Game.world.buildings:
				var b: Building = Game.world.buildings[idx]
				if not b.blueprint and b.def().get("prison", false):
					has_bed = true
					break
			if has_bed:
				inspect_content.add_child(_label("Un colon viendra le mener au lit de prison (Manutention).", 11, Color(0.55, 0.90, 0.55)))
			else:
				inspect_content.add_child(_label("Construisez un Lit de prison (Architecte → Mobilier) pour le capturer.", 11, Color(0.95, 0.75, 0.4)))
		elif r.fleeing:
			inspect_content.add_child(_label("Fuit le combat !", 12, Color(1.0, 0.72, 0.42)))
	elif sel is Caravan:
		var cv: Caravan = sel
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.pawn(cv.shirt, Color.from_hsv(0.07, 0.4, 0.6),
			Color(0.2, 0.16, 0.1), 1, false)
		ic.custom_minimum_size = Vector2(28, 36)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var nl := _label("Caravane — %s" % Defs.FACTIONS[cv.faction].name, 15, C_GOLD)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(nl)
		hb.add_child(_center_btn(cv.pos))
		inspect_content.add_child(hb)
		if cv.is_trading():
			var left: float = maxf(0.0, (cv.trade_until - Game.tick) / float(Defs.TICKS_PER_DAY))
			inspect_content.add_child(_label("En séance d'échange — repart dans %.1f jour(s)." % left, 11, C_MUTED))
			inspect_content.add_child(_button("Commercer", func():
				open_trade(cv), 12))
		elif cv.state == "arrive":
			inspect_content.add_child(_label("La caravane approche de la colonie…", 11, C_MUTED))
		else:
			inspect_content.add_child(_label("La caravane plie bagage.", 11, C_MUTED))
	elif sel is Visitor:
		var vis: Visitor = sel
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.pawn(vis.shirt, vis.skin, vis.hair, vis.hair_style, false)
		ic.custom_minimum_size = Vector2(28, 36)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var nl := _label("Visiteur — %s" % vis.pname.split(" ")[0], 15, C_GOLD)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(nl)
		hb.add_child(_center_btn(vis.pos))
		inspect_content.add_child(hb)
		_bar("Faim", vis.food, Color(0.45, 0.72, 0.92) if vis.food > 30 else Color(0.92, 0.5, 0.24))
		inspect_content.add_child(_label("Un manœuvre l'apportera à manger s'il a faim.", 11, C_MUTED))
	elif sel is Vector2i:
		_inspect_tile(sel)
	else:
		inspect_panel.visible = false

func _center_btn(tile_pos: Vector2) -> Button:
	var b := Button.new()
	b.icon = TexGen.ui_icon("target")
	b.tooltip_text = "Centrer la caméra"
	b.custom_minimum_size = Vector2(26, 26)
	_apply_button_styles(b, false)
	b.pressed.connect(func():
		if view != null:
			view.get_viewport().get_camera_2d().position = tile_pos * Defs.TILE)
	return b

func _inspect_pawn(p: Pawn) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", style_panel(Color(0.08, 0.09, 0.11), C_GOLD, 4, 3))
	var icon := TextureRect.new()
	icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style())
	icon.custom_minimum_size = Vector2(38, 38)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(icon)
	head.add_child(frame)

	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 2)
	names.add_child(_label(p.pname, 15, C_GOLD))
	var task: String = {"chop": "Abat un arbre", "mine": "Mine la roche", "harvest": "Récolte",
			"harvest_crop": "Récolte une culture", "sow": "Sème", "build": "Construit",
			"deconstruct": "Démolit", "haul": "Transporte", "cook": "Cuisine",
			"eat": "Mange", "sleep": "Dort", "fight": "Combat !", "tend": "Soigne",
			"flee": "Fuit !", "draft_move": "Se rend sur ordre", "capture": "Capture un prisonnier",
			"feed": "Nourrit un prisonnier", "equip": "S'équipe d'une arme",
			"fetch_ammo": "Ramasse des munitions", "joy": "Se divertit",
			"research": "Cherche au banc", "craft": "Fabrique",
			"firefight": "Combat un incendie", "loot": "Fouille une ruine",
			"tame": "Apprivoise un animal", "train_animal": "Dresse un animal",
			"collect_product": "Traie/tond/ramasse", "slaughter": "Abat un animal",
			"drug": "Consomme une drogue", "destroy_hive": "Détruit une ruche !"}.get(p.job.get("kind", ""), "Inactif")
	if not p.break_id.is_empty():
		task = "Crise : %s !" % Defs.MENTAL_BREAKS[p.break_id].name
	elif p.drafted and p.job.is_empty():
		task = "Mobilisé — en attente d'ordres"
	names.add_child(_label(task, 12, Color(0.62, 0.84, 1.0)))
	head.add_child(names)
	head.add_child(_center_btn(p.pos))
	inspect_content.add_child(head)
	inspect_content.add_child(_divider())

	_bar("Faim", p.needs.food, Color(0.88, 0.56, 0.25))
	_bar("Repos", p.needs.rest, Color(0.36, 0.58, 0.92))
	_bar("Joie", p.needs.get("joy", 75.0), Color(0.82, 0.52, 0.78) if p.needs.get("joy", 75.0) > 30 else Color(0.90, 0.40, 0.30))
	_bar("Humeur", p.mood, Color(0.82, 0.78, 0.30) if p.mood > 50 else Color(0.88, 0.34, 0.30))
	_bar("Santé", p.hp, Color(0.45, 0.84, 0.42))
	# besoins d'environnement (vague 11)
	_bar("Confort", p.needs.get("comfort", 70.0), Color(0.62, 0.68, 0.88))
	_bar("Beauté", p.needs.get("beauty", 60.0), Color(0.55, 0.82, 0.62))
	_bar("Extérieur", p.needs.get("outdoors", 70.0), Color(0.72, 0.80, 0.42))
	_bar("Espace", p.needs.get("space", 70.0), Color(0.80, 0.62, 0.44))

	var mob := roundi(p.health.mobility_factor() * 100.0)
	var man := roundi(p.health.manipulation_factor() * 100.0)
	var cap_txt := "Mobilité %d%% · Manip. %d%%" % [mob, man]
	if p.health.pain > 0.01:
		cap_txt += " · Douleur %d%%" % mini(100, roundi(p.health.pain))
	inspect_content.add_child(_label(cap_txt, 10,
			Color(0.95, 0.55, 0.42) if (mob < 90 or man < 90 or p.health.pain > 0.15) else C_MUTED))

	# mobilisation (draft)
	if Game.selected_pawns.size() > 1:
		inspect_content.add_child(_label("Escouade sélectionnée : %d colons (Maj+Clic)" % Game.selected_pawns.size(), 11, C_GOLD))
	var pawn_ref: Pawn = p
	var draft_btn := _button(("Démobiliser (R)" if p.drafted else "Mobiliser (R)"), func():
		Game.toggle_draft(pawn_ref), 12)
	if p.drafted:
		_apply_button_styles(draft_btn, true)
	inspect_content.add_child(draft_btn)
	if p.drafted:
		var dh := _label("Clic droit sur la carte : déplacer · attaquer · soigner", 10, Color(0.62, 0.78, 1.0))
		dh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dh.custom_minimum_size = Vector2(290, 0)
		inspect_content.add_child(dh)

	# inventaire : arme équipée + munitions
	inspect_content.add_child(_divider())
	inspect_content.add_child(_label("INVENTAIRE", 11, C_GOLD))
	var inv_row := HBoxContainer.new()
	inv_row.add_theme_constant_override("separation", 6)
	if p.has_ranged_weapon():
		var wic := TextureRect.new()
		wic.texture = TexGen.item(p.weapon_def().get("item", Defs.WOOD), p.weapon_quality)
		wic.custom_minimum_size = Vector2(20, 20)
		wic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		wic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		inv_row.add_child(wic)
		var wname := _label(p.weapon_name(), 12, C_TEXT)
		wname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inv_row.add_child(wname)
		var ammo_id: String = p.weapon_def().get("ammo", "")
		if ammo_id == Defs.AMMO:
			var aic := TextureRect.new()
			aic.texture = TexGen.item(Defs.AMMO)
			aic.custom_minimum_size = Vector2(14, 14)
			aic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			aic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			inv_row.add_child(aic)
			inv_row.add_child(_label(str(p.ammo_pouch), 12, Color(0.95, 0.8, 0.4) if p.ammo_pouch > 0 else Color(0.95, 0.45, 0.38)))
	else:
		inv_row.add_child(_label("Arme : poings (mêlée)", 12, C_MUTED))
	inspect_content.add_child(inv_row)
	if p.has_ranged_weapon():
		inspect_content.add_child(_button("Déposer l'arme", func():
			pawn_ref.unequip_weapon()
			_refresh_inspect(), 11))
	# vêtements portés (avec usure) — vague 15 : retrait possible
	if not p.apparel.is_empty():
		inspect_content.add_child(_label("VÊTEMENTS & GEAR", 11, C_GOLD))
		var slot_names := {"head": "Tête", "torso": "Torse", "legs": "Jambes", "belt": "Ceinture"}
		for slot in ["head", "torso", "legs", "belt"]:
			var slot_ref: String = slot
			var a: Dictionary = p.apparel.get(slot, {})
			if a.is_empty() or a.get("hp", 0.0) <= 0.0:
				continue
			var ad: Dictionary = Defs.APPAREL.get(a.get("id", ""), {})
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var lbl := _label("%s — %s (%d %%)" % [slot_names.get(slot, slot),
					ad.get("name", str(a.get("id", ""))),
					roundi(a.get("hp", 0.0) / ad.get("hp", 60.0) * 100.0)], 10, C_MUTED)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)
			row.add_child(_button("Retirer", func():
				pawn_ref.drop_apparel(slot_ref)
				_refresh_inspect(), 10))
			inspect_content.add_child(row)

	if not p.health.hediffs.is_empty():
		inspect_content.add_child(_divider())
		inspect_content.add_child(_label("AFFECTIONS", 11, C_GOLD))
		for h in p.health.hediffs:
			var hl := _label("• %s — %s (%d)" % [h.name(),
					PawnHealth.PART_LABEL.get(h.part, "?"), roundi(h.severity)], 11,
					h.def().get("c", C_TEXT))
			inspect_content.add_child(hl)
	# vague 14 : substances — stock, tolérance, dépendance, bouton « Prendre »
	var has_stock := false
	for drug_id in Defs.DRUGS:
		if Game.world != null and Game.world.total_item(drug_id) > 0:
			has_stock = true
			break
	if has_stock or not p.addictions.is_empty():
		inspect_content.add_child(_divider())
		inspect_content.add_child(_label("SUBSTANCES", 11, C_GOLD))
		for drug_id in Defs.DRUGS:
			var did: String = drug_id
			var dd: Dictionary = Defs.DRUGS[did]
			var stock: int = Game.world.total_item(did) if Game.world != null else 0
			var tol: float = p.tolerance.get(did, 0.0)
			var line := "%s — stock %d" % [dd.name, stock]
			if tol > 0.01:
				line += " · tol. %d%%" % mini(999, roundi(tol * 100.0))
			if p.addictions.has(did):
				line += " · DÉPENDANT"
				if p.withdrawal_active(did):
					line += " (manque)"
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var lbl := _label(line, 10,
					Color(0.95, 0.62, 0.48) if p.addictions.has(did) else C_MUTED)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)
			var take := _button("Prendre", func():
				if Game.take_items_global(did, 1) > 0:
					pawn_ref.take_drug(did)
					_refresh_inspect(), 10)
			take.custom_minimum_size = Vector2(58, 20)
			take.disabled = stock <= 0
			row.add_child(take)
			inspect_content.add_child(row)
	if Game.world != null and Game.world.total_item(Defs.BIONIC_PART) > 0:
		var bio_btn := _button("Poser prothèse bionique (%d dispo)" % Game.world.total_item(Defs.BIONIC_PART), func():
			Game.install_bionic_on(pawn_ref)
			_refresh_inspect(), 11)
		inspect_content.add_child(bio_btn)

	inspect_content.add_child(_divider())
	inspect_content.add_child(_label("COMPÉTENCES", 11, C_GOLD))
	var skills_grid := GridContainer.new()
	skills_grid.columns = 2
	skills_grid.add_theme_constant_override("h_separation", 12)
	skills_grid.add_theme_constant_override("v_separation", 3)
	for sk in Defs.SKILLS:
		var sk_d: Dictionary = p.skills.get(sk, {"lv": 0, "xp": 0.0})
		var lv: int = sk_d.get("lv", 0)
		var xp_need: float = 800.0 + lv * 300.0
		var xp_frac: float = clampf(float(sk_d.get("xp", 0.0)) / xp_need, 0.0, 1.0)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var skl := _label(Defs.SKILLS[sk], 11, C_TEXT)
		skl.custom_minimum_size = Vector2(78, 0)
		row.add_child(skl)
		row.add_child(_mini_bar(28, 6, xp_frac, Color(0.45, 0.72, 0.95)))
		var lvv := _label(str(lv), 11, C_GOLD if lv >= 8 else C_TEXT)
		lvv.custom_minimum_size = Vector2(16, 0)
		lvv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(lvv)
		var pas: int = p.passion(sk)
		for i in pas:
			var fic := TextureRect.new()
			fic.texture = TexGen.passion_icon(pas >= 2)
			fic.custom_minimum_size = Vector2(9, 11)
			fic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			fic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			fic.tooltip_text = "Passion : XP ×1.5 (ou ×2.25 si double)"
			row.add_child(fic)
		skills_grid.add_child(row)
	inspect_content.add_child(skills_grid)

	# --- histoire & personnalité (vague 2)
	inspect_content.add_child(_divider())
	inspect_content.add_child(_label("HISTOIRE", 11, C_GOLD))
	var bd: Dictionary = Defs.BACKSTORIES.get(p.backstory, {})
	if not bd.is_empty():
		var bl := _label("%s — %d ans" % [bd.get("name", "?"), int(p.age)], 12, C_TEXT)
		bl.tooltip_text = bd.get("desc", "")
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.custom_minimum_size = Vector2(290, 0)
		inspect_content.add_child(bl)
	if not p.traits.is_empty():
		var tflow := HFlowContainer.new()
		tflow.add_theme_constant_override("separation", 4)
		for t in p.traits:
			var td: Dictionary = Defs.TRAITS.get(t, {})
			var tl := _label(td.get("name", t), 11, Color(0.72, 0.85, 1.0))
			tl.tooltip_text = td.get("desc", "")
			tflow.add_child(tl)
		inspect_content.add_child(tflow)

	# --- relations sociales (vague 2)
	var has_others := false
	for o in Game.pawns:
		if o != p and not o.dead:
			has_others = true
	if has_others and Game.social != null:
		inspect_content.add_child(_divider())
		inspect_content.add_child(_label("SOCIAL", 11, C_GOLD))
		for o in Game.pawns:
			if o == p or o.dead:
				continue
			var op: float = Game.social.opinion(p, o)
			var stags: Dictionary = Game.social.tags(p, o)
			var tag_names: Array = []
			if stags.get("married", false):
				tag_names.append("Marié")
			elif stags.get("lover", false):
				tag_names.append("Amoureux")
			if stags.get("friend", false):
				tag_names.append("Ami")
			if stags.get("rival", false):
				tag_names.append("Rival")
			if stags.get("ex", false):
				tag_names.append("Ex")
			var txt := "%s : %+d" % [o.pname.split(" ")[0], roundi(op)]
			if not tag_names.is_empty():
				txt += " (%s)" % ", ".join(PackedStringArray(tag_names))
			inspect_content.add_child(_label(txt, 11,
				Color(0.48, 0.88, 0.50) if op >= 0 else Color(0.94, 0.44, 0.40)))

	if not p.thoughts.is_empty():
		inspect_content.add_child(_divider())
		inspect_content.add_child(_label("PENSÉES", 11, C_GOLD))
		for t in p.thoughts:
			var m: int = Defs.THOUGHTS[t].mood
			inspect_content.add_child(_label("%s (%+d)" % [Defs.THOUGHTS[t].name, m], 11,
					Color(0.48, 0.88, 0.50) if m >= 0 else Color(0.94, 0.44, 0.40)))

func _bar(title: String, value: float, col: Color) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var tl := _label(title, 11, C_MUTED)
	tl.custom_minimum_size = Vector2(54, 0)
	hb.add_child(tl)
	hb.add_child(_mini_bar(178, 10, clampf(value, 0, 100) / 100.0, col))
	var l := _label("%d" % roundi(value), 11, C_TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.custom_minimum_size = Vector2(26, 0)
	hb.add_child(l)
	inspect_content.add_child(hb)

func _bill_row(b: Building, i: int) -> HBoxContainer:
	## Une ligne de bill : nom, compteur, mode (∞ / jusqu'à N), pause, ordre,
	## suppression.
	var bill: Dictionary = b.bills[i]
	var recipe: Dictionary = Defs.RECIPES.get(bill.recipe, {})
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 5)
	var lbl := _label("%s (%d fait%s)" % [recipe.get("name", bill.recipe),
		int(bill.get("done_n", 0)), "s" if int(bill.get("done_n", 0)) > 1 else ""], 11,
		Color(0.55, 0.60, 0.66) if bill.get("paused", false) else C_TEXT)
	lbl.custom_minimum_size = Vector2(150, 0)
	lbl.clip_text = true
	hb.add_child(lbl)
	var b_ref := b
	var i_ref := i
	# mode : ∞ ou jusqu'à N (clic : bascule ; +/- ajuste N)
	var mode_b := Button.new()
	mode_b.text = "∞" if bill.mode == "forever" else "jusqu'à %d" % bill.target_n
	mode_b.tooltip_text = "∞ : continue tant que les ingrédients sont là.\n« jusqu'à N » : s'arrête après N productions."
	mode_b.add_theme_font_size_override("font_size", 10)
	_apply_button_styles(mode_b, bill.mode != "forever")
	mode_b.pressed.connect(func():
		var bl: Dictionary = b_ref.bills[i_ref]
		bl["mode"] = "forever" if bl.mode == "until" else "until"
		_refresh_inspect())
	hb.add_child(mode_b)
	if bill.mode == "until":
		var up_b := _button("+5", func():
			b_ref.bills[i_ref].target_n += 5
			_refresh_inspect(), 9)
		var dn_b := _button("−5", func():
			b_ref.bills[i_ref].target_n = maxi(1, int(b_ref.bills[i_ref].target_n) - 5)
			_refresh_inspect(), 9)
		hb.add_child(dn_b)
		hb.add_child(up_b)
	# pause / reprise
	var pause_b := _button("⏸" if not bill.get("paused", false) else "▶", func():
		var bl: Dictionary = b_ref.bills[i_ref]
		bl["paused"] = not bl.get("paused", false)
		_refresh_inspect(), 9)
	pause_b.tooltip_text = "Met la commande en pause / la relance."
	hb.add_child(pause_b)
	# ordre (haut/bas)
	if i > 0:
		hb.add_child(_button("▲", func():
			b_ref.bills.push_front(b_ref.bills.pop_at(i_ref))
			_refresh_inspect(), 9))
	# suppression
	var del_b := _button("✕", func():
		b_ref.bills.remove_at(i_ref)
		_refresh_inspect(), 9)
	del_b.tooltip_text = "Supprime la commande."
	hb.add_child(del_b)
	return hb

func _recipe_cost_txt(rid: String) -> String:
	var parts := []
	for item_id in Defs.RECIPES[rid].in:
		parts.append("%d %s" % [Defs.RECIPES[rid].in[item_id], Defs.ITEMS[item_id].name])
	return ", ".join(PackedStringArray(parts))

func _inspect_tile(v: Vector2i) -> void:
	var w := Game.world
	var b: Building = w.building_at(v)
	if b != null:
		var d := b.def()
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.building(b.def_id, b.blueprint)
		ic.custom_minimum_size = Vector2(28, 28)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		hb.add_child(_label(("Plan : " + d.name) if b.blueprint else d.name, 14, C_GOLD))
		inspect_content.add_child(hb)
		if b.blueprint:
			var missing: Dictionary = b.cost_missing()
			if missing.is_empty():
				inspect_content.add_child(_label("Matériaux livrés — prêt à bâtir", 12, Color(0.55, 0.90, 0.55)))
			else:
				for item_id in missing:
					inspect_content.add_child(_label("À livrer : %d %s" % [missing[item_id],
							Defs.ITEMS[item_id].name], 12))
			var v_cancel := v
			var cb := _button("Annuler le plan", func():
				if Game.world.cancel_blueprint(v_cancel):
					if view != null:
						view.items_layer.queue_redraw()
					_refresh_inspect(), 11)
			inspect_content.add_child(cb)
		else:
			_bar("PV", float(b.hp) / float(d.hp) * 100.0, Color(0.48, 0.82, 0.45))
			inspect_content.add_child(_label("%d / %d PV" % [maxi(1, roundi(b.hp)), d.hp], 11, C_MUTED))
			if b.quality >= 0 or b.beauty_score() > 0.0:
				var qtxt := ""
				if b.quality >= 0:
					qtxt += "Qualité : %s" % Defs.quality_name(b.quality)
				if b.beauty_score() > 0.0:
					qtxt += (" · " if not qtxt.is_empty() else "") + "Beauté : +%.0f" % b.beauty_score()
				inspect_content.add_child(_label(qtxt, 11, Defs.quality_color(b.quality) if b.quality >= 0 else C_GOLD))
			# --- vague 12 : infos des bâtiments de minage / énergie
			var di := w.idx_of(v)
			if b.def_id == Defs.B_DEEP_DRILL:
				var dp: Dictionary = w.deep.get(di, {})
				if dp.is_empty():
					inspect_content.add_child(_label("Aucun filon sous la foreuse.", 11, C_MUTED))
				elif not dp.get("revealed", false):
					inspect_content.add_child(_label("Filon non détecté : posez un scanner géologique.", 11, C_MUTED))
				else:
					inspect_content.add_child(_label("Filon : %s ×%d%s" % [
						Defs.ITEMS[dp.id].name, int(dp.get("qty", 0)),
						"" if Game.power != null and Game.power.is_on(di) else " (hors tension)"],
						11, Color(0.85, 0.78, 0.45)))
			elif b.def_id == Defs.B_STEAM_TURBINE:
				var on_geyser := w.geyser_at(v)
				inspect_content.add_child(_label("Sur un geyser : production active." if on_geyser
					else "À poser sur un geyser pour produire.", 11,
					Color(0.55, 0.85, 0.5) if on_geyser else C_MUTED))
			elif b.def_id == Defs.B_MOISTURE_PUMP:
				inspect_content.add_child(_label("Assèche l'eau et les marais dans un rayon de 7.", 11, C_MUTED))
			elif b.def_id == Defs.B_GROUND_SCANNER:
				inspect_content.add_child(_label("Révèle les filons profonds dans un rayon de 8.", 11, C_MUTED))
			elif b.def_id == Defs.B_LONG_SCANNER:
				inspect_content.add_child(_label("Localise des gisements miniers sur la carte du monde.", 11, C_MUTED))
			elif b.def_id == Defs.B_WATERMILL:
				inspect_content.add_child(_label("Produit de l'électricité s'il touche une eau courante.", 11, C_MUTED))
			# --- vague 13 : défense active
			elif b.def_id == Defs.B_MORTAR:
				var total := 0
				for sid in b.shells:
					total += int(b.shells[sid])
				inspect_content.add_child(_label("Obusiers : %d / %d" % [total, int(d.get("shell_max", 15))],
					11, Color(0.85, 0.78, 0.45)))
				var mi := w.idx_of(v)
				for sid in [Defs.SHELL_HE, Defs.SHELL_INC, Defs.SHELL_SMOKE]:
					var n := int(b.shells.get(sid, 0))
					var sid_ref: String = sid
					var sb := _button("Bombarder · %s (%d)" % [Defs.ITEMS[sid].name, n], func():
						_set_tool({"kind": "bombard", "mortar": mi, "shell": sid_ref}), 10)
					sb.disabled = n <= 0
					sb.tooltip_text = "Clic gauche sur la carte : impact dans la zone (portée 15–80, sans ligne de vue)."
					inspect_content.add_child(sb)
				inspect_content.add_child(_hint("Tir indirect : portée 15–80, aucune ligne de vue requise."))
			elif b.def_id == Defs.B_FIREFOAM_POPPER:
				var on := Game.power != null and Game.power.is_on(w.idx_of(v))
				inspect_content.add_child(_label("Charges de mousse : %d / %d%s" % [b.foam_charges, b.foam_max,
					"" if on else " (hors tension)"], 11,
					Color(0.55, 0.85, 0.5) if on else C_MUTED))
				inspect_content.add_child(_label("Éteint automatiquement un feu dans sa salle.", 11, C_MUTED))
			elif b.def_id == Defs.B_COMMS_CONSOLE:
				var on := Game.power != null and Game.power.is_on(w.idx_of(v))
				if not on:
					inspect_content.add_child(_label("Console hors tension — branchez-la au réseau.", 11, C_MUTED))
				var ci := w.idx_of(v)
				var rb := _button("Appeler des renforts (200)", func():
					DefenseSystem.request_call(ci, "reinforcements"), 10)
				rb.disabled = not on
				inspect_content.add_child(rb)
				var tb := _button("Marchand orbital (100)", func():
					DefenseSystem.request_call(ci, "trader"), 10)
				tb.disabled = not on
				inspect_content.add_child(tb)
				var qb := _button("Demander une quête", func():
					DefenseSystem.request_call(ci, "quest"), 10)
				qb.disabled = not on
				inspect_content.add_child(qb)
				inspect_content.add_child(_hint("Réponse sous quelques heures (marchand orbital : 1 jour)."))
			if d.get("door", false):
				var b_ref := b
				var v_ref := v
				var lock_b := _button("Déverrouiller la porte" if b.locked else "Verrouiller la porte", func():
					b_ref.locked = not b_ref.locked
					Game.world.mark_dirty(v_ref)
					_refresh_inspect(), 11)
				if b.locked:
					_apply_button_styles(lock_b, true)
				inspect_content.add_child(lock_b)
				# vague 15 : interdire le passage (colons uniquement)
				var forbid_b := _button("Autoriser le passage" if b.forbidden else "Interdire le passage", func():
					b_ref.forbidden = not b_ref.forbidden
					Game.world.mark_dirty(v_ref)
					_refresh_inspect(), 11)
				if b.forbidden:
					_apply_button_styles(forbid_b, true)
				inspect_content.add_child(forbid_b)
			# postes de travail : commandes de fabrication (bills)
			var recipes: Array = b.recipes()
			if not recipes.is_empty():
				inspect_content.add_child(_divider())
				inspect_content.add_child(_label("COMMANDES DE FABRICATION", 11, C_GOLD))
				for i in b.bills.size():
					inspect_content.add_child(_bill_row(b, i))
				var avail: Array = []
				for rid in recipes:
					if Game.research.recipe_unlocked(rid):
						avail.append(rid)
				if avail.is_empty():
					inspect_content.add_child(_hint("Aucune recette disponible (recherche requise)."))
				else:
					var bq := _bills_filter.strip_edges().to_lower()
					var bf := _search_box("Filtrer les recettes…", _bills_filter, func(txt: String):
						_bills_filter = txt
						_refresh_inspect())
					inspect_content.add_child(bf)
					var hb2 := HFlowContainer.new()
					hb2.add_theme_constant_override("h_separation", 5)
					hb2.add_theme_constant_override("v_separation", 4)
					for rid in avail:
						if not bq.is_empty() and Defs.RECIPES[rid].name.to_lower().find(bq) < 0:
							continue
						var rid_ref: String = rid
						var ab := _button("+ %s" % Defs.RECIPES[rid].name, func():
							b.bills.append({"recipe": rid_ref, "mode": "forever",
								"target_n": 10, "done_n": 0, "paused": false})
							_refresh_inspect(), 10)
						ab.tooltip_text = "Ingrédients : %s\nAjoute une commande permanente à ce poste." \
							% _recipe_cost_txt(rid_ref)
						hb2.add_child(ab)
					inspect_content.add_child(hb2)

	var p: Plant = w.plant_at(v)
	if p != null and p.def().kind != "grass":
		inspect_content.add_child(_label(p.def().name, 13, C_GOLD))
		_bar("Croiss.", p.growth * 100.0, Color(0.45, 0.84, 0.42))

	var stacks: Array = w.items_at(v)
	for s in stacks:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		var ic := TextureRect.new()
		ic.texture = TexGen.item(s.id, s.quality)
		ic.custom_minimum_size = Vector2(18, 18)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var txt := "%d %s" % [s.n, Defs.ITEMS[s.id].name]
		if s.quality >= 0:
			txt += " · %s" % Defs.quality_name(s.quality)
		if s.is_perishable():
			txt += " · %d j" % maxi(0, int(ceil(s.rot / float(Defs.TICKS_PER_DAY))))
		if s.forbidden:
			txt += " · INTERDIT"
		var l := _label(txt, 12, Color(0.70, 0.82, 0.42) if s.id == Defs.ROTTEN
				else (Color(0.88, 0.42, 0.42) if s.forbidden else C_TEXT))
		hb.add_child(l)
		inspect_content.add_child(hb)
	# vague 15 : autoriser/interdire les objets de la tuile
	if not stacks.is_empty():
		var fb := _button("Autoriser les objets" if w.tile_forbidden(v) else "Interdire les objets", func():
			Game.world.set_tile_forbidden(v, not Game.world.tile_forbidden(v))
			_refresh_inspect(), 11)
		if w.tile_forbidden(v):
			_apply_button_styles(fb, true)
		fb.tooltip_text = "Les colons ignorent les objets interdits (ramassage, repas, matériaux)."
		inspect_content.add_child(fb)

	# vague 11 : salle (rôle + statistiques), sol construit, saleté
	var room: Room = w.room_at(v)
	if room != null:
		inspect_content.add_child(_divider())
		inspect_content.add_child(_label("SALLE", 11, C_GOLD))
		var role_opt := OptionButton.new()
		role_opt.focus_mode = Control.FOCUS_NONE
		var role_keys: Array = Defs.ROOM_ROLES.keys()
		for role_id in role_keys:
			role_opt.add_item(Defs.ROOM_ROLES[role_id].name)
		role_opt.select(maxi(0, role_keys.find(room.role)))
		role_opt.item_selected.connect(func(i: int):
			Game.world.set_room_role(room, str(role_keys[i]))
			_refresh_inspect())
		inspect_content.add_child(role_opt)
		inspect_content.add_child(_label("Taille %d · Propreté %d %% · Beauté %.0f" % [
				room.size_tiles(), roundi(room.cleanliness() * 100.0), room.beauty()], 11, C_MUTED))
		inspect_content.add_child(_label("Richesse %d · Impressivité %.0f" % [
				roundi(room.wealth()), room.impressiveness()], 11, C_MUTED))
	var fl_id: int = w.floor_at(v)
	if fl_id >= 0:
		inspect_content.add_child(_label("Sol construit : %s" % Defs.FLOORS[fl_id].name, 11, C_GOLD))
	var fp: Dictionary = w.floor_plan_at(v)
	if not fp.is_empty():
		inspect_content.add_child(_label("Chantier de sol : %s" % Defs.FLOORS[int(fp.floor_id)].name,
				11, C_GOLD))
	var flt: Dictionary = w.filth_at(v)
	if not flt.is_empty():
		inspect_content.add_child(_label("Saleté : %s" % Defs.FILTH_TYPES[flt.type].name,
				11, Color(0.88, 0.62, 0.42)))

	inspect_content.add_child(_divider())
	var td: Dictionary = Defs.T[w.t_at(v)]
	var sol_txt := "Terrain : %s (fertilité %d%%)" % [td.name, roundi(td.fert * 100.0)]
	if w.in_stock(v):
		sol_txt += " · Zone de stock"
	elif not w.grow_zone_at(v).is_empty():
		sol_txt += " · Zone de culture"
	elif w.pen_zone_at(v).has_area():
		sol_txt += " · Enclos"
	inspect_content.add_child(_label(sol_txt, 11, C_MUTED))

# ================================================================ outils

func _set_tool(t: Dictionary) -> void:
	tool = t
	if view != null:
		view.tool = t
	_refresh_tool_hint()

func _clear_tool() -> void:
	tool = {}
	if view != null:
		view.tool = {}
	_refresh_tool_hint()

func cancel_tool() -> void:
	_clear_tool()
	if view != null:
		view.drag_start = Vector2i(-1, -1)

func get_tool() -> Dictionary:
	return tool

func apply_tool_rect(a: Vector2i, b: Vector2i) -> void:
	if tool.is_empty():
		return
	var w := Game.world
	var p0 := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var p1 := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	var rect := Rect2i(p0, p1 - p0 + Vector2i.ONE).intersection(Rect2i(2, 2, w.w - 4, w.h - 4))
	match tool.get("kind", ""):
		"zone_stock":
			if rect.has_area():
				w.add_stock_zone(rect)
				_clear_tool()
				if active_menu == "zones":
					_rebuild_panels()
				if view != null:
					view.zones_layer.queue_redraw()
		"zone_grow":
			if rect.has_area():
				w.add_grow_zone(rect, tool.get("plant", Defs.P_RICE))
				_clear_tool()
				if active_menu == "zones":
					_rebuild_panels()
				if view != null:
					view.zones_layer.queue_redraw()
		"zone_pen":
			if rect.has_area():
				w.add_pen_zone(rect)
				_clear_tool()
				if active_menu == "zones":
					_rebuild_panels()
				if view != null:
					view.zones_layer.queue_redraw()
		"zone_restrict":
			var rp: Pawn = tool.get("pawn", null)
			if rp != null and rect.has_area():
				rp.allowed_zones.append(rect)
				_clear_tool()
				_rebuild_panels()
				if view != null:
					view.zones_layer.queue_redraw()
		"zone_erase":
			if rect.has_area():
				w.erase_zone_rect(rect)
				_clear_tool()
				if active_menu == "zones":
					_rebuild_panels()
				if view != null:
					view.zones_layer.queue_redraw()
		"build_floor":
			# chantiers de sol (vague 11) : un plan par tuile franchissable
			var fl_id: int = int(tool.get("floor_id", Defs.FLOOR_WOOD))
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var fv := Vector2i(x, y)
					if w.walkable(fv) and w.building_at(fv) == null:
						w.set_floor_plan(fv, fl_id)
			_clear_tool()
			if view != null:
				view.items_layer.queue_redraw()
		"build":
			var def_id: String = tool.def_id
			var d: Dictionary = Defs.BUILDINGS[def_id]
			if d.get("blocks", false):
				for y in range(rect.position.y, rect.position.y + rect.size.y):
					for x in range(rect.position.x, rect.position.x + rect.size.x):
						var edge := x == rect.position.x or y == rect.position.y \
								or x == rect.position.x + rect.size.x - 1 \
								or y == rect.position.y + rect.size.y - 1
						if edge:
							_place_blueprint(Vector2i(x, y), def_id)
			else:
				for y in range(rect.position.y, rect.position.y + rect.size.y):
					for x in range(rect.position.x, rect.position.x + rect.size.x):
						_place_blueprint(Vector2i(x, y), def_id)
			if view != null:
				view.items_layer.queue_redraw()
		"chop":
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var v := Vector2i(x, y)
					var p: Plant = w.plant_at(v)
					if p != null and p.def().kind == "tree":
						w.designate("chop", v)
			if view != null:
				view.desig_layer.queue_redraw()
			_clear_tool()
		"mine":
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var v := Vector2i(x, y)
					var bl: Building = w.building_at(v)
					if bl != null and bl.natural:
						w.designate("mine", v)
			if view != null:
				view.desig_layer.queue_redraw()
			_clear_tool()
		"harvest":
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var v := Vector2i(x, y)
					var p: Plant = w.plant_at(v)
					if p != null and (p.def().kind == "bush" or p.def().kind == "wild"):
						w.designate("harvest", v)
			if view != null:
				view.desig_layer.queue_redraw()
			_clear_tool()
		"deconstruct":
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var v := Vector2i(x, y)
					var bl: Building = w.building_at(v)
					if bl != null and not bl.natural and not bl.blueprint:
						w.designate("deconstruct", v)
			if view != null:
				view.desig_layer.queue_redraw()
			_clear_tool()
		"cancel":
			var plans_changed := false
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var v := Vector2i(x, y)
					for type in ["chop", "mine", "harvest", "deconstruct", "loot"]:
						w.undesignate(type, v)
					if w.cancel_blueprint(v):
						plans_changed = true
					if w.cancel_floor_plan(v):
						plans_changed = true
			for a2 in Game.animals:
				if rect.has_point(a2.tile()):
					a2.hunt_flag = false
					a2.tame_flag = false
					a2.slaughter_flag = false
			if view != null:
				view.desig_layer.queue_redraw()
				if plans_changed:
					view.items_layer.queue_redraw()
			_clear_tool()
func _place_blueprint(v: Vector2i, def_id: String) -> void:
	var w := Game.world
	if w.building_at(v) != null:
		return
	# vague 12 : seul le pont se pose sur l'eau
	if w.t_at(v) == Defs.WATER and not Defs.BUILDINGS[def_id].get("bridge", false):
		return
	# vague 13 : les pièges IED ne se posent pas côte à côte
	if Defs.BUILDINGS[def_id].get("trap", false):
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Building = w.building_at(v + d)
			if nb != null and nb.def().get("trap", false):
				return
	var plan := w.add_building(v, def_id, true)
	# vague 15 : meuble minifiable + item démonté disponible → installation
	# (l'item remplace les matériaux, travail ÷ 4)
	if plan != null and Defs.BUILDINGS[def_id].get("minifiable", false) \
			and w.total_item("minified_" + def_id) > 0:
		plan.minified = true
		plan.work_left *= 0.25

func apply_tool_click(v: Vector2i) -> bool:
	if tool.is_empty():
		return false
	match tool.get("kind", ""):
		"build":
			var def_id: String = tool.def_id
			var d: Dictionary = Defs.BUILDINGS[def_id]
			if not d.get("blocks", false):
				_place_blueprint(v, def_id)
				if view != null:
					view.items_layer.queue_redraw()
				return true
		"build_floor":
			# clic simple : un chantier de sol sur la tuile
			var w := Game.world
			if w.walkable(v) and w.building_at(v) == null:
				w.set_floor_plan(v, int(tool.get("floor_id", Defs.FLOOR_WOOD)))
				if view != null:
					view.items_layer.queue_redraw()
			return true
		"hunt":
			for a in Game.animals:
				if not a.dead and a.tile().distance_to(v) <= 1:
					a.hunt_flag = true
					_clear_tool()
					return true
		"tame":
			for a in Game.animals:
				if not a.dead and not a.tamed and not a.manhunter \
						and a.def().get("tameable", false) and a.tile().distance_to(v) <= 1:
					a.tame_flag = true
					_clear_tool()
					return true
		"slaughter":
			for a in Game.animals:
				if not a.dead and a.tamed and a.tile().distance_to(v) <= 1:
					a.slaughter_flag = true
					_clear_tool()
					return true
		"loot":
			# clic sur un sarcophage : désignation de fouille
			var bl: Building = Game.world.building_at(v)
			if bl != null and bl.def().get("loot", false):
				Game.world.designate("loot", v)
				if view != null:
					view.desig_layer.queue_redraw()
				_clear_tool()
				return true
		"bombard":
			# vague 13 : tir indirect — le mortier reste sélectionnable pour
			# enchaîner les tirs tant qu'il reste des obus.
			var mi: int = int(tool.get("mortar", -1))
			if mi < 0:
				return false
			var mtile: Vector2i = Game.world.xy(mi)
			var shell: String = tool.get("shell", Defs.SHELL_HE)
			if DefenseSystem.bombard(mtile, v, shell):
				return true
			show_toast("Tir impossible : obus manquant, hors de portée (15–80) ou cible invalide.")
			return true
	return false

# ================================================================ sauvegarde

func _on_save() -> void:
	SaveLoad.save_game()
	# vague 16 : sauvegarder valide l'action de l'étape « défense » du tutoriel
	if Game.tutorial != null:
		Game.tutorial.action_seen("save")
	show_toast("Partie sauvegardée.")

func _on_load() -> void:
	if SaveLoad.load_game():
		show_toast("Partie chargée.")
	else:
		show_toast("Aucune sauvegarde trouvée.")

# ================================================================ rafraîchissements

# Liste récursivement les ScrollContainer d'un panneau (hors nœuds en suppression).
func _collect_scrolls(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is ScrollContainer:
			out.append(c)
		_collect_scrolls(c, out)

# Reconstruit un panneau en conservant la position de défilement de ses
# ScrollContainer (restaurée après la mise en page, par ordre d'apparition).
func _keep_scroll(root: Control, rebuild: Callable) -> void:
	var before: Array = []
	_collect_scrolls(root, before)
	var saved: Array[Vector2i] = []
	for sc in before:
		saved.append(Vector2i(sc.scroll_horizontal, sc.scroll_vertical))
	rebuild.call()
	if not saved.is_empty():
		_restore_scroll(root, saved)

func _restore_scroll(root: Control, saved: Array[Vector2i]) -> void:
	# deux frames : suppression des anciens nœuds puis taille du contenu connue
	for _i in 2:
		await get_tree().process_frame
		if not is_instance_valid(root):
			return
		var now: Array = []
		_collect_scrolls(root, now)
		for i in mini(now.size(), saved.size()):
			now[i].scroll_horizontal = saved[i].x
			now[i].scroll_vertical = saved[i].y

func _on_stats() -> void:
	_refresh_speed()
	_refresh_resources()
	_refresh_colonist_bar()
	refresh_alert()
	_refresh_inspect()
	if active_menu == "work":
		if _work_panel_sig() != _last_work_sig:
			_keep_scroll(work_panel, _rebuild_work_panel)
	elif active_menu == "architect":
		_keep_scroll(architect_panel, _rebuild_architect_menu)
	elif active_menu == "schedule":
		_keep_scroll(schedule_panel, _rebuild_schedule_panel)
	elif active_menu == "assign":
		_keep_scroll(assign_panel, _rebuild_assign_panel)
	elif active_menu == "animals":
		_keep_scroll(animals_panel, _rebuild_animals_panel)
	elif active_menu == "restrictions":
		_keep_scroll(restrictions_panel, _rebuild_restrictions_panel)
	elif active_menu == "research":
		_keep_scroll(research_panel, _rebuild_research_panel)
	elif active_menu == "factions":
		_keep_scroll(faction_panel, _rebuild_faction_panel)
	elif active_menu == "quests":
		_keep_scroll(quest_panel, _rebuild_quest_panel)
	elif active_menu == "history":
		_keep_scroll(history_panel, _rebuild_history_panel)
	elif active_menu == "stats":
		_keep_scroll(stats_panel, _rebuild_stats_panel)
	elif trade_panel.visible:
		_keep_scroll(trade_panel, _rebuild_trade_panel)
	if active_menu == "zones":
		for c in sub_content.get_children():
			c.queue_free()
		_build_zones_menu()
