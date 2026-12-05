class_name MainMenu
extends CanvasLayer
## Écran de démarrage (vague 16) : Continuer / Charger une partie / Tutoriel
## guidé / Nouvelle partie libre / Options / Quitter. Le jeu ne démarre plus
## automatiquement au lancement : main.gd cache ce menu au premier
## world_changed. Les défauts de nouvelle partie et les options d'affichage
## sont persistés dans user://options.cfg (GameOptions).

const C_BG := Color(0.055, 0.065, 0.08, 1.0)
const C_PANEL := Color(0.095, 0.105, 0.12, 0.98)
const C_CARD := Color(0.145, 0.158, 0.180, 0.98)
const C_CARD_HOVER := Color(0.215, 0.230, 0.255, 1.0)
const C_BORDER := Color(0.40, 0.37, 0.31, 0.95)
const C_GOLD := Color(0.92, 0.76, 0.34, 1.0)
const C_TEXT := Color(0.94, 0.91, 0.86)
const C_MUTED := Color(0.66, 0.64, 0.59)

var main_box: VBoxContainer
var load_box: VBoxContainer
var options_box: VBoxContainer
var error_label: Label
var continue_btn: Button
var _fs_check: CheckBox
var _vol_slider: HSlider
var _vol_label: Label
var _speed_choice: OptionButton
var _biome_choice: OptionButton
var _scenario_choice: OptionButton
var _storyteller_choice: OptionButton
var _seed_input: LineEdit

func _init() -> void:
	layer = 20
	_build_ui()

# ---------------------------------------------------------------- actions

func _on_continue() -> void:
	## Reprise de la dernière partie (sauvegarde rapide F5).
	if not SaveLoad.load_game(SaveLoad.PATH):
		_show_error("Sauvegarde rapide illisible — essayez « Charger une partie ».")
		return
	hide()

func _on_load(path: String) -> void:
	if not SaveLoad.load_game(path):
		_show_error("Sauvegarde illisible.")
		return
	hide()

func _on_new_game(with_tutorial: bool) -> void:
	## Nouvelle partie avec les défauts des options ; le bouton « Tutoriel
	## guidé » lance la séquence bloquante juste après la génération.
	Game.new_game(GameOptions.seed_value(),
		str(GameOptions.get_value("biome")),
		str(GameOptions.get_value("scenario")),
		str(GameOptions.get_value("storyteller")))
	if with_tutorial and Game.tutorial != null:
		Game.tutorial.start()
	hide()

func _on_quit() -> void:
	get_tree().quit(0)

var active_view := "main"

## Bascule entre les vues : "main", "load" ou "options" (retour inclus).
func show_view(view: String) -> void:
	active_view = view
	main_box.visible = view == "main"
	load_box.visible = view == "load"
	options_box.visible = view == "options"
	error_label.visible = false
	if view == "load":
		_rebuild_load_list()
	elif view == "options":
		_refresh_options()

func _show_error(msg: String) -> void:
	error_label.text = msg
	error_label.visible = true

