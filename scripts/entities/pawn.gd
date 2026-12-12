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
var _near_fire_cache := -1    # tick du dernier scan « près d'un feu » (pyromane)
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

# ================================================================ IDENTITÉ

func randomize_look(rng: RandomNumberGenerator) -> void:
	shirt = Color.from_hsv(rng.randf(), 0.55, rng.randf_range(0.5, 0.75))
	skin = Color.from_hsv(rng.randf_range(0.05, 0.11), 0.45, rng.randf_range(0.55, 0.8))
	hair = Color.from_hsv(rng.randf_range(0.05, 0.12), 0.5, rng.randf_range(0.15, 0.35))
	hair_style = rng.randi_range(0, 2)
	speed_mult = rng.randf_range(0.85, 1.15)
	pname = Defs.rand_name(rng)
	for sk in Defs.SKILLS:
		skills[sk] = {"lv": rng.randi_range(2, 8), "xp": 0.0, "passion": 0}
	priorities = {
		Defs.WORK_DEFENSE: 1, Defs.WORK_DOCTOR: 3, Defs.WORK_HAUL: 3,
		Defs.WORK_BUILD: 2, Defs.WORK_GROW: 2, Defs.WORK_CUT: 3,
		Defs.WORK_MINE: 2, Defs.WORK_DRILL: 3, Defs.WORK_COOK: 3, Defs.WORK_HUNT: 3,
		Defs.WORK_RESEARCH: 3, Defs.WORK_CRAFT: 3, Defs.WORK_FIREFIGHT: 1,
		Defs.WORK_ANIMALS: 3, Defs.WORK_CLEAN: 3,
	}
	_default_drug_policy()
	if schedule.is_empty():
		_default_schedule()

func _default_drug_policy() -> void:
	## Politique initiale : les drogues « sociales » (bière, herbe, ambroisie)
	## sont autorisées, les produits durs interdits (le joueur peut changer).
	for drug_id in Defs.DRUGS:
		drug_policy[drug_id] = bool(Defs.DRUGS[drug_id].get("policy", false))

func _default_schedule() -> void:
	## Tout « travail » par défaut (le cerveau gère faim/sommeil par besoins,
	## comme avant la vague 2). Le joueur affine via l'onglet Planning.
	schedule.clear()
	for i in 24:
		schedule.append(1)

func randomize_personality(rng: RandomNumberGenerator) -> void:
	## Histoire, traits, passions, âge et vêtements de départ.
	backstory = Defs.BACKSTORIES.keys()[rng.randi() % Defs.BACKSTORIES.size()]
	var bd: Dictionary = Defs.BACKSTORIES[backstory]
	for sk in bd.get("skills", {}):
		if skills.has(sk):
			skills[sk].lv = mini(20, skills[sk].lv + int(bd.skills[sk]))
		else:
			skills[sk] = {"lv": int(bd.skills[sk]), "xp": 0.0, "passion": 0}
	traits.clear()
	for t in bd.get("traits_forced", []):
		traits.append(t)
	# 1 à 2 traits aléatoires compatibles (ni doublon ni conflit)
	var extra := rng.randi_range(1, 2)
	var pool: Array = Defs.TRAITS.keys().duplicate()
	for i in extra:
		var tries := 0
		while tries < 12 and not pool.is_empty():
			tries += 1
			var t: String = pool[rng.randi() % pool.size()]
			if traits.has(t):
				pool.erase(t)
				continue
			var ok := true
			for mine in traits:
				var conflicts: Array = Defs.TRAITS[mine].get("conflicts", [])
				if conflicts.has(t) \
						or Defs.TRAITS[t].get("conflicts", []).has(mine):
					ok = false
					break
			if ok:
				traits.append(t)
				pool.erase(t)
				break
	# passions : celle de la backstory (1 flamme, 35 % deux) + 0-2 autres
	var main_passion: String = bd.get("passion", "")
	if not main_passion.is_empty() and skills.has(main_passion):
		skills[main_passion].passion = 2 if rng.randf() < 0.35 else 1
	var others: Array = Defs.SKILLS.keys().duplicate()
	others.erase(main_passion)
	for i in rng.randi_range(0, 2):
		var sk: String = others[rng.randi() % others.size()]
		skills[sk].passion = 1
	age = rng.randf_range(21.0, 47.0)
	# vêtements de départ : tunique + pantalon, parfois casquette ou veste cuir
	apparel = {}
	_wear("shirt_cloth" if rng.randf() > 0.15 else "vest_leather")
	_wear("pants_cloth")
	if rng.randf() < 0.35:
		_wear("cap_leather")
	if schedule.is_empty():
		_default_schedule()
	_refresh_trait_cache()
	assign_smart_priorities()

func assign_smart_priorities() -> void:
	## Adapte les priorités de travail (1..3) aux compétences et passions réelles du colon.
	priorities[Defs.WORK_DEFENSE] = 1
	priorities[Defs.WORK_FIREFIGHT] = 1
	priorities[Defs.WORK_HAUL] = 3
	priorities[Defs.WORK_CLEAN] = 3
	for work in Defs.WORKS:
		var sk_id = Defs.WORKS[work].get("skill", null)
		if sk_id == null or str(sk_id).is_empty():
			continue
		if work == Defs.WORK_DEFENSE:
			continue
		var score := skill_lv(str(sk_id)) + passion(str(sk_id)) * 4
		priorities[work] = 1 if score >= 10 else (2 if score >= 6 else 3)

func _wear(apparel_id: String) -> void:
	## Enfile un vêtement (slot unique, l'ancien est remplacé).
	var d: Dictionary = Defs.APPAREL[apparel_id]
	apparel[d.slot] = {"id": apparel_id, "hp": d.hp}

func drop_apparel(slot: String) -> void:
	## Vague 15 : retire la pièce portée sur `slot` et la dépose au sol si
	## elle tient encore (usure < 75 %), sinon elle est mise au rebut.
	var a: Dictionary = apparel.get(slot, {})
	if a.is_empty() or a.get("hp", 0.0) <= 0.0:
		return
	var app_id: String = a.get("id", "")
	var item_id: String = Defs.APPAREL_ITEMS.get(app_id, "")
	apparel.erase(slot)
	if not item_id.is_empty():
		var ad: Dictionary = Defs.APPAREL.get(app_id, {})
		if float(a.get("hp", 0.0)) > float(ad.get("hp", 60.0)) * 0.25:
			Game.world.add_item(tile(), item_id, 1, -1)
	Game.stats_changed.emit()

func apparel_armor(slot: String, canon := "sharp") -> float:
	## Part des dégâts absorbée par le vêtement du slot pour un type de
	## dégât canonisé (vague 15) ; les pièces anciennes n'ont qu'une valeur
	## "armor" générique (fallback).
	var a: Dictionary = apparel.get(slot, {})
	if a.is_empty() or a.get("hp", 0.0) <= 0.0:
		return 0.0
	var ad: Dictionary = Defs.APPAREL.get(a.get("id", ""), {})
	return float(ad.get("armor_" + canon, ad.get("armor", 0.0)))

# ================================================================ ceintures utilitaires (vague 15)

func belt_id() -> String:
	## Id de la ceinture portée ("" si aucune/usée).
	var belt: Dictionary = apparel.get("belt", {})
	return belt.get("id", "") if belt.get("hp", 0.0) > 0.0 else ""

func _belt_absorb(dmg: float) -> float:
	## Ceinture bouclier : amortit un coup (80 %), puis recharge pendant
	## shield_cd ticks. La ceinture s'use à chaque absorption et casse à 0.
	if dmg <= 0.0 or belt_id() != "shield_belt":
		return dmg
	var belt: Dictionary = apparel.belt
	if Game.tick < int(belt.get("cd_until", 0)):
		return dmg
	var ad: Dictionary = Defs.APPAREL.get("shield_belt", {})
	dmg *= (1.0 - float(ad.get("shield", 0.8)))
	belt.cd_until = Game.tick + int(ad.get("shield_cd", 1200))
	belt.hp = maxf(0.0, float(belt.get("hp", 0.0)) - dmg * 1.5)
	if belt.hp <= 0.0:
		apparel.erase("belt")
	Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -30), "bouclier",
		Color(0.4, 0.85, 0.95))
	return dmg

func _belt_emergency(by) -> void:
	## Jump pack : bond automatique à l'opposé de l'agresseur sous 35 % de
	## vie. Smokepop : nuage de fumée autour du porteur sous 40 % (la fumée
	## limite la vision des tireurs, cf vague 13). Usure à chaque usage.
	if dead:
		return
	var belt: Dictionary = apparel.get("belt", {})
	if belt.is_empty() or belt.get("hp", 0.0) <= 0.0:
		return
	var bid: String = belt.get("id", "")
	if bid == "jump_pack" and hp < 35.0 and Game.tick >= int(belt.get("cd_until", 0)):
		var ad: Dictionary = Defs.APPAREL.get("jump_pack", {})
		var dir := Vector2(1.0, 0.0)
		if by != null and is_instance_valid(by) and "pos" in by:
			dir = pos - by.pos
			if dir.length() < 0.01:
				dir = Vector2(1.0, 0.0)
			dir = dir.normalized()
		var dist: float = float(ad.get("jump_dist", 8.0))
		var dest := tile() + Vector2i(roundi(dir.x * dist), roundi(dir.y * dist))
		# cherche une tuile atterrissable autour du point de chute
		var landed := false
		for radius_a in [0, 1, 2, 3, 4]:
			var radius: int = radius_a
			for d: Vector2i in Combat.DIRS4:
				var cand := dest + d * radius
				if Game.world.walkable(cand) and Game.world.building_at(cand) == null:
					pos = Vector2(cand.x + 0.5, cand.y + 0.5)
					position = pos * Defs.TILE
					path = PackedVector2Array()
					path_i = 0
					landed = true
					break
			if landed:
				break
		if landed:
			cancel_job()  # le job (et ses réservations) n'a plus de sens après le bond
			belt.cd_until = Game.tick + int(ad.get("jump_cd", 3600))
			belt.hp = maxf(0.0, float(belt.get("hp", 0.0)) - 15.0)
			if belt.hp <= 0.0:
				apparel.erase("belt")
			Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -30), "bond !",
				Color(0.95, 0.75, 0.45))
	elif bid == "smokepop_belt" and hp < 40.0 and Game.tick >= int(belt.get("cd_until", 0)):
		var ad2: Dictionary = Defs.APPAREL.get("smokepop_belt", {})
		belt.cd_until = Game.tick + int(ad2.get("smoke_cd", 6000))
		DefenseSystem.add_smoke(tile(), 3.0, DefenseSystem.SMOKE_TICKS)
		belt.hp = maxf(0.0, float(belt.get("hp", 0.0)) - 20.0)
		if belt.hp <= 0.0:
			apparel.erase("belt")
		Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -30), "fumée !",
			Color(0.6, 0.65, 0.7))

