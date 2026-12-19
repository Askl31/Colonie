class_name PawnArt
extends RefCounted
## Dessin procédural des personnages (colons, pillards, visiteurs) : sprite 48x64.
## Toute l'apparence « fine » vit dans un Dictionnaire `look` (corps, coiffure,
## barbe, visage, vêtements, look de pillard...) tiré par make_look() et sauvegardé.
## TexGen.pawn() délègue ici ; le cache reste dans TexGen.
##
## Spécification de rendu `ap` (Dictionary, tout est optionnel) :
##   look : Dictionary de make_look()   gear : ids d'habits portés, séparés par ","
##   age  : âge en années (cheveux gris)  kind : "colon" | "raider" | "ally" | "visitor"

const HAIR_STYLES := 13
const HAIR_NAMES := ["courte", "longue", "hérissée", "chignon", "carré", "mèche", "chauve",
	"rasée", "tresses", "queue de cheval", "afro", "crête", "mi-longue bouclée"]

## Peaux : de très claire à très foncée (pondérées vers le milieu).
const SKINS: Array[Color] = [
	Color("#f6dccb"), Color("#efcdb2"), Color("#e3b895"), Color("#d4a07a"),
	Color("#bf8760"), Color("#a56d47"), Color("#8a5636"), Color("#6c3f27"),
	Color("#503020"), Color("#3b2418"),
]
## Cheveux naturels (noir, bruns, châtain, blond, roux, blanc) + teintes rares.
const HAIRS: Array[Color] = [
	Color("#1a1512"), Color("#2b1d14"), Color("#3d2a1b"), Color("#5a3b22"),
	Color("#7a5230"), Color("#a67c45"), Color("#c9a45e"), Color("#e0c98a"),
	Color("#8f3a1e"), Color("#b5532a"), Color("#d8d3c8"),
]
const HAIRS_FANCY: Array[Color] = [
	Color("#3f6fb5"), Color("#c24f8f"), Color("#4f9a63"), Color("#7b4fb8"), Color("#d9573a"),
]
const EYES: Array[Color] = [
	Color("#2a1a10"), Color("#4a2e1a"), Color("#3f6fa0"), Color("#4f8a5a"), Color("#7a5a2a"), Color("#5a6a78"),
]
const PANTS: Array[Color] = [
	Color("#453d37"), Color("#3a4252"), Color("#5a4a36"), Color("#2f3a2c"), Color("#6b5a3e"),
	Color("#4a3a52"), Color("#7a7468"), Color("#2e2e34"), Color("#6a3a30"), Color("#3a5a5e"),
]
const CLOTH: Array[Color] = [
	Color("#6d4a2a"), Color("#4a5a3a"), Color("#7a2f2a"), Color("#3a4a6a"), Color("#8a7a4a"),
	Color("#4a3a3a"), Color("#5a3a5a"),
]
const BEARDS := ["aucune", "barbe de 3 jours", "moustache", "bouc", "barbe pleine", "longue barbe"]


# ================================================================ TIRAGE

static func random_skin(rng: RandomNumberGenerator) -> Color:
	## Tirage pondéré vers les teintes moyennes, avec un léger jitter.
	var i := clampi(int(round(rng.randfn(4.0, 2.4))), 0, SKINS.size() - 1)
	var c: Color = SKINS[i]
	var f := 1.0 + rng.randf_range(-0.04, 0.04)
	return Color(clampf(c.r * f, 0, 1), clampf(c.g * f, 0, 1), clampf(c.b * f, 0, 1))

static func random_hair(rng: RandomNumberGenerator) -> Color:
	if rng.randf() < 0.06:
		return HAIRS_FANCY[rng.randi() % HAIRS_FANCY.size()]
	var c: Color = HAIRS[rng.randi() % HAIRS.size()]
	var f := 1.0 + rng.randf_range(-0.08, 0.08)
	return Color(clampf(c.r * f, 0, 1), clampf(c.g * f, 0, 1), clampf(c.b * f, 0, 1))

static func random_gender(rng: RandomNumberGenerator) -> String:
	return "female" if rng.randf() < 0.5 else "male"

static func seeded_gender(seed_val: int, kind: String) -> String:
	## Genre déterministe d'un pion sans look sauvegardé (indépendant des autres tirages).
	return "female" if (hash("pawngender_%d_%s" % [seed_val, kind]) & 1) == 1 else "male"

## Poids des coiffures (ordre de HAIR_NAMES), par genre : les femmes tirent plutôt
## vers les coiffures longues / chignon / carré, les hommes vers le court.
const HAIR_W_FEMALE := [6, 16, 1, 14, 14, 6, 1, 1, 10, 14, 4, 1, 10]
const HAIR_W_MALE := [22, 5, 10, 2, 5, 12, 6, 8, 3, 3, 6, 4, 4]

static func random_hair_style(rng: RandomNumberGenerator, gender: String) -> int:
	var w: Array = HAIR_W_FEMALE if gender == "female" else HAIR_W_MALE
	var total := 0
	for x in w:
		total += int(x)
	var roll := rng.randi() % total
	for i in w.size():
		roll -= int(w[i])
		if roll < 0:
			return i
	return 0

static func gender_of(look: Dictionary, pname := "") -> String:
	## Genre d'un look : clé « gender », sinon déduit du prénom (anciennes sauvegardes),
	## sinon de la présence d'une barbe (homme).
	var g: String = look.get("gender", "")
	if g == "male" or g == "female":
		return g
	var by_name: String = Defs.gender_of_name(pname)
	if by_name != "":
		return by_name
	if int(look.get("beard", 0)) > 0:
		return "male"
	return seeded_gender(hash(str(look.get("k", ""))), str(look.get("kind", "colon")))

static func ensure_gender(look: Dictionary, pname := "") -> void:
	## Complète en place un look sans genre (ancienne sauvegarde) : une femme perd sa barbe.
	if look.is_empty() or look.has("gender"):
		return
	var g := gender_of(look, pname)
	look["gender"] = g
	if g == "female":
		look["beard"] = 0
	look["k"] = _look_key(look)

