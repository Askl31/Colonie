class_name TutorialPanel
extends Control
## Panneau du tutoriel guidé (vague 16) : carte en haut-gauche sous la barre
## des colons — progression en 14 pastilles, Précédent / Suivant / Passer,
## « Passer le tutoriel » à double confirmation. Un cadre clignotant (Highlight)
## plein écran, filtré IGNORE, entoure la cible UI de l'étape courante ; le
## panneau peut être réduit à une pastille (bouton ✕). Le HUD pilote refresh().

var collapsed := false
var step_index := -1

var card: PanelContainer
var header_label: Label
var title_label: Label
var body_label: Label
var dots_box: HBoxContainer
var action_label: Label
var prev_btn: Button
var next_btn: Button
var skip_btn: Button
var quit_btn: Button
var collapsed_tab: Button
var highlight: TutorialHighlight
var _quit_armed := false

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()

# ---------------------------------------------------------------- refresh

## Appelé par le HUD à chaque changement d'étape. `target` : contrôle à
## encadrer (peut être null). Étape vide = tutoriel inactif → tout caché.
func refresh(p_index: int, target: Control) -> void:
	step_index = p_index
	var step: Dictionary = Game.tutorial.current_step()
	var active: bool = not step.is_empty()
	card.visible = active and not collapsed
	collapsed_tab.visible = active and collapsed
	highlight.set_target(target if active else null)
	if not active:
		return
	# pastille réduite : titre + progression
	collapsed_tab.text = " Tutoriel — étape %d / %d" % [p_index + 1, Defs.TUTORIAL_STEPS.size()]
	if collapsed:
		return
	header_label.text = "TUTORIEL GUIDÉ — Étape %d / %d" % [p_index + 1, Defs.TUTORIAL_STEPS.size()]
	title_label.text = String(step.get("title", ""))
	body_label.text = String(step.get("text", ""))
	var is_info: bool = step.get("kind", "info") == "info"
	next_btn.visible = is_info
	skip_btn.visible = not is_info
	action_label.visible = not is_info
	prev_btn.disabled = p_index <= 0
	_dots(p_index)
	# « Passer le tutoriel » : réarmé à chaque étape (double clic de sécurité)
	_quit_armed = false
	quit_btn.text = "Passer le tutoriel"

func set_collapsed(v: bool) -> void:
	collapsed = v
	refresh(step_index, highlight.target)

# ---------------------------------------------------------------- construction

func _build_ui() -> void:
	highlight = TutorialHighlight.new()
	add_child(highlight)

	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", HUD.style_panel(
		Color(0.09, 0.10, 0.12, 0.97), HUD.C_GOLD, 6, 9))
	_anchored(card, 8.0, 84.0, 352.0, 0.0)
	add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)

	# en-tête : icône + progression + bouton réduire
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var ic := TextureRect.new()
	ic.texture = TexGen.ui_icon("help")
	ic.custom_minimum_size = Vector2(16, 16)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(ic)
	header_label = _lbl("", 11, HUD.C_GOLD)
	header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_label.clip_text = true
	hb.add_child(header_label)
	var close := Button.new()
	close.text = "✕"
	close.tooltip_text = "Réduire le panneau (le tutoriel continue)"
	close.custom_minimum_size = Vector2(24, 22)
	close.focus_mode = Control.FOCUS_NONE
	close.add_theme_font_size_override("font_size", 11)
	close.add_theme_stylebox_override("normal", HUD.style_button(HUD.C_CARD, HUD.C_BORDER, 4, 1))
	close.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_GOLD, 4, 1))
	close.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	close.pressed.connect(func(): set_collapsed(true))
	hb.add_child(close)
	v.add_child(hb)

	title_label = _lbl("", 14, HUD.C_GOLD)
	v.add_child(title_label)

	body_label = _lbl("", 12, HUD.C_TEXT)
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.custom_minimum_size = Vector2(324, 0)
	v.add_child(body_label)

	dots_box = HBoxContainer.new()
	dots_box.add_theme_constant_override("separation", 4)
	v.add_child(dots_box)

	action_label = _lbl("→ À vous de jouer !", 12, Color(0.95, 0.85, 0.55))
	v.add_child(action_label)

	# boutons de navigation
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 6)
	prev_btn = _btn("◀ Précédent", func(): Game.tutorial.prev(), 12)
	prev_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(prev_btn)
	next_btn = _btn("Suivant ▶", func(): Game.tutorial.next(), 12)
	next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(next_btn)
	skip_btn = _btn("Passer l'étape", func(): Game.tutorial.skip_step(), 12)
	skip_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(skip_btn)
	v.add_child(nav)

	quit_btn = _btn("Passer le tutoriel", func(): _on_quit_pressed(), 11)
	quit_btn.add_theme_color_override("font_color", HUD.C_MUTED)
	quit_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	v.add_child(quit_btn)

	# pastille de réouverture
	collapsed_tab = Button.new()
	collapsed_tab.text = " Tutoriel"
	collapsed_tab.focus_mode = Control.FOCUS_NONE
	collapsed_tab.icon = TexGen.ui_icon("help")
	collapsed_tab.tooltip_text = "Rouvrir le panneau du tutoriel"
	collapsed_tab.add_theme_font_size_override("font_size", 12)
	collapsed_tab.add_theme_constant_override("h_separation", 5)
	collapsed_tab.add_theme_color_override("font_color", HUD.C_GOLD)
	collapsed_tab.add_theme_color_override("font_hover_color", Color.WHITE)
	collapsed_tab.add_theme_stylebox_override("normal", HUD.style_button(Color(0.09, 0.10, 0.12, 0.95), HUD.C_GOLD, 8, 4))
	collapsed_tab.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_GOLD, 8, 4))
	collapsed_tab.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	collapsed_tab.pressed.connect(func(): set_collapsed(false))
	_anchored(collapsed_tab, 8.0, 84.0, 0.0, 0.0)
	add_child(collapsed_tab)

	card.visible = false
	collapsed_tab.visible = false

