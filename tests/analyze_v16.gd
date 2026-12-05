extends Node
## Analyse des captures de la vague 16 : écran de démarrage et tutoriel.
## Vérifie que le menu de démarrage est bien composé (boutons sombres au
## centre, titre doré) et que le panneau du tutoriel est visible en
## haut-gauche avec l'anneau doré au centre de la carte (cam_start).

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _dark_ratio(img: Image, x0: int, y0: int, x1: int, y1: int) -> float:
	var dark := 0
	var total := 0
	for y in range(y0, y1, 2):
		for x in range(x0, x1, 2):
			var c := img.get_pixel(x, y)
			total += 1
			if c.r < 0.35 and c.g < 0.35 and c.b < 0.35:
				dark += 1
	return 100.0 * dark / maxf(1.0, float(total))

func _gold_ratio(img: Image, x0: int, y0: int, x1: int, y1: int) -> float:
	var gold := 0
	var total := 0
	for y in range(y0, y1, 2):
		for x in range(x0, x1, 2):
			var c := img.get_pixel(x, y)
			total += 1
			if c.r > 0.55 and c.g > 0.40 and c.b < 0.45 and c.r > c.b + 0.15:
				gold += 1
	return 100.0 * gold / maxf(1.0, float(total))

func _ready() -> void:
	var base := ProjectSettings.globalize_path("user://")
	var start := Image.load_from_file(base + "screenshot_start.png")
	if start != null:
		check(start.get_width() == 1600 and start.get_height() == 900,
			"écran de démarrage : capture 1600×900")
		var dark := _dark_ratio(start, 0, 0, 1600, 900)
		check(dark > 90.0, "écran de démarrage : fond sombre uniforme (%.0f%%)" % dark)
		var gold := _gold_ratio(start, 500, 150, 1100, 500)
		check(gold > 0.15, "écran de démarrage : titre/boutons dorés visibles (%.2f%%)" % gold)
		var buttons := _dark_ratio(start, 580, 320, 1020, 640)
		check(buttons > 20.0, "écran de démarrage : boutons sombres centrés (%.0f%%)" % buttons)
	else:
		check(false, "screenshot_start.png introuvable")

	var tuto := Image.load_from_file(base + "screenshot_tutorial.png")
	if tuto != null:
		# panneau tutoriel : haut-gauche sous la barre des colons
		var panel := _dark_ratio(tuto, 10, 86, 350, 300)
		check(panel > 25.0, "tutoriel : panneau haut-gauche sombre (%.0f%%)" % panel)
		var gold_p := _gold_ratio(tuto, 10, 86, 350, 320)
		check(gold_p > 0.10, "tutoriel : liserés/texte dorés du panneau (%.2f%%)" % gold_p)
		# HUD complet visible (ressources haut-droite)
		var res := _dark_ratio(tuto, 1440, 5, 1596, 130)
		check(res > 25.0, "tutoriel : HUD ressources présent (%.0f%%)" % res)
		# anneau doré autour de cam_start (centre de la carte)
		var ring := _gold_ratio(tuto, 760, 410, 840, 490)
		check(ring > 0.05, "tutoriel : anneau doré au point de départ (%.2f%%)" % ring)
	else:
		check(false, "screenshot_tutorial.png introuvable")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
