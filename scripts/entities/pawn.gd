class_name Pawn
extends Node2D
## Colon : besoins, compétences, cerveau (choix de tâches), machine à états.

const ST_IDLE := 0
const ST_MOVE := 1
const ST_WORK := 2
const ST_EAT := 3
const ST_SLEEP := 4
const ST_BREAK := 5
const REST_FULL_TICKS := 25000.0   # repos : de 0 à 100 % en 25000 ticks de sommeil
const JOY_THOUGHT_INTERVAL := 150  # cadence de la pensée de loisir pendant une activité

var id := 0
var pname := ""
var pos := Vector2(0.5, 0.5)   # en tuiles (centre de tuile = +0.5)
var facing := 1
var dead := false

## Santé détaillée par partie du corps (voir PawnHealth). L'hp global
## (0..100, compatible HUD/tests) est délégué : toute assignation est
## répartie sur les parties au prorata.
var health := PawnHealth.new()

var hp: float:
	get:
		return health.total_hp()
	set(value):
		health.set_total_hp(value)

var shirt := Color()
var skin := Color()
var hair := Color()
var hair_style := 0
var look: Dictionary = {}   # apparence fine (PawnArt.make_look) : corps, barbe, visage, vêtements
var speed_mult := 1.0

# personnalité (vague 2)
var traits: Array[String] = []   # ids Defs.TRAITS
var backstory := ""          # id Defs.BACKSTORIES
var age := 25.0               # années (augmente d'un an tous les 60 jours)
var schedule: Array[int] = []   # 24 blocs d'heure : 0 libre, 1 travail, 2 sommeil, 3 loisir
var apparel: Dictionary[String, Dictionary] = {}  # slot -> {id, hp} (vêtements/armure portés)
var break_id := ""            # crise mentale en cours (id Defs.MENTAL_BREAKS)
var break_until := -1
var break_target = null       # cible de la crise (pawn ou tuile)
var break_cd := 0             # délai entre deux actions de crise
var near_fire_cache := -1    # tick du dernier scan « près d'un feu » (pyromane)
var allowed_zones: Array[Rect2i] = []  # vague 6 : restrictions — Rect2i où travailler (vide = partout)
var outfit := "anything"       # vague 8 : tenue assignée (clé de Game.outfits)
# vague 14 : drogues — dépendances (drug -> tick de la prochaine dose),
# tolérance accumulée (pousse à l'overdose), politique d'usage automatique
var addictions: Dictionary[String, int] = {}
var tolerance: Dictionary[String, float] = {}
var drug_policy: Dictionary[String, bool] = {}

var needs: Dictionary[String, float] = {"food": 90.0, "rest": 85.0, "joy": 75.0,
		"comfort": 70.0, "beauty": 60.0, "outdoors": 70.0, "space": 70.0}   # vague 11
var mood := 60.0
var thoughts: Dictionary[String, Dictionary] = {}   # id -> {expires}
var low_mood_since := -1
var flash_until := -1         # flash rouge quand touché
var tended_until := -1        # dernier soin reçu (jusqu'à ce tick)
# caches d'effets de traits (recalculés à la personnalisation/au chargement :
# les traits ne changent pas en cours de partie) — évitent des boucles par tick
var trait_work_mult := 1.0
var trait_move_mult := 1.0
var trait_mood_offset := 0.0
var trait_break_shift := 0.0
var hunger_rate := 100.0 / (2.0 * 60000.0)   # fixé au _ready via Defs

var skills: Dictionary[String, Dictionary] = {}     # skill -> {lv, xp, passion}
var priorities: Dictionary[String, int] = {}        # work -> 1..4 (1 = priorité maximale, 4 = jamais)

var state := ST_IDLE
var job := {}                 # tâche en cours (voir JobBoard)
var path := PackedVector2Array()
var path_i := 0
var carrying := {}            # {id, n}
var eat_timer := 0
var wander_cd := 0
var idle_since := 0
var eat_retry_cd := 0          # délai avant de retenter l'interruption pour manger
var think_cd := 0            # délai avant le prochain scan de tâches
var last_cancel := {}         # debug : dernière annulation {tick, kind, target, stand, reason}
var last_think := ""          # debug : dernière décision du cerveau

# combat & mobilisation
var weapon := ""              # id Defs.WEAPONS équipée ("" = mêlée seulement)
var weapon_quality := -1      # qualité de l'arme équipée
var ammo_pouch := 0           # munitions portées pour les armes à feu
var drafted := false          # mobilisé : contrôle manuel, cerveau suspendu

signal pawn_died(p)

