class_name HudArchitect
extends RefCounted
## Menu Architecte, Zones et Ordres.
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD


const PANEL_W := 660.0
const LIST_MIN_H := 110.0          # hauteur mini de la liste (catégorie pauvre)
const LIST_MAX_H := 300.0          # hauteur maxi de la liste (au-delà : défilement)
const INSPECT_RIGHT := 332.0   # bord droit de l'inspecteur + marge : l'Architecte s'affiche à sa droite
const C_MISSING := Color(0.95, 0.42, 0.36)
const C_COST_OK := Color(0.84, 0.80, 0.70)

var arch_cat := 0                  # catégorie affichée (index dans Defs.BUILD_MENU)
var _tabs_row: HFlowContainer = null
var _footer: Label = null
var _arch_scroll: ScrollContainer = null
var _inspect_linked := false


func _init(h: HUD) -> void:
	hud = h


func _build_architect_panel() -> void:
	hud.architect_panel = PanelContainer.new()
	hud.architect_panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 5, 10))
	hud.architect_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_place_architect()
	hud.architect_panel.visible = false
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	hud.arch_search = hud._search_box("Filtrer les bâtiments (toutes catégories)…", hud.arch_filter, func(txt: String):
		hud.arch_filter = txt
		_rebuild_architect_menu())
	outer.add_child(hud.arch_search)
	# rangée d'onglets de catégories (hors arch_list : celle-ci ne contient que les cartes)
	_tabs_row = HFlowContainer.new()
	_tabs_row.add_theme_constant_override("h_separation", 4)
	_tabs_row.add_theme_constant_override("v_separation", 4)
	_tabs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_child(_tabs_row)
	var arch_scroll := ScrollContainer.new()
	arch_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	arch_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arch_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arch_scroll.custom_minimum_size = Vector2(PANEL_W - 22.0, LIST_MIN_H)
	_arch_scroll = arch_scroll
	hud.arch_list = VBoxContainer.new()
	hud.arch_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.arch_list.add_theme_constant_override("separation", 8)
	arch_scroll.add_child(hud.arch_list)
	hud.arch_list.minimum_size_changed.connect(_fit_list_height.call_deferred)
	outer.add_child(arch_scroll)
	_footer = hud._hint("")
	_footer.custom_minimum_size = Vector2(PANEL_W - 22.0, 0)
	outer.add_child(_footer)
	hud.architect_panel.add_child(outer)
	hud.ui_root.add_child(hud.architect_panel)
	hud.architect_panel.visibility_changed.connect(func():
		if hud.architect_panel.visible:
			_rebuild_architect_menu())

## Place l'Architecte à droite de l'inspecteur (x >= 332 quand il est affiché), ou contre le bord
## gauche si rien n'est sélectionné. Le bandeau MODE lit offset_right pour se positionner.
func _place_architect() -> void:
	var left := 10.0
	if hud.inspect_panel != null:
		if not _inspect_linked:
			_inspect_linked = true
			hud.inspect_panel.visibility_changed.connect(_place_architect)
		if hud.inspect_panel.visible:
			left = INSPECT_RIGHT
	# bas ancré au-dessus de la barre d'onglets ; la hauteur suit le contenu (voir _fit_list_height)
	var h := hud.architect_panel.get_combined_minimum_size().y
	hud._anchored(hud.architect_panel, 0.0, 1.0, 0.0, 1.0, left, -58 - h, left + PANEL_W, -58)

## Hauteur de la liste = hauteur de son contenu, bornée [LIST_MIN_H, LIST_MAX_H] : plus de vide
## pour les catégories peu fournies, défilement pour les riches.
func _fit_list_height() -> void:
	if _arch_scroll == null or not is_instance_valid(_arch_scroll) or hud.arch_list == null:
		return
	var want := clampf(hud.arch_list.get_combined_minimum_size().y, LIST_MIN_H, LIST_MAX_H)
	if absf(_arch_scroll.custom_minimum_size.y - want) > 0.5:
		_arch_scroll.custom_minimum_size.y = want
		hud.architect_panel.reset_size()
		_place_architect()
		hud._refresh_tool_hint()   # le bandeau MODE suit le bord haut du panneau

