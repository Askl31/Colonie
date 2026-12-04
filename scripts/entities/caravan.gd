class_name Caravan
extends Node2D
## Caravane commerciale : arrive d'un bord de la carte, s'installe près de la
## colonie (~2 jours, panneau d'échange via l'inspection), puis repart.
## Le stock dépend de la faction (colporteurs : acier/armes ; tribu : nourriture).

var id := 0
var faction := "merchants"
var pos := Vector2(0.5, 0.5)
var facing := 1
var dead := false
var state := "arrive"          # arrive | trade | leave
var trade_until := -1           # fin de la fenêtre d'échange
var stock: Array[ItemStack] = []  # marchandises
var animals: Array[Dictionary] = []    # Array[{def_id, price}] — bétail à vendre (vague 6)
var silver := 600.0             # budget d'achat de la caravane
var shirt := Color()
var spawn_edge := Vector2i.ZERO
var camp_tile := Vector2i.ZERO
var path := PackedVector2Array()
var path_i := 0
var wander_cd := 0

signal despawned(caravan)

func _ready() -> void:
	z_index = WorldView.z_for_pos_y(pos.y)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var fc: Color = Defs.FACTIONS[faction].c
	shirt = Color(fc.r, fc.g, fc.b, 1.0).lightened(0.1)

func tile() -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.y))

func gen_stock(rng: RandomNumberGenerator) -> void:
	## Marchandise selon la faction (le joueur vend, la caravane achète aussi).
	var lines: Array = []
	if faction == "merchants":
		lines = [
			[Defs.STEEL, rng.randi_range(40, 90), -1],
			[Defs.WOOD, rng.randi_range(80, 160), -1],
			[Defs.AMMO, rng.randi_range(40, 90), -1],
			[Defs.MED, rng.randi_range(8, 18), -1],
			[Defs.MED2, rng.randi_range(3, 8), -1],
			[Defs.MEAL, rng.randi_range(6, 14), -1],
			[Defs.WEAPONS[Defs.W_PISTOL].item, 1, rng.randi_range(0, 4)],
			[Defs.WEAPONS[Defs.W_RIFLE].item, 1, rng.randi_range(0, 3)],
			[Defs.BIONIC_PART, 1, -1],
			[Defs.APPAREL_VEST, rng.randi_range(1, 2), rng.randi_range(1, 3)],
			# vague 15 : armure fine & ceintures utilitaires en vente
			["item_armor_plate", 1, rng.randi_range(1, 4)],
			["item_armor_helmet", rng.randi_range(1, 2), rng.randi_range(1, 4)],
			["item_shield_belt", 1, -1],
			["item_jump_pack", 1, -1],
		]
		silver = 900.0
	else:
		lines = [
			[Defs.RICE, rng.randi_range(50, 110), -1],
			[Defs.BERRIES, rng.randi_range(30, 70), -1],
			[Defs.MED, rng.randi_range(10, 22), -1],
			[Defs.WOOD, rng.randi_range(60, 120), -1],
			[Defs.MEAT, rng.randi_range(20, 45), -1],
			[Defs.FINE_MEAL, rng.randi_range(3, 8), -1],
		]
		silver = 600.0
	for l in lines:
		if l[1] <= 0:
			continue
		var s := ItemStack.new()
		s.id = l[0]
		s.n = l[1]
		s.quality = l[2]
		stock.append(s)
	# bétail / animaux de compagnie (vague 6)
	animals.clear()
	var n_anim := rng.randi_range(2, 3)
	for i in n_anim:
		var aid: String = Defs.PURCHASABLE_ANIMALS[rng.randi() % Defs.PURCHASABLE_ANIMALS.size()]
		var base_p := 65 + int(Defs.ANIMALS[aid].hp * 1.1) + int(Defs.ANIMALS[aid].get("meat", 10) * 1.5)
		animals.append({"def_id": aid, "price": base_p})

func stock_of(item_id: String) -> ItemStack:
	for s in stock:
		if s.id == item_id and s.n > 0:
			return s
	return null

func take_from_stock(item_id: String, count: int) -> int:
	## Retire jusqu'à count unités du stock de la caravane.
	var got := 0
	for i in range(stock.size() - 1, -1, -1):
		var s: ItemStack = stock[i]
		if s.id != item_id:
			continue
		var take: int = int(minf(count - got, s.n))
		s.n -= take
		got += take
		if s.n <= 0:
			stock.remove_at(i)
		if got >= count:
			break
	return got

func price_of(item_id: String, quality: int) -> float:
	## Prix d'achat (colony → caravan) d'une unité du stock marchand.
	var value: float = Defs.ITEMS[item_id].get("value", 1.0)
	if quality > 0:
		value *= 1.0 + 0.12 * quality
	return value * 1.5 * Game.factions.price_mult(faction)

func sale_price(item_id: String, quality: int) -> float:
	## Prix de revente (caravan → colony) d'une unité au marchand.
	var value: float = Defs.ITEMS[item_id].get("value", 1.0)
	if quality > 0:
		value *= 1.0 + 0.12 * quality
	return value * 0.55 / Game.factions.price_mult(faction)

