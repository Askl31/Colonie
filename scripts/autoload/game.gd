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
var selected = null
var selected_pawns: Array[Pawn] = []   # vague 10 : sélection multiple en draft
var pawn_seq := 1
var animal_seq := 1
var raider_seq := 1
var caravan_seq := 1
var visitor_seq := 1
var next_raid_tick := -1
var raid_count := 0
var next_caravan_tick := -1
var orbital_drop_tick := -1     # pod de largage du marchand orbital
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
	selected = null
	selected_pawns.clear()
	reset_thermal_caches()
	tick = 0
	speed = clampi(default_speed, 1, 3)
	acc = 0.0
	history.clear()
	stats_history.clear()
	outfits = Defs.OUTFITS.duplicate(true)
	raider_seq = 1
	raid_count = 0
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
	orbital_drop_tick = -1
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
	_spawn_fauna()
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
	## Crée un animal (faune, reproduction, achat, événements) : RNG propre
	## dérivé du seed et de l'id, signal câblé, ajouté au monde.
	var a := Animal.new()
	a.id = animal_seq
	animal_seq += 1
	a.def_id = def_id
	a.pos = Vector2(v.x + 0.5, v.y + 0.5)
	a.rng = make_rng("anim%d" % a.id)
	if baby:
		a.baby = true
		a.age_days = 0.0
		a.hp = a.def().hp * 0.5
	a.died.connect(_on_animal_died)
	add_child(a)
	animals.append(a)
	# le _ready d'Animal écrase hp depuis la def : restaurer APRÈS add_child
	if baby:
		a.baby = true
		a.age_days = 0.0
		a.hp = a.def().hp * 0.5
	return a

func _spawn_fauna() -> void:
	## Mix de départ par biome (mêmes tirages par animal : 2 positions + 1
	## espèce ; les branches jungle/toundra conservent leur randf court-circuité).
	var temperate: Array[String] = ["deer", "deer", "deer", "rabbit", "rabbit", "rabbit", "fox", "boar"]
	var jungle: Array[String] = ["deer", "deer", "boar", "boar", "chicken", "rabbit"]
	var tundra: Array[String] = ["rabbit", "rabbit", "rabbit", "muskox", "wolf", "fox"]
	var desert: Array[String] = ["rabbit", "camel"]
	var arid: Array[String] = ["rabbit", "rabbit", "boar", "camel"]
	var kinds: Array[String] = temperate
	if biome == Defs.BIOME_JUNGLE:
		kinds = jungle
	elif biome == Defs.BIOME_TUNDRA:
		kinds = tundra
	elif biome == Defs.BIOME_DESERT:
		kinds = desert
	elif biome == Defs.BIOME_ARID:
		kinds = arid
	var total: int = Defs.BIOMES.get(biome, Defs.BIOMES[Defs.BIOME_TEMPERATE]).gen.fauna
	for i in total:
		var placed := false
		for attempt in 40:
			var v := Vector2i(rng.randi_range(4, world.w - 5), rng.randi_range(4, world.h - 5))
			if world.walkable(v) and v.distance_to(world.cam_start) > 15.0:
				var a := Animal.new()
				a.id = animal_seq
				animal_seq += 1
				a.rng = make_rng("anim%d" % a.id)
				# la jungle abrite plus de gros gibier, la toundra plus de lapins
				if biome == Defs.BIOME_JUNGLE and rng.randf() < 0.4:
					a.def_id = "deer"
				elif biome == Defs.BIOME_TUNDRA and rng.randf() < 0.5:
					a.def_id = "rabbit"
				else:
					a.def_id = kinds[rng.randi() % kinds.size()]
				a.pos = Vector2(v.x + 0.5, v.y + 0.5)
				a.died.connect(_on_animal_died)
				add_child(a)
				animals.append(a)
				placed = true
				break
		if not placed:
			break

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
		_fires_tick()
		DefenseSystem.popper_tick()   # vague 13 : éteigneurs à mousse
		DefenseSystem.smoke_tick()
		DefenseSystem.calls_tick()
		if world.rooms_dirty:
			world.recompute_rooms()   # vague 11 : salles (murs/portes changés)
		if tick % 120 == 0:
			_plants_tick()   # cadence 2 min : croissance ×2 par passe (linéaire)
	if tick % 120 == 0:
		_climate_tick()
		_deep_tick()   # vague 12 : scanners, pompe à humidité, sites miniers
	if tick % 600 == 0:
		_animals_slow_tick()
	if tick % 1200 == 0:
		_breeding_tick()
	if tick % 500 == 0 and weather_sys != null:
		weather_sys.tick()
	if tick % 600 == 0 and world_map != null:
		world_map.tick()
	if tick % 600 == 0 and events != null:
		events.tick()   # vague 14 : événements aléatoires du conteur
	if tick % 600 == 0 and infestation != null:
		infestation.tick()
		if tick >= 12 * Defs.TICKS_PER_DAY:
			var roll := rng_event.randf()
			if roll < 0.0007:
				infestation.spawn_infestation()
			elif roll < 0.0011:
				start_mech_ship()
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
	if tick >= next_raid_tick:
		start_raid()
	if tick >= next_caravan_tick:
		spawn_caravan()
	if tick % 600 == 0 and quests != null:
		quests.tick()
	if orbital_drop_tick > 0 and tick >= orbital_drop_tick:
		orbital_drop_tick = -1
		_orbital_drop()
	if tick % 250 == 0:
		if social != null:
			social.tick()
		_disease_tick()   # vague 14 : contagion des maladies
		stats_changed.emit()
	if tick % STATS_SAMPLE_TICKS == 0:
		record_stats_point()

func _deep_tick() -> void:
	## Vague 12 : scanners (révèlent les filons / les gisements lointains) et
	## pompe à humidité (assèche eau et marais dans son rayon). Appelé toutes
	## les 120 ticks : coût O(bâtiments électriques), pas O(carte).
	if power == null or world == null or power.powered.is_empty():
		return
	for idx in power.powered:
		if not power.powered[idx]:
			continue
		var b: Building = world.buildings.get(idx)
		if b == null or b.blueprint:
			continue
		var v := world.xy(idx)
		match b.def_id:
			Defs.B_GROUND_SCANNER:
				if world.reveal_deep_near(v, 8) > 0:
					toast_requested.emit("Le scanner géologique a repéré un filon profond.")
			Defs.B_MOISTURE_PUMP:
				world.drain_near(v, 7, 1)
			Defs.B_LONG_SCANNER:
				if world_map != null and world_map.active_mining_sites() < 2:
					if world_map.add_mining_site(rng_event):
						toast_requested.emit("Le scanner longue portée a localisé un gisement minier.")

