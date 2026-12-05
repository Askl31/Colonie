class_name Animal
extends Node2D
## Animal : errance, fuite, chasse — et depuis la vague 6 : faim et pâture,
## apprivoisement (nourrissage par le métier Animaux), dressage (obéissance,
## garde), production (lait/laine/œufs), reproduction (gestation → bébés),
## prédation (les carnivores affamés chassent le gibier, le bétail, parfois
## les colons — bêtes enragées), enclos (les bêtes apprivoisées y restent).
## Chaque animal possède son propre RNG (flux indépendant du reste de la sim).

const FOOD_RATE := 100.0 / (4.0 * Defs.TICKS_PER_DAY)   # rassasié → affamé en ~4 jours
const GRAZE_TILE := 0.35      # herbe consommée par bouchée
const GRAZE_FOOD := 9.0       # faim récupérée par bouchée
const HUNT_RANGE := 34.0      # rayon de chasse d'un prédateur
const GUARD_RANGE := 26.0     # rayon de garde d'un animal dressé
const NUZZLE_RANGE := 3.2     # portée du câlin

var id := 0
var def_id := "deer"
var aname := ""              # nom donné à l'animal apprivoisé
var pos := Vector2(0.5, 0.5)
var facing := 1
var hp := 50.0
var dead := false
var hunt_flag := false        # désigné pour chasse
var path := PackedVector2Array()
var path_i := 0
var wander_cd := 0
var flee_from = null
var flee_until := -1
var flash_until := -1

# --- vague 6 : faim, domestication, élevage, prédation
var rng := RandomNumberGenerator.new()  # RNG propre (ne décale pas le flux global)
var food := 100.0
var age_days := 999.0        # jours ; 999 = adulte d'emblée (faune sauvage)
var baby := false
var tamed := false
var tame_progress := 0.0     # 0..100
var tame_flag := false       # désigné pour apprivoisement (outil)
var slaughter_flag := false  # désigné pour abattage (bétail)
var train_flags: Dictionary[String, float] = {}   # action -> progrès 0..100 (dressage)
var master: Pawn = null      # colon de confiance (dressage/bond)
var pregnant_until := -1
var product_ready: Dictionary[String, int] = {}   # item_id -> n (prêt à collecter)
var product_cd := 0          # tick du prochain produit
var graze_cd := 0
var hunt_cd := 0
var attack_cd := 0
var nuzzle_cd := 0
var prey = null              # proie poursuivie (prédateur)
var manhunter := false       # bête enragée : attaque les colons
var _foe = null              # cible de garde (pillard/prédateur hostile)

signal died(animal)

func def() -> Dictionary:
	return Defs.ANIMALS[def_id]

func res_key() -> String:
	return "a%d" % id

func tile() -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.y))

func _ready() -> void:
	z_index = WorldView.z_for_pos_y(pos.y)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	hp = def().hp

func is_adult() -> bool:
	return not baby

func is_predator() -> bool:
	return def().get("predator", false)

func is_pet() -> bool:
	return def().get("pet", false)

func is_insect() -> bool:
	return def().get("insect", false)

func train_level(action: String) -> float:
	return float(train_flags.get(action, 0.0))

func trained(action: String) -> bool:
	return train_level(action) >= 100.0

func display_name() -> String:
	if aname.is_empty():
		return def().name
	return aname

func gain_train(action: String, amount: float) -> void:
	train_flags[action] = clampf(train_level(action) + amount, 0.0, 100.0)

func feed(nut: float) -> void:
	## Repas apporté par un colon (nut : 0..1) ou proie dévorée.
	food = minf(100.0, food + nut * 100.0)

# ---------------------------------------------------------------- dégâts & mort

