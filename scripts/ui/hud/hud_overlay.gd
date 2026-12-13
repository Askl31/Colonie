class_name HudOverlay
extends RefCounted
## Toast, indice d'outil, lecture survol, panneau temps/vitesse.
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD
# lecture de survol : recalculée si la tuile ou le tick change, sinon au plus toutes les 100 ms
var _hover_sig := Vector3i(-1, -1, -1)
var _hover_next_ms := 0
var _speed_label: Label = null
var _banner: PanelContainer = null
var _banner_label: Label = null
var _flash_until_ms := 0
var _last_speed := -1
const TOAST_W := 500.0
const BANNER_GAP := 8.0
var _banner_sig := ""
var _compact_hint := false     # bandeau MODE compact (en haut, sous les autres bannières)

## Pile de bannières en haut au centre : toast puis bandeau PAUSE / vitesse, empilés l'un sous
## l'autre. Si la barre des colons (large : 10 à 12 colons) s'étend sous la zone centrale, la
## pile démarre sous elle au lieu de la recouvrir. Recalculé seulement si quelque chose change.
func layout_top_banners() -> void:
	if hud.toast_panel == null or hud.colonist_bar == null:
		return
	var vp := hud.ui_root.get_viewport()
	if vp == null:
		return
	var vs := vp.get_visible_rect().size
	var bar_w := hud.colonist_bar.get_combined_minimum_size().x
	var base := 8.0
	if hud.colonist_bar.get_child_count() > 0 and 10.0 + bar_w > vs.x * 0.5 - TOAST_W * 0.5 - 6.0:
		base = 6.0 + 68.0 + BANNER_GAP
	var toast_on: bool = hud.toast_panel.visible
	var toast_h := 0.0
	if toast_on:
		hud.toast_label.custom_minimum_size.x = minf(TOAST_W, vs.x - 700.0) - 24.0
		toast_h = maxf(34.0, hud.toast_panel.get_combined_minimum_size().y)
	var banner_on: bool = _banner != null and _banner.visible
	var hint_on: bool = _compact_hint and hud.hint_panel != null and hud.hint_panel.visible
	var sig := "%d|%d|%d|%d|%d|%d" % [int(base), int(toast_h), int(toast_on), int(banner_on), int(vs.x), int(hint_on)]
	if sig == _banner_sig:
		return
	_banner_sig = sig
	hud.toast_panel.offset_top = base
	hud.toast_panel.offset_bottom = base + toast_h
	var y := base + (toast_h + 6.0 if toast_on else 0.0)
	if _banner != null:
		_banner.offset_top = y
		_banner.offset_bottom = y
		if banner_on:
			y += 36.0
	if hint_on:
		hud.hint_panel.offset_top = y
		hud.hint_panel.offset_bottom = y + 28.0


func _init(h: HUD) -> void:
	hud = h


func _build_toast() -> void:
	hud.toast_panel = PanelContainer.new()
	hud.toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.toast_panel.add_theme_stylebox_override("panel",
			HUD.style_panel(Color(0.11, 0.115, 0.13, 0.94), HUD.C_GOLD, 6, 8))
	hud._anchored(hud.toast_panel, 0.5, 0.0, 0.5, 0.0, -TOAST_W * 0.5, 8, TOAST_W * 0.5, 42)
	hud.toast_label = hud._label("", HudStyle.FS_LABEL, Color(1.0, 0.92, 0.62))
	hud.toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # messages longs : 2 lignes, jamais rognés
	hud.toast_label.custom_minimum_size = Vector2(TOAST_W - 24.0, 0)
	hud.toast_panel.add_child(hud.toast_label)
	hud.toast_panel.visible = false
	hud.ui_root.add_child(hud.toast_panel)

func _build_tool_hint() -> void:
	hud.hint_panel = PanelContainer.new()
	hud.hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.hint_panel.add_theme_stylebox_override("panel",
			HudStyle.pill_style(Color(0.09, 0.10, 0.115, 0.94), HUD.C_GOLD))
	hud._anchored(hud.hint_panel, 0.5, 1.0, 0.5, 1.0, 0, -118, 0, -90)
	hud.hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hud.hint_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud.tool_hint = hud._label("", HudStyle.FS_BODY, Color(0.96, 0.86, 0.48))
	hud.tool_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.hint_panel.add_child(hud.tool_hint)
	hud.hint_panel.visible = false
	hud.ui_root.add_child(hud.hint_panel)

