class_name PawnCraft
extends RefCounted
## Fabrication (bills), cuisine, recherche, lutte anti-incendie, fouille.
## Module de Pawn : le code est déplacé tel quel depuis pawn.gd ; l'état reste sur le colon
## (référence `p`), qui garde des méthodes de délégation pour l'API publique.

var p: Pawn


func _init(pawn: Pawn) -> void:
	p = pawn


# ---------------------------------------------------------------- fabrication (bills)

func _craft_arrive() -> void:
	## Cycle de fabrication : apporter les ingrédients sur le poste, puis
	## travailler jusqu'à l'objet fini (qualité selon compétence + inspiration).
	var rid: String = p.job.get("recipe", "")
	var bench: Vector2i = p.job.get("bench", p.job.get("target", p.tile()))
	if rid.is_empty() or not Defs.RECIPES.has(rid) \
			or Game.world.building_at(bench) == null:
		p.cancel_job()
		return
	match p.job.get("mode", ""):
		"fetch":
			Game.world.unreserve(p._m_needs._rkey(p.job.get("target", p.tile())))
			p._m_build._pickup_items(p.job.get("target", p.tile()), p.job.item_id, int(p.job.take))
			if p.carrying.is_empty():
				p.cancel_job()
				return
			if p._start_path_to(bench, true):
				p.job["mode"] = "deliver"
				p.job["stand"] = bench
				p.state = Pawn.ST_MOVE
			else:
				p.cancel_job()
		"deliver":
			# dépose l'ingrédient sur le poste puis réévalue la recette
			if not p.carrying.is_empty():
				Game.world.add_item(bench, p.carrying.id, p.carrying.n, p.carrying.get("quality", -1))
				p.carrying = {}
			var missing: Dictionary = Game.jobs._craft_missing_at(bench, rid)
			if missing.is_empty():
				p.job["mode"] = "work"
				p.job["target"] = bench
				p.job.work_left = float(Defs.RECIPES[rid].work)
				p.state = Pawn.ST_WORK
				return
			# encore un ingrédient à chercher : recommencer un cycle fetch
			for item_id in missing:
				var src: Dictionary = Game.jobs.nearest_stack(p, item_id, 1)
				if src.is_empty():
					continue
				if not Game.world.reserve(p._m_needs._rkey(src.target), p.id):
					continue
				p.job["item_id"] = item_id
				p.job["take"] = int(missing[item_id])
				p.job["target"] = src.target
				if p._start_path_to(src.target):
					p.job["mode"] = "fetch"
					p.state = Pawn.ST_MOVE
					return
			p.cancel_job()  # ingrédients introuvables : abandon du cycle
		"work":
			# commande directe de travail (ingrédients déjà là)
			p.job.work_left = float(Defs.RECIPES[rid].work)
			p.state = Pawn.ST_WORK
		_:
			p.cancel_job()

func _craft_work_tick() -> void:
	var rid: String = p.job.get("recipe", "")
	var bench: Vector2i = p.job.get("target", p.job.get("bench", p.tile()))
	if rid.is_empty() or not Defs.RECIPES.has(rid) or Game.world.building_at(bench) == null:
		p.cancel_job()
		return
	p.job.work_left -= p.work_speed(Defs.RECIPES[rid].get("skill", Defs.SK_BUILD))
	if p.job.work_left <= 0.0:
		p._m_work.finish_job()

func _craft_finish() -> void:
	## Consomme les ingrédients déposés sur le poste et fabrique le produit
	## (qualité tirée de la compétence + inspiration, si qualifiable).
	var rid: String = p.job.get("recipe", "")
	var bench: Vector2i = p.job.get("target", p.job.get("bench", p.tile()))
	var recipe: Dictionary = Defs.RECIPES.get(rid, {})
	if recipe.is_empty():
		return
	# consommer les ingrédients sur place
	for item_id in recipe.in:
		var need: int = recipe.in[item_id]
		var got: int = Game.world.take_items(bench, item_id, need)
		if got < need:
			return  # un manœuvre a chipé les ingrédients : le bill se relancera
	# produire (qualité si l'objet la porte : armes, meubles…)
	var skill_id: String = recipe.get("skill", Defs.SK_BUILD)
	for out_id in recipe.out:
		var quality := -1
		if Defs.ITEMS.get(out_id, {}).get("qualifiable", false) \
				or recipe.get("qualifiable", false):
			var roll := Game.rng_event.randi_range(-2, 3)
			quality = clampi(int(p.skill_lv(skill_id) * 0.55) + roll, 0, 5)
		Game.world.add_item(bench, out_id, int(recipe.out[out_id]), quality)
		if quality >= 0:
			Game.spawn_float_text(p.pos * Defs.TILE + Vector2(0, -24),
				Defs.quality_name(quality), Defs.quality_color(quality))
	p._m_identity.gain_xp(skill_id, 75.0)
	p.add_thought("crafted", 0.6)
	# avancer le bill
	var b: Building = Game.world.building_at(bench)
	if b != null:
		for bill in b.bills:
			if bill.recipe == rid:
				bill.done_n = int(bill.get("done_n", 0)) + 1
				break

# ---------------------------------------------------------------- recherche

