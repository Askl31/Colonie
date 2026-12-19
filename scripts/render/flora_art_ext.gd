class_name FloraArtExt
## Flore supplémentaire (érable, hêtre, mélèze, sapin enneigé, baobab, palétuvier,
## kapokier, arbre de Josué, arbuste fleuri, saguaro, fleurs sauvages, hautes herbes,
## roseaux, lichens). Dessin procédural pixel-art, lumière venant d'en haut à gauche.
## Appelé par FloraArt.draw ; toutes les images sont mises en cache par TexGen.plant.

const TREE_IDS := ["maple", "beech", "larch", "snow_fir", "baobab", "mangrove", "kapok", "joshua"]

## Essences caduques : leur sprite dépend de la saison (0 printemps, 1 été, 2 automne,
## 3 hiver). Les autres plantes ignorent la saison (même texture toute l'année).
const DECIDUOUS := ["oak", "birch", "maple", "beech", "larch"]

## Biome à hiver froid : les branches nues portent un peu de neige (fixé par WorldView).
static var cold_winter := false

static func draw(def_id: String, variant: int, rng: RandomNumberGenerator, season := 1) -> Image:
	var v5 := posmod(variant, 5)
	match def_id:
		"maple": return _maple(v5, rng, season)
		"beech": return _beech(v5, rng, season)
		"larch": return _larch(v5, rng, season)
		"snow_fir": return _snow_fir(v5, rng)
		"baobab": return _baobab(v5, rng)
		"mangrove": return _mangrove(v5, rng)
		"kapok": return _kapok(v5, rng)
		"joshua": return _joshua(v5, rng)
		"flower_shrub": return _flower_shrub(posmod(variant, 3), rng)
		"saguaro": return _saguaro(posmod(variant, 3), rng)
		"wildflowers": return _wildflowers(v5, rng)
		"tall_grass": return _tall_grass(v5, rng)
		"reeds": return _reeds(v5, rng)
		"lichen": return _lichen(v5, rng)
	return null

# ---------------------------------------------------------------- outils

static func _bark_marks(im: Image, base: Vector2, top: Vector2, r: float, col: Color,
		n: int, rng: RandomNumberGenerator) -> void:
	## Stries d'écorce : petits traits sombres et éclats clairs le long du tronc.
	for i in n:
		var t := rng.randf_range(0.05, 0.95)
		var p := base.lerp(top, t)
		var ox := rng.randf_range(-r * 0.7, r * 0.5) * (1.0 - t * 0.4)
		var ln := rng.randf_range(2.0, 5.0)
		TexGen._aa_capsule(im, p + Vector2(ox, 0), p + Vector2(ox + rng.randf_range(-0.4, 0.4), -ln),
			0.45, col.darkened(0.35))
		if i % 3 == 0:
			TexGen._aa_capsule(im, p + Vector2(ox - 1.0, 0), p + Vector2(ox - 1.0, -ln * 0.7), 0.35, col.lightened(0.25))

static func _moss(im: Image, cx: float, y: float, w: float, rng: RandomNumberGenerator) -> void:
	## Mousse au pied d'un tronc.
	var m := Color("#5e8a38")
	for i in 7:
		var x := cx + rng.randf_range(-w, w)
		TexGen._aa_ellipse(im, x, y + rng.randf_range(-3.0, 1.0), rng.randf_range(1.6, 3.0), rng.randf_range(1.0, 1.8),
			m.darkened(rng.randf_range(0.0, 0.25)))
	TexGen._aa_ellipse(im, cx - w * 0.4, y - 1.0, 2.0, 1.0, m.lightened(0.3))

static func _roots(im: Image, cx: float, y: float, w: float, bark: Color) -> void:
	TexGen._aa_capsule(im, Vector2(cx - w, y + 1.0), Vector2(cx - w * 0.3, y - 9.0), 2.4, bark.darkened(0.3))
	TexGen._aa_capsule(im, Vector2(cx + w, y + 1.0), Vector2(cx + w * 0.3, y - 9.0), 2.2, bark.darkened(0.35))

static func _crown(im: Image, blobs: Array, leaf: Color, rng: RandomNumberGenerator,
		leaf_dark := 0.38, glints := 30) -> void:
	## Houppier en grappes : sous-feuillage sombre, volumes, reflets haut-gauche, feuilles isolées.
	var deep := leaf.darkened(leaf_dark)
	var dark := leaf.darkened(0.22)
	var lite := leaf.lightened(0.17)
	var hi := leaf.lightened(0.34)
	for b in blobs:
		TexGen._aa_circle(im, b[0] + 1.0, b[1] + 3.0, b[2], deep)
	for b in blobs:
		TexGen._aa_circle(im, b[0] + 0.2, b[1] + 1.2, b[2] * 0.95, dark)
	for b in blobs:
		TexGen._aa_circle(im, b[0] - 0.7, b[1] - 0.3, b[2] * 0.86, leaf)
	for b in blobs:
		TexGen._aa_circle(im, b[0] - 2.3, b[1] - 2.4, b[2] * 0.56, lite)
	for b in blobs:
		if rng.randf() < 0.7:
			TexGen._aa_circle(im, b[0] - 3.6, b[1] - 3.8, b[2] * 0.26, hi)
	# grappes : petits amas sombres sous chaque blob, éclats clairs au-dessus
	for i in glints:
		var b: Array = blobs[rng.randi() % blobs.size()]
		var a := rng.randf_range(0.0, TAU)
		var rr: float = float(b[2]) * rng.randf_range(0.2, 0.8)
		var fx: float = float(b[0]) + cos(a) * rr
		var fy: float = float(b[1]) + sin(a) * rr * 0.8
		var upper := sin(a) < -0.1 and cos(a) < 0.5
		TexGen._aa_circle(im, fx, fy, rng.randf_range(0.9, 1.7), hi if upper else dark)

