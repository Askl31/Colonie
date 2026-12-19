class_name GWorld
extends RefCounted
## État de la carte : terrain, plantes, bâtiments, objets, zones, désignations.

var w := Defs.MAP_W
var h := Defs.MAP_H
var terrain := PackedInt32Array()
var plants: Dictionary[int, Plant] = {}    # tile_idx -> Plant
var buildings: Dictionary[int, Building] = {}   # tile_idx -> Building
## Index par catégorie (perf) : catégorie -> {tile_idx: true}, rempli dans l'ordre
## d'insertion de `buildings` (même ordre de parcours que le scan complet).
## Les catégories sont statiques (selon la définition) ; les index peuvent
## contenir des entrées périmées (plan terminé, bâtiment retiré par un accès
## direct) : les appelants re-vérifient l'état du Building.
## bp = plans ; bed/prison/joy/hive/cook/drill = drapeaux de définition ;
## block = bloquant non naturel ; elec = réseau électrique ; bench = non naturel ;
## fire = source de feu (feu de camp) ; heat = feu, chauffage ou climatiseur ;
## vent = ventilation ; mortar = mortier.
const BCATS: Array[String] = ["bp", "bed", "prison", "joy", "hive", "cook", "drill",
		"block", "elec", "bench", "fire", "heat", "vent", "mortar"]
var _bcat: Dictionary = {"bp": {}, "bed": {}, "prison": {}, "joy": {}, "hive": {},
		"cook": {}, "drill": {}, "block": {}, "elec": {}, "bench": {}, "fire": {},
		"heat": {}, "vent": {}, "mortar": {}}
## Version de l index des plans (`bp`) : incrémentée à chaque insertion/retrait
## (pose, fin de chantier, démolition, rechargement) — sert à invalider les
## caches qui dépendent de la liste des plans (tri par distance des bâtisseurs).
var bp_ver := 0
var items: Dictionary[int, Array] = {}     # tile_idx -> Array[ItemStack]
## Index des piles (perf, session 35) : item_id -> {tile_idx: true} (tuiles ayant au moins
## une pile de cet id ; n / forbidden sont re-vérifiés par les appelants). `_item_seq` donne
## le rang de chaque clé dans `items` (ordre d'insertion du dictionnaire) pour que les
## requêtes retrouvent EXACTEMENT l'ordre d'un scan complet. Maintenu par add_item /
## take_items / tick_items / set_item_stacks ; tout accès direct à `items` doit appeler
## rebuild_item_index().
var _item_ids: Dictionary = {}
var _item_seq: Dictionary = {}
var _item_seq_n := 0
var _tile_ids: Dictionary = {}     # tile_idx -> Array[String] des ids indexés
## Rang des bâtiments dans `buildings` (ordre d'insertion), pour des parcours spatiaux
## dans le même ordre qu'un scan complet.
var _bseq: Dictionary = {}
var _bseq_n := 0
var designations: Dictionary[String, Dictionary] = {}  # type -> Dictionary(tile_idx -> true)
var stock_zones: Array[Rect2i] = []   # Array[Rect2i]
var grow_zones: Array[Dictionary] = []    # Array[{rect: Rect2i, plant: String}]
var pen_zones: Array[Rect2i] = []    # Array[Rect2i] — enclos du bétail (vague 6)
var complex_sites: Array[Rect2i] = [] # Array[Rect2i] — structures complexes multi-tuiles (vague 10)
var fires := {}         # tile_idx -> ticks restants (incendies, vague 2 : pyromanie) — valeurs int/float mixtes, non typable
var reservations: Dictionary[String, int] = {}  # clé -> pawn_id (négatif = blocage temporaire)
var next_id := 1
var dirty: Dictionary[int, bool] = {}     # tile_idx -> true : contenu de tuile à resynchroniser (rendu)
var dirty_terrain: Dictionary[int, bool] = {} # tile_idx -> true : terrain à redessiner
var zones_dirty := false
var desig_dirty := false
var shelter := PackedByteArray()  # 1 = tuile à l'abri du vent (près de murs)
var shelter_dirty := true         # carte d'abris à recalculer (vague 4)
var regions := PackedInt32Array() # composantes connexes franchissables (vague 10)
var regions_dirty := true
var _regions_epoch := -1
var refrigerated := PackedByteArray()  # 1 = tuile réfrigérée (frigo alimenté, vague 5)
var cam_start := Vector2i(75, 75)
# --- vague 11 : sols, saleté, salles
var floors := PackedInt32Array()   # tile_idx -> id de sol (Defs.FLOORS), FLOOR_NONE = nu
var floor_plans: Dictionary[int, Dictionary] = {}  # tile_idx -> {floor_id, delivered: {item: n}, work_left}
var filth: Dictionary[int, Dictionary] = {}         # tile_idx -> {type: String, amt: float}
var rooms: Dictionary[int, Room] = {}               # room_id -> Room
var room_map := PackedInt32Array() # tile_idx -> room_id (0 = extérieur)
var room_roles: Dictionary[int, String] = {}        # anchor (min idx de la salle) -> rôle
var rooms_dirty := true
# --- vague 12 : minage profond et géothermie
var deep: Dictionary[int, Dictionary] = {}   # idx tuile -> {id: minerai, qty, revealed}
var geysers: Dictionary[int, bool] = {}      # idx tuile -> true (geyser de vapeur)