func is_greenhouse_tile(v: Vector2i) -> bool:
	## Serre chauffée : tuile abritée avec un chauffage alimenté dans un rayon de 5 tuiles.
	if world == null or power == null or not world.is_sheltered(v):
		return false
	for spot in _temp_spots():
		if spot.delta > 0.0 and spot.delta < 10.0:  # chauffage électrique (+9 °C)
			if v.distance_to(world.xy(spot.idx)) <= 5.0:
				return true
	return false

func _plants_tick() -> void:
	## Croissance : appelé tous les 120 ticks (l'incrément est ×120, la
	## vitesse reste identique — c'est le seul gros scan O(plantes)).
	var crop_mult: float = research.crop_growth_mult() if research != null else 1.0
	var amb := ambient_temp()
	if world.shelter_dirty:
		world.recompute_shelter()
	# Tuiles de serre de la passe : abritées et à ≤ 5 tuiles d'un chauffage
	# branché — précalculées une fois (le test par plante était O(cultures ×
	# chauffages), cf. is_greenhouse_tile pour la sémantique exacte).
	var greenhouse := {}
	if power != null:
		for spot in _temp_spots():
			if spot.delta > 0.0 and spot.delta < 10.0:
				var sv := world.xy(spot.idx)
				for dy in range(-5, 6):
					for dx in range(-5, 6):
						if dx * dx + dy * dy > 25:
							continue   # disque euclidien (distance_to <= 5.0)
						var t: Vector2i = sv + Vector2i(dx, dy)
						if world.in_bounds(t) and world.is_sheltered(t):
							greenhouse[world.idx_of(t)] = true
	# tables de passe (8 espèces, 6 terrains) : plus aucun lookup Dictionary
	# par plante dans la boucle chaude (~5000 plantes × 500 passes/jour)
	var fert_of := []            # terrain id -> fertilité
	for t in Defs.T:
		fert_of.append(Defs.T[t].fert)
	var per_pass := {}            # def_id -> 120.0 / (days * TICKS_PER_DAY)
	var crop_ids := {}
	for d in Defs.PLANTS:
		per_pass[d] = 120.0 / (Defs.PLANTS[d].days * Defs.TICKS_PER_DAY)
		if Defs.PLANTS[d].kind == "crop":
			crop_ids[d] = true
	var hydro_set := power.hydro if power != null else {}
	for idx in world.plants:
		var p: Plant = world.plants[idx]
		if p.growth >= 1.0:
			continue
		var rate := 1.0
		var is_crop: bool = crop_ids.has(p.def_id)
		if crop_mult > 1.0 and is_crop:
			rate = crop_mult
		var fert: float = fert_of[world.terrain[idx]]
		# vague 5 : bassin hydroponique alimenté — hors-sol, fertile et
		# insensible à la météo de croissance (×1.5)
		if hydro_set.has(idx):
			fert = 1.2
			rate = maxf(rate, 1.5)
		elif is_crop:
			if greenhouse.has(idx):
				rate = maxf(rate, 1.35)
			elif amb < 2.0:
				rate *= 0.25
		p.growth += fert * rate * per_pass[p.def_id]
		var stage := clampi(int(p.growth * 4.0), 0, 4)
		if stage != p.last_stage:
			p.last_stage = stage
			world.dirty[idx] = true

func _fires_tick() -> void:
	## Propagation et dégâts des incendies (appelé tous les 60 ticks).
	if world.fires.is_empty():
		return
	var to_extinguish: Array[int] = []
	for idx in world.fires.keys():
		var v := world.xy(idx)
		# la flamme consume la tuile
		var p: Plant = world.plant_at(v)
		if p != null:
			if Game.rng_event.randf() < 0.35:
				world.remove_plant(v)
				world.fires[idx] -= 600  # le feu s'affaiblit en détruisant
		var b: Building = world.building_at(v)
		if b != null and not b.blueprint:
			world.damage_building(v, 14.0)
			if not world.buildings.has(idx):
				world.fires[idx] -= 900
		# propagation aux voisins inflammables
		if world.fires.size() < 20 and Game.rng_event.randf() < 0.10:
			for d in GWorld.DIRS8:
				var n: Vector2i = v + d
				if world.in_bounds(n) and world.flammable_at(n) \
						and not world.fires.has(world.idx_of(n)):
					world.ignite(n, 3600)
					break
		world.fires[idx] -= 60
		if world.fires[idx] <= 0:
			to_extinguish.append(idx)
	for idx in to_extinguish:
		world.fires.erase(idx)
		world.dirty[idx] = true

func _animals_slow_tick() -> void:
	## Passe lente des animaux (600 ticks) : câlins des animaux de compagnie,
	## événement « bêtes enragées » en mid-game.
	for a in animals:
		if a.dead or not a.tamed:
			continue
		if a.try_nuzzle():
			break
	# meute enragée : après le jour 10, de temps en temps, des prédateurs
	# assoiffés de sang surgissent près de la colonie
	if tick >= 10 * Defs.TICKS_PER_DAY and rng_event.randf() < 0.0015:
		_manhunter_pack()

func _manhunter_pack() -> void:
	## 2-3 loups ou ours enragés fondent sur la colonie.
	var w := self.world
	if w == null:
		return
	var kinds := ["wolf", "wolf", "wolf", "bear"]
	var pack: Array[Animal] = []
	var size := clampi(2 + floori(float(day()) / 12.0), 2, 4)
	for i in size:
		# un point d'entrée à 14-20 tuiles du camp
		var v := Vector2i(-1, -1)
		for attempt in 50:
			var ang := rng_event.randf() * TAU
			var dist := rng_event.randi_range(14, 20)
			var c := w.cam_start + Vector2i(roundi(cos(ang) * dist), roundi(sin(ang) * dist))
			if w.in_bounds(c) and w.walkable(c):
				v = c
				break
		if v == Vector2i(-1, -1):
			continue
		var a := spawn_animal(kinds[rng_event.randi() % kinds.size()], v)
		a.manhunter = true
		a.food = 0.0
		pack.append(a)
	if pack.is_empty():
		return
	for p in pawns:
		if not p.dead:
			p.add_thought("manhunter_fear", 1.0)
	toast_requested.emit("Des bêtes enragées (%d) fondent sur la colonie ! Protégez le bétail !"
		% pack.size())
	stats_changed.emit()

