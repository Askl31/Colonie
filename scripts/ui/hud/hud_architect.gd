class_name HudArchitect
extends RefCounted
## Menu Architecte, Zones et Ordres.
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD


func _init(h: HUD) -> void:
	hud = h


func _build_architect_panel() -> void:
	hud.architect_panel = PanelContainer.new()
	hud.architect_panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 5, 10))
	hud.architect_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud._anchored(hud.architect_panel, 0.0, 1.0, 0.0, 1.0, 10, -486, 620, -58)
	hud.architect_panel.visible = false
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	hud._arch_search = hud._search_box("Filtrer les bâtiments…", hud._arch_filter, func(txt: String):
		hud._arch_filter = txt
		_rebuild_architect_menu())
	outer.add_child(hud._arch_search)
	var arch_scroll := ScrollContainer.new()
	arch_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	arch_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	arch_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arch_scroll.custom_minimum_size = Vector2(588, 376)
	hud._arch_list = VBoxContainer.new()
	hud._arch_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud._arch_list.add_theme_constant_override("separation", 8)
	arch_scroll.add_child(hud._arch_list)
	outer.add_child(arch_scroll)
	hud.architect_panel.add_child(outer)
	hud.ui_root.add_child(hud.architect_panel)
	hud.architect_panel.visibility_changed.connect(func():
		if hud.architect_panel.visible:
			_rebuild_architect_menu())

func _rebuild_architect_menu() -> void:
	if hud._arch_list == null:
		return
	for c in hud._arch_list.get_children():
		hud._arch_list.remove_child(c)
		c.queue_free()
	var q := hud._arch_filter.strip_edges().to_lower()
	var counts := Game.resource_counts()
	for cat: Dictionary in Defs.BUILD_MENU:
		var visible_defs: Array = []
		for def_id: String in cat.get("items", []):
			# filtrage par recherche (bâtiments verrouillés : absents du menu)
			if Game.research != null and not Game.research.building_unlocked(def_id):
				continue
			if not q.is_empty() and Defs.BUILDINGS[def_id].name.to_lower().find(q) < 0:
				continue
			visible_defs.append(def_id)
		var visible_floors: Array = []
		for fl_id: int in cat.get("floors", []):
			var fdef: Dictionary = Defs.FLOORS[fl_id]
			var node_id: String = fdef.get("research", "")
			if Game.research != null and not node_id.is_empty() and not Game.research.is_done(node_id):
				continue
			if not q.is_empty() and fdef.name.to_lower().find(q) < 0:
				continue
			visible_floors.append(fl_id)
		if visible_defs.is_empty() and visible_floors.is_empty():
			continue
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		var hdr := HBoxContainer.new()
		hdr.add_theme_constant_override("separation", 8)
		hdr.add_child(hud._label(cat.label.to_upper(), 11, HUD.C_GOLD))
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
		for def_id: String in visible_defs:
			items.add_child(_build_item_button(def_id, counts))
		for fl_id: int in visible_floors:
			items.add_child(_build_floor_button(fl_id, counts))
		row.add_child(items)
		hud._arch_list.add_child(row)
	hud._arch_list.add_child(hud._divider())
	var hint := hud._hint("Clic : placer · Glisser : périmètre pour les murs · Clic droit : annuler")
	hint.custom_minimum_size = Vector2(460, 0)
	hud._arch_list.add_child(hint)

func _build_floor_button(floor_id: int, counts: Dictionary) -> Button:
	## Bouton d'outil « sol » (vague 11) : pose un chantier de sol au drag.
	var fdef: Dictionary = Defs.FLOORS[floor_id]
	var is_cur: bool = hud.tool.get("kind", "") == "build_floor" and hud.tool.get("floor_id", -1) == floor_id
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	var cost_txt := ""
	var affordable := true
	for item_id in fdef.cost:
		var need: int = fdef.cost[item_id]
		cost_txt += "%d %s  " % [need, Defs.ITEMS[item_id].name]
		if counts.get(item_id, 0) < need:
			affordable = false
	b.tooltip_text = "%s\nCoût : %s" % [fdef.name, cost_txt.trim_suffix("  ")]
	b.custom_minimum_size = Vector2(108, 64)
	b.clip_contents = true
	b.add_theme_stylebox_override("normal", HUD.style_button(
			HUD.C_CARD_ACT if is_cur else HUD.C_CARD, HUD.C_GOLD if is_cur else HUD.C_BORDER, 4, 4))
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
	var swatch := ColorRect.new()
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.color = fdef.c
	swatch.custom_minimum_size = Vector2(22, 22)
	swatch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(swatch)
	var name_l := hud._label(fdef.name, 11, HUD.C_GOLD if is_cur else HUD.C_TEXT)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	v.add_child(name_l)
	var cost_hb := HBoxContainer.new()
	cost_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	cost_hb.add_theme_constant_override("separation", 3)
	for item_id in fdef.cost:
		var ci := TextureRect.new()
		ci.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ci.texture = TexGen.item(item_id)
		ci.custom_minimum_size = Vector2(12, 12)
		ci.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ci.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cost_hb.add_child(ci)
		cost_hb.add_child(hud._label(str(fdef.cost[item_id]), 10,
				Color(0.84, 0.80, 0.70) if affordable else Color(0.95, 0.42, 0.36)))
	v.add_child(cost_hb)
	b.add_child(v)
	b.pressed.connect(func():
		hud._set_tool({"kind": "build_floor", "floor_id": floor_id,
				"hint": "Glisser pour poser un sol (%s)" % fdef.name})
		_rebuild_architect_menu())
	return b

