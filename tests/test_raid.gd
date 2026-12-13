extends Node
## Test du système de combat : un raid forcé, la colonie doit survivre.

var failures := 0
var logf: FileAccess

func check(cond: bool, msg: String) -> void:
	var line := ("OK   " if cond else "FAIL ") + msg
	logf.store_string(line + "\n")
	logf.flush()
	print(line)
	if not cond:
		failures += 1

func monitor(tag: String) -> void:
	var parts := []
	for p in Game.pawns:
		parts.append("%s pv=%.0f f=%.0f j=%s st=%s" % [p.pname.split(" ")[0], p.hp,
				p.needs.food, p.job.get("kind", "-"), p.state])
	var raiders := []
	for r in Game.raiders:
		raiders.append("%.0f%s" % [r.hp, "F" if r.fleeing else ""])
	logf.store_string("[%s t=%d] colons(%d): %s | pillards: %s\n" % [tag, Game.tick,
			Game.pawns.size(), " | ".join(parts), " ".join(raiders)])
	logf.flush()

func _ready() -> void:
	logf = FileAccess.open("user://raid.log", FileAccess.WRITE)
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start
	# loger les morts de colons
	for p in Game.pawns:
		p.pawn_died.connect(func(dp):
			logf.store_string("MORT : %s (tick %d)\n" % [dp.pname, Game.tick])
			logf.flush())
	# armer un peu la colonie : lits pour récupérer, quelques soins
	w.add_stock_zone(Rect2i(start + Vector2i(-3, 5), Vector2i(5, 4)))
	w.add_building(start + Vector2i(4, 3), Defs.B_BED, true)
	w.add_building(start + Vector2i(5, 3), Defs.B_BED, true)
	w.add_item(start + Vector2i(0, 6), Defs.MED, 10)
	Game.sim_tick_for(20000)  # le temps de construire les lits
	monitor("avant raid")
	# raid forcé imminent de 4 pillards
	Game.next_raid_tick = Game.tick + 500
	Game.start_raid(4)
	check(Game.raiders.size() == 4, "4 pillards spawnés")
	# bataille : simuler 1,5 jour
	for c in 6:
		Game.sim_tick_for(15000)
		monitor("bataille %d" % c)
	check(Game.raid_count == 1, "un raid a eu lieu")
	check(Game.raiders.size() == 0, "tous les pillards éliminés ou enfuis (%d restants)" % Game.raiders.size())
	var alive := 0
	for p in Game.pawns:
		if not p.dead:
			alive += 1
	check(alive >= 3, "au moins 3 colons survivants (%d/4)" % alive)
	# les survivants blessés doivent avoir été soignés (ou régénérés au lit)
	var wounded_ok := true
	for p in Game.pawns:
		if p.hp < 100.0 and p.hp < 30.0:
			wounded_ok = false
	check(wounded_ok, "aucun colon laissé agonisant")
	# xp de mêlée acquise pendant le raid
	var melee_xp := false
	for p in Game.pawns:
		if p.skills.get(Defs.SK_MELEE, {"lv": 0}).lv >= 2:
			melee_xp = true
	check(melee_xp, "l'xp de mêlée progresse")
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	logf.store_string("---- %s ----\n" % verdict)
	logf.flush()
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
