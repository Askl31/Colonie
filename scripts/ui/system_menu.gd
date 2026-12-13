class_name SystemMenu
extends Control
## Menu système en jeu façon RimWorld :
##   Sauvegardes (emplacements nommés + rapide), Commandes, Aide, Partie & Options.

signal toast_requested(msg: String)
## Retour à l'écran d'accueil confirmé (main.gd referme la partie et réaffiche le démarrage).
signal home_requested

const C_BG := Color(0.095, 0.105, 0.120, 0.98)
const C_CARD := Color(0.145, 0.158, 0.180, 0.98)
const C_CARD_HOVER := Color(0.215, 0.230, 0.255, 1.0)
const C_CARD_ACT := Color(0.255, 0.225, 0.155, 1.0)
const C_BORDER := Color(0.40, 0.37, 0.31, 0.95)
const C_GOLD := Color(0.92, 0.76, 0.34, 1.0)
const C_TEXT := Color(0.94, 0.91, 0.86)
const C_MUTED := Color(0.66, 0.64, 0.59)

var active_tab := "saves"
var tab_buttons := {}
var body_box: VBoxContainer
var _saved_speed := 1
var _home_btn: Button
var _home_armed := false
var _save_name_input: LineEdit
var _seed_input: LineEdit
var _biome_choice: OptionButton
var _scenario_choice: OptionButton   # vague 14 : scénario de départ
var _storyteller_choice: OptionButton  # vague 14 : conteur

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()

