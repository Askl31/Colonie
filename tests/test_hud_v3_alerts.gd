extends Node
## HUD v3 : alertes triées par gravité (colons nommés, cycle, plafond + « autres »),
## barre des colons incrémentale, bouton « Libérer tous », journal en direct,
## indicateurs hors écran, résumé de colonie.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _log_has(lg: HudLog, text: String) -> bool:
	for e in lg.entries:
		if e.text == text:
			return true
	return false

func _texts(hud: HUD) -> Array:
	var out := []
	for a in hud._m_bars.compute_alerts():
		out.append(a.text)
	return out

func _ready() -> void:
	Game.new_game(4242)
	var view := WorldView.new()
	add_child(view)
	var hud := HUD.new()
	hud.view = view
	add_child(hud)
	await get_tree().process_frame
	var bars: HudBars = hud._m_bars
	for i in 3:
		Game.spawn_wanderer()
	var P: Array = Game.pawns

	# --- alertes : nommage et tri
	P[0].health.add_hediff("cut", "torso", 30.0)
	P[1].health.add_hediff("cut", "torso", 20.0)
	P[2].mood = 10.0
	P[3].needs.food = 5.0
	var al := bars.compute_alerts()
	var keys := []
	for a in al:
		keys.append(a.key)
	check(keys == ["hunger", "wounded", "mood"], "ordre famine > blessés > humeur (%s)" % str(keys))
	var wtxt := ""
	for a in al:
		if a.key == "wounded":
			wtxt = a.text
	check(wtxt.begins_with("2 blessés : ") and wtxt.contains(P[0].pname.split(" ")[0]), "blessés nommés : « %s »" % wtxt)
	check(String(al[0].text).contains(P[3].pname.split(" ")[0]), "famine nomme le colon")

	Game.start_raid(3)
	Game.world.fires[Game.world.idx_of(Game.world.cam_start + Vector2i(5, 5))] = 5000
	hud._on_stats()
	keys = []
	for a in bars.compute_alerts():
		keys.append(a.key)
	check(keys.size() >= 5 and keys[0] == "raid" and keys[1] == "fire", "raid puis incendie en tête (%s)" % str(keys))
	check(hud.alert_panel != null and not hud.alert_panel.visible, "alert_panel conservé mais caché")
	check(hud.colony_alerts_box.get_child_count() <= HudBars.MAX_ALERTS + 1, "alertes plafonnées")
	check(HudBars.MAX_ALERTS == 6, "plafond à 6")

	# --- cycle sur alerte multi-cibles
	var first_btn: Button = null
	for c in hud.colony_alerts_box.get_children():
		if c is Button and c.tooltip_text.contains("cycle"):
			first_btn = c
	check(first_btn != null, "une alerte multi-cibles propose le cycle")
	var wounded_btn: Button = null
	for i in hud.colony_alerts_box.get_child_count():
		var c := hud.colony_alerts_box.get_child(i)
		if c is Button and (c.get_child(0).get_child(1) as Label).text.contains("blessés"):
			wounded_btn = c
	if wounded_btn != null:
		wounded_btn.pressed.emit()
		var s1 = Game.selected
		wounded_btn.pressed.emit()
		var s2 = Game.selected
		check(s1 != s2 and s1 is Pawn and s2 is Pawn, "clic répété : cycle entre les colons")

	# --- survie des boutons si rien ne change (survol/infobulle conservés)
	var before: Node = hud.colony_alerts_box.get_child(0)
	hud._refresh_colony_alerts()
	check(hud.colony_alerts_box.get_child(0) == before, "alertes inchangées : boutons conservés")

	# --- « + N autres » avec infobulle
	P[4].mood = 5.0
	var many := bars.compute_alerts()
	check(many.size() <= 8, "nombre d'alertes plausible")
	if Game.power != null and not Game.animals.is_empty():
		Game.power.blackout_tile = Vector2i(3, 3)
		Game.animals[0].manhunter = true
		hud._refresh_colony_alerts()
		check(hud.colony_alerts_box.get_child_count() == HudBars.MAX_ALERTS + 1, "7 alertes : 6 lignes + « autres »")
		var more: Control = hud.colony_alerts_box.get_child(HudBars.MAX_ALERTS)
		check(more.tooltip_text.contains("•"), "« + N autres » : infobulle listant le reste")
		var ks := []
		for a in bars.compute_alerts():
			ks.append(a.key)
		check(ks.find("manhunter") < ks.find("power") and ks.find("power") < ks.find("hunger"), "gravité : bête enragée > panne > famine")
		Game.animals[0].manhunter = false
		Game.power.blackout_tile = Vector2i(-1, -1)

	# --- barre des colons incrémentale
	hud._refresh_colonist_bar()
	var btn0: Node = hud.colonist_bar.get_child(0)
	P[0].mood = 55.0
	hud._refresh_colonist_bar()
	check(hud.colonist_bar.get_child(0) == btn0, "barre des colons : boutons conservés d'un rafraîchissement à l'autre")
	var n_before := hud.colonist_bar.get_child_count()
	Game.spawn_wanderer()
	hud._refresh_colonist_bar()
	check(hud.colonist_bar.get_child_count() == n_before + 1, "un colon arrive : un bouton de plus")

	# --- mobilisation : badge + bouton « Libérer tous »
	check(not hud.draft_bar.visible, "personne de mobilisé : draft_bar caché")
	Game.toggle_draft(P[1])
	hud._refresh_colonist_bar()
	check(hud.draft_bar is Control and hud.draft_bar.visible, "mobilisé : draft_bar visible")
	check(bars._draft_btn.text.contains("Libérer tous"), "bouton « Libérer tous (R) »")
	bars._draft_btn.pressed.emit()
	hud._refresh_colonist_bar()
	check(not P[1].drafted and not hud.draft_bar.visible, "Libérer tous démobilise et masque la barre")

	# --- ressources : résumé + secondaires
	Game.world.add_item(Game.world.cam_start, Defs.COMPONENT, 7)
	hud._refresh_resources()
	check(bars._sum_colonists.text.contains(str(Game.pawns.size())), "résumé : nombre de colons")
	check(bars._sum_food.text.begins_with("Vivres"), "résumé : jours de vivres (%s)" % bars._sum_food.text)
	check(bars._sum_wealth.text.begins_with("Richesse"), "résumé : richesse")
	check((bars._sec_rows[Defs.COMPONENT] as Label).text == "7", "ressource secondaire : composants")
	check(not hud.resource_rows.has(Defs.COMPONENT), "resource_rows ne contient que les ressources principales")

	# --- journal en direct
	var lg: HudLog = hud.event_log

	Game.log_event("Test journal", "info")
	check(lg.entries.back().text == "Test journal" and lg.entries.size() >= 1, "history_logged alimente le journal")
	await get_tree().process_frame   # autre image : le toast n'est plus lié à l'entrée précédente
	Game.toast_requested.emit("Un toast quelconque")
	lg.flush_pending(true)   # le toast attend la fin de l'image (dédoublonnage avec l'historique)
	check(lg.entries.back().text == "Un toast quelconque", "toast_requested sans historique alimente le journal")
	# toast + entrée d'historique du même événement : une seule ligne (l'historique prime)
	await get_tree().process_frame
	Game.toast_requested.emit("Doublon : texte du toast")
	Game.log_event("Doublon : texte de l'historique", "info")
	lg.flush_pending(true)
	check(lg.entries.back().text == "Doublon : texte de l'historique" and not _log_has(lg, "Doublon : texte du toast"),
			"toast + historique du même événement : une seule entrée (historique)")
	# l'ordre inverse (historique puis toast dans la même image) est dédoublonné aussi
	await get_tree().process_frame
	Game.log_event("Inverse : historique", "info")
	Game.toast_requested.emit("Inverse : toast")
	lg.flush_pending(true)
	check(lg.entries.back().text == "Inverse : historique" and not _log_has(lg, "Inverse : toast"),
			"historique puis toast dans la même image : une seule entrée")
	for i in 10:
		lg.add_entry("Entrée %d" % i)
	check(lg.entries.size() == HudLog.MAX_ENTRIES, "journal plafonné à %d" % HudLog.MAX_ENTRIES)
	lg.add_entry("%s a un souci" % P[0].pname)
	check(lg.entries.back().target == P[0], "entrée nommant un colon : cible = colon")
	lg.entries.back().born_ms = lg._now_ms() - HudLog.FADE_AFTER_MS - HudLog.FADE_MS - 10
	lg._hover = false   # (la souris headless peut survoler le bouton du journal)
	lg._apply_visibility()
	check(not (lg.entries.back().panel as Control).visible, "entrée ancienne : estompée")
	lg._hover = true
	lg._apply_visibility()
	check((lg.entries.back().panel as Control).visible, "survol : tout réaffiché")
	lg._hover = false
	var c0: int = lg._clock_ms
	Game.set_speed(0)
	lg._process(0.5)
	check(lg._clock_ms == c0, "fondu du journal figé en pause")
	Game.set_speed(1)
	lg._process(0.5)
	check(lg._clock_ms == c0 + 500, "fondu du journal actif hors pause")

	# --- indicateurs hors écran
	var off: HudOffscreen = hud.offscreen
	var r := HudOffscreen.edge_point(Vector2(-500, 300), Rect2(0, 0, 1600, 900), Rect2(26, 96, 1548, 738))
	check(not r.on and absf(r.pos.x - 26.0) < 0.5, "point hors écran ramené au bord gauche")
	var r2 := HudOffscreen.edge_point(Vector2(800, 400), Rect2(0, 0, 1600, 900), Rect2(26, 96, 1548, 738))
	check(r2.on, "point à l'écran : pas de flèche")
	check(off.collect_targets().size() >= 1, "pillards/incendies recensés")
	off.update_arrows()
	check(off.shown_count >= 0, "mise à jour des flèches sans erreur")

	print("test_hud_v3_alerts : %s" % ("OK" if failures == 0 else "%d échec(s)" % failures))
	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	# sortie propre : libère le HUD et la vue avant de quitter (sinon fuites signalées à la sortie)
	hud.queue_free()
	view.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)