static func make_look(rng: RandomNumberGenerator, kind := "colon", faction := "", gender := "") -> Dictionary:
	## Tire une apparence complète. kind : colon | raider | ally | visitor.
	## gender : "male" | "female" (tiré si vide).
	if gender != "male" and gender != "female":
		gender = random_gender(rng)
	var fem := gender == "female"
	var l := {
		"kind": kind,
		"gender": gender,
		"body": [0, 0, 1, 1, 2][rng.randi() % 5] if fem else [0, 1, 1, 2, 2][rng.randi() % 5],
		"pants": PANTS[rng.randi() % PANTS.size()],
		"eye_c": EYES[rng.randi() % EYES.size()],
		"eye": rng.randi() % 3,
		"brow": [0, 2, 2, 0][rng.randi() % 4] if fem else [0, 1, 1, 3][rng.randi() % 4],
		"mouth": rng.randi() % 3,
		"beard": 0,
		"collar": rng.randi() % 4,
		"pattern": rng.randi() % 5,
		"sleeves": rng.randi() % 3,
		"hat": 0,
		"hat_c": CLOTH[rng.randi() % CLOTH.size()],
		"raid": 0, "rbody": 0, "vis": 0,
		"accent": CLOTH[rng.randi() % CLOTH.size()],
	}
	if not fem and rng.randf() < 0.42:
		l.beard = 1 + rng.randi() % 5
	if kind == "colon":
		if rng.randf() < 0.25:
			l.hat = 1 + rng.randi() % 5
	elif kind == "raider" or kind == "ally":
		l.pants = (l.pants as Color).darkened(0.25)
		l.raid = rng.randi() % 6
		l.rbody = rng.randi() % 4
		l.brow = 3
		l.mouth = 0
		l.collar = 0
		if kind == "ally":
			l.raid = 1 + rng.randi() % 2
			l.rbody = 0
			l.brow = 0
		elif l.raid == 0 or l.raid == 2:
			l.beard = 0
	elif kind == "visitor":
		l.vis = 1 if faction == "merchants" else 0
		l.hat = 0
		if l.vis == 1 and rng.randf() < 0.6:
			l.hat = 3
		l.accent = [Color("#7a2f2a"), Color("#3a4a6a"), Color("#5a3a5a"), Color("#6d4a2a"),
			Color("#8a6a2a")][rng.randi() % 5]
	l["k"] = _look_key(l)
	return l

static func make_look_seeded(seed_val: int, kind := "colon", faction := "", gender := "") -> Dictionary:
	## Apparence déterministe (anciennes sauvegardes, appelants sans look).
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pawnlook_%d_%s" % [seed_val, kind])
	if gender != "male" and gender != "female":
		gender = seeded_gender(seed_val, kind)
	return make_look(rng, kind, faction, gender)

static func civilianize(l: Dictionary) -> Dictionary:
	## Pillard recruté : garde son visage, adopte des habits de colon.
	var out := l.duplicate()
	out["kind"] = "colon"
	out["raid"] = 0
	out["rbody"] = 0
	out["brow"] = 0
	out["pants"] = (l.get("pants", PANTS[0]) as Color).lightened(0.2)
	out["k"] = _look_key(out)
	return out

static func _look_key(l: Dictionary) -> String:
	var parts: PackedStringArray = []
	for k in ["kind", "gender", "body", "eye", "brow", "mouth", "beard", "collar", "pattern", "sleeves",
			"hat", "raid", "rbody", "vis"]:
		parts.append(str(l.get(k, 0)))
	for k in ["pants", "eye_c", "hat_c", "accent"]:
		var c: Color = l.get(k, Color.BLACK)
		parts.append(c.to_html(false))
	return ",".join(parts)

static func default_look(shirt: Color, skin: Color, hair: Color, style: int, is_raider: bool) -> Dictionary:
	var s := hash("%s%s%s%d" % [shirt.to_html(), skin.to_html(), hair.to_html(), style])
	return make_look_seeded(s, "raider" if is_raider else "colon")

static func hair_gray(age: float) -> float:
	## Part de gris (0..1, par paliers de 0.25) selon l'âge.
	if age < 40.0:
		return 0.0
	return snappedf(clampf((age - 40.0) / 32.0, 0.0, 0.95), 0.25)

static func spec_key(shirt: Color, skin: Color, hair: Color, style: int, is_raider: bool, ap: Dictionary) -> String:
	var look: Dictionary = ap.get("look", {})
	var lk: String = look.get("k", "") if not look.is_empty() else "def"
	return "pawn_v3_%s_%s_%s_%d_%d_%s_%s_%.2f_%s" % [shirt.to_html(false), skin.to_html(false),
		hair.to_html(false), style, int(is_raider), lk, ap.get("gear", ""),
		hair_gray(float(ap.get("age", 25.0))), ap.get("kind", "")]


# ================================================================ OUTILS

static func _c(im: Image, x: float, y: float, r: float, col: Color) -> void:
	TexGen._aa_circle(im, x, y, r, col)

static func _e(im: Image, x: float, y: float, rx: float, ry: float, col: Color) -> void:
	TexGen._aa_ellipse(im, x, y, rx, ry, col)

static func _k(im: Image, a: Vector2, b: Vector2, r: float, col: Color) -> void:
	TexGen._aa_capsule(im, a, b, r, col)

static func _r(im: Image, x: float, y: float, w: float, h: float, rad: float, col: Color) -> void:
	TexGen._aa_rrect(im, x, y, w, h, rad, col)

static func _sh(c: Color, f: float) -> Color:
	return c.darkened(f) if f >= 0.0 else c.lightened(-f)

const STEEL := Color("#8a95a2")
const LEATHER := Color("#5c3d22")


# ================================================================ RENDU