## Entrées d'une catégorie : [{kind: "b"|"f", id, name, locked, node}], filtrées par la recherche.
func _category_entries(cat: Dictionary, q: String) -> Array:
	var out: Array = []
	for def_id: String in cat.get("items", []):
		var bd: Dictionary = Defs.BUILDINGS[def_id]
		if not q.is_empty() and bd.name.to_lower().find(q) < 0:
			continue
		var locked: bool = Game.research != null and not Game.research.building_unlocked(def_id)
		out.append({"kind": "b", "id": def_id, "name": bd.name, "locked": locked,
				"node": bd.get("locked_node", "")})
	for fl_id: int in cat.get("floors", []):
		var fdef: Dictionary = Defs.FLOORS[fl_id]
		if not q.is_empty() and fdef.name.to_lower().find(q) < 0:
			continue
		var node_id: String = fdef.get("research", "")
		var locked: bool = Game.research != null and not node_id.is_empty() and not Game.research.is_done(node_id)
		out.append({"kind": "f", "id": fl_id, "name": fdef.name, "locked": locked, "node": node_id})
	# disponibles d'abord, verrouillés (par la recherche) ensuite
	out.sort_custom(func(a, b): return not a.locked and b.locked)
	return out

func _rebuild_architect_menu() -> void:
	if hud.arch_list == null:
		return
	_place_architect()
	for c in hud.arch_list.get_children():
		hud.arch_list.remove_child(c)
		c.queue_free()
	for c in _tabs_row.get_children():
		_tabs_row.remove_child(c)
		c.queue_free()
	var q := hud.arch_filter.strip_edges().to_lower()
	var counts := Game.resource_counts()
	arch_cat = clampi(arch_cat, 0, Defs.BUILD_MENU.size() - 1)
	var shown := 0
	for ci in Defs.BUILD_MENU.size():
		var cat: Dictionary = Defs.BUILD_MENU[ci]
		var entries := _category_entries(cat, q)
		var free_n := 0
		for e in entries:
			if not e.locked:
				free_n += 1
		_tabs_row.add_child(_build_category_tab(ci, cat, entries.size(), free_n, q))
		if not q.is_empty() and entries.is_empty():
			continue
		if q.is_empty() and ci != arch_cat:
			continue
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		if not q.is_empty():
			# recherche : résultats de toutes les catégories, groupés avec leur titre
			var hdr := HBoxContainer.new()
			hdr.add_theme_constant_override("separation", 8)
			hdr.add_child(hud._label(cat.label.to_upper(), HudStyle.FS_SMALL, HUD.C_GOLD))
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
		for e in entries:
			if e.kind == "b":
				items.add_child(_build_item_button(e.id, counts))
			else:
				items.add_child(_build_floor_button(e.id, counts))
			shown += 1
		row.add_child(items)
		hud.arch_list.add_child(row)
	if shown == 0:
		hud.arch_list.add_child(hud._hint("Aucun bâtiment ne correspond à « %s »." % hud.arch_filter.strip_edges()))
	_refresh_footer()
	_fit_list_height.call_deferred()

