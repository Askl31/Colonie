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

## Échelle typographique du HUD (px). Plus rien en dessous de FS_SMALL.
const FS_SMALL := 12     # infos secondaires, badges, légendes
const FS_BODY := 13      # texte courant, boutons, lignes de liste
const FS_LABEL := 14     # libellés importants, valeurs clés
const FS_TITLE := 15     # titres de panneau / section
const FS_HEADER := 17    # en-têtes (nom du colon sélectionné)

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
	var l := _label(text, HudStyle.FS_SMALL, HUD.C_MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(460, 0)
	return l

func _divider() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 1)
	r.color = Color(0.45, 0.42, 0.36, 0.35)
	return r

func _anchored(control: Control, l: float, t: float, r: float, b: float,
		ol := 0.0, ot := 0.0, orr := 0.0, ob := 0.0) -> void:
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
	le.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
	le.add_theme_color_override("font_color", HUD.C_TEXT)
	le.add_theme_stylebox_override("normal", HUD.style_button(Color(0.07, 0.08, 0.095), HUD.C_BORDER, 8, 4))
	le.add_theme_stylebox_override("focus", HUD.style_button(Color(0.08, 0.09, 0.11), HUD.C_GOLD, 8, 4))
	le.text_changed.connect(on_changed)
	return le

# ================================================================ panneaux d'onglets (bas)
## Fabrique commune des panneaux centraux : même ancrage bas, zone horizontale entre
## l'inspecteur (gauche) et la colonne de ressources (droite), 3 largeurs standard,
## hauteur plafonnée à TAB_MAX_H_RATIO de la fenêtre, contenu défilant, en-tête uniforme.

const TAB_LEFT := 352.0            # bord droit de l'inspecteur + marge
const RIGHT_COL_W := 226.0          # largeur de la colonne droite (ressources, alertes) — source unique
const RIGHT_COL_MARGIN := 10.0     # marge entre la colonne et le bord de la fenêtre
const TAB_RIGHT_RESERVE := RIGHT_COL_W + RIGHT_COL_MARGIN + 6.0   # zone réservée à droite (colonne + respiration)
const TAB_BOTTOM := 54.0           # au-dessus de la barre d'onglets
const TAB_MAX_H_RATIO := 0.55
const TAB_PAD := 12
const TAB_WIDTHS := {"S": 600.0, "M": 800.0, "L": 1040.0}