func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.025, 0.035, 0.70)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var modal := PanelContainer.new()
	modal.add_theme_stylebox_override("panel", HUD.style_panel(C_BG, C_GOLD, 7, 14))
	modal.set_anchors_preset(Control.PRESET_CENTER)
	modal.offset_left = -350
	modal.offset_right = 350
	modal.offset_top = -270
	modal.offset_bottom = 270
	add_child(modal)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	modal.add_child(root_v)

	# En-tête
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	var ic := TextureRect.new()
	ic.texture = TexGen.ui_icon("menu")
	ic.custom_minimum_size = Vector2(22, 22)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hdr.add_child(ic)
	var title := _lbl("MENU DE LA COLONIE", 16, C_GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	_home_btn = _btn("Écran d'accueil", func(): _on_home_pressed(), 12)
	_home_btn.tooltip_text = "Retourne à l'écran de démarrage. La partie non sauvegardée sera perdue."
	hdr.add_child(_home_btn)
	var close_btn := _btn("Reprendre (Échap)", func(): close(), 12)
	hdr.add_child(close_btn)
	root_v.add_child(hdr)

	# Onglets
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	for entry in [["saves", "Sauvegardes", "save"], ["controls", "Commandes", "keyboard"],
			["help", "Aide & Guide", "help"], ["colony", "Partie & Options", "map"]]:
		var tid: String = entry[0]
		var b := Button.new()
		b.text = entry[1]
		b.icon = TexGen.ui_icon(entry[2])
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(158, 34)
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_constant_override("h_separation", 6)
		b.add_theme_color_override("font_color", C_TEXT)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.pressed.connect(func():
			active_tab = tid
			_refresh_tabs()
			_rebuild_body())
		tab_buttons[tid] = b
		tabs.add_child(b)
	root_v.add_child(tabs)

	root_v.add_child(_div())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_box = VBoxContainer.new()
	body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_box.add_theme_constant_override("separation", 8)
	scroll.add_child(body_box)
	root_v.add_child(scroll)

func is_open() -> bool:
	return visible

func open(tab := "saves") -> void:
	if not visible:
		_saved_speed = Game.speed
		if Game.speed > 0:
			Game.set_speed(0)
	active_tab = tab
	visible = true
	_refresh_tabs()
	_rebuild_body()

func close() -> void:
	if not visible:
		return
	visible = false
	if Game.speed == 0 and _saved_speed > 0:
		Game.set_speed(_saved_speed)

func _on_home_pressed() -> void:
	## Double clic de confirmation : la partie non sauvegardée est perdue.
	if not _home_armed:
		_home_armed = true
		_home_btn.text = "Confirmer ?"
		_home_btn.add_theme_stylebox_override("normal", HUD.style_button(Color(0.35, 0.11, 0.10), Color(0.75, 0.28, 0.24), 10, 5))
		_home_btn.add_theme_stylebox_override("hover", HUD.style_button(Color(0.50, 0.14, 0.12), Color(0.95, 0.36, 0.30), 10, 5))
	else:
		_disarm_home()
		home_requested.emit()

func _disarm_home() -> void:
	_home_armed = false
	_home_btn.text = "Écran d'accueil"
	_home_btn.add_theme_stylebox_override("normal", HUD.style_button(Color(0.20, 0.22, 0.25), C_BORDER, 10, 5))
	_home_btn.add_theme_stylebox_override("hover", HUD.style_button(C_CARD_HOVER, C_GOLD, 10, 5))

func _refresh_tabs() -> void:
	_disarm_home()
	for tid in tab_buttons:
		var b: Button = tab_buttons[tid]
		var act: bool = tid == active_tab
		b.button_pressed = act
		b.add_theme_stylebox_override("normal", HUD.style_button(
				C_CARD_ACT if act else C_CARD, C_GOLD if act else C_BORDER, 8, 4))
		b.add_theme_stylebox_override("hover", HUD.style_button(C_CARD_HOVER, C_GOLD, 8, 4))
		b.add_theme_stylebox_override("pressed", HUD.style_button(C_CARD_ACT, C_GOLD, 8, 4))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func _rebuild_body() -> void:
	for c in body_box.get_children():
		c.queue_free()
	match active_tab:
		"saves":
			_build_saves_tab()
		"controls":
			_build_controls_tab()
		"help":
			_build_help_tab()
		"colony":
			_build_colony_tab()

# ---------------------------------------------------------------- ONGLET SAUVEGARDES

func _build_saves_tab() -> void:
	# Barre de sauvegarde rapide
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 8)
	var b_qs := _icon_btn("Sauvegarde rapide (F5)", "save", func():
		if SaveLoad.save_game(SaveLoad.PATH, "Sauvegarde rapide"):
			toast_requested.emit("Sauvegarde rapide effectuée.")
			_rebuild_body())
	b_qs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick.add_child(b_qs)
	var b_ql := _icon_btn("Charger sauvegarde rapide (F9)", "load", func():
		if SaveLoad.load_game(SaveLoad.PATH):
			toast_requested.emit("Sauvegarde rapide chargée.")
			close()
		else:
			toast_requested.emit("Aucune sauvegarde rapide trouvée."))
	b_ql.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick.add_child(b_ql)
	body_box.add_child(quick)

	# Création d'un emplacement nommé
	var new_card := PanelContainer.new()
	new_card.add_theme_stylebox_override("panel", HUD.style_panel(C_CARD, C_BORDER, 5, 8))
	var nhb := HBoxContainer.new()
	nhb.add_theme_constant_override("separation", 8)
	_save_name_input = LineEdit.new()
	_save_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_name_input.placeholder_text = "Nom de la sauvegarde..."
	_save_name_input.text = "Colonie - Jour %d" % Game.day()
	_save_name_input.add_theme_font_size_override("font_size", 13)
	_save_name_input.add_theme_stylebox_override("normal", HUD.style_button(
			Color(0.07, 0.08, 0.095), C_BORDER, 8, 5))
	nhb.add_child(_save_name_input)
	var b_create := _icon_btn("Créer une sauvegarde", "save", func():
		var lbl := _save_name_input.text.strip_edges()
		if lbl.is_empty():
			lbl = "Colonie - Jour %d" % Game.day()
		var path := SaveLoad.slot_path(lbl)
		if SaveLoad.save_game(path, lbl):
			toast_requested.emit("Sauvegarde « %s » créée." % lbl)
			_rebuild_body())
	nhb.add_child(b_create)
	new_card.add_child(nhb)
	body_box.add_child(new_card)

	body_box.add_child(_lbl("SAUVEGARDES EXISTANTES", 12, C_GOLD))
	var saves := SaveLoad.list_saves()
	if saves.is_empty():
		body_box.add_child(_lbl("Aucune sauvegarde enregistrée pour le moment.", 12, C_MUTED))
		return
	for s: Dictionary in saves:
		var path_ref: String = s.path
		var label_ref: String = s.label
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", HUD.style_panel(C_CARD,
				C_GOLD if s.is_quick else C_BORDER, 5, 8))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 2)
		info.add_child(_lbl(label_ref, 13, C_GOLD if s.is_quick else C_TEXT))
		info.add_child(_lbl("Jour %d · %s — %d colons" % [s.day, s.hour_str, s.pawns], 11, C_MUTED))
		row.add_child(info)

		row.add_child(_btn("Charger", func():
			if SaveLoad.load_game(path_ref):
				toast_requested.emit("« %s » chargée." % label_ref)
				close()
			else:
				toast_requested.emit("Erreur lors du chargement.")))
		row.add_child(_btn("Écraser", func():
			if SaveLoad.save_game(path_ref, label_ref):
				toast_requested.emit("« %s » mise à jour." % label_ref)
				_rebuild_body()))
		if not s.is_quick:
			var del_b := Button.new()
			del_b.icon = TexGen.ui_icon("trash")
			del_b.tooltip_text = "Supprimer cette sauvegarde"
			del_b.custom_minimum_size = Vector2(32, 30)
			del_b.add_theme_stylebox_override("normal", HUD.style_button(Color(0.28, 0.11, 0.11), Color(0.68, 0.25, 0.22), 4, 4))
			del_b.add_theme_stylebox_override("hover", HUD.style_button(Color(0.42, 0.14, 0.14), Color(0.92, 0.35, 0.30), 4, 4))
			del_b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			del_b.pressed.connect(func():
				if SaveLoad.delete_save(path_ref):
					toast_requested.emit("Sauvegarde supprimée.")
					_rebuild_body())
			row.add_child(del_b)
		card.add_child(row)
		body_box.add_child(card)