static func _hang(im: Image, x: float, y: float, ln: float, col: Color, r := 0.6) -> void:
	TexGen._aa_capsule(im, Vector2(x, y), Vector2(x + 0.4, y + ln), r, col)

# ---------------------------------------------------------------- saisons

static func leaf_color(def_id: String, v5: int, season: int) -> Color:
	## Teinte du feuillage d'une essence caduque selon la saison (0..2 ; l'hiver est nu).
	var tbl := {
		"oak": [Color("#6ea23a"), Color("#3d6d29"),
			[Color("#b5601f"), Color("#a8501c"), Color("#c27a28"), Color("#9a4a1c"), Color("#b86a22")]],
		"birch": [Color("#90c45a"), Color("#669842"),
			[Color("#e2c431"), Color("#d8b028"), Color("#e8cf46"), Color("#d0a020"), Color("#dcb830")]],
		"maple": [Color("#7cb441"), Color("#3f8a30"),
			[Color("#c23a22"), Color("#d8731e"), Color("#e0b02a"), Color("#c8601e"), Color("#a82a2a")]],
		"beech": [Color("#6eaa40"), Color("#2f6a30"),
			[Color("#9a5a28"), Color("#7a4a26"), Color("#a8662a"), Color("#84481f"), Color("#b07a30")]],
		"larch": [Color("#a8ca66"), Color("#6f9a3e"),
			[Color("#d9a830"), Color("#cf9a2c"), Color("#e0b43c"), Color("#c8902a"), Color("#d6a238")]],
	}
	var e: Array = tbl[def_id]
	if season >= 2:
		var autumn: Array = e[2]
		return autumn[posmod(v5, 5)]
	var c: Color = e[clampi(season, 0, 1)]
	# petites variations de teinte d'une variante à l'autre (jamais de brun hors automne)
	return Color.from_hsv(clampf(c.h + (v5 - 2) * 0.006, 0.0, 1.0), c.s, clampf(c.v + (0.02 if v5 % 2 == 1 else -0.015), 0.0, 1.0))

static func _fallen(im: Image, col: Color, n: int, rng: RandomNumberGenerator) -> void:
	## Feuilles (ou aiguilles) tombées au pied de l'arbre.
	for i in n:
		var lx := 34.0 + rng.randf_range(-16.0, 16.0)
		TexGen._aa_ellipse(im, lx, 80.0 + rng.randf_range(-1.5, 3.0), 1.6, 0.9,
			col.lightened(rng.randf_range(-0.1, 0.25)))

static func _buds(im: Image, blobs: Array, rng: RandomNumberGenerator, red := false) -> void:
	## Printemps : bourgeons clairs (et quelques fleurs rouges pour l'érable) sur le houppier.
	for i in 16:
		var b: Array = blobs[rng.randi() % blobs.size()]
		var a := rng.randf_range(0.0, TAU)
		var rr: float = float(b[2]) * rng.randf_range(0.2, 0.9)
		var col := Color("#e4f0a0") if (not red or i % 3 != 0) else Color("#d85a48")
		TexGen._aa_circle(im, float(b[0]) + cos(a) * rr, float(b[1]) + sin(a) * rr * 0.8, rng.randf_range(0.7, 1.2), col)

static func _twig(im: Image, p: Vector2, ang: float, ln: float, r: float, depth: int,
		rng: RandomNumberGenerator, col: Color, snow: bool) -> void:
	## Rameau nu, ramifié récursivement ; un liseré de neige couvre les rameaux presque horizontaux.
	var tip := p + Vector2(cos(ang), sin(ang)) * ln
	TexGen._aa_capsule(im, p, tip, maxf(r, 0.5), col)
	if snow and r < 1.5 and absf(sin(ang)) < 0.8:
		TexGen._aa_capsule(im, p + Vector2(0.0, -maxf(r, 0.5) * 0.9), tip + Vector2(0.0, -maxf(r, 0.5) * 0.9),
			0.55, Color(0.95, 0.97, 1.0, 0.95))
	if depth <= 0:
		return
	_twig(im, p.lerp(tip, 0.55), ang - rng.randf_range(0.45, 0.85), ln * 0.66, r * 0.72, depth - 1, rng, col, snow)
	_twig(im, tip, ang + rng.randf_range(-0.15, 0.55), ln * 0.6, r * 0.7, depth - 1, rng, col, snow)
	if depth >= 3:
		_twig(im, p.lerp(tip, 0.8), ang + rng.randf_range(0.5, 0.9), ln * 0.5, r * 0.65, depth - 2, rng, col, snow)

static func bare_crown(im: Image, blobs: Array, cx: float, bark: Color, rng: RandomNumberGenerator) -> void:
	## Hiver : couronne nue, un réseau de branches qui reprend la silhouette des grappes de feuillage.
	var snow := cold_winter
	var col := bark.darkened(0.2)
	for b in blobs:
		var from := Vector2(cx + (float(b[0]) - cx) * 0.12, minf(float(b[1]) + 15.0, 50.0))
		var to := Vector2(float(b[0]), float(b[1]) - float(b[2]) * 0.1)
		TexGen._aa_capsule(im, from, to, 1.5, col.darkened(0.15))
		TexGen._aa_capsule(im, from + Vector2(-0.4, 0.0), to + Vector2(-0.4, 0.0), 0.6, bark.lightened(0.1))
		_twig(im, to, (to - from).angle(), float(b[2]) * 0.62, 1.15, 3, rng, col, snow)
	if snow:   # neige posée sur la fourche principale
		TexGen._aa_ellipse(im, cx, 36.0, 3.0, 1.1, Color(0.95, 0.97, 1.0, 0.95))

# ---------------------------------------------------------------- arbres

