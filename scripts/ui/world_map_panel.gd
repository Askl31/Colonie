class_name WorldMapPanel
extends Control
## Carte du monde plein écran (vague 4) : sites cliquables, caravanes en
## transit, fondation d'avant-postes. Ouverture via l'onglet « Monde » ou M.

signal closed

const C_BG := Color(0.075, 0.085, 0.10, 0.98)
const C_CARD := Color(0.145, 0.158, 0.180, 0.98)
const C_BORDER := Color(0.40, 0.37, 0.31, 0.95)
const C_GOLD := Color(0.92, 0.76, 0.34, 1.0)
const C_TEXT := Color(0.94, 0.91, 0.86)
const C_MUTED := Color(0.66, 0.64, 0.59)

var _selected_id := -1
var _saved_speed := 1
var _compose_pawns := {}      # pawn -> CheckBox
var _blink := 0.0

var info_box: VBoxContainer
var title_label: Label
var site_buttons := {}        # site_id -> {button, site}

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)
	visibility_changed.connect(_on_visibility)
	_build_ui()

func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.025, 0.035, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var root := PanelContainer.new()
	root.add_theme_stylebox_override("panel", HUD.style_panel(C_BG, C_GOLD, 7, 12))
	root.set_anchors_preset(Control.PRESET_CENTER)
	root.offset_left = -520
	root.offset_right = 520
	root.offset_top = -300
	root.offset_bottom = 300
	add_child(root)

	var main_h := HBoxContainer.new()
	main_h.add_theme_constant_override("separation", 12)
	root.add_child(main_h)

	# ---- colonne gauche : la carte
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	title_label = _lbl("", 15, C_GOLD)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title_label)
	var close_b := _btn("Fermer (M)", func():
		close())
	hdr.add_child(close_b)
	left.add_child(hdr)
	left.add_child(_div())

	var map_holder := PanelContainer.new()
	map_holder.custom_minimum_size = Vector2(640, 520)
	map_holder.add_theme_stylebox_override("panel",
		HUD.style_panel(Color(0.10, 0.115, 0.135), C_BORDER, 6, 0))
	var map_ctrl := Control.new()
	map_ctrl.custom_minimum_size = Vector2(640, 520)
	map_ctrl.gui_input.connect(_on_map_input)
	map_ctrl.draw.connect(_draw_map.bind(map_ctrl))
	map_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	map_holder.add_child(map_ctrl)
	_map_ctrl = map_ctrl
	left.add_child(map_holder)
	left.add_child(_lbl("Cliquez un site pour l'inspecter. Caravanes : jusqu'à 3 colons, "
		+ "voyage aller-retour simulé.", 11, C_MUTED))
	main_h.add_child(left)

	# ---- colonne droite : inspection & actions
	info_box = VBoxContainer.new()
	info_box.custom_minimum_size = Vector2(320, 0)
	info_box.add_theme_constant_override("separation", 8)
	main_h.add_child(info_box)

## Seule animation : pulsation des sites. Redraw uniquement si la carte est
## visible, à ~20 Hz ; panneau fermé, le process est coupé (aucun redraw).
var redraw_count := 0
var _redraw_acc := 0.0

func _ready() -> void:
	set_process(false)   # _process s'active tout seul à l'entrée dans l'arbre

func _on_visibility() -> void:
	set_process(is_visible_in_tree())
	if is_visible_in_tree() and _map_ctrl != null:
		redraw_count += 1
		_map_ctrl.queue_redraw()

func _process(delta: float) -> void:
	_blink = fmod(_blink + delta, 1.0)
	_redraw_acc += delta
	if _redraw_acc >= 0.05 and _map_ctrl != null:
		_redraw_acc = 0.0
		redraw_count += 1
		_map_ctrl.queue_redraw()

var _map_ctrl: Control = null

# ---------------------------------------------------------------- ouverture

func open() -> void:
	if not visible:
		_saved_speed = Game.speed
		if Game.speed > 0:
			Game.set_speed(0)
	visible = true
	title_label.text = "CARTE DU MONDE — %s" % Defs.BIOMES.get(Game.biome,
		{}).get("name", "?")
	_refresh()

