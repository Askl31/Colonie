class_name HudInfoPanels
extends RefCounted
## Panneaux Historique, Stats, Recherche, Factions et Quêtes.
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD


func _init(h: HUD) -> void:
	hud = h


class StatsGraph extends Control:
	## Tracé multi-séries de l'évolution de la colonie (nourriture, pop, argent, réputation).
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.075, 0.085, 0.10, 0.96))
		draw_rect(r, Color(0.39, 0.36, 0.30, 0.8), false, 1.0)
		var pad_l := 12.0
		var pad_r := 12.0
		var pad_t := 12.0
		var pad_b := 18.0
		var gw := maxf(20.0, size.x - pad_l - pad_r)
		var gh := maxf(20.0, size.y - pad_t - pad_b)
		for g in 5:
			var gy := pad_t + gh * float(g) / 4.0
			draw_line(Vector2(pad_l, gy), Vector2(pad_l + gw, gy), Color(0.30, 0.32, 0.36, 0.45), 1.0)
		var pts: Array = Game.stats_history
		if pts.is_empty():
			draw_string(ThemeDB.fallback_font, Vector2(pad_l + 8, size.y * 0.5),
				"En attente d'échantillons (collecte toutes les 6 h).", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.66, 0.64, 0.59))
			return
		var series := [
			["food", Color(0.42, 0.86, 0.46), 10.0],
			["pop", Color(0.45, 0.78, 0.98), 4.0],
			["silver", Color(0.95, 0.80, 0.34), 100.0],
			["goodwill", Color(0.94, 0.52, 0.48), 50.0],
		]
		for s in series:
			var key: String = s[0]
			var col: Color = s[1]
			var min_v := 0.0 if key != "goodwill" else -100.0
			var max_v := float(s[2])
			for pt: Dictionary in pts:
				max_v = maxf(max_v, float(pt.get(key, 0)))
				min_v = minf(min_v, float(pt.get(key, 0)))
			var span := maxf(1.0, max_v - min_v)
			if pts.size() == 1:
				var ny := pad_t + gh * (1.0 - clampf((float(pts[0].get(key, 0)) - min_v) / span, 0.0, 1.0))
				draw_circle(Vector2(pad_l + 4.0, ny), 3.5, col)
			else:
				var line := PackedVector2Array()
				for i in pts.size():
					var nx := pad_l + gw * float(i) / float(pts.size() - 1)
					var ny := pad_t + gh * (1.0 - clampf((float(pts[i].get(key, 0)) - min_v) / span, 0.0, 1.0))
					line.append(Vector2(nx, ny))
				draw_polyline(line, col, 2.0, true)

# ================================================================ fabrique de style

func _build_history_panel() -> void:
	var t := HudStyle.tab_panel(hud, "history", "HISTORIQUE DE LA COLONIE (H)", "M", 0.40)
	hud.history_panel = t.panel
	hud.history_content = t.content

