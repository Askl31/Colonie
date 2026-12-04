extends Node
## Test de la vague 15 (domaine 1) : armure fine — types de dégâts
## (sharp/blunt/heat + canonisation des alias), pénétration d'armure (AP),
## usure, ceintures utilitaires (bouclier, jump pack, smokepop), équipement
## automatique, dépose, recettes et déverrouillage par recherche.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func spawn_pawn() -> Pawn:
	var p := Pawn.new()
	p.id = 9000 + Game.pawns.size()
	p.pname = "Cobaye Armure"
	p.pos = Vector2(Game.world.cam_start.x + 0.5, Game.world.cam_start.y + 0.5)
	Game.add_child(p)
	return p

func hp_after_hit(p: Pawn, dmg: float, part: String, dt: String, ap := 0.0) -> float:
	## Applique un coup contrôlé et renvoie les PV perdus (affiché).
	var hp0 := p.hp
	p.take_damage(dmg, null, part, dt, ap)
	return hp0 - p.hp

func _ready() -> void:
	Game.new_game(515)
	var w := Game.world
	var start := w.cam_start

	# --- 1. Canonisation : cut/bullet → sharp, explosion → blunt, wound/burn
	var p0 := spawn_pawn()
	p0.take_damage(10.0, null, "arm_l", "cut")
	p0.take_damage(10.0, null, "arm_r", "sharp")
	var cut_wound := false
	var sharp_wound := false
	for h in p0.health.hediffs:
		if h.id == "wound" and h.part == "arm_l":
			cut_wound = true
		if h.id == "wound" and h.part == "arm_r":
			sharp_wound = true
	check(cut_wound and sharp_wound, "cut et sharp créent tous deux une blessure (alias)")
	p0.take_damage(10.0, null, "leg_l", "explosion")
	var blunt_wound := false
	for h in p0.health.hediffs:
		if h.id == "wound" and h.part == "leg_l":
			blunt_wound = true
	check(blunt_wound, "explosion → blunt contondant, blessure créée")
	p0.take_damage(8.0, null, "leg_r", "heat")
	var burn_hediff := false
	for h in p0.health.hediffs:
		if h.id == "burn" and h.part == "leg_r":
			burn_hediff = true
	check(burn_hediff, "heat crée une brûlure (hediff burn)")

	# --- 2. Armure fine : plastron absorbe selon le type de dégât
	var naked := spawn_pawn()
	var plated := spawn_pawn()
	plated._wear("armor_plate")
	var loss_n := hp_after_hit(naked, 20.0, "torso", "sharp")
	var loss_p := hp_after_hit(plated, 20.0, "torso", "sharp")
	check(loss_p < loss_n * 0.75,
		"plastron absorbe le tranchant (%.1f vs %.1f)" % [loss_p, loss_n])
	# le contondant est encore mieux absorbé (armor_blunt 0.45 > armor_sharp 0.35)
	var plated2 := spawn_pawn()
	plated2._wear("armor_plate")
	var loss_blunt := hp_after_hit(plated2, 20.0, "torso", "blunt")
	check(loss_blunt < loss_p,
		"plastron absorbe mieux le contondant que le tranchant (%.1f vs %.1f)" % [loss_blunt, loss_p])
	# un coup ailleurs (jambes nues) n'est pas protégé par le plastron :
	# la perte est celle d'un colon nu (jambe détruite ≈ 8.5 hp affichés)
	var leg_loss := hp_after_hit(plated, 20.0, "leg_r", "sharp")
	var naked_leg := spawn_pawn()
	var leg_loss_n := hp_after_hit(naked_leg, 20.0, "leg_r", "sharp")
	check(absf(leg_loss - leg_loss_n) < 0.5,
		"le plastron ne protège pas les jambes (%.1f vs %.1f)" % [leg_loss, leg_loss_n])

	# --- 3. Pénétration d'armure : l'AP du fusil réduit l'efficacité
	var plated3 := spawn_pawn()
	plated3._wear("armor_plate")
	var loss_ap := hp_after_hit(plated3, 20.0, "torso", "sharp", 0.45)
	check(loss_ap > loss_p,
		"l'AP ignore une part de l'armure (%.1f avec AP vs %.1f sans)" % [loss_ap, loss_p])
	check(loss_ap < 20.0, "l'armure réduit quand même un coup perforant (%.1f)" % loss_ap)

	# --- 4. Usure : l'armure s'abîme puis casse
	var frail := spawn_pawn()
	frail._wear("armor_plate")
	frail.apparel.torso.hp = 5.0   # presque usée
	frail.take_damage(30.0, null, "torso", "blunt")
	check(not frail.apparel.has("torso"), "armure détruite à 0 PV d'usure")

	# --- 5. Ceinture bouclier : premier coup amorti, cooldown, usure
	var shielded := spawn_pawn()
	shielded._wear("shield_belt")
	var loss_shield := hp_after_hit(shielded, 20.0, "torso", "sharp")
	check(loss_shield < 6.0, "ceinture bouclier amortit le coup (%.1f au lieu de 20)" % loss_shield)
	var loss_second := hp_after_hit(shielded, 20.0, "torso", "sharp")
	check(absf(loss_second - 20.0) < 4.0, "la ceinture recharge (pas d'absorption)")
	Game.tick += 1200   # fin du cooldown
	var loss_third := hp_after_hit(shielded, 20.0, "torso", "sharp")
	check(loss_third < 6.0, "après recharge la ceinture réabsorbe (%.1f)" % loss_third)
	# usure : elle casse à force d'absorber (on l'amorce quasi usée)
	shielded.apparel.belt.hp = 8.0
	var wears := 0
	while shielded.apparel.has("belt") and wears < 20:
		Game.tick += 1200
		shielded.take_damage(10.0, null, "torso", "sharp")
		wears += 1
	check(not shielded.apparel.has("belt"), "ceinture bouclier usée jusqu'à la casse (%d coups)" % wears)

	# --- 6. Jump pack : bond automatique sous 35 % de vie
	var jumper := spawn_pawn()
	jumper._wear("jump_pack")
	jumper.pos = Vector2(start.x + 10.5, start.y + 10.5)
	jumper.position = jumper.pos * Defs.TILE
	var pos_before := jumper.tile()
	jumper.health.set_total_hp(34.0)
	jumper.take_damage(2.0, null, "torso", "sharp")   # passe sous 35 %, vivant
	check(not jumper.dead, "le porteur du jump pack survit au coup")
	check(jumper.tile() != pos_before,
		"jump pack : le colon bond à l'opposé du coup (%s → %s)" % [pos_before, jumper.tile()])
	check(int(jumper.apparel.belt.get("cd_until", 0)) > 0, "cooldown du jump pack armé")

	# --- 7. Smokepop : nuage de fumée déployé sous 40 % de vie
	var smoker := spawn_pawn()
	smoker._wear("smokepop_belt")
	smoker.pos = Vector2(start.x - 8.5, start.y - 8.5)
	smoker.health.set_total_hp(39.0)
	var n_smoke := Game.smoke_zones.size()
	smoker.take_damage(2.0, null, "torso", "sharp")   # passe sous 40 %, vivant
	check(not smoker.dead, "le porteur de la smokepop survit au coup")
	check(Game.smoke_zones.size() > n_smoke, "smokepop déploie un nuage de fumée")
	check(DefenseSystem.smoke_at(smoker.tile()), "le porteur est dans la fumée")

	# --- 8. Équipement automatique : armure + ceinture depuis le stock
	var fresh := spawn_pawn()
	fresh.apparel.erase("torso")   # slot libre pour le plastron
	w.add_item(start + Vector2i(2, 0), "item_armor_plate", 1)
	w.add_item(start + Vector2i(2, 1), "item_shield_belt", 1)
	var equipped := Game.equip_outfit_from_stock(fresh)
	check(fresh.has_apparel_id("armor_plate"), "plastron équipé depuis le stock")
	check(fresh.belt_id() == "shield_belt", "ceinture bouclier équipée depuis le stock")
	check(equipped >= 2, "l'équipement auto compte les pièces (≥ 2)")

	# --- 9. Dépose : retirer une pièce la remet au sol
	var drop_tile := fresh.tile() + Vector2i(0, 1)
	fresh.pos = Vector2(drop_tile.x + 0.5, drop_tile.y + 0.5)
	var before := w.total_item("item_armor_plate")
	fresh.drop_apparel("torso")
	check(w.total_item("item_armor_plate") > before, "le retrait dépose l'armure au sol")
	check(not fresh.apparel.has("torso"), "le slot torse est libéré")

	# --- 10. Recettes verrouillées puis déverrouillées par la recherche
	var rdef: Dictionary = Defs.RECIPES["craft_armor_plate"]
	check(rdef.requires == "plate_armor", "recette plastron gated par plate_armor")
	check(rdef.bench == Defs.B_TABLE, "recette plastron au poste table")
	check(Defs.RESEARCH_TREE.has("plate_armor") and Defs.RESEARCH_TREE.has("utility_belts"),
		"nœuds plate_armor et utility_belts dans l'arbre")
	check(Defs.RESEARCH_TREE.plate_armor.requires == ["advanced_gunsmithing"],
		"plate_armor suit advanced_gunsmithing")
	# les armes portent leur type et leur AP
	check(Defs.WEAPONS[Defs.W_RIFLE].dmg_type == "sharp" and Defs.WEAPONS[Defs.W_RIFLE].ap == 0.35,
		"le fusil est tranchant et perforant (AP 0.35)")
	check(Defs.WEAPONS[Defs.W_GRENADE_LAUNCHER].dmg_type == "blunt",
		"le lance-grenades est contondant")

	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC"))
	get_tree().quit(1 if failures > 0 else 0)
