class_name SelectionModel
extends GameSystem
## Modèle de sélection (objet sélectionné + escouade multi-sélection).

var selected = null
var selected_pawns: Array[Pawn] = []   # vague 10 : sélection multiple en draft

func reset() -> void:
	selected = null
	selected_pawns.clear()

func select(obj) -> void:
	selected = obj
	selected_pawns.clear()
	if obj is Pawn and not obj.dead:
		selected_pawns.append(obj)
	Game.selection_changed.emit()

func select_add(p: Pawn) -> void:
	## Sélection multiple (Shift+Clic) pour commander une escouade en draft.
	if p == null or p.dead:
		return
	if selected_pawns.has(p):
		selected_pawns.erase(p)
	else:
		selected_pawns.append(p)
	selected = selected_pawns[0] if not selected_pawns.is_empty() else null
	Game.selection_changed.emit()

func deselect() -> void:
	selected = null
	selected_pawns.clear()
	Game.selection_changed.emit()

func is_selected(obj) -> bool:
	## Comparaison sûre avec `selected` : quand le joueur a cliqué sur une
	## tuile, `selected` est un Vector2i et « Vector2i == Object » plante
	## en GDScript (erreur runtime). `null` reste comparable à tout.
	return selected is Object and selected == obj
