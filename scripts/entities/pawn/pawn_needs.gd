class_name PawnNeeds
extends RefCounted
## Besoins et humeur (mise à jour), manger, dormir, loisir, drogues.
## Module de Pawn : le code est déplacé tel quel depuis pawn.gd ; l'état reste sur le colon
## (référence `p`), qui garde des méthodes de délégation pour l'API publique.

var p: Pawn


func _init(pawn: Pawn) -> void:
	p = pawn


func _update_needs() -> void:
	p.needs.food = maxf(0.0, p.needs.food - p.hunger_rate)
	if p.state == Pawn.ST_SLEEP:
		p.needs.rest = minf(100.0, p.needs.rest + 100.0 / Pawn.REST_FULL_TICKS)
		p.health.adjust_display(0.004)  # on guérit en dormant
	else:
		p.needs.rest = maxf(0.0, p.needs.rest - 100.0 / (1.25 * Defs.TICKS_PER_DAY))
	# joie : s'érode lentement (pleine → vide en ~2 jours sans loisir)
	p.needs.joy = maxf(0.0, p.needs.get("joy", 75.0) - 100.0 / (2.0 * Defs.TICKS_PER_DAY))
	# vieillissement : un an tous les 60 jours
	p.age += 1.0 / (60.0 * Defs.TICKS_PER_DAY)
	# famine
	if p.needs.food <= 0.0:
		if p.health.adjust_display(-0.004) <= 0.0:
			p.die()
	# pensées dynamiques, expiration, humeur et crises : toutes les 25 ticks
	# (la décroissance des besoins reste continue, l'humeur fluctue lentement)
	if Game.tick % 25 != 0:
		return
	if p.needs.food < 15.0:
		p.add_thought("hungry", 0.2)
	var night := Game.hour() >= 22.0 or Game.hour() < 6.0
	if p.needs.rest < 15.0 and not (night and p.has_trait("night_owl")):
		p.add_thought("tired", 0.2)
	if p.needs.get("joy", 75.0) < 15.0:
		p.add_thought("bored", 0.4)
	elif p.needs.get("joy", 75.0) > 80.0:
		p.add_thought("entertained", 0.3)
	_update_env_needs(night)
	# expiration
	for t in p.thoughts.keys():
		if p.thoughts[t].expires < Game.tick:
			p.thoughts.erase(t)
	# humeur : base + pensées + traits (offsets permanents et conditions)
	var m := 60.0 + p.trait_mood_offset
	for t in p.thoughts:
		m += Defs.THOUGHTS[t]["mood"]
	if night and p.has_trait("night_owl"):
		m += 5.0
	if p.has_trait("pyromaniac") and _near_fire():
		p.add_thought("on_fire_mood", 0.3)
	p.mood = clampf(m, 5.0, 100.0)
	# crise mentale : sous le seuil (décalé par les traits) après un délai,
	# le colon craque selon sa personnalité (voir MENTAL_BREAKS)
	if p.mood < p.break_threshold() and p.break_id.is_empty():
		if p.low_mood_since < 0:
			p.low_mood_since = Game.tick
		elif Game.tick - p.low_mood_since > Defs.TICKS_PER_HOUR:
			p.low_mood_since = -1
			p._m_mental.start_mental_break()
	else:
		p.low_mood_since = -1