func _rebuild_history_panel() -> void:
	if not hud.history_panel.visible:
		return
	HudStyle.clear_children(hud.history_content)
	var fbar := HFlowContainer.new()
	fbar.add_theme_constant_override("h_separation", 5)
	fbar.add_theme_constant_override("v_separation", 4)
	for fe in [["all", "Tout"], ["raid", "Raids"], ["death", "Morts"], ["quest", "Quêtes"],
			["research", "Recherche"], ["animal", "Animaux"], ["trade", "Commerce"], ["info", "Colonie"]]:
		var fid: String = fe[0]
		var fb := hud._button(fe[1], func():
			hud.history_filter = fid
			_rebuild_history_panel(), HudStyle.FS_SMALL)
		if hud.history_filter == fid:
			hud._apply_button_styles(fb, true)
		fbar.add_child(fb)
	hud.history_content.add_child(fbar)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 4)
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var shown := 0
	for i in range(Game.history.size() - 1, -1, -1):
		var e: Dictionary = Game.history[i]
		if hud.history_filter != "all" and e.get("type", "info") != hud.history_filter:
			continue
		var d_num: int = 1 + int((int(e.get("tick", 0)) + 6.0 * Defs.TICKS_PER_HOUR) / Defs.TICKS_PER_DAY)
		var tcol := HUD.C_TEXT
		match e.get("type", "info"):
			"raid":
				tcol = Color(0.96, 0.45, 0.38)
			"death":
				tcol = Color(0.92, 0.30, 0.30)
			"quest":
				tcol = Color(0.95, 0.80, 0.34)
			"research":
				tcol = Color(0.50, 0.80, 0.98)
			"animal":
				tcol = Color(0.58, 0.88, 0.50)
			"trade":
				tcol = Color(0.90, 0.78, 0.45)
		var rl := hud._label("Jour %d · %s" % [d_num, e.get("text", "")], HudStyle.FS_SMALL, tcol)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lv.add_child(rl)
		shown += 1
	if shown == 0:
		lv.add_child(HudStyle.empty_state(hud, "Aucun événement dans cette catégorie.",
			"Choisissez « Tout » pour voir l'ensemble du journal."))
	hud.history_content.add_child(lv)

# ---------------------------------------------------------------- Stats (vague 8)

func _build_stats_panel() -> void:
	var t := HudStyle.tab_panel(hud, "stats", "STATISTIQUES DANS LE TEMPS", "M")
	hud.stats_panel = t.panel
	hud.stats_content = t.content

func _rebuild_stats_panel() -> void:
	if not hud.stats_panel.visible:
		return
	HudStyle.clear_children(hud.stats_content)
	HudStyle.tab_set_subtitle(hud.stats_panel,
		"Échantillons relevés toutes les 6 heures (%d points enregistrés)." % Game.stats_history.size())
	var rc := Game.resource_counts()
	var gw := 0.0
	if Game.factions != null:
		for fid in ["tribe", "merchants", "empire"]:
			gw += float(Game.factions.goodwill.get(fid, 0.0))
		gw /= 3.0
	var legend := HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", 16)
	legend.add_child(hud._label("● Nourriture : %d" % int(rc.get("food", 0)), HudStyle.FS_SMALL, Color(0.42, 0.86, 0.46)))
	legend.add_child(hud._label("● Population : %d" % Game.pawns.size(), HudStyle.FS_SMALL, Color(0.45, 0.78, 0.98)))
	legend.add_child(hud._label("● Argent : %d" % Game.silver_count(), HudStyle.FS_SMALL, Color(0.95, 0.80, 0.34)))
	legend.add_child(hud._label("● Réputation : %+d" % roundi(gw), HudStyle.FS_SMALL, Color(0.94, 0.52, 0.48)))
	hud.stats_content.add_child(legend)
	var graph := StatsGraph.new()
	graph.custom_minimum_size = Vector2(0, 230)
	graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.stats_content.add_child(graph)
	graph.queue_redraw()

# ---------------------------------------------------------------- Recherche

func _build_research_panel() -> void:
	var t := HudStyle.tab_panel(hud, "research", "RECHERCHE", "L", 0.30)
	hud.research_panel = t.panel
	hud.research_content = t.content
	hud.research_panel.set_meta("branch", "")

func _research_branches() -> Dictionary:
	var branches := {}
	for nid in Defs.RESEARCH_TREE:
		var br: String = Defs.RESEARCH_TREE[nid].branch
		if not branches.has(br):
			branches[br] = []
		branches[br].append(nid)
	return branches

