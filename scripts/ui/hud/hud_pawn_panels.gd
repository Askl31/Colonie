class_name HudPawnPanels
extends RefCounted
## Panneaux Animaux, Accès (restrictions) et Tenues (assignations).
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD


func _init(h: HUD) -> void:
	hud = h


func _build_animals_panel() -> void:
	var t := HudStyle.tab_panel(hud, "animals", "ANIMAUX DE LA COLONIE", "L")
	hud.animals_panel = t.panel
	hud.animals_content = t.content
	hud.animals_search = hud._search_box("Filtrer par nom ou espèce…", hud.animals_filter, func(txt: String):
		hud.animals_filter = txt
		_rebuild_animals_panel())
	hud.animals_search.custom_minimum_size = Vector2(240, 26)
	t.extra.add_child(hud.animals_search)

func _rebuild_animals_panel() -> void:
	if not hud.animals_panel.visible:
		return
	HudStyle.clear_children(hud.animals_content)
	var q := hud.animals_filter.strip_edges().to_lower()
	var tamed_all := 0
	var tamed_list: Array = []
	for a: Animal in Game.animals:
		if not a.dead and a.tamed:
			tamed_all += 1
			if q.is_empty() or a.display_name().to_lower().find(q) >= 0 or a.def().name.to_lower().find(q) >= 0:
				tamed_list.append(a)
	if tamed_list.is_empty():
		HudStyle.tab_set_mode(hud.animals_panel, "S", true)
		HudStyle.tab_set_subtitle(hud.animals_panel, "")
		if tamed_all == 0:
			hud.animals_content.add_child(HudStyle.empty_state(hud, "Aucun animal apprivoisé.",
				"Utilisez Ordres → Apprivoiser sur la faune sauvage, ou achetez du bétail aux caravanes."))
		else:
			hud.animals_content.add_child(HudStyle.empty_state(hud, "Aucun animal ne correspond au filtre.",
				"Effacez le champ de recherche pour revoir les %d animaux." % tamed_all))
		return
	HudStyle.tab_set_mode(hud.animals_panel, "L", false)
	HudStyle.tab_set_subtitle(hud.animals_panel,
		"Bétail & compagnons (%d) — les animaux de garde protègent le camp ; créez un Enclos (Zones) pour contenir les troupeaux." % tamed_list.size())
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 5)
	for hdr in ["Animal", "Espèce", "Santé", "Faim", "Dressage", "Statut", "Actions"]:
		grid.add_child(hud._label(hdr, HudStyle.FS_SMALL, HUD.C_MUTED))
	for a: Animal in tamed_list:
		var a_ref: Animal = a
		var nhb := HBoxContainer.new()
		nhb.add_theme_constant_override("separation", 5)
		var ic := TextureRect.new()
		ic.texture = TexGen.animal(a.def_id)
		ic.custom_minimum_size = Vector2(22, 18)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		nhb.add_child(ic)
		var nb := hud._button(a.display_name(), func():
			Game.select(a_ref)
			if hud.view != null:
				hud.view.get_viewport().get_camera_2d().position = a_ref.pos * Defs.TILE, HudStyle.FS_SMALL)
		nb.custom_minimum_size = Vector2(105, 24)
		nhb.add_child(nb)
		grid.add_child(nhb)
		grid.add_child(hud._label(a.def().name + (" (petit)" if a.baby else ""), HudStyle.FS_SMALL, HUD.C_TEXT))
		grid.add_child(hud._label("%d%%" % roundi(a.hp / float(a.def().hp) * 100.0), HudStyle.FS_SMALL,
			Color(0.45, 0.85, 0.45) if a.hp > float(a.def().hp) * 0.5 else Color(0.95, 0.45, 0.35)))
		grid.add_child(hud._label("%d%%" % roundi(a.food), HudStyle.FS_SMALL,
			Color(0.45, 0.72, 0.92) if a.food > 30.0 else Color(0.95, 0.52, 0.28)))
		# dressage
		var tr_parts: Array = []
		for act in a.def().get("trainable", []):
			var lv := roundi(a.train_level(act))
			tr_parts.append("%s %d%%" % [Defs.TRAINABLE[act].name.substr(0, 5), lv])
		grid.add_child(hud._label(", ".join(PackedStringArray(tr_parts)) if not tr_parts.is_empty() else "—", HudStyle.FS_SMALL,
			Color(0.70, 0.88, 1.0) if not tr_parts.is_empty() else HUD.C_MUTED))
		# statut (gestation / produit / enclos)
		var st_parts: Array = []
		if a.pregnant_until > Game.tick:
			var gd := maxf(0.1, (a.pregnant_until - Game.tick) / float(Defs.TICKS_PER_DAY))
			st_parts.append("Pleine (%.1f j)" % gd)
		if not a.product_ready.is_empty():
			for pid in a.product_ready:
				st_parts.append("%d %s" % [int(a.product_ready[pid]), Defs.ITEMS[pid].name])
		if Game.world.pen_zone_at(a.tile()).has_area():
			st_parts.append("Enclos")
		grid.add_child(hud._label(", ".join(PackedStringArray(st_parts)) if not st_parts.is_empty() else "Libre", HudStyle.FS_SMALL, HUD.C_TEXT))
		# actions
		var ahb := HBoxContainer.new()
		ahb.add_theme_constant_override("separation", 4)
		var sb := hud._button("Annuler abatt." if a.slaughter_flag else "Abattre", func():
			a_ref.slaughter_flag = not a_ref.slaughter_flag
			_rebuild_animals_panel(), HudStyle.FS_SMALL)
		if a.slaughter_flag:
			hud._apply_button_styles(sb, true)
		ahb.add_child(sb)
		var rb := hud._button("Relâcher", func():
			a_ref.release_to_wild()
			_rebuild_animals_panel(), HudStyle.FS_SMALL)
		ahb.add_child(rb)
		grid.add_child(ahb)
	hud.animals_content.add_child(grid)

