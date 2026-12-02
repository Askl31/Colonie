extends Node
## Test des interactions complètes de prisonniers (vague 7) : recrutement avec
## négociation sociale, rançon, vente à une caravane, exécution, évasion si affamé.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _make_prisoner(pos_v: Vector2i) -> Raider:
	var r := Raider.new()
	r.id = Game.raider_seq
	Game.raider_seq += 1
	r.faction = "pirates"
	r.surrendered = true
	r.prisoner = true
	r.bed_tile = pos_v
	r.pos = Vector2(pos_v.x + 0.5, pos_v.y + 0.5)
	r.died.connect(Game._on_raider_died)
	Game.add_child(r)
	Game.raiders.append(r)
	return r

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start

	# --- 1. Rançon : libère le prisonnier contre argent
	var p1 := _make_prisoner(start + Vector2i(2, 0))
	var s0 := Game.silver_count()
	var got_r := Game.ransom_prisoner(p1)
	check(got_r > 0 and Game.silver_count() == s0 + got_r and p1.fleeing and not p1.prisoner,
		"rançon encaissée (+%d argent) et prisonnier libéré" % got_r)
	p1.die(false)

	# --- 2. Vente à une caravane
	Game.spawn_caravan()
	var cv: Caravan = Game.caravans[0]
	cv.pos = Vector2(start.x + 2.5, start.y + 2.5)
	cv.state = "trade"
	cv.trade_until = Game.tick + 10000
	var p2 := _make_prisoner(start + Vector2i(3, 0))
	var s1 := Game.silver_count()
	var sold_p := Game.sell_prisoner_to_caravan(cv, p2)
	check(sold_p > 0 and Game.silver_count() == s1 + sold_p and p2.dead,
		"prisonnier vendu à la caravane (+%d argent)" % sold_p)

	# --- 3. Exécution : tue le prisonnier + pensée négative
	var p3 := _make_prisoner(start + Vector2i(4, 0))
	Game.execute_prisoner(p3)
	check(p3.dead and Game.pawns[0].thoughts.has("executed_prisoner"),
		"exécution du prisonnier appliquée (pensée négative)")

	# --- 4. Recrutement avec négociation sociale
	Game.pawns[0].traits = ["kind"]
	var p4 := _make_prisoner(start + Vector2i(5, 0))
	p4.feedings = 3
	p4.food = 100.0
	var pawns0 := Game.pawns.size()
	var recruited := false
	for i in 30:
		p4.recruit_until = -1
		if Game.recruit_prisoner(p4, Game.pawns[0]):
			recruited = true
			break
	check(recruited and Game.pawns.size() == pawns0 + 1,
		"recrutement réussi via négociation sociale")

	# --- 5. Évasion si affamé
	var p5 := _make_prisoner(start + Vector2i(6, 0))
	p5.food = 5.0
	for i in 80:
		if not p5.prisoner:
			break
		Game.tick += 600
		p5._tick_prisoner()
	check(not p5.prisoner and p5.fleeing, "prisonnier affamé tente de s'évader")

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