# ---------------------------------------------------------------- construction

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	# fond : dégradé nocturne simple + titre
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = C_BG
	root.add_child(bg)

	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.offset_left = -210
	col.offset_right = 210
	col.offset_top = -260
	col.offset_bottom = 260
	col.add_theme_constant_override("separation", 8)
	root.add_child(col)

	var title := _lbl("COLONIE", 46, C_GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var sub := _lbl("Quatre colons, une planète sauvage — survivez, construisez, prospérez.", 13, C_MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	col.add_child(_spacer(18))

	# --- vue principale : 6 actions
	main_box = VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 7)
	col.add_child(main_box)

	continue_btn = _menu_btn("Continuer la dernière partie", "save", func(): _on_continue())
	main_box.add_child(continue_btn)
	main_box.add_child(_menu_btn("Charger une partie", "load", func(): show_view("load")))
	var b_tuto := _menu_btn("Tutoriel guidé  (nouvelle partie)", "help",
		func(): _on_new_game(true))
	b_tuto.tooltip_text = "Apprendre les bases du jeu : une séquence de 14 étapes, le jeu en pause, à vous de jouer."
	main_box.add_child(b_tuto)
	main_box.add_child(_menu_btn("Nouvelle partie libre", "map",
		func(): _on_new_game(false)))
	main_box.add_child(_menu_btn("Options", "menu", func(): show_view("options")))
	main_box.add_child(_menu_btn("Quitter", "cancel", func(): _on_quit()))

	# --- sous-vue chargement
	load_box = VBoxContainer.new()
	load_box.add_theme_constant_override("separation", 7)
	load_box.visible = false
	col.add_child(load_box)
	var load_title := _lbl("CHARGER UNE PARTIE", 14, C_GOLD)
	load_box.add_child(load_title)

	# --- sous-vue options
	options_box = VBoxContainer.new()
	options_box.add_theme_constant_override("separation", 7)
	options_box.visible = false
	col.add_child(options_box)
	options_box.add_child(_lbl("OPTIONS", 14, C_GOLD))
	_build_options()
	options_box.add_child(_spacer(4))
	options_box.add_child(_back_btn(func(): show_view("main")))

	# message d'erreur éventuel
	error_label = _lbl("", 12, Color(0.95, 0.45, 0.40))
	error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	error_label.visible = false
	col.add_child(error_label)

	_refresh_continue()

func _build_options() -> void:
	# plein écran
	_fs_check = CheckBox.new()
	_fs_check.text = "Mode plein écran"
	_fs_check.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	_style_check(_fs_check)
	_fs_check.toggled.connect(func(v: bool): GameOptions.set_value("fullscreen", v))
	options_box.add_child(_fs_check)

	# volume
	var vh := HBoxContainer.new()
	vh.add_theme_constant_override("separation", 8)
	vh.add_child(_lbl("Volume audio :", 12, C_TEXT))
	_vol_label = _lbl("%d %%" % roundi(float(GameOptions.get_value("volume"))), 12, C_GOLD)
	_vol_label.custom_minimum_size = Vector2(46, 0)
	_vol_slider = HSlider.new()
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 100.0
	_vol_slider.step = 5.0
	_vol_slider.value = float(GameOptions.get_value("volume"))
	_vol_slider.custom_minimum_size = Vector2(200, 18)
	_vol_slider.value_changed.connect(func(val: float):
		GameOptions.set_value("volume", val)
		_vol_label.text = "%d %%" % roundi(val))
	vh.add_child(_vol_slider)
	vh.add_child(_vol_label)
	options_box.add_child(vh)

	# vitesse par défaut
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 8)
	sh.add_child(_lbl("Vitesse par défaut :", 12, C_TEXT))
	_speed_choice = OptionButton.new()
	for i in 3:
		_speed_choice.add_item("×%d" % (i + 1), i)
	_speed_choice.selected = clampi(int(GameOptions.get_value("default_speed")) - 1, 0, 2)
	_style_option(_speed_choice)
	_speed_choice.item_selected.connect(func(idx: int):
		GameOptions.set_value("default_speed", idx + 1))
	sh.add_child(_speed_choice)
	options_box.add_child(sh)

	options_box.add_child(_spacer(4))
	options_box.add_child(_lbl("DÉFAUTS DE LA PROCHAINE NOUVELLE PARTIE", 11, C_GOLD))

	# biome
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 8)
	bh.add_child(_lbl("Biome :", 12, C_TEXT))
	_biome_choice = OptionButton.new()
	for bid in Defs.BIOMES:
		var b: Dictionary = Defs.BIOMES[bid]
		_biome_choice.add_item("%s — %s" % [b.name, b.desc], _biome_choice.item_count)
		_biome_choice.set_item_metadata(_biome_choice.item_count - 1, bid)
		if bid == str(GameOptions.get_value("biome")):
			_biome_choice.selected = _biome_choice.item_count - 1
	_style_option(_biome_choice)
	_biome_choice.item_selected.connect(func(idx: int):
		GameOptions.set_value("biome", _biome_choice.get_item_metadata(idx)))
	bh.add_child(_biome_choice)
	options_box.add_child(bh)

	# scénario
	var sch := HBoxContainer.new()
	sch.add_theme_constant_override("separation", 8)
	sch.add_child(_lbl("Scénario :", 12, C_TEXT))
	_scenario_choice = OptionButton.new()
	for sid in Defs.SCENARIOS:
		var sd: Dictionary = Defs.SCENARIOS[sid]
		_scenario_choice.add_item("%s — %s" % [sd.name, sd.desc], _scenario_choice.item_count)
		_scenario_choice.set_item_metadata(_scenario_choice.item_count - 1, sid)
		if sid == str(GameOptions.get_value("scenario")):
			_scenario_choice.selected = _scenario_choice.item_count - 1
	_style_option(_scenario_choice)
	_scenario_choice.item_selected.connect(func(idx: int):
		GameOptions.set_value("scenario", _scenario_choice.get_item_metadata(idx)))
	sch.add_child(_scenario_choice)
	options_box.add_child(sch)

	# conteur
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 8)
	th.add_child(_lbl("Conteur :", 12, C_TEXT))
	_storyteller_choice = OptionButton.new()
	for sid in Defs.STORYTELLERS:
		var std: Dictionary = Defs.STORYTELLERS[sid]
		_storyteller_choice.add_item("%s — %s" % [std.name, std.desc], _storyteller_choice.item_count)
		_storyteller_choice.set_item_metadata(_storyteller_choice.item_count - 1, sid)
		if sid == str(GameOptions.get_value("storyteller")):
			_storyteller_choice.selected = _storyteller_choice.item_count - 1
	_style_option(_storyteller_choice)
	_storyteller_choice.item_selected.connect(func(idx: int):
		GameOptions.set_value("storyteller", _storyteller_choice.get_item_metadata(idx)))
	th.add_child(_storyteller_choice)
	options_box.add_child(th)

	# graine
	var gh := HBoxContainer.new()
	gh.add_theme_constant_override("separation", 8)
	_seed_input = LineEdit.new()
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_input.placeholder_text = "Graine (vide = aléatoire)"
	_seed_input.text = str(GameOptions.get_value("seed"))
	_seed_input.add_theme_font_size_override("font_size", 12)
	_seed_input.add_theme_stylebox_override("normal", HUD.style_button(
		Color(0.07, 0.08, 0.095), C_BORDER, 8, 5))
	_seed_input.text_changed.connect(func(txt: String): GameOptions.set_value("seed", txt))
	gh.add_child(_seed_input)
	options_box.add_child(gh)

