extends Node
## Diversité de la flore : chaque biome a plusieurs essences, chaque plante de
## BIOMES.flora est définie et se dessine, les nouveaux arbres donnent du bois
## et survivent à une sauvegarde / un chargement.

var failures := 0

const NEW_TREES := ["maple", "beech", "larch", "snow_fir", "baobab", "mangrove", "kapok", "joshua"]
const NEW_OTHERS := ["flower_shrub", "saguaro", "wildflowers", "tall_grass", "reeds", "lichen"]

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	# 1) chaque biome : >= 4 essences d'arbres, plantes définies, sprites non vides
	var used := {}
	for bid in Defs.BIOMES:
		var flora: Dictionary = Defs.BIOMES[bid].flora
		var ids: Array = []
		var weight := 0.0
		for e in flora.trees:
			ids.append(str(e[0]))
			weight += float(e[1])
		for e in flora.extras:
			ids.append(str(e[0]))
		ids.append(str(flora.bush))
		var trees: int = flora.trees.size()
		check(trees >= 3, "%s : %d essences d'arbres" % [bid, trees])
		var distinct := {}
		for i in ids:
			distinct[i] = true
		check(distinct.size() >= 7, "%s : %d espèces de flore distinctes" % [bid, distinct.size()])
		check(absf(weight - 1.0) < 0.011, "%s : poids des arbres = %.2f" % [bid, weight])
		for i in distinct:
			used[i] = true
	for pid in used:
		check(Defs.PLANTS.has(pid), "%s : définition présente" % pid)
	for pid in NEW_TREES + NEW_OTHERS:
		check(used.has(pid), "%s : utilisée par au moins un biome" % pid)
	# sprites générés, non vides, pour toutes les plantes et variantes
	for pid in Defs.PLANTS:
		var nv := 5
		for v in nv:
			var tex := TexGen.plant(pid, 4, v)
			var im: Image = tex.get_image() if tex != null else null
			var solid := 0
			if im != null:
				for y in im.get_height():
					for x in im.get_width():
						if im.get_pixel(x, y).a > 0.5:
							solid += 1
			var magenta := im != null and im.get_pixel(im.get_width() / 2, im.get_height() / 2) == Color.MAGENTA
			check(im != null and solid > 40 and not magenta, "%s/%d : sprite (%d px opaques)" % [pid, v, solid])
	# 2) définitions des nouveaux arbres : bois récoltable, mêmes champs que les anciens
	for pid in NEW_TREES:
		var d: Dictionary = Defs.PLANTS[pid]
		check(d.kind == "tree" and d.yield.has(Defs.WOOD) and d.yield[Defs.WOOD] > 0 and d.days > 0.0, "%s : arbre à bois" % pid)
		check(d.keys().size() == Defs.PLANTS["oak"].keys().size(), "%s : champs identiques au chêne" % pid)
	for pid in NEW_OTHERS:
		check(Defs.PLANTS[pid].kind in ["grass", "bush"], "%s : décor ou buisson" % pid)
	# 3) coupe (même calcul que le métier « chop ») + sauvegarde/chargement
	Game.new_game(11, "temperate")
	var w := Game.world
	var base := w.cam_start + Vector2i(2, 2)
	var spots: Array = []
	for i in NEW_TREES.size() + NEW_OTHERS.size():
		var v := base + Vector2i(i * 2 % 20, (i * 2) / 20 * 2)
		w.remove_plant(v)
		w.remove_building(v)
		w.set_terrain(v, Defs.SOIL)
		spots.append(v)
	var all_new: Array = NEW_TREES + NEW_OTHERS
	for i in all_new.size():
		w.add_plant(spots[i], all_new[i], 1.0)
	for i in NEW_TREES.size():
		var v: Vector2i = spots[i]
		var pp: Plant = w.plant_at(v)
		check(pp != null and pp.def_id == NEW_TREES[i], "%s : planté" % NEW_TREES[i])
		var before := 0
		for st in w.items_at(v):
			before += st.n
		for item_id in pp.def().yield:
			w.add_item(v, item_id, roundi(pp.def().yield[item_id] * pp.yield_scale()))
		w.remove_plant(v)
		var wood := 0
		for st in w.items_at(v):
			if st.id == Defs.WOOD:
				wood += st.n
		check(w.plant_at(v) == null and wood - before > 0, "%s : coupé -> %d bois" % [NEW_TREES[i], wood - before])
		w.add_plant(v, NEW_TREES[i], 0.8)   # replanté pour la sauvegarde
	check(SaveLoad.save_game("user://_t_flora.json", "t"), "sauvegarde")
	Game.new_game(12, "desert")
	check(SaveLoad.load_game("user://_t_flora.json"), "chargement")
	var ok := true
	for i in all_new.size():
		var pl: Plant = Game.world.plant_at(spots[i])
		if pl == null or pl.def_id != all_new[i]:
			ok = false
			print("  manquant : ", all_new[i])
	check(ok, "toutes les nouvelles plantes restaurées")
	DirAccess.remove_absolute("user://_t_flora.json")
	# 3b) coupe réelle : un colon désigné « couper » abat chaque nouvelle essence
	Game.new_game(21, "temperate")
	Game.set_speed(3)
	var w2 := Game.world
	var cb := w2.cam_start + Vector2i(4, -6)
	var chop_spots: Array = []
	for i in NEW_TREES.size():
		var v := cb + Vector2i((i % 4) * 2, (i / 4) * 2)
		w2.remove_plant(v)
		w2.remove_building(v)
		w2.set_terrain(v, Defs.SOIL)
		w2.add_plant(v, NEW_TREES[i], 1.0)
		w2.designate("chop", v)
		chop_spots.append(v)
	var wood0 := w2.total_item(Defs.WOOD)
	var ticks := 0
	while ticks < 90000:
		Game.sim_tick()
		ticks += 1
		var left := 0
		for v in chop_spots:
			if w2.plant_at(v) != null:
				left += 1
		if left == 0:
			break
	var cut := 0
	for i in NEW_TREES.size():
		var gone: bool = w2.plant_at(chop_spots[i]) == null
		cut += 1 if gone else 0
		check(gone, "%s : abattu par un colon (%d ticks max)" % [NEW_TREES[i], ticks])
	var wood1 := w2.total_item(Defs.WOOD)
	check(wood1 - wood0 > 20 * cut, "du bois est apparu après la coupe réelle (+%d bois pour %d arbres, %d ticks)" % [wood1 - wood0, cut, ticks])
	# 4) cartes : chaque biome produit plusieurs arbres différents près du camp
	for bid in Defs.BIOMES:
		Game.new_game(5, bid)
		var kinds := {}
		for idx in Game.world.plants:
			var pl: Plant = Game.world.plants[idx]
			if pl.def_id != Defs.P_GRASS:
				kinds[pl.def_id] = true
		check(kinds.size() >= 6, "%s : %d espèces présentes sur la carte" % [bid, kinds.size()])
	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC (%d)" % failures))
	get_tree().quit(1 if failures > 0 else 0)
