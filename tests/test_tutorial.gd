extends Node
## Test du tutoriel guidé (vague 16) : moteur TutorialSystem — pause forcée,
## verrouillage des entrées, détection de chaque type d'action (sélection,
## vitesse, zone, désignation, plans, priorité, draft, sauvegarde),
## navigation et sérialisation. La détection par poll (0,25 s) impose de
## laisser tourner quelques frames entre chaque geste.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(1234)
	check(Game.tutorial != null, "tutoriel instancié dans l'autoload Game")
	check(not Game.tutorial.is_active(), "inactif au départ d'une partie libre")

	# --- démarrage : pause + étape 1 bloquante
	Game.tutorial.start()
	check(Game.tutorial.is_active() and Game.tutorial.step_index == 0,
		"start() : actif, étape 0 (welcome)")
	check(Game.speed == 0, "jeu en pause pendant le tutoriel")
	check(Game.tutorial.input_locked(), "étape info : entrées verrouillées")
	var step0: Dictionary = Game.tutorial.current_step()
	check(step0.get("kind", "") == "info", "étape 0 de type info")

	# --- navigation : next/prev
	Game.tutorial.next()
	check(Game.tutorial.step_index == 1, "next() : étape 1 (camera)")
	check(Game.tutorial.camera_allowed(), "étape do : caméra autorisée")
	Game.tutorial.prev()
	check(Game.tutorial.step_index == 0, "prev() : retour à l'étape 0")
	Game.tutorial.next()

	# --- action camera (ponctuelle : action_seen)
	Game.tutorial.action_seen("camera")
	check(Game.tutorial.step_index == 2, "action camera détectée → étape select")

	# --- action select_pawn (poll)
	Game.select(Game.pawns[0])
	await _poll()
	check(Game.tutorial.step_index == 3, "sélection d'un colon détectée → étape time")

	# --- action speed_key (poll : vitesse > 0)
	Game.set_speed(2)
	await _poll()
	check(Game.tutorial.step_index == 4, "changement de vitesse détecté → étape stock")
	check(Game.speed == 0, "étape suivante : retour en pause automatique")

	# --- action stock_zone (poll)
	var w := Game.world
	var start := w.cam_start
	w.add_stock_zone(Rect2i(start + Vector2i(-3, 4), Vector2i(4, 3)))
	await _poll()
	check(Game.tutorial.step_index == 5, "zone de stock créée → étape chop")

	# --- action designate_chop (poll, 3 arbres)
	var chopped := 0
	for idx in w.plants:
		var pl: Plant = w.plants[idx]
		if pl.def().kind == "tree" and chopped < 3:
			w.designate("chop", w.xy(idx))
			chopped += 1
	check(chopped >= 3, "trois arbres désignés pour l'étape chop")
	await _poll()
	check(Game.tutorial.step_index == 6, "abattage désigné → étape grow")

	# --- action grow_zone (poll)
	w.add_grow_zone(Rect2i(start + Vector2i(2, 2), Vector2i(4, 3)), Defs.P_RICE)
	await _poll()
	check(Game.tutorial.step_index == 7, "zone de culture créée → étape lit")

	# --- action blueprint:bed (poll)
	var bed_tile := _free_tile(start)
	check(bed_tile != Vector2i(-1, -1), "tuile libre trouvée pour le lit")
	w.add_building(bed_tile, Defs.B_BED, true)
	await _poll()
	check(Game.tutorial.step_index == 8, "plan de lit posé → étape feu de camp")

	# --- action blueprint:campfire (poll)
	var fire_tile := _free_tile(start + Vector2i(3, 0))
	w.add_building(fire_tile, Defs.B_FIRE, true)
	await _poll()
	check(Game.tutorial.step_index == 9, "plan de feu de camp posé → étape travail")

	# --- action work_priority (poll)
	Game.pawns[0].priorities[Defs.WORK_COOK] = 1
	await _poll()
	check(Game.tutorial.step_index == 10, "priorité Cuisine réglée → étape nourriture (info)")

	# --- étapes info : Suivant jusqu'à la défense
	for i in 3:
		Game.tutorial.next()
	check(Game.tutorial.step_index == 13, "trois étapes info passées → étape défense")
	var step13: Dictionary = Game.tutorial.current_step()
	check("R" in step13.get("allow_keys", []), "étape défense : touche R autorisée")

	# --- action draft (poll)
	Game.toggle_draft(Game.pawns[1])
	await _poll()
	check(not Game.tutorial.is_active(), "mobilisation détectée : tutoriel terminé")
	check(Game.speed > 0, "vitesse restaurée à la fin du tutoriel")
	check(bool(GameOptions.get_value("tutorial_done")), "tutoriel marqué terminé (options)")

	# --- skip : navigation rapide + alternative « save » pour l'étape finale
	Game.tutorial.start()
	var guard := 0
	while Game.tutorial.step_index < 13 and guard < 20:
		Game.tutorial.skip_step()
		guard += 1
	check(Game.tutorial.step_index == 13, "skip_step() : saut jusqu'à l'étape défense")
	Game.tutorial.action_seen("save")
	check(not Game.tutorial.is_active(), "sauvegarde F5 acceptée comme geste final")

	# --- sérialisation / restauration
	Game.tutorial.start()
	Game.tutorial.next()
	var ser: Dictionary = Game.tutorial.serialize()
	Game.tutorial.reset()
	check(not Game.tutorial.is_active(), "reset() : tutoriel inactif")
	Game.tutorial.restore(ser)
	check(Game.tutorial.is_active() and Game.tutorial.step_index == 1,
		"restore() : reprise à l'étape sérialisée")
	check(Game.speed == 0, "restore() : pause forcée sur reprise")
	Game.tutorial.stop(true)
	check(Game.speed > 0, "stop(skipped) : vitesse restaurée")

	# --- une nouvelle partie éteint le tutoriel
	Game.new_game(5678)
	check(not Game.tutorial.is_active(), "new_game() : tutoriel remis à zéro")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)

## Laisse le poll du tutoriel (0,25 s) détecter les conditions du monde.
func _poll() -> void:
	await get_tree().create_timer(0.35).timeout

func _free_tile(near: Vector2i) -> Vector2i:
	## Première tuile praticable sans bâtiment près d'un point.
	var w := Game.world
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var v := near + Vector2i(dx, dy)
			if w.walkable(v) and w.building_at(v) == null and w.plant_at(v) == null:
				return v
	return Vector2i(-1, -1)
