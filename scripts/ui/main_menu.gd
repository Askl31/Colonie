class_name MainMenu
extends CanvasLayer
## Écran de démarrage (vague 16, design refondu) :
## Arrière-plan atmosphérique procédural (ciel étoilé, planète en croissant,
## reliefs nocturnes, campement et feu de camp animé) et carte centrale ardoise
## & laiton regroupant Continuer / Nouvelle partie / Tutoriel / Charger / Options / Quitter.

const C_BG := Color(0.042, 0.050, 0.068, 1.0)
const C_PANEL := Color(0.080, 0.090, 0.110, 0.92)
const C_PANEL_INNER := Color(0.110, 0.122, 0.145, 0.94)
const C_CARD := Color(0.135, 0.148, 0.175, 0.96)
const C_CARD_HOVER := Color(0.195, 0.212, 0.245, 1.0)
const C_CARD_ACT := Color(0.245, 0.210, 0.138, 0.98)
const C_CARD_PRIMARY := Color(0.155, 0.148, 0.125, 0.98)
const C_CARD_PRIMARY_HOVER := Color(0.220, 0.205, 0.160, 1.0)
const C_CARD_DISABLED := Color(0.095, 0.102, 0.118, 0.72)
const C_BORDER := Color(0.38, 0.35, 0.29, 0.90)
const C_BORDER_PANEL := Color(0.55, 0.47, 0.31, 0.85)
const C_BORDER_DISABLED := Color(0.22, 0.23, 0.26, 0.55)
const C_GOLD := Color(0.92, 0.76, 0.34, 1.0)
const C_GOLD_SOFT := Color(0.84, 0.69, 0.36, 0.85)
const C_TEXT := Color(0.94, 0.91, 0.86)
const C_MUTED := Color(0.64, 0.62, 0.58)
const C_DIM := Color(0.45, 0.45, 0.46)
const C_DANGER_BG := Color(0.28, 0.11, 0.11, 0.96)
const C_DANGER_BORDER := Color(0.84, 0.34, 0.30, 0.95)

var main_box: VBoxContainer
var load_box: VBoxContainer
var options_box: VBoxContainer
var graphics_box: VBoxContainer
var graphics_panel: GraphicsSettingsPanel
var error_label: Label
var continue_btn: Button

var _card_panel: PanelContainer
var _continue_title_lbl: Label
var _continue_sub_lbl: Label
var _continue_badge_lbl: Label
var _continue_icon: TextureRect
var _newgame_sub_lbl: Label
var _tuto_badge_lbl: Label
var _load_badge_lbl: Label
var _preset_summary_lbl: Label
var _load_list: VBoxContainer
var _load_count_lbl: Label
var _backdrop: _StartBackdrop
var _view_tween: Tween

var _vol_slider: HSlider
var _vol_label: Label
var _speed_choice: OptionButton
var _biome_choice: OptionButton
var _scenario_choice: OptionButton
var _storyteller_choice: OptionButton
var _seed_input: LineEdit

var active_view := "main"

# ================================================================ Fond animé procédural

