extends Node
## Vérifie le placement des panneaux du HUD sur les captures d'écran.

func _dark_ratio(img: Image, x0: int, y0: int, x1: int, y1: int) -> float:
	var dark := 0
	var total := 0
	for y in range(y0, y1, 2):
		for x in range(x0, x1, 2):
			var c := img.get_pixel(x, y)
			total += 1
			if c.r < 0.35 and c.g < 0.33 and c.b < 0.3:
				dark += 1
	return 100.0 * dark / maxf(1.0, total)

func _red_ratio(img: Image, x0: int, y0: int, x1: int, y1: int) -> float:
	var red := 0
	var total := 0
	for y in range(y0, y1, 2):
		for x in range(x0, x1, 2):
			var c := img.get_pixel(x, y)
			total += 1
			if c.r > 0.30 and c.g < 0.2 and c.b < 0.15:
				red += 1
	return 100.0 * red / maxf(1.0, total)

func _ready() -> void:
	var fails := 0
	for fname in ["screenshot_1.png", "screenshot_2.png", "screenshot_3.png"]:
		var img := Image.load_from_file(ProjectSettings.globalize_path("user://" + fname))
		if img == null:
			print(fname, " introuvable")
			fails += 1
			continue
		var name1: String = fname
		# panneaux attendus : (description, x0, y0, x1, y1, sombre attendu %)
		var regions := [
			["barre colons (haut-gauche)", 10, 5, 300, 72, 25.0],
			["ressources (haut-droite)", 1440, 5, 1596, 130, 30.0],
			["temps (bas-droite)", 1200, 848, 1596, 896, 40.0],
			["architecte (bas-gauche)", 10, 852, 190, 896, 40.0],
			["onglets (bas-centre)", 560, 852, 1040, 896, 30.0],
		]
		if name1 == "screenshot_1.png":
			regions.append(["menu architecte ouvert", 10, 600, 510, 840, 30.0])
		elif name1 == "screenshot_3.png":
			# panneau Recherche ouvert (vague 3) : large, centré au-dessus des onglets
			regions.append(["panneau recherche ouvert", 420, 510, 1140, 800, 25.0])
		else:
			regions.append(["alerte raid (droite)", 1435, 130, 1596, 180, 5.0])
		for r in regions:
			var got := _dark_ratio(img, r[1], r[2], r[3], r[4])
			var ok: bool = got >= r[5]
			if not ok:
				fails += 1
			print("%s | %s : %.0f%% sombre (attendu ≥ %.0f%%) %s" % [
					name1, r[0], got, r[5], "OK" if ok else "ÉCHEC"])
		if name1 == "screenshot_2.png":
			var red := _red_ratio(img, 1435, 130, 1596, 180)
			print("screenshot_2.png | alerte rouge : %.0f%% rouge %s" % [red,
					"OK" if red > 3.0 else "ÉCHEC"])
			if red <= 3.0:
				fails += 1
	for extra in [["screenshot_history.png", "Historique"], ["screenshot_stats.png", "Stats"],
			["screenshot_assign.png", "Tenues (Assign)"]]:
		var eimg := Image.load_from_file(ProjectSettings.globalize_path("user://" + extra[0]))
		if eimg == null:
			print(extra[0], " introuvable")
			fails += 1
			continue
		var e_dark := _dark_ratio(eimg, 420, 520, 1180, 820)
		var e_ok := e_dark >= 30.0
		if not e_ok:
			fails += 1
		print("%s | panneau %s ouvert : %.0f%% sombre (attendu ≥ 30%%) %s" % [
			extra[0], extra[1], e_dark, "OK" if e_ok else "ÉCHEC"])
	print("---- %s ----" % ("ÉCHEC" if fails > 0 else "SUCCÈS"))
	get_tree().quit(1 if fails > 0 else 0)
