class_name FactionSystem
extends RefCounted
## Relations diplomatiques : goodwill par faction, cadeaux, renforts alliés.
## Les prix des caravanes varient avec le goodwill de leur faction.

const GIFT_SILVER := 50      # coût d'un cadeau diplomatique
const GIFT_GOODWILL := 10.0  # gain de goodwill par cadeau
const ALLY_SILVER := 200     # coût de l'appel de renforts
const ALLY_GOODWILL := 20.0  # goodwill demandé chez les colporteurs

var goodwill: Dictionary[String, float] = {}   # faction_id -> float (-100..100)

func _init() -> void:
	for fid in Defs.FACTIONS:
		goodwill[fid] = Defs.FACTIONS[fid].start_goodwill

func get_goodwill(fid: String) -> float:
	return goodwill.get(fid, 0.0)

func adjust(fid: String, delta: float) -> void:
	if not goodwill.has(fid):
		return
	goodwill[fid] = clampf(goodwill[fid] + delta, -100.0, 100.0)
	Game.stats_changed.emit()

func price_mult(fid: String) -> float:
	## Multiplicateur des prix avec une faction : un bon goodwill baisse
	## les prix d'achat (mult < 1) et améliore les ventes (prix / mult).
	var base := 1.0 - (get_goodwill(fid) - 30.0) * 0.0015
	if Game.research != null and Game.research.is_done("trade_negotiation"):
		base *= 0.92   # négociation : 8 % de mieux sur les achats
	return clampf(base, 0.6, 1.4)

func is_hostile(fid: String) -> bool:
	return Defs.FACTIONS.get(fid, {}).get("hostile", false) or get_goodwill(fid) <= -60.0

func hostile_factions() -> Array[String]:
	var out: Array[String] = []
	for fid in goodwill:
		if is_hostile(fid):
			out.append(fid)
	return out

# ---------------------------------------------------------------- actions

func send_gift(fid: String) -> bool:
	## Un cadeau coûte de l'argent et améliore les relations.
	if is_hostile(fid) or not goodwill.has(fid):
		return false
	if Game.take_silver(GIFT_SILVER) < GIFT_SILVER:
		return false
	adjust(fid, GIFT_GOODWILL)
	return true

func request_reinforcements() -> bool:
	## Les colporteurs envoient deux combattants alliés pour quelques jours.
	if get_goodwill("merchants") < ALLY_GOODWILL:
		return false
	if Game.take_silver(ALLY_SILVER) < ALLY_SILVER:
		return false
	Game.spawn_allies(2)
	adjust("merchants", -5.0)
	return true

func on_raid_defeated() -> void:
	## Chaque raid repoussé réchauffe légèrement toutes les factions non hostiles.
	for fid in goodwill:
		if not is_hostile(fid):
			adjust(fid, 1.5)

# ---------------------------------------------------------------- sérialisation

func serialize() -> Dictionary:
	return goodwill.duplicate()

static func deserialize(d: Dictionary) -> FactionSystem:
	var f := FactionSystem.new()
	for fid in d:
		if f.goodwill.has(fid):
			f.goodwill[fid] = d[fid]
	return f