class _StartBackdrop extends Control:
	## Ciel nocturne dégradé, planète procédurale en croissant, étoiles scintillantes,
	## trois plans de montagnes, avant-poste éclairé, éolienne et braises montantes.
	var _sky_tex: Texture2D
	var _planet_tex: Texture2D
	var _glow_tex: Texture2D
	var _vignette_tex: Texture2D
	var _stars: Array[Dictionary] = []
	var _embers: Array[Dictionary] = []
	var _ridge_far: PackedVector2Array = PackedVector2Array()
	var _ridge_mid: PackedVector2Array = PackedVector2Array()
	var _ridge_near: PackedVector2Array = PackedVector2Array()
	var _trees_mid: Array[Dictionary] = []
	var _trees_near: Array[Dictionary] = []
	var _time := 0.0
	var _last_size := Vector2.ZERO

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sky_tex = _build_sky_texture()
		_planet_tex = _build_planet_texture()
		_glow_tex = TexGen.light_glow()
		_vignette_tex = TexGen.vignette()
		_init_particles()

	func _init_particles() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 20261205
		for _i in 105:
			_stars.append({
				"u": rng.randf_range(0.01, 0.99),
				"v": rng.randf_range(0.02, 0.64),
				"r": rng.randf_range(0.7, 1.7),
				"alpha": rng.randf_range(0.22, 0.85),
				"speed": rng.randf_range(0.9, 2.6),
				"phase": rng.randf_range(0.0, TAU),
				"tint": [
					Color(0.94, 0.96, 1.0),
					Color(1.0, 0.93, 0.78),
					Color(0.76, 0.86, 1.0),
				][rng.randi() % 3],
				"cross": rng.randf() < 0.09,
			})
		for _i in 22:
			_embers.append({
				"x_off": rng.randf_range(-0.04, 0.06),
				"phase": rng.randf(),
				"speed": rng.randf_range(0.045, 0.11),
				"drift": rng.randf_range(6.0, 18.0),
				"freq": rng.randf_range(1.5, 3.4),
				"r": rng.randf_range(1.0, 2.2),
			})

	func _rebuild_silhouettes(sz: Vector2) -> void:
		_last_size = sz
		var w := maxf(sz.x, 320.0)
		var h := maxf(sz.y, 240.0)
		_ridge_far = _make_ridge(w, h, 0.74, 0.055, 1.7, 0.4, 34)
		_ridge_mid = _make_ridge(w, h, 0.80, 0.045, 2.5, 1.9, 42)
		_ridge_near = _make_ridge(w, h, 0.87, 0.028, 3.6, 3.4, 48)
		# Petit plateau calme à gauche sur le plan proche pour le campement
		var camp_u := 0.185
		var camp_y := h * 0.845
		for i in range(1, _ridge_near.size() - 1):
			var pt := _ridge_near[i]
			var dist := absf(pt.x / w - camp_u)
			if dist < 0.075:
				var blend := smoothstep(0.075, 0.022, dist)
				_ridge_near[i] = Vector2(pt.x, lerpf(pt.y, camp_y, blend))

		var rng := RandomNumberGenerator.new()
		rng.seed = 88421
		_trees_mid.clear()
		for i in 28:
			var u := 0.02 + float(i) / 27.0 * 0.96 + rng.randf_range(-0.012, 0.012)
			if absf(u - 0.185) < 0.07:
				continue
			_trees_mid.append({
				"u": clampf(u, 0.01, 0.99),
				"h": rng.randf_range(16.0, 30.0),
				"w": rng.randf_range(6.5, 11.0),
			})
		_trees_near.clear()
		for i in 20:
			var u := 0.015 + float(i) / 19.0 * 0.97 + rng.randf_range(-0.015, 0.015)
			if absf(u - 0.185) < 0.095 or absf(u - 0.50) < 0.16:
				continue
			_trees_near.append({
				"u": clampf(u, 0.01, 0.99),
				"h": rng.randf_range(26.0, 46.0),
				"w": rng.randf_range(10.0, 16.0),
			})

	func _make_ridge(w: float, h: float, base_v: float, amp: float,
			freq: float, phase: float, steps: int) -> PackedVector2Array:
		var pts := PackedVector2Array()
		pts.append(Vector2(0.0, h))
		for i in steps + 1:
			var u := float(i) / float(steps)
			var n := sin(u * TAU * freq + phase) * 0.55 \
				+ sin(u * TAU * freq * 2.3 + phase * 1.7) * 0.30 \
				+ cos(u * TAU * freq * 4.7 + phase * 0.6) * 0.15
			var v := base_v - absf(n) * amp - sin(u * PI) * 0.012
			pts.append(Vector2(u * w, v * h))
		pts.append(Vector2(w, h))
		return pts

	func _ridge_y_at(poly: PackedVector2Array, x: float) -> float:
		if poly.size() < 4:
			return size.y * 0.85
		for i in range(1, poly.size() - 2):
			var a := poly[i]
			var b := poly[i + 1]
			if x >= a.x and x <= b.x and b.x > a.x:
				var t := (x - a.x) / (b.x - a.x)
				return lerpf(a.y, b.y, t)
		return poly[1].y

	func _build_sky_texture() -> Texture2D:
		var grad := Gradient.new()
		grad.colors = PackedColorArray([
			Color(0.032, 0.040, 0.058, 1.0),
			Color(0.048, 0.060, 0.088, 1.0),
			Color(0.072, 0.086, 0.118, 1.0),
			Color(0.112, 0.108, 0.128, 1.0),
			Color(0.052, 0.055, 0.072, 1.0),
		])
		grad.offsets = PackedFloat32Array([0.0, 0.36, 0.68, 0.84, 1.0])
		var gt := GradientTexture2D.new()
		gt.gradient = grad
		gt.width = 64
		gt.height = 512
		gt.fill = GradientTexture2D.FILL_LINEAR
		gt.fill_from = Vector2(0.5, 0.0)
		gt.fill_to = Vector2(0.5, 1.0)
		return gt

	func _hash2(ix: int, iy: int) -> float:
		var n := (ix * 374761393 + iy * 668265263) ^ 1442695041
		n = (n ^ (n >> 13)) * 1274126177
		return float((n ^ (n >> 16)) & 0xffff) / 65535.0

	func _vnoise(x: float, y: float) -> float:
		var ix := int(floor(x))
		var iy := int(floor(y))
		var fx := x - float(ix)
		var fy := y - float(iy)
		var ux := fx * fx * (3.0 - 2.0 * fx)
		var uy := fy * fy * (3.0 - 2.0 * fy)
		var a := _hash2(ix, iy)
		var b := _hash2(ix + 1, iy)
		var c := _hash2(ix, iy + 1)
		var d := _hash2(ix + 1, iy + 1)
		return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uy)

	func _fbm(x: float, y: float) -> float:
		var v := 0.0
		var amp := 0.52
		var fx := x
		var fy := y
		for _i in 4:
			v += amp * _vnoise(fx, fy)
			fx = fx * 2.07 + 13.7
			fy = fy * 2.07 - 7.3
			amp *= 0.5
		return v

	func _build_planet_texture() -> Texture2D:
		## Planète lointaine 256×256 : continents fBm organiques, croissant ambré et halo doux.
		var sz := 256
		var im := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		im.fill(Color(0, 0, 0, 0))
		var center := Vector2(128.0, 128.0)
		var rad := 76.0
		var sun_dir := Vector3(-0.68, -0.44, 0.59).normalized()
		for y in sz:
			for x in sz:
				var p := Vector2(x + 0.5, y + 0.5) - center
				var d := p.length()
				if d > rad + 40.0:
					continue
				if d <= rad + 1.0:
					var edge_aa := clampf((rad + 0.8 - d) * 1.1, 0.0, 1.0)
					var nx := p.x / rad
					var ny := p.y / rad
					var nz := sqrt(maxf(0.0, 1.0 - nx * nx - ny * ny))
					var nrm := Vector3(nx, ny, nz)
					var ndl := nrm.dot(sun_dir)
					var lit := smoothstep(-0.14, 0.58, ndl)
					# projection sphérique douce pour éviter tout étirement plat
					var sx := nx * (1.25 - nz * 0.35) * 3.4
					var sy := ny * (1.25 - nz * 0.35) * 3.4
					var cont := _fbm(sx + 4.2, sy + 9.1)
					var detail := _fbm(sx * 2.3 - 1.5, sy * 2.3 + 5.4)
					var clouds := smoothstep(0.56, 0.82, _fbm(sx * 1.4 + 12.0, sy * 2.8 + 2.0))
					var land := smoothstep(0.45, 0.68, cont)
					var dark_side := Color(0.048, 0.060, 0.088)
					var sea_tone := Color(0.18, 0.22, 0.28).lerp(Color(0.30, 0.36, 0.44), detail * 0.5)
					var land_tone := Color(0.52, 0.41, 0.24).lerp(Color(0.76, 0.61, 0.34), detail)
					var surf := sea_tone.lerp(land_tone, land)
					surf = surf.lerp(Color(0.86, 0.82, 0.72), clouds * 0.35)
					var col := dark_side.lerp(surf, 0.14 + 0.80 * lit)
					# teinte chaude au terminateur + liseré atmosphérique
					var term := exp(-pow((ndl - 0.02) * 5.2, 2.0)) * 0.24
					col = col.lerp(Color(0.85, 0.52, 0.24), term)
					var rim := pow(1.0 - nz, 2.6) * smoothstep(-0.12, 0.50, ndl)
					col = col.lerp(Color(0.95, 0.82, 0.54), rim * 0.60)
					col.a = edge_aa * 0.90
					im.set_pixel(x, y, col)
				else:
					var halo := exp(-(d - rad) * 0.085) * 0.18
					var side := clampf((-p.x * 0.68 - p.y * 0.44) / rad * 0.5 + 0.5, 0.0, 1.0)
					var hcol := Color(0.32, 0.44, 0.64).lerp(Color(0.88, 0.68, 0.34), side * 0.52)
					hcol.a = halo * (0.30 + 0.70 * side)
					im.set_pixel(x, y, hcol)
		return ImageTexture.create_from_image(im)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_time += delta
		queue_redraw()

	func _draw() -> void:
		var sz := size
		if sz.x <= 1.0 or sz.y <= 1.0:
			return
		if sz != _last_size:
			_rebuild_silhouettes(sz)

		# 1. Ciel dégradé
		draw_texture_rect(_sky_tex, Rect2(Vector2.ZERO, sz), false)

		# 2. Planète en croissant (haut-droite, équilibrant le campement en bas-gauche)
		var planet_size := clampf(sz.y * 0.36, 220.0, 340.0)
		var planet_pos := Vector2(sz.x * 0.80 - planet_size * 0.5, sz.y * 0.23 - planet_size * 0.5)
		draw_texture_rect(_planet_tex, Rect2(planet_pos, Vector2(planet_size, planet_size)), false)

		# 3. Étoiles scintillantes
		for s in _stars:
			var pos := Vector2(float(s.u) * sz.x, float(s.v) * sz.y)
			var pulse := 0.68 + 0.32 * sin(_time * float(s.speed) + float(s.phase))
			var c: Color = s.tint
			c.a = float(s.alpha) * pulse
			var r := float(s.r)
			draw_circle(pos, r, c)
			if s.cross:
				var cr := r * 2.5
				var cc := Color(c.r, c.g, c.b, c.a * 0.45)
				draw_line(pos - Vector2(cr, 0), pos + Vector2(cr, 0), cc, 1.0)
				draw_line(pos - Vector2(0, cr), pos + Vector2(0, cr), cc, 1.0)

		# 4. Lueur horizontale douce derrière les montagnes
		var hor_rect := Rect2(0.0, sz.y * 0.62, sz.x, sz.y * 0.30)
		draw_texture_rect(_glow_tex, Rect2(sz.x * 0.04, sz.y * 0.56, sz.x * 0.38, sz.y * 0.44),
			false, Color(0.85, 0.55, 0.25, 0.10))
		draw_rect(Rect2(0.0, hor_rect.position.y + hor_rect.size.y * 0.45, sz.x, sz.y * 0.12),
			Color(0.16, 0.14, 0.15, 0.18))

		# 5. Montagnes lointaines + intermédiaires + arbres
		draw_colored_polygon(_ridge_far, Color(0.058, 0.068, 0.092, 0.96))
		draw_colored_polygon(_ridge_mid, Color(0.040, 0.048, 0.065, 0.98))
		for tm in _trees_mid:
			var tx := float(tm.u) * sz.x
			var ty := _ridge_y_at(_ridge_mid, tx) + 2.0
			_draw_pine(Vector2(tx, ty), float(tm.w), float(tm.h), Color(0.036, 0.043, 0.058, 0.98))

		# 6. Premier plan + campement de colons
		draw_colored_polygon(_ridge_near, Color(0.025, 0.030, 0.042, 1.0))
		for tn in _trees_near:
			var tx := float(tn.u) * sz.x
			var ty := _ridge_y_at(_ridge_near, tx) + 2.0
			_draw_pine(Vector2(tx, ty), float(tn.w), float(tn.h), Color(0.020, 0.025, 0.035, 1.0))

		_draw_colony_outpost(sz)

		# 7. Braises dorées flottant doucement dans la nuit
		var fire_origin := Vector2(sz.x * 0.205, _ridge_y_at(_ridge_near, sz.x * 0.205) - 4.0)
		for em in _embers:
			var prog := fmod(float(em.phase) + _time * float(em.speed), 1.0)
			var ex := fire_origin.x + float(em.x_off) * sz.x + sin(_time * float(em.freq) + float(em.phase) * 12.0) * float(em.drift)
			var ey := fire_origin.y - prog * (sz.y * 0.42)
			var alpha := sin(prog * PI) * 0.65
			draw_circle(Vector2(ex, ey), float(em.r) * (1.0 - prog * 0.4), Color(0.96, 0.72, 0.28, alpha))

		# 8. Halo sombre subtil au centre pour la lisibilité du menu + vignettage
		draw_texture_rect(_vignette_tex, Rect2(Vector2.ZERO, sz), false)

	func _draw_pine(base: Vector2, w: float, h: float, col: Color) -> void:
		for tier in 3:
			var tf := float(tier)
			var y_bot := base.y - tf * (h * 0.24)
			var y_top := y_bot - h * (0.44 - tf * 0.04)
			var half_w := w * (0.55 - tf * 0.13)
			draw_colored_polygon(PackedVector2Array([
				Vector2(base.x, y_top),
				Vector2(base.x - half_w, y_bot),
				Vector2(base.x + half_w, y_bot),
			]), col)

	func _draw_colony_outpost(sz: Vector2) -> void:
		var base_x := sz.x * 0.165
		var ground_y := _ridge_y_at(_ridge_near, base_x) + 1.0
		var sil := Color(0.020, 0.024, 0.034, 1.0)

		# Petite éolienne qui tourne lentement
		var turb := Vector2(base_x - 38.0, ground_y)
		draw_line(turb, turb + Vector2(0, -54.0), sil, 2.4)
		var hub := turb + Vector2(0, -54.0)
		for i in 3:
			var a := _time * 0.55 + TAU * float(i) / 3.0
			draw_line(hub, hub + Vector2(cos(a), sin(a)) * 18.0, Color(0.14, 0.17, 0.23, 0.92), 1.8)
		draw_circle(hub, 2.4, Color(0.18, 0.21, 0.28, 0.95))

		# Cabane en bois de départ avec toit en pente et fenêtre chaude
		var cab := Rect2(base_x - 16.0, ground_y - 24.0, 38.0, 25.0)
		draw_rect(cab, sil)
		draw_colored_polygon(PackedVector2Array([
			Vector2(cab.position.x - 4.0, cab.position.y),
			Vector2(cab.position.x + cab.size.x * 0.5, cab.position.y - 12.0),
			Vector2(cab.position.x + cab.size.x + 4.0, cab.position.y),
		]), sil)
		# petite cheminée + fumée douce + fenêtre allumée
		draw_rect(Rect2(cab.position.x + 26.0, cab.position.y - 11.0, 5.0, 10.0), sil)
		for si in 5:
			var sp := fmod(_time * 0.16 + float(si) * 0.20, 1.0)
			var sx := cab.position.x + 28.5 + sin(_time * 1.4 + float(si) * 1.7) * (3.0 + sp * 7.0)
			var sy := cab.position.y - 13.0 - sp * 34.0
			draw_circle(Vector2(sx, sy), 2.2 + sp * 4.5, Color(0.32, 0.34, 0.40, sin(sp * PI) * 0.14))
		var win_pulse := 0.85 + 0.15 * sin(_time * 2.3)
		draw_rect(Rect2(cab.position.x + 8.0, cab.position.y + 7.0, 8.0, 7.0),
			Color(0.95, 0.72, 0.30, 0.86 * win_pulse))
		draw_texture_rect(_glow_tex,
			Rect2(cab.position.x - 4.0, cab.position.y - 5.0, 32.0, 32.0),
			false, Color(1.0, 0.72, 0.32, 0.18 * win_pulse))

		# Feu de camp + 4 silhouettes de colons autour
		var fire := Vector2(sz.x * 0.205, _ridge_y_at(_ridge_near, sz.x * 0.205) - 2.0)
		var flicker := 0.88 + 0.12 * sin(_time * 7.5) + 0.06 * cos(_time * 13.0)
		draw_texture_rect(_glow_tex,
			Rect2(fire.x - 75.0, fire.y - 75.0, 150.0, 150.0),
			false, Color(1.0, 0.62, 0.22, 0.28 * flicker))
		draw_circle(fire + Vector2(0, -2.0), 4.0 * flicker, Color(0.96, 0.52, 0.16, 0.90))
		draw_circle(fire + Vector2(0, -3.5), 2.2 * flicker, Color(1.0, 0.85, 0.42, 0.95))
		for offset_x: float in [-16.0, -9.0, 9.0, 16.0]:
			var px := fire.x + offset_x
			var py := _ridge_y_at(_ridge_near, px) + 1.0
			draw_rect(Rect2(px - 2.2, py - 10.0, 4.4, 10.0), sil)
			draw_circle(Vector2(px, py - 12.2), 2.5, sil)

