class_name GameSystem
extends RefCounted
## Contrat commun des sous-systèmes extraits de l'autoload Game : `reset()` est
## appelé par Game.new_game() ; `tick(t)` est facultatif et porte la cadence propre
## du système (t = Game.tick, déjà incrémenté). Game.sim_tick appelle `tick(t)` et
## les éventuelles phases nommées (`tick_xxx(t)`) du système À LEUR PLACE dans la
## séquence d'un tick : l'ordre des appels entre systèmes (et du RNG) est contractuel.
## Un système dont les passes ne sont pas contiguës dans cette séquence expose donc
## plusieurs phases nommées, chacune filtrant sa propre cadence.

func reset() -> void:
	pass

func tick(_t: int) -> void:
	pass