func has_trait(t: String) -> bool:
	return traits.has(t)

func trait_float(field: String, default_v: float) -> float:
	var out := default_v
	for t in traits:
		out *= Defs.TRAITS.get(t, {}).get(field, 1.0)
	return out

func _refresh_trait_cache() -> void:
	## Agrège les effets des traits une fois pour toutes (les traits ne
	## changent pas en cours de partie).
	trait_work_mult = trait_float("work_mult", 1.0)
	trait_move_mult = trait_float("move_mult", 1.0)
	trait_mood_offset = 0.0
	trait_break_shift = 0.0
	hunger_rate = 100.0 / (2.0 * Defs.TICKS_PER_DAY) * trait_float("hunger_mult", 1.0)
	for t in traits:
		var d: Dictionary = Defs.TRAITS.get(t, {})
		trait_mood_offset += d.get("mood_offset", 0.0)
		trait_break_shift += d.get("break_shift", 0.0)

func break_threshold() -> float:
	## Humeur sous laquelle la crise mentale menace (décalée par les traits).
	return 25.0 + trait_break_shift

func visual_hair_style() -> int:
	return (hair_style + (id % 2) * 3) % 6

func skill_lv(skill: String) -> int:
	var s: Dictionary = skills.get(skill, {"lv": 0})
	return s.lv

func passion(skill: String) -> int:
	var s: Dictionary = skills.get(skill, {})
	return int(s.get("passion", 0))

func gain_xp(skill: String, amount: float) -> void:
	if not Defs.SKILLS.has(skill):
		return
	if not skills.has(skill):
		skills[skill] = {"lv": 0, "xp": 0.0, "passion": 0}
	var s: Dictionary = skills[skill]
	# passions : ×1.5 (une flamme) ou ×2.25 (deux flammes) l'expérience gagnée
	var p := int(s.get("passion", 0))
	if p > 0:
		amount *= 1.5 if p == 1 else 2.25
	s.xp += amount
	var need: float = 800.0 + s.lv * 300.0
	while s.xp >= need and s.lv < 20:
		s.xp -= need
		s.lv += 1
		need = 800.0 + s.lv * 300.0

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

# ================================================================ ARMES & DRAFT

func weapon_def() -> Dictionary:
	return Defs.WEAPONS.get(weapon, {})

func has_ranged_weapon() -> bool:
	return not weapon.is_empty()

func weapon_name() -> String:
	if weapon.is_empty():
		return "Poings"
	var w := weapon_def()
	var txt: String = w.get("name", "?")
	if weapon_quality >= 0:
		txt += " (%s)" % Defs.quality_name(weapon_quality)
	return txt

func equip_weapon(def_id: String, quality := -1) -> void:
	weapon = def_id
	weapon_quality = quality

func unequip_weapon() -> void:
	## Dépose l'arme équipée au sol (pile d'objet d'arme).
	if weapon.is_empty():
		return
	var item_id: String = weapon_def().get("item", "")
	if not item_id.is_empty():
		Game.world.add_item(tile(), item_id, 1, weapon_quality)
	weapon = ""
	weapon_quality = -1

func weapon_is_better(def_id: String, quality: int) -> bool:
	## L'arme au sol (def_id, quality) vaut-elle un échange ?
	if weapon.is_empty():
		return true
	var cur_tier: int = weapon_def().get("tier", 0)
	var new_tier: int = Defs.WEAPONS[def_id].get("tier", 0)
	if new_tier != cur_tier:
		return new_tier > cur_tier
	return quality > weapon_quality

func draft_order(kind: String, target = null) -> bool:
	## Ordre manuel du joueur sur un colon mobilisé : move / attack / tend.
	if not drafted or dead:
		return false
	cancel_job()
	match kind:
		"move":
			var t: Vector2i = target
			job = {"kind": "draft_move", "stand": t, "target": t, "manual": true}
			if not _start_path_to(t):
				cancel_job()
				return false
			state = ST_MOVE
		"attack":
			var foe = target
			if foe == null or foe.dead:
				return false
			job = {"kind": "fight", "foe": foe, "work_left": 1.0, "cd": 30, "chase": 0, "manual": true}
			path = PackedVector2Array()
			path_i = 0
			state = ST_MOVE
		"tend":
			var patient: Pawn = target
			if patient == null or patient.dead:
				return false
			job = {"kind": "tend", "mode": "go_patient", "stand": patient.tile(),
				"patient": patient, "work_left": 500.0, "manual": true}
			if not _start_path_to(patient.tile(), true):
				cancel_job()
				return false
			state = ST_MOVE
		_:
			return false
	return true

# ================================================================ PENSÉES / HUMEUR

func add_thought(thought_id: String, days := 1.0) -> void:
	var exp_tick: int = Game.tick + int(days * Defs.TICKS_PER_DAY)
	if thoughts.has(thought_id):
		thoughts[thought_id].expires = exp_tick   # rafraîchit sans réallouer le dictionnaire
	else:
		thoughts[thought_id] = {"expires": exp_tick}

func _update_needs() -> void:
	needs.food = maxf(0.0, needs.food - hunger_rate)
	if state == ST_SLEEP:
		needs.rest = minf(100.0, needs.rest + 100.0 / REST_FULL_TICKS)
		health.adjust_display(0.004)  # on guérit en dormant
	else:
		needs.rest = maxf(0.0, needs.rest - 100.0 / (1.25 * Defs.TICKS_PER_DAY))
	# joie : s'érode lentement (pleine → vide en ~2 jours sans loisir)
	needs.joy = maxf(0.0, needs.get("joy", 75.0) - 100.0 / (2.0 * Defs.TICKS_PER_DAY))
	# vieillissement : un an tous les 60 jours
	age += 1.0 / (60.0 * Defs.TICKS_PER_DAY)
	# famine
	if needs.food <= 0.0:
		if health.adjust_display(-0.004) <= 0.0:
			die()
	# pensées dynamiques, expiration, humeur et crises : toutes les 25 ticks
	# (la décroissance des besoins reste continue, l'humeur fluctue lentement)
	if Game.tick % 25 != 0:
		return
	if needs.food < 15.0:
		add_thought("hungry", 0.2)
	var night := Game.hour() >= 22.0 or Game.hour() < 6.0
	if needs.rest < 15.0 and not (night and has_trait("night_owl")):
		add_thought("tired", 0.2)
	if needs.get("joy", 75.0) < 15.0:
		add_thought("bored", 0.4)
	elif needs.get("joy", 75.0) > 80.0:
		add_thought("entertained", 0.3)
	_update_env_needs(night)
	# expiration
	for t in thoughts.keys():
		if thoughts[t].expires < Game.tick:
			thoughts.erase(t)
	# humeur : base + pensées + traits (offsets permanents et conditions)
	var m := 60.0 + trait_mood_offset
	for t in thoughts:
		m += Defs.THOUGHTS[t]["mood"]
	if night and has_trait("night_owl"):
		m += 5.0
	if has_trait("pyromaniac") and _near_fire():
		add_thought("on_fire_mood", 0.3)
	mood = clampf(m, 5.0, 100.0)
	# crise mentale : sous le seuil (décalé par les traits) après un délai,
	# le colon craque selon sa personnalité (voir MENTAL_BREAKS)
	if mood < break_threshold() and break_id.is_empty():
		if low_mood_since < 0:
			low_mood_since = Game.tick
		elif Game.tick - low_mood_since > Defs.TICKS_PER_HOUR:
			low_mood_since = -1
			start_mental_break()
	else:
		low_mood_since = -1

func _update_env_needs(_night: bool) -> void:
	## Besoins d'environnement (vague 11) : confort, beauté, extérieur, espace.
	## Appelé toutes les 25 ticks (avec les pensées, jamais par tick).
	var w := Game.world
	var t := tile()
	var room: Room = w.room_at(t)
	var inside := room != null
	# Confort : qualité du lit occupé (sinon s'érode lentement)
	if state == ST_SLEEP:
		var bed: Building = w.building_at(t)
		var q := 0
		if bed != null and bed.def().get("bed", false) and not bed.blueprint:
			q = bed.quality if bed.quality >= 0 else 1
		needs["comfort"] = clampf(needs.get("comfort", 70.0) + float(q) * 0.4 - 0.2, 0.0, 100.0)
	else:
		needs["comfort"] = maxf(0.0, needs.get("comfort", 70.0) - 0.008)
	# Beauté : de la salle courante, sinon du paysage
	var beauty_src: float = room.beauty() if inside else w.outdoor_beauty(t)
	needs["beauty"] = clampf(needs.get("beauty", 60.0)
			+ clampf(beauty_src, -5.0, 10.0) * 0.04, 0.0, 100.0)
	# Extérieur : monte dehors, descend dedans (mal du pays intérieur)
	if inside:
		needs["outdoors"] = maxf(0.0, needs.get("outdoors", 70.0) - 0.006)
	else:
		needs["outdoors"] = minf(100.0, needs.get("outdoors", 70.0) + 0.012)
	# Espace : taille de la salle
	if inside:
		needs["space"] = clampf(needs.get("space", 70.0)
				+ (float(room.size_tiles()) - 12.0) * 0.008, 0.0, 100.0)
	# Pensées de seuil (calibrées pour ne pas être punitives en permanence)
	if state == ST_SLEEP:
		if needs.get("comfort", 70.0) < 15.0:
			add_thought("uncomfortable_bed", 0.3)
		elif needs.get("comfort", 70.0) > 80.0:
			add_thought("comfortable_bed", 0.3)
	if inside:
		if room.cleanliness() < 0.3:
			add_thought("dirty_surroundings", 0.4)
		if room.size_tiles() < 3:
			add_thought("cramped_space", 0.4)
		elif room.size_tiles() > 40:
			add_thought("spacious_room", 0.3)
		# cuisine dans une chambre : seulement pour qui y DORT et si la salle
		# a le rôle « cuisine » (évite de pénaliser une grande pièce mixte)
		if state == ST_SLEEP and room.role == "kitchen" and room.beds() > 0:
			add_thought("kitchen_in_bedroom", 0.4)
	else:
		if needs.get("beauty", 60.0) < 10.0:
			add_thought("ugly_outdoors", 0.3)
		elif needs.get("beauty", 60.0) > 85.0:
			add_thought("beautiful_outdoors", 0.3)
	if needs.get("outdoors", 70.0) < 10.0:
		add_thought("cabin_fever", 0.4)
	# Maladie : haut-le-cœur (vague 11, la saleté s'accumule près des malades).
	# NB : hachage déterministe, on ne consomme PAS rng_event (les tests
	# d'intégration dépendent de la séquence d'événements).
	if (health.has_hediff("food_poisoning") or health.has_hediff("flu")) \
			and (Game.tick + id * 7919) % 2400 == 0:
		w.add_filth(t, Defs.FILTH_VOMIT, 20.0)

