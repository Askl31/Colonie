class_name GraphicsSettingsPanel
extends VBoxContainer
## Panneau « Graphismes » réutilisable (écran de démarrage + menu système en jeu).
## Préréglage de qualité, mode d'affichage / résolution / échelle d'interface
## (appliqués par le bouton « Appliquer » avec retour automatique après 10 s sans
## confirmation), VSync, limite d'images, MSAA 2D, effets de rendu (météo,
## lumières, vent, braises, vignettage) et compteur FPS. Tout passe par
## GameOptions (persisté dans user://options.cfg).

const CONFIRM_SECONDS := 10.0

const C_CARD := Color(0.120, 0.135, 0.160, 0.96)
const C_FIELD := Color(0.065, 0.075, 0.095, 1.0)
const C_HOVER := Color(0.195, 0.212, 0.245, 1.0)
const C_ACT := Color(0.245, 0.210, 0.138, 0.98)
const C_BORDER := Color(0.38, 0.35, 0.29, 0.90)
const C_PANEL := Color(0.080, 0.090, 0.110, 0.98)
const C_BORDER_PANEL := Color(0.55, 0.47, 0.31, 0.85)
const C_GOLD := Color(0.92, 0.76, 0.34, 1.0)
const C_GOLD_SOFT := Color(0.84, 0.69, 0.36, 0.85)
const C_TEXT := Color(0.94, 0.91, 0.86)
const C_MUTED := Color(0.64, 0.62, 0.58)

const LABEL_W := 138.0

signal settings_changed

var preset_choice: OptionButton
var mode_choice: OptionButton
var res_choice: OptionButton
var scale_choice: OptionButton
var vsync_choice: OptionButton
var fps_choice: OptionButton
var msaa_choice: OptionButton
var weather_choice: OptionButton
var lights_check: CheckBox
var sway_check: CheckBox
var embers_check: CheckBox
var vignette_check: CheckBox
var fps_check: CheckBox
var apply_btn: Button
var reset_btn: Button
var confirm_box: PanelContainer
var confirm_label: Label
var hint_label: Label

var _scroll_height := 0
var _pending := {}            # display_mode / resolution / ui_scale en attente d'« Appliquer »
var _revert_state := {}       # réglages à restaurer si la confirmation expire
var _confirm_left := 0.0
var _syncing := false