func _build_item_button(def_id: String, counts: Dictionary) -> Button:
	var d: Dictionary = Defs.BUILDINGS[def_id]
	var is_cur: bool = hud.tool.get("kind", "") == "build" and hud.tool.get("def_id", "") == def_id
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	var cost_txt := ""
	var affordable := true
	for item_id in d.get("cost", {}):
		var need: int = d.cost[item_id]
		cost_txt += "%d %s  " % [need, Defs.ITEMS[item_id].name]
		if counts.get(item_id, 0) < need:
			affordable = false
	var power_txt := ""
	var pw: Dictionary = d.get("power", {})
	if pw.has("produce"):
		power_txt += "\nProduit : %d W" % pw.produce
		if d.has("fuel_max"):
			power_txt += " (bois)"
	if pw.has("consume"):
		power_txt += "\nConsomme : %d W" % pw.consume
	if pw.has("battery"):
		power_txt += "\nRéserve : %d W·h" % pw.battery
	if pw.has("cable"):
		power_txt += "\nRelie les bâtiments électriques"
	if d.has("ammo_max"):
		power_txt += "\nMunitions : %s" % Defs.ITEMS[d.ammo_item].name
	b.tooltip_text = "%s\nPV : %d\nCoût : %s%s" % [
		d.name, d.hp, cost_txt.trim_suffix("  "), power_txt]
	b.custom_minimum_size = Vector2(108, 64)
	b.clip_contents = true
	b.add_theme_stylebox_override("normal", HUD.style_button(
			HUD.C_CARD_ACT if is_cur else HUD.C_CARD, HUD.C_GOLD if is_cur else HUD.C_BORDER, 4, 4))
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

	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = TexGen.building(def_id, false)
	icon.custom_minimum_size = Vector2(22, 22)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	v.add_child(icon)

	var name_l := hud._label(d.name, 11, HUD.C_GOLD if is_cur else HUD.C_TEXT)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	v.add_child(name_l)

	var cost_hb := HBoxContainer.new()
	cost_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	cost_hb.add_theme_constant_override("separation", 3)
	for item_id in d.get("cost", {}):
		var ci := TextureRect.new()
		ci.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ci.texture = TexGen.item(item_id)
		ci.custom_minimum_size = Vector2(12, 12)
		ci.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ci.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cost_hb.add_child(ci)
		var cl := hud._label(str(d.cost[item_id]), 10,
				Color(0.84, 0.80, 0.70) if affordable else Color(0.95, 0.42, 0.36))
		cost_hb.add_child(cl)
	v.add_child(cost_hb)

	b.add_child(v)
	var id_ref: String = def_id
	b.pressed.connect(func():
		hud._set_tool({"kind": "build", "def_id": id_ref})
		_rebuild_architect_menu())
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
	hud.sub_content.add_child(hud._label("ZONES", 13, HUD.C_GOLD))
	hud.sub_content.add_child(hud._divider())
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var b1 := hud._tab_button("Zone de stock", "stock", func():
		hud._set_tool({"kind": "zone_stock"})
		hud._rebuild_panels(), 13)
	b1.custom_minimum_size = Vector2(160, 38)
	hud._apply_button_styles(b1, hud.tool.get("kind", "") == "zone_stock")
	hb.add_child(b1)
	var b_pen := hud._tab_button("Enclos", "pen", func():
		hud._set_tool({"kind": "zone_pen"})
		hud._rebuild_panels(), 13)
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
		hud._rebuild_panels(), 13)
	b_erase.custom_minimum_size = Vector2(145, 38)
	hud._apply_button_styles(b_erase, hud.tool.get("kind", "") == "zone_erase")
	hb.add_child(b_erase)
	var added := 3
	for g in grow_btns:
		var plant_id: String = g[0]
		var b := hud._tab_button(g[1], "grow", func():
			hud._set_tool({"kind": "zone_grow", "plant": plant_id})
			hud._rebuild_panels(), 13)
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
	hud.sub_content.add_child(hud._label("ORDRES DE COLONIE", 13, HUD.C_GOLD))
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
		b.tooltip_text = e[3]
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
		var lbl := hud._label(e[2], 13, HUD.C_GOLD if active else HUD.C_TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(lbl)
		var badge := hud._label(e[1], 11, HUD.C_MUTED)
		hb.add_child(badge)
		b.add_child(hb)
		b.pressed.connect(func():
			hud._set_tool({"kind": kind_ref})
			hud._rebuild_panels())
		grid.add_child(b)
	hud.sub_content.add_child(grid)

# ---------------------------------------------------------------- Travail : grande table centrale
