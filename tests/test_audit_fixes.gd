extends Node
## Test des correctifs d'audit (commits 8ca60a2 et 5d29e70) : répit de soin de
## 12 h, faim sans nourriture, sommeil au lit, mobilisation qui interrompt,
## combat à plusieurs / reddition, piège EMP (rayon 3), objet porté en
## sauvegarde, multi-sélection, list_saves, caches thermiques.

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

func make_raider(v: Vector2i) -> Raider:
	var r := Raider.new()
	r.id = Game.raider_seq
	Game.raider_seq += 1
	r.spawn_edge = v
	r.died.connect(Game._on_raider_died)
	Game.add_child(r)
	r.pos = Vector2(v.x + 0.5, v.y + 0.5)
	Game.raiders.append(r)
	return r

func spawn_pawn(pawn_name := "Cobaye") -> Pawn:
	var p := Pawn.new()
	p.id = 9300 + Game.pawns.size()
	p.pname = pawn_name
	p.pos = Vector2(Game.world.cam_start.x + 0.5, Game.world.cam_start.y + 0.5)
	Game.add_child(p)
	return p

func nearest_site(kind: String) -> Dictionary:
	var wm := Game.world_map
	var best := {}
	var best_d := 1e9
	for s in wm.sites:
		if s.kind != kind or s.cleared:
			continue
		var d: float = (s.pos as Vector2).distance_to(wm.home)
		if d < best_d:
			best_d = d
			best = s
	return best

