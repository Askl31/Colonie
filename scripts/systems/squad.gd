class_name SquadSystem
extends GameSystem
## Mobilisation (draft), prisonniers, équipement et prothèses des colons
## (extrait de game.gd).

# ---------------------------------------------------------------- mobilisation (draft)

func toggle_draft(p: Pawn) -> void:
	## Mobilise/démobilise un colon : en draft, le cerveau automatique se
	## suspend et le joueur donne les ordres (clic droit).
	if p == null or p.dead:
		return
	p.drafted = not p.drafted
	if p.drafted:
		_interrupt_for_draft(p)
	elif p.job.get("manual", false):
		p.cancel_job()
	Game.draft_changed.emit()
	Game.stats_changed.emit()

func drafted_pawns() -> Array[Pawn]:
	var out: Array[Pawn] = []
	for p in Game.pawns:
		if not p.dead and p.drafted:
			out.append(p)
	return out

func draft_squad(enable := true) -> void:
	## Mobilise ou démobilise toute la sélection (ou tous les colons si aucune multi-sélection).
	var targets: Array[Pawn] = Game.selected_pawns if Game.selected_pawns.size() > 1 else Game.pawns
	for p: Pawn in targets:
		if p.dead:
			continue
		if p.drafted != enable:
			p.drafted = enable
			if p.drafted:
				_interrupt_for_draft(p)
			elif p.job.get("manual", false):
				p.cancel_job()
	Game.draft_changed.emit()
	Game.stats_changed.emit()

func _interrupt_for_draft(p: Pawn) -> void:
	## À la mobilisation : coupe le job en cours (sommeil, loisir, transport…)
	## pour que le colon soit idle et puisse tirer (_draft_auto_engage). On
	## laisse tranquilles la crise mentale et le repas en cours.
	if p.state == Pawn.ST_BREAK or p.state == Pawn.ST_EAT or not p.break_id.is_empty():
		return
	p.cancel_job()

func draft_squad_order(tile: Vector2i) -> Pawn:
	## Donne un ordre de mobilisation (attaque/soin/déplacement en formation) à
	## l'ensemble de l'escouade sélectionnée. Renvoie le premier pion concerné.
	var squad: Array[Pawn] = []
	for sp: Pawn in Game.selected_pawns:
		if not sp.dead and sp.drafted:
			squad.append(sp)
	if squad.is_empty() and Game.selected is Pawn and not (Game.selected as Pawn).dead and (Game.selected as Pawn).drafted:
		squad.append(Game.selected)
	if squad.is_empty():
		return null
	var primary: Pawn = squad[0]
	var order_target = null
	var order_kind := "move"
	for r in Game.raiders:
		if not r.dead and not r.prisoner and r.tile().distance_to(tile) <= 1:
			order_target = r
			order_kind = "attack"
			break
	if order_target == null:
		for a in Game.animals:
			if not a.dead and a.tile().distance_to(tile) <= 1:
				order_target = a
				order_kind = "attack"
				break
	if order_target == null:
		for o in Game.pawns:
			if o != primary and not o.dead and o.tile().distance_to(tile) <= 1 \
					and o.hp < 99.5 and Game.tick >= o.tended_until:
				order_target = o
				order_kind = "tend"
				break
	if order_target == null and not Game.world.walkable(tile):
		return null
	var offsets := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1),
		Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]
	for i in squad.size():
		var p: Pawn = squad[i]
		var arg = order_target
		if arg == null:
			var dest: Vector2i = tile + offsets[mini(i, offsets.size() - 1)]
			if not Game.world.walkable(dest):
				dest = tile
			arg = dest
		if p.draft_order(order_kind, arg):
			var to_px: Vector2 = (arg.pos if arg is Object else Vector2(arg) + Vector2(0.5, 0.5)) * Defs.TILE
			Game.spawn_tracer(p.pos * Defs.TILE, to_px, Color(0.95, 0.88, 0.35))
	return primary

# ---------------------------------------------------------------- prisonniers

