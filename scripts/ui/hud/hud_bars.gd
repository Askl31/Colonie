class_name HudBars
extends RefCounted
## Barres colons/draft, colonne droite (ressources, alertes, leçon), alertes de colonie.
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD
# tendance des ressources : un échantillon toutes les ~30 min de jeu, fenêtre ~3 h
const MAX_ALERTS := 5
const RES_SAMPLE_TICKS := 1250
const RES_WINDOW_TICKS := 7500
var _res_history: Array = []
var _last_sample_tick := 0
var _res_trend_labels := {}
var _res_rows_box := {}
var _res_names := {}


func _init(h: HUD) -> void:
	hud = h


func _build_colonist_bar() -> void:
	hud.colonist_bar = HBoxContainer.new()
	hud.colonist_bar.add_theme_constant_override("separation", 6)
	hud._anchored(hud.colonist_bar, 0.0, 0.0, 0.7, 0.0, 10, 6, 0, 0)
	hud.ui_root.add_child(hud.colonist_bar)

func _build_draft_bar() -> void:
	## Barre de mobilisation : portraits des colons draftés (sous la barre des colons).
	hud.draft_bar = HBoxContainer.new()
	hud.draft_bar.add_theme_constant_override("separation", 5)
	hud._anchored(hud.draft_bar, 0.0, 0.0, 0.7, 0.0, 10, 80, 0, 0)
	hud.draft_bar.visible = false
	hud.ui_root.add_child(hud.draft_bar)

func _refresh_draft_bar() -> void:
	if hud.draft_bar == null:
		return
	for c in hud.draft_bar.get_children():
		c.queue_free()
	var drafted := Game.drafted_pawns()
	hud.draft_bar.visible = not drafted.is_empty()
	for p: Pawn in drafted:
		var is_sel: bool = Game.is_selected(p) or Game.selected_pawns.has(p)
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(52, 52)
		btn.tooltip_text = "%s — mobilisé%s\nClic droit sur la carte : ordre de déplacement/attaque\nR : démobiliser" % [
			p.pname, " · " + p.weapon_name() if p.has_ranged_weapon() else ""]
		btn.add_theme_stylebox_override("normal", HUD.style_button(
			Color(0.16, 0.22, 0.34, 0.96) if is_sel else Color(0.12, 0.15, 0.22, 0.95),
			Color(0.55, 0.72, 0.98) if is_sel else Color(0.38, 0.52, 0.72), 4, 3))
		btn.add_theme_stylebox_override("hover", HUD.style_button(Color(0.2, 0.28, 0.42, 0.98), Color(0.7, 0.82, 1.0), 4, 3))
		btn.add_theme_stylebox_override("pressed", HUD.style_button(HUD.C_CARD_ACT, HUD.C_GOLD, 4, 3))
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var pawn_ref: Pawn = p
		btn.pressed.connect(func():
			Game.select(pawn_ref)
			if hud.view != null:
				hud.view.get_viewport().get_camera_2d().position = pawn_ref.pos * Defs.TILE)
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
		icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style(), p.appearance())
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
		var nl := hud._label(p.pname.split(" ")[0], 10, Color(0.78, 0.88, 1.0))
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nl.clip_text = true
		vb.add_child(nl)
		btn.add_child(vb)
		hud.draft_bar.add_child(btn)
	if drafted.size() >= 2:
		var undraft_all := hud._button("Libérer\ntout", func(): Game.draft_squad(false), 10)
		undraft_all.custom_minimum_size = Vector2(56, 52)
		undraft_all.tooltip_text = "Démobiliser toute l'escouade"
		hud.draft_bar.add_child(undraft_all)

