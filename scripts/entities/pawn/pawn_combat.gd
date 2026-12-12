class_name PawnCombat
extends RefCounted
## Mobilisation, combat et chasse.
## Module de Pawn : le code est déplacé tel quel depuis pawn.gd ; l'état reste sur le colon
## (référence `p`), qui garde des méthodes de délégation pour l'API publique.

var p: Pawn


func _init(pawn: Pawn) -> void:
	p = pawn


func draft_order(kind: String, target = null) -> bool:
	## Ordre manuel du joueur sur un colon mobilisé : move / attack / tend.
	if not p.drafted or p.dead:
		return false
	p.cancel_job()
	match kind:
		"move":
			var t: Vector2i = target
			p.job = {"kind": "draft_move", "stand": t, "target": t, "manual": true}
			if not p._start_path_to(t):
				p.cancel_job()
				return false
			p.state = Pawn.ST_MOVE
		"attack":
			var foe = target
			if foe == null or foe.dead:
				return false
			p.job = {"kind": "fight", "foe": foe, "work_left": 1.0, "cd": 30, "chase": 0, "manual": true}
			p.path = PackedVector2Array()
			p.path_i = 0
			p.state = Pawn.ST_MOVE
		"tend":
			var patient: Pawn = target
			if patient == null or patient.dead:
				return false
			p.job = {"kind": "tend", "mode": "go_patient", "stand": patient.tile(),
				"patient": patient, "work_left": 500.0, "manual": true}
			if not p._start_path_to(patient.tile(), true):
				p.cancel_job()
				return false
			p.state = Pawn.ST_MOVE
		_:
			return false
	return true

# ---------------------------------------------------------------- combat / chasse

func _draft_auto_engage() -> bool:
	## Comme dans RimWorld, un colon mobilisé à l'arrêt engage automatiquement
	## un ennemi à portée et en ligne de vue (ou adjacent au corps à corps) sans quitter son poste.
	if Game.world == null:
		return false
	var wd := p._m_gear.weapon_def()
	var vision := 1e9
	if Game.weather_sys != null:
		var vl: float = Game.weather_sys.vision_limit()
		if vl > 0.0:
			vision = vl
	if DefenseSystem.smoke_at(p.tile()):
		vision = minf(vision, DefenseSystem.SMOKE_VISION)
	var ammo_ok: bool = wd.is_empty() or str(wd.get("ammo", "")).is_empty() or p.ammo_pouch > 0
	var can_shoot: bool = (not wd.is_empty()) and ammo_ok
	var best = null
	var best_d := 1e9
	for r in Game.raiders:
		if r.dead or r.surrendered or r.prisoner or r.fleeing or r.friendly:
			continue
		var d: float = p.pos.distance_to(r.pos)
		if d < best_d and _can_engage_from_post(r, d, wd, vision, can_shoot):
			best_d = d
			best = r
	for a in Game.animals:
		if a.dead or (not a.manhunter and not a.is_insect()):
			continue
		var d: float = p.pos.distance_to(a.pos)
		if d < best_d and _can_engage_from_post(a, d, wd, vision, can_shoot):
			best_d = d
			best = a
	if best == null:
		return false
	p.job = {"kind": "fight", "foe": best, "hold_pos": true, "cd": 10, "chase": 0}
	p.state = Pawn.ST_MOVE
	return true

func _can_engage_from_post(foe, dist: float, wd: Dictionary, vision: float, can_shoot: bool) -> bool:
	if dist <= 1.5:
		return true
	if can_shoot and dist <= minf(float(wd.range), vision):
		return Combat.has_los(Game.world, p.tile(), Vector2i(floori(foe.pos.x), floori(foe.pos.y)))
	return false

func _fight_begin() -> void:
	p.state = Pawn.ST_MOVE
	p.job["cd"] = 30
	p.job["chase"] = 0

func _fight_step() -> void:
	var foe = p.job.get("foe", null)
	if foe == null or not is_instance_valid(foe) or foe.dead:
		p._m_work.finish_job()
		return
	if foe is Raider and (foe.surrendered or foe.prisoner):
		p._m_work.finish_job()   # reddition : on ne frappe plus un ennemi qui se rend
		return
	if foe is Animal:
		var an := foe as Animal
		if not an.manhunter and not an.is_insect() and not an.hunt_flag:
			p.cancel_job()
			return
	var dist: float = p.pos.distance_to(foe.pos)
	# arme à distance équipée : tirer sans bouger si à portée et ligne de vue
	# (brouillard/orage : la portée de vue est limitée — vague 4)
	var wd := p._m_gear.weapon_def()
	if not wd.is_empty():
		var vision := 1e9
		if Game.weather_sys != null:
			vision = Game.weather_sys.vision_limit()
			if vision <= 0.0:
				vision = 1e9
		# vague 13 : un nuage de fumée réduit fortement la portée de tir
		if DefenseSystem.smoke_at(p.tile()):
			vision = minf(vision, DefenseSystem.SMOKE_VISION)
		var ammo_ok: bool = wd.get("ammo", "").is_empty() or p.ammo_pouch > 0
		if dist <= minf(wd.range, vision) and ammo_ok \
				and Combat.has_los(Game.world, p.tile(), Vector2i(floori(foe.pos.x), floori(foe.pos.y))):
			p.path = PackedVector2Array()
			p.path_i = 0
			p.facing = 1 if foe.pos.x > p.pos.x else -1
			p.job.cd -= 1
			if p.job.cd <= 0:
				p.job.cd = wd.cd
				p._m_identity.gain_xp(Defs.SK_SHOOT, 12.0)
				var _hit: bool = Combat.shoot(p, foe, p.weapon, Game.rng)
				if foe.dead:
					if foe is Animal:
						p.add_thought("hunted", 0.6)
					else:
						p.add_thought("won_fight", 1.0)
					p._m_work.finish_job()
			return
	if dist <= 1.5:
		# attaque au corps à corps
		p.path = PackedVector2Array()
		p.path_i = 0
		p.job.cd -= 1
		p.facing = 1 if foe.pos.x > p.pos.x else -1
		if p.job.cd <= 0:
			p.job.cd = 40
			var dmg := 14.0 + p.skill_lv(Defs.SK_MELEE) * 1.5
			p._m_identity.gain_xp(Defs.SK_MELEE, 12.0)
			foe.take_damage(dmg, p, "", "blunt")   # vague 15 : poings contondants
			if foe.dead:
				if foe is Animal:
					p.add_thought("hunted", 0.6)
				else:
					p.add_thought("won_fight", 1.0)
				p._m_work.finish_job()
		return
	# poursuite : un colon mobilisé en tir automatique tient sa position
	if p.job.get("hold_pos", false):
		p.cancel_job()
		return
	# poursuite : re-path uniquement si le chemin est épuisé ou la cible a bougé
	p.job.chase = p.job.get("chase", 0) + 1
	if p.job.chase > 4000:
		p._m_work.finish_job()
		return
	var foe_tile := Vector2i(floori(foe.pos.x), floori(foe.pos.y))
	if p.path_i >= p.path.size() or p.job.get("path_target", Vector2i(-99, -99)).distance_to(foe_tile) >= 4:
		p.job["path_target"] = foe_tile
		if not p._start_path_to(foe_tile, true):
			p.job.chase += 30
			return
	p._move_step()
