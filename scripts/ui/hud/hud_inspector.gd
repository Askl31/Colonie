class_name HudInspector
extends RefCounted
## Inspecteur : rafraîchissement, colon (en-tête fixe + onglets), animal, raider, visiteur, caravane.
## Module du HUD ; l'état partagé reste dans le HUD (référence `hud`), qui garde des méthodes de
## délégation pour l'API publique. Les actions contextuelles sont dans HudGizmos.

const C_UP := Color(0.48, 0.88, 0.50)
const C_DOWN := Color(0.94, 0.44, 0.40)
const C_TASK := Color(0.62, 0.84, 1.0)
const C_CARD_BG := Color(0.075, 0.085, 0.10, 0.95)
## Besoin critique (rouge) / bas (orange), en points sur 100.
const CRIT_LEVEL := 25.0
const LOW_LEVEL := 40.0

const TASKS := {"chop": "Abat un arbre", "mine": "Mine la roche", "harvest": "Récolte",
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
		"drug": "Consomme une drogue", "destroy_hive": "Détruit une ruche !"}

## Onglets du colon : [id, titre].
const TABS := [["needs", "Besoins"], ["health", "Santé"], ["gear", "Équipement"],
		["social", "Social"], ["char", "Caractère"]]

var hud: HUD
var gizmos: HudGizmos
var header_box: VBoxContainer       # en-tête fixe (hors défilement)
var scroll: ScrollContainer
var bills_anchor: Control = null    # section « commandes de fabrication » (gizmo Bills)

var _gizmo_div: Control
var _tab := "needs"                 # dernier onglet choisi (mémorisé pour la session)
var _tab_pages := {}                # id -> VBoxContainer
var _tab_btns := {}                 # id -> Button
var _live: Array[Callable] = []     # mises à jour sans reconstruction (valeurs des barres, humeur…)
var _built_pawn: Pawn = null
var _sig := ""
var _next_ms := 0


func _init(h: HUD) -> void:
	hud = h
	gizmos = HudGizmos.new(h)


# ================================================================ panneau

func _build_inspect() -> void:
	hud.inspect_panel = PanelContainer.new()
	hud.inspect_panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 5, 10))
	hud._anchored(hud.inspect_panel, 0.0, 1.0, 0.0, 1.0, 10, -520, 330, -54)
	hud.inspect_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud.inspect_panel.visible = false
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	header_box = VBoxContainer.new()
	header_box.add_theme_constant_override("separation", 5)
	outer.add_child(header_box)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud.inspect_content = VBoxContainer.new()
	hud.inspect_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.inspect_content.add_theme_constant_override("separation", 4)
	scroll.add_child(hud.inspect_content)
	outer.add_child(scroll)
	_gizmo_div = hud._divider()
	outer.add_child(_gizmo_div)
	outer.add_child(gizmos.row)
	hud.inspect_panel.add_child(outer)
	hud.ui_root.add_child(hud.inspect_panel)
	hud.inspect_content.minimum_size_changed.connect(_fit_height.call_deferred)
	hud.inspect_panel.visibility_changed.connect(_fit_height.call_deferred)

## Hauteur de l'inspecteur : adaptée au contenu (bornée [INSPECT_MIN_H, INSPECT_MAX_H]), ancrée en bas.
## Le colon garde la hauteur maximale (les onglets ont des contenus de tailles différentes).
const INSPECT_MAX_H := 466.0
const INSPECT_MIN_H := 150.0
const INSPECT_BOTTOM := 54.0

func _fit_height() -> void:
	var panel := hud.inspect_panel
	if panel == null or not panel.visible or panel.get_child_count() == 0:
		return
	var outer := panel.get_child(0) as Control
	var frame_h := panel.get_theme_stylebox("panel").get_minimum_size().y
	var chrome := outer.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
	var room := INSPECT_MAX_H - frame_h - chrome
	var want := room
	if not (Game.selected is Pawn):
		want = clampf(hud.inspect_content.get_combined_minimum_size().y,
				INSPECT_MIN_H - frame_h - chrome, room)
	if absf(scroll.custom_minimum_size.y - want) > 0.5:
		scroll.custom_minimum_size.y = want
		panel.reset_size()
	var h := frame_h + chrome + want
	hud._anchored(panel, 0.0, 1.0, 0.0, 1.0, 10, -INSPECT_BOTTOM - h, 330, -INSPECT_BOTTOM)

## Libère les callables et références croisées (sortie propre, pas de fuite d'objets à l'arrêt).
func release() -> void:
	_live.clear()
	_tab_pages.clear()
	_tab_btns.clear()
	_built_pawn = null
	bills_anchor = null

func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