static func render(shirt: Color, skin: Color, hair_in: Color, style: int, is_raider: bool, ap: Dictionary) -> Image:
	var look: Dictionary = ap.get("look", {})
	if look.is_empty():
		look = default_look(shirt, skin, hair_in, style, is_raider)
	var kind: String = look.get("kind", "colon")
	if is_raider and kind != "raider" and kind != "ally":
		kind = "raider"
	var raider := kind == "raider" or kind == "ally"
	var visitor := kind == "visitor"
	var gear: PackedStringArray = String(ap.get("gear", "")).split(",", false)
	var has_helm := gear.has("armor_helmet")
	var has_cap := gear.has("cap_leather")
	var has_vest := gear.has("vest_leather")
	var has_plate := gear.has("armor_plate")
	var has_greaves := gear.has("armor_legs_plate")
	var belt_id := ""
	for g in gear:
		if g in ["shield_belt", "jump_pack", "smokepop_belt"]:
			belt_id = g

	# Cheveux : vieillissement vers le gris
	var hair := hair_in
	var gray := hair_gray(float(ap.get("age", 25.0)))
	if gray > 0.0:
		hair = hair_in.lerp(Color("#cfcfcf"), gray)
	var im := TexGen._img(48, 64)
	var skin_d := skin.darkened(0.18)
	var skin_l := skin.lightened(0.12)
	var hair_d := hair.darkened(0.25)
	var hair_l := hair.lightened(0.18)
	var shirt_d := shirt.darkened(0.28)
	var shirt_l := shirt.lightened(0.18)

	var fem := gender_of(look, "") == "female"
	var bt: int = look.get("body", 1)
	var tw: float = [11.4, 13.5, 15.6][bt] + (-1.7 if fem else 0.5)   # épaules : plus étroites chez les femmes
	var th: float = [12.2, 13.0, 13.4][bt] - (0.5 if fem else 0.0)
	var hr: float = [9.9, 10.5, 10.9][bt] - (0.35 if fem else 0.0)
	var lx: float = [4.2, 5.0, 6.0][bt] - (0.3 if fem else 0.0)       # écart des jambes au centre
	var arm_r := 2.7 if fem else 3.3
	var pants: Color = look.get("pants", Color("#453d37"))
	var accent: Color = look.get("accent", Color("#6d4a2a"))
	var boots := Color("#332921")

	# ---- sac / cape arrière (visiteurs) : derrière le corps
	if visitor:
		var bx: float = maxf(8.0, 24.0 - tw - 1.5)
		_c(im, bx, 37.0, 6.0, Color("#5e4526"))
		_c(im, bx - 1.0, 35.5, 4.4, Color("#7a5c34"))
		_k(im, Vector2(bx + 1.0, 31.0), Vector2(bx + 4.0, 41.0), 0.9, Color("#3a2b1d"))

	# ---- jambes
	var legc := Color("#8a95a2").darkened(0.15) if has_greaves else pants
	for sgn in [-1.0, 1.0]:
		var cx: float = 24.0 + sgn * lx
		_r(im, cx - 3.4, 52, 7, 6, 2.5, boots)
		_r(im, cx - 2.6, 52.4, 3.2, 1.5, 0.7, boots.lightened(0.22))   # reflet de la botte
		_r(im, cx - 3.2, 45, 6.6, 9, 2.0, legc)
		_r(im, cx - 3.2 + (3.2 if sgn < 0 else 0.0), 46, 3.4, 8, 1.4, _sh(legc, 0.15))
		if has_greaves:
			_r(im, cx - 3.0, 46.5, 6.0, 3.0, 1.2, STEEL.lightened(0.1))
			_r(im, cx - 3.0, 50.0, 6.0, 2.5, 1.0, STEEL)
		elif not raider and not visitor and look.get("pattern", 0) == 3:
			_r(im, cx - 2.0, 47.5, 3.6, 3.0, 0.8, _sh(legc, -0.12))  # genouillère rapiécée

	# ---- bras (derrière le torse) et mains : manches courtes ou longues
	var sleeve_short: bool = look.get("sleeves", 0) == 2 and not raider
	var arm_c := shirt_d
	if raider and look.get("rbody", 0) in [1, 2]:
		sleeve_short = true
	for sgn in [-1.0, 1.0]:
		var ax: float = 24.0 + sgn * (tw - 1.0)
		var hx: float = 24.0 + sgn * tw
		var bare := sleeve_short
		_k(im, Vector2(ax, 31), Vector2(hx, 41), arm_r - 0.1 + 0.3, skin if bare else arm_c)
		if bare:
			_k(im, Vector2(ax, 30.5), Vector2(ax + (hx - ax) * 0.3, 34), arm_r + 0.1, arm_c)
		else:
			# manchette sombre au poignet + reflet sur le haut du bras
			_k(im, Vector2(ax + (hx - ax) * 0.78, 38.6), Vector2(ax + (hx - ax) * 0.84, 39.8), arm_r - 0.3, shirt_d.darkened(0.12))
			_k(im, Vector2(ax - sgn * 0.5, 31.5), Vector2(ax + (hx - ax) * 0.25, 35.0), 0.7, arm_c.lightened(0.18))
			if has_plate:
				_c(im, 24.0 + sgn * (tw - 0.6), 29.0, 4.4, STEEL.darkened(0.1))
		_c(im, hx, 42, 2.7 if fem else 2.9, skin)
		_c(im, hx - sgn * 0.5, 41.4, 1.2, skin.lightened(0.1))

	# ---- torse
	_torso(im, fem, tw, th, 0.0, 0.0, shirt_d)
	_torso(im, fem, tw, th, 1.3, -0.5, shirt)
	_e(im, 22.0, 31.5, tw - 4.5, 7.0, shirt_l)
	_e(im, 24 + tw * 0.42, 38.0, tw * 0.42, 8.0, Color(shirt_d.r, shirt_d.g, shirt_d.b, 0.32))   # ombre côté droit
	if fem:
		_e(im, 21.6, 43.0, tw - 3.4, 1.4, shirt_l)
		_e(im, 24 - tw * 0.32, 33.4, 3.2, 2.5, shirt_l)   # buste
		_e(im, 24 + tw * 0.32, 33.4, 3.2, 2.5, shirt_l)
		_k(im, Vector2(24 - tw * 0.32, 35.8), Vector2(24 + tw * 0.32, 35.8), 0.5, Color(shirt_d.r, shirt_d.g, shirt_d.b, 0.4))
	else:
		_k(im, Vector2(24, 30), Vector2(24, 40), 0.45, Color(shirt_d.r, shirt_d.g, shirt_d.b, 0.35))   # couture centrale
	# plis du bas de chemise
	_k(im, Vector2(18.5, 40), Vector2(19.8, 38.2), 0.4, Color(shirt_d.r, shirt_d.g, shirt_d.b, 0.4))
	_k(im, Vector2(29.5, 40), Vector2(28.4, 38.0), 0.4, Color(shirt_d.r, shirt_d.g, shirt_d.b, 0.4))

	# motifs de chemise
	var pat: int = look.get("pattern", 0)
	if not raider:
		match pat:
			1:  # poche poitrine
				_r(im, 27.5, 32, 5.5, 5.5, 1.0, shirt_d)
				_r(im, 28.2, 32.7, 4.1, 1.6, 0.6, shirt_l)
			2:  # rayures
				for yy in [31.0, 35.0, 39.0]:
					_k(im, Vector2(24 - tw + 3, yy), Vector2(24 + tw - 3, yy), 0.8, shirt_d)
			3:  # pièces
				_r(im, 16, 34, 5, 4.5, 0.8, accent.lerp(shirt, 0.35))
				_r(im, 29, 38, 4.5, 3.5, 0.8, accent.lerp(shirt, 0.35))
			4:  # bretelles
				for sg in [-1.0, 1.0]:
					_k(im, Vector2(24 + sg * 5.0, 28), Vector2(24 + sg * 5.2, 42), 1.1, accent.darkened(0.2))
	# ceinture & boucle
	_r(im, 24 - tw + 1.5, 41, (tw - 1.5) * 2, 3.6, 1.5, Color("#3a2b1d"))
	var buckle := Color("#c9a349")
	if raider:
		buckle = Color("#8a3028")
	if belt_id == "shield_belt":
		buckle = Color("#5ac8c8")
	elif belt_id == "jump_pack":
		buckle = Color("#c88a5a")
	elif belt_id == "smokepop_belt":
		buckle = Color("#8a9aa8")
	_r(im, 22, 41, 4, 3.6, 0.8, buckle)
	if belt_id == "jump_pack":
		_r(im, 24 + tw - 1.0, 29, 4.0, 12, 1.5, Color("#6a4a30"))

	# corps pillard
	if raider:
		_raider_body(im, look, tw, th, shirt, skin, skin_d)

	# col
	if not raider:
		match look.get("collar", 0):
			0: _e(im, 24, 26, 6.0, 3.2, skin_d)
			1:  # col en V
				_e(im, 24, 26.5, 4.6, 3.4, skin_d)
				_k(im, Vector2(19.5, 25.5), Vector2(24, 31), 1.0, shirt_d)
				_k(im, Vector2(28.5, 25.5), Vector2(24, 31), 1.0, shirt_d)
			2:  # col de polo
				_e(im, 24, 26, 5.2, 2.8, skin_d)
				_r(im, 17.5, 25.5, 6, 3.4, 1.2, shirt_l)
				_r(im, 24.5, 25.5, 6, 3.4, 1.2, shirt_l)
			3:  # col roulé
				_e(im, 24, 26, 6.6, 3.4, shirt_l)
				_e(im, 24, 25.6, 5.0, 2.0, shirt)
	else:
		_e(im, 24, 26, 6.0, 3.2, skin_d)

	# ---- armure / gilet par-dessus
	if has_vest:
		for sg in [-1.0, 1.0]:
			_e(im, 24 + sg * (tw * 0.6), 36.5, tw * 0.4 + 0.8, th - 1.6, LEATHER.darkened(0.15))
			_e(im, 24 + sg * (tw * 0.6) - sg * 0.5, 35.8, tw * 0.4, th - 2.6, LEATHER)
		_k(im, Vector2(24, 27), Vector2(24, 41), 0.7, LEATHER.darkened(0.4))
		for yy in [31.0, 35.0, 39.0]:
			_k(im, Vector2(22.6, yy), Vector2(25.4, yy), 0.5, Color("#c9b27a"))
	if has_plate:
		_e(im, 24, 36.5, tw - 0.4, th - 0.6, STEEL.darkened(0.3))
		_e(im, 24, 35.5, tw - 1.4, th - 1.6, STEEL)
		_e(im, 21.5, 31.5, tw - 5.0, 6.0, STEEL.lightened(0.28))
		_k(im, Vector2(24, 28), Vector2(24, 41), 0.6, STEEL.darkened(0.35))
		for sg in [-1.0, 1.0]:
			_c(im, 24 + sg * (tw - 3.5), 41.2, 0.8, STEEL.darkened(0.4))
		_r(im, 24 - tw + 1.5, 41, (tw - 1.5) * 2, 3.0, 1.2, Color("#3a2b1d"))
		_r(im, 22, 41, 4, 3.0, 0.8, buckle)

	# ---- cape (visiteurs)
	if visitor:
		_e(im, 24, 29.5, tw + 1.4, 7.0, accent.darkened(0.2))
		_e(im, 24, 28.6, tw + 0.2, 6.0, accent)
		_e(im, 24, 31.8, tw - 1.5, 3.0, accent.darkened(0.12))
		if look.get("vis", 0) == 0:  # fourrure tribale
			_e(im, 24, 26.4, 7.8, 3.2, Color("#d8d0c0"))
			_e(im, 24, 26.8, 6.0, 2.4, skin_d)
		else:
			_e(im, 24, 26.4, 6.6, 2.8, skin_d)
		_c(im, 24, 30.2, 1.5, Color("#d9b84a"))

	_e(im, 24, 29.2, 6.6 if fem else 7.4, 2.4, Color(shirt_d.r * 0.6, shirt_d.g * 0.6, shirt_d.b * 0.6, 0.55))   # ombre portée de la tête

	# ---- cheveux arrière (derrière la tête) / capuche
	var covered: bool = has_helm or (raider and int(look.get("raid", 0)) in [0, 2]) \
		or (not raider and not visitor and int(look.get("hat", 0)) == 2)
	var raid_head: int = look.get("raid", 0) if raider else -1
	var hood_c := Color("#4a463e") if raid_head == 5 else accent.darkened(0.25)
	if not covered:
		_hair(im, style, hair, hair_d, hair_l, 0, hr, fem)
	if raid_head == 5:
		_e(im, 24, 16.5, 12.4, 12.8, hood_c.darkened(0.2))

	# ---- tête
	_c(im, 24, 17, hr, skin_d)
	_c(im, 23.6, 16.5, hr - 0.7, skin)
	_e(im, 21.5, 13.5, 5.5, 4.0, skin_l)
	_c(im, 17.8, 19.5, 2.1, Color(0.85, 0.42, 0.36, 0.25))
	_c(im, 30.2, 19.5, 2.1, Color(0.85, 0.42, 0.36, 0.25))
	if bt == 2:  # mâchoire plus large
		_e(im, 24, 21.5, 8.2, 4.4, skin)
	# vieillesse : rides légères
	if float(ap.get("age", 25.0)) >= 55.0:
		_k(im, Vector2(17.5, 21), Vector2(19.5, 22.2), 0.35, skin_d)
		_k(im, Vector2(30.5, 21), Vector2(28.5, 22.2), 0.35, skin_d)
		_k(im, Vector2(21, 11.5), Vector2(27, 11.5), 0.3, skin_d)

	# ---- barbe
	var beard: int = look.get("beard", 0)
	if beard > 0 and not (raider and raid_head == 1):
		_beard(im, beard, hair, hair_d, skin)

	# ---- visage
	_face(im, look, skin, skin_d, hair_d, raider, beard, fem)

	# ---- couvre-chef / coiffure avant
	if raider:
		_raider_head(im, look, style, hair, hair_d, hair_l, skin, hr, has_helm)
	else:
		var hat: int = look.get("hat", 0)
		if visitor and look.get("vis", 0) == 0 and not has_helm and not has_cap:
			_hair(im, style, hair, hair_d, hair_l, 1, hr, fem)
			# bandeau tribal à plumes
			_r(im, 14, 9.6, 20, 2.6, 1.2, accent)
			_k(im, Vector2(31, 9.5), Vector2(35, 3.5), 1.1, Color("#d8d0c0"))
			_k(im, Vector2(31.5, 9.5), Vector2(37, 5.5), 0.9, Color("#a8452f"))
			_k(im, Vector2(19.5, 14.2), Vector2(21, 17.2), 0.5, Color("#c9553a"))
		elif has_helm:
			_helmet(im)
		elif has_cap:
			_hair(im, style, hair, hair_d, hair_l, 1, hr, fem)
			_cap(im, LEATHER.lightened(0.1))
		elif hat != 0:
			_hair(im, style, hair, hair_d, hair_l, 1, hr, fem)
			_hat(im, hat, look.get("hat_c", Color("#6d4a2a")))
		else:
			_hair(im, style, hair, hair_d, hair_l, 1, hr, fem)

	TexGen._aa_outline(im, Color(0.09, 0.07, 0.05, 0.92), 1.4)
	return im


