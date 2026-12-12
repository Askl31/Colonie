class_name PawnHealth
extends RefCounted
## Santé modulaire d'un colon : parties du corps (PV par partie) + hediffs
## (blessures, saignements, infections, cicatrices…).
## L'hp « affiché » (0..100, compatible HUD/tests) est la somme pondérée des
## parties : le torse compte double. Tête ou torse détruit = mort.

const PART_HP := {"head": 45.0, "torso": 45.0, "arm_l": 20.0, "arm_r": 20.0,
	"leg_l": 20.0, "leg_r": 20.0, "eye_l": 10.0, "eye_r": 10.0}
const PART_WEIGHT := {"head": 1.0, "torso": 2.0, "arm_l": 1.0, "arm_r": 1.0,
	"leg_l": 1.0, "leg_r": 1.0, "eye_l": 1.0, "eye_r": 1.0}
const PART_LABEL := {"head": "Tête", "torso": "Torse", "arm_l": "Bras g.", "arm_r": "Bras d.",
	"leg_l": "Jambe g.", "leg_r": "Jambe d.", "eye_l": "Œil g.", "eye_r": "Œil d."}
## Distribution des coups sur les parties (RimWorld-like : le torse encaisse).
const HIT_CHANCE := {"head": 0.12, "torso": 0.38, "arm_l": 0.10, "arm_r": 0.10,
	"leg_l": 0.13, "leg_r": 0.13, "eye_l": 0.02, "eye_r": 0.02}
## Types de dégâts créant une blessure (hediff wound). Les autres (interne,
## saignement, maladie) endommagent la partie sans créer de blessure.
## Vague 15 : les types canoniques sont sharp/blunt/heat ; les alias
## historiques (cut/bullet/bite → sharp, explosion → blunt) sont mappés
## dans apply_damage. La chaleur (heat) crée une brûlure au lieu d'une plaie.
const EXTERNAL_DMG := ["cut", "blunt", "bullet", "bite", "explosion", "sharp", "heat"]
## Hediffs que les soins peuvent réduire.
const TENDABLE := ["wound", "burn", "infection", "flu", "hypothermia", "heatstroke", "food_poisoning",
	"plague", "malaria", "sleeping_sickness", "toxic_buildup"]

const BLEED_PER_SEV := 0.00003   # dégâts (hp affiché) de saignement / tick / sévérité
const WOUND_HEAL := 0.00008      # guérison naturelle d'une blessure / tick
const INFECTION_CHANCE := 0.0000001  # par tick, par point de sévérité de blessure
const SCAR_THRESHOLD := 12.0    # sévérité au-delà de laquelle une blessure cicatrise
const PAIN_MOOD_THRESHOLD := 25.0

var parts: Dictionary[String, Dictionary] = {}   # part -> {"hp_max": float, "hp": float}
var hediffs: Array[Hediff] = []
var pain := 0.0
var _wmax := 0.0   # weighted_max figé (hp_max ne change jamais après _init)
## Vague 14 : immunités acquises après une maladie (id -> ticks restants).
var immunities: Dictionary[String, float] = {}

func _init() -> void:
	for part in PART_HP:
		parts[part] = {"hp_max": PART_HP[part], "hp": PART_HP[part]}
		_wmax += PART_WEIGHT[part] * PART_HP[part]

# ================================================================ vue globale

func weighted_max() -> float:
	return _wmax

func weighted_cur() -> float:
	var sum := 0.0
	for part in parts:
		sum += PART_WEIGHT[part] * maxf(0.0, parts[part].hp)
	return sum

func total_hp() -> float:
	return weighted_cur() / weighted_max() * 100.0

func set_total_hp(value: float) -> void:
	## Répartit une santé globale sur les parties au prorata (soins au lit, famine).
	var target := clampf(value, 0.0, 100.0) / 100.0
	var cur := weighted_cur()
	if cur <= 0.0:
		return  # toutes les parties détruites : plus rien à soigner
	var ratio := (target * weighted_max()) / cur
	for part in parts:
		parts[part].hp = minf(parts[part].hp_max, maxf(0.0, parts[part].hp) * ratio)