func _refresh_inspect() -> void:
	_clear(hud.inspect_content)
	_clear(header_box)
	_live.clear()
	_tab_pages.clear()
	_tab_btns.clear()
	_built_pawn = null
	bills_anchor = null
	var sel = Game.selected
	if sel == null or Game.world == null:
		hud.inspect_panel.visible = false
		gizmos.rebuild(null)
		return
	hud.inspect_panel.visible = true   # coexiste avec l'Architecte (placé à sa droite)
	if sel is Pawn:
		_inspect_pawn(sel)
	elif sel is Animal:
		_inspect_animal(sel)
	elif sel is Raider:
		_inspect_raider(sel)
	elif sel is Caravan:
		_inspect_caravan(sel)
	elif sel is Visitor:
		_inspect_visitor(sel)
	elif sel is Vector2i:
		hud._inspect_tile(sel)
	else:
		hud.inspect_panel.visible = false
		gizmos.rebuild(null)
		return
	gizmos.rebuild(sel)
	_gizmo_div.visible = gizmos.row.visible
	_fit_height.call_deferred()

## Appelé par le HUD à chaque image. Suivi caméra ; ~2 fois/s : met à jour les valeurs du colon
## sans reconstruire (les barres ne clignotent pas), reconstruit seulement si la structure change
## (pensées, soins, équipement…) et jamais sous la souris.
func tick() -> void:
	gizmos.tick()
	var sel = Game.selected
	if sel == null or Game.speed <= 0 or not hud.inspect_panel.visible:
		return
	var now := Time.get_ticks_msec()
	if now < _next_ms:
		return
	_next_ms = now + 500
	if sel is Pawn and sel == _built_pawn:
		for f in _live:
			f.call()
		if _pawn_sig(sel) != _sig and not _mouse_over():
			_refresh_inspect()
	elif sel is Animal and not _mouse_over():
		_refresh_inspect()

func _mouse_over() -> bool:
	return hud.inspect_panel.get_global_rect().has_point(hud.inspect_panel.get_global_mouse_position())

func scroll_to_bills() -> void:
	if bills_anchor != null and is_instance_valid(bills_anchor):
		scroll.ensure_control_visible(bills_anchor)


# ================================================================ briques communes

## Titre de section (libellé doré + filet), dans le contenu défilant ou `into`.
func section(text: String, into: Control = null, with_divider := true) -> Label:
	var box: Control = into if into != null else hud.inspect_content
	if with_divider:
		box.add_child(hud._divider())
	var l: Label = hud._label(text, HudStyle.FS_SMALL, HUD.C_GOLD)
	box.add_child(l)
	return l