# ================================================================ VISAGE

static func _torso(im: Image, fem: bool, tw: float, th: float, grow: float, dx: float, col: Color) -> void:
	## Silhouette du torse : trapèze à épaules larges (homme) ou sablier (femme).
	if fem:
		_e(im, 24 + dx, 32.6, tw - grow, 7.4 - grow * 0.6, col)
		_e(im, 24 + dx, 42.0, tw + 0.3 - grow, 6.6 - grow * 0.6, col)
		_r(im, 24 + dx - (tw - 2.6 - grow), 34.0, (tw - 2.6 - grow) * 2.0, 6.0, 2.0, col)
	else:
		_r(im, 24 + dx - (tw - grow), 25.0 + grow * 0.7, (tw - grow) * 2.0, th * 2.0 - 1.0 - grow * 1.4, 7.5, col)


static func _face(im: Image, look: Dictionary, _skin: Color, skin_d: Color, hair_d: Color,
		raider: bool, beard: int, fem := false) -> void:
	var ec: Color = look.get("eye_c", Color("#2a1a10"))
	var dark := Color(0.11, 0.09, 0.08)
	var raid: int = look.get("raid", 0) if raider else -1
	# yeux
	match look.get("eye", 0):
		0:  # ronds
			for ex in [21.0, 28.2]:
				_e(im, ex, 17.2, 1.5, 1.8, Color(0.95, 0.94, 0.9))
				_e(im, ex + 0.1, 17.3, 1.1, 1.5, ec)
				_e(im, ex + 0.1, 17.4, 0.65, 0.9, dark)
		1:  # étroits
			for ex in [21.0, 28.2]:
				_e(im, ex, 17.4, 1.9, 1.15, Color(0.95, 0.94, 0.9))
				_e(im, ex + 0.2, 17.4, 1.05, 1.0, ec)
				_e(im, ex + 0.2, 17.4, 0.6, 0.7, dark)
		2:  # grands, expressifs
			for ex in [20.9, 28.3]:
				_e(im, ex, 17.1, 1.7, 2.1, Color(0.97, 0.96, 0.93))
				_e(im, ex + 0.1, 17.4, 1.3, 1.7, ec)
				_e(im, ex + 0.1, 17.6, 0.75, 1.1, dark)
				_c(im, ex - 0.4, 16.4, 0.5, Color(1, 1, 1, 0.9))
	if fem:
		# cils : paupière supérieure marquée + virgule vers l'extérieur
		var ey: float = [17.2, 17.4, 17.1][int(look.get("eye", 0))]
		for ex in [21.0, 28.2]:
			var out_s: float = -1.0 if ex < 24.0 else 1.0
			_k(im, Vector2(ex - 1.8, ey - 1.5), Vector2(ex + 1.8, ey - 1.5), 0.5, dark.lightened(0.05))
			_k(im, Vector2(ex + out_s * 1.7, ey - 1.1), Vector2(ex + out_s * 2.8, ey - 2.2), 0.45, dark)
	# sourcils
	var bc := hair_d if hair_d.get_luminance() < 0.6 else hair_d.darkened(0.3)
	if raid >= 0:
		bc = Color(0.15, 0.08, 0.07)
	var brow: int = look.get("brow", 0)
	match brow:
		0:
			_k(im, Vector2(18.5, 14.2), Vector2(23.0, 14.2), 0.75, bc)
			_k(im, Vector2(25.5, 14.2), Vector2(30.0, 14.2), 0.75, bc)
		1:  # épais
			_k(im, Vector2(18.2, 14.3), Vector2(23.2, 14.0), 1.2, bc)
			_k(im, Vector2(25.3, 14.0), Vector2(30.3, 14.3), 1.2, bc)
		2:  # fins et arqués
			_k(im, Vector2(18.5, 14.6), Vector2(20.8, 13.2), 0.55, bc)
			_k(im, Vector2(20.8, 13.2), Vector2(23.2, 14.2), 0.55, bc)
			_k(im, Vector2(25.3, 14.2), Vector2(27.7, 13.2), 0.55, bc)
			_k(im, Vector2(27.7, 13.2), Vector2(30.0, 14.6), 0.55, bc)
		3:  # froncés
			_k(im, Vector2(18.5, 14.0), Vector2(22.8, 15.6), 0.95, bc)
			_k(im, Vector2(30.0, 14.0), Vector2(25.7, 15.6), 0.95, bc)
	# nez
	_k(im, Vector2(24.3, 18.2), Vector2(24.0, 20.6), 0.6, skin_d)
	# bouche (cachée sous cagoule / bandana)
	if raid == 0 or raid == 1:
		return
	var mc := Color(0.5, 0.22, 0.2)
	if fem:
		mc = Color(0.74, 0.27, 0.32)   # lèvres rosées bien visibles
	elif beard >= 4:
		mc = Color(0.32, 0.14, 0.12)
	match look.get("mouth", 0):
		0: _k(im, Vector2(21.8, 23.4), Vector2(26.2, 23.4), 0.6, mc)
		1:  # sourire
			_k(im, Vector2(21.2, 22.6), Vector2(22.8, 23.8), 0.6, mc)
			_k(im, Vector2(22.8, 23.8), Vector2(25.2, 23.8), 0.6, mc)
			_k(im, Vector2(25.2, 23.8), Vector2(26.8, 22.6), 0.6, mc)
		2: _e(im, 24, 23.6, 1.3, 0.9, mc)


