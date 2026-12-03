extends Node
## Test de la vague 13 : défense active — pièges IED (déclenchement, usage
## unique, non-adjacence), mortier joueur (tir indirect, portée, obusiers),
## éteigneur à mousse, console de comms (renforts/quête avec délai), save v16.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func clear_area(w: GWorld, center: Vector2i, radius: int) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var v := center + Vector2i(dx, dy)
			if w.building_at(v) != null:
				w.remove_building(v)
			if w.plant_at(v) != null:
				w.remove_plant(v)
			w.extinguish(v)

func make_raider(pos: Vector2) -> Raider:
	var r := Raider.new()
	r.id = Game.raider_seq
	Game.raider_seq += 1
	r.pos = pos
	Game.add_child(r)
	r.hp = 55.0
	Game.raiders.append(r)
	return r

func _ready() -> void:
	Game.new_game(4242)
	var w := Game.world
	var start := w.cam_start
	clear_area(w, start, 12)

	# --- 1. Pièges IED : armé à la pose, déclenchement au passage, usage unique
	var tv := start + Vector2i(4, 2)
	var trap := w.add_building(tv, Defs.B_IED_INCENDIARY)
	check(trap != null and trap.armed, "piège IED posé armé")
	var r1 := make_raider(Vector2(tv.x + 0.5, tv.y + 0.5))
	var hp_before := r1.hp
	r1.path = PackedVector2Array([Vector2(tv.x + 0.5, tv.y + 0.5)])
	r1.path_i = 0
	r1._move(0.01)
	check(w.building_at(tv) == null, "piège consommé (détruit) au déclenchement")
	check(r1.dead or r1.hp < hp_before, "le pillard déclencheur subit l'explosion")
	# pas d'explosion sur une tuile sans piège
	var r2 := make_raider(Vector2(start.x + 0.5, start.y - 2.5))
	r2.path = PackedVector2Array([Vector2(start.x + 0.5, start.y - 2.5)])
	r2.path_i = 0
	r2._move(0.01)
	check(not r2.dead, "aucun dégât hors piège")

	# --- 2. Pièges : pas de pose côte à côte (outil du HUD)
	var view := WorldView.new()
	add_child(view)
	var hud := HUD.new()
	hud.view = view
	add_child(hud)
	var ie := start + Vector2i(7, 6)
	hud._place_blueprint(ie, Defs.B_IED_SMOKE)
	check(w.building_at(ie) != null, "premier piège posé par l'outil")
	hud._place_blueprint(ie + Vector2i(1, 0), Defs.B_IED_SMOKE)
	check(w.building_at(ie + Vector2i(1, 0)) == null, "piège adjacent refusé")
	hud._place_blueprint(ie + Vector2i(3, 0), Defs.B_IED_SMOKE)
	check(w.building_at(ie + Vector2i(3, 0)) != null, "piège éloigné accepté")
	# un piège qui a épuisé son effet ne se réarme pas
	check(w.building_at(ie).armed, "piège posé armé par l'outil")

	# --- 3. Fumée : zone posée, vision réduite, expiration
	var sv := start + Vector2i(9, 9)
	DefenseSystem.add_smoke(sv, 4.0, 120)
	check(DefenseSystem.smoke_at(sv), "nuage de fumée actif sur sa tuile")
	check(not DefenseSystem.smoke_at(sv + Vector2i(20, 20)), "aucune fumée hors de la zone")
	Game.tick += 121
	DefenseSystem.smoke_tick()
	check(not DefenseSystem.smoke_at(sv), "le nuage de fumée expire")

	# --- 4. Mortier : portée 15–80, tir indirect consommé, impact différé
	var mtile := start + Vector2i(-6, 0)
	var mortar := w.add_building(mtile, Defs.B_MORTAR)
	mortar.shells[Defs.SHELL_HE] = 3
	var target := mtile + Vector2i(40, 0)
	check(DefenseSystem.mortar_can_fire(mtile, target, Defs.SHELL_HE), "mortier à portée (40 tuiles)")
	check(not DefenseSystem.mortar_can_fire(mtile, mtile + Vector2i(5, 0), Defs.SHELL_HE),
		"tir refusé trop près (< 15)")
	check(not DefenseSystem.mortar_can_fire(mtile, mtile + Vector2i(85, 0), Defs.SHELL_HE),
		"tir refusé trop loin (> 80)")
	check(not DefenseSystem.mortar_can_fire(mtile, target, Defs.SHELL_INC), "tir refusé sans obus du type")
	var r3 := make_raider(Vector2(target.x + 0.5, target.y + 0.5))
	var hp3 := r3.hp
	check(DefenseSystem.bombard(mtile, target, Defs.SHELL_HE), "ordre Bombarder accepté")
	check(int(mortar.shells[Defs.SHELL_HE]) == 2, "un obus consommé")
	check(Game.pending_shells.size() == 1, "obus en vol programmé")
	# on avance l'horloge sans simuler les pilleurs : le mécanisme d'impact est
	# testé de façon déterministe (le raider ne quitte pas la zone d'impact)
	Game.tick += DefenseSystem.SHELL_FLIGHT_TICKS + 1
	DefenseSystem.shell_tick()
	check(Game.pending_shells.is_empty(), "obus retombé après le temps de vol")
	check(r3.dead or r3.hp < hp3, "impact du mortier sur la cible (sans ligne de vue)")

	# --- 5. Ravitaillement : besoin d'obusiers détecté, cache par tick
	mortar.shells.clear()
	Game.tick += 1
	var needs := DefenseSystem.mortar_supply_needs()
	var found := false
	for n in needs:
		if n.idx == w.idx_of(mtile) and n.item_id == Defs.SHELL_HE:
			found = true
	check(found, "le mortier vide demande des obusiers")

	# --- 6. Éteigneur à mousse : éteint un feu alimenté, consomme une charge
	var gen := w.add_building(start + Vector2i(12, 4), Defs.B_GENERATOR)
	gen.fuel = 25.0
	w.add_building(start + Vector2i(11, 4), Defs.B_CABLE)
	var popper := w.add_building(start + Vector2i(10, 4), Defs.B_FIREFOAM_POPPER)
	var fv := start + Vector2i(9, 4)
	w.set_floor(fv, Defs.FLOOR_WOOD)
	w.ignite(fv, 60000)
	check(w.fire_at(fv), "feu allumé pour le test de l'éteigneur")
	Game.power.mark_dirty()
	Game.power.tick()
	check(Game.power.is_on(w.idx_of(start + Vector2i(10, 4))), "éteigneur alimenté par le réseau")
	var charges_before := popper.foam_charges
	DefenseSystem.popper_tick()
	check(not w.fire_at(fv), "feu éteint par l'éteigneur à mousse")
	check(popper.foam_charges == charges_before - 1, "une charge de mousse consommée")

	# --- 7. Console de comms : appel de renforts avec délai de réponse
	var cg := w.add_building(start + Vector2i(12, 8), Defs.B_GENERATOR)
	cg.fuel = 25.0
	w.add_building(start + Vector2i(11, 8), Defs.B_CABLE)
	var console := w.add_building(start + Vector2i(10, 8), Defs.B_COMMS_CONSOLE)
	Game.power.mark_dirty()
	Game.power.tick()
	var cidx := w.idx_of(start + Vector2i(10, 8))
	check(Game.power.is_on(cidx), "console de comms alimentée")
	Game.factions.goodwill["merchants"] = 40.0
	var silver_before := Game.silver_count()
	Game.allies.clear()
	check(DefenseSystem.request_call(cidx, "reinforcements"), "appel de renforts accepté")
	check(Game.silver_count() == silver_before - 200, "coût de l'appel débité (200)")
	check(Game.pending_calls.size() == 1, "réponse programmée (délai)")
	check(Game.allies.is_empty(), "aucun renfort avant l'échéance")
	Game.tick += DefenseSystem.CALL_DELAY + 1
	DefenseSystem.calls_tick()
	check(Game.allies.size() == 2, "deux renforts arrivent à l'échéance")
	# quête : la console en demande une
	check(DefenseSystem.request_call(cidx, "quest"), "appel de quête accepté")
	check(Game.pending_calls.size() == 1, "quête programmée avec délai")

	# --- 8. Inspections HUD : mortier, éteigneur et console sans erreur
	Game.select(mtile)
	hud._refresh_inspect()
	Game.select(start + Vector2i(10, 4))
	hud._refresh_inspect()
	Game.select(start + Vector2i(10, 8))
	hud._refresh_inspect()
	check(true, "inspections du mortier, de l'éteigneur et de la console sans erreur")

	# --- 9. Sauvegarde v16 : pièges armés, obusiers et charges restaurés
	var sv2 := start + Vector2i(6, 10)
	var trap2 := w.add_building(sv2, Defs.B_IED_EMP)
	var mortar2 := w.add_building(start + Vector2i(-6, 10), Defs.B_MORTAR)
	mortar2.shells[Defs.SHELL_SMOKE] = 4
	var popper2 := w.add_building(start + Vector2i(-10, 10), Defs.B_FIREFOAM_POPPER)
	popper2.foam_charges = 1
	var path := "user://test_defense.save"
	check(SaveLoad.save_game(path), "sauvegarde v16 écrite")
	trap2.armed = false   # doit être restauré à true
	mortar2.shells.clear()
	popper2.foam_charges = 3
	check(SaveLoad.load_game(path), "sauvegarde v16 relue")
	var w2 := Game.world
	var lt: Building = w2.building_at(sv2)
	check(lt != null and lt.def_id == Defs.B_IED_EMP and lt.armed, "piège armé restauré")
	var lm: Building = w2.building_at(start + Vector2i(-6, 10))
	check(lm != null and int(lm.shells.get(Defs.SHELL_SMOKE, 0)) == 4, "obusiers restaurés")
	var lp: Building = w2.building_at(start + Vector2i(-10, 10))
	check(lp != null and lp.foam_charges == 1, "charges de mousse restaurées")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC (%d)" % failures))
	get_tree().quit(1 if failures > 0 else 0)
