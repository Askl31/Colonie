extends Node
## Banc de performance « grosse colonie » : ~18 colons, base étendue (murs,
## portes, lits, postes, cuisine, loisirs, lampes, réseau électrique, champs,
## stocks, plans en attente), animaux et un raid au milieu de ~5000 ticks, sur
## graine fixe. Imprime ms/tick et une empreinte déterministe de l'état final
## (doit rester identique avant/après une optimisation sans effet de jeu).

const TICKS := 5000
const COLONISTS := 18

func _put(w: GWorld, v: Vector2i, id: String, bp := false) -> void:
	if w.in_bounds(v):
		w.add_building(v, id, bp)

func _room(w: GWorld, o: Vector2i, kind: int, bp: bool) -> void:
	## Cellule 8x7 : murs en périphérie, porte au bas, contenu selon `kind`.
	for y in 7:
		for x in 8:
			var v := o + Vector2i(x, y)
			if x == 0 or y == 0 or x == 7 or y == 6:
				_put(w, v, Defs.B_WALL_STONE if (x + y) % 3 == 0 else Defs.B_WALL_WOOD, bp)
	_put(w, o + Vector2i(4, 6), Defs.B_DOOR_AUTO if kind % 2 == 0 else Defs.B_DOOR, bp)
	var inner := func(dx: int, dy: int, id: String) -> void:
		_put(w, o + Vector2i(dx, dy), id, bp)
	match kind % 8:
		0, 5: # chambres
			for k in 4:
				@warning_ignore("integer_division")
				inner.call(1 + (k % 2) * 4, 1 + (k / 2) * 3, Defs.B_BED)
			inner.call(3, 1, Defs.B_LAMP)
			inner.call(3, 3, Defs.B_STOOL)
		1: # cuisine
			inner.call(1, 1, Defs.B_FIRE)
			inner.call(5, 1, Defs.B_FIRE)
			for k in 3:
				inner.call(2 + k, 3, Defs.B_TABLE)
				inner.call(2 + k, 4, Defs.B_STOOL)
			inner.call(6, 4, Defs.B_FRIDGE)
		2: # loisirs
			inner.call(1, 1, Defs.B_POOL)
			inner.call(5, 1, Defs.B_TV)
			inner.call(1, 4, Defs.B_CHESS)
			inner.call(5, 4, Defs.B_CHESS)
			inner.call(3, 3, Defs.B_LAMP)
		3: # atelier / recherche
			inner.call(1, 1, Defs.B_RESEARCH)
			inner.call(4, 1, Defs.B_RESEARCH)
			inner.call(1, 4, Defs.B_TABLE)
			inner.call(4, 4, Defs.B_TABLE)
			inner.call(6, 3, Defs.B_LAMP)
		4: # énergie
			inner.call(1, 1, Defs.B_GENERATOR)
			inner.call(3, 1, Defs.B_GENERATOR)
			inner.call(5, 1, Defs.B_BATTERY)
			inner.call(1, 4, Defs.B_BATTERY)
			for x in range(1, 7):
				inner.call(x, 3, Defs.B_CABLE)
			inner.call(4, 4, Defs.B_CABLE)
			inner.call(4, 5, Defs.B_CABLE)
		6: # prison
			inner.call(1, 1, Defs.B_BED_PRISON)
			inner.call(5, 1, Defs.B_BED_PRISON)
			inner.call(3, 4, Defs.B_LAMP)
		7: # hôpital / réserve
			inner.call(1, 1, Defs.B_BED_MEDICAL)
			inner.call(3, 1, Defs.B_BED_MEDICAL)
			inner.call(1, 4, Defs.B_SHELF)
			inner.call(5, 4, Defs.B_SHELF)
			inner.call(5, 1, Defs.B_VITALS_MONITOR)

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var s := w.cam_start
	var o0 := s + Vector2i(-22, -14)
	# terrain dégagé
	for dy in range(-6, 36):
		for dx in range(-6, 52):
			var v := o0 + Vector2i(dx, dy)
			if not w.in_bounds(v):
				continue
			if w.building_at(v) != null:
				w.remove_building(v)
			if w.plant_at(v) != null:
				w.remove_plant(v)
			if w.t_at(v) == Defs.WATER:
				w.set_terrain(v, Defs.SOIL)
	# 18 colons (les 4 premiers viennent du scénario)
	while Game.pawns.size() < COLONISTS:
		var p := Pawn.new()
		p.id = Game.pawn_seq
		Game.pawn_seq += 1
		p.randomize_look(Game.rng_event)
		p.randomize_personality(Game.rng_event)
		var k := Game.pawns.size()
		@warning_ignore("integer_division")
		p.pos = Vector2(s.x + 0.5 + (k % 6) - 2, s.y + 0.5 + (k / 6) + 3)
		p.pawn_died.connect(Game._on_pawn_died)
		Game.add_child(p)
		Game.pawns.append(p)
	# base : 3 rangées de 5 cellules (les 2 dernières cellules sont des plans)
	var n := 0
	for row in 3:
		for col in 5:
			var o := o0 + Vector2i(col * 8, row * 9)
			var kind := row * 5 + col
			_room(w, o, kind, row == 2 and col >= 3)
			n += 1
	# câbles de couloir et lampes extérieures
	for x in range(0, 40):
		_put(w, o0 + Vector2i(x, 7), Defs.B_CABLE)
		_put(w, o0 + Vector2i(x, 16), Defs.B_CABLE)
		if x % 5 == 2:
			_put(w, o0 + Vector2i(x, 8), Defs.B_LAMP)
			_put(w, o0 + Vector2i(x, 17), Defs.B_LAMP)
	# plans en attente supplémentaires (murs d'enceinte)
	for x in range(-2, 42):
		_put(w, o0 + Vector2i(x, 28), Defs.B_WALL_WOOD, true)
	for y in range(28, 34):
		_put(w, o0 + Vector2i(-2, y), Defs.B_WALL_WOOD, true)
		_put(w, o0 + Vector2i(41, y), Defs.B_WALL_WOOD, true)
	# champs, stocks, enclos
	w.add_grow_zone(Rect2i(o0 + Vector2i(0, 20), Vector2i(10, 6)), Defs.P_RICE)
	w.add_grow_zone(Rect2i(o0 + Vector2i(12, 20), Vector2i(10, 6)), Defs.P_POTATO_PLANT)
	w.add_grow_zone(Rect2i(o0 + Vector2i(24, 20), Vector2i(8, 6)), Defs.P_CORN_PLANT)
	w.add_stock_zone(Rect2i(o0 + Vector2i(-5, 0), Vector2i(4, 12)))
	w.add_stock_zone(Rect2i(o0 + Vector2i(34, 28), Vector2i(8, 4)))
	w.add_pen_zone(Rect2i(o0 + Vector2i(44, 4), Vector2i(8, 8)))
	w.add_item(o0 + Vector2i(-6, 14), Defs.WOOD, 600)
	w.add_item(o0 + Vector2i(-6, 15), Defs.STONE, 300)
	w.add_item(o0 + Vector2i(-6, 16), Defs.STEEL, 300)
	for k in 12:
		w.add_item(o0 + Vector2i(-6 + k, 17), Defs.RICE, 40)
	# animaux
	var ids := ["cow", "cow", "sheep", "sheep", "chicken", "chicken", "dog", "dog", "horse", "cat"]
	for k in ids.size():
		@warning_ignore("integer_division")
		Game.spawn_animal(ids[k], o0 + Vector2i(46 + k % 4, 5 + k / 4))
	var t0 := Time.get_ticks_usec()
	@warning_ignore("integer_division")
	Game.sim_tick_for(TICKS / 2)
	Game.start_raid(8)
	@warning_ignore("integer_division")
	Game.sim_tick_for(TICKS - TICKS / 2)
	var dt := float(Time.get_ticks_usec() - t0) / 1000.0
	print("BENCH_BIG cellules=%d bâtiments=%d colons=%d animaux=%d" % [n, w.buildings.size(), Game.pawns.size(), Game.animals.size()])
	print("BENCH_BIG ms/tick=%.4f (total %.0f ms)" % [dt / float(TICKS), dt])
	var possum := Vector2.ZERO
	var alive := 0
	for p in Game.pawns:
		possum += p.pos
		if not p.dead:
			alive += 1
	var bps := 0
	for idx in w.buildings:
		if w.buildings[idx].blueprint:
			bps += 1
	var items := 0
	for i in w.items:
		for st in w.items[i]:
			items += st.n
	print("BENCH_BIG EMPREINTE tick=%d bat=%d plans=%d objets=%d vivants=%d raiders=%d pos=(%.3f,%.3f)" % [
			Game.tick, w.buildings.size(), bps, items, alive, Game.raiders.size(), possum.x, possum.y])
	print("---- SUCCÈS ----")
	get_tree().quit()
