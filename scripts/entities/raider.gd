class_name Raider
extends Node2D
## Pillard : approche la colonie, attaque les colons (ou perce les murs),
## fuit quand il est trop blessé — ou se rend. Capturé, il devient prisonnier
## (faim, capture, recrutement, libération).

var id := 0
var pname := "Pillard"
var pos := Vector2(0.5, 0.5)
var facing := 1
var hp := 55.0
var dead := false
var shirt := Color()
var skin := Color()
var hair := Color()
var hair_style := 0
var look: Dictionary = {}   # apparence fine (PawnArt), tirée à la demande depuis l'id

var target = null
var breach_tile := Vector2i(-1, -1)
var path := PackedVector2Array()
var path_i := 0
var attack_cd := 0
var retarget_cd := 0
var path_target := Vector2i(-1, -1)
var fleeing := false
var flash_until := -1
var spawn_edge := Vector2i.ZERO
var faction := "pirates"   # faction d'origine (raids attribués)
var friendly := false      # renfort allié : combat pour la colonie
var leave_at := -1         # départ automatique des renforts alliés

# vague 7 : rôles de raid & mécanoïdes
var role := "melee"        # melee | snipers | sappers | siege
var weapon := ""           # id Defs.WEAPONS si tireur ou lancier
var explosives := 0        # charges de sapeur
var mech := false          # mécanoïde (insensible à la peur/reddition)
var mech_type := ""        # scyther | lancer
var siege_until := -1      # fin du bombardement avant l'assaut
var mortar_cd := 0
var shoot_cd := 0

# reddition / captivité
var surrendered := false       # mains sur la tête, ne se bat plus
var surrender_at := -1         # tick de reddition (fuit s'il n'est pas capturé)
var prisoner := false          # capturé et installé dans un lit de prison
var carried_by: Pawn = null    # porté par un colon jusqu'à sa cellule
var bed_tile := Vector2i(-1, -1)
var food := 100.0              # faim du prisonnier (100 = rassasié)
var feedings := 0              # repas reçus en captivité (bonus de recrutement)
var recruit_until := -1        # délai entre deux tentatives de recrutement

signal died(raider)

func _ready() -> void:
	z_index = WorldView.z_for_pos_y(pos.y)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if mech and Defs.MECHANOIDS.has(mech_type):
		var md: Dictionary = Defs.MECHANOIDS[mech_type]
		hp = md.hp
		pname = md.name
		if not md.weapon.is_empty():
			weapon = md.weapon
	else:
		hp = Defs.RAIDER.hp
	if friendly:
		# renfort allié : uniforme bleu
		shirt = Color.from_hsv(0.6, 0.52, 0.45)
	else:
		shirt = Color.from_hsv(randf_range(0.0, 0.08), 0.6, 0.4)
	var lr := RandomNumberGenerator.new()
	lr.seed = hash("raider_colors_%d" % id)
	skin = PawnArt.random_skin(lr)
	hair = PawnArt.random_hair(lr)
	hair_style = PawnArt.random_hair_style(lr, PawnArt.seeded_gender(id, "ally" if friendly else "raider"))

func tile() -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.y))

func max_hp() -> float:
	if mech and Defs.MECHANOIDS.has(mech_type):
		return float(Defs.MECHANOIDS[mech_type].hp)
	return float(Defs.RAIDER.hp)

func take_damage(dmg: float, _by = null, _part := "", _dmg_type := "cut", _ap := 0.0) -> void:
	## Vague 15 : part/dmg_type/ap acceptés pour l'uniformité des appels
	## (les pillards ne portent pas d'armure fine).
	if dead:
		return
	hp -= dmg
	flash_until = Game.tick + 30
	Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -18), "-%d" % roundi(dmg),
			Color(1.0, 0.45, 0.35))
	if hp <= 0.0:
		die()
		return
	if friendly or mech:
		return  # renforts et mécanoïdes tiennent bon jusqu'à destruction
	if hp < max_hp() * Defs.RAIDER.surrender_hp:
		# gravement blessé : reddition possible, sinon fuite
		if not surrendered and not prisoner \
				and Game.rng_event.randf() < Defs.RAIDER.surrender_chance:
			surrender()
		else:
			fleeing = true
			path = PackedVector2Array()
			path_i = 0

