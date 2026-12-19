extends Node
## Feuillage saisonnier : les essences caduques (érable, hêtre, chêne, bouleau, mélèze)
## changent de sprite avec la saison (vert au printemps/été, chaud à l'automne, nu
## l'hiver) ; conifères et persistants restent identiques ; une WorldView rafraîchit
## la texture d'un arbre posé quand la saison change, et affiche la bonne saison après
## un chargement de sauvegarde.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

## [opaques, verts, chauds] d'une texture (verts : g domine ; chauds : rouge/orangé/jaune vif).
func _stats(tex: Texture2D) -> Array:
	var im := tex.get_image()
	var opaque := 0
	var green := 0
	var warm := 0
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			if c.a < 0.5:
				continue
			opaque += 1
			if c.g > c.r * 1.12 and c.g > c.b * 1.3:
				green += 1
			elif c.r > 0.5 and c.r > c.g * 0.88 and c.r > c.b * 1.6:
				warm += 1
	return [opaque, green, warm]

func _day_tick(season: int) -> int:
	return (season * Defs.DAYS_PER_SEASON + 2) * Defs.TICKS_PER_DAY + 9 * Defs.TICKS_PER_HOUR

func _ready() -> void:
	# 1) sprites par saison
	for pid in FloraArtExt.DECIDUOUS:
		for v in 5:
			var st := []
			for s in 4:
				st.append(_stats(TexGen.plant(pid, 4, v, s)))
			var tag := "%s/%d" % [pid, v]
			check(TexGen.plant(pid, 4, v, 1) != TexGen.plant(pid, 4, v, 2), "%s : été != automne" % tag)
			check(TexGen.plant(pid, 4, v, 3) != TexGen.plant(pid, 4, v, 1), "%s : hiver != été" % tag)
			check(st[1][1] > 0.55 * st[1][0] or pid == "birch" and st[1][1] > 0.4 * st[1][0],
				"%s : majorité de verts en été (%d/%d)" % [tag, st[1][1], st[1][0]])
			check(st[0][1] > 0.4 * st[0][0], "%s : vert au printemps (%d/%d)" % [tag, st[0][1], st[0][0]])
			check(st[2][2] > st[2][1] and st[2][2] > 0.3 * st[2][0],
				"%s : tons chauds à l'automne (%d chauds, %d verts / %d)" % [tag, st[2][2], st[2][1], st[2][0]])
			check((st[3][0] < 0.75 * st[1][0] or pid == "larch") and st[3][1] + st[3][2] < 0.2 * st[1][1],
				"%s : hiver nu (%d px vs %d en été)" % [tag, st[3][0], st[1][0]])
	# érable : plus de rouge/orange hors automne ; hêtre : plus de couronne brune hors automne
	for v in 5:
		check(_stats(TexGen.plant("maple", 4, v, 1))[2] < 0.12 * _stats(TexGen.plant("maple", 4, v, 1))[0],
			"érable/%d : pas de couleurs d'automne en été" % v)
		var sb := _stats(TexGen.plant("beech", 4, v, 1))
		check(sb[1] > 0.55 * sb[0], "hêtre/%d : couronne verte en été" % v)
	# 1b) buissons saisonniers : sprites distincts par saison ; baies visibles toute l'année
	for pid in ["berry_bush", "flower_shrub"]:
		for v in 3:
			var imgs := []
			for s in 4:
				imgs.append(TexGen.plant(pid, 4, v, s).get_image().get_data())
			var distinct := {}
			for d in imgs:
				distinct[hash(d)] = true
			check(distinct.size() == 4, "%s/%d : 4 apparences saisonnières" % [pid, v])
			check(TexGen.plant_key(pid, 4, v, 0) != TexGen.plant_key(pid, 4, v, 2), "%s : clé de cache avec saison" % pid)
	for v in 3:
		for s in 4:
			var im := TexGen.plant("berry_bush", 4, v, s).get_image()
			var red := 0
			for y in im.get_height():
				for x in im.get_width():
					var c := im.get_pixel(x, y)
					if c.a > 0.5 and c.r > 0.55 and c.g < 0.35 and c.b < 0.4:
						red += 1
			check(red >= 8, "buisson à baies/%d saison %d : baies rouges visibles (%d px)" % [v, s, red])
		var sg := _stats(TexGen.plant("berry_bush", 4, v, 1))
		var sa := _stats(TexGen.plant("berry_bush", 4, v, 2))
		var sw := _stats(TexGen.plant("berry_bush", 4, v, 3))
		check(sg[1] > 0.5 * sg[0], "buisson à baies/%d : vert en été" % v)
		check(sa[2] > sa[1], "buisson à baies/%d : roussi à l'automne" % v)
		check(sw[1] < 0.15 * sg[1], "buisson à baies/%d : sans vert en hiver" % v)
	FloraArtExt.cold_winter = true
	check(TexGen.plant_key("berry_bush", 4, 0, 3) != TexGen.plant_key("berry_bush", 4, 0, 2), "clé hiver froid distincte")
	FloraArtExt.cold_winter = false
	# 2) conifères / persistants : même texture toute l'année
	for pid in ["pine", "spruce", "snow_fir", "cypress", "palm", "dead_tree", "fern"]:
		if not Defs.PLANTS.has(pid):
			continue
		var t0 := TexGen.plant(pid, 4, 1, 0)
		var same := true
		for s in range(1, 4):
			var ts := TexGen.plant(pid, 4, 1, s)
			same = same and ts == t0 and ts.get_image().get_data() == t0.get_image().get_data()
		check(same, "%s : identique entre saisons" % pid)
	check(TexGen.plant_key("pine", 4, 1, 0) == TexGen.plant_key("pine", 4, 1, 3), "clé de cache sans saison pour un conifère")
	check(TexGen.plant_key("maple", 4, 1, 0) != TexGen.plant_key("maple", 4, 1, 2), "clé de cache avec saison pour l'érable")
	# 3) rafraîchissement dans une WorldView
	Game.new_game(4242, "temperate")
	var w := Game.world
	Game.tick = _day_tick(1)
	var spot := w.cam_start + Vector2i(3, 3)
	w.remove_plant(spot)
	w.remove_building(spot)
	w.set_terrain(spot, Defs.SOIL)
	w.add_plant(spot, "maple", 1.0)
	var idx := w.idx_of(spot)
	var view := WorldView.new()
	add_child(view)
	view._rebuild_all()
	for i in 60:
		await get_tree().process_frame
		if w.dirty.is_empty():
			break
	view._sync_tile(idx)
	check(view.seasonal_sprites.has(idx), "l'érable est suivi comme arbre saisonnier")
	var spr: Sprite2D = view.seasonal_sprites[idx][0]
	var var_idx: int = view.seasonal_sprites[idx][2]
	check(spr.texture == TexGen.plant("maple", 4, var_idx, 1), "été : texture d'été affichée")
	for s in [2, 3, 0]:
		Game.tick = _day_tick(s)
		await get_tree().process_frame
		await get_tree().process_frame
		check(spr.texture == TexGen.plant("maple", 4, var_idx, s), "saison %d : texture rafraîchie" % s)
	var n_trees: int = view.seasonal_sprites.size()
	Game.tick = _day_tick(2)
	await get_tree().process_frame
	await get_tree().process_frame
	print("INFO %d arbres caducs ; dernier rafraîchissement : %.2f ms" % [n_trees, view.last_season_refresh_ms])
	check(n_trees > 20 and view.last_season_refresh_ms < 100.0, "rafraîchissement rapide (%.2f ms)" % view.last_season_refresh_ms)
	# 4) sauvegarde en automne, chargement : saison correcte tout de suite
	Game.tick = _day_tick(2)
	check(SaveLoad.save_game("user://_t_seasons.json", "t"), "sauvegarde")
	Game.tick = _day_tick(1)
	check(SaveLoad.load_game("user://_t_seasons.json"), "chargement")
	DirAccess.remove_absolute("user://_t_seasons.json")
	check(Game.season() == 2, "saison restaurée (automne)")
	view._rebuild_all()
	for i in 60:
		await get_tree().process_frame
		if Game.world.dirty.is_empty():
			break
	var good := 0
	var total := 0
	for k in view.seasonal_sprites:
		var e: Array = view.seasonal_sprites[k]
		total += 1
		if (e[0] as Sprite2D).texture == TexGen.plant(e[1], 4, e[2], 2):
			good += 1
	check(total > 20 and good == total, "après chargement : %d/%d arbres en livrée d'automne" % [good, total])
	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC (%d)" % failures))
	get_tree().quit(1 if failures > 0 else 0)
