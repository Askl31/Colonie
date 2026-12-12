class_name SocialSystem
extends RefCounted
## Profondeur sociale : relations entre colons (opinions, amitié, amour,
## rivalité, mariage) nées d'interactions de proximité (compliments, insultes,
## flirts, discussions). Côté cerveau : les opinions influencent les pensées.

const INTERACT_DIST := 8.0        # portée d'une interaction (tuiles)
const INTERACT_CHANCE := 0.35     # par paire proche, à chaque passage (250 ticks)
const FRIEND_AT := 45.0           # opinion >= : ami
const LOVER_AT := 55.0            # opinion >= (+ flirt récent) : amoureux
const MARRY_AT := 80.0            # opinion >= (amoureux) : mariage
const RIVAL_AT := -30.0           # opinion <= : rival
const BREAKUP_AT := 5.0           # opinion <= (amoureux) : rupture

var relations: Dictionary[String, Dictionary] = {}   # "idA_idB" (idA < idB) -> {opinion: float, tags: Dictionary}

# Index dérivé (perf) : id colon -> clés de ses relations ; reconstruit quand le
# nombre de relations change (elles ne font que croître). _ids : clé -> [idA, idB].
var _keys_of: Dictionary = {}
var _ids: Dictionary = {}
var _indexed_n := -1

func _ensure_index() -> void:
	if _indexed_n == relations.size():
		return
	_indexed_n = relations.size()
	_keys_of.clear()
	for k in relations:
		var ids: PackedStringArray = k.split("_")
		var ia := int(ids[0])
		var ib := int(ids[1])
		_ids[k] = Vector2i(ia, ib)
		if not _keys_of.has(ia):
			_keys_of[ia] = []
		_keys_of[ia].append(k)
		if ib != ia:
			if not _keys_of.has(ib):
				_keys_of[ib] = []
			_keys_of[ib].append(k)

func _key(a_id: int, b_id: int) -> String:
	var lo := mini(a_id, b_id)
	var hi := maxi(a_id, b_id)
	return "%d_%d" % [lo, hi]

func _get_rel(a: Pawn, b: Pawn) -> Dictionary:
	var k := _key(a.id, b.id)
	if not relations.has(k):
		relations[k] = {"opinion": 0.0, "tags": {}}
	return relations[k]

func opinion(a: Pawn, b: Pawn) -> float:
	if a == null or b == null:
		return 0.0
	return _get_rel(a, b).opinion

func tags(a: Pawn, b: Pawn) -> Dictionary:
	return _get_rel(a, b).tags

# ---------------------------------------------------------------- boucle

func tick() -> void:
	## Appelé tous les 250 ticks depuis Game.sim_tick : interactions de
	## proximité entre paires de colons éveillés et non mobilisés.
	var awake: Array = []
	for p in Game.pawns:
		if p.dead or p.drafted or p.state == Pawn.ST_SLEEP or p.state == Pawn.ST_BREAK:
			continue
		awake.append(p)
	for i in awake.size():
		for j in range(i + 1, awake.size()):
			var a: Pawn = awake[i]
			var b: Pawn = awake[j]
			if a.dead or b.dead:
				continue
			if a.pos.distance_to(b.pos) <= INTERACT_DIST \
					and Game.rng_event.randf() < INTERACT_CHANCE:
				_interact(a, b)
	_update_tags()

func _interact(a: Pawn, b: Pawn) -> void:
	## Une interaction sociale : type pondéré par les traits des deux colons.
	var bonus := 1.0
	var malus := 1.0
	for t in a.traits + b.traits:
		var d: Dictionary = Defs.TRAITS.get(t, {})
		bonus *= d.get("social_bonus", 1.0)
		malus *= d.get("social_malus", 1.0)
	var rel := _get_rel(a, b)
	# types : compliment / discussion / insulte / flirt
	var roll := Game.rng_event.randf() * (bonus * 0.40 + 0.30 + malus * 0.15 + 0.15)
	if roll < bonus * 0.40:
		rel.opinion = clampf(rel.opinion + 2.5, -100.0, 100.0)
		a.add_thought("chatted", 0.5)
		b.add_thought("complimented", 0.8)
	elif roll < bonus * 0.40 + 0.30:
		rel.opinion = clampf(rel.opinion + 1.0, -100.0, 100.0)
		a.add_thought("chatted", 0.5)
		b.add_thought("chatted", 0.5)
	elif roll < bonus * 0.40 + 0.30 + malus * 0.15:
		rel.opinion = clampf(rel.opinion - 3.5, -100.0, 100.0)
		a.add_thought("insulted", 0.8)
		b.add_thought("insulted", 0.8)
	else:
		# flirt : seulement si aucun des deux n'est déjà engagé ailleurs
		if not _engaged(a) and not _engaged(b) and rel.opinion > -10.0:
			rel.opinion = clampf(rel.opinion + 3.0, -100.0, 100.0)
			rel.tags["flirt_recent"] = true
			a.add_thought("flirted", 0.8)
			b.add_thought("flirted", 0.8)

