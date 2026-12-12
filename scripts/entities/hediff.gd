class_name Hediff
extends RefCounted
## Modification de santé portée par une partie du corps : blessure, maladie,
## cicatrice, prothèse… (définitions dans Defs.HEDIFFS).

var _def_cache: Dictionary = {}
var _def_ok := false
var id := "":         # clé Defs.HEDIFFS
	set(v):
		id = v
		_def_ok = false
var part := ""        # clé PawnHealth (head, torso, arm_l…)
var severity := 0.0   # gravité (0 = disparu)
var ticks_left := -1  # durée restante (-1 = permanent)

func def() -> Dictionary:
	## Définition mise en cache (appelée à chaque tick par la santé).
	if not _def_ok:
		_def_cache = Defs.HEDIFFS.get(id, {})
		_def_ok = true
	return _def_cache

func name() -> String:
	return def().get("name", id)

func serialize() -> Array:
	return [id, part, severity, ticks_left]

static func deserialize(a: Array) -> Hediff:
	var h := Hediff.new()
	h.id = a[0]
	h.part = a[1]
	h.severity = a[2]
	h.ticks_left = a[3]
	return h