func _breeding_tick() -> void:
	## Reproduction (1200 ticks) : deux adultes apprivoisés d'une même espèce
	## → une portée. Plafond de bétail pour éviter l'explosion démographique.
	var tamed_count := 0
	for a in animals:
		if not a.dead and a.tamed:
			tamed_count += 1
	if tamed_count >= 40:
		return
	# une seule espèce candidate par passe (tirée au sort)
	var species: Array[String] = []
	for a in animals:
		if a.dead or not a.tamed or a.baby:
			continue
		if a.def_id in species:
			continue
		if a.def().get("breed", {}).is_empty():
			continue
		species.append(a.def_id)
	if species.is_empty():
		return
	var pick: String = species[rng_event.randi() % species.size()]
	var adults: Array[Animal] = []
	for a in animals:
		if not a.dead and a.tamed and not a.baby and a.def_id == pick \
				and a.pregnant_until < 0:
			adults.append(a)
	if adults.size() < 2:
		return
	if rng_event.randf() > 0.22:
		return
	var mother: Animal = adults[rng_event.randi() % adults.size()]
	mother.pregnant_until = tick + int(float(mother.def().breed.gestation) * 0.55 * Defs.TICKS_PER_DAY)
	toast_requested.emit("%s est pleine — la naissance approche."
		% mother.display_name())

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

## Courbe de points de menace du conteur (vague 14) : monte avec les jours et
## chaque raid passé. Pilote la taille des raids et la pression générale.
func threat_points() -> float:
	var st: Dictionary = Defs.STORYTELLERS.get(storyteller, Defs.STORYTELLERS["equilibre"])
	return float(day()) * float(st.threat_ramp) + float(raid_count) * float(st.threat_step)

## Taille d'un raid automatique selon le conteur et les points de menace.
func raid_size() -> int:
	var st: Dictionary = Defs.STORYTELLERS.get(storyteller, Defs.STORYTELLERS["equilibre"])
	return clampi(int(round((2.0 + float(day()) / 5.0) * float(st.size_scale))), 2, 18)

func start_raid(force_size := -1, raid_type := "") -> void:
	if world == null:
		return
	var size := force_size if force_size > 0 else raid_size()
	var rtype := raid_type
	if rtype.is_empty():
		if force_size > 0 or day() < 10 or raid_count < 2:
			rtype = "melee"
		else:
			var pool := ["melee", "snipers", "sappers", "siege", "drop_pods"]
			rtype = pool[rng_event.randi() % pool.size()]
	# point d'entrée : près du camp si pods de largage, sinon un bord franchissable
	var edge := Vector2i(-1, -1)
	if rtype == "drop_pods":
		for attempt in 40:
			var ang := rng_event.randf() * TAU
			var dist := rng_event.randi_range(9, 15)
			var c := world.cam_start + Vector2i(roundi(cos(ang) * dist), roundi(sin(ang) * dist))
			if world.in_bounds(c) and world.walkable(c):
				edge = c
				break
	if edge == Vector2i(-1, -1):
		for i in 40:
			var side := rng.randi() % 4
			var v := Vector2i(rng.randi_range(8, world.w - 9), rng.randi_range(8, world.h - 9))
			match side:
				0:
					v.y = rng.randi_range(3, 8)
				1:
					v.y = world.h - rng.randi_range(4, 9)
				2:
					v.x = rng.randi_range(3, 8)
				3:
					v.x = world.w - rng.randi_range(4, 9)
			if world.walkable(v):
				edge = v
				break
	if edge == Vector2i(-1, -1):
		# aucun bord franchissable : on ne compte pas le raid et on retente
		# dans quelques heures de jeu (sinon sim_tick le rappelle à chaque tick)
		next_raid_tick = tick + RETRY_DELAY_TICKS
		return
	raid_count += 1
	if rtype == "drop_pods":
		spawn_explosion(Vector2(edge.x + 0.5, edge.y + 0.5) * Defs.TILE, 26.0)
	# faction des attaquants : la première hostile (pirates par défaut)
	var raid_faction := "pirates"
	for fid in factions.hostile_factions():
		raid_faction = fid
		break
	var sniper_weapons := [Defs.W_BOW, Defs.W_CROSSBOW, Defs.W_PISTOL, Defs.W_RIFLE, Defs.W_SNIPER]
	for i in size:
		var r := Raider.new()
		r.id = raider_seq
		raider_seq += 1
		r.faction = raid_faction
		r.role = rtype if rtype != "drop_pods" else "melee"
		if rtype == "snipers":
			r.weapon = sniper_weapons[rng_event.randi() % sniper_weapons.size()]
		elif rtype == "sappers" and i < maxi(1, floori(float(size) / 2.0)):
			r.explosives = 2
		elif rtype == "siege":
			r.siege_until = tick + 2 * Defs.TICKS_PER_DAY
			r.mortar_cd = tick + 250 + i * 90
			r.weapon = Defs.W_PISTOL
		r.pos = Vector2(edge.x + 0.5 + rng.randf_range(-1.5, 1.5),
				edge.y + 0.5 + rng.randf_range(-1.5, 1.5))
		r.spawn_edge = edge
		r.died.connect(_on_raider_died)
		add_child(r)
		raiders.append(r)
	# prochaine vague : intervalle du conteur (Équilibré : 3 à 5 jours)
	var st: Dictionary = Defs.STORYTELLERS.get(storyteller, Defs.STORYTELLERS["equilibre"])
	next_raid_tick = tick + rng.randi_range(int(st.gap[0]), int(st.gap[1])) * Defs.TICKS_PER_DAY
	if rtype == "siege":
		for p: Pawn in pawns:
			if not p.dead:
				p.add_thought("siege_fear", 1.0)
	stats_changed.emit()
	raid_changed.emit()
	var tname: String = Defs.RAID_TYPES.get(rtype, {}).get("name", "Assaut")
	var msg := "RAID (%s) : %d pillards de %s !" % [tname, size, Defs.FACTIONS[raid_faction].name]
	toast_requested.emit(msg)
	log_event(msg, "raid")

