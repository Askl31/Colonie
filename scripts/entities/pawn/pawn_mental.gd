class_name PawnMental
extends RefCounted
## Crises mentales (pause, errance, agression, pyromanie...) et recherches de cibles associées.
## Module de Pawn : le code est déplacé tel quel depuis pawn.gd ; l'état reste sur le colon
## (référence `p`), qui garde des méthodes de délégation pour l'API publique.

var p: Pawn


func _init(pawn: Pawn) -> void:
	p = pawn


# ================================================================ CRISES MENTALES

func start_mental_break() -> void:
	## Le colon craque : la crise est choisie selon sa personnalité et la
	## gravité de son effondrement (mineure/majeure).
	var pool: Array = []
	var major := p.mood < p.break_threshold() - 10.0
	for brk_id in Defs.MENTAL_BREAKS:
		var d: Dictionary = Defs.MENTAL_BREAKS[brk_id]
		if d.severity == "major" and not major:
			continue
		var can: String = d.get("can", "")
		if not can.is_empty() and not p.traits.has(can):
			continue
		pool.append(brk_id)
	if pool.is_empty():
		pool = ["wander_sad"]
	p.break_id = pool[Game.rng_event.randi() % pool.size()]
	p.break_until = Game.tick + int(Defs.MENTAL_BREAKS[p.break_id].duration)
	p.break_target = null
	p.break_cd = 0
	p.cancel_job()
	p.state = Pawn.ST_BREAK
	p.path = PackedVector2Array()
	p.path_i = 0
	Game.spawn_float_text(p.pos * Defs.TILE + Vector2(0, -30),
		Defs.MENTAL_BREAKS[p.break_id].name, Color(1.0, 0.45, 0.35))

func _end_break() -> void:
	## La crise passe : séquelles éventuelles puis retour au cerveau.
	if p.break_id == "binge":
		p.add_thought("hangover", 1.0)
	p.break_id = ""
	p.break_until = -1
	p.break_target = null
	if not p.job.is_empty():
		p.cancel_job()  # un ordre de draft aurait pu s'immiscer pendant la crise
	p.path = PackedVector2Array()
	p.path_i = 0
	p.state = Pawn.ST_IDLE
	p.idle_since = Game.tick

func _break_step() -> void:
	## Comportement par crise : errance, repli, beuverie, furie, pyromanie,
	## rage sadique.
	if Game.tick >= p.break_until:
		_end_break()
		return
	match p.break_id:
		"wander_sad":
			if p.path_i >= p.path.size():
				if Game.tick >= p.break_cd:
					p.break_cd = Game.tick + 240
					p._wander(6.0)
			else:
				_break_move()
		"hide":
			pass  # reste prostré sur place
		"binge":
			if p.break_target == null:
				p.break_target = _nearest_building_tile({"fire": true})
				if p.break_target == null:
					if Game.tick >= p.break_cd:
						p.break_cd = Game.tick + 240
						p._wander(4.0)  # pas de feu : errance avinée
					return
			var ft: Vector2i = p.break_target
			if p.tile().distance_to(ft) > 1.5:
				if p.path_i >= p.path.size():
					p._start_path_to(ft, true)
				_break_move()
			# arrivé près du feu : il boit, bercé par les flammes
		"berserk":
			_break_attack(_nearest_pawn())
		"sadistic":
			_break_attack(_weakest_pawn())
		"pyromania":
			if p.break_target == null and Game.tick >= p.break_cd:
				var v0 := _nearest_flammable(24)
				if v0 == Vector2i(-1, -1):
					p.break_until = Game.tick  # plus rien à brûler : la crise s'éteint
					return
				p.break_target = v0
			if p.break_target != null:
				var v: Vector2i = p.break_target
				if p.tile().distance_to(v) <= 1.5:
					if Game.world.ignite(v, 3600):
						Game.spawn_float_text(Vector2(v.x + 0.5, v.y) * Defs.TILE,
							"FEU !", Color(1.0, 0.5, 0.2))
					p.break_target = null
					p.break_cd = Game.tick + 900
				else:
					if p.path_i >= p.path.size():
						p._start_path_to(v, true)
					_break_move()

