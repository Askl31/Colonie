class_name PathFinder
## A* 8 directions sur la grille du monde. Tas binaire maison.

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const SQRT2 := 1.41421

## Tampons réutilisés d une recherche à l autre (évite d allouer et remplir
## 3 tableaux de w*h à chaque appel : la plupart des chemins sont très courts).
## Une case n est « connue » dans la recherche courante si _seen[n] == _gen ;
## sinon g = INF, came_from = -2 (non découvert) et non fermée.
static var _seen := PackedInt32Array()
static var _closed_gen := PackedInt32Array()
static var _g_cost := PackedFloat32Array()
static var _came := PackedInt32Array()
static var _gen := 0

## start : tuile de départ (le pion s'y trouve), goal : tuile à atteindre.
## adjacent_goal : true si s'arrêter à côté de la cible suffit (abattre, miner...).
static func find_path(world: GWorld, start: Vector2i, goal: Vector2i,
		adjacent_goal := false, max_nodes := 9000) -> PackedVector2Array:
	var empty := PackedVector2Array()
	if not world.in_bounds(start) or not world.in_bounds(goal):
		return empty
	if not adjacent_goal and not world.walkable(goal):
		return empty
	var s_walkable := world.walkable(start)
	var reg_s := world.region_at(start) if s_walkable else 0
	if s_walkable and not adjacent_goal and world.region_at(goal) != reg_s:
		return empty
	if adjacent_goal:
		var any_adj := false
		for d: Vector2i in DIRS:
			var nb := goal + d
			if world.walkable(nb) and (not s_walkable or world.region_at(nb) == reg_s):
				any_adj = true
				break
		if not any_adj:
			return empty
	var w := world.w
	var size := w * world.h
	if _seen.size() != size:
		_seen.resize(size)
		_seen.fill(0)
		_closed_gen.resize(size)
		_closed_gen.fill(0)
		_g_cost.resize(size)
		_came.resize(size)
		_gen = 0
	_gen += 1
	var gen := _gen
	# NB : pas d alias locaux des tableaux (copie à l écriture sur un alias)
	var hgt := world.h
	var terrain := world.terrain   # lecture seule : pas de copie
	var floors := world.floors
	var blds := world.buildings
	var tcost := GWorld.terrain_costs()
	var start_i := start.y * w + start.x
	var heap: Array = [0.0, start_i]
	_seen[start_i] = gen
	_g_cost[start_i] = 0.0
	_came[start_i] = -1
	var expanded := 0
	while heap.size() >= 2:
		var node: int = heap[1]
		heap[0] = heap[heap.size() - 2]
		heap[1] = heap[heap.size() - 1]
		heap.resize(heap.size() - 2)
		_sift_down(heap)
		if _closed_gen[node] == gen:
			continue
		_closed_gen[node] = gen
		var cur := GWorld.xy_of(node, w)
		if cur == goal or (adjacent_goal and _adjacent(cur, goal)):
			return _reconstruct(_came, node, w)
		expanded += 1
		if expanded > max_nodes:
			break
		# Voisins : chemin rapide en ligne pour une tuile sans bâtiment sur un
		# terrain terrestre (équivalent exact de world.walkable / move_cost) ;
		# toute tuile bâtie ou aquatique passe par les fonctions du monde.
		# walk_x / walk_y : franchissabilité des 4 voisins orthogonaux (les
		# 4 premières directions), réutilisée pour la coupe de coin.
		var cx := cur.x
		var cy := cur.y
		var walk_e := false
		var walk_w := false
		var walk_s := false
		var walk_n := false
		for di in 8:
			var d: Vector2i = DIRS[di]
			var nx := cx + d.x
			var ny := cy + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= hgt:
				continue
			var ni := ny * w + nx
			var tcst: float = tcost[terrain[ni]]
			var bld = blds.get(ni)
			var fast: bool = bld == null and tcst > 0.0
			var walk: bool = fast or world.walkable(Vector2i(nx, ny))
			if di < 4:
				if di == 0:
					walk_e = walk
				elif di == 1:
					walk_w = walk
				elif di == 2:
					walk_s = walk
				else:
					walk_n = walk
			if not walk:
				continue
			if _closed_gen[ni] == gen:
				continue
			var diag := di >= 4
			if diag:
				# pas de coupe de coin
				if not (walk_e if d.x > 0 else walk_w) or not (walk_s if d.y > 0 else walk_n):
					continue
			var mcost: float
			if fast:
				mcost = tcst
				var fl: int = floors[ni]
				if fl >= 0:
					mcost *= float(Defs.FLOORS[fl].move_mult)
			else:
				mcost = world.move_cost(Vector2i(nx, ny))
			var step: float = (SQRT2 if diag else 1.0) * mcost
			var ng := _g_cost[node] + step
			if _seen[ni] != gen:
				_seen[ni] = gen
				_g_cost[ni] = INF
			if ng < _g_cost[ni]:
				_g_cost[ni] = ng
				_came[ni] = node
				_push_heap(heap, ng + _heuristic(Vector2i(nx, ny), goal), ni)
	return empty

static func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	var d := a - b
	return absi(d.x) <= 1 and absi(d.y) <= 1

static func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	return (maxi(dx, dy) - mini(dx, dy)) + SQRT2 * mini(dx, dy)

static func _reconstruct(came_from: PackedInt32Array, node: int, w: int) -> PackedVector2Array:
	var path := PackedVector2Array()
	while node >= 0:
		path.append(GWorld.xy_of(node, w))
		node = came_from[node]
	path.reverse()
	return path

## Le tas est une suite de paires [f, idx] : la paire k occupe heap[2k] et heap[2k+1].

## Tas binaire de paires [f, idx]. Montée/descente par « trou » (déplacement
## au lieu d échanges) : mêmes positions finales que la version à échanges,
## donc même ordre d expansion (départage des égalités inclus).
static func _push_heap(heap: Array, f: float, idx: int) -> void:
	heap.append(f)
	heap.append(idx)
	var p := (heap.size() >> 1) - 1
	while p > 0:
		var parent := (p - 1) >> 1
		if heap[2 * parent] <= f:
			break
		heap[2 * p] = heap[2 * parent]
		heap[2 * p + 1] = heap[2 * parent + 1]
		p = parent
	heap[2 * p] = f
	heap[2 * p + 1] = idx

static func _sift_down(heap: Array) -> void:
	var pairs := heap.size() >> 1
	if pairs == 0:
		return
	var f: float = heap[0]
	var ix: int = heap[1]
	var p := 0
	while true:
		var l := 2 * p + 1
		if l >= pairs:
			break
		var sm := -1
		var best := f
		if heap[2 * l] < best:
			sm = l
			best = heap[2 * l]
		var r := l + 1
		if r < pairs and heap[2 * r] < best:
			sm = r
		if sm < 0:
			break
		heap[2 * p] = heap[2 * sm]
		heap[2 * p + 1] = heap[2 * sm + 1]
		p = sm
	heap[2 * p] = f
	heap[2 * p + 1] = ix