func surrender() -> void:
	## Jette l'éponge : s'immobilise, capturable.
	surrendered = true
	surrender_at = Game.tick
	fleeing = false
	target = null
	path = PackedVector2Array()
	path_i = 0
	Game.stats_changed.emit()

func die(drop_loot := true) -> void:
	if dead:
		return
	dead = true
	if drop_loot and not friendly:
		if mech and Defs.MECHANOIDS.has(mech_type):
			Game.world.add_item(tile(), Defs.STEEL, int(Defs.MECHANOIDS[mech_type].steel))
		else:
			# butin
			if Game.rng.randf() < 0.5:
				Game.world.add_item(tile(), Defs.STEEL, Game.rng.randi_range(
						Defs.RAIDER.loot_steel[0], Defs.RAIDER.loot_steel[1]))
			# laisse parfois une arme au sol (ou sa propre arme si tireur)
			if not weapon.is_empty() and Defs.WEAPONS.has(weapon):
				Game.world.add_item(tile(), Defs.WEAPONS[weapon].item, 1,
					Game.rng_event.randi_range(0, 3))
			elif Game.rng_event.randf() < Defs.RAIDER.weapon_loot_chance:
				var w_id: String = Defs.RAIDER_WEAPON_LOOT[Game.rng_event.randi() % Defs.RAIDER_WEAPON_LOOT.size()]
				var item_id: String = Defs.WEAPONS[w_id].item
				var quality: int = Game.rng_event.randi_range(0, 4)
				Game.world.add_item(tile(), item_id, 1, quality)
				if Defs.WEAPONS[w_id].get("ammo", "") == Defs.AMMO:
					Game.world.add_item(tile(), Defs.AMMO, Game.rng_event.randi_range(5, 15))
	Game.world.unreserve("r%d" % id)
	died.emit(self)

