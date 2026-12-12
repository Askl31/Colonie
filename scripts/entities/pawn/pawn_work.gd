class_name PawnWork
extends RefCounted
## Travail : ticks de métier, désignations, compétences, fin de tâche, travaux d'animaux.
## Module de Pawn : le code est déplacé tel quel depuis pawn.gd ; l'état reste sur le colon
## (référence `p`), qui garde des méthodes de délégation pour l'API publique.

var p: Pawn


func _init(pawn: Pawn) -> void:
	p = pawn


# ---------------------------------------------------------------- travail

func _work_step() -> void:
	var kind: String = p.job.get("kind", "")
	match kind:
		"build":
			p._m_build._build_work_tick()
			return
		"build_floor":
			p._m_build._floor_work_tick()
			return
		"clean":
			p._m_build._clean_work_tick()
			return
		"deep_drill":
			p._m_build._deep_drill_work_tick()
			return
		"cook":
			p._m_craft._cook_work_tick()
			return
		"tend":
			p._m_medical._tend_work_tick()
			return
		"joy":
			p._m_needs._joy_work_tick()
			return
		"drug":
			p._m_needs._drug_work_tick()
			return
		"craft":
			p._m_craft._craft_work_tick()
			return
		"tame", "train_animal", "collect_product", "slaughter":
			_animal_job_step()
			return
		"research":
			p._m_craft._research_work_tick()
			return
		"firefight":
			p._m_craft._firefight_work_tick()
			return
		"loot":
			if not _desig_job_valid("loot"):
				p.cancel_job()
				return
			p.job.work_left -= p.work_speed(_skill_for("loot"))
			if p.job.work_left <= 0.0:
				finish_job()
		"destroy_hive":
			var ht: Vector2i = p.job.get("target", p.tile())
			var hb: Building = Game.world.building_at(ht)
			if hb == null or not hb.def().get("hive", false):
				finish_job()
				return
			if Game.tick % 35 == 0:
				var hdmg := 14.0 + p.skill_lv(Defs.SK_MELEE) * 1.5
				Game.world.damage_building(ht, hdmg)
				p._m_identity.gain_xp(Defs.SK_MELEE, 12.0)
				if Game.world.building_at(ht) == null:
					Game.toast_requested.emit("Une ruche d'insectes a été détruite !")
					finish_job()
			return
	var skill := _skill_for(kind)
	# vérifier que la cible et l'ordre existent toujours
	match kind:
		"chop", "harvest":
			if not _desig_job_valid(kind):
				p.cancel_job()
				return
		"harvest_crop":
			if Game.world.plant_at(p.job.target) == null:
				p.cancel_job()
				return
		"sow":
			var sow_p: Plant = Game.world.plant_at(p.job.target)
			if sow_p != null and sow_p.def_id != Defs.P_GRASS:
				p.cancel_job()
				return
		"mine", "deconstruct", "deconstruct_floor":
			if not _desig_job_valid(kind):
				p.cancel_job()
				return
		"clean":
			if Game.world.filth_at(p.job.target).is_empty():
				p.cancel_job()
				return
	p.job.work_left -= p.work_speed(skill)
	if p.job.work_left <= 0.0:
		finish_job()

func _desig_job_valid(kind: String) -> bool:
	var w := Game.world
	var t: Vector2i = p.job.get("target", p.tile())
	match kind:
		"chop", "harvest":
			return w.plant_at(t) != null and w.is_designated(kind, t)
		"mine":
			var mb: Building = w.building_at(t)
			return mb != null and mb.natural and w.is_designated("mine", t)
		"deconstruct":
			var db: Building = w.building_at(t)
			return db != null and not db.natural and not db.blueprint and w.is_designated("deconstruct", t)
		"deconstruct_floor":
			return w.floor_at(t) >= 0 and w.is_designated("deconstruct", t)
		"loot":
			var lb: Building = w.building_at(t)
			return lb != null and lb.def().get("loot", false) and w.is_designated("loot", t)
	return true

func _skill_for(kind: String) -> String:
	match kind:
		"build", "deconstruct", "build_floor", "deconstruct_floor":
			return Defs.SK_BUILD
		"mine", "loot", "deep_drill":
			return Defs.SK_MINE
		"chop", "harvest", "sow", "harvest_crop":
			return Defs.SK_PLANT
		"firefight":
			return ""
		"cook":
			return Defs.SK_COOK
		"fight", "destroy_hive":
			return Defs.SK_SHOOT if not p.weapon.is_empty() else Defs.SK_MELEE
		"tend":
			return Defs.SK_MED
		"research":
			return Defs.SK_INTELLECT
		"tame", "train_animal", "collect_product", "slaughter":
			return Defs.SK_ANIMALS
		"craft":
			return Defs.RECIPES.get(p.job.get("recipe", ""), {}).get("skill", Defs.SK_BUILD)
	return ""

# ---------------------------------------------------------------- travaux animaux (vague 6)

