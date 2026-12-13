class_name HudInspectorTile
extends RefCounted
## Inspecteur : tuile, bâtiments, ordres de production.
## Même langage visuel que l'inspecteur de colon : en-tête fixe (icône, nom, état), sections
## claires ; les actions (démolir, interdire, verrouiller, copier…) sont dans HudGizmos.

var hud: HUD

## Au-delà, la « salle » est une zone ouverte (non fermée par des murs) : bloc SALLE masqué.
const ROOM_MAX_DISPLAY := 400


func _init(h: HUD) -> void:
	hud = h


func _ins() -> HudInspector:
	return hud._m_inspector

func _add(c: Control) -> void:
	hud.inspect_content.add_child(c)

func _mini_btn(text: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
	b.add_theme_color_override("font_color", HUD.C_TEXT)
	b.set_meta("pad_x", 5)
	b.set_meta("pad_y", 2)
	b.custom_minimum_size = Vector2(24, 0)
	b.tooltip_text = tip
	hud._apply_button_styles(b, false)
	b.pressed.connect(cb)
	return b

func _bill_row(b: Building, i: int) -> VBoxContainer:
	## Un bill sur deux lignes (aucun débordement) : nom + compteur ; puis mode, ±5, pause, ordre,
	## suppression.
	var bill: Dictionary = b.bills[i]
	var recipe: Dictionary = Defs.RECIPES.get(bill.recipe, {})
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 3)
	var txt := "%s (%d fait%s)" % [recipe.get("name", bill.recipe),
		int(bill.get("done_n", 0)), "s" if int(bill.get("done_n", 0)) > 1 else ""]
	var lbl: Label = hud._label(txt, HudStyle.FS_SMALL,
		Color(0.55, 0.60, 0.66) if bill.get("paused", false) else HUD.C_TEXT)
	lbl.custom_minimum_size = Vector2(60, 0)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.clip_text = true
	lbl.tooltip_text = txt
	vb.add_child(lbl)
	vb.add_child(hb)
	var b_ref := b
	var i_ref := i
	# mode : ∞ ou jusqu'à N (clic : bascule ; +/- ajuste N)
	var mode_b := _mini_btn("∞" if bill.mode == "forever" else "jusqu'à %d" % bill.target_n, func():
		var bl: Dictionary = b_ref.bills[i_ref]
		bl["mode"] = "forever" if bl.mode == "until" else "until"
		hud._refresh_inspect(),
		"∞ : continue tant que les ingrédients sont là.\n« jusqu'à N » : s'arrête après N productions.")
	if bill.mode != "forever":
		hud._apply_button_styles(mode_b, true)
	hb.add_child(mode_b)
	if bill.mode == "until":
		hb.add_child(_mini_btn("−5", func():
			b_ref.bills[i_ref].target_n = maxi(1, int(b_ref.bills[i_ref].target_n) - 5)
			hud._refresh_inspect()))
		hb.add_child(_mini_btn("+5", func():
			b_ref.bills[i_ref].target_n += 5
			hud._refresh_inspect()))
	# pause / reprise (à droite)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(sp)
	hb.add_child(_mini_btn("⏸" if not bill.get("paused", false) else "▶", func():
		var bl: Dictionary = b_ref.bills[i_ref]
		bl["paused"] = not bl.get("paused", false)
		hud._refresh_inspect(), "Met la commande en pause / la relance."))
	# ordre (haut/bas)
	if i > 0:
		hb.add_child(_mini_btn("▲", func():
			b_ref.bills.push_front(b_ref.bills.pop_at(i_ref))
			hud._refresh_inspect(), "Passe la commande en premier."))
	# suppression
	hb.add_child(_mini_btn("✕", func():
		b_ref.bills.remove_at(i_ref)
		hud._refresh_inspect(), "Supprime la commande."))
	return vb

func _recipe_cost_txt(rid: String) -> String:
	var parts := []
	for item_id in Defs.RECIPES[rid].in:
		parts.append("%d %s" % [Defs.RECIPES[rid].in[item_id], Defs.ITEMS[item_id].name])
	return ", ".join(PackedStringArray(parts))

func _stack_text(s: ItemStack) -> String:
	var txt := "%d %s" % [s.n, Defs.ITEMS[s.id].name]
	if s.quality >= 0:
		txt += " · %s" % Defs.quality_name(s.quality)
	if s.is_perishable():
		txt += " · %d j" % maxi(0, int(ceil(s.rot / float(Defs.TICKS_PER_DAY))))
	return txt

