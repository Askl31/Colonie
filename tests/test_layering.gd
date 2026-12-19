extends Node
## Test de superposition 2.5D (Y-sort) et génération des textures graphiques HD.

var failures := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("OK   ", msg)
	else:
		print("FAIL ", msg)
		failures += 1

func _top_sprite(arr: Array) -> Sprite2D:
	var best: Sprite2D = arr[0]
	for sp in arr:
		if sp.z_index > best.z_index:
			best = sp
	return best

func _ready() -> void:
	Game.new_game(4242)
	var w := Game.world
	var view := WorldView.new()
	add_child(view)
	view._rebuild_all()

	# Préparer une scène contrôlée : roche en (30, 30), arbre en (30, 31) juste au sud,
	# arbre en (30, 32), roche en (30, 33), lit en (34, 30), étagère + objet en (35, 30).
	for y in range(28, 36):
		for x in range(28, 38):
			var v := Vector2i(x, y)
			w.buildings.erase(w.idx_of(v))
			w.plants.erase(w.idx_of(v))
			w.items.erase(w.idx_of(v))
	w.rebuild_bcat()
	w.rebuild_item_index()

	var t_rock_n := Vector2i(30, 30)
	var t_tree_m := Vector2i(30, 31)
	var t_tree_s := Vector2i(30, 32)
	var t_rock_s := Vector2i(30, 33)
	var t_bed := Vector2i(34, 30)
	var t_shelf := Vector2i(35, 30)

	w.add_building(t_rock_n, Defs.ROCK, false, true)
	var pm := Plant.new()
	pm.def_id = Defs.P_OAK
	pm.growth = 1.0
	w.plants[w.idx_of(t_tree_m)] = pm
	var ps := Plant.new()
	ps.def_id = Defs.P_BIRCH
	ps.growth = 1.0
	w.plants[w.idx_of(t_tree_s)] = ps
	w.add_building(t_rock_s, Defs.ROCK, false, true)
	w.add_building(t_bed, Defs.B_BED, false, false)
	w.add_building(t_shelf, Defs.B_SHELF, false, false)
	w.add_item(t_shelf, Defs.WOOD, 10)

	for v in [t_rock_n, t_tree_m, t_tree_s, t_rock_s, t_bed, t_shelf]:
		view._sync_tile(w.idx_of(v))

	var rock_n_sp: Sprite2D = _top_sprite(view.tile_sprites[w.idx_of(t_rock_n)])
	var tree_m_sp: Sprite2D = _top_sprite(view.tile_sprites[w.idx_of(t_tree_m)])
	var tree_s_sp: Sprite2D = _top_sprite(view.tile_sprites[w.idx_of(t_tree_s)])
	var rock_s_sp: Sprite2D = _top_sprite(view.tile_sprites[w.idx_of(t_rock_s)])
	var bed_sp: Sprite2D = _top_sprite(view.tile_sprites[w.idx_of(t_bed)])
	var shelf_sp: Sprite2D = view.tile_sprites[w.idx_of(t_shelf)][0]
	var shelf_item_sp: Sprite2D = _top_sprite(view.tile_sprites[w.idx_of(t_shelf)])

	check(tree_m_sp.z_index > rock_n_sp.z_index,
		"arbre au sud (%d) passe devant la roche au nord (%d)" % [tree_m_sp.z_index, rock_n_sp.z_index])
	check(rock_s_sp.z_index > tree_s_sp.z_index,
		"roche au sud (%d) passe devant l'arbre au nord (%d)" % [rock_s_sp.z_index, tree_s_sp.z_index])
	check(tree_s_sp.z_index > tree_m_sp.z_index,
		"arbre au sud (%d) passe devant l'arbre au nord (%d)" % [tree_s_sp.z_index, tree_m_sp.z_index])
	check(shelf_item_sp.z_index > shelf_sp.z_index,
		"objet sur étagère (%d) passe au-dessus de l'étagère (%d)" % [shelf_item_sp.z_index, shelf_sp.z_index])

	# Colon derrière, sur, et devant un arbre / une roche / un lit
	var p := Game.pawns[0] as Pawn
	p.pos = Vector2(30.5, 29.5)  # au nord de la roche (30, 30)
	p._process(0.016)
	check(p.z_index < rock_n_sp.z_index,
		"colon au nord d'une roche (%d) passe derrière (%d)" % [p.z_index, rock_n_sp.z_index])

	p.pos = Vector2(30.5, 31.5)  # même ligne que l'arbre (30, 31)
	p._process(0.016)
	check(p.z_index < tree_m_sp.z_index,
		"colon sous la canopée d'un arbre (%d < %d)" % [p.z_index, tree_m_sp.z_index])

	p.pos = Vector2(30.5, 32.1)  # juste au sud de l'arbre (30, 31) et nord de (30, 32)
	p._process(0.016)
	check(p.z_index > tree_m_sp.z_index,
		"colon au sud d'un arbre (%d) passe devant (%d)" % [p.z_index, tree_m_sp.z_index])

	p.pos = Vector2(34.5, 30.5)  # sur le lit
	p._process(0.016)
	check(p.z_index > bed_sp.z_index,
		"colon sur un lit (%d) passe au-dessus du lit (%d)" % [p.z_index, bed_sp.z_index])

	# Couches au sol & overlays
	check(view.zones_layer.z_index < WorldView.Z_BASE, "zones restent sous les éléments 2.5D")
	check(view.desig_layer.z_index > tree_s_sp.z_index, "désignations au-dessus des arbres")
	check(view.tool_layer.z_index > view.desig_layer.z_index, "aperçu d'outil au-dessus des éléments")

	# Textures HD générées sans erreur
	check(TexGen.cliff_shadow() != null, "texture d'ombre de falaise générée")
	check(TexGen.floor_hd(Defs.FLOOR_WOOD, 0).get_width() == 48, "sol HD 48x48 généré")
	for v_idx in 5:
		check(TexGen.plant(Defs.P_OAK, 4, v_idx) != null, "variante chêne %d générée" % v_idx)
		check(TexGen.plant(Defs.P_BIRCH, 4, v_idx) != null, "variante bouleau %d générée" % v_idx)
	for v_idx in 4:
		check(TexGen.building(Defs.ROCK, false, 0, v_idx) != null, "variante roche %d générée" % v_idx)

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
