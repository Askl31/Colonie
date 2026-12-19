extends Node
## Index de performance (session 35) : l'index des piles d'objets (world.item_tiles_ordered)
## et la recherche spatiale de bâtiments (buildings_in_radius) doivent rester identiques
## à un scan complet ; nearest_stack / nearest_food et Combat.explode aussi.

const SAVE := "user://perf_idx.save"

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _scan_tiles(w: GWorld, ids: Array) -> Array:
	## Référence : scan complet de world.items dans l'ordre des clés.
	var out := []
	for idx in w.items:
		for s: ItemStack in w.items[idx]:
			if s.id in ids:
				out.append(idx)
				break
	return out

func _ids_ok(w: GWorld, ids: Array) -> bool:
	return _scan_tiles(w, ids) == Array(w.item_tiles_ordered(ids))

func _all_ok(w: GWorld) -> bool:
	var all_ids: Array = Defs.ITEMS.keys()
	for id: String in all_ids:
		if not _ids_ok(w, [id]):
			return false
	var foods: Array = all_ids.filter(func(x): return Defs.is_food(x))
	return _ids_ok(w, foods)

## Référence de nearest_stack (ancienne implémentation : scan complet).
func _ref_stack(pawn: Pawn, item_id: String, min_count: int) -> Dictionary:
	var w := Game.world
	var cands: Array = []
	for idx in w.items:
		for s: ItemStack in w.items[idx]:
			if s.id == item_id and s.n >= min_count and not s.forbidden:
				cands.append(w.xy(idx))
				break
	for t: Vector2i in Game.jobs._sorted_candidates(pawn, cands):
		if not w.reserved(Game.jobs._core._rkey(t)):
			return {"stand": t, "target": t}
	return {}

## Référence de nearest_food (ancienne implémentation : scan complet).
func _ref_food(pawn: Pawn) -> Dictionary:
	var w := Game.world
	var skip_rotten: bool = pawn.needs.food > 20.0
	var by_type := {}
	for idx in w.items:
		var v := w.xy(idx)
		var d := v.distance_squared_to(pawn.tile())
		for s: ItemStack in w.items[idx]:
			if s.forbidden or not Defs.is_food(s.id):
				continue
			if s.id == Defs.ROTTEN and skip_rotten:
				continue
			if not by_type.has(s.id):
				by_type[s.id] = []
			(by_type[s.id] as Array).append({"t": v, "d": d})
	var best_q := -1
	var found: Dictionary = {}
	for food_id: String in Defs.ITEMS:
		var piles: Array = by_type.get(food_id, [])
		if piles.is_empty():
			continue
		piles.sort_custom(func(a, b): return a.d < b.d)
		for e in piles:
			if w.reserved(Game.jobs._core._rkey(e.t)):
				continue
			var q := Defs.food_quality(food_id)
			if q > best_q:
				best_q = q
				found = {"stand": e.t, "target": e.t, "item_id": food_id}
				break
	return found