func start_mech_ship(center := Vector2i(-1, -1), count := 3) -> Vector2i:
	## Événement mid-game : un vaisseau mécanoïde défectueux largue des automates.
	if world == null:
		return Vector2i(-1, -1)
	var spot := center
	if spot == Vector2i(-1, -1) or not world.walkable(spot):
		for attempt in 60:
			var ang := rng_event.randf() * TAU
			var dist := rng_event.randi_range(14, 24)
			var c := world.cam_start + Vector2i(roundi(cos(ang) * dist), roundi(sin(ang) * dist))
			if world.in_bounds(c) and world.walkable(c):
				spot = c
				break
	if spot == Vector2i(-1, -1):
		return Vector2i(-1, -1)
	spawn_explosion(Vector2(spot.x + 0.5, spot.y + 0.5) * Defs.TILE, 30.0)
	for i in count:
		var r := Raider.new()
		r.id = raider_seq
		raider_seq += 1
		r.mech = true
		r.mech_type = "lancer" if i % 2 == 1 else "scyther"
		r.faction = "pirates"
		r.pos = Vector2(spot.x + 0.5 + rng_event.randf_range(-1.2, 1.2),
			spot.y + 0.5 + rng_event.randf_range(-1.2, 1.2))
		r.spawn_edge = spot
		r.died.connect(_on_raider_died)
		add_child(r)
		raiders.append(r)
	toast_requested.emit("ALERTE : un vaisseau mécanoïde s'écrase près du camp !")
	log_event("Vaisseau mécanoïde écrasé près du camp (%d automates) !" % count, "raid")
	stats_changed.emit()
	raid_changed.emit()
	return spot

func trigger_ancient_danger(t: Vector2i) -> void:
	## Réveille une menace ancienne autour d'un sarcophage fouillé.
	if world == null:
		return
	if rng_event.randf() < 0.5:
		var r := Raider.new()
		r.id = raider_seq
		raider_seq += 1
		r.mech = true
		r.mech_type = "scyther"
		r.faction = "pirates"
		r.pos = Vector2(t.x + 0.5, t.y + 0.5)
		r.spawn_edge = t
		r.died.connect(_on_raider_died)
		add_child(r)
		raiders.append(r)
		toast_requested.emit("Un faucheur mécanoïde ancien se réveille !")
	else:
		for kind in ["spelopede", "megaspider"]:
			var spot := world.free_adjacent(t)
			if spot != Vector2i(-1, -1):
				var ins := spawn_animal(kind, spot)
				ins.manhunter = true
				ins.food = 10.0
		toast_requested.emit("Des insectes anciens surgissent des décombres !")
	stats_changed.emit()
	raid_changed.emit()

func _on_raider_died(r: Raider) -> void:
	raiders.erase(r)
	if is_selected(r):
		selected = null
		selection_changed.emit()
	r.queue_free()
	stats_changed.emit()
	raid_changed.emit()

func raid_active() -> bool:
	for r in raiders:
		if not r.dead and not r.fleeing and not r.surrendered and not r.friendly:
			return true
	return false

# ---------------------------------------------------------------- événements (vague 14)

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

# ---------------------------------------------------------------- argent

func silver_count() -> int:
	## Trésorerie de la colonie (piles d'argent au sol/stock).
	return world.total_item(Defs.SILVER)

func take_silver(amount: int) -> int:
	## Retire de l'argent des piles de la colonie ; renvoie le retrait effectif.
	return take_items_global(Defs.SILVER, amount)

func add_silver(amount: int) -> void:
	## Verse de l'argent près du camp (les manœuvres le rangeront).
	world.add_item(world.cam_start + Vector2i(rng.randi_range(-2, 2),
		rng.randi_range(-2, 2)), Defs.SILVER, amount)

func take_items_global(item_id: String, count: int) -> int:
	## Retire count unités d'un objet, en puisant dans toutes les piles.
	var left := count
	for idx in world.items.keys():
		if left <= 0:
			break
		for s: ItemStack in world.items[idx]:
			if s.id == item_id and s.n > 0:
				var got: int = world.take_items(world.xy(idx), item_id, left)
				left -= got
				if left <= 0:
					break
	return count - left

# ---------------------------------------------------------------- commerce

func spawn_caravan() -> void:
	## Une caravane marchande se met en route vers la colonie.
	if world == null:
		return
	var faction := "merchants" if rng.randf() < 0.5 else "tribe"
	var edge := edge_spot(rng)
	if edge == Vector2i(-1, -1):
		next_caravan_tick = tick + RETRY_DELAY_TICKS   # nouvel essai plus tard
		return
	var c := Caravan.new()
	c.id = caravan_seq
	caravan_seq += 1
	c.faction = faction
	c.pos = Vector2(edge.x + 0.5, edge.y + 0.5)
	c.spawn_edge = edge
	c.camp_tile = world.cam_start + Vector2i(rng.randi_range(-3, 4), rng.randi_range(2, 5))
	c.gen_stock(rng)
	c.despawned.connect(_on_caravan_despawned)
	add_child(c)
	caravans.append(c)
	next_caravan_tick = tick + rng.randi_range(8, 12) * Defs.TICKS_PER_DAY
	toast_requested.emit("Une caravane de %s arrive !"
		% Defs.FACTIONS[faction].name)
	stats_changed.emit()

func _on_caravan_despawned(c: Caravan) -> void:
	caravans.erase(c)
	if is_selected(c):
		selected = null
		selection_changed.emit()
	c.queue_free()
	stats_changed.emit()

func trading_caravan() -> Caravan:
	## La caravane actuellement en séance d'échange (la plus proche du camp).
	var best: Caravan = null
	var best_d := 1e9
	for c in caravans:
		if not c.is_trading():
			continue
		var d: float = c.tile().distance_squared_to(world.cam_start)
		if d < best_d:
			best_d = d
			best = c
	return best

