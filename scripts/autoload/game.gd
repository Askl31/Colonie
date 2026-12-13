extends Node
## Autoload "Game" — état global, boucle de simulation, peuplement, sélection.

signal speed_changed
signal world_changed
signal selection_changed
signal stats_changed
signal raid_changed
signal draft_changed
@warning_ignore("unused_signal")
signal quest_changed
signal history_logged(entry)
signal toast_requested(text)
signal lesson_unlocked(lesson)

const SPEED_MULT := [0.0, 1.0, 3.0, 6.0]
const PAWN_COUNT := 4
const RETRY_DELAY_TICKS := floori(float(Defs.TICKS_PER_DAY) / 6.0)   # nouvel essai d'un raid/caravane raté : ~4 h de jeu
const STATS_SAMPLE_TICKS := floori(float(Defs.TICKS_PER_DAY) / 4.0)   # courbe stats : un point toutes les 6 h

var world: GWorld = null
var jobs: JobBoard = null
var social: SocialSystem = null
var research: ResearchSystem = null
var factions: FactionSystem = null
var quests: QuestSystem = null
var weather_sys: WeatherSystem = null
var world_map: WorldMapSystem = null
var power: PowerGrid = null
var infestation: InfestationSystem = null
var events: EventSystem = null            # vague 14 : événements aléatoires
var tutorial: TutorialSystem = null       # vague 16 : tutoriel guidé
var storyteller := "equilibre"            # vague 14 : conteur de la partie
var scenario := "crashlanded"             # vague 14 : scénario de départ
var lessons_seen: Dictionary = {}         # vague 14 : leçons déjà affichées
var lesson_queue: Array[String] = []      # leçons en attente d'affichage
var active_lesson := ""                   # leçon affichée en haut-droite
var biome := Defs.BIOME_TEMPERATE
var pawns: Array[Pawn] = []
var animals: Array[Animal] = []
var raiders: Array[Raider] = []
var caravans: Array[Caravan] = []
var visitors: Array[Visitor] = []
var allies: Array[Raider] = []     # Raiders friendly (renforts de faction)
var tick := 0
var speed := 1
var acc := 0.0
var rng := RandomNumberGenerator.new()
var rng_world := RandomNumberGenerator.new()   # génération de monde (vagues suivantes)
var rng_event := RandomNumberGenerator.new()   # événements : infections, météo…
# Sous-systèmes extraits (contrat GameSystem : reset() appelé par new_game). Leurs
# champs d'état restent exposés ici comme propriétés déléguées (sauvegarde, tests, UI).
var selection := SelectionModel.new()
var climate := ClimateSystem.new()
var trade := TradeSystem.new()
var raid_dir := RaidDirector.new()
var squad := SquadSystem.new()
var ecology := EcologySystem.new()

var selected:
	get: return selection.selected
	set(v): selection.selected = v
var selected_pawns: Array[Pawn]:   # vague 10 : sélection multiple en draft
	get: return selection.selected_pawns
	set(v): selection.selected_pawns = v
var pawn_seq := 1
var animal_seq := 1
var raider_seq := 1
var caravan_seq := 1
var visitor_seq := 1
var next_raid_tick: int:
	get: return raid_dir.next_raid_tick
	set(v): raid_dir.next_raid_tick = v
var raid_count: int:
	get: return raid_dir.raid_count
	set(v): raid_dir.raid_count = v
var next_caravan_tick: int:
	get: return trade.next_caravan_tick
	set(v): trade.next_caravan_tick = v
var orbital_drop_tick: int:     # pod de largage du marchand orbital
	get: return trade.orbital_drop_tick
	set(v): trade.orbital_drop_tick = v
var _vent_cache_tick: int:
	get: return climate._vent_cache_tick
	set(v): climate._vent_cache_tick = v
var _warm_cache_tick: int:
	get: return climate._warm_cache_tick
	set(v): climate._warm_cache_tick = v