func adjust_display(amount: float) -> float:
	## Équivalent exact de « hp = clampf(hp ± amount, 0, 100) » (soin du sommeil,
	## famine) sans relire le total au passage — le chemin chaud de Pawn.tick.
	## Renvoie le nouveau total affiché (0..100).
	var cur := weighted_cur()
	if cur <= 0.0:
		return 0.0
	var target: float = clampf(cur / weighted_max() * 100.0 + amount, 0.0, 100.0)
	var ratio: float = (target / 100.0 * weighted_max()) / cur
	for part in parts:
		parts[part].hp = minf(parts[part].hp_max, maxf(0.0, parts[part].hp) * ratio)
	return target

func is_dead() -> bool:
	return parts.head.hp <= 0.0 or parts.torso.hp <= 0.0

# ================================================================ dégâts

## Conversion : 1 point d'hp affiché vers les PV internes d'une partie.
func display_to_part(part: String, dmg: float) -> float:
	return dmg * weighted_max() / 100.0 / PART_WEIGHT.get(part, 1.0)

func random_part(rng: RandomNumberGenerator) -> String:
	var roll := rng.randf()
	var acc := 0.0
	for part in HIT_CHANCE:
		acc += HIT_CHANCE[part]
		if roll <= acc:
			return part
	return "torso"

func apply_damage(dmg: float, part := "", dmg_type := "cut") -> void:
	## Coup externe : endommage la partie et crée/aggrave une blessure.
	## Vague 15 : le type est canonisé (sharp/blunt/heat) ; la chaleur
	## brûle (hediff burn) sans saigner autant qu'une plaie.
	if part.is_empty() or not parts.has(part):
		part = "torso"
	hurt_part(part, display_to_part(part, dmg))
	if not EXTERNAL_DMG.has(dmg_type):
		return
	var canon: String = Defs.DMG_CANON.get(dmg_type, dmg_type)
	if canon == Defs.DMG_HEAT:
		add_hediff("burn", part, dmg * 0.6)
	else:
		add_hediff("wound", part, dmg)

func hurt_part(part: String, dmg: float) -> void:
	## Endommagement brut (aucune blessure créée) : saignement, maladie, brûlure.
	if not parts.has(part):
		return
	parts[part].hp = maxf(0.0, parts[part].hp - dmg)

func heal_part(part: String, amount: float) -> void:
	if not parts.has(part):
		return
	parts[part].hp = minf(parts[part].hp_max, parts[part].hp + amount)

func heal_most_damaged(amount: float) -> void:
	## Restaure la partie la plus endommagée (soin sans hediff, ex. save v2).
	var best := ""
	var best_frac := 1.0
	for part in parts:
		var frac: float = parts[part].hp / parts[part].hp_max
		if frac < best_frac:
			best_frac = frac
			best = part
	if not best.is_empty():
		heal_part(best, display_to_part(best, amount))

# ================================================================ hediffs

func add_hediff(id: String, part: String, severity: float, ticks_left := -1) -> Hediff:
	for h in hediffs:
		if h.id == id and h.part == part:
			h.severity += severity
			if ticks_left >= 0:
				h.ticks_left = maxi(h.ticks_left, ticks_left)
			return h
	var h := Hediff.new()
	h.id = id
	h.part = part
	h.severity = severity
	h.ticks_left = ticks_left
	hediffs.append(h)
	return h

func remove_hediff(h: Hediff) -> void:
	hediffs.erase(h)

func has_hediff(id: String) -> bool:
	for h in hediffs:
		if h.id == id:
			return true
	return false

# ================================================================ maladies & immunité (vague 14)

## Le colon est-il immunisé contre cette maladie ? (immunité post-guérison)
func is_immune(id: String) -> bool:
	return immunities.get(id, 0.0) > 0.0

## Accorde une immunité de `days` jours contre la maladie `id`.
func grant_immunity(id: String, days: float) -> void:
	immunities[id] = maxf(immunities.get(id, 0.0), days * Defs.TICKS_PER_DAY)

## Déclenche une maladie (sévérité initiale, durée selon Defs.HEDIFFS).
func add_disease(id: String) -> Hediff:
	var d: Dictionary = Defs.HEDIFFS.get(id, {})
	var ticks := -1
	if d.has("duration_days"):
		ticks = int(float(d.duration_days) * Defs.TICKS_PER_DAY)
	return add_hediff(id, "torso", 3.0, ticks)