func _build_category_tab(ci: int, cat: Dictionary, total: int, free_n: int, q: String) -> Button:
	var all_locked := total > 0 and free_n == 0
	var active := q.is_empty() and ci == arch_cat
	var b := Button.new()
	b.text = cat.label if q.is_empty() else "%s (%d)" % [cat.label, total]
	b.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
	b.set_meta("pad_x", 7)
	b.set_meta("pad_y", 4)
	b.add_theme_color_override("font_color", HUD.C_MUTED if (all_locked or (not q.is_empty() and total == 0)) else HUD.C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	if all_locked:
		b.icon = _small_lock()
		b.tooltip_text = "%s : tout est verrouillé (recherche nécessaire)" % cat.label
	else:
		b.tooltip_text = "%s : %d bâtiment%s disponible%s" % [cat.label, free_n,
				"s" if free_n > 1 else "", "s" if free_n > 1 else ""]
	hud._style_tab(b, active)
	b.pressed.connect(func():
		arch_cat = ci
		if not hud.arch_filter.is_empty():
			hud.arch_filter = ""
			if hud.arch_search != null:
				hud.arch_search.text = ""
		_rebuild_architect_menu())
	return b

## Pied de panneau : coût de l'outil sélectionné (et manque éventuel). Les consignes d'usage
## (clic, glisser, annuler) sont dans le bandeau MODE : une seule source.
func _refresh_footer() -> void:
	if _footer == null:
		return
	var t: Dictionary = hud.tool
	var kind: String = t.get("kind", "")
	if kind == "build" or kind == "build_floor":
		var nm := ""
		var cost: Dictionary = {}
		if kind == "build":
			var d: Dictionary = Defs.BUILDINGS[t.def_id]
			nm = d.name
			cost = d.get("cost", {})
		else:
			var fd: Dictionary = Defs.FLOORS[t.floor_id]
			nm = fd.name
			cost = fd.cost
		var counts := Game.resource_counts()
		var miss := _missing_text(cost, counts)
		var parts: Array[String] = []
		for item_id in cost:
			parts.append("%d %s" % [cost[item_id], Defs.ITEMS[item_id].name])
		_footer.text = "%s — coût : %s%s" % [nm, ", ".join(parts) if not parts.is_empty() else "aucun",
				("  ·  manque : " + miss) if not miss.is_empty() else ""]
		_footer.add_theme_color_override("font_color", C_MISSING if not miss.is_empty() else HUD.C_GOLD)
	else:
		_footer.text = "Choisissez un bâtiment pour afficher son coût."
		_footer.add_theme_color_override("font_color", HUD.C_MUTED)

func _missing_text(cost: Dictionary, counts: Dictionary) -> String:
	var parts: Array[String] = []
	for item_id in cost:
		var lack: int = int(cost[item_id]) - int(counts.get(item_id, 0))
		if lack > 0:
			parts.append("%d %s" % [lack, Defs.ITEMS[item_id].name])
	return ", ".join(parts)

func _build_floor_button(floor_id: int, counts: Dictionary) -> Button:
	## Bouton d'outil « sol » : pose un chantier de sol au drag.
	var fdef: Dictionary = Defs.FLOORS[floor_id]
	var is_cur: bool = hud.tool.get("kind", "") == "build_floor" and hud.tool.get("floor_id", -1) == floor_id
	var node_id: String = fdef.get("research", "")
	var locked: bool = Game.research != null and not node_id.is_empty() and not Game.research.is_done(node_id)
	var b := _card(null, fdef.c, fdef.name, fdef.cost, counts, is_cur, "", node_id, locked)
	b.pressed.connect(func():
		if locked:
			_locked_toast(fdef.name, node_id)
			return
		hud._set_tool({"kind": "build_floor", "floor_id": floor_id,
				"hint": "Glisser pour poser un sol (%s)" % fdef.name})
		_rebuild_architect_menu())
	return b

func _build_item_button(def_id: String, counts: Dictionary) -> Button:
	var d: Dictionary = Defs.BUILDINGS[def_id]
	var is_cur: bool = hud.tool.get("kind", "") == "build" and hud.tool.get("def_id", "") == def_id
	var node_id: String = d.get("locked_node", "")
	var locked: bool = Game.research != null and not Game.research.building_unlocked(def_id)
	var extra := ""
	var pw: Dictionary = d.get("power", {})
	if pw.has("produce"):
		extra += "\nProduit : %d W" % pw.produce
		if d.has("fuel_max"):
			extra += " (bois)"
	if pw.has("consume"):
		extra += "\nConsomme : %d W" % pw.consume
	if pw.has("battery"):
		extra += "\nRéserve : %d W·h" % pw.battery
	if pw.has("cable"):
		extra += "\nRelie les bâtiments électriques"
	if d.has("ammo_max"):
		extra += "\nMunitions : %s" % Defs.ITEMS[d.ammo_item].name
	var b := _card(TexGen.building(def_id, false), Color.TRANSPARENT, d.name, d.get("cost", {}),
			counts, is_cur, "PV : %d%s" % [d.hp, extra], node_id, locked)
	var id_ref: String = def_id
	b.pressed.connect(func():
		if locked:
			_locked_toast(d.name, node_id)
			return
		hud._set_tool({"kind": "build", "def_id": id_ref})
		_rebuild_architect_menu())
	return b

func _locked_toast(item_name: String, node_id: String) -> void:
	var rn: String = Defs.RESEARCH_TREE.get(node_id, {}).get("name", node_id)
	hud.show_toast("%s : verrouillé — recherche « %s » requise" % [item_name, rn])

## Carte d'outil : icône (texture ou pastille), nom, coût (ressources manquantes en rouge) ;
## verrouillée par la recherche : grisée, cadenas et nom de la recherche à la place du coût.
func _card(tex: Texture2D, swatch: Color, item_name: String, cost: Dictionary, counts: Dictionary,
		is_cur: bool, extra_tip: String, node_id: String, locked: bool) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	var cost_txt := ""
	for item_id in cost:
		cost_txt += "%d %s  " % [cost[item_id], Defs.ITEMS[item_id].name]
	var tip := "%s\nCoût : %s" % [item_name, cost_txt.trim_suffix("  ")]
	if not extra_tip.is_empty():
		tip += "\n" + extra_tip
	var miss := _missing_text(cost, counts)
	if locked:
		var rn: String = Defs.RESEARCH_TREE.get(node_id, {}).get("name", node_id)
		tip += "\nVerrouillé : recherche « %s » requise" % rn
	elif not miss.is_empty():
		tip += "\nManque : " + miss
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(108, 86)
	b.clip_contents = true
	var bg: Color = HUD.C_CARD_ACT if is_cur else (Color(0.12, 0.13, 0.15, 0.9) if locked else HUD.C_CARD)
	b.add_theme_stylebox_override("normal", HUD.style_button(bg, HUD.C_GOLD if is_cur else HUD.C_BORDER, 4, 4))
	b.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_BORDER_HOVER, 4, 4))
	b.add_theme_stylebox_override("pressed", HUD.style_button(HUD.C_CARD_ACT, HUD.C_GOLD, 4, 4))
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
	if tex != null:
		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = tex
		icon.custom_minimum_size = Vector2(22, 22)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if locked:
			icon.modulate = Color(1, 1, 1, 0.4)
		v.add_child(icon)
	else:
		var sw := ColorRect.new()
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.color = swatch if not locked else swatch.darkened(0.5)
		sw.custom_minimum_size = Vector2(22, 22)
		sw.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(sw)
	var name_l := hud._label(item_name, HudStyle.FS_SMALL, HUD.C_GOLD if is_cur else (HUD.C_MUTED if locked else HUD.C_TEXT))
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # nom complet sur 2 lignes si besoin, jamais rogné
	name_l.custom_minimum_size = Vector2(100, 0)
	v.add_child(name_l)
	var cost_hb := HBoxContainer.new()
	cost_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	cost_hb.add_theme_constant_override("separation", 3)
	if locked:
		var li := TextureRect.new()
		li.mouse_filter = Control.MOUSE_FILTER_IGNORE
		li.texture = TexGen.ui_icon("lock")
		li.custom_minimum_size = Vector2(12, 12)
		li.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		li.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cost_hb.add_child(li)
		cost_hb.add_child(hud._label("Recherche", HudStyle.FS_SMALL, HUD.C_MUTED))
	else:
		for item_id in cost:
			var ci := TextureRect.new()
			ci.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ci.texture = TexGen.item(item_id)
			ci.custom_minimum_size = Vector2(12, 12)
			ci.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ci.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			cost_hb.add_child(ci)
			var short: bool = counts.get(item_id, 0) < int(cost[item_id])
			cost_hb.add_child(hud._label(str(cost[item_id]), HudStyle.FS_SMALL, C_MISSING if short else C_COST_OK))
	v.add_child(cost_hb)
	b.add_child(v)
	return b