# ---------------------------------------------------------------- ONGLET COMMANDES

func _build_controls_tab() -> void:
	var groups := [
		["CAMÉRA & NAVIGATION", [
			["Z Q S D / W A S D / Flèches", "Déplacer la caméra sur la carte"],
			["Molette haut / bas", "Zoomer / dézoomer"],
			["Clic milieu + glisser", "Déplacement panoramique libre"],
			["Clic sur un portrait (haut-gauche)", "Sélectionner et centrer sur le colon"],
			["Tab", "Passer au colon suivant"],
		]],
		["TEMPS & SIMULATION", [
			["Espace", "Mettre en pause / Reprendre (x1)"],
			["1 / 2 / 3", "Vitesse de simulation x1 / x2 / x3"],
			["Échap", "Annuler l'outil, désélectionner ou ouvrir le Menu"],
		]],
		["SÉLECTION, CONSTRUCTION & ORDRES", [
			["Clic gauche", "Sélectionner un colon, animal, pillard ou une tuile"],
			["Glisser clic gauche", "Tracer une zone, un ordre ou un périmètre de murs"],
			["R", "Mobiliser / démobiliser le colon sélectionné"],
			["Clic droit (colon mobilisé)", "Ordre : déplacer, attaquer la cible ou soigner un allié"],
			["Clic droit", "Annuler l'outil actif ou désélectionner"],
			["X", "Outil Annuler : effacer désignations et plans (glisser un rectangle)"],
		]],
		["ONGLET ORDRES (quand il est ouvert)", [
			["A / M / R / D", "Abattre (arbres) / Miner / Récolter / Démolir"],
			["C / T / B / F / X", "Chasser / Apprivoiser / Abattre bétail / Fouiller / Annuler"],
			["Priorité", "Panneau ouvert : ces lettres priment sur la caméra (A, D) et sur R / M ; flèches, Z, Q, S, W restent actives"],
		]],
		["RACCOURCIS SYSTÈME", [
			["F5", "Sauvegarde rapide (aussi menu ouvert)"],
			["F9", "Chargement rapide (aussi menu ouvert)"],
			["F1", "Ouvrir l'aide et le guide de survie"],
			["H", "Journal historique de la colonie"],
			["M", "Ouvrir / fermer la carte du monde (sites, caravanes, avant-postes)"],
			["P", "Aperçu du réseau électrique (production, consommation, pannes)"],
		]],
	]
	for g in groups:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", HUD.style_panel(C_CARD, C_BORDER, 5, 9))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 5)
		v.add_child(_lbl(g[0], 12, C_GOLD))
		v.add_child(_div())
		for row_data in g[1]:
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
			var key_panel := PanelContainer.new()
			key_panel.add_theme_stylebox_override("panel", HUD.style_panel(
					Color(0.08, 0.09, 0.11), C_BORDER, 3, 4))
			key_panel.custom_minimum_size = Vector2(210, 0)
			var kl := _lbl(row_data[0], 11, C_GOLD)
			kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			key_panel.add_child(kl)
			hb.add_child(key_panel)
			var dl := _lbl(row_data[1], 12, C_TEXT)
			dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hb.add_child(dl)
			v.add_child(hb)
		card.add_child(v)
		body_box.add_child(card)