# ================================================================ Cycle de vie

func _init() -> void:
	layer = 20
	_build_ui()

func _unhandled_input(event: InputEvent) -> void:
	if not visible or active_view == "main":
		return
	if event is InputEventKey and event.pressed and not event.is_echo():
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			show_view("main")
			get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- actions

func _on_continue() -> void:
	## Reprise de la dernière partie (sauvegarde rapide F5).
	if not SaveLoad.load_game(SaveLoad.PATH):
		_show_error("Sauvegarde rapide illisible — essayez « Charger une partie ».")
		return
	hide()

func _on_load(path: String) -> void:
	if not SaveLoad.load_game(path):
		_show_error("Sauvegarde illisible.")
		return
	hide()

func _on_new_game(with_tutorial: bool) -> void:
	## Nouvelle partie avec les défauts des options ; le bouton « Tutoriel
	## guidé » lance la séquence bloquante juste après la génération.
	Game.new_game(GameOptions.seed_value(),
		str(GameOptions.get_value("biome")),
		str(GameOptions.get_value("scenario")),
		str(GameOptions.get_value("storyteller")))
	if with_tutorial and Game.tutorial != null:
		Game.tutorial.start()
	hide()

func _on_quit() -> void:
	get_tree().quit(0)

## Bascule entre les vues : "main", "load", "options" ou "graphics" (retour inclus).
func show_view(view: String) -> void:
	active_view = view
	main_box.visible = view == "main"
	load_box.visible = view == "load"
	options_box.visible = view == "options"
	graphics_box.visible = view == "graphics"
	error_label.visible = false
	if view == "main":
		_refresh_continue()
		_refresh_main_summary()
	elif view == "load":
		_rebuild_load_list()
	elif view == "graphics":
		graphics_panel.refresh()
	elif view == "options":
		_refresh_options()
	if is_inside_tree():
		var target_box: Control = {"main": main_box, "load": load_box, "options": options_box,
				"graphics": graphics_box}.get(view, main_box)
		if _view_tween != null:
			_view_tween.kill()
		target_box.modulate.a = 0.0
		_view_tween = create_tween()
		_view_tween.tween_property(target_box, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_CUBIC)