func setup() -> void:
	terrain.resize(w * h)
	shelter.resize(w * h)
	regions.resize(w * h)
	refrigerated.resize(w * h)
	floors.resize(w * h)
	room_map.resize(w * h)
	for i in w * h:
		terrain[i] = Defs.SOIL
		floors[i] = Defs.FLOOR_NONE

func _index_building(tile_idx: int, b: Building) -> void:
	## Range un bâtiment dans les index de catégories.
	var d: Dictionary = b.def()
	_bseq[tile_idx] = _bseq_n
	_bseq_n += 1
	if not b.natural:
		_bcat["bench"][tile_idx] = true
		if d.blocks:
			_bcat["block"][tile_idx] = true
		if b.blueprint:
			_bcat["bp"][tile_idx] = true
			bp_ver += 1
	if d.has("bed") and d.get("bed", false):
		_bcat["bed"][tile_idx] = true
	if d.get("prison", false):
		_bcat["prison"][tile_idx] = true
	if d.get("joy", false):
		_bcat["joy"][tile_idx] = true
	if d.get("hive", false):
		_bcat["hive"][tile_idx] = true
	if d.get("cook", false):
		_bcat["cook"][tile_idx] = true
	if b.def_id == Defs.B_DEEP_DRILL:
		_bcat["drill"][tile_idx] = true
	if d.get("power", {}).size() > 0:
		_bcat["elec"][tile_idx] = true
	if d.get("fire", false):
		_bcat["fire"][tile_idx] = true
	if d.get("fire", false) or b.def_id == Defs.B_HEATER or b.def_id == Defs.B_COOLER:
		_bcat["heat"][tile_idx] = true
	if d.get("vent", false):
		_bcat["vent"][tile_idx] = true
	if d.get("mortar", false):
		_bcat["mortar"][tile_idx] = true

func rebuild_bcat() -> void:
	## Reconstruit tous les index depuis `buildings` (chargement, écrasement).
	bp_ver += 1
	_bseq = {}
	_bseq_n = 0
	for c in BCATS:
		_bcat[c] = {}
	for tile_idx in buildings:
		_index_building(tile_idx, buildings[tile_idx])

## Index d'une catégorie (clés = tuiles, ordre = ordre de `buildings`). Peut
## contenir des entrées périmées : toujours re-vérifier le Building.
func bcat(cat: String) -> Dictionary:
	return _bcat[cat]

## Plans de construction en attente. L index est exact : la pose passe par
## add_building / chargement, la fin de chantier par blueprint_done(), la
## démolition par remove_building().
func blueprint_tiles() -> Dictionary:
	return _bcat["bp"]

## Un plan vient d etre achevé (blueprint -> construit) : sort de l index.
func blueprint_done(tile_idx: int) -> void:
	if _bcat["bp"].erase(tile_idx):
		bp_ver += 1

func idx(x: int, y: int) -> int:
	return y * w + x

func idx_of(v: Vector2i) -> int:
	return v.y * w + v.x

