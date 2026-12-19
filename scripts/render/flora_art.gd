class_name FloraArt
## Dessin procédural de la flore propre aux biomes (pins, palmiers, cactus...) et
## des herbes de sol par biome. Appelé par TexGen.plant ; aucun asset externe.

## Style d'herbe de sol courant (= indice "shader" du biome de la partie).
## 0 = herbe tempérée historique de TexGen.
static var ground_style := 0

const TREE_IDS := ["pine", "spruce", "palm", "acacia", "willow", "cypress", "bamboo", "dead_tree"]

static func draw(def_id: String, _stage: int, variant: int, rng: RandomNumberGenerator, season := 1) -> Image:
	## Image de la plante demandée ou null si l'id n'est pas de ce module.
	var v5 := posmod(variant, 5)
	match def_id:
		"pine": return _pine(v5, rng)
		"spruce": return _spruce(v5, rng)
		"palm": return _palm(v5, rng)
		"acacia": return _acacia(v5, rng)
		"willow": return _willow(v5, rng)
		"cypress": return _cypress(v5, rng)
		"bamboo": return _bamboo(v5, rng)
		"dead_tree": return _dead_tree(v5, rng)
		"cactus": return _cactus(posmod(variant, 3), rng)
		"dry_shrub": return _dry_shrub(posmod(variant, 3), rng)
		"fern": return _fern(posmod(variant, 3), rng)
		"mushroom": return _mushroom(posmod(variant, 3), rng)
		"cotton": return _cotton(_stage, rng)
		_: return FloraArtExt.draw(def_id, variant, rng, season)

# ---------------------------------------------------------------- outils

static func polish(im: Image) -> void:
	## Volume final : liseré de lumière sur les bords haut/gauche des masses opaques
	## et bord d'ombre bas/droite (lumière venant d'en haut à gauche, comme le reste du jeu).
	var w := im.get_width()
	var h := im.get_height()
	var src: Image = im.duplicate()
	for y in h:
		for x in w:
			var c := src.get_pixel(x, y)
			if c.a < 0.9:
				continue
			var lit := _alpha_at(src, x - 1, y - 1) < 0.3 or _alpha_at(src, x, y - 1) < 0.3 \
				or _alpha_at(src, x - 1, y) < 0.3
			var shade := _alpha_at(src, x + 1, y + 1) < 0.3 or _alpha_at(src, x, y + 1) < 0.3 \
				or _alpha_at(src, x + 1, y) < 0.3
			if lit and not shade:
				im.set_pixel(x, y, Color(c.r, c.g, c.b, c.a).lightened(0.14))
			elif shade and not lit:
				im.set_pixel(x, y, Color(c.r, c.g, c.b, c.a).darkened(0.2))

static func _alpha_at(im: Image, x: int, y: int) -> float:
	if x < 0 or y < 0 or x >= im.get_width() or y >= im.get_height():
		return 0.0
	return im.get_pixel(x, y).a

static func _ol(im: Image) -> void:
	polish(im)
	TexGen._aa_outline(im, Color(0.09, 0.08, 0.05, 0.70), 1.1)

static func _leafy(im: Image, blobs: Array, leaf: Color, rng: RandomNumberGenerator,
		dots := 22, spread := Vector2(16.0, 12.0), cy := 24.0) -> void:
	## Houppier multi-couches (ombre, corps, lumière) comme les feuillus de base.
	var deep := leaf.darkened(0.36)
	var d := leaf.darkened(0.22)
	var l := leaf.lightened(0.18)
	var hi := leaf.lightened(0.32)
	for b in blobs:
		TexGen._aa_circle(im, b[0] + 0.8, b[1] + 2.8, b[2], deep)
	for b in blobs:
		TexGen._aa_circle(im, b[0], b[1] + 1.1, b[2] * 0.94, d)
	for b in blobs:
		TexGen._aa_circle(im, b[0] - 0.7, b[1] - 0.3, b[2] * 0.85, leaf)
	for b in blobs:
		if b[1] < cy + 5.0:
			TexGen._aa_circle(im, b[0] - 2.2, b[1] - 2.2, b[2] * 0.62, l)
	for i in dots:
		var fx: float = blobs[0][0] + rng.randf_range(-spread.x, spread.x)
		var fy := cy + rng.randf_range(-spread.y, spread.y * 0.8)
		TexGen._aa_circle(im, fx, fy, rng.randf_range(1.1, 2.1), hi if (fy < cy - 2.0) else d)

