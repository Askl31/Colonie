extends Node
## Test des infestations (vague 7) : ruche d'insectes, spawn de spélopèdes /
## mégascarabées / mégaraignées, pillage de nourriture, reproduction de la ruche,
## défense des colons et destruction de la ruche.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var v := start + Vector2i(dx, dy)
			if w.building_at(v) != null:
				w.remove_building(v)

	# --- 1. Ruche et insectes apparaissent
	var hive_v := Game.infestation.spawn_infestation(start + Vector2i(4, 0), 4)
	check(hive_v != Vector2i(-1, -1), "infestation déclenchée à %s" % hive_v)
	var hb: Building = w.building_at(hive_v)
	check(hb != null and hb.def_id == Defs.B_HIVE, "ruche posée sur la carte")
	var insects := 0
	for a: Animal in Game.animals:
		if not a.dead and a.is_insect():
			insects += 1
	check(insects == 4, "4 insectes d'infestation générés (%d)" % insects)

	# --- 2. Les insectes dévorent la nourriture posée au sol
	var food_v := hive_v + Vector2i(1, 0)
	w.add_item(food_v, Defs.MEAL, 6)
	var meals0 := w.total_item(Defs.MEAL)
	for p: Pawn in Game.pawns:
		p.drafted = true
	Game.sim_tick_for(900)
	check(w.total_item(Defs.MEAL) < meals0,
		"les insectes ont pillé la nourriture (%d → %d)" % [meals0, w.total_item(Defs.MEAL)])

	# --- 3. La ruche engendre de nouveaux insectes tant qu'elle survit
	# On compte les naissances et non les survivants : les colons mobilisés
	# abattent désormais les insectes à portée (tir auto, b962cd9).
	var seen := {}
	for a: Animal in Game.animals:
		if a.is_insect():
			seen[a.get_instance_id()] = true
	Game.infestation.spawn_cd = Game.tick + 10
	var births := 0
	for i in 14:
		Game.sim_tick_for(50)
		for a: Animal in Game.animals:
			if a.is_insect() and not seen.has(a.get_instance_id()):
				seen[a.get_instance_id()] = true
				births += 1
	check(births >= 1, "la ruche engendre des renforts (%d nouveaux insectes)" % births)

	# --- 4. Danger ancien sur sarcophage
	var sarc_v := start + Vector2i(-5, 0)
	w.add_building(sarc_v, Defs.B_SARCOPHAGUS, false)
	var before_ent := Game.raiders.size() + Game.animals.size()
	Game.trigger_ancient_danger(sarc_v)
	check(Game.raiders.size() + Game.animals.size() > before_ent,
		"danger ancien réveille une menace")

	# --- 5. Les colons défendent et détruisent la ruche
	for a: Animal in Game.animals.duplicate():
		if a.is_insect():
			a.die(false)
	for r: Raider in Game.raiders.duplicate():
		r.die(false)
	for p: Pawn in Game.pawns:
		p.drafted = false
		p.priorities[Defs.WORK_DEFENSE] = 1
	for i in 20:
		if w.building_at(hive_v) == null:
			break
		Game.sim_tick_for(300)
	check(w.building_at(hive_v) == null, "les colons ont détruit la ruche d'insectes")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