## En-tête selon ce qui se trouve sur la tuile : bâtiment > objets > plante > terrain.
func _tile_header(v: Vector2i, b: Building, stacks: Array, plant: Plant) -> void:
	var w := Game.world
	if b != null:
		var d := b.def()
		var sub := "Plan de construction"
		var sub_col: Color = HudStyle.C_INFO
		if not b.blueprint:
			# les PV ne sont affichés qu'une fois : barre « PV 80/80 » du corps
			sub = ""
			if w.is_designated("deconstruct", v):
				sub = "Démolition ordonnée"
				sub_col = HudStyle.C_WARN
			elif b.locked:
				sub = "Verrouillée"
				sub_col = HUD.C_MUTED
			elif b.forbidden:
				sub = "Passage interdit"
				sub_col = HudStyle.C_BAD
		_ins().set_header(TexGen.building(b.def_id, b.blueprint),
				("Plan : " + d.name) if b.blueprint else d.name, sub, HUD.C_GOLD, sub_col)
		return
	if not stacks.is_empty():
		var s0: ItemStack = stacks[0]
		var title := _stack_text(s0) if stacks.size() == 1 else "%d piles d'objets" % stacks.size()
		var sub := "Interdit" if w.tile_forbidden(v) else "Autorisé"
		_ins().set_header(TexGen.item(s0.id, s0.quality), title, sub, HUD.C_GOLD,
				HudStyle.C_BAD if w.tile_forbidden(v) else HUD.C_MUTED)
		return
	if plant != null:
		_ins().set_header(TexGen.ui_icon("grow"), plant.def().name,
				"Croissance : %d %%" % roundi(plant.growth * 100.0), HUD.C_GOLD, HudStyle.C_OK)
		return
	var td: Dictionary = Defs.T[w.t_at(v)]
	_ins().set_header(TexGen.ui_icon("map"), td.name, "Fertilité %d %%" % roundi(td.fert * 100.0))

func _inspect_tile(v: Vector2i) -> void:
	var w := Game.world
	var ins := _ins()
	var b: Building = w.building_at(v)
	var plant: Plant = w.plant_at(v)
	# la plante n'est pertinente que sans bâtiment (herbe ignorée : seulement cultures, arbres, buissons)
	if b != null or (plant != null and plant.def().kind == "grass"):
		plant = null
	var stacks: Array = w.items_at(v)
	_tile_header(v, b, stacks, plant)

	if b != null:
		_building_body(v, b)

	if plant != null:
		ins.section("PLANTE", null, b != null)
		hud._bar("Croiss.", plant.growth * 100.0, Color(0.45, 0.84, 0.42))

	if not stacks.is_empty():
		ins.section("OBJETS", null, b != null or plant != null)
		for s in stacks:
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 6)
			hb.add_child(ins._icon(TexGen.item(s.id, s.quality), 20))
			var txt := _stack_text(s)
			if s.forbidden:
				txt += " · INTERDIT"
			var l: Label = hud._label(txt, HudStyle.FS_BODY, Color(0.70, 0.82, 0.42) if s.id == Defs.ROTTEN
					else (Color(0.88, 0.42, 0.42) if s.forbidden else HUD.C_TEXT))
			l.clip_text = true
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.tooltip_text = txt
			hb.add_child(l)
			_add(hb)

	# vague 11 : salle (rôle + statistiques), sol construit, saleté
	var room: Room = w.room_at(v)
	# une « salle » énorme n'est pas une pièce fermée (zone ouverte cernée de reliefs) : on la masque
	if room != null and room.size_tiles() <= ROOM_MAX_DISPLAY:
		ins.section("SALLE")
		var role_opt := OptionButton.new()
		role_opt.focus_mode = Control.FOCUS_NONE
		role_opt.add_theme_font_size_override("font_size", HudStyle.FS_BODY)
		var role_keys: Array = Defs.ROOM_ROLES.keys()
		for role_id in role_keys:
			role_opt.add_item(Defs.ROOM_ROLES[role_id].name)
		role_opt.select(maxi(0, role_keys.find(room.role)))
		role_opt.item_selected.connect(func(i: int):
			Game.world.set_room_role(room, str(role_keys[i]))
			hud._refresh_inspect())
		_add(role_opt)
		_add(hud._label("Taille %d · Propreté %d %% · Beauté %.0f" % [
				room.size_tiles(), roundi(room.cleanliness() * 100.0), room.beauty()], HudStyle.FS_SMALL, HUD.C_MUTED))
		_add(hud._label("Richesse %d · Impressivité %.0f" % [
				roundi(room.wealth()), room.impressiveness()], HudStyle.FS_SMALL, HUD.C_MUTED))
	var fl_id: int = w.floor_at(v)
	if fl_id >= 0:
		_add(hud._label("Sol construit : %s" % Defs.FLOORS[fl_id].name, HudStyle.FS_SMALL, HUD.C_GOLD))
	var fp: Dictionary = w.floor_plan_at(v)
	if not fp.is_empty():
		_add(hud._label("Chantier de sol : %s" % Defs.FLOORS[int(fp.floor_id)].name,
				HudStyle.FS_SMALL, HUD.C_GOLD))
	var flt: Dictionary = w.filth_at(v)
	if not flt.is_empty():
		_add(hud._label("Saleté : %s" % Defs.FILTH_TYPES[flt.type].name,
				HudStyle.FS_SMALL, Color(0.88, 0.62, 0.42)))

	ins.section("TERRAIN")
	var td: Dictionary = Defs.T[w.t_at(v)]
	var sol_txt := "%s (fertilité %d%%)" % [td.name, roundi(td.fert * 100.0)]
	if w.in_stock(v):
		sol_txt += " · Zone de stock"
	elif not w.grow_zone_at(v).is_empty():
		sol_txt += " · Zone de culture"
	elif w.pen_zone_at(v).has_area():
		sol_txt += " · Enclos"
	_add(ins._note(sol_txt))