func take_damage(dmg: float, by, _part := "", _dmg_type := "cut", _ap := 0.0) -> void:
	## Vague 15 : part/dmg_type/ap acceptés pour l'uniformité des appels
	## (les animaux ne portent pas d'armure fine).
	if dead:
		return
	hp -= dmg
	flash_until = Game.tick + 30
	# un animal blessé fuit son agresseur… sauf s'il est de taille à répliquer
	var fight_back: bool = (is_predator() or manhunter) and not tamed and by != null
	if not fight_back and by != null:
		flee_from = by
		flee_until = Game.tick + 900
	Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -12),
		"-%d" % roundi(dmg), Color(1.0, 0.45, 0.35))
	if fight_back and by != null and not by.dead:
		prey = by
	if hp <= 0:
		die()
		return

func die(by_slaughter := false) -> void:
	if dead:
		return
	dead = true
	hunt_flag = false
	tame_flag = false
	slaughter_flag = false
	# butin : viande + cuir (les bébés en donnent peu)
	var yield_scale := 0.4 if baby else 1.0
	Game.world.add_item(tile(), Defs.MEAT, maxi(1, int(round(def().meat * yield_scale))))
	var hide_amt: int = int(def().get("hide", 0))
	if hide_amt > 0:
		Game.world.add_item(tile(), Defs.LEATHER, maxi(1, int(round(hide_amt * yield_scale))))
	# le maître pleure son compagnon abattu volontairement
	if by_slaughter and is_instance_valid(master) and not master.dead:
		master.add_thought("butchered_friend", 2.0)
	_release()
	died.emit(self)

func _release() -> void:
	Game.world.unreserve("a%d" % id)

func release_to_wild() -> void:
	## Lâché : redevient sauvage (perte du dressage et du nom).
	tamed = false
	tame_progress = 0.0
	tame_flag = false
	slaughter_flag = false
	train_flags.clear()
	aname = ""
	master = null
	pregnant_until = -1
	product_ready.clear()
	manhunter = false
	prey = null

# ---------------------------------------------------------------- boucle

func tick() -> void:
	if dead:
		return
	# croissance des petits
	if baby:
		age_days += 1.0 / float(Defs.TICKS_PER_DAY)
		if age_days >= float(def().get("adult_days", 10)):
			baby = false
	# faim
	food = maxf(0.0, food - FOOD_RATE)
	if food <= 0.0:
		hp -= 0.003
		if hp <= 0.0:
			die()
			return
	# gestation : la mise bas arrive à terme
	if pregnant_until > 0 and Game.tick >= pregnant_until:
		_give_birth()
	# production périodique (lait/laine/œufs) — bétail adulte seulement
	if tamed and not baby and def().has("products"):
		_products_tick()
	# fuite
	if flee_until > Game.tick and is_instance_valid(flee_from) and not flee_from.dead and prey == null:
		_flee_step()
		return
	if is_instance_valid(prey):
		_hunt_step()
		return
	elif prey != null:
		prey = null
	if is_instance_valid(_foe):
		_guard_step()
		return
	elif _foe != null:
		_foe = null
	# affamé : chercher à manger (les insectes attaquent et pillent les stocks)
	if (food < 45.0 or is_insect()) and Game.tick >= hunt_cd:
		if is_insect() and _steal_food_step():
			return
		if is_predator() or manhunter:
			_pick_prey()
			if prey != null:
				return
		elif def().get("diet", "herb") != "carn":
			if _graze_step():
				return
	# apprivoisé dressé « garde » : traquer les hostiles de la colonie
	if tamed and trained("guard") and Game.tick >= hunt_cd:
		_pick_guard_target()
		if _foe != null:
			return
	# errance (contrainte : enclos du bétail, maître si obéissant)
	_wander_step()
	position = pos * Defs.TILE

func _move(speed: float) -> void:
	var budget := speed * (0.7 if baby else 1.0)
	while budget > 0.0 and path_i < path.size():
		var target := Vector2(path[path_i].x + 0.5, path[path_i].y + 0.5)
		var to := target - pos
		var d := to.length()
		if d <= budget:
			pos = target
			budget -= d
			path_i += 1
		else:
			pos += to / d * budget
			facing = 1 if to.x > 0.01 else (-1 if to.x < -0.01 else facing)
			budget = 0.0

