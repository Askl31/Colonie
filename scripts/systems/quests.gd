class_name QuestSystem
extends RefCounted
## Générateur de quêtes : livraison de marchandises, hospitalité de visiteurs,
## réfugié à soigner. Récompenses en argent et goodwill. (Le « camp de
## bandits » arrive avec la carte du monde, vague 4.)

var active: Array[Dictionary] = []          # quêtes actives
var next_quest_tick := -1
var seq := 1
const MAX_ACTIVE := 3

func tick() -> void:
	## Appelé tous les 600 ticks : génération + échéances + complétions.
	if next_quest_tick < 0:
		next_quest_tick = Game.tick + Game.rng_event.randi_range(2, 4) * Defs.TICKS_PER_DAY
	if Game.tick >= next_quest_tick:
		next_quest_tick = Game.tick + Game.rng_event.randi_range(2, 4) * Defs.TICKS_PER_DAY
		if active.size() < MAX_ACTIVE:
			_generate()
	# échéances et complétions
	for i in range(active.size() - 1, -1, -1):
		var q: Dictionary = active[i]
		match q.type:
			"hospitality":
				_check_hospitality(q, i)
			"refugee":
				_check_refugee(q, i)
			"delivery":
				if Game.tick >= q.deadline:
					_finish(q, i, false, "Délai dépassé — livraison annulée.")
			"bandit_camp":
				# vague 4 : le camp ciblé a-t-il été rasé par une caravane ?
				if Game.world_map != null and Game.world_map.site_cleared(q.get("site_id", -1)):
					_finish(q, i, true, "Le camp de bandits est rasé !")
				elif Game.tick >= q.deadline:
					_finish(q, i, false, "Les bandits ont eu le temps de fuir…")

# ---------------------------------------------------------------- génération

## Une quête peut-elle être demandée depuis une console de comms ? (vague 13)
func can_request() -> bool:
	return active.size() < MAX_ACTIVE

## Demande explicite d'une nouvelle quête (console de comms).
func request_quest() -> bool:
	if not can_request():
		return false
	_generate()
	Game.toast_requested.emit("Une nouvelle quête est arrivée par la console de comms.")
	return true

func _generate() -> void:
	var roll := Game.rng_event.randf()
	if roll < 0.36:
		_gen_delivery()
	elif roll < 0.62:
		_gen_hospitality()
	elif roll < 0.84:
		_gen_refugee()
	else:
		_gen_bandit_camp()

func _gen_delivery() -> void:
	## Livrer N objets contre de l'argent (bouton « Livrer » dans l'onglet).
	var choices: Array = [Defs.RICE, Defs.STEEL, Defs.WOOD, Defs.BERRIES, Defs.MEAT]
	var item_id: String = choices[Game.rng_event.randi() % choices.size()]
	var n: int = Game.rng_event.randi_range(25, 70)
	var value: float = Defs.ITEMS[item_id].get("value", 1.0)
	var faction := "merchants" if Game.rng_event.randf() < 0.5 else "tribe"
	var q := {
		"id": seq, "type": "delivery", "faction": faction,
		"title": "Livraison pour %s" % Defs.FACTIONS[faction].name,
		"desc": "Fournir %d %s." % [n, Defs.ITEMS[item_id].name],
		"item": item_id, "n": n,
		"reward_silver": roundi(n * value * 1.25),
		"reward_goodwill": 6.0,
		"deadline": Game.tick + 4 * Defs.TICKS_PER_DAY,
	}
	seq += 1
	active.append(q)
	Game.quest_changed.emit()