func _show_error(msg: String) -> void:
	error_label.text = msg
	error_label.visible = true

# ---------------------------------------------------------------- construction

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	_backdrop = _StartBackdrop.new()
	root.add_child(_backdrop)

	# Conteneur centré automatiquement quelle que soit la taille ou la vue active
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(500, 0)
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)

	# --- En-tête éditorial : sur-titre encadré + titre doré + accroche
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	col.add_child(header)

	var eyebrow_row := HBoxContainer.new()
	eyebrow_row.alignment = BoxContainer.ALIGNMENT_CENTER
	eyebrow_row.add_theme_constant_override("separation", 12)
	eyebrow_row.add_child(_hairline(48, Color(0.92, 0.76, 0.34, 0.45)))
	var eyebrow := _lbl("C H R O N I Q U E   D E   S U R V I E", 10, C_GOLD_SOFT)
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow_row.add_child(eyebrow)
	eyebrow_row.add_child(_hairline(48, Color(0.92, 0.76, 0.34, 0.45)))
	header.add_child(eyebrow_row)

	var title := _lbl("COLONIE", 54, C_GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.82))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_constant_override("shadow_outline_size", 4)
	header.add_child(title)

	var sub := _lbl("Quatre colons, une planète sauvage — survivez, construisez, prospérez.", 13, Color(0.76, 0.73, 0.67))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.7))
	sub.add_theme_constant_override("shadow_offset_y", 1)
	header.add_child(sub)

	# --- Carte centrale encadrée ardoise & laiton
	_card_panel = PanelContainer.new()
	_card_panel.custom_minimum_size = Vector2(500, 0)
	_card_panel.add_theme_stylebox_override("panel", _style_main_card())
	col.add_child(_card_panel)

	var card_stack := VBoxContainer.new()
	card_stack.add_theme_constant_override("separation", 10)
	_card_panel.add_child(card_stack)

	# --- vue principale : hiérarchie claire + résumé de la configuration
	main_box = VBoxContainer.new()
	main_box.add_theme_constant_override("separation", 8)
	card_stack.add_child(main_box)

	var cont_res := _rich_menu_btn(
		"Continuer la dernière partie",
		"Aucune sauvegarde rapide (F5)",
		"save",
		"F9",
		func(): _on_continue(),
		56,
		true)
	continue_btn = cont_res.btn
	_continue_title_lbl = cont_res.title
	_continue_sub_lbl = cont_res.sub
	_continue_badge_lbl = cont_res.badge
	_continue_icon = cont_res.icon
	main_box.add_child(continue_btn)

	var new_res := _rich_menu_btn(
		"Nouvelle partie libre",
		"Forêt tempérée · Rescapés du crash · Équilibré",
		"map",
		"JOUER",
		func(): _on_new_game(false),
		52,
		true)
	_newgame_sub_lbl = new_res.sub
	main_box.add_child(new_res.btn)

	var tuto_res := _rich_menu_btn(
		"Tutoriel guidé",
		"Nouvelle partie pas à pas · 14 étapes interactives",
		"help",
		"CONSEILLÉ",
		func(): _on_new_game(true),
		48,
		false)
	_tuto_badge_lbl = tuto_res.badge
	tuto_res.btn.tooltip_text = "Apprendre les bases du jeu : une séquence de 14 étapes, le jeu en pause, à vous de jouer."
	main_box.add_child(tuto_res.btn)

	var load_res := _rich_menu_btn(
		"Charger une partie",
		"Reprendre une colonie enregistrée",
		"load",
		"",
		func(): show_view("load"),
		46,
		false)
	_load_badge_lbl = load_res.badge
	main_box.add_child(load_res.btn)

	var opt_res := _rich_menu_btn(
		"Options",
		"Audio, vitesse, biome, scénario et conteur",
		"menu",
		"",
		func(): show_view("options"),
		46,
		false)
	main_box.add_child(opt_res.btn)

	var gfx_res := _rich_menu_btn(
		"Graphismes",
		"Qualité, résolution, VSync, effets de rendu",
		"zones",
		"",
		func(): show_view("graphics"),
		46,
		false)
	main_box.add_child(gfx_res.btn)

	main_box.add_child(_divider())

	var quit_btn := _quit_btn("Quitter le jeu", "cancel", func(): _on_quit())
	main_box.add_child(quit_btn)

	# Bandeau discret de rappel des paramètres actifs
	var preset_bar := PanelContainer.new()
	preset_bar.add_theme_stylebox_override("panel", HUD.style_panel(
		Color(0.06, 0.068, 0.085, 0.85), Color(0.28, 0.26, 0.22, 0.65), 6, 8))
	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	_preset_summary_lbl = _lbl("", 11, C_MUTED)
	_preset_summary_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_summary_lbl.clip_text = true
	preset_row.add_child(_preset_summary_lbl)
	var edit_preset_btn := Button.new()
	edit_preset_btn.text = "Configurer ▸"
	edit_preset_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	edit_preset_btn.focus_mode = Control.FOCUS_NONE
	edit_preset_btn.add_theme_font_size_override("font_size", 11)
	edit_preset_btn.add_theme_color_override("font_color", C_GOLD_SOFT)
	edit_preset_btn.add_theme_color_override("font_hover_color", C_GOLD)
	edit_preset_btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	edit_preset_btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	edit_preset_btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	edit_preset_btn.pressed.connect(func(): show_view("options"))
	preset_row.add_child(edit_preset_btn)
	preset_bar.add_child(preset_row)
	main_box.add_child(preset_bar)

	# --- sous-vue chargement
	load_box = VBoxContainer.new()
	load_box.add_theme_constant_override("separation", 10)
	load_box.visible = false
	card_stack.add_child(load_box)

	var load_hdr := HBoxContainer.new()
	load_hdr.add_theme_constant_override("separation", 8)
	load_hdr.add_child(_icon_rect("load", 20))
	var load_title := _lbl("CHARGER UNE PARTIE", 15, C_GOLD)
	load_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_hdr.add_child(load_title)
	_load_count_lbl = _lbl("", 11, C_MUTED)
	load_hdr.add_child(_load_count_lbl)
	load_box.add_child(load_hdr)
	load_box.add_child(_divider())

	var load_scroll := ScrollContainer.new()
	load_scroll.custom_minimum_size = Vector2(0, 250)
	load_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_load_list = VBoxContainer.new()
	_load_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_list.add_theme_constant_override("separation", 7)
	load_scroll.add_child(_load_list)
	load_box.add_child(load_scroll)
	load_box.add_child(_back_btn(func(): show_view("main")))

	# --- sous-vue options
	options_box = VBoxContainer.new()
	options_box.add_theme_constant_override("separation", 10)
	options_box.visible = false
	card_stack.add_child(options_box)

	var opt_hdr := HBoxContainer.new()
	opt_hdr.add_theme_constant_override("separation", 8)
	opt_hdr.add_child(_icon_rect("menu", 20))
	var opt_title := _lbl("OPTIONS & NOUVELLE PARTIE", 15, C_GOLD)
	opt_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_hdr.add_child(opt_title)
	options_box.add_child(opt_hdr)
	options_box.add_child(_divider())
	_build_options()
	options_box.add_child(_back_btn(func(): show_view("main")))

	# --- sous-vue graphismes (panneau réutilisable, aussi présent dans le menu système)
	graphics_box = VBoxContainer.new()
	graphics_box.add_theme_constant_override("separation", 10)
	graphics_box.visible = false
	card_stack.add_child(graphics_box)

	var gfx_hdr := HBoxContainer.new()
	gfx_hdr.add_theme_constant_override("separation", 8)
	gfx_hdr.add_child(_icon_rect("zones", 20))
	var gfx_title := _lbl("GRAPHISMES", 15, C_GOLD)
	gfx_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gfx_hdr.add_child(gfx_title)
	graphics_box.add_child(gfx_hdr)
	graphics_box.add_child(_divider())
	graphics_panel = GraphicsSettingsPanel.new(470)
	graphics_box.add_child(graphics_panel)
	graphics_box.add_child(_back_btn(func(): show_view("main")))

	# message d'erreur éventuel
	error_label = _lbl("", 12, Color(0.95, 0.45, 0.40))
	error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error_label.visible = false
	card_stack.add_child(error_label)

	# --- Pied de page discret
	var footer := MarginContainer.new()
	footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	footer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	footer.offset_top = -36
	footer.offset_bottom = 0
	footer.add_theme_constant_override("margin_left", 24)
	footer.add_theme_constant_override("margin_right", 24)
	footer.add_theme_constant_override("margin_bottom", 14)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(footer)

	var f_row := HBoxContainer.new()
	f_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f_left := _lbl("COLONIE · Simulation & survie", 11, Color(0.55, 0.54, 0.50, 0.72))
	f_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_row.add_child(f_left)
	var f_right := _lbl("Échap Retour  ·  F1 Aide en jeu  ·  F5 / F9 Sauvegarde rapide", 11,
		Color(0.55, 0.54, 0.50, 0.72))
	f_row.add_child(f_right)
	footer.add_child(f_row)

	_refresh_continue()
	_refresh_main_summary()

