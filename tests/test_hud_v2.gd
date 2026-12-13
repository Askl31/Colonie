extends Node
## HUD v2 : bannière pause/vitesse, bandeau de mode d'outil, tendance des ressources,
## alertes plafonnées, état des colons dans la barre du haut.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(4242)
	var view := WorldView.new()
	add_child(view)
	var hud := HUD.new()
	hud.view = view
	add_child(hud)
	var ov: HudOverlay = hud._m_overlay

	# --- vitesse / pause
	Game.set_speed(0)
	hud._refresh_speed()
	check(ov._banner != null and ov._banner.visible, "pause : bannière visible")
	check(ov._banner_label.text.begins_with("PAUSE"), "pause : texte « PAUSE »")
	check(ov._speed_label.text == "PAUSE", "libellé de vitesse : PAUSE")
	Game.set_speed(2)
	hud._refresh_speed()
	check(ov._speed_label.text == "×2", "libellé de vitesse : ×2")
	check(ov._banner.visible and ov._banner_label.text == "Vitesse ×2", "changement de vitesse : rappel bref")
	ov._flash_until_ms = 0
	ov._tick_banner()
	check(not ov._banner.visible, "le rappel de vitesse expire")
	for i in 4:
		check(hud.speed_buttons[i].tooltip_text != "", "bouton de vitesse %d : infobulle" % i)

	# --- bandeau de mode
	hud._set_tool({"kind": "chop"})
	check(hud.hint_panel.visible and hud.tool_hint.text.begins_with("MODE"), "outil actif : bandeau « MODE »")
	check(hud.tool_hint.text.contains("Échap"), "le bandeau indique Échap")
	hud.cancel_tool()
	check(not hud.hint_panel.visible, "outil annulé : bandeau masqué")

	# --- ressources
	Game.world.add_item(Game.world.cam_start, Defs.SILVER, 40)
	hud._refresh_resources()
	check(hud.resource_rows.has(Defs.SILVER) and hud.resource_rows[Defs.SILVER].text.to_int() >= 40,
		"Argent affiché depuis le stock réel")
	for id in hud.resource_rows:
		check((hud.resource_rows[id].get_parent() as Control).tooltip_text != "", "ressource %s : infobulle" % id)

	# --- colons : états
	var p: Pawn = Game.pawns[0]
	p.mood = 10.0
	check(hud._m_bars._pawn_state(p)[0] != "", "colon à humeur critique : état signalé")
	Game.toggle_draft(p)
	check(hud._m_bars._pawn_state(p)[0] == "mobilisé", "colon mobilisé : état « mobilisé »")
	hud._refresh_colonist_bar()
	check(hud.colonist_bar.get_child_count() >= Game.pawns.size(), "barre des colons reconstruite")

	# --- alertes plafonnées
	hud._refresh_colony_alerts()
	check(hud.colony_alerts_box.get_child_count() <= HudBars.MAX_ALERTS + 1, "alertes plafonnées")

	print("test_hud_v2 : %s" % ("OK" if failures == 0 else "%d échec(s)" % failures))
	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(0 if failures == 0 else 1)