func _refresh_colonist_bar() -> void:
	for c in hud.colonist_bar.get_children():
		c.queue_free()
	for p in Game.pawns:
		var is_sel: bool = Game.is_selected(p) or Game.selected_pawns.has(p)
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(68, 68)
		var state := _pawn_state(p)   # [texte, couleur de bord] — ordre de gravité
		btn.tooltip_text = "%s%s\nSanté : %d%% · Humeur : %d%%\nClic : sélectionner et centrer · Maj+Clic : multi-sélection · Tab : colon suivant" % [
			p.pname, (" — " + state[0]) if not String(state[0]).is_empty() else "", roundi(p.hp), roundi(p.mood)]
		var mood_bg := Color(0.17, 0.19, 0.24, 0.96) if is_sel else (
				Color(0.22, 0.11, 0.11, 0.95) if p.mood < 30.0 else Color(0.115, 0.125, 0.145, 0.94))
		var edge: Color = HUD.C_GOLD if is_sel else (state[1] if state[1] != null else HUD.C_BORDER)
		btn.add_theme_stylebox_override("normal", HUD.style_button(mood_bg, edge, 4, 3))
		btn.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_BORDER_HOVER, 4, 3))
		btn.add_theme_stylebox_override("pressed", HUD.style_button(HUD.C_CARD_ACT, HUD.C_GOLD, 4, 3))
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var pawn_ref: Pawn = p
		btn.pressed.connect(func():
			if Input.is_key_pressed(KEY_SHIFT):
				Game.select_add(pawn_ref)
			else:
				Game.select(pawn_ref)
			if hud.view != null:
				hud.view.get_viewport().get_camera_2d().position = pawn_ref.pos * Defs.TILE)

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
		icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style(), p.appearance())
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
		var name_l := hud._label(p.pname.split(" ")[0], 11, HUD.C_GOLD if is_sel else HUD.C_TEXT)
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
		hud.colonist_bar.add_child(btn)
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
	hud.right_column = VBoxContainer.new()
	hud.right_column.add_theme_constant_override("separation", 4)
	hud._anchored(hud.right_column, 1.0, 0.0, 1.0, 0.0, -196, 6, -10, 0)
	hud.ui_root.add_child(hud.right_column)

	hud.resource_panel = PanelContainer.new()
	hud.resource_panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 5, 5))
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
		var name_l := hud._label(res[1], 11, HUD.C_MUTED)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(name_l)
		var trend_l := hud._label("", 9, HUD.C_MUTED)
		trend_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		trend_l.custom_minimum_size = Vector2(14, 0)
		hb.add_child(trend_l)
		var val_l := hud._label("0", 12, HUD.C_TEXT)
		val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_l.custom_minimum_size = Vector2(34, 0)
		hb.add_child(val_l)
		hud.resource_rows[res[0]] = val_l
		_res_trend_labels[res[0]] = trend_l
		_res_rows_box[res[0]] = hb
		_res_names[res[0]] = res[1]
		rows.add_child(hb)
	hud.resource_panel.add_child(rows)
	hud.right_column.add_child(hud.resource_panel)

	# Alerte raid cliquable (saute vers les pillards)
	hud.alert_panel = Button.new()
	hud.alert_panel.focus_mode = Control.FOCUS_NONE
	hud.alert_panel.tooltip_text = "Cliquez pour centrer la caméra sur les pillards"
	hud.alert_panel.custom_minimum_size = Vector2(186, 36)
	var alert_sb := HUD.style_button(Color(0.48, 0.08, 0.06, 0.98), Color(0.92, 0.28, 0.22), 8, 5)
	hud.alert_panel.add_theme_stylebox_override("normal", alert_sb)
	hud.alert_panel.add_theme_stylebox_override("hover",
			HUD.style_button(Color(0.58, 0.12, 0.09, 0.98), Color(1.0, 0.42, 0.34), 8, 5))
	hud.alert_panel.add_theme_stylebox_override("pressed", alert_sb)
	hud.alert_panel.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	hud.alert_panel.pressed.connect(func():
		if not Game.raiders.is_empty() and hud.view != null:
			hud.view.get_viewport().get_camera_2d().position = Game.raiders[0].pos * Defs.TILE)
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
	hud.alert_label = hud._label("", 12, Color(1.0, 0.85, 0.80))
	ahb.add_child(hud.alert_label)
	hud.alert_panel.add_child(ahb)
	hud.alert_panel.visible = false
	hud.right_column.add_child(hud.alert_panel)

	hud.colony_alerts_box = VBoxContainer.new()
	hud.colony_alerts_box.add_theme_constant_override("separation", 4)
	hud.right_column.add_child(hud.colony_alerts_box)

	# vague 14 : learning helper — leçon contextuelle en haut-droite
	hud.lesson_panel = PanelContainer.new()
	hud.lesson_panel.add_theme_stylebox_override("panel", HUD.style_panel(
			Color(0.14, 0.13, 0.10, 0.96), HUD.C_GOLD, 6, 6))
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
	hud.lesson_title = hud._label("", 11, HUD.C_GOLD)
	hud.lesson_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.lesson_title.clip_text = true
	lh.add_child(hud.lesson_title)
	var lb_close := Button.new()
	lb_close.focus_mode = Control.FOCUS_NONE
	lb_close.text = "✓"
	lb_close.tooltip_text = "Compris — masquer la leçon"
	lb_close.custom_minimum_size = Vector2(22, 20)
	lb_close.add_theme_font_size_override("font_size", 11)
	lb_close.add_theme_stylebox_override("normal", HUD.style_button(HUD.C_CARD, HUD.C_BORDER, 4, 1))
	lb_close.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_GOLD, 4, 1))
	lb_close.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	lb_close.pressed.connect(func():
		Game.dismiss_lesson()
		_refresh_lesson())
	lh.add_child(lb_close)
	lv.add_child(lh)
	hud.lesson_body = hud._label("", 10, HUD.C_TEXT)
	hud.lesson_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.lesson_body.custom_minimum_size = Vector2(172, 0)
	lv.add_child(hud.lesson_body)
	hud.lesson_panel.add_child(lv)
	hud.lesson_panel.visible = false
	hud.right_column.add_child(hud.lesson_panel)
	_refresh_lesson()