# ---------------------------------------------------------------- fuite

func _flee_step() -> void:
	if not is_instance_valid(flee_from) or flee_from.dead:
		flee_until = -1
		flee_from = null
		return
	var world := Game.world
	var speed: float = def().speed
	var away: Vector2 = pos - flee_from.pos
	if away.length() < 5.0 and away.length() > 0.01:
		var dir: Vector2 = away.normalized()
		var target := tile() + Vector2i(roundi(dir.x * 6), roundi(dir.y * 6))
		target = target.clamp(Vector2i(2, 2), Vector2i(world.w - 3, world.h - 3))
		if not world.walkable(target):
			target = world.free_adjacent(target)
		if target != Vector2i(-1, -1) and Game.tick % 12 == 0 and (path_i >= path.size() or Game.tick % 24 == 0):
			path = PathFinder.find_path(world, tile(), target)
			path_i = 1
	else:
		flee_until = -1
	_move(speed)
	position = pos * Defs.TILE

# ---------------------------------------------------------------- pâture

func _graze_step() -> bool:
	## Un herbivore affamé broute l'herbe la plus proche. Renvoie true s'il
	## est occupé à paître (déplacement ou bouchée).
	if Game.tick < graze_cd:
		return false
	var world := Game.world
	var here := tile()
	# l'herbe sous les sabots ?
	var p: Plant = world.plant_at(here)
	if p != null and p.def_id == Defs.P_GRASS and p.growth > 0.25:
		_bite_grass(here, p)
		path = PackedVector2Array()
		path_i = 0
		return true
	# continuer le trajet en cours vers la touffe d'herbe
	if path_i < path.size():
		_move(def().speed)
		position = pos * Defs.TILE
		return true
	# sinon : la plus proche dans un rayon de 6 tuiles
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var v := here + Vector2i(dx, dy)
			if absi(dx) + absi(dy) > 8:
				continue
			if not world.in_bounds(v):
				continue
			var g: Plant = world.plant_at(v)
			if g != null and g.def_id == Defs.P_GRASS and g.growth > 0.25:
				var d: float = v.distance_squared_to(here)
				if d < best_d:
					best_d = d
					best = v
	if best == Vector2i(-1, -1):
		graze_cd = Game.tick + 2400   # plus d'herbe proche : réessayer plus tard
		return false
	if _start_path(best):
		_move(def().speed)
		position = pos * Defs.TILE
		return true
	graze_cd = Game.tick + 1200
	return false

func _bite_grass(v: Vector2i, p: Plant) -> void:
	p.growth -= GRAZE_TILE
	food = minf(100.0, food + GRAZE_FOOD)
	Game.world.dirty[Game.world.idx_of(v)] = true
	if p.growth <= 0.1:
		Game.world.remove_plant(v)
	graze_cd = Game.tick + 400   # rumine entre deux bouchées

# ---------------------------------------------------------------- chasse (prédateur)

