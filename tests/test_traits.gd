extends Node
## Test des traits de personnalité : passions (XP accélérée), effets d'humeur,
## seuils de crise décalés, crises mentales multiples (pyromanie réservée au
## trait, incendie qui consume), vêtements qui absorbent les dégâts.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func force_break_until(p: Pawn, wanted: String) -> bool:
	## Relance des crises jusqu'à obtenir celle demandée (sélection aléatoire).
	for i in 60:
		p.break_id = ""
		p.break_until = -1
		p.start_mental_break()
		if p.break_id == wanted:
			return true
	return false

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start
	var pawn: Pawn = Game.pawns[0]
	var other: Pawn = Game.pawns[1]
	pawn.cancel_job()

	# --- 1. passions : l'XP gagnée est multipliée
	pawn.skills[Defs.SK_MINE] = {"lv": 0, "xp": 0.0, "passion": 0}
	pawn.gain_xp(Defs.SK_MINE, 100.0)
	check(is_equal_approx(float(pawn.skills[Defs.SK_MINE].xp), 100.0),
		"sans passion : 100 XP gagnés")
	pawn.skills[Defs.SK_MINE] = {"lv": 0, "xp": 0.0, "passion": 1}
	pawn.gain_xp(Defs.SK_MINE, 100.0)
	check(is_equal_approx(float(pawn.skills[Defs.SK_MINE].xp), 150.0),
		"passion simple : XP ×1.5 (150)")
	pawn.skills[Defs.SK_MINE] = {"lv": 0, "xp": 0.0, "passion": 2}
	pawn.gain_xp(Defs.SK_MINE, 100.0)
	check(is_equal_approx(float(pawn.skills[Defs.SK_MINE].xp), 225.0),
		"passion double : XP ×2.25 (225)")

	# --- 2. traits : seuil de crise et humeur permanente
	pawn.traits = ["brave", "iron_will"]
	pawn._refresh_trait_cache()
	check(is_equal_approx(pawn.break_threshold(), 3.0),
		"brave + volonté de fer : seuil de crise 25→3")
	pawn.traits = ["nervous"]
	pawn._refresh_trait_cache()
	check(is_equal_approx(pawn.break_threshold(), 37.0),
		"nerveux : seuil de crise 25→37")
	pawn.traits = ["sanguine"]
	pawn._refresh_trait_cache()
	pawn.thoughts = {}
	Game.tick += 25 - (Game.tick % 25)   # l'humeur se recalcule tous les 25 ticks
	pawn._update_needs()
	check(is_equal_approx(pawn.mood, 72.0), "sanguin : humeur de base 60→72")
	pawn.traits = ["depressive"]
	pawn._refresh_trait_cache()
	pawn.thoughts = {}
	Game.tick += 25 - (Game.tick % 25)
	pawn._update_needs()
	check(is_equal_approx(pawn.mood, 48.0), "dépressif : humeur de base 60→48")

	# --- 3. pyromanie réservée au trait pyromane, avec vrai incendie
	pawn.traits = []
	pawn.mood = 5.0   # effondrement majeur
	var wrong := false
	for i in 30:
		pawn.break_id = ""
		pawn.break_until = -1
		pawn.start_mental_break()
		if pawn.break_id == "pyromania":
			wrong = true
	check(not wrong, "sans le trait pyromane, la crise pyromanie est impossible")
	# avec le trait : la crise enflamme bien un feu nearby
	pawn.traits = ["pyromaniac"]
	check(force_break_until(pawn, "pyromania"), "le pyromane craque en pyromanie")
	# une plante inflammable à deux tuiles : le délire doit l'atteindre
	var fuel := pawn.tile() + Vector2i(2, 0)
	w.remove_plant(fuel)
	w.remove_building(fuel)
	w.add_plant(fuel, Defs.P_OAK, 0.9)
	var fire_seen := false
	var plant_burned := false
	for i in 300:
		Game.sim_tick_for(60)
		if w.fire_at(fuel):
			fire_seen = true
		if fire_seen and w.plant_at(fuel) == null:
			plant_burned = true
			break
	check(fire_seen, "la crise pyromanie a déclenché un incendie")
	check(plant_burned, "l'incendie a consumé la plante")
	# le feu s'éteint de lui-même à terme
	var extinguished := false
	for i in 200:
		Game.sim_tick_for(60)
		if not w.fire_at(fuel) and w.plant_at(fuel) == null:
			extinguished = true
			break
	check(extinguished, "le feu s'éteint après avoir tout brûlé")
	check(pawn.break_id.is_empty() or Game.tick < pawn.break_until,
		"la crise suit son cours ou s'est achevée proprement")

	# --- 4. vêtements : l'armure absorbe une part des dégâts
	pawn.break_id = ""
	pawn.break_until = -1
	pawn.traits = []
	pawn.thoughts = {}
	pawn.apparel = {"torso": {"id": "vest_leather", "hp": 80.0}}
	pawn.health = PawnHealth.new()
	var hp_before := pawn.hp
	pawn.take_damage(10.0, null, "torso")
	var delta := hp_before - pawn.hp
	check(is_equal_approx(delta, 10.0 * (1.0 - 0.16)),
		"la veste de cuir absorbe 16%% des dégâts (delta %.1f)" % delta)
	var vest: Dictionary = pawn.apparel.get("torso", {})
	check(not vest.is_empty() and vest.hp < 80.0,
		"le vêtement s'use sous les coups (%.1f PV restants)" % vest.get("hp", -1.0))
	# vêtement détruit quand l'usure est épuisée
	pawn.apparel = {"torso": {"id": "vest_leather", "hp": 1.0}}
	pawn.health = PawnHealth.new()
	pawn.take_damage(10.0, null, "torso")
	check(not pawn.apparel.has("torso"), "un vêtement usé jusqu'à la trame est détruit")

	# --- 5. crise majeure non-pyromane : la furie frappe bien un autre colon
	pawn.traits = ["nervous"]
	pawn.mood = 5.0
	pawn.health = PawnHealth.new()
	other.pos = pawn.pos + Vector2(1.0, 0.0)
	other.needs.food = 95.0
	other.needs.rest = 95.0
	var foe_hp := other.hp
	var berserk_ok := false
	for i in 40:
		pawn.break_id = ""
		pawn.break_until = -1
		pawn.start_mental_break()
		if pawn.break_id in ["berserk", "sadistic"]:
			berserk_ok = true
			break
	check(berserk_ok, "crise majeure de type furie/sadisme déclenchée")
	if berserk_ok:
		var hit := false
		for i in 400:
			Game.sim_tick_for(30)
			if other.hp < foe_hp:
				hit = true
				break
		check(hit, "le colon en furie porte des coups à un camarade")
		check(pawn.state == Pawn.ST_BREAK or pawn.break_id.is_empty(),
			"la furie occupe bien l'état ST_BREAK")
	_finish()

func _finish() -> void:
	pawn_stop_all()
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)

func pawn_stop_all() -> void:
	for p in Game.pawns:
		p.break_id = ""
		p.break_until = -1