static func _tier(im: Image, cx: float, top_y: float, bot_y: float, half_w: float, c: Color) -> void:
	## Étage de conifère : triangle anti-aliasé dont la base retombe en festons.
	for y in range(maxi(0, int(top_y)), mini(im.get_height(), int(bot_y) + 2)):
		var t := clampf((y + 0.5 - top_y) / maxf(1.0, bot_y - top_y), 0.0, 1.0)
		var hw := half_w * t
		var vcov := clampf(bot_y - (y + 0.5) + 0.5, 0.0, 1.0)
		for x in range(maxi(0, int(cx - hw - 2.0)), mini(im.get_width(), int(cx + hw + 3.0))):
			var cov := clampf(hw - absf(x + 0.5 - cx) + 0.5, 0.0, 1.0) * vcov
			if cov > 0.0:
				TexGen._blend_px(im, x, y, Color(c.r, c.g, c.b, c.a * cov))
	for i in 5:
		var fx := cx + half_w * (float(i) / 2.0 - 1.0) * 0.92
		TexGen._aa_circle(im, fx, bot_y - 0.6, half_w * 0.24, c)

static func _trunk(im: Image, base: Vector2, top: Vector2, r0: float, r1: float, c: Color,
		c_l: Color, bend := 0.0) -> void:
	## Tronc légèrement courbé, en segments de capsules.
	var n := 10
	var prev := base
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := base.lerp(top, t) + Vector2(sin(t * PI) * bend, 0.0)
		var r := lerpf(r0, r1, t)
		TexGen._aa_capsule(im, prev, p, r, c)
		TexGen._aa_capsule(im, prev + Vector2(-r * 0.3, 0), p + Vector2(-r * 0.3, 0), r * 0.45, c_l)
		prev = p

# ---------------------------------------------------------------- arbres

