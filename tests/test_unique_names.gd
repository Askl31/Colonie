extends Node
## Test des prénoms uniques : colons de départ distincts (200 graines, tous les scénarios),
## colons recrutés sans doublon, épuisement de la liste sans boucle infinie, déterminisme.

var failures := 0
const NSEEDS := 200

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func first_of(n: String) -> String:
	return n.get_slice(" ", 0)

func dup_first_names() -> int:
	var seen := {}
	var dups := 0
	for p in Game.pawns:
		var f := first_of(p.pname)
		if seen.has(f):
			dups += 1
		seen[f] = true
	return dups

func _ready() -> void:
	# ------------------------------------------------ 1. colons de départ
	var bad := 0
	var runs := 0
	for sc in Defs.SCENARIOS.keys():
		for s in (NSEEDS if sc == "crashlanded" else 15):
			Game.new_game(1000 + s, "", sc)
			runs += 1
			if dup_first_names() > 0:
				bad += 1
	check(bad == 0, "prénoms de départ distincts : %d partie(s) avec doublon sur %d" % [bad, runs])
	Game.new_game(4242)
	check(Game.pawns.size() == 4 and dup_first_names() == 0, "graine 4242 : 4 colons, prénoms distincts")

	# ------------------------------------------------ 2. déterminisme
	Game.new_game(4242)
	var a: Array = []
	for p in Game.pawns:
		a.append(p.pname)
	Game.new_game(4242)
	var b: Array = []
	for p in Game.pawns:
		b.append(p.pname)
	check(a == b, "même graine -> mêmes noms (%s)" % str(a))

	# sans collision, rand_name garde exactement les mêmes tirages qu'avant
	var r1 := RandomNumberGenerator.new()
	r1.seed = 7
	var r2 := RandomNumberGenerator.new()
	r2.seed = 7
	var n1: String = Defs.rand_name(r1)
	var n2: String = Defs.rand_name(r2, {"Zzz": "x"})
	check(n1 == n2 and r1.randi() == r2.randi(), "sans collision : même nom et même flux rng")

	# ------------------------------------------------ 3. recrues (wanderers)
	Game.new_game(4242)
	var dup_join := 0
	var added := 0
	# au plus autant de recrues que de prénoms par genre : le tirage du genre est aléatoire
	for i in Defs.FIRST_NAMES_M.size() - Game.pawns.size():
		var before := Game.pawns.size()
		var w := Game.spawn_wanderer()
		if w == null:
			continue
		added += 1
		var cnt := 0
		for p in Game.pawns:
			if first_of(p.pname) == first_of(w.pname):
				cnt += 1
		if cnt > 1:
			dup_join += 1
		if Game.pawns.size() != before + 1:
			dup_join += 1
	check(added > 0 and dup_join == 0, "%d recrues : aucun prénom déjà pris" % added)
	check(dup_first_names() == 0, "colonie pleine (%d colons) : prénoms tous distincts" % Game.pawns.size())

	# ------------------------------------------------ 4. épuisement
	var w2 := Game.spawn_wanderer()
	check(w2 != null, "liste épuisée : recrue ajoutée sans boucle infinie")
	if w2 != null:
		var same_full := 0
		for p in Game.pawns:
			if p != w2 and p.pname == w2.pname:
				same_full += 1
		check(same_full == 0, "liste épuisée : doublon de prénom mais nom de famille différent (%s)" % w2.pname)
	var rr := RandomNumberGenerator.new()
	rr.seed = 3
	var all_taken := {}
	for f in Defs.FIRST_NAMES:
		all_taken[f] = "Aubert"
	var nm: String = Defs.rand_name(rr, all_taken, all_taken)
	check(not nm.is_empty() and nm.get_slice(" ", 1) != "Aubert", "rand_name épuisé : retourne %s" % nm)

	print("")
	print("---- SUCCÈS ----" if failures == 0 else "---- %d ÉCHEC(S) ----" % failures)
	get_tree().quit(0 if failures == 0 else 1)
