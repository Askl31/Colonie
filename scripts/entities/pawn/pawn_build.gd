class_name PawnBuild
extends RefCounted
## Construction, sols, nettoyage, forage profond.
## Module de Pawn : le code est déplacé tel quel depuis pawn.gd ; l'état reste sur le colon
## (référence `p`), qui garde des méthodes de délégation pour l'API publique.

var p: Pawn


func _init(pawn: Pawn) -> void:
	p = pawn


# ---------------------------------------------------------------- construction

func _build_arrive() -> void:
	## Arrivée dans le cycle de construction : fetch (sur la pile) / deliver (au plan).
	var world := Game.world
	var b: Building = Game.world.building_at(p.job.target)
	if b == null or not b.blueprint:
		p.cancel_job()
		return
	match p.job.get("mode", ""):
		"fetch":
			_pickup_items(p.job.src, p.job.item_id, int(p.job.take))
			if p.carrying.is_empty():
				p.cancel_job()
				p.idle_since = Game.tick - 600
				return
			if p._start_path_to(p.job.target, true):
				p.job["mode"] = "deliver"
				p.state = Pawn.ST_MOVE
			else:
				p.cancel_job()
		"deliver":
			if not p.carrying.is_empty() and b.cost_missing().has(p.carrying.id):
				var missing: Dictionary = b.cost_missing()
				var have: int = int(minf(p.carrying.n, missing[p.carrying.id]))
				# vague 15 : livraison d'un meuble démonté → qualité conservée
				if b.minified and p.carrying.id == "minified_" + b.def_id:
					b.minified_quality = int(p.carrying.get("quality", -1))
				b.delivered[p.carrying.id] = b.delivered.get(p.carrying.id, 0) + have
				p.carrying.n -= have
				if p.carrying.n <= 0:
					p.carrying = {}
				world.mark_dirty(p.job.target)
			elif not p.carrying.is_empty():
				p.drop_carrying()
			if b.cost_missing().is_empty():
				_build_construct()
				return
			_fetch_for(b)
		_:
			# première arrivée au plan
			if b.cost_missing().is_empty():
				_build_construct()
			else:
				_fetch_for(b)

func _fetch_for(b: Building) -> void:
	## Cherche la pile la plus proche d'un matériau manquant et y envoie le pion.
	var world := Game.world
	var missing: Dictionary = b.cost_missing()
	var item_id: String = missing.keys()[0]
	var src: Dictionary = Game.jobs.nearest_stack(p, item_id)
	if src.is_empty():
		# aucun matériau accessible : chantier mis de côté comme une cible
		# inaccessible, sinon le bâtisseur le reprend à chaque tick et ne fait
		# plus aucun autre travail
		var bt: Vector2i = p.job.get("target", Vector2i(-1, -1))
		p.cancel_job()
		p.idle_since = Game.tick - 600
		if bt.x >= 0:
			Game.jobs.mark_unreachable(p, {"kind": "build", "target": bt})
		return
	if not world.reserve(p._m_needs._rkey(src.target), p.id):
		p.cancel_job()
		return
	p.job["item_id"] = item_id
	p.job["take"] = missing[item_id]
	p.job["src"] = src.target
	if p._start_path_to(src.target):
		p.job["mode"] = "fetch"
		p.state = Pawn.ST_MOVE
	else:
		p.cancel_job()
		Game.jobs.mark_unreachable(p, {"kind": "fetch_item", "target": src.target})

func _pickup_items(t: Vector2i, item_id: String, count: int) -> void:
	var q := -1
	for s: ItemStack in Game.world.items_at(t):
		if s.id == item_id and s.n > 0:
			q = s.quality
			break
	var got := Game.world.take_items(t, item_id, count)
	if got > 0:
		p.carrying = {"id": item_id, "n": got, "quality": q}   # vague 15 : qualité portée
		Game.world.mark_dirty(t)