func _build_options() -> void:
	# Carte 1 : Affichage & Audio
	var sys_card := PanelContainer.new()
	sys_card.add_theme_stylebox_override("panel", HUD.style_panel(C_PANEL_INNER, C_BORDER, 6, 12))
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	sv.add_child(_lbl("AUDIO & VITESSE", 11, C_GOLD))

	var gfx_btn := Button.new()
	gfx_btn.text = "Graphismes et affichage  ▸"
	gfx_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	gfx_btn.focus_mode = Control.FOCUS_NONE
	gfx_btn.custom_minimum_size = Vector2(0, 32)
	gfx_btn.add_theme_font_size_override("font_size", 12)
	gfx_btn.add_theme_color_override("font_color", C_TEXT)
	gfx_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	gfx_btn.add_theme_stylebox_override("normal", HUD.style_button(C_CARD, C_BORDER, 12, 5))
	gfx_btn.add_theme_stylebox_override("hover", HUD.style_button(C_CARD_HOVER, C_GOLD, 12, 5))
	gfx_btn.add_theme_stylebox_override("pressed", HUD.style_button(C_CARD_ACT, C_GOLD, 12, 5))
	gfx_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	gfx_btn.pressed.connect(func(): show_view("graphics"))
	sv.add_child(gfx_btn)

	var vh := HBoxContainer.new()
	vh.add_theme_constant_override("separation", 10)
	var vl := _lbl("Volume audio", 12, C_TEXT)
	vl.custom_minimum_size = Vector2(128, 0)
	vh.add_child(vl)
	_vol_slider = HSlider.new()
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 100.0
	_vol_slider.step = 5.0
	_vol_slider.value = float(GameOptions.get_value("volume"))
	_vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_vol_slider.custom_minimum_size = Vector2(0, 20)
	_vol_slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_slider(_vol_slider)
	_vol_slider.value_changed.connect(func(val: float):
		GameOptions.set_value("volume", val)
		_vol_label.text = "%d %%" % roundi(val))
	vh.add_child(_vol_slider)
	_vol_label = _lbl("%d %%" % roundi(float(GameOptions.get_value("volume"))), 12, C_GOLD)
	_vol_label.custom_minimum_size = Vector2(44, 0)
	_vol_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vh.add_child(_vol_label)
	sv.add_child(vh)

	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 10)
	var sl := _lbl("Vitesse par défaut", 12, C_TEXT)
	sl.custom_minimum_size = Vector2(128, 0)
	sh.add_child(sl)
	_speed_choice = OptionButton.new()
	for i in 3:
		_speed_choice.add_item("×%d" % (i + 1), i)
	_speed_choice.selected = clampi(int(GameOptions.get_value("default_speed")) - 1, 0, 2)
	_style_option(_speed_choice)
	_speed_choice.item_selected.connect(func(idx: int):
		GameOptions.set_value("default_speed", idx + 1))
	sh.add_child(_speed_choice)
	sv.add_child(sh)
	sys_card.add_child(sv)
	options_box.add_child(sys_card)

	# Carte 2 : Défauts de la prochaine nouvelle partie
	var game_card := PanelContainer.new()
	game_card.add_theme_stylebox_override("panel", HUD.style_panel(C_PANEL_INNER, C_BORDER, 6, 12))
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 8)
	gv.add_child(_lbl("PROCHAINE NOUVELLE PARTIE", 11, C_GOLD))

	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	var bl := _lbl("Biome", 12, C_TEXT)
	bl.custom_minimum_size = Vector2(92, 0)
	bh.add_child(bl)
	_biome_choice = OptionButton.new()
	for bid in Defs.BIOMES:
		var b: Dictionary = Defs.BIOMES[bid]
		_biome_choice.add_item("%s — %s" % [b.name, b.desc], _biome_choice.item_count)
		_biome_choice.set_item_metadata(_biome_choice.item_count - 1, bid)
		if bid == str(GameOptions.get_value("biome")):
			_biome_choice.selected = _biome_choice.item_count - 1
	_style_option(_biome_choice)
	_biome_choice.item_selected.connect(func(idx: int):
		GameOptions.set_value("biome", _biome_choice.get_item_metadata(idx)))
	bh.add_child(_biome_choice)
	gv.add_child(bh)

	var sch := HBoxContainer.new()
	sch.add_theme_constant_override("separation", 10)
	var scl := _lbl("Scénario", 12, C_TEXT)
	scl.custom_minimum_size = Vector2(92, 0)
	sch.add_child(scl)
	_scenario_choice = OptionButton.new()
	for sid in Defs.SCENARIOS:
		var sd: Dictionary = Defs.SCENARIOS[sid]
		_scenario_choice.add_item("%s — %s" % [sd.name, sd.desc], _scenario_choice.item_count)
		_scenario_choice.set_item_metadata(_scenario_choice.item_count - 1, sid)
		if sid == str(GameOptions.get_value("scenario")):
			_scenario_choice.selected = _scenario_choice.item_count - 1
	_style_option(_scenario_choice)
	_scenario_choice.item_selected.connect(func(idx: int):
		GameOptions.set_value("scenario", _scenario_choice.get_item_metadata(idx)))
	sch.add_child(_scenario_choice)
	gv.add_child(sch)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 10)
	var tl := _lbl("Conteur", 12, C_TEXT)
	tl.custom_minimum_size = Vector2(92, 0)
	th.add_child(tl)
	_storyteller_choice = OptionButton.new()
	for sid in Defs.STORYTELLERS:
		var std: Dictionary = Defs.STORYTELLERS[sid]
		_storyteller_choice.add_item("%s — %s" % [std.name, std.desc], _storyteller_choice.item_count)
		_storyteller_choice.set_item_metadata(_storyteller_choice.item_count - 1, sid)
		if sid == str(GameOptions.get_value("storyteller")):
			_storyteller_choice.selected = _storyteller_choice.item_count - 1
	_style_option(_storyteller_choice)
	_storyteller_choice.item_selected.connect(func(idx: int):
		GameOptions.set_value("storyteller", _storyteller_choice.get_item_metadata(idx)))
	th.add_child(_storyteller_choice)
	gv.add_child(th)

	var gh := HBoxContainer.new()
	gh.add_theme_constant_override("separation", 10)
	var gl := _lbl("Graine", 12, C_TEXT)
	gl.custom_minimum_size = Vector2(92, 0)
	gh.add_child(gl)
	_seed_input = LineEdit.new()
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_input.placeholder_text = "Aléatoire (laisser vide ou saisir un mot/nombre)"
	_seed_input.text = str(GameOptions.get_value("seed"))
	_seed_input.add_theme_font_size_override("font_size", 12)
	_seed_input.add_theme_color_override("font_color", C_TEXT)
	_seed_input.add_theme_color_override("font_placeholder_color", C_DIM)
	_seed_input.add_theme_stylebox_override("normal", HUD.style_button(
		Color(0.065, 0.075, 0.092), C_BORDER, 9, 6))
	_seed_input.add_theme_stylebox_override("focus", HUD.style_button(
		Color(0.075, 0.088, 0.110), C_GOLD, 9, 6))
	_seed_input.text_changed.connect(func(txt: String): GameOptions.set_value("seed", txt))
	gh.add_child(_seed_input)
	gv.add_child(gh)

	game_card.add_child(gv)
	options_box.add_child(game_card)