static func xy_of(tile_idx: int, map_w: int) -> Vector2i:
	## Indice plat -> coordonnées de grille (division entière explicite :
	## float() d'abord pour éviter le warning INTEGER_DIVISION).
	return Vector2i(tile_idx % map_w, floori(float(tile_idx) / float(map_w)))

func xy(tile_idx: int) -> Vector2i:
	return GWorld.xy_of(tile_idx, w)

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
		undesignate("chop", v)
		undesignate("harvest", v)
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
	# vague 13 : éteigneur à mousse — charges pleines à la construction
	if b.def().has("foam_max"):
		b.foam_max = int(b.def().foam_max)
		b.foam_charges = b.foam_max
	var overwrite := buildings.has(idx_of(v))
	buildings[idx_of(v)] = b
	if overwrite:
		rebuild_bcat()   # l'entrée garde sa place dans `buildings` : on resynchronise l'ordre
	else:
		_index_building(idx_of(v), b)
	dirty[idx_of(v)] = true
	shelter_dirty = true
	regions_dirty = true
	# les roches naturelles ne déclenchent pas de recalcul de salles (coût)
	if not natural and (b.def().blocks or b.def().get("door", false)):
		rooms_dirty = true
	if PowerGrid.is_elec(b) and Game.power != null:
		Game.power.mark_dirty()
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		mark_dirty(v + d)
	return b

func remove_building(v: Vector2i) -> void:
	var old: Building = buildings.get(idx_of(v))
	if buildings.erase(idx_of(v)):
		_bseq.erase(idx_of(v))
		for c in BCATS:
			if _bcat[c].erase(idx_of(v)) and c == "bp":
				bp_ver += 1
		undesignate("mine", v)
		undesignate("deconstruct", v)
		undesignate("loot", v)
		dirty[idx_of(v)] = true
		shelter_dirty = true
		regions_dirty = true
		if old != null and not old.natural \
				and (old.def().blocks or old.def().get("door", false)):
			rooms_dirty = true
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
	for tile_idx in buildings:
		var b: Building = buildings[tile_idx]
		if b.blueprint or b.natural or not b.def().blocks:
			continue
		var v := xy(tile_idx)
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
	## Vague 15 : une étagère accepte jusqu'à 3 piles DISTINCTES par tuile
	## (pas de fusion tant qu'il reste de la place).
	if count <= 0 or not in_bounds(v):
		return
	var i := idx_of(v)
	var stacks: Array = items.get(i, [])
	var remaining := count
	var fresh: int = ItemStack.fresh_rot(item_id)
	var max_stack: int = Defs.ITEMS[item_id]["stack"]
	var sb: Building = buildings.get(i)
	var on_shelf: bool = sb != null and not sb.blueprint and sb.def().get("shelf", false)
	if on_shelf and stacks.size() < 3:
		# étagère avec de la place : pile séparée (jusqu'à 3 par tuile)
		var n0: int = int(minf(max_stack, remaining))
		var s0 := ItemStack.new()
		s0.id = item_id
		s0.n = n0
		s0.quality = quality
		s0.rot = fresh
		stacks.append(s0)
		remaining -= n0
	if remaining > 0:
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
	_reindex_tile(i)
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
	_reindex_tile(i)
	if got > 0:
		dirty[i] = true
	return got

func set_item_stacks(i: int, stacks: Array) -> void:
	## Pose directement la liste de piles d'une tuile (chargement de sauvegarde).
	items[i] = stacks
	_reindex_tile(i)

func _reindex_tile(i: int) -> void:
	## Resynchronise l'index des piles pour la tuile i (après toute mutation de items[i]).
	var old: Array = _tile_ids.get(i, [])
	var stacks: Array = items.get(i, [])
	var now: Array = []
	for s: ItemStack in stacks:
		if not now.has(s.id):
			now.append(s.id)
	for id: String in old:
		if not now.has(id):
			var m: Dictionary = _item_ids.get(id, {})
			m.erase(i)
	for id: String in now:
		if not _item_ids.has(id):
			_item_ids[id] = {}
		_item_ids[id][i] = true
	if now.is_empty():
		_tile_ids.erase(i)
	else:
		_tile_ids[i] = now
	if items.has(i):
		if not _item_seq.has(i):
			_item_seq[i] = _item_seq_n
			_item_seq_n += 1
	else:
		_item_seq.erase(i)