static func _beard(im: Image, kind: int, hair: Color, hair_d: Color, skin: Color) -> void:
	var bc := hair_d
	match kind:
		1:  # barbe de 3 jours
			_e(im, 24, 22.3, 8.0, 5.6, Color(hair_d.r, hair_d.g, hair_d.b, 0.42))
			_e(im, 24, 16.0, 9.0, 6.4, skin)
			_c(im, 17.8, 19.5, 2.1, Color(0.85, 0.42, 0.36, 0.2))
		2:  # moustache
			_k(im, Vector2(20.0, 21.2), Vector2(24, 20.8), 1.2, bc)
			_k(im, Vector2(28.0, 21.2), Vector2(24, 20.8), 1.2, bc)
		3:  # bouc
			_e(im, 24, 25.0, 3.4, 3.2, bc)
			_k(im, Vector2(21.0, 21.4), Vector2(27.0, 21.4), 0.8, bc)
		4:  # barbe pleine
			_e(im, 24, 22.8, 9.0, 6.3, bc)
			_e(im, 24, 15.0, 9.6, 7.2, skin)
			_k(im, Vector2(20.0, 21.0), Vector2(28.0, 21.0), 1.0, bc)
		5:  # longue barbe
			_e(im, 24, 22.8, 9.0, 6.3, bc)
			_e(im, 24, 15.0, 9.6, 7.2, skin)
			_e(im, 24, 28.6, 6.0, 5.4, bc)
			_e(im, 23, 27.4, 3.4, 3.0, hair.lightened(0.1))
			_k(im, Vector2(20.0, 21.0), Vector2(28.0, 21.0), 1.0, bc)


