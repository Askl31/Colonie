extends Node
## Test de la mobilisation (draft) : ordres manuels respectés, cerveau
## automatique suspendu, besoins vitaux prioritaires, reprise après démobilisation.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(4242)
	var w := Game.world
	var start := w.cam_start
	var pawn: Pawn = Game.pawns[0]
	pawn.cancel_job()

	# --- 1. mobilisation
	check(not pawn.drafted, "colon non mobilisé par défaut")
	Game.toggle_draft(pawn)
	check(pawn.drafted, "R mobilise le colon")
	check(Game.drafted_pawns().size() == 1, "barre de draft : 1 colon mobilisé")

	# --- 2. ordre de déplacement : exécuté jusqu'au bout
	var dest := Vector2i(-1, -1)
	for dy in range(8, 14):
		for dx in range(8, 14):
			var v := start + Vector2i(dx, dy)
			if w.walkable(v) and not PathFinder.find_path(w, pawn.tile(), v).is_empty():
				dest = v
				break
		if dest != Vector2i(-1, -1):
			break
	check(dest != Vector2i(-1, -1), "destination accessible trouvée")
	check(pawn.draft_order("move", dest), "ordre de déplacement accepté")
	check(pawn.job.get("kind", "") == "draft_move" and pawn.job.get("manual", false),
		"job manuel draft_move en cours")
	# en transit : le cerveau ne doit rien subtiliser
	Game.sim_tick_for(60)
	check(pawn.job.get("kind", "") == "draft_move", "l'ordre tient pendant le trajet")
	Game.sim_tick_for(4000)
	check(pawn.tile().distance_to(dest) <= 1,
		"le colon a rejoint la destination (dist %d)" % pawn.tile().distance_to(dest))

	# --- 3. cerveau suspendu : aucun travail automatique pendant le draft
	Game.sim_tick_for(1500)
	check(pawn.job.is_empty() and pawn.last_think == "drafted",
		"mobilisé : aucun travail auto (pense='%s')" % pawn.last_think)

	# --- 4. besoins vitaux : la faim interrompt même la mobilisation
	pawn.needs.food = 4.0
	Game.sim_tick_for(4000)
	check(pawn.needs.food > 50.0,
		"affamé : le colon mobilisé va manger quand même (faim %.0f)" % pawn.needs.food)
	check(pawn.job.is_empty() or pawn.job.get("kind", "") != "draft_move",
		"l'ordre de marche a été abandonné pour manger")

	# --- 5. ordre d'attaque : le colon engage l'ennemi désigné
	var foe_v := start + Vector2i(5, 5)
	var raider := Raider.new()
	raider.id = Game.raider_seq
	Game.raider_seq += 1
	raider.spawn_edge = foe_v
	raider.died.connect(Game._on_raider_died)
	Game.add_child(raider)
	raider.pos = Vector2(foe_v.x + 0.5, foe_v.y + 0.5)
	Game.raiders.append(raider)
	check(pawn.draft_order("attack", raider), "ordre d'attaque accepté")
	check(pawn.job.get("kind", "") == "fight", "job de combat manuel en cours")
	var fight_seen := true
	var foe_hurt := false
	for i in 120:
		Game.sim_tick_for(25)
		if pawn.job.get("kind", "") == "fight":
			fight_seen = true
		if raider.hp < 50.0 or raider.dead:
			foe_hurt = true
		if raider.dead:
			break
	check(fight_seen, "le colon mobilisé attaque la cible désignée")
	check(foe_hurt, "la cible désignée a été blessée")
	if not raider.dead:
		raider.die()

	# --- 6. démobilisation : le cerveau reprend la main
	Game.toggle_draft(pawn)
	check(not pawn.drafted, "R démobilise le colon")
	# un travail attend le colon : ranger un objet vers une zone de stock
	w.add_stock_zone(Rect2i(start + Vector2i(-4, 4), Vector2i(4, 3)))
	var wood_drop := start + Vector2i(6, -4)
	w.add_item(wood_drop, Defs.WOOD, 10)
	var hauled := false
	for i in 60:
		Game.sim_tick_for(100)
		if pawn.job.get("kind", "") == "haul":
			hauled = true
			break
		# le bois a-t-il fini dans la zone de stock ?
		var wood_in_zone := false
		for zone: Rect2i in w.stock_zones:
			for y in range(zone.position.y, zone.position.y + zone.size.y):
				for x in range(zone.position.x, zone.position.x + zone.size.x):
					for s in w.items_at(Vector2i(x, y)):
						if s.id == Defs.WOOD:
							wood_in_zone = true
		if wood_in_zone:
			hauled = true
			break
	check(hauled, "démobilisé : la manutention reprend")
	check(pawn.last_think != "drafted" or not pawn.job.is_empty(),
		"le cerveau automatique est de retour (pense='%s')" % pawn.last_think)

	# --- 7. tir automatique sur place d'un colon mobilisé (hold_pos)
	pawn.cancel_job()
	pawn.pos = Vector2(start.x + 0.5, start.y + 0.5)
	pawn.weapon = Defs.W_PISTOL
	pawn.ammo_pouch = 10
	Game.toggle_draft(pawn)
	var post_tile := pawn.tile()
	var r2_v := start + Vector2i(4, 0)
	for x in range(1, 5):
		w.remove_building(start + Vector2i(x, 0))
	var r2 := Raider.new()
	r2.id = Game.raider_seq
	Game.raider_seq += 1
	r2.spawn_edge = r2_v
	r2.died.connect(Game._on_raider_died)
	Game.add_child(r2)
	r2.pos = Vector2(r2_v.x + 0.5, r2_v.y + 0.5)
	Game.raiders.append(r2)
	Game.sim_tick_for(120)
	check(pawn.tile() == post_tile and (r2.hp < 50.0 or r2.dead),
		"colon mobilisé tire automatiquement sans quitter son poste")
	if not r2.dead:
		r2.die()
	Game.toggle_draft(pawn)
	_finish()

func _finish() -> void:
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
