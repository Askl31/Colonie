class_name HudInspectorTile
extends RefCounted
## Inspecteur : tuile, bâtiments, ordres de production.
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD

## Au-delà, la « salle » est une zone ouverte (non fermée par des murs) : bloc SALLE masqué.
const ROOM_MAX_DISPLAY := 400


func _init(h: HUD) -> void:
	hud = h


func _bill_row(b: Building, i: int) -> HBoxContainer:
	## Une ligne de bill : nom, compteur, mode (∞ / jusqu'à N), pause, ordre,
	## suppression.
	var bill: Dictionary = b.bills[i]
	var recipe: Dictionary = Defs.RECIPES.get(bill.recipe, {})
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 5)
	var lbl := hud._label("%s (%d fait%s)" % [recipe.get("name", bill.recipe),
		int(bill.get("done_n", 0)), "s" if int(bill.get("done_n", 0)) > 1 else ""], 11,
		Color(0.55, 0.60, 0.66) if bill.get("paused", false) else HUD.C_TEXT)
	lbl.custom_minimum_size = Vector2(150, 0)
	lbl.clip_text = true
	hb.add_child(lbl)
	var b_ref := b
	var i_ref := i
	# mode : ∞ ou jusqu'à N (clic : bascule ; +/- ajuste N)
	var mode_b := Button.new()
	mode_b.text = "∞" if bill.mode == "forever" else "jusqu'à %d" % bill.target_n
	mode_b.tooltip_text = "∞ : continue tant que les ingrédients sont là.\n« jusqu'à N » : s'arrête après N productions."
	mode_b.add_theme_font_size_override("font_size", 10)
	hud._apply_button_styles(mode_b, bill.mode != "forever")
	mode_b.pressed.connect(func():
		var bl: Dictionary = b_ref.bills[i_ref]
		bl["mode"] = "forever" if bl.mode == "until" else "until"
		hud._refresh_inspect())
	hb.add_child(mode_b)
	if bill.mode == "until":
		var up_b := hud._button("+5", func():
			b_ref.bills[i_ref].target_n += 5
			hud._refresh_inspect(), 9)
		var dn_b := hud._button("−5", func():
			b_ref.bills[i_ref].target_n = maxi(1, int(b_ref.bills[i_ref].target_n) - 5)
			hud._refresh_inspect(), 9)
		hb.add_child(dn_b)
		hb.add_child(up_b)
	# pause / reprise
	var pause_b := hud._button("⏸" if not bill.get("paused", false) else "▶", func():
		var bl: Dictionary = b_ref.bills[i_ref]
		bl["paused"] = not bl.get("paused", false)
		hud._refresh_inspect(), 9)
	pause_b.tooltip_text = "Met la commande en pause / la relance."
	hb.add_child(pause_b)
	# ordre (haut/bas)
	if i > 0:
		hb.add_child(hud._button("▲", func():
			b_ref.bills.push_front(b_ref.bills.pop_at(i_ref))
			hud._refresh_inspect(), 9))
	# suppression
	var del_b := hud._button("✕", func():
		b_ref.bills.remove_at(i_ref)
		hud._refresh_inspect(), 9)
	del_b.tooltip_text = "Supprime la commande."
	hb.add_child(del_b)
	return hb

func _recipe_cost_txt(rid: String) -> String:
	var parts := []
	for item_id in Defs.RECIPES[rid].in:
		parts.append("%d %s" % [Defs.RECIPES[rid].in[item_id], Defs.ITEMS[item_id].name])
	return ", ".join(PackedStringArray(parts))