# modules (logique déplacée dans scripts/entities/pawn/ ; l'état reste ici)
var _m_mental: PawnMental = PawnMental.new(self)
var _m_needs: PawnNeeds = PawnNeeds.new(self)
var _m_gear: PawnGear = PawnGear.new(self)
var _m_identity: PawnIdentity = PawnIdentity.new(self)
var _m_combat: PawnCombat = PawnCombat.new(self)
var _m_medical: PawnMedical = PawnMedical.new(self)
var _m_craft: PawnCraft = PawnCraft.new(self)
var _m_build: PawnBuild = PawnBuild.new(self)
var _m_work: PawnWork = PawnWork.new(self)

func _ready() -> void:
	z_index = WorldView.z_for_pos_y(pos.y)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func tile() -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.y))

func tile_center(v: Vector2i) -> Vector2:
	return Vector2(v.x + 0.5, v.y + 0.5)

func has_apparel_id(app_id: String) -> bool:
	for slot in apparel:
		if apparel[slot].get("id", "") == app_id and apparel[slot].get("hp", 0.0) > 0.0:
			return true
	return false

func outfit_satisfied() -> bool:
	var cfg: Dictionary = Game.outfits.get(outfit, Defs.OUTFITS.get(outfit, {}))
	for req_id in cfg.get("req", []):
		if not has_apparel_id(req_id):
			return false
	return true

func outfit_allows(work_id: String) -> bool:
	var cfg: Dictionary = Game.outfits.get(outfit, Defs.OUTFITS.get(outfit, {}))
	var gated: String = cfg.get("gate_work", "")
	if gated.is_empty() or work_id != gated:
		return true
	return outfit_satisfied()

func has_trait(t: String) -> bool:
	return traits.has(t)

func trait_float(field: String, default_v: float) -> float:
	var out := default_v
	for t in traits:
		out *= Defs.TRAITS.get(t, {}).get(field, 1.0)
	return out

func break_threshold() -> float:
	## Humeur sous laquelle la crise mentale menace (décalée par les traits).
	return 25.0 + trait_break_shift

func visual_hair_style() -> int:
	return hair_style % PawnArt.HAIR_STYLES

func appearance() -> Dictionary:
	## Spécification de rendu pour TexGen.pawn / pawn_portrait : look, habits portés, âge.
	if look.is_empty():
		look = PawnArt.make_look_seeded(id, "colon", "", Defs.gender_of_name(pname))
	PawnArt.ensure_gender(look, pname)
	return {"look": look, "gear": gear_sig(), "age": age, "kind": "colon"}

func gear_sig() -> String:
	## Habits portés (hors usés), pour le rendu et la détection de changement.
	var g: PackedStringArray = []
	for slot in ["head", "torso", "legs", "belt"]:
		var a: Dictionary = apparel.get(slot, {})
		if not a.is_empty() and float(a.get("hp", 0.0)) > 0.0:
			g.append(str(a.get("id", "")))
	return ",".join(g)

func skill_lv(skill: String) -> int:
	var s: Dictionary = skills.get(skill, {"lv": 0})
	return s.lv

func passion(skill: String) -> int:
	var s: Dictionary = skills.get(skill, {})
	return int(s.get("passion", 0))

func work_speed(skill: String) -> float:
	return (0.5 + skill_lv(skill) * 0.055) * speed_mult * health.manipulation_factor() \
		* trait_work_mult * health.drug_work_mult()

func move_speed() -> float:
	var wmult := Game.weather_sys.move_mult() if Game.weather_sys != null else 1.0
	return 0.075 * speed_mult * trait_move_mult * wmult \
		* health.mobility_factor() * health.drug_move_mult() / Game.world.move_cost(tile())

## Vague 6 — Restrictions : ce colon peut-il travailler sur/vers cette tuile ?
## (zones autorisées vides = aucune restriction ; dormir/manger/défense hors
## champ d'application).
func zone_allows(t: Vector2i) -> bool:
	if allowed_zones.is_empty():
		return true
	for r in allowed_zones:
		if r.has_point(t):
			return true
	return false

# ================================================================ PENSÉES / HUMEUR

func add_thought(thought_id: String, days := 1.0) -> void:
	var exp_tick: int = Game.tick + int(days * Defs.TICKS_PER_DAY)
	if thoughts.has(thought_id):
		thoughts[thought_id].expires = exp_tick   # rafraîchit sans réallouer le dictionnaire
	else:
		thoughts[thought_id] = {"expires": exp_tick}

var near_fire_cache_result := false

func die() -> void:
	if dead:
		return
	dead = true
	drop_carrying()
	_release_reservations()
	pawn_died.emit(self)