static func _maple(v5: int, rng: RandomNumberGenerator, season := 1) -> Image:
	## Érable : vert tendre au printemps, vert franc l'été, rouge / orange / jaune à
	## l'automne (selon la variante), branches nues l'hiver.
	var im := TexGen._img(68, 88)
	var lean := (v5 - 2) * 1.6
	var cx := 34.0 + lean
	var bark := Color("#6a5848")
	var leaf := leaf_color("maple", v5, season)
	if season == 2:
		_fallen(im, leaf, 10, rng)
	_roots(im, 34.0, 79.0, 5.0, bark)
	FloraArt._trunk(im, Vector2(34, 79), Vector2(cx, 38), 4.4, 3.0, bark.darkened(0.3), bark, lean * 0.6)
	_bark_marks(im, Vector2(34, 78), Vector2(cx, 40), 3.6, bark, 14, rng)
	TexGen._aa_capsule(im, Vector2(cx, 50), Vector2(cx - 13, 36), 1.8, bark.darkened(0.3))
	TexGen._aa_capsule(im, Vector2(cx, 47), Vector2(cx + 13, 34), 1.8, bark.darkened(0.3))
	var blobs := [[cx - 12.0, 34.0, 11.5], [cx + 12.0, 32.0, 11.5], [cx, 26.0, 15.5],
		[cx - 15.0, 24.0, 10.0], [cx + 15.0, 22.0, 10.0], [cx - 5.0, 14.0, 12.0], [cx + 7.0, 15.0, 11.0]]
	if v5 % 2 == 1:
		blobs = [[cx - 11.0, 35.0, 11.0], [cx + 13.0, 33.0, 12.0], [cx - 1.0, 25.0, 16.0],
			[cx - 14.0, 25.0, 10.5], [cx + 3.0, 13.0, 12.5], [cx - 8.0, 16.0, 10.0]]
	if season == 3:
		bare_crown(im, blobs, cx, bark, rng)
		FloraArt._ol(im)
		return im
	_crown(im, blobs, leaf, rng, 0.40, 34)
	# touches de teintes voisines : feuillage mêlé
	var alt: Color = leaf_color("maple", v5 + 1, season) if season == 2 else leaf.lightened(0.1)
	for i in 12:
		var b: Array = blobs[rng.randi() % blobs.size()]
		TexGen._aa_circle(im, float(b[0]) + rng.randf_range(-6.0, 6.0), float(b[1]) + rng.randf_range(-5.0, 5.0),
			rng.randf_range(1.6, 2.8), alt.lightened(0.05))
	if season == 0:
		_buds(im, blobs, rng, true)
	FloraArt._ol(im)
	return im

static func _beech(v5: int, rng: RandomNumberGenerator, season := 1) -> Image:
	## Hêtre : tronc gris lisse, couronne large et dense (vert tendre, vert profond,
	## cuivré à l'automne, nue l'hiver).
	var im := TexGen._img(68, 88)
	var lean := (v5 - 2) * 1.4
	var cx := 34.0 + lean
	var bark := Color("#8c8780")
	var leaf := leaf_color("beech", v5, season)
	if season == 2:
		_fallen(im, leaf, 10, rng)
	_roots(im, 34.0, 79.0, 6.0, bark)
	TexGen._aa_capsule(im, Vector2(34, 79), Vector2(cx, 34), 5.6, bark.darkened(0.35))
	TexGen._aa_capsule(im, Vector2(33.4, 78), Vector2(cx - 0.4, 34), 4.6, bark)
	TexGen._aa_capsule(im, Vector2(31.4, 74), Vector2(cx - 2.0, 38), 1.7, bark.lightened(0.22))
	for i in 4:
		var by := 52.0 + i * 6.0
		TexGen._aa_capsule(im, Vector2(cx - 4.0, by), Vector2(cx - 1.0, by + 1.0), 0.5, bark.darkened(0.4))
	_moss(im, 34.0, 77.0, 5.0, rng)
	TexGen._aa_capsule(im, Vector2(cx, 48), Vector2(cx - 15, 33), 2.4, bark.darkened(0.35))
	TexGen._aa_capsule(im, Vector2(cx, 46), Vector2(cx + 15, 32), 2.4, bark.darkened(0.35))
	var blobs := [[cx - 15.0, 33.0, 13.0], [cx + 15.0, 32.0, 13.0], [cx, 28.0, 17.5],
		[cx - 18.0, 23.0, 11.0], [cx + 18.0, 22.0, 11.0], [cx - 7.0, 15.0, 13.0], [cx + 8.0, 15.0, 12.5]]
	if v5 >= 3:
		blobs = [[cx - 14.0, 34.0, 13.5], [cx + 14.0, 33.0, 13.0], [cx, 26.0, 18.0],
			[cx - 16.0, 22.0, 11.0], [cx + 4.0, 13.0, 13.0], [cx - 8.0, 14.0, 11.0]]
	if season == 3:
		bare_crown(im, blobs, cx, bark.darkened(0.15), rng)
		FloraArt._ol(im)
		return im
	_crown(im, blobs, leaf, rng, 0.42, 36)
	if season == 0:
		_buds(im, blobs, rng)
	FloraArt._ol(im)
	return im