# ================================================================ CHEVEUX

static func _hair(im: Image, style: int, hair: Color, hair_d: Color, hair_l: Color, phase: int, _hr: float, fem := false) -> void:
	## phase 0 : derrière la tête ; phase 1 : par-dessus.
	var s := style % HAIR_STYLES
	if phase == 0:
		match s:
			1:  # longs
				_k(im, Vector2(14.5, 12), Vector2(13.0, 27), 3.4, hair_d)
				_k(im, Vector2(33.5, 12), Vector2(35.0, 27), 3.4, hair_d)
				_e(im, 24, 22, 10.0, 7.0, hair_d)
			3:  # chignon
				_c(im, 23, 5.2, 4.4, hair_d)
			4:  # carré
				_k(im, Vector2(14.5, 12), Vector2(14.0, 22), 3.6, hair_d)
				_k(im, Vector2(33.5, 12), Vector2(34.0, 22), 3.6, hair_d)
			8:  # tresses
				for sg in [-1.0, 1.0]:
					for i in 5:
						_c(im, 24 + sg * (13.0 + i * 0.3), 14.0 + i * 3.4, 2.3, hair_d if i % 2 == 0 else hair)
					_c(im, 24 + sg * 14.5, 31.0, 1.6, Color("#c9a349"))
			9:  # queue de cheval
				_k(im, Vector2(33, 9), Vector2(38.5, 16), 2.4, hair_d)
				_k(im, Vector2(38.5, 16), Vector2(37.5, 25), 2.8, hair)
				_c(im, 34.2, 9.6, 1.1, Color("#c24f4f"))
			10:  # afro
				_c(im, 24, 12.0, 12.6, hair_d)
				_c(im, 24, 11.2, 11.4, hair)
				for i in 8:
					var a := TAU * i / 8.0
					_c(im, 24 + cos(a) * 10.8, 11.2 + sin(a) * 10.2, 2.4, hair)
			12:  # mi-longs bouclés
				for i in 5:
					_c(im, 13.2 + (i % 2) * 0.8, 11.0 + i * 3.0, 3.0, hair_d)
					_c(im, 34.8 - (i % 2) * 0.8, 11.0 + i * 3.0, 3.0, hair_d)
		return
	match s:
		0:  # courte soignée
			_e(im, 24, 10.0, 10.6, 6.2, hair)
			_e(im, 22, 8.8, 6.5, 3.2, hair_l)
			_e(im, 15.5, 13.5, 2.5, 4.0, hair_d)
		1:
			_e(im, 24, 10.0, 10.8, 6.2, hair)
			_e(im, 22, 8.8, 6.5, 3.2, hair_l)
		2:  # hérissés
			_e(im, 24, 10.2, 10.4, 5.6, hair)
			for k in 5:
				var sx := 15.5 + k * 4.2
				_k(im, Vector2(sx, 9.0), Vector2(sx + (k - 2) * 1.6, 2.5 + (k % 2) * 1.5), 2.1, hair)
				_k(im, Vector2(sx, 8.0), Vector2(sx + (k - 2) * 1.2, 4.0 + (k % 2)), 1.0, hair_l)
		3:
			_e(im, 24, 10.4, 10.5, 5.4, hair)
			_e(im, 22, 9.2, 6.0, 2.6, hair_l)
			_c(im, 22.5, 4.8, 3.6, hair)
		4:
			_e(im, 24, 9.8, 10.8, 6.0, hair)
			_e(im, 23, 8.5, 7.0, 3.0, hair_l)
			_k(im, Vector2(14.5, 12), Vector2(14.0, 21), 3.4, hair)
			_k(im, Vector2(33.5, 12), Vector2(34.0, 21), 3.4, hair)
		5:  # mèche balayée
			_e(im, 24, 10.0, 10.5, 5.8, hair)
			_k(im, Vector2(17, 8), Vector2(30, 13.5), 2.8, hair_l)
		6:  # chauve : léger reflet seulement
			_e(im, 21.5, 9.0, 4.0, 2.0, Color(1, 1, 1, 0.12))
		7:  # rasé
			_e(im, 24, 10.6, 10.2, 5.4, Color(hair_d.r, hair_d.g, hair_d.b, 0.55))
			_e(im, 22, 9.4, 5.5, 2.2, Color(hair.r, hair.g, hair.b, 0.3))
		8:  # tresses : raie + sommet
			_e(im, 24, 10.0, 10.6, 6.0, hair)
			_k(im, Vector2(24, 4.5), Vector2(24, 11), 0.5, hair_d)
			_k(im, Vector2(17, 8.5), Vector2(15, 14), 1.0, hair_d)
			_k(im, Vector2(31, 8.5), Vector2(33, 14), 1.0, hair_d)
		9:  # queue de cheval : front dégagé
			_e(im, 24, 10.0, 10.4, 5.8, hair)
			_e(im, 22, 8.6, 6.5, 2.8, hair_l)
		10:  # afro : ligne de front
			_e(im, 24, 9.0, 10.6, 3.8, hair)
			_e(im, 22, 7.8, 6.0, 2.0, hair_l)
		11:  # crête
			_e(im, 24, 10.6, 9.6, 4.6, hair_d.darkened(0.2))
			for k in 6:
				var yy := 11.0 - k * 1.5
				_k(im, Vector2(24, 12.0 - k * 0.2), Vector2(24 + (k - 2.5) * 0.4, yy - 3.0), 2.4, hair)
			_k(im, Vector2(24, 11), Vector2(24, 2.5), 2.2, hair)
			_k(im, Vector2(24, 9), Vector2(24, 2.0), 1.0, hair_l)
		12:  # mi-longs bouclés
			_e(im, 24, 9.8, 10.8, 6.0, hair)
			for k in 6:
				_c(im, 15.5 + k * 3.4, 6.5 + (k % 2) * 0.8, 2.6, hair)
			_e(im, 22, 8.2, 6.0, 2.8, hair_l)
	if fem and s != 6 and s != 7 and s != 10 and s != 11:
		# frange effilée + mèches latérales qui encadrent le visage
		_e(im, 24, 11.4, 9.2, 2.8, hair)
		_k(im, Vector2(28.5, 7.0), Vector2(19.5, 13.6), 1.5, hair)
		_k(im, Vector2(27.0, 8.0), Vector2(20.5, 12.6), 0.5, hair_l)
		_k(im, Vector2(26.0, 13.0), Vector2(22.0, 11.4), 0.4, hair_d)
		_k(im, Vector2(15.4, 12.0), Vector2(15.2, 20.0), 1.7, hair)
		_k(im, Vector2(32.6, 12.0), Vector2(32.8, 20.0), 1.7, hair)
		_k(im, Vector2(16.0, 12.5), Vector2(15.8, 18.0), 0.6, hair_l)