func take_damage(dmg: float, by, part := "", dmg_type := "cut", ap := 0.0) -> void:
	## by : Raider ou Pawn (chasse). part vide = partie aléatoire pondérée.
	## Vague 15 : armure fine — la protection du vêtement dépend du type de
	## dégât canonisé (sharp/blunt/heat) et la pénétration d'armure (ap,
	## 0..0.95) de l'arme la réduit ; la ceinture bouclier amortit un coup.
	if dead:
		return
	if part.is_empty():
		part = health.random_part(Game.rng_event)
	var canon: String = Defs.DMG_CANON.get(dmg_type, dmg_type)
	# vêtements : le slot couvrant la partie touchée absorbe une part des
	# dégâts (selon le type), et s'use d'autant
	var slot: String = Defs.PART_TO_SLOT.get(part, "")
	if not slot.is_empty() and apparel.has(slot):
		var a: Dictionary = apparel[slot]
		var ad: Dictionary = Defs.APPAREL.get(a.get("id", ""), {})
		var armor: float = float(ad.get("armor_" + canon, ad.get("armor", 0.0)))
		armor *= (1.0 - clampf(ap, 0.0, 0.95))
		if armor > 0.0:
			dmg *= (1.0 - armor)
			a.hp = maxf(0.0, a.hp - dmg * 0.6)
			if a.hp <= 0.0:
				apparel.erase(slot)  # le vêtement est détruit
	dmg = _m_gear._belt_absorb(dmg)
	health.apply_damage(dmg, part, dmg_type)
	Game.world.add_filth(tile(), Defs.FILTH_BLOOD, 6.0)   # vague 11 : sang au sol
	flash_until = Game.tick + 30
	add_thought("wounded", 0.6)
	Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -22),
			"-%d" % roundi(dmg), Color(1.0, 0.4, 0.3))
	if state == ST_SLEEP:
		cancel_job()
	if hp <= 0.0 or health.is_dead():
		die()
		return
	# ceintures utilitaires (vague 15) : jump pack sous 35 % de vie,
	# smokepop sous 40 % — déclenchées après les dégâts, sur le survivant
	_m_gear._belt_emergency(by)
	if health.pain > PawnHealth.PAIN_MOOD_THRESHOLD:
		add_thought("in_pain", 0.5)
	# en pleine crise mentale : le colon encaisse sans riposter
	if not break_id.is_empty():
		return
	# riposte ou fuite
	if job.get("kind", "") != "fight":
		var flee_hp := 30.0
		if has_trait("brave"):
			flee_hp = 15.0
		elif has_trait("coward"):
			flee_hp = 45.0
		if hp < flee_hp and by != null and not by.dead:
			_start_flee(by)
		elif by is Raider and not by.dead and not drafted:
			# mobilisé : on garde l'ordre du joueur, le tir auto sur place
			# (_draft_auto_engage) s'occupe de riposter sans poursuite
			_engage(by)

func _engage(foe) -> void:
	## Riposte immédiate : engage un ennemi adjacent.
	cancel_job()
	job = {"kind": "fight", "foe": foe, "work_left": 1.0, "cd": 30, "chase": 0}
	state = ST_MOVE
	path = PackedVector2Array()
	path_i = 0

func _start_flee(by) -> void:
	## Prend ses jambes : fuir à distance de l'attaquant.
	cancel_job()
	var away: Vector2 = pos - by.pos
	var dir: Vector2 = away.normalized() if away.length() > 0.01 else Vector2(1, 0)
	var target := tile() + Vector2i(roundi(dir.x * 12.0), roundi(dir.y * 12.0))
	target = target.clamp(Vector2i(3, 3), Vector2i(Game.world.w - 4, Game.world.h - 4))
	job = {"kind": "flee", "target": target, "work_left": 1.0}
	if _start_path_to(target):
		state = ST_MOVE
	else:
		_m_work.finish_job()

# ================================================================ CYCLE

