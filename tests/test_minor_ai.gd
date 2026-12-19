extends Node
## Correctifs IA mineurs : nettoyage (candidats suivants), colon mobilisé touché
## (pas de poursuite), jump pack (job annulé), médecin (médicament réservé),
## bâtisseur sans matériau (plan mis de côté au lieu d'être repris à chaque tick).

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func make_raider(v: Vector2i) -> Raider:
	var r := Raider.new()
	r.id = Game.raider_seq
	Game.raider_seq += 1
	r.spawn_edge = v
	r.died.connect(Game._on_raider_died)
	Game.add_child(r)
	r.pos = Vector2(v.x + 0.5, v.y + 0.5)
	Game.raiders.append(r)
	return r

func spawn_pawn(pawn_name := "Cobaye") -> Pawn:
	var p := Pawn.new()
	p.id = 9400 + Game.pawns.size()
	p.pname = pawn_name
	p.pos = Vector2(Game.world.cam_start.x + 0.5, Game.world.cam_start.y + 0.5)
	Game.add_child(p)
	return p

func _ready() -> void:
	# ------------------------------------------------------------ 1. nettoyage
	Game.new_game(11)
	var w := Game.world
	for p in Game.pawns:
		p.cancel_job()
	var c := spawn_pawn("Nettoyeur")
	var ct := c.tile()
	w.filth.clear()
	var near := ct + Vector2i(2, 0)
	var far := ct + Vector2i(6, 0)
	w.add_filth(near, Defs.FILTH_BLOOD, 6.0)
	w.add_filth(far, Defs.FILTH_BLOOD, 6.0)
	# la plus proche est déjà réservée par un autre pion
	check(w.reserve("clean_%d" % w.idx_of(near), 777), "saleté proche : réservée par un tiers")
	Game.jobs._build._clean_scan_cd = -1000
	var j: Dictionary = Game.jobs._clean(c)
	check(j.get("kind", "") == "clean" and j.get("target", Vector2i(-1, -1)) == far,
		"nettoyage : la saleté suivante est choisie (%s)" % str(j.get("target")))
	# mark_unreachable bloque la bonne clé
	w.reservations.clear()
	Game.jobs.mark_unreachable(c, {"kind": "clean", "target": near, "stand": near})
	check(w.reserved("clean_%d" % w.idx_of(near)), "mark_unreachable : clé clean_<idx> bloquée")
	Game.jobs._build._clean_scan_cd = -1000
	j = Game.jobs._clean(c)
	check(j.get("target", Vector2i(-1, -1)) == far, "nettoyage : saleté bloquée ignorée")

	# ------------------------------------------------------------ 2. colon mobilisé touché
	Game.new_game(12)
	w = Game.world
	var d := spawn_pawn("Garde")
	d.drafted = true
	d.cancel_job()
	var dt := d.tile()
	var r := make_raider(dt + Vector2i(1, 0))
	var pos0 := d.pos
	d.take_damage(5.0, r, "arm_l", "cut")
	check(d.drafted, "mobilisé touché : reste mobilisé")
	check(d.job.get("kind", "") != "fight", "mobilisé touché : pas de job fight de poursuite immédiat")
	d._think()  # le tir auto éventuel doit rester sur place
	check(d.job.get("kind", "") != "fight" or d.job.get("hold_pos", false),
		"mobilisé : riposte éventuelle uniquement sur place (hold_pos)")
	check(d.pos.distance_to(pos0) <= 1.0, "mobilisé : position conservée")

	# ------------------------------------------------------------ 3. jump pack
	Game.new_game(13)
	w = Game.world
	var jp := spawn_pawn("Sauteur")
	jp.apparel["belt"] = {"id": "jump_pack", "hp": 100.0}
	jp.job = {"kind": "clean", "stand": jp.tile(), "target": jp.tile() + Vector2i(5, 0), "work_left": 5.0}
	jp.state = Pawn.ST_MOVE
	jp.path = PackedVector2Array([Vector2(1, 1), Vector2(2, 2)])
	var rr := make_raider(jp.tile() + Vector2i(1, 0))
	var before := jp.tile()
	jp.hp = 20.0
	jp._belt_emergency(rr)
	check(jp.tile() != before, "jump pack : le porteur a sauté")
	check(jp.job.is_empty() or jp.job.get("kind", "") in ["flee", "fight"],
		"jump pack : l'ancien job est annulé (%s)" % str(jp.job.get("kind", "")))
	check(jp.job.get("kind", "") != "clean", "jump pack : plus de job « clean » fantôme")

	# ------------------------------------------------------------ 4. médecin / MED2
	Game.new_game(14)
	w = Game.world
	for p in Game.pawns:
		p.cancel_job()
	for idx in w.items.keys():
		var keep: Array = []
		for s: ItemStack in w.items[idx]:
			if s.id not in [Defs.MED, Defs.MED2, Defs.BANDAGE]:
				keep.append(s)
		w.items[idx] = keep
	w.rebuild_item_index()
	var doc := spawn_pawn("Doc")
	doc.skills[Defs.SK_MED] = {"lv": 8, "xp": 0.0}
	var pat := spawn_pawn("Blessé")
	pat.pos = doc.pos + Vector2(3, 0)
	pat.take_damage(10.0, null, "arm_l", "cut")
	pat.hp = 50.0
	pat.tended_until = -1
	Game.pawns.append(pat)
	var medt := doc.tile() + Vector2i(0, 3)
	w.add_item(medt, Defs.MED2, 1)
	var tj: Dictionary = Game.jobs._doctor(doc)
	check(tj.get("kind", "") == "tend" and tj.get("mode", "") == "fetch", "médecin : job fetch")
	check(tj.get("med", "") == Defs.MED2, "médecin : médicament indiqué = MED2 (%s)" % str(tj.get("med")))
	doc.job = tj
	doc._tend_arrive()
	check(doc.carrying.get("id", "") == Defs.MED2, "médecin : ramasse MED2 (%s)" % str(doc.carrying.get("id")))
	doc.job["mode"] = "care"
	doc.job.work_left = 0.0
	var tu := pat.tended_until
	doc._tend_work_tick()
	check(pat.tended_until > tu, "médecin : le patient est soigné")
	check(doc.carrying.is_empty(), "médecin : médicament consommé")

	# ------------------------------------------------------------ 5. bâtisseur sans matériaux
	Game.new_game(15)
	w = Game.world
	for p in Game.pawns:
		p.cancel_job()
	w.items.clear()   # aucun matériau sur la carte
	w.rebuild_item_index()
	var bld := spawn_pawn("Bâtisseur")
	var bpt := bld.tile() + Vector2i(3, 0)
	if w.buildings.has(w.idx_of(bpt)):
		w.remove_building(bpt)
	w.add_building(bpt, Defs.B_WALL_WOOD, true)
	var bj: Dictionary = Game.jobs._build_or_deconstruct(bld)
	check(bj.get("kind", "") == "build" and bj.get("target", Vector2i(-1, -1)) == bpt,
		"bâtisseur : le plan est proposé (%s)" % str(bj.get("target")))
	bld.job = bj
	bld._m_build._fetch_for(w.building_at(bpt))
	check(bld.job.is_empty(), "bâtisseur : job annulé faute de matériau")
	check(w.reserved(Game.jobs._rkey(bpt)), "bâtisseur : plan mis de côté (bloqué temporairement)")
	var bj2: Dictionary = Game.jobs._build_or_deconstruct(bld)
	check(bj2.get("target", Vector2i(-1, -1)) != bpt, "bâtisseur : le plan n'est pas repris au tick suivant")

	print("---- %s ----" % ("SUCCÈS" if failures == 0 else "ÉCHEC (%d)" % failures))
	get_tree().quit(1 if failures > 0 else 0)