func rebuild_item_index() -> void:
	## Reconstruit l'index des piles depuis `items` (après un accès direct au dictionnaire).
	_item_ids = {}
	_item_seq = {}
	_item_seq_n = 0
	_tile_ids = {}
	for i in items:
		_reindex_tile(i)

func item_tiles_ordered(item_ids: Array) -> Array[int]:
	## Indices de tuiles contenant au moins une pile d'un des ids donnés, dans l'ordre des
	## clés de `items` (identique à un scan complet). Les appelants re-vérifient les piles.
	var seen: Dictionary = {}
	for id: String in item_ids:
		for i in _item_ids.get(id, {}):
			if items.has(i):
				seen[i] = true
	var keyed: Array = []
	for i in seen:
		keyed.append([_item_seq.get(i, 0), i])
	keyed.sort_custom(func(a, b): return a[0] < b[0])
	var out: Array[int] = []
	for e in keyed:
		out.append(e[1])
	return out

func buildings_in_radius(c: Vector2, radius: float) -> Array[int]:
	## Indices des bâtiments dont le centre est à <= radius de c, dans l'ordre des clés de
	## `buildings` (identique à un scan complet).
	var x0 := maxi(0, int(floor(c.x - radius - 0.5)))
	var x1 := mini(w - 1, int(ceil(c.x + radius - 0.5)))
	var y0 := maxi(0, int(floor(c.y - radius - 0.5)))
	var y1 := mini(h - 1, int(ceil(c.y + radius - 0.5)))
	var keyed: Array = []
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var idx := y * w + x
			if buildings.has(idx) and Vector2(x + 0.5, y + 0.5).distance_to(c) <= radius:
				keyed.append([_bseq.get(idx, 0), idx])
	keyed.sort_custom(func(a, b): return a[0] < b[0])
	var out: Array[int] = []
	for e in keyed:
		out.append(e[1])
	return out

func total_item(item_id: String) -> int:
	var total := 0
	for tile_idx in items:
		for s in items[tile_idx]:
			if s.id == item_id:
				total += s.n
	return total

func find_item_stacks(item_id: String) -> Array[Dictionary]:
	## Toutes les tuiles contenant un item donné (avec leur pile max).
	var out: Array[Dictionary] = []
	for tile_idx in items:
		var n := 0
		for s in items[tile_idx]:
			if s.id == item_id:
				n += s.n
		if n > 0:
			out.append({"tile": xy(tile_idx), "n": n})
	return out

# ---------------------------------------------------------------- allow/forbid (vague 15)

func set_tile_forbidden(v: Vector2i, forbidden: bool) -> void:
	## Interdit (ou ré-autorise) toutes les piles d'objets d'une tuile :
	## les colons ne les ramassent, ni ne les mangent, ni ne s'en servent.
	if not in_bounds(v):
		return
	var stacks: Array = items.get(idx_of(v), [])
	if stacks.is_empty():
		return
	for s: ItemStack in stacks:
		s.forbidden = forbidden
	dirty[idx_of(v)] = true

func tile_forbidden(v: Vector2i) -> bool:
	## True si toutes les piles de la tuile sont interdites (affichage).
	var stacks: Array = items.get(idx_of(v), [])
	if stacks.is_empty():
		return false
	for s: ItemStack in stacks:
		if not s.forbidden:
			return false
	return true

func has_forbidden(v: Vector2i) -> bool:
	## True si au moins une pile de la tuile est interdite.
	for s: ItemStack in items.get(idx_of(v), []):
		if s.forbidden:
			return true
	return false

func tick_items() -> void:
	## Péremption : chaque pile périssable vieillit ; à échéance elle devient
	## de la nourriture avariée (même quantité). Appelé toutes les 60 ticks.
	## Vague 5 : une tuile réfrigérée (frigo alimenté) vieillit 10× moins vite.
	for tile_idx in items:
		var stacks: Array = items[tile_idx]
		var changed := false
		var step := 6 if refrigerated[tile_idx] > 0 else 60
		for i in stacks.size():
			var s: ItemStack = stacks[i]
			if s.is_perishable() and s.tick_rot(step):
				var rotten := ItemStack.new()
				rotten.id = Defs.ROTTEN
				rotten.n = s.n
				stacks[i] = rotten
				changed = true
		if changed:
			dirty[tile_idx] = true
			_reindex_tile(tile_idx)

