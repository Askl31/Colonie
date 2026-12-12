class_name GameSystem
extends RefCounted
## Contrat commun des sous-systèmes extraits de l'autoload Game : `reset()` est
## appelé par Game.new_game() ; `tick()` est facultatif (cadence propre au système).

func reset() -> void:
	pass

func tick() -> void:
	pass