# ---------------------------------------------------------------- ONGLET AIDE

func _build_help_tab() -> void:
	# vague 16 : tutoriel guidé — rejouable à tout moment
	var tuto := PanelContainer.new()
	tuto.add_theme_stylebox_override("panel", HUD.style_panel(C_CARD, C_GOLD, 5, 10))
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 6)
	tv.add_child(_lbl("TUTORIEL GUIDÉ", 12, C_GOLD))
	var done: bool = bool(GameOptions.get_value("tutorial_done"))
	var tstate := "terminé ✓" if done else "pas encore suivi"
	if Game.tutorial != null and Game.tutorial.is_active():
		tstate = "en cours (étape %d / %d)" % [Game.tutorial.step_index + 1,
			Defs.TUTORIAL_STEPS.size()]
	tv.add_child(_lbl("Une séquence de 14 étapes en pause vous apprend les bases : \
caméra, sélection, zones, construction, travail, nourriture, santé, recherche \
et défense. État actuel : %s." % tstate, 12, C_TEXT))
	var b_tuto := _icon_btn("Rejouer le tutoriel guidé", "help", func():
		if Game.tutorial != null:
			Game.tutorial.start()
			close())
	b_tuto.tooltip_text = "Le jeu passe en pause et la séquence reprend à la première étape."
	tv.add_child(b_tuto)
	tuto.add_child(tv)
	body_box.add_child(tuto)

	var sections := [
		["1. Bien démarrer sa colonie",
			"Créez d'abord une Zone de stock (onglet Zones) près de vos caisses de départ pour que les colons rangent nourriture, bois et médecine. Tracez ensuite une Zone de culture (riz) sur de la Terre riche (brun foncé, fertilité 140 %), puis désignez quelques arbres à abattre (Ordres → Abattre) et construisez des lits et un feu de camp (Architecte)."],
		["2. Priorités de travail (onglet Travail)",
			"Les chiffres de 1 (priorité maximale) à 4 (jamais) déterminent l'ordre dans lequel chaque colon choisit ses tâches. Défense et Médecine passent en premier à priorité égale. Gardez un bon cuisinier en priorité 1 sur Cuisine et un médecin dédié sur Médecine."],
		["3. Nourriture, cuisine et péremption",
			"Les repas cuisinés au feu de camp (3 riz ou viande → 1 repas) nourrissent beaucoup plus et donnent un bonus d'humeur (+6), contrairement aux aliments crus (-6). Tous les aliments périssables vieillissent : lorsqu'ils verdissent, ils approchent de la péremption puis deviennent de la nourriture avariée."],
		["4. Santé par membre et médecine",
			"Chaque coup touche une partie du corps (tête, torse, bras, jambes, yeux). Des jambes blessées ralentissent la marche ; des bras touchés ralentissent le travail. Les blessures non soignées peuvent s'infecter ! Un médecin soigne deux fois plus efficacement (+30 PV) avec de la médecine herbale (guimauve sauvage)."],
		["5. Combat et raids",
			"Des pillards attaquent à partir du ~6e jour en vagues croissantes. Vos colons en métier Défense ripostent et protègent la colonie ; s'ils tombent sous 30 PV, ils tentent de fuir. Les pillards percent les murs si le passage est bloqué et fuient s'ils sont gravement blessés (laissant parfois de l'acier)."],
		["6. Mobilisation (draft) et armes à distance",
			"Sélectionnez un colon et pressez R pour le mobiliser : son cerveau automatique se suspend et il attend vos ordres. Clic droit sur la carte pour le déplacer, clic droit sur un ennemi pour l'attaquer, sur un allié blessé pour le soigner. Pressez R à nouveau pour rendre la main au cerveau. Les armes ramassées au sol (arc, arbalète, pistolet…) sont équipées automatiquement quand elles sont meilleures : le colon tire alors à distance selon sa compétence Tir, en consommant des munitions pour les armes à feu. La couverture (murs adjacents) et la distance réduisent la précision."],
		["7. Prisonniers",
			"Un pillard gravement blessé peut se rendre (drapeau blanc). Construisez un Lit de prison (Architecte → Mobilier) : un colon en Manutention viendra le capturer et l'y installer. Nourrissez-le (apport automatique de nourriture) pour augmenter ses chances d'accepter le recrutement — un prisonnier affamé s'évade ou meurt. Sélectionnez le prisonnier pour tenter de le recruter (toutes les 5 h) ou le libérer."],
		["8. Personnalité, humeur et loisir",
			"Chaque colon a une histoire, des traits de caractère (sanguin, paresseux, pyromane…) et des passions (flammes dans l'onglet Travail : XP ×1.5, double flamme ×2.25). L'humeur agrège pensées et traits : si elle s'effondre sous le seuil personnel, le colon craque — errance triste, beuverie près du feu, ou pire : furie et pyromanie ! Entretenez la Joie (barre dans l'inspection) en construisant des bâtiments de loisir (billard, échiquier, télévision) et en programmant des heures de Loisir dans l'onglet Planning."],
		["9. Relations sociales et Planning 24 h",
			"Les colons proches l'un de l'autre discutent, se complimentent, s'insultent ou flirtent : les opinions évoluent et finissent en amitiés, rivalités, amours… voire mariages (et ruptures). La section Social de l'inspection montre les opinions. L'onglet Planning permet de programmer chaque heure : Libre, Travail, Sommeil ou Loisir — les colons se coucheront et lèveront à heure fixe. La perte d'un ami proche laisse une profonde peine."],
	]
	for s in sections:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", HUD.style_panel(C_CARD, C_BORDER, 5, 10))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		v.add_child(_lbl(s[0], 13, C_GOLD))
		var p := _lbl(s[1], 12, C_TEXT)
		p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(p)
		card.add_child(v)
		body_box.add_child(card)

