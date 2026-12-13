class_name HudWorkPanels
extends RefCounted
## Panneaux Travail et Planning.
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD

const PRI_NAMES := ["maximale", "haute", "normale", "jamais"]
const ROW_BG := Color(0.08, 0.09, 0.105, 0.95)
const ROW_BG_HL := Color(0.15, 0.16, 0.20, 0.98)
const ROW_BORDER := Color(0.30, 0.28, 0.24)
const ROW_BORDER_HL := Color(0.62, 0.55, 0.38)


func _init(h: HUD) -> void:
	hud = h


static func _pri_color(pri: int) -> Color:
	return Color(0.42, 0.92, 0.48) if pri == 1 else (
			Color(0.68, 0.88, 0.42) if pri == 2 else (
			Color(0.92, 0.78, 0.34) if pri == 3 else Color(0.58, 0.55, 0.50)))

func _portrait(p: Pawn, sz: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style(), p.appearance())
	icon.custom_minimum_size = Vector2(sz, sz)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return icon

func _build_work_panel() -> void:
	var t := HudStyle.tab_panel(hud, "work", "TRAVAIL — PRIORITÉS MANUELLES", "L", 0.40)
	hud.work_panel = t.panel
	hud.work_content = t.content
	HudStyle.tab_set_subtitle(hud.work_panel,
		"Cliquez une case pour changer la priorité · Flamme = passion (XP ×1,5 / ×2,25) · + = compétences du colon.")
	var auto_b := hud._button("Auto (compétences)", func():
		for p: Pawn in Game.pawns:
			if not p.dead:
				p.assign_smart_priorities()
		_rebuild_work_panel()
		hud.show_toast("Priorités alignées sur les compétences et passions."), HudStyle.FS_SMALL)
	auto_b.set_meta("pad_x", 8)
	auto_b.set_meta("pad_y", 2)
	hud._apply_button_styles(auto_b, false)
	auto_b.tooltip_text = "Recalculer automatiquement les priorités selon les compétences et passions."
	t.extra.add_child(auto_b)

func _work_panel_sig() -> String:
	var parts: Array[String] = []
	for p: Pawn in Game.pawns:
		var sk_sum := 0
		for sk in p.skills:
			sk_sum += int(p.skills[sk].get("lv", 0))
		parts.append("%d:%s:%d:%s" % [p.id, "D" if p.dead else "A", sk_sum, p.outfit])
	return "|".join(parts)

func _row_style(btn: Button, hl: bool) -> void:
	btn.add_theme_stylebox_override("normal", HUD.style_button(
			ROW_BG_HL if hl else ROW_BG, ROW_BORDER_HL if hl else ROW_BORDER, 4, 1))