func recruit_prisoner(r: Raider, recruiter: Pawn = null) -> bool:
	## Tente de recruter un prisonnier (nourri + négociation sociale = plus réceptif).
	## Renvoie true s'il rejoint la colonie.
	if r == null or r.dead or not r.prisoner:
		return false
	if Game.tick < r.recruit_until:
		return false
	r.recruit_until = Game.tick + 2 * Defs.TICKS_PER_HOUR  # une tentative toutes les 5 h
	var social_bonus := 0.0
	var neg: Pawn = recruiter
	if neg == null:
		for p: Pawn in Game.pawns:
			if not p.dead:
				var sb := 0.12 if p.has_trait("kind") else (-0.08 if p.has_trait("abrasive") else 0.0)
				if neg == null or sb > social_bonus:
					neg = p
					social_bonus = sb
	elif neg.has_trait("kind"):
		social_bonus = 0.12
	elif neg.has_trait("abrasive"):
		social_bonus = -0.08
	var chance := clampf(0.30 + 0.10 * mini(r.feedings, 3) + (0.15 if r.food > 60.0 else 0.0) + social_bonus, 0.05, 0.95)
	if Game.rng_event.randf() >= chance:
		return false
	# conversion en colon (l'identité visuelle du pillard est conservée)
	var p := Pawn.new()
	p.id = Game.pawn_seq
	Game.pawn_seq += 1
	p.randomize_look(Game.rng_event)
	p.randomize_personality(Game.rng_event)
	p.shirt = r.shirt
	p.skin = r.skin
	p.hair = r.hair
	p.hair_style = r.hair_style
	p.look = PawnArt.civilianize(r.get_look())
	# le prénom suit le genre du dessin conservé du pillard
	p.pname = Game.unique_name(Game.rng_event, p, PawnArt.gender_of(p.look))
	p.pos = r.pos
	p.needs = {"food": maxf(50.0, r.food), "rest": 75.0}
	p.add_thought("recruited", 2.0)
	p.pawn_died.connect(Game._on_pawn_died)
	Game.add_child(p)
	Game.pawns.append(p)
	var was_selected: bool = Game.is_selected(r)
	r.die(false)
	if was_selected:
		Game.select(p)
	Game.log_event("Prisonnier recruté : %s rejoint la colonie !" % p.pname, "info")
	Game.stats_changed.emit()
	Game.draft_changed.emit()
	return true

func execute_prisoner(r: Raider) -> void:
	## Exécute un prisonnier (libère le lit, pèse sur le moral).
	if r == null or r.dead or not r.prisoner:
		return
	r.die(false)
	for p: Pawn in Game.pawns:
		if not p.dead:
			p.add_thought("executed_prisoner", 1.5)
	Game.toast_requested.emit("Un prisonnier a été exécuté.")
	Game.log_event("Un prisonnier a été exécuté.", "death")
	Game.stats_changed.emit()

func sell_prisoner_to_caravan(c: Caravan, r: Raider) -> int:
	## Vend un prisonnier à une caravane contre de l'argent.
	if c == null or not c.is_trading() or r == null or r.dead or not r.prisoner:
		return 0
	var price := maxi(80, roundi(140.0 / Game.factions.price_mult(c.faction)))
	Game.add_silver(price)
	r.die(false)
	for p: Pawn in Game.pawns:
		if not p.dead:
			p.add_thought("sold_prisoner", 1.2)
	Game.toast_requested.emit("Prisonnier vendu à la caravane (+%d argent)." % price)
	Game.log_event("Prisonnier vendu à une caravane (+%d argent)." % price, "trade")
	Game.stats_changed.emit()
	return price

func ransom_prisoner(r: Raider) -> int:
	## Libère un prisonnier contre rançon (+argent et opinion de sa faction).
	if r == null or r.dead or not r.prisoner:
		return 0
	var ransom := 75
	Game.add_silver(ransom)
	if Game.factions != null and Defs.FACTIONS.has(r.faction):
		Game.factions.adjust(r.faction, 8.0)
	release_prisoner(r)
	Game.toast_requested.emit("Prisonnier rançonné (+%d argent)." % ransom)
	Game.log_event("Prisonnier libéré contre rançon (+%d argent)." % ransom, "trade")
	Game.stats_changed.emit()
	return ransom