func tick() -> void:
	if dead:
		return
	if carried_by != null:
		# porté par un colon : le corps suit le porteur
		if carried_by.dead or carried_by.job.get("kind", "") != "capture":
			carried_by = null
		else:
			pos = carried_by.pos
			position = pos * Defs.TILE
			return
	if surrendered and not prisoner:
		# immobile, mains sur la tête ; s'échappe si personne ne le capture
		if Game.tick - surrender_at > Defs.RAIDER.surrender_flee_ticks:
			surrendered = false
			fleeing = true
			path = PackedVector2Array()
			path_i = 0
		position = pos * Defs.TILE
		return
	if prisoner:
		_tick_prisoner()
		position = pos * Defs.TILE
		return
	var world := Game.world
	var speed: float = Defs.MECHANOIDS[mech_type].speed if (mech and Defs.MECHANOIDS.has(mech_type)) else Defs.RAIDER.speed
	if fleeing:
		# fuite vers le bord de la carte
		if path_i >= path.size():
			var edge := spawn_edge
			path = PathFinder.find_path(world, tile(), edge)
			path_i = 1
			if path.is_empty():
				# coincé : disparaît en fondu
				_despawn()
				return
		_move(speed * 1.25)
		if tile().distance_to(spawn_edge) < 2.0:
			_despawn()
		return
	# renforts alliés : leur mandat expire
	if friendly and leave_at > 0 and Game.tick >= leave_at and not fleeing:
		fleeing = true
		path = PackedVector2Array()
		path_i = 0
	# ré-ciblage périodique : colon vivant le plus proche
	if retarget_cd <= Game.tick or target == null or target.dead:
		retarget_cd = Game.tick + 90
		var best = null
		var best_d := 1e9
		if friendly:
			# un renfort traque les pillards hostiles (les fuyards en dernier)
			for r in Game.raiders:
				if r.dead or r.friendly or r.prisoner or r.surrendered or r.fleeing:
					continue
				var d: float = r.tile().distance_to(tile())
				if d < best_d:
					best_d = d
					best = r
			if best == null:
				for r in Game.raiders:
					if r.dead or r.friendly or r.prisoner or r.surrendered or not r.fleeing:
						continue
					var d: float = r.tile().distance_to(tile())
					if d < best_d:
						best_d = d
						best = r
			if best == null and not fleeing:
				# plus rien à combattre : rentre
				fleeing = true
		else:
			for p in Game.pawns:
				if p.dead:
					continue
				var d: float = p.tile().distance_to(tile())
				if d < best_d:
					best_d = d
					best = p
			for a in Game.allies:
				if a.dead:
					continue
				var d: float = a.tile().distance_to(tile())
				if d < best_d:
					best_d = d
					best = a
		target = best
		path = PackedVector2Array()
		path_i = 0
	if target != null:
		# siège au mortier : pilonne la base à distance avant l'assaut final
		if role == "siege" and siege_until > Game.tick and not friendly:
			if Game.tick >= mortar_cd:
				mortar_cd = Game.tick + 650
				var impact := world.cam_start + Vector2i(
					Game.rng_event.randi_range(-6, 6),
					Game.rng_event.randi_range(-6, 6))
				impact = impact.clamp(Vector2i(3, 3), Vector2i(world.w - 4, world.h - 4))
				Game.spawn_tracer(pos * Defs.TILE, (Vector2(impact) + Vector2(0.5, 0.5)) * Defs.TILE,
					Color(1.0, 0.55, 0.25))
				Combat.explode(impact, 2.4, 22.0, self)
			# riposte à distance si un colon approche du campement de siège
			if not weapon.is_empty() and Defs.WEAPONS.has(weapon):
				var swd: Dictionary = Defs.WEAPONS[weapon]
				var sdist: float = pos.distance_to(target.pos)
				if sdist <= swd.range and Combat.has_los(world, tile(), target.tile()):
					facing = 1 if target.pos.x > pos.x else -1
					shoot_cd -= 1
					if shoot_cd <= 0:
						shoot_cd = swd.cd
						Combat.shoot_entity(self, target, weapon, Game.rng_event, -1, 7, false)
			return
		var dist: float = pos.distance_to(target.pos)
		# arme à distance (tireurs d'élite, lanciers mécanoïdes)
		if not weapon.is_empty() and Defs.WEAPONS.has(weapon):
			var wd: Dictionary = Defs.WEAPONS[weapon]
			if dist <= wd.range and Combat.has_los(world, tile(), target.tile()):
				path = PackedVector2Array()
				path_i = 0
				facing = 1 if target.pos.x > pos.x else -1
				shoot_cd -= 1
				if shoot_cd <= 0:
					shoot_cd = wd.cd
					Combat.shoot_entity(self, target, weapon, Game.rng_event, -1, 7, false)
				return
		# sapeur avec explosifs : cible les murs/portes pour ouvrir une brèche
		if role == "sappers" and explosives > 0 and not friendly:
			var blk := _nearest_blocking(world)
			if blk != Vector2i(-1, -1) and blk.distance_to(tile()) <= 18.0:
				breach_tile = blk
				_breach(world)
				return
		if dist <= 1.5:
			# attaque au corps à corps
			path = PackedVector2Array()
			path_i = 0
			attack_cd -= 1
			facing = 1 if target.pos.x > pos.x else -1
			if attack_cd <= 0:
				attack_cd = Defs.MECHANOIDS[mech_type].cd if (mech and Defs.MECHANOIDS.has(mech_type)) else Defs.RAIDER.cd
				var mdmg: float = Defs.MECHANOIDS[mech_type].dmg if (mech and Defs.MECHANOIDS.has(mech_type)) else Defs.RAIDER.dmg
				target.take_damage(mdmg, self, "", "blunt")   # vague 15 : mêlée contondante
				return
		# poursuite : re-path uniquement si le chemin est épuisé ou la cible a bougé
		var t_tile: Vector2i = target.tile()
		if path_i >= path.size() or path_target.distance_to(t_tile) >= 4:
			var new_path := PathFinder.find_path(world, tile(), t_tile, true)
			path_target = t_tile
			if new_path.is_empty():
				# bloqué : percer un mur
				_breach(world)
				return
			path = new_path
			path_i = 1
		_move(speed)
	else:
		# plus de cible : errer brièvement puis partir (les alliés rentrent)
		if not friendly:
			_breach(world)

