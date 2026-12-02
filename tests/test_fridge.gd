extends Node
## Test réfrigération (vague 5) : un frigo alimenté ralentit ×10 la
## péremption dans son rayon de 3×3 ; sans courant, pourrissement normal.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(41)
	var w := Game.world
	var base := w.cam_start

	# --- grille : générateur -- câbles -- frigo
	var gen_v := base + Vector2i(2, -6)
	var c1 := base + Vector2i(3, -6)
	var c2 := base + Vector2i(4, -6)
	var fridge_v := base + Vector2i(5, -6)
	w.add_building(gen_v, Defs.B_GENERATOR, false)
	w.add_building(c1, Defs.B_CABLE, false)
	w.add_building(c2, Defs.B_CABLE, false)
	w.add_building(fridge_v, Defs.B_FRIDGE, false)
	(w.building_at(gen_v) as Building).fuel = 25.0
	Game.power.recompute()
	Game.power.tick()
	check(Game.power.is_on(w.idx_of(fridge_v)), "le frigo est alimenté")

	# --- deux piles de viande : une dans le rayon du frigo, une loin
	var inside_v := fridge_v + Vector2i(0, 1)     # 3×3 autour du frigo
	var outside_v := base + Vector2i(-4, 2)      # loin de tout frigo
	w.add_item(inside_v, Defs.MEAT, 10)
	w.add_item(outside_v, Defs.MEAT, 10)
	(w.items_at(inside_v)[0] as ItemStack).rot = 600
	(w.items_at(outside_v)[0] as ItemStack).rot = 600
	check(w.is_refrigerated(inside_v), "la tuile à côté du frigo est réfrigérée")
	check(not w.is_refrigerated(outside_v), "la tuile loin du frigo ne l'est pas")

	# --- 10 passes de péremption (60 ticks chacune) : appel direct,
	#     sans simulation des colons (personne ne vient ranger la viande)
	for i in 10:
		w.tick_items()
	var in_rot: int = (w.items_at(inside_v)[0] as ItemStack).rot
	var out_stack: ItemStack = w.items_at(outside_v)[0]
	check(in_rot == 540, "viande réfrigérée : vieillit de 60 seulement (540) [%d]" % in_rot)
	check(out_stack.id == Defs.ROTTEN and out_stack.n == 10,
		"viande à l'air libre : avariée après 600 ticks")
	w.remove_building(c2)
	Game.power.recompute()
	Game.power.tick()
	check(not Game.power.is_on(w.idx_of(fridge_v)), "câble coupé : le frigo s'éteint")
	check(not w.is_refrigerated(inside_v),
		"la zone réfrigérée disparaît avec la panne")

	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC"))
	get_tree().quit(0 if failures == 0 else 1)
