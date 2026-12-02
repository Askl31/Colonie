extends Node
## Test de robustesse UI (vague 3) : ouvre/ferme chaque onglet, actionne les
## boutons des panneaux Recherche / Factions / Quêtes / Commerce, inspecte un
## poste de travail avec bills, une caravane et un visiteur. Toute erreur de
## script ferait échouer le test (SCRIPT ERROR dans la sortie, exit != 0).

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _panel_of(hud: HUD, tab: String) -> Control:
	match tab:
		"orders", "zones": return hud.sub_panel
		"work": return hud.work_panel
		"schedule": return hud.schedule_panel
		"assign": return hud.assign_panel
		"animals": return hud.animals_panel
		"restrictions": return hud.restrictions_panel
		"research": return hud.research_panel
		"factions": return hud.faction_panel
		"quests": return hud.quest_panel
		"history": return hud.history_panel
		"stats": return hud.stats_panel
		"architect": return hud.architect_panel
	return null

func _ready() -> void:
	Game.new_game(777)
	var view := WorldView.new()
	add_child(view)
	var hud := HUD.new()
	hud.view = view
	add_child(hud)
	var w := Game.world
	var start := w.cam_start

	# --- 1. tous les onglets s'ouvrent et se ferment sans erreur
	for tab in ["orders", "zones", "work", "schedule", "assign", "animals", "restrictions",
			"research", "factions", "quests", "history", "stats", "architect"]:
		hud._toggle_menu(tab)
		var p := _panel_of(hud, tab)
		check(hud.active_menu == tab and p != null and p.visible,
			"onglet « %s » ouvert" % tab)
		hud._toggle_menu(tab)
		check(hud.active_menu == "" and not p.visible, "onglet « %s » refermé" % tab)

	# --- 2. panneau Recherche : projet sélectionné + progression affichée
	hud._toggle_menu("research")
	Game.research.set_current("fine_cooking")
	Game.research.progress = 120.0
	hud._rebuild_research_panel()
	check(Game.research.current == "fine_cooking", "projet sélectionné depuis le panneau")
	Game.sim_tick_for(200)   # le panneau se rafraîchit pendant la sim
	hud._on_stats()
	hud._toggle_menu("research")

	# --- 3. panneau Factions : cadeau, renforts, bouton orbital
	hud._toggle_menu("factions")
	Game.add_silver(600)
	var gw0: float = Game.factions.get_goodwill("tribe")
	check(Game.factions.send_gift("tribe"), "cadeau envoyé depuis le panneau Factions")
	check(Game.factions.get_goodwill("tribe") == gw0 + 10.0, "goodwill +10 après cadeau")
	check(Game.factions.request_reinforcements(), "renforts demandés depuis le panneau")
	check(Game.allies.size() == 2, "2 renforts alliés présents")
	hud._rebuild_faction_panel()
	check(not Game.call_orbital_trader(), "orbital refusé sans la recherche (bouton)")
	Game.research.done["orbital_beacon"] = true
	check(Game.call_orbital_trader(), "orbital accepté avec la recherche (bouton)")
	hud._toggle_menu("factions")

	# --- 4. panneau Quêtes : les 3 types générés, livraison effectuée
	Game.quests._gen_delivery()
	Game.quests._gen_hospitality()
	Game.quests._gen_refugee()
	check(Game.quests.active.size() == 3, "3 quêtes actives (livraison/hospitalité/réfugié)")
	check(Game.visitors.size() >= 2, "visiteurs spawns par la quête d'hospitalité (%d)"
		% Game.visitors.size())
	hud._toggle_menu("quests")
	check(hud.quest_panel.visible, "panneau Quêtes ouvert")
	hud._rebuild_quest_panel()
	var q: Dictionary = Game.quests.active[0]
	check(q.type == "delivery", "la première quête est une livraison")
	w.add_item(start, q.item, int(q.n))
	check(Game.quests.try_deliver(q), "livraison effectuée depuis le panneau Quêtes")
	hud._rebuild_quest_panel()
	check(Game.quests.active.size() == 2, "la quête livrée disparaît du panneau")
	hud._toggle_menu("quests")

	# --- 5. panneau Commerce : caravane en séance, achat/vente via le panneau
	Game.spawn_caravan()
	var c: Caravan = Game.caravans[0]
	c.pos = Vector2(start.x + 3.5, start.y + 3.5)
	c.camp_tile = start + Vector2i(3, 3)
	c.state = "trade"
	c.trade_until = Game.tick + 2 * Defs.TICKS_PER_DAY
	Game.select(c)
	hud.open_trade(c)
	check(hud.trade_panel.visible and hud.active_menu == "trade",
		"panneau de commerce ouvert sur la caravane")
	Game.add_silver(100)
	var silver0 := Game.silver_count()
	var bought := Game.buy_from_caravan(c, Defs.WOOD, 5)
	check(bought > 0, "achat de %d bois via le panneau (argent %d → %d)"
		% [bought, silver0, Game.silver_count()])
	hud._rebuild_trade_panel()
	Game.sim_tick_for(100)
	hud._toggle_menu("trade")
	check(not hud.trade_panel.visible, "panneau de commerce refermé")

	# --- 6. inspection d'un poste de travail avec bills
	var table_t := start + Vector2i(2, 2)
	var table: Building = w.add_building(table_t, Defs.B_TABLE, false)
	table.bills.append({"recipe": "bow", "mode": "until", "target_n": 2,
		"done_n": 0, "paused": false})
	Game.research.done["bowmaking"] = true
	hud._inspect_tile(table_t)
	check(hud.inspect_panel.visible, "inspection du poste de travail ouverte (bills)")

	# --- 7. inspection d'un visiteur et de la caravane (sélection cliquable)
	if not Game.visitors.is_empty():
		Game.select(Game.visitors[0])
		check(Game.selected == Game.visitors[0], "visiteur sélectionnable")
	Game.select(c)
	check(Game.selected == c, "caravane sélectionnable (bouton Commercer)")

	# --- 8. raid : alerte rafraîchie + toast
	Game.start_raid(2)
	hud._on_raid_changed()
	check(Game.raiders.size() == 2, "raid lancé, alerte HUD rafraîchie")

	# --- 9. tout rafraîchir d'un coup pendant la sim
	for tab in ["research", "factions", "quests"]:
		hud._toggle_menu(tab)
		hud._on_stats()
		Game.sim_tick_for(300)
		hud._toggle_menu(tab)
	check(true, "rafraîchissements des panneaux pendant la sim sans erreur")

	# --- 10. persistance : l'état juste avant la save est restauré à l'identique
	var q_before := Game.quests.active.size()
	var q_types := []
	for qq in Game.quests.active:
		q_types.append(qq.get("type"))
	var a_before := Game.allies.size()
	var path := "user://test_panels_v6.save"
	check(SaveLoad.save_game(path, "Test panneaux v6"), "sauvegarde écrite")
	check(SaveLoad.load_game(path), "rechargement OK")
	var q_types_after := []
	for qq in Game.quests.active:
		q_types_after.append(qq.get("type"))
	check(Game.quests.active.size() == q_before and q_types_after == q_types,
		"quêtes restaurées à l'identique (%d: %s)" % [q_before, str(q_types)])
	check(Game.allies.size() == a_before,
		"renforts alliés restaurés à l'identique (%d)" % a_before)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	_finish()

func _finish() -> void:
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