## En-tête fixe : cadre + icône, titre, sous-titre. Retourne {title, sub, row}.
func set_header(icon: Texture2D, title: String, subtitle := "", title_col := HUD.C_GOLD,
		sub_col := HUD.C_MUTED, title_fs := HudStyle.FS_TITLE, sub_fs := HudStyle.FS_BODY,
		icon_px := 40, frame_col := HUD.C_BORDER) -> Dictionary:
	_clear(header_box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	if icon != null:
		var frame := PanelContainer.new()
		frame.add_theme_stylebox_override("panel", HUD.style_panel(Color(0.08, 0.09, 0.11), frame_col, 4, 3))
		var ic := TextureRect.new()
		ic.texture = icon
		ic.custom_minimum_size = Vector2(icon_px, icon_px)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		frame.add_child(ic)
		head.add_child(frame)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", 2)
	var tl: Label = hud._label(title, title_fs, title_col)
	tl.clip_text = true
	tl.tooltip_text = title
	names.add_child(tl)
	var sl: Label = hud._label(subtitle, sub_fs, sub_col)
	sl.clip_text = true
	sl.visible = not subtitle.is_empty()
	names.add_child(sl)
	head.add_child(names)
	header_box.add_child(head)
	return {"title": tl, "sub": sl, "row": head}

## Barre à largeur flexible (le fond s'étire, le remplissage suit la fraction).
func _flex_bar(height: float) -> Panel:
	var bg := Panel.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.custom_minimum_size = Vector2(40, height)
	bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.055, 0.065, 0.95)
	sb.border_color = Color(0.25, 0.24, 0.22, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	bg.add_theme_stylebox_override("panel", sb)
	var fg := Panel.new()
	fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fg.anchor_left = 0.0
	fg.anchor_top = 0.0
	fg.anchor_bottom = 1.0
	fg.offset_left = 1
	fg.offset_top = 1
	fg.offset_bottom = -1
	fg.offset_right = -1
	var fsb := StyleBoxFlat.new()
	fsb.set_corner_radius_all(1)
	fg.add_theme_stylebox_override("panel", fsb)
	bg.add_child(fg)
	return bg

func _set_flex(bar: Panel, frac: float, col: Color) -> void:
	var fg: Panel = bar.get_child(0)
	fg.anchor_right = clampf(frac, 0.0, 1.0)
	(fg.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = col

func _need_color(v: float, base: Color) -> Color:
	if v < CRIT_LEVEL:
		return HudStyle.C_BAD
	if v < LOW_LEVEL:
		return HudStyle.C_WARN
	return base

## Barre statique (compat. API : `hud._bar`, utilisée par l'inspecteur de tuile et l'animal).
func _bar(title: String, value: float, col: Color, text := "") -> void:
	_bar_into(hud.inspect_content, title, value, col, text)

func _bar_into(parent: Control, title: String, value: float, col: Color, text := "") -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var tl: Label = hud._label(title, HudStyle.FS_BODY, HUD.C_MUTED)
	tl.custom_minimum_size = Vector2(66, 0)
	hb.add_child(tl)
	var bar := _flex_bar(10)
	_set_flex(bar, clampf(value, 0, 100) / 100.0, col)
	hb.add_child(bar)
	var l: Label = hud._label(text if not text.is_empty() else "%d" % roundi(value), HudStyle.FS_BODY, HUD.C_TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.custom_minimum_size = Vector2(30, 0)
	hb.add_child(l)
	parent.add_child(hb)

## Barre de besoin « vivante » : couleur d'alerte (orange < 40, rouge < 25 + « ! »), mise à jour
## par `_live` sans reconstruction. `big` = besoin principal (police et barre plus grandes).
func _need_bar(parent: Control, title: String, getter: Callable, base: Color, big := true) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	var fs := HudStyle.FS_BODY if big else HudStyle.FS_SMALL
	var tl: Label = hud._label(title, fs, HUD.C_TEXT if big else HUD.C_MUTED)
	tl.custom_minimum_size = Vector2(70, 0)
	hb.add_child(tl)
	var bar := _flex_bar(11 if big else 7)
	hb.add_child(bar)
	var vl: Label = hud._label("", fs, HUD.C_TEXT)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vl.custom_minimum_size = Vector2(24, 0)
	hb.add_child(vl)
	var wl: Label = hud._label("!", fs, HudStyle.C_BAD)
	wl.custom_minimum_size = Vector2(8, 0)   # le « ! » ne doit pas être rogné au bord droit
	wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hb.add_child(wl)
	parent.add_child(hb)
	var upd := func():
		var v: float = getter.call()
		var col: Color = _need_color(v, base)
		_set_flex(bar, v / 100.0, col)
		vl.text = "%d" % roundi(v)
		vl.add_theme_color_override("font_color", HudStyle.C_BAD if v < CRIT_LEVEL else HUD.C_TEXT)
		tl.add_theme_color_override("font_color", HudStyle.C_BAD if v < CRIT_LEVEL \
				else (HUD.C_TEXT if big else HUD.C_MUTED))
		wl.modulate.a = 1.0 if v < CRIT_LEVEL else 0.0   # emplacement toujours réservé : colonnes alignées
	upd.call()
	_live.append(upd)

func _icon(tex: Texture2D, px: float) -> TextureRect:
	var ic := TextureRect.new()
	ic.texture = tex
	ic.custom_minimum_size = Vector2(px, px)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return ic

func _note(text: String, col: Color = HUD.C_MUTED, fs := HudStyle.FS_SMALL) -> Label:
	var l: Label = hud._label(text, fs, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(250, 0)
	return l

func _add(c: Control) -> void:
	hud.inspect_content.add_child(c)

func _small_btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
	b.add_theme_color_override("font_color", HUD.C_TEXT)
	b.set_meta("pad_x", 6)
	b.set_meta("pad_y", 2)
	hud._apply_button_styles(b, false)
	b.pressed.connect(cb)
	return b


# ================================================================ colon

func _task_text(p: Pawn) -> String:
	if not p.break_id.is_empty():
		return "Crise : %s !" % Defs.MENTAL_BREAKS[p.break_id].name
	if p.drafted and p.job.is_empty():
		return "Mobilisé — en attente d'ordres"
	return TASKS.get(p.job.get("kind", ""), "Inactif")

func _task_color(p: Pawn) -> Color:
	if not p.break_id.is_empty():
		return HudStyle.C_BAD
	if p.drafted:
		return HudStyle.C_PAUSE
	return C_TASK

func _mood_color(p: Pawn) -> Color:
	if p.mood < p.break_threshold():
		return HudStyle.C_BAD
	if p.mood < 40.0:
		return HudStyle.C_WARN
	if p.mood >= 60.0:
		return HudStyle.C_OK
	return Color(0.82, 0.78, 0.30)

func _mood_word(p: Pawn) -> String:
	if p.mood < p.break_threshold():
		return "Au bord de la crise"
	if p.mood < 40.0:
		return "Mauvaise"
	if p.mood < 60.0:
		return "Moyenne"
	if p.mood < 80.0:
		return "Bonne"
	return "Excellente"

## Les `n` pensées qui pèsent le plus sur l'humeur : [[id, valeur], …] triées par |valeur|.
func top_thoughts(p: Pawn, n: int) -> Array:
	var arr: Array = []
	for t in p.thoughts:
		if Defs.THOUGHTS.has(t):
			arr.append([t, int(Defs.THOUGHTS[t].mood)])
	arr.sort_custom(func(a, b): return absi(a[1]) > absi(b[1]))
	return arr.slice(0, n)

func _crit_needs(p: Pawn) -> PackedStringArray:
	var out := PackedStringArray()
	for e in [["Faim", p.needs.food], ["Repos", p.needs.rest], ["Joie", p.needs.get("joy", 75.0)]]:
		if float(e[1]) < CRIT_LEVEL:
			out.append(e[0])
	if p.hp < CRIT_LEVEL:
		out.append("Santé")
	return out

func _inspect_pawn(p: Pawn) -> void:
	_built_pawn = p
	_sig = _pawn_sig(p)
	var h := set_header(TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style(), p.appearance()),
			p.pname, _task_text(p), HUD.C_GOLD, _task_color(p), HudStyle.FS_HEADER, HudStyle.FS_LABEL, 46,
			HUD.C_GOLD)
	var task_lbl: Label = h.sub
	task_lbl.visible = true
	_live.append(func():
		task_lbl.text = _task_text(p)
		task_lbl.add_theme_color_override("font_color", _task_color(p)))
	if Game.selected_pawns.size() > 1:
		header_box.add_child(hud._label("Escouade : %d colons (Maj+Clic)" % Game.selected_pawns.size(),
				HudStyle.FS_SMALL, HUD.C_GOLD))
	_build_mood_card(p)
	_build_tab_bar()
	for t in TABS:
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 4)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page.visible = false
		_add(page)
		_tab_pages[t[0]] = page
	_page_needs(p, _tab_pages["needs"])
	_page_health(p, _tab_pages["health"])
	_page_gear(p, _tab_pages["gear"])
	_page_social(p, _tab_pages["social"])
	_page_char(p, _tab_pages["char"])
	_show_tab(_tab if _tab_pages.has(_tab) else "needs")

## Carte d'humeur : valeur, jauge, descriptif et les 3 pensées les plus influentes.
func _build_mood_card(p: Pawn) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", HUD.style_panel(C_CARD_BG, HUD.C_BORDER, 4, 6))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	card.add_child(v)
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 8)
	var name_l: Label = hud._label("Humeur", HudStyle.FS_LABEL, HUD.C_TEXT)
	r.add_child(name_l)
	var bar := _flex_bar(14)
	r.add_child(bar)
	var val_l: Label = hud._label("", HudStyle.FS_HEADER, HUD.C_TEXT)
	val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_l.custom_minimum_size = Vector2(32, 0)
	r.add_child(val_l)
	v.add_child(r)
	var word_l: Label = hud._label("", HudStyle.FS_BODY, HUD.C_TEXT)
	word_l.clip_text = true
	v.add_child(word_l)
	var th_labels: Array[Label] = []
	for i in 3:
		var tl: Label = hud._label("", HudStyle.FS_SMALL, HUD.C_TEXT)
		tl.clip_text = true
		v.add_child(tl)
		th_labels.append(tl)
	var crit_l: Label = hud._label("", HudStyle.FS_SMALL, HudStyle.C_BAD)
	crit_l.clip_text = true
	v.add_child(crit_l)
	header_box.add_child(card)
	var upd := func():
		var col := _mood_color(p)
		_set_flex(bar, p.mood / 100.0, col)
		val_l.text = "%d" % roundi(p.mood)
		val_l.add_theme_color_override("font_color", col)
		word_l.text = "%s · crise sous %d" % [_mood_word(p), roundi(p.break_threshold())]
		word_l.add_theme_color_override("font_color", col)
		var top: Array = top_thoughts(p, 3)
		for i in 3:
			if i < top.size():
				var m: int = top[i][1]
				th_labels[i].text = "%+d  %s" % [m, Defs.THOUGHTS[top[i][0]].name]
				th_labels[i].add_theme_color_override("font_color", C_UP if m >= 0 else C_DOWN)
				th_labels[i].visible = true
			else:
				th_labels[i].visible = false
		var crit: PackedStringArray = _crit_needs(p)
		crit_l.visible = not crit.is_empty()
		crit_l.text = "Besoins critiques : %s" % ", ".join(crit)
	upd.call()
	_live.append(upd)

func _build_tab_bar() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 2)
	for t in TABS:
		var id: String = t[0]
		var b := Button.new()
		b.text = t[1]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
		b.add_theme_color_override("font_color", HUD.C_TEXT)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.set_meta("pad_x", 3)
		b.set_meta("pad_y", 4)
		hud._apply_button_styles(b, false)
		b.pressed.connect(func():
			_show_tab(id)
			scroll.scroll_vertical = 0)
		bar.add_child(b)
		_tab_btns[id] = b
	header_box.add_child(bar)