func _near_table() -> bool:
	## Une table à moins de 3 tuiles ? (pensée « a mangé sans table »)
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var b: Building = Game.world.building_at(tile() + Vector2i(dx, dy))
			if b != null and not b.blueprint and b.def().get("table", false):
				return true
	return false

func _near_fire() -> bool:
	## Un feu de camp ou un incendie à moins de 5 tuiles (cache 250 ticks).
	if Game.tick - _near_fire_cache < 250:
		return _near_fire_cache_result
	_near_fire_cache = Game.tick
	_near_fire_cache_result = false
	for idx in Game.world.bcat("fire"):
		var b: Building = Game.world.buildings.get(idx)
		if b != null and not b.blueprint and b.def().get("fire", false) \
				and Game.world.xy(idx).distance_to(tile()) <= 5:
			_near_fire_cache_result = true
			return true
	for idx in Game.world.fires:
		if Game.world.xy(idx).distance_to(tile()) <= 5:
			_near_fire_cache_result = true
			return true
	return false

var _near_fire_cache_result := false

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
	dmg = _belt_absorb(dmg)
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
	_belt_emergency(by)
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
		finish_job()

# ================================================================ CRISES MENTALES

func start_mental_break() -> void:
	## Le colon craque : la crise est choisie selon sa personnalité et la
	## gravité de son effondrement (mineure/majeure).
	var pool: Array = []
	var major := mood < break_threshold() - 10.0
	for brk_id in Defs.MENTAL_BREAKS:
		var d: Dictionary = Defs.MENTAL_BREAKS[brk_id]
		if d.severity == "major" and not major:
			continue
		var can: String = d.get("can", "")
		if not can.is_empty() and not traits.has(can):
			continue
		pool.append(brk_id)
	if pool.is_empty():
		pool = ["wander_sad"]
	break_id = pool[Game.rng_event.randi() % pool.size()]
	break_until = Game.tick + int(Defs.MENTAL_BREAKS[break_id].duration)
	break_target = null
	break_cd = 0
	cancel_job()
	state = ST_BREAK
	path = PackedVector2Array()
	path_i = 0
	Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -30),
		Defs.MENTAL_BREAKS[break_id].name, Color(1.0, 0.45, 0.35))

func _end_break() -> void:
	## La crise passe : séquelles éventuelles puis retour au cerveau.
	if break_id == "binge":
		add_thought("hangover", 1.0)
	break_id = ""
	break_until = -1
	break_target = null
	if not job.is_empty():
		cancel_job()  # un ordre de draft aurait pu s'immiscer pendant la crise
	path = PackedVector2Array()
	path_i = 0
	state = ST_IDLE
	idle_since = Game.tick

func _break_step() -> void:
	## Comportement par crise : errance, repli, beuverie, furie, pyromanie,
	## rage sadique.
	if Game.tick >= break_until:
		_end_break()
		return
	match break_id:
		"wander_sad":
			if path_i >= path.size():
				if Game.tick >= break_cd:
					break_cd = Game.tick + 240
					_wander(6.0)
			else:
				_break_move()
		"hide":
			pass  # reste prostré sur place
		"binge":
			if break_target == null:
				break_target = _nearest_building_tile({"fire": true})
				if break_target == null:
					if Game.tick >= break_cd:
						break_cd = Game.tick + 240
						_wander(4.0)  # pas de feu : errance avinée
					return
			var ft: Vector2i = break_target
			if tile().distance_to(ft) > 1.5:
				if path_i >= path.size():
					_start_path_to(ft, true)
				_break_move()
			# arrivé près du feu : il boit, bercé par les flammes
		"berserk":
			_break_attack(_nearest_pawn())
		"sadistic":
			_break_attack(_weakest_pawn())
		"pyromania":
			if break_target == null and Game.tick >= break_cd:
				var v0 := _nearest_flammable(24)
				if v0 == Vector2i(-1, -1):
					break_until = Game.tick  # plus rien à brûler : la crise s'éteint
					return
				break_target = v0
			if break_target != null:
				var v: Vector2i = break_target
				if tile().distance_to(v) <= 1.5:
					if Game.world.ignite(v, 3600):
						Game.spawn_float_text(Vector2(v.x + 0.5, v.y) * Defs.TILE,
							"FEU !", Color(1.0, 0.5, 0.2))
					break_target = null
					break_cd = Game.tick + 900
				else:
					if path_i >= path.size():
						_start_path_to(v, true)
					_break_move()

func _break_move() -> void:
	## Pas de déplacement pendant la crise (n'achève pas de job en arrivant).
	if path_i >= path.size():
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
				return
		else:
			pos += to / d * budget
			facing = 1 if to.x > 0.01 else (-1 if to.x < 0.01 else facing)
			budget = 0.0
	position = pos * Defs.TILE

func _break_attack(foe) -> void:
	## Frappe la cible en plein délire (fureur/sadisme).
	if foe == null or foe.dead:
		_end_break()  # plus personne à frapper
		return
	var dist: float = pos.distance_to(foe.pos)
	if dist <= 1.5:
		path = PackedVector2Array()
		path_i = 0
		break_cd -= 1
		facing = 1 if foe.pos.x > pos.x else -1
		if break_cd <= 0:
			break_cd = 40
			var dmg := 11.0 + skill_lv(Defs.SK_MELEE) * 1.2
			gain_xp(Defs.SK_MELEE, 8.0)
			foe.take_damage(dmg, self, "", "blunt")   # vague 15 : crise, coups contondants
	else:
		var foe_tile := Vector2i(floori(foe.pos.x), floori(foe.pos.y))
		if path_i >= path.size() \
				or (path.size() > 0 and Vector2i(floori(path[path.size() - 1].x),
					floori(path[path.size() - 1].y)).distance_to(foe_tile) >= 4):
			_start_path_to(foe_tile, true)
		_break_move()

func _nearest_pawn() -> Pawn:
	var best: Pawn = null
	var best_d := 1e9
	for p in Game.pawns:
		if p == self or p.dead:
			continue
		var d: float = pos.distance_to(p.pos)
		if d < best_d:
			best_d = d
			best = p
	return best

func _weakest_pawn() -> Pawn:
	var best: Pawn = null
	var best_hp := 1e9
	for p in Game.pawns:
		if p == self or p.dead:
			continue
		if p.hp < best_hp:
			best_hp = p.hp
			best = p
	return best

func _nearest_building_tile(required: Dictionary) -> Vector2i:
	## La tuile du bâtiment remplissant les conditions, la plus proche.
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	# index de catégorie quand la recherche porte sur les sources de feu
	var scan: Dictionary = Game.world.bcat("fire") if required.size() == 1 \
			and required.has("fire") and required["fire"] == true else Game.world.buildings
	for idx in scan:
		var b: Building = Game.world.buildings.get(idx)
		if b == null or b.blueprint:
			continue
		var ok := true
		for k in required:
			if not b.def().get(k, false):
				ok = false
				break
		if not ok:
			continue
		var v := Game.world.xy(idx)
		var d: float = v.distance_squared_to(tile())
		if d < best_d:
			best_d = d
			best = v
	return best