# ================================================================ COUVRE-CHEFS

static func _helmet(im: Image) -> void:
	_e(im, 24, 10.0, 11.4, 7.6, STEEL.darkened(0.3))
	_e(im, 24, 9.4, 10.6, 6.8, STEEL)
	_e(im, 21.0, 6.8, 5.4, 2.8, STEEL.lightened(0.35))
	_r(im, 13.0, 12.0, 22, 2.6, 1.0, STEEL.darkened(0.25))
	_k(im, Vector2(24, 12), Vector2(24, 19.5), 1.2, STEEL.darkened(0.2))
	_k(im, Vector2(14.2, 13), Vector2(14.5, 20), 1.6, STEEL.darkened(0.15))
	_k(im, Vector2(33.8, 13), Vector2(33.5, 20), 1.6, STEEL.darkened(0.15))

static func _cap(im: Image, col: Color) -> void:
	_e(im, 24, 9.6, 10.8, 6.4, col)
	_e(im, 22, 7.8, 6.0, 2.8, col.lightened(0.2))
	_r(im, 12.5, 11.2, 23, 3.0, 1.4, col.darkened(0.25))

static func _hat(im: Image, hat: int, col: Color) -> void:
	match hat:
		1:  # casquette à visière
			_e(im, 24, 9.4, 10.8, 6.4, col)
			_e(im, 22, 7.6, 6.0, 2.8, col.lightened(0.2))
			_r(im, 12.0, 11.4, 24, 3.2, 1.5, col.darkened(0.3))
		2:  # bonnet
			_e(im, 24, 9.2, 11.0, 7.4, col)
			_r(im, 13.0, 10.4, 22, 3.8, 1.6, col.darkened(0.18))
			_c(im, 24, 3.0, 2.4, col.lightened(0.25))
			for i in 4:
				_k(im, Vector2(16 + i * 5.0, 5.0), Vector2(16 + i * 5.0, 9.5), 0.4, col.darkened(0.2))
		3:  # chapeau de paille à large bord
			var st := Color("#cdb06a")
			_e(im, 24, 9.8, 17.0, 4.2, st.darkened(0.25))
			_e(im, 24, 9.2, 16.2, 3.6, st)
			_e(im, 24, 5.8, 8.6, 5.2, st.lightened(0.08))
			_r(im, 15.5, 6.4, 17, 2.6, 1.0, col)
		4:  # bandeau
			_r(im, 13.4, 9.0, 21.2, 3.0, 1.3, col)
			_k(im, Vector2(34, 10.5), Vector2(38.5, 14.5), 1.1, col.darkened(0.2))
		5:  # chapeau de feutre
			_e(im, 24, 10.2, 14.0, 3.4, col.darkened(0.3))
			_e(im, 24, 9.6, 13.2, 3.0, col)
			_e(im, 24, 5.6, 8.0, 5.6, col.lightened(0.04))
			_r(im, 16.0, 7.0, 16, 2.4, 1.0, col.darkened(0.35))


# ================================================================ PILLARDS

static func _raider_body(im: Image, look: Dictionary, tw: float, _th: float, shirt: Color,
		_skin: Color, skin_d: Color) -> void:
	var rb: int = look.get("rbody", 0)
	var leather := Color("#3b2a1c")
	match rb:
		0:  # bandoulière de munitions
			_k(im, Vector2(24 - tw + 3.5, 27.5), Vector2(24 + tw - 4.0, 44.0), 1.9, leather)
			for i in 5:
				var t := 0.12 + i * 0.19
				var p := Vector2(24 - tw + 3.5, 27.5).lerp(Vector2(24 + tw - 4.0, 44.0), t)
				_c(im, p.x, p.y, 0.95, Color("#c9a349"))
		1:  # veste déchirée sans manches : déchirures montrant la peau
			_e(im, 17.5, 40.0, 3.4, 3.6, skin_d)
			_e(im, 30.5, 37.5, 3.0, 3.2, skin_d)
			_k(im, Vector2(15.5, 38.0), Vector2(19.0, 43.0), 0.8, shirt.darkened(0.45))
			_k(im, Vector2(29.0, 35.0), Vector2(32.0, 39.5), 0.8, shirt.darkened(0.45))
			_k(im, Vector2(24 - tw + 3, 33), Vector2(24 + tw - 3, 33), 0.6, shirt.darkened(0.4))
		2:  # épaulière à pointes + sangles croisées
			for sg in [-1.0, 1.0]:
				_k(im, Vector2(24 + sg * (tw - 3.0), 27.5), Vector2(24 - sg * 3.0, 43), 1.4, leather)
			var px := 24.0 - (tw - 0.5)
			_c(im, px, 28.4, 4.8, Color("#4a4f58"))
			_c(im, px - 0.4, 27.8, 3.4, Color("#6a717c"))
			for i in 3:
				_k(im, Vector2(px - 1.5 + i * 1.5, 25.6), Vector2(px - 2.2 + i * 1.8, 21.8), 0.9, Color("#a8b0ba"))
		3:  # haillons rapiécés
			_r(im, 16, 32, 6, 5, 1.0, Color("#6a5a3a"))
			_r(im, 28, 36, 5, 5, 1.0, Color("#4a5a6a"))
			_k(im, Vector2(16, 32), Vector2(22, 32), 0.4, Color("#d8d0b0"))
			_k(im, Vector2(28, 36), Vector2(33, 36), 0.4, Color("#d8d0b0"))
			_e(im, 24, 44.4, tw - 3, 1.5, shirt.darkened(0.4))

