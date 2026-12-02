extends Node
## Test du système de recherche : banc de recherche, progression par un
## colon, déverrouillage des recettes / bâtiments / cultures, persistance.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start

	# --- 1. état initial : rien de débloqué
	check(Game.research.done_count() == 0, "aucune recherche au départ")
	check(not Game.research.recipe_unlocked("fine_meal"), "repas fin verrouillé")
	check(not Game.research.building_unlocked(Defs.B_TV), "TV verrouillée")
	check(not Game.research.plant_unlocked(Defs.P_CORN_PLANT), "maïs verrouillé")
	check(not Game.research.can_research("lavish_cooking"),
		"gastronomie bloquée par ses prérequis")
	check(Game.research.set_current("fine_cooking"),
		"projet « cuisine raffinée » sélectionné")
	check(not Game.research.set_current("lavish_cooking"),
		"un nœud verrouillé ne peut pas être sélectionné")
	check(Game.research.current == "fine_cooking", "le projet courant est inchangé")

	# --- 2. banc de recherche installé d'office (pas de chantier)
	var bench_t := start + Vector2i(2, 2)
	var bench: Building = w.add_building(bench_t, Defs.B_RESEARCH, false)
	check(bench != null and not bench.blueprint, "banc de recherche installé")
	for p in Game.pawns:
		p.priorities[Defs.WORK_RESEARCH] = 1

	# --- 3. simulation : un colon bosse au banc, le projet s'achève
	Game.sim_tick_for(800)
	check(Game.research.progress > 0.0 or Game.research.is_done("fine_cooking"),
		"le projet avance (%.0f/900 points)" % Game.research.progress)
	Game.sim_tick_for(7000)
	check(Game.research.is_done("fine_cooking"), "cuisine raffinée terminée")
	check(Game.research.current.is_empty(), "plus de projet courant après achèvement")
	check(Game.research.recipe_unlocked("fine_meal"), "recette du repas fin débloquée")
	check(Game.research.can_research("lavish_cooking"),
		"gastronomie désormais accessible")

	# --- 4. déverrouillages : bâtiments et cultures selon le nœud
	Game.research.done["recreation_room"] = true
	check(Game.research.building_unlocked(Defs.B_POOL),
		"billard débloqué par « salle de détente »")
	check(not Game.research.building_unlocked(Defs.B_TV), "TV encore verrouillée")
	Game.research.done["basic_electronics"] = true
	check(Game.research.building_unlocked(Defs.B_TV), "TV débloquée par l'électronique")
	Game.research.done["corn_cultivation"] = true
	check(Game.research.plant_unlocked(Defs.P_CORN_PLANT), "culture du maïs débloquée")
	check(Game.research.crop_growth_mult() == 1.0, "croissance normale sans fertilisation")
	Game.research.done["fertilization"] = true
	check(Game.research.crop_growth_mult() > 1.0,
		"la fertilisation accélère les cultures (x%.2f)" % Game.research.crop_growth_mult())

	# --- 5. persistance (save v6)
	var path := "user://test_research_v6.save"
	check(SaveLoad.save_game(path, "Test recherche v6"), "sauvegarde écrite")
	check(SaveLoad.load_game(path), "rechargement de la sauvegarde")
	check(Game.research.is_done("fine_cooking") and Game.research.is_done("basic_electronics"),
		"recherches achevées restaurées")
	check(Game.research.recipe_unlocked("fine_meal"), "déverrouillage restauré")
	check(Game.research.plant_unlocked(Defs.P_CORN_PLANT), "culture restaurée")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	_finish()

func _finish() -> void:
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