func _update_env_needs(_night: bool) -> void:
	## Besoins d'environnement (vague 11) : confort, beauté, extérieur, espace.
	## Appelé toutes les 25 ticks (avec les pensées, jamais par tick).
	var w := Game.world
	var t := p.tile()
	var room: Room = w.room_at(t)
	var inside := room != null
	# Confort : qualité du lit occupé (sinon s'érode lentement)
	if p.state == Pawn.ST_SLEEP:
		var bed: Building = w.building_at(t)
		var q := 0
		if bed != null and bed.def().get("bed", false) and not bed.blueprint:
			q = bed.quality if bed.quality >= 0 else 1
		p.needs["comfort"] = clampf(p.needs.get("comfort", 70.0) + float(q) * 0.4 - 0.2, 0.0, 100.0)
	else:
		p.needs["comfort"] = maxf(0.0, p.needs.get("comfort", 70.0) - 0.008)
	# Beauté : de la salle courante, sinon du paysage
	var beauty_src: float = room.beauty() if inside else w.outdoor_beauty(t)
	p.needs["beauty"] = clampf(p.needs.get("beauty", 60.0)
			+ clampf(beauty_src, -5.0, 10.0) * 0.04, 0.0, 100.0)
	# Extérieur : monte dehors, descend dedans (mal du pays intérieur)
	if inside:
		p.needs["outdoors"] = maxf(0.0, p.needs.get("outdoors", 70.0) - 0.006)
	else:
		p.needs["outdoors"] = minf(100.0, p.needs.get("outdoors", 70.0) + 0.012)
	# Espace : taille de la salle
	if inside:
		p.needs["space"] = clampf(p.needs.get("space", 70.0)
				+ (float(room.size_tiles()) - 12.0) * 0.008, 0.0, 100.0)
	# Pensées de seuil (calibrées pour ne pas être punitives en permanence)
	if p.state == Pawn.ST_SLEEP:
		if p.needs.get("comfort", 70.0) < 15.0:
			p.add_thought("uncomfortable_bed", 0.3)
		elif p.needs.get("comfort", 70.0) > 80.0:
			p.add_thought("comfortable_bed", 0.3)
	if inside:
		if room.cleanliness() < 0.3:
			p.add_thought("dirty_surroundings", 0.4)
		if room.size_tiles() < 3:
			p.add_thought("cramped_space", 0.4)
		elif room.size_tiles() > 40:
			p.add_thought("spacious_room", 0.3)
		# cuisine dans une chambre : seulement pour qui y DORT et si la salle
		# a le rôle « cuisine » (évite de pénaliser une grande pièce mixte)
		if p.state == Pawn.ST_SLEEP and room.role == "kitchen" and room.beds() > 0:
			p.add_thought("kitchen_in_bedroom", 0.4)
	else:
		if p.needs.get("beauty", 60.0) < 10.0:
			p.add_thought("ugly_outdoors", 0.3)
		elif p.needs.get("beauty", 60.0) > 85.0:
			p.add_thought("beautiful_outdoors", 0.3)
	if p.needs.get("outdoors", 70.0) < 10.0:
		p.add_thought("cabin_fever", 0.4)
	# Maladie : haut-le-cœur (vague 11, la saleté s'accumule près des malades).
	# NB : hachage déterministe, on ne consomme PAS rng_event (les tests
	# d'intégration dépendent de la séquence d'événements).
	if (p.health.has_hediff("food_poisoning") or p.health.has_hediff("flu")) \
			and (Game.tick + p.id * 7919) % 2400 == 0:
		w.add_filth(t, Defs.FILTH_VOMIT, 20.0)

func _near_table() -> bool:
	## Une table à moins de 3 tuiles ? (pensée « a mangé sans table »)
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var b: Building = Game.world.building_at(p.tile() + Vector2i(dx, dy))
			if b != null and not b.blueprint and b.def().get("table", false):
				return true
	return false

func _near_fire() -> bool:
	## Un feu de camp ou un incendie à moins de 5 tuiles (cache 250 ticks).
	if Game.tick - p._near_fire_cache < 250:
		return p._near_fire_cache_result
	p._near_fire_cache = Game.tick
	p._near_fire_cache_result = false
	for idx in Game.world.bcat("fire"):
		var b: Building = Game.world.buildings.get(idx)
		if b != null and not b.blueprint and b.def().get("fire", false) \
				and Game.world.xy(idx).distance_to(p.tile()) <= 5:
			p._near_fire_cache_result = true
			return true
	for idx in Game.world.fires:
		if Game.world.xy(idx).distance_to(p.tile()) <= 5:
			p._near_fire_cache_result = true
			return true
	return false

# ================================================================ DROGUES (vague 14)

