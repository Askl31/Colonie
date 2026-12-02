class_name GWorld
extends RefCounted
## État de la carte : terrain, plantes, bâtiments, objets, zones, désignations.

var w := Defs.MAP_W
var h := Defs.MAP_H
var terrain := PackedInt32Array()
var plants := {}        # tile_idx -> Plant
var buildings := {}     # tile_idx -> Building
var items := {}         # tile_idx -> Array[ItemStack]
var designations := {}  # type -> Dictionary(tile_idx -> true)
var stock_zones := []   # Array[Rect2i]
var grow_zones := []    # Array[Dictionary {rect: Rect2i, plant: String}]
var pen_zones := []     # Array[Rect2i] — enclos du bétail (vague 6)
var complex_sites := [] # Array[Rect2i] — structures complexes multi-tuiles (vague 10)
var fires := {}         # tile_idx -> ticks restants (incendies, vague 2 : pyromanie)
var reservations := {}  # clé -> pawn_id
var next_id := 1
var dirty := {}         # tile_idx -> true : contenu de tuile à resynchroniser (rendu)
var dirty_terrain := {} # tile_idx -> true : terrain à redessiner
var shelter := PackedByteArray()  # 1 = tuile à l'abri du vent (près de murs)
var shelter_dirty := true         # carte d'abris à recalculer (vague 4)
var regions := PackedInt32Array() # composantes connexes franchissables (vague 10)
var regions_dirty := true
var _regions_epoch := -1
var refrigerated := PackedByteArray()  # 1 = tuile réfrigérée (frigo alimenté, vague 5)
var cam_start := Vector2i(75, 75)

func setup() -> void:
	terrain.resize(w * h)
	shelter.resize(w * h)
	regions.resize(w * h)
	refrigerated.resize(w * h)
	for i in w * h:
		terrain[i] = Defs.SOIL

func idx(x: int, y: int) -> int:
	return y * w + x

func idx_of(v: Vector2i) -> int:
	return v.y * w + v.x

static func xy_of(idx: int, w: int) -> Vector2i:
	## Indice plat -> coordonnées de grille (division entière explicite :
	## float() d'abord pour éviter le warning INTEGER_DIVISION).
	return Vector2i(idx % w, floori(float(idx) / float(w)))

func xy(idx: int) -> Vector2i:
	return GWorld.xy_of(idx, w)

func in_bounds(v: Vector2i) -> bool:
	return v.x >= 0 and v.y >= 0 and v.x < w and v.y < h

func t_at(v: Vector2i) -> int:
	return terrain[idx_of(v)] if in_bounds(v) else Defs.WATER

func set_terrain(v: Vector2i, t: int) -> void:
	if in_bounds(v):
		terrain[idx_of(v)] = t
		dirty_terrain[idx_of(v)] = true
		dirty[idx_of(v)] = true
		regions_dirty = true

func next_thing_id() -> int:
	next_id += 1
	return next_id

# ------------------------------------------------------------- habitants

func plant_at(v: Vector2i) -> Plant:
	return plants.get(idx_of(v))

func building_at(v: Vector2i) -> Building:
	return buildings.get(idx_of(v))

func items_at(v: Vector2i) -> Array:
	return items.get(idx_of(v), [])

func add_plant(v: Vector2i, def_id: String, growth := 0.5) -> Plant:
	if not in_bounds(v):
		return null
	var p := Plant.new()
	p.id = next_thing_id()
	p.def_id = def_id
	p.growth = growth
	plants[idx_of(v)] = p
	dirty[idx_of(v)] = true
	return p

func remove_plant(v: Vector2i) -> void:
	if plants.erase(idx_of(v)):
		dirty[idx_of(v)] = true

func add_building(v: Vector2i, def_id: String, blueprint := false, natural := false) -> Building:
	if not in_bounds(v):
		return null
	var b := Building.new()
	b.id = next_thing_id()
	b.def_id = def_id
	b.natural = natural
	b.blueprint = blueprint
	if natural:
		b.hp = b.def().hp
	elif blueprint:
		b.hp = 1
		b.work_left = b.def().work
	else:
		b.hp = b.def().hp
	buildings[idx_of(v)] = b
	dirty[idx_of(v)] = true
	shelter_dirty = true
	regions_dirty = true
	if PowerGrid.is_elec(b) and Game.power != null:
		Game.power.mark_dirty()
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		mark_dirty(v + d)
	return b

