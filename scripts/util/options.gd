class_name GameOptions
## Options globales persistées dans `user://options.cfg` — indépendantes des
## sauvegardes de partie (vague 16) : affichage, audio, vitesse par défaut,
## réglages de la prochaine nouvelle partie (biome, scénario, conteur, graine)
## et état « tutoriel terminé ». Les réglages de partie (tenues, conteur en
## cours…) restent dans la sauvegarde ; ceux-ci survivent aux nouvelles parties.
## Vague 17 : réglages graphiques (mode d'affichage, résolution, échelle d'UI,
## VSync, limite d'images, MSAA 2D, préréglages de qualité et effets de rendu).

const PATH := "user://options.cfg"

## Clés persistées + valeurs par défaut (= comportement d'avant la vague 16).
const DEFAULTS := {
	# --- graphismes (vague 17) ; l'ancienne clé booléenne « fullscreen » est migrée
	# vers display_mode au chargement (voir load_config)
	"display_mode": "windowed",     # windowed | fullscreen (exclusif) | borderless (sans bordure)
	"resolution": "1600x900",       # « LxH », appliquée en fenêtré
	"ui_scale": 1.0,                # content_scale_factor de la fenêtre racine
	"vsync": "on",                  # on | off | adaptive
	"max_fps": 0,                   # 0 = illimité
	"msaa_2d": 0,                   # 0 / 2 / 4 / 8
	"quality_preset": "high",       # low | medium | high | ultra | custom
	"weather_density": 2,           # 0 aucune · 1 faible · 2 normale · 3 dense
	"dynamic_lights": true,         # PointLight2D des feux et lampes
	"plant_sway": true,             # balancement des arbres/cultures au vent
	"fire_embers": true,            # braises montantes des feux
	"show_fps": false,              # compteur d'images par seconde
	"volume": 80.0,
	"default_speed": 1,
	"show_names": true,
	"show_vignette": true,
	"biome": "temperate",
	"scenario": "crashlanded",
	"storyteller": "equilibre",
	"seed": "",
	"tutorial_done": false,
}

## Valeurs autorisées / listes de choix des graphismes.
const DISPLAY_MODES := ["windowed", "fullscreen", "borderless"]
const DISPLAY_MODE_NAMES := {"windowed": "Fenêtré", "fullscreen": "Plein écran",
	"borderless": "Plein écran sans bordure"}
const RESOLUTIONS := ["1280x720", "1366x768", "1600x900", "1920x1080", "2560x1440", "3840x2160"]
const UI_SCALES := [0.75, 1.0, 1.25, 1.5]
const VSYNC_MODES := ["on", "off", "adaptive"]
const FPS_LIMITS := [0, 30, 60, 120, 144]
const MSAA_LEVELS := [0, 2, 4, 8]
const PRESET_ORDER := ["low", "medium", "high", "ultra"]
const PRESET_NAMES := {"low": "Bas", "medium": "Moyen", "high": "Haut", "ultra": "Ultra",
	"custom": "Personnalisé"}
## Réglages de rendu pilotés par un préréglage de qualité.
const PRESET_KEYS := ["msaa_2d", "weather_density", "dynamic_lights", "plant_sway", "fire_embers"]
const PRESETS := {
	"low": {"msaa_2d": 0, "weather_density": 1, "dynamic_lights": false,
		"plant_sway": false, "fire_embers": false},
	"medium": {"msaa_2d": 0, "weather_density": 2, "dynamic_lights": true,
		"plant_sway": false, "fire_embers": true},
	"high": {"msaa_2d": 0, "weather_density": 2, "dynamic_lights": true,
		"plant_sway": true, "fire_embers": true},
	"ultra": {"msaa_2d": 4, "weather_density": 3, "dynamic_lights": true,
		"plant_sway": true, "fire_embers": true},
}
## Multiplicateur du nombre de particules météo selon weather_density.
const WEATHER_MULT := [0.0, 0.4, 1.0, 1.5]
## Clés remises à zéro par « Rétablir par défaut » du panneau Graphismes.
const GRAPHICS_KEYS := ["display_mode", "resolution", "ui_scale", "vsync", "max_fps",
	"msaa_2d", "quality_preset", "weather_density", "dynamic_lights", "plant_sway",
	"fire_embers", "show_fps", "show_vignette"]
## Clés de l'affichage fenêtre (appliquées ensemble, avec confirmation dans le panneau).
const DISPLAY_KEYS := ["display_mode", "resolution", "ui_scale"]

static var _loaded: Dictionary = {}

