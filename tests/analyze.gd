extends Node
## Analyse des captures d'écran : variété de couleurs, présence de l'UI.

func _ready() -> void:
	for fname in ["screenshot_1.png", "screenshot_2.png"]:
		var path: String = "user://" + fname
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img == null:
			print("introuvable: ", fname)
			continue
		var colors := {}
		var total := img.get_width() * img.get_height()
		for y in range(0, img.get_height(), 3):
			for x in range(0, img.get_width(), 3):
				var c := img.get_pixel(x, y)
				var key := "%02x%02x%02x" % [int(c.r * 255) / 16, int(c.g * 255) / 16, int(c.b * 255) / 16]
				colors[key] = colors.get(key, 0) + 1
		# bande du haut (UI) : proportion de pixels sombres
		var dark := 0
		var top_n := 0
		for y in range(0, 40, 2):
			for x in range(0, img.get_width(), 4):
				var c := img.get_pixel(x, y)
				top_n += 1
				if c.r < 0.35 and c.g < 0.35 and c.b < 0.35:
					dark += 1
		print("%s : %dx%d, couleurs(quantifiées)=%d, sommet UI sombre=%.0f%%" % [
				fname, img.get_width(), img.get_height(), colors.size(),
				100.0 * dark / maxf(1.0, top_n)])
	get_tree().quit(0)