func _refresh_tool_hint() -> void:
	var panel_blocks_center := (hud.work_panel != null and hud.work_panel.visible) \
			or (hud.schedule_panel != null and hud.schedule_panel.visible) \
			or (hud.assign_panel != null and hud.assign_panel.visible) \
			or (hud.animals_panel != null and hud.animals_panel.visible) \
			or (hud.restrictions_panel != null and hud.restrictions_panel.visible) \
			or (hud.research_panel != null and hud.research_panel.visible) \
			or (hud.faction_panel != null and hud.faction_panel.visible) \
			or (hud.quest_panel != null and hud.quest_panel.visible) \
			or (hud.history_panel != null and hud.history_panel.visible) \
			or (hud.stats_panel != null and hud.stats_panel.visible) \
			or (hud.trade_panel != null and hud.trade_panel.visible)
	if hud.tool.is_empty():
		hud.hint_panel.visible = false
		return
	_place_tool_hint(panel_blocks_center)
	hud.hint_panel.visible = true
	match hud.tool.get("kind", ""):
		"build":
			var d: Dictionary = Defs.BUILDINGS[hud.tool.def_id]
			var cost := ""
			for item_id in d.get("cost", {}):
				cost += ", %d %s" % [d.cost[item_id], Defs.ITEMS[item_id].name]
			hud.tool_hint.text = "Construire : %s%s — clic ou glisser · Clic droit : annuler" % [d.name, cost]
		"zone_stock":
			hud.tool_hint.text = "Zone de stock — glisser un rectangle · Clic droit : annuler"
		"zone_grow":
			hud.tool_hint.text = "Zone de culture — glisser un rectangle · Clic droit : annuler"
		"zone_pen":
			hud.tool_hint.text = "Enclos — glisser un rectangle · Clic droit : annuler"
		"zone_restrict":
			var rp: Pawn = hud.tool.get("pawn", null)
			hud.tool_hint.text = "Zone de %s — glisser un rectangle · Clic droit : annuler" % (rp.pname.split(" ")[0] if rp != null else "?")
		"zone_erase":
			hud.tool_hint.text = "Effacer une zone — glisser dessus · Clic droit : annuler"
		"chop":
			hud.tool_hint.text = "Abattre — glisser sur les arbres · Clic droit : annuler"
		"mine":
			hud.tool_hint.text = "Miner — glisser sur la roche · Clic droit : annuler"
		"harvest":
			hud.tool_hint.text = "Récolter — glisser sur les plantes · Clic droit : annuler"
		"deconstruct":
			hud.tool_hint.text = "Démolir — glisser sur les bâtiments · Clic droit : annuler"
		"hunt":
			hud.tool_hint.text = "Chasser — clic sur un animal · Clic droit : annuler"
		"tame":
			hud.tool_hint.text = "Apprivoiser — clic sur un animal · Clic droit : annuler"
		"slaughter":
			hud.tool_hint.text = "Abattre bétail — clic sur un animal · Clic droit : annuler"
		"loot":
			hud.tool_hint.text = "Fouiller — clic sur un sarcophage · Clic droit : annuler"
		"cancel":
			hud.tool_hint.text = "Annuler — glisser sur les plans · Clic droit : quitter"
		"bombard":   # vague 13 : tir indirect du mortier
			hud.tool_hint.text = "Bombarder — clic sur la cible (portée 15–80) · Clic droit : annuler"
		_:
			hud.hint_panel.visible = false
	if hud.hint_panel.visible:
		# bandeau de mode : préfixe explicite + sortie par Clic droit ET Échap
		var t: String = hud.tool_hint.text.replace("Clic droit : annuler", "Clic droit / Échap : annuler") \
				.replace("Clic droit : quitter", "Clic droit / Échap : quitter")
		if panel_blocks_center:
			# version compacte : seul le nom du mode + la sortie
			t = t.split(" — ")[0] + "  ·  Échap : quitter"
		hud.tool_hint.text = "MODE  ▸  " + t
		hud.hint_panel.reset_size()

