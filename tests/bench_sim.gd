extends Node
## Banc de performance de la simulation : colonie chargée (plans, lits, loisirs,
## ruches, raid) sur graine fixe. Imprime ms/tick et une empreinte de l'état
## final (doit rester identique avant/après une optimisation sans effet de jeu).

const TICKS := 3000

func _ready() -> void:
	Game.new_game(4242)
	var w := Game.world
	var s := w.cam_start
	var kinds: Array = [Defs.B_BED, Defs.B_BED_PRISON, Defs.B_POOL, Defs.B_TV, Defs.B_CHESS,
			Defs.B_WALL_WOOD, Defs.B_FIRE, Defs.B_BED, Defs.B_WALL_STONE]
	var n := 0
	for dy in range(-14, 15):
		for dx in range(-14, 15):
			var v := s + Vector2i(dx, dy)
			if not w.in_bounds(v) or w.buildings.has(w.idx_of(v)):
				continue
			if (dx + dy * 3) % 4 != 0 or w.t_at(v) == Defs.WATER:
				continue
			w.add_building(v, kinds[n % kinds.size()], true)
			n += 1
	for k in 6:
		var hv := s + Vector2i(18 + k * 3, -20 + k * 2)
		if w.in_bounds(hv) and not w.buildings.has(w.idx_of(hv)):
			w.add_building(hv, Defs.B_HIVE, false)
	w.add_stock_zone(Rect2i(s + Vector2i(-3, 5), Vector2i(5, 4)))
	var t0 := Time.get_ticks_usec()
	@warning_ignore("integer_division")
	Game.sim_tick_for(TICKS / 2)
	Game.start_raid(3)
	@warning_ignore("integer_division")
	Game.sim_tick_for(TICKS - TICKS / 2)
	var dt := float(Time.get_ticks_usec() - t0) / 1000.0
	print("BENCH plans posés=%d bâtiments=%d" % [n, w.buildings.size()])
	print("BENCH ms/tick=%.4f (total %.0f ms)" % [dt / float(TICKS), dt])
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
	print("BENCH EMPREINTE tick=%d bat=%d plans=%d objets=%d vivants=%d raiders=%d pos=(%.3f,%.3f)" % [
			Game.tick, w.buildings.size(), bps, items, alive, Game.raiders.size(), possum.x, possum.y])
	# micro-mesures (hors empreinte) : scans coûteux appelés par les cerveaux
	var pw: Pawn = Game.pawns[0]
	var jb = Game.jobs
	var reps := 300
	var m0 := Time.get_ticks_usec()
	for i in reps:
		jb.nearest_bed(pw)
	var m1 := Time.get_ticks_usec()
	for i in reps:
		jb._free_prison_bed()
	var m2 := Time.get_ticks_usec()
	for i in reps:
		jb._build_or_deconstruct(pw)
		w.reservations.clear()
	var m3 := Time.get_ticks_usec()
	for i in reps:
		Game.power.recompute()
	var m4 := Time.get_ticks_usec()
	for i in reps:
		Game.power.tick()
	var m5 := Time.get_ticks_usec()
	for i in reps:
		Game.social._engaged(pw)
	var m6 := Time.get_ticks_usec()
	print("MICRO us/appel : nearest_bed=%.1f prison_bed=%.1f build=%.1f power.recompute=%.1f power.tick=%.1f engaged=%.1f" % [
			float(m1 - m0) / reps, float(m2 - m1) / reps, float(m3 - m2) / reps,
			float(m4 - m3) / reps, float(m5 - m4) / reps, float(m6 - m5) / reps])
	for a in range(1, 41):
		for b in range(a + 1, 41):
			Game.social.relations["%d_%d" % [a, b]] = {"opinion": 10.0, "tags": {}}
	var m7 := Time.get_ticks_usec()
	for i in 20:
		Game.social._update_tags()
	print("MICRO us/appel : social._update_tags (780 relations)=%.1f" % [float(Time.get_ticks_usec() - m7) / 20.0])
	print("---- SUCCÈS ----")
	get_tree().quit()
