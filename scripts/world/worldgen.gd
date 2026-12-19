class_name WorldGen
## Génération procédurale de la carte : relief, eau, montagnes, forêts, faune (positions).
## Vague 4 : le biome module terrains, végétation, roches ; des ruines anciennes
## parsèment la carte (murs brisés, sarcophages fouillables).

static func generate(world: GWorld, rng: RandomNumberGenerator, biome := Defs.BIOME_TEMPERATE) -> void:
	var bdef: Dictionary = Defs.BIOMES.get(biome, Defs.BIOMES[Defs.BIOME_TEMPERATE])
	var b: Dictionary = bdef.gen
	world.setup()
	_elevation(world, rng)
	_water(world, rng, b)
	_mountains(world, rng, b)
	_vegetation(world, rng, b, bdef.get("flora", {}))
	_start_clearing(world, rng, bdef.get("flora", {}))
	_ruins(world, rng)
	_complex_structures(world, rng)

static func _elevation(_world: GWorld, _rng: RandomNumberGenerator) -> void:
	pass  # l'altitude est utilisée indirectement via les bruits ci-dessous

static func _noise(seed_i: int, freq: float, octaves := 4) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_i
	n.frequency = freq
	n.fractal_octaves = octaves
	return n

static func _water(world: GWorld, rng: RandomNumberGenerator, b: Dictionary) -> void:
	# Lacs : bruit de base (seuils selon biome). Rivière : marche aléatoire.
	var n := _noise(rng.randi(), 0.012, 4)
	var marsh_band: float = b.get("marsh_band", 0.12)
	var gravel_p: float = b.get("gravel", 0.30)
	for y in world.h:
		for x in world.w:
			var v := Vector2i(x, y)
			var nv := n.get_noise_2d(x, y)
			var edge := false
			if x < 4 or y < 4 or x >= world.w - 4 or y >= world.h - 4:
				edge = true
			if nv < b.lake and not edge:
				world.set_terrain(v, Defs.WATER)
			elif nv < b.lake + marsh_band and not edge:
				world.set_terrain(v, Defs.MARSH)
			elif nv > b.sand:
				world.set_terrain(v, Defs.SAND)
			elif absf(nv) < 0.06 and rng.randf() < gravel_p:
				world.set_terrain(v, Defs.GRAVEL)
	# Rivière sinueuse
	var ry := rng.randi_range(30, world.h - 30)
	for x in range(6, world.w - 6):
		ry += rng.randi_range(-1, 1)
		ry = clampi(ry, 20, world.h - 20)
		for dy in range(-1, 2):
			world.set_terrain(Vector2i(x, ry + dy), Defs.WATER)
			if rng.randf() < 0.5:
				world.set_terrain(Vector2i(x + 1, ry + dy), Defs.WATER)
			if rng.randf() < 0.25:
				world.set_terrain(Vector2i(x, ry - 2), Defs.MARSH)
				world.set_terrain(Vector2i(x, ry + 2), Defs.MARSH)
	# Bordure de la carte infranchissable (eau) pour éviter les fuites hors-carte.
	for bx in world.w:
		for k in 2:
			world.set_terrain(Vector2i(bx, k), Defs.WATER)
			world.set_terrain(Vector2i(bx, world.h - 1 - k), Defs.WATER)
	for by in world.h:
		for k in 2:
			world.set_terrain(Vector2i(k, by), Defs.WATER)
			world.set_terrain(Vector2i(world.w - 1 - k, by), Defs.WATER)

static func _mountains(world: GWorld, rng: RandomNumberGenerator, b: Dictionary) -> void:
	var n := _noise(rng.randi(), 0.045, 3)
	var ore_n := _noise(rng.randi(), 0.09, 2)
	# RNG local (vague 12) : filons et geysers ne consomment pas le flux
	# principal — la carte de base reste identique à celle des vagues < 12.
	var orng := RandomNumberGenerator.new()
	orng.seed = hash("deep|%d" % rng.seed)
	var mountain_tiles: Array[Vector2i] = []
	for y in range(2, world.h - 2):
		for x in range(2, world.w - 2):
			var v := Vector2i(x, y)
			if world.t_at(v) == Defs.WATER:
				continue
			var nv := n.get_noise_2d(x, y)
			if nv > b.rock:
				mountain_tiles.append(v)
				# toute tuile de montagne porte une roche (minerai d'acier
				# quand le bruit de minerai est assez haut)
				var def_id := Defs.ROCK
				if ore_n.get_noise_2d(x, y) > 0.42:
					def_id = Defs.ORE_STEEL
				world.add_building(v, def_id, false, true)
				if rng.randf() < 0.4:
					world.set_terrain(v, Defs.GRAVEL)
				# --- vague 12 : filon profond caché sous la roche
				if orng.randf() < 0.08:
					world.deep[world.idx_of(v)] = {"id": world.deep_ore_weighted(orng),
						"qty": orng.randi_range(20, 60), "revealed": false}
	# --- vague 12 : geysers de vapeur (2 à 4 par carte). La roche cède la
	# place à une bouche franchissable, support de la turbine géothermique.
	var geyser_target := orng.randi_range(2, 4)
	var attempt := 0
	while world.geysers.size() < geyser_target and attempt < 400 and not mountain_tiles.is_empty():
		attempt += 1
		var v: Vector2i = mountain_tiles[orng.randi() % mountain_tiles.size()]
		if world.geysers.has(world.idx_of(v)):
			continue
		world.remove_building(v)
		world.remove_plant(v)
		world.deep.erase(world.idx_of(v))
		world.set_terrain(v, Defs.GRAVEL)
		world.geysers[world.idx_of(v)] = true