## scroll_height > 0 : le contenu défile dans une zone de cette hauteur (écran de
## démarrage) ; 0 : contenu à hauteur naturelle (déjà dans un ScrollContainer).
func _init(scroll_height := 0) -> void:
	_scroll_height = scroll_height
	add_theme_constant_override("separation", 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build()
	refresh()
	set_process(false)
	visibility_changed.connect(_on_visibility_changed)

func _exit_tree() -> void:
	if is_confirming():
		revert_pending()

func _on_visibility_changed() -> void:
	# quitter la vue sans confirmer = refus : retour aux anciens réglages
	if not is_visible_in_tree() and is_confirming():
		revert_pending()

# ---------------------------------------------------------------- API publique

func is_confirming() -> bool:
	return _confirm_left > 0.0

## Réaligne tous les widgets sur les options courantes.
func refresh() -> void:
	_syncing = true
	_select(preset_choice, str(GameOptions.get_value("quality_preset")))
	_select(msaa_choice, int(GameOptions.get_value("msaa_2d")))
	_select(weather_choice, int(GameOptions.get_value("weather_density")))
	lights_check.button_pressed = bool(GameOptions.get_value("dynamic_lights"))
	sway_check.button_pressed = bool(GameOptions.get_value("plant_sway"))
	embers_check.button_pressed = bool(GameOptions.get_value("fire_embers"))
	vignette_check.button_pressed = bool(GameOptions.get_value("show_vignette"))
	fps_check.button_pressed = bool(GameOptions.get_value("show_fps"))
	_select(vsync_choice, str(GameOptions.get_value("vsync")))
	_select(fps_choice, int(GameOptions.get_value("max_fps")))
	if not is_confirming():
		_pending = {
			"display_mode": str(GameOptions.get_value("display_mode")),
			"resolution": str(GameOptions.get_value("resolution")),
			"ui_scale": float(GameOptions.get_value("ui_scale")),
		}
	_fill_resolutions()
	_select(mode_choice, str(_pending["display_mode"]))
	_select(res_choice, str(_pending["resolution"]))
	_select(scale_choice, float(_pending["ui_scale"]))
	_update_apply_state()
	_syncing = false

## Applique mode / résolution / échelle en attente et démarre le compte à rebours.
func apply_pending() -> void:
	if not _display_differs():
		return
	if not is_confirming():
		_revert_state = {
			"display_mode": str(GameOptions.get_value("display_mode")),
			"resolution": str(GameOptions.get_value("resolution")),
			"ui_scale": float(GameOptions.get_value("ui_scale")),
		}
	GameOptions.set_values(_pending.duplicate())
	_confirm_left = CONFIRM_SECONDS
	confirm_box.visible = true
	_update_confirm_text()
	set_process(true)
	_update_apply_state()

## « Conserver » : les nouveaux réglages d'affichage deviennent définitifs.
func confirm_pending() -> void:
	_end_confirm()
	refresh()

## « Annuler » ou délai expiré : retour aux anciens réglages d'affichage.
func revert_pending() -> void:
	var old := _revert_state.duplicate()
	_end_confirm()
	if not old.is_empty():
		GameOptions.set_values(old)
	_pending = {}
	refresh()
	settings_changed.emit()

func reset_defaults() -> void:
	_end_confirm()
	GameOptions.reset_graphics()
	_pending = {}
	refresh()
	settings_changed.emit()

func _process(delta: float) -> void:
	if not is_confirming():
		set_process(false)
		return
	_confirm_left -= delta
	if _confirm_left <= 0.0:
		revert_pending()
		return
	_update_confirm_text()

# ---------------------------------------------------------------- construction

func _build() -> void:
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _scroll_height > 0:
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(0, _scroll_height)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(content)
		add_child(sc)
	else:
		add_child(content)

	# --- qualité
	var q := _card(content, "QUALITÉ")
	preset_choice = _option_row(q, "Préréglage")
	for p in GameOptions.PRESET_ORDER + ["custom"]:
		_add_item(preset_choice, GameOptions.PRESET_NAMES[p], p)
	preset_choice.tooltip_text = "Règle d'un coup MSAA, météo, lumières, vent et braises. Modifier un réglage individuel passe en Personnalisé."
	preset_choice.item_selected.connect(func(i: int):
		if _syncing:
			return
		GameOptions.set_value("quality_preset", preset_choice.get_item_metadata(i))
		refresh()
		settings_changed.emit())

	# --- affichage (appliqué par le bouton)
	var d := _card(content, "AFFICHAGE")
	mode_choice = _option_row(d, "Mode d'affichage")
	for m in GameOptions.DISPLAY_MODES:
		_add_item(mode_choice, GameOptions.DISPLAY_MODE_NAMES[m], m)
	mode_choice.item_selected.connect(func(i: int):
		if _syncing:
			return
		_pending["display_mode"] = mode_choice.get_item_metadata(i)
		_update_apply_state())
	res_choice = _option_row(d, "Résolution")
	res_choice.tooltip_text = "Taille de la fenêtre (mode Fenêtré) ; la fenêtre est recentrée."
	res_choice.item_selected.connect(func(i: int):
		if _syncing:
			return
		_pending["resolution"] = res_choice.get_item_metadata(i)
		_update_apply_state())
	scale_choice = _option_row(d, "Échelle d'interface")
	scale_choice.tooltip_text = "Agrandit ou réduit toute l'image (interface et monde)."
	for s in GameOptions.UI_SCALES:
		_add_item(scale_choice, "%d %%" % roundi(float(s) * 100.0), s)
	scale_choice.item_selected.connect(func(i: int):
		if _syncing:
			return
		_pending["ui_scale"] = scale_choice.get_item_metadata(i)
		_update_apply_state())

	hint_label = _lbl("", 11, C_MUTED)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.add_child(hint_label)

	confirm_box = PanelContainer.new()
	confirm_box.add_theme_stylebox_override("panel", HUD.style_panel(
		Color(0.20, 0.15, 0.07, 0.96), C_GOLD, 6, 8))
	confirm_box.visible = false
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	confirm_label = _lbl("", 12, C_TEXT)
	confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(confirm_label)
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 8)
	var keep := _btn("Conserver", func(): confirm_pending(), true)
	keep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cr.add_child(keep)
	var back := _btn("Annuler", func(): revert_pending())
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cr.add_child(back)
	cv.add_child(cr)
	confirm_box.add_child(cv)
	d.add_child(confirm_box)

	apply_btn = _btn("Appliquer", func(): apply_pending(), true)
	apply_btn.tooltip_text = "Applique le mode, la résolution et l'échelle. Retour automatique aux anciens réglages après 10 s sans confirmation."
	d.add_child(apply_btn)

	# --- performances
	var p := _card(content, "PERFORMANCES")
	vsync_choice = _option_row(p, "VSync")
	for pair in [["on", "Activée"], ["off", "Désactivée"], ["adaptive", "Adaptative"]]:
		_add_item(vsync_choice, pair[1], pair[0])
	vsync_choice.item_selected.connect(func(i: int):
		if _syncing:
			return
		GameOptions.set_value("vsync", vsync_choice.get_item_metadata(i))
		settings_changed.emit())
	fps_choice = _option_row(p, "Limite d'images/s")
	for f in GameOptions.FPS_LIMITS:
		_add_item(fps_choice, "Illimitée" if int(f) == 0 else "%d" % int(f), f)
	fps_choice.item_selected.connect(func(i: int):
		if _syncing:
			return
		GameOptions.set_value("max_fps", fps_choice.get_item_metadata(i))
		settings_changed.emit())
	msaa_choice = _option_row(p, "Anticrénelage 2D")
	msaa_choice.tooltip_text = "MSAA 2D : lisse les bords des formes dessinées, au prix d'un peu de GPU."
	for m in GameOptions.MSAA_LEVELS:
		_add_item(msaa_choice, "Désactivé" if int(m) == 0 else "MSAA ×%d" % int(m), m)
	msaa_choice.item_selected.connect(func(i: int):
		if _syncing:
			return
		GameOptions.set_value("msaa_2d", msaa_choice.get_item_metadata(i))
		refresh()
		settings_changed.emit())
	fps_check = _check(p, "Afficher le compteur d'images par seconde", "show_fps",
		"Petit compteur discret en haut à droite.")

	# --- effets de rendu
	var e := _card(content, "EFFETS DE RENDU")
	weather_choice = _option_row(e, "Particules météo")
	weather_choice.tooltip_text = "Densité de la pluie et de la neige à l'écran."
	for pair in [[0, "Aucune"], [1, "Faible"], [2, "Normale"], [3, "Dense"]]:
		_add_item(weather_choice, pair[1], pair[0])
	weather_choice.item_selected.connect(func(i: int):
		if _syncing:
			return
		GameOptions.set_value("weather_density", weather_choice.get_item_metadata(i))
		refresh()
		settings_changed.emit())
	lights_check = _check(e, "Éclairage dynamique (feux, lampes)", "dynamic_lights",
		"Halos lumineux des feux et des lampes, surtout visibles la nuit.")
	sway_check = _check(e, "Arbres et cultures balancés par le vent", "plant_sway",
		"Animation du feuillage (shader).")
	embers_check = _check(e, "Braises des feux", "fire_embers",
		"Étincelles montant des feux de camp.")
	vignette_check = _check(e, "Vignettage cinématique", "show_vignette",
		"Assombrit légèrement les bords de l'écran.")

	reset_btn = _btn("Rétablir par défaut", func(): reset_defaults())
	reset_btn.tooltip_text = "Remet tous les réglages graphiques à leur valeur d'origine."
	content.add_child(reset_btn)