## Position calculée du bandeau MODE : au-dessus de la barre du bas, décalé selon le panneau
## ouvert (à droite de l'Architecte, au-dessus des panneaux Ordres/Zones) ; en version
## compacte en haut de l'écran quand un grand panneau central masque le bas.
func _place_tool_hint(panel_blocks_center: bool) -> void:
	var hp: PanelContainer = hud.hint_panel
	var bar_top: float = hud.bottom_bar.offset_top if hud.bottom_bar != null else -52.0
	var bottom := bar_top - 38.0   # 38 px au-dessus de la barre d'onglets
	var h := 28.0
	hp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_compact_hint = panel_blocks_center
	_banner_sig = ""
	if panel_blocks_center:
		var top := 84.0   # affiné par layout_top_banners (sous toast / PAUSE)
		hud._anchored(hp, 0.5, 0.0, 0.5, 0.0, 0, top, 0, top + h)
		hp.grow_horizontal = Control.GROW_DIRECTION_BOTH
		hp.grow_vertical = Control.GROW_DIRECTION_END
	elif hud.architect_panel != null and hud.architect_panel.visible:
		# au-dessus du panneau Architecte (aligné à gauche) : ne gêne ni le journal ni le survol bas-droite
		var left: float = hud.architect_panel.offset_left
		var atop: float = hud.architect_panel.offset_top
		hud._anchored(hp, 0.0, 1.0, 0.0, 1.0, left, atop - 8.0 - h, left, atop - 8.0)
		hp.grow_horizontal = Control.GROW_DIRECTION_END
	else:
		if hud.sub_panel != null and hud.sub_panel.visible:
			bottom = hud.sub_panel.offset_top - 8.0   # au-dessus du panneau Ordres / Zones
		hud._anchored(hp, 0.5, 1.0, 0.5, 1.0, 0, bottom - h, 0, bottom)
		hp.grow_horizontal = Control.GROW_DIRECTION_BOTH

func _build_hover_readout() -> void:
	hud.hover_panel = PanelContainer.new()
	hud.hover_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.hover_panel.add_theme_stylebox_override("panel", HUD.style_panel(Color(0.08, 0.09, 0.11, 0.90), HUD.C_BORDER, 4, 5))
	hud.hover_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hud.hover_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud._anchored(hud.hover_panel, 1.0, 1.0, 1.0, 1.0, -10, -84, -10, -58)
	hud.hover_label = hud._label("", HudStyle.FS_SMALL, HUD.C_TEXT)
	hud.hover_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.hover_panel.add_child(hud.hover_label)
	hud.hover_panel.visible = false
	hud.ui_root.add_child(hud.hover_panel)

func _refresh_hover_readout() -> void:
	if hud.hover_panel == null or hud.view == null or Game.world == null or hud.is_menu_open():
		if hud.hover_panel != null:
			hud.hover_panel.visible = false
		return
	var vp := hud.ui_root.get_viewport()
	if vp == null:
		return
	var mp := vp.get_mouse_position()
	var vs := vp.get_visible_rect().size
	if mp.y < 80 or mp.y > vs.y - 60:
		hud.hover_panel.visible = false
		return
	var t := hud.view.mouse_tile()
	var w := Game.world
	if not w.in_bounds(t):
		hud.hover_panel.visible = false
		_hover_sig = Vector3i(-1, -1, -1)
		return
	var sig := Vector3i(t.x, t.y, Game.tick)
	var now_ms := Time.get_ticks_msec()
	if sig == _hover_sig and now_ms < _hover_next_ms and hud.hover_panel.visible:
		return
	_hover_sig = sig
	_hover_next_ms = now_ms + 100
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
	hud.hover_label.text = " · ".join(parts)
	hud.hover_panel.visible = true

# ---------------------------------------------------------------- temps & contrôles (bas-droite)

func _build_time_panel() -> void:
	hud.time_panel = PanelContainer.new()
	hud.time_panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 5, 5))
	hud.time_panel.size_flags_vertical = Control.SIZE_FILL
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER

	hud.day_icon = TextureRect.new()
	hud.day_icon.texture = TexGen.ui_icon("sun")
	hud.day_icon.custom_minimum_size = Vector2(18, 18)
	hud.day_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hud.day_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hud.day_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(hud.day_icon)

	var date_vb := VBoxContainer.new()
	date_vb.add_theme_constant_override("separation", 0)
	date_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	date_vb.custom_minimum_size = Vector2(126, 0)
	hud.date_label = hud._label("", HudStyle.FS_SMALL, HUD.C_TEXT)
	hud.date_label.clip_text = true
	date_vb.add_child(hud.date_label)
	hud.weather_label = hud._label("", HudStyle.FS_SMALL, HUD.C_MUTED)
	hud.weather_label.clip_text = true
	date_vb.add_child(hud.weather_label)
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
		hud._apply_button_styles(b, false)
		b.pressed.connect(func(): Game.set_speed(i))
		hud.speed_buttons.append(b)
		hb.add_child(b)

	# libellé de vitesse : conservé (texte tenu à jour) mais masqué — les boutons de vitesse
	# surlignés et la bannière PAUSE / ×N disent déjà la même chose (redondance retirée)
	_speed_label = hud._label("PAUSE", HudStyle.FS_SMALL, HudStyle.C_PAUSE)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_label.custom_minimum_size = Vector2(42, 0)
	_speed_label.tooltip_text = "Vitesse de jeu : Espace = pause · 1 / 2 / 3 = ×1 / ×2 / ×3"
	_speed_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_speed_label.visible = false
	hb.add_child(_speed_label)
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
	hud._apply_button_styles(b_help, false)
	b_help.pressed.connect(func(): hud.open_menu("help"))
	hb.add_child(b_help)

	var b_menu := Button.new()
	b_menu.focus_mode = Control.FOCUS_NONE
	b_menu.text = "Menu"
	b_menu.icon = TexGen.ui_icon("menu")
	b_menu.expand_icon = true
	b_menu.add_theme_constant_override("icon_max_width", 16)
	b_menu.tooltip_text = "Sauvegardes (F5 / F9), Commandes, Aide (F1) et Options — Échap"
	b_menu.custom_minimum_size = Vector2(64, 28)
	b_menu.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
	b_menu.add_theme_constant_override("h_separation", 4)
	b_menu.add_theme_color_override("font_color", HUD.C_TEXT)
	b_menu.add_theme_color_override("font_hover_color", Color.WHITE)
	b_menu.add_theme_stylebox_override("normal", HUD.style_button(HUD.C_CARD, HUD.C_BORDER, 6, 4))
	b_menu.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_GOLD, 6, 4))
	b_menu.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b_menu.pressed.connect(func(): hud.open_menu("saves"))
	hb.add_child(b_menu)

	hud.time_panel.add_child(hb)
	_build_speed_banner()
	hud.bottom_bar.add_child(hud.time_panel)