static func _spruce(v5: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(68, 88)
	var cx := 34.0 + (v5 - 2) * 0.9
	var bark := Color("#4f3622")
	TexGen._aa_capsule(im, Vector2(34, 79), Vector2(cx, 60), 2.6, bark.darkened(0.2))
	TexGen._aa_capsule(im, Vector2(33.5, 78), Vector2(cx, 60), 1.8, bark)
	var tiers := 5 + (v5 % 3)
	var base_c := Color.from_hsv(0.36 + (v5 - 2) * 0.008, 0.52, 0.34 + (v5 % 2) * 0.03)
	var top_y := 4.0 + (2 - mini(v5, 2)) * 0.8
	var span := 66.0 - top_y
	for i in tiers:
		var t := float(i) / float(tiers - 1)
		var ty := top_y + t * (span - 17.0)
		var by := ty + 17.0 + t * 4.0
		var hw := 5.5 + t * 14.5 + rng.randf_range(-0.6, 0.8)
		var col := base_c.lightened(0.04 * (1.0 - t)).darkened(0.05 * t)
		_tier(im, cx + rng.randf_range(-0.8, 0.8), ty, by, hw, col.darkened(0.30))
		_tier(im, cx - 0.9, ty + 0.4, by - 1.7, hw * 0.93, col)
		_tier(im, cx - hw * 0.28, ty + 1.2, by - 4.2, hw * 0.54, col.lightened(0.20))
		# aiguilles claires éparses
		for k in 3:
			var fx := cx + rng.randf_range(-hw * 0.7, hw * 0.5)
			var fy := ty + (by - ty) * rng.randf_range(0.45, 0.9)
			TexGen._aa_capsule(im, Vector2(fx, fy), Vector2(fx - 1.6, fy + 1.4), 0.5, col.lightened(0.34))
	_ol(im)
	return im

static func _pine(v5: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(68, 88)
	var lean := (v5 - 2) * 2.4
	var cx := 34.0 + lean
	var bark := Color("#8a4f2c")
	var bark_l := Color("#c0763a")
	_trunk(im, Vector2(34, 79), Vector2(cx, 26), 3.4, 2.0, bark.darkened(0.3), bark, lean * 0.4)
	TexGen._aa_capsule(im, Vector2(33, 76), Vector2(cx - 0.8, 40), 0.9, bark_l)
	# racines et écorce
	TexGen._aa_capsule(im, Vector2(29, 79), Vector2(33, 70), 2.0, bark.darkened(0.3))
	TexGen._aa_capsule(im, Vector2(39, 79), Vector2(35, 70), 2.0, bark.darkened(0.3))
	# branches maîtresses
	TexGen._aa_capsule(im, Vector2(cx, 44), Vector2(cx - 14, 34), 1.5, bark.darkened(0.2))
	TexGen._aa_capsule(im, Vector2(cx, 38), Vector2(cx + 14, 28), 1.5, bark.darkened(0.2))
	var leaf := Color.from_hsv(0.40 + (v5 - 2) * 0.01, 0.46, 0.36)
	var clouds := [[cx - 14.0, 36.0, 10.0, 5.5], [cx + 14.0, 28.0, 11.0, 6.0], [cx - 2.0, 20.0, 15.0, 7.5],
		[cx - 10.0, 12.0, 9.0, 5.0], [cx + 8.0, 10.0, 9.5, 5.5]]
	if v5 % 2 == 1:
		clouds = [[cx - 12.0, 38.0, 10.5, 5.5], [cx + 12.0, 31.0, 11.0, 6.0], [cx - 3.0, 22.0, 14.0, 7.0],
			[cx + 4.0, 12.0, 11.0, 6.0]]
	for c in clouds:
		TexGen._aa_ellipse(im, c[0] + 0.8, c[1] + 2.0, c[2], c[3], leaf.darkened(0.38))
	for c in clouds:
		TexGen._aa_ellipse(im, c[0], c[1] + 0.8, c[2] * 0.95, c[3] * 0.92, leaf.darkened(0.18))
	for c in clouds:
		TexGen._aa_ellipse(im, c[0] - 0.8, c[1] - 0.6, c[2] * 0.82, c[3] * 0.75, leaf)
	for c in clouds:
		TexGen._aa_ellipse(im, c[0] - 2.4, c[1] - 1.8, c[2] * 0.5, c[3] * 0.42, leaf.lightened(0.2))
	for i in 26:
		var c: Array = clouds[rng.randi() % clouds.size()]
		var fx: float = c[0] + rng.randf_range(-c[2], c[2]) * 0.8
		var fy: float = c[1] + rng.randf_range(-c[3], c[3]) * 0.6
		TexGen._aa_capsule(im, Vector2(fx, fy), Vector2(fx + 1.8, fy - 1.2), 0.5, leaf.lightened(0.34))
	_ol(im)
	return im

static func _palm(v5: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(68, 88)
	var lean := (v5 - 2) * 3.0
	var top := Vector2(34.0 + lean * 1.5, 26.0)
	var bark := Color("#8a6a42")
	_trunk(im, Vector2(34, 79), top, 3.8, 2.6, bark.darkened(0.3), bark, lean * 1.2)
	# anneaux du tronc
	for i in 9:
		var t := 0.08 + i * 0.1
		var p := Vector2(34, 79).lerp(top, t) + Vector2(sin(t * PI) * lean * 1.2, 0.0)
		TexGen._aa_capsule(im, p + Vector2(-3.0, 0), p + Vector2(2.8, 0.8), 0.55, bark.darkened(0.42))
	var leaf := Color("#3f8a34")
	var fronds := 11
	for i in fronds:
		var a := -PI + PI * (float(i) + 0.5) / float(fronds) + rng.randf_range(-0.08, 0.08)
		var length := rng.randf_range(24.0, 31.0)
		var dir := Vector2(cos(a), sin(a) * 1.15)
		var prev := top
		for k in range(1, 9):
			var t := float(k) / 8.0
			var p := top + dir * length * t + Vector2(0, t * t * length * 0.95)
			var col := leaf.lightened(0.12 * (1.0 - t)) if i % 2 == 0 else leaf.darkened(0.04)
			TexGen._aa_capsule(im, prev, p, 1.5 * (1.0 - t * 0.5), col.darkened(0.25))
			# folioles
			var nrm := Vector2(-dir.y, dir.x).normalized()
			var sz := 7.5 * (1.0 - t * 0.5)
			TexGen._aa_capsule(im, p, p + Vector2(0, sz) + nrm * sz * 0.35, 1.2, col)
			TexGen._aa_capsule(im, p, p + Vector2(0, sz) - nrm * sz * 0.35, 1.2, col.lightened(0.1))
			prev = p
	# noix de coco
	for c in [Vector2(-2.6, 3.5), Vector2(2.4, 4.0), Vector2(0, 5.4)]:
		TexGen._aa_circle(im, top.x + c.x, top.y + c.y, 2.5, Color("#5b3f26"))
		TexGen._aa_circle(im, top.x + c.x - 0.6, top.y + c.y - 0.6, 1.2, Color("#8a6a42"))
	_ol(im)
	return im

static func _acacia(v5: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(68, 88)
	var lean := (v5 - 2) * 2.0
	var cx := 34.0 + lean
	var bark := Color("#6a4b30")
	TexGen._aa_capsule(im, Vector2(34, 79), Vector2(cx - 1.0, 54), 3.0, bark.darkened(0.3))
	TexGen._aa_capsule(im, Vector2(34, 78), Vector2(cx - 1.0, 54), 2.2, bark)
	var fork := Vector2(cx - 1.0, 54.0)
	for tip in [Vector2(cx - 20, 33), Vector2(cx + 1, 29), Vector2(cx + 21, 35)]:
		var mid: Vector2 = fork.lerp(tip, 0.5) + Vector2(0, 3)
		TexGen._aa_capsule(im, fork, mid, 2.0, bark.darkened(0.25))
		TexGen._aa_capsule(im, mid, tip, 1.5, bark.darkened(0.25))
	var leaf := Color("#7e9a36") if v5 % 2 == 0 else Color("#6f9136")
	var pads := [[cx - 19.0, 33.0, 15.0, 6.0], [cx + 20.0, 36.0, 14.0, 5.5], [cx, 28.0, 21.0, 8.0],
		[cx - 8.0, 20.0, 12.0, 5.0], [cx + 10.0, 21.0, 12.0, 5.0]]
	if v5 >= 3:
		pads = [[cx - 17.0, 35.0, 14.0, 6.0], [cx + 18.0, 33.0, 15.0, 6.0], [cx - 1.0, 27.0, 22.0, 8.5],
			[cx + 4.0, 18.0, 13.0, 5.0]]
	for c in pads:
		TexGen._aa_ellipse(im, c[0] + 0.6, c[1] + 2.4, c[2], c[3], leaf.darkened(0.42))
	for c in pads:
		TexGen._aa_ellipse(im, c[0], c[1] + 1.0, c[2] * 0.96, c[3] * 0.9, leaf.darkened(0.2))
	for c in pads:
		TexGen._aa_ellipse(im, c[0] - 0.4, c[1] - 0.8, c[2] * 0.88, c[3] * 0.7, leaf)
	for c in pads:
		TexGen._aa_ellipse(im, c[0] - 2.0, c[1] - 2.0, c[2] * 0.55, c[3] * 0.38, leaf.lightened(0.2))
	for i in 30:
		var c: Array = pads[rng.randi() % pads.size()]
		var fx: float = c[0] + rng.randf_range(-c[2], c[2]) * 0.85
		var fy: float = c[1] + rng.randf_range(-c[3], c[3]) * 0.55
		TexGen._aa_circle(im, fx, fy, rng.randf_range(0.8, 1.6), leaf.lightened(0.3) if fy < c[1] else leaf.darkened(0.25))
	_ol(im)
	return im

static func _willow(v5: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(68, 88)
	var lean := (v5 - 2) * 1.8
	var cx := 34.0 + lean
	var bark := Color("#4f3e2c")
	TexGen._aa_capsule(im, Vector2(28, 79), Vector2(33, 64), 3.2, bark.darkened(0.25))
	TexGen._aa_capsule(im, Vector2(40, 79), Vector2(35, 64), 3.0, bark.darkened(0.25))
	_trunk(im, Vector2(34, 79), Vector2(cx, 34), 5.0, 3.6, bark.darkened(0.25), bark, lean)
	var leaf := Color("#6f9a3c")
	var blobs := [[cx - 13.0, 30.0, 12.0], [cx + 13.0, 29.0, 12.0], [cx, 22.0, 15.0],
		[cx - 6.0, 14.0, 11.0], [cx + 7.0, 15.0, 11.0]]
	_leafy(im, blobs, leaf, rng, 12)
	# longues branches pendantes
	for i in 30:
		var sx := cx + rng.randf_range(-24.0, 24.0)
		var edge := absf(sx - cx) / 24.0
		var sy := 26.0 + edge * 9.0 + rng.randf_range(-3.0, 4.0)
		var ln := rng.randf_range(15.0, 31.0) * (1.0 - edge * 0.3)
		var sway := rng.randf_range(-2.5, 2.5)
		var col := leaf.lightened(rng.randf_range(0.0, 0.26)).darkened(rng.randf_range(0.0, 0.1))
		var prev := Vector2(sx, sy)
		for k in range(1, 6):
			var t := float(k) / 5.0
			var p := Vector2(sx + sway * t * t + (sx - cx) * 0.08 * t, sy + ln * t)
			TexGen._aa_capsule(im, prev, p, 0.95 * (1.0 - t * 0.35), col)
			prev = p
	_ol(im)
	return im

static func _cypress(v5: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(68, 88)
	var cx := 34.0 + (v5 - 2) * 1.0
	var bark := Color("#5a4636")
	# base évasée et « genoux » du cyprès chauve
	TexGen._aa_capsule(im, Vector2(25, 80), Vector2(31, 62), 2.6, bark.darkened(0.2))
	TexGen._aa_capsule(im, Vector2(43, 80), Vector2(37, 62), 2.6, bark.darkened(0.2))
	for kx in [18.0, 22.0, 46.0, 51.0]:
		TexGen._aa_capsule(im, Vector2(kx, 82), Vector2(kx + (1.0 if kx < 34.0 else -1.0), 77.0), 1.7, bark.darkened(0.1))
	_trunk(im, Vector2(34, 80), Vector2(cx, 30), 4.6, 2.4, bark.darkened(0.25), bark, 0.0)
	var leaf := Color("#6e8138") if v5 % 2 == 0 else Color("#5f7c3a")
	# canopée conique et plumeuse
	var blobs := []
	var rows := 6
	for r in rows:
		var t := float(r) / float(rows - 1)
		var y := 10.0 + t * 46.0
		var w := 4.0 + t * 15.0
		blobs.append([cx - w * 0.5 + rng.randf_range(-1.5, 1.5), y, 6.0 + t * 5.0])
		blobs.append([cx + w * 0.5 + rng.randf_range(-1.5, 1.5), y + 1.0, 6.0 + t * 5.0])
		if t > 0.2:
			blobs.append([cx + rng.randf_range(-1.0, 1.0), y - 2.0, 6.0 + t * 4.5])
	_leafy(im, blobs, leaf, rng, 20, Vector2(14.0, 22.0), 30.0)
	# mousse espagnole pendante
	for i in 14:
		var b: Array = blobs[rng.randi() % blobs.size()]
		var sx: float = b[0] + rng.randf_range(-5.0, 5.0)
		var sy: float = b[1] + 4.0
		var ln := rng.randf_range(6.0, 14.0)
		TexGen._aa_capsule(im, Vector2(sx, sy), Vector2(sx + rng.randf_range(-1.0, 1.0), sy + ln), 0.8,
			Color(0.66, 0.70, 0.56, 0.8))
	_ol(im)
	return im

static func _bamboo(v5: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(68, 88)
	var xs := [-11.0, -3.0, 6.0, 13.0, 1.0]
	var hs := [58.0, 70.0, 62.0, 52.0, 44.0]
	var n := 3 + (v5 % 3)
	var stem := Color("#7ba03c") if v5 % 2 == 0 else Color("#8aa842")
	var order := [0, 3, 4, 2, 1]
	for oi in n + 0:
		var i: int = order[oi]
		var x: float = 34.0 + xs[i]
		var top_y: float = 79.0 - hs[i]
		var lean_x: float = (xs[i] * 0.08) + rng.randf_range(-1.0, 1.0)
		var seg := 11.0
		var y := 79.0
		var prev := Vector2(x, y)
		while y > top_y:
			var ny := maxf(top_y, y - seg)
			var p := Vector2(x + lean_x * (79.0 - ny) / 20.0, ny)
			TexGen._aa_capsule(im, prev, p, 2.4, stem.darkened(0.3))
			TexGen._aa_capsule(im, prev + Vector2(-0.4, 0), p + Vector2(-0.4, 0), 1.6, stem.lightened(0.05))
			TexGen._aa_capsule(im, p + Vector2(-2.6, 0), p + Vector2(2.6, 0.2), 0.7, stem.darkened(0.45))
			# branchettes feuillues aux nœuds supérieurs
			if ny < 79.0 - 24.0 and rng.randf() < 0.8:
				_bamboo_leaves(im, p, rng, stem)
			prev = p
			y = ny
		_bamboo_leaves(im, prev, rng, stem)
	_ol(im)
	return im

static func _bamboo_leaves(im: Image, p: Vector2, rng: RandomNumberGenerator, _stem: Color) -> void:
	var lc := Color("#4f9a38")
	for k in 4:
		var a := rng.randf_range(-2.8, -0.35)
		var ln := rng.randf_range(7.0, 11.0)
		var tip := p + Vector2(cos(a) * ln, sin(a) * ln * 0.8 + 2.0)
		TexGen._aa_capsule(im, p, tip, 1.15, lc.lightened(rng.randf_range(-0.05, 0.22)) if k % 2 == 0 else lc.darkened(0.12))

static func _dead_tree(v5: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(68, 88)
	var bark := Color("#6b5d4e") if v5 % 2 == 0 else Color("#7a6a58")
	var lean := (v5 - 2) * 2.2
	TexGen._aa_capsule(im, Vector2(28, 79), Vector2(32, 68), 2.2, bark.darkened(0.3))
	TexGen._aa_capsule(im, Vector2(40, 79), Vector2(36, 68), 2.2, bark.darkened(0.3))
	_trunk(im, Vector2(34, 79), Vector2(34 + lean, 40), 4.2, 2.4, bark.darkened(0.3), bark, lean * 0.6)
	_dead_branch(im, Vector2(34 + lean, 42), -PI / 2 - 0.5 - rng.randf_range(0.0, 0.3), 22.0, 2.2, 3, rng, bark)
	_dead_branch(im, Vector2(34 + lean, 44), -PI / 2 + 0.55 + rng.randf_range(0.0, 0.3), 20.0, 2.0, 3, rng, bark)
	_dead_branch(im, Vector2(33 + lean, 54), -PI / 2 - 1.1, 14.0, 1.5, 2, rng, bark)
	if v5 % 2 == 1:
		_dead_branch(im, Vector2(35 + lean, 36), -PI / 2 + 0.1, 16.0, 1.6, 2, rng, bark)
	# quelques écorces claires
	TexGen._aa_capsule(im, Vector2(33, 74), Vector2(33.5 + lean * 0.3, 50), 0.8, bark.lightened(0.22))
	_ol(im)
	return im

static func _dead_branch(im: Image, p: Vector2, ang: float, ln: float, r: float, depth: int,
		rng: RandomNumberGenerator, bark: Color) -> void:
	var tip := p + Vector2(cos(ang), sin(ang)) * ln
	TexGen._aa_capsule(im, p, tip, r, bark.darkened(0.25))
	TexGen._aa_capsule(im, p + Vector2(-0.3, 0), tip + Vector2(-0.3, 0), r * 0.5, bark.lightened(0.1))
	if depth <= 0:
		return
	_dead_branch(im, p.lerp(tip, 0.55), ang - rng.randf_range(0.5, 0.9), ln * 0.62, r * 0.7, depth - 1, rng, bark)
	_dead_branch(im, tip, ang + rng.randf_range(0.35, 0.8), ln * 0.55, r * 0.65, depth - 1, rng, bark)

# ---------------------------------------------------------------- buissons et sauvages

static func _cactus(v3: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(48, 44)
	var g := Color("#4f8a47")
	var gd := g.darkened(0.38)
	var gl := g.lightened(0.18)
	match v3:
		0:  # cactus colonne à bras
			TexGen._aa_capsule(im, Vector2(24, 40), Vector2(24, 10), 5.4, gd)
			TexGen._aa_capsule(im, Vector2(15, 28), Vector2(15, 15), 3.6, gd)
			TexGen._aa_capsule(im, Vector2(15, 28), Vector2(24, 28), 3.2, gd)
			TexGen._aa_capsule(im, Vector2(33, 24), Vector2(33, 13), 3.6, gd)
			TexGen._aa_capsule(im, Vector2(33, 24), Vector2(24, 24), 3.2, gd)
			TexGen._aa_capsule(im, Vector2(24, 40), Vector2(24, 10), 4.3, g)
			TexGen._aa_capsule(im, Vector2(15, 28), Vector2(15, 15), 2.7, g)
			TexGen._aa_capsule(im, Vector2(33, 24), Vector2(33, 13), 2.7, g)
			TexGen._aa_capsule(im, Vector2(22.6, 38), Vector2(22.6, 12), 1.1, gl)
			for rx in [22.0, 26.0]:
				TexGen._aa_capsule(im, Vector2(rx, 38), Vector2(rx, 12), 0.4, gd)
			TexGen._aa_circle(im, 24, 8.5, 2.0, Color("#e86a8c"))
			TexGen._aa_circle(im, 33, 12.0, 1.5, Color("#f0c24a"))
		1:  # raquettes (figuier de Barbarie)
			var pads := [[24.0, 30.0, 9.5, 8.0], [14.0, 19.0, 7.0, 6.0], [32.0, 17.0, 7.5, 6.5], [22.0, 11.0, 6.0, 5.0]]
			for p in pads:
				TexGen._aa_ellipse(im, p[0], p[1] + 0.8, p[2], p[3], gd)
			for p in pads:
				TexGen._aa_ellipse(im, p[0] - 0.4, p[1] - 0.2, p[2] * 0.88, p[3] * 0.86, g)
			for p in pads:
				TexGen._aa_ellipse(im, p[0] - 2.0, p[1] - 1.8, p[2] * 0.5, p[3] * 0.4, gl)
				for k in 4:
					TexGen._aa_circle(im, p[0] + rng.randf_range(-p[2], p[2]) * 0.6,
						p[1] + rng.randf_range(-p[3], p[3]) * 0.6, 0.55, Color("#efe6b0"))
			for f in [Vector2(14, 13), Vector2(32, 11), Vector2(22, 6)]:
				TexGen._aa_circle(im, f.x, f.y, 2.0, Color("#b4283c"))
				TexGen._aa_circle(im, f.x - 0.5, f.y - 0.5, 1.0, Color("#e04058"))
		_:  # cactus tonneau
			TexGen._aa_ellipse(im, 24, 31, 13.0, 11.0, gd)
			TexGen._aa_ellipse(im, 23.6, 30, 12.0, 10.0, g)
			for rx in [-8.0, -4.0, 0.0, 4.0, 8.0]:
				TexGen._aa_capsule(im, Vector2(24 + rx * 0.7, 40), Vector2(24 + rx * 0.5, 22), 0.5, gd)
			TexGen._aa_ellipse(im, 20, 26, 5.0, 4.0, gl)
			for k in 8:
				TexGen._aa_circle(im, 24 + rng.randf_range(-10, 10), 31 + rng.randf_range(-8, 6), 0.55, Color("#efe6b0"))
			TexGen._aa_circle(im, 24, 21, 3.4, Color("#e0c23a"))
			TexGen._aa_circle(im, 24, 20.5, 1.7, Color("#e86a8c"))
	_ol(im)
	return im

static func _dry_shrub(v3: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(48, 40)
	var wood := Color("#7d6540") if v3 != 1 else Color("#6a5a46")
	var leaf := Color("#9a9348") if v3 != 2 else Color("#8c8a50")
	var twigs := 12 + v3 * 2
	for i in twigs:
		var a := -PI * 0.5 + rng.randf_range(-1.15, 1.15)
		var ln := rng.randf_range(10.0, 19.0)
		var base := Vector2(24 + rng.randf_range(-3.0, 3.0), 34.0)
		var mid := base + Vector2(cos(a), sin(a)) * ln * 0.55
		var tip := base + Vector2(cos(a + rng.randf_range(-0.4, 0.4)), sin(a)) * ln
		TexGen._aa_capsule(im, base, mid, 1.2, wood.darkened(0.3))
		TexGen._aa_capsule(im, mid, tip, 0.8, wood)
		# rameau secondaire
		var br := mid + Vector2(cos(a + 0.8), sin(a + 0.8) * 0.6) * ln * 0.35
		TexGen._aa_capsule(im, mid, br, 0.6, wood)
		for p in [tip, br]:
			if rng.randf() < 0.75:
				TexGen._aa_circle(im, p.x, p.y, rng.randf_range(1.6, 2.6), leaf.lightened(rng.randf_range(-0.1, 0.2)))
	TexGen._aa_ellipse(im, 24, 35, 9.0, 2.0, Color(0.15, 0.10, 0.05, 0.25))
	_ol(im)
	return im

static func _fern(v3: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(48, 44)
	var base := Color("#3f8a3a") if v3 != 2 else Color("#4a8f36")
	var hi := base.lightened(0.28)
	var fronds := 7
	for i in fronds:
		var a := -PI + PI * (float(i) + 0.5) / float(fronds)
		var length := rng.randf_range(19.0, 25.0)
		var dir := Vector2(cos(a), sin(a) * 1.0)
		var prev := Vector2(24, 38)
		for k in range(1, 8):
			var t := float(k) / 7.0
			var p := Vector2(24, 38) + dir * length * t + Vector2(0, t * t * length * 0.55)
			TexGen._aa_capsule(im, prev, p, 0.7, base.darkened(0.3))
			var nrm := Vector2(-(p - prev).y, (p - prev).x).normalized()
			var lf := 7.0 * sin(t * PI * 0.85 + 0.25) + 1.0
			var c := hi if (i + k) % 3 == 0 else base
			TexGen._aa_capsule(im, p, p + nrm * lf + Vector2(0, 0.8), 0.85, c)
			TexGen._aa_capsule(im, p, p - nrm * lf + Vector2(0, 0.8), 0.85, c)
			prev = p
	_ol(im)
	return im

static func _mushroom(v3: int, _rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(40, 32)
	var cap_c := [Color("#c8402e"), Color("#a8764a"), Color("#d8962e")][v3] as Color
	var spots: Array = [Vector3(13, 24, 1.0), Vector3(26, 22, 0.82), Vector3(20, 27, 0.6)]
	for s in spots:
		var sc: float = s.z
		var x: float = s.x
		var y: float = s.y
		TexGen._aa_rrect(im, x - 1.7 * sc, y - 6.0 * sc, 3.4 * sc, 8.0 * sc, 1.4, Color("#e8dcc0"))
		TexGen._aa_rrect(im, x - 0.4 * sc, y - 6.0 * sc, 1.6 * sc, 8.0 * sc, 0.8, Color("#c8bb9c"))
		TexGen._aa_ellipse(im, x, y - 6.4 * sc, 6.8 * sc, 4.6 * sc, cap_c.darkened(0.3))
		TexGen._aa_ellipse(im, x - 0.3, y - 6.9 * sc, 6.4 * sc, 4.1 * sc, cap_c)
		TexGen._aa_ellipse(im, x - 2.0 * sc, y - 8.6 * sc, 3.0 * sc, 1.7 * sc, cap_c.lightened(0.28))
		if v3 == 0:
			for d in [Vector2(-2.5, -7.5), Vector2(2.2, -8.4), Vector2(3.4, -6.0), Vector2(-0.4, -5.7)]:
				TexGen._aa_circle(im, x + d.x * sc, y + d.y * sc, 0.9 * sc, Color("#f6efe0"))
	_ol(im)
	return im

static func _cotton(stage: int, rng: RandomNumberGenerator) -> Image:
	## Culture de coton : tiges feuillues, capsules blanches à maturité.
	var im := TexGen._img(44, 48)
	var g := Color("#4f8a3a").lerp(Color("#6f9a3a"), float(stage) / 4.0)
	var n := 4 + stage
	var h := 6.0 + stage * 6.5
	for i in n:
		var x := 8.0 + 28.0 * float(i) / float(maxi(1, n - 1))
		var top := Vector2(x + rng.randf_range(-2.0, 2.0), 43.0 - h * rng.randf_range(0.75, 1.0))
		TexGen._aa_capsule(im, Vector2(x, 44), top, 1.0, g.darkened(0.25))
		if stage >= 1:
			var mid := Vector2(x, 44).lerp(top, 0.5)
			TexGen._aa_ellipse(im, mid.x - 3.5, mid.y, 3.6, 2.0, g)
			TexGen._aa_ellipse(im, mid.x + 3.5, mid.y - 2.0, 3.6, 2.0, g.lightened(0.12))
		if stage >= 3:
			for d in [Vector2(0, 0), Vector2(-2.6, 3.4)]:
				var q: Vector2 = top + d
				TexGen._aa_circle(im, q.x, q.y, 2.9, Color("#cfd6c6"))
				TexGen._aa_circle(im, q.x - 0.6, q.y - 0.6, 2.2, Color("#f6f6ef"))
	if stage > 0:
		_ol(im)
	return im

# ---------------------------------------------------------------- herbes de sol par biome

static func grass(style: int, variant: int, rng: RandomNumberGenerator) -> Image:
	## Touffe de sol propre au biome (style = indice shader du biome, 1..8).
	var im := TexGen._img(36, 36)
	var col := Color("#5c7a34")
	var count := 8
	var h0 := 7.0
	var h1 := 15.0
	var lean_max := 4.5
	var w := 0.7
	match style:
		1:  # désert : touffes jaunies clairsemées
			col = Color("#b8a45e"); count = 5; h0 = 5.0; h1 = 10.0; lean_max = 5.5
		2:  # brousse : herbe sèche
			col = Color("#a39a4c"); count = 7; h0 = 7.0; h1 = 13.0; lean_max = 5.0
		3:  # jungle : feuilles larges et lustrées
			col = Color("#2e7b2a"); count = 9; h0 = 9.0; h1 = 17.0; lean_max = 6.0; w = 1.0
		4:  # toundra : touffes rases et grises
			col = Color("#7e8c5a"); count = 7; h0 = 4.0; h1 = 8.0; lean_max = 3.5
		5:  # taïga : herbe sombre
			col = Color("#40693a"); count = 8; h0 = 6.0; h1 = 12.0; lean_max = 4.0
		6:  # marécage : roseaux
			col = Color("#6c8a3a"); count = 6; h0 = 12.0; h1 = 21.0; lean_max = 2.8; w = 0.8
		7:  # savane : hautes herbes dorées
			col = Color("#c6aa50"); count = 11; h0 = 10.0; h1 = 20.0; lean_max = 5.5; w = 0.6
		8:  # glacier : herbes givrées
			col = Color("#a9bdbf"); count = 5; h0 = 4.0; h1 = 8.0; lean_max = 3.5
	var rocks := (style == 1 or style == 2 or style == 8) and variant % 5 == 2
	if rocks:
		count = maxi(2, count - 3)
	var span := 22.0
	for i in count:
		var bx := 18.0 - span * 0.5 + float(i) / float(maxi(1, count - 1)) * span + rng.randf_range(-1.2, 1.2)
		var gh := rng.randf_range(h0, h1)
		var lean := rng.randf_range(-lean_max, lean_max)
		var c := col.lightened(rng.randf_range(-0.08, 0.1))
		TexGen._aa_capsule(im, Vector2(bx, 31), Vector2(bx + lean, 31 - gh), w + 0.05, c.darkened(0.14))
		TexGen._aa_capsule(im, Vector2(bx, 29), Vector2(bx + lean * 0.9, 31 - gh), w - 0.15, c.lightened(0.16))
		if style == 6 and i % 3 == 0 and variant % 2 == 0:   # quenouilles
			TexGen._aa_capsule(im, Vector2(bx + lean * 0.92, 31 - gh + 0.5), Vector2(bx + lean, 31 - gh - 3.5), 1.5, Color("#6b4a2c"))
		elif style == 7 and i % 2 == 0:   # épis de graines
			TexGen._aa_circle(im, bx + lean, 31 - gh, 0.9, Color("#f0dfa0"))
	if rocks:
		var rc := Color("#8a8070") if style != 8 else Color("#a9b8c6")
		TexGen._aa_ellipse(im, 15, 30, 6.0, 3.8, rc.darkened(0.3))
		TexGen._aa_ellipse(im, 14.6, 29.2, 5.4, 3.2, rc)
		TexGen._aa_ellipse(im, 13.0, 28.0, 2.6, 1.4, rc.lightened(0.28))
		TexGen._aa_ellipse(im, 24, 31, 3.4, 2.2, rc.darkened(0.2))
		TexGen._aa_ellipse(im, 23.6, 30.4, 3.0, 1.8, rc.lightened(0.05))
	elif variant % 5 == 3:
		var fc := Color("#f0ead4") if style != 7 else Color("#e8a23a")
		if style == 3: fc = Color("#e0508a")
		if style == 5 or style == 4: fc = Color("#c8402e")   # airelles / baies
		for i in 3:
			var fx := rng.randf_range(9, 27)
			var fy := rng.randf_range(18, 26)
			TexGen._aa_circle(im, fx, fy, 1.9 if style < 4 or style > 5 else 1.5, fc)
			TexGen._aa_circle(im, fx, fy, 0.8, Color("#e0b83a") if style < 4 or style > 5 else fc.lightened(0.3))
	elif variant % 5 == 4 and style != 1 and style != 8:
		var fx := rng.randf_range(11, 25)
		var fy := rng.randf_range(16, 24)
		TexGen._aa_circle(im, fx, fy, 1.8, Color("#c6a8e8"))
		TexGen._aa_circle(im, fx, fy, 0.7, Color("#f4e89a"))
	return im