var show_names := true
var show_vignette := true
# vague 8 : historique, courbes stats, tenues Assign, options
var history: Array[Dictionary] = []          # anneau max 500 entrées {tick, text, type}
var stats_history: Array[Dictionary] = []    # snapshots toutes les 6 h {tick, food, pop, silver, goodwill}
var outfits: Dictionary = Defs.OUTFITS.duplicate(true)
var default_speed := 1
var audio_volume := 80.0
# --- vague 13 : défense active
var smoke_zones: Array[Dictionary] = []      # {cx, cy, radius, until} — fumée (vision réduite)
var pending_shells: Array[Dictionary] = []   # {tick, target, shell} — obus de mortier en vol
var pending_calls: Array[Dictionary] = []    # {kind, tick} — réponses de la console de comms
var smoke_dirty := false                     # le rendu doit rafraîchir les nuages de fumée

func _ready() -> void:
	rng.randomize()
	rng_world.randomize()
	rng_event.randomize()
	# vague 16 : options globales persistées (user://options.cfg) + tutoriel
	GameOptions.load_config()
	GameOptions.apply_to_game()
	tutorial = TutorialSystem.new()
	add_child(tutorial)

# ---------------------------------------------------------------- partie

func new_game(seed_val := -1, biome_id := "", scenario_id := "", storyteller_id := "") -> void:
	if seed_val < 0:
		seed_val = rng.randi()
	rng.seed = seed_val
	# RNG par domaine, dérivées du même seed pour rester déterministes
	rng_world.seed = seed_val + 1
	rng_event.seed = seed_val + 2
	scenario = scenario_id if Defs.SCENARIOS.has(scenario_id) else "crashlanded"
	storyteller = storyteller_id if Defs.STORYTELLERS.has(storyteller_id) else "equilibre"
	# biome demandé, sinon défaut (pas celui de la partie précédente)
	biome = biome_id if (not biome_id.is_empty() and Defs.BIOMES.has(biome_id)) else Defs.BIOME_TEMPERATE
	# compteurs d'identifiants remis à zéro : même graine => mêmes ids/RNG d'animaux
	pawn_seq = 1
	animal_seq = 1
	for p in pawns:
		p.queue_free()
	for a in animals:
		a.queue_free()
	for r in raiders:
		r.queue_free()
	pawns.clear()
	animals.clear()
	raiders.clear()
	for s: GameSystem in [selection, climate, trade, raid_dir, squad, ecology]:
		s.reset()
	tick = 0
	speed = clampi(default_speed, 1, 3)
	acc = 0.0
	history.clear()
	stats_history.clear()
	outfits = Defs.OUTFITS.duplicate(true)
	raider_seq = 1
	caravan_seq = 1
	visitor_seq = 1
	for c in caravans:
		c.queue_free()
	for v in visitors:
		v.queue_free()
	for a in allies:
		a.queue_free()
	caravans.clear()
	visitors.clear()
	allies.clear()
	smoke_zones.clear()
	pending_shells.clear()
	pending_calls.clear()
	smoke_dirty = false
	lessons_seen.clear()
	lesson_queue.clear()
	active_lesson = ""
	# vague 16 : une nouvelle partie repart sans tutoriel (l'écran de démarrage
	# ou le menu d'aide le relance explicitement via tutorial.start())
	if tutorial != null:
		tutorial.reset()
	# premier raid selon le conteur (Équilibré : jour 6-7, comme avant)
	var st: Dictionary = Defs.STORYTELLERS[storyteller]
	next_raid_tick = rng.randi_range(int(st.first[0]), int(st.first[1])) * Defs.TICKS_PER_DAY
	# NB : tout appel à rng AVANT WorldGen.generate décale la génération du
	# monde (tests déterministes) — les autres tirages se font après.
	world = GWorld.new()
	world.setup()
	WorldGen.generate(world, rng, biome)
	jobs = JobBoard.new(world)
	social = SocialSystem.new()
	research = ResearchSystem.new()
	factions = FactionSystem.new()
	quests = QuestSystem.new()
	weather_sys = WeatherSystem.new()
	world_map = WorldMapSystem.new()
	power = PowerGrid.new()
	infestation = InfestationSystem.new()
	events = EventSystem.new()
	events.setup(storyteller)
	# première caravane vers le jour 4-5, puis tous les ~8-12 jours
	next_caravan_tick = rng.randi_range(4, 5) * Defs.TICKS_PER_DAY
	_spawn_starting_colony()
	ecology._spawn_fauna()
	# sites de la carte du monde (vague 4) — après la faune : le flux
	# rng_event reste identique aux sauvegardes d'avant la vague 4
	world_map.generate(rng_event)
	log_event("Atterrissage sur la planète (%s)." % Defs.BIOMES.get(biome, {}).get("name", biome), "info")
	log_event("Départ : %s (%s)." % [Defs.SCENARIOS[scenario].name,
		Defs.STORYTELLERS[storyteller].name], "info", "start")
	record_stats_point()
	world_changed.emit()
	speed_changed.emit()
	stats_changed.emit()
	raid_changed.emit()