func _refresh_lesson() -> void:
	if hud.lesson_panel == null:
		return
	# vague 16 : le learning helper s'efface pendant le tutoriel guidé
	if Game.tutorial != null and Game.tutorial.is_active():
		hud.lesson_panel.visible = false
		return
	var l: Dictionary = Game.current_lesson()
	hud.lesson_panel.visible = not l.is_empty()
	if l.is_empty():
		return
	hud.lesson_title.text = l.get("title", "Leçon")
	hud.lesson_body.text = l.get("text", "")

## vague 16 : le panneau du tutoriel suit l'étape courante (cible UI encadrée).
func _on_tutorial_step(_step: Dictionary) -> void:
	if hud.tutorial_panel == null or Game.tutorial == null:
		return
	var tname: String = String(Game.tutorial.current_step().get("target_ui", ""))
	hud.tutorial_panel.refresh(Game.tutorial.step_index, tutorial_target(tname))
	_refresh_lesson()

## Résout une cible UI d'étape de tutoriel ("tab:zones", "architect_button"…).
func tutorial_target(tname: String) -> Control:
	if tname.is_empty():
		return null
	if tname.begins_with("tab:"):
		var key := tname.substr(4)
		if hud.menu_buttons.has(key):
			return hud.menu_buttons[key] as Control
		return null
	match tname:
		"colonist_bar":
			return hud.colonist_bar
		"draft_bar":
			return hud.draft_bar
		"resource_panel":
			return hud.resource_panel
		"time_panel":
			return hud.time_panel
		"architect_button":
			return hud.architect_button
		"tab_dock":
			return hud.tab_dock
	return null

func _refresh_colony_alerts() -> void:
	if hud.colony_alerts_box == null or Game.world == null:
		return
	for c in hud.colony_alerts_box.get_children():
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
	for idx in Game.world.bcat("hive"):   # index des ruches (entrées périmées possibles)
		var b: Building = Game.world.buildings.get(idx)
		if b != null and not b.blueprint and b.def().get("hive", false):
			hive_n += 1
			if hive_tile == Vector2i(-1, -1):
				hive_tile = Game.world.xy(idx)
	if hive_n > 0:
		alerts.append(["Infestation (%d ruche%s)" % [hive_n, "s" if hive_n > 1 else ""], "warning",
				Color(0.38, 0.28, 0.06, 0.94), Color(0.92, 0.72, 0.24),
				hive_tile])
	for i in mini(alerts.size(), MAX_ALERTS):
		var a: Array = alerts[i]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(186, 28)
		b.tooltip_text = "%s\nClic : centrer la caméra / sélectionner" % a[0]
		b.add_theme_stylebox_override("normal", HUD.style_button(a[2], a[3], 6, 3))
		b.add_theme_stylebox_override("hover", HUD.style_button(a[2].lightened(0.12), HUD.C_GOLD, 6, 3))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var target = a[4]
		if target is Pawn:
			var target_p: Pawn = target
			b.pressed.connect(func():
				Game.select(target_p)
				if hud.view != null:
					hud.view.get_viewport().get_camera_2d().position = target_p.pos * Defs.TILE)
		elif target is Vector2i:
			var target_t: Vector2i = target
			b.pressed.connect(func():
				if hud.view != null:
					hud.view.get_viewport().get_camera_2d().position = Vector2(target_t) * Defs.TILE)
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
		hb.add_child(hud._label(a[0], 11, Color(1.0, 0.90, 0.80)))
		b.add_child(hb)
		hud.colony_alerts_box.add_child(b)
	if alerts.size() > MAX_ALERTS:
		var more := hud._label("+ %d autre%s alerte%s" % [alerts.size() - MAX_ALERTS,
				"s" if alerts.size() - MAX_ALERTS > 1 else "", "s" if alerts.size() - MAX_ALERTS > 1 else ""],
				10, HUD.C_MUTED)
		more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hud.colony_alerts_box.add_child(more)