func _nearest_flammable(radius: int) -> Vector2i:
	## Tuile inflammable la plus proche (plante non-herbe ou bâtiment de bois).
	var here := tile()
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	for r in range(1, radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var v := here + Vector2i(dx, dy)
				if not Game.world.in_bounds(v) or not Game.world.walkable(v) \
						or Game.world.fires.has(Game.world.idx_of(v)):
					continue
				var flammable := false
				var p: Plant = Game.world.plant_at(v)
				if p != null and p.def_id != Defs.P_GRASS:
					flammable = true
				var b: Building = Game.world.building_at(v)
				if b != null and not b.blueprint and b.def_id in [Defs.B_WALL_WOOD,
						Defs.B_DOOR, Defs.B_STOOL, Defs.B_TABLE]:
					flammable = true
				if flammable:
					var d: float = v.distance_squared_to(here)
					if d < best_d:
						best_d = d
						best = v
		if best != Vector2i(-1, -1):
			return best
	return best

# ================================================================ CYCLE

func tick() -> void:
	if dead:
		return
	_update_needs()
	if dead:
		return
	if Game.tick % 25 == 0:
		_drug_step()   # vague 14 : sevrages et tolérance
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
				_end_break()
			cancel_job()
			if not _try_start_eat():
				eat_retry_cd = Game.tick + 120
		elif needs.rest < 6.0:
			if not break_id.is_empty():
				_end_break()
			cancel_job()
			_fall_asleep_ground()
			return
	# crise mentale : comportement dédié jusqu'à la fin de la crise
	if not break_id.is_empty():
		if state != ST_BREAK:
			state = ST_BREAK  # un job a été coupé entre-temps : reprendre la crise
		_break_step()
		return
	# le combat a son propre déroulement (poursuite dynamique)
	if not job.is_empty() and job.get("kind", "") == "fight":
		_fight_step()
		return
	# planning : sommeil forcé aux heures dites, réveil programmé sinon
	if not drafted and not schedule.is_empty():
		var block: int = schedule[int(Game.hour())]
		if block == 2:
			if state != ST_SLEEP and needs.rest < 80.0 and job.get("kind", "") != "eat":
				cancel_job()
				_try_start_sleep()
				return
		elif state == ST_SLEEP and needs.rest > 55.0:
			finish_job()  # réveil hors heures de sommeil programmées
	match state:
		ST_IDLE:
			_think()
		ST_MOVE:
			_move_step()
		ST_WORK:
			_work_step()
		ST_EAT:
			_eat_step()
		ST_SLEEP:
			_sleep_step()
		ST_BREAK:
			_break_step()

# ---------------------------------------------------------------- cerveau

func _think() -> void:
	if drafted:
		# mobilisé : seul le joueur donne les ordres ; seuls les besoins vitaux
		# (faim, épuisement) interrompent la garde à poste
		if needs.food < 22.0 and _try_start_eat():
			last_think = "draft_eat"
			return
		if needs.rest < 6.0:
			_fall_asleep_ground()
			last_think = "draft_collapse"
			return
		if _draft_auto_engage():
			last_think = "draft_fire"
			return
		last_think = "drafted"
		if idle_since == 0:
			idle_since = Game.tick
		return
	if needs.food < 30.0 and Game.tick >= think_cd and _try_start_eat():
		last_think = "eat"
		return
	if needs.rest < 25.0 and _try_start_sleep():
		last_think = "sleep"
		return
	# planning (onglet Planning) : heure programmée
	var block := 1
	if not schedule.is_empty():
		block = schedule[int(Game.hour())]
	if block == 2 and needs.rest < 80.0:
		_try_start_sleep()
		last_think = "sleep_sched"
		return
	if block == 3 and needs.get("joy", 75.0) < 92.0 and Game.tick >= think_cd:
		if _try_start_joy():
			last_think = "joy"
			return
	# loisir de secours : l'ennui mord, même sans planning
	if needs.get("joy", 75.0) < 20.0 and Game.tick >= think_cd and _try_start_joy():
		last_think = "joy_low"
		return
	# vague 14 : dose due d'une drogue autorisée (dépendance) avant le travail
	for drug_id in addictions:
		if Game.tick >= addictions[drug_id] and drug_policy.get(drug_id, false) \
				and Game.tick >= think_cd and _try_start_drug(drug_id):
			last_think = "drug"
			return
	# drogue « sociale » quand le moral flanche (politique autorisant)
	if needs.get("joy", 75.0) < 30.0 and Game.tick >= think_cd:
		for drug_id in [Defs.BEER, Defs.SMOKELEAF, Defs.AMBROSIA]:
			if drug_policy.get(drug_id, false) and _try_start_drug(drug_id):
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
			_fall_asleep_ground()
		return
	if kind == "fight":
		_fight_begin()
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
			_joy_arrive()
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
				finish_job()
				return
			_pickup_items(job.source, job.item_id, job.take)
			if carrying.is_empty():
				cancel_job()
				return
			if _start_path_to(job.dest):
				job["phase"] = "deliver"
				state = ST_MOVE
			else:
				cancel_job()
		"build":
			_build_arrive()
		"build_floor":
			_floor_arrive()
		"clean", "deconstruct_floor":
			state = ST_WORK
		"deep_drill":
			state = ST_WORK
		"cook":
			_cook_arrive()
		"tend":
			_tend_arrive()
		"capture":
			_capture_arrive()
		"feed":
			_feed_arrive()
		"craft":
			_craft_arrive()
		"research":
			state = ST_WORK   # bosse au banc tant que le projet n'est pas fini
		"firefight":
			# à portée du feu : commencer à l'arroser
			if not Game.world.fires.has(Game.world.idx_of(job.get("target", tile()))):
				cancel_job()
			else:
				state = ST_WORK
		"loot":
			if not _desig_job_valid("loot"):
				cancel_job()
			else:
				state = ST_WORK
		"chop", "harvest", "mine", "deconstruct", "deconstruct_floor":
			if not _desig_job_valid(kind):
				cancel_job()
			else:
				state = ST_WORK
		"equip":
			_equip_arrive()
		"fetch_ammo":
			_fetch_ammo_arrive()
		"tame", "train_animal", "collect_product", "slaughter":
			# apprivoisement : d'abord ramasser la nourriture désignée
			if kind == "tame" and job.get("mode", "") == "fetch":
				Game.world.unreserve(_rkey(job.get("src", tile())))
				_pickup_items(job.get("src", tile()), job.get("item_id", Defs.RICE), 1)
				if carrying.is_empty():
					cancel_job()
					return
				job["mode"] = "deliver"
			# le travail animal se règle en _work_step (la cible bouge : poursuite)
			state = ST_WORK
		"draft_move":
			# ordre de déplacement accompli : rester à poste
			finish_job()
		"flee":
			finish_job()
		_:
			state = ST_WORK

# ================================================================ DROGUES (vague 14)

func take_drug(drug_id: String) -> bool:
	## Consomme une dose : hediff temporaire, joie, tolérance, risque
	## d'overdose, et dépendance si la drogue en crée.
	if not Defs.DRUGS.has(drug_id):
		return false
	var d: Dictionary = Defs.DRUGS[drug_id]
	var dur_days: float = maxf(0.2, float(d.get("duration_days", 1.0)))
	health.add_hediff(d.hediff, "torso", 1.0, int(dur_days * Defs.TICKS_PER_DAY))
	add_thought(d.hediff, dur_days * 0.5 + 0.1)
	needs["joy"] = minf(100.0, needs.get("joy", 75.0) + float(d.get("joy", 0.0)))
	tolerance[drug_id] = tolerance.get(drug_id, 0.0) + float(d.get("tolerance", 0.0))
	# overdose : chance croissante avec la tolérance accumulée
	var od: float = float(d.get("overdose", 0.0)) * (1.0 + tolerance[drug_id] * 1.5)
	if od > 0.0 and Game.rng_event.randf() < od:
		health.add_hediff("overdose", "torso", 6.0, int(Defs.TICKS_PER_DAY))
		add_thought("overdose", 1.0)
		Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -26), "overdose !",
			Color(0.95, 0.30, 0.42))
		Game.log_event("%s fait une overdose de %s !" % [pname.split(" ")[0], d.name],
			"info", "drug")
	if d.get("addictive", false):
		addictions[drug_id] = Game.tick + int(1.5 * Defs.TICKS_PER_DAY)
	Game.log_event("%s consomme : %s." % [pname.split(" ")[0], d.name], "info", "drug")
	return true

func withdrawal_active(drug_id: String) -> bool:
	var wd: String = Defs.DRUGS.get(drug_id, {}).get("withdrawal", "")
	return not wd.is_empty() and health.has_hediff(wd)

func _drug_step() -> void:
	## Sevrage (appelé toutes les 25 ticks) : quand la dose est due et que le
	## colon n'en a pas pris, le manque s'installe et s'aggrave.
	for drug_id in addictions.keys():
		var due: int = addictions[drug_id]
		var wd: String = Defs.DRUGS.get(drug_id, {}).get("withdrawal", "")
		if wd.is_empty():
			continue
		if Game.tick < due:
			if health.has_hediff(wd):
				health.decay_hediff(wd, 1.5)
			continue
		var overdue_days := float(Game.tick - due) / Defs.TICKS_PER_DAY
		var sev := minf(1.0 + overdue_days * 0.4, 8.0)
		var h: Hediff = null
		for x in health.hediffs:
			if x.id == wd:
				h = x
				break
		if h == null:
			health.add_hediff(wd, "torso", sev, -1)
		else:
			h.severity = maxf(h.severity, sev)   # pas d'accumulation par passe
		if overdue_days > 2.0 and Defs.DRUGS[drug_id].get("deadly_withdrawal", false):
			health.hurt_part("torso", health.display_to_part("torso", 0.00004))
	# tolérance : retombe lentement
	for k in tolerance.keys():
		tolerance[k] = maxf(0.0, tolerance[k] - 0.0004)

func _try_start_drug(drug_id: String) -> bool:
	## Va consommer une dose du stock de la colonie (job « drug »).
	var src: Dictionary = Game.jobs.nearest_stack(self, drug_id, 1)
	if src.is_empty():
		return false
	if not Game.world.reserve(_rkey(src.target), id):
		return false
	take_job({"kind": "drug", "stand": src.stand, "target": src.target,
			"item_id": drug_id})
	return true

func _drug_work_tick() -> void:
	## Sur la pile : avale une unité et termine le job.
	var drug_id: String = job.get("item_id", "")
	if Game.world.take_items(job.get("target", tile()), drug_id, 1) <= 0:
		finish_job()
		return
	take_drug(drug_id)
	finish_job()

# ---------------------------------------------------------------- manger

func _try_start_eat() -> bool:
	var found: Dictionary = Game.jobs.nearest_food(self)
	if found.is_empty():
		if Game.tick % 600 == 0:
			add_thought("no_food", 0.5)
		return false
	if not Game.world.reserve(_rkey(found.target), id):
		return false
	take_job({"kind": "eat", "stand": found.stand, "target": found.target,
			"item_id": found.item_id})
	return true

func _rkey(t: Vector2i) -> String:
	return "t%d" % Game.world.idx_of(t)

func _eat_step() -> void:
	eat_timer -= 1
	if eat_timer > 0:
		return
	eat_timer = 140
	if needs.food >= 88.0:
		finish_job()
		return
	var world := Game.world
	var got := world.take_items(job.target, job.item_id, 1)
	if got == 0:
		# n'importe quelle nourriture restante sur place
		for s in world.items_at(job.target):
			if Defs.is_food(s.id):
				job.item_id = s.id
				got = world.take_items(job.target, s.id, 1)
				if got > 0:
					break
	if got == 0:
		finish_job()
		return
	var def: Dictionary = Defs.ITEMS[job.item_id]
	needs.food = minf(100.0, needs.food + def.nut * 100.0)
	# intoxication alimentaire : la nourriture avariée joue avec l'estomac
	if job.item_id == Defs.ROTTEN and Game.rng_event.randf() < 0.30:
		health.add_hediff("food_poisoning", "torso", 8.0, 2 * Defs.TICKS_PER_DAY)
		add_thought("sick", 1.0)
		Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -24), "intoxication !",
			Color(0.62, 0.75, 0.35))
	if not _near_table():
		add_thought("ate_without_table", 0.4)   # vague 11
	if not thoughts.has("ate_raw") and not thoughts.has("ate_meal") \
			and not thoughts.has("ate_survival") and not thoughts.has("ate_berries") \
			and not thoughts.has("ate_rotten") and not thoughts.has("ate_fine_meal") \
			and not thoughts.has("ate_luxury"):
		match job.item_id:
			Defs.MEAL:
				add_thought("ate_meal")
			Defs.SURVIVAL:
				add_thought("ate_survival")
			Defs.FINE_MEAL:
				add_thought("ate_fine_meal")
			Defs.LUXURY_MEAL:
				add_thought("ate_luxury")
			Defs.BERRIES:
				add_thought("ate_berries")
			Defs.ROTTEN:
				add_thought("ate_rotten")
			_:
				add_thought("ate_raw")

