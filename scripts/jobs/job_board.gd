class_name JobBoard
extends RefCounted
## Recherche de tâches par type de métier, pour un pion donné.
## Stratégie : candidats directs (désignations, piles, zones) triés par distance,
## puis vérification de réservation. L'accessibilité est tranchée par le pion
## (échec de chemin → mark_unreachable → candidat suivant au scan suivant).
##
## Façade : le code de recherche vit dans des modules (jobs_*.gd) ; JobBoard les
## construit (du noyau vers les modules de haut niveau), répartit les métiers et garde
## des méthodes de délégation pour tout ce qu'appellent le pion, l'interface et les tests.
## Les modules ne référencent pas JobBoard (pas de cycle RefCounted) ; l'état de scan
## consulté de l'extérieur (_clean_scan_cd, _haul_cands_tick) est exposé ici en propriétés.

var world: GWorld
var _core: JobsCore          # clés de réservation, zones, postes, tri par distance
var _queries: JobsQueries    # lit, loisir, pile et nourriture les plus proches
var _care: JobsCare          # médecine, prisonniers, visiteurs
var _combat: JobsCombat      # défense, armes et munitions
var _plants: JobsPlants      # agriculture, coupe
var _animals: JobsAnimals    # chasse, métier Animaux
var _craft_m: JobsCraft      # recherche, fabrication, cuisine
var _build: JobsBuild        # incendie, construction, nettoyage, minage, forage
var _haul_m: JobsHaul        # manutention, fouille, ravitaillement

var _clean_scan_cd: int:     # throttle du scan saletés (vague 11)
	get: return _build._clean_scan_cd
	set(v): _build._clean_scan_cd = v
var _haul_cands_tick: int:   # cache des tuiles à ranger (fenêtre 30 ticks)
	get: return _haul_m._haul_cands_tick
	set(v): _haul_m._haul_cands_tick = v

func _init(w: GWorld) -> void:
	world = w
	_core = JobsCore.new(w)
	_queries = JobsQueries.new(_core)
	_care = JobsCare.new(_core, _queries)
	_combat = JobsCombat.new(_core)
	_plants = JobsPlants.new(_core)
	_animals = JobsAnimals.new(_core, _queries)
	_craft_m = JobsCraft.new(_core, _queries)
	_build = JobsBuild.new(_core)
	_haul_m = JobsHaul.new(_core, _queries, _care, _combat)

func find_job_for(pawn: Pawn, work: String) -> Dictionary:
	if not pawn.outfit_allows(work):
		return {}
	match work:
		Defs.WORK_DEFENSE:
			return _combat._defense(pawn)
		Defs.WORK_DOCTOR:
			return _care._doctor(pawn)
		Defs.WORK_FIREFIGHT:
			return _build._firefight(pawn)
		Defs.WORK_HAUL:
			return _haul_m._haul(pawn)
		Defs.WORK_CLEAN:
			return _build._clean(pawn)
		Defs.WORK_BUILD:
			return _build._build_or_deconstruct(pawn)
		Defs.WORK_GROW:
			return _plants._grow(pawn)
		Defs.WORK_CUT:
			return _plants._cut(pawn)
		Defs.WORK_MINE:
			return _build._mine(pawn)
		Defs.WORK_DRILL:
			return _build._deep_drill(pawn)
		Defs.WORK_COOK:
			return _craft_m._cook(pawn)
		Defs.WORK_HUNT:
			return _animals._hunt(pawn)
		Defs.WORK_RESEARCH:
			return _craft_m._research(pawn)
		Defs.WORK_CRAFT:
			return _craft_m._craft(pawn, false)
		Defs.WORK_ANIMALS:
			return _animals._animal_work(pawn)
	return {}

func mark_unreachable(_pawn: Pawn, j: Dictionary) -> void:
	## Une cible dont le chemin a échoué : bloquée 30 s in-game pour tous.
	var kind: String = j.get("kind", "")
	var key := ""
	if kind == "fight":
		var foe = j.get("foe", null)
		if foe != null:
			key = foe.res_key()
	else:
		var t: Vector2i = j.get("target", j.get("source", j.get("stand", Vector2i(-1, -1))))
		if t.x >= 0:
			key = _core._rkey(t)
			if kind == "clean":
				key = "clean_%d" % world.idx_of(t)  # clé de réservation du nettoyage
	if key.is_empty():
		return
	var cur = world.reservations.get(key)
	if cur != null and cur is int and cur > 0:
		return  # réservé par un pion actif
	world.reservations[key] = -(Game.tick + 1800)

# ---------------------------------------------------------------- API publique (pion, UI)

func nearest_bed(pawn: Pawn) -> Dictionary:
	return _queries.nearest_bed(pawn)

func find_joy(pawn: Pawn) -> Dictionary:
	return _queries.find_joy(pawn)

func nearest_stack(pawn: Pawn, item_id: String, min_count := 1) -> Dictionary:
	return _queries.nearest_stack(pawn, item_id, min_count)

func nearest_food(pawn: Pawn) -> Dictionary:
	return _queries.nearest_food(pawn)

# ---------------------------------------------------------------- délégations (tests, bancs d'essai)

func _rkey(t: Vector2i) -> String:
	return _core._rkey(t)

func _zone_ok(pawn: Pawn, t: Vector2i) -> bool:
	return _core._zone_ok(pawn, t)

func _stand_near(pawn: Pawn, t: Vector2i, allow_self := true) -> Vector2i:
	return _core._stand_near(pawn, t, allow_self)

func _sorted_candidates(pawn: Pawn, tiles: Array) -> Array:
	return _core._sorted_candidates(pawn, tiles)

func _clean(pawn: Pawn) -> Dictionary:
	return _build._clean(pawn)

func _build_or_deconstruct(pawn: Pawn) -> Dictionary:
	return _build._build_or_deconstruct(pawn)

func _doctor(pawn: Pawn) -> Dictionary:
	return _care._doctor(pawn)

func _free_prison_bed() -> Vector2i:
	return _care._free_prison_bed()

func _stock_dest_for(from: Vector2i, item_id: String, pawn: Pawn = null) -> Vector2i:
	return _haul_m._stock_dest_for(from, item_id, pawn)

func _craft_missing_at(bench_t: Vector2i, rid: String) -> Dictionary:
	return _craft_m._craft_missing_at(bench_t, rid)