# ---------------------------------------------------------------- Restrictions de zones (vague 6)

func _build_restrictions_panel() -> void:
	var t := HudStyle.tab_panel(hud, "restrictions", "RESTRICTIONS DE ZONES", "M")
	hud.restrictions_panel = t.panel
	hud.restrictions_content = t.content
	HudStyle.tab_set_subtitle(hud.restrictions_panel,
		"Définissez une zone autorisée pour confiner le travail d'un colon (dormir, manger et défendre restent prioritaires).")

func _rebuild_restrictions_panel() -> void:
	if not hud.restrictions_panel.visible:
		return
	HudStyle.clear_children(hud.restrictions_content)
	var alive_n := 0
	for p: Pawn in Game.pawns:
		if not p.dead:
			alive_n += 1
	HudStyle.tab_set_mode(hud.restrictions_panel, "M" if alive_n > 0 else "S", alive_n == 0)
	if alive_n == 0:
		hud.restrictions_content.add_child(HudStyle.empty_state(hud, "Aucun colon à restreindre.",
			"Les colons vivants apparaîtront ici : choisissez-leur une zone autorisée."))
		return
	for p: Pawn in Game.pawns:
		if p.dead:
			continue
		var p_ref: Pawn = p
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style(), p.appearance())
		ic.custom_minimum_size = Vector2(22, 22)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var nl := hud._label(p.pname, HudStyle.FS_SMALL, HUD.C_TEXT)
		nl.custom_minimum_size = Vector2(150, 0)
		hb.add_child(nl)
		var ztxt := "Partout" if p.allowed_zones.is_empty() else ("%d zone%s autorisée%s" % [
			p.allowed_zones.size(), "s" if p.allowed_zones.size() > 1 else "",
			"s" if p.allowed_zones.size() > 1 else ""])
		var zl := hud._label(ztxt, HudStyle.FS_SMALL, HUD.C_MUTED if p.allowed_zones.is_empty() else Color(0.55, 0.85, 1.0))
		zl.custom_minimum_size = Vector2(145, 0)
		hb.add_child(zl)
		var set_b := hud._button("+ Zone autorisée", func():
			Game.select(p_ref)
			hud._set_tool({"kind": "zone_restrict", "pawn": p_ref})
			hud._toggle_menu("restrictions"), HudStyle.FS_SMALL)
		hb.add_child(set_b)
		var clr_b := hud._button("Tout autoriser", func():
			p_ref.allowed_zones.clear()
			_rebuild_restrictions_panel()
			if hud.view != null:
				hud.view.zones_layer.queue_redraw(), HudStyle.FS_SMALL)
		clr_b.disabled = p.allowed_zones.is_empty()
		hb.add_child(clr_b)
		hud.restrictions_content.add_child(hb)

# ---------------------------------------------------------------- Assign / Tenues (vague 8)

func _build_assign_panel() -> void:
	var t := HudStyle.tab_panel(hud, "assign", "TENUES & UNIFORMES (ASSIGN)", "L", 0.45)
	hud.assign_panel = t.panel
	hud.assign_content = t.content
	HudStyle.tab_set_subtitle(hud.assign_panel,
		"Assignez une tenue à chaque colon. Certains profils bloquent un métier si les pièces requises manquent.")