static func _raider_head(im: Image, look: Dictionary, style: int, hair: Color, hair_d: Color,
		hair_l: Color, skin: Color, hr: float, has_helm: bool) -> void:
	var raid: int = look.get("raid", 0)
	var fem := gender_of(look) == "female"
	var cloth: Color = look.get("accent", Color("#6d4a2a")).darkened(0.35)
	var red := Color("#8a1f1a")
	if has_helm:
		raid = 2
	match raid:
		0:  # cagoule : tout le crâne couvert, fente pour les yeux
			_c(im, 24, 16.8, hr + 0.5, cloth.darkened(0.15))
			_c(im, 23.6, 16.4, hr - 0.2, cloth)
			_e(im, 24, 16.4, 8.3, 3.0, skin.darkened(0.12))
			_e(im, 24, 16.6, 7.6, 2.4, skin.darkened(0.05))
			_redraw_eyes(im, look)
			_k(im, Vector2(24, 21), Vector2(24, 26), 0.35, cloth.darkened(0.35))
		1:  # bandana sur le bas du visage + bandeau rouge
			_hair(im, style, hair, hair_d, hair_l, 1, hr, fem)
			_e(im, 24, 23.2, 7.6, 4.6, red)
			_e(im, 24, 21.4, 7.4, 2.0, red.lightened(0.12))
			_k(im, Vector2(21, 24.5), Vector2(23, 26), 0.35, red.darkened(0.4))
			_r(im, 14, 9.6, 20, 3.4, 1.4, red)
			_k(im, Vector2(14, 11.2), Vector2(8.5, 15.5), 1.5, red.darkened(0.2))
		2:  # casque de fer rouillé à pointe, écharpe
			var iron := Color("#6a6258")
			_e(im, 24, 10.0, 11.4, 7.8, iron.darkened(0.3))
			_e(im, 24, 9.4, 10.6, 7.0, iron)
			_e(im, 21.0, 6.8, 5.2, 2.6, iron.lightened(0.3))
			_r(im, 13.0, 12.0, 22, 2.8, 1.0, iron.darkened(0.3))
			_k(im, Vector2(24, 12), Vector2(24, 18.5), 1.3, iron.darkened(0.2))
			_k(im, Vector2(24, 3.5), Vector2(24, 0.6), 1.2, Color("#a8b0ba"))
			_c(im, 28.5, 8.0, 0.9, Color("#8a4a2a"))
			_c(im, 18.5, 9.2, 0.7, Color("#8a4a2a"))
		3:  # peintures de guerre + crête
			_hair(im, 11, hair, hair_d, hair_l, 1, hr, fem)
			var wp := Color("#e8e0d0")
			_k(im, Vector2(15.5, 19.2), Vector2(20.5, 21.5), 1.0, wp)
			_k(im, Vector2(15.0, 21.6), Vector2(19.5, 23.5), 1.0, wp)
			_k(im, Vector2(32.5, 19.2), Vector2(27.5, 21.5), 1.0, Color("#b02a22"))
			_k(im, Vector2(33.0, 21.6), Vector2(28.5, 23.5), 1.0, Color("#b02a22"))
			_k(im, Vector2(24, 11.5), Vector2(24, 14.5), 0.9, Color("#b02a22"))
		4:  # borgne cicatrisé, cheveux en bataille
			_hair(im, style, hair, hair_d, hair_l, 1, hr, fem)
			_c(im, 21.0, 17.2, 2.1, Color("#1a1512"))
			_k(im, Vector2(14, 11.5), Vector2(24, 17.2), 0.5, Color("#1a1512"))
			_k(im, Vector2(31.5, 12.5), Vector2(29.0, 22.5), 0.55, Color("#a04a42"))
			_k(im, Vector2(30.5, 16.0), Vector2(32.5, 15.3), 0.4, Color("#a04a42"))
			_k(im, Vector2(30.2, 19.0), Vector2(32.2, 18.3), 0.4, Color("#a04a42"))
		5:  # capuche + lunettes d'aviateur
			_e(im, 24, 7.6, 11.8, 7.0, Color("#4a463e"))
			_k(im, Vector2(14, 10), Vector2(13.2, 22), 2.0, Color("#4a463e"))
			_k(im, Vector2(34, 10), Vector2(34.8, 22), 2.0, Color("#4a463e"))
			_r(im, 15.0, 13.3, 18, 1.8, 0.6, Color("#2a2622"))
			for ex in [21.0, 28.2]:
				_c(im, ex, 16.4, 3.0, Color("#2a2622"))
				_c(im, ex, 16.4, 2.2, Color("#c8923a"))
				_c(im, ex - 0.7, 15.6, 0.7, Color(1, 1, 1, 0.7))

static func _redraw_eyes(im: Image, look: Dictionary) -> void:
	var ec: Color = look.get("eye_c", Color("#2a1a10"))
	if gender_of(look) == "female":
		for ex in [21.0, 28.2]:
			var out_s: float = -1.0 if ex < 24.0 else 1.0
			_k(im, Vector2(ex + out_s * 1.5, 16.2), Vector2(ex + out_s * 2.8, 15.0), 0.45, Color(0.08, 0.06, 0.05))
	for ex in [21.0, 28.2]:
		_e(im, ex, 16.8, 1.7, 1.2, Color(0.95, 0.94, 0.9))
		_e(im, ex + 0.1, 16.8, 1.0, 1.0, ec)
		_e(im, ex + 0.1, 16.8, 0.55, 0.7, Color(0.1, 0.08, 0.07))
	_k(im, Vector2(18.3, 14.6), Vector2(22.8, 15.6), 0.8, Color(0.12, 0.08, 0.07))
	_k(im, Vector2(29.7, 14.6), Vector2(25.7, 15.6), 0.8, Color(0.12, 0.08, 0.07))