func _spawn_starting_colony() -> void:
	var start := world.cam_start
	var sc: Dictionary = Defs.SCENARIOS.get(scenario, Defs.SCENARIOS["crashlanded"])
	var count: int = int(sc.get("pawns", PAWN_COUNT))
	# colons (le scénario « crashlanded » reproduit les mêmes tirages qu'avant)
	var offsets := [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1),
		Vector2i(0, -2), Vector2i(0, 2), Vector2i(2, 0), Vector2i(-2, 0)]
	for i in count:
		var p := Pawn.new()
		p.id = pawn_seq
		pawn_seq += 1
		p.randomize_look(rng)
		p.randomize_personality(rng_event)   # flux séparé : ne décale pas le monde
		var v: Vector2i = start + offsets[i % offsets.size()]
		p.pos = Vector2(v.x + 0.5, v.y + 0.5)
		if sc.get("naked", false):
			p.apparel.clear()   # nudité brutale : personne n'a de vêtement
		p.pawn_died.connect(_on_pawn_died)
		add_child(p)
		pawns.append(p)
	# provisions de départ (liste du scénario, dans l'ordre)
	for entry in sc.get("provisions", []):
		_scatter(start + entry[0], entry[1].duplicate())
	# argent de départ (piles à positions fixes : ne décale pas la faune)
	var silver_left: int = int(sc.get("silver", 0))
	var sv := start + Vector2i(-4, -1)
	while silver_left > 0:
		var n := mini(75, silver_left)
		world.add_item(sv, Defs.SILVER, n)
		silver_left -= n
		sv += Vector2i(1, 0)

func _scatter(v: Vector2i, what: Dictionary) -> void:
	for item_id in what:
		var left: int = what[item_id]
		while left > 0:
			var n: int = int(minf(left, 25))
			world.add_item(v, item_id, n)
			left -= n
			# la dérive de la distribution ne pose des piles que sur des
			# tuiles franchissables (une pile dans l'eau serait inatteignable)
			var nv := v + Vector2i(rng.randi_range(0, 2), rng.randi_range(0, 2))
			if world.walkable(nv):
				v = nv

