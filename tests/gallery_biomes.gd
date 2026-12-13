extends Node
## Galerie des biomes et de la flore (vague environnement).
## Usage (fenêtre réelle, pas --headless : on capture le vrai rendu) :
##   godot --path . res://tests/gallery_biomes.tscn
## Produit dans OUT : biome_<id>.png (vue du camp, rendu réel), biome_<id>_map.png
## (carte entière), biome_<id>_winter.png (biomes froids), plants_gallery.png.

const OUT := "user://gallery/"
const SEED := 4242

var vp: SubViewport
var cam: Camera2D
var view: WorldView

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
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
		var nv := 5 if (kind == "tree" or pid == Defs.P_GRASS) else 3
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
