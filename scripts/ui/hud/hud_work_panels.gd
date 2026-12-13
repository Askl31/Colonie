class_name HudWorkPanels
extends RefCounted
## Panneaux Travail et Planning.
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD


func _init(h: HUD) -> void:
	hud = h


func _build_work_panel() -> void:
	hud.work_panel = PanelContainer.new()
	hud.work_panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 6, 12))
	hud._anchored(hud.work_panel, 0.5, 1.0, 0.5, 1.0, -380, -450, 380, -54)
	hud.work_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud.work_panel.visible = false
	hud.work_content = VBoxContainer.new()
	hud.work_content.add_theme_constant_override("separation", 4)
	hud.work_panel.add_child(hud.work_content)
	hud.ui_root.add_child(hud.work_panel)

func _work_panel_sig() -> String:
	var parts: Array[String] = []
	for p: Pawn in Game.pawns:
		var sk_sum := 0
		for sk in p.skills:
			sk_sum += int(p.skills[sk].get("lv", 0))
		parts.append("%d:%s:%d:%s" % [p.id, "D" if p.dead else "A", sk_sum, p.outfit])
	return "|".join(parts)

func _rebuild_work_panel() -> void:
	if not hud.work_panel.visible:
		return
	hud._last_work_sig = _work_panel_sig()
	for c in hud.work_content.get_children():
		c.queue_free()
	var work_hdr := HBoxContainer.new()
	work_hdr.add_theme_constant_override("separation", 10)
	var wtitle := hud._label("TRAVAIL — PRIORITÉS MANUELLES", 14, HUD.C_GOLD)
	wtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	work_hdr.add_child(wtitle)
	var auto_b := hud._button("Auto (compétences)", func():
		for p: Pawn in Game.pawns:
			if not p.dead:
				p.assign_smart_priorities()
		_rebuild_work_panel()
		hud.show_toast("Priorités alignées sur les compétences et passions."), 11)
	auto_b.set_meta("pad_x", 8)
	auto_b.set_meta("pad_y", 2)
	hud._apply_button_styles(auto_b, false)
	auto_b.tooltip_text = "Recalculer automatiquement les priorités selon les compétences et passions."
	work_hdr.add_child(auto_b)
	hud.work_content.add_child(work_hdr)
	var hint := hud._hint("1 = priorité max · 4 = jamais · Flamme = passion (XP ×1.5 / ×2.25) · + = compétences du colon.")
	hint.custom_minimum_size = Vector2(720, 0)
	hud.work_content.add_child(hint)
	hud.work_content.add_child(hud._divider())

	var grid := GridContainer.new()
	grid.columns = 1 + Game.pawns.size()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 2)
	grid.add_child(hud._label("Métier", 11, HUD.C_MUTED))
	for p in Game.pawns:
		var p_col_ref: Pawn = p
		var exp_on: bool = hud._expanded_pawns.get(p.id, false)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		var icon := TextureRect.new()
		icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style(), p.appearance())
		icon.custom_minimum_size = Vector2(20, 20)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(icon)
		hb.add_child(hud._label(p.pname.split(" ")[0], 12, HUD.C_TEXT))
		var exp_b := hud._button("▾" if exp_on else "+", func():
			hud._expanded_pawns[p_col_ref.id] = not hud._expanded_pawns.get(p_col_ref.id, false)
			_rebuild_work_panel(), 10)
		exp_b.set_meta("pad_x", 4)
		exp_b.set_meta("pad_y", 1)
		exp_b.custom_minimum_size = Vector2(22, 20)
		exp_b.tooltip_text = "Déplier / replier l'arborescence détaillée de %s" % p.pname
		hud._apply_button_styles(exp_b, exp_on)
		hb.add_child(exp_b)
		grid.add_child(hb)

	for work in Defs.WORK_ORDER:
		var wl := hud._label(Defs.WORKS[work].name, 12, HUD.C_TEXT)
		wl.custom_minimum_size = Vector2(130, 0)
		grid.add_child(wl)
		for p in Game.pawns:
			var pawn_ref: Pawn = p
			var work_ref: String = work
			var pri: int = p.priorities.get(work, 4)
			var col := Color(0.42, 0.92, 0.48) if pri == 1 else (
					Color(0.68, 0.88, 0.42) if pri == 2 else (
					Color(0.92, 0.78, 0.34) if pri == 3 else Color(0.48, 0.46, 0.42)))
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.text = str(pri)
			b.tooltip_text = "%s — %s : priorité %d" % [p.pname, Defs.WORKS[work].name, pri]
			b.add_theme_font_size_override("font_size", 12)
			b.add_theme_color_override("font_color", col)
			b.add_theme_color_override("font_hover_color", Color.WHITE)
			b.custom_minimum_size = Vector2(54, 21)
			b.add_theme_stylebox_override("normal", HUD.style_button(Color(0.08, 0.09, 0.105, 0.95), Color(0.30, 0.28, 0.24), 4, 1))
			b.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_BORDER_HOVER, 4, 1))
			b.add_theme_stylebox_override("pressed", HUD.style_button(HUD.C_CARD_ACT, HUD.C_GOLD, 4, 1))
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			b.pressed.connect(func():
				var cur: int = pawn_ref.priorities.get(work_ref, 4)
				pawn_ref.priorities[work_ref] = (cur + 1) if cur < 4 else 1
				hud._rebuild_panels())
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 2)
			cell.add_child(b)
			# flamme(s) de passion pour la compétence de ce métier
			var sk_id = Defs.WORKS[work].get("skill", null)
			if sk_id != null and not str(sk_id).is_empty():
				var pas: int = p.passion(sk_id)
				for i in pas:
					var fic := TextureRect.new()
					fic.texture = TexGen.passion_icon(pas >= 2)
					fic.custom_minimum_size = Vector2(9, 11)
					fic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					fic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					fic.tooltip_text = "Passion « %s » : apprentissage accéléré" % Defs.SKILLS[sk_id]
					cell.add_child(fic)
			grid.add_child(cell)
	hud.work_content.add_child(grid)
	# arborescence détaillée des colons dépliés (vague 8)
	var expanded_list: Array = []
	for p: Pawn in Game.pawns:
		if not p.dead and hud._expanded_pawns.get(p.id, false):
			expanded_list.append(p)
	if not expanded_list.is_empty():
		hud.work_content.add_child(hud._divider())
		var tree_scroll := ScrollContainer.new()
		tree_scroll.custom_minimum_size = Vector2(730, 175)
		tree_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 6)
		for p: Pawn in expanded_list:
			var p_ref: Pawn = p
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_CARD, HUD.C_BORDER, 4, 6))
			var cv := VBoxContainer.new()
			cv.add_theme_constant_override("separation", 4)
			var hdr := HBoxContainer.new()
			hdr.add_theme_constant_override("separation", 8)
			hdr.add_child(hud._label("Arborescence — %s (%d ans · tenue : %s)" % [
				p.pname, int(p.age), Game.outfits.get(p.outfit, {}).get("name", p.outfit)], 12, HUD.C_GOLD))
			cv.add_child(hdr)
			var tgrid := GridContainer.new()
			tgrid.columns = 3
			tgrid.add_theme_constant_override("h_separation", 8)
			tgrid.add_theme_constant_override("v_separation", 3)
			for work in Defs.WORK_ORDER:
				var w_ref: String = work
				var wd: Dictionary = Defs.WORKS[work]
				var sk_id = wd.get("skill", null)
				var sk_txt: String = wd.name
				if sk_id != null and not str(sk_id).is_empty():
					sk_txt += " (%s %d)" % [Defs.SKILLS[sk_id], p.skill_lv(sk_id)]
				var row_hb := HBoxContainer.new()
				row_hb.add_theme_constant_override("separation", 4)
				var pri: int = p.priorities.get(work, 4)
				var pb := hud._button("%d" % pri, func():
					var cpri: int = p_ref.priorities.get(w_ref, 4)
					p_ref.priorities[w_ref] = (cpri + 1) if cpri < 4 else 1
					_rebuild_work_panel(), 10)
				pb.set_meta("pad_x", 4)
				pb.set_meta("pad_y", 1)
				pb.custom_minimum_size = Vector2(24, 20)
				hud._apply_button_styles(pb, false)
				row_hb.add_child(pb)
				var lbl := hud._label(sk_txt, 10, HUD.C_TEXT if p.outfit_allows(work) else Color(0.92, 0.50, 0.35))
				lbl.custom_minimum_size = Vector2(195, 0)
				lbl.clip_text = true
				row_hb.add_child(lbl)
				tgrid.add_child(row_hb)
			cv.add_child(tgrid)
			card.add_child(cv)
			tv.add_child(card)
		tree_scroll.add_child(tv)
		hud.work_content.add_child(tree_scroll)

