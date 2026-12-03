class_name Plant
extends RefCounted

var id := 0
var growth := 0.0  # 0..1
var last_stage := -1

var def_id := "":
	set(v):
		def_id = v
		_def_cache = {}   # définitions figées dans Defs : résolution une fois

var _def_cache: Dictionary = {}

func def() -> Dictionary:
	## Cache de la définition (lookup Dictionary par StringName à chaque
	## croissance/passe — des milliers d'appels par jour de sim).
	if _def_cache.is_empty():
		_def_cache = Defs.PLANTS[def_id]
	return _def_cache

func is_mature() -> bool:
	return growth >= 0.95

func yield_scale() -> float:
	return clampf(growth, 0.3, 1.0)
