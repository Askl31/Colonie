extends Node
## Test du genre des personnages : prénom ∈ liste du genre, femmes sans barbe, genre conservé
## par un aller-retour de sérialisation (look + pion), déduction pour un look sans genre,
## cohérence prénom/dessin pour visiteurs et pillards recrutés.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(777)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99

	# ------------------------------------------------ 1. tirage : genre, prénom, barbe
	var n_f := 0
	var n_m := 0
	var bad_name := 0
	var beard_f := 0
	var no_gender := 0
	var pawns: Array[Pawn] = []
	for i in 300:
		var p := Pawn.new()
		p.id = 9000 + i
		p.randomize_look(rng)
		pawns.append(p)
		var g: String = p.look.get("gender", "")
		if g != "male" and g != "female":
			no_gender += 1
			continue
		var first: String = p.pname.get_slice(" ", 0)
		if not Defs.first_names_for(g).has(first):
			bad_name += 1
		if g == "female":
			n_f += 1
			if int(p.look.get("beard", 0)) != 0:
				beard_f += 1
		else:
			n_m += 1
	check(no_gender == 0, "300 colons : tous ont un genre (male/female)")
	check(bad_name == 0, "prénom toujours dans la liste de son genre")
	check(beard_f == 0, "aucune femme barbue (%d femmes)" % n_f)
	check(n_f > 90 and n_m > 90, "répartition équilibrée (%d F / %d H)" % [n_f, n_m])
	check(Defs.FIRST_NAMES_M.size() >= 30 and Defs.FIRST_NAMES_F.size() >= 30, "au moins 30 prénoms par genre")
	var overlap := 0
	for f in Defs.FIRST_NAMES_F:
		if Defs.FIRST_NAMES_M.has(f):
			overlap += 1
	check(overlap == 0, "listes de prénoms disjointes")

	# coiffures : les femmes tirent surtout des coiffures longues/chignon/carré
	var long_f := 0
	var long_m := 0
	for i in 400:
		if PawnArt.random_hair_style(rng, "female") in [1, 3, 4, 8, 9, 12]:
			long_f += 1
		if PawnArt.random_hair_style(rng, "male") in [1, 3, 4, 8, 9, 12]:
			long_m += 1
	check(long_f > long_m * 2, "coiffures pondérées par genre (F %d vs H %d longues sur 400)" % [long_f, long_m])

	# ------------------------------------------------ 2. aller-retour de sérialisation
	var rt_bad := 0
	for p in pawns:
		var data: Dictionary = SaveLoad.pawn_data(p)
		var back: Dictionary = bytes_to_var(var_to_bytes(data))
		var q: Pawn = SaveLoad.restore_pawn(back)
		if q.look.get("gender", "?") != p.look.get("gender", "!") or q.pname != p.pname \
				or PawnArt.gender_of(q.appearance().look, q.pname) != p.look.gender:
			rt_bad += 1
		q.free()
	check(rt_bad == 0, "genre conservé par l'aller-retour de sauvegarde (300 colons)")

	# ------------------------------------------------ 3. look sans genre (ancienne sauvegarde)
	var legacy_bad := 0
	for p in pawns:
		var old: Dictionary = p.look.duplicate()
		old.erase("gender")
		var expect: String = p.look.gender
		if PawnArt.gender_of(old, p.pname) != expect:
			legacy_bad += 1
		PawnArt.ensure_gender(old, p.pname)
		if old.get("gender", "") != expect or (expect == "female" and int(old.get("beard", 0)) != 0):
			legacy_bad += 1
	check(legacy_bad == 0, "look sans genre : déduit du prénom (femmes sans barbe)")
	var lone := PawnArt.make_look_seeded(5, "colon", "", "male")
	lone.erase("gender")
	lone["beard"] = 3
	check(PawnArt.gender_of(lone, "Inconnu Machin") == "male", "prénom inconnu + barbe : homme")
	var legacy_p := Pawn.new()
	legacy_p.id = 4321
	legacy_p.pname = "Juliette Aubert"
	legacy_p.look = {}
	check(PawnArt.gender_of(legacy_p.appearance().look, legacy_p.pname) == "female", "pion sans look nommé Juliette : femme")
	check(legacy_p.look.get("gender", "") == "female", "look régénéré avec le genre du prénom")
	legacy_p.free()

	# ------------------------------------------------ 4. visiteurs, pillards, recrues
	var vis := Visitor.new()
	vis.id = 123
	vis.faction = "tribe"
	vis.pname = "Hugo Perrin"
	check(PawnArt.gender_of(vis.get_look(), vis.pname) == "male" and not vis.get_look().is_empty(), "visiteur sans look : genre du prénom")
	vis.free()
	var civ := PawnArt.civilianize(PawnArt.make_look(rng, "raider", "", "female"))
	check(civ.get("gender", "") == "female" and int(civ.get("beard", 0)) == 0, "recrue : genre conservé par civilianize")
	var fem_name: String = Defs.rand_name(rng, {}, {}, "female")
	check(Defs.gender_of_name(fem_name) == "female", "rand_name(genre) : %s" % fem_name)
	# rendu : un look féminin et un masculin identiques ailleurs donnent des sprites différents
	var lf := PawnArt.make_look_seeded(31, "colon", "", "female")
	var lm := lf.duplicate()
	lm["gender"] = "male"
	lm["k"] = PawnArt._look_key(lm)
	var tf: Image = TexGen.pawn(Color.RED, Color("#e3b895"), Color("#5a3b22"), 1, false, {"look": lf}).get_image()
	var tm: Image = TexGen.pawn(Color.RED, Color("#e3b895"), Color("#5a3b22"), 1, false, {"look": lm}).get_image()
	check(tf.get_data() != tm.get_data(), "le dessin diffère selon le genre")

	for p in pawns:
		p.free()
	print("")
	print("---- SUCCÈS ----" if failures == 0 else "---- %d ÉCHEC(S) ----" % failures)
	get_tree().quit(0 if failures == 0 else 1)