## Charge le fichier une fois (les valeurs manquantes prennent les défauts).
static func load_config() -> Dictionary:
	_loaded = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for key in DEFAULTS:
			if cfg.has_section_key("options", key):
				_loaded[key] = _coerce(key, cfg.get_value("options", key))
		# rétrocompatibilité : ancien booléen « fullscreen » (plein écran sans
		# bordure) -> display_mode, sauf si display_mode est déjà enregistré
		if not cfg.has_section_key("options", "display_mode") \
				and cfg.has_section_key("options", "fullscreen"):
			_loaded["display_mode"] = "borderless" \
				if bool(cfg.get_value("options", "fullscreen", false)) else "windowed"
	return _loaded

static func get_value(key: String):
	if _loaded.is_empty():
		load_config()
	if key == "fullscreen":   # ancienne clé : vrai si un plein écran est configuré
		return str(_loaded.get("display_mode", "windowed")) != "windowed"
	return _loaded.get(key, DEFAULTS.get(key))

## Modifie une valeur, l'applique au jeu et l'écrit immédiatement sur disque.
static func set_value(key: String, value) -> void:
	set_values({key: value})

## Modifie plusieurs valeurs d'un coup : une seule écriture disque, et l'affichage
## (mode/résolution/échelle) n'est appliqué qu'une fois.
static func set_values(values: Dictionary) -> void:
	if _loaded.is_empty():
		load_config()
	var applied: Array = []
	var preset_touched := false
	var preset_given := false
	for key in values:
		var k: String = key
		var v = values[key]
		if k == "fullscreen":   # ancienne clé
			k = "display_mode"
			v = "borderless" if bool(v) else "windowed"
		if not DEFAULTS.has(k):
			continue
		_loaded[k] = _coerce(k, v)
		if k == "quality_preset":
			preset_given = true
			if str(_loaded[k]) != "custom":
				for pk in PRESET_KEYS:
					_loaded[pk] = PRESETS[str(_loaded[k])][pk]
					if not applied.has(pk):
						applied.append(pk)
		elif k in PRESET_KEYS:
			preset_touched = true
		if not applied.has(k):
			applied.append(k)
	if preset_touched and not preset_given:
		_loaded["quality_preset"] = detect_preset()
		applied.append("quality_preset")
	_save()
	var display_done := false
	for k in applied:
		if k in DISPLAY_KEYS:
			if display_done:
				continue
			display_done = true
		_apply(k)

static func _save() -> void:
	var cfg := ConfigFile.new()
	for k in _loaded:
		cfg.set_value("options", k, _loaded[k])
	cfg.save(PATH)

## Applique toutes les options chargées au jeu (au démarrage de Game).
static func apply_to_game() -> void:
	if _loaded.is_empty():
		load_config()
	var display_done := false
	for key in _loaded:
		if key in DISPLAY_KEYS:
			if display_done:
				continue
			display_done = true
		_apply(key)

## Graine de la prochaine nouvelle partie : chaîne vide ou nombre valide.
static func seed_value() -> int:
	var s := str(get_value("seed")).strip_edges()
	if s.is_empty():
		return -1
	return int(s) if s.is_valid_int() else absi(hash(s))

# ---------------------------------------------------------------- graphismes

## Préréglage dont les valeurs correspondent exactement aux réglages courants,
## sinon « custom » : toute modification individuelle fait donc passer en
## Personnalisé (ou retombe sur un préréglage identique).
static func detect_preset() -> String:
	for p in PRESET_ORDER:
		var same := true
		for pk in PRESET_KEYS:
			if _loaded.get(pk) != PRESETS[p][pk]:
				same = false
				break
		if same:
			return p
	return "custom"

## Remet tous les réglages graphiques à leur valeur par défaut.
static func reset_graphics() -> void:
	var d := {}
	for k in GRAPHICS_KEYS:
		d[k] = DEFAULTS[k]
	set_values(d)

## Multiplicateur de particules météo (0 = aucune).
static func weather_mult() -> float:
	return WEATHER_MULT[clampi(int(get_value("weather_density")), 0, WEATHER_MULT.size() - 1)]

## Taille de résolution « LxH » -> Vector2i (défaut 1600x900 si illisible).
static func resolution_size(res: String) -> Vector2i:
	var parts := res.split("x")
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
		return Vector2i(clampi(int(parts[0]), 640, 7680), clampi(int(parts[1]), 360, 4320))
	return Vector2i(1600, 900)

## Résolutions proposées : la liste commune filtrée à la taille de l'écran
## (+ la résolution configurée si elle n'y figure pas). Si l'écran est inconnu
## (mode headless), toute la liste est renvoyée.
static func available_resolutions() -> Array:
	var screen := Vector2i.ZERO
	if DisplayServer.get_screen_count() > 0:
		screen = DisplayServer.screen_get_size()
	var out: Array = []
	for r in RESOLUTIONS:
		var sz := resolution_size(r)
		if screen.x <= 0 or (sz.x <= screen.x and sz.y <= screen.y):
			out.append(r)
	var cur := str(get_value("resolution"))
	if not out.has(cur):
		out.append(cur)
	return out

