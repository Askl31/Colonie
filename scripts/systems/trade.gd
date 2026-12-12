class_name TradeSystem
extends GameSystem
## Économie et commerce : argent de la colonie, caravanes marchandes, marchand
## orbital (extrait de game.gd).

var next_caravan_tick := -1
var orbital_drop_tick := -1     # pod de largage du marchand orbital

func reset() -> void:
	next_caravan_tick = -1
	orbital_drop_tick = -1

# ---------------------------------------------------------------- argent

func silver_count() -> int:
	## Trésorerie de la colonie (piles d'argent au sol/stock).
	return Game.world.total_item(Defs.SILVER)

func take_silver(amount: int) -> int:
	## Retire de l'argent des piles de la colonie ; renvoie le retrait effectif.
	return take_items_global(Defs.SILVER, amount)

func add_silver(amount: int) -> void:
	## Verse de l'argent près du camp (les manœuvres le rangeront).
	Game.world.add_item(Game.world.cam_start + Vector2i(Game.rng.randi_range(-2, 2),
		Game.rng.randi_range(-2, 2)), Defs.SILVER, amount)

func take_items_global(item_id: String, count: int) -> int:
	## Retire count unités d'un objet, en puisant dans toutes les piles.
	var left := count
	for idx in Game.world.items.keys():
		if left <= 0:
			break
		for s: ItemStack in Game.world.items[idx]:
			if s.id == item_id and s.n > 0:
				var got: int = Game.world.take_items(Game.world.xy(idx), item_id, left)
				left -= got
				if left <= 0:
					break
	return count - left

# ---------------------------------------------------------------- commerce

## Phases du tick : tick() = caravane marchande ; tick_orbital() = pod du marchand
## orbital (appelé après les quêtes, dans cet ordre).
func tick(t: int) -> void:
	if t >= next_caravan_tick:
		spawn_caravan()

func tick_orbital(t: int) -> void:
	if orbital_drop_tick > 0 and t >= orbital_drop_tick:
		orbital_drop_tick = -1
		_orbital_drop()

func spawn_caravan() -> void:
	## Une caravane marchande se met en route vers la colonie.
	if Game.world == null:
		return
	var faction := "merchants" if Game.rng.randf() < 0.5 else "tribe"
	var edge := Game.edge_spot(Game.rng)
	if edge == Vector2i(-1, -1):
		next_caravan_tick = Game.tick + Game.RETRY_DELAY_TICKS   # nouvel essai plus tard
		return
	var c := Caravan.new()
	c.id = Game.caravan_seq
	Game.caravan_seq += 1
	c.faction = faction
	c.pos = Vector2(edge.x + 0.5, edge.y + 0.5)
	c.spawn_edge = edge
	c.camp_tile = Game.world.cam_start + Vector2i(Game.rng.randi_range(-3, 4), Game.rng.randi_range(2, 5))
	c.gen_stock(Game.rng)
	c.despawned.connect(Game._on_caravan_despawned)
	Game.add_child(c)
	Game.caravans.append(c)
	next_caravan_tick = Game.tick + Game.rng.randi_range(8, 12) * Defs.TICKS_PER_DAY
	Game.toast_requested.emit("Une caravane de %s arrive !"
		% Defs.FACTIONS[faction].name)
	Game.stats_changed.emit()

func trading_caravan() -> Caravan:
	## La caravane actuellement en séance d'échange (la plus proche du camp).
	var best: Caravan = null
	var best_d := 1e9
	for c in Game.caravans:
		if not c.is_trading():
			continue
		var d: float = c.tile().distance_squared_to(Game.world.cam_start)
		if d < best_d:
			best_d = d
			best = c
	return best