func release_prisoner(r: Raider) -> void:
	## Libère un prisonnier : il quitte la carte de lui-même.
	if r == null or r.dead or not r.prisoner:
		return
	r.prisoner = false
	r.surrendered = false
	r.bed_tile = Vector2i(-1, -1)
	r.fleeing = true
	r.path = PackedVector2Array()
	r.path_i = 0
	Game.stats_changed.emit()

func install_bionic_on(p: Pawn, part := "") -> String:
	## Consomme une prothèse bionique du stock et l'implante sur le colon.
	if p == null or p.dead or Game.world == null:
		return ""
	if Game.world.total_item(Defs.BIONIC_PART) <= 0:
		return ""
	var installed: String = p.health.install_bionic(part)
	if installed.is_empty():
		return ""
	Game.take_items_global(Defs.BIONIC_PART, 1)
	p.add_thought("installed_bionic", 2.0)
	Game.toast_requested.emit("%s a reçu une prothèse bionique (%s) !" % [
		p.pname.split(" ")[0], PawnHealth.PART_LABEL.get(installed, installed)])
	Game.log_event("Prothèse posée sur %s (%s)." % [p.pname, PawnHealth.PART_LABEL.get(installed, installed)], "info")
	Game.stats_changed.emit()
	return installed

func equip_outfit_from_stock(p: Pawn) -> int:
	## Équipe sur `p` les pièces requises de sa tenue disponibles au sol/stock.
	## Vague 15 : complète ensuite avec l'armure fine (slots libres) et une
	## ceinture utilitaire si le porteur n'en a pas.
	if p == null or p.dead or Game.world == null:
		return 0
	var cfg: Dictionary = Game.outfits.get(p.outfit, Defs.OUTFITS.get(p.outfit, {}))
	var app_to_item := {
		"shirt_cloth": Defs.APPAREL_SHIRT,
		"pants_cloth": Defs.APPAREL_PANTS,
		"cap_leather": Defs.APPAREL_CAP,
		"vest_leather": Defs.APPAREL_VEST,
	}
	var equipped := 0
	for app_id in cfg.get("req", []):
		if p.has_apparel_id(app_id):
			continue
		var item_id: String = app_to_item.get(app_id, "")
		if item_id.is_empty() or Game.world.total_item(item_id) <= 0:
			continue
		if Game.take_items_global(item_id, 1) > 0:
			var ad: Dictionary = Defs.APPAREL[app_id]
			p.apparel[ad.slot] = {"id": app_id, "hp": float(ad.hp)}
			equipped += 1
	# vague 15 : armure fine sur les slots encore libres
	for app_id in ["armor_plate", "armor_helmet", "armor_legs_plate"]:
		var ad2: Dictionary = Defs.APPAREL[app_id]
		if p.apparel.has(ad2.slot) and p.apparel[ad2.slot].get("hp", 0.0) > 0.0:
			continue
		var iid: String = Defs.APPAREL_ITEMS.get(app_id, "")
		if not iid.is_empty() and Game.world.total_item(iid) > 0 and Game.take_items_global(iid, 1) > 0:
			p.apparel[ad2.slot] = {"id": app_id, "hp": float(ad2.hp)}
			equipped += 1
	# vague 15 : ceinture utilitaire si le slot belt est libre
	if p.belt_id().is_empty():
		for app_id in ["shield_belt", "jump_pack", "smokepop_belt"]:
			var iid2: String = Defs.APPAREL_ITEMS.get(app_id, "")
			if not iid2.is_empty() and Game.world.total_item(iid2) > 0 and Game.take_items_global(iid2, 1) > 0:
				var ad3: Dictionary = Defs.APPAREL[app_id]
				p.apparel["belt"] = {"id": app_id, "hp": float(ad3.hp)}
				equipped += 1
				break
	if equipped > 0:
		Game.stats_changed.emit()
	return equipped