## Corps de l'inspecteur d'un bâtiment (plan ou construit) : état, infos spécifiques, bills.
func _building_body(v: Vector2i, b: Building) -> void:
	var w := Game.world
	var ins := _ins()
	var d := b.def()
	if b.blueprint:
		var missing: Dictionary = b.cost_missing()
		if missing.is_empty():
			_add(hud._label("Matériaux livrés — prêt à bâtir", HudStyle.FS_BODY, HudStyle.C_OK))
		else:
			ins.section("MATÉRIAUX À LIVRER", null, false)
			for item_id in missing:
				_add(hud._label("%d %s" % [missing[item_id], Defs.ITEMS[item_id].name], HudStyle.FS_BODY))
		return
	var hp_frac := float(b.hp) / float(d.hp)
	hud._bar("PV", hp_frac * 100.0, HudStyle.C_OK if hp_frac >= 0.6 else (HudStyle.C_WARN if hp_frac >= 0.3 else HudStyle.C_BAD),
			"%d/%d" % [maxi(1, roundi(b.hp)), int(d.hp)])
	if b.quality >= 0 or b.beauty_score() > 0.0:
		var qtxt := ""
		if b.quality >= 0:
			qtxt += "Qualité : %s" % Defs.quality_name(b.quality)
		if b.beauty_score() > 0.0:
			qtxt += (" · " if not qtxt.is_empty() else "") + "Beauté : +%.0f" % b.beauty_score()
		_add(hud._label(qtxt, HudStyle.FS_BODY, Defs.quality_color(b.quality) if b.quality >= 0 else HUD.C_GOLD))
	# --- vague 12 : infos des bâtiments de minage / énergie
	var di := w.idx_of(v)
	if b.def_id == Defs.B_DEEP_DRILL:
		var dp: Dictionary = w.deep.get(di, {})
		if dp.is_empty():
			_add(ins._note("Aucun filon sous la foreuse."))
		elif not dp.get("revealed", false):
			_add(ins._note("Filon non détecté : posez un scanner géologique."))
		else:
			_add(ins._note("Filon : %s ×%d%s" % [
				Defs.ITEMS[dp.id].name, int(dp.get("qty", 0)),
				"" if Game.power != null and Game.power.is_on(di) else " (hors tension)"],
				Color(0.85, 0.78, 0.45)))
	elif b.def_id == Defs.B_STEAM_TURBINE:
		var on_geyser := w.geyser_at(v)
		_add(ins._note("Sur un geyser : production active." if on_geyser
			else "À poser sur un geyser pour produire.",
			Color(0.55, 0.85, 0.5) if on_geyser else HUD.C_MUTED))
	elif b.def_id == Defs.B_MOISTURE_PUMP:
		_add(ins._note("Assèche l'eau et les marais dans un rayon de 7."))
	elif b.def_id == Defs.B_GROUND_SCANNER:
		_add(ins._note("Révèle les filons profonds dans un rayon de 8."))
	elif b.def_id == Defs.B_LONG_SCANNER:
		_add(ins._note("Localise des gisements miniers sur la carte du monde."))
	elif b.def_id == Defs.B_WATERMILL:
		_add(ins._note("Produit de l'électricité s'il touche une eau courante."))
	# --- vague 13 : défense active
	elif b.def_id == Defs.B_MORTAR:
		var total := 0
		for sid in b.shells:
			total += int(b.shells[sid])
		_add(hud._label("Obusiers : %d / %d" % [total, int(d.get("shell_max", 15))],
			HudStyle.FS_BODY, Color(0.85, 0.78, 0.45)))
		var mi := w.idx_of(v)
		for sid in [Defs.SHELL_HE, Defs.SHELL_INC, Defs.SHELL_SMOKE]:
			var n := int(b.shells.get(sid, 0))
			var sid_ref: String = sid
			var sb := hud._button("Bombarder · %s (%d)" % [Defs.ITEMS[sid].name, n], func():
				hud._set_tool({"kind": "bombard", "mortar": mi, "shell": sid_ref}), HudStyle.FS_SMALL)
			sb.disabled = n <= 0
			sb.tooltip_text = "Clic gauche sur la carte : impact dans la zone (portée 15–80, sans ligne de vue)."
			_add(sb)
		_add(ins._note("Tir indirect : portée 15–80, aucune ligne de vue requise."))
	elif b.def_id == Defs.B_FIREFOAM_POPPER:
		var on := Game.power != null and Game.power.is_on(w.idx_of(v))
		_add(ins._note("Charges de mousse : %d / %d%s" % [b.foam_charges, b.foam_max,
			"" if on else " (hors tension)"], Color(0.55, 0.85, 0.5) if on else HUD.C_MUTED, HudStyle.FS_BODY))
		_add(ins._note("Éteint automatiquement un feu dans sa salle."))
	elif b.def_id == Defs.B_COMMS_CONSOLE:
		var on := Game.power != null and Game.power.is_on(w.idx_of(v))
		if not on:
			_add(ins._note("Console hors tension — branchez-la au réseau."))
		var ci := w.idx_of(v)
		var rb := hud._button("Appeler des renforts (200)", func():
			DefenseSystem.request_call(ci, "reinforcements"), HudStyle.FS_SMALL)
		rb.disabled = not on
		_add(rb)
		var tb := hud._button("Marchand orbital (100)", func():
			DefenseSystem.request_call(ci, "trader"), HudStyle.FS_SMALL)
		tb.disabled = not on
		_add(tb)
		var qb := hud._button("Demander une quête", func():
			DefenseSystem.request_call(ci, "quest"), HudStyle.FS_SMALL)
		qb.disabled = not on
		_add(qb)
		_add(ins._note("Réponse sous quelques heures (marchand orbital : 1 jour)."))
	# postes de travail : commandes de fabrication (bills)
	var recipes: Array = b.recipes()
	if not recipes.is_empty():
		ins.bills_anchor = ins.section("COMMANDES DE FABRICATION")
		for i in b.bills.size():
			_add(_bill_row(b, i))
		var avail: Array = []
		for rid in recipes:
			if Game.research.recipe_unlocked(rid):
				avail.append(rid)
		if avail.is_empty():
			_add(ins._note("Aucune recette disponible (recherche requise)."))
		else:
			var bq := hud.bills_filter.strip_edges().to_lower()
			var bf := hud._search_box("Filtrer les recettes…", hud.bills_filter, func(txt: String):
				hud.bills_filter = txt
				hud._refresh_inspect())
			bf.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
			_add(bf)
			var hb2 := HFlowContainer.new()
			hb2.add_theme_constant_override("h_separation", 5)
			hb2.add_theme_constant_override("v_separation", 4)
			for rid in avail:
				if not bq.is_empty() and Defs.RECIPES[rid].name.to_lower().find(bq) < 0:
					continue
				var rid_ref: String = rid
				var ab := _mini_btn("+ %s" % Defs.RECIPES[rid].name, func():
					b.bills.append({"recipe": rid_ref, "mode": "forever",
						"target_n": 10, "done_n": 0, "paused": false})
					hud._refresh_inspect(),
					"Ingrédients : %s\nAjoute une commande permanente à ce poste." % _recipe_cost_txt(rid_ref))
				hb2.add_child(ab)
			_add(hb2)

# ================================================================ outils