# ---------------------------------------------------------------- logique interne

func _display_differs() -> bool:
	return str(_pending.get("display_mode", "")) != str(GameOptions.get_value("display_mode")) \
		or str(_pending.get("resolution", "")) != str(GameOptions.get_value("resolution")) \
		or not is_equal_approx(float(_pending.get("ui_scale", 1.0)), float(GameOptions.get_value("ui_scale")))

func _update_apply_state() -> void:
	if apply_btn == null:
		return
	var differs := _display_differs()
	apply_btn.disabled = not differs or is_confirming()
	var windowed := str(_pending.get("display_mode", "windowed")) == "windowed"
	res_choice.disabled = not windowed
	if is_confirming():
		hint_label.text = ""
	elif differs:
		hint_label.text = "Modifications en attente : cliquez sur « Appliquer »."
	elif not windowed:
		hint_label.text = "La résolution ne s'applique qu'en mode Fenêtré."
	else:
		hint_label.text = ""
	hint_label.visible = not hint_label.text.is_empty()

func _update_confirm_text() -> void:
	confirm_label.text = "Conserver ces réglages d'affichage ? Retour automatique aux précédents dans %d s." \
		% ceili(_confirm_left)

func _end_confirm() -> void:
	_confirm_left = 0.0
	_revert_state = {}
	confirm_box.visible = false
	set_process(false)