func _queries_equal(pawn: Pawn, label: String) -> void:
	for id in [Defs.WOOD, Defs.STONE, Defs.MEAT, Defs.ROTTEN, Defs.MED]:
		for mc in [1, 40]:
			check(Game.jobs.nearest_stack(pawn, id, mc) == _ref_stack(pawn, id, mc),
				"%s : nearest_stack(%s, %d) identique au scan" % [label, id, mc])
	for hunger in [10.0, 80.0]:
		pawn.needs.food = hunger
		check(Game.jobs.nearest_food(pawn) == _ref_food(pawn),
			"%s : nearest_food (faim %d) identique au scan" % [label, int(hunger)])

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	check(_all_ok(w), "index cohérent après new_game")
	var pawn: Pawn = Game.pawns[0]
	_queries_equal(pawn, "départ")

	# --- série de mutations pseudo-aléatoires (graine fixe)
	var rng := RandomNumberGenerator.new()
	rng.seed = 123
	var start := w.cam_start
	var kinds: Array = [Defs.WOOD, Defs.STONE, Defs.MEAT, Defs.MED, Defs.ROTTEN]
	for k in 600:
		var v := start + Vector2i(rng.randi_range(-12, 12), rng.randi_range(-12, 12))
		if not w.in_bounds(v):
			continue
		var id: String = kinds[rng.randi_range(0, kinds.size() - 1)]
		match rng.randi_range(0, 3):
			0, 1:
				w.add_item(v, id, rng.randi_range(1, 60), rng.randi_range(-1, 3))
			2:
				w.take_items(v, id, rng.randi_range(1, 80))
			3:
				w.set_tile_forbidden(v, rng.randf() < 0.5)
		if k % 100 == 99:
			check(_all_ok(w), "index cohérent après %d mutations (ajout/retrait/interdit)" % (k + 1))
			_queries_equal(pawn, "mutations %d" % (k + 1))

	# --- péremption : la viande devient avariée (tick_items)
	var vm := start + Vector2i(3, 3)
	w.add_item(vm, Defs.MEAT, 5, 9)
	var ms: ItemStack = null
	for s: ItemStack in w.items_at(vm):
		if s.id == Defs.MEAT and s.quality == 9:
			ms = s
	ms.rot = 30
	w.tick_items()
	check(not w.items_at(vm).has(ms) and w.items_at(vm).any(func(x): return x.id == Defs.ROTTEN), "viande périmée -> avariée")
	check(_all_ok(w), "index cohérent après péremption")
	_queries_equal(pawn, "péremption")

	# --- accès direct puis reconstruction
	for idx in w.items.keys():
		if idx % 3 == 0:
			w.items.erase(idx)
	w.rebuild_item_index()
	check(_all_ok(w), "index cohérent après rebuild_item_index")
	w.add_item(start + Vector2i(1, 1), Defs.WOOD, 10)
	check(_all_ok(w), "index cohérent après ajout post-rebuild")

	# --- sauvegarde / chargement
	check(SaveLoad.save_game(SAVE, "perf"), "sauvegarde écrite")
	check(SaveLoad.load_game(SAVE), "chargement")
	w = Game.world
	pawn = Game.pawns[0]
	check(_all_ok(w), "index cohérent après chargement")
	_queries_equal(pawn, "après chargement")
	w.add_item(start + Vector2i(2, 2), Defs.MEAT, 7)
	w.take_items(start + Vector2i(1, 1), Defs.WOOD, 999)
	check(_all_ok(w), "index cohérent après mutations post-chargement")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

	# --- explosion : mêmes bâtiments touchés qu'un scan complet
	Game.new_game(778)
	w = Game.world
	start = w.cam_start
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var v := start + Vector2i(dx, dy)
			if (dx * 7 + dy * 3) % 4 == 0 and w.buildings.get(w.idx_of(v)) == null and w.in_bounds(v):
				w.add_building(v, Defs.B_WALL_WOOD)
	# un plan (jamais endommagé) et un bâtiment retiré puis reposé (change l'ordre des clés)
	w.add_building(start + Vector2i(2, 2), Defs.B_WALL_WOOD, true)
	for radius in [1.0, 2.5, 4.0, 7.5]:
		var c := Vector2(start.x + 0.5 + 0.3, start.y + 0.5 - 0.2)
		var ref_hits := []
		for idx in w.buildings.keys():
			var v := w.xy(idx)
			if Vector2(v.x + 0.5, v.y + 0.5).distance_to(c) <= radius:
				ref_hits.append(idx)
		check(ref_hits == Array(w.buildings_in_radius(c, radius)),
			"buildings_in_radius(%.1f) = scan complet (%d bâtiments, même ordre)" % [radius, ref_hits.size()])
	var cen := start + Vector2i(1, 0)
	var rad := 5.0
	var cc := Vector2(cen.x + 0.5, cen.y + 0.5)
	var exp_hp := {}
	for idx in w.buildings.keys():
		var b: Building = w.buildings[idx]
		var v := w.xy(idx)
		var d: float = Vector2(v.x + 0.5, v.y + 0.5).distance_to(cc)
		if d <= rad and not b.blueprint:
			exp_hp[idx] = int(float(b.hp) - 30.0 * (1.0 - d / rad * 0.5))
	var before := {}
	for idx in w.buildings:
		before[idx] = w.buildings[idx].hp
	Combat.explode(cen, rad, 30.0)
	var touched_ok := true
	for idx in before:
		var b: Building = w.buildings.get(idx)
		if exp_hp.has(idx):
			if exp_hp[idx] <= 0:
				touched_ok = touched_ok and b == null
			else:
				touched_ok = touched_ok and b != null and b.hp == exp_hp[idx]
		else:
			touched_ok = touched_ok and b != null and b.hp == before[idx]
	check(not exp_hp.is_empty() and touched_ok, "explode touche exactement les bâtiments du scan complet (%d)" % exp_hp.size())
	check(_all_ok(w), "index cohérent après explosion (débris)")

	print("---- SUCCÈS ----" if failures == 0 else "---- %d ÉCHEC(S) ----" % failures)
	get_tree().quit(1 if failures > 0 else 0)