# ------------------------------------------------------------- circulation

## Coût de déplacement par id de terrain (Defs.T[id].cost), indexé par id :
## évite deux lookups de dictionnaires par appel de walkable (chemin chaud).
static var _tcost: Array[float] = []

static func terrain_costs() -> Array[float]:
	if _tcost.is_empty():
		var top := 0
		for tid: int in Defs.T:
			top = maxi(top, tid)
		_tcost.resize(top + 1)
		_tcost.fill(0.0)
		for tid: int in Defs.T:
			_tcost[tid] = float(Defs.T[tid].cost)
	return _tcost

func walkable(v: Vector2i) -> bool:
	if v.x < 0 or v.y < 0 or v.x >= w or v.y >= h:
		return false
	var i := v.y * w + v.x
	var b: Building = buildings.get(i)
	# vague 12 : un pont rend franchissable une tuile d'eau (lookup seulement
	# sur les tuiles au coût nul — le chemin chaud terrestre reste inchangé)
	if terrain_costs()[terrain[i]] <= 0.0:
		return b != null and not b.blueprint and b.def_id == Defs.B_BRIDGE
	if b != null and not b.blueprint:
		var d: Dictionary = b.def()
		if d.get("door", false):
			if b.locked or b.forbidden:
				return false
		elif d.blocks:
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
		if Defs.T[terrain[i]].cost <= 0.0:
			# vague 12 : un pont rend franchissable une tuile d'eau
			var pb: Building = buildings.get(i)
			if pb != null and not pb.blueprint and pb.def_id == Defs.B_BRIDGE:
				walk[i] = 1
			continue
		var b: Building = buildings.get(i)
		if b == null or b.blueprint:
			walk[i] = 1
		elif b.def().get("door", false):
			walk[i] = 0 if (b.locked or b.forbidden) else 1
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
	if c <= 0.0:
		# vague 12 : le pont franchit l'eau au coût de la terre (lookup réservé
		# aux tuiles d'eau : move_cost est appelé pour chaque nœud d'A*)
		var bb: Building = buildings.get(idx_of(v))
		if bb != null and not bb.blueprint and bb.def_id == Defs.B_BRIDGE:
			return 1.0
	var fl: int = floor_at(v)
	if fl >= 0:
		c *= float(Defs.FLOORS[fl].move_mult)   # vague 11 : sol lisse
	var b: Building = buildings.get(idx_of(v))
	if b != null and not b.blueprint and b.def().get("door", false):
		# porte automatique alimentée : passage fluide ; sinon battant lourd
		if b.def_id == Defs.B_DOOR_AUTO and Game.power != null and Game.power.is_on(idx_of(v)):
			return c
		c *= 2.5
	return c

# ------------------------------------------------------------- sols (vague 11)

func floor_at(v: Vector2i) -> int:
	if floors.is_empty() or not in_bounds(v):
		return Defs.FLOOR_NONE
	return floors[idx_of(v)]

func set_floor(v: Vector2i, floor_id: int) -> void:
	if not in_bounds(v):
		return
	floors[idx_of(v)] = floor_id
	dirty[idx_of(v)] = true

func floor_plan_at(v: Vector2i) -> Dictionary:
	return floor_plans.get(idx_of(v), {})

func set_floor_plan(v: Vector2i, floor_id: int) -> void:
	if not in_bounds(v) or building_at(v) != null:
		return
	if t_at(v) == Defs.WATER:
		return
	var i := idx_of(v)
	var delivered := {}
	var work := 0.0
	for item_id in Defs.FLOORS[floor_id].cost:
		work += float(Defs.FLOORS[floor_id].cost[item_id]) * 40.0
	floor_plans[i] = {"floor_id": floor_id, "delivered": delivered, "work_left": work}
	dirty[i] = true

func remove_floor_plan(v: Vector2i) -> void:
	if floor_plans.erase(idx_of(v)):
		dirty[idx_of(v)] = true