func buy_from_caravan(c: Caravan, item_id: String, count: int) -> int:
	## Achète jusqu'à count unités : paye en argent, la marchandise tombe
	## près de la caravane (les manœuvres la rangent).
	if c == null or not c.is_trading():
		return 0
	var stack: ItemStack = c.stock_of(item_id)
	if stack == null:
		return 0
	var unit_price := c.price_of(item_id, stack.quality)
	var silver := silver_count()
	var affordable: int = int(minf(count, floor(silver / maxf(0.1, unit_price))))
	if affordable <= 0:
		return 0
	var got: int = c.take_from_stock(item_id, affordable)
	if got <= 0:
		return 0
	var cost := int(ceil(unit_price * got))
	take_silver(cost)
	world.add_item(c.tile() + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1)),
		item_id, got, stack.quality)
	log_event("Achat : %d × %s (-%d argent)." % [got, Defs.ITEMS[item_id].name, cost], "trade")
	stats_changed.emit()
	return got

func sell_to_caravan(c: Caravan, item_id: String, count: int) -> int:
	## Vend jusqu'à count unités du stock de la colonie à la caravane.
	if c == null or not c.is_trading():
		return 0
	var have := world.total_item(item_id)
	var want: int = int(minf(count, have))
	if want <= 0:
		return 0
	var unit_price := c.sale_price(item_id, -1)
	# budget de la caravane
	want = int(minf(want, floor(c.silver / maxf(0.1, unit_price))))
	if want <= 0:
		return 0
	take_items_global(item_id, want)
	c.silver -= unit_price * want
	var gain := int(ceil(unit_price * want))
	add_silver(gain)
	log_event("Vente : %d × %s (+%d argent)." % [want, Defs.ITEMS[item_id].name, gain], "trade")
	stats_changed.emit()
	return want

func buy_animal_from_caravan(c: Caravan, index: int) -> Animal:
	## Achète un animal apprivoisé auprès de la caravane.
	if c == null or not c.is_trading() or index < 0 or index >= c.animals.size():
		return null
	var entry: Dictionary = c.animals[index]
	var price: int = maxi(10, roundi(float(entry.price) * factions.price_mult(c.faction)))
	if silver_count() < price:
		return null
	take_silver(price)
	c.animals.remove_at(index)
	var spot := world.free_adjacent(c.tile())
	if spot == Vector2i(-1, -1):
		spot = c.tile()
	var a := spawn_animal(entry.def_id, spot, false)
	a.tamed = true
	a.aname = Defs.ANIMAL_NAMES[rng_event.randi() % Defs.ANIMAL_NAMES.size()]
	a.product_cd = tick + 100
	toast_requested.emit("Acheté : %s (« %s ») !" % [a.def().name, a.aname])
	log_event("Achat bétail : %s (« %s »)." % [a.def().name, a.aname], "animal")
	stats_changed.emit()
	return a

# ---------------------------------------------------------------- marchand orbital

func call_orbital_trader() -> bool:
	## Appelle un largage orbital (recherche « balise orbitale », 100 argent).
	if research == null or not research.is_done("orbital_beacon"):
		return false
	if silver_count() < 100:
		return false
	if orbital_drop_tick > 0:
		return false
	take_silver(100)
	orbital_drop_tick = tick + Defs.TICKS_PER_DAY
	toast_requested.emit("Balise activée : un marchand orbital répond présent (livraison dans ~1 jour).")
	stats_changed.emit()
	return true

func _orbital_drop() -> void:
	## Le pod de largage laisse des marchandises près du camp.
	var v := world.cam_start + Vector2i(rng.randi_range(-3, 3), rng.randi_range(-3, 3))
	world.add_item(v, Defs.SILVER, rng.randi_range(120, 220))
	for e in [[Defs.STEEL, rng.randi_range(30, 60)], [Defs.MED2, rng.randi_range(4, 9)],
			[Defs.AMMO, rng.randi_range(30, 60)]]:
		world.add_item(v + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1)), e[0], e[1])
	factions.adjust("merchants", 3.0)
	toast_requested.emit("Un pod orbital a livré sa marchandise près du camp !")
	stats_changed.emit()

# ---------------------------------------------------------------- renforts alliés

func spawn_allies(count: int) -> void:
	## Des combattants alliés arrivent par un bord et traquent les pillards.
	var edge := edge_spot(rng)
	if edge == Vector2i(-1, -1):
		return
	for i in count:
		var a := Raider.new()
		a.id = raider_seq
		raider_seq += 1
		a.friendly = true
		a.leave_at = tick + 2 * Defs.TICKS_PER_DAY
		a.pos = Vector2(edge.x + 0.5 + rng.randf_range(-1.0, 1.0),
				edge.y + 0.5 + rng.randf_range(-1.0, 1.0))
		a.spawn_edge = edge
		a.died.connect(_on_ally_gone)
		add_child(a)
		allies.append(a)
	toast_requested.emit("Des renforts alliés arrivent au combat !")
	stats_changed.emit()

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
	draft_changed.emit()
	stats_changed.emit()

func drafted_pawns() -> Array[Pawn]:
	var out: Array[Pawn] = []
	for p in pawns:
		if not p.dead and p.drafted:
			out.append(p)
	return out

func draft_squad(enable := true) -> void:
	## Mobilise ou démobilise toute la sélection (ou tous les colons si aucune multi-sélection).
	var targets: Array[Pawn] = selected_pawns if selected_pawns.size() > 1 else pawns
	for p: Pawn in targets:
		if p.dead:
			continue
		if p.drafted != enable:
			p.drafted = enable
			if p.drafted:
				_interrupt_for_draft(p)
			elif p.job.get("manual", false):
				p.cancel_job()
	draft_changed.emit()
	stats_changed.emit()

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
	for sp: Pawn in selected_pawns:
		if not sp.dead and sp.drafted:
			squad.append(sp)
	if squad.is_empty() and selected is Pawn and not (selected as Pawn).dead and (selected as Pawn).drafted:
		squad.append(selected)
	if squad.is_empty():
		return null
	var primary: Pawn = squad[0]
	var order_target = null
	var order_kind := "move"
	for r in raiders:
		if not r.dead and not r.prisoner and r.tile().distance_to(tile) <= 1:
			order_target = r
			order_kind = "attack"
			break
	if order_target == null:
		for a in animals:
			if not a.dead and a.tile().distance_to(tile) <= 1:
				order_target = a
				order_kind = "attack"
				break
	if order_target == null:
		for o in pawns:
			if o != primary and not o.dead and o.tile().distance_to(tile) <= 1 \
					and o.hp < 99.5 and tick >= o.tended_until:
				order_target = o
				order_kind = "tend"
				break
	if order_target == null and not world.walkable(tile):
		return null
	var offsets := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1),
		Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]
	for i in squad.size():
		var p: Pawn = squad[i]
		var arg = order_target
		if arg == null:
			var dest: Vector2i = tile + offsets[mini(i, offsets.size() - 1)]
			if not world.walkable(dest):
				dest = tile
			arg = dest
		if p.draft_order(order_kind, arg):
			var to_px: Vector2 = (arg.pos if arg is Object else Vector2(arg) + Vector2(0.5, 0.5)) * Defs.TILE
			spawn_tracer(p.pos * Defs.TILE, to_px, Color(0.95, 0.88, 0.35))
	return primary