func close() -> void:
	if not visible:
		return
	visible = false
	if Game.speed == 0 and _saved_speed > 0:
		Game.set_speed(_saved_speed)
	closed.emit()

func is_open() -> bool:
	return visible

func toggle() -> void:
	if visible:
		close()
	else:
		open()

func _refresh() -> void:
	if _selected_id != -1 and Game.world_map.site_by_id(_selected_id).is_empty():
		_selected_id = -1
	_rebuild_info()

# ---------------------------------------------------------------- interactions

func _on_map_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	var e := event as InputEventMouseButton
	if e.button_index != MOUSE_BUTTON_LEFT:
		return
	var ctrl := _map_ctrl
	var local: Vector2 = e.position
	# la zone utile dépend du placement du control dans son parent
	var area := _usable_area(ctrl)
	var best := -1
	var best_d := 26.0
	for s in Game.world_map.sites:
		var sp := area.position + (s.pos as Vector2) * area.size
		var d: float = sp.distance_to(local)
		if d < best_d:
			best_d = d
			best = s.id
	_selected_id = best
	_rebuild_info()

func _usable_area(ctrl: Control) -> Rect2:
	## Zone de dessin de la carte (marge de 20 px, carrée).
	var ctrl_size := ctrl.size
	var side := minf(ctrl_size.x, ctrl_size.y) - 40.0
	return Rect2(Vector2((ctrl_size.x - side) * 0.5, (ctrl_size.y - side) * 0.5),
		Vector2(side, side))

func site_screen_pos(s: Dictionary) -> Vector2:
	var area := _usable_area(_map_ctrl)
	return area.position + (s.pos as Vector2) * area.size

# ---------------------------------------------------------------- panneau info

func _rebuild_info() -> void:
	for c in info_box.get_children():
		c.queue_free()
	var wm := Game.world_map
	if _selected_id == -1:
		info_box.add_child(_lbl("AUCUN SITE SÉLECTIONNÉ", 13, C_GOLD))
		info_box.add_child(_div())
		info_box.add_child(_lbl("Choisissez un lieu sur la carte.\n\n"
			+ "• Villages : missions commerciales\n"
			+ "• Ruines : fouilles fructueuses (et piégées)\n"
			+ "• Camps de bandits : à raser — quêtes !\n"
			+ "• Avant-postes : rente d'argent quotidienne", 12, C_TEXT))
		_rebuild_caravan_list()
		return
	var site := wm.site_by_id(_selected_id)
	if site.is_empty():
		_selected_id = -1
		_rebuild_info()
		return
	var kind_txt: String = {"home": "Colonie", "settlement": "Village allié",
		"camp": "Camp de bandits", "ruin": "Ruines anciennes",
		"mine": "Gisement minier", "outpost": "Avant-poste"}.get(site.kind, "?")
	info_box.add_child(_lbl(site.name.to_upper(), 14, C_GOLD))
	info_box.add_child(_lbl(kind_txt, 12, C_MUTED))
	info_box.add_child(_div())
	var days: int = wm.travel_days(site.id)
	info_box.add_child(_lbl("Distance : %d jour%s de route" % [days, "s" if days > 1 else ""], 12, C_TEXT))
	match site.kind:
		"home":
			info_box.add_child(_lbl("Le cœur de votre colonie. Les caravanes y reviennent avec leur butin.", 12, C_TEXT))
		"settlement":
			var fid: String = site.faction
			info_box.add_child(_lbl("Faction : %s (goodwill %d)" % [
				Defs.FACTIONS[fid].name, int(Game.factions.get_goodwill(fid))], 12, C_TEXT))
			info_box.add_child(_lbl("Une mission commerciale y échange vos marchandises : profit en argent et goodwill.", 12, C_TEXT))
		"camp":
			info_box.add_child(_lbl("Menace : %d" % site.threat, 12, Color(0.95, 0.55, 0.4)))
			if site.cleared:
				info_box.add_child(_lbl("Camp rasé.", 12, Color(0.55, 0.85, 0.5)))
			else:
				info_box.add_child(_lbl("Une caravane armée peut le raser : butin, goodwill et quêtes.", 12, C_TEXT))
		"ruin":
			info_box.add_child(_lbl("Des reliques à fouiller. Un piège ancien blesse parfois un fouilleur.", 12, C_TEXT))
			if site.cleared:
				info_box.add_child(_lbl("Déjà fouillée.", 12, Color(0.55, 0.85, 0.5)))
		"mine":
			info_box.add_child(_lbl("Un gisement repéré par le scanner longue portée : minerais rares (composants, or, jade, plasteel, uranium).", 12, C_TEXT))
			if site.cleared:
				info_box.add_child(_lbl("Gisement épuisé.", 12, Color(0.55, 0.85, 0.5)))
		"outpost":
			info_box.add_child(_lbl("Rapporte %d argent par jour (versement quotidien)." % WorldMapSystem.OUTPOST_INCOME, 12, C_TEXT))
	# ---- actions
	if site.kind != "home":
		info_box.add_child(_div())
		if wm.caravan_to(site.id):
			info_box.add_child(_lbl("Une caravane est déjà en route vers ce site.", 12, C_MUTED))
		else:
			_build_compose(site)
		if site.kind in ["ruin", "camp"] and site.cleared and site.kind != "outpost":
			var cost := "Coût : %d argent, %d bois, %d pierre" % [
				WorldMapSystem.OUTPOST_COST_SILVER, WorldMapSystem.OUTPOST_COST_WOOD,
				WorldMapSystem.OUTPOST_COST_STONE]
			var b_out := _btn("Fonder un avant-poste", func():
				if Game.world_map.found_outpost(_selected_id):
					_rebuild_info())
			b_out.tooltip_text = cost
			info_box.add_child(b_out)
	_rebuild_caravan_list()