func _refresh_options() -> void:
	## Réaligne les widgets sur les options courantes (retour dans la vue).
	_vol_slider.value = float(GameOptions.get_value("volume"))
	_vol_label.text = "%d %%" % roundi(float(GameOptions.get_value("volume")))
	_speed_choice.selected = clampi(int(GameOptions.get_value("default_speed")) - 1, 0, 2)
	_select_option_by_meta(_biome_choice, str(GameOptions.get_value("biome")))
	_select_option_by_meta(_scenario_choice, str(GameOptions.get_value("scenario")))
	_select_option_by_meta(_storyteller_choice, str(GameOptions.get_value("storyteller")))
	_seed_input.text = str(GameOptions.get_value("seed"))

func _select_option_by_meta(opt: OptionButton, meta_val: String) -> void:
	for i in opt.item_count:
		if str(opt.get_item_metadata(i)) == meta_val:
			opt.selected = i
			return

func _rebuild_load_list() -> void:
	for c in _load_list.get_children():
		c.queue_free()
	var saves := SaveLoad.list_saves()
	_load_count_lbl.text = "%d disponible%s" % [saves.size(), "s" if saves.size() > 1 else ""] if not saves.is_empty() else ""
	if saves.is_empty():
		var empty_card := PanelContainer.new()
		empty_card.add_theme_stylebox_override("panel", HUD.style_panel(C_PANEL_INNER, C_BORDER, 6, 16))
		var ev := VBoxContainer.new()
		ev.add_theme_constant_override("separation", 4)
		var el1 := _lbl("Aucune sauvegarde trouvée.", 13, C_TEXT)
		el1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ev.add_child(el1)
		var el2 := _lbl("Lancez une nouvelle partie ou utilisez F5 en jeu pour créer une sauvegarde.", 11, C_MUTED)
		el2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		el2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ev.add_child(el2)
		empty_card.add_child(ev)
		_load_list.add_child(empty_card)
		return
	for s: Dictionary in saves:
		var path_ref: String = s.path
		var is_quick: bool = bool(s.get("is_quick", false))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", HUD.style_panel(
			C_CARD_PRIMARY if is_quick else C_PANEL_INNER,
			C_GOLD_SOFT if is_quick else C_BORDER, 6, 10))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.add_child(_icon_rect("save" if is_quick else "load", 20))

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		var title_row := HBoxContainer.new()
		title_row.add_theme_constant_override("separation", 8)
		title_row.add_child(_lbl(str(s.label), 13, C_GOLD if is_quick else C_TEXT))
		if is_quick:
			title_row.add_child(_pill("RAPIDE", C_GOLD, Color(0.24, 0.20, 0.11, 0.95)))
		info.add_child(title_row)
		info.add_child(_lbl("Jour %d · %s · %d colons" % [s.day, s.hour_str, s.pawns], 11, C_MUTED))
		row.add_child(info)

		var btn := Button.new()
		btn.text = "Charger"
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(92, 34)
		btn.add_theme_font_size_override("font_size", 12)
		btn.add_theme_color_override("font_color", C_TEXT)
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
		btn.add_theme_stylebox_override("normal", HUD.style_button(C_CARD, C_BORDER, 12, 5))
		btn.add_theme_stylebox_override("hover", HUD.style_button(C_CARD_HOVER, C_GOLD, 12, 5))
		btn.add_theme_stylebox_override("pressed", HUD.style_button(C_CARD_ACT, C_GOLD, 12, 5))
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		btn.pressed.connect(func(): _on_load(path_ref))
		row.add_child(btn)

		card.add_child(row)
		_load_list.add_child(card)