# ---------------------------------------------------------------- Zones / Ordres (bas-centre)

func _build_sub_panel() -> void:
	hud.sub_panel = PanelContainer.new()
	hud.sub_panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 5, 10))
	hud._anchored(hud.sub_panel, 0.5, 1.0, 0.5, 1.0, -300, -240, 300, -54)
	hud.sub_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud.sub_panel.visible = false
	hud.sub_content = VBoxContainer.new()
	hud.sub_content.add_theme_constant_override("separation", 8)
	hud.sub_panel.add_child(hud.sub_content)
	hud.ui_root.add_child(hud.sub_panel)

func _build_zones_menu() -> void:
	hud.sub_content.add_child(hud._label("ZONES", HudStyle.FS_BODY, HUD.C_GOLD))
	hud.sub_content.add_child(hud._divider())
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var b1 := hud._tab_button("Zone de stock", "stock", func():
		hud._set_tool({"kind": "zone_stock"})
		hud._rebuild_panels(), HudStyle.FS_BODY)
	b1.custom_minimum_size = Vector2(160, 38)
	hud._apply_button_styles(b1, hud.tool.get("kind", "") == "zone_stock")
	hb.add_child(b1)
	var b_pen := hud._tab_button("Enclos", "pen", func():
		hud._set_tool({"kind": "zone_pen"})
		hud._rebuild_panels(), HudStyle.FS_BODY)
	b_pen.custom_minimum_size = Vector2(130, 38)
	hud._apply_button_styles(b_pen, hud.tool.get("kind", "") == "zone_pen")
	hb.add_child(b_pen)
	var grow_btns: Array = [[Defs.P_RICE, "Zone riz"]]
	if Game.research.plant_unlocked(Defs.P_POTATO_PLANT):
		grow_btns.append([Defs.P_POTATO_PLANT, "Zone pommes de terre"])
	if Game.research.plant_unlocked(Defs.P_CORN_PLANT):
		grow_btns.append([Defs.P_CORN_PLANT, "Zone maïs"])
	if Game.research.plant_unlocked(Defs.P_COTTON):
		grow_btns.append([Defs.P_COTTON, "Zone coton"])
	var b_erase := hud._tab_button("Effacer zone", "cancel", func():
		hud._set_tool({"kind": "zone_erase"})
		hud._rebuild_panels(), HudStyle.FS_BODY)
	b_erase.custom_minimum_size = Vector2(145, 38)
	hud._apply_button_styles(b_erase, hud.tool.get("kind", "") == "zone_erase")
	hb.add_child(b_erase)
	var added := 3
	for g in grow_btns:
		var plant_id: String = g[0]
		var b := hud._tab_button(g[1], "grow", func():
			hud._set_tool({"kind": "zone_grow", "plant": plant_id})
			hud._rebuild_panels(), HudStyle.FS_BODY)
		b.custom_minimum_size = Vector2(180, 38)
		hud._apply_button_styles(b, hud.tool.get("kind", "") == "zone_grow" and hud.tool.get("plant", "") == plant_id)
		hb.add_child(b)
		added += 1
		if added >= 3:
			added = 0
			hud.sub_content.add_child(hb)
			hb = HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
	if hb.get_child_count() > 0:
		hud.sub_content.add_child(hb)
	else:
		hb.free()
	hud.sub_content.add_child(hud._hint("Glissez un rectangle sur la carte. Les colons y rangeront les objets, sèmeront ou y garderont le bétail."))