func remove_building(v: Vector2i) -> void:
	if buildings.erase(idx_of(v)):
		dirty[idx_of(v)] = true
		shelter_dirty = true
		regions_dirty = true
		if Game.power != null:
			Game.power.mark_dirty()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			mark_dirty(v + d)

# ------------------------------------------------------------- abris (climat)

## Recalcule la carte d'abris : toute tuile à Chebyshev ≤ 2 d'un mur (ou
## bâtiment fermé) est considérée comme protégée du vent. Appelé quand
## `shelter_dirty` (pose/démolition de murs).
func recompute_shelter() -> void:
	shelter_dirty = false
	shelter.fill(0)
	for idx in buildings:
		var b: Building = buildings[idx]
		if b.blueprint or b.natural or not b.def().blocks:
			continue
		var v := xy(idx)
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var n := v + Vector2i(dx, dy)
				if in_bounds(n):
					shelter[idx_of(n)] = 1

func is_sheltered(v: Vector2i) -> bool:
	if not in_bounds(v):
		return false
	if shelter_dirty:
		recompute_shelter()
	return shelter[idx_of(v)] > 0

## Tuile réfrigérée par un frigo alimenté (vague 5) ?
func is_refrigerated(v: Vector2i) -> bool:
	if not in_bounds(v):
		return false
	return refrigerated[idx_of(v)] > 0

# ------------------------------------------------------------- objets

func add_item(v: Vector2i, item_id: String, count: int, quality := -1) -> void:
	## Dépose des objets. Fusionne les piles de même id ET même qualité ;
	## une pile fusionnée garde la fraîcheur la plus courte des deux.
	if count <= 0 or not in_bounds(v):
		return
	var i := idx_of(v)
	var stacks: Array = items.get(i, [])
	var remaining := count
	var fresh: int = ItemStack.fresh_rot(item_id)
	var max_stack: int = Defs.ITEMS[item_id]["stack"]
	for s in stacks:
		if s.id == item_id and s.quality == quality and s.n < max_stack:
			var space: int = max_stack - s.n
			var moved: int = int(minf(space, remaining))
			s.n += moved
			remaining -= moved
			if fresh > 0:
				s.rot = mini(s.rot if s.rot > 0 else fresh, fresh)
			if remaining == 0:
				break
	while remaining > 0:
		var n: int = int(minf(max_stack, remaining))
		var s := ItemStack.new()
		s.id = item_id
		s.n = n
		s.quality = quality
		s.rot = fresh
		stacks.append(s)
		remaining -= n
	items[i] = stacks
	dirty[i] = true

func take_items(v: Vector2i, item_id: String, count: int) -> int:
	## Retire jusqu'à count objets de la tuile, renvoie le nombre réellement retiré.
	if not in_bounds(v):
		return 0
	var i := idx_of(v)
	var stacks: Array = items.get(i, [])
	var got := 0
	for k in range(stacks.size() - 1, -1, -1):
		var s: ItemStack = stacks[k]
		if s.id == item_id:
			var take: int = int(minf(count - got, s.n))
			s.n -= take
			got += take
			if s.n <= 0:
				stacks.remove_at(k)
			if got >= count:
				break
	if stacks.is_empty():
		items.erase(i)
	else:
		items[i] = stacks
	if got > 0:
		dirty[i] = true
	return got

func total_item(item_id: String) -> int:
	var total := 0
	for idx in items:
		for s in items[idx]:
			if s.id == item_id:
				total += s.n
	return total

func find_item_stacks(item_id: String) -> Array:
	## Toutes les tuiles contenant un item donné (avec leur pile max).
	var out := []
	for idx in items:
		var n := 0
		for s in items[idx]:
			if s.id == item_id:
				n += s.n
		if n > 0:
			out.append({"tile": xy(idx), "n": n})
	return out

func tick_items() -> void:
	## Péremption : chaque pile périssable vieillit ; à échéance elle devient
	## de la nourriture avariée (même quantité). Appelé toutes les 60 ticks.
	## Vague 5 : une tuile réfrigérée (frigo alimenté) vieillit 10× moins vite.
	for idx in items:
		var stacks: Array = items[idx]
		var changed := false
		var step := 6 if refrigerated[idx] > 0 else 60
		for i in stacks.size():
			var s: ItemStack = stacks[i]
			if s.is_perishable() and s.tick_rot(step):
				var rotten := ItemStack.new()
				rotten.id = Defs.ROTTEN
				rotten.n = s.n
				stacks[i] = rotten
				changed = true
		if changed:
			dirty[idx] = true

# ------------------------------------------------------------- circulation