## RNG dérivé du seed global (flux indépendant, clé libre) — déterministe.
func make_rng(key: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d|%s" % [rng.seed, key])
	return r

func spawn_animal(def_id: String, v: Vector2i, baby := false) -> Animal:
	return ecology.spawn_animal(def_id, v, baby)


# ---------------------------------------------------------------- boucle

func _process(delta: float) -> void:
	if world == null:
		return
	acc += delta * 60.0 * SPEED_MULT[speed]
	var steps := int(acc)
	acc -= steps
	if steps > 600:
		steps = 600
		acc = 0.0
	for i in steps:
		sim_tick()

func sim_tick() -> void:
	tick += 1
	if tick % 15 == 0 and power != null:
		power.turret_tick()
	if tick % 15 == 0:
		DefenseSystem.shell_tick()   # vague 13 : impacts d'obus de mortier
	if tick % 60 == 0:
		if power != null:
			power.tick()
		world.tick_items()
		ecology.tick_fires(tick)
		DefenseSystem.popper_tick()   # vague 13 : éteigneurs à mousse
		DefenseSystem.smoke_tick()
		DefenseSystem.calls_tick()
		if world.rooms_dirty:
			world.recompute_rooms()   # vague 11 : salles (murs/portes changés)
		ecology.tick_plants(tick)
	climate.tick(tick)
	ecology.tick(tick)   # scanners/pompes (%120), faune (%600), reproduction (%1200)
	if tick % 500 == 0 and weather_sys != null:
		weather_sys.tick()
	if tick % 600 == 0 and world_map != null:
		world_map.tick()
	if tick % 600 == 0 and events != null:
		events.tick()   # vague 14 : événements aléatoires du conteur
	raid_dir.tick_hazards(tick)   # infestation / vaisseau mécanoïde (flux rng_event)
	# itération sur des copies : die()/_despawn() retirent l'entité de la liste
	# pendant la boucle (sinon la suivante sauterait son tick)
	for p in pawns.duplicate():
		if is_instance_valid(p) and not p.dead:
			p.tick()
	for a in animals.duplicate():
		if is_instance_valid(a) and not a.dead:
			a.tick()
	for r in raiders.duplicate():
		if is_instance_valid(r) and not r.dead:
			r.tick()
	for al in allies.duplicate():
		if is_instance_valid(al) and not al.dead:
			al.tick()
	for c in caravans.duplicate():
		if is_instance_valid(c) and not c.dead:
			c.tick()
	for v in visitors.duplicate():
		if is_instance_valid(v) and not v.dead:
			v.tick()
	raid_dir.tick(tick)
	trade.tick(tick)
	if tick % 600 == 0 and quests != null:
		quests.tick()
	trade.tick_orbital(tick)
	if tick % 250 == 0:
		if social != null:
			social.tick()
		climate.tick_diseases(tick)   # contagion : après le social, même cadence 250
		stats_changed.emit()
	if tick % STATS_SAMPLE_TICKS == 0:
		record_stats_point()

func _deep_tick() -> void:
	ecology._deep_tick()

func is_greenhouse_tile(v: Vector2i) -> bool:
	return ecology.is_greenhouse_tile(v)


func sim_tick_for(n: int) -> void:
	## Pour les tests : avance n ticks d'un coup.
	for i in n:
		sim_tick()

# ---------------------------------------------------------------- morts

func _on_pawn_died(p: Pawn) -> void:
	pawns.erase(p)
	selected_pawns.erase(p)
	if is_selected(p):
		selected = selected_pawns[0] if not selected_pawns.is_empty() else null
		selection_changed.emit()
	if social != null:
		social.on_death(p)   # le deuil des proches
	log_event("%s a péri." % p.pname, "death")
	p.queue_free()
	stats_changed.emit()

# ---------------------------------------------------------------- raids

func threat_points() -> float:
	return raid_dir.threat_points()

func raid_size() -> int:
	return raid_dir.raid_size()

func start_raid(force_size := -1, raid_type := "") -> void:
	raid_dir.start_raid(force_size, raid_type)

func start_mech_ship(center := Vector2i(-1, -1), count := 3) -> Vector2i:
	return raid_dir.start_mech_ship(center, count)

func trigger_ancient_danger(t: Vector2i) -> void:
	raid_dir.trigger_ancient_danger(t)

func _on_raider_died(r: Raider) -> void:
	raiders.erase(r)
	if is_selected(r):
		selected = null
		selection_changed.emit()
	r.queue_free()
	stats_changed.emit()
	raid_changed.emit()

func raid_active() -> bool:
	return raid_dir.raid_active()

# ---------------------------------------------------------------- événements (vague 14)

func unique_name(rng: RandomNumberGenerator, who: Object = null) -> String:
	## Nom dont le prénom n'est porté par aucun autre colon vivant (et, si possible,
	## par aucun visiteur). `who` : le colon en cours de nommage, exclu du relevé.
	var taken := {}
	for c in pawns:
		if c != who and is_instance_valid(c) and not c.pname.is_empty():
			taken[c.pname.get_slice(" ", 0)] = c.pname.get_slice(" ", 1)
	var soft := {}
	for v in visitors:
		if is_instance_valid(v):
			soft[v.pname.get_slice(" ", 0)] = true
	return Defs.rand_name(rng, taken, soft)

func spawn_wanderer() -> Pawn:
	## Un vagabond rejoins la colonie : nouveau colon depuis un bord de carte.
	if world == null:
		return null
	var edge := edge_spot(rng_event)
	if edge == Vector2i(-1, -1):
		return null
	var p := Pawn.new()
	p.id = pawn_seq
	pawn_seq += 1
	p.randomize_look(rng_event)
	p.randomize_personality(rng_event)
	p.pos = Vector2(edge.x + 0.5, edge.y + 0.5)
	p.add_thought("recruited", 2.0)
	p.pawn_died.connect(_on_pawn_died)
	add_child(p)
	pawns.append(p)
	toast_requested.emit("%s rejoint la colonie !" % p.pname)
	log_event("%s, un vagabond, rejoint la colonie." % p.pname, "info")
	stats_changed.emit()
	return p

func spawn_event_animal(def_id: String, tamed := false) -> Animal:
	## Animal fourni par un événement (bétail égaré, bête apprivoisée…).
	if world == null:
		return null
	var spot := world.free_adjacent(world.cam_start + Vector2i(rng_event.randi_range(-4, 4),
		rng_event.randi_range(-4, 4)))
	if spot == Vector2i(-1, -1):
		spot = world.cam_start
	var a := spawn_animal(def_id, spot)
	a.tamed = tamed
	if tamed:
		a.aname = Defs.ANIMAL_NAMES[rng_event.randi() % Defs.ANIMAL_NAMES.size()]
		a.product_cd = tick + 100
	return a

# ---------------------------------------------------------------- bords de carte

func edge_spot(edge_rng: RandomNumberGenerator) -> Vector2i:
	## Un point d'entrée franchissable sur un bord de la carte.
	for i in 40:
		var side := edge_rng.randi() % 4
		var v := Vector2i(edge_rng.randi_range(8, world.w - 9), edge_rng.randi_range(8, world.h - 9))
		match side:
			0:
				v.y = edge_rng.randi_range(3, 8)
			1:
				v.y = world.h - edge_rng.randi_range(4, 9)
			2:
				v.x = edge_rng.randi_range(3, 8)
			3:
				v.x = world.w - edge_rng.randi_range(4, 9)
		if world.walkable(v):
			return v
	return Vector2i(-1, -1)

func silver_count() -> int:
	return trade.silver_count()

func take_silver(amount: int) -> int:
	return trade.take_silver(amount)

func add_silver(amount: int) -> void:
	trade.add_silver(amount)

func take_items_global(item_id: String, count: int) -> int:
	return trade.take_items_global(item_id, count)

func spawn_caravan() -> void:
	trade.spawn_caravan()

func _on_caravan_despawned(c: Caravan) -> void:
	caravans.erase(c)
	if is_selected(c):
		selected = null
		selection_changed.emit()
	c.queue_free()
	stats_changed.emit()

func trading_caravan() -> Caravan:
	return trade.trading_caravan()

func buy_from_caravan(c: Caravan, item_id: String, count: int) -> int:
	return trade.buy_from_caravan(c, item_id, count)

func sell_to_caravan(c: Caravan, item_id: String, count: int) -> int:
	return trade.sell_to_caravan(c, item_id, count)

func buy_animal_from_caravan(c: Caravan, index: int) -> Animal:
	return trade.buy_animal_from_caravan(c, index)

func call_orbital_trader() -> bool:
	return trade.call_orbital_trader()

# ---------------------------------------------------------------- renforts alliés

func spawn_allies(count: int) -> void:
	raid_dir.spawn_allies(count)

func _on_ally_gone(a: Raider) -> void:
	allies.erase(a)
	if is_selected(a):
		selected = null
		selection_changed.emit()
	a.queue_free()
	stats_changed.emit()

func _on_visitor_despawned(v: Visitor) -> void:
	visitors.erase(v)
	if is_selected(v):
		selected = null
		selection_changed.emit()
	# la quête d'hospitalité garde la trace du départ
	if quests != null:
		for q in quests.active:
			if q.type == "hospitality":
				for r in q.refs:
					if r.vid == v.id:
						r.left = true
						r.starved = r.starved or v.starved_once
	v.queue_free()
	stats_changed.emit()

func toggle_draft(p: Pawn) -> void:
	squad.toggle_draft(p)

func drafted_pawns() -> Array[Pawn]:
	return squad.drafted_pawns()

func draft_squad(enable := true) -> void:
	squad.draft_squad(enable)

func draft_squad_order(tile: Vector2i) -> Pawn:
	return squad.draft_squad_order(tile)

func recruit_prisoner(r: Raider, recruiter: Pawn = null) -> bool:
	return squad.recruit_prisoner(r, recruiter)

func execute_prisoner(r: Raider) -> void:
	squad.execute_prisoner(r)

func sell_prisoner_to_caravan(c: Caravan, r: Raider) -> int:
	return squad.sell_prisoner_to_caravan(c, r)

func ransom_prisoner(r: Raider) -> int:
	return squad.ransom_prisoner(r)

func release_prisoner(r: Raider) -> void:
	squad.release_prisoner(r)

func install_bionic_on(p: Pawn, part := "") -> String:
	return squad.install_bionic_on(p, part)

func equip_outfit_from_stock(p: Pawn) -> int:
	return squad.equip_outfit_from_stock(p)

# ---------------------------------------------------------------- effets visuels

func spawn_float_text(world_px: Vector2, text: String, color := Color.WHITE) -> void:
	var ft := FloatText.new(text, color)
	ft.position = world_px
	add_child(ft)

func spawn_tracer(from_px: Vector2, to_px: Vector2, color := Color(1.0, 0.93, 0.55)) -> void:
	var t := Tracer.new(from_px, to_px, color)
	add_child(t)

func spawn_explosion(center_px: Vector2, radius_px := 32.0) -> void:
	var e := Explosion.new(center_px, radius_px)
	add_child(e)

func _on_animal_died(a: Animal) -> void:
	animals.erase(a)
	if is_selected(a):
		selected = null
		selection_changed.emit()
	a.queue_free()

# ---------------------------------------------------------------- sélection

func select(obj) -> void:
	selection.select(obj)

func select_add(p: Pawn) -> void:
	selection.select_add(p)

func deselect() -> void:
	selection.deselect()

func is_selected(obj) -> bool:
	return selection.is_selected(obj)

# ---------------------------------------------------------------- temps

func hour() -> float:
	return fmod(6.0 + float(tick) / Defs.TICKS_PER_HOUR, 24.0)

func day() -> int:
	return 1 + int((tick + 6.0 * Defs.TICKS_PER_HOUR) / Defs.TICKS_PER_DAY)

## Quadrimestre de l'année (0..3) : 4 saisons de 15 jours.
func quarter() -> int:
	return clampi(floori(float(day() - 1) / float(Defs.DAYS_PER_SEASON)), 0, 3)

## Saison courante : 0 = printemps, 1 = été, 2 = automne, 3 = hiver.
func season() -> int:
	return quarter()

func season_name() -> String:
	return Defs.SEASONS[quarter()]

func date_string() -> String:
	var h := hour()
	var wname := weather_sys.name() if weather_sys != null else ""
	return "Jour %d — %s — %02dh%02d%s" % [day(), season_name(), int(h),
		int(fmod(h, 1.0) * 60.0), (" — " + wname) if not wname.is_empty() else ""]

func ambient_temp() -> float:
	return climate.ambient_temp()

func felt_temp(p: Pawn) -> float:
	return climate.felt_temp(p)

func reset_thermal_caches() -> void:
	climate.reset_thermal_caches()

func insulation(p: Pawn) -> float:
	return climate.insulation(p)

func _climate_tick() -> void:
	climate._climate_tick()

func _disease_tick() -> void:
	climate._disease_tick()

func trigger_flu_outbreak(count := 1) -> int:
	return climate.trigger_flu_outbreak(count)

func trigger_plague_outbreak(count := 1) -> int:
	return climate.trigger_plague_outbreak(count)

func set_speed(s: int) -> void:
	speed = clampi(s, 0, 3)
	speed_changed.emit()

func set_default_speed(s: int) -> void:
	default_speed = clampi(s, 1, 3)

func set_audio_volume(pct: float) -> void:
	audio_volume = clampf(pct, 0.0, 100.0)
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, audio_volume <= 0.5)
		if audio_volume > 0.5:
			AudioServer.set_bus_volume_db(bus, linear_to_db(audio_volume / 100.0))

