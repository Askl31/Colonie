class_name JobsCombat
extends RefCounted
## Défense (combat, ruches), armes et munitions.
## Module de JobBoard : le code est déplacé tel quel depuis job_board.gd (état propre au
## module conservé ici ; JobBoard garde des méthodes de délégation pour l'API publique).
## Les modules ne référencent jamais JobBoard (pas de cycle RefCounted) : ils reçoivent
## le noyau (JobsCore) et, au besoin, des modules de niveau inférieur.

var world: GWorld
var core: JobsCore
var _equip_scan_cd := -1   # throttle du scan armes/munitions (coût O(items))

func _init(c: JobsCore) -> void:
	core = c
	world = c.world

## ---------------------------------------------------------------- défense

func _defense(pawn: Pawn) -> Dictionary:
	if pawn.hp < 30.0:
		return {}
	var best = null
	var best_d := 1e9
	for r in Game.raiders:
		if r.dead or r.fleeing or r.surrendered or r.prisoner:
			continue
		var d: float = pawn.tile().distance_squared_to(r.tile())
		if d < best_d:
			best_d = d
			best = r
	if best == null:
		for a: Animal in Game.animals:
			if a.dead or (not a.manhunter and not a.is_insect()):
				continue
			var d: float = pawn.tile().distance_squared_to(a.tile())
			if d < best_d:
				best_d = d
				best = a
	if best != null and sqrt(best_d) <= 60.0:
		# pas de réservation exclusive : plusieurs colons peuvent cibler le même ennemi
		return {"kind": "fight", "foe": best, "work_left": 1.0}
	# détruire les ruches d'insectes proches
	for idx in world.bcat("hive"):
		var b: Building = world.buildings.get(idx)
		if b != null and not b.blueprint and b.def().get("hive", false):
			var ht := world.xy(idx)
			if ht.distance_to(pawn.tile()) <= 60.0 and not world.reserved(core._rkey(ht)):
				var stand := core._stand_near(pawn, ht, false)
				if stand != Vector2i(-1, -1) and world.reserve(core._rkey(ht), pawn.id):
					return {"kind": "destroy_hive", "stand": stand, "target": ht, "work_left": 180.0}
	return {}

func _equip_or_ammo(pawn: Pawn) -> Dictionary:
	## S'équiper d'une meilleure arme, ou recharger la poche de munitions.
	## Scan throttlé : cette passe coûteuse ne tourne qu'une fois par 30 ticks.
	if Game.tick < _equip_scan_cd:
		return {}
	_equip_scan_cd = Game.tick + 30
	var weapon_cands: Array = []
	var ammo_cands: Array = []
	for idx in world.items:
		for s: ItemStack in world.items[idx]:
			if s.n <= 0 or s.forbidden:
				continue
			var w_id: String = Defs.ITEMS[s.id].get("weapon", "")
			if not w_id.is_empty() and pawn.weapon_is_better(w_id, s.quality):
				weapon_cands.append(world.xy(idx))
			elif s.id == Defs.AMMO:
				ammo_cands.append(world.xy(idx))
	# meilleure arme d'abord
	for t: Vector2i in core._sorted_candidates(pawn, weapon_cands):
		if world.reserved(core._rkey(t)):
			continue
		var item_id := ""
		var quality := -1
		for s: ItemStack in world.items_at(t):
			var w_id: String = Defs.ITEMS[s.id].get("weapon", "")
			if s.n > 0 and not s.forbidden and not w_id.is_empty() and pawn.weapon_is_better(w_id, s.quality):
				item_id = s.id
				quality = s.quality
				break
		if item_id.is_empty():
			continue
		if not world.reserve(core._rkey(t), pawn.id):
			continue
		return {"kind": "equip", "stand": t, "target": t,
			"item_id": item_id, "quality": quality, "work_left": 1.0}
	# munitions : arme à feu équipée et poche clairsemée
	var ammo_id: String = pawn.weapon_def().get("ammo", "")
	if ammo_id.is_empty() or pawn.ammo_pouch >= 10:
		return {}
	for t: Vector2i in core._sorted_candidates(pawn, ammo_cands):
		if world.reserved(core._rkey(t)):
			continue
		if not world.reserve(core._rkey(t), pawn.id):
			continue
		return {"kind": "fetch_ammo", "stand": t, "target": t,
			"take": 20, "work_left": 1.0}
	return {}
