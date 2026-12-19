extends Node
## Planche de contrôle des personnages : colons (corps, coiffures, barbes, équipement),
## pillards et visiteurs. Écrit un PNG agrandi x3 (nearest).

const OUT := "user://gallery/pawns_gallery.png"
const COLS := 10

func _ready() -> void:
	var cells: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260
	# colons : tirage normal, 20 pions dont quelques équipements
	var gears := ["", "", "", "vest_leather", "armor_plate,armor_helmet", "cap_leather", "armor_helmet,armor_legs_plate,shield_belt", "vest_leather,cap_leather"]
	for i in 20:
		var g := "male" if i < 10 else "female"   # 1re ligne : hommes, 2e ligne : femmes
		var look := PawnArt.make_look(rng, "colon", "", g)
		var shirt := Color.from_hsv(rng.randf(), 0.55, rng.randf_range(0.5, 0.75))
		var skin := PawnArt.random_skin(rng)
		var hair := PawnArt.random_hair(rng)
		var style := PawnArt.random_hair_style(rng, g)
		var age := 22.0 + (i % 4) * 9.0 + (30.0 if i % 10 == 9 else 0.0)
		cells.append(TexGen.pawn(shirt, skin, hair, style, false, {"look": look, "gear": gears[i % gears.size()] if i % 10 == 4 else "", "age": age, "kind": "colon"}))
	# pillards
	for i in 12:
		var look := PawnArt.make_look(rng, "raider", "", "male" if i % 2 == 0 else "female")
		look["raid"] = i % 6
		@warning_ignore("integer_division")
		look["rbody"] = (i / 2) % 4
		var shirt := Color.from_hsv(rng.randf_range(0.0, 0.08), 0.6, 0.4)
		cells.append(TexGen.pawn(shirt, PawnArt.random_skin(rng), PawnArt.random_hair(rng), rng.randi_range(0, 12), true, {"look": look, "kind": "raider"}))
	# alliés + visiteurs
	for i in 2:
		var look := PawnArt.make_look(rng, "ally", "", "male" if i % 2 == 0 else "female")
		cells.append(TexGen.pawn(Color.from_hsv(0.6, 0.52, 0.45), PawnArt.random_skin(rng), PawnArt.random_hair(rng), i, true, {"look": look, "kind": "ally"}))
	for i in 6:
		var fac := "tribe" if i < 3 else "merchants"
		var look := PawnArt.make_look(rng, "visitor", fac, "male" if i % 2 == 0 else "female")
		var shirt := Color.from_hsv(rng.randf(), 0.4, 0.6)
		cells.append(TexGen.pawn(shirt, PawnArt.random_skin(rng), PawnArt.random_hair(rng), rng.randi_range(0, 12), false, {"look": look, "kind": "visitor"}))
	var rows := int(ceil(cells.size() / float(COLS)))
	var sheet := Image.create(COLS * 48, rows * 64, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#6b8a4a"))
	for i in cells.size():
		var im: Image = (cells[i] as Texture2D).get_image()
		@warning_ignore("integer_division")
		sheet.blend_rect(im, Rect2i(0, 0, 48, 64), Vector2i((i % COLS) * 48, (i / COLS) * 64))
	var zoom := 3
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--zoom="):
			zoom = int(a.get_slice("=", 1))
	sheet.resize(sheet.get_width() * zoom, sheet.get_height() * zoom, Image.INTERPOLATE_NEAREST)
	DirAccess.make_dir_recursive_absolute("user://gallery")
	var err := sheet.save_png(OUT)
	print("gallery: %d pions, save_png=%d" % [cells.size(), err])
	get_tree().quit(0 if err == OK else 1)