func _row_label_style(on: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ROW_BG_HL if on else Color(0, 0, 0, 0)
	sb.border_color = ROW_BORDER_HL if on else Color(0, 0, 0, 0)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(2)
	return sb

func _set_row_hl(lbl_panel: PanelContainer, btns: Array, on: bool) -> void:
	lbl_panel.add_theme_stylebox_override("panel", _row_label_style(on))
	for b: Button in btns:
		_row_style(b, on)

func _rebuild_work_panel() -> void:
	if not hud.work_panel.visible:
		return
	hud._last_work_sig = _work_panel_sig()
	HudStyle.clear_children(hud.work_content)
	# légende des priorités (mêmes couleurs que les cases)
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 14)
	legend.add_child(hud._label("Priorité :", HudStyle.FS_SMALL, HUD.C_MUTED))
	for i in 4:
		var lh := HBoxContainer.new()
		lh.add_theme_constant_override("separation", 4)
		lh.add_child(hud._label(str(i + 1), HudStyle.FS_LABEL, _pri_color(i + 1)))
		lh.add_child(hud._label(PRI_NAMES[i], HudStyle.FS_SMALL, HUD.C_TEXT))
		legend.add_child(lh)
	hud.work_content.add_child(legend)

	var grid := GridContainer.new()
	grid.columns = 1 + Game.pawns.size()
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 3)
	grid.add_child(hud._label("Métier", HudStyle.FS_SMALL, HUD.C_MUTED))
	for p in Game.pawns:
		var p_col_ref: Pawn = p
		var exp_on: bool = hud.expanded_pawns.get(p.id, false)
		var hb := VBoxContainer.new()
		hb.add_theme_constant_override("separation", 1)
		hb.add_child(_portrait(p, 20))
		var nm := hud._label(p.pname.split(" ")[0], HudStyle.FS_SMALL, HUD.C_TEXT)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.tooltip_text = p.pname
		nm.mouse_filter = Control.MOUSE_FILTER_STOP
		hb.add_child(nm)
		var exp_b := hud._button("▾" if exp_on else "+", func():
			hud.expanded_pawns[p_col_ref.id] = not hud.expanded_pawns.get(p_col_ref.id, false)
			_rebuild_work_panel(), HudStyle.FS_SMALL)
		exp_b.set_meta("pad_x", 4)
		exp_b.set_meta("pad_y", 1)
		exp_b.custom_minimum_size = Vector2(22, 20)
		exp_b.tooltip_text = "Déplier / replier l'arborescence détaillée de %s" % p.pname
		hud._apply_button_styles(exp_b, exp_on)
		hb.add_child(exp_b)
		grid.add_child(hb)

	for work in Defs.WORK_ORDER:
		var wd: Dictionary = Defs.WORKS[work]
		var sk_id = wd.get("skill", null)
		var lp := PanelContainer.new()
		lp.add_theme_stylebox_override("panel", _row_label_style(false))
		var wl := hud._label(wd.name, HudStyle.FS_SMALL, HUD.C_TEXT)
		wl.custom_minimum_size = Vector2(150, 0)
		lp.add_child(wl)
		lp.tooltip_text = "%s%s" % [wd.name, (" — compétence : %s" % Defs.SKILLS[sk_id])
				if sk_id != null and not str(sk_id).is_empty() else " — sans compétence associée"]
		grid.add_child(lp)
		var row_btns: Array = []
		for p in Game.pawns:
			var pawn_ref: Pawn = p
			var work_ref: String = work
			var pri: int = p.priorities.get(work, 4)
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.text = str(pri)
			b.tooltip_text = "%s — %s : priorité %d (%s)" % [p.pname, wd.name, pri, PRI_NAMES[clampi(pri, 1, 4) - 1]]
			b.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
			b.add_theme_color_override("font_color", _pri_color(pri))
			b.add_theme_color_override("font_hover_color", Color.WHITE)
			b.custom_minimum_size = Vector2(50, 21)
			_row_style(b, false)
			b.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_BORDER_HOVER, 4, 1))
			b.add_theme_stylebox_override("pressed", HUD.style_button(HUD.C_CARD_ACT, HUD.C_GOLD, 4, 1))
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			b.pressed.connect(func():
				var cur: int = pawn_ref.priorities.get(work_ref, 4)
				pawn_ref.priorities[work_ref] = (cur + 1) if cur < 4 else 1
				hud._rebuild_panels())
			row_btns.append(b)
			b.mouse_entered.connect(_set_row_hl.bind(lp, row_btns, true))
			b.mouse_exited.connect(_set_row_hl.bind(lp, row_btns, false))
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 2)
			cell.alignment = BoxContainer.ALIGNMENT_CENTER
			cell.add_child(b)
			# flamme(s) de passion pour la compétence de ce métier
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
		lp.mouse_entered.connect(_set_row_hl.bind(lp, row_btns, true))
		lp.mouse_exited.connect(_set_row_hl.bind(lp, row_btns, false))
	hud.work_content.add_child(grid)
	# arborescence détaillée des colons dépliés (vague 8)
	var expanded_list: Array = []
	for p: Pawn in Game.pawns:
		if not p.dead and hud.expanded_pawns.get(p.id, false):
			expanded_list.append(p)
	if not expanded_list.is_empty():
		hud.work_content.add_child(hud._divider())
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
				p.pname, int(p.age), Game.outfits.get(p.outfit, {}).get("name", p.outfit)], HudStyle.FS_SMALL, HUD.C_GOLD))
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
					_rebuild_work_panel(), HudStyle.FS_SMALL)
				pb.set_meta("pad_x", 4)
				pb.set_meta("pad_y", 1)
				pb.custom_minimum_size = Vector2(24, 20)
				hud._apply_button_styles(pb, false)
				row_hb.add_child(pb)
				var lbl := hud._label(sk_txt, HudStyle.FS_SMALL, HUD.C_TEXT if p.outfit_allows(work) else Color(0.92, 0.50, 0.35))
				lbl.custom_minimum_size = Vector2(210, 0)
				lbl.tooltip_text = sk_txt if p.outfit_allows(work) else sk_txt + " — bloqué par la tenue"
				row_hb.add_child(lbl)
				tgrid.add_child(row_hb)
			cv.add_child(tgrid)
			card.add_child(cv)
			tv.add_child(card)
		hud.work_content.add_child(tv)

