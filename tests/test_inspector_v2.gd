extends Node
## Inspecteur v2 : en-tête fixe du colon (humeur + 3 pensées), onglets mémorisés, besoins critiques,
## mise à jour sans reconstruction, gizmos contextuels (colon, bâtiment, animal, objets).

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func find_label(node: Node, txt: String) -> Label:
	for c in node.get_children():
		if c is Label and (c as Label).text == txt:
			return c
		var r := find_label(c, txt)
		if r != null:
			return r
	return null

func gizmo_ids(hud: HUD) -> Array:
	var out: Array = []
	for c in hud._m_inspector.gizmos.row.get_children():
		out.append(str(c.name).trim_prefix("Gizmo_"))
	return out

func max_font(node: Node) -> Array:
	## [plus petite taille de police trouvée] parmi les Label/Button du sous-arbre
	var mn := 999
	for c in node.get_children():
		if c is Label or c is Button:
			if (c as Control).has_theme_font_size_override("font_size"):
				mn = mini(mn, (c as Control).get_theme_font_size("font_size"))
		mn = mini(mn, int(max_font(c)[0]))
	return [mn]

func _ready() -> void:
	Game.new_game(777)
	var view := WorldView.new()
	add_child(view)
	var hud := HUD.new()
	hud.view = view
	add_child(hud)
	await get_tree().process_frame
	var ins: HudInspector = hud._m_inspector
	var p: Pawn = Game.pawns[0]

	# --- colon : en-tête fixe, 5 onglets, toutes les sections dans l'arbre
	Game.select(p)
	hud._refresh_inspect()
	check(hud.inspect_panel.visible, "inspecteur visible pour un colon")
	check(ins.header_box.get_child_count() >= 3, "en-tête fixe (nom, humeur, onglets)")
	check(find_label(ins.header_box, "Humeur") != null, "humeur dans l'en-tête")
	check(find_label(ins.header_box, p.pname) != null, "nom du colon dans l'en-tête")
	for t in ["HISTOIRE", "SOCIAL", "PENSÉES", "COMPÉTENCES", "AFFECTIONS", "VÊTEMENTS & GEAR", "Joie"]:
		check(find_label(hud.inspect_content, t) != null, "section %s dans l'arbre" % t)
	check(ins._tab_btns.size() == 5, "5 onglets (%d)" % ins._tab_btns.size())

	# --- 3 pensées les plus influentes
	p.thoughts.clear()
	p.add_thought(Defs.THOUGHTS.keys()[0], 5.0)
	p.add_thought(Defs.THOUGHTS.keys()[1], 5.0)
	p.add_thought(Defs.THOUGHTS.keys()[2], 5.0)
	p.add_thought(Defs.THOUGHTS.keys()[3], 5.0)
	var top: Array = ins.top_thoughts(p, 3)
	check(top.size() == 3, "3 pensées retenues sur 4")
	check(absi(top[0][1]) >= absi(top[1][1]) and absi(top[1][1]) >= absi(top[2][1]), "pensées triées par influence")

	# --- onglets : un seul visible, mémorisation
	hud._refresh_inspect()
	ins.select_tab("health")
	var vis := 0
	for k in ins._tab_pages:
		if (ins._tab_pages[k] as Control).visible:
			vis += 1
	check(vis == 1 and (ins._tab_pages["health"] as Control).visible, "un seul onglet visible (Santé)")
	Game.select(Game.pawns[1])
	hud._refresh_inspect()
	check(ins.current_tab() == "health" and (ins._tab_pages["health"] as Control).visible,
		"dernier onglet mémorisé en changeant de colon")
	ins._tab_btns["char"].pressed.emit()
	check((ins._tab_pages["char"] as Control).visible and ins.current_tab() == "char", "clic sur l'onglet Caractère")
	ins.select_tab("needs")

	# --- besoins critiques signalés, mise à jour sans reconstruction
	p = Game.pawns[0]
	Game.select(p)
	hud._refresh_inspect()
	var first_child := hud.inspect_content.get_child(0)
	p.needs.food = 10.0
	for f in ins._live:
		f.call()
	check(hud.inspect_content.get_child(0) == first_child, "valeurs mises à jour sans reconstruction")
	var crit := find_label(ins.header_box, "Besoins critiques : Faim")
	check(crit != null and crit.visible, "besoin critique (Faim) signalé dans l'en-tête")
	p.needs.food = 80.0
	for f in ins._live:
		f.call()
	check(find_label(ins.header_box, "Besoins critiques : Faim") == null or
			not find_label(ins.header_box, "Besoins critiques : Faim").visible, "alerte levée quand la faim remonte")
	check(int(max_font(hud.inspect_panel)[0]) >= HudStyle.FS_SMALL, "aucune police sous %d px (min %d)" % [
			HudStyle.FS_SMALL, int(max_font(hud.inspect_panel)[0])])

	# --- gizmos colon
	var ids := gizmo_ids(hud)
	for g in ["draft", "center", "follow", "work", "schedule"]:
		check(ids.has(g), "gizmo colon : %s" % g)
	var was := p.drafted
	(ins.gizmos.row.get_node("Gizmo_draft") as Button).pressed.emit()
	check(p.drafted != was, "gizmo Mobiliser bascule le mode mobilisé")
	(ins.gizmos.row.get_node("Gizmo_work") as Button).pressed.emit()
	check(hud.active_menu == "work" and hud.expanded_pawns.get(p.id, false), "gizmo Priorités ouvre l'onglet Travail")
	hud._toggle_menu("work")
	(ins.gizmos.row.get_node("Gizmo_follow") as Button).pressed.emit()
	check(ins.gizmos.follow_target == p, "gizmo Suivre active le suivi caméra")
	Game.select(Game.pawns[1])
	check(ins.gizmos.follow_target == null, "le suivi s'arrête au changement de sélection")
	Game.select(p)
	if p.drafted:
		Game.toggle_draft(p)

	# --- bâtiment : établi avec bills, porte, plan
	var w := Game.world
	var bench_tile := Vector2i(-1, -1)
	for y in range(8, w.h - 8):
		for x in range(8, w.w - 8):
			var v := Vector2i(x, y)
			if w.building_at(v) == null and w.walkable(v) and w.items_at(v).is_empty():
				bench_tile = v
				break
		if bench_tile.x >= 0:
			break
	check(bench_tile.x >= 0, "tuile libre trouvée")
	var bench_def := ""
	for did in Defs.BUILDINGS:
		var tmp := Building.new()
		tmp.def_id = did
		if not tmp.recipes().is_empty() and not Defs.BUILDINGS[did].get("natural", false):
			bench_def = did
			break
	check(bench_def != "", "un poste de travail existe (%s)" % bench_def)
	w.add_building(bench_tile, bench_def, false)
	var b: Building = w.building_at(bench_tile)
	if b == null:
		print("INFO place_building indisponible : pose directe")
	else:
		b.blueprint = false
		b.hp = int(b.def().hp)
		Game.select(bench_tile)
		hud._refresh_inspect()
		ids = gizmo_ids(hud)
		check(ids.has("deconstruct") and ids.has("center") and ids.has("bills"), "gizmos bâtiment : démolir, centrer, bills (%s)" % str(ids))
		check(find_label(hud.inspect_content, "COMMANDES DE FABRICATION") != null, "section bills présente")
		(ins.gizmos.row.get_node("Gizmo_deconstruct") as Button).pressed.emit()
		check(w.is_designated("deconstruct", bench_tile), "gizmo Démolir désigne le bâtiment")
		hud._refresh_inspect()
		(ins.gizmos.row.get_node("Gizmo_deconstruct") as Button).pressed.emit()
		check(not w.is_designated("deconstruct", bench_tile), "second clic annule la démolition")

	# --- objets : interdire/autoriser
	var item_tile := Vector2i(-1, -1)
	for idx in w.items.keys():
		item_tile = Vector2i(int(idx) % w.w, floori(float(idx) / w.w))
		break
	if item_tile.x >= 0 and not w.items_at(item_tile).is_empty():
		Game.select(item_tile)
		hud._refresh_inspect()
		check(gizmo_ids(hud).has("forbid_items"), "gizmo Interdire sur une pile d'objets")
		var f0: bool = w.tile_forbidden(item_tile)
		(ins.gizmos.row.get_node("Gizmo_forbid_items") as Button).pressed.emit()
		check(w.tile_forbidden(item_tile) != f0, "gizmo Interdire bascule l'état")
		w.set_tile_forbidden(item_tile, f0)

	# --- animal
	if not Game.animals.is_empty():
		var a: Animal = Game.animals[0]
		Game.select(a)
		hud._refresh_inspect()
		ids = gizmo_ids(hud)
		check(ids.has("center") and ids.has("follow"), "gizmos animal : centrer, suivre (%s)" % str(ids))
		check(ids.has("hunt") or ids.has("slaughter"), "gizmo d'ordre animal (chasser/abattre)")
	else:
		print("INFO pas d'animal dans cette partie")

	Game.deselect()
	check(not hud.inspect_panel.visible, "inspecteur masqué sans sélection")
	check(ins.gizmos.row.get_child_count() == 0, "aucun gizmo sans sélection")

	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