func cancel_blueprint(v: Vector2i) -> bool:
	## Annule un plan de construction, restitue les matériaux livrés et libère la tuile.
	var b := building_at(v)
	if b == null or not b.blueprint:
		return false
	var minified_key := "minified_" + b.def_id
	for item_id in b.delivered:
		var amt := int(b.delivered[item_id])
		if amt <= 0:
			continue
		var q := b.minified_quality if (b.minified and item_id == minified_key) else -1
		add_item(v, item_id, amt, q)
	remove_building(v)
	return true

func cancel_floor_plan(v: Vector2i) -> bool:
	## Annule un chantier de sol et restitue les matériaux déjà livrés.
	var fp := floor_plan_at(v)
	if fp.is_empty():
		return false
	var deliv: Dictionary = fp.get("delivered", {})
	for item_id in deliv:
		var amt := int(deliv[item_id])
		if amt > 0:
			add_item(v, item_id, amt)
	remove_floor_plan(v)
	return true

func can_plant_at(v: Vector2i) -> bool:
	## Un sol artificiel empêche les cultures (l'hydroponie a son propre chemin).
	return floor_at(v) < 0

# ------------------------------------------------------------- saleté (vague 11)

func filth_at(v: Vector2i) -> Dictionary:
	return filth.get(idx_of(v), {})

func add_filth(v: Vector2i, type: String, amt := -1.0) -> void:
	## Dépose (ou renforce) une saleté. amt < 0 = quantité du type.
	if not in_bounds(v):
		return
	var i := idx_of(v)
	var e: Dictionary = filth.get(i, {"type": type, "amt": 0.0})
	e.type = type
	e.amt = float(e.amt) + (amt if amt > 0.0 else float(Defs.FILTH_TYPES[type].amt))
	filth[i] = e
	dirty[i] = true

func clean_filth(v: Vector2i) -> void:
	if filth.erase(idx_of(v)):
		dirty[idx_of(v)] = true

func cleanliness_of_tile(v: Vector2i) -> float:
	## Propreté d'une tuile (1 = impeccable) : sol + saleté.
	var c := 1.0
	var fl := floor_at(v)
	if fl >= 0:
		c = float(Defs.FLOORS[fl].cleanliness)
	var f := filth_at(v)
	if not f.is_empty():
		c -= float(Defs.FILTH_TYPES.get(f.type, {}).get("malus", 0.15))
	return clampf(c, 0.0, 1.0)

# ------------------------------------------------------------- salles (vague 11)

func recompute_rooms() -> void:
	## Reconstruit les salles : composantes connexes 4-voisins de tuiles
	## « intérieures » (sans bâtiment bloquant, les portes comptent comme des
	## murs). Une composante qui touche la bordure de la carte est l'extérieur.
	## Appelé toutes les 60 ticks par Game.sim_tick quand rooms_dirty.
	rooms_dirty = false
	var total := w * h
	if room_map.size() != total:
		room_map.resize(total)
	room_map.fill(0)
	rooms.clear()
	var open := PackedByteArray()
	open.resize(total)
	for i in total:
		open[i] = 1 if _room_open(i) else 0
	var queue := PackedInt32Array()
	queue.resize(total)
	var rid := 0
	for i in total:
		if open[i] == 0 or room_map[i] != 0:
			continue
		rid += 1
		var r := Room.new()
		r.id = rid
		r.anchor = i
		room_map[i] = rid
		var head := 0
		var tail := 1
		queue[0] = i
		var touches_edge := false
		while head < tail:
			var cur := queue[head]
			head += 1
			r.tiles.append(cur)
			var x := cur % w
			var y := floori(float(cur) / float(w))
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				touches_edge = true
			if x > 0 and open[cur - 1] == 1 and room_map[cur - 1] == 0:
				room_map[cur - 1] = rid
				queue[tail] = cur - 1
				tail += 1
			if x + 1 < w and open[cur + 1] == 1 and room_map[cur + 1] == 0:
				room_map[cur + 1] = rid
				queue[tail] = cur + 1
				tail += 1
			if y > 0 and open[cur - w] == 1 and room_map[cur - w] == 0:
				room_map[cur - w] = rid
				queue[tail] = cur - w
				tail += 1
			if y + 1 < h and open[cur + w] == 1 and room_map[cur + w] == 0:
				room_map[cur + w] = rid
				queue[tail] = cur + w
				tail += 1
		if touches_edge:
			# extérieur : id négatif (jamais retraité, room_at l'ignore)
			for tile_idx in r.tiles:
				room_map[tile_idx] = -rid
			continue
		r.role = room_roles.get(r.anchor, "none")
		r.refresh(self)
		rooms[rid] = r
		if rid > 4000:   # garde-fou : carte morcelée à l'extrême
			break

