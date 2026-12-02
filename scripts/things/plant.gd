class_name Plant
extends RefCounted

var id := 0
var def_id := ""
var growth := 0.0  # 0..1
var last_stage := -1

func def() -> Dictionary:
	return Defs.PLANTS[def_id]

func is_mature() -> bool:
	return growth >= 0.95

func yield_scale() -> float:
	return clampf(growth, 0.3, 1.0)
