extends Node
## Test de la santé modulaire : dégâts localisés, saignement, soins, mort.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _spawn_test_pawn() -> Pawn:
	var p := Pawn.new()
	p.id = 9000 + Game.pawns.size()
	p.pname = "Cobaye Test"
	p.pos = Vector2(30.5, 30.5)
	Game.add_child(p)
	return p

func _ready() -> void:
	Game.new_game(77)
	var pawn := _spawn_test_pawn()

	# --- 1. état initial
	check(pawn.hp == 100.0, "hp initial à 100 (%.1f)" % pawn.hp)
	check(pawn.health.hediffs.is_empty(), "aucun hediff au départ")

	# --- 2. dégâts localisés : la partie touchée encaisse, une blessure apparaît
	pawn.take_damage(10.0, null, "arm_l", "cut")
	var arm: Dictionary = pawn.health.parts["arm_l"]
	check(arm.hp < arm.hp_max, "bras gauche endommagé (%.1f/%.1f)" % [arm.hp, arm.hp_max])
	var wound: Hediff = null
	for h in pawn.health.hediffs:
		if h.id == "wound" and h.part == "arm_l":
			wound = h
	check(wound != null and wound.severity >= 9.5,
		"blessure créée sur le bras (%s)" % ("sév. %.1f" % wound.severity if wound else "aucune"))
	check(pawn.hp < 100.0 and pawn.hp >= 0.0, "hp affiché cohérent après coup (%.1f)" % pawn.hp)

	# --- 3. aggraver la même partie fusionne les blessures
	pawn.take_damage(10.0, null, "arm_l", "cut")
	var arm_wounds := 0
	for h in pawn.health.hediffs:
		if h.id == "wound" and h.part == "arm_l":
			arm_wounds += 1
	check(arm_wounds == 1, "les blessures d'une même partie fusionnent (%d)" % arm_wounds)

	# --- 4. partie aléatoire pondérée toujours valide
	var parts_hit := {}
	var all_valid := true
	for i in 200:
		var part := pawn.health.random_part(Game.rng_event)
		if not PawnHealth.PART_HP.has(part):
			all_valid = false
			break
		parts_hit[part] = true
	check(all_valid, "la partie aléatoire est toujours une partie valide")
	check(parts_hit.has("torso") and parts_hit.has("head"),
		"le tirage pondéré touche tête et torse")

	# --- 5. le saignement fait perdre des PV dans le temps
	var bleeder := _spawn_test_pawn()
	bleeder.take_damage(20.0, null, "torso", "cut")
	var control := _spawn_test_pawn()
	var hp0 := bleeder.hp
	var hp0c := control.hp
	for i in 5000:
		bleeder.health.tick(Game.rng_event)
		control.health.tick(Game.rng_event)
	check(bleeder.hp < hp0 - 2.0,
		"le saignement inflige des dégâts dans le temps (-%.2f)" % (hp0 - bleeder.hp))
	check(control.hp >= hp0c - 0.01, "aucune perte de PV sans blessure")

	# --- 6. les soins réduisent l'hediff le plus grave et restaurent les PV
	var patient := bleeder
	patient.tended_until = -1
	var doctor := _spawn_test_pawn()
	doctor.skills[Defs.SK_MED] = {"lv": 12, "xp": 0.0}
	var sev_before := 0.0
	for h in patient.health.hediffs:
		if h.id == "wound":
			sev_before = maxf(sev_before, h.severity)
	var hp_before := patient.hp
	doctor.job = {"kind": "tend", "patient": patient, "work_left": 1.0}
	doctor._tend_work_tick()
	var sev_after := 0.0
	for h in patient.health.hediffs:
		if h.id == "wound":
			sev_after = maxf(sev_after, h.severity)
	check(sev_after < sev_before,
		"le soin réduit la blessure la plus grave (%.1f -> %.1f)" % [sev_before, sev_after])
	check(patient.hp > hp_before, "le soin restaure les PV (%.1f -> %.1f)" % [hp_before, patient.hp])
	check(patient.tended_until > Game.tick, "répit de soin accordé")

	# --- 7. guérison naturelle : une petite blessure finit par disparaître
	# (sévérité <= 3 : sous le seuil d'infection, test déterministe)
	var healer := _spawn_test_pawn()
	healer.take_damage(3.0, null, "leg_r", "cut")
	var ticks_needed := int(3.0 / PawnHealth.WOUND_HEAL) + 100
	for i in ticks_needed:
		healer.health.tick(Game.rng_event)
	var still_wounded := false
	for h in healer.health.hediffs:
		if h.id == "wound" and h.part == "leg_r":
			still_wounded = true
	check(not still_wounded, "une petite blessure guérit naturellement")
	var leg: Dictionary = healer.health.parts["leg_r"]
	check(leg.hp >= leg.hp_max - 0.01, "la jambe est réparée après guérison (%.1f/%.1f)" % [leg.hp, leg.hp_max])
	# le saignement résiduel (touche le torse) s'efface au repos : quasi 100 %
	check(healer.hp > 95.0, "santé quasi restaurée après guérison (%.1f)" % healer.hp)

	# --- 8. mort : tête ou torse détruit
	var victim := _spawn_test_pawn()
	victim.take_damage(50.0, null, "head", "cut")
	check(victim.dead, "tête détruite = mort")
	var victim2 := _spawn_test_pawn()
	victim2.take_damage(60.0, null, "torso", "cut")
	check(victim2.dead, "torse détruit = mort")

	# --- 9. cohérence de l'hp affiché sur des dégâts en rafale
	var chaos := _spawn_test_pawn()
	for i in 40:
		chaos.take_damage(3.0, null, "", "cut")
		if chaos.dead:
			break
	check(chaos.hp >= 0.0 and chaos.hp <= 100.0,
		"hp toujours dans [0,100] après une rafale (%.1f)" % chaos.hp)

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