func _research_work_tick() -> void:
	## Contribue au projet en cours depuis le banc ; le projet terminé
	## débloque ses contenus (bâtiments, recettes, cultures).
	var bench: Vector2i = p.job.get("target", p.tile())
	if Game.world.building_at(bench) == null \
			or not Game.world.building_at(bench).def().get("research", false):
		p.cancel_job()
		return
	if Game.research == null or Game.research.current.is_empty():
		p._m_work.finish_job()
		return
	p._m_identity.gain_xp(Defs.SK_INTELLECT, 0.06)
	var done_id: String = Game.research.add_progress(p.work_speed(Defs.SK_INTELLECT))
	if not done_id.is_empty():
		Game.toast_requested.emit("Recherche achevée : %s"
			% Defs.RESEARCH_TREE[done_id].name)
		Game.log_event("Recherche achevée : %s." % Defs.RESEARCH_TREE[done_id].name,
			"info", "research")
		Game.spawn_float_text(p.pos * Defs.TILE + Vector2(0, -26),
			Defs.RESEARCH_TREE[done_id].name, Color(0.55, 0.85, 0.95))
		p._m_work.finish_job()

# ---------------------------------------------------------------- lutte anti-incendie

func _firefight_work_tick() -> void:
	## Éteint le feu de la tuile cible : chaque passe réduit l'intensité ;
	## le feu éteint, le colon reprend ses activités.
	var world := Game.world
	var t: Vector2i = p.job.get("target", p.tile())
	var idx := world.idx_of(t)
	if not world.fires.has(idx):
		p._m_work.finish_job()
		return
	world.fires[idx] -= 220.0 * maxf(0.5, p.work_speed(Defs.SK_PLANT) * 2.0)
	if Game.tick % 90 == 0:
		Game.spawn_float_text(p.pos * Defs.TILE + Vector2(0, -22), "plash !",
			Color(0.55, 0.75, 0.95))
	if world.fires[idx] <= 0:
		world.extinguish(t)
		p._m_identity.gain_xp(Defs.SK_PLANT, 35.0)
		p._m_work.finish_job()

# ---------------------------------------------------------------- fouille (ruines)

func _loot_finish() -> void:
	## Le sarcophage s'ouvre : trésor… ou piège ancien.
	var world := Game.world
	var t: Vector2i = p.job.get("target", p.tile())
	var b: Building = world.building_at(t)
	if b == null or not b.def().get("loot", false):
		return
	world.remove_building(t)
	world.undesignate("loot", t)
	var total_silver := 0
	for entry in Defs.RUIN_LOOT:
		if Game.rng_event.randf() > float(entry.get("chance", 1.0)):
			continue
		var item_id: String = entry.keys()[0]
		if item_id == "chance":
			continue
		var rng_n: Array = entry[item_id]
		var n: int = Game.rng_event.randi_range(rng_n[0], rng_n[1])
		if item_id == Defs.SILVER:
			total_silver += n
		else:
			world.add_item(t, item_id, n)
	if total_silver > 0:
		world.add_item(t, Defs.SILVER, total_silver)
	p.add_thought("looted_treasure", 1.2)
	Game.spawn_float_text(p.pos * Defs.TILE + Vector2(0, -24),
		"trésor !", Color(1.0, 0.85, 0.4))
	p._m_identity.gain_xp(Defs.SK_MINE, 45.0)
	# piège ou danger ancien de la civilisation disparue
	if Game.rng_event.randf() < Defs.RUIN_TRAP_CHANCE:
		Combat.explode(t, 2.5, 18.0, p)
		Game.toast_requested.emit("Un piège ancien a explosé sous les yeux des fouilleurs !")
	elif Game.rng_event.randf() < 0.14:
		Game.trigger_ancient_danger(t)

# ---------------------------------------------------------------- cuisine

func _cook_arrive() -> void:
	var world := Game.world
	var fire_tile: Vector2i = p.job.get("fire", p.job.get("target", p.tile()))
	var b: Building = Game.world.building_at(fire_tile)
	if b == null or not b.def().get("cook", false) or b.blueprint:
		p.cancel_job()
		return
	match p.job.get("mode", ""):
		"fetch":
			Game.world.unreserve(p._m_needs._rkey(p.job.src))
			var want: int = p.job.take - (p.carrying.get("n", 0) if p.carrying.get("id", "") == p.job.item_id else 0)
			p._m_build._pickup_items(p.job.get("src", p.tile()), p.job.item_id, maxi(1, want))
			var have: int = p.carrying.get("n", 0) if p.carrying.get("id", "") == p.job.item_id else 0
			if have >= p.job.take:
				if p._start_path_to(p.job.fire, true):
					p.job["mode"] = "to_fire"
					p.state = Pawn.ST_MOVE
				else:
					p.cancel_job()
			else:
				# pas assez sur cette pile : abandon et re-évaluation
				p.drop_carrying()
				p.cancel_job()
		"to_fire":
			p.job["mode"] = "work"
			p.job.work_left = 650.0
			p.state = Pawn.ST_WORK
		_:
			p.cancel_job()

func _cook_work_tick() -> void:
	var fire_tile: Vector2i = p.job.get("fire", p.job.get("target", p.tile()))
	var cb: Building = Game.world.building_at(fire_tile)
	if cb == null or cb.blueprint or not cb.def().get("cook", false):
		p.cancel_job()
		return
	p.job.work_left -= p.work_speed(Defs.SK_COOK)
	if p.job.work_left <= 0.0:
		var raw: int = p.carrying.get("n", 0) if p.carrying.get("id", "") == p.job.item_id else 0
		var meals := int(raw / 3.0)
		if meals > 0:
			p.carrying.n = raw - meals * 3
			if p.carrying.n <= 0:
				p.carrying = {}
			Game.world.add_item(p.job.fire, Defs.MEAL, meals)
		p._m_identity.gain_xp(Defs.SK_COOK, 70.0)
		p.add_thought("cooked", 0.6)
		p._m_work.finish_job()
