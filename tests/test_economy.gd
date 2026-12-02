extends Node
## Test de l'économie : caravane (achat/vente, prix selon goodwill), marchand
## orbital, quête de livraison, trésorerie cohérente.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start

	# --- 1. trésorerie de départ : l'argent est au sol comme les autres piles
	check(Game.silver_count() == 250, "trésorerie de départ : 250 argent (%d)" % Game.silver_count())

	# --- 2. caravane : arrivée forcée, stock et prix
	Game.spawn_caravan()
	check(Game.caravans.size() == 1, "une caravane est en route")
	var c: Caravan = Game.caravans[0]
	c.pos = Vector2(start.x + 3.5, start.y + 3.5)
	c.camp_tile = start + Vector2i(3, 3)
	c.state = "trade"
	c.trade_until = Game.tick + 2 * Defs.TICKS_PER_DAY
	check(c.is_trading(), "la caravane est en séance d'échange")
	check(not c.stock.is_empty(), "stock marchand généré (%d lignes)" % c.stock.size())
	# le prix d'achat est supérieur au prix de revente (marge du marchand)
	var med_stack: ItemStack = c.stock_of(Defs.MED)
	if med_stack == null:
		# les stocks sont aléatoires : garantir une ligne de médecine
		var ms := ItemStack.new()
		ms.id = Defs.MED
		ms.n = 10
		ms.quality = -1
		c.stock.append(ms)
		med_stack = ms
	check(c.price_of(Defs.MED, -1) > c.sale_price(Defs.MED, -1),
		"le marchand vend plus cher qu'il n'achète (%.1f > %.1f)"
		% [c.price_of(Defs.MED, -1), c.sale_price(Defs.MED, -1)])

	# --- 3. achat : l'argent part, la marchandise arrive
	var silver_before := Game.silver_count()
	var med_before := w.total_item(Defs.MED)
	var bought: int = Game.buy_from_caravan(c, Defs.MED, 2)
	check(bought == 2, "achat de 2 médecines effectué (%d)" % bought)
	check(Game.silver_count() < silver_before,
		"l'achat a été payé (%d → %d)" % [silver_before, Game.silver_count()])
	check(w.total_item(Defs.MED) == med_before + 2,
		"la marchandise achetée est livrée au camp (%d → %d)"
		% [med_before, w.total_item(Defs.MED)])

	# --- 4. vente : la marchandise part, l'argent arrive
	var wood_before := w.total_item(Defs.WOOD)
	w.add_item(start, Defs.WOOD, 50)
	var silver_mid := Game.silver_count()
	var sold: int = Game.sell_to_caravan(c, Defs.WOOD, 10)
	check(sold == 10, "vente de 10 bois effectuée (%d)" % sold)
	check(Game.silver_count() > silver_mid,
		"la vente a été encaissée (%d → %d)" % [silver_mid, Game.silver_count()])
	check(w.total_item(Defs.WOOD) == wood_before + 40, "le bois vendu a quitté le stock (reste %d)"
		% w.total_item(Defs.WOOD))

	# --- 5. quête de livraison : récompense encaissée, quête retirée
	Game.quests._gen_delivery()
	check(Game.quests.active.size() == 1, "une quête de livraison générée")
	var q: Dictionary = Game.quests.active[0]
	w.add_item(start, q.item, int(q.n))
	var silver_pre_reward := Game.silver_count()
	check(Game.quests.try_deliver(q), "livraison de la quête effectuée")
	check(Game.quests.active.is_empty(), "la quête complétée disparaît")
	check(Game.silver_count() >= silver_pre_reward + int(q.reward_silver) - 1,
		"récompense versée (+%d argent)" % q.reward_silver)
	check(Game.factions.get_goodwill(q.faction) > Defs.FACTIONS[q.faction].start_goodwill,
		"goodwill amélioré par la quête (%+.0f)" % Game.factions.get_goodwill(q.faction))

	# --- 6. cadeaux diplomatiques : coût et opinion
	Game.add_silver(100)
	var gw_before: float = Game.factions.get_goodwill("tribe")
	var silver_gift := Game.silver_count()
	check(Game.factions.send_gift("tribe"), "cadeau envoyé à la tribu")
	check(Game.silver_count() == silver_gift - 50, "le cadeau coûte 50 argent")
	check(Game.factions.get_goodwill("tribe") == gw_before + 10.0,
		"le cadeau vaut +10 d'opinion (%+.0f)" % Game.factions.get_goodwill("tribe"))

	# --- 7. marchand orbital : recherche requise, puis largage
	check(not Game.call_orbital_trader(),
		"sans la recherche, l'appel orbital est refusé")
	Game.research.done["orbital_beacon"] = true
	Game.add_silver(150)
	var silver_orb := Game.silver_count()
	check(Game.call_orbital_trader(), "appel du marchand orbital accepté")
	check(Game.silver_count() == silver_orb - 100, "l'appel coûte 100 argent")
	check(Game.orbital_drop_tick > Game.tick, "le largage est programmé")
	# forcer l'arrivée imminente du pod (le délai réel est ~1 jour)
	Game.orbital_drop_tick = Game.tick + 50
	var steel_before := w.total_item(Defs.STEEL)
	Game.sim_tick_for(100)
	check(w.total_item(Defs.STEEL) > steel_before,
		"le pod orbital a livré sa marchandise (acier %d → %d)"
		% [steel_before, w.total_item(Defs.STEEL)])

	# --- 8. sérialisation : caravane + recherche + factions (save v6)
	var path := "user://test_economy_v6.save"
	check(SaveLoad.save_game(path, "Test éco v6"), "sauvegarde v6 écrite")
	check(SaveLoad.load_game(path), "chargement de la v6")
	check(Game.research.is_done("orbital_beacon"), "recherche restaurée")
	check(Game.factions.get_goodwill("tribe") == gw_before + 10.0,
		"goodwill restauré (%+.0f)" % Game.factions.get_goodwill("tribe"))
	var c2: Caravan = null
	for cc in Game.caravans:
		if cc.is_trading():
			c2 = cc
	check(c2 != null and not c2.stock.is_empty(), "la caravane est restaurée avec son stock")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	_finish()

func _finish() -> void:
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