func _tick_prisoner() -> void:
	## Captivité : faim, famine, évasion désespérée si affamé.
	food = maxf(0.0, food - 100.0 / (2.0 * Defs.TICKS_PER_DAY))
	if food < 15.0 and Game.tick % 600 == 0 and Game.rng_event.randf() < 0.08:
		prisoner = false
		bed_tile = Vector2i(-1, -1)
		fleeing = true
		path = PackedVector2Array()
		path_i = 0
		Game.toast_requested.emit("Un prisonnier affamé s'est évadé !")
		Game.stats_changed.emit()
		return
	if food <= 0.0:
		hp -= 0.004
		if hp <= 0.0:
			die(false)
			return
		if hp < 15.0:
			# évasion désespérée
			prisoner = false
			bed_tile = Vector2i(-1, -1)
			fleeing = true
			path = PackedVector2Array()
			path_i = 0
			Game.stats_changed.emit()
	# reste sagement dans sa cellule (au lit)
	if bed_tile != Vector2i(-1, -1) and pos != Vector2(bed_tile.x + 0.5, bed_tile.y + 0.5):
		pos = Vector2(bed_tile.x + 0.5, bed_tile.y + 0.5)

func feed(nut: float) -> void:
	## Repas apporté par un colon (nut : 0..1 de valeur nutritionnelle).
	food = minf(100.0, food + nut * 100.0)
	feedings += 1

func _breach(world: GWorld) -> void:
	## Attaque le bâtiment bloquant le plus proche (murs, portes).
	if breach_tile == Vector2i(-1, -1) or world.building_at(breach_tile) == null:
		breach_tile = _nearest_blocking(world)
	if breach_tile == Vector2i(-1, -1):
		# rien à percer : attendre
		return
	var dist: float = pos.distance_to(Vector2(breach_tile.x + 0.5, breach_tile.y + 0.5))
	if dist <= 1.5:
		attack_cd -= 1
		if attack_cd <= 0:
			if role == "sappers" and explosives > 0:
				# charge explosive de sapeur : détruit mur/porte et endommage autour
				explosives -= 1
				attack_cd = 90
				var bt := breach_tile
				breach_tile = Vector2i(-1, -1)
				path = PackedVector2Array()
				path_i = 0
				world.damage_building(bt, 180.0)
				Combat.explode(bt, 2.0, 50.0, self)
				return
			attack_cd = Defs.RAIDER.cd
			if world.damage_building(breach_tile, Defs.RAIDER.dmg * 2.0):
				breach_tile = Vector2i(-1, -1)
				path = PackedVector2Array()
				path_i = 0
	else:
		if path_i >= path.size():
			path = PathFinder.find_path(world, tile(), breach_tile, true)
			path_i = 1
		_move(Defs.RAIDER.speed)