func _animal_job_step() -> void:
	## Apprivoiser, dresser, traire/tondre, abattre : rejoindre l'animal
	## (il bouge), puis travailler dessus. Un animal désignateur disparu ou
	## déjà pris en charge annule le job.
	var a: Animal = p.job.get("animal", null)
	var kind: String = p.job.get("kind", "")
	if a == null or a.dead:
		p.cancel_job()
		return
	match kind:
		"tame":
			if a.tamed or not a.tame_flag:
				p.cancel_job()
				return
		"train_animal":
			if not a.tamed or a.trained(p.job.get("action", "")):
				p.cancel_job()
				return
		"collect_product":
			if not a.tamed or a.product_ready.is_empty():
				p.cancel_job()
				return
		"slaughter":
			if not a.slaughter_flag:
				p.cancel_job()
				return
	var dist: float = p.pos.distance_to(a.pos)
	if dist > 1.8:
		# poursuite douce : re-path si la bête a bougé
		var at := a.tile()
		if p.path_i >= p.path.size() \
				or (p.path.size() > 0 and Vector2i(floori(p.path[p.path.size() - 1].x),
					floori(p.path[p.path.size() - 1].y)).distance_to(at) >= 4):
			if not p._start_path_to(at, true):
				p.cancel_job()
				Game.jobs.mark_unreachable(p, {"kind": kind, "target": at})
				return
		p._move_step()
		return
	# à portée : travailler
	p.job.work_left -= p.work_speed(Defs.SK_ANIMALS)
	if kind == "slaughter":
		Game.world.mark_dirty(a.tile())
	if p.job.work_left <= 0.0:
		finish_job()

func _animal_finish() -> void:
	## Effet du travail animal achevé (appelé depuis finish_job).
	var a: Animal = p.job.get("animal", null)
	if a == null or a.dead:
		return
	match p.job.get("kind", ""):
		"tame":
			# la bouchée d'appât fait progresser l'apprivoisement
			var item_id: String = p.carrying.get("id", "")
			if item_id.is_empty() or not Defs.is_food(item_id):
				a.tame_flag = true   # plus d'appât : à retenter
				return
			p.carrying = {}
			var skill_f: float = 0.5 + p.skill_lv(Defs.SK_ANIMALS) * 0.05
			a.tame_progress += a.def().get("tame_diff", 10.0) * skill_f
			p._m_identity.gain_xp(Defs.SK_ANIMALS, 50.0)
			Game.spawn_float_text(a.pos * Defs.TILE + Vector2(0, -18),
				"…", Color(0.75, 0.85, 1.0))
			if a.tame_progress >= 100.0:
				a.tamed = true
				a.tame_flag = false
				a.tame_progress = 100.0
				a.aname = Defs.ANIMAL_NAMES[Game.rng_event.randi() % Defs.ANIMAL_NAMES.size()]
				a.master = p
				a.product_cd = Game.tick + 100
				p.add_thought("bonded", 2.0)
				p.add_thought("tamed_animal", 1.0)
				Game.toast_requested.emit("%s a apprivoisé un %s : « %s » !"
					% [p.pname.split(" ")[0], a.def().name.to_lower(), a.aname])
				Game.stats_changed.emit()
		"train_animal":
			var action: String = p.job.get("action", "")
			var skill_f: float = 0.5 + p.skill_lv(Defs.SK_ANIMALS) * 0.055
			a.gain_train(action, (9.0 + p.skill_lv(Defs.SK_ANIMALS) * 0.6) * skill_f)
			p._m_identity.gain_xp(Defs.SK_ANIMALS, 40.0)
			if a.master == null:
				a.master = p
			if a.trained(action):
				Game.toast_requested.emit("%s a achevé le dressage « %s » de %s."
					% [p.pname.split(" ")[0], Defs.TRAINABLE[action].name, a.display_name()])
		"collect_product":
			var here := p.tile()
			for item_id in a.product_ready:
				var n: int = int(a.product_ready[item_id])
				if n > 0:
					Game.world.add_item(here, item_id, n)
					p._m_identity.gain_xp(Defs.SK_ANIMALS, 30.0)
			a.product_ready.clear()
		"slaughter":
			a.slaughter_flag = false
			a.die(true)
			p._m_identity.gain_xp(Defs.SK_ANIMALS, 40.0)