## Affiche un onglet (les autres restent dans l'arbre, simplement masqués) et le mémorise.
func _show_tab(id: String) -> void:
	_tab = id
	for k in _tab_pages:
		(_tab_pages[k] as Control).visible = k == id
	for k in _tab_btns:
		var b: Button = _tab_btns[k]
		hud._apply_button_styles(b, k == id)
		b.add_theme_color_override("font_color", HUD.C_GOLD if k == id else HUD.C_TEXT)

func current_tab() -> String:
	return _tab

func select_tab(id: String) -> void:
	if _tab_pages.has(id):
		_show_tab(id)
	else:
		_tab = id

## Signature des données non « vivantes » : si elle change, l'inspecteur est reconstruit.
func _pawn_sig(p: Pawn) -> String:
	var parts: Array = [p.drafted, p.break_id, Game.selected_pawns.size(), p.weapon_name(), p.ammo_pouch,
			roundi(p.health.mobility_factor() * 100.0), roundi(p.health.manipulation_factor() * 100.0),
			roundi(p.health.pain)]
	for s in ["head", "torso", "legs", "belt"]:
		var a: Dictionary = p.apparel.get(s, {})
		parts.append("%s%d" % [a.get("id", ""), int(a.get("hp", 0.0) / 10.0)])
	for hd in p.health.hediffs:
		parts.append("%s%s%d" % [hd.name(), hd.part, roundi(hd.severity)])
	var tk: Array = p.thoughts.keys()
	tk.sort()
	parts.append(",".join(PackedStringArray(tk)))
	var ad: Array = p.addictions.keys()
	ad.sort()
	parts.append(",".join(PackedStringArray(ad)))
	var drugs := 0
	if Game.world != null:
		for did in Defs.DRUGS:
			drugs += Game.world.total_item(did)
		parts.append(Game.world.total_item(Defs.BIONIC_PART))
	parts.append(drugs)
	var sk := 0
	for s in p.skills:
		sk += int(p.skills[s].get("lv", 0)) * 1000 + int(float(p.skills[s].get("xp", 0.0)) / 40.0)
	parts.append(sk)
	if Game.social != null:
		var op := 0.0
		for o in Game.pawns:
			if o != p and not o.dead:
				op += Game.social.opinion(p, o)
		parts.append(roundi(op))
	return str(parts)