static func pick_tree(flora: Dictionary, rng: RandomNumberGenerator) -> String:
	## Arbre tiré dans la table de flore du biome (un seul tirage aléatoire).
	var trees: Array = flora.get("trees", [])
	if trees.is_empty():
		return Defs.P_OAK if rng.randf() < 0.6 else Defs.P_BIRCH
	var r := rng.randf()
	var acc := 0.0
	for e in trees:
		acc += float(e[1])
		if r < acc:
			return str(e[0])
	return str(trees[trees.size() - 1][0])

static func _vegetation(world: GWorld, rng: RandomNumberGenerator, b: Dictionary, flora: Dictionary) -> void:
	var forest := _noise(rng.randi(), 0.03, 3)
	var grass_n := _noise(rng.randi(), 0.10, 2)
	var bush_id: String = flora.get("bush", Defs.P_BERRY)
	var grass_thr: float = b.get("grass_thr", 0.1)
	var grass_p: float = b.get("grass_p", 0.5)
	for y in range(2, world.h - 2):
		for x in range(2, world.w - 2):
			var v := Vector2i(x, y)
			var t := world.t_at(v)
			if t == Defs.WATER or world.building_at(v) != null:
				continue
			var fv := forest.get_noise_2d(x, y)
			if t == Defs.MARSH and rng.randf() < 0.5:
				continue
			if fv > 0.15 and rng.randf() < b.tree and _has_space(world, v):
				var p := pick_tree(flora, rng)
				world.add_plant(v, p, rng.randf_range(0.4, 1.0))
			elif fv < -0.3 and rng.randf() < 0.06 and _has_space(world, v):
				world.add_plant(v, bush_id, rng.randf_range(0.5, 1.0))
			elif grass_n.get_noise_2d(x, y) > grass_thr and rng.randf() < grass_p:
				world.add_plant(v, Defs.P_GRASS, rng.randf_range(0.5, 1.0))
			elif rng.randf() < 0.012 and _has_space(world, v):
				world.add_plant(v, Defs.P_HEAL, rng.randf_range(0.5, 1.0))
	# décors de flore du biome (RNG local : le flux principal reste intact)
	_extras(world, rng, forest, flora)
	# petites clairières d'herbe riche
	for i in b.rich:
		var cx := rng.randi_range(15, world.w - 15)
		var cy := rng.randi_range(15, world.h - 15)
		var r := rng.randi_range(4, 9)
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var v := Vector2i(cx + dx, cy + dy)
				if world.in_bounds(v) and Vector2i(dx, dy).length() <= r:
					if world.t_at(v) == Defs.SOIL and world.plant_at(v) == null:
						world.set_terrain(v, Defs.RICH)

static func _extras(world: GWorld, rng: RandomNumberGenerator, forest: FastNoiseLite,
		flora: Dictionary) -> void:
	## Passe de variété : champignons, fougères, cactus, arbustes secs... posés
	## sur les tuiles libres (ou en herbe) selon la zone (forêt / ouvert).
	var extras: Array = flora.get("extras", [])
	if extras.is_empty():
		return
	var erng := RandomNumberGenerator.new()
	erng.seed = hash("flora|%d" % rng.seed)
	for y in range(2, world.h - 2):
		for x in range(2, world.w - 2):
			var v := Vector2i(x, y)
			var t := world.t_at(v)
			if t == Defs.WATER or world.building_at(v) != null:
				continue
			var cur: Plant = world.plant_at(v)
			if cur != null and cur.def_id != Defs.P_GRASS:
				continue
			var in_forest := forest.get_noise_2d(x, y) > 0.05
			for e in extras:
				var zone: String = e[2]
				if (zone == "forest" and not in_forest) or (zone == "open" and in_forest):
					continue
				if t == Defs.MARSH and str(e[0]) in ["cactus", "dry_shrub"]:
					continue
				var dens: float = float(e[1])
				if str(e[0]) == "reeds":   # roseaux : bords d'eau et marais surtout
					dens = dens * 6.0 if (t == Defs.MARSH or _near_water(world, v)) else dens * 0.15
				if erng.randf() < dens and _has_space(world, v):
					world.add_plant(v, str(e[0]), erng.randf_range(0.5, 1.0))
					break