# ---------------------------------------------------------------- cycle

func tick() -> void:
	if dead:
		return
	var world := Game.world
	if state == "arrive":
		if path_i >= path.size():
			path = PathFinder.find_path(world, tile(), camp_tile)
			path_i = 1
			if path.is_empty():
				# coincé : renoncer et repartir
				state = "leave"
				return
		_move(0.055)
		if tile().distance_to(camp_tile) <= 2:
			state = "trade"
			trade_until = Game.tick + 2 * Defs.TICKS_PER_DAY
			Game.stats_changed.emit()
	elif state == "trade":
		# petit sinus, la caravane patiente
		if Game.tick >= trade_until:
			state = "leave"
			path = PackedVector2Array()
			path_i = 0
	elif state == "leave":
		if path_i >= path.size():
			path = PathFinder.find_path(world, tile(), spawn_edge)
			path_i = 1
			if path.is_empty():
				_despawn()
				return
		_move(0.062)
		if tile().distance_to(spawn_edge) < 2.0:
			_despawn()
	position = pos * Defs.TILE

func _move(speed: float) -> void:
	var budget := speed
	while budget > 0.0 and path_i < path.size():
		var target_v := Vector2(path[path_i].x + 0.5, path[path_i].y + 0.5)
		var to := target_v - pos
		var d := to.length()
		if d <= budget:
			pos = target_v
			budget -= d
			path_i += 1
		else:
			pos += to / d * budget
			facing = 1 if to.x > 0.01 else (-1 if to.x < -0.01 else facing)
			budget = 0.0

func _despawn() -> void:
	if dead:
		return
	dead = true
	despawned.emit(self)

func is_trading() -> bool:
	return state == "trade"

func serialize() -> Dictionary:
	var ser_stock := []
	for s in stock:
		ser_stock.append(s.serialize())
	return {"id": id, "faction": faction, "pos": [pos.x, pos.y], "state": state,
		"trade_until": trade_until, "stock": ser_stock, "animals": animals.duplicate(true),
		"silver": silver, "edge": spawn_edge, "camp": camp_tile}

static func deserialize(d: Dictionary) -> Caravan:
	var c := Caravan.new()
	c.id = d.get("id", 0)
	c.faction = d.get("faction", "merchants")
	c.pos = Vector2(d["pos"][0], d["pos"][1])
	c.state = d.get("state", "arrive")
	c.trade_until = d.get("trade_until", -1)
	for a in d.get("stock", []):
		c.stock.append(ItemStack.deserialize(a))
	for an in d.get("animals", []):
		c.animals.append(an.duplicate())
	c.silver = d.get("silver", 600.0)
	c.spawn_edge = d.get("edge", Vector2i.ZERO)
	c.camp_tile = d.get("camp", Vector2i.ZERO)
	return c

## Signature de rendu : la caravane n'a pas d'animation continue, elle ne
## redessine que si un élément lu par _draw change (perf rendu).
var _r_sel := false
var _r_trading := false
var _r_facing := 0
var _r_shirt := Color()

func _process(_d: float) -> void:
	position = pos * Defs.TILE
	z_index = WorldView.z_for_pos_y(pos.y)
	var sel: bool = Game.is_selected(self)
	var trading: bool = is_trading()
	if sel != _r_sel or trading != _r_trading or facing != _r_facing or shirt != _r_shirt:
		_r_sel = sel
		_r_trading = trading
		_r_facing = facing
		_r_shirt = shirt
		queue_redraw()

func _draw() -> void:
	draw_texture_rect(TexGen.shadow(), Rect2(-9.5, -1.5, 19.0, 9.5), false)
	if Game.is_selected(self):
		draw_arc(Vector2(0, -5), 12.0, 0, TAU, 32, Color(1.0, 0.82, 0.25, 0.9), 1.4)
	if is_trading():
		# bannière de commerce dorée
		draw_line(Vector2(7, -6), Vector2(7, -22), Color(0.72, 0.6, 0.34), 1.2)
		draw_rect(Rect2(7.5, -22, 9, 6), Color(0.95, 0.82, 0.35, 0.95))
	var body: Texture2D = TexGen.pawn(shirt, Color.from_hsv(0.07, 0.4, 0.6),
		Color(0.2, 0.16, 0.1), 1, false)
	draw_texture_rect(body, Rect2(-7.5, -14.0, 15.0, 20.0), false)
	# balle de marchandises portée sur le dos
	draw_set_transform(Vector2(-7.0 * facing, -9.0), 0.0, Vector2(facing, 1.0))
	draw_rect(Rect2(-3, -4, 8, 9), Color("#7a5c34"))
	draw_rect(Rect2(-3, -4, 8, 4), Color("#8f6c3e"))
	draw_line(Vector2(-3, -1), Vector2(5, -1), Color("#5c4426"), 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