func _rebuild_research_panel() -> void:
	if not hud.research_panel.visible or Game.research == null:
		return
	HudStyle.clear_children(hud.research_content)
	# projet en cours
	if Game.research.current.is_empty():
		HudStyle.tab_set_subtitle(hud.research_panel,
			"Sélectionnez un projet : un colon au métier Recherche y travaillera sur un Banc de recherche.")
	else:
		HudStyle.tab_set_subtitle(hud.research_panel, "")
		var node: Dictionary = Defs.RESEARCH_TREE[Game.research.current]
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		hb.add_child(hud._label("Projet : %s" % node.name, HudStyle.FS_BODY, HUD.C_TEXT))
		var frac := clampf(Game.research.progress / float(node.cost), 0.0, 1.0)
		hb.add_child(hud._mini_bar(200, 10, frac, Color(0.45, 0.72, 0.95)))
		var pct := hud._label("%d %%" % roundi(frac * 100.0), HudStyle.FS_SMALL, HUD.C_GOLD)
		pct.custom_minimum_size = Vector2(48, 0)
		hb.add_child(pct)
		hb.add_child(hud._label("%d / %d points" % [roundi(Game.research.progress), int(node.cost)], HudStyle.FS_SMALL, HUD.C_MUTED))
		hud.research_content.add_child(hb)
	var branches := _research_branches()
	var sel: String = hud.research_panel.get_meta("branch", "")
	if sel != "" and not branches.has(sel):
		sel = ""
	# sélecteur de branche (évite de tout faire défiler)
	var fbar := HFlowContainer.new()
	fbar.add_theme_constant_override("h_separation", 5)
	fbar.add_theme_constant_override("v_separation", 4)
	var tot_done := 0
	var tot_all := 0
	for br in branches:
		for nid in branches[br]:
			tot_all += 1
			if Game.research.is_done(nid):
				tot_done += 1
	var all_b := hud._button("Toutes %d/%d" % [tot_done, tot_all], func():
		hud.research_panel.set_meta("branch", "")
		_rebuild_research_panel(), HudStyle.FS_SMALL)
	if sel == "":
		hud._apply_button_styles(all_b, true)
	fbar.add_child(all_b)
	for br in branches:
		var done_n := 0
		for nid in branches[br]:
			if Game.research.is_done(nid):
				done_n += 1
		var br_ref: String = br
		var bb := hud._button("%s %d/%d" % [br, done_n, branches[br].size()], func():
			hud.research_panel.set_meta("branch", br_ref)
			_rebuild_research_panel(), HudStyle.FS_SMALL)
		if sel == br:
			hud._apply_button_styles(bb, true)
		fbar.add_child(bb)
	hud.research_content.add_child(fbar)
	# arbre par branches
	var grid := GridContainer.new()
	grid.columns = 4 if sel == "" else 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	for br in branches:
		if sel != "" and br != sel:
			continue
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 5)
		col.add_child(hud._label(br.to_upper(), HudStyle.FS_SMALL, HUD.C_GOLD))
		for nid in branches[br]:
			col.add_child(_research_node_button(nid))
		if sel != "":
			# branche unique : nœuds répartis sur 3 colonnes
			for ch in col.get_children():
				if ch is Button:
					col.remove_child(ch)
					grid.add_child(ch)
			col.queue_free()
		else:
			grid.add_child(col)
	hud.research_content.add_child(grid)

