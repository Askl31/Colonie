class_name TexGen
## Fabrique de textures procédurales haute définition — aucun asset externe requis.
## Génère des sprites lissés (anti-aliasés, ombrés, détourés façon RimWorld)
## et des icônes d'interface vectorielles en mémoire avec mise en cache.

static var _cache := {}

static func _rng(key: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(key)
	return r

static func _img(w: int, h: int) -> Image:
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	return im

static func _tex(im: Image) -> ImageTexture:
	return ImageTexture.create_from_image(im)

static func _jitter(c: Color, rng: RandomNumberGenerator, amt: float) -> Color:
	var f := 1.0 + rng.randf_range(-amt, amt)
	return Color(clampf(c.r * f, 0.0, 1.0), clampf(c.g * f, 0.0, 1.0), clampf(c.b * f, 0.0, 1.0), c.a)

static func _blend_px(im: Image, x: int, y: int, src: Color) -> void:
	if src.a <= 0.004 or x < 0 or y < 0 or x >= im.get_width() or y >= im.get_height():
		return
	if src.a >= 0.996:
		im.set_pixel(x, y, src)
		return
	var dst := im.get_pixel(x, y)
	var out_a := src.a + dst.a * (1.0 - src.a)
	if out_a <= 0.001:
		return
	var inv := 1.0 / out_a
	im.set_pixel(x, y, Color(
		(src.r * src.a + dst.r * dst.a * (1.0 - src.a)) * inv,
		(src.g * src.a + dst.g * dst.a * (1.0 - src.a)) * inv,
		(src.b * src.a + dst.b * dst.a * (1.0 - src.a)) * inv,
		out_a
	))

static func _aa_circle(im: Image, cx: float, cy: float, r: float, c: Color) -> void:
	var x0 := maxi(0, int(floor(cx - r - 1.5)))
	var x1 := mini(im.get_width() - 1, int(ceil(cx + r + 1.5)))
	var y0 := maxi(0, int(floor(cy - r - 1.5)))
	var y1 := mini(im.get_height() - 1, int(ceil(cy + r + 1.5)))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length() - r
			var cov := clampf(0.5 - d, 0.0, 1.0)
			if cov > 0.0:
				_blend_px(im, x, y, Color(c.r, c.g, c.b, c.a * cov))

static func _aa_ellipse(im: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	if rx <= 0.1 or ry <= 0.1:
		return
	var x0 := maxi(0, int(floor(cx - rx - 1.5)))
	var x1 := mini(im.get_width() - 1, int(ceil(cx + rx + 1.5)))
	var y0 := maxi(0, int(floor(cy - ry - 1.5)))
	var y1 := mini(im.get_height() - 1, int(ceil(cy + ry + 1.5)))
	var min_r := minf(rx, ry)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var nx := (x + 0.5 - cx) / rx
			var ny := (y + 0.5 - cy) / ry
			var d := (sqrt(nx * nx + ny * ny) - 1.0) * min_r
			var cov := clampf(0.5 - d, 0.0, 1.0)
			if cov > 0.0:
				_blend_px(im, x, y, Color(c.r, c.g, c.b, c.a * cov))

static func _aa_rrect(im: Image, x: float, y: float, w: float, h: float, rad: float, c: Color) -> void:
	_aa_rrect_corners(im, x, y, w, h, rad, rad, rad, rad, c)

static func _aa_rrect_corners(im: Image, x: float, y: float, w: float, h: float,
		r_nw: float, r_ne: float, r_sw: float, r_se: float, c: Color) -> void:
	var max_r := minf(w, h) * 0.5
	var rn := minf(r_nw, max_r)
	var re := minf(r_ne, max_r)
	var rs := minf(r_sw, max_r)
	var rse := minf(r_se, max_r)
	var cx := x + w * 0.5
	var cy := y + h * 0.5
	var x0 := maxi(0, int(floor(x - 1.5)))
	var x1 := mini(im.get_width() - 1, int(ceil(x + w + 1.5)))
	var y0 := maxi(0, int(floor(y - 1.5)))
	var y1 := mini(im.get_height() - 1, int(ceil(y + h + 1.5)))
	for py in range(y0, y1 + 1):
		var fy := py + 0.5
		for px in range(x0, x1 + 1):
			var fx := px + 0.5
			var r := rn if (fx < cx and fy < cy) else (re if (fx >= cx and fy < cy) else (rs if (fx < cx and fy >= cy) else rse))
			var bx := w * 0.5 - r
			var by := h * 0.5 - r
			var qx := absf(fx - cx) - bx
			var qy := absf(fy - cy) - by
			var d := Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length() + minf(maxf(qx, qy), 0.0) - r
			var cov := clampf(0.5 - d, 0.0, 1.0)
			if cov > 0.0:
				_blend_px(im, px, py, Color(c.r, c.g, c.b, c.a * cov))

static func _aa_capsule(im: Image, p0: Vector2, p1: Vector2, r: float, c: Color) -> void:
	var ab := p1 - p0
	var ab_len2 := ab.length_squared()
	var x0 := maxi(0, int(floor(minf(p0.x, p1.x) - r - 1.5)))
	var x1 := mini(im.get_width() - 1, int(ceil(maxf(p0.x, p1.x) + r + 1.5)))
	var y0 := maxi(0, int(floor(minf(p0.y, p1.y) - r - 1.5)))
	var y1 := mini(im.get_height() - 1, int(ceil(maxf(p0.y, p1.y) + r + 1.5)))
	for py in range(y0, y1 + 1):
		for px in range(x0, x1 + 1):
			var p := Vector2(px + 0.5, py + 0.5)
			var h := clampf((p - p0).dot(ab) / ab_len2, 0.0, 1.0) if ab_len2 > 0.0001 else 0.0
			var d := (p - (p0 + ab * h)).length() - r
			var cov := clampf(0.5 - d, 0.0, 1.0)
			if cov > 0.0:
				_blend_px(im, px, py, Color(c.r, c.g, c.b, c.a * cov))

static func _aa_arc(im: Image, center: Vector2, radius: float, ang_from: float,
		ang_to: float, steps: int, c: Color, thickness := 2.0) -> void:
	## Arc anti-aliasé : segment épais courbé (arcs d'armes, poignées).
	var prev := center + Vector2(cos(ang_from), sin(ang_from)) * radius
	for i in range(1, steps + 1):
		var a := lerpf(ang_from, ang_to, float(i) / steps)
		var p := center + Vector2(cos(a), sin(a)) * radius
		_aa_capsule(im, prev, p, thickness * 0.5, c)
		prev = p

static func _fill_rect(im: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	var rx0 := maxi(0, x)
	var ry0 := maxi(0, y)
	var rx1 := mini(im.get_width(), x + w)
	var ry1 := mini(im.get_height(), y + h)
	if rx1 <= rx0 or ry1 <= ry0:
		return
	im.fill_rect(Rect2i(rx0, ry0, rx1 - rx0, ry1 - ry0), c)

static func _aa_outline(im: Image, col: Color, radius := 1.4) -> void:
	## Contour lissé autour des silhouettes (style RimWorld).
	var w := im.get_width()
	var h := im.get_height()
	var src: Image = im.duplicate()
	var ri := int(ceil(radius))
	for y in h:
		for x in w:
			var cur := src.get_pixel(x, y)
			if cur.a >= 0.98:
				continue
			var max_nb := 0.0
			for dy in range(-ri, ri + 1):
				var ny := y + dy
				if ny < 0 or ny >= h:
					continue
				for dx in range(-ri, ri + 1):
					var nx := x + dx
					if nx < 0 or nx >= w:
						continue
					var d := sqrt(float(dx * dx + dy * dy))
					if d > radius + 0.5:
						continue
					var na := src.get_pixel(nx, ny).a
					if na > 0.15:
						var falloff := clampf(1.0 - maxf(0.0, d - radius + 0.5), 0.0, 1.0)
						max_nb = maxf(max_nb, na * falloff)
			if max_nb > 0.05:
				var out_c := Color(col.r, col.g, col.b, col.a * max_nb)
				# Dessiner le contour DERRIÈRE les pixels semi-transparents existants
				var a_out := cur.a + out_c.a * (1.0 - cur.a)
				if a_out > 0.001:
					var inv := 1.0 / a_out
					im.set_pixel(x, y, Color(
						(cur.r * cur.a + out_c.r * out_c.a * (1.0 - cur.a)) * inv,
						(cur.g * cur.a + out_c.g * out_c.a * (1.0 - cur.a)) * inv,
						(cur.b * cur.a + out_c.b * out_c.a * (1.0 - cur.a)) * inv,
						a_out
					))

static func _shade(im: Image, top := 0.10, bottom := 0.14) -> void:
	## Éclairage directionnel doux haut-gauche -> bas-droite.
	var w := im.get_width()
	var h := im.get_height()
	for y in h:
		var yf := float(y) / float(maxi(1, h))
		for x in w:
			var c := im.get_pixel(x, y)
			if c.a < 0.05:
				continue
			var xf := float(x) / float(maxi(1, w))
			var light := 1.0 + top * (1.0 - yf * 0.7 - xf * 0.3) - bottom * (yf * 0.75 + xf * 0.25)
			im.set_pixel(x, y, Color(
				clampf(c.r * light, 0.0, 1.0),
				clampf(c.g * light, 0.0, 1.0),
				clampf(c.b * light, 0.0, 1.0),
				c.a
			))

# ================================================================ TERRAIN (fallback CPU)

static func terrain(id: int, variant: int) -> Texture2D:
	var key := "t32_%d_%d" % [id, variant]
	if _cache.has(key):
		return _cache[key]
	var rng := _rng(key)
	var im := _img(32, 32)
	var base: Color = Defs.T[id].c
	im.fill(base)
	for y in 32:
		for x in 32:
			if rng.randf() < 0.35:
				im.set_pixel(x, y, _jitter(base, rng, 0.07))
	if id == Defs.WATER:
		for i in 5:
			_aa_capsule(im, Vector2(rng.randf_range(2, 16), rng.randf_range(4, 28)),
					Vector2(rng.randf_range(16, 30), rng.randf_range(4, 28)), 0.7, base.lightened(0.2))
	elif id == Defs.GRAVEL:
		for i in 14:
			_aa_circle(im, rng.randf_range(2, 30), rng.randf_range(2, 30),
					rng.randf_range(1.2, 2.5), _jitter(base.lightened(0.14), rng, 0.12))
	elif id == Defs.SOIL or id == Defs.RICH:
		var grass := Color("#6a7d3f") if id == Defs.SOIL else Color("#52662e")
		for i in 10:
			var gx := rng.randf_range(2, 30)
			var gy := rng.randf_range(4, 30)
			_aa_capsule(im, Vector2(gx, gy), Vector2(gx + rng.randf_range(-1.5, 1.5), gy - rng.randf_range(2, 4)), 0.6, grass)
	_cache[key] = _tex(im)
	return _cache[key]

# ================================================================ PLANTES

## Feuillage multi-couches du chêne / bouleau (ombre profonde, médiane, corps, lumière, grain).
static func _deciduous_foliage(im: Image, blobs: Array, cx: float, is_oak: bool, leaf_deep: Color,
		leaf_d: Color, leaf_m: Color, leaf_l: Color, leaf_hi: Color, rng: RandomNumberGenerator) -> void:
	for b in blobs:   # 1) sous-ombre profonde
		_aa_circle(im, b[0] + 0.8, b[1] + 2.8, b[2], leaf_deep)
	for b in blobs:   # 2) ombre médiane
		_aa_circle(im, b[0], b[1] + 1.1, b[2] * 0.94, leaf_d)
	for b in blobs:   # 3) corps feuillu
		_aa_circle(im, b[0] - 0.7, b[1] - 0.3, b[2] * 0.85, leaf_m)
	for b in blobs:   # 4) touffes éclairées haut-gauche
		if b[1] < 29.0:
			_aa_circle(im, b[0] - 2.2, b[1] - 2.2, b[2] * 0.62, leaf_l)
	_aa_circle(im, cx - 4.0, 12.5, 6.2 if is_oak else 5.2, leaf_hi)
	_aa_circle(im, cx - 10.5, 19.0, 4.6 if is_oak else 3.8, leaf_hi)
	for i in 24:   # 5) texture de feuilles discrète
		var fx := cx + rng.randf_range(-16.0, 16.0)
		var fy := 24.0 + rng.randf_range(-13.0, 11.0)
		_aa_circle(im, fx, fy, rng.randf_range(1.2, 2.3),
				leaf_hi if (fy < 22.0 and fx < cx + 4.0) else leaf_d)

## Clé de cache d'une plante. La saison n'y figure que pour les essences caduques
## (FloraArtExt.DECIDUOUS) : les autres gardent une seule texture toute l'année.
static func plant_key(def_id: String, stage: int, variant: int, season: int) -> String:
	var key := "p_hd2_%s_%d_%d" % [def_id, stage, variant]
	if def_id == Defs.P_GRASS and FloraArt.ground_style != 0:
		key += "_s%d" % FloraArt.ground_style   # herbe propre au biome (flora_art.gd)
	elif def_id in FloraArtExt.DECIDUOUS:
		var sea := clampi(season, 0, 3) if season >= 0 else 1   # défaut : été
		key += "_q%d" % sea
		if sea == 3 and FloraArtExt.cold_winter:
			key += "n"   # neige sur les branches nues
	return key

static func plant_cached(def_id: String, stage: int, variant: int, season: int) -> bool:
	return _cache.has(plant_key(def_id, stage, variant, season))

## season : 0 printemps .. 3 hiver (Game.season()) ; sans effet hors essences caduques.
static func plant(def_id: String, stage: int = 4, variant: int = 0, season: int = -1) -> Texture2D:
	var key := plant_key(def_id, stage, variant, season)
	var sea := clampi(season, 0, 3) if season >= 0 else 1
	if _cache.has(key):
		return _cache[key]
	var im: Image
	var rng := _rng(key)
	if def_id == Defs.P_GRASS and FloraArt.ground_style != 0:
		im = FloraArt.grass(FloraArt.ground_style, variant, rng)
		_cache[key] = _tex(im)
		return _cache[key]
	match def_id:
		Defs.P_OAK, Defs.P_BIRCH:
			im = _img(68, 88)
			var is_oak := def_id == Defs.P_OAK
			var v5 := posmod(variant, 5)
			var lean := (v5 - 2) * 1.9
			var cx := 34.0 + lean
			var hue_shift := (v5 - 2) * 0.014
			var bark := Color("#5c3d24") if is_oak else Color("#e5dfd2")
			var bark_d := bark.darkened(0.30)
			var bark_l := bark.lightened(0.15)
			var base_leaf := FloraArtExt.leaf_color(def_id, v5, mini(sea, 2))
			var leaf := Color.from_hsv(
				clampf(base_leaf.h + hue_shift, 0.0, 1.0),
				clampf(base_leaf.s + (0.04 if v5 % 2 == 0 else -0.03), 0.0, 1.0),
				clampf(base_leaf.v + (0.03 if v5 == 1 else -0.02), 0.0, 1.0)
			)
			var leaf_deep := leaf.darkened(0.36)
			var leaf_d := leaf.darkened(0.22)
			var leaf_m := leaf
			var leaf_l := leaf.lightened(0.18)
			var leaf_hi := leaf.lightened(0.32)

			if sea == 2:   # feuilles mortes au pied
				FloraArtExt._fallen(im, base_leaf, 10, rng)
			# Racines ancrées et tronc organique
			_aa_capsule(im, Vector2(29.0, 79.0), Vector2(33.5 + lean * 0.35, 65.0), 3.6 if is_oak else 2.8, bark_d)
			_aa_capsule(im, Vector2(39.0, 79.0), Vector2(34.5 + lean * 0.35, 65.0), 3.4 if is_oak else 2.6, bark_d)
			_aa_capsule(im, Vector2(34.0, 78.0), Vector2(cx, 36.0), 5.0 if is_oak else 3.6, bark_d)
			_aa_capsule(im, Vector2(33.6, 77.0), Vector2(cx - 0.4, 36.0), 4.2 if is_oak else 3.0, bark)
			_aa_capsule(im, Vector2(32.0, 74.0), Vector2(cx - 1.6, 39.0), 1.6 if is_oak else 1.2, bark_l)
			# Branches sous la canopée
			_aa_capsule(im, Vector2(34.0 + lean * 0.75, 47.0), Vector2(cx - 12.0, 34.0), 2.1 if is_oak else 1.6, bark_d)
			_aa_capsule(im, Vector2(34.0 + lean * 0.75, 45.0), Vector2(cx + 12.0, 33.0), 2.1 if is_oak else 1.6, bark_d)
			if not is_oak:
				for i in 9:
					var by := 42.0 + i * 3.8
					var bx := lerpf(34.0, cx, clampf(1.0 - (by - 36.0) / 42.0, 0.0, 1.0))
					var w_mark := 2.2 if i % 2 == 0 else 1.6
					_aa_capsule(im, Vector2(bx - w_mark, by), Vector2(bx + 1.1, by + 0.4), 0.68, Color("#373630"))

			# Houppier multi-couches varié selon la variante
			var blobs := []
			if is_oak:
				match v5:
					0:
						blobs = [[cx - 12, 34, 13.0], [cx + 11, 33, 12.5], [cx, 27, 16.5],
							[cx - 15, 25, 11.5], [cx + 14, 24, 11.5], [cx - 4, 16, 13.5], [cx + 7, 17, 12.0]]
					1:
						blobs = [[cx - 11, 35, 12.0], [cx + 12, 34, 13.0], [cx - 1, 25, 17.0],
							[cx - 16, 26, 11.0], [cx + 14, 22, 12.0], [cx + 2, 13, 13.0], [cx - 8, 17, 11.0]]
					2:
						blobs = [[cx - 14, 32, 12.5], [cx + 9, 34, 12.0], [cx - 2, 26, 16.0],
							[cx - 13, 21, 12.0], [cx + 13, 25, 11.5], [cx - 5, 14, 12.5], [cx + 6, 16, 11.5]]
					3:
						blobs = [[cx - 10, 34, 12.5], [cx + 13, 32, 12.5], [cx + 1, 27, 16.0],
							[cx - 14, 24, 12.0], [cx + 15, 23, 11.0], [cx - 6, 16, 12.5], [cx + 6, 15, 12.5]]
					_:
						blobs = [[cx - 12, 33, 13.5], [cx + 10, 33, 13.0], [cx, 25, 16.5],
							[cx - 15, 23, 11.0], [cx + 13, 24, 11.0], [cx - 2, 13, 12.5]]
			else:
				# Bouleau : houppier plus élancé et aérien
				match v5:
					0:
						blobs = [[cx - 9, 34, 10.5], [cx + 10, 33, 10.5], [cx, 25, 14.0],
							[cx - 12, 23, 10.0], [cx + 11, 22, 9.8], [cx - 2, 13, 11.5], [cx + 5, 15, 9.5]]
					1:
						blobs = [[cx - 10, 35, 10.0], [cx + 9, 34, 10.5], [cx, 26, 13.5],
							[cx - 11, 22, 10.5], [cx + 12, 24, 9.5], [cx + 1, 12, 11.0], [cx - 6, 15, 9.5]]
					2:
						blobs = [[cx - 11, 33, 10.5], [cx + 8, 34, 10.0], [cx - 1, 24, 14.0],
							[cx - 11, 20, 9.8], [cx + 11, 22, 10.0], [cx - 3, 12, 10.8]]
					3:
						blobs = [[cx - 8, 35, 10.0], [cx + 11, 33, 10.5], [cx + 1, 25, 13.8],
							[cx - 12, 24, 10.0], [cx + 11, 20, 10.2], [cx + 2, 12, 11.2], [cx - 5, 16, 9.2]]
					_:
						blobs = [[cx - 10, 33, 10.8], [cx + 9, 32, 10.5], [cx, 24, 14.2],
							[cx - 11, 21, 9.6], [cx + 11, 21, 9.6], [cx, 12, 11.0]]

			if sea == 3:   # hiver : couronne nue
				FloraArtExt.bare_crown(im, blobs, cx, bark, rng)
			else:
				_deciduous_foliage(im, blobs, cx, is_oak, leaf_deep, leaf_d, leaf_m, leaf_l, leaf_hi, rng)
				if sea == 0:
					FloraArtExt._buds(im, blobs, rng)
			# 6) Détails : écorce striée, racines moussues, grappes de feuilles, fruits / chatons
			FloraArtExt._bark_marks(im, Vector2(34.0, 77.0), Vector2(cx, 40.0), 4.2 if is_oak else 3.0,
					bark, 16 if is_oak else 7, rng)
			if is_oak:
				FloraArtExt._moss(im, 34.0, 77.0, 6.0, rng)
				if sea == 1 or sea == 2:
					for i in 5:   # glands
						_aa_circle(im, cx + rng.randf_range(-15.0, 15.0), 30.0 + rng.randf_range(-8.0, 10.0), 0.9, Color("#c8a050"))
			elif sea == 0:
				for i in 6:   # chatons dorés
					var kx := cx + rng.randf_range(-13.0, 13.0)
					var ky := 26.0 + rng.randf_range(-8.0, 10.0)
					_aa_capsule(im, Vector2(kx, ky), Vector2(kx + 0.3, ky + 3.4), 0.55, Color("#d8c870"))
			if sea != 3:
				for b in blobs:   # sous-feuillage sombre en bas de chaque grappe
					_aa_ellipse(im, float(b[0]) + 0.6, float(b[1]) + float(b[2]) * 0.72, float(b[2]) * 0.5, 1.4, leaf_deep)
			FloraArt.polish(im)
			_aa_outline(im, Color(0.09, 0.08, 0.05, 0.70), 1.1)

		Defs.P_BERRY:
			im = _img(48, 40)
			var d := Color("#2a4d1b")
			var m := Color("#3d6d29")
			var l := Color("#58903e")
			_aa_ellipse(im, 24, 26, 17.5, 10.5, d)
			_aa_circle(im, 14, 22, 8.5, d)
			_aa_circle(im, 34, 22, 8.5, d)
			_aa_ellipse(im, 23, 22, 15.0, 8.5, m)
			_aa_circle(im, 15, 19, 7.0, m)
			_aa_circle(im, 32, 19, 7.0, m)
			_aa_ellipse(im, 21, 16, 10.0, 6.0, l)
			_aa_circle(im, 15, 16, 4.5, l)
			for i in 10:
				var a := TAU * i / 10.0 + rng.randf_range(-0.2, 0.2)
				var rr := rng.randf_range(0.35, 0.85)
				var bx := 24.0 + cos(a) * 12.0 * rr
				var by := 21.0 + sin(a) * 7.0 * rr
				_aa_circle(im, bx, by, 2.3, Color("#a82838"))
				_aa_circle(im, bx - 0.5, by - 0.5, 1.5, Color("#db4252"))
				_aa_circle(im, bx - 0.9, by - 0.9, 0.65, Color(1, 0.9, 0.92, 0.85))
			FloraArt.polish(im)
			_aa_outline(im, Color(0.10, 0.11, 0.06, 0.68), 1.0)

		Defs.P_HEAL:
			im = _img(44, 44)
			var leaf := Color("#4e8040")
			var leaf_l := Color("#6ca358")
			for i in 7:
				var a := -PI * 0.85 + (PI * 0.7) * (float(i) / 6.0)
				var tip := Vector2(22, 34) + Vector2(cos(a), sin(a) * 1.15) * rng.randf_range(13.0, 17.0)
				_aa_capsule(im, Vector2(22, 35), tip, 1.9, leaf if i % 2 == 0 else leaf_l)
				if i % 2 == 1:
					_aa_circle(im, tip.x, tip.y, 2.2, Color("#d9a4c8"))
			# Fleur centrale
			for i in 6:
				var a := TAU * i / 6.0
				_aa_circle(im, 22 + cos(a) * 3.8, 17 + sin(a) * 3.8, 2.8, Color("#f2e4f4"))
			_aa_circle(im, 22, 17, 2.7, Color("#c75395"))
			_aa_circle(im, 21.3, 16.3, 1.1, Color("#f7d4ea"))
			_aa_outline(im, Color(0.10, 0.12, 0.07, 0.82), 1.1)

		Defs.P_GRASS:
			im = _img(36, 36)
			var base := Color("#5c7a34") if variant % 2 == 0 else Color("#6a883d")
			for i in 8:
				var bx := 7.0 + i * 3.0 + rng.randf_range(-1.2, 1.2)
				var gh := rng.randf_range(7.0, 15.0)
				var lean := rng.randf_range(-4.5, 4.5)
				_aa_capsule(im, Vector2(bx, 31), Vector2(bx + lean, 31 - gh), 0.75, base.darkened(0.12))
				_aa_capsule(im, Vector2(bx, 29), Vector2(bx + lean * 0.9, 31 - gh), 0.55, base.lightened(0.16))
			if variant % 5 == 3:
				for i in 3:
					var fx := rng.randf_range(9, 27)
					var fy := rng.randf_range(16, 25)
					_aa_circle(im, fx, fy, 2.0, Color("#f0ead4"))
					_aa_circle(im, fx, fy, 0.85, Color("#e0b83a"))
			elif variant % 5 == 4:
				var fx := rng.randf_range(11, 25)
				var fy := rng.randf_range(16, 24)
				_aa_circle(im, fx, fy, 1.8, Color("#c6a8e8"))
				_aa_circle(im, fx, fy, 0.7, Color("#f4e89a"))

		Defs.P_RICE:
			im = _img(44, 48)
			var frac := clampf(float(stage) / 4.0, 0.0, 1.0)
			var stem_c := Color("#5b8c38").lerp(Color("#b69f44"), clampf((stage - 1) / 3.0, 0.0, 1.0))
			var stem_hi := stem_c.lightened(0.18)
			var h_px := 5.0 + stage * 6.5
			if stage == 0:
				for i in 3:
					var x := 14.0 + i * 8.0
					_aa_capsule(im, Vector2(x, 42), Vector2(x + rng.randf_range(-1.5, 1.5), 35), 1.0, stem_hi)
			else:
				for i in 6:
					var x := 9.0 + i * 5.2
					var bend := (3.5 if stage >= 3 else 1.5) * (1.0 if i % 2 == 0 else -0.6)
					var top := Vector2(x + bend, 42.0 - h_px)
					_aa_capsule(im, Vector2(x, 43), top, 1.15, stem_c.darkened(0.18))
					_aa_capsule(im, Vector2(x, 42), top, 0.75, stem_hi)
					if stage >= 3:
						var grain := Color("#dbc363") if stage == 4 else Color("#b8b454")
						_aa_capsule(im, top, top + Vector2(bend * 0.7, 5.5), 2.1, grain)
						_aa_circle(im, top.x + 0.5, top.y + 1.0, 1.2, Color("#f2de88"))
			if stage > 0:
				_aa_outline(im, Color(0.11, 0.13, 0.06, 0.55 * frac + 0.2), 1.0)

		Defs.P_POTATO_PLANT:
			# Feuillage bas et touffu, tubercules affleurant le sol
			im = _img(44, 48)
			var leaf_c := Color("#3f7a2e").lerp(Color("#7a9c3a"), float(stage) / 4.0)
			var bush_r := 5.0 + stage * 2.6
			for i in 5 + stage * 2:
				var a := TAU * i / float(5 + stage * 2) + rng.randf_range(-0.2, 0.2)
				var cx := 22.0 + cos(a) * bush_r * rng.randf_range(0.55, 1.0)
				var cy := 36.0 - absf(sin(a)) * (3.0 + stage * 2.2)
				_aa_ellipse(im, cx, cy, rng.randf_range(3.2, 5.4), rng.randf_range(2.2, 3.6),
					_jitter(leaf_c, rng, 0.10))
			if stage >= 3:
				for pt in [Vector2(15, 41), Vector2(25, 42), Vector2(31, 40)]:
					_aa_ellipse(im, pt.x, pt.y, 2.8, 2.2, Color("#8a6a3c"))
					_aa_ellipse(im, pt.x, pt.y - 0.5, 2.0, 1.4, Color("#a5854f"))
			_aa_outline(im, Color(0.11, 0.13, 0.06, 0.6), 1.0)

		Defs.P_CORN_PLANT:
			# Grandes feuilles en arc, épis dorés à maturité
			im = _img(44, 56)
			var corn_c := Color("#4c8a30").lerp(Color("#8aa03e"), float(stage) / 4.0)
			var stem_h := 8.0 + stage * 8.0
			for i in 5:
				var x := 10.0 + i * 6.0
				var top := Vector2(x + rng.randf_range(-2.0, 2.0), 50.0 - stem_h * rng.randf_range(0.7, 1.0))
				_aa_capsule(im, Vector2(x, 50), top, 1.1, corn_c.darkened(0.15))
				var leaf_dir := 1.0 if i % 2 == 0 else -1.0
				var mid := Vector2(x, 50.0 - stem_h * 0.45)
				_aa_capsule(im, mid, mid + Vector2(leaf_dir * 6.5, -3.5), 1.3, corn_c.lightened(0.12))
				if stage >= 3:
					var cob := Color("#e8c448") if stage == 4 else Color("#c8b03e")
					_aa_capsule(im, top, top + Vector2(1.2, 7.0), 2.0, cob)
					_aa_capsule(im, top + Vector2(0.2, 2.0), top + Vector2(1.4, 4.0), 1.2, Color("#f2dc7a"))
			_aa_outline(im, Color(0.11, 0.13, 0.06, 0.6), 1.0)
		_:
			im = FloraArt.draw(def_id, stage, variant, rng, sea)   # flore des biomes
			if im == null:
				im = _img(32, 32)
				im.fill(Color.MAGENTA)
	_cache[key] = _tex(im)
	return _cache[key]

# ================================================================ BÂTIMENTS

static func building(def_id: String, blueprint := false, mask := 0, variant := 0) -> Texture2D:
	## mask : bitmask 4-voisins (N=1, E=2, S=4, W=8) pour raccorder murs et roches.
	var v_mod := posmod(variant, 4) if def_id in [Defs.ROCK, Defs.ORE_STEEL, Defs.B_WALL_WOOD, Defs.B_WALL_STONE] else 0
	var key := "b_hd2_%s_%d_%d_%d" % [def_id, int(blueprint), mask, v_mod]
	if _cache.has(key):
		return _cache[key]
	var im := _img(48, 48)
	var rng := _rng("b2_" + def_id + "_" + str(mask) + "_" + str(v_mod))
	var has_n := (mask & 1) != 0
	var has_e := (mask & 2) != 0
	var has_s := (mask & 4) != 0
	var has_w := (mask & 8) != 0

	match def_id:
		Defs.ROCK, Defs.ORE_STEEL:
			var is_ore := def_id == Defs.ORE_STEEL
			var base := Color("#696861") if not is_ore else Color("#5e6770")
			var dark := base.darkened(0.30)
			var mid := base
			var light := base.lightened(0.16)
			var rim_hi := base.lightened(0.28)
			# Emprise connectée sans couture : arrondi uniquement aux vrais coins convexes
			var x0 := 0.0 if has_w else 2.5
			var x1 := 48.0 if has_e else 45.5
			var y0 := 0.0 if has_n else 2.5
			var y1 := 48.0 if has_s else 45.5
			var r_nw := 8.5 if (not has_n and not has_w) else 0.0
			var r_ne := 8.5 if (not has_n and not has_e) else 0.0
			var r_sw := 8.5 if (not has_s and not has_w) else 0.0
			var r_se := 8.5 if (not has_s and not has_e) else 0.0
			_aa_rrect_corners(im, x0, y0, x1 - x0, y1 - y0, r_nw, r_ne, r_sw, r_se, dark)
			var in_x0 := x0 + (0.0 if has_w else 1.8)
			var in_y0 := y0 + (0.0 if has_n else 1.8)
			var in_x1 := x1 - (0.0 if has_e else 1.8)
			var in_y1 := y1 - (0.0 if has_s else 5.8)
			_aa_rrect_corners(im, in_x0, in_y0, maxf(1.0, in_x1 - in_x0), maxf(1.0, in_y1 - in_y0),
					maxf(0.0, r_nw - 1.8), maxf(0.0, r_ne - 1.8),
					maxf(0.0, r_sw - 1.8), maxf(0.0, r_se - 1.8), mid)
			# Plans rocheux doux et fissures intérieures (aucune couture aux bords)
			for i in 5:
				var cx := rng.randf_range(maxf(x0 + 7.0, 10.0), minf(x1 - 7.0, 38.0))
				var cy := rng.randf_range(maxf(y0 + 7.0, 10.0), minf(y1 - (9.0 if not has_s else 7.0), 38.0))
				var fac_c := light if i % 2 == 0 else mid.darkened(0.12)
				fac_c.a = 0.28
				_aa_ellipse(im, cx, cy, rng.randf_range(4.5, 8.5), rng.randf_range(2.8, 5.2), fac_c)
			# Falaise sud continue (volume 2.5D quand le bord sud est exposé)
			if not has_s:
				var cliff_h := 6.5
				_aa_rrect_corners(im, x0 + (0.0 if has_w else 1.0), y1 - cliff_h,
						x1 - x0 - (0.0 if has_w else 1.0) - (0.0 if has_e else 1.0),
						cliff_h, 0.0, 0.0, 4.5 if not has_w else 0.0, 4.5 if not has_e else 0.0,
						dark.darkened(0.12))
				for sx in range(int(x0) + 6, int(x1) - 4, 8):
					var jx := float(sx) + rng.randf_range(-1.2, 1.2)
					_aa_capsule(im, Vector2(jx, y1 - cliff_h + 1.0), Vector2(jx + 0.4, y1 - 1.5),
							0.65, dark.darkened(0.30))
				_aa_capsule(im, Vector2(x0 + (0.0 if has_w else 3.0), y1 - cliff_h),
						Vector2(x1 - (0.0 if has_e else 3.0), y1 - cliff_h),
						0.9, light.darkened(0.06))
			# Crête nord éclairée continue
			if not has_n:
				_aa_capsule(im, Vector2(x0 + (0.0 if has_w else 4.0), y0 + 2.4),
						Vector2(x1 - (0.0 if has_e else 4.0), y0 + 2.4), 1.3, rim_hi)
			if not has_w:
				_aa_capsule(im, Vector2(x0 + 2.4, y0 + (0.0 if has_n else 4.0)),
						Vector2(x0 + 2.4, y1 - (0.0 if has_s else 6.0)), 1.0, light)
			# Fissures minérales fines (intérieures)
			for i in (3 if (has_n and has_e and has_s and has_w) else 2):
				var p0 := Vector2(rng.randf_range(9, 36), rng.randf_range(9, 34))
				var p1 := p0 + Vector2(rng.randf_range(-8, 8), rng.randf_range(-4, 5))
				_aa_capsule(im, p0, p1, 0.55, Color(dark.r, dark.g, dark.b, 0.50))
				_aa_capsule(im, p0 + Vector2(-0.5, -0.7), p1 + Vector2(-0.5, -0.7), 0.35, Color(rim_hi.r, rim_hi.g, rim_hi.b, 0.25))
			if is_ore:
				# Filons métalliques brillants bien lisibles
				for i in 4:
					var p0 := Vector2(rng.randf_range(10, 32), rng.randf_range(10, 30))
					var p1 := p0 + Vector2(rng.randf_range(5, 11), rng.randf_range(-4, 4))
					_aa_capsule(im, p0, p1, 2.3, Color("#3b4652"))
					_aa_capsule(im, p0, p1, 1.4, Color("#9cb0c4"))
					_aa_capsule(im, p0, p0.lerp(p1, 0.65), 0.75, Color("#e8f2fa"))
			if not (has_n and has_e and has_s and has_w):
				_aa_outline(im, Color(0.09, 0.08, 0.07, 0.76), 1.1)

		Defs.B_WALL_WOOD:
			var wood := Color("#8e6435")
			var wood_d := Color("#5c3d1c")
			var wood_l := Color("#b88952")
			var x0 := 0.0 if has_w else 4.5
			var x1 := 48.0 if has_e else 43.5
			var y0 := 0.0 if has_n else 4.5
			var y1 := 48.0 if has_s else 43.5
			var r_nw := 2.5 if (not has_n and not has_w) else 0.0
			var r_ne := 2.5 if (not has_n and not has_e) else 0.0
			var r_sw := 2.5 if (not has_s and not has_w) else 0.0
			var r_se := 2.5 if (not has_s and not has_e) else 0.0
			_aa_rrect_corners(im, x0, y0, x1 - x0, y1 - y0, r_nw, r_ne, r_sw, r_se, wood_d)
			_aa_rrect_corners(im, x0 + (0.0 if has_w else 2.2), y0 + (0.0 if has_n else 2.2),
					x1 - x0 - (0.0 if has_w else 2.2) - (0.0 if has_e else 2.2),
					y1 - y0 - (0.0 if has_n else 2.2) - (0.0 if has_s else 4.5),
					maxf(0.0, r_nw - 0.7), maxf(0.0, r_ne - 0.7),
					maxf(0.0, r_sw - 0.7), maxf(0.0, r_se - 0.7), wood)
			for px in [12.0, 24.0, 36.0]:
				if px > x0 + 3.0 and px < x1 - 3.0:
					_aa_capsule(im, Vector2(px, y0 + 2.0), Vector2(px, y1 - 3.0), 0.65, wood_d)
			if not has_s:
				_aa_rrect_corners(im, x0 + (0.0 if has_w else 2.0), y1 - 5.5,
						x1 - x0 - (0.0 if has_w else 2.0) - (0.0 if has_e else 2.0),
						4.5, 0.0, 0.0, 1.2 if not has_w else 0.0, 1.2 if not has_e else 0.0,
						wood_d.lightened(0.08))
			if not has_n:
				_aa_capsule(im, Vector2(x0 + (0.0 if has_w else 3.0), y0 + 3.2),
						Vector2(x1 - (0.0 if has_e else 3.0), y0 + 3.2), 1.2, wood_l)
			if mask != 5 and mask != 10 and mask != 15:
				_aa_rrect(im, 15, 15, 18, 18, 2.5, wood_l.darkened(0.08))
				_aa_rrect(im, 17, 17, 14, 14, 1.8, wood)

		Defs.B_WALL_STONE:
			var st := Color("#8d8c84")
			var st_d := Color("#5b5b55")
			var st_l := Color("#b4b3a9")
			var x0 := 0.0 if has_w else 4.0
			var x1 := 48.0 if has_e else 44.0
			var y0 := 0.0 if has_n else 4.0
			var y1 := 48.0 if has_s else 44.0
			var r_nw := 2.5 if (not has_n and not has_w) else 0.0
			var r_ne := 2.5 if (not has_n and not has_e) else 0.0
			var r_sw := 2.5 if (not has_s and not has_w) else 0.0
			var r_se := 2.5 if (not has_s and not has_e) else 0.0
			_aa_rrect_corners(im, x0, y0, x1 - x0, y1 - y0, r_nw, r_ne, r_sw, r_se, st_d)
			_aa_rrect_corners(im, x0 + (0.0 if has_w else 2.0), y0 + (0.0 if has_n else 2.0),
					x1 - x0 - (0.0 if has_w else 2.0) - (0.0 if has_e else 2.0),
					y1 - y0 - (0.0 if has_n else 2.0) - (0.0 if has_s else 4.5),
					maxf(0.0, r_nw - 1.0), maxf(0.0, r_ne - 1.0),
					maxf(0.0, r_sw - 1.0), maxf(0.0, r_se - 1.0), st)
			for row in 3:
				var ry := 4.0 + row * 14.0
				if ry > y0 + 2.0 and ry < y1 - 3.0:
					_aa_capsule(im, Vector2(x0 + (0.0 if has_w else 2.0), ry),
							Vector2(x1 - (0.0 if has_e else 2.0), ry), 0.7, st_d)
				var off := 0.0 if row % 2 == 0 else 12.0
				for bx in [off + 12.0, off + 36.0]:
					var bxx := fposmod(bx, 48.0)
					if bxx > x0 + 3.0 and bxx < x1 - 3.0:
						_aa_capsule(im, Vector2(bxx, maxf(y0 + 2.0, ry)), Vector2(bxx, minf(y1 - 3.0, ry + 13.0)), 0.7, st_d)
			if not has_s:
				_aa_rrect_corners(im, x0 + (0.0 if has_w else 2.0), y1 - 5.0,
						x1 - x0 - (0.0 if has_w else 2.0) - (0.0 if has_e else 2.0),
						4.0, 0.0, 0.0, 1.0 if not has_w else 0.0, 1.0 if not has_e else 0.0,
						st_d.lightened(0.08))
			if not has_n:
				_aa_capsule(im, Vector2(x0 + (0.0 if has_w else 3.0), y0 + 3.0),
						Vector2(x1 - (0.0 if has_e else 3.0), y0 + 3.0), 1.3, st_l)

		Defs.B_DOOR:
			# Cadre en bois massif + battant central + ferrure + poignée laiton
			_aa_rrect(im, 3, 2, 42, 44, 3.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 4, 2, 40, 42, 3.0, Color("#56391b"))
			_aa_rrect(im, 7, 5, 34, 36, 2.0, Color("#966c3b"))
			for y in [14.0, 23.0, 32.0]:
				_aa_capsule(im, Vector2(8, y), Vector2(40, y), 0.7, Color("#734f27"))
			_aa_capsule(im, Vector2(8, 7), Vector2(40, 7), 1.2, Color("#b88a52"))
			# Pentures en fer forgé
			_aa_rrect(im, 7, 10, 14, 3.5, 1.0, Color("#3f444a"))
			_aa_rrect(im, 7, 31, 14, 3.5, 1.0, Color("#3f444a"))
			# Poignée laiton
			_aa_circle(im, 34, 23, 3.2, Color("#56391b"))
			_aa_circle(im, 34, 23, 2.3, Color("#e8c362"))
			_aa_circle(im, 33.3, 22.3, 0.9, Color("#fff2b8"))

		Defs.B_FENCE:
			var f_wood := Color("#9a7a4e")
			var f_dark := Color("#5d4425")
			var f_light := Color("#be9966")
			# Traverses vers les voisins connectés
			if has_w:
				_aa_rrect(im, 0, 18, 24, 5, 1.0, f_dark)
				_aa_rrect(im, 0, 19, 24, 3, 0.8, f_wood)
				_aa_rrect(im, 0, 30, 24, 5, 1.0, f_dark)
				_aa_rrect(im, 0, 31, 24, 3, 0.8, f_wood)
			if has_e:
				_aa_rrect(im, 24, 18, 24, 5, 1.0, f_dark)
				_aa_rrect(im, 24, 19, 24, 3, 0.8, f_wood)
				_aa_rrect(im, 24, 30, 24, 5, 1.0, f_dark)
				_aa_rrect(im, 24, 31, 24, 3, 0.8, f_wood)
			if has_n:
				_aa_rrect(im, 21, 0, 6, 24, 1.0, f_dark)
				_aa_rrect(im, 22, 0, 4, 24, 0.8, f_wood)
			if has_s:
				_aa_rrect(im, 21, 24, 6, 24, 1.0, f_dark)
				_aa_rrect(im, 22, 24, 4, 24, 0.8, f_wood)
			if not (has_w or has_e or has_n or has_s):
				_aa_rrect(im, 8, 20, 32, 5, 1.0, f_dark)
				_aa_rrect(im, 8, 21, 32, 3, 0.8, f_wood)
			# Poteau central
			_aa_rrect(im, 18, 12, 12, 26, 2.5, f_dark)
			_aa_rrect(im, 19.5, 13.5, 9, 23, 2.0, f_wood)
			_aa_rrect(im, 20.5, 13.5, 7, 4, 1.2, f_light)

		Defs.B_FENCE_GATE:
			# Poteaux + battant à claire-voie + loquet
			_aa_rrect(im, 6, 12, 8, 26, 2.0, Color("#5d4425"))
			_aa_rrect(im, 34, 12, 8, 26, 2.0, Color("#5d4425"))
			_aa_rrect(im, 7, 13, 6, 24, 1.5, Color("#8a6a40"))
			_aa_rrect(im, 35, 13, 6, 24, 1.5, Color("#8a6a40"))
			for gy in [18.0, 25.0, 32.0]:
				_aa_rrect(im, 12, gy, 24, 4, 1.0, Color("#a88352"))
			_aa_capsule(im, Vector2(14, 17), Vector2(34, 34), 1.6, Color("#7a5c34"))
			_aa_circle(im, 32, 24, 2.0, Color("#d8b45a"))

		Defs.B_BED:
			# Ombre au sol
			_aa_rrect(im, 4, 6, 42, 40, 5.0, Color(0, 0, 0, 0.28))
			# Cadre bois + tête de lit
			_aa_rrect(im, 4, 4, 40, 39, 4.5, Color("#5d3e1d"))
			_aa_rrect(im, 6, 6, 36, 35, 3.0, Color("#8c6234"))
			# Drap crème
			_aa_rrect(im, 8, 8, 32, 31, 2.5, Color("#e8e2d5"))
			# Oreiller moelleux
			_aa_rrect(im, 9, 9, 15, 13, 3.5, Color("#d4cec0"))
			_aa_rrect(im, 10, 9.5, 13, 11, 3.0, Color("#faf8f2"))
			# Couverture rouge RimWorld avec pli
			_aa_rrect(im, 8, 21, 32, 18, 2.5, Color("#962626"))
			_aa_rrect(im, 8, 20, 32, 16, 2.5, Color("#be3535"))
			_aa_rrect(im, 8, 20, 32, 4, 1.5, Color("#db5252"))
			_aa_outline(im, Color(0.12, 0.08, 0.05, 0.78), 1.0)

		Defs.B_BED_PRISON:
			# Lit de prison : cadre bois, couverture orange, barreaux en tête
			_aa_rrect(im, 4, 6, 42, 40, 5.0, Color(0, 0, 0, 0.28))
			_aa_rrect(im, 4, 4, 40, 39, 4.5, Color("#5d3e1d"))
			_aa_rrect(im, 6, 6, 36, 35, 3.0, Color("#8c6234"))
			_aa_rrect(im, 8, 8, 32, 31, 2.5, Color("#e8e2d5"))
			_aa_rrect(im, 9, 9, 15, 13, 3.5, Color("#d4cec0"))
			_aa_rrect(im, 10, 9.5, 13, 11, 3.0, Color("#faf8f2"))
			# couverture orange captivité
			_aa_rrect(im, 8, 21, 32, 18, 2.5, Color("#a4560e"))
			_aa_rrect(im, 8, 20, 32, 16, 2.5, Color("#c06a20"))
			_aa_rrect(im, 8, 20, 32, 4, 1.5, Color("#d8843a"))
			# barreaux en tête de lit
			for bx in [12.0, 17.0, 22.0, 27.0, 32.0]:
				_aa_capsule(im, Vector2(bx, 10), Vector2(bx, 18), 1.1, Color("#5a6068"))
			_aa_capsule(im, Vector2(10, 14), Vector2(34, 14), 1.0, Color("#6d7580"))
			_aa_outline(im, Color(0.12, 0.08, 0.05, 0.78), 1.0)

		Defs.B_FIRE:
			# Lit de cendres chaudes + anneau de pierres de rivière + bûches croisées
			_aa_circle(im, 24, 25, 18.0, Color(0, 0, 0, 0.25))
			_aa_circle(im, 24, 24, 12.0, Color("#2c2520"))
			_aa_circle(im, 24, 24, 7.5, Color("#6e321a"))
			_aa_circle(im, 24, 24, 4.0, Color("#c7561e"))
			for i in 10:
				var a := TAU * i / 10.0
				var sx := 24.0 + cos(a) * 15.0
				var sy := 24.0 + sin(a) * 15.0
				var st_c := Color("#8a8880") if i % 2 == 0 else Color("#727069")
				_aa_circle(im, sx, sy, 4.8, st_c.darkened(0.25))
				_aa_circle(im, sx - 0.5, sy - 0.7, 3.8, st_c)
				_aa_circle(im, sx - 1.2, sy - 1.4, 1.6, st_c.lightened(0.22))
			_aa_capsule(im, Vector2(13, 30), Vector2(35, 18), 2.5, Color("#4a301a"))
			_aa_capsule(im, Vector2(35, 30), Vector2(13, 18), 2.5, Color("#5c3d22"))
			_aa_capsule(im, Vector2(17, 29), Vector2(30, 21), 1.4, Color("#8a4b24"))

		Defs.B_TABLE:
			_aa_rrect(im, 4, 6, 42, 40, 4.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 3, 3, 42, 40, 4.0, Color("#5d3e1d"))
			_aa_rrect(im, 5, 5, 38, 36, 3.0, Color("#9e733e"))
			_aa_rrect(im, 5, 5, 38, 5, 2.0, Color("#be9157"))
			# Lignes de planches
			for y in [16.0, 25.0, 34.0]:
				_aa_capsule(im, Vector2(6, y), Vector2(42, y), 0.65, Color("#7c562c"))
			_aa_outline(im, Color(0.12, 0.08, 0.05, 0.75), 1.0)

		Defs.B_STOOL:
			_aa_circle(im, 24, 26, 14.0, Color(0, 0, 0, 0.28))
			_aa_circle(im, 24, 24, 13.5, Color("#5d3e1d"))
			_aa_circle(im, 24, 23, 11.8, Color("#966c3b"))
			_aa_circle(im, 22, 21, 7.2, Color("#b0834d"))
			_aa_circle(im, 24, 23, 3.0, Color("#7d572d"))

		Defs.B_POOL:
			# Table de billard : tapis vert, bandes bois, six poches, boules
			_aa_rrect(im, 3, 8, 42, 34, 5.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 2, 5, 44, 36, 5.0, Color("#4a3018"))
			_aa_rrect(im, 5, 8, 38, 30, 3.5, Color("#2e7d4f"))
			_aa_rrect(im, 5, 8, 38, 5, 2.0, Color("#3d9a63"))
			# poches
			for pocket in [Vector2(9, 12), Vector2(39, 12), Vector2(9, 34),
					Vector2(39, 34), Vector2(24, 10), Vector2(24, 36)]:
				_aa_circle(im, pocket.x, pocket.y, 2.6, Color("#1a1410"))
			# boules
			_aa_circle(im, 17, 22, 2.4, Color("#efe8dc"))
			_aa_circle(im, 24, 24, 2.4, Color("#e8b448"))
			_aa_circle(im, 31, 20, 2.4, Color("#c23b2e"))
			_aa_circle(im, 28, 29, 2.4, Color("#3a62a8"))
			_aa_outline(im, Color(0.10, 0.08, 0.05, 0.75), 1.0)

		Defs.B_CHESS:
			# Échiquier : plateau damier sur pieds + pièces opposées
			_aa_rrect(im, 5, 10, 38, 30, 3.0, Color(0, 0, 0, 0.28))
			_aa_rrect(im, 4, 7, 40, 32, 3.0, Color("#5d3e1d"))
			var light_sq := Color("#cfc7b2")
			var dark_sq := Color("#6e6152")
			for cy in 4:
				for cx in 5:
					var sq_c := light_sq if (cx + cy) % 2 == 0 else dark_sq
					_aa_rrect(im, 7.0 + cx * 6.8, 9.0 + cy * 7.0, 6.8, 7.0, 0.5, sq_c)
			# pièces : deux camps
			_aa_capsule(im, Vector2(13, 17), Vector2(13, 12), 2.2, Color("#e8e0d0"))
			_aa_circle(im, 13, 11, 2.0, Color("#efe8dc"))
			_aa_capsule(im, Vector2(35, 31), Vector2(35, 26), 2.2, Color("#3a342c"))
			_aa_circle(im, 35, 25, 2.0, Color("#2c261e"))
			_aa_outline(im, Color(0.10, 0.08, 0.05, 0.75), 1.0)

		Defs.B_TV:
			# Télévision : caisse bois, écran bleuté, antennes
			_aa_rrect(im, 6, 14, 36, 26, 3.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 5, 12, 38, 28, 3.0, Color("#3d3a34"))
			_aa_rrect(im, 8, 15, 32, 20, 2.0, Color("#14161a"))
			_aa_rrect(im, 9, 16, 30, 17, 1.5, Color("#3f6d8e"))
			_aa_rrect(im, 9, 16, 30, 6, 1.5, Color("#6b9bc0"))
			_aa_capsule(im, Vector2(20, 12), Vector2(16, 5), 1.1, Color("#8a8880"))
			_aa_capsule(im, Vector2(28, 12), Vector2(33, 5), 1.1, Color("#8a8880"))
			# boutons
			_aa_circle(im, 13, 37, 1.4, Color("#c9a44a"))
			_aa_circle(im, 18, 37, 1.4, Color("#8f8a80"))
			_aa_outline(im, Color(0.10, 0.10, 0.10, 0.8), 1.0)

		Defs.B_RESEARCH:
			# Banc de recherche : pupitre, manuscrits, lunette, fioles
			_aa_rrect(im, 3, 16, 42, 26, 4.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 2, 12, 44, 30, 4.0, Color("#4a3a5c"))
			_aa_rrect(im, 4, 14, 40, 24, 3.0, Color("#7a6a9a"))
			_aa_rrect(im, 4, 14, 40, 5, 2.0, Color("#9584b8"))
			# plateau de travail clair
			_aa_rrect(im, 7, 21, 34, 15, 2.0, Color("#c8bfa8"))
			# manuscrit ouvert
			_aa_rrect(im, 10, 23, 14, 10, 1.5, Color("#efe8d4"))
			_aa_capsule(im, Vector2(17, 28), Vector2(17, 28), 0.8, Color("#8a8068"))
			for ly in [25.0, 27.5, 30.0]:
				_aa_capsule(im, Vector2(11, ly), Vector2(17, ly), 0.5, Color("#6a6048"))
			_aa_capsule(im, Vector2(17, 24), Vector2(23, 24), 0.5, Color("#5a5038"))
			# fioles
			for fx in [27.0, 31.0, 35.0]:
				_aa_capsule(im, Vector2(fx, 33), Vector2(fx, 27), 1.6, Color("#9adcf0"))
				_aa_capsule(im, Vector2(fx, 33), Vector2(fx, 30.5), 1.3, Color("#4aa8c8"))
			# lunette de brassage
			_aa_capsule(im, Vector2(38, 26), Vector2(33, 22), 1.1, Color("#b0a8c8"))
			_aa_circle(im, 32.5, 21.5, 1.6, Color("#d8d2e8"))
			_aa_outline(im, Color(0.13, 0.10, 0.18, 0.8), 1.0)

		Defs.B_CABLE:
			# Câble au sol : gaine sombre raccordée aux voisins (mask 4-voisins)
			var cb := Color("#39445a")
			var cl := Color("#5e6c86")
			var cx := 24.0
			var cy := 24.0
			var ends: Array = []
			if has_n:
				ends.append([Vector2(cx, cy), Vector2(cx, 0)])
			if has_e:
				ends.append([Vector2(cx, cy), Vector2(48, cy)])
			if has_s:
				ends.append([Vector2(cx, cy), Vector2(cx, 48)])
			if has_w:
				ends.append([Vector2(cx, cy), Vector2(0, cy)])
			if ends.is_empty():
				ends.append([Vector2(cx, cy), Vector2(cx + 6, cy - 6)])
			for e in ends:
				_aa_capsule(im, e[0], e[1], 2.6, cb)
				_aa_capsule(im, e[0], e[1], 1.2, cl)
			# boîtier de jonction
			_aa_rrect(im, 19, 19, 10, 10, 2.0, Color("#2c3448"))
			_aa_rrect(im, 21, 21, 6, 6, 1.5, cl.lightened(0.25))

		Defs.B_GENERATOR:
			# Générateur à bois : chaudière rivetée, tuyau d'échappement, bûches
			_aa_rrect(im, 4, 15, 40, 28, 3.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 5, 14, 38, 28, 3.0, Color("#6b5136"))
			_aa_rrect(im, 7, 16, 34, 22, 2.5, Color("#a8845a"))
			for ry in [22.0, 29.0]:
				_aa_capsule(im, Vector2(8, ry), Vector2(40, ry), 0.8, Color("#7a5f3e"))
			# rivets
			for px in [11.0, 24.0, 37.0]:
				_aa_circle(im, px, 19, 1.0, Color("#d8c8a8"))
			# échappement
			_aa_rrect(im, 30, 4, 7, 12, 2.5, Color("#4c4a46"))
			_aa_ellipse(im, 33.5, 4, 4.4, 2.2, Color("#3a3835"))
			# bûches en réserve
			for ly in [36.0, 40.0]:
				_aa_capsule(im, Vector2(12, ly), Vector2(20, ly), 2.0, Color("#8a6134"))
				_aa_capsule(im, Vector2(12, ly), Vector2(20, ly), 0.8, Color("#c89a5e"))
			_aa_outline(im, Color(0.14, 0.10, 0.06, 0.85), 1.1)

		Defs.B_WIND:
			# Éolienne : mât élancé, nacelle, trois pales
			_aa_capsule(im, Vector2(24, 44), Vector2(24, 14), 2.6, Color("#aab6c2"))
			_aa_capsule(im, Vector2(24, 44), Vector2(24, 14), 1.2, Color("#dce6ee"))
			_aa_ellipse(im, 24, 43, 5.0, 2.6, Color("#8b98a6"))
			_aa_rrect(im, 20, 9, 9, 8, 2.5, Color("#cdd8e2"))
			for ang in [-0.5, 1.6, 2.7]:
				var p2 := Vector2(24, 12) + Vector2(cos(ang), sin(ang)) * 15.0
				_aa_capsule(im, Vector2(24, 12), p2, 2.2, Color("#e8eef4"))
				_aa_capsule(im, Vector2(24, 12), p2, 0.9, Color("#b6c4d0"))
			_aa_circle(im, 24, 12, 2.4, Color("#7a8a96"))
			_aa_outline(im, Color(0.12, 0.14, 0.18, 0.8), 1.0)

		Defs.B_BATTERY:
			# Accumulateur : caisson sombre, jauge de charge, bornes
			_aa_rrect(im, 5, 12, 38, 30, 3.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 6, 13, 36, 28, 3.0, Color("#2c3840"))
			_aa_rrect(im, 8, 15, 32, 24, 2.5, Color("#3e4e56"))
			# jauge
			_aa_rrect(im, 11, 20, 26, 12, 1.5, Color("#222c32"))
			for i in 4:
				_aa_rrect(im, 12 + i * 6.5, 22, 5, 8, 1.0,
					Color("#ffd24a") if i < 3 else Color("#5e6a72"))
			# bornes laiton
			_aa_rrect(im, 12, 8, 5, 6, 1.5, Color("#c8a44a"))
			_aa_rrect(im, 31, 8, 5, 6, 1.5, Color("#c8a44a"))
			_aa_outline(im, Color(0.06, 0.08, 0.10, 0.9), 1.1)

		Defs.B_LAMP:
			# Lampe sur pied : pied lourd, tige, abat-jour diffus allumé
			_aa_ellipse(im, 24, 42, 7.5, 3.2, Color("#4a4438"))
			_aa_capsule(im, Vector2(24, 42), Vector2(24, 22), 1.6, Color("#6a6456"))
			_aa_rrect(im, 14, 8, 20, 15, 6.0, Color("#e8d890"))
			_aa_rrect(im, 16, 10, 16, 11, 4.5, Color("#fff4c0"))
			_aa_capsule(im, Vector2(15, 22), Vector2(33, 22), 1.4, Color("#8a8272"))
			_aa_circle(im, 24, 16, 2.2, Color.WHITE)
			_aa_outline(im, Color(0.15, 0.13, 0.08, 0.8), 1.0)

		Defs.B_DOOR_AUTO:
			# Porte automatique : battant métal + capteur lumineux en haut
			_aa_rrect(im, 3, 2, 42, 44, 3.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 4, 2, 40, 42, 3.0, Color("#43505c"))
			_aa_rrect(im, 7, 5, 34, 36, 2.0, Color("#6a7a86"))
			for y in [12.0, 21.0, 30.0]:
				_aa_capsule(im, Vector2(8, y), Vector2(40, y), 0.7, Color("#55616c"))
			_aa_capsule(im, Vector2(8, 7), Vector2(40, 7), 1.2, Color("#8fa0ac"))
			# voyant du capteur
			_aa_circle(im, 24, 10, 2.0, Color("#57e07a"))
			_aa_circle(im, 23.4, 9.4, 0.7, Color("#d2ffd9"))
			_aa_outline(im, Color(0.08, 0.10, 0.12, 0.85), 1.1)

		Defs.B_HEATER:
			# Chauffage : radiateur à ailettes, lueur orangée
			_aa_rrect(im, 4, 14, 40, 26, 3.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 5, 15, 38, 24, 3.0, Color("#8a4a2a"))
			_aa_rrect(im, 7, 17, 34, 20, 2.0, Color("#d07a4a"))
			for fx in [12.0, 18.0, 24.0, 30.0, 36.0]:
				_aa_capsule(im, Vector2(fx, 20), Vector2(fx, 34), 1.5, Color("#e8a468"))
			# lueur chaude au-dessus
			_aa_ellipse(im, 24, 12, 12.0, 3.5, Color(1.0, 0.65, 0.3, 0.28))
			_aa_outline(im, Color(0.16, 0.07, 0.04, 0.85), 1.1)

		Defs.B_COOLER:
			# Climatiseur : caisson ventillé, grille bleutée
			_aa_rrect(im, 4, 12, 40, 28, 3.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 5, 13, 38, 26, 3.0, Color("#3c5468"))
			_aa_rrect(im, 7, 15, 34, 22, 2.5, Color("#6ab0c8"))
			# hélice
			_aa_circle(im, 18, 24, 7.5, Color("#2a4258"))
			for ang in [0.4, 2.5, 4.6]:
				var b2 := Vector2(18, 24) + Vector2(cos(ang), sin(ang)) * 6.5
				_aa_capsule(im, Vector2(18, 24), b2, 1.8, Color("#a8d8e8"))
			_aa_circle(im, 18, 24, 1.6, Color("#e8f6fc"))
			# grilles d'extraction froide
			for gy in [18.0, 23.0, 28.0, 33.0]:
				_aa_capsule(im, Vector2(29, gy), Vector2(38, gy), 1.0, Color("#9adcf0"))
			_aa_outline(im, Color(0.05, 0.10, 0.14, 0.85), 1.1)

		Defs.B_FRIDGE:
			# Réfrigérateur : armoire blanche, poignée, givre
			_aa_rrect(im, 5, 4, 38, 41, 3.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 6, 4, 36, 40, 3.0, Color("#9aa8b0"))
			_aa_rrect(im, 8, 6, 32, 36, 2.5, Color("#d8e2e8"))
			# porte + charnière
			_aa_capsule(im, Vector2(24, 6), Vector2(24, 42), 0.8, Color("#aebcc4"))
			_aa_rrect(im, 12, 10, 3, 12, 1.2, Color("#5e6c74"))
			_aa_rrect(im, 12, 26, 3, 12, 1.2, Color("#5e6c74"))
			# givre
			for fx in [16.0, 21.0, 28.0, 33.0]:
				_aa_circle(im, fx, 14 + fposmod(fx, 9.0), 1.0, Color(0.75, 0.92, 1.0, 0.65))
			_aa_outline(im, Color(0.10, 0.13, 0.16, 0.85), 1.1)

		Defs.B_TURRET:
			# Tourelle : socle blindé, tourelle orientable, canon
			_aa_ellipse(im, 24, 38, 13.0, 5.5, Color("#4c5660"))
			_aa_ellipse(im, 24, 36, 12.0, 5.0, Color("#7a8a96"))
			_aa_circle(im, 24, 28, 8.0, Color("#5e6c78"))
			_aa_circle(im, 24, 28, 6.0, Color("#8b9aa6"))
			# canon vers le haut-droite + bouclier
			_aa_rrect(im, 26, 8, 6, 22, 2.0, Color("#4c5660"))
			_aa_circle(im, 29, 7, 3.0, Color("#39434e"))
			_aa_circle(im, 29, 7, 1.6, Color("#5e6c78"))
			_aa_rrect(im, 21, 20, 14, 4, 2.0, Color("#39434e"))
			# voyant prêt à tirer
			_aa_circle(im, 19, 25, 1.6, Color("#e0563c"))
			_aa_outline(im, Color(0.08, 0.10, 0.12, 0.9), 1.1)

		Defs.B_HYDRO:
			# Bassin hydroponique : bac d'eau, radeaux de culture, bulles
			_aa_rrect(im, 3, 12, 42, 30, 3.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 4, 13, 40, 28, 3.0, Color("#3c5a54"))
			_aa_rrect(im, 6, 15, 36, 24, 2.5, Color("#5aa89a"))
			# eau
			_aa_rrect(im, 8, 17, 32, 20, 2.0, Color("#4a9ac0"))
			# radeaux avec plants
			for rx in [12.0, 24.0, 36.0]:
				_aa_rrect(im, rx - 4, 19, 8, 16, 1.5, Color("#c8bfa8"))
				_aa_ellipse(im, rx, 19, 3.2, 1.8, Color("#6ac06a"))
				_aa_capsule(im, Vector2(rx, 21), Vector2(rx, 26), 0.8, Color("#4a9a4a"))
			# bulles
			for i in 3:
				_aa_circle(im, 10.0 + i * 2.2, 30.0 + i * 1.6, 0.8,
					Color(0.85, 0.97, 1.0, 0.7))
			_aa_outline(im, Color(0.05, 0.12, 0.10, 0.85), 1.1)

		Defs.B_HIVE:
			# Ruche d'insectes organique cireuse + alvéoles sombres
			_aa_ellipse(im, 24, 34, 17.0, 9.0, Color(0, 0, 0, 0.30))
			_aa_ellipse(im, 24, 28, 15.0, 12.0, Color("#8a7438"))
			_aa_ellipse(im, 24, 21, 12.0, 11.0, Color("#b69b4e"))
			_aa_ellipse(im, 23, 14, 7.5, 6.5, Color("#d4b868"))
			for hx in [Vector2(18, 22), Vector2(28, 20), Vector2(23, 28), Vector2(17, 30), Vector2(30, 29)]:
				_aa_circle(im, hx.x, hx.y, 2.8, Color("#3e3116"))
				_aa_circle(im, hx.x, hx.y, 1.6, Color("#1f180b"))
			_aa_outline(im, Color(0.14, 0.11, 0.04, 0.90), 1.2)

		Defs.B_SARCOPHAGUS:
			# Sarcophage ancien : dalle sculptée en pierre moussue + reliefs dorés
			_aa_rrect(im, 8, 6, 32, 36, 4.0, Color("#5e636a"))
			_aa_rrect(im, 10, 8, 28, 32, 3.0, Color("#858b94"))
			_aa_rrect(im, 14, 12, 20, 24, 2.0, Color("#6e747c"))
			_aa_capsule(im, Vector2(24, 15), Vector2(24, 33), 1.4, Color("#c8a84e"))
			_aa_capsule(im, Vector2(18, 21), Vector2(30, 21), 1.3, Color("#c8a84e"))
			_aa_outline(im, Color(0.10, 0.11, 0.12, 0.90), 1.2)

		Defs.B_SCULPTURE:
			# Sculpture en pierre taillée sur socle de bois
			_aa_rrect(im, 11, 32, 26, 11, 2.5, Color("#7a5530"))
			_aa_rrect(im, 14, 30, 20, 4, 1.5, Color("#9a7044"))
			_aa_ellipse(im, 24, 21, 9.0, 12.0, Color("#c6beb0"))
			_aa_ellipse(im, 21, 16, 5.0, 7.0, Color("#e0d8c8"))
			_aa_circle(im, 27, 13, 4.2, Color("#dcd4c4"))
			_aa_outline(im, Color(0.12, 0.10, 0.08, 0.88), 1.2)

		# --- vague 12 : minage profond, géothermie et hydraulique
		Defs.B_GROUND_SCANNER:
			# Boîtier radar : socle, écran verdâtre et antenne
			_aa_rrect(im, 8, 16, 32, 26, 3.0, Color("#3e4e58"))
			_aa_rrect(im, 10, 18, 28, 22, 2.5, Color("#5a7484"))
			_aa_rrect(im, 13, 21, 22, 12, 1.6, Color("#1e2c22"))
			_aa_capsule(im, Vector2(16, 27), Vector2(31, 21), 0.9, Color("#6cff8a"))
			_aa_circle(im, 24, 13, 3.4, Color("#a8c8d8"))
			_aa_capsule(im, Vector2(24, 16), Vector2(24, 8), 1.1, Color("#c8d8e0"))
			_aa_arc(im, Vector2(24, 8), 6.0, 3.4, 5.9, 10, Color(0.7, 0.9, 1.0, 0.8), 0.8)
			_aa_outline(im, Color(0.08, 0.10, 0.12, 0.9), 1.1)

		Defs.B_DEEP_DRILL:
			# Derrick métallique et tige de forage
			_aa_rrect(im, 6, 34, 36, 9, 2.0, Color("#4a4038"))
			_aa_capsule(im, Vector2(12, 36), Vector2(24, 6), 2.4, Color("#8a7250"))
			_aa_capsule(im, Vector2(36, 36), Vector2(24, 6), 2.4, Color("#8a7250"))
			_aa_capsule(im, Vector2(24, 8), Vector2(24, 34), 2.6, Color("#b8c0c8"))
			_aa_rrect(im, 18, 20, 12, 5, 1.2, Color("#c8a84e"))
			_aa_circle(im, 24, 8, 3.0, Color("#d8b45a"))
			_aa_ellipse(im, 24, 40, 16.0, 3.6, Color("#2a2420"))
			_aa_outline(im, Color(0.10, 0.08, 0.06, 0.9), 1.1)

		Defs.B_LONG_SCANNER:
			# Grande antenne parabolique orientée vers le ciel
			_aa_rrect(im, 12, 36, 24, 8, 2.0, Color("#3e4a56"))
			_aa_capsule(im, Vector2(24, 38), Vector2(24, 20), 2.4, Color("#7a8a96"))
			_aa_ellipse(im, 27, 16, 13.0, 8.5, Color("#5a7ac8"))
			_aa_ellipse(im, 27, 15, 10.5, 6.4, Color("#a8c2e8"))
			_aa_capsule(im, Vector2(27, 16), Vector2(35, 9), 0.9, Color("#e8f0f8"))
			_aa_circle(im, 36, 8, 2.2, Color("#ffffff"))
			_aa_arc(im, Vector2(36, 8), 6.0, 0.2, 2.6, 10, Color(0.7, 0.85, 1.0, 0.6), 0.8)
			_aa_outline(im, Color(0.08, 0.10, 0.14, 0.9), 1.1)

		Defs.B_MOISTURE_PUMP:
			# Pompe à humidité : cuve, tuyau et gouttes
			_aa_rrect(im, 10, 18, 28, 24, 3.0, Color("#3c5a54"))
			_aa_rrect(im, 12, 20, 24, 20, 2.5, Color("#5aa89a"))
			_aa_capsule(im, Vector2(36, 24), Vector2(44, 34), 2.0, Color("#8aa8a0"))
			_aa_circle(im, 44, 35, 2.0, Color("#4a9ac0"))
			_aa_circle(im, 40, 40, 1.4, Color(0.55, 0.8, 0.95, 0.85))
			_aa_rrect(im, 15, 23, 18, 5, 1.2, Color("#1e2c28"))
			_aa_capsule(im, Vector2(17, 25), Vector2(31, 25), 0.7, Color("#9ce0d0"))
			_aa_circle(im, 24, 12, 3.0, Color("#8ac8c0"))
			_aa_outline(im, Color(0.05, 0.12, 0.10, 0.9), 1.1)

		Defs.B_BRIDGE:
			# Tablier de planches sur l'eau
			_aa_rrect(im, 0, 8, 48, 32, 2.0, Color(0.22, 0.36, 0.48, 0.55))
			for by in [11.0, 18.0, 25.0, 32.0]:
				_aa_rrect(im, 1, by, 46, 5, 1.0, Color("#8a6134"))
				_aa_rrect(im, 1, by, 46, 2, 0.8, Color("#b3844e"))
			_aa_rrect(im, 2, 8, 3, 32, 0.8, Color("#5d3e1d"))
			_aa_rrect(im, 43, 8, 3, 32, 0.8, Color("#5d3e1d"))
			_aa_outline(im, Color(0.15, 0.12, 0.08, 0.85), 1.0)

		Defs.B_WATERMILL:
			# Roue à aubes au-dessus d'une eau vive
			_aa_rrect(im, 14, 10, 20, 28, 2.0, Color("#7a5a38"))
			_aa_circle(im, 24, 24, 15.0, Color("#5d3e1d"))
			_aa_circle(im, 24, 24, 12.5, Color("#9a713d"))
			for i in 8:
				var a := TAU * float(i) / 8.0
				_aa_capsule(im, Vector2(24, 24), Vector2(24 + cos(a) * 13.0, 24 + sin(a) * 13.0),
					1.3, Color("#c8a870"))
			_aa_circle(im, 24, 24, 3.4, Color("#4a3a22"))
			_aa_ellipse(im, 24, 43, 20.0, 4.0, Color("#3b6a9a"))
			_aa_outline(im, Color(0.12, 0.09, 0.06, 0.9), 1.1)

		Defs.B_STEAM_TURBINE:
			# Dôme de turbine sur bouche géothermique, souffle de vapeur
			_aa_ellipse(im, 24, 42, 17.0, 4.0, Color(0.18, 0.16, 0.14, 0.7))
			_aa_rrect(im, 12, 26, 24, 15, 3.0, Color("#8a7458"))
			_aa_rrect(im, 14, 28, 20, 11, 2.0, Color("#c8a870"))
			_aa_ellipse(im, 24, 24, 12.0, 9.0, Color("#d8b06a"))
			_aa_ellipse(im, 23, 21, 8.0, 5.5, Color("#f0dc9a"))
			_aa_capsule(im, Vector2(24, 16), Vector2(24, 6), 1.2, Color("#e8e4dc"))
			for i in 3:
				_aa_circle(im, 20.0 + i * 5.0, 6.0 - i * 1.5, 2.6 - i * 0.4,
					Color(0.92, 0.94, 0.96, 0.55 - i * 0.12))
			_aa_outline(im, Color(0.12, 0.09, 0.06, 0.9), 1.1)

		# --- vague 13 : défense active
		Defs.B_IED_INCENDIARY, Defs.B_IED_EMP, Defs.B_IED_FIREFOAM, Defs.B_IED_ANTIGRAIN, Defs.B_IED_SMOKE:
			# Petite plaque de piège : rondelle métallique, voyant coloré par type
			var tint := Color("#b04a2a")
			match def_id:
				Defs.B_IED_EMP: tint = Color("#6a8ac8")
				Defs.B_IED_FIREFOAM: tint = Color("#7ac0c8")
				Defs.B_IED_ANTIGRAIN: tint = Color("#c8c86a")
				Defs.B_IED_SMOKE: tint = Color("#8a9aa8")
			_aa_ellipse(im, 24, 30, 15.0, 11.0, Color(0, 0, 0, 0.28))
			_aa_circle(im, 24, 26, 13.0, Color("#4a4e52"))
			_aa_circle(im, 24, 26, 10.5, Color("#6a7076"))
			_aa_circle(im, 24, 26, 4.2, tint)
			_aa_circle(im, 22, 23, 1.6, tint.lightened(0.45))
			for i in 6:
				var a := TAU * float(i) / 6.0
				_aa_circle(im, 24 + cos(a) * 8.0, 26 + sin(a) * 8.0, 1.1, Color("#2e3236"))
			_aa_outline(im, Color(0.08, 0.09, 0.10, 0.9), 1.1)

		Defs.B_MORTAR:
			# Mortier : base circulaire, tube incliné et obus prêt
			_aa_ellipse(im, 24, 38, 15.0, 6.0, Color(0, 0, 0, 0.30))
			_aa_circle(im, 24, 34, 12.0, Color("#4c5258"))
			_aa_circle(im, 24, 33, 9.5, Color("#6a7264"))
			_aa_capsule(im, Vector2(20, 34), Vector2(33, 10), 4.2, Color("#3a4046"))
			_aa_capsule(im, Vector2(20, 32), Vector2(32, 10), 2.6, Color("#7a8274"))
			_aa_circle(im, 33, 9, 3.0, Color("#2e3438"))
			_aa_rrect(im, 13, 30, 7, 5, 1.2, Color("#b8a26a"))
			_aa_outline(im, Color(0.08, 0.09, 0.08, 0.9), 1.1)

		Defs.B_FIREFOAM_POPPER:
			# Éteigneur : bonbonne de mousse avec buse et voyant vert
			_aa_ellipse(im, 24, 40, 14.0, 4.5, Color(0, 0, 0, 0.28))
			_aa_rrect(im, 12, 12, 24, 28, 4.0, Color("#3e5a5e"))
			_aa_rrect(im, 14, 14, 20, 24, 3.0, Color("#7ac0c8"))
			_aa_rrect(im, 17, 17, 6, 16, 1.6, Color("#e8f6f8"))
			_aa_capsule(im, Vector2(24, 12), Vector2(24, 6), 2.0, Color("#4a5a5e"))
			_aa_circle(im, 24, 6, 2.6, Color("#3e4a4e"))
			_aa_circle(im, 30, 20, 1.8, Color("#6ae06a"))
			_aa_outline(im, Color(0.06, 0.12, 0.13, 0.9), 1.1)

		Defs.B_COMMS_CONSOLE:
			# Console de comms : pupitre, écran et antenne
			_aa_rrect(im, 8, 22, 32, 18, 2.5, Color("#3e4256"))
			_aa_rrect(im, 10, 24, 28, 14, 2.0, Color("#5a6284"))
			_aa_rrect(im, 13, 26, 22, 8, 1.2, Color("#1e2a3a"))
			_aa_capsule(im, Vector2(15, 30), Vector2(33, 28), 0.8, Color("#8ad8ff"))
			_aa_capsule(im, Vector2(24, 22), Vector2(24, 8), 1.4, Color("#9aa8c8"))
			_aa_circle(im, 24, 7, 2.6, Color("#c8d8ff"))
			_aa_arc(im, Vector2(24, 7), 5.5, 0.4, 2.7, 8, Color(0.7, 0.85, 1.0, 0.7), 0.8)
			_aa_outline(im, Color(0.08, 0.09, 0.14, 0.9), 1.1)

		Defs.B_SHELF:
			# Étagère (vague 15) : montants bois + 3 niveaux
			for lx in [7.0, 41.0]:
				_aa_rrect(im, lx - 2.5, 4, 5, 40, 1.5, Color("#6d4a24"))
				_aa_rrect(im, lx - 2.5, 4, 5, 38, 1.0, Color("#8a6134"))
			for ly in [10.0, 22.0, 34.0]:
				_aa_rrect(im, 8, ly - 2.0, 32, 5, 1.2, Color("#9a713d"))
				_aa_rrect(im, 8, ly - 2.0, 32, 2.0, 1.0, Color("#b98a52"))
				for bx in [13.0, 21.0, 29.0, 36.0]:
					_aa_rrect(im, bx - 2.0, ly - 7.0, 5, 5, 0.8,
						Color("#7a8a96") if int(bx) % 2 == 0 else Color("#c8a86a"))
			_aa_outline(im, Color(0.12, 0.08, 0.05, 0.78), 1.0)
		Defs.B_BED_MEDICAL:
			# Lit médical (vague 15) : cadre clinique + drap blanc + bande rouge
			_aa_rrect(im, 6, 4, 38, 40, 3.0, Color(0, 0, 0, 0.30))
			_aa_rrect(im, 5, 3, 38, 42, 3.0, Color("#5a6a72"))
			_aa_rrect(im, 7, 5, 34, 38, 2.5, Color("#d8e8e8"))
			_aa_rrect(im, 7, 7, 34, 12, 2.0, Color("#f2f8f8"))   # oreiller
			_aa_rrect(im, 7, 22, 34, 18, 2.0, Color("#c2d8dc"))
			for ry in [12.0, 30.0]:
				_aa_capsule(im, Vector2(6, ry), Vector2(6, ry + 8.0), 1.2, Color("#7a8a92"))
			_aa_rrect(im, 9, 38, 30, 3, 1.0, Color("#e05a5a"))
			_aa_rrect(im, 20, 33, 8, 10, 1.0, Color("#e05a5a"))
			_aa_outline(im, Color(0.08, 0.10, 0.10, 0.85), 1.0)
		Defs.B_VITALS_MONITOR:
			# Moniteur de vitaux (vague 15) : pied + écran à courbe cardiaque
			_aa_rrect(im, 16, 36, 16, 4, 1.5, Color("#4a5560"))
			_aa_capsule(im, Vector2(24, 38), Vector2(24, 24), 2.0, Color("#5a656e"))
			_aa_rrect(im, 6, 6, 36, 22, 3.0, Color("#2e3844"))
			_aa_rrect(im, 8, 8, 32, 18, 2.0, Color("#0e1822"))
			_aa_capsule(im, Vector2(11, 17), Vector2(16, 17), 0.9, Color("#5ac8a0"))
			_aa_capsule(im, Vector2(16, 17), Vector2(19, 11), 0.9, Color("#5ac8a0"))
			_aa_capsule(im, Vector2(19, 11), Vector2(22, 22), 0.9, Color("#5ac8a0"))
			_aa_capsule(im, Vector2(22, 22), Vector2(27, 14), 0.9, Color("#5ac8a0"))
			_aa_capsule(im, Vector2(27, 14), Vector2(37, 14), 0.9, Color("#5ac8a0"))
			_aa_circle(im, 11, 11, 1.4, Color("#e05a5a"))
			_aa_outline(im, Color(0.06, 0.08, 0.10, 0.9), 1.0)
		Defs.B_VENT:
			# Ventilation (vague 15) : grille à lamelles
			_aa_rrect(im, 6, 10, 36, 28, 3.0, Color(0, 0, 0, 0.25))
			_aa_rrect(im, 5, 9, 38, 30, 3.0, Color("#8a95a0"))
			_aa_rrect(im, 8, 12, 32, 24, 2.0, Color("#a8b0b8"))
			for ly in [15.0, 20.0, 25.0, 30.0]:
				_aa_rrect(im, 9, ly, 30, 3, 1.2, Color("#5e6870"))
				_aa_rrect(im, 9, ly, 30, 1.2, 0.8, Color("#d0d8dc"))
			_aa_outline(im, Color(0.08, 0.09, 0.12, 0.85), 1.0)
		_:
			im.fill(Color.MAGENTA)

	if not (def_id in [Defs.ROCK, Defs.ORE_STEEL, Defs.B_WALL_WOOD, Defs.B_WALL_STONE]):
		_shade(im, 0.06, 0.07)

	if blueprint:
		var w := im.get_width()
		var h := im.get_height()
		for y in h:
			for x in w:
				var c := im.get_pixel(x, y)
				if c.a > 0.05:
					var edge := (x < 3 or x >= w - 3 or y < 3 or y >= h - 3)
					var lum := (c.r + c.g + c.b) / 3.0
					if edge:
						im.set_pixel(x, y, Color(0.45, 0.85, 1.0, 0.85))
					else:
						im.set_pixel(x, y, Color(0.28 + lum * 0.25, 0.62 + lum * 0.25, 0.98, c.a * 0.56))
	_cache[key] = _tex(im)
	return _cache[key]

static func flame_frame(i: int) -> Texture2D:
	var key := "flame_hd_%d" % i
	if _cache.has(key):
		return _cache[key]
	var rng := _rng(key)
	var im := _img(36, 48)
	var wob := sin(float(i) * TAU / 8.0) * 3.0
	var wob2 := cos(float(i) * TAU / 4.0) * 2.0
	# Halo orangé doux
	_aa_ellipse(im, 18 + wob * 0.3, 30, 12.0, 15.0, Color(1.0, 0.45, 0.08, 0.32))
	# Flamme extérieure rouge-orange
	_aa_capsule(im, Vector2(18, 37), Vector2(18 + wob, 13 + wob2), 6.2, Color(0.96, 0.38, 0.06, 0.90))
	_aa_ellipse(im, 18 + wob * 0.4, 32, 8.2, 9.5, Color(0.98, 0.44, 0.08, 0.92))
	# Flamme médiane ambre
	_aa_capsule(im, Vector2(18, 37), Vector2(18 + wob * 0.8, 17 - wob2 * 0.5), 4.2, Color(1.0, 0.72, 0.14, 0.95))
	_aa_ellipse(im, 18 + wob * 0.2, 33, 5.4, 6.8, Color(1.0, 0.78, 0.20, 0.96))
	# Coeur blanc-jaune
	_aa_ellipse(im, 18, 35, 3.0, 4.2, Color(1.0, 0.96, 0.68, 0.98))
	# Braises montantes
	for s in 5:
		var sx := 18.0 + rng.randf_range(-8.0, 8.0)
		var sy := rng.randf_range(4.0, 18.0)
		_aa_circle(im, sx, sy, rng.randf_range(0.9, 1.7), Color(1.0, 0.82, 0.3, 0.85))
	_cache[key] = _tex(im)
	return _cache[key]

static func vapor() -> Texture2D:
	## Panache de vapeur d'un geyser (vague 12) : volutes pâles superposées.
	var key := "vapor_hd"
	if _cache.has(key):
		return _cache[key]
	var im := _img(32, 40)
	for e in [[16, 33, 9.5, 5.0, 0.34], [13, 25, 8.5, 6.0, 0.30],
			[18, 17, 7.0, 5.5, 0.26], [16, 9, 5.0, 4.0, 0.22]]:
		_aa_ellipse(im, e[0], e[1], e[2], e[3], Color(0.94, 0.96, 0.98, e[4]))
	_cache[key] = _tex(im)
	return _cache[key]

# ================================================================ OBJETS

static func item(item_id: String, quality := -1) -> Texture2D:
	var key := "i_hd_%s_q%d" % [item_id, quality]
	if _cache.has(key):
		return _cache[key]
	var rng := _rng(key)
	var im := _img(44, 44)
	match item_id:
		"food":
			# Icône composite Nourriture pour le HUD (assiette dorée + pomme/viande + épi)
			_aa_circle(im, 22, 24, 15.0, Color("#8b8374"))
			_aa_circle(im, 22, 23, 13.0, Color("#ebe5d8"))
			_aa_ellipse(im, 18, 22, 6.5, 5.0, Color("#c74636"))
			_aa_circle(im, 16.5, 20.5, 2.2, Color("#f08070"))
			_aa_ellipse(im, 27, 25, 6.0, 4.5, Color("#d4a74a"))
			_aa_circle(im, 26, 23.5, 2.2, Color("#f2d57e"))
			_aa_circle(im, 22, 16, 3.2, Color("#56943c"))
		Defs.WOOD:
			# Fagot de 3 bûches avec cernes de coupe
			for log_p in [[Vector2(10, 29), Vector2(30, 19), Color("#7d562c")],
					[Vector2(13, 33), Vector2(34, 24), Color("#946939")],
					[Vector2(10, 21), Vector2(29, 12), Color("#a87944")]]:
				_aa_capsule(im, log_p[0], log_p[1], 4.2, log_p[2])
				_aa_capsule(im, log_p[0] + Vector2(0, -1.2), log_p[1] + Vector2(0, -1.2), 1.6, log_p[2].lightened(0.2))
				_aa_circle(im, log_p[1].x, log_p[1].y, 3.8, Color("#dcb678"))
				_aa_circle(im, log_p[1].x, log_p[1].y, 1.8, Color("#b88a4a"))
		Defs.STONE:
			# Blocs de pierre taillés
			_aa_rrect(im, 8, 19, 18, 13, 3.0, Color("#7c7c74"))
			_aa_rrect(im, 9, 19, 16, 6, 2.0, Color("#9e9e95"))
			_aa_rrect(im, 19, 14, 17, 13, 3.0, Color("#8e8e86"))
			_aa_rrect(im, 20, 14, 15, 6, 2.0, Color("#b8b8ae"))
			_aa_rrect(im, 14, 24, 16, 11, 3.0, Color("#9a9a91"))
			_aa_rrect(im, 15, 24, 14, 5, 2.0, Color("#c7c7be"))
		Defs.STEEL:
			# Lingots d'acier empilés avec reflets métalliques
			for b in [[9, 24, 22, 9, Color("#7d8996"), Color("#b3c0cc")],
					[14, 14, 21, 9, Color("#8d9aa8"), Color("#d2dee8")]]:
				_aa_rrect(im, b[0], b[1], b[2], b[3], 2.0, b[4])
				_aa_rrect(im, b[0] + 1, b[1] + 1, b[2] - 2, 3.5, 1.2, b[5])
				_aa_capsule(im, Vector2(b[0] + 4, b[1] + 2), Vector2(b[0] + 10, b[1] + 2), 0.9, Color("#eef5fa"))
		Defs.SILVER:
			for c in [[16, 26, 7.5, Color("#9ea5ad"), Color("#e0e4e8")],
					[28, 25, 7.5, Color("#8a9199"), Color("#ccd2d8")],
					[22, 17, 7.5, Color("#aeb5bd"), Color("#f2f5f7")]]:
				_aa_circle(im, c[0], c[1], c[2], c[3])
				_aa_circle(im, c[0] - 0.5, c[1] - 0.8, c[2] * 0.72, c[4])
				_aa_circle(im, c[0] - 2.0, c[1] - 2.2, 1.5, Color.WHITE)
		Defs.RICE:
			# Bol/sac de grains dorés
			_aa_ellipse(im, 22, 26, 13.0, 9.5, Color("#8c6e3b"))
			_aa_ellipse(im, 22, 23, 12.0, 8.0, Color("#cfb76d"))
			for i in 18:
				var rx := 22.0 + rng.randf_range(-8.5, 8.5)
				var ry := 22.0 + rng.randf_range(-5.0, 4.5)
				_aa_ellipse(im, rx, ry, 2.0, 1.1, Color("#f2e3a4") if i % 2 == 0 else Color("#d9be6a"))
		Defs.MEAT:
			_aa_ellipse(im, 22, 24, 13.5, 9.5, Color("#8c2d25"))
			_aa_ellipse(im, 21, 22, 11.0, 7.5, Color("#c94a3e"))
			_aa_ellipse(im, 19, 20, 6.5, 4.0, Color("#e37b6d"))
			_aa_circle(im, 28, 25, 3.2, Color("#f4e8dc"))
			_aa_capsule(im, Vector2(14, 19), Vector2(24, 24), 1.1, Color("#f5dcd6"))
		Defs.BERRIES:
			for i in 6:
				var a := TAU * i / 6.0
				var bx := 22.0 + cos(a) * 7.5
				var by := 23.0 + sin(a) * 6.5
				_aa_circle(im, bx, by, 4.5, Color("#992434"))
				_aa_circle(im, bx - 0.5, by - 0.6, 3.3, Color("#d43f52"))
				_aa_circle(im, bx - 1.5, by - 1.5, 1.2, Color(1, 0.85, 0.88, 0.9))
			_aa_circle(im, 22, 23, 4.4, Color("#c93446"))
			_aa_circle(im, 21, 22, 1.4, Color(1, 0.85, 0.88, 0.9))
			_aa_capsule(im, Vector2(22, 14), Vector2(24, 9), 1.4, Color("#4c7d36"))
		Defs.MEAL:
			_aa_circle(im, 22, 23, 14.5, Color("#9e988a"))
			_aa_circle(im, 22, 22, 12.5, Color("#f2eee4"))
			_aa_ellipse(im, 19, 21, 5.8, 4.2, Color("#c98d44"))
			_aa_ellipse(im, 26, 24, 4.8, 3.5, Color("#9e6228"))
			_aa_circle(im, 26, 18, 3.0, Color("#739c44"))
			_aa_circle(im, 16, 25, 2.2, Color("#d9c25e"))
		Defs.SURVIVAL:
			_aa_rrect(im, 9, 12, 26, 20, 3.5, Color("#8b949c"))
			_aa_rrect(im, 10, 12, 24, 17, 3.0, Color("#d0d7dc"))
			_aa_rrect(im, 10, 18, 24, 6, 0.0, Color("#556d82"))
			_aa_rrect(im, 19, 13, 6, 15, 1.0, Color("#eef4f7"))
		Defs.MED:
			_aa_rrect(im, 10, 11, 24, 22, 4.0, Color("#3a7848"))
			_aa_rrect(im, 11, 11, 22, 19, 3.5, Color("#e8f2ea"))
			_aa_rrect(im, 19.5, 14, 5, 13, 1.0, Color("#33a352"))
			_aa_rrect(im, 15.5, 18, 13, 5, 1.0, Color("#33a352"))
		Defs.ROTTEN:
			_aa_ellipse(im, 22, 24, 12.5, 9.0, Color("#495722"))
			_aa_ellipse(im, 20, 22, 9.5, 6.5, Color("#6e7f3a"))
			_aa_circle(im, 16, 20, 2.5, Color("#b8cf8e"))
			_aa_circle(im, 27, 25, 2.2, Color("#b8cf8e"))
			_aa_circle(im, 23, 17, 1.8, Color("#374219"))
		"weapon_bow":
			# Arc en bois avec corde tendue et flèche encochée
			_aa_arc(im, Vector2(30, 22), 13.0, -1.25, 1.25, 5, Color("#8a6134"), 3)
			_aa_capsule(im, Vector2(34, 11), Vector2(34, 33), 0.7, Color("#e8dfae"))
			_aa_capsule(im, Vector2(20, 22), Vector2(31, 22), 0.9, Color("#a37b4a"))
			_aa_circle(im, 31, 22, 1.5, Color("#c9cdd2"))
			_aa_capsule(im, Vector2(12, 22), Vector2(17, 22), 1.1, Color("#d97a6c"))
		"weapon_crossbow":
			# Arbalète : arbrier bois, arc acier en travers
			_aa_rrect(im, 10, 20, 24, 5, 2.0, Color("#6d5a2e"))
			_aa_rrect(im, 12, 24, 20, 3, 1.2, Color("#57481f"))
			_aa_arc(im, Vector2(22, 22), 11.0, -1.1, 1.1, 5, Color("#8f9aa6"), 2.6)
			_aa_capsule(im, Vector2(13, 13), Vector2(31, 13), 0.6, Color("#c9cdd2"))
			_aa_capsule(im, Vector2(13, 31), Vector2(31, 31), 0.6, Color("#c9cdd2"))
			_aa_capsule(im, Vector2(33, 22), Vector2(36, 22), 1.2, Color("#57481f"))
		"weapon_pistol":
			# Pistolet : canon court, poignée inclinée
			_aa_rrect(im, 9, 17, 26, 6, 2.0, Color("#7a828e"))
			_aa_rrect(im, 10, 18, 22, 2.2, 0.8, Color("#aab4bd"))
			_aa_rrect(im, 12, 22, 8, 12, 2.5, Color("#574f45"))
			_aa_rrect(im, 13, 23, 5, 9, 2.0, Color("#6d6459"))
			_aa_rrect(im, 31, 18, 4, 3, 1.0, Color("#4a4f58"))
		"weapon_rifle":
			# Fusil : long canon, crosse bois, visée
			_aa_rrect(im, 6, 19, 32, 5, 2.0, Color("#5d6672"))
			_aa_rrect(im, 7, 20, 28, 1.8, 0.7, Color("#98a4b0"))
			_aa_rrect(im, 34, 20, 7, 8, 2.5, Color("#8a6134"))
			_aa_rrect(im, 35, 21, 5, 5, 1.8, Color("#9a713d"))
			_aa_rrect(im, 12, 24, 6, 5, 2.0, Color("#4a4f58"))
			_aa_rrect(im, 18, 16, 8, 3, 1.0, Color("#3a3f46"))
		"weapon_sniper":
			# Fusil de précision : très long canon, lunette
			_aa_rrect(im, 4, 20, 36, 4.5, 2.0, Color("#4a5260"))
			_aa_rrect(im, 5, 21, 32, 1.6, 0.6, Color("#8f9aa6"))
			_aa_rrect(im, 36, 20, 8, 8, 2.5, Color("#6d5a2e"))
			_aa_rrect(im, 37, 21, 6, 5, 1.8, Color("#7d6a38"))
			_aa_rrect(im, 16, 15, 11, 4, 1.6, Color("#2f333c"))
			_aa_circle(im, 16, 17, 2.0, Color("#5f7f9f"))
			_aa_circle(im, 27, 17, 2.0, Color("#5f7f9f"))
		"weapon_grenade_launcher":
			# Lance-grenades : gros canon court, chargeur tambour
			_aa_rrect(im, 8, 18, 30, 8, 3.0, Color("#5a4a3a"))
			_aa_rrect(im, 9, 19, 26, 3, 1.0, Color("#7d6a54"))
			_aa_circle(im, 22, 28, 6.5, Color("#4a3d30"))
			_aa_circle(im, 22, 28, 4.5, Color("#6d5a46"))
			_aa_circle(im, 22, 28, 2.0, Color("#2f261e"))
			_aa_rrect(im, 36, 17, 5, 6, 1.5, Color("#3a3f46"))
		Defs.AMMO:
			# Chargeur de munitions avec balles dorées
			_aa_rrect(im, 12, 16, 20, 16, 3.0, Color("#6d5a2e"))
			_aa_rrect(im, 13, 17, 18, 14, 2.0, Color("#8a713d"))
			for p in [[17, 13], [23, 13], [29, 13]]:
				_aa_capsule(im, Vector2(p[0], 24), Vector2(p[0], 14), 2.0, Color("#d8b45a"))
				_aa_circle(im, p[0], 13.5, 1.6, Color("#f0d88a"))
		Defs.MILK:
			# Bidon/bouteille de lait crème
			_aa_rrect(im, 14, 16, 16, 18, 4.0, Color("#cfd5db"))
			_aa_rrect(im, 15, 17, 14, 15, 3.5, Color("#f5f3ea"))
			_aa_rrect(im, 17, 10, 10, 7, 2.0, Color("#e4e6e8"))
			_aa_rrect(im, 16, 8, 12, 3.5, 1.2, Color("#5682b5"))
			_aa_capsule(im, Vector2(18, 19), Vector2(18, 29), 1.2, Color.WHITE)
		Defs.WOOL:
			# Pelote/touffe de laine moelleuse
			var wc := Color("#e8e4da")
			var wd := Color("#c6c0b2")
			_aa_ellipse(im, 22, 24, 12.0, 9.0, wd)
			for pt in [Vector2(17, 21), Vector2(26, 21), Vector2(22, 17), Vector2(22, 26), Vector2(15, 25), Vector2(28, 25)]:
				_aa_circle(im, pt.x, pt.y, 5.2, wc)
			_aa_circle(im, 21, 20, 4.0, Color("#f7f4ec"))
		Defs.EGG:
			# Couvée de 3 œufs crème
			for ep in [Vector2(16, 25), Vector2(27, 25), Vector2(22, 19)]:
				_aa_ellipse(im, ep.x, ep.y, 5.2, 6.8, Color("#d8ceb0"))
				_aa_ellipse(im, ep.x - 0.6, ep.y - 0.8, 4.2, 5.6, Color("#f4ecd2"))
				_aa_circle(im, ep.x - 1.5, ep.y - 2.2, 1.4, Color(1, 1, 1, 0.7))
		Defs.LEATHER:
			# Rouleau de cuir tanné
			_aa_rrect(im, 9, 16, 26, 14, 4.5, Color("#735234"))
			_aa_rrect(im, 10, 17, 24, 11, 4.0, Color("#a8815a"))
			_aa_ellipse(im, 33, 22, 3.5, 6.0, Color("#c69c72"))
			_aa_ellipse(im, 33, 22, 1.6, 3.2, Color("#5c3f26"))
		Defs.POTATO:
			for pp in [Vector2(17, 25), Vector2(26, 23), Vector2(21, 18)]:
				_aa_ellipse(im, pp.x, pp.y, 6.5, 4.8, Color("#8a683a"))
				_aa_ellipse(im, pp.x - 0.5, pp.y - 0.7, 5.4, 3.8, Color("#c9a874"))
		Defs.CORN:
			_aa_capsule(im, Vector2(14, 31), Vector2(29, 13), 5.0, Color("#e2c465"))
			_aa_capsule(im, Vector2(15, 29), Vector2(27, 15), 3.2, Color("#f5dc82"))
			_aa_capsule(im, Vector2(12, 32), Vector2(20, 21), 2.5, Color("#5b8c38"))
			_aa_capsule(im, Vector2(15, 33), Vector2(25, 25), 2.5, Color("#4c7d30"))
		Defs.FINE_MEAL:
			_aa_circle(im, 22, 23, 15.0, Color("#c9a349"))
			_aa_circle(im, 22, 22, 13.0, Color("#faf6ec"))
			_aa_ellipse(im, 19, 21, 6.2, 4.4, Color("#b84b36"))
			_aa_ellipse(im, 27, 24, 5.0, 3.6, Color("#e8c460"))
			_aa_circle(im, 26, 17, 3.0, Color("#58963e"))
		Defs.LUXURY_MEAL:
			_aa_circle(im, 22, 23, 15.5, Color("#e8c362"))
			_aa_circle(im, 22, 22, 13.0, Color("#fffaf0"))
			_aa_ellipse(im, 22, 22, 8.0, 5.5, Color("#a8342a"))
			_aa_circle(im, 17, 18, 2.8, Color("#f2d048"))
			_aa_circle(im, 27, 19, 2.8, Color("#68a848"))
			_aa_circle(im, 22, 26, 2.4, Color("#f4e2a0"))
		Defs.BANDAGE:
			_aa_rrect(im, 10, 14, 24, 16, 4.0, Color("#b8a88a"))
			_aa_rrect(im, 11, 14, 22, 13, 3.5, Color("#e8dec8"))
			_aa_rrect(im, 19.5, 16, 5, 9, 0.8, Color("#c44238"))
			_aa_rrect(im, 17.5, 18, 9, 5, 0.8, Color("#c44238"))
		Defs.MED2:
			_aa_rrect(im, 10, 11, 24, 22, 4.0, Color("#3a6a9a"))
			_aa_rrect(im, 11, 11, 22, 19, 3.5, Color("#edf6fa"))
			_aa_rrect(im, 19.5, 14, 5, 13, 1.0, Color("#3678c4"))
			_aa_rrect(im, 15.5, 18, 13, 5, 1.0, Color("#3678c4"))
		Defs.BIONIC_PART:
			_aa_rrect(im, 8, 12, 28, 20, 4.0, Color("#304458"))
			_aa_rrect(im, 10, 14, 24, 16, 3.0, Color("#a8c2d8"))
			_aa_circle(im, 17, 22, 4.2, Color("#4098e8"))
			_aa_capsule(im, Vector2(22, 22), Vector2(31, 18), 2.0, Color("#dce6f0"))
		Defs.APPAREL_SHIRT, Defs.APPAREL_VEST:
			var tc: Color = Color("#7a6a52") if item_id == Defs.APPAREL_SHIRT else Color("#5c3d22")
			_aa_rrect(im, 13, 12, 18, 22, 2.5, tc)
			_aa_rrect(im, 7, 12, 8, 10, 2.0, tc.darkened(0.12))
			_aa_rrect(im, 29, 12, 8, 10, 2.0, tc.darkened(0.12))
			_aa_capsule(im, Vector2(22, 13), Vector2(22, 32), 1.0, tc.lightened(0.22))
		Defs.APPAREL_PANTS:
			_aa_rrect(im, 13, 10, 18, 10, 2.0, Color("#5d5748"))
			_aa_rrect(im, 13, 18, 8, 16, 2.0, Color("#514c3e"))
			_aa_rrect(im, 23, 18, 8, 16, 2.0, Color("#514c3e"))
		Defs.APPAREL_CAP:
			_aa_ellipse(im, 21, 22, 11.0, 8.0, Color("#6d4a2a"))
			_aa_rrect(im, 16, 24, 18, 5, 2.0, Color("#4d321a"))
		# --- vague 15 : armure fine & ceintures utilitaires
		"item_armor_plate":
			# plastron d'acier : deux plaques rivetées + reflet
			_aa_rrect(im, 10, 11, 24, 22, 3.0, Color("#7d8896"))
			_aa_rrect(im, 12, 13, 20, 18, 2.0, Color("#98a4b2"))
			_aa_rrect(im, 12, 13, 20, 6, 2.0, Color("#c2ccd8"))
			_aa_capsule(im, Vector2(22, 15), Vector2(22, 30), 2.0, Color("#6a7582"))
			for rv in [[14, 15], [30, 15], [14, 30], [30, 30]]:
				_aa_circle(im, rv[0], rv[1], 1.3, Color("#4a5462"))
		"item_armor_helmet":
			# casque d'acier : dôme + visière
			_aa_ellipse(im, 22, 22, 12.0, 10.5, Color("#7a8592"))
			_aa_ellipse(im, 22, 20, 10.0, 8.0, Color("#96a2b0"))
			_aa_rrect(im, 12, 22, 20, 6, 2.5, Color("#5a6572"))
			_aa_rrect(im, 14, 24, 16, 2.5, 1.0, Color("#28303a"))
			_aa_capsule(im, Vector2(22, 12), Vector2(22, 8), 1.4, Color("#c8d2dc"))
		"item_armor_legs_plate":
			# grèves : deux jambières d'acier
			for lx in [13.0, 24.0]:
				_aa_rrect(im, lx, 12, 8, 22, 2.5, Color("#7a8592"))
				_aa_rrect(im, lx + 1.5, 13.5, 5, 19, 1.5, Color("#98a4b2"))
				_aa_rrect(im, lx + 1.5, 13.5, 5, 6, 1.5, Color("#c2ccd8"))
				_aa_circle(im, lx + 4, 32, 1.4, Color("#4a5462"))
		"item_shield_belt":
			# ceinture bouclier : bande + émetteur bleu lumineux
			_aa_rrect(im, 8, 19, 28, 7, 3.0, Color("#4a4e58"))
			_aa_rrect(im, 10, 20, 24, 4, 2.0, Color("#5e6470"))
			_aa_circle(im, 22, 22, 6.0, Color("#2e3a44"))
			_aa_circle(im, 22, 22, 4.2, Color("#5ac8c8"))
			_aa_circle(im, 20.5, 20.5, 1.4, Color("#c2f2f2"))
		"item_jump_pack":
			# jump pack : sac dorsal + deux tuyères
			_aa_rrect(im, 12, 10, 20, 18, 3.0, Color("#8a5c34"))
			_aa_rrect(im, 14, 12, 16, 14, 2.0, Color("#b07a44"))
			for nx in [16.0, 28.0]:
				_aa_capsule(im, Vector2(nx, 28), Vector2(nx, 35), 3.0, Color("#6a5a48"))
				_aa_ellipse(im, nx, 35, 2.6, 1.8, Color("#e8a860"))
				_aa_ellipse(im, nx, 37.5, 1.6, 1.0, Color("#f8d890"))
			_aa_rrect(im, 18, 15, 8, 5, 1.0, Color("#c8d2dc"))
		"item_smokepop_belt":
			# ceinture fumigène : bande + cartouches grises
			_aa_rrect(im, 8, 19, 28, 7, 3.0, Color("#4a4e58"))
			_aa_rrect(im, 10, 20, 24, 4, 2.0, Color("#5e6470"))
			for cx in [14.0, 22.0, 30.0]:
				_aa_rrect(im, cx - 2.5, 14, 5, 8, 1.5, Color("#8a9aa8"))
				_aa_rrect(im, cx - 2.5, 14, 5, 3, 1.5, Color("#b8c4cc"))
				_aa_circle(im, cx, 24.5, 1.6, Color("#3a4650"))
		# --- vague 12 : minerais avancés, carburant et tissu
		Defs.COMPONENT:
			_aa_rrect(im, 9, 12, 26, 20, 2.5, Color("#2e3a30"))
			_aa_rrect(im, 11, 14, 22, 16, 2.0, Color("#3e6a48"))
			for px in [15.0, 22.0, 29.0]:
				_aa_rrect(im, px - 2.0, 15, 4, 14, 0.7, Color("#c8a84e"))
			_aa_circle(im, 13, 16, 1.6, Color("#e8d890"))
			_aa_circle(im, 31, 28, 1.6, Color("#e8d890"))
		Defs.GOLD:
			for g in [[14, 26, 9, 6], [24, 26, 9, 6], [19, 18, 10, 6]]:
				_aa_rrect(im, g[0], g[1], g[2], g[3], 1.5, Color("#b8860b"))
				_aa_rrect(im, g[0] + 1, g[1] + 1, g[2] - 2, 2.5, 0.8, Color("#f0d060"))
		Defs.JADE:
			_aa_ellipse(im, 22, 23, 11.0, 9.0, Color("#1e5a48"))
			_aa_ellipse(im, 21, 21, 8.0, 6.0, Color("#4aa88a"))
			_aa_ellipse(im, 19, 18, 3.6, 2.6, Color("#9ce0c8"))
			_aa_capsule(im, Vector2(18, 19), Vector2(24, 26), 0.7, Color(0.85, 1.0, 0.95, 0.6))
		Defs.PLASTEEL:
			for b in [[9, 24, 22, 8, Color("#8aa0b4"), Color("#d8e8f4")],
					[14, 15, 21, 8, Color("#a8bccc"), Color("#eef8ff")]]:
				_aa_rrect(im, b[0], b[1], b[2], b[3], 2.0, b[4])
				_aa_rrect(im, b[0] + 1, b[1] + 1, b[2] - 2, 3.0, 1.0, b[5])
		Defs.URANIUM:
			_aa_rrect(im, 12, 18, 20, 12, 2.0, Color("#3e6a2a"))
			_aa_rrect(im, 13, 19, 18, 9, 1.5, Color("#7ac04a"))
			_aa_capsule(im, Vector2(16, 23), Vector2(28, 23), 1.0, Color("#c8f090"))
			_aa_circle(im, 24, 23, 3.2, Color("#2e2e1e"))
			_aa_circle(im, 24, 23, 1.8, Color("#a8f070"))
		Defs.CHEMFUEL:
			_aa_rrect(im, 12, 12, 20, 24, 3.0, Color("#7a3a1e"))
			_aa_rrect(im, 14, 14, 16, 20, 2.0, Color("#c86a3a"))
			_aa_capsule(im, Vector2(22, 17), Vector2(22, 30), 1.4, Color("#f0a060"))
			_aa_rrect(im, 18, 8, 8, 5, 1.2, Color("#4a4a4a"))
		Defs.CLOTH:
			_aa_rrect(im, 8, 16, 28, 14, 4.0, Color("#b8ae98"))
			_aa_rrect(im, 10, 18, 24, 10, 3.0, Color("#e8e0cc"))
			for cx in [15.0, 21.0, 27.0]:
				_aa_capsule(im, Vector2(cx, 18), Vector2(cx, 28), 0.6, Color("#c8bea8"))
			_aa_circle(im, 22, 23, 3.0, Color("#d8d0b8"))
		# --- vague 14 : drogues
		Defs.BEER:
			_aa_rrect(im, 11, 13, 20, 24, 4.0, Color("#9a6a2a"))
			_aa_rrect(im, 13, 16, 16, 18, 3.0, Color("#d8a040"))
			_aa_ellipse(im, 21, 14, 10.0, 5.0, Color("#f0e6d0"))
			_aa_ellipse(im, 21, 13, 8.0, 4.0, Color("#fffaf0"))
			_aa_circle(im, 33, 22, 5.0, Color("#9a6a2a"))
			_aa_circle(im, 33, 22, 3.0, Color("#c88a3a"))
		Defs.SMOKELEAF:
			_aa_capsule(im, Vector2(12, 30), Vector2(32, 13), 4.2, Color("#6d8a3a"))
			_aa_capsule(im, Vector2(13, 29), Vector2(31, 14), 2.0, Color("#a8c86a"))
			_aa_circle(im, 33, 12, 3.4, Color("#e07a2a"))
			_aa_circle(im, 33, 12, 1.6, Color("#f8d070"))
			_aa_circle(im, 20, 22, 1.2, Color("#d8e8b0"))
		Defs.GO_JUICE:
			_aa_capsule(im, Vector2(12, 22), Vector2(30, 22), 5.0, Color("#8a5ab0"))
			_aa_capsule(im, Vector2(14, 21), Vector2(28, 21), 2.2, Color("#c8a8e8"))
			_aa_rrect(im, 30, 18, 5, 8, 1.0, Color("#c8d4dc"))
			_aa_rrect(im, 8, 19, 5, 6, 1.0, Color("#c8d4dc"))
			_aa_capsule(im, Vector2(9, 22), Vector2(7, 22), 1.2, Color("#e8f0f4"))
		Defs.WAKE_UP:
			_aa_rrect(im, 13, 16, 16, 20, 3.0, Color("#c8a83a"))
			_aa_rrect(im, 13, 13, 16, 5, 2.0, Color("#e8d86a"))
			_aa_rrect(im, 17, 19, 8, 12, 2.0, Color("#f4ecc0"))
			for i in 3:
				_aa_circle(im, 21 + (i - 1) * 4, 25 + (i % 2) * 4, 1.6, Color.WHITE)
		Defs.FLAKE:
			_aa_ellipse(im, 22, 30, 14.0, 6.0, Color("#cfcac0"))
			_aa_ellipse(im, 22, 27, 11.0, 6.5, Color("#f4f2ec"))
			_aa_ellipse(im, 19, 25, 4.0, 2.4, Color.WHITE)
			_aa_rrect(im, 14, 12, 16, 9, 2.0, Color("#b8b0a0"))
			_aa_rrect(im, 16, 13, 12, 4, 1.2, Color("#e0d8c8"))
		Defs.AMBROSIA:
			_aa_circle(im, 22, 25, 12.0, Color("#c8942a"))
			_aa_circle(im, 22, 24, 10.0, Color("#f0c84a"))
			_aa_circle(im, 18, 20, 4.0, Color("#f8e090"))
			_aa_capsule(im, Vector2(22, 14), Vector2(27, 8), 1.8, Color("#5a8a3a"))
			_aa_ellipse(im, 29, 9, 4.0, 2.4, Color("#7ab04a"))
		Defs.LUCIFERIUM:
			_aa_rrect(im, 16, 14, 12, 22, 4.0, Color("#8a2a34"))
			_aa_rrect(im, 18, 20, 8, 14, 3.0, Color("#e04a5a"))
			_aa_capsule(im, Vector2(20, 22), Vector2(24, 30), 1.0, Color("#f8909a"))
			_aa_rrect(im, 17, 10, 10, 5, 1.2, Color("#c8d4dc"))
			_aa_rrect(im, 19, 7, 6, 3, 0.8, Color("#e8f0f4"))
		Defs.PSYCHITE_TEA:
			_aa_ellipse(im, 22, 28, 12.0, 5.0, Color("#c8c2b2"))
			_aa_rrect(im, 12, 18, 20, 10, 4.0, Color("#d8d0c0"))
			_aa_ellipse(im, 22, 19, 9.0, 3.4, Color("#5aa8a0"))
			_aa_capsule(im, Vector2(32, 20), Vector2(36, 18), 1.8, Color("#d8d0c0"))
			_aa_capsule(im, Vector2(19, 14), Vector2(20, 10), 1.0, Color("#e8eef0"))
			_aa_capsule(im, Vector2(25, 13), Vector2(26, 9), 1.0, Color("#e8eef0"))
		_:
			# vague 15 : meuble démonté — emballage teinté du bâtiment d'origine
			if item_id.begins_with("minified_"):
				var orig: String = Defs.ITEMS.get(item_id, {}).get("installs", "")
				var oc: Color = Defs.BUILDINGS.get(orig, {}).get("c", Color("#b08060"))
				_aa_rrect(im, 6, 13, 32, 24, 2.5, oc.darkened(0.32))
				_aa_rrect(im, 8, 15, 28, 20, 2.0, oc)
				_aa_capsule(im, Vector2(10, 19), Vector2(34, 19), 1.0, oc.lightened(0.22))
				_aa_capsule(im, Vector2(10, 31), Vector2(34, 31), 1.0, oc.lightened(0.22))
				_aa_capsule(im, Vector2(22, 13), Vector2(22, 8), 1.2, oc.darkened(0.4))
			else:
				im.fill(Color.MAGENTA)

	if quality >= 0:
		var qc := Defs.quality_color(quality)
		_aa_circle(im, 35, 9, 5.2, Color(0.08, 0.07, 0.06, 0.9))
		_aa_circle(im, 35, 9, 4.0, qc)
		_aa_circle(im, 34, 8, 1.5, Color(1, 1, 1, 0.7))
	_aa_outline(im, Color(0.09, 0.07, 0.05, 0.85), 1.2)
	_cache[key] = _tex(im)
	return _cache[key]

# ================================================================ CRÉATURES

static func pawn(shirt: Color, skin: Color, hair: Color, hair_style := 0, is_raider := false, ap := {}) -> Texture2D:
	## Sprite de personnage 48x64 : dessin dans PawnArt (ap = look, gear, age, kind).
	var key := PawnArt.spec_key(shirt, skin, hair, hair_style, is_raider, ap)
	if _cache.has(key):
		return _cache[key]
	_cache[key] = _tex(PawnArt.render(shirt, skin, hair, hair_style, is_raider, ap))
	return _cache[key]

static func pawn_portrait(shirt: Color, skin: Color, hair: Color, hair_style := 0, ap := {}) -> Texture2D:
	## Portrait buste cadré sur tête + épaules pour la barre de colons et l'inspecteur.
	var key := "port_" + PawnArt.spec_key(shirt, skin, hair, hair_style, false, ap)
	if _cache.has(key):
		return _cache[key]
	var full := pawn(shirt, skin, hair, hair_style, false, ap).get_image()
	var port := _img(40, 40)
	port.blit_rect(full, Rect2i(4, 1, 40, 40), Vector2i.ZERO)
	_cache[key] = _tex(port)
	return _cache[key]

static func animal(def_id: String) -> Texture2D:
	var key := "a_hd_" + def_id
	if _cache.has(key):
		return _cache[key]
	var im: Image
	match def_id:
		"deer":
			im = _img(64, 54)
			var c := Color("#966942")
			var cd := c.darkened(0.30)
			var cl := c.lightened(0.18)
			# Pattes fines
			for lx in [15.0, 21.0, 35.0, 40.0]:
				_aa_capsule(im, Vector2(lx, 32), Vector2(lx + (1.0 if lx > 30 else -1.0), 47), 2.1, cd)
			# Corps + croupion clair + dos
			_aa_ellipse(im, 27, 27, 17.5, 9.5, c)
			_aa_ellipse(im, 25, 24, 13.0, 6.0, cl)
			_aa_ellipse(im, 12, 26, 4.5, 4.0, Color("#efe8dc"))
			# Cou & tête
			_aa_capsule(im, Vector2(40, 26), Vector2(47, 16), 4.4, c)
			_aa_ellipse(im, 50, 15, 6.2, 4.8, c)
			_aa_ellipse(im, 54, 16, 3.0, 2.2, cd)
			_aa_circle(im, 56, 15.5, 1.2, Color("#201c1a"))  # truffe
			_aa_circle(im, 50.5, 14.2, 1.3, Color("#1a1715")) # oeil
			_aa_circle(im, 50.2, 13.7, 0.5, Color.WHITE)
			# Bois ramifiés
			_aa_capsule(im, Vector2(47, 11), Vector2(41, 3), 1.3, Color("#cab99e"))
			_aa_capsule(im, Vector2(45, 8), Vector2(49, 2), 1.2, Color("#cab99e"))
			_aa_capsule(im, Vector2(48, 11), Vector2(54, 4), 1.3, Color("#cab99e"))
		"rabbit":
			im = _img(44, 40)
			var c := Color("#aba49c")
			var cd := c.darkened(0.24)
			var cl := c.lightened(0.18)
			_aa_circle(im, 9, 26, 3.6, Color("#f2eee8"))  # queue pompon
			_aa_ellipse(im, 19, 25, 10.5, 7.2, c)
			_aa_ellipse(im, 18, 23, 7.2, 4.8, cl)
			_aa_ellipse(im, 14, 30, 4.2, 2.4, cd)
			_aa_ellipse(im, 28, 30, 2.8, 2.0, cd)
			# Oreilles
			_aa_capsule(im, Vector2(27, 17), Vector2(23, 6), 2.3, cd)
			_aa_capsule(im, Vector2(31, 17), Vector2(31, 6), 2.3, c)
			_aa_capsule(im, Vector2(31, 16), Vector2(31, 8), 1.1, Color("#e0b2b2"))
			# Tête
			_aa_circle(im, 30, 20, 5.4, c)
			_aa_circle(im, 31.8, 19.2, 1.2, Color("#1c1a18"))
			_aa_circle(im, 31.4, 18.8, 0.45, Color.WHITE)
			_aa_circle(im, 35.0, 20.8, 1.1, Color("#e0a6a6"))
		"fox":
			im = _img(52, 44)
			var c := Color("#c8763a")
			var cd := c.darkened(0.28)
			# Queue touffue à bout blanc
			_aa_capsule(im, Vector2(14, 24), Vector2(5, 17), 4.2, c)
			_aa_circle(im, 5, 16, 3.2, Color("#f4efe8"))
			for lx in [17.0, 22.0, 31.0, 35.0]:
				_aa_capsule(im, Vector2(lx, 27), Vector2(lx, 38), 1.9, Color("#2b231e"))
			_aa_ellipse(im, 26, 24, 13.0, 7.0, c)
			_aa_ellipse(im, 25, 22, 9.0, 4.5, c.lightened(0.16))
			_aa_capsule(im, Vector2(36, 17), Vector2(34, 9), 2.1, c)
			_aa_capsule(im, Vector2(39, 17), Vector2(40, 9), 2.1, cd)
			_aa_circle(im, 38, 19, 5.6, c)
			_aa_ellipse(im, 43, 21, 3.4, 2.2, Color("#f4efe8"))
			_aa_circle(im, 45.5, 20.5, 1.1, Color("#1c1917"))
			_aa_circle(im, 39.5, 18.0, 1.1, Color("#1c1917"))
		"boar":
			im = _img(56, 46)
			var c := Color("#6d5748")
			var cd := c.darkened(0.30)
			for lx in [16.0, 22.0, 34.0, 39.0]:
				_aa_capsule(im, Vector2(lx, 28), Vector2(lx, 40), 2.4, cd)
			_aa_ellipse(im, 27, 25, 16.0, 10.5, c)
			_aa_ellipse(im, 26, 21, 11.5, 6.0, c.lightened(0.14))
			_aa_circle(im, 40, 23, 7.2, c)
			_aa_ellipse(im, 46, 25, 3.2, 2.6, Color("#9a7062"))
			_aa_capsule(im, Vector2(44, 27), Vector2(48, 22), 1.2, Color("#f2ece0"))  # défense
			_aa_circle(im, 41, 20.5, 1.2, Color("#181512"))
		"chicken":
			im = _img(40, 38)
			var c := Color("#efe2be")
			_aa_capsule(im, Vector2(17, 27), Vector2(16, 33), 1.0, Color("#d49238"))
			_aa_capsule(im, Vector2(22, 27), Vector2(22, 33), 1.0, Color("#d49238"))
			_aa_ellipse(im, 18, 22, 9.5, 7.0, c)
			_aa_ellipse(im, 11, 18, 4.5, 3.5, c.darkened(0.10))  # queue
			_aa_circle(im, 26, 15, 4.6, c)
			_aa_ellipse(im, 26, 10, 3.0, 2.2, Color("#cc3830"))  # crête
			_aa_capsule(im, Vector2(29, 15), Vector2(33, 16), 1.4, Color("#e29c34"))  # bec
			_aa_circle(im, 27, 14.5, 1.0, Color("#1a1816"))
		"cow":
			im = _img(68, 56)
			var c := Color("#f0ece4")
			var spot := Color("#4e423a")
			for lx in [17.0, 23.0, 40.0, 46.0]:
				_aa_capsule(im, Vector2(lx, 32), Vector2(lx, 49), 2.8, Color("#5e544c"))
			_aa_ellipse(im, 31, 26, 20.0, 12.0, c)
			_aa_ellipse(im, 24, 23, 7.5, 5.5, spot)
			_aa_ellipse(im, 37, 28, 6.0, 5.0, spot)
			_aa_ellipse(im, 31, 37, 5.0, 3.2, Color("#e8b6b4"))  # pis
			_aa_circle(im, 49, 20, 8.0, spot)
			_aa_ellipse(im, 54, 23, 4.5, 3.6, Color("#d9a29e"))  # mufle
			_aa_capsule(im, Vector2(46, 13), Vector2(43, 8), 1.4, Color("#e4dcc8"))
			_aa_capsule(im, Vector2(52, 13), Vector2(56, 8), 1.4, Color("#e4dcc8"))
			_aa_circle(im, 51, 18, 1.3, Color("#181512"))
		"sheep":
			im = _img(54, 48)
			var wool := Color("#ebe6dc")
			var face := Color("#4c453e")
			for lx in [17.0, 22.0, 31.0, 36.0]:
				_aa_capsule(im, Vector2(lx, 30), Vector2(lx, 42), 2.0, face)
			for pt in [Vector2(20, 24), Vector2(28, 22), Vector2(33, 25), Vector2(25, 27), Vector2(16, 26)]:
				_aa_circle(im, pt.x, pt.y, 7.8, wool)
			_aa_circle(im, 25, 22, 6.2, Color("#f7f4ec"))
			_aa_ellipse(im, 39, 21, 5.8, 4.6, face)
			_aa_ellipse(im, 36, 18, 3.2, 1.8, face.darkened(0.2))
			_aa_circle(im, 41, 20, 1.1, Color("#151311"))
		"pig":
			im = _img(54, 46)
			var c := Color("#e0a8a2")
			var cd := c.darkened(0.22)
			for lx in [16.0, 21.0, 33.0, 37.0]:
				_aa_capsule(im, Vector2(lx, 28), Vector2(lx, 39), 2.2, cd)
			_aa_ellipse(im, 27, 25, 15.0, 10.0, c)
			_aa_ellipse(im, 26, 22, 11.0, 6.5, c.lightened(0.14))
			_aa_circle(im, 39, 23, 6.8, c)
			_aa_ellipse(im, 45, 24, 2.8, 3.2, Color("#d48680"))  # groin
			_aa_circle(im, 40.5, 21, 1.1, Color("#1c1816"))
			_aa_capsule(im, Vector2(36, 17), Vector2(34, 12), 1.8, cd)
		"horse":
			im = _img(66, 56)
			var c := Color("#8a5c34")
			var cd := Color("#3a2818")
			_aa_capsule(im, Vector2(12, 24), Vector2(6, 36), 2.4, cd)  # queue
			for lx in [17.0, 22.0, 37.0, 42.0]:
				_aa_capsule(im, Vector2(lx, 31), Vector2(lx, 50), 2.3, c.darkened(0.22))
			_aa_ellipse(im, 29, 25, 17.5, 9.5, c)
			_aa_capsule(im, Vector2(41, 24), Vector2(48, 12), 4.6, c)
			_aa_capsule(im, Vector2(40, 21), Vector2(46, 11), 2.2, cd)  # crinière
			_aa_ellipse(im, 53, 14, 6.5, 4.2, c)
			_aa_capsule(im, Vector2(49, 10), Vector2(48, 5), 1.4, c)
			_aa_circle(im, 52.5, 12.5, 1.2, Color("#181512"))
		"dog":
			im = _img(52, 46)
			var c := Color("#c8a25c")
			var cd := c.darkened(0.24)
			_aa_capsule(im, Vector2(14, 22), Vector2(7, 15), 2.1, c)
			for lx in [17.0, 21.0, 31.0, 35.0]:
				_aa_capsule(im, Vector2(lx, 27), Vector2(lx, 39), 2.0, cd)
			_aa_ellipse(im, 25, 24, 12.5, 7.2, c)
			_aa_circle(im, 37, 18, 6.2, c)
			_aa_ellipse(im, 34, 20, 2.5, 4.0, cd)  # oreille tombante
			_aa_ellipse(im, 42, 20, 3.2, 2.4, c.lightened(0.12))
			_aa_circle(im, 44.5, 19.5, 1.2, Color("#1a1614"))
			_aa_circle(im, 38.5, 17.0, 1.1, Color("#1a1614"))
			_aa_rrect(im, 33, 21, 5, 2.5, 1.0, Color("#cc3d32"))  # collier
		"cat":
			im = _img(44, 40)
			var c := Color("#9a8a78")
			var cd := c.darkened(0.25)
			_aa_capsule(im, Vector2(11, 24), Vector2(6, 12), 1.6, c)
			for lx in [15.0, 19.0, 26.0, 29.0]:
				_aa_capsule(im, Vector2(lx, 26), Vector2(lx, 35), 1.5, cd)
			_aa_ellipse(im, 22, 24, 9.5, 5.8, c)
			_aa_circle(im, 30, 18, 5.0, c)
			_aa_capsule(im, Vector2(27, 14), Vector2(26, 9), 1.4, cd)
			_aa_capsule(im, Vector2(32, 14), Vector2(33, 9), 1.4, cd)
			_aa_circle(im, 31.5, 17.5, 1.0, Color("#62b84a"))
		"wolf":
			im = _img(56, 48)
			var c := Color("#8a8a92")
			var cd := c.darkened(0.30)
			_aa_capsule(im, Vector2(13, 23), Vector2(5, 29), 2.8, cd)
			for lx in [17.0, 22.0, 34.0, 38.0]:
				_aa_capsule(im, Vector2(lx, 28), Vector2(lx, 41), 2.2, cd)
			_aa_ellipse(im, 27, 24, 14.0, 7.8, c)
			_aa_ellipse(im, 34, 21, 7.5, 6.2, c.lightened(0.12))
			_aa_circle(im, 40, 18, 6.0, c)
			_aa_capsule(im, Vector2(37, 13), Vector2(36, 7), 1.7, cd)
			_aa_capsule(im, Vector2(41, 13), Vector2(42, 7), 1.7, cd)
			_aa_ellipse(im, 45, 20, 3.6, 2.2, c.darkened(0.15))
			_aa_circle(im, 41.5, 17, 1.2, Color("#e8c848"))
		"bear":
			im = _img(68, 58)
			var c := Color("#6d4a2e")
			var cd := c.darkened(0.32)
			for lx in [17.0, 24.0, 39.0, 46.0]:
				_aa_capsule(im, Vector2(lx, 32), Vector2(lx, 50), 3.8, cd)
			_aa_ellipse(im, 31, 27, 20.0, 14.0, c)
			_aa_ellipse(im, 29, 22, 14.0, 9.0, c.lightened(0.14))
			_aa_circle(im, 48, 22, 9.0, c)
			_aa_circle(im, 44, 14, 3.0, cd)
			_aa_circle(im, 51, 14, 3.0, cd)
			_aa_ellipse(im, 55, 25, 4.0, 3.2, Color("#9a7250"))
			_aa_circle(im, 57.5, 24.5, 1.5, Color("#161210"))
			_aa_circle(im, 50.5, 20.5, 1.3, Color("#161210"))
		"muskox":
			im = _img(64, 54)
			var c := Color("#5d4a3e")
			var cd := c.darkened(0.32)
			for lx in [16.0, 22.0, 37.0, 42.0]:
				_aa_capsule(im, Vector2(lx, 32), Vector2(lx, 47), 2.8, cd)
			_aa_ellipse(im, 29, 27, 19.0, 13.0, c)
			_aa_ellipse(im, 28, 22, 13.0, 8.0, Color("#7d6858"))
			_aa_circle(im, 46, 22, 8.0, cd)
			_aa_capsule(im, Vector2(45, 14), Vector2(39, 20), 2.0, Color("#dcd2bc"))  # cornes
			_aa_capsule(im, Vector2(48, 14), Vector2(53, 21), 2.0, Color("#dcd2bc"))
			_aa_circle(im, 48, 21, 1.2, Color("#181412"))
		"camel":
			im = _img(66, 58)
			var c := Color("#c8a062")
			var cd := c.darkened(0.24)
			for lx in [18.0, 23.0, 37.0, 42.0]:
				_aa_capsule(im, Vector2(lx, 32), Vector2(lx, 52), 2.2, cd)
			_aa_ellipse(im, 29, 27, 16.0, 9.5, c)
			_aa_ellipse(im, 28, 18, 7.5, 7.0, c.lightened(0.10))  # bosse
			_aa_capsule(im, Vector2(41, 27), Vector2(49, 15), 3.8, c)
			_aa_ellipse(im, 53, 15, 5.8, 4.0, c)
			_aa_circle(im, 54, 14, 1.2, Color("#181512"))
		"megabeetle":
			im = _img(44, 40)
			var c := Color("#706438")
			for lx in [-1, 1]:
				for oy in [19.0, 24.0, 29.0]:
					_aa_capsule(im, Vector2(22 + lx * 7, oy), Vector2(22 + lx * 13, oy + 2), 1.3, c.darkened(0.3))
			_aa_ellipse(im, 22, 24, 10.5, 8.0, c)
			_aa_ellipse(im, 20, 22, 7.0, 5.0, c.lightened(0.16))
			_aa_circle(im, 31, 22, 4.2, c.darkened(0.2))
			_aa_circle(im, 33, 21, 1.0, Color("#e84238"))
		"spelopede":
			im = _img(52, 46)
			var c := Color("#8a7e4a")
			for lx in [14.0, 20.0, 26.0, 32.0]:
				_aa_capsule(im, Vector2(lx, 26), Vector2(lx - 3, 38), 1.6, c.darkened(0.25))
				_aa_capsule(im, Vector2(lx, 26), Vector2(lx + 4, 38), 1.6, c.darkened(0.25))
			_aa_ellipse(im, 24, 23, 14.0, 7.5, c)
			_aa_ellipse(im, 23, 21, 9.0, 4.8, c.lightened(0.14))
			_aa_circle(im, 38, 21, 5.2, c.darkened(0.18))
			_aa_capsule(im, Vector2(41, 23), Vector2(46, 20), 1.3, Color("#dcd2b4"))
			_aa_circle(im, 40, 19.5, 1.2, Color("#e84238"))
		"megaspider":
			im = _img(64, 54)
			var c := Color("#9a8854")
			var cd := c.darkened(0.32)
			for i in 4:
				var bx := 18.0 + i * 7.0
				_aa_capsule(im, Vector2(bx, 27), Vector2(bx - 6, 44), 2.0, cd)
				_aa_capsule(im, Vector2(bx, 27), Vector2(bx + 7, 44), 2.0, cd)
			_aa_ellipse(im, 20, 24, 11.5, 9.5, c)
			_aa_ellipse(im, 36, 25, 10.0, 7.5, c.lightened(0.12))
			_aa_capsule(im, Vector2(43, 27), Vector2(51, 23), 1.8, Color("#e6dcc0"))
			_aa_capsule(im, Vector2(43, 29), Vector2(50, 31), 1.6, Color("#e6dcc0"))
			_aa_circle(im, 42, 22, 1.4, Color("#f03c30"))
			_aa_circle(im, 45, 24, 1.1, Color("#f03c30"))
		_:
			im = _img(32, 32)
			im.fill(Color.MAGENTA)
	_aa_outline(im, Color(0.10, 0.08, 0.06, 0.88), 1.3)
	_cache[key] = _tex(im)
	return _cache[key]

static func mechanoid(mech_type: String) -> Texture2D:
	## Texture procédurale HD pour les mécanoïdes (scyther / lancer).
	var key := "mech_hd_" + mech_type
	if _cache.has(key):
		return _cache[key]
	var im := _img(52, 62)
	var steel := Color("#b6c0c8")
	var steel_d := Color("#5b646e")
	var white := Color("#e4eaef")
	# jambes articulées
	_aa_capsule(im, Vector2(20, 40), Vector2(16, 56), 2.8, steel_d)
	_aa_capsule(im, Vector2(32, 40), Vector2(36, 56), 2.8, steel_d)
	# châssis blindé
	_aa_ellipse(im, 26, 31, 12.0, 12.0, steel_d)
	_aa_ellipse(im, 26, 29, 10.5, 10.0, white)
	_aa_rrect(im, 19, 26, 14, 5, 1.5, steel)
	# tête capteur + œil rouge
	_aa_circle(im, 26, 14, 7.2, steel_d)
	_aa_circle(im, 26, 13.5, 6.0, white)
	_aa_circle(im, 28, 13.5, 2.2, Color("#e8382e"))
	_aa_circle(im, 27.5, 13.0, 0.8, Color("#ffb0a8"))
	if mech_type == "scyther":
		# lames de faucheur aux deux bras
		_aa_capsule(im, Vector2(14, 27), Vector2(5, 42), 2.2, steel)
		_aa_capsule(im, Vector2(38, 27), Vector2(47, 42), 2.2, steel)
		_aa_capsule(im, Vector2(46, 38), Vector2(49, 48), 1.2, Color("#f2f6fa"))
	else:
		# fusil énergétique intégré
		_aa_rrect(im, 32, 24, 16, 5, 1.5, steel_d)
		_aa_rrect(im, 34, 25, 12, 2.2, 0.8, Color("#68a8d8"))
	_aa_outline(im, Color(0.08, 0.10, 0.12, 0.92), 1.3)
	_cache[key] = _tex(im)
	return _cache[key]

# ================================================================ ICÔNES UI

static func passion_icon(major := false) -> Texture2D:
	## Petite flamme de passion (une ou deux langues) pour l'onglet Travail.
	var key := "passion_%d" % int(major)
	if _cache.has(key):
		return _cache[key]
	var im := _img(14, 14)
	var c1 := Color("#ff9a3c") if major else Color("#ffb84d")
	var c2 := Color("#ff5a26") if major else Color("#ff8c2e")
	# corps de la flamme
	_aa_ellipse(im, 7.0, 8.6, 3.6, 4.4, c2)
	_aa_ellipse(im, 7.0, 9.4, 2.6, 3.2, c1)
	# pointe
	_aa_ellipse(im, 7.0, 4.6, 1.7, 2.6, c2)
	_aa_ellipse(im, 7.0, 5.4, 1.1, 1.8, Color("#ffd88a"))
	# seconde langue si passion majeure
	if major:
		_aa_ellipse(im, 4.4, 7.4, 1.3, 2.2, c2)
		_aa_ellipse(im, 4.4, 8.0, 0.8, 1.4, c1)
	_aa_outline(im, Color(0.35, 0.12, 0.04, 0.6), 0.8)
	return _tex_and_cache(key, im)

static func _tex_and_cache(key: String, im: Image) -> Texture2D:
	## Texture mise en cache (pour les icônes composites récentes).
	var t := _tex(im)
	_cache[key] = t
	return t

static func ui_icon(icon_name: String) -> Texture2D:
	var key := "ui_" + icon_name
	if _cache.has(key):
		return _cache[key]
	var im := _img(28, 28)
	var gold := Color("#e8c362")
	var cream := Color("#ebe4d4")
	var steel := Color("#b6c3cf")
	var red := Color("#e25548")
	var green := Color("#6ed470")
	var wood := Color("#b5834b")

	match icon_name:
		"architect":
			# Marteau & règle d'architecte
			_aa_capsule(im, Vector2(7, 21), Vector2(19, 9), 2.0, wood)
			_aa_rrect(im, 14, 4, 10, 6, 1.5, steel)
			_aa_capsule(im, Vector2(5, 10), Vector2(22, 22), 1.3, gold)
		"orders":
			# Pioche croisée
			_aa_capsule(im, Vector2(6, 22), Vector2(20, 8), 1.8, wood)
			_aa_capsule(im, Vector2(11, 5), Vector2(23, 17), 2.0, steel)
		"zones":
			# Grille de zone
			_aa_rrect(im, 4, 4, 20, 20, 2.5, Color(0.9, 0.78, 0.42, 0.28))
			_aa_capsule(im, Vector2(5, 5), Vector2(23, 5), 1.3, gold)
			_aa_capsule(im, Vector2(23, 5), Vector2(23, 23), 1.3, gold)
			_aa_capsule(im, Vector2(23, 23), Vector2(5, 23), 1.3, gold)
			_aa_capsule(im, Vector2(5, 23), Vector2(5, 5), 1.3, gold)
			_aa_rrect(im, 9, 9, 10, 10, 1.5, green)
		"work":
			# Presse-papiers / liste de priorités
			_aa_rrect(im, 6, 5, 16, 19, 2.5, wood)
			_aa_rrect(im, 8, 7, 12, 15, 1.5, cream)
			_aa_rrect(im, 10, 3, 8, 4, 1.0, steel)
			_aa_capsule(im, Vector2(10, 12), Vector2(18, 12), 1.0, Color("#4a7c44"))
			_aa_capsule(im, Vector2(10, 16), Vector2(18, 16), 1.0, Color("#c79b36"))
			_aa_capsule(im, Vector2(10, 20), Vector2(16, 20), 1.0, Color("#6b665d"))
		"pause":
			_aa_rrect(im, 7, 6, 4.5, 16, 1.2, cream)
			_aa_rrect(im, 16.5, 6, 4.5, 16, 1.2, cream)
		"play1":
			for y in range(6, 23):
				var half := (1.0 - absf(y - 14.0) / 8.5) * 12.0
				_aa_capsule(im, Vector2(9, y), Vector2(9 + half, y), 0.7, cream)
		"play2":
			for ox in [5.0, 14.5]:
				for y in range(7, 22):
					var half := (1.0 - absf(y - 14.0) / 7.5) * 8.0
					_aa_capsule(im, Vector2(ox, y), Vector2(ox + half, y), 0.7, cream)
		"play3":
			for ox in [3.0, 10.5, 18.0]:
				for y in range(8, 21):
					var half := (1.0 - absf(y - 14.0) / 6.5) * 6.0
					_aa_capsule(im, Vector2(ox, y), Vector2(ox + half, y), 0.7, cream)
		"chop":
			_aa_capsule(im, Vector2(6, 22), Vector2(20, 8), 1.8, wood)
			_aa_rrect(im, 15, 5, 8, 9, 2.0, gold)
		"mine":
			_aa_capsule(im, Vector2(6, 22), Vector2(20, 8), 1.8, wood)
			_aa_capsule(im, Vector2(10, 6), Vector2(22, 18), 2.0, Color("#7ab4f5"))
		"harvest":
			_aa_circle(im, 11, 17, 4.2, green)
			_aa_circle(im, 17, 17, 4.2, green)
			_aa_circle(im, 14, 12, 4.2, green.lightened(0.15))
			_aa_circle(im, 11, 17, 1.8, red)
			_aa_circle(im, 17, 16, 1.8, red)
		"deconstruct":
			_aa_capsule(im, Vector2(7, 7), Vector2(21, 21), 2.2, red)
			_aa_capsule(im, Vector2(21, 7), Vector2(7, 21), 2.2, red)
		"loot":
			# Coffre ancien entrouvert : trésor doré
			_aa_rrect(im, 5, 11, 18, 11, 2.2, wood)
			_aa_rrect(im, 6, 7, 16, 6, 2.2, Color("#8a6a3c"))
			_aa_capsule(im, Vector2(13, 9), Vector2(13, 13), 1.2, gold)
			_aa_circle(im, 13, 13, 1.8, gold.lightened(0.2))
		"fire":
			# Flammes de lutte anti-incendie
			_aa_ellipse(im, 14, 18, 6.5, 4.5, Color("#d4622a"))
			_aa_ellipse(im, 14, 15, 4.2, 5.0, Color("#e8943a"))
			_aa_ellipse(im, 14, 13, 2.4, 4.2, Color("#f2c14a"))
		"power":
			# Éclair : panne de courant / réseau électrique
			_aa_rrect(im, 10, 4, 9, 13, 2.0, gold)
			_aa_rrect(im, 10, 4, 4, 8, 1.5, Color("#ffef9e"))
			_aa_capsule(im, Vector2(14, 5), Vector2(9, 15), 1.0, gold.darkened(0.2))
			_aa_rrect(im, 9, 18, 11, 4, 1.5, Color("#8a6a3c"))
		"hunt":
			_aa_circle(im, 14, 14, 8.5, Color(0, 0, 0, 0))
			for a in [0.0, PI * 0.5, PI, PI * 1.5]:
				_aa_capsule(im, Vector2(14 + cos(a) * 4, 14 + sin(a) * 4),
						Vector2(14 + cos(a) * 11, 14 + sin(a) * 11), 1.3, red)
			_aa_circle(im, 14, 14, 2.2, gold)
		"tame":
			# Cœur bleu acier / lasso d'apprivoisement
			_aa_circle(im, 10.5, 11.5, 4.2, Color("#76b8f5"))
			_aa_circle(im, 17.5, 11.5, 4.2, Color("#76b8f5"))
			_aa_ellipse(im, 14, 15.5, 6.2, 5.2, Color("#76b8f5"))
			_aa_circle(im, 14, 14, 2.0, Color("#d8eeff"))
		"slaughter":
			# Couperet rouge
			_aa_capsule(im, Vector2(6, 22), Vector2(14, 14), 1.8, wood)
			_aa_rrect(im, 12, 6, 10, 11, 2.0, red)
			_aa_capsule(im, Vector2(13, 6), Vector2(21, 6), 1.2, cream)
		"animals":
			# Empreinte de patte dorée
			_aa_ellipse(im, 14, 17, 5.2, 4.2, gold)
			for p in [Vector2(8, 10), Vector2(12, 8), Vector2(16.5, 8), Vector2(20, 10)]:
				_aa_circle(im, p.x, p.y, 2.1, gold)
		"pen":
			# Poteaux de clôture
			_aa_rrect(im, 6, 7, 4, 14, 1.0, wood)
			_aa_rrect(im, 18, 7, 4, 14, 1.0, wood)
			_aa_rrect(im, 4, 11, 20, 2.5, 0.8, gold)
			_aa_rrect(im, 4, 16, 20, 2.5, 0.8, gold)
		"restrictions":
			# Bouclier / périmètre autorisé
			_aa_rrect(im, 5, 5, 18, 18, 3.0, Color(0.28, 0.65, 0.85, 0.35))
			_aa_capsule(im, Vector2(6, 6), Vector2(22, 6), 1.4, Color("#6ad2f5"))
			_aa_capsule(im, Vector2(22, 6), Vector2(22, 22), 1.4, Color("#6ad2f5"))
			_aa_capsule(im, Vector2(22, 22), Vector2(6, 22), 1.4, Color("#6ad2f5"))
			_aa_capsule(im, Vector2(6, 22), Vector2(6, 6), 1.4, Color("#6ad2f5"))
			_aa_circle(im, 14, 14, 3.0, cream)
		"cancel":
			_aa_circle(im, 14, 14, 9.5, Color(0.85, 0.25, 0.22, 0.25))
			_aa_capsule(im, Vector2(8, 8), Vector2(20, 20), 2.0, red)
			_aa_capsule(im, Vector2(20, 8), Vector2(8, 20), 2.0, red)
		"stock":
			_aa_rrect(im, 5, 7, 18, 15, 2.5, wood)
			_aa_capsule(im, Vector2(6, 13), Vector2(22, 13), 1.2, Color("#61411f"))
			_aa_capsule(im, Vector2(14, 7), Vector2(14, 21), 1.2, Color("#61411f"))
		"grow":
			_aa_capsule(im, Vector2(14, 23), Vector2(14, 10), 1.5, green)
			_aa_ellipse(im, 9, 13, 4.5, 2.5, green.lightened(0.15))
			_aa_ellipse(im, 19, 13, 4.5, 2.5, green)
		"warning":
			_aa_capsule(im, Vector2(14, 5), Vector2(5, 22), 2.0, gold)
			_aa_capsule(im, Vector2(14, 5), Vector2(23, 22), 2.0, gold)
			_aa_capsule(im, Vector2(5, 22), Vector2(23, 22), 2.0, gold)
			_aa_capsule(im, Vector2(14, 10), Vector2(14, 16), 1.4, cream)
			_aa_circle(im, 14, 19.5, 1.4, cream)
		"med":
			_aa_rrect(im, 11, 5, 6, 18, 1.5, Color("#e8524a"))
			_aa_rrect(im, 5, 11, 18, 6, 1.5, Color("#e8524a"))
		"sword":
			_aa_capsule(im, Vector2(7, 21), Vector2(21, 7), 1.8, steel)
			_aa_capsule(im, Vector2(7, 15), Vector2(13, 21), 1.6, gold)
		"sleep":
			_aa_capsule(im, Vector2(7, 9), Vector2(14, 9), 1.2, Color("#88b8ff"))
			_aa_capsule(im, Vector2(14, 9), Vector2(7, 16), 1.2, Color("#88b8ff"))
			_aa_capsule(im, Vector2(7, 16), Vector2(14, 16), 1.2, Color("#88b8ff"))
			_aa_capsule(im, Vector2(15, 14), Vector2(21, 14), 1.1, Color("#88b8ff"))
			_aa_capsule(im, Vector2(21, 14), Vector2(15, 20), 1.1, Color("#88b8ff"))
			_aa_capsule(im, Vector2(15, 20), Vector2(21, 20), 1.1, Color("#88b8ff"))
		"sun":
			_aa_circle(im, 14, 14, 5.2, gold)
			for i in 8:
				var a := TAU * i / 8.0
				_aa_capsule(im, Vector2(14 + cos(a) * 7.5, 14 + sin(a) * 7.5),
						Vector2(14 + cos(a) * 10.5, 14 + sin(a) * 10.5), 1.1, gold)
		"moon":
			for y in 28:
				for x in 28:
					var d1 := Vector2(x + 0.5 - 14.0, y + 0.5 - 14.0).length()
					var d2 := Vector2(x + 0.5 - 18.0, y + 0.5 - 11.0).length()
					if d1 < 8.0 and d2 > 6.2:
						var cov := clampf((8.0 - d1) * 1.4, 0.0, 1.0) * clampf((d2 - 6.2) * 1.4, 0.0, 1.0)
						_blend_px(im, x, y, Color(0.78, 0.86, 0.98, cov))
		"menu":
			# Engrenage / menu système
			_aa_circle(im, 14, 14, 7.2, steel)
			for i in 8:
				var a := TAU * i / 8.0
				_aa_capsule(im, Vector2(14 + cos(a) * 6.5, 14 + sin(a) * 6.5),
						Vector2(14 + cos(a) * 9.8, 14 + sin(a) * 9.8), 1.9, steel)
			_aa_circle(im, 14, 14, 3.6, Color(0.11, 0.12, 0.14))
		"help":
			_aa_circle(im, 14, 14, 10.5, Color(0.22, 0.36, 0.52))
			_aa_circle(im, 14, 14, 9.0, Color(0.32, 0.56, 0.82))
			_aa_capsule(im, Vector2(11, 10), Vector2(14.5, 8.5), 1.4, cream)
			_aa_capsule(im, Vector2(14.5, 8.5), Vector2(17, 11), 1.4, cream)
			_aa_capsule(im, Vector2(17, 11), Vector2(14, 14.5), 1.4, cream)
			_aa_capsule(im, Vector2(14, 14.5), Vector2(14, 16.5), 1.4, cream)
			_aa_circle(im, 14, 20.0, 1.5, cream)
		"save":
			_aa_rrect(im, 5, 5, 18, 18, 2.5, Color("#4976a8"))
			_aa_rrect(im, 8, 5, 11, 7, 1.0, cream)
			_aa_rrect(im, 8, 14, 12, 9, 1.0, Color("#e4dfd2"))
			_aa_rrect(im, 14, 6, 3, 4, 0.5, Color("#4976a8"))
		"load":
			_aa_rrect(im, 4, 9, 20, 14, 2.5, gold)
			_aa_rrect(im, 5, 6, 9, 4, 1.5, gold)
			_aa_rrect(im, 6, 11, 16, 10, 1.5, Color("#f2d479"))
		"trash":
			_aa_rrect(im, 8, 9, 12, 14, 2.0, red)
			_aa_rrect(im, 6, 6, 16, 3, 1.0, cream)
			_aa_rrect(im, 11, 4, 6, 2, 0.8, cream)
		"target":
			for a in [0.0, PI * 0.5, PI, PI * 1.5]:
				_aa_capsule(im, Vector2(14 + cos(a) * 5, 14 + sin(a) * 5),
						Vector2(14 + cos(a) * 10, 14 + sin(a) * 10), 1.4, gold)
			_aa_circle(im, 14, 14, 2.4, cream)
		"keyboard":
			_aa_rrect(im, 4, 7, 20, 14, 2.5, steel)
			for kx in [7, 11, 15, 19]:
				_aa_rrect(im, kx, 10, 2.5, 2.5, 0.5, Color("#20242a"))
				_aa_rrect(im, kx, 14, 2.5, 2.5, 0.5, Color("#20242a"))
			_aa_rrect(im, 9, 18, 10, 2, 0.5, Color("#20242a"))
		"lock":
			# Cadenas : anse + corps
			_aa_arc(im, Vector2(14, 12), 5.0, PI, TAU, 10, steel, 2.4)
			_aa_capsule(im, Vector2(9, 12), Vector2(9, 15), 1.2, steel)
			_aa_capsule(im, Vector2(19, 12), Vector2(19, 15), 1.2, steel)
			_aa_rrect(im, 6, 14, 16, 11, 2.5, gold)
			_aa_circle(im, 14, 19, 1.8, Color("#3a2e14"))
		"globe":
			# Globe terrestre : sphère, continents, méridien et équateur
			_aa_circle(im, 14, 14, 11.0, Color("#2f5f8f"))
			_aa_circle(im, 14, 14, 9.6, Color("#4c82b8"))
			_aa_ellipse(im, 11, 12, 3.6, 4.4, Color("#85ab64"))
			_aa_ellipse(im, 18, 17, 3.0, 3.6, Color("#85ab64"))
			_aa_capsule(im, Vector2(4.5, 14), Vector2(23.5, 14), 0.6, Color(0.92, 0.95, 1.0, 0.55))
			_aa_capsule(im, Vector2(14, 4.5), Vector2(14, 23.5), 0.6, Color(0.92, 0.95, 1.0, 0.55))
		"flag":
			# Bannière de faction : hampe + fanion rouge
			_aa_capsule(im, Vector2(7, 5), Vector2(7, 24), 1.3, steel)
			_aa_rrect(im, 8, 6, 14, 10, 1.2, red)
			_aa_rrect(im, 8, 6, 14, 3, 1.0, Color("#f08a7c"))
			_aa_circle(im, 7, 4.5, 1.8, gold)
		"scroll":
			# Parchemin de quête : rouleau + lignes + sceau
			_aa_rrect(im, 7, 5, 15, 19, 2.0, Color("#e8dcb8"))
			_aa_rrect(im, 5, 4, 19, 3.5, 1.7, Color("#b5834b"))
			_aa_rrect(im, 5, 21, 19, 3.5, 1.7, Color("#b5834b"))
			_aa_capsule(im, Vector2(10, 11), Vector2(19, 11), 0.8, Color("#8a7a58"))
			_aa_capsule(im, Vector2(10, 14), Vector2(19, 14), 0.8, Color("#8a7a58"))
			_aa_circle(im, 17, 18, 2.2, red)
		"map":
			_aa_rrect(im, 5, 6, 18, 16, 2.5, Color("#85ab64"))
			_aa_capsule(im, Vector2(6, 16), Vector2(16, 10), 1.6, Color("#4c82b8"))
			_aa_capsule(im, Vector2(16, 10), Vector2(22, 15), 1.6, Color("#4c82b8"))
			_aa_circle(im, 14, 12, 2.4, red)
		"schedule":
			# Horloge 24 h : cadran + aiguilles
			_aa_circle(im, 14, 14, 10.5, steel)
			_aa_circle(im, 14, 14, 8.6, Color("#20242a"))
			_aa_circle(im, 14, 14, 1.6, cream)
			# graduations 0/6/12/18 h
			for a in [0.0, PI * 0.5, PI, PI * 1.5]:
				_aa_capsule(im, Vector2(14 + cos(a - PI * 0.5) * 7.2, 14 + sin(a - PI * 0.5) * 7.2),
					Vector2(14 + cos(a - PI * 0.5) * 8.6, 14 + sin(a - PI * 0.5) * 8.6), 0.8, cream)
			_aa_capsule(im, Vector2(14, 14), Vector2(14, 8.0), 1.2, gold)
			_aa_capsule(im, Vector2(14, 14), Vector2(19.0, 16.5), 1.0, red)
		"assign":
			_aa_rrect(im, 8, 6, 12, 16, 2.0, Color("#5a82a8"))
			_aa_rrect(im, 5, 6, 5, 7, 1.5, Color("#5a82a8"))
			_aa_rrect(im, 18, 6, 5, 7, 1.5, Color("#5a82a8"))
			_aa_capsule(im, Vector2(14, 7), Vector2(14, 21), 1.0, cream)
		"history":
			_aa_rrect(im, 6, 5, 16, 18, 2.0, cream)
			_aa_capsule(im, Vector2(9, 10), Vector2(19, 10), 1.1, Color("#3a424d"))
			_aa_capsule(im, Vector2(9, 14), Vector2(19, 14), 1.1, Color("#3a424d"))
			_aa_capsule(im, Vector2(9, 18), Vector2(16, 18), 1.1, Color("#3a424d"))
		"eye":
			# Œil : suivre la sélection
			_aa_ellipse(im, 14, 14, 11.5, 7.0, steel)
			_aa_ellipse(im, 14, 14, 10.2, 5.8, cream)
			_aa_circle(im, 14, 14, 4.6, Color("#4c82b8"))
			_aa_circle(im, 14, 14, 2.3, Color("#14181d"))
			_aa_circle(im, 12.4, 12.4, 1.0, Color(1, 1, 1, 0.9))
		"forbid", "allow", "forbid_door", "allow_door":
			# Interdit / autorisé : cercle barré (rouge) ou coché (vert) autour d'un objet ou d'une porte
			var allowed := icon_name.begins_with("allow")
			var ring_col := green if allowed else red
			_aa_circle(im, 14, 14, 11.5, ring_col)
			_aa_circle(im, 14, 14, 9.3, Color("#1c2026"))
			if icon_name.ends_with("door"):
				_aa_rrect(im, 10, 7.5, 8, 13, 1.2, wood)
				_aa_circle(im, 16, 14.5, 0.9, gold)
			else:
				_aa_rrect(im, 8.5, 10, 11, 9, 1.5, wood)
				_aa_capsule(im, Vector2(9, 13.5), Vector2(19, 13.5), 0.7, Color("#61411f"))
			if allowed:
				_aa_capsule(im, Vector2(15, 18.5), Vector2(18, 21.5), 1.5, green.lightened(0.2))
				_aa_capsule(im, Vector2(18, 21.5), Vector2(24, 13.5), 1.5, green.lightened(0.2))
			else:
				_aa_capsule(im, Vector2(7, 7), Vector2(21, 21), 1.9, red)
		"demolish":
			# Marteau de démolition + gravats
			_aa_rrect(im, 4, 20, 7, 5, 1.0, Color("#8a8f96"))
			_aa_rrect(im, 11, 22, 6, 3, 0.8, Color("#6b7078"))
			_aa_rrect(im, 18, 21, 6, 4, 1.0, Color("#8a8f96"))
			_aa_capsule(im, Vector2(7, 19), Vector2(17, 9), 1.7, wood)
			_aa_capsule(im, Vector2(15, 5), Vector2(23, 13), 3.4, steel)
			_aa_capsule(im, Vector2(16, 6), Vector2(21, 11), 1.4, Color("#e1e9f0"))
		"stats":
			_aa_rrect(im, 5, 16, 4, 7, 1.0, Color("#4c82b8"))
			_aa_rrect(im, 12, 11, 4, 12, 1.0, green)
			_aa_rrect(im, 19, 6, 4, 17, 1.0, gold)
		_:
			_aa_circle(im, 14, 14, 7.0, gold)

	_cache[key] = _tex(im)
	return _cache[key]

# ================================================================ DIVERS

static func shadow() -> Texture2D:
	if _cache.has("shadow_hd"):
		return _cache["shadow_hd"]
	var im := _img(48, 32)
	for y in 32:
		for x in 48:
			var nx := (x + 0.5 - 24.0) / 22.0
			var ny := (y + 0.5 - 16.0) / 13.0
			var d := sqrt(nx * nx + ny * ny)
			if d < 1.0:
				var a := pow(1.0 - d, 1.5) * 0.42
				im.set_pixel(x, y, Color(0.03, 0.02, 0.01, a))
	_cache["shadow_hd"] = _tex(im)
	return _cache["shadow_hd"]

static func light_glow() -> Texture2D:
	if _cache.has("glow_hd"):
		return _cache["glow_hd"]
	var im := _img(128, 128)
	var c := Vector2(64, 64)
	for y in 128:
		for x in 128:
			var d := Vector2(x, y).distance_to(c) / 64.0
			if d < 1.0:
				var a := pow(1.0 - d, 1.65)
				im.set_pixel(x, y, Color(1.0, 0.78, 0.46, a * 0.92))
	_cache["glow_hd"] = _tex(im)
	return _cache["glow_hd"]

static func vignette() -> Texture2D:
	## Vignettage doux cinématique.
	if _cache.has("vignette_hd"):
		return _cache["vignette_hd"]
	var im := _img(256, 256)
	for y in 256:
		for x in 256:
			var d := Vector2(x, y).distance_to(Vector2(128, 128)) / 181.0
			if d > 0.52:
				var a := clampf((d - 0.52) / 0.48, 0.0, 1.0) * 0.34
				im.set_pixel(x, y, Color(0.03, 0.02, 0.02, a))
	_cache["vignette_hd"] = _tex(im)
	return _cache["vignette_hd"]

static func cliff_shadow() -> Texture2D:
	## Ombre douce projetée au pied sud des falaises et murs.
	if _cache.has("cliff_shadow_hd"):
		return _cache["cliff_shadow_hd"]
	var im := _img(48, 20)
	for y in 20:
		var yf := float(y) / 19.0
		var a := pow(1.0 - yf, 1.55) * 0.34
		for x in 48:
			im.set_pixel(x, y, Color(0.02, 0.015, 0.01, a))
	_cache["cliff_shadow_hd"] = _tex(im)
	return _cache["cliff_shadow_hd"]

static func floor(floor_id: int, variant := 0) -> Texture2D:
	## Texture de sol construisible (vague 11) — 16×16 (compatibilité tests).
	var key := "floor_%d_%d" % [floor_id, variant]
	if _cache.has(key):
		return _cache[key]
	var hd: Image = floor_hd(floor_id, variant).get_image()
	var im := hd.duplicate()
	im.resize(16, 16, Image.INTERPOLATE_BILINEAR)
	_cache[key] = _tex(im)
	return _cache[key]

static func floor_hd(floor_id: int, variant := 0) -> Texture2D:
	## Texture de sol construisible HD — 48×48 (échelle 1/3 pour tuile 16 px).
	var key := "floor_hd_%d_%d" % [floor_id, variant]
	if _cache.has(key):
		return _cache[key]
	var d: Dictionary = Defs.FLOORS.get(floor_id, Defs.FLOORS[Defs.FLOOR_WOOD])
	var base: Color = d.c
	var rng := _rng(key)
	var im := _img(48, 48)
	match floor_id:
		Defs.FLOOR_WOOD:
			for plank in 4:
				var y0 := plank * 12
				var c := _jitter(base, rng, 0.07)
				var joint := (plank * 19 + variant * 11) % 42 + 3
				for y in range(y0, y0 + 12):
					var is_seam := (y == y0)
					var is_hi := (y == y0 + 1)
					for x in 48:
						var px := _jitter(c, rng, 0.025)
						if is_seam or x == joint:
							px = c.darkened(0.36)
						elif is_hi:
							px = c.lightened(0.10)
						elif (y - y0) % 4 == 2 and ((x + plank * 7) % 9 < 4):
							px = c.darkened(0.05)
						im.set_pixel(x, y, px)
		Defs.FLOOR_STONE:
			for y in 48:
				for x in 48:
					var row := int(y / 24.0)
					var x_off := (x + (24 if row == 1 else 0)) % 48
					var c := _jitter(base, rng, 0.05)
					if y % 24 == 0 or x_off % 24 == 0:
						c = c.darkened(0.32)
					elif y % 24 == 1 or x_off % 24 == 1:
						c = c.lightened(0.08)
					im.set_pixel(x, y, c)
		Defs.FLOOR_METAL:
			for y in 48:
				for x in 48:
					var c := _jitter(base, rng, 0.02)
					if x == 0 or y == 0:
						c = c.darkened(0.28)
					elif x == 1 or y == 1:
						c = c.lightened(0.12)
					im.set_pixel(x, y, c)
			for p in [Vector2(7, 7), Vector2(40, 7), Vector2(7, 40), Vector2(40, 40)]:
				_aa_circle(im, p.x, p.y, 1.8, base.darkened(0.25))
				_aa_circle(im, p.x - 0.3, p.y - 0.4, 1.3, base.lightened(0.38))
		Defs.FLOOR_CARPET:
			for y in 48:
				for x in 48:
					var c := _jitter(base, rng, 0.04)
					if ((x + y) % 6 == 0) or ((x - y + 48) % 8 == 0):
						c = c.lightened(0.07)
					im.set_pixel(x, y, c)
		_:
			im.fill(base)
	_cache[key] = _tex(im)
	return _cache[key]

static func filth(type: String, variant := 0) -> Texture2D:
	## Tache de saleté HD — 48×48 transparent, taches organiques anti-aliasées.
	var key := "filth_hd_%s_%d" % [type, variant]
	if _cache.has(key):
		return _cache[key]
	var col: Color = Defs.FILTH_TYPES.get(type, Defs.FILTH_TYPES[Defs.FILTH_BLOOD]).c
	var rng := _rng(key)
	var im := _img(48, 48)
	var blobs := 4 + rng.randi() % 4
	for i in blobs:
		var cx := rng.randf_range(9.0, 39.0)
		var cy := rng.randf_range(9.0, 39.0)
		var rx := rng.randf_range(4.0, 10.0)
		var ry := rng.randf_range(3.5, 8.5)
		_aa_ellipse(im, cx, cy, rx, ry, Color(col.r, col.g, col.b, 0.42))
		_aa_ellipse(im, cx - 0.6, cy - 0.6, rx * 0.6, ry * 0.6, Color(col.r, col.g, col.b, 0.30))
	_cache[key] = _tex(im)
	return _cache[key]