# ---------------------------------------------------------------- Planning : grille 24 h par colon

const SCHED_COLORS := [Color(0.34, 0.34, 0.36), Color(0.38, 0.66, 0.34),
	Color(0.30, 0.50, 0.85), Color(0.80, 0.45, 0.72)]

const SCHED_NAMES := ["Libre", "Travail", "Sommeil", "Loisir"]

func _build_schedule_panel() -> void:
	hud.schedule_panel = PanelContainer.new()
	hud.schedule_panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 6, 12))
	hud._anchored(hud.schedule_panel, 0.5, 1.0, 0.5, 1.0, -470, -330, 470, -54)
	hud.schedule_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud.schedule_panel.visible = false
	hud.schedule_content = VBoxContainer.new()
	hud.schedule_content.add_theme_constant_override("separation", 6)
	hud.schedule_panel.add_child(hud.schedule_content)
	hud.ui_root.add_child(hud.schedule_panel)

func _rebuild_schedule_panel() -> void:
	if not hud.schedule_panel.visible:
		return
	for c in hud.schedule_content.get_children():
		c.queue_free()
	hud.schedule_content.add_child(hud._label("PLANNING — 24 HEURES", 14, HUD.C_GOLD))
	var hint := hud._hint("Cliquez sur un bloc d'heure : Libre → Travail → Sommeil → Loisir.")
	hint.custom_minimum_size = Vector2(840, 0)
	hud.schedule_content.add_child(hint)
	# légende
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 12)
	for i in 4:
		var lh := HBoxContainer.new()
		lh.add_theme_constant_override("separation", 4)
		var sw := ColorRect.new()
		sw.color = SCHED_COLORS[i]
		sw.custom_minimum_size = Vector2(12, 12)
		lh.add_child(sw)
		lh.add_child(hud._label(SCHED_NAMES[i], 11, HUD.C_MUTED))
		legend.add_child(lh)
	hud.schedule_content.add_child(legend)
	hud.schedule_content.add_child(hud._divider())

	var grid := GridContainer.new()
	grid.columns = 2 + 24
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 3)
	# en-têtes d'heures
	grid.add_child(hud._label("", 10, HUD.C_MUTED))
	grid.add_child(hud._label("", 10, HUD.C_MUTED))
	for h in 24:
		var hl := hud._label("%02d" % h, 9, HUD.C_GOLD if h in [0, 6, 12, 18, 22] else HUD.C_MUTED)
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hl.custom_minimum_size = Vector2(26, 0)
		grid.add_child(hl)
	# une ligne par colon
	for p in Game.pawns:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		var icon := TextureRect.new()
		icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style(), p.appearance())
		icon.custom_minimum_size = Vector2(20, 20)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hb.add_child(icon)
		hb.add_child(hud._label(p.pname.split(" ")[0], 11, HUD.C_TEXT))
		grid.add_child(hb)
		# indicateur de la tranche en cours
		var now_l := hud._label("▶", 10, HUD.C_GOLD)
		now_l.visible = false
		grid.add_child(now_l)
		for h in 24:
			var pawn_ref: Pawn = p
			var hour_ref := h
			var val: int = p.schedule[h] if h < p.schedule.size() else 1
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(26, 22)
			b.tooltip_text = "%s — %02dh : %s" % [p.pname, h, SCHED_NAMES[val]]
			b.add_theme_stylebox_override("normal", HUD.style_button(
				SCHED_COLORS[val].darkened(0.25), SCHED_COLORS[val], 2, 1))
			b.add_theme_stylebox_override("hover", HUD.style_button(
				SCHED_COLORS[val].lightened(0.18), HUD.C_GOLD, 2, 1))
			b.add_theme_stylebox_override("pressed", HUD.style_button(
				SCHED_COLORS[val].lightened(0.10), HUD.C_GOLD, 2, 1))
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			b.pressed.connect(func():
				var cur: int = pawn_ref.schedule[hour_ref] if hour_ref < pawn_ref.schedule.size() else 1
				pawn_ref.schedule[hour_ref] = (cur + 1) % 4
				hud._rebuild_panels())
			grid.add_child(b)
			if h == int(Game.hour()):
				now_l.visible = true
	hud.schedule_content.add_child(grid)

# ---------------------------------------------------------------- Animaux (vague 6)
