class_name Combat
extends RefCounted
## Combat à distance : ligne de vue (Bresenham), couverture, précision,
## tirs et explosions. Méthodes statiques — l'état vit sur les pions.

const DIRS4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## Une tuile bloque la ligne de vue : bâtiment pleinement bloquant (pas les
## portes) ou terrain infranchissable (eau). Les plans ne bloquent pas.
static func blocks_sight(world: GWorld, v: Vector2i) -> bool:
	if not world.in_bounds(v):
		return true
	var b: Building = world.building_at(v)
	if b != null and not b.blueprint and b.def().blocks and not b.def().get("door", false):
		return true
	return Defs.T[world.t_at(v)].cost <= 0.0

## Ligne de vue entre deux tuiles (Bresenham). Les tuiles de départ et
## d'arrivée ne bloquent jamais (on tire depuis/vers leur bord).
static func has_los(world: GWorld, a: Vector2i, b: Vector2i) -> bool:
	var x := a.x
	var y := a.y
	var dx := absi(b.x - x)
	var dy := -absi(b.y - y)
	var sx := 1 if x < b.x else -1
	var sy := 1 if y < b.y else -1
	var err := dx + dy
	while true:
		if x == b.x and y == b.y:
			return true
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy
		if x == b.x and y == b.y:
			return true
		if blocks_sight(world, Vector2i(x, y)):
			return false
	return true

## Couverture d'une tuile : un mur/roche adjacent protège la cible (0.3).
static func cover_at(world: GWorld, t: Vector2i) -> float:
	var cover := 0.0
	for d in DIRS4:
		var b: Building = world.building_at(t + d)
		if b != null and not b.blueprint and b.def().blocks:
			cover = maxf(cover, 0.3)
	return cover

## Multiplicateur de dégâts selon la qualité de l'arme (-1 = 1.0).
static func quality_mult(q: int) -> float:
	return 1.0 if q < 0 else 1.0 + (q - 2) * 0.08

## Probabilité de toucher : précision de l'arme × distance × compétence ×
## couverture de la cible × mouvement de la cible.
static func hit_chance_entity(shooter, target, weapon_id: String, skill_lv := 6) -> float:
	var w: Dictionary = Defs.WEAPONS[weapon_id]
	var dist: float = shooter.pos.distance_to(target.pos)
	var range_v: float = w.range
	if dist > range_v:
		return 0.02
	# pleine précision jusqu'à mi-portée, chute progressive ensuite (jusqu'à -60 %)
	var dist_f := 1.0
	if dist > range_v * 0.5:
		dist_f = 1.0 - (dist - range_v * 0.5) / (range_v * 0.5) * 0.6
	# compétence Tir : ×0.7 (niveau 0) à ×1.4 (niveau 20)
	var skill_f: float = clampf(0.7 + skill_lv * 0.035, 0.5, 1.4)
	# couverture du défenseur
	var cover := cover_at(Game.world, Vector2i(floori(target.pos.x), floori(target.pos.y)))
	# cible en mouvement : plus difficile à viser
	var moving: bool = target is Pawn and (target as Pawn).path_i < (target as Pawn).path.size()
	var move_f := 0.88 if moving else 1.0
	return clampf(w.prec * dist_f * skill_f * (1.0 - cover) * move_f, 0.02, 0.98)

static func hit_chance(shooter: Pawn, target, weapon_id: String) -> float:
	return hit_chance_entity(shooter, target, weapon_id, shooter.skill_lv(Defs.SK_SHOOT))

## Tir générique (colon, pillard tireur, mécanoïde lancier).
static func shoot_entity(shooter, target, weapon_id: String, rng: RandomNumberGenerator,
		quality := -1, skill_lv := 6, consume_ammo := false) -> bool:
	var w: Dictionary = Defs.WEAPONS[weapon_id]
	var ammo_id: String = w.get("ammo", "")
	if consume_ammo and not ammo_id.is_empty():
		if shooter.ammo_pouch <= 0:
			return false
		shooter.ammo_pouch -= 1
	Game.spawn_tracer(shooter.pos * Defs.TILE, target.pos * Defs.TILE)
	var hit := rng.randf() < hit_chance_entity(shooter, target, weapon_id, skill_lv)
	if not hit:
		Game.spawn_float_text(target.pos * Defs.TILE + Vector2(0, -18), "raté",
			Color(0.85, 0.85, 0.85, 0.9))
		return false
	var dmg: float = w.dmg * quality_mult(quality)
	# vague 15 : type de dégât et pénétration d'armure de l'arme
	var dt: String = w.get("dmg_type", "bullet")
	var ap: float = w.get("ap", 0.0)
	if w.get("explode", false):
		explode(Vector2i(floori(target.pos.x), floori(target.pos.y)), 2.2, dmg, shooter)
	elif target is Pawn:
		target.take_damage(dmg, shooter, "", dt, ap)
	else:
		target.take_damage(dmg, shooter)
	return true

## Tire une salve (colon). Renvoie true si la cible est touchée. Consomme une
## munition si l'arme en exige. `target` : Raider, Animal ou Pawn.
static func shoot(shooter: Pawn, target, weapon_id: String, rng: RandomNumberGenerator) -> bool:
	return shoot_entity(shooter, target, weapon_id, rng, shooter.weapon_quality,
		shooter.skill_lv(Defs.SK_SHOOT), true)

## Explosion : dégâts AoE décroissants aux colons, pillards, animaux et
## bâtiments dans le rayon (en tuiles). `by` : source des dégâts ou null.
static func explode(center: Vector2i, radius: float, dmg: float, by = null) -> void:
	var world := Game.world
	var c := Vector2(center.x + 0.5, center.y + 0.5)
	Game.spawn_explosion(c * Defs.TILE, radius * Defs.TILE)
	# itération sur des copies : une mort retire l'entité de la liste en cours de boucle
	for p in Game.pawns.duplicate():
		if not is_instance_valid(p) or p.dead:
			continue
		var d: float = p.pos.distance_to(c)
		if d <= radius:
			# vague 15 : une explosion est contondante et très pénétrante
			p.take_damage(dmg * (1.0 - d / radius * 0.6), by, "", "blunt", 0.5)
	for r in Game.raiders.duplicate():
		if not is_instance_valid(r) or r.dead or r.surrendered or r == by:
			continue
		var d: float = r.pos.distance_to(c)
		if d <= radius:
			r.take_damage(dmg * (1.0 - d / radius * 0.6), by)
	for a in Game.animals.duplicate():
		if not is_instance_valid(a) or a.dead:
			continue
		var d: float = a.pos.distance_to(c)
		if d <= radius:
			a.take_damage(dmg * (1.0 - d / radius * 0.6), by)
	# perf (session 35) : seules les tuiles du rayon sont parcourues, dans l'ordre des clés de `buildings`
	for idx in world.buildings_in_radius(c, radius):
		var v := world.xy(idx)
		var d: float = Vector2(v.x + 0.5, v.y + 0.5).distance_to(c)
		world.damage_building(v, dmg * (1.0 - d / radius * 0.5))