# ---------------------------------------------------------------- dormir

func _try_start_sleep() -> bool:
	var world := Game.world
	var j: Dictionary = Game.jobs.nearest_bed(self)
	if j.is_empty():
		_fall_asleep_ground()
		return true
	world.reserve(_rkey(j.target), id)
	take_job({"kind": "sleep", "stand": j.target, "target": j.target, "bed": true})
	return true

func _fall_asleep_ground() -> void:
	job = {"kind": "sleep", "stand": tile(), "target": tile(), "bed": false}
	state = ST_SLEEP

func _sleep_step() -> void:
	if needs.rest >= 99.0 or needs.food < 10.0:
		if job.get("bed", false):
			add_thought("slept_bed")
			var r: Room = Game.world.room_at(tile())
			if r != null:
				if r.beds() >= 2:
					add_thought("slept_in_dorm")   # vague 11
				else:
					add_thought("slept_in_bedroom")
		else:
			add_thought("slept_ground")
		finish_job()

# ---------------------------------------------------------------- loisir (joie)

func _try_start_joy() -> bool:
	var j: Dictionary = Game.jobs.find_joy(self)
	if j.is_empty():
		return false
	take_job(j)
	return true

func _joy_arrive() -> void:
	## Arrivée au bâtiment de loisir : la partie commence.
	var b: Building = Game.world.building_at(job.get("target", tile()))
	if b == null or b.blueprint or not b.def().get("joy", false):
		cancel_job()
		return
	job["work_left"] = 1600.0
	state = ST_WORK

func _joy_work_tick() -> void:
	var b: Building = Game.world.building_at(job.get("target", tile()))
	if b == null or b.blueprint or not b.def().get("joy", false):
		cancel_job()
		return
	needs["joy"] = minf(100.0, needs.get("joy", 75.0) + b.def().get("joy_rate", 0.01))
	job.work_left -= maxf(0.4, speed_mult)
	if Game.tick % JOY_THOUGHT_INTERVAL == 0:
		add_thought(b.def().get("thought", "entertained"), 0.5)
	if job.work_left <= 0.0 or needs.get("joy", 75.0) >= 99.0:
		finish_job()

# ---------------------------------------------------------------- fabrication (bills)

func _craft_arrive() -> void:
	## Cycle de fabrication : apporter les ingrédients sur le poste, puis
	## travailler jusqu'à l'objet fini (qualité selon compétence + inspiration).
	var rid: String = job.get("recipe", "")
	var bench: Vector2i = job.get("bench", job.get("target", tile()))
	if rid.is_empty() or not Defs.RECIPES.has(rid) \
			or Game.world.building_at(bench) == null:
		cancel_job()
		return
	match job.get("mode", ""):
		"fetch":
			Game.world.unreserve(_rkey(job.get("target", tile())))
			_pickup_items(job.get("target", tile()), job.item_id, int(job.take))
			if carrying.is_empty():
				cancel_job()
				return
			if _start_path_to(bench, true):
				job["mode"] = "deliver"
				job["stand"] = bench
				state = ST_MOVE
			else:
				cancel_job()
		"deliver":
			# dépose l'ingrédient sur le poste puis réévalue la recette
			if not carrying.is_empty():
				Game.world.add_item(bench, carrying.id, carrying.n, carrying.get("quality", -1))
				carrying = {}
			var missing: Dictionary = Game.jobs._craft_missing_at(bench, rid)
			if missing.is_empty():
				job["mode"] = "work"
				job["target"] = bench
				job.work_left = float(Defs.RECIPES[rid].work)
				state = ST_WORK
				return
			# encore un ingrédient à chercher : recommencer un cycle fetch
			for item_id in missing:
				var src: Dictionary = Game.jobs.nearest_stack(self, item_id, 1)
				if src.is_empty():
					continue
				if not Game.world.reserve(_rkey(src.target), id):
					continue
				job["item_id"] = item_id
				job["take"] = int(missing[item_id])
				job["target"] = src.target
				if _start_path_to(src.target):
					job["mode"] = "fetch"
					state = ST_MOVE
					return
			cancel_job()  # ingrédients introuvables : abandon du cycle
		"work":
			# commande directe de travail (ingrédients déjà là)
			job.work_left = float(Defs.RECIPES[rid].work)
			state = ST_WORK
		_:
			cancel_job()

func _craft_work_tick() -> void:
	var rid: String = job.get("recipe", "")
	var bench: Vector2i = job.get("target", job.get("bench", tile()))
	if rid.is_empty() or not Defs.RECIPES.has(rid) or Game.world.building_at(bench) == null:
		cancel_job()
		return
	job.work_left -= work_speed(Defs.RECIPES[rid].get("skill", Defs.SK_BUILD))
	if job.work_left <= 0.0:
		finish_job()

func _craft_finish() -> void:
	## Consomme les ingrédients déposés sur le poste et fabrique le produit
	## (qualité tirée de la compétence + inspiration, si qualifiable).
	var rid: String = job.get("recipe", "")
	var bench: Vector2i = job.get("target", job.get("bench", tile()))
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
			quality = clampi(int(skill_lv(skill_id) * 0.55) + roll, 0, 5)
		Game.world.add_item(bench, out_id, int(recipe.out[out_id]), quality)
		if quality >= 0:
			Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -24),
				Defs.quality_name(quality), Defs.quality_color(quality))
	gain_xp(skill_id, 75.0)
	add_thought("crafted", 0.6)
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
	var bench: Vector2i = job.get("target", tile())
	if Game.world.building_at(bench) == null \
			or not Game.world.building_at(bench).def().get("research", false):
		cancel_job()
		return
	if Game.research == null or Game.research.current.is_empty():
		finish_job()
		return
	gain_xp(Defs.SK_INTELLECT, 0.06)
	var done_id: String = Game.research.add_progress(work_speed(Defs.SK_INTELLECT))
	if not done_id.is_empty():
		Game.toast_requested.emit("Recherche achevée : %s"
			% Defs.RESEARCH_TREE[done_id].name)
		Game.log_event("Recherche achevée : %s." % Defs.RESEARCH_TREE[done_id].name,
			"info", "research")
		Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -26),
			Defs.RESEARCH_TREE[done_id].name, Color(0.55, 0.85, 0.95))
		finish_job()

# ---------------------------------------------------------------- lutte anti-incendie

func _firefight_work_tick() -> void:
	## Éteint le feu de la tuile cible : chaque passe réduit l'intensité ;
	## le feu éteint, le colon reprend ses activités.
	var world := Game.world
	var t: Vector2i = job.get("target", tile())
	var idx := world.idx_of(t)
	if not world.fires.has(idx):
		finish_job()
		return
	world.fires[idx] -= 220.0 * maxf(0.5, work_speed(Defs.SK_PLANT) * 2.0)
	if Game.tick % 90 == 0:
		Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -22), "plash !",
			Color(0.55, 0.75, 0.95))
	if world.fires[idx] <= 0:
		world.extinguish(t)
		gain_xp(Defs.SK_PLANT, 35.0)
		finish_job()

# ---------------------------------------------------------------- fouille (ruines)

func _loot_finish() -> void:
	## Le sarcophage s'ouvre : trésor… ou piège ancien.
	var world := Game.world
	var t: Vector2i = job.get("target", tile())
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
	add_thought("looted_treasure", 1.2)
	Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -24),
		"trésor !", Color(1.0, 0.85, 0.4))
	gain_xp(Defs.SK_MINE, 45.0)
	# piège ou danger ancien de la civilisation disparue
	if Game.rng_event.randf() < Defs.RUIN_TRAP_CHANCE:
		Combat.explode(t, 2.5, 18.0, self)
		Game.toast_requested.emit("Un piège ancien a explosé sous les yeux des fouilleurs !")
	elif Game.rng_event.randf() < 0.14:
		Game.trigger_ancient_danger(t)

# ---------------------------------------------------------------- travail

func _work_step() -> void:
	var kind: String = job.get("kind", "")
	match kind:
		"build":
			_build_work_tick()
			return
		"build_floor":
			_floor_work_tick()
			return
		"clean":
			_clean_work_tick()
			return
		"deep_drill":
			_deep_drill_work_tick()
			return
		"cook":
			_cook_work_tick()
			return
		"tend":
			_tend_work_tick()
			return
		"joy":
			_joy_work_tick()
			return
		"drug":
			_drug_work_tick()
			return
		"craft":
			_craft_work_tick()
			return
		"tame", "train_animal", "collect_product", "slaughter":
			_animal_job_step()
			return
		"research":
			_research_work_tick()
			return
		"firefight":
			_firefight_work_tick()
			return
		"loot":
			if not _desig_job_valid("loot"):
				cancel_job()
				return
			job.work_left -= work_speed(_skill_for("loot"))
			if job.work_left <= 0.0:
				finish_job()
		"destroy_hive":
			var ht: Vector2i = job.get("target", tile())
			var hb: Building = Game.world.building_at(ht)
			if hb == null or not hb.def().get("hive", false):
				finish_job()
				return
			if Game.tick % 35 == 0:
				var hdmg := 14.0 + skill_lv(Defs.SK_MELEE) * 1.5
				Game.world.damage_building(ht, hdmg)
				gain_xp(Defs.SK_MELEE, 12.0)
				if Game.world.building_at(ht) == null:
					Game.toast_requested.emit("Une ruche d'insectes a été détruite !")
					finish_job()
			return
	var skill := _skill_for(kind)
	# vérifier que la cible et l'ordre existent toujours
	match kind:
		"chop", "harvest":
			if not _desig_job_valid(kind):
				cancel_job()
				return
		"harvest_crop":
			if Game.world.plant_at(job.target) == null:
				cancel_job()
				return
		"sow":
			var sow_p: Plant = Game.world.plant_at(job.target)
			if sow_p != null and sow_p.def_id != Defs.P_GRASS:
				cancel_job()
				return
		"mine", "deconstruct", "deconstruct_floor":
			if not _desig_job_valid(kind):
				cancel_job()
				return
		"clean":
			if Game.world.filth_at(job.target).is_empty():
				cancel_job()
				return
	job.work_left -= work_speed(skill)
	if job.work_left <= 0.0:
		finish_job()

