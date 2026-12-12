class_name PawnGear
extends RefCounted
## Vêtements, ceintures utilitaires, armes équipées, munitions.
## Module de Pawn : le code est déplacé tel quel depuis pawn.gd ; l'état reste sur le colon
## (référence `p`), qui garde des méthodes de délégation pour l'API publique.

var p: Pawn


func _init(pawn: Pawn) -> void:
	p = pawn


func _wear(apparel_id: String) -> void:
	## Enfile un vêtement (slot unique, l'ancien est remplacé).
	var d: Dictionary = Defs.APPAREL[apparel_id]
	p.apparel[d.slot] = {"id": apparel_id, "hp": d.hp}

func drop_apparel(slot: String) -> void:
	## Vague 15 : retire la pièce portée sur `slot` et la dépose au sol si
	## elle tient encore (usure < 75 %), sinon elle est mise au rebut.
	var a: Dictionary = p.apparel.get(slot, {})
	if a.is_empty() or a.get("hp", 0.0) <= 0.0:
		return
	var app_id: String = a.get("id", "")
	var item_id: String = Defs.APPAREL_ITEMS.get(app_id, "")
	p.apparel.erase(slot)
	if not item_id.is_empty():
		var ad: Dictionary = Defs.APPAREL.get(app_id, {})
		if float(a.get("hp", 0.0)) > float(ad.get("hp", 60.0)) * 0.25:
			Game.world.add_item(p.tile(), item_id, 1, -1)
	Game.stats_changed.emit()

func apparel_armor(slot: String, canon := "sharp") -> float:
	## Part des dégâts absorbée par le vêtement du slot pour un type de
	## dégât canonisé (vague 15) ; les pièces anciennes n'ont qu'une valeur
	## "armor" générique (fallback).
	var a: Dictionary = p.apparel.get(slot, {})
	if a.is_empty() or a.get("hp", 0.0) <= 0.0:
		return 0.0
	var ad: Dictionary = Defs.APPAREL.get(a.get("id", ""), {})
	return float(ad.get("armor_" + canon, ad.get("armor", 0.0)))

# ================================================================ ceintures utilitaires (vague 15)

func belt_id() -> String:
	## Id de la ceinture portée ("" si aucune/usée).
	var belt: Dictionary = p.apparel.get("belt", {})
	return belt.get("id", "") if belt.get("hp", 0.0) > 0.0 else ""

func _belt_absorb(dmg: float) -> float:
	## Ceinture bouclier : amortit un coup (80 %), puis recharge pendant
	## shield_cd ticks. La ceinture s'use à chaque absorption et casse à 0.
	if dmg <= 0.0 or belt_id() != "shield_belt":
		return dmg
	var belt: Dictionary = p.apparel.belt
	if Game.tick < int(belt.get("cd_until", 0)):
		return dmg
	var ad: Dictionary = Defs.APPAREL.get("shield_belt", {})
	dmg *= (1.0 - float(ad.get("shield", 0.8)))
	belt.cd_until = Game.tick + int(ad.get("shield_cd", 1200))
	belt.hp = maxf(0.0, float(belt.get("hp", 0.0)) - dmg * 1.5)
	if belt.hp <= 0.0:
		p.apparel.erase("belt")
	Game.spawn_float_text(p.pos * Defs.TILE + Vector2(0, -30), "bouclier",
		Color(0.4, 0.85, 0.95))
	return dmg

func _belt_emergency(by) -> void:
	## Jump pack : bond automatique à l'opposé de l'agresseur sous 35 % de
	## vie. Smokepop : nuage de fumée autour du porteur sous 40 % (la fumée
	## limite la vision des tireurs, cf vague 13). Usure à chaque usage.
	if p.dead:
		return
	var belt: Dictionary = p.apparel.get("belt", {})
	if belt.is_empty() or belt.get("hp", 0.0) <= 0.0:
		return
	var bid: String = belt.get("id", "")
	if bid == "jump_pack" and p.hp < 35.0 and Game.tick >= int(belt.get("cd_until", 0)):
		var ad: Dictionary = Defs.APPAREL.get("jump_pack", {})
		var dir := Vector2(1.0, 0.0)
		if by != null and is_instance_valid(by) and "pos" in by:
			dir = p.pos - by.pos
			if dir.length() < 0.01:
				dir = Vector2(1.0, 0.0)
			dir = dir.normalized()
		var dist: float = float(ad.get("jump_dist", 8.0))
		var dest := p.tile() + Vector2i(roundi(dir.x * dist), roundi(dir.y * dist))
		# cherche une tuile atterrissable autour du point de chute
		var landed := false
		for radius_a in [0, 1, 2, 3, 4]:
			var radius: int = radius_a
			for d: Vector2i in Combat.DIRS4:
				var cand := dest + d * radius
				if Game.world.walkable(cand) and Game.world.building_at(cand) == null:
					p.pos = Vector2(cand.x + 0.5, cand.y + 0.5)
					p.position = p.pos * Defs.TILE
					p.path = PackedVector2Array()
					p.path_i = 0
					landed = true
					break
			if landed:
				break
		if landed:
			p.cancel_job()  # le job (et ses réservations) n'a plus de sens après le bond
			belt.cd_until = Game.tick + int(ad.get("jump_cd", 3600))
			belt.hp = maxf(0.0, float(belt.get("hp", 0.0)) - 15.0)
			if belt.hp <= 0.0:
				p.apparel.erase("belt")
			Game.spawn_float_text(p.pos * Defs.TILE + Vector2(0, -30), "bond !",
				Color(0.95, 0.75, 0.45))
	elif bid == "smokepop_belt" and p.hp < 40.0 and Game.tick >= int(belt.get("cd_until", 0)):
		var ad2: Dictionary = Defs.APPAREL.get("smokepop_belt", {})
		belt.cd_until = Game.tick + int(ad2.get("smoke_cd", 6000))
		DefenseSystem.add_smoke(p.tile(), 3.0, DefenseSystem.SMOKE_TICKS)
		belt.hp = maxf(0.0, float(belt.get("hp", 0.0)) - 20.0)
		if belt.hp <= 0.0:
			p.apparel.erase("belt")
		Game.spawn_float_text(p.pos * Defs.TILE + Vector2(0, -30), "fumée !",
			Color(0.6, 0.65, 0.7))

