extends Node
## Test des factions : goodwill de départ, cadeaux, prix selon les relations,
## raids attribués à la faction hostile, renforts alliés qui combattent.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(777)

	# --- 1. goodwill de départ et hostilité
	check(Game.factions.get_goodwill("pirates") == -60.0, "pirates hostiles (-60)")
	check(Game.factions.get_goodwill("tribe") == 20.0, "tribu amicale (+20)")
	check(Game.factions.get_goodwill("merchants") == 40.0, "colporteurs (+40)")
	check(Game.factions.is_hostile("pirates"), "les pirates sont hostiles")
	check(not Game.factions.is_hostile("tribe"), "la tribu n'est pas hostile")
	check(Game.factions.hostile_factions() == ["pirates"],
		"une seule faction ennemie : les pirates")

	# --- 2. cadeaux diplomatiques : coût, opinion, refus des hostiles
	check(not Game.factions.send_gift("pirates"),
		"aucun cadeau possible à une faction hostile")
	Game.add_silver(200)
	var gw_tribe: float = Game.factions.get_goodwill("tribe")
	var silver0 := Game.silver_count()
	check(Game.factions.send_gift("tribe"), "cadeau envoyé à la tribu")
	check(Game.silver_count() == silver0 - 50, "le cadeau coûte 50 argent")
	check(Game.factions.get_goodwill("tribe") == gw_tribe + 10.0,
		"le cadeau vaut +10 d'opinion (%+.0f)" % Game.factions.get_goodwill("tribe"))

	# --- 3. prix : un bon goodwill améliore les échanges
	var m_tribe: float = Game.factions.price_mult("tribe")
	var m_merchants: float = Game.factions.price_mult("merchants")
	check(m_merchants < m_tribe, "meilleurs prix chez les colporteurs (%.3f < %.3f)"
		% [m_merchants, m_tribe])
	Game.research.done["trade_negotiation"] = true
	check(Game.factions.price_mult("merchants") < m_merchants,
		"la négociation baisse encore les prix (%.3f)"
		% Game.factions.price_mult("merchants"))

	# --- 4. renforts alliés : 200 argent, deux combattants
	Game.add_silver(300)
	var silver1 := Game.silver_count()
	var gw_merchants: float = Game.factions.get_goodwill("merchants")
	check(Game.factions.request_reinforcements(), "renforts demandés aux colporteurs")
	check(Game.silver_count() == silver1 - 200, "l'appel coûte 200 argent")
	check(Game.factions.get_goodwill("merchants") == gw_merchants - 5.0,
		"solde de faveur : -5 chez les colporteurs")
	check(Game.allies.size() == 2, "deux alliés en route (%d)" % Game.allies.size())
	for a in Game.allies:
		check(a.friendly, "le renfort combat pour la colonie")

	# --- 5. raid attribué aux pirates ; les alliés engagent le combat
	Game.start_raid(3)
	check(Game.raiders.size() == 3, "3 pillards spawnés")
	var attributed := true
	for r in Game.raiders:
		if r.faction != "pirates":
			attributed = false
	check(attributed, "le raid est attribué aux pirates")
	# téléporter alliés et pillards à portée de flèche pour un engagement rapide
	var foes: Array = Game.raiders.filter(func(r): return not r.friendly)
	for i in Game.allies.size():
		Game.allies[i].pos = foes[i % foes.size()].pos + Vector2(1.5, 0.5)
	Game.sim_tick_for(9000)
	var raiders_hurt := false
	for r in Game.raiders:
		if r.hp < 55.0 or r.fleeing:
			raiders_hurt = true
	var ally_engaged := false
	for a in Game.allies:
		if a.target != null and a.target is Raider and not a.target.friendly:
			ally_engaged = true
	check(raiders_hurt or Game.raiders.size() < 3,
		"les pillards ont essuyé des coups (reste %d)" % Game.raiders.size())
	check(ally_engaged or Game.raiders.size() < 3,
		"les alliés ont engagé les hostiles")

	# --- 6. raid repoussé : toutes les factions non hostiles se réchauffent
	var gw0 := {}
	for fid in ["tribe", "merchants", "empire", "pirates"]:
		gw0[fid] = Game.factions.get_goodwill(fid)
	Game.factions.on_raid_defeated()
	check(Game.factions.get_goodwill("tribe") == gw0["tribe"] + 1.5
		and Game.factions.get_goodwill("merchants") == gw0["merchants"] + 1.5
		and Game.factions.get_goodwill("empire") == gw0["empire"] + 1.5,
		"raid repoussé : +1.5 chez les factions non hostiles")
	check(Game.factions.get_goodwill("pirates") == gw0["pirates"],
		"les pirates restent amers (%+.0f)" % Game.factions.get_goodwill("pirates"))

	_finish()

func _finish() -> void:
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