func _pick_prey() -> void:
	## Prédateur affamé : proie la plus proche — gibier sauvage, puis bétail,
	## puis (enragé) les colons.
	hunt_cd = Game.tick + 240
	var prey_max: int = int(def().get("prey_max", 0))
	var candidates: Array = []
	for a in Game.animals:
		if a == self or a.dead:
			continue
		if a.def_id == def_id and not a.tamed:
			continue   # ne dévore pas ses congénères sauvages
		if prey_max > 0 and a.def().hp > prey_max:
			continue   # petit prédateur : gibier à sa taille
		candidates.append(a)
	var best = null
	var best_d := 1e9
	for a: Animal in candidates:
		if a.tile().distance_to(tile()) > HUNT_RANGE:
			continue
		var d: float = pos.distance_to(a.pos)
		if d < best_d:
			best_d = d
			best = a
	# bétail de la colonie (plus proche du camp que le gibier sauvage ?) :
	# un prédateur rôde autour du camp ; les poules paissent souvent près
	if best == null or (not manhunter and rng.randf() < 0.3):
		for a: Animal in Game.animals:
			if a == self or a.dead or not a.tamed:
				continue
			if a.tile().distance_to(tile()) > HUNT_RANGE:
				continue
			var d: float = pos.distance_to(a.pos)
			if d < best_d:
				best_d = d
				best = a
	# bête enragée : les colons sont au menu
	if best == null and manhunter:
		for p in Game.pawns:
			if p.dead:
				continue
			var d: float = pos.distance_to(p.pos)
			if d < best_d and d <= HUNT_RANGE:
				best_d = d
				best = p
	prey = best

func _hunt_step() -> void:
	## Poursuite et attaque de la proie.
	var target = prey
	if target == null or target.dead:
		prey = null
		path = PackedVector2Array()
		path_i = 0
		return
	var dist: float = pos.distance_to(target.pos)
	if dist <= 1.5:
		path = PackedVector2Array()
		path_i = 0
		attack_cd -= 1
		facing = 1 if target.pos.x > pos.x else -1
		if attack_cd <= 0:
			attack_cd = 55
			var dmg := 6.0
			if is_predator():
				dmg = float(def().get("dmg", 6.0))
			elif manhunter:
				dmg = 7.0
			target.take_damage(dmg, self, "", "bite")   # vague 15 : morsure perforante
			if target.dead:
				prey = null
				# le prédateur se repaît : la carcasse est amputée
				if target is Animal:
					var a: Animal = target
					food = 100.0
					var corpse_meat: int = int(a.def().meat * 0.5)
					if corpse_meat > 0:
						# la viande déjà déposée par die() : en retirer la part dévorée
						var _took: int = Game.world.take_items(a.tile(), Defs.MEAT, corpse_meat)
				else:
					food = 100.0
				hunt_cd = Game.tick + 1800   # repu : digère
		position = pos * Defs.TILE
		return
	# poursuite : re-path si le chemin est épuisé ou la proie a bougé
	var t_tile: Vector2i = target.tile()
	if path_i >= path.size() or _last_path_target.distance_to(t_tile) >= 4:
		if not _start_path(t_tile, true):
			if is_insect():
				_dig_toward(t_tile)
			else:
				prey = null   # proie inaccessible : abandon
			return
	_move(float(def().speed) * 1.1)
	position = pos * Defs.TILE

func _steal_food_step() -> bool:
	## Un insecte affamé prélève la nourriture stockée à proximité.
	var w := Game.world
	if w == null:
		return false
	for s: ItemStack in w.items_at(tile()):
		if s.n > 0 and Defs.is_food(s.id) and s.id != Defs.ROTTEN:
			w.take_items(tile(), s.id, 1)
			feed(0.25)
			hunt_cd = Game.tick + 600
			return true
	var best := Vector2i(-1, -1)
	var best_d := 100.0
	for idx in w.items:
		var v := w.xy(idx)
		var d: float = v.distance_to(tile())
		if d > 10.0 or d >= best_d:
			continue
		for s: ItemStack in w.items[idx]:
			if s.n > 0 and Defs.is_food(s.id) and s.id != Defs.ROTTEN:
				best_d = d
				best = v
				break
	if best != Vector2i(-1, -1) and _start_path(best):
		_move(float(def().speed))
		position = pos * Defs.TILE
		return true
	return false