func _build_compose(site: Dictionary) -> void:
	## Sélection des membres de la caravane (jusqu'à 3, non mobilisés).
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", HUD.style_panel(C_CARD, C_BORDER, 4, 6))
	card.add_child(box)
	var available: Array = []
	for p in Game.pawns:
		if not p.dead and not p.drafted:
			available.append(p)
	_compose_pawns.clear()
	if available.is_empty():
		box.add_child(_lbl("Aucun colon disponible (mobilisés exclus).", 11, C_MUTED))
	else:
		box.add_child(_lbl("MEMBRES DE LA CARAVANE", 11, C_GOLD))
		for p in available:
			var cb := CheckBox.new()
			cb.text = "%s — %s" % [p.pname.split(" ")[0],
				("Mêlée %d · Tir %d" % [p.skill_lv(Defs.SK_MELEE), p.skill_lv(Defs.SK_SHOOT)])]
			cb.button_pressed = _compose_pawns.size() < 2
			cb.add_theme_font_size_override("font_size", 11)
			cb.add_theme_color_override("font_color", C_TEXT)
			_compose_pawns[p] = cb
			box.add_child(cb)
	_build_pack_animals(box)   # vague 15 : bêtes de somme
	var go := _btn("Envoyer la caravane", func():
		var members := []
		for p in _compose_pawns:
			var cb: CheckBox = _compose_pawns[p]
			if cb.button_pressed and not p.dead:
				members.append(p)
		var beasts := []
		for a in _compose_animals:
			var cb2: CheckBox = _compose_animals[a]
			if cb2.button_pressed and not a.dead:
				beasts.append(a)
		if Game.world_map.send_caravan(site.id, members, beasts):
			_rebuild_info())
	go.tooltip_text = "La caravane voyage, agit sur place, puis revient avec le butin.\nProvisions prises dans le stock (1 repas/membre/jour) ; les animaux de bât augmentent la capacité de butin."
	box.add_child(go)
	info_box.add_child(card)

var _compose_animals: Dictionary = {}   # Animal -> CheckBox (vague 15)