# ---------------------------------------------------------------- historique & statistiques (vague 8)

func log_event(text: String, type := "info", tag := "") -> void:
	## Enregistre un événement daté dans l'anneau d'historique (500 entrées max).
	## `tag` optionnel : déclenche les leçons contextuelles (learning helper).
	var entry := {"tick": tick, "text": text, "type": type}
	history.append(entry)
	if history.size() > 500:
		history.remove_at(0)
	history_logged.emit(entry)
	_check_lessons(type, tag)

# ---------------------------------------------------------------- learning helper (vague 14)

func _check_lessons(type: String, tag: String) -> void:
	## Débloque la première fois les leçons dont la clé correspond au type
	## d'événement ou au tag fourni.
	for l in Defs.LESSONS:
		var lid: String = l.id
		if lessons_seen.has(lid):
			continue
		var on: String = l.get("on", "")
		if on != type and (tag.is_empty() or on != tag):
			continue
		lessons_seen[lid] = true
		lesson_queue.append(lid)
		if active_lesson.is_empty():
			active_lesson = lesson_queue.pop_front()
			lesson_unlocked.emit(current_lesson())

func current_lesson() -> Dictionary:
	if active_lesson.is_empty():
		return {}
	for l in Defs.LESSONS:
		if l.id == active_lesson:
			return l
	return {}

