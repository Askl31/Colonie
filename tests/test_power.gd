extends Node
## Test électricité (vague 5) : composantes, production générateur/éolienne,
## blackout, batteries tampon, court-circuit sous la pluie, porte automatique,
## aller-retour de sauvegarde v8 (charges et combustible).

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func set_weather(w_id: String) -> void:
	Game.weather_sys.set_current(w_id, 100 * Defs.TICKS_PER_DAY)
	Game.weather_sys.until_tick = Game.tick + 100 * Defs.TICKS_PER_DAY

## Chebyshev entre deux tuiles.
func cheb(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

## Trouve un alignement de 4 tuiles (générateur + 3 câbles) dont le dernier
## câble n'a AUCUN bâtiment bloquant à Chebyshev ≤ 2 — le générateur abrite
## ses voisins immédiats, le bout de ligne doit rester exposé à la pluie.
func find_open_line(anchor: Vector2i) -> Vector2i:
	var w := Game.world
	for radius in range(0, 50):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if absi(dx) != radius and absi(dy) != radius:
					continue   # parcourir l'anneau seulement
				var v := anchor + Vector2i(dx, dy)
				var ok := true
				for k in 4:
					if not w.walkable(v + Vector2i(k, 0)):
						ok = false
						break
				if not ok:
					continue
				var far_tile := v + Vector2i(3, 0)
				for bidx in w.buildings:
					var bb: Building = w.buildings[bidx]
					if not bb.def().get("blocks", false):
						continue
					if cheb(w.xy(bidx), far_tile) <= 2:
						ok = false
						break
				if ok:
					return v
	return Vector2i(-1, -1)

func _ready() -> void:
	Game.new_game(31)
	var w := Game.world
	var base := w.cam_start

	# --- grille : générateur -- câbles -- lampe + batterie de côté
	var gen_v := base + Vector2i(2, -4)
	var c1 := base + Vector2i(3, -4)
	var c2 := base + Vector2i(4, -4)
	var lamp_v := base + Vector2i(5, -4)
	var bat_v := base + Vector2i(3, -3)
	w.add_building(gen_v, Defs.B_GENERATOR, false)
	w.add_building(c1, Defs.B_CABLE, false)
	w.add_building(c2, Defs.B_CABLE, false)
	w.add_building(lamp_v, Defs.B_LAMP, false)
	w.add_building(bat_v, Defs.B_BATTERY, false)
	(w.building_at(gen_v) as Building).fuel = 25.0
	Game.power.recompute()
	Game.power.tick()
	var lamp_idx := w.idx_of(lamp_v)
	check(Game.power.is_on(lamp_idx), "générateur + câbles : la lampe est alimentée")
	var info := Game.power.comp_info(w.idx_of(gen_v))
	check(info.get("produce", 0.0) >= 1000.0, "la composante produit au moins 1000 W (%.0f)"
		% info.get("produce", 0.0))
	check(info.get("consume", 0.0) >= 30.0, "la composante consomme (lampe ≥ 30 W)")
	check(Game.power.charges.get(w.idx_of(bat_v), 0.0) > 500.0,
		"le surplus charge l'accumulateur (%.0f W·h)"
		% Game.power.charges.get(w.idx_of(bat_v), 0.0))

	# --- blackout : couper le câble isole la lampe
	w.remove_building(c2)
	Game.power.recompute()
	Game.power.tick()
	check(not Game.power.is_on(lamp_idx), "câble coupé : la lampe s'éteint (blackout)")
	check(Game.power.blackout_tile == lamp_v, "alerte panne : la tuile éteinte est désignée")
	w.add_building(c2, Defs.B_CABLE, false)

	# --- la batterie assure le relais quand le générateur tombe en panne sèche
	(w.building_at(gen_v) as Building).fuel = 0.0
	Game.power.recompute()
	Game.power.charges[w.idx_of(bat_v)] = 970.0   # charge de départ contrôlée
	Game.power.tick()
	check(Game.power.is_on(lamp_idx), "générateur à sec : la batterie relaie la lampe")
	for i in 40:
		Game.power.tick()
	check(not Game.power.is_on(lamp_idx),
		"batterie épuisée : blackout après ~33 passes")
	check(Game.power.charges.get(w.idx_of(bat_v), 0.0) <= 0.01,
		"la batterie est vidée (%.2f)" % Game.power.charges.get(w.idx_of(bat_v), 0.0))

	# --- retour du générateur : la batterie se recharge
	(w.building_at(gen_v) as Building).fuel = 25.0
	Game.power.tick()
	check(Game.power.is_on(lamp_idx), "générateur relancé : lampe rallumée")

	# --- éolienne : production modulée par la météo (vague 4)
	set_weather("storm")
	check(Game.power.wind_output() == 900.0, "éolienne en tempête : 900 W")
	set_weather("fog")
	check(Game.power.wind_output() == 300.0, "éolienne dans le brouillard : 300 W")
	set_weather("clear")

	# --- porte automatique : fluide si alimentée, lourd sinon
	var door_v := base + Vector2i(5, -5)
	w.add_building(door_v, Defs.B_DOOR_AUTO, false)
	var base_cost: float = Defs.T[w.t_at(door_v)].cost
	check(absf(w.move_cost(door_v) - base_cost * 2.5) < 0.01,
		"porte auto non alimentée : battant lourd (×2.5)")
	# câble adjacent → même composante que le générateur
	var c3 := base + Vector2i(4, -5)
	w.add_building(c3, Defs.B_CABLE, false)
	Game.power.recompute()
	Game.power.tick()
	check(absf(w.move_cost(door_v) - base_cost) < 0.01,
		"porte auto alimentée : passage fluide (×1.0)")

	# --- court-circuit : pluie sur un câble exposé (mini-grille à l'écart,
	#     le 3e câble hors de l'« ombre » du générateur)
	var sc_v := find_open_line(base + Vector2i(-10, 10))
	check(sc_v != Vector2i(-1, -1), "un emplacement dégagé existe pour le court-circuit")
	if sc_v != Vector2i(-1, -1):
		w.add_building(sc_v, Defs.B_GENERATOR, false)
		(w.building_at(sc_v) as Building).fuel = 25.0
		for k in 3:
			w.add_building(sc_v + Vector2i(1 + k, 0), Defs.B_CABLE, false)
		var sc_cable := sc_v + Vector2i(3, 0)
		Game.power.recompute()
		Game.power.tick()
		check(not w.is_sheltered(sc_cable), "le câble du bout est exposé au vent")
		check(w.is_sheltered(sc_v + Vector2i(1, 0)),
			"le câble près du générateur est abrité (contrôle du modèle)")
		Game.power.shortcircuit_chance = 1.0
		set_weather("rain")
		Game.power.tick()
		check(w.fires.has(w.idx_of(sc_cable)),
			"court-circuit : le câble exposé s'enflamme sous la pluie")
		Game.power.shortcircuit_chance = 0.03
		if w.fires.has(w.idx_of(sc_cable)):
			w.fires.erase(w.idx_of(sc_cable))
			w.dirty[w.idx_of(sc_cable)] = true
		set_weather("clear")

	# --- aller-retour save v8 : charges et combustible restaurés tels quels
	Game.power.recompute()
	Game.power.tick()
	Game.power.charges[w.idx_of(bat_v)] = 1234.0
	(w.building_at(gen_v) as Building).fuel = 12.5
	var save_path := "user://test_power_v8.save"
	check(SaveLoad.save_game(save_path, "Test power"), "sauvegarde v8 écrite")
	check(SaveLoad.load_game(save_path), "chargement de la v8")
	check(Game.power != null and absf(Game.power.charges.get(
			Game.world.idx_of(bat_v), -1.0) - 1234.0) < 0.01,
		"charge de l'accumulateur restaurée (%.1f)"
		% Game.power.charges.get(Game.world.idx_of(bat_v), -1.0))
	var gen2: Building = Game.world.building_at(gen_v)
	check(gen2 != null and absf(gen2.fuel - 12.5) < 0.01,
		"combustible du générateur restauré (%.2f)" % (gen2.fuel if gen2 != null else -1.0))
	check(Game.power.is_on(Game.world.idx_of(lamp_v)),
		"après chargement : la lampe est reconnue alimentée")

	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC"))
	get_tree().quit(0 if failures == 0 else 1)