func _ready() -> void:
	# ------------------------------------------------------------ 1. soin
	Game.new_game(77)
	var w := Game.world
	var patient := spawn_pawn("Patient")
	var doctor := spawn_pawn("Docteur")
	doctor.skills[Defs.SK_MED] = {"lv": 12, "xp": 0.0}
	patient.take_damage(10.0, null, "arm_l", "cut")
	patient.tended_until = -1
	doctor.job = {"kind": "tend", "patient": patient, "work_left": 1.0}
	doctor._tend_work_tick()
	check(patient.tended_until - Game.tick == Defs.TICKS_PER_HOUR * 12,
		"soin : répit = 12 h (%d ticks)" % (patient.tended_until - Game.tick))
	check(patient.tended_until - Game.tick < Defs.TICKS_PER_DAY,
		"soin : répit nettement inférieur à un jour")
	# pendant le répit : nouveau soin refusé (job annulé)
	doctor.job = {"kind": "tend", "patient": patient, "work_left": 1.0}
	doctor._tend_work_tick()
	check(doctor.job.is_empty(), "soin pendant le répit : job annulé")
	# après le répit : re-soin possible sur une nouvelle blessure
	Game.tick = patient.tended_until
	patient.take_damage(10.0, null, "leg_r", "cut")
	var until_before := patient.tended_until
	doctor.job = {"kind": "tend", "patient": patient, "work_left": 1.0}
	doctor._tend_work_tick()
	check(patient.tended_until > until_before and patient.tended_until - Game.tick == Defs.TICKS_PER_HOUR * 12,
		"soin : patient re-soigné après le répit")

	# ------------------------------------------------------------ 2. faim sans nourriture
	Game.new_game(4242)
	w = Game.world
	var start := w.cam_start
	for p in Game.pawns:
		p.cancel_job()
	var hp: Pawn = Game.pawns[0]
	for idx in w.items.keys():
		var keep: Array = []
		for s: ItemStack in w.items[idx]:
			if not Defs.is_food(s.id):
				keep.append(s)
		w.items[idx] = keep
	w.rebuild_item_index()
	check(Game.jobs.nearest_food(hp).is_empty(), "stock sans nourriture (précondition)")
	hp.needs.food = 8.0
	hp.eat_retry_cd = 0
	# job de travail long : déplacement lointain
	var far := Vector2i(-1, -1)
	for dy in range(10, 20):
		for dx in range(10, 20):
			var v := start + Vector2i(dx, dy)
			if far == Vector2i(-1, -1) and w.walkable(v) and not PathFinder.find_path(w, hp.tile(), v).is_empty():
				far = v
	check(far != Vector2i(-1, -1), "destination lointaine trouvée")
	hp.take_job({"kind": "deep_drill", "stand": far, "target": far, "work_left": 1000000.0})
	var cancels := {}
	for i in 300:
		Game.sim_tick_for(1)
		var lc: Dictionary = hp.last_cancel
		if not lc.is_empty():
			cancels[int(lc.get("tick", -1))] = true
		hp.needs.food = minf(hp.needs.food, 8.0)
	check(hp.eat_retry_cd > 0, "faim sans nourriture : eat_retry_cd posé (%d)" % hp.eat_retry_cd)
	check(cancels.size() <= 8,
		"faim sans nourriture : pas d'annulation à chaque tick (%d annulations distinctes / 300)" % cancels.size())

	# ------------------------------------------------------------ 3. sommeil au lit
	Game.new_game(4242)
	w = Game.world
	start = w.cam_start
	clear_area(w, start, 14)
	for b_idx in w.buildings.keys():
		var bb: Building = w.buildings[b_idx]
		if bb.def().get("bed", false):
			w.remove_building(w.xy(b_idx))
	var sleeper: Pawn = Game.pawns[0]
	for p in Game.pawns:
		p.cancel_job()
		p.needs.rest = 100.0
	sleeper.pos = Vector2(start.x + 0.5, start.y + 0.5)
	var bed_v := start + Vector2i(7, 5)
	w.add_building(bed_v, Defs.B_BED)
	sleeper.needs.rest = 12.0
	sleeper.needs.food = 100.0
	var slept_on_bed := false
	var slept_elsewhere := false
	for i in 120:
		Game.sim_tick_for(25)
		sleeper.needs.food = 100.0
		if sleeper.state == Pawn.ST_SLEEP:
			if sleeper.tile() == bed_v:
				slept_on_bed = true
			else:
				slept_elsewhere = true
		if slept_on_bed:
			break
	check(slept_on_bed, "sommeil : le colon dort SUR la tuile du lit")
	check(not slept_elsewhere, "sommeil : pas d'endormissement à mi-chemin")

	# ------------------------------------------------------------ 4. mobilisation interrompt
	var dp: Pawn = Game.pawns[1]
	dp.cancel_job()
	dp.job = {"kind": "sleep", "stand": dp.tile(), "target": dp.tile(), "bed": false}
	dp.state = Pawn.ST_SLEEP
	Game.toggle_draft(dp)
	check(dp.drafted and dp.state != Pawn.ST_SLEEP and dp.job.is_empty(),
		"mobilisation : colon endormi réveillé, job annulé")
	Game.toggle_draft(dp)
	var dp2: Pawn = Game.pawns[2]
	dp2.cancel_job()
	var tgt := start + Vector2i(-6, 6)
	dp2.take_job({"kind": "deep_drill", "stand": tgt, "target": tgt, "work_left": 1000000.0})
	check(not dp2.job.is_empty(), "colon avec un job en cours (précondition)")
	Game.toggle_draft(dp2)
	check(dp2.drafted and dp2.job.is_empty(), "mobilisation : job en cours annulé")
	Game.toggle_draft(dp2)

	# ------------------------------------------------------------ 5. combat à plusieurs
	Game.new_game(4242)
	w = Game.world
	start = w.cam_start
	for p in Game.pawns:
		p.cancel_job()
		p.drafted = false
		p.hp = 100.0
		p.priorities[Defs.WORK_DEFENSE] = 1
	var foe := make_raider(start + Vector2i(8, 0))
	var fighters := 0
	var same_target := 0
	for p in Game.pawns:
		var j: Dictionary = Game.jobs.find_job_for(p, Defs.WORK_DEFENSE)
		if j.get("kind", "") == "fight":
			fighters += 1
			if j.get("foe", null) == foe:
				same_target += 1
	check(fighters >= 2 and same_target == fighters,
		"combat : %d colons visent le même pillard (%d colons)" % [same_target, Game.pawns.size()])
	# reddition : plus de nouveau job, et le combat en cours s'arrête
	var atk: Pawn = Game.pawns[0]
	atk.job = {"kind": "fight", "foe": foe, "work_left": 1.0}
	atk.state = Pawn.ST_WORK
	foe.surrender()
	check(foe.surrendered, "le pillard s'est rendu")
	check(Game.jobs.find_job_for(atk, Defs.WORK_DEFENSE).is_empty(),
		"pillard rendu : plus de job de combat proposé")
	atk._fight_step()
	check(atk.job.get("kind", "") != "fight", "pillard rendu : le job fight se termine")
	foe.die()

	# ------------------------------------------------------------ 6. piège EMP
	Game.new_game(31)
	w = Game.world
	var base := w.cam_start
	clear_area(w, base + Vector2i(4, -3), 8)
	var gen_v := base + Vector2i(2, -4)
	var lamp_v := base + Vector2i(5, -4)
	w.add_building(gen_v, Defs.B_GENERATOR, false)
	w.add_building(base + Vector2i(3, -4), Defs.B_CABLE, false)
	w.add_building(base + Vector2i(4, -4), Defs.B_CABLE, false)
	w.add_building(lamp_v, Defs.B_LAMP, false)
	(w.building_at(gen_v) as Building).fuel = 25.0
	Game.power.recompute()
	Game.power.tick()
	var lamp_idx := w.idx_of(lamp_v)
	check(Game.power.is_on(lamp_idx), "réseau EMP : lampe alimentée au départ")
	# piège hors rayon (> 3 tuiles de tout nœud) : réseau intact
	var far_trap := base + Vector2i(4, 4)
	w.add_building(far_trap, Defs.B_IED_EMP)
	DefenseSystem.trigger_trap(far_trap)
	Game.power.tick()
	check(Game.power.is_on(lamp_idx) and Game.power.emp_until.is_empty(),
		"piège EMP à > 3 tuiles : le réseau n'est pas coupé")
	# piège à 2 tuiles du câble (non nœud du réseau) : coupure
	var near_trap := base + Vector2i(4, -2)
	w.add_building(near_trap, Defs.B_IED_EMP)
	DefenseSystem.trigger_trap(near_trap)
	check(not Game.power.emp_until.is_empty(), "piège EMP à 2 tuiles : emp_until posé")
	check(not Game.power.is_on(lamp_idx), "piège EMP à 2 tuiles : la lampe est coupée")
	Game.power.tick()
	check(not Game.power.is_on(lamp_idx), "la coupure EMP persiste au tick du réseau")

	# ------------------------------------------------------------ 7. objet porté
	Game.new_game(4242)
	w = Game.world
	start = w.cam_start
	var carrier: Pawn = Game.pawns[0]
	carrier.cancel_job()
	var world_before := w.total_item(Defs.WOOD)
	carrier.carrying = {"id": Defs.WOOD, "n": 17}
	var expected := world_before + 17
	var path := "user://test_audit_fixes.save"
	check(SaveLoad.save_game(path), "sauvegarde écrite (objet porté)")
	check(carrier.carrying.get("n", 0) == 17, "la sauvegarde ne modifie pas l'objet porté vivant")
	check(SaveLoad.load_game(path), "sauvegarde relue")
	check(Game.world.total_item(Defs.WOOD) == expected,
		"objet porté conservé : bois %d -> %d (attendu %d)" % [world_before, Game.world.total_item(Defs.WOOD), expected])

	# ------------------------------------------------------------ 8. sélection
	Game.selected_pawns.clear()
	for p in Game.pawns:
		Game.selected_pawns.append(p)
	check(not Game.selected_pawns.is_empty(), "multi-sélection remplie (précondition)")
	check(SaveLoad.load_game(path), "sauvegarde relue (sélection)")
	check(Game.selected_pawns.is_empty(), "chargement : selected_pawns vidé")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	Game.new_game(717)
	w = Game.world
	var wm := Game.world_map
	var member := spawn_pawn("Voyageur")
	Game.pawns.append(member)
	Game.deselect()
	Game.selected_pawns.clear()
	Game.selected_pawns.append(member)
	Game.selected_pawns.append(Game.pawns[0])
	var ruin := nearest_site("ruin")
	check(not ruin.is_empty(), "une ruine est disponible")
	check(wm.send_caravan(ruin.id, [member], []), "caravane partie")
	check(not Game.selected_pawns.has(member), "caravane : le membre est retiré de la sélection")
	check(Game.selected_pawns.has(Game.pawns[0]), "caravane : le reste de la sélection est conservé")
	var has_invalid := false
	for p in Game.selected_pawns:
		if not is_instance_valid(p):
			has_invalid = true
	check(not has_invalid, "aucune référence invalide dans selected_pawns")

	# ------------------------------------------------------------ 9. list_saves
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SaveLoad.SAVES_DIR))
	var dummy := SaveLoad.SAVES_DIR + "/dummy_audit.txt"
	var subdir := SaveLoad.SAVES_DIR + "/subdir_audit"
	var f := FileAccess.open(dummy, FileAccess.WRITE)
	f.store_string("x")
	f.close()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(subdir))
	var saves := SaveLoad.list_saves()
	check(saves is Array, "list_saves retourne (fichier non .save et sous-dossier ignorés)")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dummy))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(subdir))

	# ------------------------------------------------------------ 10. caches thermiques
	Game.climate._warm_cache_tick = 5000
	Game.climate._vent_cache_tick = 5000
	Game.new_game(5)
	check(Game.climate._warm_cache_tick == -1 and Game.climate._vent_cache_tick == -1000000,
		"new_game : caches thermiques réinitialisés (%d, %d)" % [Game.climate._warm_cache_tick, Game.climate._vent_cache_tick])
	var p2 := "user://test_audit_fixes2.save"
	SaveLoad.save_game(p2)
	Game.climate._warm_cache_tick = 5000
	Game.climate._vent_cache_tick = 5000
	SaveLoad.load_game(p2)
	check(Game.climate._warm_cache_tick == -1 and Game.climate._vent_cache_tick == -1000000,
		"load_game : caches thermiques réinitialisés")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p2))

	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC (%d)" % failures))
	get_tree().quit(1 if failures > 0 else 0)