func walkable(v: Vector2i) -> bool:
	if not in_bounds(v):
		return false
	if Defs.T[terrain[idx_of(v)]].cost <= 0.0:
		return false
	var b: Building = buildings.get(idx_of(v))
	if b != null and not b.blueprint:
		if b.def().get("door", false) and b.locked:
			return false
		if b.def().blocks and not b.def().get("door", false):
			return false
	return true

func _recompute_regions() -> void:
	## Numérote les composantes connexes 4-voisins franchissables (équivalent
	## exact à A* sans coupe de coin) pour rejeter en O(1) les cibles murées.
	regions_dirty = false
	_regions_epoch = Building.lock_epoch
	var total := w * h
	if regions.size() != total:
		regions.resize(total)
	regions.fill(0)
	var walk := PackedByteArray()
	walk.resize(total)
	for i in total:
		if Defs.T[terrain[i]].cost > 0.0:
			var b: Building = buildings.get(i)
			if b == null or b.blueprint:
				walk[i] = 1
			elif b.def().get("door", false):
				walk[i] = 0 if b.locked else 1
			elif not b.def().blocks:
				walk[i] = 1
	var reg := 0
	var queue := PackedInt32Array()
	queue.resize(total)
	for i in total:
		if walk[i] == 0 or regions[i] != 0:
			continue
		reg += 1
		regions[i] = reg
		var head := 0
		var tail := 0
		queue[tail] = i
		tail += 1
		while head < tail:
			var cur := queue[head]
			head += 1
			var x := cur % w
			var y := floori(float(cur) / float(w))
			if x > 0:
				var ni := cur - 1
				if walk[ni] == 1 and regions[ni] == 0:
					regions[ni] = reg
					queue[tail] = ni
					tail += 1
			if x + 1 < w:
				var ni := cur + 1
				if walk[ni] == 1 and regions[ni] == 0:
					regions[ni] = reg
					queue[tail] = ni
					tail += 1
			if y > 0:
				var ni := cur - w
				if walk[ni] == 1 and regions[ni] == 0:
					regions[ni] = reg
					queue[tail] = ni
					tail += 1
			if y + 1 < h:
				var ni := cur + w
				if walk[ni] == 1 and regions[ni] == 0:
					regions[ni] = reg
					queue[tail] = ni
					tail += 1

func region_at(v: Vector2i) -> int:
	if not in_bounds(v):
		return 0
	if regions_dirty or _regions_epoch != Building.lock_epoch:
		_recompute_regions()
	return regions[idx_of(v)]

func same_region(a: Vector2i, b: Vector2i) -> bool:
	var ra := region_at(a)
	return ra > 0 and ra == region_at(b)

func beauty_around(v: Vector2i, radius := 4) -> float:
	var total := 0.0
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var n := v + Vector2i(dx, dy)
			if not in_bounds(n):
				continue
			var b: Building = buildings.get(idx_of(n))
			if b != null and not b.blueprint:
				total += b.beauty_score()
	return total

func move_cost(v: Vector2i) -> float:
	var c: float = Defs.T[terrain[idx_of(v)]].cost
	var b: Building = buildings.get(idx_of(v))
	if b != null and not b.blueprint and b.def().get("door", false):
		# porte automatique alimentée : passage fluide ; sinon battant lourd
		if b.def_id == Defs.B_DOOR_AUTO and Game.power != null and Game.power.is_on(idx_of(v)):
			return c
		c *= 2.5
	return c

# ------------------------------------------------------------- désignations

func designate(type: String, v: Vector2i) -> void:
	if not designations.has(type):
		designations[type] = {}
	designations[type][idx_of(v)] = true
	dirty[idx_of(v)] = true

func undesignate(type: String, v: Vector2i) -> void:
	if designations.has(type) and designations[type].erase(idx_of(v)):
		dirty[idx_of(v)] = true

func is_designated(type: String, v: Vector2i) -> bool:
	return designations.has(type) and designations[type].has(idx_of(v))

func designation_count(type: String) -> int:
	return designations.get(type, {}).size()

# ------------------------------------------------------------- zones

func add_stock_zone(rect: Rect2i) -> void:
	stock_zones.append(rect)

func add_grow_zone(rect: Rect2i, plant: String) -> void:
	grow_zones.append({"rect": rect, "plant": plant})

func add_pen_zone(rect: Rect2i) -> void:
	pen_zones.append(rect)

func pen_zone_at(v: Vector2i) -> Rect2i:
	for r in pen_zones:
		if r.has_point(v):
			return r
	return Rect2i()