func _dig_toward(t_tile: Vector2i) -> void:
	## Les insectes creusent roches et murs qui bloquent leur passage.
	var w := Game.world
	var here := tile()
	var dir := Vector2(t_tile - here).normalized()
	var probe := here + Vector2i(roundi(dir.x), roundi(dir.y))
	var b: Building = w.building_at(probe)
	if b != null and not b.blueprint and b.def().blocks:
		if attack_cd <= 0:
			attack_cd = 45
			w.damage_building(probe, float(def().get("dmg", 7.0)) * 2.5)
		else:
			attack_cd -= 1
	else:
		prey = null

var _last_path_target := Vector2i(-99, -99)

func _start_path(dest: Vector2i, adjacent := false) -> bool:
	path = PathFinder.find_path(Game.world, tile(), dest, adjacent)
	path_i = 1
	_last_path_target = dest
	return path.size() > 0

# ---------------------------------------------------------------- garde (dressé)

func _pick_guard_target() -> void:
	## Animal de garde : le hostile le plus proche de la colonie dans son
	## rayon d'intervention (pillards, prédateurs enragés).
	hunt_cd = Game.tick + 90
	var camp := Game.world.cam_start
	var best = null
	var best_d := 1e9
	var mine := tile()
	if mine.distance_to(camp) > GUARD_RANGE * 1.5:
		return   # trop loin du camp : ne part pas guerroyer
	for r in Game.raiders:
		if r.dead or r.fleeing or r.surrendered or r.prisoner or r.friendly:
			continue
		var d: float = r.tile().distance_to(camp)
		if d > GUARD_RANGE:
			continue
		var dd: float = pos.distance_to(r.pos)
		if dd < best_d:
			best_d = dd
			best = r
	if best == null:
		for a in Game.animals:
			if a == self or a.dead or (not a.manhunter and not a.is_insect()):
				continue
			if a.tile().distance_to(camp) > GUARD_RANGE:
				continue
			var dd: float = pos.distance_to(a.pos)
			if dd < best_d:
				best_d = dd
				best = a
	_foe = best

func _guard_step() -> void:
	## Fond sur l'intrus signalé.
	var target = _foe
	if not is_instance_valid(target) or target.dead:
		_foe = null
		return
	var dist: float = pos.distance_to(target.pos)
	if dist <= 1.5:
		path = PackedVector2Array()
		path_i = 0
		attack_cd -= 1
		facing = 1 if target.pos.x > pos.x else -1
		if attack_cd <= 0:
			attack_cd = 50
			target.take_damage(float(def().get("dmg", 5.0)) * (0.5 if baby else 1.0), self, "", "bite")
			if target.dead:
				_foe = null
				hunt_cd = Game.tick + 600
		position = pos * Defs.TILE
		return
	var t_tile: Vector2i = target.tile()
	if path_i >= path.size() or _last_path_target.distance_to(t_tile) >= 4:
		if not _start_path(t_tile, true):
			_foe = null
			return
	_move(def().speed)
	position = pos * Defs.TILE

# ---------------------------------------------------------------- reproduction

func _give_birth() -> void:
	## Mise bas : une portée de petits déjà apprivoisés (comme leur mère).
	var litter: int = int(def().get("breed", {}).get("litter", 1))
	pregnant_until = -1
	for i in litter:
		var baby_a := Game.spawn_animal(def_id, tile(), true)
		if baby_a == null:
			break
		baby_a.tamed = true
		baby_a.master = master
		baby_a.food = 90.0
	Game.toast_requested.emit("Naissance à la colonie : %d %s !"
		% [litter, def().name.to_lower()])
	for p in Game.pawns:
		if not p.dead and p.pos.distance_to(pos) < 40.0:
			p.add_thought("newborn_animal", 1.0)
			break
	Game.stats_changed.emit()

# ---------------------------------------------------------------- production

func _products_tick() -> void:
	## Le lait, la laine et les œufs s'accumulent tant que personne ne les
	## collecte (jusqu'à deux cycles d'avance).
	var products: Dictionary = def().products
	for item_id in products:
		var n: int = int(products[item_id].n)
		if Game.tick >= product_cd and int(product_ready.get(item_id, 0)) < n * 2:
			product_ready[item_id] = int(product_ready.get(item_id, 0)) + n
			product_cd = Game.tick + int(float(products[item_id].every_days) * Defs.TICKS_PER_DAY)