func _research_node_button(nid: String) -> Button:
	var node: Dictionary = Defs.RESEARCH_TREE[nid]
	var done_n: bool = Game.research.is_done(nid)
	var avail: bool = Game.research.can_research(nid)
	var cur: bool = Game.research.current == nid
	var req_names: Array[String] = []
	for req in node.get("requires", []):
		req_names.append(str(Defs.RESEARCH_TREE.get(req, {}).get("name", req)))
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = false
	b.custom_minimum_size = Vector2(190, 0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var marker := "✔ " if done_n else ("▶ " if cur else ("• " if avail else "○ "))
	var line2 := "Terminé" if done_n else ("%d points" % int(node.cost))
	if not done_n and not avail and not req_names.is_empty():
		line2 += " · requiert " + ", ".join(PackedStringArray(req_names))
	b.text = marker + node.name + "\n" + line2
	b.tooltip_text = "%s\nCoût : %d points%s\n%s" % [node.name, node.cost,
		("\nRequiert : %s" % ", ".join(PackedStringArray(req_names))) if not req_names.is_empty() else "",
		node.get("desc", "")]
	b.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
	var col := Color(0.62, 0.80, 0.62) if done_n else (Color(0.62, 0.84, 1.0) if avail else Color(0.66, 0.62, 0.56))
	b.add_theme_color_override("font_color", HUD.C_GOLD if cur else col)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", col)
	b.add_theme_stylebox_override("normal", HUD.style_button(Color(0.075, 0.085, 0.10, 0.95),
			HUD.C_GOLD if cur else HUD.C_BORDER, 6, 3))
	b.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_GOLD if avail else HUD.C_BORDER, 6, 3))
	b.add_theme_stylebox_override("pressed", HUD.style_button(HUD.C_CARD_ACT, HUD.C_GOLD, 6, 3))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if avail:
		var nid_ref := nid
		b.pressed.connect(func():
			Game.research.set_current(nid_ref)
			_rebuild_research_panel())
	return b

# ---------------------------------------------------------------- Factions

func _build_faction_panel() -> void:
	var t := HudStyle.tab_panel(hud, "factions", "FACTIONS & DIPLOMATIE", "S")
	hud.faction_panel = t.panel
	hud.faction_content = t.content

func _rebuild_faction_panel() -> void:
	if not hud.faction_panel.visible or Game.factions == null:
		return
	HudStyle.clear_children(hud.faction_content)
	HudStyle.tab_set_subtitle(hud.faction_panel, "Trésorerie : %d argent" % Game.silver_count())
	for fid in Defs.FACTIONS:
		var d: Dictionary = Defs.FACTIONS[fid]
		var gw: float = Game.factions.get_goodwill(fid)
		var hostile: bool = Game.factions.is_hostile(fid)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", HUD.style_panel(Color(0.13, 0.14, 0.165, 0.95), HUD.C_BORDER, 4, 7))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var dot := ColorRect.new()
		dot.color = d.c
		dot.custom_minimum_size = Vector2(12, 12)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(dot)
		hb.add_child(hud._label(d.name, HudStyle.FS_BODY, HUD.C_TEXT))
		var tag := "HOSTILE" if hostile else ("Alliée" if gw > 60 else "Neutre")
		hb.add_child(hud._label(tag, HudStyle.FS_SMALL, Color(0.94, 0.42, 0.36) if hostile else Color(0.55, 0.85, 0.55)))
		v.add_child(hb)
		var gwb := HBoxContainer.new()
		gwb.add_theme_constant_override("separation", 6)
		var gl := hud._label("Opinion", HudStyle.FS_SMALL, HUD.C_MUTED)
		gl.custom_minimum_size = Vector2(54, 0)
		gwb.add_child(gl)
		gwb.add_child(hud._mini_bar(140, 8, clampf((gw + 100.0) / 200.0, 0.0, 1.0),
			Color(0.94, 0.42, 0.36) if gw < 0 else Color(0.55, 0.85, 0.55)))
		gwb.add_child(hud._label("%+.0f" % gw, HudStyle.FS_SMALL, HUD.C_TEXT))
		v.add_child(gwb)
		if not hostile:
			var hb2 := HBoxContainer.new()
			hb2.add_theme_constant_override("separation", 6)
			var fid_ref: String = fid
			var gift_b := hud._button("Cadeau (−50 argent, +10)", func():
				if not Game.factions.send_gift(fid_ref):
					hud.show_toast("Pas assez d'argent pour un cadeau.")
				_rebuild_faction_panel(), HudStyle.FS_SMALL)
			hb2.add_child(gift_b)
			if fid == "merchants":
				var rein_b := hud._button("Renforts (−200)", func():
					if not Game.factions.request_reinforcements():
						hud.show_toast("Renforts refusés (opinion ≥ 20 et 200 argent requis).")
					_rebuild_faction_panel(), HudStyle.FS_SMALL)
				hb2.add_child(rein_b)
			v.add_child(hb2)
		card.add_child(v)
		hud.faction_content.add_child(card)
	hud.faction_content.add_child(hud._divider())
	# marchand orbital (recherche)
	var orbital_ok: bool = Game.research.is_done("orbital_beacon")
	var orb := hud._button(("Appeler le marchand orbital (−100 argent)" if orbital_ok
			else "Marchand orbital : recherche « Balise orbitale » requise"), func():
		if not Game.call_orbital_trader():
			hud.show_toast("Impossible d'appeler le marchand orbital (recherche ou argent).")
		_rebuild_faction_panel(), HudStyle.FS_SMALL)
	if not orbital_ok:
		orb.disabled = true
	hud.faction_content.add_child(orb)