func _nearest_blocking(world: GWorld) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for idx in world.bcat("block"):
		var b: Building = world.buildings.get(idx)
		if b == null or b.blueprint or b.natural or not b.def().blocks:
			continue
		var v := world.xy(idx)
		var d: float = v.distance_squared_to(tile())
		if d < best_d:
			best_d = d
			best = v
	return best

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
	# vague 13 : un pillard hostile qui marche sur un piège IED le déclenche
	# (les renforts alliés et les captifs ne sont pas concernés)
	if not dead and not friendly and not prisoner and not surrendered and not fleeing:
		DefenseSystem.trigger_trap(tile())

func _despawn() -> void:
	dead = true
	Game.world.unreserve("r%d" % id)
	died.emit(self)

func res_key() -> String:
	return "r%d" % id

## Signature de rendu : le pillard ne redessine en continu que lorsqu'une
## animation tourne (bob de marche, swing de mêlée, sélection) ; sinon
## seulement si un élément lu par _draw change (perf rendu).
var _r_facing := 0
var _r_sel := false
var _r_prisoner := false
var _r_surrendered := false
var _r_fleeing := false
var _r_friendly := false
var _r_mech := false
var _r_mech_type := ""
var _r_weapon := ""
var _r_role := ""
var _r_explosives := -1
var _r_target := false
var _r_carried := false
var _r_hp := -1
var _r_food := -1
var _r_shirt := Color()
var _r_skin := Color()
var _r_hair := Color()
var _r_hair_style := -1

func _process(_d: float) -> void:
	position = pos * Defs.TILE
	z_index = WorldView.z_for_pos_y(pos.y) + (1 if carried_by != null else 0)
	if state_moving():
		position.y += sin(float(Game.tick) * 0.35) * 0.8
	# flash rouge (propriété CanvasItem : aucun redraw requis)
	modulate = Color(2.2, 0.55, 0.55) if Game.tick < flash_until else Color.WHITE
	# animations continues : marche (bob), poings qui oscillent, combat, sélection
	if Game.is_selected(self) or state_moving() or target != null \
			or (not mech and weapon.is_empty() and not fleeing \
				and not surrendered and not prisoner and carried_by == null):
		queue_redraw()
		return
	# statique : redessiner seulement si un élément visuel change
	if facing != _r_facing or (Game.is_selected(self)) != _r_sel \
			or prisoner != _r_prisoner or surrendered != _r_surrendered \
			or fleeing != _r_fleeing or friendly != _r_friendly or mech != _r_mech \
			or mech_type != _r_mech_type or weapon != _r_weapon or role != _r_role \
			or explosives != _r_explosives or (target != null) != _r_target \
			or (carried_by != null) != _r_carried or roundi(hp) != _r_hp \
			or roundi(food * 0.2) != _r_food or shirt != _r_shirt or skin != _r_skin \
			or hair != _r_hair or hair_style != _r_hair_style:
		_r_facing = facing
		_r_sel = Game.is_selected(self)
		_r_prisoner = prisoner
		_r_surrendered = surrendered
		_r_fleeing = fleeing
		_r_friendly = friendly
		_r_mech = mech
		_r_mech_type = mech_type
		_r_weapon = weapon
		_r_role = role
		_r_explosives = explosives
		_r_target = target != null
		_r_carried = carried_by != null
		_r_hp = roundi(hp)
		_r_food = roundi(food * 0.2)
		_r_shirt = shirt
		_r_skin = skin
		_r_hair = hair
		_r_hair_style = hair_style
		queue_redraw()

func get_look() -> Dictionary:
	if look.is_empty():
		look = PawnArt.make_look_seeded(id, "ally" if friendly else "raider")
	PawnArt.ensure_gender(look)
	return look

func appearance() -> Dictionary:
	return {"look": get_look(), "gear": "", "age": 30.0, "kind": "ally" if friendly else "raider"}

func state_moving() -> bool:
	return path_i < path.size()