func _build_orders_menu() -> void:
	hud.sub_content.add_child(hud._label("ORDRES DE COLONIE", HudStyle.FS_BODY, HUD.C_GOLD))
	hud.sub_content.add_child(hud._divider())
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
		var active: bool = hud.tool.get("kind", "") == kind_ref
		var b := Button.new()
		b.tooltip_text = "%s  [touche %s, panneau ouvert]" % [e[3], e[1]]
		if e[1] == "M" or e[1] == "R":
			b.tooltip_text += "\n%s tant que ce panneau est ouvert." % ("M remplace la carte du monde" if e[1] == "M" else "R remplace Mobiliser")
		b.custom_minimum_size = Vector2(184, 38)
		hud._apply_button_styles(b, active)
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
		var lbl := hud._label(e[2], HudStyle.FS_BODY, HUD.C_GOLD if active else HUD.C_TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(lbl)
		var badge := hud._label(e[1], HudStyle.FS_SMALL, HUD.C_MUTED)
		hb.add_child(badge)
		b.add_child(hb)
		b.pressed.connect(func():
			hud._set_tool({"kind": kind_ref})
			hud._rebuild_panels())
		grid.add_child(b)
	hud.sub_content.add_child(grid)

# ---------------------------------------------------------------- Travail : grande table centrale

static var _lock_small: Texture2D = null
## Cadenas 14 px pour les onglets de catégorie (une icône « expand » ne compte pas dans la taille du bouton).
func _small_lock() -> Texture2D:
	if _lock_small == null:
		var im: Image = TexGen.ui_icon("lock").get_image()
		im.resize(14, 14, Image.INTERPOLATE_LANCZOS)
		_lock_small = ImageTexture.create_from_image(im)
	return _lock_small
