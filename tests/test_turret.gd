extends Node
## Test tourelle automatique (vague 5) : alimentée et munie, elle tire toute
## seule sur le pillard le plus proche à portée ; sans munitions ou hors de
## portée, silence radio.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func spawn_raider(v: Vector2i) -> Raider:
	# le point de spawn migre vers une tuile franchissable voisine
	if not Game.world.walkable(v):
		for radius in range(1, 14):
			var found := false
			for dy in range(-radius, radius + 1):
				for dx in range(-radius, radius + 1):
					var n := v + Vector2i(dx, dy)
					if Game.world.walkable(n):
						v = n
						found = true
						break
				if found:
					break
			if found:
				break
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
	Game.new_game(51)
	var w := Game.world
	var base := w.cam_start

	# --- grille : générateur -- câble -- tourelle, à l'écart du camp
	var gen_v := base + Vector2i(0, -10)
	var c1 := base + Vector2i(1, -10)
	var turret_v := base + Vector2i(2, -10)
	w.add_building(gen_v, Defs.B_GENERATOR, false)
	w.add_building(c1, Defs.B_CABLE, false)
	w.add_building(turret_v, Defs.B_TURRET, false)
	var gen: Building = w.building_at(gen_v)
	var turret: Building = w.building_at(turret_v)
	gen.fuel = 25.0
	turret.ammo = 10
	Game.power.recompute()
	Game.power.tick()
	check(Game.power.is_on(w.idx_of(turret_v)), "la tourelle est alimentée")

	# --- un pillard entre dans la portée (9 tuiles), en terrain dégagé :
	#     la simulation tourne, la tourelle engage de façon autonome
	var target_v := turret_v + Vector2i(-4, -3)   # distance 5
	if not w.walkable(target_v):
		target_v = w.free_adjacent(target_v)
	var raider := spawn_raider(target_v)
	var hp0: float = raider.hp
	Game.sim_tick_for(220)
	check(turret.ammo < 10, "la tourelle a ouvert le feu toute seule (%d/10)"
		% turret.ammo)
	check(raider.hp < hp0 or raider.dead,
		"le pillard a pris des dégâts pendant le tir automatique")

	# --- sans munitions : pas un coup ne part (appel direct, cible figée)
	Game.raiders.clear()          # plus personne pour se battre : isoler la tourelle
	Game.power.cooldowns.clear()
	turret.ammo = 0
	var r2 := spawn_raider(target_v)
	var hp1: float = r2.hp
	Game.power.turret_tick()
	check(turret.ammo == 0, "sans munitions, la tourelle ne tire pas")
	check(r2.hp == hp1, "aucun dégât sans munitions")

	# --- hors de portée : pas de tir non plus
	Game.raiders.clear()
	Game.power.cooldowns.clear()
	turret.ammo = 5
	var far_v := turret_v + Vector2i(0, -20)
	if not w.walkable(far_v):
		far_v = w.free_adjacent(far_v)
	var far_raider := spawn_raider(far_v)
	var hp2: float = far_raider.hp
	check(far_raider.tile().distance_to(turret_v) > 9,
		"le pillard témoin est bien hors de portée (%d tuiles)"
		% far_raider.tile().distance_to(turret_v))
	Game.power.turret_tick()
	check(turret.ammo == 5, "hors de portée : aucune munition consommée")
	check(far_raider.hp == hp2, "le pillard hors de portée n'est pas touché")

	# --- redevenir une cible valide : retour dans la portée → tir
	Game.raiders.clear()
	Game.power.cooldowns.clear()
	far_raider.pos = Vector2(target_v.x + 0.5, target_v.y + 0.5)
	Game.raiders.append(far_raider)
	Game.power.turret_tick()
	check(turret.ammo < 5, "cible revenue à portée : la tourelle tire (%d/5)"
		% turret.ammo)
	check(far_raider.hp < hp2, "la cible à portée est endommagée")

	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC"))
	get_tree().quit(0 if failures == 0 else 1)
