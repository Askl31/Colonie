class_name Room
extends RefCounted
## Salle fermée (vague 11) : composante connexe de tuiles intérieures bornée par
## des murs et des portes (les portes séparent les salles, comme dans RimWorld).
## Porte un rôle assigné par le joueur et des statistiques (taille, propreté,
## richesse, beauté, impressivité) recalculées à la demande avec un cache.

var id := 0
var anchor := 0            # plus petit index de tuile : clé stable du rôle
var tiles: Array[int] = []   # indices plats des tuiles de la salle
var role := "none"

var _cache_tick := -1000000
var _size := 0
var _cleanliness := 1.0
var _wealth := 0.0
var _beauty := 0.0
var _beds := 0
var _cooks := 0

func size_tiles() -> int:
	return _size

func beds() -> int:
	return _beds

func cooks() -> int:
	return _cooks

func cleanliness() -> float:
	return _cleanliness

func wealth() -> float:
	return _wealth

func beauty() -> float:
	return _beauty

func impressiveness() -> float:
	## Indice synthétique (0..~100) : beauté, propreté, taille et richesse.
	return _beauty * 3.0 + _cleanliness * 20.0 \
			+ minf(20.0, float(_size) * 0.5) + minf(20.0, _wealth / 200.0)

func role_name() -> String:
	return Defs.ROOM_ROLES.get(role, Defs.ROOM_ROLES["none"]).name

func refresh(w: GWorld) -> void:
	## Recalcule les statistiques sur l'ensemble des tuiles de la salle.
	_size = tiles.size()
	var clean_sum := 0.0
	var beauty_sum := 0.0
	var wealth_sum := 0.0
	_beds = 0
	_cooks = 0
	for idx in tiles:
		var v := w.xy(idx)
		var cell_clean := 1.0
		var cell_beauty := 0.0
		var fl: int = w.floor_at(v)
		if fl >= 0:
			cell_clean = float(Defs.FLOORS[fl].cleanliness)
			cell_beauty += float(Defs.FLOORS[fl].beauty)
		var f: Dictionary = w.filth.get(idx, {})
		if not f.is_empty():
			cell_clean -= float(Defs.FILTH_TYPES.get(f.type, {}).get("malus", 0.15))
		var b: Building = w.buildings.get(idx)
		if b != null and not b.blueprint:
			cell_beauty += b.beauty_score()
			if b.def().get("bed", false):
				_beds += 1
			if b.def().get("cook", false):
				_cooks += 1
			for item_id in b.def().get("cost", {}):
				wealth_sum += float(b.def().cost[item_id]) \
						* float(Defs.ITEMS.get(item_id, {}).get("value", 1.0))
		for s in w.items_at(v):
			wealth_sum += float(s.n) * float(Defs.ITEMS.get(s.id, {}).get("value", 1.0))
		clean_sum += clampf(cell_clean, 0.0, 1.0)
		beauty_sum += cell_beauty
	_cleanliness = clean_sum / maxf(1.0, float(_size))
	_beauty = beauty_sum / maxf(1.0, float(_size))
	_wealth = wealth_sum
