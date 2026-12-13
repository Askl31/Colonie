class_name HudStyle
extends RefCounted
## Fabrique de widgets/styles du HUD (boutons, labels, onglets, champ de recherche).
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

## Couleurs sémantiques partagées (états des colons, tendances, alertes).
const C_OK := Color(0.42, 0.84, 0.45)
const C_WARN := Color(0.92, 0.72, 0.28)
const C_BAD := Color(0.90, 0.34, 0.28)
const C_INFO := Color(0.55, 0.72, 0.98)
const C_PAUSE := Color(0.98, 0.78, 0.30)

var hud: HUD

## Panneau « pastille » (bannières légères : pause, mode d'outil) : bord coloré, halo discret.
static func pill_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := HUD.style_panel(bg, border, 12, 5)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.border_width_bottom = 1
	sb.shadow_size = 8
	return sb


func _init(h: HUD) -> void:
	hud = h


func _apply_button_styles(b: Button, active := false) -> void:
	b.focus_mode = Control.FOCUS_NONE
	var px: int = int(b.get_meta("pad_x", 10))
	var py: int = int(b.get_meta("pad_y", 5))
	b.add_theme_stylebox_override("normal", HUD.style_button(
			HUD.C_CARD_ACT if active else HUD.C_CARD, HUD.C_GOLD if active else HUD.C_BORDER, px, py))
	b.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_BORDER_HOVER, px, py))
	b.add_theme_stylebox_override("pressed", HUD.style_button(HUD.C_CARD_ACT, HUD.C_GOLD, px, py))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _button(text: String, cb: Callable, fs := 13) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = text
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", HUD.C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", HUD.C_GOLD)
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
	b.add_theme_color_override("font_color", HUD.C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.94, 0.72))
	_apply_button_styles(b)
	b.custom_minimum_size = Vector2(0, 38)
	b.pressed.connect(cb)
	return b

func _label(text: String, fs := 13, col := HUD.C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l

func _hint(text: String) -> Label:
	var l := _label(text, 12, HUD.C_MUTED)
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
	le.add_theme_color_override("font_color", HUD.C_TEXT)
	le.add_theme_stylebox_override("normal", HUD.style_button(Color(0.07, 0.08, 0.095), HUD.C_BORDER, 8, 4))
	le.add_theme_stylebox_override("focus", HUD.style_button(Color(0.08, 0.09, 0.11), HUD.C_GOLD, 8, 4))
	le.text_changed.connect(on_changed)
	return le