func _build_construct() -> void:
	var b: Building = Game.world.building_at(p.job.target)
	if b == null or not b.blueprint:
		p.cancel_job()
		return
	p.job["mode"] = "construct"
	p.state = Pawn.ST_WORK
	p.job.work_left = b.work_left

func _build_work_tick() -> void:
	# surcharge de _work_step pour la construction : progression persistée sur le plan
	var b: Building = Game.world.building_at(p.job.target)
	if b == null or not b.blueprint:
		p.cancel_job()
		return
	b.work_left -= p.work_speed(Defs.SK_BUILD)
	Game.world.mark_dirty(p.job.target)
	if b.work_left <= 0.0:
		b.blueprint = false
		Game.world.blueprint_done(p.job.target.y * Game.world.w + p.job.target.x)
		b.hp = b.def().hp
		if b.minified and b.minified_quality >= 0:
			# vague 15 : réinstallation d'un meuble démonté — la qualité
			# d'origine est conservée (pas de nouveau tirage)
			b.quality = b.minified_quality
			if b.def().get("qualifiable", false):
				b.hp = maxi(20, roundi(float(b.def().hp) * (0.85 + 0.15 * float(b.quality))))
		elif b.def().get("qualifiable", false):
			var q := clampi(int(p.skill_lv(Defs.SK_BUILD) * 0.55) + Game.rng_event.randi_range(-2, 3), 0, 5)
			b.quality = q
			b.hp = maxi(20, roundi(float(b.def().hp) * (0.85 + 0.15 * float(q))))
			Game.spawn_float_text(p.pos * Defs.TILE + Vector2(0, -24),
				Defs.quality_name(q), Defs.quality_color(q))
		Game.world.mark_dirty(p.job.target)
		# un bâtiment élec vient d'être achevé : réseau à recalculer (vague 5)
		if Game.power != null:
			Game.power.mark_dirty()
		p._m_identity.gain_xp(Defs.SK_BUILD, 80.0)
		p.add_thought("built_something", 0.8)
		# sécurité : personne ne doit rester emmuré sur la tuile
		for pp in Game.pawns:
			if pp != p and pp.tile() == p.job.target:
				var free := Game.world.free_adjacent(p.job.target)
				if free != Vector2i(-1, -1):
					pp.pos = Vector2(free.x + 0.5, free.y + 0.5)
					pp.cancel_job()
					pp.drop_carrying()
		p._m_work.finish_job()

# ---------------------------------------------------------------- sols & nettoyage (vague 11)

func _floor_cost_missing(fp: Dictionary) -> Dictionary:
	## Matériaux encore manquants sur un chantier de sol.
	var out := {}
	for item_id in Defs.FLOORS[int(fp.floor_id)].cost:
		var need: int = int(Defs.FLOORS[int(fp.floor_id)].cost[item_id]) \
				- int(fp.delivered.get(item_id, 0))
		if need > 0:
			out[item_id] = need
	return out

func _floor_fetch(fp: Dictionary) -> void:
	## Envoie le pion chercher le premier matériau manquant du chantier de sol.
	var missing := _floor_cost_missing(fp)
	if missing.is_empty():
		p.cancel_job()
		return
	var item_id: String = missing.keys()[0]
	var src: Dictionary = Game.jobs.nearest_stack(p, item_id)
	if src.is_empty():
		# aucun matériau accessible : chantier mis de côté comme une cible
		# inaccessible, sinon le bâtisseur le reprend à chaque tick et ne fait
		# plus aucun autre travail
		var bt: Vector2i = p.job.get("target", Vector2i(-1, -1))
		p.cancel_job()
		p.idle_since = Game.tick - 600
		if bt.x >= 0:
			Game.jobs.mark_unreachable(p, {"kind": "build", "target": bt})
		return
	if not Game.world.reserve(p._m_needs._rkey(src.target), p.id):
		p.cancel_job()
		return
	p.job["item_id"] = item_id
	p.job["take"] = missing[item_id]
	p.job["src"] = src.target
	if p._start_path_to(src.target):
		p.job["mode"] = "fetch"
		p.state = Pawn.ST_MOVE
	else:
		p.cancel_job()