# ---------------------------------------------------------------- errance

func _wander_step() -> void:
	## Errance : libre pour un sauvage ; le bétail reste dans les enclos,
	## suit son maître s'il est dressé à l'obéissance.
	if path_i < path.size():
		_move(def().speed)
		return
	if Game.tick < wander_cd:
		return
	var world := Game.world
	wander_cd = Game.tick + rng.randi_range(600, 3000)
	var here := tile()
	# bétail : rester dans l'enclos (ou y retourner), près du maître sinon
	if tamed:
		var pen := _pen_at(here)
		if pen.size.x > 0:
			var v := Vector2i(rng.randi_range(pen.position.x, pen.position.x + pen.size.x - 1),
				rng.randi_range(pen.position.y, pen.position.y + pen.size.y - 1))
			if world.walkable(v):
				_start_path(v)
				return
		elif not world.pen_zones.is_empty():
			# dehors : rentrer au bercail
			var pen_target := _nearest_pen_center()
			if pen_target != Vector2i(-1, -1) and here.distance_to(pen_target) > 2:
				_start_path(pen_target)
				return
		if is_instance_valid(master) and not master.dead and master in Game.pawns and trained("obey"):
			# obéissant : ne s'éloigne pas de son maître
			var md: float = here.distance_to(master.tile())
			if md > 8.0:
				_start_path(master.tile())
				return
			var v := master.tile() + Vector2i(rng.randi_range(-4, 4), rng.randi_range(-4, 4))
			if world.walkable(v):
				_start_path(v)
				return
	# errance standard
	var wander_target := here + Vector2i(rng.randi_range(-5, 5), rng.randi_range(-5, 5))
	if world.walkable(wander_target):
		_start_path(wander_target)

func _pen_at(v: Vector2i) -> Rect2i:
	## L'enclos contenant cette tuile (Rect2i vide si aucun).
	for r: Rect2i in Game.world.pen_zones:
		if r.has_point(v):
			return r
	return Rect2i()
func _nearest_pen_center() -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for r: Rect2i in Game.world.pen_zones:
		var c: Vector2i = r.position + Vector2i(floori(float(r.size.x) / 2.0), floori(float(r.size.y) / 2.0))
		var d: float = c.distance_squared_to(tile())
		if d < best_d:
			best_d = d
			best = c
	return best

# ---------------------------------------------------------------- câlin (pet)

func try_nuzzle() -> bool:
	## Un animal de compagnie près d'un colon lui remonte le moral de temps
	## en temps. Renvoie true si un câlin vient d'être donné.
	if not is_pet() or not tamed or Game.tick < nuzzle_cd:
		return false
	nuzzle_cd = Game.tick + 4000
	for p in Game.pawns:
		if p.dead:
			continue
		if pos.distance_to(p.pos) <= NUZZLE_RANGE and rng.randf() < 0.5:
			p.add_thought("nuzzled", 0.8)
			Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -14), "♥",
				Color(1.0, 0.55, 0.75))
			return true
	return false

# ---------------------------------------------------------------- rendu

## Signature de rendu : l'animal n'a aucune animation continue, il ne
## redessine que si un élément lu par _draw change (perf rendu).
var _r_sel := false
var _r_facing := 0
var _r_def := ""
var _r_baby := false
var _r_tamed := false
var _r_hunt := false
var _r_tame := false
var _r_slaughter := false
var _r_manh := false
var _r_hp := -1
var _r_food := -1

