class_name HudInspector
extends RefCounted
## Inspecteur : rafraîchissement, colon/animal/raider.
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD


func _init(h: HUD) -> void:
	hud = h


func _build_inspect() -> void:
	hud.inspect_panel = PanelContainer.new()
	hud.inspect_panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 5, 10))
	hud._anchored(hud.inspect_panel, 0.0, 1.0, 0.0, 1.0, 10, -455, 322, -54)
	hud.inspect_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud.inspect_panel.visible = false
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud.inspect_content = VBoxContainer.new()
	hud.inspect_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.inspect_content.add_theme_constant_override("separation", 4)
	scroll.add_child(hud.inspect_content)
	hud.inspect_panel.add_child(scroll)
	hud.ui_root.add_child(hud.inspect_panel)

func _refresh_inspect() -> void:
	for c in hud.inspect_content.get_children():
		c.queue_free()
	var sel = Game.selected
	if sel == null or Game.world == null:
		hud.inspect_panel.visible = false
		return
	hud.inspect_panel.visible = true   # coexiste avec l'Architecte (placé à sa droite)
	if sel is Pawn:
		_inspect_pawn(sel)
	elif sel is Animal:
		var a: Animal = sel
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.animal(a.def_id)
		ic.custom_minimum_size = Vector2(36, 32)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var title := a.display_name()
		if not a.aname.is_empty():
			title += " (%s)" % a.def().name
		if a.baby:
			title += " · Petit"
		var nl := hud._label(title, 15, Color(0.95, 0.38, 0.30) if a.manhunter else HUD.C_GOLD)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(nl)
		hb.add_child(_center_btn(a.pos))
		hud.inspect_content.add_child(hb)
		_bar("Santé", a.hp / float(a.def().hp) * 100.0, Color(0.75, 0.52, 0.35))
		_bar("Faim", a.food, Color(0.45, 0.72, 0.92) if a.food > 30 else Color(0.92, 0.5, 0.24))
		if a.manhunter:
			hud.inspect_content.add_child(hud._label("Bête enragée — attaque à vue !", 11, Color(0.96, 0.42, 0.35)))
		elif a.tamed:
			var status := "Apprivoisé"
			if is_instance_valid(a.master) and not a.master.dead:
				status += " · Maître : %s" % a.master.pname.split(" ")[0]
			hud.inspect_content.add_child(hud._label(status, 11, Color(0.55, 0.85, 0.95)))
			if a.pregnant_until > Game.tick:
				var gd := maxf(0.1, (a.pregnant_until - Game.tick) / float(Defs.TICKS_PER_DAY))
				hud.inspect_content.add_child(hud._label("Gestation : %.1f j avant mise bas" % gd, 11, Color(0.92, 0.78, 0.42)))
			if not a.product_ready.is_empty():
				var pp := []
				for pid in a.product_ready:
					pp.append("%d %s" % [int(a.product_ready[pid]), Defs.ITEMS[pid].name])
				hud.inspect_content.add_child(hud._label("À collecter : %s" % ", ".join(PackedStringArray(pp)), 11, Color(0.60, 0.92, 0.60)))
			var trainable: Array = a.def().get("trainable", [])
			if not trainable.is_empty():
				hud.inspect_content.add_child(hud._divider())
				hud.inspect_content.add_child(hud._label("DRESSAGE", 11, HUD.C_GOLD))
				for act in trainable:
					_bar(Defs.TRAINABLE[act].name, a.train_level(act), Color(0.55, 0.80, 0.96))
			var abtns := HBoxContainer.new()
			abtns.add_theme_constant_override("separation", 6)
			abtns.add_child(hud._button("Annuler abattage" if a.slaughter_flag else "Abattre", func():
				a.slaughter_flag = not a.slaughter_flag
				_refresh_inspect(), 11))
			abtns.add_child(hud._button("Relâcher", func():
				a.release_to_wild()
				_refresh_inspect(), 11))
			hud.inspect_content.add_child(abtns)
		else:
			if a.tame_progress > 0.0 or a.tame_flag:
				_bar("Appriv.", a.tame_progress, Color(0.45, 0.78, 0.95))
			var wbtns := HBoxContainer.new()
			wbtns.add_theme_constant_override("separation", 6)
			wbtns.add_child(hud._button("Annuler chasse" if a.hunt_flag else "Chasser", func():
				a.hunt_flag = not a.hunt_flag
				_refresh_inspect(), 11))
			if a.def().get("tameable", false):
				wbtns.add_child(hud._button("Annuler appriv." if a.tame_flag else "Apprivoiser", func():
					a.tame_flag = not a.tame_flag
					_refresh_inspect(), 11))
			hud.inspect_content.add_child(wbtns)
	elif sel is Raider:
		var r: Raider = sel
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.mechanoid(r.mech_type) if r.mech else TexGen.pawn(r.shirt, r.skin, r.hair, r.hair_style, true, r.appearance())
		ic.custom_minimum_size = Vector2(28, 36)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var title := r.pname if r.mech else ("Pillard" if not (r.surrendered or r.prisoner) else ("Prisonnier" if r.prisoner else "Pillard rendu"))
		if r.friendly:
			title = "Renfort allié"
		elif not r.mech and not r.prisoner and not r.surrendered and r.role != "melee":
			title += " (%s)" % Defs.RAID_TYPES.get(r.role, {}).get("name", r.role)
		var nl := hud._label(title, 15, Color(0.96, 0.45, 0.38) if not r.prisoner else Color(0.62, 0.78, 1.0))
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(nl)
		hb.add_child(_center_btn(r.pos))
		hud.inspect_content.add_child(hb)
		_bar("Santé", r.hp / r.max_hp() * 100.0, Color(0.88, 0.30, 0.25))
		if not r.weapon.is_empty() and Defs.WEAPONS.has(r.weapon):
			hud.inspect_content.add_child(hud._label("Arme : %s" % Defs.WEAPONS[r.weapon].name, 11, HUD.C_MUTED))
		if r.role == "sappers" and r.explosives > 0:
			hud.inspect_content.add_child(hud._label("Explosifs : %d charge(s)" % r.explosives, 11, Color(0.96, 0.68, 0.30)))
		if r.role == "siege" and r.siege_until > Game.tick:
			hud.inspect_content.add_child(hud._label("Bombardement au mortier en cours !", 11, Color(0.96, 0.48, 0.28)))
		if r.friendly:
			var days_left: float = maxf(0.0, (r.leave_at - Game.tick) / float(Defs.TICKS_PER_DAY))
			hud.inspect_content.add_child(hud._label("Combat pour la colonie — repart dans %.1f j" % days_left, 11, Color(0.55, 0.75, 0.95)))
		if r.prisoner:
			_bar("Faim", r.food, Color(0.45, 0.72, 0.92) if r.food > 30 else Color(0.92, 0.5, 0.24))
			hud.inspect_content.add_child(hud._divider())
			hud.inspect_content.add_child(hud._label("Captivité", 11, HUD.C_GOLD))
			var info := "Repas reçus : %d — chance de recrutement : %d %%"
			var chance := 0.30 + 0.10 * mini(r.feedings, 3) + (0.15 if r.food > 60.0 else 0.0)
			hud.inspect_content.add_child(hud._label(info % [r.feedings, roundi(chance * 100.0)], 11, HUD.C_MUTED))
			var raider_ref: Raider = r
			var btns := HBoxContainer.new()
			btns.add_theme_constant_override("separation", 5)
			var recruit_b := hud._button("Recruter", func():
				if not Game.recruit_prisoner(raider_ref):
					hud.show_toast("Refuse pour l'instant… (une tentative toutes les 5 h)")
				_refresh_inspect(), 11)
			btns.add_child(recruit_b)
			var ransom_b := hud._button("Rançon (+75)", func():
				Game.ransom_prisoner(raider_ref)
				Game.deselect(), 11)
			btns.add_child(ransom_b)
			var release_b := hud._button("Libérer", func():
				Game.release_prisoner(raider_ref)
				Game.deselect()
				hud.show_toast("Le prisonnier a été libéré, il s'en va."), 11)
			btns.add_child(release_b)
			hud.inspect_content.add_child(btns)
			var btns2 := HBoxContainer.new()
			btns2.add_theme_constant_override("separation", 5)
			var exec_b := hud._button("Exécuter", func():
				Game.execute_prisoner(raider_ref)
				Game.deselect(), 11)
			btns2.add_child(exec_b)
			var car := Game.trading_caravan()
			if car != null:
				var sell_b := hud._button("Vendre à caravane", func():
					Game.sell_prisoner_to_caravan(car, raider_ref)
					Game.deselect(), 11)
				btns2.add_child(sell_b)
			hud.inspect_content.add_child(btns2)
		elif r.surrendered:
			hud.inspect_content.add_child(hud._label("S'est rendu — capturable.", 12, Color(0.9, 0.88, 0.8)))
			var has_bed := false
			for idx in Game.world.bcat("prison"):   # index des lits de prison (entrées périmées possibles)
				var b: Building = Game.world.buildings.get(idx)
				if b != null and not b.blueprint and b.def().get("prison", false):
					has_bed = true
					break
			if has_bed:
				hud.inspect_content.add_child(hud._label("Un colon viendra le mener au lit de prison (Manutention).", 11, Color(0.55, 0.90, 0.55)))
			else:
				hud.inspect_content.add_child(hud._label("Construisez un Lit de prison (Architecte → Mobilier) pour le capturer.", 11, Color(0.95, 0.75, 0.4)))
		elif r.fleeing:
			hud.inspect_content.add_child(hud._label("Fuit le combat !", 12, Color(1.0, 0.72, 0.42)))
	elif sel is Caravan:
		var cv: Caravan = sel
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.pawn(cv.shirt, Color.from_hsv(0.07, 0.4, 0.6),
			Color(0.2, 0.16, 0.1), 1, false)
		ic.custom_minimum_size = Vector2(28, 36)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var nl := hud._label("Caravane — %s" % Defs.FACTIONS[cv.faction].name, 15, HUD.C_GOLD)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(nl)
		hb.add_child(_center_btn(cv.pos))
		hud.inspect_content.add_child(hb)
		if cv.is_trading():
			var left: float = maxf(0.0, (cv.trade_until - Game.tick) / float(Defs.TICKS_PER_DAY))
			hud.inspect_content.add_child(hud._label("En séance d'échange — repart dans %.1f jour(s)." % left, 11, HUD.C_MUTED))
			hud.inspect_content.add_child(hud._button("Commercer", func():
				hud.open_trade(cv), 12))
		elif cv.state == "arrive":
			hud.inspect_content.add_child(hud._label("La caravane approche de la colonie…", 11, HUD.C_MUTED))
		else:
			hud.inspect_content.add_child(hud._label("La caravane plie bagage.", 11, HUD.C_MUTED))
	elif sel is Visitor:
		var vis: Visitor = sel
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var ic := TextureRect.new()
		ic.texture = TexGen.pawn(vis.shirt, vis.skin, vis.hair, vis.hair_style, false, vis.appearance())
		ic.custom_minimum_size = Vector2(28, 36)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(ic)
		var nl := hud._label("Visiteur — %s" % vis.pname.split(" ")[0], 15, HUD.C_GOLD)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(nl)
		hb.add_child(_center_btn(vis.pos))
		hud.inspect_content.add_child(hb)
		_bar("Faim", vis.food, Color(0.45, 0.72, 0.92) if vis.food > 30 else Color(0.92, 0.5, 0.24))
		hud.inspect_content.add_child(hud._label("Un manœuvre l'apportera à manger s'il a faim.", 11, HUD.C_MUTED))
	elif sel is Vector2i:
		hud._inspect_tile(sel)
	else:
		hud.inspect_panel.visible = false