static func _larch(v5: int, rng: RandomNumberGenerator, season := 1) -> Image:
	## Mélèze : conifère caduc clair et aéré aux étages feston ; vert tendre au
	## printemps, vert l'été, doré à l'automne, branches nues l'hiver.
	var im := TexGen._img(68, 88)
	var cx := 34.0 + (v5 - 2) * 0.8
	var bark := Color("#7a5236")
	FloraArt._trunk(im, Vector2(34, 79), Vector2(cx, 8), 3.0, 1.2, bark.darkened(0.3), bark, 0.0)
	_bark_marks(im, Vector2(34, 78), Vector2(cx, 20), 2.6, bark, 12, rng)
	_roots(im, 34.0, 79.0, 4.0, bark)
	var base_c := leaf_color("larch", v5, season)
	base_c = base_c.darkened(0.03 * (v5 % 3))
	if season == 2:
		_fallen(im, base_c, 12, rng)
	var tiers := 6
	for i in tiers:
		var t := float(i) / float(tiers - 1)
		var ty := 8.0 + t * 44.0
		var by := ty + 18.0
		var hw := 5.0 + t * 15.5 + rng.randf_range(-0.6, 0.8)
		# branches visibles entre les étages
		if season == 3:
			var bc := bark.darkened(0.15)
			var sy := ty + 11.0
			_twig(im, Vector2(cx, sy), PI - 0.35 - rng.randf_range(0.0, 0.3), hw * 0.95, 1.0, 2, rng, bc, cold_winter)
			_twig(im, Vector2(cx, sy + 1.5), 0.35 + rng.randf_range(0.0, 0.3), hw * 0.95, 1.0, 2, rng, bc, cold_winter)
			continue
		TexGen._aa_capsule(im, Vector2(cx, ty + 10.0), Vector2(cx - hw * 0.9, by - 2.0), 0.9, bark.darkened(0.2))
		TexGen._aa_capsule(im, Vector2(cx, ty + 12.0), Vector2(cx + hw * 0.9, by), 0.9, bark.darkened(0.2))
		FloraArt._tier(im, cx + rng.randf_range(-0.6, 0.6), ty, by, hw, base_c.darkened(0.34))
		FloraArt._tier(im, cx - 0.8, ty + 0.5, by - 2.0, hw * 0.92, base_c)
		FloraArt._tier(im, cx - hw * 0.3, ty + 1.3, by - 5.0, hw * 0.5, base_c.lightened(0.2))
		for k in 5:
			var fx := cx + rng.randf_range(-hw * 0.8, hw * 0.6)
			var fy := ty + (by - ty) * rng.randf_range(0.4, 0.95)
			TexGen._aa_capsule(im, Vector2(fx, fy), Vector2(fx - 1.4, fy + 1.6), 0.45, base_c.lightened(0.36))
	# petites pommes de pin
	for i in 5:
		var px := cx + rng.randf_range(-12.0, 12.0)
		var py := 30.0 + rng.randf_range(0.0, 26.0)
		TexGen._aa_ellipse(im, px, py, 1.1, 1.7, Color("#6a4528"))
	FloraArt._ol(im)
	return im

static func _snow_fir(v5: int, rng: RandomNumberGenerator) -> Image:
	## Sapin enneigé : étages sombres coiffés de neige.
	var im := TexGen._img(68, 88)
	var cx := 34.0 + (v5 - 2) * 0.9
	var bark := Color("#4a3322")
	TexGen._aa_capsule(im, Vector2(34, 79), Vector2(cx, 60), 2.6, bark.darkened(0.2))
	TexGen._aa_capsule(im, Vector2(33.5, 78), Vector2(cx, 60), 1.8, bark)
	var tiers := 5 + (v5 % 2)
	var base_c := Color.from_hsv(0.40 + (v5 - 2) * 0.006, 0.42, 0.30)
	var top_y := 5.0
	var span := 66.0 - top_y
	var snow := Color("#eef4f8")
	var snow_sh := Color("#a8bccc")
	for i in tiers:
		var t := float(i) / float(tiers - 1)
		var ty := top_y + t * (span - 17.0)
		var by := ty + 17.0 + t * 4.0
		var hw := 5.5 + t * 14.0 + rng.randf_range(-0.5, 0.7)
		FloraArt._tier(im, cx + rng.randf_range(-0.6, 0.6), ty, by, hw, base_c.darkened(0.3))
		FloraArt._tier(im, cx - 0.9, ty + 0.4, by - 1.7, hw * 0.93, base_c)
		# couche de neige : calotte puis ombre bleutée sous le bord
		FloraArt._tier(im, cx - 0.4, ty - 0.4, by - 4.2, hw * 0.78, snow_sh)
		FloraArt._tier(im, cx - hw * 0.12, ty - 0.6, by - 6.0, hw * 0.66, snow)
		for k in 3:
			var fx := cx + rng.randf_range(-hw * 0.8, hw * 0.6)
			var fy := by - rng.randf_range(0.5, 3.0)
			TexGen._aa_circle(im, fx, fy, rng.randf_range(0.8, 1.5), snow if k % 2 == 0 else base_c.lightened(0.15))
	TexGen._aa_ellipse(im, 34.0, 81.0, 8.0, 1.8, snow)
	TexGen._aa_ellipse(im, 33.0, 80.4, 5.0, 1.0, Color("#ffffff"))
	FloraArt._ol(im)
	return im