func _room_open(i: int) -> bool:
	## Tuile « intérieure » : franchissable et sans bâtiment bloquant/porte.
	if Defs.T[terrain[i]].cost <= 0.0:
		return false
	var b: Building = buildings.get(i)
	if b == null or b.blueprint:
		return true
	if b.def().get("door", false):
		return false   # les portes séparent les salles
	return not b.def().blocks

func room_at(v: Vector2i) -> Room:
	if room_map.is_empty() or not in_bounds(v):
		return null
	var rid: int = room_map[idx_of(v)]
	if rid <= 0 or not rooms.has(rid):
		return null
	var r: Room = rooms[rid]
	if Game.tick - r.cache_tick >= 600:
		r.refresh(self)
		r.cache_tick = Game.tick
	return r

func set_room_role(r: Room, role: String) -> void:
	if r == null or not Defs.ROOM_ROLES.has(role):
		return
	r.role = role
	room_roles[r.anchor] = role

func outdoor_beauty(v: Vector2i) -> float:
	## Beauté du paysage (O(1)) : compte pour le besoin Beauté d'un colon dehors.
	if not in_bounds(v):
		return 0.0
	match terrain[idx_of(v)]:
		Defs.RICH, Defs.SOIL:
			return 4.0
		Defs.WATER:
			return 3.0
		Defs.MARSH:
			return -2.0
		Defs.SAND:
			return -2.0
		Defs.GRAVEL:
			return -1.0
	return 0.0

# ------------------------------------------------------------- minage profond (vague 12)

func deep_at(v: Vector2i) -> Dictionary:
	return deep.get(idx_of(v), {})

func geyser_at(v: Vector2i) -> bool:
	return geysers.has(idx_of(v))

func deep_ore_weighted(rng: RandomNumberGenerator) -> String:
	## Minerai d'un nouveau filon, tiré selon Defs.DEEP_ORES.
	var total := 0
	for e in Defs.DEEP_ORES:
		total += int(e.weight)
	var roll := rng.randi_range(0, total - 1)
	for e in Defs.DEEP_ORES:
		roll -= int(e.weight)
		if roll < 0:
			return e.id
	return Defs.STEEL

func reveal_deep_near(center: Vector2i, radius: int) -> int:
	## Révèle les filons cachés autour d'un scanner géologique. Renvoie le
	## nombre de filons nouvellement révélés.
	var n := 0
	for tile_idx in deep:
		var d: Dictionary = deep[tile_idx]
		if d.get("revealed", false):
			continue
		if xy(tile_idx).distance_to(center) <= float(radius):
			d["revealed"] = true
			dirty[tile_idx] = true
			n += 1
	return n

func drain_near(center: Vector2i, radius: int, limit := 1) -> int:
	## Pompe à humidité : convertit jusqu'à `limit` tuiles d'eau/marais en
	## terre autour du centre. Renvoie le nombre de tuiles asséchées.
	var done := 0
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if done >= limit:
				return done
			var v := center + Vector2i(dx, dy)
			if not in_bounds(v):
				continue
			var t := t_at(v)
			if (t == Defs.WATER or t == Defs.MARSH) and building_at(v) == null:
				set_terrain(v, Defs.SOIL)
				done += 1
	return done

# ------------------------------------------------------------- désignations

func designate(type: String, v: Vector2i) -> void:
	if not designations.has(type):
		designations[type] = {}
	designations[type][idx_of(v)] = true
	dirty[idx_of(v)] = true
	desig_dirty = true

func undesignate(type: String, v: Vector2i) -> void:
	if designations.has(type) and designations[type].erase(idx_of(v)):
		dirty[idx_of(v)] = true
		desig_dirty = true