## Multiplicateur de déplacement dû aux drogues (go-juice accélère,
## l'herbe ralentit…). Produit des move_mult des hediffs présents.
func drug_move_mult() -> float:
	var m := 1.0
	for h in hediffs:
		m *= float(h.def().get("move_mult", 1.0))
	return m

## Multiplicateur de vitesse de travail dû aux drogues / maladies.
func drug_work_mult() -> float:
	var m := 1.0
	for h in hediffs:
		m *= float(h.def().get("work_mult", 1.0))
	return m

## Plafonne la sévérité d'un hediff (hypothermie/coup de chaleur vagues 4).
func clamp_hediff(id: String, max_sev: float) -> void:
	for h in hediffs:
		if h.id == id:
			h.severity = minf(h.severity, max_sev)
			break

## Résorbe naturellement un hediff (retour au calme climatique). Renvoie
## true s'il disparaît.
func decay_hediff(id: String, amount: float) -> bool:
	for i in hediffs.size():
		var h: Hediff = hediffs[i]
		if h.id != id:
			continue
		h.severity -= amount
		if h.severity <= 0.0:
			hediffs.remove_at(i)
			return true
		return false
	return false

func worst_tendable() -> Hediff:
	## L'hediff soignable le plus grave (sévérité × douleur).
	var worst: Hediff = null
	var worst_score := -1.0
	for h in hediffs:
		if not TENDABLE.has(h.id):
			continue
		var score: float = h.severity * h.def().get("pain", 1.0)
		if score > worst_score:
			worst_score = score
			worst = h
	return worst

func tend(h: Hediff, amount: float) -> void:
	## Soigne un hediff : réduit la sévérité et restaure la partie d'autant.
	h.severity = maxf(0.0, h.severity - amount)
	heal_part(h.part, display_to_part(h.part, amount))
	if h.severity <= 0.0:
		remove_hediff(h)

func install_bionic(part := "") -> String:
	## Pose une prothèse bionique sur `part` (ou la partie la plus abîmée/scarifiée).
	## Restaure le membre à 100 % et retire blessures/cicatrices/infections locales.
	var target_part := part
	if target_part.is_empty() or not parts.has(target_part):
		var candidates := ["leg_l", "leg_r", "arm_l", "arm_r", "eye_l", "eye_r"]
		var best_score := -1.0
		for cp in candidates:
			var has_b := false
			for h in hediffs:
				if h.id == "bionic" and h.part == cp:
					has_b = true
					break
			if has_b:
				continue
			var dmg_frac: float = 1.0 - maxf(0.0, parts[cp].hp) / float(parts[cp].hp_max)
			var has_scar := false
			for h in hediffs:
				if h.part == cp and h.id in ["wound", "scar", "infection"]:
					has_scar = true
					break
			var sc: float = dmg_frac * 10.0 + (2.0 if has_scar else 0.0)
			if sc > best_score:
				best_score = sc
				target_part = cp
	if target_part.is_empty() or not parts.has(target_part):
		return ""
	parts[target_part].hp = parts[target_part].hp_max
	for i in range(hediffs.size() - 1, -1, -1):
		if hediffs[i].part == target_part and hediffs[i].id in ["wound", "scar", "infection"]:
			hediffs.remove_at(i)
	add_hediff("bionic", target_part, 1.0, -1)
	update_pain()
	return target_part

# ================================================================ facteurs

const LEGS: Array[String] = ["leg_l", "leg_r"]
const ARMS: Array[String] = ["arm_l", "arm_r"]
const EYES: Array[String] = ["eye_l", "eye_r"]

func _parts_frac(list: Array) -> float:
	var sum := 0.0
	for part in list:
		sum += maxf(0.0, parts[part].hp) / parts[part].hp_max
	return sum / list.size()

func _bionic_bonus(list: Array) -> float:
	var b := 0.0
	for h in hediffs:
		if h.id == "bionic" and list.has(h.part):
			b += 0.15
	return b

func mobility_factor() -> float:
	## Jambes abîmées = déplacement ralenti (0.5 si détruites ; +0.15 par jambe bionique).
	return 0.5 + 0.5 * _parts_frac(LEGS) + _bionic_bonus(LEGS)