# ---------------------------------------------------------------- ONGLET PARTIE & OPTIONS

func _build_colony_tab() -> void:
	# Statistiques de colonie
	var stats := PanelContainer.new()
	stats.add_theme_stylebox_override("panel", HUD.style_panel(C_CARD, C_BORDER, 5, 10))
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 4)
	sv.add_child(_lbl("ÉTAT DE LA COLONIE", 12, C_GOLD))
	var built := 0
	if Game.world != null:
		for idx in Game.world.bcat("bench"):   # index des bâtiments non naturels (entrées périmées possibles)
			var b: Building = Game.world.buildings.get(idx)
			if b != null and not b.natural and not b.blueprint:
				built += 1
	sv.add_child(_lbl("Date : %s · Colons vivants : %d · Bâtiments : %d · Raids subis : %d" % [
		Game.date_string(), Game.pawns.size(), built, Game.raid_count], 12, C_TEXT))
	sv.add_child(_lbl("Conteur : %s · Scénario : %s · Menace : %.0f pts" % [
		Defs.STORYTELLERS.get(Game.storyteller, {}).get("name", Game.storyteller),
		Defs.SCENARIOS.get(Game.scenario, {}).get("name", Game.scenario),
		Game.threat_points()], 12, C_TEXT))
	var climate := ""
	if Game.weather_sys != null:
		climate = "Biome : %s · Météo : %s · Température : %.0f °C" % [
			Defs.BIOMES.get(Game.biome, {}).get("name", "?"),
			Game.weather_sys.name(), Game.ambient_temp()]
		sv.add_child(_lbl(climate, 12, C_TEXT))
	stats.add_child(sv)
	body_box.add_child(stats)

	# Options d'affichage
	var opts := PanelContainer.new()
	opts.add_theme_stylebox_override("panel", HUD.style_panel(C_CARD, C_BORDER, 5, 10))
	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 6)
	ov.add_child(_lbl("AFFICHAGE", 12, C_GOLD))
	var cb_names := CheckBox.new()
	cb_names.text = "Afficher les prénoms sous tous les colons"
	cb_names.button_pressed = Game.show_names
	cb_names.add_theme_font_size_override("font_size", 12)
	cb_names.add_theme_color_override("font_color", C_TEXT)
	cb_names.toggled.connect(func(v: bool):
		Game.show_names = v
		GameOptions.set_value("show_names", v))   # vague 16 : persisté
	ov.add_child(cb_names)

	var cb_vig := CheckBox.new()
	cb_vig.text = "Afficher le vignettage cinématique"
	cb_vig.button_pressed = Game.show_vignette
	cb_vig.add_theme_font_size_override("font_size", 12)
	cb_vig.add_theme_color_override("font_color", C_TEXT)
	cb_vig.toggled.connect(func(v: bool):
		Game.show_vignette = v
		GameOptions.set_value("show_vignette", v))   # vague 16 : persisté
	ov.add_child(cb_vig)

	# Options système (vague 8) : plein écran, volume, vitesse par défaut
	var cb_fs := CheckBox.new()
	cb_fs.text = "Mode plein écran"
	cb_fs.button_pressed = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	cb_fs.add_theme_font_size_override("font_size", 12)
	cb_fs.add_theme_color_override("font_color", C_TEXT)
	cb_fs.toggled.connect(func(v: bool):
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if v else DisplayServer.WINDOW_MODE_WINDOWED)
		GameOptions.set_value("fullscreen", v))   # vague 16 : persisté
	ov.add_child(cb_fs)

	var vhb := HBoxContainer.new()
	vhb.add_theme_constant_override("separation", 8)
	vhb.add_child(_lbl("Volume audio :", 12, C_TEXT))
	var vol_lbl := _lbl("%d %%" % roundi(Game.audio_volume), 12, C_GOLD)
	vol_lbl.custom_minimum_size = Vector2(46, 0)
	var vslider := HSlider.new()
	vslider.min_value = 0.0
	vslider.max_value = 100.0
	vslider.step = 5.0
	vslider.value = Game.audio_volume
	vslider.custom_minimum_size = Vector2(180, 18)
	vslider.value_changed.connect(func(val: float):
		Game.set_audio_volume(val)
		vol_lbl.text = "%d %%" % roundi(val)
		GameOptions.set_value("volume", val))   # vague 16 : persisté
	vhb.add_child(vslider)
	vhb.add_child(vol_lbl)
	ov.add_child(vhb)

	var shb := HBoxContainer.new()
	shb.add_theme_constant_override("separation", 8)
	shb.add_child(_lbl("Vitesse par défaut :", 12, C_TEXT))
	var spd_btn := OptionButton.new()
	for s_idx in [1, 2, 3]:
		spd_btn.add_item("×%d" % s_idx, s_idx)
	spd_btn.selected = clampi(Game.default_speed - 1, 0, 2)
	spd_btn.add_theme_font_size_override("font_size", 12)
	spd_btn.add_theme_color_override("font_color", C_TEXT)
	spd_btn.item_selected.connect(func(idx: int):
		Game.set_default_speed(idx + 1)
		GameOptions.set_value("default_speed", idx + 1))   # vague 16 : persisté
	shb.add_child(spd_btn)
	ov.add_child(shb)

	opts.add_child(ov)
	body_box.add_child(opts)

	# Nouvelle carte avec graine optionnelle
	var map_card := PanelContainer.new()
	map_card.add_theme_stylebox_override("panel", HUD.style_panel(C_CARD, C_BORDER, 5, 10))
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 6)
	mv.add_child(_lbl("GÉNÉRER UNE NOUVELLE CARTE", 12, C_GOLD))
	# biome de la nouvelle colonie (vague 4)
	var bhb := HBoxContainer.new()
	bhb.add_theme_constant_override("separation", 8)
	bhb.add_child(_lbl("Biome :", 12, C_TEXT))
	_biome_choice = OptionButton.new()
	for bid in Defs.BIOMES:
		var b: Dictionary = Defs.BIOMES[bid]
		_biome_choice.add_item("%s — %s" % [b.name, b.desc], _biome_choice.item_count)
		_biome_choice.set_item_metadata(_biome_choice.item_count - 1, bid)
		if bid == Game.biome:
			_biome_choice.selected = _biome_choice.item_count - 1
	_biome_choice.add_theme_font_size_override("font_size", 12)
	_biome_choice.add_theme_color_override("font_color", C_TEXT)
	_biome_choice.add_theme_color_override("font_hover_color", Color.WHITE)
	_biome_choice.custom_minimum_size = Vector2(240, 30)
	_biome_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bhb.add_child(_biome_choice)
	mv.add_child(bhb)
	# scénario de départ (vague 14)
	var sc_hb := HBoxContainer.new()
	sc_hb.add_theme_constant_override("separation", 8)
	sc_hb.add_child(_lbl("Scénario :", 12, C_TEXT))
	_scenario_choice = OptionButton.new()
	for sid in Defs.SCENARIOS:
		var sd: Dictionary = Defs.SCENARIOS[sid]
		_scenario_choice.add_item("%s — %s" % [sd.name, sd.desc], _scenario_choice.item_count)
		_scenario_choice.set_item_metadata(_scenario_choice.item_count - 1, sid)
		if sid == Game.scenario:
			_scenario_choice.selected = _scenario_choice.item_count - 1
	_scenario_choice.add_theme_font_size_override("font_size", 12)
	_scenario_choice.add_theme_color_override("font_color", C_TEXT)
	_scenario_choice.custom_minimum_size = Vector2(240, 30)
	_scenario_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc_hb.add_child(_scenario_choice)
	mv.add_child(sc_hb)
	# conteur (vague 14)
	var thb := HBoxContainer.new()
	thb.add_theme_constant_override("separation", 8)
	thb.add_child(_lbl("Conteur :", 12, C_TEXT))
	_storyteller_choice = OptionButton.new()
	for sid in Defs.STORYTELLERS:
		var std: Dictionary = Defs.STORYTELLERS[sid]
		_storyteller_choice.add_item("%s — %s" % [std.name, std.desc], _storyteller_choice.item_count)
		_storyteller_choice.set_item_metadata(_storyteller_choice.item_count - 1, sid)
		if sid == Game.storyteller:
			_storyteller_choice.selected = _storyteller_choice.item_count - 1
	_storyteller_choice.add_theme_font_size_override("font_size", 12)
	_storyteller_choice.add_theme_color_override("font_color", C_TEXT)
	_storyteller_choice.custom_minimum_size = Vector2(240, 30)
	_storyteller_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thb.add_child(_storyteller_choice)
	mv.add_child(thb)
	var mhb := HBoxContainer.new()
	mhb.add_theme_constant_override("separation", 8)
	_seed_input = LineEdit.new()
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_input.placeholder_text = "Graine (laisser vide = aléatoire)"
	_seed_input.add_theme_font_size_override("font_size", 12)
	_seed_input.add_theme_stylebox_override("normal", HUD.style_button(
			Color(0.07, 0.08, 0.095), C_BORDER, 8, 5))
	mhb.add_child(_seed_input)
	mhb.add_child(_icon_btn("Nouvelle carte", "map", func():
		var txt := _seed_input.text.strip_edges()
		var seed_val := -1
		if not txt.is_empty():
			seed_val = int(txt) if txt.is_valid_int() else absi(hash(txt))
		var new_biome: String = _biome_choice.get_item_metadata(
			_biome_choice.selected) if _biome_choice != null else Game.biome
		var new_scenario: String = _scenario_choice.get_item_metadata(
			_scenario_choice.selected) if _scenario_choice != null else Game.scenario
		var new_storyteller: String = _storyteller_choice.get_item_metadata(
			_storyteller_choice.selected) if _storyteller_choice != null else Game.storyteller
		_saved_speed = 1
		Game.new_game(seed_val, new_biome, new_scenario, new_storyteller)
		close()
		toast_requested.emit("Nouvelle colonie générée (%s · %s)." % [
			Defs.BIOMES.get(new_biome, {}).get("name", "?"),
			Defs.SCENARIOS.get(new_scenario, {}).get("name", "?")])))
	mv.add_child(mhb)
	map_card.add_child(mv)
	body_box.add_child(map_card)

	var quit_hb := HBoxContainer.new()
	quit_hb.alignment = BoxContainer.ALIGNMENT_END
	quit_hb.add_theme_constant_override("separation", 8)
	var b_quit := _btn("Quitter le jeu", func(): get_tree().quit(0), 12)
	b_quit.add_theme_stylebox_override("normal", HUD.style_button(Color(0.35, 0.11, 0.10), Color(0.75, 0.28, 0.24), 12, 6))
	b_quit.add_theme_stylebox_override("hover", HUD.style_button(Color(0.50, 0.14, 0.12), Color(0.95, 0.36, 0.30), 12, 6))
	quit_hb.add_child(b_quit)
	body_box.add_child(quit_hb)

# ---------------------------------------------------------------- helpers UI

func _lbl(text: String, fs := 13, col := C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l

func _div() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 1)
	r.color = Color(0.45, 0.42, 0.36, 0.4)
	return r

func _btn(text: String, cb: Callable, fs := 12) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", fs)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", HUD.style_button(Color(0.20, 0.22, 0.25), C_BORDER, 10, 5))
	b.add_theme_stylebox_override("hover", HUD.style_button(C_CARD_HOVER, C_GOLD, 10, 5))
	b.add_theme_stylebox_override("pressed", HUD.style_button(C_CARD_ACT, C_GOLD, 10, 5))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b

func _icon_btn(text: String, icon_name: String, cb: Callable) -> Button:
	var b := _btn(text, cb, 12)
	b.icon = TexGen.ui_icon(icon_name)
	b.add_theme_constant_override("h_separation", 6)
	return b