func take_drug(drug_id: String) -> bool:
	## Consomme une dose : hediff temporaire, joie, tolérance, risque
	## d'overdose, et dépendance si la drogue en crée.
	if not Defs.DRUGS.has(drug_id):
		return false
	var d: Dictionary = Defs.DRUGS[drug_id]
	var dur_days: float = maxf(0.2, float(d.get("duration_days", 1.0)))
	p.health.add_hediff(d.hediff, "torso", 1.0, int(dur_days * Defs.TICKS_PER_DAY))
	p.add_thought(d.hediff, dur_days * 0.5 + 0.1)
	p.needs["joy"] = minf(100.0, p.needs.get("joy", 75.0) + float(d.get("joy", 0.0)))
	p.tolerance[drug_id] = p.tolerance.get(drug_id, 0.0) + float(d.get("tolerance", 0.0))
	# overdose : chance croissante avec la tolérance accumulée
	var od: float = float(d.get("overdose", 0.0)) * (1.0 + p.tolerance[drug_id] * 1.5)
	if od > 0.0 and Game.rng_event.randf() < od:
		p.health.add_hediff("overdose", "torso", 6.0, int(Defs.TICKS_PER_DAY))
		p.add_thought("overdose", 1.0)
		Game.spawn_float_text(p.pos * Defs.TILE + Vector2(0, -26), "overdose !",
			Color(0.95, 0.30, 0.42))
		Game.log_event("%s fait une overdose de %s !" % [p.pname.split(" ")[0], d.name],
			"info", "drug")
	if d.get("addictive", false):
		p.addictions[drug_id] = Game.tick + int(1.5 * Defs.TICKS_PER_DAY)
	Game.log_event("%s consomme : %s." % [p.pname.split(" ")[0], d.name], "info", "drug")
	return true

func withdrawal_active(drug_id: String) -> bool:
	var wd: String = Defs.DRUGS.get(drug_id, {}).get("withdrawal", "")
	return not wd.is_empty() and p.health.has_hediff(wd)

func _drug_step() -> void:
	## Sevrage (appelé toutes les 25 ticks) : quand la dose est due et que le
	## colon n'en a pas pris, le manque s'installe et s'aggrave.
	for drug_id in p.addictions.keys():
		var due: int = p.addictions[drug_id]
		var wd: String = Defs.DRUGS.get(drug_id, {}).get("withdrawal", "")
		if wd.is_empty():
			continue
		if Game.tick < due:
			if p.health.has_hediff(wd):
				p.health.decay_hediff(wd, 1.5)
			continue
		var overdue_days := float(Game.tick - due) / Defs.TICKS_PER_DAY
		var sev := minf(1.0 + overdue_days * 0.4, 8.0)
		var h: Hediff = null
		for x in p.health.hediffs:
			if x.id == wd:
				h = x
				break
		if h == null:
			p.health.add_hediff(wd, "torso", sev, -1)
		else:
			h.severity = maxf(h.severity, sev)   # pas d'accumulation par passe
		if overdue_days > 2.0 and Defs.DRUGS[drug_id].get("deadly_withdrawal", false):
			p.health.hurt_part("torso", p.health.display_to_part("torso", 0.00004))
	# tolérance : retombe lentement
	for k in p.tolerance.keys():
		p.tolerance[k] = maxf(0.0, p.tolerance[k] - 0.0004)

func _try_start_drug(drug_id: String) -> bool:
	## Va consommer une dose du stock de la colonie (job « drug »).
	var src: Dictionary = Game.jobs.nearest_stack(p, drug_id, 1)
	if src.is_empty():
		return false
	if not Game.world.reserve(_rkey(src.target), p.id):
		return false
	p.take_job({"kind": "drug", "stand": src.stand, "target": src.target,
			"item_id": drug_id})
	return true

func _drug_work_tick() -> void:
	## Sur la pile : avale une unité et termine le job.
	var drug_id: String = p.job.get("item_id", "")
	if Game.world.take_items(p.job.get("target", p.tile()), drug_id, 1) <= 0:
		p._m_work.finish_job()
		return
	take_drug(drug_id)
	p._m_work.finish_job()

# ---------------------------------------------------------------- manger

func _try_start_eat() -> bool:
	var found: Dictionary = Game.jobs.nearest_food(p)
	if found.is_empty():
		if Game.tick % 600 == 0:
			p.add_thought("no_food", 0.5)
		return false
	if not Game.world.reserve(_rkey(found.target), p.id):
		return false
	p.take_job({"kind": "eat", "stand": found.stand, "target": found.target,
			"item_id": found.item_id})
	return true

func _rkey(t: Vector2i) -> String:
	return "t%d" % Game.world.idx_of(t)