static func _near_water(world: GWorld, v: Vector2i) -> bool:
	for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
		if world.t_at(v + d) == Defs.WATER:
			return true
	return false

static func _has_space(world: GWorld, v: Vector2i) -> bool:
	## Espacement minimal entre arbres/buissons (pas deux sur des cases adjacentes).
	for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
		var p := world.plant_at(v + d)
		if p != null and p.def()["kind"] != "grass":
			return false
	return true

static func _start_clearing(world: GWorld, rng: RandomNumberGenerator, flora := {}) -> void:
	## Zone de départ dégagée : chercher une zone de terre libre d'environ 12x12.
	var best := Vector2i(floori(float(world.w) / 2.0), floori(float(world.h) / 2.0))
	var found := false
	var fb_count := 0   # repli : meilleure zone sans eau ni bâtiment
	var fb := best
	for attempt in 60:
		var cx := rng.randi_range(20, world.w - 20)
		var cy := rng.randi_range(20, world.h - 20)
		var ok := true
		var count := 0
		for dy in range(-6, 7):
			for dx in range(-6, 7):
				var v := Vector2i(cx + dx, cy + dy)
				var t := world.t_at(v)
				if t == Defs.SOIL or t == Defs.RICH:
					count += 1
				# ni eau ni bâtiment dans le dégagement (contrôle indépendant
				# du comptage de terre — une rivière ne doit pas couler au camp)
				if world.building_at(v) != null or t == Defs.WATER:
					ok = false
		if ok and count > 120:
			best = Vector2i(cx, cy)
			found = true
			break
		if ok and count > fb_count:
			fb_count = count
			fb = Vector2i(cx, cy)
	if not found and fb_count > 0:
		best = fb
	world.cam_start = best
	# défricher
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			var v := best + Vector2i(dx, dy)
			if world.plant_at(v) != null:
				world.remove_plant(v)
	# quelques roches proches pour le minage (tutoriel naturel)
	# RNG local (vague 12) : les filons du camp ne décalent pas le flux principal.
	var sorng := RandomNumberGenerator.new()
	sorng.seed = hash("deepstart|%d" % rng.seed)
	for i in 10:
		var a := rng.randf_range(0, TAU)
		var dist := rng.randi_range(9, 14)
		var v := best + Vector2i(roundi(cos(a) * dist), roundi(sin(a) * dist))
		if world.in_bounds(v) and world.t_at(v) != Defs.WATER and world.building_at(v) == null:
			world.add_building(v, Defs.ROCK if rng.randf() < 0.7 else Defs.ORE_STEEL, false, true)
			# --- vague 12 : un filon caché dans certaines roches du camp
			if sorng.randf() < 0.5:
				world.deep[world.idx_of(v)] = {"id": world.deep_ore_weighted(sorng),
					"qty": sorng.randi_range(24, 60), "revealed": false}
	# arbres proches pour le bois
	for i in 16:
		var a := rng.randf_range(0, TAU)
		var dist := rng.randi_range(8, 15)
		var v := best + Vector2i(roundi(cos(a) * dist), roundi(sin(a) * dist))
		if world.in_bounds(v) and world.t_at(v) != Defs.WATER and world.plant_at(v) == null and world.building_at(v) == null:
			world.add_plant(v, _camp_tree(flora, rng), 1.0)

static func _camp_tree(flora: Dictionary, rng: RandomNumberGenerator) -> String:
	## Arbre du camp : les deux premières essences de la table du biome
	## (un tirage, comme avant : chêne/bouleau en forêt tempérée).
	var trees: Array = flora.get("trees", [])
	if trees.size() < 2:
		return Defs.P_OAK if rng.randf() < 0.5 else Defs.P_BIRCH
	return str(trees[0][0]) if rng.randf() < 0.5 else str(trees[1][0])