func _refresh_resources() -> void:
	var counts := Game.resource_counts()
	if Game.world != null:
		counts[Defs.SILVER] = Game.world.total_item(Defs.SILVER)
	# tendance : on compare au plus ancien échantillon des ~3 h de jeu écoulées
	if Game.tick < _last_sample_tick:
		_res_history.clear()    # nouvelle partie / chargement : l'historique ne vaut plus
	if _res_history.is_empty() or Game.tick - _last_sample_tick >= RES_SAMPLE_TICKS:
		_res_history.append({"tick": Game.tick, "counts": counts.duplicate()})
		_last_sample_tick = Game.tick
		while _res_history.size() > 2 and Game.tick - int(_res_history[1].tick) > RES_WINDOW_TICKS:
			_res_history.pop_front()
	var base: Dictionary = _res_history[0].counts if not _res_history.is_empty() else counts
	var span: int = Game.tick - int(_res_history[0].tick) if not _res_history.is_empty() else 0
	var alive := 0
	for p: Pawn in Game.pawns:
		if not p.dead:
			alive += 1
	for id in hud.resource_rows:
		var n: int = counts.get(id, 0)
		var l: Label = hud.resource_rows[id]
		l.text = str(n)
		# couleur d'alerte : stock nul (nourriture/médecine) ou nourriture < ~1 repas par colon
		var low: bool = (n == 0 and (id == "food" or id == Defs.MED)) \
				or (id == "food" and n > 0 and n < alive * 2)
		l.add_theme_color_override("font_color", HudStyle.C_BAD if n == 0 and low
				else (HudStyle.C_WARN if low else HUD.C_TEXT))
		var delta: int = n - int(base.get(id, n)) if span >= RES_SAMPLE_TICKS else 0
		var tl: Label = _res_trend_labels[id]
		tl.text = "▲" if delta > 0 else ("▼" if delta < 0 else "")
		tl.add_theme_color_override("font_color", HudStyle.C_OK if delta > 0 else HudStyle.C_BAD)
		var tip := "%s : %d" % [_res_names[id], n]
		if span >= RES_SAMPLE_TICKS:
			tip += "\nTendance : %s%d sur %s" % ["+" if delta > 0 else "", delta, _span_text(span)]
		if low:
			tip += "\nStock bas !"
		(_res_rows_box[id] as Control).tooltip_text = tip

func _span_text(ticks: int) -> String:
	var h := float(ticks) / Defs.TICKS_PER_HOUR
	return "%.0f h de jeu" % h if h >= 1.0 else "moins d'1 h de jeu"

# ---------------------------------------------------------------- toast + indication d'outil

## État dominant d'un colon : [libellé, couleur de bord ou null si rien à signaler].
func _pawn_state(p: Pawn) -> Array:
	if not p.break_id.is_empty():
		return ["crise mentale", HudStyle.C_BAD]
	if p.job.get("kind", "") == "fight":
		return ["au combat", HudStyle.C_BAD]
	if p.drafted:
		return ["mobilisé", HudStyle.C_INFO]
	if p.hp < 40.0:
		return ["gravement blessé", HudStyle.C_BAD]
	if not p.health.hediffs.is_empty():
		return ["blessé / malade", HudStyle.C_WARN]
	if p.mood < 30.0:
		return ["humeur critique", HudStyle.C_WARN]
	if p.state == Pawn.ST_SLEEP:
		return ["dort", null]
	return ["", null]
