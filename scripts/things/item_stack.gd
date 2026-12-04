class_name ItemStack
extends RefCounted
## Pile d'objets identiques au sol : id, quantité, qualité, péremption.
## La qualité (-1 = non qualifiable, sinon 0..5 Médiocre→Légendaire) sépare
## les piles : deux piles de même id mais de qualités différentes ne fusionnent pas.
## rot : ticks restants avant pourrissement (-1 = non périssable / non initialisé).

const ROT_STEP := 60  # cadence d'appel de tick_rot (toutes les 60 ticks de sim)

var id := ""
var n := 0
var quality := -1
var rot := -1
var forbidden := false   # vague 15 : interdite aux colons (allow/forbid)

func def() -> Dictionary:
	return Defs.ITEMS.get(id, {})

func is_perishable() -> bool:
	return def().get("rot_days", 0) > 0 and rot >= 0

## Nombre initial de ticks de fraîcheur pour un objet périssable (-1 sinon).
static func fresh_rot(item_id: String) -> int:
	var days: int = Defs.ITEMS.get(item_id, {}).get("rot_days", 0)
	return days * Defs.TICKS_PER_DAY if days > 0 else -1

## Fait vieillir la pile de `step` ticks. Renvoie true si elle vient de pourrir.
func tick_rot(step := ROT_STEP) -> bool:
	if not is_perishable():
		return false
	rot -= step
	return rot <= 0

func serialize() -> Array:
	return [id, n, quality, rot, forbidden]

static func deserialize(a: Array) -> ItemStack:
	var s := ItemStack.new()
	s.id = a[0]
	s.n = a[1]
	s.quality = a[2]
	s.rot = a[3]
	# v18 : flag interdit (absent des saves antérieures → autorisé)
	if a.size() >= 5:
		s.forbidden = bool(a[4])
	return s