# ---------------------------------------------------------------- interne

static func _apply(key: String) -> void:
	match key:
		"display_mode", "resolution", "ui_scale":
			_apply_display()
		"vsync":
			DisplayServer.window_set_vsync_mode(
				{"on": DisplayServer.VSYNC_ENABLED, "off": DisplayServer.VSYNC_DISABLED,
				"adaptive": DisplayServer.VSYNC_ADAPTIVE}[str(_loaded["vsync"])])
		"max_fps":
			Engine.max_fps = int(_loaded["max_fps"])
		"msaa_2d":
			var tree := Engine.get_main_loop() as SceneTree
			if tree != null:
				tree.root.msaa_2d = {0: Viewport.MSAA_DISABLED, 2: Viewport.MSAA_2X,
					4: Viewport.MSAA_4X, 8: Viewport.MSAA_8X}[int(_loaded["msaa_2d"])]
		"volume":
			Game.set_audio_volume(float(_loaded["volume"]))
		"default_speed":
			Game.set_default_speed(int(_loaded["default_speed"]))
		"show_names":
			Game.show_names = bool(_loaded["show_names"])
		"show_vignette":
			Game.show_vignette = bool(_loaded["show_vignette"])

## Mode d'affichage, taille de fenêtre (centrée) et échelle d'interface.
static func _apply_display() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.root.content_scale_factor = float(_loaded["ui_scale"])
	match str(_loaded["display_mode"]):
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var sz := resolution_size(str(_loaded["resolution"]))
			var area := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			var known := area.size.x > 0 and area.size.y > 0
			if known:
				sz = Vector2i(mini(sz.x, area.size.x), mini(sz.y, area.size.y))
			if DisplayServer.window_get_size() != sz:
				DisplayServer.window_set_size(sz)
			if known:
				DisplayServer.window_set_position(area.position + Vector2i(Vector2(area.size - sz) / 2.0))

## Garantit les types (ConfigFile relit des Variant) pour éviter les
## `int(self)` sur des String et garder un save/load déterministe.
static func _coerce(key: String, v):
	match key:
		"show_names", "show_vignette", "tutorial_done", "dynamic_lights", "plant_sway", \
		"fire_embers", "show_fps":
			return bool(v)
		"display_mode":
			return str(v) if str(v) in DISPLAY_MODES else DEFAULTS["display_mode"]
		"resolution":
			var parts := str(v).to_lower().split("x")
			if parts.size() == 2 and parts[0].strip_edges().is_valid_int() \
					and parts[1].strip_edges().is_valid_int():
				var sz := Vector2i(int(parts[0]), int(parts[1]))
				if sz.x >= 640 and sz.y >= 360 and sz.x <= 7680 and sz.y <= 4320:
					return "%dx%d" % [sz.x, sz.y]
			return DEFAULTS["resolution"]
		"ui_scale":
			return float(_nearest(_num(v, 1.0), UI_SCALES))
		"vsync":
			return str(v) if str(v) in VSYNC_MODES else DEFAULTS["vsync"]
		"max_fps":
			return 0 if _num(v) < 15.0 else int(_nearest(_num(v), FPS_LIMITS.slice(1)))
		"msaa_2d":
			return int(_nearest(_num(v), MSAA_LEVELS))
		"quality_preset":
			return str(v) if PRESETS.has(str(v)) or str(v) == "custom" else DEFAULTS["quality_preset"]
		"weather_density":
			return clampi(int(roundf(_num(v, 2.0))), 0, 3)
		"volume":
			return clampf(_num(v), 0.0, 100.0)
		"default_speed":
			return clampi(int(roundf(_num(v))), 1, 3)
		"seed":
			return str(v)
		"biome":
			return str(v) if Defs.BIOMES.has(str(v)) else DEFAULTS["biome"]
		"scenario":
			return str(v) if Defs.SCENARIOS.has(str(v)) else DEFAULTS["scenario"]
		"storyteller":
			return str(v) if Defs.STORYTELLERS.has(str(v)) else DEFAULTS["storyteller"]
	return v

## Nombre tolérant : une valeur non numérique (texte illisible) donne `fallback`.
static func _num(v, fallback := 0.0) -> float:
	if v is float or v is int or v is bool:
		return float(v)
	var s := str(v).strip_edges()
	return s.to_float() if s.is_valid_float() else fallback

## Valeur de `choices` la plus proche de x.
static func _nearest(x: float, choices: Array):
	var best = choices[0]
	for c in choices:
		if absf(float(c) - x) < absf(float(best) - x):
			best = c
	return best