func _refresh_continue() -> void:
	## « Continuer » n'est cliquable que si une sauvegarde rapide existe.
	var m := SaveLoad.quick_meta()
	var has_save := not m.is_empty()
	continue_btn.disabled = not has_save
	continue_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if has_save else Control.CURSOR_ARROW
	if not has_save:
		continue_btn.tooltip_text = "Aucune sauvegarde rapide (F5) pour l'instant"
		_continue_title_lbl.add_theme_color_override("font_color", C_DIM)
		_continue_sub_lbl.text = "Aucune sauvegarde rapide (F5) enregistrée"
		_continue_sub_lbl.add_theme_color_override("font_color", C_DIM)
		_continue_badge_lbl.visible = false
		_continue_icon.modulate = Color(1, 1, 1, 0.35)
		continue_btn.add_theme_stylebox_override("normal", _style_btn_box(C_CARD_DISABLED, C_BORDER_DISABLED, 6))
	else:
		continue_btn.tooltip_text = "Reprendre la sauvegarde rapide — Jour %d · %s · %d colons" % [
			m.day, m.hour_str, m.pawns]
		_continue_title_lbl.add_theme_color_override("font_color", C_GOLD)
		_continue_sub_lbl.text = "Sauvegarde rapide · Jour %d · %s · %d colons" % [m.day, m.hour_str, m.pawns]
		_continue_sub_lbl.add_theme_color_override("font_color", C_TEXT)
		_continue_badge_lbl.visible = true
		_continue_icon.modulate = Color.WHITE
		continue_btn.add_theme_stylebox_override("normal", _style_btn_box(C_CARD_PRIMARY, C_GOLD_SOFT, 6))

func _refresh_main_summary() -> void:
	var biome_id := str(GameOptions.get_value("biome"))
	var scen_id := str(GameOptions.get_value("scenario"))
	var story_id := str(GameOptions.get_value("storyteller"))
	var b_name: String = Defs.BIOMES.get(biome_id, {}).get("name", biome_id)
	var s_name: String = Defs.SCENARIOS.get(scen_id, {}).get("name", scen_id)
	var st_name: String = Defs.STORYTELLERS.get(story_id, {}).get("name", story_id)
	var seed_txt := str(GameOptions.get_value("seed")).strip_edges()
	var seed_part := " · Graine « %s »" % seed_txt if not seed_txt.is_empty() else ""
	_newgame_sub_lbl.text = "%s · %s · Conteur %s" % [b_name, s_name, st_name]
	_preset_summary_lbl.text = "Départ : %s · %s%s" % [b_name, s_name, seed_part]

	var tuto_done := bool(GameOptions.get_value("tutorial_done"))
	_tuto_badge_lbl.text = "TERMINÉ ✓" if tuto_done else "CONSEILLÉ"
	_tuto_badge_lbl.add_theme_color_override("font_color", C_MUTED if tuto_done else C_GOLD)

	var saves_count := SaveLoad.list_saves().size()
	_load_badge_lbl.visible = saves_count > 0
	if saves_count > 0:
		_load_badge_lbl.text = "%d" % saves_count