func _break_move() -> void:
	## Pas de déplacement pendant la crise (n'achève pas de job en arrivant).
	if p.path_i >= p.path.size():
		return
	var budget := p.move_speed()
	while budget > 0.0:
		var target := p.tile_center(p.path[p.path_i])
		var to := target - p.pos
		var d := to.length()
		if d <= budget:
			p.pos = target
			budget -= d
			p.path_i += 1
			if p.path_i >= p.path.size():
				return
		else:
			p.pos += to / d * budget
			p.facing = 1 if to.x > 0.01 else (-1 if to.x < 0.01 else p.facing)
			budget = 0.0
	p.position = p.pos * Defs.TILE

func _break_attack(foe) -> void:
	## Frappe la cible en plein délire (fureur/sadisme).
	if foe == null or foe.dead:
		_end_break()  # plus personne à frapper
		return
	var dist: float = p.pos.distance_to(foe.pos)
	if dist <= 1.5:
		p.path = PackedVector2Array()
		p.path_i = 0
		p.break_cd -= 1
		p.facing = 1 if foe.pos.x > p.pos.x else -1
		if p.break_cd <= 0:
			p.break_cd = 40
			var dmg := 11.0 + p.skill_lv(Defs.SK_MELEE) * 1.2
			p._m_identity.gain_xp(Defs.SK_MELEE, 8.0)
			foe.take_damage(dmg, p, "", "blunt")   # vague 15 : crise, coups contondants
	else:
		var foe_tile := Vector2i(floori(foe.pos.x), floori(foe.pos.y))
		if p.path_i >= p.path.size() \
				or (p.path.size() > 0 and Vector2i(floori(p.path[p.path.size() - 1].x),
					floori(p.path[p.path.size() - 1].y)).distance_to(foe_tile) >= 4):
			p._start_path_to(foe_tile, true)
		_break_move()

func _nearest_pawn() -> Pawn:
	var best: Pawn = null
	var best_d := 1e9
	for pp in Game.pawns:
		if pp == p or pp.dead:
			continue
		var d: float = p.pos.distance_to(pp.pos)
		if d < best_d:
			best_d = d
			best = pp
	return best

func _weakest_pawn() -> Pawn:
	var best: Pawn = null
	var best_hp := 1e9
	for pp in Game.pawns:
		if pp == p or pp.dead:
			continue
		if pp.hp < best_hp:
			best_hp = pp.hp
			best = pp
	return best

func _nearest_building_tile(required: Dictionary) -> Vector2i:
	## La tuile du bâtiment remplissant les conditions, la plus proche.
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	# index de catégorie quand la recherche porte sur les sources de feu
	var scan: Dictionary = Game.world.bcat("fire") if required.size() == 1 \
			and required.has("fire") and required["fire"] == true else Game.world.buildings
	for idx in scan:
		var b: Building = Game.world.buildings.get(idx)
		if b == null or b.blueprint:
			continue
		var ok := true
		for k in required:
			if not b.def().get(k, false):
				ok = false
				break
		if not ok:
			continue
		var v := Game.world.xy(idx)
		var d: float = v.distance_squared_to(p.tile())
		if d < best_d:
			best_d = d
			best = v
	return best

func _nearest_flammable(radius: int) -> Vector2i:
	## Tuile inflammable la plus proche (plante non-herbe ou bâtiment de bois).
	var here := p.tile()
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for r in range(1, radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var v := here + Vector2i(dx, dy)
				if not Game.world.in_bounds(v) or not Game.world.walkable(v) \
						or Game.world.fires.has(Game.world.idx_of(v)):
					continue
				var flammable := false
				var pp: Plant = Game.world.plant_at(v)
				if pp != null and pp.def_id != Defs.P_GRASS:
					flammable = true
				var b: Building = Game.world.building_at(v)
				if b != null and not b.blueprint and b.def_id in [Defs.B_WALL_WOOD,
						Defs.B_DOOR, Defs.B_STOOL, Defs.B_TABLE]:
					flammable = true
				if flammable:
					var d: float = v.distance_squared_to(here)
					if d < best_d:
						best_d = d
						best = v
		if best != Vector2i(-1, -1):
			return best
	return best