static func _baobab(v5: int, rng: RandomNumberGenerator) -> Image:
	## Baobab : tronc-bouteille énorme, branches courtes en racines dressées, maigre couronne.
	var im := TexGen._img(68, 88)
	var lean := (v5 - 2) * 0.8
	var cx := 34.0 + lean
	var bark := Color("#8c7458") if v5 % 2 == 0 else Color("#7d6a52")
	for y in range(79, 30, -1):
		var t := float(79 - y) / 49.0
		var w := 6.5 + 8.5 * pow(1.0 - t, 0.55) - 3.0 * t * t
		w = maxf(w, 4.4)
		var yc := float(y)
		var xc := lerpf(34.0, cx, t)
		TexGen._aa_ellipse(im, xc, yc, w, 1.5, bark.darkened(0.38))
		TexGen._aa_ellipse(im, xc - w * 0.08, yc, w * 0.88, 1.4, bark)
		TexGen._aa_ellipse(im, xc - w * 0.42, yc, w * 0.32, 1.3, bark.lightened(0.16))
	# plis verticaux de l'écorce
	for i in 10:
		var x := 34.0 + rng.randf_range(-11.0, 11.0)
		var y0 := rng.randf_range(44.0, 70.0)
		TexGen._aa_capsule(im, Vector2(x, y0), Vector2(x + rng.randf_range(-1.0, 1.0), y0 + rng.randf_range(4.0, 9.0)),
			0.45, bark.darkened(0.4))
	# branches sinueuses
	var tips := [Vector2(cx - 21, 20), Vector2(cx - 8, 14), Vector2(cx + 7, 13), Vector2(cx + 21, 21)]
	for tp in tips:
		var tip: Vector2 = tp
		var mid := Vector2(cx, 40).lerp(tip, 0.5) + Vector2(0, -2)
		TexGen._aa_capsule(im, Vector2(cx, 38), mid, 2.6, bark.darkened(0.35))
		TexGen._aa_capsule(im, mid, tip, 1.8, bark.darkened(0.3))
		TexGen._aa_capsule(im, Vector2(cx, 37), mid - Vector2(0, 0.5), 1.6, bark)
	var leaf := Color("#6f9a34") if v5 < 3 else Color("#8aa83a")
	var blobs: Array = []
	for tp in tips:
		var tip: Vector2 = tp
		blobs.append([tip.x, tip.y - 1.0, 8.5 + rng.randf_range(0.0, 2.0)])
	blobs.append([cx, 16.0, 9.5])
	_crown(im, blobs, leaf, rng, 0.40, 18)
	# gros fruits pendants
	for i in 3:
		var tip: Vector2 = tips[(i * 2) % 4]
		TexGen._aa_capsule(im, tip + Vector2(0, 5), tip + Vector2(0, 9), 0.4, bark)
		TexGen._aa_ellipse(im, tip.x, tip.y + 11.0, 2.0, 3.0, Color("#b09060"))
		TexGen._aa_ellipse(im, tip.x - 0.6, tip.y + 10.0, 0.8, 1.4, Color("#d8c08e"))
	FloraArt._ol(im)
	return im

static func _mangrove(v5: int, rng: RandomNumberGenerator) -> Image:
	## Palétuvier : racines échasses arquées, couronne dense et luisante.
	var im := TexGen._img(68, 88)
	var cx := 34.0 + (v5 - 2) * 1.0
	var bark := Color("#4a3b2c")
	# racines échasses
	var xs := [-20.0, -13.0, -6.0, 6.0, 13.0, 20.0]
	for i in xs.size():
		var dx: float = xs[i]
		var top := Vector2(cx + dx * 0.25, 58.0 + absf(dx) * 0.12)
		var mid := Vector2(cx + dx * 0.75, 62.0 + rng.randf_range(-2.0, 1.0))
		var foot := Vector2(cx + dx + rng.randf_range(-1.0, 1.0), 82.0)
		TexGen._aa_capsule(im, top, mid, 1.9, bark.darkened(0.3))
		TexGen._aa_capsule(im, mid, foot, 1.7, bark.darkened(0.3))
		TexGen._aa_capsule(im, top + Vector2(-0.5, 0), mid + Vector2(-0.5, 0), 0.8, bark.lightened(0.1))
	FloraArt._trunk(im, Vector2(cx, 66), Vector2(cx, 34), 4.0, 2.8, bark.darkened(0.3), bark, 0.0)
	_bark_marks(im, Vector2(cx, 64), Vector2(cx, 38), 3.4, bark, 8, rng)
	var leaf := Color("#3d7a3a") if v5 % 2 == 0 else Color("#4a8a3a")
	var blobs := [[cx - 13.0, 34.0, 12.0], [cx + 13.0, 33.0, 12.0], [cx, 27.0, 15.5],
		[cx - 14.0, 22.0, 10.0], [cx + 14.0, 21.0, 10.0], [cx - 3.0, 15.0, 11.5], [cx + 7.0, 16.0, 9.0]]
	_crown(im, blobs, leaf, rng, 0.45, 30)
	# éclats luisants sur feuilles coriaces
	for i in 10:
		var b: Array = blobs[rng.randi() % blobs.size()]
		TexGen._aa_capsule(im, Vector2(float(b[0]) - 3.0, float(b[1]) - 4.0 + rng.randf_range(-3.0, 3.0)),
			Vector2(float(b[0]) - 1.0, float(b[1]) - 5.0 + rng.randf_range(-3.0, 3.0)), 0.5, Color(0.8, 0.95, 0.7, 0.8))
	# propagules pendantes
	for i in 6:
		var b: Array = blobs[rng.randi() % blobs.size()]
		_hang(im, float(b[0]) + rng.randf_range(-6.0, 6.0), float(b[1]) + float(b[2]) * 0.6, rng.randf_range(5.0, 9.0),
			Color("#8aa83a"), 0.7)
	FloraArt._ol(im)
	return im