func _eat_step() -> void:
	p.eat_timer -= 1
	if p.eat_timer > 0:
		return
	p.eat_timer = 140
	if p.needs.food >= 88.0:
		p._m_work.finish_job()
		return
	var world := Game.world
	var got := world.take_items(p.job.target, p.job.item_id, 1)
	if got == 0:
		# n'importe quelle nourriture restante sur place
		for s in world.items_at(p.job.target):
			if Defs.is_food(s.id):
				p.job.item_id = s.id
				got = world.take_items(p.job.target, s.id, 1)
				if got > 0:
					break
	if got == 0:
		p._m_work.finish_job()
		return
	var def: Dictionary = Defs.ITEMS[p.job.item_id]
	p.needs.food = minf(100.0, p.needs.food + def.nut * 100.0)
	# intoxication alimentaire : la nourriture avariée joue avec l'estomac
	if p.job.item_id == Defs.ROTTEN and Game.rng_event.randf() < 0.30:
		p.health.add_hediff("food_poisoning", "torso", 8.0, 2 * Defs.TICKS_PER_DAY)
		p.add_thought("sick", 1.0)
		Game.spawn_float_text(p.pos * Defs.TILE + Vector2(0, -24), "intoxication !",
			Color(0.62, 0.75, 0.35))
	if not _near_table():
		p.add_thought("ate_without_table", 0.4)   # vague 11
	if not p.thoughts.has("ate_raw") and not p.thoughts.has("ate_meal") \
			and not p.thoughts.has("ate_survival") and not p.thoughts.has("ate_berries") \
			and not p.thoughts.has("ate_rotten") and not p.thoughts.has("ate_fine_meal") \
			and not p.thoughts.has("ate_luxury"):
		match p.job.item_id:
			Defs.MEAL:
				p.add_thought("ate_meal")
			Defs.SURVIVAL:
				p.add_thought("ate_survival")
			Defs.FINE_MEAL:
				p.add_thought("ate_fine_meal")
			Defs.LUXURY_MEAL:
				p.add_thought("ate_luxury")
			Defs.BERRIES:
				p.add_thought("ate_berries")
			Defs.ROTTEN:
				p.add_thought("ate_rotten")
			_:
				p.add_thought("ate_raw")

# ---------------------------------------------------------------- dormir

func _try_start_sleep() -> bool:
	var world := Game.world
	var j: Dictionary = Game.jobs.nearest_bed(p)
	if j.is_empty():
		_fall_asleep_ground()
		return true
	world.reserve(_rkey(j.target), p.id)
	p.take_job({"kind": "sleep", "stand": j.target, "target": j.target, "bed": true})
	return true

func _fall_asleep_ground() -> void:
	p.job = {"kind": "sleep", "stand": p.tile(), "target": p.tile(), "bed": false}
	p.state = Pawn.ST_SLEEP

func _sleep_step() -> void:
	if p.needs.rest >= 99.0 or p.needs.food < 10.0:
		if p.job.get("bed", false):
			p.add_thought("slept_bed")
			var r: Room = Game.world.room_at(p.tile())
			if r != null:
				if r.beds() >= 2:
					p.add_thought("slept_in_dorm")   # vague 11
				else:
					p.add_thought("slept_in_bedroom")
		else:
			p.add_thought("slept_ground")
		p._m_work.finish_job()

# ---------------------------------------------------------------- loisir (joie)

func _try_start_joy() -> bool:
	var j: Dictionary = Game.jobs.find_joy(p)
	if j.is_empty():
		return false
	p.take_job(j)
	return true

func _joy_arrive() -> void:
	## Arrivée au bâtiment de loisir : la partie commence.
	var b: Building = Game.world.building_at(p.job.get("target", p.tile()))
	if b == null or b.blueprint or not b.def().get("joy", false):
		p.cancel_job()
		return
	p.job["work_left"] = 1600.0
	p.state = Pawn.ST_WORK

func _joy_work_tick() -> void:
	var b: Building = Game.world.building_at(p.job.get("target", p.tile()))
	if b == null or b.blueprint or not b.def().get("joy", false):
		p.cancel_job()
		return
	p.needs["joy"] = minf(100.0, p.needs.get("joy", 75.0) + b.def().get("joy_rate", 0.01))
	p.job.work_left -= maxf(0.4, p.speed_mult)
	if Game.tick % Pawn.JOY_THOUGHT_INTERVAL == 0:
		p.add_thought(b.def().get("thought", "entertained"), 0.5)
	if p.job.work_left <= 0.0 or p.needs.get("joy", 75.0) >= 99.0:
		p._m_work.finish_job()