func _refresh_options() -> void:
	## Réaligne les widgets sur les options courantes (retour dans la vue).
	_fs_check.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	_vol_slider.value = float(GameOptions.get_value("volume"))
	_vol_label.text = "%d %%" % roundi(float(GameOptions.get_value("volume")))
	_speed_choice.selected = clampi(int(GameOptions.get_value("default_speed")) - 1, 0, 2)
	_seed_input.text = str(GameOptions.get_value("seed"))

func _rebuild_load_list() -> void:
	for c in load_box.get_children():
		if c is Button or c is Label:
			c.queue_free()
	var saves := SaveLoad.list_saves()
	if saves.is_empty():
		load_box.add_child(_lbl("Aucune sauvegarde trouvée.", 12, C_MUTED))
	for s in saves:
		var path: String = s.path
		var line := "%s — Jour %d · %s · %d colons" % [s.label, s.day, s.hour_str, s.pawns]
		var b := Button.new()
		b.text = line
		b.tooltip_text = "Charger cette sauvegarde"
		_style_menu_button(b)
		b.pressed.connect(func(): _on_load(path))
		load_box.add_child(b)
	load_box.add_child(_spacer(4))
	load_box.add_child(_back_btn(func(): show_view("main")))

func _refresh_continue() -> void:
	## « Continuer » n'est cliquable que si une sauvegarde rapide existe.
	var m := SaveLoad.quick_meta()
	continue_btn.disabled = m.is_empty()
	if m.is_empty():
		continue_btn.tooltip_text = "Aucune sauvegarde rapide (F5) pour l'instant"
	else:
		continue_btn.tooltip_text = "Sauvegarde rapide — Jour %d · %s · %d colons" % [
			m.day, m.hour_str, m.pawns]

# ---------------------------------------------------------------- helpers UI

func _menu_btn(text: String, icon_name: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = TexGen.ui_icon(icon_name)
	b.add_theme_constant_override("h_separation", 10)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.custom_minimum_size = Vector2(420, 46)
	b.add_theme_stylebox_override("normal", HUD.style_button(C_CARD, C_BORDER, 14, 6))
	b.add_theme_stylebox_override("hover", HUD.style_button(C_CARD_HOVER, C_GOLD, 14, 6))
	b.add_theme_stylebox_override("pressed", HUD.style_button(
		Color(0.255, 0.225, 0.155, 0.98), C_GOLD, 14, 6))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b

func _style_menu_button(b: Button) -> void:
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.custom_minimum_size = Vector2(420, 34)
	b.add_theme_stylebox_override("normal", HUD.style_button(C_CARD, C_BORDER, 10, 4))
	b.add_theme_stylebox_override("hover", HUD.style_button(C_CARD_HOVER, C_GOLD, 10, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _back_btn(cb: Callable) -> Button:
	var b := Button.new()
	b.text = "◂ Retour"
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", C_MUTED)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	_style_menu_button(b)
	b.pressed.connect(cb)
	return b

func _style_check(c: CheckBox) -> void:
	c.add_theme_font_size_override("font_size", 12)
	c.add_theme_color_override("font_color", C_TEXT)

func _style_option(o: OptionButton) -> void:
	o.add_theme_font_size_override("font_size", 12)
	o.add_theme_color_override("font_color", C_TEXT)
	o.add_theme_color_override("font_hover_color", Color.WHITE)
	o.custom_minimum_size = Vector2(330, 28)

func _lbl(text: String, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l

func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c