func _fill_resolutions() -> void:
	res_choice.clear()
	var list := GameOptions.available_resolutions()
	var pend := str(_pending.get("resolution", ""))
	if not pend.is_empty() and not list.has(pend):
		list.append(pend)
	for r in list:
		_add_item(res_choice, str(r).replace("x", " × "), str(r))

func _on_toggle(key: String, v: bool) -> void:
	if _syncing:
		return
	GameOptions.set_value(key, v)
	refresh()
	settings_changed.emit()

# ---------------------------------------------------------------- helpers UI

func _select(opt: OptionButton, meta) -> void:
	for i in opt.item_count:
		var m = opt.get_item_metadata(i)
		var hit := false
		if (m is float or m is int) and (meta is float or meta is int):
			hit = is_equal_approx(float(m), float(meta))
		else:
			hit = m == meta
		if hit:
			opt.selected = i
			return

func _add_item(opt: OptionButton, text: String, meta) -> void:
	opt.add_item(text, opt.item_count)
	opt.set_item_metadata(opt.item_count - 1, meta)

func _card(parent: Control, title: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", HUD.style_panel(C_CARD, C_BORDER, 6, 10))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	v.add_child(_lbl(title, 11, C_GOLD))
	card.add_child(v)
	parent.add_child(card)
	return v

func _option_row(parent: Control, label: String) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := _lbl(label, 12, C_TEXT)
	l.custom_minimum_size = Vector2(LABEL_W, 0)
	row.add_child(l)
	var o := OptionButton.new()
	_style_option(o)
	row.add_child(o)
	parent.add_child(row)
	return o

func _check(parent: Control, text: String, key: String, tip: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.tooltip_text = tip
	c.focus_mode = Control.FOCUS_NONE
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	c.add_theme_font_size_override("font_size", 12)
	c.add_theme_color_override("font_color", C_TEXT)
	c.add_theme_color_override("font_hover_color", Color.WHITE)
	c.add_theme_color_override("font_pressed_color", C_GOLD)
	c.toggled.connect(func(v: bool): _on_toggle(key, v))
	parent.add_child(c)
	return c

func _btn(text: String, cb: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0, 34)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", C_GOLD if primary else C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.45, 0.46))
	b.add_theme_stylebox_override("normal", HUD.style_button(
		Color(0.155, 0.148, 0.125, 0.98) if primary else Color(0.18, 0.195, 0.225),
		C_GOLD_SOFT if primary else C_BORDER, 12, 5))
	b.add_theme_stylebox_override("hover", HUD.style_button(C_HOVER, C_GOLD, 12, 5))
	b.add_theme_stylebox_override("pressed", HUD.style_button(C_ACT, C_GOLD, 12, 5))
	b.add_theme_stylebox_override("disabled", HUD.style_button(
		Color(0.095, 0.102, 0.118, 0.72), Color(0.22, 0.23, 0.26, 0.55), 12, 5))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b

func _style_option(o: OptionButton) -> void:
	o.focus_mode = Control.FOCUS_NONE
	o.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.clip_text = true
	o.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	o.custom_minimum_size = Vector2(150, 28)
	o.add_theme_font_size_override("font_size", 12)
	o.add_theme_color_override("font_color", C_TEXT)
	o.add_theme_color_override("font_hover_color", Color.WHITE)
	o.add_theme_color_override("font_disabled_color", Color(0.45, 0.45, 0.46))
	o.add_theme_stylebox_override("normal", HUD.style_button(C_FIELD, C_BORDER, 10, 5))
	o.add_theme_stylebox_override("hover", HUD.style_button(C_HOVER, C_GOLD, 10, 5))
	o.add_theme_stylebox_override("pressed", HUD.style_button(C_ACT, C_GOLD, 10, 5))
	o.add_theme_stylebox_override("disabled", HUD.style_button(
		Color(0.075, 0.082, 0.098), Color(0.22, 0.23, 0.26, 0.55), 10, 5))
	o.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var pop := o.get_popup()
	pop.add_theme_font_size_override("font_size", 12)
	pop.add_theme_color_override("font_color", C_TEXT)
	pop.add_theme_color_override("font_hover_color", Color.WHITE)
	pop.add_theme_stylebox_override("panel", HUD.style_panel(C_PANEL, C_BORDER_PANEL, 6, 6))
	pop.add_theme_stylebox_override("hover", HUD.style_button(C_ACT, C_GOLD, 8, 4))

func _lbl(text: String, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l