func is_designated(type: String, v: Vector2i) -> bool:
	return designations.has(type) and designations[type].has(idx_of(v))

func designation_count(type: String) -> int:
	return designations.get(type, {}).size()

func prune_orphan_designations() -> void:
	## Supprime les désignations dont la plante ou le bâtiment cible n'existe plus.
	for t in ["chop", "harvest"]:
		if designations.has(t):
			for tile_idx in designations[t].keys():
				if not plants.has(tile_idx):
					designations[t].erase(tile_idx)
					desig_dirty = true
	for t in ["mine", "deconstruct", "loot"]:
		if designations.has(t):
			for tile_idx in designations[t].keys():
				if not buildings.has(tile_idx):
					designations[t].erase(tile_idx)
					desig_dirty = true

# ------------------------------------------------------------- zones

func add_stock_zone(rect: Rect2i) -> void:
	stock_zones.append(rect)
	zones_dirty = true

func add_grow_zone(rect: Rect2i, plant: String) -> void:
	grow_zones.append({"rect": rect, "plant": plant})
	zones_dirty = true

func add_pen_zone(rect: Rect2i) -> void:
	pen_zones.append(rect)
	zones_dirty = true

func erase_zone_rect(cut: Rect2i) -> bool:
	## Supprime ou réduit toute zone (stock, culture, enclos) couverte par `cut`.
	if not cut.has_area():
		return false
	var changed := false
	var new_stock: Array[Rect2i] = []
	for r in stock_zones:
		if r.intersects(cut):
			changed = true
			for sr in _subtract_rect(r, cut):
				new_stock.append(sr)
		else:
			new_stock.append(r)
	stock_zones = new_stock

	var new_grow: Array[Dictionary] = []
	for z in grow_zones:
		var r: Rect2i = z.rect
		if r.intersects(cut):
			changed = true
			for sr in _subtract_rect(r, cut):
				new_grow.append({"rect": sr, "plant": z.plant})
		else:
			new_grow.append(z)
	grow_zones = new_grow

	var new_pen: Array[Rect2i] = []
	for r in pen_zones:
		if r.intersects(cut):
			changed = true
			for sr in _subtract_rect(r, cut):
				new_pen.append(sr)
		else:
			new_pen.append(r)
	pen_zones = new_pen

	if changed:
		zones_dirty = true
	return changed

func _subtract_rect(r: Rect2i, cut: Rect2i) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	var inter := r.intersection(cut)
	if not inter.has_area():
		out.append(r)
		return out
	# bande haute
	if inter.position.y > r.position.y:
		out.append(Rect2i(r.position.x, r.position.y, r.size.x, inter.position.y - r.position.y))
	# bande basse
	if inter.end.y < r.end.y:
		out.append(Rect2i(r.position.x, inter.end.y, r.size.x, r.end.y - inter.end.y))
	# bande gauche centrale
	if inter.position.x > r.position.x:
		out.append(Rect2i(r.position.x, inter.position.y, inter.position.x - r.position.x, inter.size.y))
	# bande droite centrale
	if inter.end.x < r.end.x:
		out.append(Rect2i(inter.end.x, inter.position.y, r.end.x - inter.end.x, inter.size.y))
	return out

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

func pawn_reservations(pawn_id: int) -> Array[String]:
	var out: Array[String] = []
	for key in reservations:
		if reservations[key] == pawn_id:
			out.append(key)
	return out

# ------------------------------------------------------------- recherche

const DIRS8: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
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
	if floor_at(v) in [Defs.FLOOR_WOOD, Defs.FLOOR_CARPET]:
		return true   # vague 11 : un sol bois/moquette nourrit le feu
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
		add_filth(v, Defs.FILTH_ASH, 8.0)   # vague 11 : cendres après le feu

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
	b.hp = int(float(b.hp) - dmg)
	dirty[idx_of(v)] = true
	if b.hp <= 0.0:
		if not b.natural:
			for item_id in b.def().get("cost", {}):
				add_item(v, item_id, int(b.def().cost[item_id] * 0.5))
			add_filth(v, Defs.FILTH_DIRT, 10.0)   # vague 11 : débris de démolition
		remove_building(v)
		return true
	return false