func _floor_arrive() -> void:
	## Cycle du chantier de sol : chercher → livrer → poser.
	var fp: Dictionary = Game.world.floor_plan_at(p.job.target)
	if fp.is_empty():
		p.cancel_job()
		return
	match p.job.get("mode", ""):
		"fetch":
			_pickup_items(p.job.src, p.job.item_id, int(p.job.take))
			if p.carrying.is_empty():
				p.cancel_job()
				p.idle_since = Game.tick - 600
				return
			if p._start_path_to(p.job.target, true):
				p.job["mode"] = "deliver"
				p.state = Pawn.ST_MOVE
			else:
				p.cancel_job()
		"deliver":
			if not p.carrying.is_empty() and _floor_cost_missing(fp).has(p.carrying.id):
				var have: int = int(minf(p.carrying.n, _floor_cost_missing(fp)[p.carrying.id]))
				var delivered: Dictionary = fp.delivered
				delivered[p.carrying.id] = int(delivered.get(p.carrying.id, 0)) + have
				fp.delivered = delivered
				p.carrying.n -= have
				if p.carrying.n <= 0:
					p.carrying = {}
				Game.world.mark_dirty(p.job.target)
			elif not p.carrying.is_empty():
				p.drop_carrying()
			if _floor_cost_missing(fp).is_empty():
				p.job["mode"] = "work"
				p.state = Pawn.ST_WORK
			else:
				_floor_fetch(fp)
		_:
			if _floor_cost_missing(fp).is_empty():
				p.job["mode"] = "work"
				p.state = Pawn.ST_WORK
			else:
				_floor_fetch(fp)

func _floor_work_tick() -> void:
	var fp: Dictionary = Game.world.floor_plan_at(p.job.target)
	if fp.is_empty():
		p.cancel_job()
		return
	fp.work_left = float(fp.work_left) - p.work_speed(Defs.SK_BUILD)
	Game.world.mark_dirty(p.job.target)
	if float(fp.work_left) <= 0.0:
		Game.world.set_floor(p.job.target, int(fp.floor_id))
		Game.world.remove_floor_plan(p.job.target)
		p._m_identity.gain_xp(Defs.SK_BUILD, 40.0)
		p.add_thought("built_something", 0.4)
		p._m_work.finish_job()

func _clean_work_tick() -> void:
	var f: Dictionary = Game.world.filth_at(p.job.target)
	if f.is_empty():
		p._m_work.finish_job()
		return
	f.amt = float(f.amt) - 12.0 * p.work_speed("")
	Game.world.mark_dirty(p.job.target)
	if float(f.amt) <= 0.0:
		Game.world.clean_filth(p.job.target)
		p._m_work.finish_job()

# ---------------------------------------------------------------- forage profond (vague 12)

func _deep_drill_work_tick() -> void:
	## Actionner la foreuse profonde : la cible est la tuile de la foreuse
	## (le filon doit rester révélé et alimenté). Un minerai sort à la fin.
	var world := Game.world
	var t: Vector2i = p.job.get("target", p.tile())
	var b: Building = world.building_at(t)
	if b == null or b.blueprint or b.def_id != Defs.B_DEEP_DRILL:
		p.cancel_job()
		return
	if Game.power != null and not Game.power.is_on(world.idx_of(t)):
		p.cancel_job()
		return
	var d: Dictionary = world.deep.get(world.idx_of(t), {})
	if d.is_empty() or not d.get("revealed", false) or int(d.get("qty", 0)) <= 0:
		p.cancel_job()
		return
	p.job.work_left -= p.work_speed(Defs.SK_MINE)
	if p.job.work_left <= 0.0:
		p._m_work.finish_job()