static func _kapok(v5: int, rng: RandomNumberGenerator) -> Image:
	## Kapokier : fût droit sur contreforts, ombrelle sommitale, lianes et orchidées.
	var im := TexGen._img(68, 88)
	var cx := 34.0 + (v5 - 2) * 1.0
	var bark := Color("#9a9288")
	# contreforts
	TexGen._aa_capsule(im, Vector2(24, 80), Vector2(31, 58), 2.4, bark.darkened(0.35))
	TexGen._aa_capsule(im, Vector2(44, 80), Vector2(37, 58), 2.4, bark.darkened(0.4))
	TexGen._aa_capsule(im, Vector2(34, 81), Vector2(34, 60), 3.2, bark.darkened(0.3))
	FloraArt._trunk(im, Vector2(34, 78), Vector2(cx, 26), 3.8, 2.6, bark.darkened(0.35), bark, 0.0)
	_bark_marks(im, Vector2(34, 76), Vector2(cx, 30), 3.2, bark, 12, rng)
	# épines claires du tronc
	for i in 9:
		var y := 36.0 + i * 4.5
		TexGen._aa_circle(im, cx + rng.randf_range(-2.5, 1.5), y, 0.6, bark.lightened(0.3))
	var leaf := Color("#2f7a2c") if v5 % 2 == 0 else Color("#3a8030")
	var pads := [[cx - 17.0, 24.0, 15.0, 6.5], [cx + 17.0, 25.0, 15.0, 6.5], [cx, 19.0, 20.0, 8.0],
		[cx - 9.0, 11.0, 12.0, 5.5], [cx + 9.0, 12.0, 12.0, 5.5]]
	for c in pads:
		TexGen._aa_ellipse(im, c[0] + 0.8, c[1] + 2.8, c[2], c[3], leaf.darkened(0.45))
	for c in pads:
		TexGen._aa_ellipse(im, c[0], c[1] + 1.1, c[2] * 0.96, c[3] * 0.9, leaf.darkened(0.22))
	for c in pads:
		TexGen._aa_ellipse(im, c[0] - 0.4, c[1] - 0.7, c[2] * 0.88, c[3] * 0.72, leaf)
	for c in pads:
		TexGen._aa_ellipse(im, c[0] - 2.4, c[1] - 2.0, c[2] * 0.5, c[3] * 0.36, leaf.lightened(0.22))
	for i in 28:
		var c: Array = pads[rng.randi() % pads.size()]
		var fx: float = float(c[0]) + rng.randf_range(-float(c[2]), float(c[2])) * 0.85
		var fy: float = float(c[1]) + rng.randf_range(-float(c[3]), float(c[3])) * 0.55
		TexGen._aa_circle(im, fx, fy, rng.randf_range(0.8, 1.5), leaf.lightened(0.32) if fy < float(c[1]) else leaf.darkened(0.25))
	# lianes pendantes
	for i in 9:
		var c: Array = pads[rng.randi() % 3]
		var sx: float = float(c[0]) + rng.randf_range(-float(c[2]), float(c[2])) * 0.7
		_hang(im, sx, float(c[1]) + float(c[3]) * 0.6, rng.randf_range(10.0, 30.0), Color("#2c5a26"), 0.55)
	# orchidées rouges/roses
	for i in 5:
		var c: Array = pads[rng.randi() % pads.size()]
		var fx: float = float(c[0]) + rng.randf_range(-float(c[2]), float(c[2])) * 0.7
		var fy: float = float(c[1]) + rng.randf_range(-1.0, float(c[3]))
		TexGen._aa_circle(im, fx, fy, 1.6, Color("#e0407a") if i % 2 == 0 else Color("#f08a3a"))
		TexGen._aa_circle(im, fx - 0.4, fy - 0.4, 0.7, Color("#ffe0ee"))
	FloraArt._ol(im)
	return im

static func _joshua(v5: int, rng: RandomNumberGenerator) -> Image:
	## Arbre de Josué : fût trapu, branches fourchues terminées en gerbes d'épines.
	var im := TexGen._img(68, 88)
	var lean := (v5 - 2) * 1.6
	var bark := Color("#7a6648")
	var leaf := Color("#7d8f3a") if v5 % 2 == 0 else Color("#8a9a44")
	_roots(im, 34.0, 79.0, 4.0, bark)
	FloraArt._trunk(im, Vector2(34, 79), Vector2(34 + lean, 44), 4.4, 3.0, bark.darkened(0.3), bark, lean * 0.5)
	_bark_marks(im, Vector2(34, 77), Vector2(34 + lean, 48), 3.8, bark, 12, rng)
	var tips: Array = []
	var base := Vector2(34 + lean, 46)
	var angs := [-2.5, -1.9, -1.2, -0.6, -2.1]
	for i in 4 + (v5 % 2):
		var a: float = angs[i] + rng.randf_range(-0.12, 0.12)
		var ln := rng.randf_range(16.0, 24.0)
		var start := base + Vector2(0, rng.randf_range(0.0, 10.0))
		var mid := start + Vector2(cos(a), sin(a)) * ln * 0.55
		var tip := mid + Vector2(cos(a - 0.5 + rng.randf() * 0.6), sin(a) - 0.2) * ln * 0.45
		TexGen._aa_capsule(im, start, mid, 2.2, bark.darkened(0.3))
		TexGen._aa_capsule(im, mid, tip, 1.8, bark.darkened(0.3))
		TexGen._aa_capsule(im, start + Vector2(-0.4, 0), mid + Vector2(-0.4, 0), 1.0, bark.lightened(0.1))
		tips.append(tip)
	tips.append(base + Vector2(0, -6.0))
	TexGen._aa_capsule(im, base, base + Vector2(0, -6.0), 2.4, bark.darkened(0.3))
	for tp in tips:
		var tip: Vector2 = tp
		for k in 15:
			var a := rng.randf_range(-PI, 0.0) + (PI * 0.0)
			var ln := rng.randf_range(4.0, 8.5)
			var c := leaf.lightened(rng.randf_range(-0.1, 0.22)) if sin(a) < -0.4 else leaf.darkened(0.15)
			TexGen._aa_capsule(im, tip, tip + Vector2(cos(a) * ln, sin(a) * ln * 0.85), 0.55, c)
		TexGen._aa_circle(im, tip.x, tip.y, 2.6, leaf.darkened(0.3))
		TexGen._aa_circle(im, tip.x - 0.6, tip.y - 0.6, 1.5, leaf.lightened(0.1))
		if v5 >= 2:   # grappes de fleurs crème
			TexGen._aa_circle(im, tip.x, tip.y - 2.5, 2.3, Color("#efe6b8"))
			TexGen._aa_circle(im, tip.x - 0.7, tip.y - 3.0, 1.1, Color("#fffbe6"))
	FloraArt._ol(im)
	return im

# ---------------------------------------------------------------- buissons et décors