# ---------------------------------------------------------------- prisonniers

func recruit_prisoner(r: Raider, recruiter: Pawn = null) -> bool:
	## Tente de recruter un prisonnier (nourri + négociation sociale = plus réceptif).
	## Renvoie true s'il rejoint la colonie.
	if r == null or r.dead or not r.prisoner:
		return false
	if tick < r.recruit_until:
		return false
	r.recruit_until = tick + 2 * Defs.TICKS_PER_HOUR  # une tentative toutes les 5 h
	var social_bonus := 0.0
	var neg: Pawn = recruiter
	if neg == null:
		for p: Pawn in pawns:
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
	if rng_event.randf() >= chance:
		return false
	# conversion en colon (l'identité visuelle du pillard est conservée)
	var p := Pawn.new()
	p.id = pawn_seq
	pawn_seq += 1
	p.randomize_look(rng_event)
	p.randomize_personality(rng_event)
	p.shirt = r.shirt
	p.skin = r.skin
	p.hair = r.hair
	p.hair_style = r.hair_style
	p.pos = r.pos
	p.needs = {"food": maxf(50.0, r.food), "rest": 75.0}
	p.add_thought("recruited", 2.0)
	p.pawn_died.connect(_on_pawn_died)
	add_child(p)
	pawns.append(p)
	var was_selected: bool = is_selected(r)
	r.die(false)
	if was_selected:
		select(p)
	log_event("Prisonnier recruté : %s rejoint la colonie !" % p.pname, "info")
	stats_changed.emit()
	draft_changed.emit()
	return true

func execute_prisoner(r: Raider) -> void:
	## Exécute un prisonnier (libère le lit, pèse sur le moral).
	if r == null or r.dead or not r.prisoner:
		return
	r.die(false)
	for p: Pawn in pawns:
		if not p.dead:
			p.add_thought("executed_prisoner", 1.5)
	toast_requested.emit("Un prisonnier a été exécuté.")
	log_event("Un prisonnier a été exécuté.", "death")
	stats_changed.emit()

func sell_prisoner_to_caravan(c: Caravan, r: Raider) -> int:
	## Vend un prisonnier à une caravane contre de l'argent.
	if c == null or not c.is_trading() or r == null or r.dead or not r.prisoner:
		return 0
	var price := maxi(80, roundi(140.0 / factions.price_mult(c.faction)))
	add_silver(price)
	r.die(false)
	for p: Pawn in pawns:
		if not p.dead:
			p.add_thought("sold_prisoner", 1.2)
	toast_requested.emit("Prisonnier vendu à la caravane (+%d argent)." % price)
	log_event("Prisonnier vendu à une caravane (+%d argent)." % price, "trade")
	stats_changed.emit()
	return price

func ransom_prisoner(r: Raider) -> int:
	## Libère un prisonnier contre rançon (+argent et opinion de sa faction).
	if r == null or r.dead or not r.prisoner:
		return 0
	var ransom := 75
	add_silver(ransom)
	if factions != null and Defs.FACTIONS.has(r.faction):
		factions.adjust(r.faction, 8.0)
	release_prisoner(r)
	toast_requested.emit("Prisonnier rançonné (+%d argent)." % ransom)
	log_event("Prisonnier libéré contre rançon (+%d argent)." % ransom, "trade")
	stats_changed.emit()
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
	stats_changed.emit()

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
	selected = obj
	selected_pawns.clear()
	if obj is Pawn and not obj.dead:
		selected_pawns.append(obj)
	selection_changed.emit()

func select_add(p: Pawn) -> void:
	## Sélection multiple (Shift+Clic) pour commander une escouade en draft.
	if p == null or p.dead:
		return
	if selected_pawns.has(p):
		selected_pawns.erase(p)
	else:
		selected_pawns.append(p)
	selected = selected_pawns[0] if not selected_pawns.is_empty() else null
	selection_changed.emit()

func deselect() -> void:
	selected = null
	selected_pawns.clear()
	selection_changed.emit()

func is_selected(obj) -> bool:
	## Comparaison sûre avec `selected` : quand le joueur a cliqué sur une
	## tuile, `selected` est un Vector2i et « Vector2i == Object » plante
	## en GDScript (erreur runtime). `null` reste comparable à tout.
	return selected is Object and selected == obj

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

# ---------------------------------------------------------------- climat (vague 4)

## Température ambiante : moyenne du biome pour la saison + courbe jour/nuit
## (fraîche à l'aube, chaude en après-midi) + écart de la météo courante.
func ambient_temp() -> float:
	var b: Dictionary = Defs.BIOMES.get(biome, Defs.BIOMES[Defs.BIOME_TEMPERATE])
	var base: float = b.temp[quarter()]
	var curve := 6.0 * sin(PI * (hour() - 4.0) / 14.0)
	var woff := weather_sys.temp_offset() if weather_sys != null else 0.0
	# vague 14 : un hiver volcanique refroidit toute la carte
	if events != null and events.is_active("volcanic_winter"):
		woff -= 8.0
	return base + curve + woff

