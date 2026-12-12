class_name PawnMedical
extends RefCounted
## Soins, capture, nourrissage des prisonniers.
## Module de Pawn : le code est déplacé tel quel depuis pawn.gd ; l'état reste sur le colon
## (référence `p`), qui garde des méthodes de délégation pour l'API publique.

var p: Pawn


func _init(pawn: Pawn) -> void:
	p = pawn


# ---------------------------------------------------------------- soins

func _tend_arrive() -> void:
	## Arrivée d'une phase du soin d'un patient.
	var patient: Pawn = p.job.get("patient", null)
	if patient == null or not is_instance_valid(patient) or patient.dead:
		p.cancel_job()
		return
	match p.job.get("mode", ""):
		"fetch":
			Game.world.unreserve(p._m_needs._rkey(p.job.get("src", p.tile())))
			# ramasse le médicament réellement choisi par _doctor (MED2, bandage, herbale)
			p._m_build._pickup_items(p.job.get("src", p.tile()), str(p.job.get("med", Defs.MED)), 1)
			p.job["mode"] = "go_patient"
			if not p._start_path_to(patient.tile(), true):
				p.cancel_job()
				return
			p.state = Pawn.ST_MOVE
		"go_patient":
			p.job["mode"] = "care"
			p.job.work_left = 500.0
			p.state = Pawn.ST_WORK
		_:
			if p._start_path_to(patient.tile(), true):
				p.job["mode"] = "go_patient"
				p.state = Pawn.ST_MOVE
			else:
				p.cancel_job()

func _tend_work_tick() -> void:
	var patient: Pawn = p.job.get("patient", null)
	if patient == null or not is_instance_valid(patient) or patient.dead or Game.tick < patient.tended_until:
		p.cancel_job()
		return
	p.job.work_left -= p.work_speed(Defs.SK_MED)
	if p.job.work_left <= 0.0:
		var healed := 15.0
		var med_id: String = p.carrying.get("id", "")
		if not med_id.is_empty() and Defs.ITEMS.get(med_id, {}).get("cat", "") == "med":
			healed = float(Defs.ITEMS[med_id].get("heal", 30.0))
			p.carrying.n = p.carrying.get("n", 1) - 1
			if p.carrying.n <= 0:
				p.carrying = {}
		healed *= _hospital_care_mult(patient)
		# soigner l'hediff le plus grave (blessure, infection…) ;
		# à défaut restaurer la partie la plus endommagée
		var h: Hediff = patient.health.worst_tendable()
		if h != null:
			patient.health.tend(h, healed)
		else:
			patient.health.heal_most_damaged(healed)
		patient.tended_until = Game.tick + Defs.TICKS_PER_HOUR * 12  # répit de 12 h
		patient.add_thought("tended", 1.0)
		Game.spawn_float_text(patient.pos * Defs.TILE + Vector2(0, -22),
				"+%d" % roundi(healed), Color(0.45, 0.95, 0.5))
		p._m_identity.gain_xp(Defs.SK_MED, 60.0)
		p._m_work.finish_job()

func _hospital_care_mult(patient: Pawn) -> float:
	## Vague 15 : soins renforcés en salle d'hôpital — rôle « hôpital » de la
	## salle du patient ×1.5 ; lit médical + moniteur alimenté → ×2 au total.
	## Une salle sale (< 50 % de propreté) dégrade le bonus.
	var room: Room = Game.world.room_at(patient.tile())
	if room == null or room.role != "hospital":
		return 1.0
	var mult := 1.5
	var has_med_bed := false
	var has_monitor := false
	for ti in room.tiles:
		var rb: Building = Game.world.buildings.get(ti)
		if rb == null or rb.blueprint:
			continue
		var rd := rb.def()
		if rd.get("bed", false) and rd.get("medical", false):
			has_med_bed = true
		elif rd.get("power", {}).get("monitor", false) and Game.power != null \
				and Game.power.is_on(ti):
			has_monitor = true
	if has_med_bed and has_monitor:
		mult = 2.0
	if room.cleanliness() < 0.5:
		mult = maxf(1.0, mult - 0.5)
	return mult

# ---------------------------------------------------------------- capture & prisonniers

func _capture_arrive() -> void:
	## Cycle de capture : rejoindre le prisonnier, le porter, l'installer au lit.
	var r: Raider = p.job.get("foe", null)
	if r == null or r.dead or r.prisoner or (not r.surrendered and r.carried_by == null):
		p.cancel_job()
		return
	match p.job.get("mode", ""):
		"":
			# à portée du pillard : le soulever et filer vers le lit
			if r.carried_by != null and r.carried_by != p:
				p.cancel_job()
				return
			r.carried_by = p
			p.job["mode"] = "carry"
			if not p._start_path_to(p.job.get("bed", r.tile())):
				r.carried_by = null
				p.cancel_job()
				return
			p.state = Pawn.ST_MOVE
		"carry":
			# arrivé au lit de prison : l'installer
			r.carried_by = null
			r.prisoner = true
			r.surrendered = false
			r.fleeing = false
			r.bed_tile = p.job.get("bed", r.tile())
			r.pos = Vector2(r.bed_tile.x + 0.5, r.bed_tile.y + 0.5)
			r.food = maxf(r.food, 45.0)
			Game.stats_changed.emit()
			p._m_identity.gain_xp("hauling", 30.0)
			p._m_work.finish_job()

func _feed_arrive() -> void:
	## Apporte un repas à un affamé : prisonnier, visiteur (hospitalité) ou
	## animal apprivoisé (vague 6).
	var guest = p.job.get("prisoner", null)
	if guest == null:
		guest = p.job.get("visitor", null)
	if guest == null:
		guest = p.job.get("animal", null)
	var valid: bool = guest != null and not guest.dead
	if valid and guest is Raider:
		valid = guest.prisoner
	elif valid and guest is Visitor:
		valid = guest.state != "leave"
	elif valid and guest is Animal:
		valid = guest.tamed
	if not valid:
		p.drop_carrying()
		p.cancel_job()
		return
	match p.job.get("mode", ""):
		"":
			# ramasser la nourriture
			Game.world.unreserve(p._m_needs._rkey(p.job.get("src", p.tile())))
			p._m_build._pickup_items(p.job.get("src", p.tile()), p.job.get("item_id", Defs.RICE), 1)
			if p.carrying.is_empty():
				p.cancel_job()
				return
			var dest: Vector2i = guest.bed_tile if (guest is Raider \
					and guest.bed_tile != Vector2i(-1, -1)) else guest.tile()
			if not p._start_path_to(dest, true):
				p.drop_carrying()
				p.cancel_job()
				return
			p.job["mode"] = "deliver"
			p.state = Pawn.ST_MOVE
		"deliver":
			var item_id: String = p.carrying.get("id", "")
			var nut: float = Defs.ITEMS.get(item_id, {}).get("nut", 0.0)
			p.carrying = {}
			if nut > 0.0:
				guest.feed(nut)
				Game.spawn_float_text(guest.pos * Defs.TILE + Vector2(0, -22),
					"+nourri", Color(0.55, 0.85, 0.95))
			p._m_identity.gain_xp("hauling", 20.0)
			p._m_work.finish_job()