func _rebuild_assign_panel() -> void:
	if not hud.assign_panel.visible:
		return
	HudStyle.clear_children(hud.assign_content)
	var oids := Game.outfits.keys()
	var grid := GridContainer.new()
	grid.columns = 2 + oids.size()
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 4)
	grid.add_child(hud._label("Colon", HudStyle.FS_SMALL, HUD.C_MUTED))
	for oid in oids:
		grid.add_child(hud._label(Game.outfits[oid].name, HudStyle.FS_SMALL, HUD.C_GOLD))
	grid.add_child(hud._label("État", HudStyle.FS_SMALL, HUD.C_MUTED))
	for p: Pawn in Game.pawns:
		if p.dead:
			continue
		var p_ref: Pawn = p
		var nhb := HBoxContainer.new()
		nhb.add_theme_constant_override("separation", 5)
		var ic := TextureRect.new()
		ic.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style(), p.appearance())
		ic.custom_minimum_size = Vector2(20, 20)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		nhb.add_child(ic)
		var nl := hud._label(p.pname.split(" ")[0], HudStyle.FS_SMALL, HUD.C_TEXT)
		nl.custom_minimum_size = Vector2(85, 0)
		nhb.add_child(nl)
		grid.add_child(nhb)
		for oid in oids:
			var oid_ref: String = oid
			var active: bool = p.outfit == oid
			var b := hud._button("✓" if active else "·", func():
				p_ref.outfit = oid_ref
				_rebuild_assign_panel()
				if hud.work_panel.visible:
					hud._rebuild_work_panel(), HudStyle.FS_SMALL)
			b.custom_minimum_size = Vector2(72, 24)
			b.tooltip_text = Game.outfits[oid].get("desc", "")
			if active:
				hud._apply_button_styles(b, true)
			grid.add_child(b)
		var ok := p.outfit_satisfied()
		var st_l := hud._label("Conforme" if ok else "Incomplet", HudStyle.FS_SMALL,
			Color(0.45, 0.88, 0.48) if ok else Color(0.95, 0.62, 0.28))
		grid.add_child(st_l)
	hud.assign_content.add_child(grid)
	hud.assign_content.add_child(hud._divider())
	hud.assign_content.add_child(hud._label("ÉDITION DES TENUES (PIÈCES REQUISES)", HudStyle.FS_SMALL, HUD.C_GOLD))
	var piece_ids := ["shirt_cloth", "pants_cloth", "cap_leather", "vest_leather"]
	for oid in oids:
		if oid == "anything":
			continue
		var oid_ref: String = oid
		var od: Dictionary = Game.outfits[oid]
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		var ol := hud._label(od.name, HudStyle.FS_SMALL, HUD.C_TEXT)
		ol.custom_minimum_size = Vector2(95, 0)
		hb.add_child(ol)
		for pid in piece_ids:
			var pid_ref: String = pid
			var has_p: bool = pid in od.get("req", [])
			var pb := hud._button(("✓ " if has_p else "") + Defs.APPAREL[pid].name, func():
				var req: Array = Game.outfits[oid_ref].get("req", [])
				if pid_ref in req:
					req.erase(pid_ref)
				else:
					req.append(pid_ref)
				Game.outfits[oid_ref]["req"] = req
				_rebuild_assign_panel(), HudStyle.FS_SMALL)
			if has_p:
				hud._apply_button_styles(pb, true)
			hb.add_child(pb)
		var gw: String = od.get("gate_work", "")
		if not gw.is_empty():
			hb.add_child(hud._label("→ %s" % Defs.WORKS.get(gw, {}).get("name", gw), HudStyle.FS_SMALL, HUD.C_MUTED))
		hud.assign_content.add_child(hb)
	if Game.world != null:
		var eq_btn := hud._button("Équiper les tenues depuis le stock", func():
			var tot := 0
			for p: Pawn in Game.pawns:
				tot += Game.equip_outfit_from_stock(p)
			hud.show_toast("%d vêtement(s) équipé(s) depuis le stock." % tot if tot > 0 else "Aucune pièce disponible en stock.")
			_rebuild_assign_panel(), HudStyle.FS_SMALL)
		hud.assign_content.add_child(eq_btn)

	# vague 14 : politique de drogues par colon (usage automatique)
	hud.assign_content.add_child(hud._divider())
	hud.assign_content.add_child(hud._label("POLITIQUE DE DROGUES", HudStyle.FS_SMALL, HUD.C_GOLD))
	var dhint := hud._hint("Cochez les drogues que chaque colon peut consommer de lui-même (manque, humeur). Les produits marqués « dépendance » créent un sevrage.")
	dhint.custom_minimum_size = Vector2.ZERO
	hud.assign_content.add_child(dhint)
	for p: Pawn in Game.pawns:
		if p.dead:
			continue
		var p_ref: Pawn = p
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		var nl := hud._label(p.pname.split(" ")[0], HudStyle.FS_SMALL, HUD.C_TEXT)
		nl.custom_minimum_size = Vector2(85, 0)
		hb.add_child(nl)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("separation", 4)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for drug_id in Defs.DRUGS:
			var did: String = drug_id
			var active: bool = p_ref.drug_policy.get(did, false)
			var pb := hud._button(("✓ " if active else "") + Defs.DRUGS[did].name, func():
				p_ref.drug_policy[did] = not p_ref.drug_policy.get(did, false)
				_rebuild_assign_panel(), HudStyle.FS_SMALL)
			if active:
				hud._apply_button_styles(pb, true)
			pb.tooltip_text = "%s — dépendance : %s" % [Defs.DRUGS[did].name,
				"oui" if Defs.DRUGS[did].get("addictive", false) else "non"]
			flow.add_child(pb)
		hb.add_child(flow)
		hud.assign_content.add_child(hb)

# ---------------------------------------------------------------- Historique (vague 8)