func dismiss_lesson() -> void:
	## Ferme la leçon affichée et présente la suivante en attente.
	if not lesson_queue.is_empty():
		active_lesson = lesson_queue.pop_front()
		lesson_unlocked.emit(current_lesson())
	else:
		active_lesson = ""
		lesson_unlocked.emit({})

func record_stats_point() -> void:
	## Échantillonne nourriture, population, trésorerie et réputation (toutes les 6 h).
	if world == null:
		return
	var rc := resource_counts()
	var gw := 0.0
	if factions != null:
		var ids := ["tribe", "merchants", "empire"]
		for fid in ids:
			gw += float(factions.goodwill.get(fid, 0.0))
		gw /= float(ids.size())
	var pop := 0
	for p in pawns:
		if not p.dead:
			pop += 1
	stats_history.append({
		"tick": tick,
		"food": int(rc.get("food", 0)),
		"pop": pop,
		"silver": silver_count(),
		"goodwill": roundi(gw),
	})
	if stats_history.size() > 240:
		stats_history.remove_at(0)

# ---------------------------------------------------------------- ressources (UI)

func resource_counts() -> Dictionary:
	if world == null:
		return {}
	var food := 0
	for id in [Defs.RICE, Defs.POTATO, Defs.CORN, Defs.BERRIES, Defs.MEAT,
			Defs.MILK, Defs.EGG, Defs.MEAL, Defs.SURVIVAL, Defs.FINE_MEAL, Defs.LUXURY_MEAL]:
		food += world.total_item(id)
	return {
		Defs.WOOD: world.total_item(Defs.WOOD),
		Defs.STONE: world.total_item(Defs.STONE),
		Defs.STEEL: world.total_item(Defs.STEEL),
		Defs.MED: world.total_item(Defs.MED),
		"food": food,
	}