# ---------------------------------------------------------------- helpers UI

func _style_main_card() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_PANEL
	sb.border_color = C_BORDER_PANEL
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.68)
	sb.shadow_size = 18
	sb.shadow_offset = Vector2(0, 8)
	return sb

func _style_btn_box(bg: Color, border: Color, radius := 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _rich_menu_btn(title_text: String, sub_text: String, icon_name: String,
		badge_text: String, cb: Callable, min_h: float, primary := false) -> Dictionary:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, min_h)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_NONE
	var norm_bg := C_CARD_PRIMARY if primary else C_CARD
	var norm_bd := C_GOLD_SOFT if primary else C_BORDER
	var hov_bg := C_CARD_PRIMARY_HOVER if primary else C_CARD_HOVER
	b.add_theme_stylebox_override("normal", _style_btn_box(norm_bg, norm_bd, 6))
	b.add_theme_stylebox_override("hover", _style_btn_box(hov_bg, C_GOLD, 6))
	b.add_theme_stylebox_override("pressed", _style_btn_box(C_CARD_ACT, C_GOLD, 6))
	b.add_theme_stylebox_override("disabled", _style_btn_box(C_CARD_DISABLED, C_BORDER_DISABLED, 6))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	b.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)

	var ic := _icon_rect(icon_name, 22)
	row.add_child(ic)

	var text_col := VBoxContainer.new()
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 1)
	row.add_child(text_col)

	var t_lbl := _lbl(title_text, 14, C_GOLD if primary else C_TEXT)
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(t_lbl)

	var s_lbl := _lbl(sub_text, 11, C_MUTED)
	s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s_lbl.clip_text = true
	text_col.add_child(s_lbl)

	var badge_lbl := _lbl(badge_text, 10, C_GOLD_SOFT)
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge_lbl.visible = not badge_text.is_empty()
	row.add_child(badge_lbl)

	var chev := _lbl("›", 16, C_MUTED)
	chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chev.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(chev)

	return {"btn": b, "title": t_lbl, "sub": s_lbl, "badge": badge_lbl, "icon": ic}

func _quit_btn(text: String, icon_name: String, cb: Callable) -> Button:
	var b := Button.new()
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 38)
	b.add_theme_stylebox_override("normal", _style_btn_box(Color(0.105, 0.112, 0.128, 0.85), Color(0.28, 0.26, 0.25, 0.70), 6))
	b.add_theme_stylebox_override("hover", _style_btn_box(C_DANGER_BG, C_DANGER_BORDER, 6))
	b.add_theme_stylebox_override("pressed", _style_btn_box(Color(0.38, 0.13, 0.12), C_DANGER_BORDER, 6))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(center)

	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 8)
	center.add_child(hb)
	hb.add_child(_icon_rect(icon_name, 16))
	var ql := _lbl(text, 13, C_MUTED)
	ql.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ql)
	b.mouse_entered.connect(func(): ql.add_theme_color_override("font_color", Color(1.0, 0.88, 0.86)))
	b.mouse_exited.connect(func(): ql.add_theme_color_override("font_color", C_MUTED))
	return b

func _back_btn(cb: Callable) -> Button:
	var b := Button.new()
	b.text = "◂  Retour au menu"
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", C_MUTED)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _style_btn_box(C_CARD, C_BORDER, 6))
	b.add_theme_stylebox_override("hover", _style_btn_box(C_CARD_HOVER, C_GOLD, 6))
	b.add_theme_stylebox_override("pressed", _style_btn_box(C_CARD_ACT, C_GOLD, 6))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b

func _style_check(c: CheckBox) -> void:
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_size_override("font_size", 12)
	c.add_theme_color_override("font_color", C_TEXT)
	c.add_theme_color_override("font_hover_color", Color.WHITE)
	c.add_theme_color_override("font_pressed_color", C_GOLD)

func _style_slider(s: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.06, 0.07, 0.09)
	track.border_color = C_BORDER
	track.set_border_width_all(1)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := StyleBoxFlat.new()
	fill.bg_color = C_GOLD_SOFT
	fill.set_corner_radius_all(3)
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)

func _style_option(o: OptionButton) -> void:
	o.focus_mode = Control.FOCUS_NONE
	o.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.clip_text = true
	o.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	o.custom_minimum_size = Vector2(220, 30)
	o.add_theme_font_size_override("font_size", 12)
	o.add_theme_color_override("font_color", C_TEXT)
	o.add_theme_color_override("font_hover_color", Color.WHITE)
	o.add_theme_stylebox_override("normal", HUD.style_button(Color(0.08, 0.09, 0.115), C_BORDER, 10, 5))
	o.add_theme_stylebox_override("hover", HUD.style_button(C_CARD_HOVER, C_GOLD, 10, 5))
	o.add_theme_stylebox_override("pressed", HUD.style_button(C_CARD_ACT, C_GOLD, 10, 5))
	o.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var pop := o.get_popup()
	pop.add_theme_font_size_override("font_size", 12)
	pop.add_theme_color_override("font_color", C_TEXT)
	pop.add_theme_color_override("font_hover_color", Color.WHITE)
	pop.add_theme_stylebox_override("panel", HUD.style_panel(C_PANEL, C_BORDER_PANEL, 6, 6))
	pop.add_theme_stylebox_override("hover", HUD.style_button(C_CARD_ACT, C_GOLD, 8, 4))

func _icon_rect(icon_name: String, sz: int) -> TextureRect:
	var tex := TextureRect.new()
	tex.texture = TexGen.ui_icon(icon_name)
	tex.custom_minimum_size = Vector2(sz, sz)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tex

func _pill(text: String, fg: Color, bg: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(fg.r, fg.g, fg.b, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(_lbl(text, 9, fg))
	return p

func _lbl(text: String, fs: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l

func _divider() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 1)
	r.color = Color(0.48, 0.44, 0.36, 0.32)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _hairline(w: float, col: Color) -> Control:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(w, 1)
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(r)
	return center
