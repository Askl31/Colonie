class_name JobsCore
extends RefCounted
## Aides communes de recherche de tâches : clés de réservation, zones, poste de travail, tri par distance, désignations.
## Module de JobBoard : le code est déplacé tel quel depuis job_board.gd (état propre au
## module conservé ici ; JobBoard garde des méthodes de délégation pour l'API publique).
## Les modules ne référencent jamais JobBoard (pas de cycle RefCounted) : ils reçoivent
## le noyau (JobsCore) et, au besoin, des modules de niveau inférieur.

var world: GWorld

func _init(w: GWorld) -> void:
	world = w

func _rkey(t: Vector2i) -> String:
	return "t%d" % world.idx_of(t)

## Restrictions (vague 6) : un colon à zones autorisées ne travaille que
## dedans. Renvoie false si la tuile lui est interdite.
func _zone_ok(pawn: Pawn, t: Vector2i) -> bool:
	return pawn.zone_allows(t)

func _stand_near(pawn: Pawn, t: Vector2i, allow_self := true) -> Vector2i:
	## Tuile où se poster pour travailler sur t : t si franchissable, sinon le
	## voisin franchissable le plus proche du pion. Vector2i(-1,-1) si aucun.
	## Pour un plan de construction, allow_self = false : le bâtiment terminé
	## rendrait la tuile infranchissable (bâtisseur emmuré).
	if allow_self and world.walkable(t):
		return t
	var best := Vector2i(-1, -1)
	var best_d := -1.0
	for d: Vector2i in GWorld.DIRS8:
		var n: Vector2i = t + d
		if world.walkable(n):
			var dd: float = n.distance_squared_to(pawn.tile())
			if best_d < 0.0 or dd < best_d:
				best_d = dd
				best = n
	return best

func _block_candidate(t: Vector2i) -> void:
	## Cible momentanément sans poste de travail accessible : bloquée pour tous.
	var key := _rkey(t)
	if not (world.reservations.get(key) is int and world.reservations.get(key) > 0):
		world.reservations[key] = -(Game.tick + 1800)

## Candidats triés par distance : [Vector2i, ...]

func _sorted_candidates(pawn: Pawn, tiles: Array) -> Array:
	var with_d := []
	for t: Vector2i in tiles:
		with_d.append({"t": t, "d": t.distance_squared_to(pawn.tile())})
	with_d.sort_custom(func(a, b): return a.d < b.d)
	var out := []
	for e in with_d:
		out.append(e.t)
	return out

func _desig_tiles(type: String) -> Array:
	var out := []
	for idx in world.designations.get(type, {}):
		out.append(world.xy(idx))
	return out