func tick() -> void:
	if dead:
		return
	_m_needs._update_needs()
	if dead:
		return
	if Game.tick % 25 == 0:
		_m_needs._drug_step()   # vague 14 : sevrages et tolérance
	# santé : saignement, infections, guérison lente
	for h in health.tick(Game.rng_event):
		var mood_id: String = h.def().get("mood", "")
		if not mood_id.is_empty():
			add_thought(mood_id, 0.8)
	if health.pain > PawnHealth.PAIN_MOOD_THRESHOLD:
		add_thought("in_pain", 0.5)
	if hp <= 0.0 or health.is_dead():
		die()
		return
	# interruption pour besoins vitaux (jamais au milieu d'un repas en cours :
	# annuler un job eat chaque tick gèlerait le colon sur place)
	if state != ST_EAT and state != ST_SLEEP:
		# faim : n'interrompre que si de la nourriture est atteignable ; sinon
		# on continue le travail et on ne rescanne pas avant eat_retry_cd
		var starving: bool = needs.food < 12.0 and job.get("kind", "") != "eat" \
				and Game.tick >= eat_retry_cd
		if starving and Game.jobs.nearest_food(self).is_empty():
			eat_retry_cd = Game.tick + 120
			starving = false
		if starving:
			if not break_id.is_empty():
				_m_mental._end_break()
			cancel_job()
			if not _m_needs._try_start_eat():
				eat_retry_cd = Game.tick + 120
		elif needs.rest < 6.0:
			if not break_id.is_empty():
				_m_mental._end_break()
			cancel_job()
			_m_needs._fall_asleep_ground()
			return
	# crise mentale : comportement dédié jusqu'à la fin de la crise
	if not break_id.is_empty():
		if state != ST_BREAK:
			state = ST_BREAK  # un job a été coupé entre-temps : reprendre la crise
		_m_mental._break_step()
		return
	# le combat a son propre déroulement (poursuite dynamique)
	if not job.is_empty() and job.get("kind", "") == "fight":
		_m_combat._fight_step()
		return
	# planning : sommeil forcé aux heures dites, réveil programmé sinon
	if not drafted and not schedule.is_empty():
		var block: int = schedule[int(Game.hour())]
		if block == 2:
			if state != ST_SLEEP and needs.rest < 80.0 and job.get("kind", "") != "eat":
				cancel_job()
				_m_needs._try_start_sleep()
				return
		elif state == ST_SLEEP and needs.rest > 55.0:
			_m_work.finish_job()  # réveil hors heures de sommeil programmées
	match state:
		ST_IDLE:
			_think()
		ST_MOVE:
			_move_step()
		ST_WORK:
			_m_work._work_step()
		ST_EAT:
			_m_needs._eat_step()
		ST_SLEEP:
			_m_needs._sleep_step()
		ST_BREAK:
			_m_mental._break_step()

# ---------------------------------------------------------------- cerveau

func _think() -> void:
	if drafted:
		# mobilisé : seul le joueur donne les ordres ; seuls les besoins vitaux
		# (faim, épuisement) interrompent la garde à poste
		if needs.food < 22.0 and _m_needs._try_start_eat():
			last_think = "draft_eat"
			return
		if needs.rest < 6.0:
			_m_needs._fall_asleep_ground()
			last_think = "draft_collapse"
			return
		if _m_combat._draft_auto_engage():
			last_think = "draft_fire"
			return
		last_think = "drafted"
		if idle_since == 0:
			idle_since = Game.tick
		return
	if needs.food < 30.0 and Game.tick >= think_cd and _m_needs._try_start_eat():
		last_think = "eat"
		return
	if needs.rest < 25.0 and _m_needs._try_start_sleep():
		last_think = "sleep"
		return
	# planning (onglet Planning) : heure programmée
	var block := 1
	if not schedule.is_empty():
		block = schedule[int(Game.hour())]
	if block == 2 and needs.rest < 80.0:
		_m_needs._try_start_sleep()
		last_think = "sleep_sched"
		return
	if block == 3 and needs.get("joy", 75.0) < 92.0 and Game.tick >= think_cd:
		if _m_needs._try_start_joy():
			last_think = "joy"
			return
	# loisir de secours : l'ennui mord, même sans planning
	if needs.get("joy", 75.0) < 20.0 and Game.tick >= think_cd and _m_needs._try_start_joy():
		last_think = "joy_low"
		return
	# vague 14 : dose due d'une drogue autorisée (dépendance) avant le travail
	for drug_id in addictions:
		if Game.tick >= addictions[drug_id] and drug_policy.get(drug_id, false) \
				and Game.tick >= think_cd and _m_needs._try_start_drug(drug_id):
			last_think = "drug"
			return
	# drogue « sociale » quand le moral flanche (politique autorisant)
	if needs.get("joy", 75.0) < 30.0 and Game.tick >= think_cd:
		for drug_id in [Defs.BEER, Defs.SMOKELEAF, Defs.AMBROSIA]:
			if drug_policy.get(drug_id, false) and _m_needs._try_start_drug(drug_id):
				last_think = "drug_joy"
				return
	if Game.tick < think_cd:
		last_think = "cooldown"
		return
	for pri in range(1, 4):
		for work in Defs.WORK_ORDER:
			if priorities.get(work, 4) == pri:
				var j: Dictionary = Game.jobs.find_job_for(self, work)
				if not j.is_empty():
					think_cd = 0
					last_think = "take:%s" % work
					take_job(j)
					return
	# aucun travail disponible : re-scanner moins souvent
	think_cd = Game.tick + 90
	last_think = "none"
	if idle_since == 0:
		idle_since = Game.tick
	elif Game.tick - idle_since > 900 and Game.tick > wander_cd:
		wander_cd = Game.tick + 2400
		idle_since = 0
		_wander(6.0)