# ---------------------------------------------------------------- onglet Besoins

func _page_needs(p: Pawn, page: Control) -> void:
	_need_bar(page, "Faim", func(): return p.needs.food, Color(0.88, 0.56, 0.25))
	_need_bar(page, "Repos", func(): return p.needs.rest, Color(0.36, 0.58, 0.92))
	_need_bar(page, "Joie", func(): return p.needs.get("joy", 75.0), Color(0.82, 0.52, 0.78))
	_need_bar(page, "Santé", func(): return p.hp, Color(0.45, 0.84, 0.42))
	section("ENVIRONNEMENT", page)
	_need_bar(page, "Confort", func(): return p.needs.get("comfort", 70.0), Color(0.62, 0.68, 0.88), false)
	_need_bar(page, "Beauté", func(): return p.needs.get("beauty", 60.0), Color(0.55, 0.82, 0.62), false)
	_need_bar(page, "Extérieur", func(): return p.needs.get("outdoors", 70.0), Color(0.72, 0.80, 0.42), false)
	_need_bar(page, "Espace", func(): return p.needs.get("space", 70.0), Color(0.80, 0.62, 0.44), false)

# ---------------------------------------------------------------- onglet Santé

func _page_health(p: Pawn, page: Control) -> void:
	var mob := roundi(p.health.mobility_factor() * 100.0)
	var man := roundi(p.health.manipulation_factor() * 100.0)
	var cap_txt := "Mobilité %d%% · Manip. %d%%" % [mob, man]
	if p.health.pain > 0.01:
		cap_txt += " · Douleur %d%%" % mini(100, roundi(p.health.pain))
	var cl: Label = hud._label(cap_txt, HudStyle.FS_BODY,
			Color(0.95, 0.55, 0.42) if (mob < 90 or man < 90 or p.health.pain > 0.15) else HUD.C_MUTED)
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cl.custom_minimum_size = Vector2(250, 0)
	page.add_child(cl)
	section("AFFECTIONS", page)
	if p.health.hediffs.is_empty():
		page.add_child(hud._label("Aucune affection.", HudStyle.FS_BODY, HudStyle.C_OK))
	for hd in p.health.hediffs:
		var hl: Label = hud._label("• %s — %s (%d)" % [hd.name(),
				PawnHealth.PART_LABEL.get(hd.part, "?"), roundi(hd.severity)], HudStyle.FS_BODY,
				hd.def().get("c", HUD.C_TEXT))
		hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hl.custom_minimum_size = Vector2(250, 0)
		page.add_child(hl)
	# substances — stock, tolérance, dépendance, bouton « Prendre »
	var has_stock := false
	for drug_id in Defs.DRUGS:
		if Game.world != null and Game.world.total_item(drug_id) > 0:
			has_stock = true
			break
	if has_stock or not p.addictions.is_empty():
		section("SUBSTANCES", page)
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
			var lbl: Label = hud._label(line, HudStyle.FS_SMALL,
					Color(0.95, 0.62, 0.48) if p.addictions.has(did) else HUD.C_MUTED)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.clip_text = true
			lbl.tooltip_text = line
			row.add_child(lbl)
			var take := _small_btn("Prendre", func():
				if Game.take_items_global(did, 1) > 0:
					p.take_drug(did)
					_refresh_inspect())
			take.disabled = stock <= 0
			row.add_child(take)
			page.add_child(row)
	if Game.world != null and Game.world.total_item(Defs.BIONIC_PART) > 0:
		page.add_child(hud._button("Poser prothèse bionique (%d dispo)" % Game.world.total_item(Defs.BIONIC_PART), func():
			Game.install_bionic_on(p)
			_refresh_inspect(), HudStyle.FS_SMALL))

# ---------------------------------------------------------------- onglet Équipement