static func _flower_shrub(v3: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(48, 40)
	var fc := [Color("#e0508a"), Color("#f0c23a"), Color("#a86ae0")][v3] as Color
	var d := Color("#2a4d1b")
	var m := Color("#3f7a2c")
	var l := Color("#62a042")
	TexGen._aa_ellipse(im, 24, 27, 17.0, 10.0, d)
	TexGen._aa_circle(im, 14, 23, 8.5, d)
	TexGen._aa_circle(im, 34, 23, 8.5, d)
	TexGen._aa_ellipse(im, 23, 23, 15.0, 8.5, m)
	TexGen._aa_circle(im, 15, 20, 7.0, m)
	TexGen._aa_circle(im, 32, 20, 7.0, m)
	TexGen._aa_ellipse(im, 21, 17, 10.0, 6.0, l)
	TexGen._aa_circle(im, 15, 17, 4.5, l)
	for i in 14:
		var a := TAU * float(i) / 14.0 + rng.randf_range(-0.2, 0.2)
		var rr := rng.randf_range(0.2, 0.9)
		var bx := 24.0 + cos(a) * 12.5 * rr
		var by := 21.0 + sin(a) * 7.5 * rr
		for k in 5:
			var pa := TAU * float(k) / 5.0
			TexGen._aa_circle(im, bx + cos(pa) * 1.3, by + sin(pa) * 1.3, 1.0, fc)
		TexGen._aa_circle(im, bx, by, 0.9, Color("#f8e48a"))
		TexGen._aa_circle(im, bx - 0.9, by - 1.2, 0.5, fc.lightened(0.45))
	FloraArt._ol(im)
	return im

static func _saguaro(v3: int, rng: RandomNumberGenerator) -> Image:
	var im := TexGen._img(48, 56)
	var g := Color("#4a8444")
	var gd := g.darkened(0.4)
	var gl := g.lightened(0.2)
	var arms: Array = [[Vector2(14, 36), Vector2(14, 20)], [Vector2(34, 30), Vector2(34, 14)]]
	if v3 == 1:
		arms = [[Vector2(33, 34), Vector2(33, 18)]]
	elif v3 == 2:
		arms = [[Vector2(13, 38), Vector2(13, 26)], [Vector2(35, 32), Vector2(35, 18)], [Vector2(35, 44), Vector2(41, 38)]]
	# silhouette sombre puis corps
	TexGen._aa_capsule(im, Vector2(24, 52), Vector2(24, 8), 6.0, gd)
	for a in arms:
		var p0: Vector2 = a[0]
		var p1: Vector2 = a[1]
		TexGen._aa_capsule(im, p0, Vector2(24, p0.y), 3.6, gd)
		TexGen._aa_capsule(im, p0, p1, 4.0, gd)
	TexGen._aa_capsule(im, Vector2(24, 52), Vector2(24, 8), 4.9, g)
	for a in arms:
		var p0: Vector2 = a[0]
		var p1: Vector2 = a[1]
		TexGen._aa_capsule(im, p0, Vector2(24, p0.y), 2.7, g)
		TexGen._aa_capsule(im, p0, p1, 3.0, g)
		TexGen._aa_capsule(im, p0 + Vector2(-0.9, 0), p1 + Vector2(-0.9, 1.0), 0.9, gl)
		TexGen._aa_circle(im, p1.x, p1.y - 1.0, 1.8, Color("#f4f0e0"))
	TexGen._aa_capsule(im, Vector2(22.2, 50), Vector2(22.2, 11), 1.3, gl)
	for rx in [21.0, 24.0, 27.0]:
		TexGen._aa_capsule(im, Vector2(rx + 0.4, 50), Vector2(rx + 0.4, 10), 0.35, gd)
	for i in 14:
		TexGen._aa_circle(im, 24 + rng.randf_range(-4.0, 4.0), rng.randf_range(12.0, 48.0), 0.45, Color("#efe6b0"))
	TexGen._aa_circle(im, 24, 6.5, 2.2, Color("#f4f0e0"))
	TexGen._aa_circle(im, 23.5, 6.0, 1.0, Color("#f6d84a"))
	FloraArt._ol(im)
	return im

static func _wildflowers(v5: int, rng: RandomNumberGenerator) -> Image:
	## Fleurs sauvages (décor) : coquelicots, bleuets, pâquerettes, boutons d'or, lavande.
	var im := TexGen._img(36, 36)
	var pal := [Color("#d8322a"), Color("#4a78d8"), Color("#f4f0e0"), Color("#f0c42a"), Color("#a070d8")][v5] as Color
	var stem := Color("#4f7a30")
	for i in 7:
		var x := 8.0 + float(i) * 3.4 + rng.randf_range(-1.0, 1.0)
		var h := rng.randf_range(8.0, 17.0)
		var lean := rng.randf_range(-2.5, 2.5)
		TexGen._aa_capsule(im, Vector2(x, 31), Vector2(x + lean, 31.0 - h), 0.6, stem.darkened(0.1))
		TexGen._aa_capsule(im, Vector2(x, 31), Vector2(x + lean * 0.5, 31.0 - h * 0.45), 0.5, stem.lightened(0.2))
		if i % 4 == 3:
			continue
		var fx := x + lean
		var fy := 31.0 - h
		if v5 == 4:   # lavande : épi de petites fleurs
			for k in 4:
				TexGen._aa_circle(im, fx + rng.randf_range(-0.4, 0.4), fy + k * 1.6, 1.15, pal.lightened(0.12 * float(k % 2)))
		else:
			for k in 5:
				var pa := TAU * float(k) / 5.0
				TexGen._aa_circle(im, fx + cos(pa) * 1.7, fy + sin(pa) * 1.7, 1.25, pal)
			TexGen._aa_circle(im, fx, fy, 1.0, Color("#2a1a1a") if v5 == 0 else Color("#e8b02a"))
			TexGen._aa_circle(im, fx - 1.2, fy - 1.3, 0.5, pal.lightened(0.5))
	FloraArt._ol(im)
	return im

static func _tall_grass(v5: int, rng: RandomNumberGenerator) -> Image:
	## Touffe de hautes herbes dorées avec plumets.
	var im := TexGen._img(36, 44)
	var cols := [Color("#c8aa4a"), Color("#b89a3c"), Color("#d4b858"), Color("#a8a448"), Color("#c0a060")]
	var col: Color = cols[v5]
	for i in 13:
		var bx := 5.0 + float(i) * 2.15 + rng.randf_range(-0.8, 0.8)
		var gh := rng.randf_range(14.0, 28.0)
		var lean := rng.randf_range(-6.0, 6.0) + (float(i) - 6.0) * 0.5
		var c := col.lightened(rng.randf_range(-0.1, 0.14))
		var mid := Vector2(bx + lean * 0.35, 40.0 - gh * 0.55)
		var tip := Vector2(bx + lean, 40.0 - gh)
		TexGen._aa_capsule(im, Vector2(bx, 40), mid, 0.85, c.darkened(0.16))
		TexGen._aa_capsule(im, mid, tip, 0.65, c.darkened(0.08))
		TexGen._aa_capsule(im, Vector2(bx - 0.5, 38), mid + Vector2(-0.4, 0), 0.4, c.lightened(0.2))
		if i % 3 == 0:   # plumet
			TexGen._aa_capsule(im, tip, tip + Vector2(0.6, -4.5), 1.1, c.lightened(0.28))
			TexGen._aa_circle(im, tip.x + 0.5, tip.y - 4.8, 0.8, Color("#f4e6b0"))
	FloraArt._ol(im)
	return im

static func _reeds(v5: int, rng: RandomNumberGenerator) -> Image:
	## Roseaux et quenouilles pour berges et marais.
	var im := TexGen._img(36, 44)
	var col := Color("#6c8a3a") if v5 % 2 == 0 else Color("#7a9642")
	for i in 11:
		var bx := 6.0 + float(i) * 2.5 + rng.randf_range(-0.8, 0.8)
		var gh := rng.randf_range(16.0, 33.0)
		var lean := rng.randf_range(-3.0, 3.0)
		var c := col.lightened(rng.randf_range(-0.1, 0.16))
		var tip := Vector2(bx + lean, 41.0 - gh)
		TexGen._aa_capsule(im, Vector2(bx, 41), tip, 0.8, c.darkened(0.14))
		TexGen._aa_capsule(im, Vector2(bx - 0.4, 40), tip + Vector2(-0.3, 1.0), 0.4, c.lightened(0.22))
		if i % 3 == 1 and v5 != 3:
			TexGen._aa_capsule(im, tip + Vector2(0, 0.5), tip + Vector2(0.2, -5.5), 1.6, Color("#5a3a22"))
			TexGen._aa_capsule(im, tip + Vector2(-0.4, 0.5), tip + Vector2(-0.3, -4.5), 0.6, Color("#8a5e38"))
			TexGen._aa_capsule(im, tip + Vector2(0.2, -5.0), tip + Vector2(0.3, -8.0), 0.3, Color("#9a8a60"))
		elif i % 4 == 0:   # feuille longue arquée
			TexGen._aa_capsule(im, tip + Vector2(0, 5), tip + Vector2(5.0 * signf(lean + 0.01), 3.0), 0.8, c)
	if v5 == 4:   # une libellule/fleur de marais
		TexGen._aa_circle(im, 26.0, 20.0, 1.5, Color("#e8d02a"))
		TexGen._aa_circle(im, 25.6, 19.6, 0.6, Color("#fff6b0"))
	FloraArt._ol(im)
	return im

static func _lichen(v5: int, rng: RandomNumberGenerator) -> Image:
	## Lichens et petites pierres moussues sur le sol froid.
	var im := TexGen._img(36, 36)
	var cols := [Color("#a8b48a"), Color("#c4c8a0"), Color("#8aa078"), Color("#b0b8a8"), Color("#b6a888")]
	var col: Color = cols[v5]
	var rc := Color("#7e7a72")
	for i in 3:   # cailloux
		var rx := 9.0 + float(i) * 8.0 + rng.randf_range(-2.0, 2.0)
		var ry := 28.0 + rng.randf_range(-2.0, 1.5)
		var rr := rng.randf_range(3.0, 5.2)
		TexGen._aa_ellipse(im, rx + 0.5, ry + 0.9, rr, rr * 0.62, rc.darkened(0.35))
		TexGen._aa_ellipse(im, rx, ry, rr * 0.95, rr * 0.58, rc)
		TexGen._aa_ellipse(im, rx - rr * 0.3, ry - rr * 0.2, rr * 0.45, rr * 0.25, rc.lightened(0.28))
		# croûtes de lichen sur le caillou
		for k in 4:
			TexGen._aa_circle(im, rx + rng.randf_range(-rr, rr) * 0.7, ry + rng.randf_range(-rr, rr) * 0.3,
				rng.randf_range(0.9, 1.7), col.lightened(rng.randf_range(-0.05, 0.2)))
	for i in 6:   # rosettes au sol
		var px := rng.randf_range(6.0, 30.0)
		var py := rng.randf_range(27.0, 33.0)
		TexGen._aa_ellipse(im, px, py, rng.randf_range(2.2, 4.0), rng.randf_range(1.0, 1.7), col.darkened(0.22))
		TexGen._aa_ellipse(im, px - 0.3, py - 0.3, rng.randf_range(1.4, 3.0), rng.randf_range(0.7, 1.2), col)
	if v5 % 2 == 1:   # fructifications orange
		for k in 3:
			TexGen._aa_circle(im, rng.randf_range(8.0, 28.0), rng.randf_range(26.0, 32.0), 0.8, Color("#e0902a"))
	FloraArt._ol(im)
	return im