func _wander(radius: float) -> void:
	var best := tile()
	for i in 8:
		var v := tile() + Vector2i(roundi(cos(TAU * i / 8.0) * radius), roundi(sin(TAU * i / 8.0) * radius))
		if Game.world.walkable(v):
			best = v
			break
	if _start_path_to(best):
		idle_since = 0

func take_job(j: Dictionary) -> void:
	job = j
	idle_since = 0
	var kind: String = j.get("kind", "")
	if kind == "sleep":
		if _start_path_to(j.get("stand", tile())):
			state = ST_MOVE
		else:
			# lit inaccessible : libérer la réservation et dormir sur place
			_release_reservations()
			_m_needs._fall_asleep_ground()
		return
	if kind == "fight":
		_m_combat._fight_begin()
		return
	if _start_path_to(j.get("stand", j.get("target", tile()))):
		state = ST_MOVE
	else:
		# cible momentanément inaccessible : ne pas la reprendre tout de suite
		last_think = "pathfail:" + j.get("kind", "?")
		cancel_job()
		Game.jobs.mark_unreachable(self, j)
		think_cd = Game.tick + 45
		last_cancel = {"tick": Game.tick, "kind": j.get("kind", "?"),
				"target": j.get("target", Vector2i.ZERO), "stand": j.get("stand", Vector2i.ZERO),
				"reason": "path", "tile": tile()}

func cancel_job() -> void:
	if job.is_empty() and path.is_empty():
		return
	drop_carrying()
	_release_reservations()
	job = {}
	path = PackedVector2Array()
	path_i = 0
	state = ST_IDLE
	idle_since = Game.tick

func drop_carrying() -> void:
	if not carrying.is_empty():
		Game.world.add_item(tile(), carrying.get("id", Defs.WOOD), carrying.get("n", 0),
			carrying.get("quality", -1))
		carrying = {}

func leave_map() -> void:
	## Quitte la carte pour une caravane du joueur (carte du monde, vague 4) :
	## dépose ce qu'il porte et libère ses réservations.
	drop_carrying()
	_release_reservations()
	job = {}
	path = PackedVector2Array()
	path_i = 0

func _release_reservations() -> void:
	for key in Game.world.pawn_reservations(id):
		Game.world.unreserve(key)

# ---------------------------------------------------------------- déplacement

func _start_path_to(dest: Vector2i, adjacent := false) -> bool:
	path = PathFinder.find_path(Game.world, tile(), dest, adjacent)
	path_i = 1
	return path.size() > 0

func _move_step() -> void:
	if path_i >= path.size():
		_arrive()
		return
	var budget := move_speed()
	while budget > 0.0:
		var target := tile_center(path[path_i])
		var to := target - pos
		var d := to.length()
		if d <= budget:
			pos = target
			budget -= d
			path_i += 1
			if path_i >= path.size():
				_arrive()
				return
		else:
			pos += to / d * budget
			facing = 1 if to.x > 0.01 else (-1 if to.x < -0.01 else facing)
			budget = 0.0
	position = pos * Defs.TILE

# ---------------------------------------------------------------- arrivées