# ---------------------------------------------------------------- Quêtes

func _build_quest_panel() -> void:
	var t := HudStyle.tab_panel(hud, "quests", "QUÊTES", "S")
	hud.quest_panel = t.panel
	hud.quest_content = t.content

func _rebuild_quest_panel() -> void:
	if not hud.quest_panel.visible or Game.quests == null:
		return
	HudStyle.clear_children(hud.quest_content)
	HudStyle.tab_set_mode(hud.quest_panel, "S", Game.quests.active.is_empty())
	if Game.quests.active.is_empty():
		hud.quest_content.add_child(HudStyle.empty_state(hud, "Aucune quête active.",
			"De nouvelles offres arrivent via les factions tous les 2 à 4 jours — gardez de bonnes relations (onglet Fact.)."))
		return
	for q in Game.quests.active:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", HUD.style_panel(Color(0.13, 0.14, 0.165, 0.95), HUD.C_BORDER, 4, 7))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		v.add_child(hud._label(q.title, HudStyle.FS_BODY, HUD.C_GOLD))
		var desc := hud._label(q.desc, HudStyle.FS_SMALL, HUD.C_MUTED)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2.ZERO
		v.add_child(desc)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var days_left: float = (q.deadline - Game.tick) / float(Defs.TICKS_PER_DAY)
		hb.add_child(hud._label("Récompense : %d argent · opinion +%d" % [q.reward_silver, q.reward_goodwill], HudStyle.FS_SMALL, HUD.C_TEXT))
		hb.add_child(hud._label("Délai : %.1f j" % maxf(0.0, days_left), HudStyle.FS_SMALL,
			Color(0.92, 0.72, 0.35) if days_left < 1.5 else HUD.C_MUTED))
		v.add_child(hb)
		if q.type == "delivery":
			var have: int = Game.world.total_item(q.item)
			var q_ref: Dictionary = q
			var del_b := hud._button("Livrer (%d/%d)" % [have, q.n], func():
				if not Game.quests.try_deliver(q_ref):
					hud.show_toast("Pas assez de %s en stock." % Defs.ITEMS[q_ref.item].name)
				_rebuild_quest_panel(), HudStyle.FS_SMALL)
			if have >= q.n:
				hud._apply_button_styles(del_b, true)
			del_b.disabled = have < q.n
			v.add_child(del_b)
		elif q.type == "hospitality":
			var fed := 0
			for r in q.refs:
				for vis in Game.visitors:
					if vis.id == r.vid and vis.food > 35.0:
						fed += 1
			v.add_child(hud._label("Visiteurs nourris : %d/%d" % [fed, q.refs.size()], HudStyle.FS_SMALL, HUD.C_MUTED))
		elif q.type == "refugee":
			for p in Game.pawns:
				if p.id == q.pawn:
					v.add_child(hud._label("Santé du réfugié : %d %% (soigner à 70 %%)" % roundi(p.hp), HudStyle.FS_SMALL, HUD.C_MUTED))
		card.add_child(v)
		hud.quest_content.add_child(card)

# ---------------------------------------------------------------- Commerce