func _refresh_speed() -> void:
	for i in hud.speed_buttons.size():
		var active: bool = Game.speed == i
		hud.speed_buttons[i].button_pressed = active
		hud._apply_button_styles(hud.speed_buttons[i], active)
	var h := Game.hour()
	if _speed_label != null:
		_speed_label.text = "PAUSE" if Game.speed == 0 else "×%d" % Game.speed
		_speed_label.add_theme_color_override("font_color",
				HudStyle.C_PAUSE if Game.speed == 0 else HUD.C_TEXT)
	_update_banner(Game.speed != _last_speed and _last_speed != -1)
	_last_speed = Game.speed
	hud.date_label.text = "J%d, %02dh%02d · %s" % [Game.day(), int(h), int(fmod(h, 1.0) * 60.0), Game.season_name()]
	var wname := Game.weather_sys.name() if Game.weather_sys != null else "Clair"
	hud.weather_label.text = "%.0f°C · %s" % [Game.ambient_temp(), wname]
	hud.time_panel.tooltip_text = "%s\nTempérature extérieure : %.1f°C" % [Game.date_string(), Game.ambient_temp()]

# ---------------------------------------------------------------- onglets du bas

# ---------------------------------------------------------------- bannière pause / vitesse

func _build_speed_banner() -> void:
	_banner = PanelContainer.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_label = hud._label("", HudStyle.FS_LABEL, HudStyle.C_PAUSE)
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_banner_label)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hud._anchored(_banner, 0.5, 0.0, 0.5, 0.0, 0, 52, 0, 52)
	_banner.visible = false
	hud.ui_root.add_child(_banner)

## Met à jour la bannière : « PAUSE » permanente, ou rappel bref du changement de vitesse.
func _update_banner(changed: bool) -> void:
	if _banner == null:
		return
	var tutorial_on: bool = Game.tutorial != null and Game.tutorial.is_active()
	if changed and Game.speed > 0:
		_flash_until_ms = Time.get_ticks_msec() + 1300
	if tutorial_on or Game.world == null:
		_banner.visible = false
		return
	if Game.speed == 0:
		_banner.add_theme_stylebox_override("panel",
				HudStyle.pill_style(Color(0.16, 0.12, 0.05, 0.93), HudStyle.C_PAUSE))
		_banner_label.add_theme_color_override("font_color", HudStyle.C_PAUSE)
		_banner_label.text = "PAUSE  ·  Espace pour reprendre"
		_banner.visible = true
	elif Time.get_ticks_msec() < _flash_until_ms:
		_banner.add_theme_stylebox_override("panel",
				HudStyle.pill_style(Color(0.08, 0.12, 0.17, 0.90), HudStyle.C_INFO))
		_banner_label.add_theme_color_override("font_color", HudStyle.C_INFO)
		_banner_label.text = "Vitesse ×%d" % Game.speed
		_banner.visible = true
	else:
		_banner.visible = false
	_banner.reset_size()
	_banner_sig = ""
	layout_top_banners()

## Appelé chaque frame par le HUD : fait expirer le rappel de vitesse.
func _tick_banner() -> void:
	if _banner != null and _banner.visible and Game.speed > 0 \
			and Time.get_ticks_msec() >= _flash_until_ms:
		_banner.visible = false