func _arrive() -> void:
	var kind: String = job.get("kind", "")
	match kind:
		"eat":
			state = ST_EAT
			eat_timer = 60
		"drug":
			state = ST_WORK   # vague 14 : avaler la dose sur la pile
		"joy":
			_m_needs._joy_arrive()
		"sleep":
			state = ST_SLEEP
		"haul":
			if job.get("phase", "") == "deliver":
				if job.has("fuel_to") and not carrying.is_empty():
					# réapprovisionnement (vague 5) : le chargement part
					# dans le générateur (bois) ou la tourelle (munitions)
					var fb: Building = Game.world.buildings.get(job.fuel_to)
					if fb != null and not fb.blueprint:
						var fd: Dictionary = fb.def()
						if fd.has("fuel_max"):
							fb.fuel = minf(fd.fuel_max, fb.fuel + carrying.n)
						elif fd.has("ammo_max"):
							fb.ammo = mini(fd.ammo_max, fb.ammo + carrying.n)
						elif fd.has("shell_max"):   # vague 13 : obusiers du mortier
							var sid: String = job.get("item_id", fd.get("shell_item", Defs.SHELL_HE))
							fb.shells[sid] = int(fb.shells.get(sid, 0)) + carrying.n
						elif fd.has("foam_max"):    # vague 13 : charges de l'éteigneur
							fb.foam_charges = mini(int(fd.foam_max), fb.foam_charges + carrying.n)
					carrying = {}
				elif not carrying.is_empty():
					Game.world.add_item(job.dest, carrying.id, carrying.n, carrying.get("quality", -1))
					carrying = {}
				_m_work.finish_job()
				return
			_m_build._pickup_items(job.source, job.item_id, job.take)
			if carrying.is_empty():
				cancel_job()
				return
			if _start_path_to(job.dest):
				job["phase"] = "deliver"
				state = ST_MOVE
			else:
				cancel_job()
		"build":
			_m_build._build_arrive()
		"build_floor":
			_m_build._floor_arrive()
		"clean", "deconstruct_floor":
			state = ST_WORK
		"deep_drill":
			state = ST_WORK
		"cook":
			_m_craft._cook_arrive()
		"tend":
			_m_medical._tend_arrive()
		"capture":
			_m_medical._capture_arrive()
		"feed":
			_m_medical._feed_arrive()
		"craft":
			_m_craft._craft_arrive()
		"research":
			state = ST_WORK   # bosse au banc tant que le projet n'est pas fini
		"firefight":
			# à portée du feu : commencer à l'arroser
			if not Game.world.fires.has(Game.world.idx_of(job.get("target", tile()))):
				cancel_job()
			else:
				state = ST_WORK
		"loot":
			if not _m_work._desig_job_valid("loot"):
				cancel_job()
			else:
				state = ST_WORK
		"chop", "harvest", "mine", "deconstruct", "deconstruct_floor":
			if not _m_work._desig_job_valid(kind):
				cancel_job()
			else:
				state = ST_WORK
		"equip":
			_m_gear._equip_arrive()
		"fetch_ammo":
			_m_gear._fetch_ammo_arrive()
		"tame", "train_animal", "collect_product", "slaughter":
			# apprivoisement : d'abord ramasser la nourriture désignée
			if kind == "tame" and job.get("mode", "") == "fetch":
				Game.world.unreserve(_m_needs._rkey(job.get("src", tile())))
				_m_build._pickup_items(job.get("src", tile()), job.get("item_id", Defs.RICE), 1)
				if carrying.is_empty():
					cancel_job()
					return
				job["mode"] = "deliver"
			# le travail animal se règle en _work_step (la cible bouge : poursuite)
			state = ST_WORK
		"draft_move":
			# ordre de déplacement accompli : rester à poste
			_m_work.finish_job()
		"flee":
			_m_work.finish_job()
		_:
			state = ST_WORK

# ================================================================ DÉLÉGATION (API publique conservée)

func randomize_look(rng: RandomNumberGenerator) -> void:
	_m_identity.randomize_look(rng)

func _default_drug_policy() -> void:
	_m_identity._default_drug_policy()

func _default_schedule() -> void:
	_m_identity._default_schedule()

func randomize_personality(rng: RandomNumberGenerator) -> void:
	_m_identity.randomize_personality(rng)

func assign_smart_priorities() -> void:
	_m_identity.assign_smart_priorities()

func _wear(apparel_id: String) -> void:
	_m_gear._wear(apparel_id)

func drop_apparel(slot: String) -> void:
	_m_gear.drop_apparel(slot)

func belt_id() -> String:
	return _m_gear.belt_id()

func _belt_emergency(by) -> void:
	_m_gear._belt_emergency(by)

func _refresh_trait_cache() -> void:
	_m_identity._refresh_trait_cache()

func gain_xp(skill: String, amount: float) -> void:
	_m_identity.gain_xp(skill, amount)

func weapon_def() -> Dictionary:
	return _m_gear.weapon_def()

func has_ranged_weapon() -> bool:
	return _m_gear.has_ranged_weapon()

func weapon_name() -> String:
	return _m_gear.weapon_name()

func equip_weapon(def_id: String, quality := -1) -> void:
	_m_gear.equip_weapon(def_id, quality)

func unequip_weapon() -> void:
	_m_gear.unequip_weapon()

func weapon_is_better(def_id: String, quality: int) -> bool:
	return _m_gear.weapon_is_better(def_id, quality)

func draft_order(kind: String, target = null) -> bool:
	return _m_combat.draft_order(kind, target)

func _update_needs() -> void:
	_m_needs._update_needs()

func _update_env_needs(_night: bool) -> void:
	_m_needs._update_env_needs(_night)

func _near_table() -> bool:
	return _m_needs._near_table()

func start_mental_break() -> void:
	_m_mental.start_mental_break()

func take_drug(drug_id: String) -> bool:
	return _m_needs.take_drug(drug_id)

func withdrawal_active(drug_id: String) -> bool:
	return _m_needs.withdrawal_active(drug_id)

func _drug_step() -> void:
	_m_needs._drug_step()

func _try_start_drug(drug_id: String) -> bool:
	return _m_needs._try_start_drug(drug_id)

func _rkey(t: Vector2i) -> String:
	return _m_needs._rkey(t)

