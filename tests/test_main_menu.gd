extends Node
## Test de l'écran de démarrage (vague 16) : MainMenu — six actions,
## sous-vues Charger/Options, « Continuer » conditionné à la sauvegarde
## rapide, lancement d'une partie libre puis d'une partie tutorée.

var failures := 0
var menu: MainMenu

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	menu = MainMenu.new()
	add_child(menu)
	check(menu.visible, "écran de démarrage visible à l'instancing")
	check(menu.active_view == "main", "vue principale active par défaut")

	# sans sauvegarde rapide : « Continuer » désactivé
	if FileAccess.file_exists(SaveLoad.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveLoad.PATH))
	menu._refresh_continue()
	check(menu.continue_btn.disabled, "« Continuer » désactivé sans sauvegarde rapide")

	# sous-vues
	menu.show_view("load")
	check(menu.load_box.visible and not menu.main_box.visible,
		"sous-vue Charger ouverte")
	menu.show_view("options")
	check(menu.options_box.visible, "sous-vue Options ouverte")
	menu.show_view("main")
	check(menu.main_box.visible, "retour à la vue principale")

	# nouvelle partie libre (avec graine des options pour être déterministe)
	GameOptions.set_value("seed", "4242")
	menu._on_new_game(false)
	check(Game.world != null, "partie libre lancée depuis le menu")
	check(not Game.tutorial.is_active(), "partie libre : tutoriel inactif")
	check(not menu.visible, "menu caché après lancement d'une partie")
	check(Game.biome == str(GameOptions.get_value("biome")),
		"nouvelle partie : biome des options appliqué")

	# nouvelle partie tutorée
	menu.visible = true
	menu._on_new_game(true)
	check(Game.tutorial.is_active() and Game.tutorial.step_index == 0,
		"« Tutoriel guidé » : séquence démarrée à l'étape 0")
	check(Game.speed == 0, "tutoriel : jeu en pause dès le lancement")
	Game.tutorial.stop(false)

	# « Continuer » : sauvegarde rapide puis chargement
	SaveLoad.save_game(SaveLoad.PATH, "Sauvegarde rapide")
	menu._refresh_continue()
	check(not menu.continue_btn.disabled, "« Continuer » activé avec une sauvegarde")
	menu.visible = true
	menu._on_continue()
	check(Game.world != null and not menu.visible,
		"« Continuer » charge la sauvegarde rapide et referme le menu")
	check(not Game.tutorial.is_active(),
		"chargement d'une partie sans tutoriel en cours : tutoriel inactif")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