func _desig_job_valid(kind: String) -> bool:
	var w := Game.world
	var t: Vector2i = job.get("target", tile())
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
			return Defs.SK_SHOOT if not weapon.is_empty() else Defs.SK_MELEE
		"tend":
			return Defs.SK_MED
		"research":
			return Defs.SK_INTELLECT
		"tame", "train_animal", "collect_product", "slaughter":
			return Defs.SK_ANIMALS
		"craft":
			return Defs.RECIPES.get(job.get("recipe", ""), {}).get("skill", Defs.SK_BUILD)
	return ""

# ---------------------------------------------------------------- travaux animaux (vague 6)

func _animal_job_step() -> void:
	## Apprivoiser, dresser, traire/tondre, abattre : rejoindre l'animal
	## (il bouge), puis travailler dessus. Un animal désignateur disparu ou
	## déjà pris en charge annule le job.
	var a: Animal = job.get("animal", null)
	var kind: String = job.get("kind", "")
	if a == null or a.dead:
		cancel_job()
		return
	match kind:
		"tame":
			if a.tamed or not a.tame_flag:
				cancel_job()
				return
		"train_animal":
			if not a.tamed or a.trained(job.get("action", "")):
				cancel_job()
				return
		"collect_product":
			if not a.tamed or a.product_ready.is_empty():
				cancel_job()
				return
		"slaughter":
			if not a.slaughter_flag:
				cancel_job()
				return
	var dist: float = pos.distance_to(a.pos)
	if dist > 1.8:
		# poursuite douce : re-path si la bête a bougé
		var at := a.tile()
		if path_i >= path.size() \
				or (path.size() > 0 and Vector2i(floori(path[path.size() - 1].x),
					floori(path[path.size() - 1].y)).distance_to(at) >= 4):
			if not _start_path_to(at, true):
				cancel_job()
				Game.jobs.mark_unreachable(self, {"kind": kind, "target": at})
				return
		_move_step()
		return
	# à portée : travailler
	job.work_left -= work_speed(Defs.SK_ANIMALS)
	if kind == "slaughter":
		Game.world.mark_dirty(a.tile())
	if job.work_left <= 0.0:
		finish_job()

func _animal_finish() -> void:
	## Effet du travail animal achevé (appelé depuis finish_job).
	var a: Animal = job.get("animal", null)
	if a == null or a.dead:
		return
	match job.get("kind", ""):
		"tame":
			# la bouchée d'appât fait progresser l'apprivoisement
			var item_id: String = carrying.get("id", "")
			if item_id.is_empty() or not Defs.is_food(item_id):
				a.tame_flag = true   # plus d'appât : à retenter
				return
			carrying = {}
			var skill_f: float = 0.5 + skill_lv(Defs.SK_ANIMALS) * 0.05
			a.tame_progress += a.def().get("tame_diff", 10.0) * skill_f
			gain_xp(Defs.SK_ANIMALS, 50.0)
			Game.spawn_float_text(a.pos * Defs.TILE + Vector2(0, -18),
				"…", Color(0.75, 0.85, 1.0))
			if a.tame_progress >= 100.0:
				a.tamed = true
				a.tame_flag = false
				a.tame_progress = 100.0
				a.aname = Defs.ANIMAL_NAMES[Game.rng_event.randi() % Defs.ANIMAL_NAMES.size()]
				a.master = self
				a.product_cd = Game.tick + 100
				add_thought("bonded", 2.0)
				add_thought("tamed_animal", 1.0)
				Game.toast_requested.emit("%s a apprivoisé un %s : « %s » !"
					% [pname.split(" ")[0], a.def().name.to_lower(), a.aname])
				Game.stats_changed.emit()
		"train_animal":
			var action: String = job.get("action", "")
			var skill_f: float = 0.5 + skill_lv(Defs.SK_ANIMALS) * 0.055
			a.gain_train(action, (9.0 + skill_lv(Defs.SK_ANIMALS) * 0.6) * skill_f)
			gain_xp(Defs.SK_ANIMALS, 40.0)
			if a.master == null:
				a.master = self
			if a.trained(action):
				Game.toast_requested.emit("%s a achevé le dressage « %s » de %s."
					% [pname.split(" ")[0], Defs.TRAINABLE[action].name, a.display_name()])
		"collect_product":
			var here := tile()
			for item_id in a.product_ready:
				var n: int = int(a.product_ready[item_id])
				if n > 0:
					Game.world.add_item(here, item_id, n)
					gain_xp(Defs.SK_ANIMALS, 30.0)
			a.product_ready.clear()
		"slaughter":
			a.slaughter_flag = false
			a.die(true)
			gain_xp(Defs.SK_ANIMALS, 40.0)

func finish_job() -> void:
	var kind: String = job.get("kind", "")
	var world := Game.world
	match kind:
		"chop":
			var p: Plant = world.plant_at(job.target)
			if p != null:
				for item_id in p.def().yield:
					var n: int = roundi(p.def().yield[item_id] * p.yield_scale())
					world.add_item(job.target, item_id, n)
				world.remove_plant(job.target)
				gain_xp(Defs.SK_PLANT, 60.0)
				add_thought("chopped", 0.6)
		"mine":
			var b: Building = world.building_at(job.target)
			if b != null:
				for item_id in b.def().yield:
					world.add_item(job.target, item_id, b.def().yield[item_id])
				world.remove_building(job.target)
				gain_xp(Defs.SK_MINE, 70.0)
				add_thought("mined", 0.6)
		"deep_drill":
			var di := world.idx_of(job.target)
			var dd: Dictionary = world.deep.get(di, {})
			if not dd.is_empty() and int(dd.get("qty", 0)) > 0:
				dd["qty"] = int(dd.qty) - 1
				world.deep[di] = dd
				var drop := world.free_adjacent(job.target)
				if drop == Vector2i(-1, -1):
					drop = job.target
				world.add_item(drop, dd.id, 1)
				gain_xp(Defs.SK_MINE, 25.0)
				add_thought("mined", 0.3)
				if int(dd.qty) <= 0:
					world.deep.erase(di)
			world.mark_dirty(job.target)
		"harvest":
			var p: Plant = world.plant_at(job.target)
			if p != null:
				for item_id in p.def().yield:
					world.add_item(job.target, item_id, roundi(p.def().yield[item_id] * p.yield_scale()))
				if p.def().get("regrow", false):
					p.growth = 0.25
					world.undesignate("harvest", job.target)
				else:
					world.remove_plant(job.target)
				gain_xp(Defs.SK_PLANT, 50.0)
		"harvest_crop":
			var p: Plant = world.plant_at(job.target)
			if p != null:
				for item_id in p.def().yield:
					world.add_item(job.target, item_id, p.def().yield[item_id])
				world.remove_plant(job.target)
				gain_xp(Defs.SK_PLANT, 60.0)
				add_thought("harvested", 0.6)
		"sow":
			var old: Plant = world.plant_at(job.target)
			if old != null and old.def_id == Defs.P_GRASS:
				world.remove_plant(job.target)
			# un bassin hydroponique (vague 5) porte la plante : tuile non
			# franchissable mais semable
			var hb: Building = world.building_at(job.target)
			var sowed := world.walkable(job.target) \
					or (hb != null and hb.def_id == Defs.B_HYDRO)
			if sowed and not world.can_plant_at(job.target):
				sowed = false   # vague 11 : pas de culture sous un sol artificiel
			if world.plant_at(job.target) == null and sowed:
				world.add_plant(job.target, job.get("plant_id", Defs.P_RICE), 0.02)
				gain_xp(Defs.SK_PLANT, 40.0)
		"deconstruct":
			var b: Building = world.building_at(job.target)
			if b != null:
				# vague 15 : un meuble minifiable se démonte en item
				# réinstallable (qualité conservée) au lieu d'être détruit
				var mid := "minified_" + b.def_id if b.def().get("minifiable", false) else ""
				if not mid.is_empty():
					world.add_item(job.target, mid, 1, b.quality)
				else:
					for item_id in b.def().get("cost", {}):
						world.add_item(job.target, item_id, int(b.def().cost[item_id] * 0.5))
				world.remove_building(job.target)
				gain_xp(Defs.SK_BUILD, 50.0)
		"deconstruct_floor":
			var fl: int = world.floor_at(job.target)
			if fl >= 0:
				for item_id in Defs.FLOORS[fl].cost:
					world.add_item(job.target, item_id, int(Defs.FLOORS[fl].cost[item_id] * 0.5))
				world.set_floor(job.target, Defs.FLOOR_NONE)
				gain_xp(Defs.SK_BUILD, 30.0)
		"haul":
			gain_xp("hauling", 20.0)
		"joy":
			var jb: Building = world.building_at(job.get("target", tile()))
			if jb != null:
				add_thought(jb.def().get("thought", "entertained"), 0.9)
		"craft":
			_craft_finish()
		"tame", "train_animal", "collect_product", "slaughter":
			_animal_finish()
		"firefight":
			pass  # géré dans _firefight_work_tick
		"loot":
			_loot_finish()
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
	_release_reservations()
	job = {}
	path = PackedVector2Array()
	state = ST_IDLE
	idle_since = Game.tick

# ---------------------------------------------------------------- construction

func _build_arrive() -> void:
	## Arrivée dans le cycle de construction : fetch (sur la pile) / deliver (au plan).
	var world := Game.world
	var b: Building = Game.world.building_at(job.target)
	if b == null or not b.blueprint:
		cancel_job()
		return
	match job.get("mode", ""):
		"fetch":
			_pickup_items(job.src, job.item_id, int(job.take))
			if carrying.is_empty():
				cancel_job()
				idle_since = Game.tick - 600
				return
			if _start_path_to(job.target, true):
				job["mode"] = "deliver"
				state = ST_MOVE
			else:
				cancel_job()
		"deliver":
			if not carrying.is_empty() and b.cost_missing().has(carrying.id):
				var missing: Dictionary = b.cost_missing()
				var have: int = int(minf(carrying.n, missing[carrying.id]))
				# vague 15 : livraison d'un meuble démonté → qualité conservée
				if b.minified and carrying.id == "minified_" + b.def_id:
					b.minified_quality = int(carrying.get("quality", -1))
				b.delivered[carrying.id] = b.delivered.get(carrying.id, 0) + have
				carrying.n -= have
				if carrying.n <= 0:
					carrying = {}
				world.mark_dirty(job.target)
			elif not carrying.is_empty():
				drop_carrying()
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
	var src: Dictionary = Game.jobs.nearest_stack(self, item_id)
	if src.is_empty():
		cancel_job()
		idle_since = Game.tick - 600
		return
	if not world.reserve(_rkey(src.target), id):
		cancel_job()
		return
	job["item_id"] = item_id
	job["take"] = missing[item_id]
	job["src"] = src.target
	if _start_path_to(src.target):
		job["mode"] = "fetch"
		state = ST_MOVE
	else:
		cancel_job()
		Game.jobs.mark_unreachable(self, {"kind": "fetch_item", "target": src.target})