func _on_quit_pressed() -> void:
	## Double pression de sécurité : le premier clic arme, le second arrête.
	if not _quit_armed:
		_quit_armed = true
		quit_btn.text = "Confirmer : quitter le tutoriel"
		return
	Game.tutorial.stop(true)

func _dots(index: int) -> void:
	for c in dots_box.get_children():
		c.queue_free()
	var total := Defs.TUTORIAL_STEPS.size()
	for i in total:
		var d := Panel.new()
		d.custom_minimum_size = Vector2(9, 9)
		var col := Color(0.28, 0.30, 0.34)   # à venir
		if i < index:
			col = Color(0.55, 0.45, 0.22)     # passée
		elif i == index:
			col = HUD.C_GOLD                  # courante
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(4)
		sb.set_border_width_all(0)
		d.add_theme_stylebox_override("panel", sb)
		dots_box.add_child(d)

func _anchored(c: Control, left: float, top: float, right: float, bottom: float) -> void:
	## Ancre simple en haut-gauche (le panneau se dimensionne tout seul).
	c.set_anchors_preset(Control.PRESET_TOP_LEFT)
	c.offset_left = left
	c.offset_top = top
	if right > 0.0:
		c.offset_right = right
	if bottom > 0.0:
		c.offset_bottom = bottom

func _lbl(text: String, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l

func _btn(text: String, cb: Callable, fs: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", HUD.C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", HUD.style_button(HUD.C_CARD, HUD.C_BORDER, 10, 5))
	b.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_GOLD, 10, 5))
	b.add_theme_stylebox_override("pressed", HUD.style_button(HUD.C_CARD_ACT, HUD.C_GOLD, 10, 5))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b

# ================================================================ highlight

class TutorialHighlight extends Control:
	## Cadre doré clignotant autour du contrôle cible (plein écran, IGNORE :
	## n'intercepte aucun clic).
	var target: Control = null
	var _t := 0.0

	var redraw_count := 0
	var _acc := 0.0
	var _was_shown := false

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		set_process(target != null)   # _process s'active seul à l'entrée dans l'arbre

	func set_target(t: Control) -> void:
		target = t
		_was_shown = false
		set_process(t != null)   # sans cible : aucun redraw
		redraw_count += 1
		queue_redraw()

	## Clignotement : redessin à ~20 Hz seulement tant que la cible est visible ;
	## un dernier redraw efface le cadre quand elle disparaît.
	func _process(delta: float) -> void:
		_t += delta
		_acc += delta
		if _acc < 0.05:
			return
		_acc = 0.0
		var shown: bool = target != null and is_instance_valid(target) \
				and target.is_visible_in_tree() and is_visible_in_tree()
		if shown or _was_shown:
			redraw_count += 1
			queue_redraw()
		_was_shown = shown

	func _draw() -> void:
		if target == null or not is_instance_valid(target) \
				or not target.is_visible_in_tree():
			return
		var r := target.get_global_rect().grow(7.0)
		var pulse := 0.55 + 0.45 * absf(sin(_t * 4.5))
		var col := Color(0.92, 0.76, 0.34, pulse)
		draw_rect(r, col, false, 2.5)
		draw_rect(r.grow(4.0), Color(0.92, 0.76, 0.34, pulse * 0.30), false, 1.0)