# ---------------------------------------------------------------- Planning : grille 24 h par colon

const SCHED_COLORS := [Color(0.34, 0.34, 0.36), Color(0.38, 0.66, 0.34),
	Color(0.30, 0.50, 0.85), Color(0.80, 0.45, 0.72)]

const SCHED_NAMES := ["Libre", "Travail", "Sommeil", "Loisir"]

func _build_schedule_panel() -> void:
	var t := HudStyle.tab_panel(hud, "schedule", "PLANNING — 24 HEURES", "M")
	hud.schedule_panel = t.panel
	hud.schedule_content = t.content
	HudStyle.tab_set_subtitle(hud.schedule_panel,
		"Cliquez sur un bloc d'heure : Libre → Travail → Sommeil → Loisir.")

func _rebuild_schedule_panel() -> void:
	if not hud.schedule_panel.visible:
		return
	HudStyle.clear_children(hud.schedule_content)
	# légende
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 14)
	for i in 4:
		var lh := HBoxContainer.new()
		lh.add_theme_constant_override("separation", 4)
		var sw := ColorRect.new()
		sw.color = SCHED_COLORS[i]
		sw.custom_minimum_size = Vector2(12, 12)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lh.add_child(sw)
		lh.add_child(hud._label(SCHED_NAMES[i], HudStyle.FS_SMALL, HUD.C_TEXT))
		legend.add_child(lh)
	hud.schedule_content.add_child(legend)

	var now_h := int(Game.hour())
	var grid := GridContainer.new()
	grid.columns = 1 + 24
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 3)
	# en-têtes d'heures (heure actuelle en évidence)
	grid.add_child(hud._label("", HudStyle.FS_SMALL, HUD.C_MUTED))
	for h in 24:
		var is_now := h == now_h
		var hl := hud._label("%02d" % h, HudStyle.FS_SMALL, Color.WHITE if is_now else (
				HUD.C_GOLD if h in [0, 6, 12, 18, 22] else HUD.C_MUTED))
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hl.custom_minimum_size = Vector2(23, 0)
		if is_now:
			hl.tooltip_text = "Heure actuelle"
		grid.add_child(hl)
	# une ligne par colon
	for p in Game.pawns:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		hb.add_child(_portrait(p, 20))
		var nl := hud._label(p.pname.split(" ")[0], HudStyle.FS_SMALL, HUD.C_TEXT)
		nl.custom_minimum_size = Vector2(70, 0)
		nl.tooltip_text = p.pname
		nl.mouse_filter = Control.MOUSE_FILTER_STOP
		hb.add_child(nl)
		grid.add_child(hb)
		for h in 24:
			var pawn_ref: Pawn = p
			var hour_ref := h
			var val: int = p.schedule[h] if h < p.schedule.size() else 1
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(23, 22)
			b.tooltip_text = "%s — %02dh : %s" % [p.pname, h, SCHED_NAMES[val]]
			b.add_theme_stylebox_override("normal", HUD.style_button(
				SCHED_COLORS[val].darkened(0.25), Color.WHITE if h == now_h else SCHED_COLORS[val], 2, 1))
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
	hud.schedule_content.add_child(grid)