func finish_job() -> void:
	var kind: String = p.job.get("kind", "")
	var world := Game.world
	match kind:
		"chop":
			var pp: Plant = world.plant_at(p.job.target)
			if pp != null:
				for item_id in pp.def().yield:
					var n: int = roundi(pp.def().yield[item_id] * pp.yield_scale())
					world.add_item(p.job.target, item_id, n)
				world.remove_plant(p.job.target)
				p._m_identity.gain_xp(Defs.SK_PLANT, 60.0)
				p.add_thought("chopped", 0.6)
		"mine":
			var b: Building = world.building_at(p.job.target)
			if b != null:
				for item_id in b.def().yield:
					world.add_item(p.job.target, item_id, b.def().yield[item_id])
				world.remove_building(p.job.target)
				p._m_identity.gain_xp(Defs.SK_MINE, 70.0)
				p.add_thought("mined", 0.6)
		"deep_drill":
			var di := world.idx_of(p.job.target)
			var dd: Dictionary = world.deep.get(di, {})
			if not dd.is_empty() and int(dd.get("qty", 0)) > 0:
				dd["qty"] = int(dd.qty) - 1
				world.deep[di] = dd
				var drop := world.free_adjacent(p.job.target)
				if drop == Vector2i(-1, -1):
					drop = p.job.target
				world.add_item(drop, dd.id, 1)
				p._m_identity.gain_xp(Defs.SK_MINE, 25.0)
				p.add_thought("mined", 0.3)
				if int(dd.qty) <= 0:
					world.deep.erase(di)
			world.mark_dirty(p.job.target)
		"harvest":
			var pp: Plant = world.plant_at(p.job.target)
			if pp != null:
				for item_id in pp.def().yield:
					world.add_item(p.job.target, item_id, roundi(pp.def().yield[item_id] * pp.yield_scale()))
				if pp.def().get("regrow", false):
					pp.growth = 0.25
					world.undesignate("harvest", p.job.target)
				else:
					world.remove_plant(p.job.target)
				p._m_identity.gain_xp(Defs.SK_PLANT, 50.0)
		"harvest_crop":
			var pp: Plant = world.plant_at(p.job.target)
			if pp != null:
				for item_id in pp.def().yield:
					world.add_item(p.job.target, item_id, pp.def().yield[item_id])
				world.remove_plant(p.job.target)
				p._m_identity.gain_xp(Defs.SK_PLANT, 60.0)
				p.add_thought("harvested", 0.6)
		"sow":
			var old: Plant = world.plant_at(p.job.target)
			if old != null and old.def_id == Defs.P_GRASS:
				world.remove_plant(p.job.target)
			# un bassin hydroponique (vague 5) porte la plante : tuile non
			# franchissable mais semable
			var hb: Building = world.building_at(p.job.target)
			var sowed := world.walkable(p.job.target) \
					or (hb != null and hb.def_id == Defs.B_HYDRO)
			if sowed and not world.can_plant_at(p.job.target):
				sowed = false   # vague 11 : pas de culture sous un sol artificiel
			if world.plant_at(p.job.target) == null and sowed:
				world.add_plant(p.job.target, p.job.get("plant_id", Defs.P_RICE), 0.02)
				p._m_identity.gain_xp(Defs.SK_PLANT, 40.0)
		"deconstruct":
			var b: Building = world.building_at(p.job.target)
			if b != null:
				# vague 15 : un meuble minifiable se démonte en item
				# réinstallable (qualité conservée) au lieu d'être détruit
				var mid := "minified_" + b.def_id if b.def().get("minifiable", false) else ""
				if not mid.is_empty():
					world.add_item(p.job.target, mid, 1, b.quality)
				else:
					for item_id in b.def().get("cost", {}):
						world.add_item(p.job.target, item_id, int(b.def().cost[item_id] * 0.5))
				world.remove_building(p.job.target)
				p._m_identity.gain_xp(Defs.SK_BUILD, 50.0)
		"deconstruct_floor":
			var fl: int = world.floor_at(p.job.target)
			if fl >= 0:
				for item_id in Defs.FLOORS[fl].cost:
					world.add_item(p.job.target, item_id, int(Defs.FLOORS[fl].cost[item_id] * 0.5))
				world.set_floor(p.job.target, Defs.FLOOR_NONE)
				p._m_identity.gain_xp(Defs.SK_BUILD, 30.0)
		"haul":
			p._m_identity.gain_xp("hauling", 20.0)
		"joy":
			var jb: Building = world.building_at(p.job.get("target", p.tile()))
			if jb != null:
				p.add_thought(jb.def().get("thought", "entertained"), 0.9)
		"craft":
			p._m_craft._craft_finish()
		"tame", "train_animal", "collect_product", "slaughter":
			_animal_finish()
		"firefight":
			pass  # géré dans _firefight_work_tick
		"loot":
			p._m_craft._loot_finish()
		"research":
			pass  # géré dans _research_work_tick (libère le banc)
		"build":
			pass  # géré dans _build_arrive / _build_construct
		"build_floor":
			pass  # géré dans _floor_arrive / _floor_work_tick
		"clean":
			pass  # géré dans _clean_work_tick
		"cook":
			pass  # géré dans _cook_arrive
		"eat", "sleep", "fight", "tend", "flee", "":
			pass
	p._release_reservations()
	p.job = {}
	p.path = PackedVector2Array()
	p.state = Pawn.ST_IDLE
	p.idle_since = Game.tick
