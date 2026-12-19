extends Node
## Galerie des biomes et de la flore (vague environnement).
## Usage (fenêtre réelle, pas --headless : on capture le vrai rendu) :
##   godot --path . res://tests/gallery_biomes.tscn
## Produit dans OUT : biome_<id>.png (vue du camp, rendu réel), biome_<id>_map.png
## (carte entière), biome_<id>_winter.png (biomes froids), plants_gallery.png.

var OUT := "user://gallery/"
const SEED := 4242

var vp: SubViewport
var cam: Camera2D
var view: WorldView

func _ready() -> void:
	var seasons_mode := false
	for a in OS.get_cmdline_user_args():
		if a == "--seasons":
			seasons_mode = true
		elif a.begins_with("--out="):
			OUT = a.substr(6).rstrip("/") + "/"
	DirAccess.make_dir_recursive_absolute(OUT)
	if seasons_mode:
		_trees_seasons_board()
		if DisplayServer.get_name() != "headless":
			await _seasons_temperate()
		get_tree().quit()
		return
	_plants_gallery()
	if DisplayServer.get_name() == "headless":
		print("headless : pas de capture du rendu réel (seule la planche de plantes est produite)")
		get_tree().quit()
		return
	vp = SubViewport.new()
	vp.size = Vector2i(1600, 1000)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	cam = Camera2D.new()
	vp.add_child(cam)
	view = WorldView.new()
	vp.add_child(view)
	cam.make_current()
	for bid in Defs.BIOMES:
		await _shoot_biome(bid)
	get_tree().quit()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(path)
	print("écrit ", path)

func _shoot_biome(bid: String) -> void:
	Game.new_game(SEED, bid)
	Game.tick = 4 * Defs.TICKS_PER_DAY + 8 * Defs.TICKS_PER_HOUR   # printemps, matin
	Game.weather_sys.set_current("clear", 30 * Defs.TICKS_PER_DAY)
	Game.weather_sys.until_tick = Game.tick + 30 * Defs.TICKS_PER_DAY
	await _frames(14)
	view._update_snow_cover(0.0)
	var w := Game.world
	# 1) vue du camp, 2 px par pixel écran
	vp.size = Vector2i(1600, 1000)
	cam.zoom = Vector2(2.0, 2.0)
	cam.position = Vector2(w.cam_start) * Defs.TILE + Vector2(8, 8)
	await _frames(4)
	await _snap(OUT + "biome_%s.png" % bid)
	# 2) carte entière
	vp.size = Vector2i(1500, 1500)
	cam.zoom = Vector2(1500.0 / (w.w * Defs.TILE), 1500.0 / (w.h * Defs.TILE))
	cam.position = Vector2(w.w, w.h) * Defs.TILE * 0.5
	await _frames(4)
	await _snap(OUT + "biome_%s_map.png" % bid)
	# 3) hiver pour les biomes froids
	var winter: float = Defs.BIOMES[bid].temp[3]
	if winter < 1.0:
		Game.tick = 48 * Defs.TICKS_PER_DAY + 8 * Defs.TICKS_PER_HOUR
		Game.weather_sys.set_current("clear", 30 * Defs.TICKS_PER_DAY)
		Game.weather_sys.until_tick = Game.tick + 30 * Defs.TICKS_PER_DAY
		view._update_snow_cover(0.0)
		vp.size = Vector2i(1600, 1000)
		cam.zoom = Vector2(2.0, 2.0)
		cam.position = Vector2(w.cam_start) * Defs.TILE + Vector2(8, 8)
		await _frames(4)
		await _snap(OUT + "biome_%s_winter.png" % bid)