func _build_pack_animals(box: VBoxContainer) -> void:
	## Vague 15 : animaux de bât disponibles (apprivoisés, non bébés).
	_compose_animals.clear()
	var beasts: Array = []
	for a in Game.animals:
		if not a.dead and a.tamed and not a.baby and Defs.PACK_ANIMALS.has(a.def_id):
			beasts.append(a)
	if beasts.is_empty():
		return
	box.add_child(_lbl("ANIMAUX DE BÂT", 11, C_GOLD))
	for a in beasts:
		var cb := CheckBox.new()
		var carry: int = int(Defs.ANIMALS[a.def_id].get("carry", 40))
		cb.text = "%s — portage +%d" % [a.aname if not a.aname.is_empty()
			else Defs.ANIMALS[a.def_id].name, carry]
		cb.button_pressed = true
		cb.add_theme_font_size_override("font_size", 11)
		cb.add_theme_color_override("font_color", C_TEXT)
		_compose_animals[a] = cb
		box.add_child(cb)

func _rebuild_caravan_list() -> void:
	var wm := Game.world_map
	if wm.caravans.is_empty():
		return
	info_box.add_child(_div())
	info_box.add_child(_lbl("CARAVANES EN ROUTE", 12, C_GOLD))
	for c in wm.caravans:
		var site := wm.site_by_id(c.site_id)
		var eta_d: float = maxf(0.0, float(c.arrive_tick - Game.tick)) / Defs.TICKS_PER_DAY
		var stage := "en route" if c.state == "travel" else "revient"
		# vague 15 : vivres restants et bêtes de somme
		var beasts: int = (c.get("animals", []) as Array).size()
		var food: int = int(c.get("food_left", 0))
		var txt := "→ %s (%d colon%s, %s — %.1f j%s%s)" % [site.get("name", "?"),
			c.pawn_datas.size(), "s" if c.pawn_datas.size() > 1 else "", stage, eta_d,
			" · %d vivres" % food if food > 0 else " · affamés",
			" · %d bât" % beasts if beasts > 0 else ""]
		info_box.add_child(_lbl(txt, 11, C_TEXT))

# ---------------------------------------------------------------- dessin de la carte