func _gen_hospitality() -> void:
	## Accueillir 2-3 visiteurs pendant 3 jours : les nourrir (comme des
	## prisonniers) pour argent et réputation.
	var count: int = Game.rng_event.randi_range(2, 3)
	var faction := "tribe" if Game.rng_event.randf() < 0.6 else "merchants"
	var names: Array = []
	var created: Array[Visitor] = []
	var seq_before: int = Game.visitor_seq
	for i in count:
		var v := Visitor.new()
		v.id = Game.visitor_seq
		Game.visitor_seq += 1
		v.faction = faction
		var vg := PawnArt.random_gender(Game.rng_event)
		v.pname = Game.unique_name(Game.rng_event, null, vg)
		v.skin = PawnArt.random_skin(Game.rng_event)
		v.hair = PawnArt.random_hair(Game.rng_event)
		v.hair_style = PawnArt.random_hair_style(Game.rng_event, vg)
		v.look = PawnArt.make_look_seeded(v.id, "visitor", faction, vg)
		var edge := Game.edge_spot(Game.rng_event)
		if edge == Vector2i(-1, -1):
			# annulation propre : aucun visiteur orphelin (sans quête) ne subsiste
			v.free()
			for done in created:
				Game.visitors.erase(done)
				done.free()
			Game.visitor_seq = seq_before
			return
		v.pos = Vector2(edge.x + 0.5, edge.y + 0.5)
		v.spawn_edge = edge
		v.camp_tile = Game.world.cam_start + Vector2i(Game.rng_event.randi_range(-3, 4),
			Game.rng_event.randi_range(-3, 4))
		v.leave_at = Game.tick + 3 * Defs.TICKS_PER_DAY
		v.food = 75.0
		v.despawned.connect(Game._on_visitor_despawned)
		Game.add_child(v)
		Game.visitors.append(v)
		created.append(v)
		names.append({"vid": v.id, "left": false, "starved": false})
	var q := {
		"id": seq, "type": "hospitality", "faction": faction,
		"title": "Hospitalité de %s" % Defs.FACTIONS[faction].name,
		"desc": "Accueilir %d visiteur%s pendant 3 jours — nourrissez-les comme des prisonniers." % [count, "s" if count > 1 else ""],
		"refs": names,
		"reward_silver": 80 * count, "reward_goodwill": 10.0,
		"deadline": Game.tick + 3 * Defs.TICKS_PER_DAY + 1000,
	}
	seq += 1
	active.append(q)
	Game.quest_changed.emit()

func _gen_refugee() -> void:
	## Un réfugié blessé rejoint la colonie : le soigner vaut argent et cœur.
	var p := Pawn.new()
	p.id = Game.pawn_seq
	Game.pawn_seq += 1
	p.randomize_look(Game.rng_event)
	p.randomize_personality(Game.rng_event)
	p.needs = {"food": 65.0, "rest": 70.0, "joy": 60.0}
	var edge := Game.edge_spot(Game.rng_event)
	if edge == Vector2i(-1, -1):
		p.free()   # jamais ajouté à l'arbre : on le libère (pas de fuite)
		Game.pawn_seq -= 1
		return
	p.pos = Vector2(edge.x + 0.5, edge.y + 0.5)
	# marche vers la colonie puis se soignera au lit (cerveau standard)
	p.health.set_total_hp(32.0)
	p.pawn_died.connect(Game._on_pawn_died)
	Game.add_child(p)
	Game.pawns.append(p)
	p.add_thought("recruited", 1.0)
	var q := {
		"id": seq, "type": "refugee", "faction": "empire",
		"title": "Réfugié de l'Ancien Empire",
		"desc": "Soignez %s (santé > 70 %%)." % p.pname.split(" ")[0],
		"pawn": p.id,
		"reward_silver": 140, "reward_goodwill": 12.0,
		"deadline": Game.tick + 4 * Defs.TICKS_PER_DAY,
	}
	seq += 1
	active.append(q)
	Game.quest_changed.emit()

# ---------------------------------------------------------------- complétion