func _plants_gallery() -> void:
	## Toutes les plantes (5 variantes) + herbes de sol de chaque biome, x3 nearest.
	var items: Array = []   # Images
	var order: Array = []
	for pid in Defs.PLANTS:
		var kind: String = Defs.PLANTS[pid].kind
		var nv := 5 if (kind == "tree" or kind == "grass") else 3
		for v in nv:
			var tex := TexGen.plant(pid, 4, v)
			var im := tex.get_image() if tex != null else null
			if im != null:
				items.append(im)
		order.append(pid)
	for st in range(1, 9):
		FloraArt.ground_style = st
		for v in 5:
			var im := TexGen.plant(Defs.P_GRASS, 4, v).get_image()
			if im != null:
				items.append(im)
	FloraArt.ground_style = 0
	print("ordre des plantes : ", order, " + herbes des biomes 1..8")
	if items.is_empty():
		return
	var scale := 3
	var max_w := 2000
	var x := 4
	var y := 4
	var row_h := 0
	var placed: Array = []
	for im: Image in items:
		var cw := im.get_width() * scale + 6
		var ch := im.get_height() * scale + 6
		if x + cw > max_w:
			x = 4
			y += row_h + 4
			row_h = 0
		placed.append([im, Vector2i(x, y)])
		x += cw + 4
		row_h = maxi(row_h, ch)
	var sheet := Image.create(max_w, y + row_h + 8, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#4a5a3a"))
	for pl in placed:
		var im: Image = pl[0]
		var big: Image = im.duplicate()
		big.resize(im.get_width() * scale, im.get_height() * scale, Image.INTERPOLATE_NEAREST)
		big.convert(Image.FORMAT_RGBA8)
		sheet.blend_rect(big, Rect2i(Vector2i.ZERO, big.get_size()), pl[1] + Vector2i(3, 3))
	sheet.save_png(OUT + "plants_gallery.png")
	print("écrit ", OUT + "plants_gallery.png")

# ------------------------------------------------------------ feuillage saisonnier
# Usage (fenêtré) : godot --path . res://tests/gallery_biomes.tscn -- --seasons --out=<dossier>
# Produit trees_seasons.png (+ _cold avec neige), temperate_<saison>.png (rendu réel).

const SEASON_IDS := ["spring", "summer", "autumn", "winter"]

func _trees_seasons_board() -> void:
	for cold in [false, true]:
		FloraArtExt.cold_winter = cold
		var sfx := "_cold" if cold else ""
		_board(FloraArtExt.DECIDUOUS, 3, 3, OUT + "trees_seasons%s.png" % sfx)
		_board(["berry_bush", "flower_shrub"], 3, 4, OUT + "bushes_seasons%s.png" % sfx)
	FloraArtExt.cold_winter = false
	_board(["baobab"], 5, 3, OUT + "baobab.png", false)

## Planche : une ligne par espèce, 4 saisons x nv variantes (ou nv variantes seules si seasonal = false).
func _board(species: Array, nv: int, scale: int, path: String, seasonal := true) -> void:
	var ns := 4 if seasonal else 1
	var tw := 0
	var th := 0
	for pid in species:
		var im0: Image = TexGen.plant(pid, 4, 0, 1).get_image()
		tw = maxi(tw, im0.get_width())
		th = maxi(th, im0.get_height())
	var cell := Vector2i(tw * scale + 6, th * scale + 6)
	var sheet := Image.create(cell.x * nv * ns + 10 * ns + 10, cell.y * species.size() + 8, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#4a5a3a"))
	for r in species.size():
		for s in ns:
			for v in nv:
				var im: Image = TexGen.plant(species[r], 4, v, s if seasonal else 1).get_image()
				im.convert(Image.FORMAT_RGBA8)
				im.resize(im.get_width() * scale, im.get_height() * scale, Image.INTERPOLATE_NEAREST)
				sheet.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()),
					Vector2i((s * nv + v) * cell.x + s * 10 + 3, r * cell.y + 4))
	sheet.save_png(path)
	print("écrit ", path)

func _seasons_temperate() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(1600, 1000)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	cam = Camera2D.new()
	vp.add_child(cam)
	view = WorldView.new()
	vp.add_child(view)
	cam.make_current()
	Game.new_game(SEED, "temperate")
	var w := Game.world
	for s in 4:
		Game.tick = (s * Defs.DAYS_PER_SEASON + 4) * Defs.TICKS_PER_DAY + 9 * Defs.TICKS_PER_HOUR
		Game.weather_sys.set_current("clear", 30 * Defs.TICKS_PER_DAY)
		Game.weather_sys.until_tick = Game.tick + 30 * Defs.TICKS_PER_DAY
		await _frames(10)
		view._update_snow_cover(0.0)
		cam.zoom = Vector2(2.0, 2.0)
		cam.position = Vector2(w.cam_start) * Defs.TILE + Vector2(8, 8)
		await _frames(4)
		await _snap(OUT + "temperate_%s.png" % SEASON_IDS[s])