func _page_gear(p: Pawn, page: Control) -> void:
	section("ARMEMENT", page, false)
	var inv_row := HBoxContainer.new()
	inv_row.add_theme_constant_override("separation", 6)
	if p.has_ranged_weapon():
		inv_row.add_child(_icon(TexGen.item(p.weapon_def().get("item", Defs.WOOD), p.weapon_quality), 22))
		var wname: Label = hud._label(p.weapon_name(), HudStyle.FS_BODY, HUD.C_TEXT)
		wname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wname.clip_text = true
		inv_row.add_child(wname)
		var ammo_id: String = p.weapon_def().get("ammo", "")
		if ammo_id == Defs.AMMO:
			inv_row.add_child(_icon(TexGen.item(Defs.AMMO), 16))
			inv_row.add_child(hud._label(str(p.ammo_pouch), HudStyle.FS_BODY,
					Color(0.95, 0.8, 0.4) if p.ammo_pouch > 0 else Color(0.95, 0.45, 0.38)))
	else:
		inv_row.add_child(hud._label("Poings (mêlée)", HudStyle.FS_BODY, HUD.C_MUTED))
	page.add_child(inv_row)
	if p.has_ranged_weapon():
		page.add_child(_small_btn("Déposer l'arme", func():
			p.unequip_weapon()
			_refresh_inspect()))
	section("VÊTEMENTS & GEAR", page)
	var slot_names := {"head": "Tête", "torso": "Torse", "legs": "Jambes", "belt": "Ceinture"}
	var any := false
	for slot in ["head", "torso", "legs", "belt"]:
		var slot_ref: String = slot
		var a: Dictionary = p.apparel.get(slot, {})
		if a.is_empty() or a.get("hp", 0.0) <= 0.0:
			continue
		any = true
		var ad: Dictionary = Defs.APPAREL.get(a.get("id", ""), {})
		var pct := roundi(a.get("hp", 0.0) / ad.get("hp", 60.0) * 100.0)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var txt := "%s — %s (%d %%)" % [slot_names.get(slot, slot), ad.get("name", str(a.get("id", ""))), pct]
		var lbl: Label = hud._label(txt, HudStyle.FS_BODY, HudStyle.C_WARN if pct < 30 else HUD.C_TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		lbl.tooltip_text = txt
		row.add_child(lbl)
		row.add_child(_small_btn("Retirer", func():
			p.drop_apparel(slot_ref)
			_refresh_inspect()))
		page.add_child(row)
	if not any:
		page.add_child(hud._label("Aucun vêtement porté.", HudStyle.FS_BODY, HUD.C_MUTED))

# ---------------------------------------------------------------- onglet Social

func _page_social(p: Pawn, page: Control) -> void:
	section("SOCIAL", page, false)
	var shown := 0
	if Game.social != null:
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
			var l: Label = hud._label(txt, HudStyle.FS_BODY, C_UP if op >= 0 else C_DOWN)
			l.clip_text = true
			page.add_child(l)
			shown += 1
	if shown == 0:
		page.add_child(hud._label("Aucune relation (pas d'autre colon).", HudStyle.FS_BODY, HUD.C_MUTED))
	section("PENSÉES", page)
	var arr: Array = top_thoughts(p, 99)
	if arr.is_empty():
		page.add_child(hud._label("Aucune pensée notable.", HudStyle.FS_BODY, HUD.C_MUTED))
	for e in arr:
		var l: Label = hud._label("%s (%+d)" % [Defs.THOUGHTS[e[0]].name, e[1]], HudStyle.FS_BODY,
				C_UP if e[1] >= 0 else C_DOWN)
		l.clip_text = true
		page.add_child(l)

# ---------------------------------------------------------------- onglet Caractère

func _page_char(p: Pawn, page: Control) -> void:
	section("HISTOIRE", page, false)
	var bd: Dictionary = Defs.BACKSTORIES.get(p.backstory, {})
	if not bd.is_empty():
		var sym := "♀" if PawnArt.gender_of(p.look, p.pname) == "female" else "♂"
		var bl: Label = hud._label("%s %s — %d ans" % [sym, bd.get("name", "?"), int(p.age)], HudStyle.FS_BODY, HUD.C_TEXT)
		bl.tooltip_text = bd.get("desc", "")
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.custom_minimum_size = Vector2(250, 0)
		page.add_child(bl)
		var desc: String = bd.get("desc", "")
		if not desc.is_empty():
			page.add_child(_note(desc))
	if not p.traits.is_empty():
		section("TRAITS", page)
		var tflow := HFlowContainer.new()
		tflow.add_theme_constant_override("h_separation", 8)
		tflow.add_theme_constant_override("v_separation", 2)
		for t in p.traits:
			var td: Dictionary = Defs.TRAITS.get(t, {})
			var tl: Label = hud._label(td.get("name", t), HudStyle.FS_BODY, Color(0.72, 0.85, 1.0))
			tl.tooltip_text = td.get("desc", "")
			tl.mouse_filter = Control.MOUSE_FILTER_STOP
			tflow.add_child(tl)
		page.add_child(tflow)
	section("COMPÉTENCES", page)
	for sk in Defs.SKILLS:
		var sk_d: Dictionary = p.skills.get(sk, {"lv": 0, "xp": 0.0})
		var lv: int = sk_d.get("lv", 0)
		var xp_need: float = 800.0 + lv * 300.0
		var xp_frac: float = clampf(float(sk_d.get("xp", 0.0)) / xp_need, 0.0, 1.0)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var skl: Label = hud._label(Defs.SKILLS[sk], HudStyle.FS_BODY, HUD.C_TEXT)
		skl.custom_minimum_size = Vector2(92, 0)
		row.add_child(skl)
		var xb := _flex_bar(6)
		_set_flex(xb, xp_frac, Color(0.45, 0.72, 0.95))
		row.add_child(xb)
		var lvv: Label = hud._label(str(lv), HudStyle.FS_BODY, HUD.C_GOLD if lv >= 8 else HUD.C_TEXT)
		lvv.custom_minimum_size = Vector2(20, 0)
		lvv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(lvv)
		var pas: int = p.passion(sk)
		var fl := HBoxContainer.new()
		fl.add_theme_constant_override("separation", 1)
		fl.custom_minimum_size = Vector2(22, 0)
		for i in pas:
			var fic := _icon(TexGen.passion_icon(pas >= 2), 11)
			fic.custom_minimum_size = Vector2(10, 12)
			fic.tooltip_text = "Passion : XP ×1.5 (ou ×2.25 si double)"
			fic.mouse_filter = Control.MOUSE_FILTER_STOP
			fl.add_child(fic)
		row.add_child(fl)
		page.add_child(row)


# ================================================================ animal

func _inspect_animal(a: Animal) -> void:
	var title := a.display_name()
	if not a.aname.is_empty():
		title += " (%s)" % a.def().name
	var status := "Sauvage"
	var scol: Color = HUD.C_MUTED
	if a.manhunter:
		status = "Bête enragée — attaque à vue !"
		scol = HudStyle.C_BAD
	elif a.tamed:
		status = "Apprivoisé"
		if is_instance_valid(a.master) and not a.master.dead:
			status += " · Maître : %s" % a.master.pname.split(" ")[0]
		scol = Color(0.55, 0.85, 0.95)
	if a.baby:
		status += " · Petit"
	set_header(TexGen.animal(a.def_id), title, status, HudStyle.C_BAD if a.manhunter else HUD.C_GOLD, scol)
	_bar("Santé", a.hp / float(a.def().hp) * 100.0, Color(0.75, 0.52, 0.35))
	_bar("Faim", a.food, _need_color(a.food, Color(0.45, 0.72, 0.92)))
	if a.manhunter:
		return
	if a.tamed:
		if a.slaughter_flag:
			_add(_note("Abattage ordonné.", HudStyle.C_WARN, HudStyle.FS_BODY))
		if a.pregnant_until > Game.tick:
			var gd := maxf(0.1, (a.pregnant_until - Game.tick) / float(Defs.TICKS_PER_DAY))
			_add(_note("Gestation : %.1f j avant mise bas" % gd, Color(0.92, 0.78, 0.42), HudStyle.FS_BODY))
		if not a.product_ready.is_empty():
			var pp := []
			for pid in a.product_ready:
				pp.append("%d %s" % [int(a.product_ready[pid]), Defs.ITEMS[pid].name])
			_add(_note("À collecter : %s" % ", ".join(PackedStringArray(pp)), Color(0.60, 0.92, 0.60), HudStyle.FS_BODY))
		var trainable: Array = a.def().get("trainable", [])
		if not trainable.is_empty():
			section("DRESSAGE")
			for act in trainable:
				_bar(Defs.TRAINABLE[act].name, a.train_level(act), Color(0.55, 0.80, 0.96))
	else:
		if a.tame_progress > 0.0 or a.tame_flag:
			_bar("Appriv.", a.tame_progress, Color(0.45, 0.78, 0.95))
		if a.hunt_flag:
			_add(_note("Chasse ordonnée.", HudStyle.C_WARN, HudStyle.FS_BODY))
		if a.tame_flag:
			_add(_note("Apprivoisement ordonné.", HudStyle.C_INFO, HudStyle.FS_BODY))


# ================================================================ raider / caravane / visiteur

func _inspect_raider(r: Raider) -> void:
	var title := r.pname if r.mech else ("Pillard" if not (r.surrendered or r.prisoner) else ("Prisonnier" if r.prisoner else "Pillard rendu"))
	if r.friendly:
		title = "Renfort allié"
	elif not r.mech and not r.prisoner and not r.surrendered and r.role != "melee":
		title += " (%s)" % Defs.RAID_TYPES.get(r.role, {}).get("name", r.role)
	var sub := ""
	if not r.weapon.is_empty() and Defs.WEAPONS.has(r.weapon):
		sub = "Arme : %s" % Defs.WEAPONS[r.weapon].name
	var tex: Texture2D = TexGen.mechanoid(r.mech_type) if r.mech else TexGen.pawn(r.shirt, r.skin, r.hair, r.hair_style, true, r.appearance())
	set_header(tex, title, sub, Color(0.96, 0.45, 0.38) if not r.prisoner else Color(0.62, 0.78, 1.0))
	_bar("Santé", r.hp / r.max_hp() * 100.0, Color(0.88, 0.30, 0.25))
	if r.role == "sappers" and r.explosives > 0:
		_add(_note("Explosifs : %d charge(s)" % r.explosives, Color(0.96, 0.68, 0.30), HudStyle.FS_BODY))
	if r.role == "siege" and r.siege_until > Game.tick:
		_add(_note("Bombardement au mortier en cours !", Color(0.96, 0.48, 0.28), HudStyle.FS_BODY))
	if r.friendly:
		var days_left: float = maxf(0.0, (r.leave_at - Game.tick) / float(Defs.TICKS_PER_DAY))
		_add(_note("Combat pour la colonie — repart dans %.1f j" % days_left, Color(0.55, 0.75, 0.95), HudStyle.FS_BODY))
	if r.prisoner:
		_bar("Faim", r.food, _need_color(r.food, Color(0.45, 0.72, 0.92)))
		section("CAPTIVITÉ")
		var info := "Repas reçus : %d — chance de recrutement : %d %%"
		var chance := 0.30 + 0.10 * mini(r.feedings, 3) + (0.15 if r.food > 60.0 else 0.0)
		_add(_note(info % [r.feedings, roundi(chance * 100.0)]))
		var raider_ref: Raider = r
		var btns := HFlowContainer.new()
		btns.add_theme_constant_override("h_separation", 5)
		btns.add_theme_constant_override("v_separation", 4)
		btns.add_child(hud._button("Recruter", func():
			if not Game.recruit_prisoner(raider_ref):
				hud.show_toast("Refuse pour l'instant… (une tentative toutes les 5 h)")
			_refresh_inspect(), HudStyle.FS_SMALL))
		btns.add_child(hud._button("Rançon (+75)", func():
			Game.ransom_prisoner(raider_ref)
			Game.deselect(), HudStyle.FS_SMALL))
		btns.add_child(hud._button("Libérer", func():
			Game.release_prisoner(raider_ref)
			Game.deselect()
			hud.show_toast("Le prisonnier a été libéré, il s'en va."), HudStyle.FS_SMALL))
		btns.add_child(hud._button("Exécuter", func():
			Game.execute_prisoner(raider_ref)
			Game.deselect(), HudStyle.FS_SMALL))
		var car := Game.trading_caravan()
		if car != null:
			btns.add_child(hud._button("Vendre à caravane", func():
				Game.sell_prisoner_to_caravan(car, raider_ref)
				Game.deselect(), HudStyle.FS_SMALL))
		_add(btns)
	elif r.surrendered:
		_add(_note("S'est rendu — capturable.", Color(0.9, 0.88, 0.8), HudStyle.FS_BODY))
		var has_bed := false
		for idx in Game.world.bcat("prison"):   # index des lits de prison (entrées périmées possibles)
			var b: Building = Game.world.buildings.get(idx)
			if b != null and not b.blueprint and b.def().get("prison", false):
				has_bed = true
				break
		if has_bed:
			_add(_note("Un colon viendra le mener au lit de prison (Manutention).", Color(0.55, 0.90, 0.55)))
		else:
			_add(_note("Construisez un Lit de prison (Architecte → Mobilier) pour le capturer.", Color(0.95, 0.75, 0.4)))
	elif r.fleeing:
		_add(_note("Fuit le combat !", Color(1.0, 0.72, 0.42), HudStyle.FS_BODY))

func _inspect_caravan(cv: Caravan) -> void:
	var tex := TexGen.pawn(cv.shirt, Color.from_hsv(0.07, 0.4, 0.6), Color(0.2, 0.16, 0.1), 1, false)
	var state := "Plie bagage"
	if cv.is_trading():
		state = "En séance d'échange"
	elif cv.state == "arrive":
		state = "Approche de la colonie"
	set_header(tex, "Caravane — %s" % Defs.FACTIONS[cv.faction].name, state)
	if cv.is_trading():
		var left: float = maxf(0.0, (cv.trade_until - Game.tick) / float(Defs.TICKS_PER_DAY))
		_add(_note("Repart dans %.1f jour(s)." % left, HUD.C_MUTED, HudStyle.FS_BODY))
		_add(hud._button("Commercer", func():
			hud.open_trade(cv), HudStyle.FS_BODY))
	elif cv.state == "arrive":
		_add(_note("La caravane approche de la colonie…", HUD.C_MUTED, HudStyle.FS_BODY))
	else:
		_add(_note("La caravane plie bagage.", HUD.C_MUTED, HudStyle.FS_BODY))

func _inspect_visitor(vis: Visitor) -> void:
	set_header(TexGen.pawn(vis.shirt, vis.skin, vis.hair, vis.hair_style, false, vis.appearance()),
			"Visiteur — %s" % vis.pname.split(" ")[0], "De passage")
	_bar("Faim", vis.food, _need_color(vis.food, Color(0.45, 0.72, 0.92)))
	_add(_note("Un manœuvre l'apportera à manger s'il a faim.", HUD.C_MUTED, HudStyle.FS_BODY))