func buy_from_caravan(c: Caravan, item_id: String, count: int) -> int:
	## Achète jusqu'à count unités : paye en argent, la marchandise tombe
	## près de la caravane (les manœuvres la rangent).
	if c == null or not c.is_trading():
		return 0
	var stack: ItemStack = c.stock_of(item_id)
	if stack == null:
		return 0
	var unit_price := c.price_of(item_id, stack.quality)
	var silver := silver_count()
	var affordable: int = int(minf(count, floor(silver / maxf(0.1, unit_price))))
	if affordable <= 0:
		return 0
	var got: int = c.take_from_stock(item_id, affordable)
	if got <= 0:
		return 0
	var cost := int(ceil(unit_price * got))
	take_silver(cost)
	Game.world.add_item(c.tile() + Vector2i(Game.rng.randi_range(-1, 1), Game.rng.randi_range(-1, 1)),
		item_id, got, stack.quality)
	Game.log_event("Achat : %d × %s (-%d argent)." % [got, Defs.ITEMS[item_id].name, cost], "trade")
	Game.stats_changed.emit()
	return got

func sell_to_caravan(c: Caravan, item_id: String, count: int) -> int:
	## Vend jusqu'à count unités du stock de la colonie à la caravane.
	if c == null or not c.is_trading():
		return 0
	var have := Game.world.total_item(item_id)
	var want: int = int(minf(count, have))
	if want <= 0:
		return 0
	var unit_price := c.sale_price(item_id, -1)
	# budget de la caravane
	want = int(minf(want, floor(c.silver / maxf(0.1, unit_price))))
	if want <= 0:
		return 0
	take_items_global(item_id, want)
	c.silver -= unit_price * want
	var gain := int(ceil(unit_price * want))
	add_silver(gain)
	Game.log_event("Vente : %d × %s (+%d argent)." % [want, Defs.ITEMS[item_id].name, gain], "trade")
	Game.stats_changed.emit()
	return want

func buy_animal_from_caravan(c: Caravan, index: int) -> Animal:
	## Achète un animal apprivoisé auprès de la caravane.
	if c == null or not c.is_trading() or index < 0 or index >= c.animals.size():
		return null
	var entry: Dictionary = c.animals[index]
	var price: int = maxi(10, roundi(float(entry.price) * Game.factions.price_mult(c.faction)))
	if silver_count() < price:
		return null
	take_silver(price)
	c.animals.remove_at(index)
	var spot := Game.world.free_adjacent(c.tile())
	if spot == Vector2i(-1, -1):
		spot = c.tile()
	var a := Game.spawn_animal(entry.def_id, spot, false)
	a.tamed = true
	a.aname = Defs.ANIMAL_NAMES[Game.rng_event.randi() % Defs.ANIMAL_NAMES.size()]
	a.product_cd = Game.tick + 100
	Game.toast_requested.emit("Acheté : %s (« %s ») !" % [a.def().name, a.aname])
	Game.log_event("Achat bétail : %s (« %s »)." % [a.def().name, a.aname], "animal")
	Game.stats_changed.emit()
	return a

# ---------------------------------------------------------------- marchand orbital

func call_orbital_trader() -> bool:
	## Appelle un largage orbital (recherche « balise orbitale », 100 argent).
	if Game.research == null or not Game.research.is_done("orbital_beacon"):
		return false
	if silver_count() < 100:
		return false
	if orbital_drop_tick > 0:
		return false
	take_silver(100)
	orbital_drop_tick = Game.tick + Defs.TICKS_PER_DAY
	Game.toast_requested.emit("Balise activée : un marchand orbital répond présent (livraison dans ~1 jour).")
	Game.stats_changed.emit()
	return true

func _orbital_drop() -> void:
	## Le pod de largage laisse des marchandises près du camp.
	var v := Game.world.cam_start + Vector2i(Game.rng.randi_range(-3, 3), Game.rng.randi_range(-3, 3))
	Game.world.add_item(v, Defs.SILVER, Game.rng.randi_range(120, 220))
	for e in [[Defs.STEEL, Game.rng.randi_range(30, 60)], [Defs.MED2, Game.rng.randi_range(4, 9)],
			[Defs.AMMO, Game.rng.randi_range(30, 60)]]:
		Game.world.add_item(v + Vector2i(Game.rng.randi_range(-1, 1), Game.rng.randi_range(-1, 1)), e[0], e[1])
	Game.factions.adjust("merchants", 3.0)
	Game.toast_requested.emit("Un pod orbital a livré sa marchandise près du camp !")
	Game.stats_changed.emit()