func _center_btn(tile_pos: Vector2) -> Button:
	var b := Button.new()
	b.icon = TexGen.ui_icon("target")
	b.tooltip_text = "Centrer la caméra"
	b.custom_minimum_size = Vector2(26, 26)
	hud._apply_button_styles(b, false)
	b.pressed.connect(func():
		if hud.view != null:
			hud.view.get_viewport().get_camera_2d().position = tile_pos * Defs.TILE)
	return b

func _inspect_pawn(p: Pawn) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", HUD.style_panel(Color(0.08, 0.09, 0.11), HUD.C_GOLD, 4, 3))
	var icon := TextureRect.new()
	icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style(), p.appearance())
	icon.custom_minimum_size = Vector2(38, 38)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(icon)
	head.add_child(frame)

	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 2)
	names.add_child(hud._label(p.pname, 15, HUD.C_GOLD))
	var task: String = {"chop": "Abat un arbre", "mine": "Mine la roche", "harvest": "Récolte",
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
			"drug": "Consomme une drogue", "destroy_hive": "Détruit une ruche !"}.get(p.job.get("kind", ""), "Inactif")
	if not p.break_id.is_empty():
		task = "Crise : %s !" % Defs.MENTAL_BREAKS[p.break_id].name
	elif p.drafted and p.job.is_empty():
		task = "Mobilisé — en attente d'ordres"
	names.add_child(hud._label(task, 12, Color(0.62, 0.84, 1.0)))
	head.add_child(names)
	head.add_child(_center_btn(p.pos))
	hud.inspect_content.add_child(head)
	hud.inspect_content.add_child(hud._divider())

	_bar("Faim", p.needs.food, Color(0.88, 0.56, 0.25))
	_bar("Repos", p.needs.rest, Color(0.36, 0.58, 0.92))
	_bar("Joie", p.needs.get("joy", 75.0), Color(0.82, 0.52, 0.78) if p.needs.get("joy", 75.0) > 30 else Color(0.90, 0.40, 0.30))
	_bar("Humeur", p.mood, Color(0.82, 0.78, 0.30) if p.mood > 50 else Color(0.88, 0.34, 0.30))
	_bar("Santé", p.hp, Color(0.45, 0.84, 0.42))
	# besoins d'environnement (vague 11)
	_bar("Confort", p.needs.get("comfort", 70.0), Color(0.62, 0.68, 0.88))
	_bar("Beauté", p.needs.get("beauty", 60.0), Color(0.55, 0.82, 0.62))
	_bar("Extérieur", p.needs.get("outdoors", 70.0), Color(0.72, 0.80, 0.42))
	_bar("Espace", p.needs.get("space", 70.0), Color(0.80, 0.62, 0.44))

	var mob := roundi(p.health.mobility_factor() * 100.0)
	var man := roundi(p.health.manipulation_factor() * 100.0)
	var cap_txt := "Mobilité %d%% · Manip. %d%%" % [mob, man]
	if p.health.pain > 0.01:
		cap_txt += " · Douleur %d%%" % mini(100, roundi(p.health.pain))
	hud.inspect_content.add_child(hud._label(cap_txt, 10,
			Color(0.95, 0.55, 0.42) if (mob < 90 or man < 90 or p.health.pain > 0.15) else HUD.C_MUTED))

	# mobilisation (draft)
	if Game.selected_pawns.size() > 1:
		hud.inspect_content.add_child(hud._label("Escouade sélectionnée : %d colons (Maj+Clic)" % Game.selected_pawns.size(), 11, HUD.C_GOLD))
	var pawn_ref: Pawn = p
	var draft_btn := hud._button(("Démobiliser (R)" if p.drafted else "Mobiliser (R)"), func():
		Game.toggle_draft(pawn_ref), 12)
	if p.drafted:
		hud._apply_button_styles(draft_btn, true)
	hud.inspect_content.add_child(draft_btn)
	if p.drafted:
		var dh := hud._label("Clic droit sur la carte : déplacer · attaquer · soigner", 10, Color(0.62, 0.78, 1.0))
		dh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dh.custom_minimum_size = Vector2(290, 0)
		hud.inspect_content.add_child(dh)

	# inventaire : arme équipée + munitions
	hud.inspect_content.add_child(hud._divider())
	hud.inspect_content.add_child(hud._label("INVENTAIRE", 11, HUD.C_GOLD))
	var inv_row := HBoxContainer.new()
	inv_row.add_theme_constant_override("separation", 6)
	if p.has_ranged_weapon():
		var wic := TextureRect.new()
		wic.texture = TexGen.item(p.weapon_def().get("item", Defs.WOOD), p.weapon_quality)
		wic.custom_minimum_size = Vector2(20, 20)
		wic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		wic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		inv_row.add_child(wic)
		var wname := hud._label(p.weapon_name(), 12, HUD.C_TEXT)
		wname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inv_row.add_child(wname)
		var ammo_id: String = p.weapon_def().get("ammo", "")
		if ammo_id == Defs.AMMO:
			var aic := TextureRect.new()
			aic.texture = TexGen.item(Defs.AMMO)
			aic.custom_minimum_size = Vector2(14, 14)
			aic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			aic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			inv_row.add_child(aic)
			inv_row.add_child(hud._label(str(p.ammo_pouch), 12, Color(0.95, 0.8, 0.4) if p.ammo_pouch > 0 else Color(0.95, 0.45, 0.38)))
	else:
		inv_row.add_child(hud._label("Arme : poings (mêlée)", 12, HUD.C_MUTED))
	hud.inspect_content.add_child(inv_row)
	if p.has_ranged_weapon():
		hud.inspect_content.add_child(hud._button("Déposer l'arme", func():
			pawn_ref.unequip_weapon()
			_refresh_inspect(), 11))
	# vêtements portés (avec usure) — vague 15 : retrait possible
	if not p.apparel.is_empty():
		hud.inspect_content.add_child(hud._label("VÊTEMENTS & GEAR", 11, HUD.C_GOLD))
		var slot_names := {"head": "Tête", "torso": "Torse", "legs": "Jambes", "belt": "Ceinture"}
		for slot in ["head", "torso", "legs", "belt"]:
			var slot_ref: String = slot
			var a: Dictionary = p.apparel.get(slot, {})
			if a.is_empty() or a.get("hp", 0.0) <= 0.0:
				continue
			var ad: Dictionary = Defs.APPAREL.get(a.get("id", ""), {})
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var lbl := hud._label("%s — %s (%d %%)" % [slot_names.get(slot, slot),
					ad.get("name", str(a.get("id", ""))),
					roundi(a.get("hp", 0.0) / ad.get("hp", 60.0) * 100.0)], 10, HUD.C_MUTED)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)
			row.add_child(hud._button("Retirer", func():
				pawn_ref.drop_apparel(slot_ref)
				_refresh_inspect(), 10))
			hud.inspect_content.add_child(row)

	if not p.health.hediffs.is_empty():
		hud.inspect_content.add_child(hud._divider())
		hud.inspect_content.add_child(hud._label("AFFECTIONS", 11, HUD.C_GOLD))
		for h in p.health.hediffs:
			var hl := hud._label("• %s — %s (%d)" % [h.name(),
					PawnHealth.PART_LABEL.get(h.part, "?"), roundi(h.severity)], 11,
					h.def().get("c", HUD.C_TEXT))
			hud.inspect_content.add_child(hl)
	# vague 14 : substances — stock, tolérance, dépendance, bouton « Prendre »
	var has_stock := false
	for drug_id in Defs.DRUGS:
		if Game.world != null and Game.world.total_item(drug_id) > 0:
			has_stock = true
			break
	if has_stock or not p.addictions.is_empty():
		hud.inspect_content.add_child(hud._divider())
		hud.inspect_content.add_child(hud._label("SUBSTANCES", 11, HUD.C_GOLD))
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
			var lbl := hud._label(line, 10,
					Color(0.95, 0.62, 0.48) if p.addictions.has(did) else HUD.C_MUTED)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)
			var take := hud._button("Prendre", func():
				if Game.take_items_global(did, 1) > 0:
					pawn_ref.take_drug(did)
					_refresh_inspect(), 10)
			take.custom_minimum_size = Vector2(58, 20)
			take.disabled = stock <= 0
			row.add_child(take)
			hud.inspect_content.add_child(row)
	if Game.world != null and Game.world.total_item(Defs.BIONIC_PART) > 0:
		var bio_btn := hud._button("Poser prothèse bionique (%d dispo)" % Game.world.total_item(Defs.BIONIC_PART), func():
			Game.install_bionic_on(pawn_ref)
			_refresh_inspect(), 11)
		hud.inspect_content.add_child(bio_btn)

	hud.inspect_content.add_child(hud._divider())
	hud.inspect_content.add_child(hud._label("COMPÉTENCES", 11, HUD.C_GOLD))
	var skills_grid := GridContainer.new()
	skills_grid.columns = 2
	skills_grid.add_theme_constant_override("h_separation", 12)
	skills_grid.add_theme_constant_override("v_separation", 3)
	for sk in Defs.SKILLS:
		var sk_d: Dictionary = p.skills.get(sk, {"lv": 0, "xp": 0.0})
		var lv: int = sk_d.get("lv", 0)
		var xp_need: float = 800.0 + lv * 300.0
		var xp_frac: float = clampf(float(sk_d.get("xp", 0.0)) / xp_need, 0.0, 1.0)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var skl := hud._label(Defs.SKILLS[sk], 11, HUD.C_TEXT)
		skl.custom_minimum_size = Vector2(78, 0)
		row.add_child(skl)
		row.add_child(hud._mini_bar(28, 6, xp_frac, Color(0.45, 0.72, 0.95)))
		var lvv := hud._label(str(lv), 11, HUD.C_GOLD if lv >= 8 else HUD.C_TEXT)
		lvv.custom_minimum_size = Vector2(16, 0)
		lvv.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(lvv)
		var pas: int = p.passion(sk)
		for i in pas:
			var fic := TextureRect.new()
			fic.texture = TexGen.passion_icon(pas >= 2)
			fic.custom_minimum_size = Vector2(9, 11)
			fic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			fic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			fic.tooltip_text = "Passion : XP ×1.5 (ou ×2.25 si double)"
			row.add_child(fic)
		skills_grid.add_child(row)
	hud.inspect_content.add_child(skills_grid)

	# --- histoire & personnalité (vague 2)
	hud.inspect_content.add_child(hud._divider())
	hud.inspect_content.add_child(hud._label("HISTOIRE", 11, HUD.C_GOLD))
	var bd: Dictionary = Defs.BACKSTORIES.get(p.backstory, {})
	if not bd.is_empty():
		var bl := hud._label("%s — %d ans" % [bd.get("name", "?"), int(p.age)], 12, HUD.C_TEXT)
		bl.tooltip_text = bd.get("desc", "")
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.custom_minimum_size = Vector2(290, 0)
		hud.inspect_content.add_child(bl)
	if not p.traits.is_empty():
		var tflow := HFlowContainer.new()
		tflow.add_theme_constant_override("separation", 4)
		for t in p.traits:
			var td: Dictionary = Defs.TRAITS.get(t, {})
			var tl := hud._label(td.get("name", t), 11, Color(0.72, 0.85, 1.0))
			tl.tooltip_text = td.get("desc", "")
			tflow.add_child(tl)
		hud.inspect_content.add_child(tflow)

	# --- relations sociales (vague 2)
	var has_others := false
	for o in Game.pawns:
		if o != p and not o.dead:
			has_others = true
	if has_others and Game.social != null:
		hud.inspect_content.add_child(hud._divider())
		hud.inspect_content.add_child(hud._label("SOCIAL", 11, HUD.C_GOLD))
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
			hud.inspect_content.add_child(hud._label(txt, 11,
				Color(0.48, 0.88, 0.50) if op >= 0 else Color(0.94, 0.44, 0.40)))

	if not p.thoughts.is_empty():
		hud.inspect_content.add_child(hud._divider())
		hud.inspect_content.add_child(hud._label("PENSÉES", 11, HUD.C_GOLD))
		for t in p.thoughts:
			var m: int = Defs.THOUGHTS[t].mood
			hud.inspect_content.add_child(hud._label("%s (%+d)" % [Defs.THOUGHTS[t].name, m], 11,
					Color(0.48, 0.88, 0.50) if m >= 0 else Color(0.94, 0.44, 0.40)))

func _bar(title: String, value: float, col: Color) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var tl := hud._label(title, 11, HUD.C_MUTED)
	tl.custom_minimum_size = Vector2(54, 0)
	hb.add_child(tl)
	hb.add_child(hud._mini_bar(178, 10, clampf(value, 0, 100) / 100.0, col))
	var l := hud._label("%d" % roundi(value), 11, HUD.C_TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.custom_minimum_size = Vector2(26, 0)
	hb.add_child(l)
	hud.inspect_content.add_child(hb)