func manipulation_factor() -> float:
	## Bras abîmés = travail ralenti (+0.15 par bras bionique).
	return 0.6 + 0.4 * _parts_frac(ARMS) + _bionic_bonus(ARMS)

func sight_factor() -> float:
	return _parts_frac(EYES) + _bionic_bonus(EYES)

# ================================================================ tick

func bleed_rate() -> float:
	var rate := 0.0
	for h in hediffs:
		if h.id == "wound":
			rate += h.severity * h.def().get("bleed", 0.0)
	return rate

func update_pain() -> void:
	var sum := 0.0
	for h in hediffs:
		sum += h.severity * h.def().get("pain", 0.0)
		# vague 14 : les antalgiques (drogues) soulagent la douleur
		sum -= h.def().get("relief", 0.0)
	for part in parts:
		if parts[part].hp <= 0.0:
			sum += 15.0
	pain = maxf(0.0, sum)

# ================================================================ sauvegarde

func serialize() -> Array:
	var parts_ser := []
	for part in parts:
		parts_ser.append([part, parts[part].hp])
	var hediffs_ser := []
	for h in hediffs:
		hediffs_ser.append(h.serialize())
	return [parts_ser, hediffs_ser, immunities.duplicate()]

static func deserialize(a: Array) -> PawnHealth:
	var ph := PawnHealth.new()
	for pe in a[0]:
		if ph.parts.has(pe[0]):
			ph.parts[pe[0]].hp = pe[1]
	for he in a[1]:
		ph.hediffs.append(Hediff.deserialize(he))
	# v17 : immunités (absentes des sauvegardes antérieures)
	if a.size() >= 3 and a[2] is Dictionary:
		ph.immunities.assign(a[2])
	ph.update_pain()
	return ph

func tick(rng: RandomNumberGenerator) -> Array:
	## Progression de la santé : saignement, guérison, infections, douleur.
	## Renvoie les hediffs apparus ce tick (pour les pensées côté Pawn).
	var appeared: Array = []
	# saignement : le sang se perd via le torse
	var bleed := bleed_rate()
	if bleed > 0.0:
		hurt_part("torso", display_to_part("torso", bleed))
	for i in range(hediffs.size() - 1, -1, -1):
		var h: Hediff = hediffs[i]
		var d := h.def()
		# --- blessures : guérison naturelle + risque d'infection
		if h.id == "wound":
			var was_severe := h.severity >= SCAR_THRESHOLD
			var decay := WOUND_HEAL
			h.severity = maxf(0.0, h.severity - decay)
			heal_part(h.part, display_to_part(h.part, decay))
			if h.severity <= 0.0:
				hediffs.remove_at(i)
				if was_severe:
					add_hediff("scar", h.part, clampf(SCAR_THRESHOLD * 0.15, 1.0, 4.0))
			elif h.severity > 3.0 and rng.randf() < INFECTION_CHANCE * h.severity:
				var inf := add_hediff("infection", h.part, 2.0, 2 * Defs.TICKS_PER_DAY)
				appeared.append(inf)
			continue
		# cicatrices et prothèses : inertes
		if h.id == "scar" or h.id == "bionic":
			continue
		# --- maladies, sevrages, effets de drogues, overdose (générique)
		if d.has("grow"):
			h.severity += d.get("grow", 0.0) * (1.0 + h.severity * 0.02)
		var dps: float = d.get("dps", 0.0) * h.severity
		if dps > 0.0:
			hurt_part(h.part, display_to_part(h.part, dps))
		var heal: float = d.get("heal", 0.0)
		if heal > 0.0:
			heal_part(h.part, display_to_part(h.part, heal))
		if h.ticks_left > 0:
			h.ticks_left -= 1
			if h.ticks_left == 0:
				# guérison d'une maladie → immunité acquise
				var imm_days: float = d.get("immunity_days", 0.0)
				if imm_days > 0.0:
					grant_immunity(h.id, imm_days)
				hediffs.remove_at(i)
	# décompte des immunités acquises (vague 14)
	if not immunities.is_empty():
		for id in immunities.keys():
			immunities[id] = float(immunities[id]) - 1.0
			if immunities[id] <= 0.0:
				immunities.erase(id)
	update_pain()
	return appeared