# ================================================================ ARMES & DRAFT

func weapon_def() -> Dictionary:
	return Defs.WEAPONS.get(p.weapon, {})

func has_ranged_weapon() -> bool:
	return not p.weapon.is_empty()

func weapon_name() -> String:
	if p.weapon.is_empty():
		return "Poings"
	var w := weapon_def()
	var txt: String = w.get("name", "?")
	if p.weapon_quality >= 0:
		txt += " (%s)" % Defs.quality_name(p.weapon_quality)
	return txt

func equip_weapon(def_id: String, quality := -1) -> void:
	p.weapon = def_id
	p.weapon_quality = quality

func unequip_weapon() -> void:
	## Dépose l'arme équipée au sol (pile d'objet d'arme).
	if p.weapon.is_empty():
		return
	var item_id: String = weapon_def().get("item", "")
	if not item_id.is_empty():
		Game.world.add_item(p.tile(), item_id, 1, p.weapon_quality)
	p.weapon = ""
	p.weapon_quality = -1

func weapon_is_better(def_id: String, quality: int) -> bool:
	## L'arme au sol (def_id, quality) vaut-elle un échange ?
	if p.weapon.is_empty():
		return true
	var cur_tier: int = weapon_def().get("tier", 0)
	var new_tier: int = Defs.WEAPONS[def_id].get("tier", 0)
	if new_tier != cur_tier:
		return new_tier > cur_tier
	return quality > p.weapon_quality

# ---------------------------------------------------------------- armes & munitions

func _equip_arrive() -> void:
	## Ramasse l'arme désignée et l'équipe (dépose l'ancienne au sol).
	var t: Vector2i = p.job.get("target", p.tile())
	var item_id: String = p.job.get("item_id", "")
	var stack: ItemStack = null
	for s in Game.world.items_at(t):
		if s.id == item_id and s.n > 0:
			stack = s
			break
	if stack == null:
		p.cancel_job()
		return
	var w_id: String = Defs.ITEMS[item_id].get("weapon", "")
	if w_id.is_empty() or not weapon_is_better(w_id, stack.quality):
		p.cancel_job()
		return
	# déposer l'arme actuelle puis prendre la nouvelle
	Game.world.take_items(t, item_id, 1)
	if not p.weapon.is_empty():
		unequip_weapon()
	equip_weapon(w_id, stack.quality)
	# ramasser au passage des munitions sur cette pile (armes à feu)
	var ammo_id: String = Defs.WEAPONS[w_id].get("ammo", "")
	if not ammo_id.is_empty():
		for s in Game.world.items_at(t):
			if s.id == ammo_id and s.n > 0:
				var got: int = Game.world.take_items(t, ammo_id, mini(20, s.n))
				p.ammo_pouch += got
				break
	Game.world.mark_dirty(t)
	Game.stats_changed.emit()
	p._m_identity.gain_xp("hauling", 15.0)
	p._m_work.finish_job()

func _fetch_ammo_arrive() -> void:
	## Complète la poche de munitions depuis une pile.
	var t: Vector2i = p.job.get("target", p.tile())
	var want: int = p.job.get("take", 15)
	var got: int = Game.world.take_items(t, Defs.AMMO, want)
	if got <= 0:
		p.cancel_job()
		return
	p.ammo_pouch += got
	Game.world.mark_dirty(t)
	p._m_identity.gain_xp("hauling", 10.0)
	p._m_work.finish_job()