func _draw_map(c: Control) -> void:
	var wm := Game.world_map
	if wm == null or wm.sites.is_empty():
		return
	var area := _usable_area(c)
	# fond « océan » + continents doux
	c.draw_rect(Rect2(area.position - Vector2(12, 12), area.size + Vector2(24, 24)),
		Color(0.09, 0.13, 0.20), true)
	var side: float = area.size.x
	for i in 5:
		var blob_center := area.position + Vector2(
			(0.18 + 0.16 * i) * side * (1.0 if i % 2 == 0 else 1.7) - 0.1 * side,
			(0.2 + 0.15 * ((i * 7) % 5)) * side)
		var blob_r := side * (0.10 + 0.05 * ((i * 3) % 4))
		c.draw_circle(blob_center, blob_r, Color(0.16, 0.21, 0.16, 0.55))
	# méridiens discrets
	for i in range(1, 4):
		var x := area.position.x + area.size.x * i / 4.0
		c.draw_line(Vector2(x, area.position.y), Vector2(x, area.position.y + area.size.y),
			Color(1, 1, 1, 0.04), 1.0)
		var y := area.position.y + area.size.y * i / 4.0
		c.draw_line(Vector2(area.position.x, y), Vector2(area.position.x + area.size.x, y),
			Color(1, 1, 1, 0.04), 1.0)
	# vague 15 : routes commerciales entre sites proches (traits discrets)
	for rt in wm.routes:
		var ra := wm.site_by_id(rt.a)
		var rb := wm.site_by_id(rt.b)
		if ra.is_empty() or rb.is_empty():
			continue
		c.draw_line(site_screen_pos(ra), site_screen_pos(rb),
			Color(0.85, 0.78, 0.6, 0.16), 2.0)
	# vague 15 : landmarks (lac, col, bosquet — bonus de foraging à proximité)
	for lm in wm.landmarks:
		var lp := site_screen_pos(lm)
		var lcol := Color(0.5, 0.7, 0.85, 0.5)
		match lm.get("kind", ""):
			"col":
				lcol = Color(0.75, 0.75, 0.7, 0.45)
			"bosquet":
				lcol = Color(0.4, 0.68, 0.4, 0.5)
		c.draw_circle(lp, 7.0, lcol)
		c.draw_arc(lp, 7.0, 0, TAU, 20, lcol.lightened(0.3), 1.0)
	# routes des caravanes en transit
	for car in wm.caravans:
		var site := wm.site_by_id(car.site_id)
		if site.is_empty():
			continue
		var from := site_screen_pos({"pos": wm.home})
		var to := site_screen_pos(site)
		var done := 0.0
		if car.state == "travel":
			done = 0.5 * (1.0 - clampf(float(car.arrive_tick - Game.tick) / maxf(1.0, float(car.days * Defs.TICKS_PER_DAY)), 0.0, 1.0))
		else:
			done = 0.5 + 0.5 * (1.0 - clampf(float(car.arrive_tick - Game.tick) / maxf(1.0, float(car.days * Defs.TICKS_PER_DAY)), 0.0, 1.0))
		c.draw_line(from, to, Color(0.92, 0.76, 0.34, 0.35), 1.6)
		var dot := from.lerp(to, done)
		var pulse := 0.7 + 0.3 * sin(_blink * TAU)
		c.draw_circle(dot, 5.5, Color(0.92, 0.76, 0.34, 0.9 * pulse))
		c.draw_circle(dot, 2.6, Color(0.25, 0.2, 0.08))
	# sites
	for s in wm.sites:
		var sp := site_screen_pos(s)
		var col := Color(0.6, 0.62, 0.66)
		var r := 8.0
		match s.kind:
			"home":
				col = C_GOLD
				r = 11.0
			"settlement":
				col = Color(0.45, 0.72, 0.42)
			"camp":
				col = Color(0.88, 0.32, 0.26)
			"ruin":
				col = Color(0.72, 0.66, 0.52)
			"mine":
				col = Color(0.78, 0.58, 0.32)
			"outpost":
				col = Color(0.45, 0.62, 0.9)
		if s.cleared:
			col = col.darkened(0.35)
		var sel: bool = s.id == _selected_id
		c.draw_circle(sp, r + 5.0, Color(0.05, 0.06, 0.08, 0.75))
		c.draw_circle(sp, r, col)
		c.draw_arc(sp, r, 0, TAU, 28, col.lightened(0.25), 1.4)
		if sel:
			var pr := r + 4.0 + 2.5 * sin(_blink * TAU)
			c.draw_arc(sp, pr, 0, TAU, 28, C_GOLD, 2.0)
		# maison / drapeau
		if s.kind == "home":
			c.draw_circle(sp, r - 3.5, Color(0.2, 0.15, 0.05))
		elif s.kind == "camp" and not s.cleared:
			c.draw_circle(sp, r - 3.0, Color(0.3, 0.06, 0.05))
		# étiquette
		var font := ThemeDB.fallback_font
		var label: String = s.name
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var lp := sp + Vector2(-tw * 0.5, r + 13.0)
		c.draw_string_outline(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3,
			Color(0.04, 0.045, 0.05, 0.95))
		var lcol := C_GOLD if sel else Color(0.9, 0.88, 0.82)
		c.draw_string(font, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, lcol)

# ---------------------------------------------------------------- helpers

func _lbl(text: String, fs := 12, col := C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l

func _div() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 1)
	r.color = Color(0.45, 0.42, 0.36, 0.4)
	return r

func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", HUD.style_button(Color(0.20, 0.22, 0.25), C_BORDER, 10, 5))
	b.add_theme_stylebox_override("hover", HUD.style_button(Color(0.30, 0.32, 0.36), C_GOLD, 10, 5))
	b.add_theme_stylebox_override("pressed", HUD.style_button(Color(0.25, 0.23, 0.15), C_GOLD, 10, 5))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b