func _pickup_items(t: Vector2i, item_id: String, count: int) -> void:
	var q := -1
	for s: ItemStack in Game.world.items_at(t):
		if s.id == item_id and s.n > 0:
			q = s.quality
			break
	var got := Game.world.take_items(t, item_id, count)
	if got > 0:
		carrying = {"id": item_id, "n": got, "quality": q}   # vague 15 : qualité portée
		Game.world.mark_dirty(t)

func _build_construct() -> void:
	var b: Building = Game.world.building_at(job.target)
	if b == null or not b.blueprint:
		cancel_job()
		return
	job["mode"] = "construct"
	state = ST_WORK
	job.work_left = b.work_left

func _build_work_tick() -> void:
	# surcharge de _work_step pour la construction : progression persistée sur le plan
	var b: Building = Game.world.building_at(job.target)
	if b == null or not b.blueprint:
		cancel_job()
		return
	b.work_left -= work_speed(Defs.SK_BUILD)
	Game.world.mark_dirty(job.target)
	if b.work_left <= 0.0:
		b.blueprint = false
		Game.world.blueprint_done(job.target.y * Game.world.w + job.target.x)
		b.hp = b.def().hp
		if b.minified and b.minified_quality >= 0:
			# vague 15 : réinstallation d'un meuble démonté — la qualité
			# d'origine est conservée (pas de nouveau tirage)
			b.quality = b.minified_quality
			if b.def().get("qualifiable", false):
				b.hp = maxi(20, roundi(float(b.def().hp) * (0.85 + 0.15 * float(b.quality))))
		elif b.def().get("qualifiable", false):
			var q := clampi(int(skill_lv(Defs.SK_BUILD) * 0.55) + Game.rng_event.randi_range(-2, 3), 0, 5)
			b.quality = q
			b.hp = maxi(20, roundi(float(b.def().hp) * (0.85 + 0.15 * float(q))))
			Game.spawn_float_text(pos * Defs.TILE + Vector2(0, -24),
				Defs.quality_name(q), Defs.quality_color(q))
		Game.world.mark_dirty(job.target)
		# un bâtiment élec vient d'être achevé : réseau à recalculer (vague 5)
		if Game.power != null:
			Game.power.mark_dirty()
		gain_xp(Defs.SK_BUILD, 80.0)
		add_thought("built_something", 0.8)
		# sécurité : personne ne doit rester emmuré sur la tuile
		for p in Game.pawns:
			if p != self and p.tile() == job.target:
				var free := Game.world.free_adjacent(job.target)
				if free != Vector2i(-1, -1):
					p.pos = Vector2(free.x + 0.5, free.y + 0.5)
					p.cancel_job()
					p.drop_carrying()
		finish_job()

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
		cancel_job()
		return
	var item_id: String = missing.keys()[0]
	var src: Dictionary = Game.jobs.nearest_stack(self, item_id)
	if src.is_empty():
		cancel_job()
		idle_since = Game.tick - 600
		return
	if not Game.world.reserve(_rkey(src.target), id):
		cancel_job()
		return
	job["item_id"] = item_id
	job["take"] = missing[item_id]
	job["src"] = src.target
	if _start_path_to(src.target):
		job["mode"] = "fetch"
		state = ST_MOVE
	else:
		cancel_job()

func _floor_arrive() -> void:
	## Cycle du chantier de sol : chercher → livrer → poser.
	var fp: Dictionary = Game.world.floor_plan_at(job.target)
	if fp.is_empty():
		cancel_job()
		return
	match job.get("mode", ""):
		"fetch":
			_pickup_items(job.src, job.item_id, int(job.take))
			if carrying.is_empty():
				cancel_job()
				idle_since = Game.tick - 600
				return
			if _start_path_to(job.target, true):
				job["mode"] = "deliver"
				state = ST_MOVE
			else:
				cancel_job()
		"deliver":
			if not carrying.is_empty() and _floor_cost_missing(fp).has(carrying.id):
				var have: int = int(minf(carrying.n, _floor_cost_missing(fp)[carrying.id]))
				var delivered: Dictionary = fp.delivered
				delivered[carrying.id] = int(delivered.get(carrying.id, 0)) + have
				fp.delivered = delivered
				carrying.n -= have
				if carrying.n <= 0:
					carrying = {}
				Game.world.mark_dirty(job.target)
			elif not carrying.is_empty():
				drop_carrying()
			if _floor_cost_missing(fp).is_empty():
				job["mode"] = "work"
				state = ST_WORK
			else:
				_floor_fetch(fp)
		_:
			if _floor_cost_missing(fp).is_empty():
				job["mode"] = "work"
				state = ST_WORK
			else:
				_floor_fetch(fp)

func _floor_work_tick() -> void:
	var fp: Dictionary = Game.world.floor_plan_at(job.target)
	if fp.is_empty():
		cancel_job()
		return
	fp.work_left = float(fp.work_left) - work_speed(Defs.SK_BUILD)
	Game.world.mark_dirty(job.target)
	if float(fp.work_left) <= 0.0:
		Game.world.set_floor(job.target, int(fp.floor_id))
		Game.world.remove_floor_plan(job.target)
		gain_xp(Defs.SK_BUILD, 40.0)
		add_thought("built_something", 0.4)
		finish_job()

func _clean_work_tick() -> void:
	var f: Dictionary = Game.world.filth_at(job.target)
	if f.is_empty():
		finish_job()
		return
	f.amt = float(f.amt) - 12.0 * work_speed("")
	Game.world.mark_dirty(job.target)
	if float(f.amt) <= 0.0:
		Game.world.clean_filth(job.target)
		finish_job()

# ---------------------------------------------------------------- forage profond (vague 12)

func _deep_drill_work_tick() -> void:
	## Actionner la foreuse profonde : la cible est la tuile de la foreuse
	## (le filon doit rester révélé et alimenté). Un minerai sort à la fin.
	var world := Game.world
	var t: Vector2i = job.get("target", tile())
	var b: Building = world.building_at(t)
	if b == null or b.blueprint or b.def_id != Defs.B_DEEP_DRILL:
		cancel_job()
		return
	if Game.power != null and not Game.power.is_on(world.idx_of(t)):
		cancel_job()
		return
	var d: Dictionary = world.deep.get(world.idx_of(t), {})
	if d.is_empty() or not d.get("revealed", false) or int(d.get("qty", 0)) <= 0:
		cancel_job()
		return
	job.work_left -= work_speed(Defs.SK_MINE)
	if job.work_left <= 0.0:
		finish_job()

# ---------------------------------------------------------------- cuisine

func _cook_arrive() -> void:
	var world := Game.world
	var fire_tile: Vector2i = job.get("fire", job.get("target", tile()))
	var b: Building = Game.world.building_at(fire_tile)
	if b == null or not b.def().get("cook", false) or b.blueprint:
		cancel_job()
		return
	match job.get("mode", ""):
		"fetch":
			Game.world.unreserve(_rkey(job.src))
			var want: int = job.take - (carrying.get("n", 0) if carrying.get("id", "") == job.item_id else 0)
			_pickup_items(job.get("src", tile()), job.item_id, maxi(1, want))
			var have: int = carrying.get("n", 0) if carrying.get("id", "") == job.item_id else 0
			if have >= job.take:
				if _start_path_to(job.fire, true):
					job["mode"] = "to_fire"
					state = ST_MOVE
				else:
					cancel_job()
			else:
				# pas assez sur cette pile : abandon et re-évaluation
				drop_carrying()
				cancel_job()
		"to_fire":
			job["mode"] = "work"
			job.work_left = 650.0
			state = ST_WORK
		_:
			cancel_job()

func _cook_work_tick() -> void:
	var fire_tile: Vector2i = job.get("fire", job.get("target", tile()))
	var cb: Building = Game.world.building_at(fire_tile)
	if cb == null or cb.blueprint or not cb.def().get("cook", false):
		cancel_job()
		return
	job.work_left -= work_speed(Defs.SK_COOK)
	if job.work_left <= 0.0:
		var raw: int = carrying.get("n", 0) if carrying.get("id", "") == job.item_id else 0
		var meals := int(raw / 3.0)
		if meals > 0:
			carrying.n = raw - meals * 3
			if carrying.n <= 0:
				carrying = {}
			Game.world.add_item(job.fire, Defs.MEAL, meals)
		gain_xp(Defs.SK_COOK, 70.0)
		add_thought("cooked", 0.6)
		finish_job()

# ---------------------------------------------------------------- combat / chasse

func _draft_auto_engage() -> bool:
	## Comme dans RimWorld, un colon mobilisé à l'arrêt engage automatiquement
	## un ennemi à portée et en ligne de vue (ou adjacent au corps à corps) sans quitter son poste.
	if Game.world == null:
		return false
	var wd := weapon_def()
	var vision := 1e9
	if Game.weather_sys != null:
		var vl: float = Game.weather_sys.vision_limit()
		if vl > 0.0:
			vision = vl
	if DefenseSystem.smoke_at(tile()):
		vision = minf(vision, DefenseSystem.SMOKE_VISION)
	var ammo_ok: bool = wd.is_empty() or str(wd.get("ammo", "")).is_empty() or ammo_pouch > 0
	var can_shoot: bool = (not wd.is_empty()) and ammo_ok
	var best = null
	var best_d := 1e9
	for r in Game.raiders:
		if r.dead or r.surrendered or r.prisoner or r.fleeing or r.friendly:
			continue
		var d: float = pos.distance_to(r.pos)
		if d < best_d and _can_engage_from_post(r, d, wd, vision, can_shoot):
			best_d = d
			best = r
	for a in Game.animals:
		if a.dead or (not a.manhunter and not a.is_insect()):
			continue
		var d: float = pos.distance_to(a.pos)
		if d < best_d and _can_engage_from_post(a, d, wd, vision, can_shoot):
			best_d = d
			best = a
	if best == null:
		return false
	job = {"kind": "fight", "foe": best, "hold_pos": true, "cd": 10, "chase": 0}
	state = ST_MOVE
	return true

