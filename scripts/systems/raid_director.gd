class_name RaidDirector
extends GameSystem
## Menace et raids : points de menace, assauts, vaisseaux mécanoïdes, dangers
## anciens, renforts alliés (extrait de game.gd).

var next_raid_tick := -1
var raid_count := 0

func reset() -> void:
	next_raid_tick = -1
	raid_count = 0

## Courbe de points de menace du conteur (vague 14) : monte avec les jours et
## chaque raid passé. Pilote la taille des raids et la pression générale.
func threat_points() -> float:
	var st: Dictionary = Defs.STORYTELLERS.get(Game.storyteller, Defs.STORYTELLERS["equilibre"])
	return float(Game.day()) * float(st.threat_ramp) + float(raid_count) * float(st.threat_step)

## Taille d'un raid automatique selon le conteur et les points de menace.
func raid_size() -> int:
	var st: Dictionary = Defs.STORYTELLERS.get(Game.storyteller, Defs.STORYTELLERS["equilibre"])
	return clampi(int(round((2.0 + float(Game.day()) / 5.0) * float(st.size_scale))), 2, 18)

## Phases du tick : tick_hazards() = dangers rares tirés avec le flux rng_event
## (infestation puis vaisseau mécanoïde), avant les entités ; tick() = déclenchement
## du raid prévu, après les entités.
func tick_hazards(t: int) -> void:
	if t % 600 == 0 and Game.infestation != null:
		Game.infestation.tick()
		if t >= 12 * Defs.TICKS_PER_DAY:
			var roll := Game.rng_event.randf()
			if roll < 0.0007:
				Game.infestation.spawn_infestation()
			elif roll < 0.0011:
				start_mech_ship()

func tick(t: int) -> void:
	if t >= next_raid_tick:
		start_raid()

func start_raid(force_size := -1, raid_type := "") -> void:
	if Game.world == null:
		return
	var size := force_size if force_size > 0 else raid_size()
	var rtype := raid_type
	if rtype.is_empty():
		if force_size > 0 or Game.day() < 10 or raid_count < 2:
			rtype = "melee"
		else:
			var pool := ["melee", "snipers", "sappers", "siege", "drop_pods"]
			rtype = pool[Game.rng_event.randi() % pool.size()]
	# point d'entrée : près du camp si pods de largage, sinon un bord franchissable
	var edge := Vector2i(-1, -1)
	if rtype == "drop_pods":
		for attempt in 40:
			var ang := Game.rng_event.randf() * TAU
			var dist := Game.rng_event.randi_range(9, 15)
			var c := Game.world.cam_start + Vector2i(roundi(cos(ang) * dist), roundi(sin(ang) * dist))
			if Game.world.in_bounds(c) and Game.world.walkable(c):
				edge = c
				break
	if edge == Vector2i(-1, -1):
		for i in 40:
			var side := Game.rng.randi() % 4
			var v := Vector2i(Game.rng.randi_range(8, Game.world.w - 9), Game.rng.randi_range(8, Game.world.h - 9))
			match side:
				0:
					v.y = Game.rng.randi_range(3, 8)
				1:
					v.y = Game.world.h - Game.rng.randi_range(4, 9)
				2:
					v.x = Game.rng.randi_range(3, 8)
				3:
					v.x = Game.world.w - Game.rng.randi_range(4, 9)
			if Game.world.walkable(v):
				edge = v
				break
	if edge == Vector2i(-1, -1):
		# aucun bord franchissable : on ne compte pas le raid et on retente
		# dans quelques heures de jeu (sinon sim_tick le rappelle à chaque tick)
		next_raid_tick = Game.tick + Game.RETRY_DELAY_TICKS
		return
	raid_count += 1
	if rtype == "drop_pods":
		Game.spawn_explosion(Vector2(edge.x + 0.5, edge.y + 0.5) * Defs.TILE, 26.0)
	# faction des attaquants : la première hostile (pirates par défaut)
	var raid_faction := "pirates"
	for fid in Game.factions.hostile_factions():
		raid_faction = fid
		break
	var sniper_weapons := [Defs.W_BOW, Defs.W_CROSSBOW, Defs.W_PISTOL, Defs.W_RIFLE, Defs.W_SNIPER]
	for i in size:
		var r := Raider.new()
		r.id = Game.raider_seq
		Game.raider_seq += 1
		r.faction = raid_faction
		r.role = rtype if rtype != "drop_pods" else "melee"
		if rtype == "snipers":
			r.weapon = sniper_weapons[Game.rng_event.randi() % sniper_weapons.size()]
		elif rtype == "sappers" and i < maxi(1, floori(float(size) / 2.0)):
			r.explosives = 2
		elif rtype == "siege":
			r.siege_until = Game.tick + 2 * Defs.TICKS_PER_DAY
			r.mortar_cd = Game.tick + 250 + i * 90
			r.weapon = Defs.W_PISTOL
		r.pos = Vector2(edge.x + 0.5 + Game.rng.randf_range(-1.5, 1.5),
				edge.y + 0.5 + Game.rng.randf_range(-1.5, 1.5))
		r.spawn_edge = edge
		r.died.connect(Game._on_raider_died)
		Game.add_child(r)
		Game.raiders.append(r)
	# prochaine vague : intervalle du conteur (Équilibré : 3 à 5 jours)
	var st: Dictionary = Defs.STORYTELLERS.get(Game.storyteller, Defs.STORYTELLERS["equilibre"])
	next_raid_tick = Game.tick + Game.rng.randi_range(int(st.gap[0]), int(st.gap[1])) * Defs.TICKS_PER_DAY
	if rtype == "siege":
		for p: Pawn in Game.pawns:
			if not p.dead:
				p.add_thought("siege_fear", 1.0)
	Game.stats_changed.emit()
	Game.raid_changed.emit()
	var tname: String = Defs.RAID_TYPES.get(rtype, {}).get("name", "Assaut")
	var msg := "RAID (%s) : %d pillards de %s !" % [tname, size, Defs.FACTIONS[raid_faction].name]
	Game.toast_requested.emit(msg)
	Game.log_event(msg, "raid")

