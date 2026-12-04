class_name PathFinder
## A* 8 directions sur la grille du monde. Tas binaire maison.

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const SQRT2 := 1.41421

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
	var came_from := PackedInt32Array()
	came_from.resize(size)
	came_from.fill(-2)  # -2 non découvert
	var g_cost := PackedFloat32Array()
	g_cost.resize(size)
	g_cost.fill(INF)
	var closed := PackedByteArray()
	closed.resize(size)
	var start_i := start.y * w + start.x
	var heap: Array = [0.0, start_i]
	g_cost[start_i] = 0.0
	came_from[start_i] = -1
	var expanded := 0
	while heap.size() >= 2:
		var node: int = heap[1]
		heap[0] = heap[heap.size() - 2]
		heap[1] = heap[heap.size() - 1]
		heap.resize(heap.size() - 2)
		_sift_down(heap)
		if closed[node] == 1:
			continue
		closed[node] = 1
		var cur := GWorld.xy_of(node, w)
		if cur == goal or (adjacent_goal and _adjacent(cur, goal)):
			return _reconstruct(came_from, node, w)
		expanded += 1
		if expanded > max_nodes:
			break
		for d: Vector2i in DIRS:
			var n: Vector2i = cur + d
			if not world.in_bounds(n):
				continue
			if not world.walkable(n):
				continue
			var ni := n.y * w + n.x
			if closed[ni] == 1:
				continue
			if d.x != 0 and d.y != 0:
				# pas de coupe de coin
				if not world.walkable(Vector2i(cur.x + d.x, cur.y)) \
						or not world.walkable(Vector2i(cur.x, cur.y + d.y)):
					continue
			var step: float = (SQRT2 if d.x != 0 and d.y != 0 else 1.0) * world.move_cost(n)
			var ng := g_cost[node] + step
			if ng < g_cost[ni]:
				g_cost[ni] = ng
				came_from[ni] = node
				_push_heap(heap, ng + _heuristic(n, goal), ni)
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

static func _pair_swap(heap: Array, a: int, b: int) -> void:
	if a == b:
		return
	var af: float = heap[2 * a]
	var ai: int = heap[2 * a + 1]
	heap[2 * a] = heap[2 * b]
	heap[2 * a + 1] = heap[2 * b + 1]
	heap[2 * b] = af
	heap[2 * b + 1] = ai

static func _push_heap(heap: Array, f: float, idx: int) -> void:
	heap.append(f)
	heap.append(idx)
	var p := floori(float(heap.size()) / 2.0) - 1
	while p > 0:
		var parent := floori(float(p - 1) / 2.0)
		if heap[2 * parent] <= heap[2 * p]:
			break
		_pair_swap(heap, p, parent)
		p = parent

static func _sift_down(heap: Array) -> void:
	var pairs := floori(float(heap.size()) / 2.0)
	var p := 0
	while true:
		var l := 2 * p + 1
		var r := 2 * p + 2
		var smallest := p
		if l < pairs and heap[2 * l] < heap[2 * smallest]:
			smallest = l
		if r < pairs and heap[2 * r] < heap[2 * smallest]:
			smallest = r
		if smallest == p:
			return
		_pair_swap(heap, p, smallest)
		p = smallest
