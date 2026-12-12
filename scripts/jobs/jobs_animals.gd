class_name JobsAnimals
extends RefCounted
## Chasse et métier Animaux (abattage, produits, apprivoisement, dressage).
## Module de JobBoard : le code est déplacé tel quel depuis job_board.gd (état propre au
## module conservé ici ; JobBoard garde des méthodes de délégation pour l'API publique).
## Les modules ne référencent jamais JobBoard (pas de cycle RefCounted) : ils reçoivent
## le noyau (JobsCore) et, au besoin, des modules de niveau inférieur.

var world: GWorld
var core: JobsCore
var queries: JobsQueries

func _init(c: JobsCore, queries_m: JobsQueries) -> void:
	core = c
	world = c.world
	queries = queries_m

## ---------------------------------------------------------------- chasse

func _hunt(pawn: Pawn) -> Dictionary:
	var best: Animal = null
	var best_d := 1e9
	for a in Game.animals:
		if a.dead or not a.hunt_flag or not core._zone_ok(pawn, a.tile()):
			continue
		var d: float = pawn.tile().distance_to(a.tile())
		if d < best_d and d < 90.0:
			best_d = d
			best = a
	if best == null:
		return {}
	if not world.reserve("a%d" % best.id, pawn.id):
		return {}
	return {"kind": "fight", "foe": best, "work_left": 1.0}

## ---------------------------------------------------------------- animaux (vague 6)

func _animal_work(pawn: Pawn) -> Dictionary:
	## Priorités du métier Animaux : abattage > traite/tonte/œufs >
	## apprivoisement > dressage.
	var j := _slaughter_animal(pawn)
	if not j.is_empty():
		return j
	j = _collect_product(pawn)
	if not j.is_empty():
		return j
	j = _tame_animal(pawn)
	if not j.is_empty():
		return j
	return _train_animal(pawn)

func _slaughter_animal(pawn: Pawn) -> Dictionary:
	var best: Animal = null
	var best_d := 1e9
	for a in Game.animals:
		if a.dead or not a.slaughter_flag or not core._zone_ok(pawn, a.tile()):
			continue
		if world.reserved(a.res_key()):
			continue
		var d: float = pawn.tile().distance_squared_to(a.tile())
		if d < best_d:
			best_d = d
			best = a
	if best == null:
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	return {"kind": "slaughter", "animal": best, "stand": best.tile(),
		"target": best.tile(), "work_left": 140.0}

func _collect_product(pawn: Pawn) -> Dictionary:
	var best: Animal = null
	var best_d := 1e9
	for a in Game.animals:
		if a.dead or not a.tamed or a.product_ready.is_empty() or not core._zone_ok(pawn, a.tile()):
			continue
		if world.reserved(a.res_key()):
			continue
		var d: float = pawn.tile().distance_squared_to(a.tile())
		if d < best_d:
			best_d = d
			best = a
	if best == null:
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	return {"kind": "collect_product", "animal": best, "stand": best.tile(),
		"target": best.tile(), "work_left": 160.0}

func _tame_animal(pawn: Pawn) -> Dictionary:
	var best: Animal = null
	var best_d := 1e9
	for a in Game.animals:
		if a.dead or a.tamed or a.manhunter or not a.tame_flag:
			continue
		if not a.def().get("tameable", false) or not core._zone_ok(pawn, a.tile()):
			continue
		if world.reserved(a.res_key()):
			continue
		var d: float = pawn.tile().distance_squared_to(a.tile())
		if d < best_d:
			best_d = d
			best = a
	if best == null:
		return {}
	var diet: String = best.def().get("diet", "herb")
	var foods: Array = Defs.ANIMAL_FOOD_CARN if diet == "carn" else (
		Defs.ANIMAL_FOOD_HERB + Defs.ANIMAL_FOOD_CARN if diet == "omni" else Defs.ANIMAL_FOOD_HERB)
	var src: Dictionary = {}
	var food_id := ""
	for fid in foods:
		var found := queries.nearest_stack(pawn, fid, 1)
		if not found.is_empty() and core._zone_ok(pawn, found.target):
			src = found
			food_id = fid
			break
	if src.is_empty():
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	if not world.reserve(core._rkey(src.target), pawn.id):
		world.unreserve(best.res_key())
		return {}
	return {"kind": "tame", "mode": "fetch", "animal": best, "stand": src.stand,
		"src": src.target, "target": src.target, "item_id": food_id, "work_left": 180.0}

func _train_animal(pawn: Pawn) -> Dictionary:
	var best: Animal = null
	var best_action := ""
	var best_d := 1e9
	for a in Game.animals:
		if a.dead or not a.tamed or not core._zone_ok(pawn, a.tile()):
			continue
		if world.reserved(a.res_key()):
			continue
		var next_act := ""
		for act in a.def().get("trainable", []):
			if not a.trained(act):
				next_act = act
				break
		if next_act.is_empty():
			continue
		var d: float = pawn.tile().distance_squared_to(a.tile())
		if d < best_d:
			best_d = d
			best = a
			best_action = next_act
	if best == null:
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	return {"kind": "train_animal", "animal": best, "action": best_action,
		"stand": best.tile(), "target": best.tile(), "work_left": 200.0}