func _process(_d: float) -> void:
	z_index = WorldView.z_for_pos_y(pos.y)
	# flash rouge (propriété CanvasItem : aucun redraw requis)
	modulate = Color(2.2, 0.55, 0.55) if Game.tick < flash_until else Color.WHITE
	var sel: bool = Game.is_selected(self)
	if sel != _r_sel or facing != _r_facing or def_id != _r_def or baby != _r_baby \
			or tamed != _r_tamed or hunt_flag != _r_hunt or tame_flag != _r_tame \
			or slaughter_flag != _r_slaughter or manhunter != _r_manh \
			or roundi(hp) != _r_hp or roundi(food * 0.2) != _r_food:
		_r_sel = sel
		_r_facing = facing
		_r_def = def_id
		_r_baby = baby
		_r_tamed = tamed
		_r_hunt = hunt_flag
		_r_tame = tame_flag
		_r_slaughter = slaughter_flag
		_r_manh = manhunter
		_r_hp = roundi(hp)
		_r_food = roundi(food * 0.2)
		queue_redraw()

func _draw() -> void:
	var is_deer := def_id == "deer"
	var big: bool = float(def().hp) >= 90.0
	var w := (22.0 if is_deer else 13.5) if def_id in ["deer", "rabbit"] else (24.0 if big else 17.0)
	var h := (18.5 if is_deer else 12.2) if def_id in ["deer", "rabbit"] else (19.0 if big else 13.5)
	var sc := 0.55 if baby else 1.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(sc, sc))
	draw_texture_rect(TexGen.shadow(), Rect2(-w * 0.45, -2.5, w * 0.9, 8.0), false)
	# anneaux : chasse (rouge), sélection (or), apprivoisé (bleu acier)
	var sel: bool = Game.is_selected(self)
	if tamed and not sel:
		draw_arc(Vector2(0, -5), (10.0 if is_deer else 7.2) / sc, 0, TAU, 24,
			Color(0.42, 0.66, 0.92, 0.75), 1.1)
	if hunt_flag or sel:
		var col := Color(1.0, 0.30, 0.28, 0.92) if hunt_flag else Color(1.0, 0.86, 0.28, 0.92)
		draw_arc(Vector2(0, -5), (10.0 if is_deer else 7.5) / sc, 0, TAU, 32, col, 1.3)
	# bête enragée : liseré menaçant
	if manhunter:
		draw_arc(Vector2(0, -5), (12.0 if big else 9.5) / sc, 0, TAU, 24,
			Color(0.95, 0.25, 0.20, 0.9), 1.4)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(facing * sc, sc))
	var t: Texture2D = TexGen.animal(def_id)
	draw_texture_rect(t, Rect2(-w * 0.5, -h + 3.0, w, h), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if hunt_flag:
		draw_texture_rect(TexGen.ui_icon("hunt"), Rect2(-5, -h - 7, 10, 10), false)
	elif tame_flag and not tamed:
		draw_texture_rect(TexGen.ui_icon("tame"), Rect2(-5, -h - 7, 10, 10), false)
	elif slaughter_flag:
		draw_texture_rect(TexGen.ui_icon("slaughter"), Rect2(-5, -h - 7, 10, 10), false)
	# barre de vie
	if hp < def().hp:
		var frac := clampf(hp / float(def().hp), 0.0, 1.0)
		draw_rect(Rect2(-8, -h - 1, 16, 3), Color(0.06, 0.05, 0.04, 0.88))
		draw_rect(Rect2(-7.5, -h - 0.5, 15.0 * frac, 2.0), Color(0.92, 0.36, 0.28))
	# faim du bétail
	if tamed:
		var ffrac := clampf(food / 100.0, 0.0, 1.0)
		draw_rect(Rect2(-8, -h - 4.5, 16, 3), Color(0.06, 0.05, 0.04, 0.88))
		draw_rect(Rect2(-7.5, -h - 4.0, 15.0 * ffrac, 2.0),
			Color(0.45, 0.72, 0.92) if ffrac > 0.3 else Color(0.92, 0.5, 0.24))
