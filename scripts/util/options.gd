class_name GameOptions
## Options globales persistées dans `user://options.cfg` — indépendantes des
## sauvegardes de partie (vague 16) : affichage, audio, vitesse par défaut,
## réglages de la prochaine nouvelle partie (biome, scénario, conteur, graine)
## et état « tutoriel terminé ». Les réglages de partie (tenues, conteur en
## cours…) restent dans la sauvegarde ; ceux-ci survivent aux nouvelles parties.

const PATH := "user://options.cfg"

## Clés persistées + valeurs par défaut (= comportement d'avant la vague 16).
const DEFAULTS := {
	"fullscreen": false,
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

static var _loaded: Dictionary = {}

## Charge le fichier une fois (les valeurs manquantes prennent les défauts).
static func load_config() -> Dictionary:
	_loaded = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for key in DEFAULTS:
			var v = cfg.get_value("options", key, null)
			if v != null:
				_loaded[key] = _coerce(key, v)
	return _loaded

static func get_value(key: String):
	if _loaded.is_empty():
		load_config()
	return _loaded.get(key, DEFAULTS.get(key))

## Modifie une valeur, l'applique au jeu et l'écrit immédiatement sur disque.
static func set_value(key: String, value) -> void:
	if _loaded.is_empty():
		load_config()
	_loaded[key] = _coerce(key, value)
	var cfg := ConfigFile.new()
	for k in _loaded:
		cfg.set_value("options", k, _loaded[k])
	cfg.save(PATH)
	_apply(key)

## Applique toutes les options chargées au jeu (au démarrage de Game).
static func apply_to_game() -> void:
	if _loaded.is_empty():
		load_config()
	for key in _loaded:
		_apply(key)

## Graine de la prochaine nouvelle partie : chaîne vide ou nombre valide.
static func seed_value() -> int:
	var s := str(get_value("seed")).strip_edges()
	if s.is_empty():
		return -1
	return int(s) if s.is_valid_int() else absi(hash(s))

# ---------------------------------------------------------------- interne

static func _apply(key: String) -> void:
	match key:
		"fullscreen":
			DisplayServer.window_set_mode(
				DisplayServer.WINDOW_MODE_FULLSCREEN if bool(_loaded["fullscreen"])
				else DisplayServer.WINDOW_MODE_WINDOWED)
		"volume":
			Game.set_audio_volume(float(_loaded["volume"]))
		"default_speed":
			Game.set_default_speed(int(_loaded["default_speed"]))
		"show_names":
			Game.show_names = bool(_loaded["show_names"])
		"show_vignette":
			Game.show_vignette = bool(_loaded["show_vignette"])

## Garantit les types (ConfigFile relit des Variant) pour éviter les
## `int(self)` sur des String et garder un save/load déterministe.
static func _coerce(key: String, v):
	match key:
		"fullscreen", "show_names", "show_vignette", "tutorial_done":
			return bool(v)
		"volume":
			return clampf(float(v), 0.0, 100.0)
		"default_speed":
			return clampi(int(roundf(float(v))), 1, 3)
		"seed":
			return str(v)
		"biome":
			return str(v) if Defs.BIOMES.has(str(v)) else DEFAULTS["biome"]
		"scenario":
			return str(v) if Defs.SCENARIOS.has(str(v)) else DEFAULTS["scenario"]
		"storyteller":
			return str(v) if Defs.STORYTELLERS.has(str(v)) else DEFAULTS["storyteller"]
	return v