static func _ruins(world: GWorld, rng: RandomNumberGenerator) -> void:
	## Ruines anciennes (vague 4) : amas de murs de pierre ébréchés,
	## sarcophages à fouiller (trésors et pièges) et trésors épars.
	var count := rng.randi_range(3, 6)
	for i in count:
		for attempt in 30:
			var cx := rng.randi_range(18, world.w - 18)
			var cy := rng.randi_range(18, world.h - 18)
			var w_r := rng.randi_range(3, 4)
			var h_r := rng.randi_range(3, 5)
			# rectangle hors eau, vierge et loin du camp de départ
			var ok := Vector2i(cx, cy).distance_to(world.cam_start) > 20.0
			for dy in range(-h_r, h_r + 1):
				for dx in range(-w_r, w_r + 1):
					if not ok:
						break
					var v := Vector2i(cx + dx, cy + dy)
					if not world.in_bounds(v) or world.t_at(v) == Defs.WATER \
							or world.building_at(v) != null:
						ok = false
				if not ok:
					break
			if not ok:
				continue
			# murs périmétraux troués et lézardés
			for dy in range(-h_r, h_r + 1):
				for dx in range(-w_r, w_r + 1):
					if absi(dx) != w_r and absi(dy) != h_r:
						continue
					if rng.randf() > 0.62:
						continue
					var v := Vector2i(cx + dx, cy + dy)
					var wall := world.add_building(v, Defs.B_WALL_STONE)
					wall.hp = wall.def().hp * rng.randf_range(0.3, 0.65)
			# sarcophages au centre
			var sarc := rng.randi_range(1, 2)
			for s in sarc:
				var v := Vector2i(cx + rng.randi_range(-1, 1), cy + rng.randi_range(-1, 1))
				if world.building_at(v) == null and world.t_at(v) != Defs.WATER:
					world.add_building(v, Defs.B_SARCOPHAGUS)
			# (le trésor est dans les sarcophages : ordre Fouiller, vague 4)
			break

static func _complex_structures(world: GWorld, rng: RandomNumberGenerator) -> void:
	## Structures complexes multi-tuiles (vague 10) : place un complexe ancien
	## multi-pièces (salle d'avant-poste + chambre forte verrouillée avec énergie
	## et butin technologique) à l'aide d'un RNG local pour préserver le seed.
	var srng := RandomNumberGenerator.new()
	srng.seed = hash("complex|%d" % rng.seed)
	var cw := 9
	var ch := 7
	var spot := Vector2i(-1, -1)
	for attempt in 100:
		var ox := srng.randi_range(12, world.w - cw - 12)
		var oy := srng.randi_range(12, world.h - ch - 12)
		var center := Vector2i(ox + floori(float(cw) / 2.0), oy + floori(float(ch) / 2.0))
		if center.distance_to(world.cam_start) < 28.0:
			continue
		var ok := true
		for dy in ch:
			for dx in cw:
				var v := Vector2i(ox + dx, oy + dy)
				if not world.in_bounds(v) or world.t_at(v) == Defs.WATER or world.building_at(v) != null:
					ok = false
					break
			if not ok:
				break
		if ok:
			spot = Vector2i(ox, oy)
			break
	if spot == Vector2i(-1, -1):
		return
	var rect := Rect2i(spot, Vector2i(cw, ch))
	world.complex_sites.append(rect)
	for dy in ch:
		for dx in cw:
			var v := spot + Vector2i(dx, dy)
			world.remove_plant(v)
			if world.t_at(v) in [Defs.SOIL, Defs.RICH]:
				world.set_terrain(v, Defs.GRAVEL)
	# Périmètre extérieur + cloison interne (x = 4)
	for dy in ch:
		for dx in cw:
			var v := spot + Vector2i(dx, dy)
			var is_border := dx == 0 or dy == 0 or dx == cw - 1 or dy == ch - 1
			var is_div := dx == 4
			if is_border or is_div:
				if dx == 0 and dy == 3:
					world.add_building(v, Defs.B_DOOR)
				elif dx == 4 and dy == 3:
					var vault_door := world.add_building(v, Defs.B_DOOR)
					vault_door.locked = true
				else:
					var wall := world.add_building(v, Defs.B_WALL_STONE)
					wall.hp = wall.def().hp
	# Mobilier et trésor dans les 2 salles
	world.add_building(spot + Vector2i(2, 2), Defs.B_TABLE)
	world.add_building(spot + Vector2i(2, 4), Defs.B_SCULPTURE)
	world.add_building(spot + Vector2i(6, 2), Defs.B_BATTERY)
	world.add_building(spot + Vector2i(6, 4), Defs.B_SARCOPHAGUS)
	world.add_item(spot + Vector2i(7, 2), Defs.STEEL, 25)
	world.add_item(spot + Vector2i(7, 4), Defs.MED2, 3)
	world.add_item(spot + Vector2i(7, 3), Defs.BIONIC_PART, 1)
	world.add_item(spot + Vector2i(2, 3), Defs.AMMO, 20)