func _draw() -> void:
	draw_texture_rect(TexGen.shadow(), Rect2(-8.5, -2.5, 17.0, 9.5), false)
	if prisoner:
		# anneaux de captivité (bleu acier)
		draw_arc(Vector2(0, -5), 10.5, 0, TAU, 28, Color(0.42, 0.62, 0.85, 0.9), 1.3)
		draw_arc(Vector2(0, -5), 12.2, 0, TAU, 28, Color(0.42, 0.62, 0.85, 0.35), 1.0)
	elif surrendered:
		# drapeau blanc de reddition
		draw_line(Vector2(6, -6), Vector2(6, -20), Color(0.85, 0.83, 0.78), 1.2)
		draw_rect(Rect2(6.5, -20, 8, 5.5), Color(0.96, 0.96, 0.94, 0.95))
		draw_arc(Vector2(0, -5), 10.5, 0, TAU, 28, Color(0.9, 0.9, 0.86, 0.8), 1.2)
	elif target != null and not fleeing:
		if friendly:
			draw_arc(Vector2(0, -5), 10.5, 0, TAU, 28, Color(0.35, 0.62, 0.95, 0.85), 1.3)
		else:
			draw_arc(Vector2(0, -5), 10.5, 0, TAU, 28, Color(0.95, 0.25, 0.22, 0.85), 1.3)
	elif Game.is_selected(self):
		draw_arc(Vector2(0, -5), 10.5, 0, TAU, 28, Color(1.0, 0.82, 0.25, 0.9), 1.4)
	# Corps pillard ou mécanoïde orienté sans inverser l'interface
	if mech:
		draw_set_transform(Vector2(0, -4), 0.0, Vector2(facing, 1.0))
		var mtex: Texture2D = TexGen.mechanoid(mech_type)
		draw_texture_rect(mtex, Rect2(-9.5, -16.0, 19.0, 22.0), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		var body_rot := PI / 2.0 if (surrendered or prisoner or carried_by != null) else 0.0
		var bob_rot := sin(float(Game.tick) * 0.32) * 0.05 if state_moving() else 0.0
		draw_set_transform(Vector2(0, -5), body_rot + bob_rot, Vector2(facing, 1.0))
		var body: Texture2D = TexGen.pawn(shirt, skin, hair, hair_style, true, appearance())
		draw_texture_rect(body, Rect2(-7.5, -14.0, 15.0, 20.0), false)
		if not fleeing and not surrendered and not prisoner and carried_by == null:
			if not weapon.is_empty():
				draw_texture_rect(TexGen.item(Defs.WEAPONS[weapon].item),
					Rect2(2.0 * facing - 5.0, -10.0, 11.0, 11.0), false)
			else:
				var swing := sin(Time.get_ticks_msec() * 0.015 + float(id)) * 0.4
				draw_set_transform(Vector2(5.5 * facing, -7.0), swing * facing, Vector2(facing, 1.0))
				draw_line(Vector2(0, 1), Vector2(6.0, -6.0), Color("#d4b4b0"), 1.7)
				draw_line(Vector2(-1, 0), Vector2(1.5, 2.0), Color("#4a2824"), 1.4)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		if role == "sappers" and explosives > 0:
			draw_circle(Vector2(-4, -14), 2.5, Color(0.95, 0.55, 0.18))
	# Barre de vie
	var frac := clampf(hp / max_hp(), 0.0, 1.0)
	draw_rect(Rect2(-8, -23.5, 16, 3), Color(0.06, 0.05, 0.04, 0.88))
	draw_rect(Rect2(-7.5, -23.0, 15.0 * frac, 2.0), Color(0.94, 0.28, 0.24))
	# Faim du prisonnier (barre bleue sous la santé)
	if prisoner:
		var ffrac := clampf(food / 100.0, 0.0, 1.0)
		draw_rect(Rect2(-8, -27.0, 16, 3), Color(0.06, 0.05, 0.04, 0.88))
		draw_rect(Rect2(-7.5, -26.5, 15.0 * ffrac, 2.0),
			Color(0.45, 0.72, 0.92) if ffrac > 0.3 else Color(0.92, 0.5, 0.24))
