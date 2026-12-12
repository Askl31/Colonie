class_name JobsCare
extends RefCounted
## Soins et captivité : prisonniers (capture, lit, nourrissage), visiteurs affamés, médecine.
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

## ---------------------------------------------------------------- prisonniers

func _free_prison_bed() -> Vector2i:
	## Un lit de prison libre (pas un plan, pas déjà occupé, pas réservé).
	var occupied := {}
	for r in Game.raiders:
		if r.prisoner and r.bed_tile != Vector2i(-1, -1):
			occupied[r.bed_tile] = true
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for idx in world.bcat("prison"):
		var b: Building = world.buildings.get(idx)
		if b == null or b.blueprint or not b.def().get("prison", false):
			continue
		var v := world.xy(idx)
		if occupied.has(v) or world.reserved(core._rkey(v)):
			continue
		# distance depuis la colonie (point de départ) pour un lit stable
		var d: float = v.distance_squared_to(world.cam_start)
		if d < best_d:
			best_d = d
			best = v
	return best

func _capture(pawn: Pawn) -> Dictionary:
	## Capturer un pillard qui s'est rendu : le porter jusqu'à un lit de prison.
	## (Recherche du prisonnier d'abord — le scan de lit coûte O(bâtiments).)
	var best: Raider = null
	var best_d := 1e9
	for r in Game.raiders:
		if r.dead or not r.surrendered or r.prisoner or r.carried_by != null:
			continue
		if world.reserved(r.res_key()):
			continue
		var d: float = r.tile().distance_squared_to(pawn.tile())
		if d < best_d:
			best_d = d
			best = r
	if best == null:
		return {}
	var bed := _free_prison_bed()
	if bed == Vector2i(-1, -1):
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	if not world.reserve(core._rkey(bed), pawn.id):
		world.unreserve(best.res_key())
		return {}
	return {"kind": "capture", "stand": best.tile(), "target": best.tile(),
		"foe": best, "bed": bed, "work_left": 1.0}

func _feed_prisoner(pawn: Pawn) -> Dictionary:
	## Nourrir un prisonnier affamé avec la meilleure nourriture à portée.
	var best: Raider = null
	for r in Game.raiders:
		if r.dead or not r.prisoner or r.food > 35.0:
			continue
		if world.reserved(r.res_key()):
			continue
		best = r
		break
	if best == null:
		return {}
	# pile de nourriture saine la plus proche (les repas avant le cru)
	var cands: Array = []
	for idx in world.items:
		var item_id := ""
		for s: ItemStack in world.items[idx]:
			if s.n > 0 and not s.forbidden and Defs.is_food(s.id) and s.id != Defs.ROTTEN:
				item_id = s.id
				break
		if not item_id.is_empty():
			cands.append({"t": world.xy(idx), "id": item_id})
	var food: Dictionary = {}
	var best_q := -1
	for c in cands:
		if world.reserved(core._rkey(c.t)):
			continue
		var q := Defs.food_quality(c.id)
		if q > best_q:
			best_q = q
			food = c
	if food.is_empty():
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	if not world.reserve(core._rkey(food.t), pawn.id):
		world.unreserve(best.res_key())
		return {}
	return {"kind": "feed", "stand": food.t, "src": food.t, "target": food.t,
		"item_id": food.id, "prisoner": best, "work_left": 1.0}

## ---------------------------------------------------------------- armes & munitions

func _feed_visitor(pawn: Pawn) -> Dictionary:
	## Nourrir un visiteur affamé (quête d'hospitalité) — même mécanique
	## d'apport que pour les prisonniers.
	var best: Visitor = null
	for v in Game.visitors:
		if v.dead or v.state == "leave" or v.food > 35.0:
			continue
		if world.reserved(v.res_key()):
			continue
		best = v
		break
	if best == null:
		return {}
	var cands: Array = []
	for idx in world.items:
		var item_id := ""
		for s: ItemStack in world.items[idx]:
			if s.n > 0 and not s.forbidden and Defs.is_food(s.id) and s.id != Defs.ROTTEN:
				item_id = s.id
				break
		if not item_id.is_empty():
			cands.append({"t": world.xy(idx), "id": item_id})
	var food: Dictionary = {}
	var best_q := -1
	for c in cands:
		if world.reserved(core._rkey(c.t)):
			continue
		var q := Defs.food_quality(c.id)
		if q > best_q:
			best_q = q
			food = c
	if food.is_empty():
		return {}
	if not world.reserve(best.res_key(), pawn.id):
		return {}
	if not world.reserve(core._rkey(food.t), pawn.id):
		world.unreserve(best.res_key())
		return {}
	return {"kind": "feed", "stand": food.t, "src": food.t, "target": food.t,
		"item_id": food.id, "visitor": best, "work_left": 1.0}

## ---------------------------------------------------------------- médecine

func _doctor(pawn: Pawn) -> Dictionary:
	if pawn.hp < 35.0:
		return {}
	var best: Pawn = null
	var best_d := 1e9
	for p in Game.pawns:
		if p == pawn or p.dead or p.hp >= 70.0:
			continue
		if Game.tick < p.tended_until:
			continue
		var d: float = pawn.tile().distance_squared_to(p.tile())
		if d < best_d and d < 3600.0:  # dans un rayon de 60 tuiles
			best_d = d
			best = p
	if best == null:
		return {}
	if not world.reserve("p%d" % best.id, pawn.id):
		return {}
	# médicament à portée ? (le meilleur d'abord : propre, bandage, herbale)
	var med: Dictionary = {}
	var med_item := ""
	for med_id in [Defs.MED2, Defs.BANDAGE, Defs.MED]:
		med = queries.nearest_stack(pawn, med_id, 1)
		if not med.is_empty() and pawn.tile().distance_to(med.target) <= 30.0:
			med_item = med_id
			break
		med = {}
	if not med.is_empty() and pawn.tile().distance_to(med.target) <= 30.0 \
			and world.reserve(core._rkey(med.target), pawn.id):
		return {"kind": "tend", "mode": "fetch", "stand": med.stand, "src": med.target, "med": med_item,
				"patient": best, "work_left": 500.0}
	return {"kind": "tend", "mode": "direct", "stand": pawn.tile(),
			"patient": best, "work_left": 500.0}