## Température ressentie par un colon : abri (murs proches), feu de camp,
## chauffage ou climatisation branchée réchauffent/refroidissent, les
## vêtements isolent du froid.
func felt_temp(p: Pawn) -> float:
	var t := ambient_temp()
	if world.is_sheltered(p.tile()):
		t += 5.0
	for spot in _temp_spots():
		# le cache peut référencer un bâtiment démonté depuis : vérifier
		if world.buildings.has(spot.idx) and world.xy(spot.idx).distance_to(p.tile()) <= 4:
			t += spot.delta
	# vague 15 : une ventilation alimentée relaie les appareils de température
	# à travers les murs (delta ×0.75 autour du vent, rayon 4)
	for vi in _vent_indices():
		var vv := world.xy(vi)
		if vv.distance_to(p.tile()) > 4.0:
			continue
		for spot in _temp_spots():
			if not world.buildings.has(spot.idx):
				continue
			var st := world.xy(spot.idx)
			if st.distance_to(p.tile()) <= 4.0:
				continue   # déjà compté par le rayon direct
			if st.distance_to(vv) <= 4.0:
				t += spot.delta * 0.75
	return t

var _vent_cache: Array[int] = []
var _vent_cache_tick := -1000000

func reset_thermal_caches() -> void:
	## Invalide les caches ventilation/chaleur (nouvelle partie, chargement).
	_vent_cache.clear()
	_vent_cache_tick = -1000000
	_warm_cache.clear()
	_warm_cache_tick = -1

func _vent_indices() -> Array[int]:
	## Bâtiments de ventilation alimentés (cache 300 ticks).
	if tick - _vent_cache_tick > 300 or _vent_cache_tick < 0:
		_vent_cache_tick = tick
		_vent_cache.clear()
		if power != null:
			for idx in world.buildings:
				var b: Building = world.buildings[idx]
				if not b.blueprint and b.def().get("vent", false) and power.is_on(idx):
					_vent_cache.append(idx)
	return _vent_cache

## Isolation thermique portée (somme des vêtements).
func insulation(p: Pawn) -> float:
	var sum := 0.0
	for slot in p.apparel:
		var a: Dictionary = p.apparel[slot]
		if a.get("hp", 0.0) > 0.0:
			sum += Defs.APPAREL.get(a.get("id", ""), {}).get("insulate", 0.0)
	return sum

var _warm_cache: Array[Dictionary] = []
var _warm_cache_tick := -1

## Tuiles des sources thermiques — cache 300 ticks. Feu de camp +12 °C,
## chauffage branché +9 °C, climatisation branchée −9 °C (vague 5).
func _temp_spots() -> Array[Dictionary]:
	if tick - _warm_cache_tick > 300 or _warm_cache_tick < 0:
		_warm_cache_tick = tick
		_warm_cache.clear()
		for idx in world.buildings:
			var b: Building = world.buildings[idx]
			if b.blueprint:
				continue
			if b.def().get("fire", false):
				_warm_cache.append({"idx": idx, "delta": 12.0})
			elif b.def_id == Defs.B_HEATER and power != null and power.is_on(idx):
				_warm_cache.append({"idx": idx, "delta": 9.0})
			elif b.def_id == Defs.B_COOLER and power != null and power.is_on(idx):
				_warm_cache.append({"idx": idx, "delta": -9.0})
	return _warm_cache

## Passe climatique (tous les 120 ticks) : hypothermie / coup de chaleur,
## pensées associées. Les vêtements chauds décalent le seuil de froid.
func _climate_tick() -> void:
	if world.shelter_dirty:
		world.recompute_shelter()
	for p in pawns:
		if p.dead:
			continue
		var felt := felt_temp(p)
		var insul := insulation(p)
		var cold_eff := felt + insul
		var heat_eff := felt - insul * 0.3
		if cold_eff < 4.0:
			var gap: float = 4.0 - cold_eff
			p.health.add_hediff("hypothermia", "torso",
				minf(gap * 0.05, 1.2), -1)
			p.health.clamp_hediff("hypothermia", 25.0)
			p.add_thought("too_cold", 0.5)
		elif heat_eff > 36.0:
			var hgap: float = heat_eff - 36.0
			p.health.add_hediff("heatstroke", "torso",
				minf(hgap * 0.05, 1.2), -1)
			p.health.clamp_hediff("heatstroke", 25.0)
			p.add_thought("too_hot", 0.5)
		else:
			# tempéré : les affections climatiques se résorbent d'elles-mêmes
			p.health.decay_hediff("hypothermia", 0.6)
			p.health.decay_hediff("heatstroke", 0.6)
			if felt < 2.0:
				p.add_thought("too_cold", 0.3)
			elif felt > 30.0:
				p.add_thought("too_hot", 0.3)
		# averse : l'humeur d'un colon trempé qui travaille dehors
		if weather_sys != null and weather_sys.current == "rain" \
				and not world.is_sheltered(p.tile()) and p.state != Pawn.ST_SLEEP:
			if rng_event.randf() < 0.10:
				p.add_thought("drenched", 0.4)
		elif weather_sys != null and weather_sys.current == "storm" \
				and p.has_trait("nervous") and rng_event.randf() < 0.15:
			p.add_thought("storm_fear", 0.4)
		# vague 9 : beauté d'intérieur & auto-équipement d'uniforme
		if world.is_sheltered(p.tile()) and world.beauty_around(p.tile()) >= 16.0:
			p.add_thought("beautiful_room", 0.4)
		if p.outfit != "anything" and not p.outfit_satisfied() and tick % 600 == 0:
			equip_outfit_from_stock(p)
	# vague 14 : effets persistants des événements + maladies endémiques
	if events != null:
		if events.is_active("toxic_fallout"):
			for p in pawns:
				if not p.dead and not world.is_sheltered(p.tile()):
					p.health.add_hediff("toxic_buildup", "torso", 0.35, int(Defs.TICKS_PER_DAY))
					p.add_thought("toxic_fallout", 0.5)
		if events.is_active("volcanic_winter"):
			for p in pawns:
				if not p.dead:
					p.add_thought("volcanic_winter", 0.5)
		if events.is_active("psychic_drone"):
			for p in pawns:
				if not p.dead:
					p.add_thought("psychic_drone", 0.5)
		elif events.is_active("psychic_soothe"):
			for p in pawns:
				if not p.dead:
					p.add_thought("psychic_soothe", 0.5)
	# maladies endémiques : paludisme en jungle, maladie du sommeil en climat chaud
	if tick >= 5 * Defs.TICKS_PER_DAY and rng_event.randf() < 0.00025:
		for p in pawns:
			if p.dead or p.health.has_hediff("malaria") or p.health.is_immune("malaria"):
				continue
			if biome == Defs.BIOME_JUNGLE:
				p.health.add_disease("malaria")
				p.add_thought("sick", 1.0)
				log_event("%s a contracté le paludisme." % p.pname, "info", "disease")
				break
	if tick >= 7 * Defs.TICKS_PER_DAY and rng_event.randf() < 0.00018:
		for p in pawns:
			if p.dead or p.health.has_hediff("sleeping_sickness") \
					or p.health.is_immune("sleeping_sickness"):
				continue
			if biome in [Defs.BIOME_JUNGLE, Defs.BIOME_ARID]:
				p.health.add_disease("sleeping_sickness")
				p.add_thought("sick", 1.0)
				log_event("%s souffre de la maladie du sommeil." % p.pname, "info", "disease")
				break
	# vague 9 : grippe saisonnière en automne/hiver
	if tick >= 8 * Defs.TICKS_PER_DAY and (quarter() in [2, 3]) and rng_event.randf() < 0.0007:
		trigger_flu_outbreak(1)