func _work_step() -> void:
	_m_work._work_step()

func finish_job() -> void:
	_m_work.finish_job()

func _build_work_tick() -> void:
	_m_build._build_work_tick()

func _draft_auto_engage() -> bool:
	return _m_combat._draft_auto_engage()

func _fight_step() -> void:
	_m_combat._fight_step()

func _tend_arrive() -> void:
	_m_medical._tend_arrive()

func _tend_work_tick() -> void:
	_m_medical._tend_work_tick()

func _hospital_care_mult(patient: Pawn) -> float:
	return _m_medical._hospital_care_mult(patient)

# ================================================================ RENDU

## Signature de rendu : un colon idle sans animation ne redessine que si un
## élément lu par _draw change (perf rendu). Les animations continues
## (pulsations sélection/draft, bob, swing, Zzz, « ! » de crise) forcent le
## redraw chaque frame.
var _r_facing := 0
var _r_state := -1
var _r_weapon := ""
var _r_carry := ""
var _r_hp := -1
var _r_jk := ""
var _r_sel := false
var _r_draft := false
var _r_break := false
var _r_shirt := Color()
var _r_skin := Color()
var _r_hair := Color()
var _r_hair_style := -1
var _r_gear := ""

func _process(_d: float) -> void:
	position = pos * Defs.TILE
	z_index = WorldView.z_for_pos_y(pos.y)
	if state == ST_MOVE:
		var t := float(Game.tick) * 0.35
		position.y += sin(t) * 0.8
	# flash rouge après un coup (propriété CanvasItem : aucun redraw requis)
	if Game.tick < flash_until:
		modulate = Color(2.2, 0.55, 0.55)
	else:
		modulate = Color.WHITE
	var sel: bool = Game.is_selected(self) or Game.selected_pawns.has(self)
	# animations continues : sélection, draft, crise, travail, marche, sommeil
	if sel or drafted or not break_id.is_empty() or state == ST_MOVE \
			or state == ST_WORK or state == ST_SLEEP:
		queue_redraw()
		return
	# statique : redessiner seulement si un élément visuel change
	if facing != _r_facing or state != _r_state or weapon != _r_weapon \
			or carrying.get("id", "") != _r_carry or roundi(hp) != _r_hp \
			or job.get("kind", "") != _r_jk or sel != _r_sel or drafted != _r_draft \
			or (not break_id.is_empty()) != _r_break or shirt != _r_shirt \
			or skin != _r_skin or hair != _r_hair or hair_style != _r_hair_style \
			or gear_sig() != _r_gear:
		_r_facing = facing
		_r_state = state
		_r_weapon = weapon
		_r_carry = str(carrying.get("id", ""))
		_r_hp = roundi(hp)
		_r_jk = str(job.get("kind", ""))
		_r_sel = sel
		_r_draft = drafted
		_r_break = not break_id.is_empty()
		_r_shirt = shirt
		_r_skin = skin
		_r_hair = hair
		_r_hair_style = hair_style
		_r_gear = gear_sig()
		queue_redraw()