func in_stock(v: Vector2i) -> bool:
	for r in stock_zones:
		if r.has_point(v):
			return true
	return false

func grow_zone_at(v: Vector2i) -> Dictionary:
	for z in grow_zones:
		if z.rect.has_point(v):
			return z
	return {}

# ------------------------------------------------------------- réservations

func reserve(key: String, pawn_id: int) -> bool:
	var cur = reservations.get(key)
	if cur != null:
		if cur is int and cur < 0:
			if Game.tick > -cur:
				reservations.erase(key)  # blocage temporaire expiré
			else:
				return false
		else:
			return false
	reservations[key] = pawn_id
	return true

func unreserve(key: String) -> void:
	reservations.erase(key)

func reserved(key: String) -> bool:
	var cur = reservations.get(key)
	if cur == null:
		return false
	if cur is int and cur < 0:
		if Game.tick > -cur:
			reservations.erase(key)
			return false
	return true

func pawn_reservations(pawn_id: int) -> Array:
	var out := []
	for key in reservations:
		if reservations[key] == pawn_id:
			out.append(key)
	return out

# ------------------------------------------------------------- recherche

const DIRS8 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

func find_near(from: Vector2i, check: Callable, need_adjacent := true, max_dist := 70) -> Dictionary:
	## BFS depuis une tuile franchissable. check(tile) -> bool désigne une cible.
	## Renvoie {"stand": tuile où se placer, "target": tuile cible} ou {}.
	var start_i := idx_of(from) if in_bounds(from) else -1
	if start_i < 0:
		return {}
	var visited := {start_i: true}
	var queue: Array[int] = [start_i]
	var qi := 0
	while qi < queue.size():
		var ci: int = queue[qi]
		qi += 1
		var cur := xy(ci)
		if need_adjacent:
			for d: Vector2i in DIRS8:
				var t: Vector2i = cur + d
				if in_bounds(t) and check.call(t):
					return {"stand": cur, "target": t}
		elif check.call(cur):
			return {"stand": cur, "target": cur}
		if cur.distance_squared_to(from) > max_dist * max_dist:
			continue
		for d: Vector2i in DIRS8:
			var n: Vector2i = cur + d
			if in_bounds(n) and not visited.has(idx_of(n)) and walkable(n):
				visited[idx_of(n)] = true
				queue.append(idx_of(n))
	return {}

func mark_dirty(v: Vector2i) -> void:
	if in_bounds(v):
		dirty[idx_of(v)] = true

# ------------------------------------------------------------- incendies

func flammable_at(v: Vector2i) -> bool:
	## Une plante non-herbe ou un bâtiment de bois : de quoi nourrir un feu.
	var p: Plant = plant_at(v)
	if p != null and p.def_id != Defs.P_GRASS:
		return true
	var b: Building = building_at(v)
	return b != null and not b.blueprint and b.def_id in [Defs.B_WALL_WOOD,
		Defs.B_DOOR, Defs.B_STOOL, Defs.B_TABLE, Defs.B_BED,
		Defs.B_CABLE, Defs.B_DOOR_AUTO]   # isolant électrique inflammable (vague 5)

func ignite(v: Vector2i, ticks_left := 3600) -> bool:
	## Déclare un feu sur une tuile inflammable libre. Renvoie true si le feu
	## a pris (pyromanie, foudre à venir…).
	var i := idx_of(v)
	if fires.has(i) or not in_bounds(v) or not walkable(v):
		return false
	if not flammable_at(v):
		return false
	fires[i] = ticks_left
	dirty[i] = true
	return true

func extinguish(v: Vector2i) -> void:
	var i := idx_of(v)
	if fires.erase(i):
		dirty[i] = true

func fire_at(v: Vector2i) -> bool:
	return fires.has(idx_of(v))

func free_adjacent(v: Vector2i) -> Vector2i:
	## Voisin franchissable de v (le plus proche possible). Vector2i(-1,-1) si aucun.
	for d in DIRS8:
		var n: Vector2i = v + d
		if walkable(n):
			return n
	return Vector2i(-1, -1)

func damage_building(v: Vector2i, dmg: float) -> bool:
	## Endommage un bâtiment. Renvoie true s'il est détruit.
	var b: Building = buildings.get(idx_of(v))
	if b == null or b.blueprint:
		return false
	b.hp -= dmg
	dirty[idx_of(v)] = true
	if b.hp <= 0.0:
		if not b.natural:
			for item_id in b.def().get("cost", {}):
				add_item(v, item_id, int(b.def().cost[item_id] * 0.5))
		remove_building(v)
		return true
	return false