func trigger_flu_outbreak(count := 1) -> int:
	## Déclenche une épidémie de grippe sur `count` colons sains.
	var hit := 0
	for p: Pawn in pawns:
		if hit >= count:
			break
		if p.dead or p.health.has_hediff("flu"):
			continue
		p.health.add_hediff("flu", "torso", 4.0, 2 * Defs.TICKS_PER_DAY)
		p.add_thought("sick", 1.5)
		hit += 1
	if hit > 0:
		toast_requested.emit("Épidémie : %d colon(s) ont attrapé la grippe !" % hit)
		log_event("Grippe : %d colon(s) malade(s)." % hit, "info", "disease")
		stats_changed.emit()
	return hit

# ---------------------------------------------------------------- maladies (vague 14)

func _disease_tick() -> void:
	## Contagion des maladies (toutes les 250 ticks) : un colon malade contamine
	## ses voisins proches s'ils ne sont ni immunisés ni déjà atteints.
	for p in pawns:
		if p.dead:
			continue
		for h in p.health.hediffs:
			var d: Dictionary = h.def()
			var contagion: float = float(d.get("contagious", 0.0))
			if contagion <= 0.0:
				continue
			var radius: float = float(d.get("contagion_range", 3.5))
			if rng_event.randf() > contagion:
				continue
			for o in pawns:
				if o == p or o.dead:
					continue
				if o.pos.distance_to(p.pos) > radius:
					continue
				if o.health.has_hediff(h.id) or o.health.is_immune(h.id):
					continue
				if rng_event.randf() < 0.35:
					o.health.add_disease(h.id)
					o.add_thought("sick", 1.0)
					toast_requested.emit("%s a contaminé %s (%s) !"
						% [p.pname.split(" ")[0], o.pname.split(" ")[0], d.get("name", h.id)])
					log_event("%s a contaminé %s : %s." % [p.pname, o.pname,
						d.get("name", h.id)], "info", "disease")

## Déclenche une épidémie de peste contagieuse sur `count` colons sains.
func trigger_plague_outbreak(count := 1) -> int:
	var hit := 0
	for p: Pawn in pawns:
		if hit >= count:
			break
		if p.dead or p.health.has_hediff("plague") or p.health.is_immune("plague"):
			continue
		p.health.add_disease("plague")
		p.add_thought("sick", 1.5)
		hit += 1
	if hit > 0:
		toast_requested.emit("PESTE : %d colon(s) contaminé(s) — isolez-les !" % hit)
		log_event("Peste : %d colon(s) malade(s)." % hit, "info", "disease")
		stats_changed.emit()
	return hit

func install_bionic_on(p: Pawn, part := "") -> String:
	## Consomme une prothèse bionique du stock et l'implante sur le colon.
	if p == null or p.dead or world == null:
		return ""
	if world.total_item(Defs.BIONIC_PART) <= 0:
		return ""
	var installed: String = p.health.install_bionic(part)
	if installed.is_empty():
		return ""
	take_items_global(Defs.BIONIC_PART, 1)
	p.add_thought("installed_bionic", 2.0)
	toast_requested.emit("%s a reçu une prothèse bionique (%s) !" % [
		p.pname.split(" ")[0], PawnHealth.PART_LABEL.get(installed, installed)])
	log_event("Prothèse posée sur %s (%s)." % [p.pname, PawnHealth.PART_LABEL.get(installed, installed)], "info")
	stats_changed.emit()
	return installed

func equip_outfit_from_stock(p: Pawn) -> int:
	## Équipe sur `p` les pièces requises de sa tenue disponibles au sol/stock.
	## Vague 15 : complète ensuite avec l'armure fine (slots libres) et une
	## ceinture utilitaire si le porteur n'en a pas.
	if p == null or p.dead or world == null:
		return 0
	var cfg: Dictionary = outfits.get(p.outfit, Defs.OUTFITS.get(p.outfit, {}))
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
		if item_id.is_empty() or world.total_item(item_id) <= 0:
			continue
		if take_items_global(item_id, 1) > 0:
			var ad: Dictionary = Defs.APPAREL[app_id]
			p.apparel[ad.slot] = {"id": app_id, "hp": float(ad.hp)}
			equipped += 1
	# vague 15 : armure fine sur les slots encore libres
	for app_id in ["armor_plate", "armor_helmet", "armor_legs_plate"]:
		var ad2: Dictionary = Defs.APPAREL[app_id]
		if p.apparel.has(ad2.slot) and p.apparel[ad2.slot].get("hp", 0.0) > 0.0:
			continue
		var iid: String = Defs.APPAREL_ITEMS.get(app_id, "")
		if not iid.is_empty() and world.total_item(iid) > 0 and take_items_global(iid, 1) > 0:
			p.apparel[ad2.slot] = {"id": app_id, "hp": float(ad2.hp)}
			equipped += 1
	# vague 15 : ceinture utilitaire si le slot belt est libre
	if p.belt_id().is_empty():
		for app_id in ["shield_belt", "jump_pack", "smokepop_belt"]:
			var iid2: String = Defs.APPAREL_ITEMS.get(app_id, "")
			if not iid2.is_empty() and world.total_item(iid2) > 0 and take_items_global(iid2, 1) > 0:
				var ad3: Dictionary = Defs.APPAREL[app_id]
				p.apparel["belt"] = {"id": app_id, "hp": float(ad3.hp)}
				equipped += 1
				break
	if equipped > 0:
		stats_changed.emit()
	return equipped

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