func _draw() -> void:
	var selected: bool = Game.is_selected(self) or Game.selected_pawns.has(self)
	# Ombre douce au sol
	draw_texture_rect(TexGen.shadow(), Rect2(-8.5, -2.5, 17.0, 9.5), false)
	# Anneau / crochets de sélection façon RimWorld
	if selected:
		var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.006)
		var gold := Color(1.0, 0.86, 0.28, 0.92 * pulse)
		draw_arc(Vector2(0, -5), 10.5, 0, TAU, 40, gold, 1.4)
		draw_arc(Vector2(0, -5), 12.2, 0, TAU, 40, Color(1.0, 0.86, 0.28, 0.26 * pulse), 1.0)
	# Anneau bleu de mobilisation (draft)
	if drafted:
		var dpulse := 0.8 + 0.2 * sin(Time.get_ticks_msec() * 0.004)
		draw_arc(Vector2(0, -5), 13.6, 0, TAU, 40, Color(0.42, 0.66, 0.98, 0.85 * dpulse), 1.3)
	# Corps orienté sans inverser les textes
	var body_rot := (PI / 2.0) if state == ST_SLEEP else 0.0
	var bob_rot := sin(float(Game.tick) * 0.32) * 0.05 if state == ST_MOVE else 0.0
	draw_set_transform(Vector2(0, -5), body_rot + bob_rot, Vector2(facing, 1.0))
	var body: Texture2D = TexGen.pawn(shirt, skin, hair, visual_hair_style(), false, appearance())
	draw_texture_rect(body, Rect2(-7.5, -14.0, 15.0, 20.0), false)
	# Outil / arme lors du travail ou du combat
	var jk: String = job.get("kind", "")
	if state == ST_WORK or jk == "fight":
		var swing := sin(Time.get_ticks_msec() * 0.014 + float(id)) * 0.45
		draw_set_transform(Vector2(5.5 * facing, -7.0), swing * facing, Vector2(facing, 1.0))
		if jk == "fight" and not weapon.is_empty():
			# arme à distance : arc tendu ou canon selon la famille
			var is_bow: bool = weapon in [Defs.W_BOW, Defs.W_CROSSBOW]
			if is_bow:
				draw_arc(Vector2(2.5, -2.0), 5.0, -1.2, 1.2, 12, Color("#8a6134"), 1.6)
				draw_line(Vector2(2.5 + cos(-1.2) * 5.0, -2.0 + sin(-1.2) * 5.0),
					Vector2(2.5 + cos(1.2) * 5.0, -2.0 + sin(1.2) * 5.0), Color("#d8cfae"), 1.0)
				draw_line(Vector2(-1.5, -2.0), Vector2(7.0, -2.0), Color("#e8dfae"), 1.1)
			else:
				draw_line(Vector2(-2, 1), Vector2(7.5, -3.5), Color("#5d6672"), 2.0)
				draw_line(Vector2(-1, 0.2), Vector2(1.5, 2.2), Color("#3a3f46"), 1.4)
		elif jk == "fight":
			draw_line(Vector2(0, 1), Vector2(5.5, -5.5), Color("#cfdbe6"), 1.6)
			draw_line(Vector2(-1, 0), Vector2(1.5, 2.0), Color("#b38439"), 1.4)
		elif jk == "firefight":
			# seau d'eau brandi, gerbe vers la cible
			var splash := sin(Time.get_ticks_msec() * 0.02 + float(id)) * 0.5
			draw_set_transform(Vector2(5.5 * facing, -7.0), splash * facing, Vector2(facing, 1.0))
			draw_rect(Rect2(1.0, -4.5, 5.0, 4.5), Color("#6a5238"))
			draw_line(Vector2(3.5, -4.5), Vector2(9.0, -9.5 - splash * 3.0), Color(0.5, 0.72, 0.95), 1.6)
			draw_line(Vector2(5.0, -5.5), Vector2(10.0, -10.5 - splash * 2.0), Color(0.62, 0.82, 1.0), 1.2)
		elif jk in ["chop", "mine", "build", "deconstruct", "loot"]:
			draw_line(Vector2(0, 2), Vector2(4.5, -4.5), Color("#8a6134"), 1.2)
			draw_line(Vector2(2.5, -4.5), Vector2(5.5, -2.0), Color("#aebbc7"), 1.6)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif drafted and not weapon.is_empty():
		# mobilisé : l'arme portée visible sur le flanc
		draw_set_transform(Vector2(6.0 * facing, -8.0), 0.0, Vector2(facing, 1.0))
		var is_bow2: bool = weapon in [Defs.W_BOW, Defs.W_CROSSBOW]
		draw_line(Vector2(0, 3), Vector2(0, -6.0) if is_bow2 else Vector2(6.0, -1.5),
			Color("#8a6134") if is_bow2 else Color("#5d6672"), 1.8)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Zzz animés pendant le sommeil
	if state == ST_SLEEP:
		var zt := fmod(Time.get_ticks_msec() * 0.001 + float(id) * 0.3, 1.0)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(3.0 + zt * 3.0, -10.0 - zt * 7.0), "z",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.75, 0.88, 1.0, 1.0 - zt))
	# marqueur de crise mentale ("!" rouge pulsant)
	if not break_id.is_empty():
		var bp := 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.008)
		var bfont := ThemeDB.fallback_font
		draw_string(bfont, Vector2(-6.0, -25.0), "!",
			HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Color(1.0, 0.32, 0.26, bp))
		draw_string(bfont, Vector2(2.0, -25.0), "!",
			HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Color(1.0, 0.32, 0.26, bp * 0.75))
	# Objet transporté
	if not carrying.is_empty():
		var it: Texture2D = TexGen.item(carrying.get("id", Defs.WOOD))
		draw_texture_rect(it, Rect2(-5.0, -24.5, 10.0, 10.0), false, Color(1, 1, 1, 0.96))
	# Barre de vie si blessé
	if hp < 100.0 and not dead:
		var frac := clampf(hp / 100.0, 0.0, 1.0)
		draw_rect(Rect2(-8, -23.5, 16, 3), Color(0.06, 0.05, 0.04, 0.88))
		draw_rect(Rect2(-7.5, -23.0, 15.0 * frac, 2.0),
				Color(0.35, 0.86, 0.38) if frac > 0.5 else (Color(0.95, 0.72, 0.22) if frac > 0.25 else Color(0.92, 0.28, 0.24)))
