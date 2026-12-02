extends Node
## Test du planning 24 h : sommeil forcé aux heures programmées (même sans
## fatigue), réveil à la fin du bloc, loisir sur les heures libres, et
## comportement inchangé avec le planning « tout travail » par défaut.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start
	var pawn: Pawn = Game.pawns[0]
	pawn.cancel_job()
	pawn.needs.food = 90.0
	pawn.needs.rest = 70.0
	pawn.needs["joy"] = 75.0
	for wk in pawn.priorities:
		pawn.priorities[wk] = 4   # aucun métier : le planning dicte tout

	# --- 1. planning par défaut (tout travail) : pas de sommeil imposé
	# t=0 → heure 6. Sim d'une heure : le colon reste éveillé (repos 70 %)
	Game.sim_tick_for(3000)
	check(pawn.state != Pawn.ST_SLEEP,
		"planning par défaut : pas de sieste imposée à 7 h (repos %.0f)" % pawn.needs.rest)

	# --- 2. bloc sommeil 13 h → 15 h : le colon se couche malgré lui
	for h in [13, 14, 15]:
		pawn.schedule[h] = 2
	Game.sim_tick_for(14500)   # t=17500 → heure 13
	check(pawn.state == Pawn.ST_SLEEP or pawn.job.get("kind", "") == "sleep",
		"à 13 h programmée, le colon dort (état %d)" % pawn.state)
	var resting: float = pawn.needs.rest
	# --- 3. réveil programmé à la fin du bloc (16 h)
	Game.sim_tick_for(7500)   # t=25000 → heure 16
	check(pawn.state != Pawn.ST_SLEEP,
		"à 16 h (hors bloc sommeil), le colon s'est réveillé (repos %.0f)" % pawn.needs.rest)
	check(pawn.needs.rest > resting, "le sommeil programmé a bien reposé")

	# --- 4. bloc loisir 17 h-18 h : le colon va jouer (échiquier posé)
	var joy_v := pawn.tile() + Vector2i(0, 2)
	if not w.walkable(joy_v):
		joy_v = w.free_adjacent(pawn.tile())
	w.add_building(joy_v, Defs.B_CHESS, false)
	pawn.schedule[17] = 3
	pawn.schedule[18] = 3
	Game.sim_tick_for(2500)   # t=27500 → heure 17
	pawn.cancel_job()          # libre de choisir : le loisir passe avant le travail
	var joy_before: float = pawn.needs.get("joy", 75.0)
	var joy_job := false
	for i in 300:
		Game.sim_tick_for(30)
		if pawn.job.get("kind", "") == "joy":
			joy_job = true
			break
	check(joy_job, "à 17 h programmée, le colon se rend à l'échiquier")
	Game.sim_tick_for(3000)
	check(pawn.needs.get("joy", 75.0) > joy_before,
		"le loisir fait remonter la joie (%.0f → %.0f)" % [joy_before, pawn.needs.get("joy", 75.0)])
	var played := false
	for t in pawn.thoughts:
		if t in ["played_chess", "played_pool", "watched_tv", "entertained"]:
			played = true
	check(played, "une pensée de divertissement accordée")

	# --- 5. hors blocs programmés, rien ne change pour le cerveau
	pawn.schedule[17] = 1
	pawn.schedule[18] = 1
	pawn.needs["joy"] = 60.0
	pawn.cancel_job()
	Game.sim_tick_for(2500)
	check(pawn.job.get("kind", "") != "joy" or pawn.needs.get("joy", 75.0) < 20.0,
		"en heures de travail, pas de loisir imposé")

	_finish()

func _finish() -> void:
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
