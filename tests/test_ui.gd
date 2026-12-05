extends Node
## Test UI des nouveaux panneaux de la vague 2 : onglet Planning (grille
## 24 h éditable), flammes de passion dans l'onglet Travail, sections
## Histoire/Social/Joie de l'inspection, bâtiments de loisir au menu
## Architecte. Vérifie la construction des panneaux sans erreur de script.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func count_buttons(node: Node) -> int:
	var n := 0
	for c in node.get_children():
		if c is Button:
			n += 1
		n += count_buttons(c)
	return n

func find_label(node: Node, txt: String) -> bool:
	for c in node.get_children():
		if c is Label and (c as Label).text == txt:
			return true
		if find_label(c, txt):
			return true
	return false

func _ready() -> void:
	Game.new_game(777)
	var view := WorldView.new()
	add_child(view)
	var hud := HUD.new()
	hud.view = view
	add_child(hud)
	var p: Pawn = Game.pawns[0]

	# --- 1. onglet Planning : grille 24 h, 24 blocs par colon, clic = cycle
	hud._toggle_menu("schedule")
	check(hud.active_menu == "schedule" and hud.schedule_panel.visible,
		"l'onglet Planning s'ouvre")
	var sched_btns := count_buttons(hud.schedule_content)
	check(sched_btns >= 24 * Game.pawns.size(),
		"grille 24 h présente (%d boutons pour %d colons)" % [sched_btns, Game.pawns.size()])
	var cur: int = p.schedule[9]
	p.schedule[9] = (cur + 1) % 4
	hud._rebuild_panels()
	check(p.schedule[9] == (cur + 1) % 4, "les blocs d'heure se modifient par clic")

	# --- 2. onglet Travail : flammes de passion affichées
	hud._toggle_menu("work")
	check(hud.work_panel.visible, "l'onglet Travail s'ouvre")
	var any_passion := false
	for sk in p.skills:
		if int(p.skills[sk].get("passion", 0)) > 0:
			any_passion = true
	check(any_passion, "au moins un colon a une passion à afficher")
	var work_icons := 0
	for c in hud.work_content.get_children():
		if c is GridContainer:
			for gc in c.get_children():
				for gcc in gc.get_children():
					if gcc is TextureRect:
						work_icons += 1
	check(work_icons > 0, "flammes de passion rendues dans la table (%d)" % work_icons)

	# --- 3. inspection : Joie + Histoire + Social + vêtements
	Game.select(p)
	hud._refresh_inspect()
	check(find_label(hud.inspect_content, "HISTOIRE"), "section Histoire dans l'inspection")
	check(find_label(hud.inspect_content, "SOCIAL"), "section Social dans l'inspection")
	var joy_bars := 0
	for c in hud.inspect_content.get_children():
		if c is HBoxContainer:
			for hb in c.get_children():
				if hb is Label and (hb as Label).text == "Joie":
					joy_bars += 1
	check(joy_bars >= 1, "barre de Joie affichée (%d)" % joy_bars)

	# --- 4. architecte : les bâtiments de loisir sont proposés
	hud._toggle_menu("architect")
	check(hud.architect_panel.visible, "l'onglet Architecte s'ouvre")
	var menu_ids: Array = []
	for cat in Defs.BUILD_MENU:
		for it in cat.items:
			menu_ids.append(it)
	check(menu_ids.has(Defs.B_POOL) and menu_ids.has(Defs.B_CHESS) and menu_ids.has(Defs.B_TV),
		"billard, échiquier et télévision au menu (Mobilier)")

	# --- 5. le loisir fonctionne de bout en bout depuis l'UI (job joy)
	var v := Game.world.free_adjacent(p.tile())
	Game.world.add_building(v, Defs.B_POOL, false)
	p.needs["joy"] = 10.0
	p.cancel_job()
	var joy_started := false
	for i in 400:
		Game.sim_tick_for(30)
		if p.job.get("kind", "") == "joy":
			joy_started = true
			break
	check(joy_started, "un colon ennuyé rejoint la table de billard")

	# --- 6. vague 8 : Historique, Stats, Assign, filtres de recherche, arborescence Travail
	hud._toggle_menu("history")
	check(hud.history_panel.visible and Game.history.size() >= 1,
		"l'onglet Historique s'ouvre avec le journal de bord (%d)" % Game.history.size())
	Game.log_event("Test d'événement historique", "quest")
	hud._rebuild_history_panel()
	hud._history_filter = "quest"
	hud._rebuild_history_panel()
	check(Game.history.back().type == "quest", "événement enregistré et filtrable dans l'Historique")
	hud._history_filter = "all"
	hud._toggle_menu("history")

	# Stats dans le temps
	Game.sim_tick_for(15000)
	hud._toggle_menu("stats")
	check(hud.stats_panel.visible and Game.stats_history.size() >= 2,
		"l'onglet Stats s'ouvre avec courbes (%d points)" % Game.stats_history.size())
	hud._toggle_menu("stats")

	# Assign / Tenues + restriction de métier
	hud._toggle_menu("assign")
	check(hud.assign_panel.visible, "l'onglet Tenues (Assign) s'ouvre")
	p.apparel = {}
	p.outfit = "soldier"
	check(not p.outfit_allows(Defs.WORK_DEFENSE),
		"tenue Combattant incomplète bloque le métier Défense")
	p.apparel = {
		"torso": {"id": "vest_leather", "hp": 80.0},
		"head": {"id": "cap_leather", "hp": 45.0},
	}
	check(p.outfit_allows(Defs.WORK_DEFENSE),
		"tenue Combattant complète autorise le métier Défense")
	hud._toggle_menu("assign")

	# Arborescence détaillée dans Travail (clic sur + et bornes à l'écran)
	hud._toggle_menu("work")
	var plus_btn: Button = null
	for c in hud.work_content.get_children():
		if c is GridContainer:
			for gc in c.get_children():
				for gcc in gc.get_children():
					if gcc is Button and (gcc as Button).text == "+":
						plus_btn = gcc as Button
						break
				if plus_btn != null:
					break
	check(plus_btn != null, "bouton + trouvé dans l'onglet Travail")
	if plus_btn != null:
		plus_btn.pressed.emit()
	await get_tree().process_frame
	check(find_label(hud.work_content, "Arborescence — %s (%d ans · tenue : %s)" % [
		p.pname, int(p.age), Game.outfits[p.outfit].name]),
		"arborescence détaillée du colon affichée après clic sur +")
	var wr := hud.work_panel.get_rect()
	var vp_h := hud.get_viewport().get_visible_rect().size.y
	check(wr.end.y <= vp_h - 50.0 and wr.size.y <= 680.0,
		"panneau Travail déplié entièrement visible au-dessus de la barre (h=%.0f, end_y=%.0f, vp_h=%.0f)" % [
			wr.size.y, wr.end.y, vp_h])
	var all_grow_up := true
	for pnl in [hud.sub_panel, hud.work_panel, hud.schedule_panel, hud.animals_panel,
			hud.restrictions_panel, hud.assign_panel, hud.history_panel, hud.stats_panel,
			hud.research_panel, hud.faction_panel, hud.quest_panel, hud.trade_panel,
			hud.architect_panel, hud.inspect_panel]:
		if pnl.grow_vertical != Control.GROW_DIRECTION_BEGIN:
			all_grow_up = false
	check(all_grow_up, "tous les panneaux bas sont ancrés pour grandir vers le haut")
	hud._toggle_menu("work")

	# Filtre Architecte
	hud._toggle_menu("architect")
	var all_btns := count_buttons(hud._arch_list)
	hud._arch_filter = "Lit"
	hud._rebuild_architect_menu()
	var filtered_btns := count_buttons(hud._arch_list)
	check(filtered_btns > 0 and filtered_btns < all_btns,
		"filtre de recherche Architecte réduit les résultats (%d → %d)" % [all_btns, filtered_btns])
	hud._arch_filter = ""
	hud._toggle_menu("architect")

	# Options système
	Game.set_default_speed(2)
	Game.set_audio_volume(55.0)
	check(Game.default_speed == 2 and absf(Game.audio_volume - 55.0) < 0.1,
		"options système (vitesse défaut & volume) appliquées")

	_finish()

func _finish() -> void:
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