## Crée un panneau d'onglet. Retourne {panel, content, extra, subtitle}.
## `content` est un VBoxContainer à vider/remplir par les `_rebuild_*` ; `extra` est une
## zone d'en-tête (boutons) à gauche du bouton ✕ ; `min_ratio` = hauteur minimale du
## panneau (part de la fenêtre) pour que le bord haut reste stable entre onglets.
static func tab_panel(h: HUD, menu: String, title: String, width_class := "M",
		min_ratio := 0.0, on_close := Callable()) -> Dictionary:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 6, TAB_PAD))
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_top = -TAB_BOTTOM
	panel.offset_bottom = -TAB_BOTTOM
	panel.offset_left = TAB_LEFT
	panel.offset_right = TAB_LEFT + float(TAB_WIDTHS[width_class])
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.visible = false
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	panel.add_child(outer)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 4)
	outer.add_child(head)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	var tl := h._label(title, HudStyle.FS_LABEL, HUD.C_GOLD)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.clip_text = true
	hdr.add_child(tl)
	var extra := HBoxContainer.new()
	extra.add_theme_constant_override("separation", 8)
	hdr.add_child(extra)
	var close_cb: Callable = on_close if on_close.is_valid() else func():
		if h.active_menu == menu:
			h._toggle_menu(menu)
	var close_b := h._button("✕", close_cb, HudStyle.FS_SMALL)
	close_b.set_meta("pad_x", 8)
	close_b.set_meta("pad_y", 2)
	h._apply_button_styles(close_b, false)
	close_b.tooltip_text = "Fermer"
	hdr.add_child(close_b)
	head.add_child(hdr)
	var sub := h._label("", HudStyle.FS_SMALL, HUD.C_MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.visible = false
	head.add_child(sub)
	head.add_child(h._divider())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	panel.set_meta("scroll", scroll)
	panel.set_meta("content", content)
	panel.set_meta("head", head)
	panel.set_meta("subtitle", sub)
	panel.set_meta("title", tl)
	panel.set_meta("width_class", width_class)
	panel.set_meta("min_ratio", min_ratio)
	panel.set_meta("empty", false)
	h.ui_root.add_child(panel)
	var refit := func():
		if is_instance_valid(panel):
			tab_fit.call_deferred(panel)
	content.minimum_size_changed.connect(refit)
	head.minimum_size_changed.connect(refit)
	panel.visibility_changed.connect(func():
		if panel.visible:
			tab_layout(panel))
	var vp := h.get_viewport()
	if vp != null:
		vp.size_changed.connect(func():
			if is_instance_valid(panel):
				tab_layout(panel))
	tab_layout(panel)
	return {"panel": panel, "content": content, "extra": extra, "subtitle": sub}

## Positionne horizontalement (largeur standard centrée dans la zone libre) et ajuste la hauteur.
static func tab_layout(panel: PanelContainer) -> void:
	var vp := panel.get_viewport()
	if vp == null:
		return
	var vs := vp.get_visible_rect().size
	var avail := maxf(320.0, vs.x - TAB_LEFT - TAB_RIGHT_RESERVE)
	var w := minf(float(TAB_WIDTHS[panel.get_meta("width_class", "M")]), avail)
	var x := TAB_LEFT + (avail - w) * 0.5
	panel.offset_left = x
	panel.offset_right = x + w
	tab_fit(panel)

## Hauteur du contenu : celle du contenu, bornée par [part min. de fenêtre, 55 % de la fenêtre].
static func tab_fit(panel: PanelContainer) -> void:
	if not is_instance_valid(panel):
		return
	var vp := panel.get_viewport()
	if vp == null:
		return
	var vs := vp.get_visible_rect().size
	var scroll: ScrollContainer = panel.get_meta("scroll")
	var content: Control = panel.get_meta("content")
	var head: Control = panel.get_meta("head")
	var chrome := head.get_combined_minimum_size().y + 6.0 + TAB_PAD * 2.0 + 4.0
	var avail_h := maxf(80.0, vs.y * TAB_MAX_H_RATIO - chrome)
	var cmin := content.get_combined_minimum_size()
	var want := cmin.y
	if cmin.x > panel.offset_right - panel.offset_left - TAB_PAD * 2.0:
		want += 14.0   # barre de défilement horizontale
	var floor_h := 0.0
	if not bool(panel.get_meta("empty", false)):
		floor_h = float(panel.get_meta("min_ratio", 0.0)) * vs.y - chrome
	var h := clampf(maxf(want, floor_h), 36.0, avail_h)
	if absf(scroll.custom_minimum_size.y - h) > 0.5:
		scroll.custom_minimum_size.y = h

static func tab_set_title(panel: PanelContainer, text: String) -> void:
	(panel.get_meta("title") as Label).text = text

static func tab_set_subtitle(panel: PanelContainer, text: String) -> void:
	var sub: Label = panel.get_meta("subtitle")
	sub.text = text
	sub.visible = not text.is_empty()

## Change la largeur standard ("S"/"M"/"L") et l'état « vide » (panneau compact, sans hauteur mini).
static func tab_set_mode(panel: PanelContainer, width_class: String, empty := false) -> void:
	panel.set_meta("width_class", width_class)
	panel.set_meta("empty", empty)
	tab_layout(panel)

## Vide un conteneur immédiatement (les enfants ne comptent plus dans la taille minimale).
static func clear_children(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

## Bloc « état vide » : message clair + indication d'action.
static func empty_state(h: HUD, message: String, action: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	var m := h._label(message, HudStyle.FS_BODY, HUD.C_TEXT)
	m.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(m)
	var a := h._label(action, HudStyle.FS_SMALL, HUD.C_MUTED)
	a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(a)
	return v