func _gen_bandit_camp() -> void:
	## Vague 4 : raser un camp de bandits de la carte du monde (onglet Monde,
	## « Envoyer une caravane »). Complétion automatique dès que le camp tombe.
	if Game.world_map == null:
		return
	var camps := Game.world_map.camps()
	if camps.is_empty():
		_gen_delivery()
		return
	var site: Dictionary = camps[Game.rng_event.randi() % camps.size()]
	var reward: int = Game.rng_event.randi_range(200, 350)
	var q := {
		"id": seq, "type": "bandit_camp", "faction": "merchants",
		"title": "Raser « %s »" % site.name,
		"desc": "Envoyez une caravane (onglet Monde) raser ce camp de bandits.",
		"site_id": site.id,
		"reward_silver": reward, "reward_goodwill": 12.0,
		"deadline": Game.tick + 8 * Defs.TICKS_PER_DAY,
	}
	seq += 1
	active.append(q)
	Game.quest_changed.emit()

func try_deliver(q: Dictionary) -> bool:
	## Livraison : consomme les marchandises et clôt la quête.
	if q.type != "delivery":
		return false
	if Game.world.total_item(q.item) < q.n:
		return false
	Game.take_items_global(q.item, q.n)
	_finish(q, active.find(q), true, "Livraison effectuée !")
	return true

func _check_hospitality(q: Dictionary, i: int) -> void:
	var all_left := true
	var any_starved := false
	for r in q.refs:
		if not r.left:
			all_left = false
			for v in Game.visitors:
				if v.id == r.vid:
					r.starved = r.starved or v.starved_once
			break
	if not all_left:
		if Game.tick >= q.deadline:
			# derniers visiteurs coincés : échec mou, on ferme
			for v in Game.visitors:
				v.leave_at = Game.tick
			_finish(q, i, false, "Les visiteurs tardent à repartir…")
		return
	for r in q.refs:
		if r.starved:
			any_starved = true
	if any_starved:
		_finish(q, i, false, "Un visiteur a jeûné — mauvaise réputation !")
	else:
		_finish(q, i, true, "Visiteurs ravis de leur séjour !")

func _check_refugee(q: Dictionary, i: int) -> void:
	var refugee: Pawn = null
	for p in Game.pawns:
		if p.id == q.pawn:
			refugee = p
			break
	if refugee == null or refugee.dead:
		_finish(q, i, false, "Le réfugié n'a pas survécu…")
		return
	if refugee.hp > 70.0:
		_finish(q, i, true, "Le réfugié est sur pied !")
		return
	if Game.tick >= q.deadline:
		_finish(q, i, false, "Le réfugié n'a pas été soigné à temps.")

func _finish(q: Dictionary, i: int, success: bool, _msg: String) -> void:
	## Clôture : récompenses (argent au camp + goodwill) ou pénalité.
	if i < 0 or i >= active.size():
		return
	active.remove_at(i)
	if success:
		if q.reward_silver > 0:
			Game.add_silver(q.reward_silver)
		Game.factions.adjust(q.faction, q.reward_goodwill)
		Game.spawn_float_text(Vector2(Game.world.cam_start) * float(Defs.TILE) + Vector2(0, -20),
			"+%d argent" % q.reward_silver, Color(0.95, 0.88, 0.45))
		Game.toast_requested.emit("Quête accomplie : %s (+%d argent)"
			% [q.title, q.get("reward_silver", 0)])
		Game.log_event("Quête accomplie : %s (+%d argent)." % [q.title, q.get("reward_silver", 0)], "quest")
	else:
		Game.factions.adjust(q.faction, -8.0)
		Game.toast_requested.emit("Quête échouée : %s" % q.title)
		Game.log_event("Quête échouée : %s." % q.title, "quest")
	Game.quest_changed.emit()

# ---------------------------------------------------------------- sérialisation

func serialize() -> Dictionary:
	var arr := []
	for q in active:
		var c: Dictionary = q.duplicate(true)
		if c.has("pawn"):
			c["pawn"] = c["pawn"]  # id de pion : recâblé au chargement
		arr.append(c)
	return {"active": arr, "next": next_quest_tick, "seq": seq}

static func deserialize(d: Dictionary) -> QuestSystem:
	var qs := QuestSystem.new()
	for q in d.get("active", []):
		qs.active.append(q)
	qs.next_quest_tick = d.get("next", -1)
	qs.seq = d.get("seq", 1)
	return qs