func _inspect_tile(v: Vector2i) -> void:
	var w := Game.world
	var b: Building = w.building_at(v)
	if b != null:
		var d := b.def()
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.building(b.def_id, b.blueprint)
		ic.custom_minimum_size = Vector2(28, 28)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		hb.add_child(hud._label(("Plan : " + d.name) if b.blueprint else d.name, 14, HUD.C_GOLD))
		hud.inspect_content.add_child(hb)
		if b.blueprint:
			var missing: Dictionary = b.cost_missing()
			if missing.is_empty():
				hud.inspect_content.add_child(hud._label("Matériaux livrés — prêt à bâtir", 12, Color(0.55, 0.90, 0.55)))
			else:
				for item_id in missing:
					hud.inspect_content.add_child(hud._label("À livrer : %d %s" % [missing[item_id],
							Defs.ITEMS[item_id].name], 12))
			var v_cancel := v
			var cb := hud._button("Annuler le plan", func():
				if Game.world.cancel_blueprint(v_cancel):
					if hud.view != null:
						hud.view.items_layer.queue_redraw()
					hud._refresh_inspect(), 11)
			hud.inspect_content.add_child(cb)
		else:
			hud._bar("PV", float(b.hp) / float(d.hp) * 100.0, Color(0.48, 0.82, 0.45))
			hud.inspect_content.add_child(hud._label("%d / %d PV" % [maxi(1, roundi(b.hp)), d.hp], 11, HUD.C_MUTED))
			if b.quality >= 0 or b.beauty_score() > 0.0:
				var qtxt := ""
				if b.quality >= 0:
					qtxt += "Qualité : %s" % Defs.quality_name(b.quality)
				if b.beauty_score() > 0.0:
					qtxt += (" · " if not qtxt.is_empty() else "") + "Beauté : +%.0f" % b.beauty_score()
				hud.inspect_content.add_child(hud._label(qtxt, 11, Defs.quality_color(b.quality) if b.quality >= 0 else HUD.C_GOLD))
			# --- vague 12 : infos des bâtiments de minage / énergie
			var di := w.idx_of(v)
			if b.def_id == Defs.B_DEEP_DRILL:
				var dp: Dictionary = w.deep.get(di, {})
				if dp.is_empty():
					hud.inspect_content.add_child(hud._label("Aucun filon sous la foreuse.", 11, HUD.C_MUTED))
				elif not dp.get("revealed", false):
					hud.inspect_content.add_child(hud._label("Filon non détecté : posez un scanner géologique.", 11, HUD.C_MUTED))
				else:
					hud.inspect_content.add_child(hud._label("Filon : %s ×%d%s" % [
						Defs.ITEMS[dp.id].name, int(dp.get("qty", 0)),
						"" if Game.power != null and Game.power.is_on(di) else " (hors tension)"],
						11, Color(0.85, 0.78, 0.45)))
			elif b.def_id == Defs.B_STEAM_TURBINE:
				var on_geyser := w.geyser_at(v)
				hud.inspect_content.add_child(hud._label("Sur un geyser : production active." if on_geyser
					else "À poser sur un geyser pour produire.", 11,
					Color(0.55, 0.85, 0.5) if on_geyser else HUD.C_MUTED))
			elif b.def_id == Defs.B_MOISTURE_PUMP:
				hud.inspect_content.add_child(hud._label("Assèche l'eau et les marais dans un rayon de 7.", 11, HUD.C_MUTED))
			elif b.def_id == Defs.B_GROUND_SCANNER:
				hud.inspect_content.add_child(hud._label("Révèle les filons profonds dans un rayon de 8.", 11, HUD.C_MUTED))
			elif b.def_id == Defs.B_LONG_SCANNER:
				hud.inspect_content.add_child(hud._label("Localise des gisements miniers sur la carte du monde.", 11, HUD.C_MUTED))
			elif b.def_id == Defs.B_WATERMILL:
				hud.inspect_content.add_child(hud._label("Produit de l'électricité s'il touche une eau courante.", 11, HUD.C_MUTED))
			# --- vague 13 : défense active
			elif b.def_id == Defs.B_MORTAR:
				var total := 0
				for sid in b.shells:
					total += int(b.shells[sid])
				hud.inspect_content.add_child(hud._label("Obusiers : %d / %d" % [total, int(d.get("shell_max", 15))],
					11, Color(0.85, 0.78, 0.45)))
				var mi := w.idx_of(v)
				for sid in [Defs.SHELL_HE, Defs.SHELL_INC, Defs.SHELL_SMOKE]:
					var n := int(b.shells.get(sid, 0))
					var sid_ref: String = sid
					var sb := hud._button("Bombarder · %s (%d)" % [Defs.ITEMS[sid].name, n], func():
						hud._set_tool({"kind": "bombard", "mortar": mi, "shell": sid_ref}), 10)
					sb.disabled = n <= 0
					sb.tooltip_text = "Clic gauche sur la carte : impact dans la zone (portée 15–80, sans ligne de vue)."
					hud.inspect_content.add_child(sb)
				hud.inspect_content.add_child(hud._hint("Tir indirect : portée 15–80, aucune ligne de vue requise."))
			elif b.def_id == Defs.B_FIREFOAM_POPPER:
				var on := Game.power != null and Game.power.is_on(w.idx_of(v))
				hud.inspect_content.add_child(hud._label("Charges de mousse : %d / %d%s" % [b.foam_charges, b.foam_max,
					"" if on else " (hors tension)"], 11,
					Color(0.55, 0.85, 0.5) if on else HUD.C_MUTED))
				hud.inspect_content.add_child(hud._label("Éteint automatiquement un feu dans sa salle.", 11, HUD.C_MUTED))
			elif b.def_id == Defs.B_COMMS_CONSOLE:
				var on := Game.power != null and Game.power.is_on(w.idx_of(v))
				if not on:
					hud.inspect_content.add_child(hud._label("Console hors tension — branchez-la au réseau.", 11, HUD.C_MUTED))
				var ci := w.idx_of(v)
				var rb := hud._button("Appeler des renforts (200)", func():
					DefenseSystem.request_call(ci, "reinforcements"), 10)
				rb.disabled = not on
				hud.inspect_content.add_child(rb)
				var tb := hud._button("Marchand orbital (100)", func():
					DefenseSystem.request_call(ci, "trader"), 10)
				tb.disabled = not on
				hud.inspect_content.add_child(tb)
				var qb := hud._button("Demander une quête", func():
					DefenseSystem.request_call(ci, "quest"), 10)
				qb.disabled = not on
				hud.inspect_content.add_child(qb)
				hud.inspect_content.add_child(hud._hint("Réponse sous quelques heures (marchand orbital : 1 jour)."))
			if d.get("door", false):
				var b_ref := b
				var v_ref := v
				var lock_b := hud._button("Déverrouiller la porte" if b.locked else "Verrouiller la porte", func():
					b_ref.locked = not b_ref.locked
					Game.world.mark_dirty(v_ref)
					hud._refresh_inspect(), 11)
				if b.locked:
					hud._apply_button_styles(lock_b, true)
				hud.inspect_content.add_child(lock_b)
				# vague 15 : interdire le passage (colons uniquement)
				var forbid_b := hud._button("Autoriser le passage" if b.forbidden else "Interdire le passage", func():
					b_ref.forbidden = not b_ref.forbidden
					Game.world.mark_dirty(v_ref)
					hud._refresh_inspect(), 11)
				if b.forbidden:
					hud._apply_button_styles(forbid_b, true)
				hud.inspect_content.add_child(forbid_b)
			# postes de travail : commandes de fabrication (bills)
			var recipes: Array = b.recipes()
			if not recipes.is_empty():
				hud.inspect_content.add_child(hud._divider())
				hud.inspect_content.add_child(hud._label("COMMANDES DE FABRICATION", 11, HUD.C_GOLD))
				for i in b.bills.size():
					hud.inspect_content.add_child(_bill_row(b, i))
				var avail: Array = []
				for rid in recipes:
					if Game.research.recipe_unlocked(rid):
						avail.append(rid)
				if avail.is_empty():
					hud.inspect_content.add_child(hud._hint("Aucune recette disponible (recherche requise)."))
				else:
					var bq := hud.bills_filter.strip_edges().to_lower()
					var bf := hud._search_box("Filtrer les recettes…", hud.bills_filter, func(txt: String):
						hud.bills_filter = txt
						hud._refresh_inspect())
					hud.inspect_content.add_child(bf)
					var hb2 := HFlowContainer.new()
					hb2.add_theme_constant_override("h_separation", 5)
					hb2.add_theme_constant_override("v_separation", 4)
					for rid in avail:
						if not bq.is_empty() and Defs.RECIPES[rid].name.to_lower().find(bq) < 0:
							continue
						var rid_ref: String = rid
						var ab := hud._button("+ %s" % Defs.RECIPES[rid].name, func():
							b.bills.append({"recipe": rid_ref, "mode": "forever",
								"target_n": 10, "done_n": 0, "paused": false})
							hud._refresh_inspect(), 10)
						ab.tooltip_text = "Ingrédients : %s\nAjoute une commande permanente à ce poste." \
							% _recipe_cost_txt(rid_ref)
						hb2.add_child(ab)
					hud.inspect_content.add_child(hb2)

	var p: Plant = w.plant_at(v)
	if p != null and p.def().kind != "grass":
		hud.inspect_content.add_child(hud._label(p.def().name, 13, HUD.C_GOLD))
		hud._bar("Croiss.", p.growth * 100.0, Color(0.45, 0.84, 0.42))

	var stacks: Array = w.items_at(v)
	for s in stacks:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		var ic := TextureRect.new()
		ic.texture = TexGen.item(s.id, s.quality)
		ic.custom_minimum_size = Vector2(18, 18)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var txt := "%d %s" % [s.n, Defs.ITEMS[s.id].name]
		if s.quality >= 0:
			txt += " · %s" % Defs.quality_name(s.quality)
		if s.is_perishable():
			txt += " · %d j" % maxi(0, int(ceil(s.rot / float(Defs.TICKS_PER_DAY))))
		if s.forbidden:
			txt += " · INTERDIT"
		var l := hud._label(txt, 12, Color(0.70, 0.82, 0.42) if s.id == Defs.ROTTEN
				else (Color(0.88, 0.42, 0.42) if s.forbidden else HUD.C_TEXT))
		hb.add_child(l)
		hud.inspect_content.add_child(hb)
	# vague 15 : autoriser/interdire les objets de la tuile
	if not stacks.is_empty():
		var fb := hud._button("Autoriser les objets" if w.tile_forbidden(v) else "Interdire les objets", func():
			Game.world.set_tile_forbidden(v, not Game.world.tile_forbidden(v))
			hud._refresh_inspect(), 11)
		if w.tile_forbidden(v):
			hud._apply_button_styles(fb, true)
		fb.tooltip_text = "Les colons ignorent les objets interdits (ramassage, repas, matériaux)."
		hud.inspect_content.add_child(fb)

	# vague 11 : salle (rôle + statistiques), sol construit, saleté
	var room: Room = w.room_at(v)
	# une « salle » énorme n'est pas une pièce fermée (zone ouverte cernée de reliefs) : on la masque
	if room != null and room.size_tiles() <= ROOM_MAX_DISPLAY:
		hud.inspect_content.add_child(hud._divider())
		hud.inspect_content.add_child(hud._label("SALLE", 11, HUD.C_GOLD))
		var role_opt := OptionButton.new()
		role_opt.focus_mode = Control.FOCUS_NONE
		var role_keys: Array = Defs.ROOM_ROLES.keys()
		for role_id in role_keys:
			role_opt.add_item(Defs.ROOM_ROLES[role_id].name)
		role_opt.select(maxi(0, role_keys.find(room.role)))
		role_opt.item_selected.connect(func(i: int):
			Game.world.set_room_role(room, str(role_keys[i]))
			hud._refresh_inspect())
		hud.inspect_content.add_child(role_opt)
		hud.inspect_content.add_child(hud._label("Taille %d · Propreté %d %% · Beauté %.0f" % [
				room.size_tiles(), roundi(room.cleanliness() * 100.0), room.beauty()], 11, HUD.C_MUTED))
		hud.inspect_content.add_child(hud._label("Richesse %d · Impressivité %.0f" % [
				roundi(room.wealth()), room.impressiveness()], 11, HUD.C_MUTED))
	var fl_id: int = w.floor_at(v)
	if fl_id >= 0:
		hud.inspect_content.add_child(hud._label("Sol construit : %s" % Defs.FLOORS[fl_id].name, 11, HUD.C_GOLD))
	var fp: Dictionary = w.floor_plan_at(v)
	if not fp.is_empty():
		hud.inspect_content.add_child(hud._label("Chantier de sol : %s" % Defs.FLOORS[int(fp.floor_id)].name,
				11, HUD.C_GOLD))
	var flt: Dictionary = w.filth_at(v)
	if not flt.is_empty():
		hud.inspect_content.add_child(hud._label("Saleté : %s" % Defs.FILTH_TYPES[flt.type].name,
				11, Color(0.88, 0.62, 0.42)))

	hud.inspect_content.add_child(hud._divider())
	var td: Dictionary = Defs.T[w.t_at(v)]
	var sol_txt := "Terrain : %s (fertilité %d%%)" % [td.name, roundi(td.fert * 100.0)]
	if w.in_stock(v):
		sol_txt += " · Zone de stock"
	elif not w.grow_zone_at(v).is_empty():
		sol_txt += " · Zone de culture"
	elif w.pen_zone_at(v).has_area():
		sol_txt += " · Enclos"
	hud.inspect_content.add_child(hud._label(sol_txt, 11, HUD.C_MUTED))

# ================================================================ outils
