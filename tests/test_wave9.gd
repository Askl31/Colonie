extends Node
## Test de la vague 9 : grippe saisonnière, prothèses bioniques, qualité/beauté
## des meubles & sculptures, serrures de portes, serres chauffées, couture/Assign,
## sauvegarde v12.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start
	for dy in range(-5, 6):
		for dx in range(-5, 6):
			var v := start + Vector2i(dx, dy)
			if w.building_at(v) != null:
				w.remove_building(v)

	# --- 1. Grippe saisonnière & soin
	var p0: Pawn = Game.pawns[0]
	var hit := Game.trigger_flu_outbreak(1)
	check(hit == 1 and p0.health.has_hediff("flu"), "épidémie de grippe déclenchée sur 1 colon")

	# --- 2. Prothèse bionique : répare cicatrice/blessure et booste mobilité > 100 %
	p0.take_damage(15.0, null, "leg_l", "cut")
	var mob_hurt: float = p0.health.mobility_factor()
	w.add_item(start, Defs.BIONIC_PART, 1)
	var inst := Game.install_bionic_on(p0, "leg_l")
	check(inst == "leg_l" and p0.health.has_hediff("bionic"),
		"prothèse bionique posée sur jambe g. (%s)" % inst)
	check(p0.health.mobility_factor() > 1.05 and p0.health.mobility_factor() > mob_hurt,
		"mobilité augmentée par la bionique (%.2f → %.2f)" % [mob_hurt, p0.health.mobility_factor()])

	# --- 3. Serrures sur portes
	var door_t := start + Vector2i(2, 0)
	var door: Building = w.add_building(door_t, Defs.B_DOOR, false)
	check(w.walkable(door_t), "porte déverrouillée est franchissable")
	door.locked = true
	check(not w.walkable(door_t), "porte verrouillée bloque le passage")

	# --- 4. Qualité meuble, sculpture & pensée beautiful_room
	var sc_t := start + Vector2i(1, 0)
	var sc := w.add_building(sc_t, Defs.B_SCULPTURE, true)
	sc.delivered = sc.def().cost.duplicate()
	sc.work_left = 1.0
	p0.pos = Vector2(sc_t.x + 0.5, sc_t.y + 0.5)
	p0.skills[Defs.SK_BUILD]["lv"] = 10
	p0.job = {"kind": "build", "target": sc_t, "mode": "construct", "work_left": 1.0}
	p0._build_work_tick()
	check(not sc.blueprint and sc.quality >= 0 and w.beauty_around(sc_t) >= 16.0,
		"sculpture bâtie avec qualité (%s) et beauté %.0f" % [Defs.quality_name(sc.quality), w.beauty_around(sc_t)])
	w.add_building(start + Vector2i(1, 1), Defs.B_WALL_STONE, false)
	w.recompute_shelter()
	Game.sim_tick_for(120)
	check(p0.thoughts.has("beautiful_room"), "pensée d'intérieur remarquable active")

	# --- 5. Serre chauffée en hiver
	var saved_tick := Game.tick
	Game.tick = 48 * Defs.TICKS_PER_DAY   # plein hiver
	Game.next_raid_tick = Game.tick + 100000
	Game.next_caravan_tick = Game.tick + 100000
	w.add_building(start + Vector2i(-3, 0), Defs.B_GENERATOR, false)
	w.add_building(start + Vector2i(-3, 1), Defs.B_HEATER, false)
	w.building_at(start + Vector2i(-3, 0)).fuel = 20.0
	Game.power.recompute()
	Game.power.tick()
	Game.climate._warm_cache_tick = -1
	var gh_crop_t := start + Vector2i(-2, 0)
	var out_crop_t := start + Vector2i(-12, -12)
	for ct in [gh_crop_t, out_crop_t]:
		w.remove_plant(ct)
		w.set_terrain(ct, Defs.SOIL)
		w.add_plant(ct, Defs.P_RICE, 0.1)
	w.add_building(start + Vector2i(-2, 1), Defs.B_WALL_WOOD, false)
	w.recompute_shelter()
	check(Game.is_greenhouse_tile(gh_crop_t) and not Game.is_greenhouse_tile(out_crop_t),
		"serre chauffée détectée sous abri avec chauffage")
	Game.sim_tick_for(1200)
	var gh_gain := w.plant_at(gh_crop_t).growth - 0.1
	var out_gain := w.plant_at(out_crop_t).growth - 0.1
	check(gh_gain > out_gain * 3.0,
		"croissance en serre chauffée bien supérieure au plein hiver (+%.4f vs +%.4f)"
		% [gh_gain, out_gain])
	Game.tick = saved_tick

	# --- 6. Couture & équipement automatique d'uniforme (Assign)
	var p1: Pawn = Game.pawns[1]
	p1.apparel = {}
	p1.outfit = "soldier"
	check(not p1.outfit_allows(Defs.WORK_DEFENSE), "Combattant sans équipement bloqué en Défense")
	w.add_item(start, Defs.APPAREL_VEST, 1, 2)
	w.add_item(start, Defs.APPAREL_CAP, 1, 2)
	var eq := Game.equip_outfit_from_stock(p1)
	check(eq == 2 and p1.outfit_satisfied() and p1.outfit_allows(Defs.WORK_DEFENSE),
		"tenue Combattant équipée depuis le stock (%d pièces)" % eq)

	# --- 7. Sauvegarde / chargement v12
	var path := "user://test_wave9_v12.save"
	check(SaveLoad.save_game(path, "Test v12"), "sauvegarde v12 écrite")
	check(SaveLoad.load_game(path), "chargement v12 OK")
	var d2 := Game.world.building_at(door_t)
	var sc2 := Game.world.building_at(sc_t)
	check(d2 != null and d2.locked, "serrure de porte conservée (v12)")
	check(sc2 != null and sc2.quality == sc.quality, "qualité de la sculpture conservée (v12)")
	check(Game.pawns[0].health.has_hediff("bionic") and Game.pawns[0].health.has_hediff("flu"),
		"prothèse bionique et grippe conservées (v12)")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
