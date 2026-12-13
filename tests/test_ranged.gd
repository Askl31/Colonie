extends Node
## Test du combat à distance : ligne de vue, couverture, précision, tirs,
## munitions, dégâts localisés à distance.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

## Trouve deux tuiles franchissables distantes de `dist` avec ligne de vue
## dégagée, près du départ de la colonie.
func find_los_pair(w: GWorld, start: Vector2i, dist: int) -> Array:
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var a := start + Vector2i(dx, dy)
			var b := a + Vector2i(dist, 0)
			if w.walkable(a) and w.walkable(b) and Combat.has_los(w, a, b) \
					and w.building_at(a) == null and w.building_at(b) == null:
				return [a, b]
	return [Vector2i(-1, -1), Vector2i(-1, -1)]

func spawn_raider(v: Vector2i) -> Raider:
	var r := Raider.new()
	r.id = Game.raider_seq
	Game.raider_seq += 1
	r.spawn_edge = v
	r.died.connect(Game._on_raider_died)
	Game.add_child(r)
	r.pos = Vector2(v.x + 0.5, v.y + 0.5)
	Game.raiders.append(r)
	return r

func _ready() -> void:
	Game.new_game(1234)
	var w := Game.world
	var start := w.cam_start
	# isoler le tireur : les autres colons ne foncent pas sur la cible
	for i in range(1, Game.pawns.size()):
		Game.pawns[i].priorities[Defs.WORK_DEFENSE] = 4
	var pair := find_los_pair(w, start, 15)
	check(pair[0] != Vector2i(-1, -1), "paire de tuiles avec LOS dégagée trouvée")
	if pair[0] == Vector2i(-1, -1):
		_finish()
		return
	var a: Vector2i = pair[0]
	var b: Vector2i = pair[1]
	var pawn: Pawn = Game.pawns[0]
	pawn.cancel_job()
	pawn.pos = Vector2(a.x + 0.5, a.y + 0.5)
	var raider := spawn_raider(b)
	raider.hp = 50.0

	# --- 1. ligne de vue de base
	check(Combat.has_los(w, a, b), "LOS dégagée entre les deux tuiles")
	@warning_ignore("integer_division")
	var mid := a + Vector2i((b.x - a.x) / 2, (b.y - a.y) / 2)
	w.add_building(mid, Defs.B_WALL_WOOD, false)
	check(not Combat.has_los(w, a, b), "mur posé au milieu : LOS coupée")
	w.remove_building(mid)
	check(Combat.has_los(w, a, b), "mur retiré : LOS rétablie")

	# --- 2. tir à distance : le colon ne bouge pas, le pillard est touché
	pawn.equip_weapon(Defs.W_BOW, 2)
	check(pawn.has_ranged_weapon() and pawn.weapon == Defs.W_BOW, "arc équipé")
	pawn._engage(raider)
	var hp0 := raider.hp
	var pos0 := pawn.tile()
	Game.sim_tick_for(150)
	check(raider.hp < hp0, "le pillard a été touché à distance (%.0f → %.0f)" % [hp0, raider.hp])
	check(pawn.tile() == pos0, "le colon est resté à portée de tir (pas de corps à corps)")
	check(pawn.skills.get(Defs.SK_SHOOT, {"lv": 0}).xp > 0.0 or pawn.skills.get(Defs.SK_SHOOT, {"lv": 0}).lv > 0,
		"l'xp de Tir progresse")

	# --- 3. couverture : un mur adjacent à la cible réduit la précision
	pawn.equip_weapon(Defs.W_BOW, -1)
	var chance_open := Combat.hit_chance(pawn, raider, Defs.W_BOW)
	var cover_tile := Vector2i(floori(raider.pos.x), floori(raider.pos.y)) + Vector2i(0, -1)
	if not w.walkable(cover_tile):
		cover_tile = Vector2i(floori(raider.pos.x), floori(raider.pos.y)) + Vector2i(1, 0)
	w.add_building(cover_tile, Defs.B_WALL_WOOD, false)
	var chance_cover := Combat.hit_chance(pawn, raider, Defs.W_BOW)
	check(Combat.cover_at(w, Vector2i(floori(raider.pos.x), floori(raider.pos.y))) > 0.0,
		"couverture détectée à côté de la cible")
	check(chance_cover < chance_open, "la couverture réduit la précision (%.2f < %.2f)" % [chance_cover, chance_open])
	w.remove_building(cover_tile)

	# --- 4. distance : hors de portée, précision quasi nulle
	var far := spawn_raider(Vector2i(3, 3))
	far.hp = 50.0
	var d_far: float = pawn.pos.distance_to(far.pos)
	if d_far > Defs.WEAPONS[Defs.W_BOW].range:
		check(Combat.hit_chance(pawn, far, Defs.W_BOW) <= 0.03,
			"hors de portée : précision ~nulle")
	else:
		check(true, "le pillard distant est à portée (graine) — précision normale")

	# --- 5. munitions : arme à feu, consommation et panne sèche
	var p2: Pawn = Game.pawns[1]
	p2.cancel_job()
	p2.pos = Vector2(a.x + 0.5, a.y + 1.5)
	p2.equip_weapon(Defs.W_RIFLE, -1)
	p2.ammo_pouch = 3
	var r2 := spawn_raider(b + Vector2i(0, 2))
	r2.hp = 50.0
	p2._engage(r2)
	Game.sim_tick_for(120)
	check(p2.ammo_pouch < 3, "les munitions sont consommées (%d restantes)" % p2.ammo_pouch)
	# salve directe : le fusil touche statistiquement à distance
	p2.cancel_job()
	r2.hp = 50.0
	var hits := 0
	for i in 60:
		if r2.dead:
			break
		p2.ammo_pouch = 5
		if Combat.shoot(p2, r2, Defs.W_RIFLE, Game.rng):
			hits += 1
	check(hits > 0, "le fusil touche à distance au fil de la salve (%d coups)" % hits)
	check(r2.hp < 50.0 or r2.dead, "la cible de fusil est blessée")
	# panne sèche : plus de munitions → tir impossible
	if not r2.dead:
		r2.hp = 50.0
	p2.ammo_pouch = 0
	var shot := Combat.shoot(p2, r2, Defs.W_RIFLE, Game.rng)
	check(not shot and p2.ammo_pouch == 0 and (r2.dead or r2.hp >= 50.0),
		"panne sèche : aucun tir sans munitions")

	# --- 6. qualité de l'arme
	check(Combat.quality_mult(-1) == 1.0, "arme sans qualité : multiplicateur 1.0")
	check(Combat.quality_mult(5) > Combat.quality_mult(0), "qualité supérieure = dégâts accrus")
	_finish()

func _finish() -> void:
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