func _engaged(p: Pawn) -> bool:
	## Déjà amoureux/marié avec quelqu'un ?
	_ensure_index()
	for k in _keys_of.get(p.id, []):
		var t: Dictionary = relations[k].tags
		if t.get("lover", false) or t.get("married", false):
			return true
	return false

func _update_tags() -> void:
	## Transitions d'état des relations : amitié, rivalité, amour, mariage,
	## rupture. Chaque transition ajoute une pensée aux deux colons.
	_ensure_index()
	var by_id := {}   # id -> premier colon portant cet id (même résultat que _pawn_by_id)
	for p in Game.pawns:
		if not by_id.has(p.id):
			by_id[p.id] = p
	for k in relations:
		var rel: Dictionary = relations[k]
		var rel_tags: Dictionary = rel.tags
		var ids: Vector2i = _ids[k]
		var a: Pawn = by_id.get(ids.x)
		var b: Pawn = by_id.get(ids.y)
		if a == null or b == null or a.dead or b.dead:
			continue
		# amitié
		if not rel_tags.get("friend", false) and rel.opinion >= FRIEND_AT:
			rel_tags["friend"] = true
			a.add_thought("friendship", 1.5)
			b.add_thought("friendship", 1.5)
		elif rel_tags.get("friend", false) and rel.opinion < FRIEND_AT - 15.0:
			rel_tags.erase("friend")
		# rivalité
		if not rel_tags.get("rival", false) and rel.opinion <= RIVAL_AT:
			rel_tags["rival"] = true
			a.add_thought("rivalry", 1.5)
			b.add_thought("rivalry", 1.5)
		elif rel_tags.get("rival", false) and rel.opinion > RIVAL_AT + 15.0:
			rel_tags.erase("rival")
		# amour (flirt récent + opinion haute, tous deux libres)
		if not rel_tags.get("lover", false) and not rel_tags.get("married", false) \
				and rel_tags.get("flirt_recent", false) and rel.opinion >= LOVER_AT \
				and not _engaged(a) and not _engaged(b):
			rel_tags["lover"] = true
			rel_tags.erase("flirt_recent")
			a.add_thought("love", 2.0)
			b.add_thought("love", 2.0)
		# mariage
		if rel_tags.get("lover", false) and not rel_tags.get("married", false) \
				and rel.opinion >= MARRY_AT:
			rel_tags["married"] = true
			rel_tags.erase("lover")
			a.add_thought("married", 3.0)
			b.add_thought("married", 3.0)
			Game.spawn_float_text(a.pos * Defs.TILE + Vector2(0, -26),
				"Mariés !", Color(1.0, 0.72, 0.82))
			Game.spawn_float_text(b.pos * Defs.TILE + Vector2(0, -26),
				"Mariés !", Color(1.0, 0.72, 0.82))
		# rupture
		if rel_tags.get("lover", false) and rel.opinion <= BREAKUP_AT:
			rel_tags.erase("lover")
			rel_tags["ex"] = true
			a.add_thought("broke_up", 1.5)
			b.add_thought("broke_up", 1.5)

func _pawn_by_id(pid: int) -> Pawn:
	for p in Game.pawns:
		if p.id == pid:
			return p
	return null

# ---------------------------------------------------------------- morts

func on_death(p: Pawn) -> void:
	## Le deuil : perdre un ami ou un conjoint pèse lourd. Les relations du
	## défunt restent en mémoire (souvenirs).
	for k in relations:
		var ids: PackedStringArray = k.split("_")
		if int(ids[0]) != p.id and int(ids[1]) != p.id:
			continue
		var other := _pawn_by_id(int(ids[0]) if int(ids[1]) == p.id else int(ids[1]))
		if other == null or other.dead:
			continue
		var rel_tags: Dictionary = relations[k].tags
		if rel_tags.get("married", false) or rel_tags.get("lover", false):
			other.add_thought("grieved_spouse", 3.0)
		elif relations[k].opinion > 25.0:
			other.add_thought("grieved", 2.5)

# ---------------------------------------------------------------- sérialisation

func serialize() -> Array:
	var out := []
	for k in relations:
		out.append([k, relations[k].opinion, relations[k].tags.duplicate()])
	return out

static func deserialize(arr: Array) -> SocialSystem:
	var s := SocialSystem.new()
	for e in arr:
		s.relations[e[0]] = {"opinion": e[1], "tags": e[2]}
	return s
