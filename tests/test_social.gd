extends Node
## Test de la profondeur sociale : interactions de proximité (compliments,
## insultes, flirts), opinions, transitions (amitié, rivalité, amour,
## mariage, rupture), deuil, et sauvegarde/restauration des relations.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func idle_at(p: Pawn, v: Vector2i) -> void:
	## Place un colon, coupe son job : il reste là, éveillé.
	p.cancel_job()
	p.pos = Vector2(v.x + 0.5, v.y + 0.5)

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start
	var a: Pawn = Game.pawns[0]
	var b: Pawn = Game.pawns[1]
	var c: Pawn = Game.pawns[2]

	# --- 1. personnalité générée (traits, backstory, passions, âge)
	check(not a.backstory.is_empty() and Defs.BACKSTORIES.has(a.backstory),
		"backstory valide (%s)" % a.backstory)
	check(a.traits.size() >= 1 and a.traits.size() <= 4,
		"1 à 4 traits générés (%d)" % a.traits.size())
	check(a.age >= 21.0 and a.age <= 47.0, "âge plausible (%.1f ans)" % a.age)
	var pas_total := 0
	for sk in a.skills:
		pas_total += int(a.skills[sk].get("passion", 0))
	check(pas_total >= 1, "au moins une passion (%d)" % pas_total)
	check(a.schedule.size() == 24, "planning 24 h initialisé")

	# --- 2. interactions : deux colons proches finissent par interagir
	idle_at(a, start + Vector2i(10, 10))
	idle_at(b, start + Vector2i(11, 10))
	# les pions errants restent dans le voisinage ; on force la proximité à
	# chaque passage de 250 ticks pour que l'interaction soit garantie.
	var opinions_seen := false
	var social_thought := false
	for i in 80:
		Game.sim_tick_for(250)
		a.pos = Vector2(start.x + 10.5, start.y + 10.5)
		b.pos = Vector2(start.x + 11.5, start.y + 10.5)
		for th in a.thoughts:
			if th in ["chatted", "complimented", "insulted", "flirted"]:
				social_thought = true
		if absf(Game.social.opinion(a, b)) > 0.0:
			opinions_seen = true
			break
	check(opinions_seen, "une interaction a eu lieu (opinion %+.1f)" % Game.social.opinion(a, b))
	check(social_thought, "une pensée sociale est apparue chez le colon A")

	# --- 3. amitié : opinion haute → tag ami + pensée
	var rel_key := "%d_%d" % [mini(a.id, b.id), maxi(a.id, b.id)]
	Game.social.relations[rel_key].opinion = 50.0
	Game.social.tick()
	check(Game.social.tags(a, b).get("friend", false), "tag ami attribué")
	check(a.thoughts.has("friendship") or b.thoughts.has("friendship"),
		"pensée d'amitié accordée")

	# --- 4. rivalité : opinion basse → tag rival + pensée
	Game.social.relations[rel_key].opinion = -40.0
	Game.social.tick()
	check(Game.social.tags(a, b).get("rival", false), "tag rival attribué")
	check(a.thoughts.has("rivalry") or b.thoughts.has("rivalry"),
		"pensée de rivalité accordée")
	Game.social.relations[rel_key].opinion = 0.0

	# --- 5. amour puis mariage : flirt + opinion → amoureux → mariés
	var rel: Dictionary = Game.social.relations[rel_key]
	rel.tags["flirt_recent"] = true
	rel.tags.erase("friend")
	rel.tags.erase("rival")
	rel.opinion = 60.0
	Game.social.tick()
	check(Game.social.tags(a, b).get("lover", false), "amoureux après flirt et opinion")
	rel.opinion = 85.0
	Game.social.tick()
	check(Game.social.tags(a, b).get("married", false), "mariage après amour profond")
	check(a.thoughts.has("married") and b.thoughts.has("married"),
		"pensée de mariage des deux côtés")

	# --- 6. rupture : opinion effondrée entre amoureux
	rel.tags.erase("married")
	rel.tags["lover"] = true
	rel.opinion = 0.0
	Game.social.tick()
	check(Game.social.tags(a, b).get("ex", false) and not Game.social.tags(a, b).get("lover", false),
		"rupture : amoureux → ex")

	# --- 7. deuil : la perte d'un ami proche pèse sur les survivants
	Game.social.relations.erase(rel_key)
	var grief_key := "%d_%d" % [mini(a.id, c.id), maxi(a.id, c.id)]
	Game.social.relations[grief_key] = {"opinion": 70.0, "tags": {"friend": true}}
	c.die()
	check(a.thoughts.has("grieved"), "le décès d'un ami proche inspire le deuil")

	# --- 8. sérialisation des relations (save v5)
	var d: Pawn = Game.pawns[Game.pawns.size() - 1]
	var rel2_key := "%d_%d" % [mini(a.id, d.id), maxi(a.id, d.id)]
	Game.social.relations[rel2_key] = {"opinion": 42.0, "tags": {"friend": true}}
	var ser := Game.social.serialize()
	var restored := SocialSystem.deserialize(ser)
	check(restored.opinion(a, d) == 42.0 and restored.tags(a, d).get("friend", false),
		"relations sérialisées/restaurées (opinion %.0f)" % restored.opinion(a, d))

	_finish()

func _finish() -> void:
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
