extends Node
## Test des options graphiques (vague 17) : défauts, coercition, migration de
## l'ancienne clé « fullscreen », préréglages, passage en « Personnalisé »,
## persistance, panneau réutilisable (Appliquer / retour automatique / défauts),
## lien avec le rendu (densité météo) et intégration aux deux menus.
## Le vrai user://options.cfg est sauvegardé puis restauré en fin de test.

var failures := 0
var _backup: PackedByteArray = PackedByteArray()
var _had_file := false

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _write_raw(text: String) -> void:
	var f := FileAccess.open(GameOptions.PATH, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _fresh() -> void:
	## Repart d'un fichier absent (défauts) sans toucher à l'affichage réel.
	if FileAccess.file_exists(GameOptions.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameOptions.PATH))
	GameOptions.load_config()

func _ready() -> void:
	_had_file = FileAccess.file_exists(GameOptions.PATH)
	if _had_file:
		_backup = FileAccess.get_file_as_bytes(GameOptions.PATH)

	# ---- défauts
	_fresh()
	check(GameOptions.get_value("display_mode") == "windowed", "défaut : mode fenêtré")
	check(GameOptions.get_value("resolution") == "1600x900", "défaut : résolution 1600x900")
	check(is_equal_approx(float(GameOptions.get_value("ui_scale")), 1.0), "défaut : échelle UI 100 %")
	check(GameOptions.get_value("vsync") == "on", "défaut : VSync activée")
	check(int(GameOptions.get_value("max_fps")) == 0, "défaut : FPS illimités")
	check(int(GameOptions.get_value("msaa_2d")) == 0, "défaut : MSAA 2D désactivé")
	check(GameOptions.get_value("quality_preset") == "high", "défaut : préréglage Haut")
	check(GameOptions.detect_preset() == "high", "les défauts correspondent au préréglage Haut")
	check(is_equal_approx(GameOptions.weather_mult(), 1.0), "défaut : météo normale (×1)")
	check(not bool(GameOptions.get_value("show_fps")), "défaut : compteur FPS masqué")

	# ---- coercition de valeurs invalides
	_write_raw("[options]\ndisplay_mode=\"plasma\"\nresolution=\"abc\"\nui_scale=7.0\nvsync=\"turbo\"\n"
		+ "max_fps=999\nmsaa_2d=3\nquality_preset=\"nope\"\nweather_density=99\ndynamic_lights=0\n")
	GameOptions.load_config()
	check(GameOptions.get_value("display_mode") == "windowed", "mode invalide -> fenêtré")
	check(GameOptions.get_value("resolution") == "1600x900", "résolution invalide -> défaut")
	check(is_equal_approx(float(GameOptions.get_value("ui_scale")), 1.5), "échelle UI bornée à 150 %")
	check(GameOptions.get_value("vsync") == "on", "VSync invalide -> activée")
	check(int(GameOptions.get_value("max_fps")) == 144, "limite FPS ramenée à la plus proche (144)")
	check(int(GameOptions.get_value("msaa_2d")) in [2, 4], "MSAA invalide -> niveau proche")
	check(GameOptions.get_value("quality_preset") == "high", "préréglage invalide -> Haut")
	check(int(GameOptions.get_value("weather_density")) == 3, "densité météo bornée à 3")
	check(GameOptions.get_value("dynamic_lights") == false, "booléen coercé (0 -> faux)")
	_write_raw("[options]\nresolution=\"100x100\"\nui_scale=\"gros\"\nresolution_x=1\n")
	GameOptions.load_config()
	check(GameOptions.get_value("resolution") == "1600x900", "résolution trop petite -> défaut")
	check(is_equal_approx(float(GameOptions.get_value("ui_scale")), 1.0), "échelle illisible -> 100 %")
	GameOptions.set_value("resolution", " 1920 x 1080 ")
	check(GameOptions.get_value("resolution") == "1920x1080", "résolution normalisée « LxH »")

	# ---- migration de l'ancienne clé fullscreen
	_write_raw("[options]\nfullscreen=true\nvolume=55.0\n")
	GameOptions.load_config()
	check(GameOptions.get_value("display_mode") == "borderless",
		"ancien fullscreen=true -> plein écran sans bordure")
	check(bool(GameOptions.get_value("fullscreen")), "lecture de l'ancienne clé fullscreen conservée")
	check(is_equal_approx(float(GameOptions.get_value("volume")), 55.0), "autres clés conservées à la migration")
	_write_raw("[options]\nfullscreen=false\n")
	GameOptions.load_config()
	check(GameOptions.get_value("display_mode") == "windowed", "ancien fullscreen=false -> fenêtré")
	_write_raw("[options]\nfullscreen=true\ndisplay_mode=\"windowed\"\n")
	GameOptions.load_config()
	check(GameOptions.get_value("display_mode") == "windowed", "display_mode explicite prime sur l'ancienne clé")
	_fresh()
	GameOptions.set_value("fullscreen", true)
	check(GameOptions.get_value("display_mode") == "borderless", "set_value(\"fullscreen\") redirigé vers display_mode")
	GameOptions.set_value("fullscreen", false)
	var cfg := ConfigFile.new()
	cfg.load(GameOptions.PATH)
	check(not cfg.has_section_key("options", "fullscreen"), "l'ancienne clé n'est plus réécrite")

	# ---- préréglages
	_fresh()
	for p in GameOptions.PRESET_ORDER:
		GameOptions.set_value("quality_preset", p)
		var ok := true
		for k in GameOptions.PRESET_KEYS:
			if GameOptions.get_value(k) != GameOptions.PRESETS[p][k]:
				ok = false
		check(ok and GameOptions.get_value("quality_preset") == p, "préréglage %s règle les options" % p)
	GameOptions.set_value("quality_preset", "low")
	check(not bool(GameOptions.get_value("dynamic_lights")) and not bool(GameOptions.get_value("plant_sway")),
		"Bas : lumières et vent coupés")
	check(is_equal_approx(GameOptions.weather_mult(), 0.4), "Bas : météo faible (×0.4)")
	GameOptions.set_value("dynamic_lights", true)
	check(GameOptions.get_value("quality_preset") == "custom", "modifier une option -> Personnalisé")
	GameOptions.set_value("quality_preset", "custom")
	check(not bool(GameOptions.get_value("plant_sway")) and bool(GameOptions.get_value("dynamic_lights")),
		"choisir Personnalisé conserve les valeurs")
	GameOptions.set_value("quality_preset", "ultra")
	check(int(GameOptions.get_value("msaa_2d")) == 4 and is_equal_approx(GameOptions.weather_mult(), 1.5),
		"Ultra : MSAA ×4 et météo dense")
	GameOptions.set_value("fire_embers", false)
	check(GameOptions.get_value("quality_preset") == "custom", "Ultra puis braises coupées -> Personnalisé")
	GameOptions.set_value("fire_embers", true)
	check(GameOptions.get_value("quality_preset") == "ultra", "retour aux valeurs Ultra -> préréglage Ultra")
	GameOptions.set_value("weather_density", 0)
	check(is_equal_approx(GameOptions.weather_mult(), 0.0), "densité 0 : aucune particule")

	# ---- persistance / relecture
	GameOptions.set_values({"display_mode": "borderless", "resolution": "1280x720", "ui_scale": 1.25,
		"vsync": "adaptive", "max_fps": 60, "msaa_2d": 8, "show_fps": true, "plant_sway": false})
	GameOptions.load_config()
	check(GameOptions.get_value("display_mode") == "borderless", "persisté : mode")
	check(GameOptions.get_value("resolution") == "1280x720", "persisté : résolution")
	check(is_equal_approx(float(GameOptions.get_value("ui_scale")), 1.25), "persisté : échelle UI")
	check(GameOptions.get_value("vsync") == "adaptive", "persisté : VSync")
	check(int(GameOptions.get_value("max_fps")) == 60, "persisté : limite FPS")
	check(int(GameOptions.get_value("msaa_2d")) == 8, "persisté : MSAA")
	check(bool(GameOptions.get_value("show_fps")), "persisté : compteur FPS")
	check(GameOptions.get_value("quality_preset") == "custom", "persisté : préréglage Personnalisé")
	check(Engine.max_fps == 60, "limite FPS appliquée à Engine.max_fps")
	check(get_tree().root.msaa_2d == Viewport.MSAA_8X, "MSAA 2D appliqué à la fenêtre racine")
	check(is_equal_approx(get_tree().root.content_scale_factor, 1.25), "échelle d'interface appliquée")

	# ---- réinitialisation
	GameOptions.reset_graphics()
	check(GameOptions.get_value("display_mode") == "windowed" and GameOptions.get_value("vsync") == "on"
		and int(GameOptions.get_value("max_fps")) == 0 and not bool(GameOptions.get_value("show_fps"))
		and GameOptions.get_value("quality_preset") == "high", "rétablir par défaut")
	check(Engine.max_fps == 0 and is_equal_approx(get_tree().root.content_scale_factor, 1.0),
		"défauts réappliqués (FPS, échelle)")
	GameOptions.set_value("volume", 33.0)
	GameOptions.reset_graphics()
	check(is_equal_approx(float(GameOptions.get_value("volume")), 33.0), "défauts graphiques : le volume reste")

	# ---- résolutions
	var res := GameOptions.available_resolutions()
	check(res.has("1600x900") and not res.is_empty(), "liste de résolutions non vide")
	if DisplayServer.get_screen_count() > 0 and DisplayServer.screen_get_size().x > 0:
		var scr := DisplayServer.screen_get_size()
		var all_fit := true
		for r in res:
			var sz := GameOptions.resolution_size(str(r))
			if r != GameOptions.get_value("resolution") and (sz.x > scr.x or sz.y > scr.y):
				all_fit = false
		check(all_fit, "résolutions filtrées à la taille de l'écran")

	# ---- panneau réutilisable
	var panel := GraphicsSettingsPanel.new()
	add_child(panel)
	check(panel.preset_choice.item_count == 5, "panneau : 5 préréglages (Bas/Moyen/Haut/Ultra/Personnalisé)")
	check(panel.mode_choice.item_count == 3, "panneau : 3 modes d'affichage")
	check(panel.fps_choice.item_count == 5, "panneau : 5 limites d'images")
	check(panel.vsync_choice.item_count == 3, "panneau : 3 modes de VSync")
	check(panel.apply_btn.disabled, "panneau : « Appliquer » inactif sans modification")
	panel.preset_choice.select(0)
	panel.preset_choice.item_selected.emit(0)
	check(GameOptions.get_value("quality_preset") == "low" and not panel.lights_check.button_pressed,
		"panneau : préréglage Bas répercuté sur les cases")
	panel.lights_check.button_pressed = true
	check(GameOptions.get_value("dynamic_lights") == true and panel.preset_choice.get_item_metadata(panel.preset_choice.selected) == "custom",
		"panneau : cocher une case passe en Personnalisé")
	# Appliquer / confirmer / annuler
	panel.mode_choice.select(2)
	panel.mode_choice.item_selected.emit(2)
	check(not panel.apply_btn.disabled, "panneau : « Appliquer » actif après modification du mode")
	check(GameOptions.get_value("display_mode") == "windowed", "mode non appliqué avant « Appliquer »")
	panel.apply_pending()
	check(GameOptions.get_value("display_mode") == "borderless" and panel.is_confirming() and panel.confirm_box.visible,
		"« Appliquer » : mode appliqué + confirmation affichée")
	panel.revert_pending()
	check(GameOptions.get_value("display_mode") == "windowed" and not panel.is_confirming(),
		"« Annuler » : retour au mode précédent")
	panel.mode_choice.select(1)
	panel.mode_choice.item_selected.emit(1)
	panel.apply_pending()
	panel.confirm_pending()
	check(GameOptions.get_value("display_mode") == "fullscreen" and not panel.is_confirming(),
		"« Conserver » : mode conservé")
	panel.mode_choice.select(0)
	panel.mode_choice.item_selected.emit(0)
	panel.apply_pending()
	panel._process(GraphicsSettingsPanel.CONFIRM_SECONDS + 1.0)
	check(GameOptions.get_value("display_mode") == "fullscreen" and not panel.is_confirming(),
		"délai de 10 s expiré : retour automatique aux anciens réglages")
	panel.reset_defaults()
	check(GameOptions.get_value("display_mode") == "windowed" and GameOptions.get_value("quality_preset") == "high"
		and panel.preset_choice.get_item_metadata(panel.preset_choice.selected) == "high",
		"panneau : « Rétablir par défaut »")

	# ---- rendu : densité des particules météo
	Game.new_game(7)
	var view := WorldView.new()
	add_child(view)
	# ancres pleines par défaut : on les libère pour que la taille fixée en headless soit conservée
	view.weather_fx.set_anchors_preset(Control.PRESET_TOP_LEFT)
	view.weather_fx.size = Vector2(1600, 900)
	Game.weather_sys.set_current("rain", 100000)
	GameOptions.set_value("weather_density", 2)
	view.weather_fx._process(0.016)
	var normal: int = view.weather_fx.drops.size()
	GameOptions.set_value("weather_density", 3)
	view.weather_fx._process(0.016)
	var dense: int = view.weather_fx.drops.size()
	GameOptions.set_value("weather_density", 1)
	view.weather_fx._process(0.016)
	var faible: int = view.weather_fx.drops.size()
	check(normal == 130 and dense == 195 and faible == 52, "densité météo : 130 / 195 / 52 gouttes (obtenu %d / %d / %d)" % [normal, dense, faible])
	GameOptions.set_value("weather_density", 0)
	for i in 40:
		view.weather_fx._process(0.016)
	check(view.weather_fx.drops.is_empty(), "densité Aucune : plus de gouttes")
	# lumières / vent / braises
	GameOptions.set_values({"dynamic_lights": false, "plant_sway": false, "fire_embers": false})
	view._sync_graphics_options()
	check(not view._lights_on and not view._sway_on and not view._embers_on, "rendu : lumières, vent et braises coupés")
	check(is_zero_approx(float(view.tree_sway_mat.get_shader_parameter("strength"))), "rendu : force du vent à 0")
	var lights_hidden := true
	for idx in view.fires:
		if view.fires[idx].light.visible:
			lights_hidden = false
	check(lights_hidden, "rendu : halos des feux masqués")
	GameOptions.set_values({"dynamic_lights": true, "plant_sway": true, "fire_embers": true})
	view._sync_graphics_options()
	check(view._lights_on and view._sway_on and view._embers_on
		and is_equal_approx(float(view.tree_sway_mat.get_shader_parameter("strength")), 1.0), "rendu : effets réactivés")
	Game.weather_sys.set_current("clear", 0)

	# ---- intégration aux menus
	var menu := MainMenu.new()
	add_child(menu)
	menu.show_view("graphics")
	check(menu.graphics_box.visible and not menu.main_box.visible and menu.graphics_panel != null,
		"écran de démarrage : vue Graphismes")
	menu.show_view("main")
	var sysm := SystemMenu.new()
	add_child(sysm)
	sysm.open("graphics")
	check(sysm.body_box.get_child_count() == 1 and sysm.body_box.get_child(0) is GraphicsSettingsPanel
		and sysm.tab_buttons.has("graphics"), "menu système : onglet Graphismes")
	sysm.close()
	var fps := FpsOverlay.new()
	add_child(fps)
	GameOptions.set_value("show_fps", true)
	fps._process(0.3)
	check(fps.label.visible and fps.label.text.ends_with("FPS"), "compteur FPS affiché")
	GameOptions.set_value("show_fps", false)
	fps._process(0.3)
	check(not fps.label.visible, "compteur FPS masqué")

	# ---- restauration du vrai fichier d'options du joueur
	if _had_file:
		var f := FileAccess.open(GameOptions.PATH, FileAccess.WRITE)
		f.store_buffer(_backup)
		f.close()
	elif FileAccess.file_exists(GameOptions.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GameOptions.PATH))
	GameOptions.load_config()
	GameOptions.apply_to_game()

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