func _can_engage_from_post(foe, dist: float, wd: Dictionary, vision: float, can_shoot: bool) -> bool:
	if dist <= 1.5:
		return true
	if can_shoot and dist <= minf(float(wd.range), vision):
		return Combat.has_los(Game.world, tile(), Vector2i(floori(foe.pos.x), floori(foe.pos.y)))
	return false

func _fight_begin() -> void:
	state = ST_MOVE
	job["cd"] = 30
	job["chase"] = 0

func _fight_step() -> void:
	var foe = job.get("foe", null)
	if foe == null or not is_instance_valid(foe) or foe.dead:
		finish_job()
		return
	if foe is Raider and (foe.surrendered or foe.prisoner):
		finish_job()   # reddition : on ne frappe plus un ennemi qui se rend
		return
	if foe is Animal:
		var an := foe as Animal
		if not an.manhunter and not an.is_insect() and not an.hunt_flag:
			cancel_job()
			return
	var dist: float = pos.distance_to(foe.pos)
	# arme à distance équipée : tirer sans bouger si à portée et ligne de vue
	# (brouillard/orage : la portée de vue est limitée — vague 4)
	var wd := weapon_def()
	if not wd.is_empty():
		var vision := 1e9
		if Game.weather_sys != null:
			vision = Game.weather_sys.vision_limit()
			if vision <= 0.0:
				vision = 1e9
		# vague 13 : un nuage de fumée réduit fortement la portée de tir
		if DefenseSystem.smoke_at(tile()):
			vision = minf(vision, DefenseSystem.SMOKE_VISION)
		var ammo_ok: bool = wd.get("ammo", "").is_empty() or ammo_pouch > 0
		if dist <= minf(wd.range, vision) and ammo_ok \
				and Combat.has_los(Game.world, tile(), Vector2i(floori(foe.pos.x), floori(foe.pos.y))):
			path = PackedVector2Array()
			path_i = 0
			facing = 1 if foe.pos.x > pos.x else -1
			job.cd -= 1
			if job.cd <= 0:
				job.cd = wd.cd
				gain_xp(Defs.SK_SHOOT, 12.0)
				var _hit: bool = Combat.shoot(self, foe, weapon, Game.rng)
				if foe.dead:
					if foe is Animal:
						add_thought("hunted", 0.6)
					else:
						add_thought("won_fight", 1.0)
					finish_job()
			return
	if dist <= 1.5:
		# attaque au corps à corps
		path = PackedVector2Array()
		path_i = 0
		job.cd -= 1
		facing = 1 if foe.pos.x > pos.x else -1
		if job.cd <= 0:
			job.cd = 40
			var dmg := 14.0 + skill_lv(Defs.SK_MELEE) * 1.5
			gain_xp(Defs.SK_MELEE, 12.0)
			foe.take_damage(dmg, self, "", "blunt")   # vague 15 : poings contondants
			if foe.dead:
				if foe is Animal:
					add_thought("hunted", 0.6)
				else:
					add_thought("won_fight", 1.0)
				finish_job()
		return
	# poursuite : un colon mobilisé en tir automatique tient sa position
	if job.get("hold_pos", false):
		cancel_job()
		return
	# poursuite : re-path uniquement si le chemin est épuisé ou la cible a bougé
	job.chase = job.get("chase", 0) + 1
	if job.chase > 4000:
		finish_job()
		return
	var foe_tile := Vector2i(floori(foe.pos.x), floori(foe.pos.y))
	if path_i >= path.size() or job.get("path_target", Vector2i(-99, -99)).distance_to(foe_tile) >= 4:
		job["path_target"] = foe_tile
		if not _start_path_to(foe_tile, true):
			job.chase += 30
			return
	_move_step()

# ---------------------------------------------------------------- soins

func _tend_arrive() -> void:
	## Arrivée d'une phase du soin d'un patient.
	var patient: Pawn = job.get("patient", null)
	if patient == null or not is_instance_valid(patient) or patient.dead:
		cancel_job()
		return
	match job.get("mode", ""):
		"fetch":
			Game.world.unreserve(_rkey(job.get("src", tile())))
			# ramasse le médicament réellement choisi par _doctor (MED2, bandage, herbale)
			_pickup_items(job.get("src", tile()), str(job.get("med", Defs.MED)), 1)
			job["mode"] = "go_patient"
			if not _start_path_to(patient.tile(), true):
				cancel_job()
				return
			state = ST_MOVE
		"go_patient":
			job["mode"] = "care"
			job.work_left = 500.0
			state = ST_WORK
		_:
			if _start_path_to(patient.tile(), true):
				job["mode"] = "go_patient"
				state = ST_MOVE
			else:
				cancel_job()

func _tend_work_tick() -> void:
	var patient: Pawn = job.get("patient", null)
	if patient == null or not is_instance_valid(patient) or patient.dead or Game.tick < patient.tended_until:
		cancel_job()
		return
	job.work_left -= work_speed(Defs.SK_MED)
	if job.work_left <= 0.0:
		var healed := 15.0
		var med_id: String = carrying.get("id", "")
		if not med_id.is_empty() and Defs.ITEMS.get(med_id, {}).get("cat", "") == "med":
			healed = float(Defs.ITEMS[med_id].get("heal", 30.0))
			carrying.n = carrying.get("n", 1) - 1
			if carrying.n <= 0:
				carrying = {}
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
		gain_xp(Defs.SK_MED, 60.0)
		finish_job()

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
	var r: Raider = job.get("foe", null)
	if r == null or r.dead or r.prisoner or (not r.surrendered and r.carried_by == null):
		cancel_job()
		return
	match job.get("mode", ""):
		"":
			# à portée du pillard : le soulever et filer vers le lit
			if r.carried_by != null and r.carried_by != self:
				cancel_job()
				return
			r.carried_by = self
			job["mode"] = "carry"
			if not _start_path_to(job.get("bed", r.tile())):
				r.carried_by = null
				cancel_job()
				return
			state = ST_MOVE
		"carry":
			# arrivé au lit de prison : l'installer
			r.carried_by = null
			r.prisoner = true
			r.surrendered = false
			r.fleeing = false
			r.bed_tile = job.get("bed", r.tile())
			r.pos = Vector2(r.bed_tile.x + 0.5, r.bed_tile.y + 0.5)
			r.food = maxf(r.food, 45.0)
			Game.stats_changed.emit()
			gain_xp("hauling", 30.0)
			finish_job()

func _feed_arrive() -> void:
	## Apporte un repas à un affamé : prisonnier, visiteur (hospitalité) ou
	## animal apprivoisé (vague 6).
	var guest = job.get("prisoner", null)
	if guest == null:
		guest = job.get("visitor", null)
	if guest == null:
		guest = job.get("animal", null)
	var valid: bool = guest != null and not guest.dead
	if valid and guest is Raider:
		valid = guest.prisoner
	elif valid and guest is Visitor:
		valid = guest.state != "leave"
	elif valid and guest is Animal:
		valid = guest.tamed
	if not valid:
		drop_carrying()
		cancel_job()
		return
	match job.get("mode", ""):
		"":
			# ramasser la nourriture
			Game.world.unreserve(_rkey(job.get("src", tile())))
			_pickup_items(job.get("src", tile()), job.get("item_id", Defs.RICE), 1)
			if carrying.is_empty():
				cancel_job()
				return
			var dest: Vector2i = guest.bed_tile if (guest is Raider \
					and guest.bed_tile != Vector2i(-1, -1)) else guest.tile()
			if not _start_path_to(dest, true):
				drop_carrying()
				cancel_job()
				return
			job["mode"] = "deliver"
			state = ST_MOVE
		"deliver":
			var item_id: String = carrying.get("id", "")
			var nut: float = Defs.ITEMS.get(item_id, {}).get("nut", 0.0)
			carrying = {}
			if nut > 0.0:
				guest.feed(nut)
				Game.spawn_float_text(guest.pos * Defs.TILE + Vector2(0, -22),
					"+nourri", Color(0.55, 0.85, 0.95))
			gain_xp("hauling", 20.0)
			finish_job()

# ---------------------------------------------------------------- armes & munitions

func _equip_arrive() -> void:
	## Ramasse l'arme désignée et l'équipe (dépose l'ancienne au sol).
	var t: Vector2i = job.get("target", tile())
	var item_id: String = job.get("item_id", "")
	var stack: ItemStack = null
	for s in Game.world.items_at(t):
		if s.id == item_id and s.n > 0:
			stack = s
			break
	if stack == null:
		cancel_job()
		return
	var w_id: String = Defs.ITEMS[item_id].get("weapon", "")
	if w_id.is_empty() or not weapon_is_better(w_id, stack.quality):
		cancel_job()
		return
	# déposer l'arme actuelle puis prendre la nouvelle
	Game.world.take_items(t, item_id, 1)
	if not weapon.is_empty():
		unequip_weapon()
	equip_weapon(w_id, stack.quality)
	# ramasser au passage des munitions sur cette pile (armes à feu)
	var ammo_id: String = Defs.WEAPONS[w_id].get("ammo", "")
	if not ammo_id.is_empty():
		for s in Game.world.items_at(t):
			if s.id == ammo_id and s.n > 0:
				var got: int = Game.world.take_items(t, ammo_id, mini(20, s.n))
				ammo_pouch += got
				break
	Game.world.mark_dirty(t)
	Game.stats_changed.emit()
	gain_xp("hauling", 15.0)
	finish_job()

func _fetch_ammo_arrive() -> void:
	## Complète la poche de munitions depuis une pile.
	var t: Vector2i = job.get("target", tile())
	var want: int = job.get("take", 15)
	var got: int = Game.world.take_items(t, Defs.AMMO, want)
	if got <= 0:
		cancel_job()
		return
	ammo_pouch += got
	Game.world.mark_dirty(t)
	gain_xp("hauling", 10.0)
	finish_job()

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
			or skin != _r_skin or hair != _r_hair or hair_style != _r_hair_style:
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
	var body: Texture2D = TexGen.pawn(shirt, skin, hair, visual_hair_style(), false)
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