func start_mech_ship(center := Vector2i(-1, -1), count := 3) -> Vector2i:
	## Événement mid-game : un vaisseau mécanoïde défectueux largue des automates.
	if Game.world == null:
		return Vector2i(-1, -1)
	var spot := center
	if spot == Vector2i(-1, -1) or not Game.world.walkable(spot):
		for attempt in 60:
			var ang := Game.rng_event.randf() * TAU
			var dist := Game.rng_event.randi_range(14, 24)
			var c := Game.world.cam_start + Vector2i(roundi(cos(ang) * dist), roundi(sin(ang) * dist))
			if Game.world.in_bounds(c) and Game.world.walkable(c):
				spot = c
				break
	if spot == Vector2i(-1, -1):
		return Vector2i(-1, -1)
	Game.spawn_explosion(Vector2(spot.x + 0.5, spot.y + 0.5) * Defs.TILE, 30.0)
	for i in count:
		var r := Raider.new()
		r.id = Game.raider_seq
		Game.raider_seq += 1
		r.mech = true
		r.mech_type = "lancer" if i % 2 == 1 else "scyther"
		r.faction = "pirates"
		r.pos = Vector2(spot.x + 0.5 + Game.rng_event.randf_range(-1.2, 1.2),
			spot.y + 0.5 + Game.rng_event.randf_range(-1.2, 1.2))
		r.spawn_edge = spot
		r.died.connect(Game._on_raider_died)
		Game.add_child(r)
		Game.raiders.append(r)
	Game.toast_requested.emit("ALERTE : un vaisseau mécanoïde s'écrase près du camp !")
	Game.log_event("Vaisseau mécanoïde écrasé près du camp (%d automates) !" % count, "raid")
	Game.stats_changed.emit()
	Game.raid_changed.emit()
	return spot

func trigger_ancient_danger(t: Vector2i) -> void:
	## Réveille une menace ancienne autour d'un sarcophage fouillé.
	if Game.world == null:
		return
	if Game.rng_event.randf() < 0.5:
		var r := Raider.new()
		r.id = Game.raider_seq
		Game.raider_seq += 1
		r.mech = true
		r.mech_type = "scyther"
		r.faction = "pirates"
		r.pos = Vector2(t.x + 0.5, t.y + 0.5)
		r.spawn_edge = t
		r.died.connect(Game._on_raider_died)
		Game.add_child(r)
		Game.raiders.append(r)
		Game.toast_requested.emit("Un faucheur mécanoïde ancien se réveille !")
	else:
		for kind in ["spelopede", "megaspider"]:
			var spot := Game.world.free_adjacent(t)
			if spot != Vector2i(-1, -1):
				var ins := Game.spawn_animal(kind, spot)
				ins.manhunter = true
				ins.food = 10.0
		Game.toast_requested.emit("Des insectes anciens surgissent des décombres !")
	Game.stats_changed.emit()
	Game.raid_changed.emit()

func raid_active() -> bool:
	for r in Game.raiders:
		if not r.dead and not r.fleeing and not r.surrendered and not r.friendly:
			return true
	return false

func spawn_allies(count: int) -> void:
	## Des combattants alliés arrivent par un bord et traquent les pillards.
	var edge := Game.edge_spot(Game.rng)
	if edge == Vector2i(-1, -1):
		return
	for i in count:
		var a := Raider.new()
		a.id = Game.raider_seq
		Game.raider_seq += 1
		a.friendly = true
		a.leave_at = Game.tick + 2 * Defs.TICKS_PER_DAY
		a.pos = Vector2(edge.x + 0.5 + Game.rng.randf_range(-1.0, 1.0),
				edge.y + 0.5 + Game.rng.randf_range(-1.0, 1.0))
		a.spawn_edge = edge
		a.died.connect(Game._on_ally_gone)
		Game.add_child(a)
		Game.allies.append(a)
	Game.toast_requested.emit("Des renforts alliés arrivent au combat !")
	Game.stats_changed.emit()
