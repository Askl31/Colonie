class_name ResearchSystem
extends RefCounted
## Arbre de recherche : progression au banc de recherche (métier Recherche,
## compétence Intellect). Les nœuds débloquent bâtiments (locked_node),
## recettes (requires) et cultures.

var done: Dictionary[String, bool] = {}    # node_id -> true (débloqué)
var current := ""       # nœud en cours
var progress := 0.0     # points accumulés sur le nœud courant

func is_done(node_id: String) -> bool:
	return done.get(node_id, false)

func can_research(node_id: String) -> bool:
	if not Defs.RESEARCH_TREE.has(node_id) or is_done(node_id):
		return false
	for req in Defs.RESEARCH_TREE[node_id].get("requires", []):
		if not is_done(req):
			return false
	return true

func set_current(node_id: String) -> bool:
	## Sélectionne le projet actif (silencieusement refusé si non débloqué).
	if not can_research(node_id):
		return false
	current = node_id
	progress = 0.0
	Game.stats_changed.emit()
	return true

func add_progress(points: float) -> String:
	## Avance le projet courant ; renvoie l'id du nœud achevé (sinon "").
	if current.is_empty() or not can_research(current):
		current = ""
		return ""
	progress += points
	var node_id := current
	if progress >= float(Defs.RESEARCH_TREE[node_id].cost):
		done[node_id] = true
		current = ""
		progress = 0.0
		Game.log_event("Recherche terminée : %s." % Defs.RESEARCH_TREE[node_id].name, "research")
		Game.stats_changed.emit()
		return node_id
	return ""

func done_count() -> int:
	return done.size()

# ---------------------------------------------------------------- déverrouillages

func building_unlocked(def_id: String) -> bool:
	## Un bâtiment du menu Architecte est-il constructible ?
	var node_id: String = Defs.BUILDINGS.get(def_id, {}).get("locked_node", "")
	return node_id.is_empty() or is_done(node_id)

func recipe_unlocked(recipe_id: String) -> bool:
	var node_id: String = Defs.RECIPES.get(recipe_id, {}).get("requires", "")
	return node_id.is_empty() or is_done(node_id)

func plant_unlocked(plant_id: String) -> bool:
	var node_id: String = Defs.PLANTS.get(plant_id, {}).get("locked_node", "")
	return node_id.is_empty() or is_done(node_id)

func crop_growth_mult() -> float:
	## Multiplicateur de croissance des cultures (fertilisation : +15 %).
	return 1.15 if is_done("fertilization") else 1.0

# ---------------------------------------------------------------- sérialisation

func serialize() -> Dictionary:
	return {"done": done.keys(), "current": current, "progress": progress}

static func deserialize(d: Dictionary) -> ResearchSystem:
	var r := ResearchSystem.new()
	for n in d.get("done", []):
		r.done[n] = true
	r.current = d.get("current", "")
	r.progress = d.get("progress", 0.0)
	return r
