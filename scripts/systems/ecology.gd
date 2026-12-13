class_name EcologySystem
extends GameSystem
## Faune et passes lentes du monde : apparition des animaux, croissance des plantes,
## incendies, reproduction, meutes enragées, scanners/pompes (extrait de game.gd).

func spawn_animal(def_id: String, v: Vector2i, baby := false) -> Animal:
	## Crée un animal (faune, reproduction, achat, événements) : RNG propre
	## dérivé du seed et de l'id, signal câblé, ajouté au monde.
	var a := Animal.new()
	a.id = Game.animal_seq
	Game.animal_seq += 1
	a.def_id = def_id
	a.pos = Vector2(v.x + 0.5, v.y + 0.5)
	a.rng = Game.make_rng("anim%d" % a.id)
	if baby:
		a.baby = true
		a.age_days = 0.0
		a.hp = a.def().hp * 0.5
	a.died.connect(Game._on_animal_died)
	Game.add_child(a)
	Game.animals.append(a)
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
	if Game.biome == Defs.BIOME_JUNGLE:
		kinds = jungle
	elif Game.biome == Defs.BIOME_TUNDRA:
		kinds = tundra
	elif Game.biome == Defs.BIOME_DESERT:
		kinds = desert
	elif Game.biome == Defs.BIOME_ARID:
		kinds = arid
	else:
		# biomes ajoutés (taïga, marécage, savane, glacier) : mix propre au biome
		var mix: Array = Defs.BIOMES.get(Game.biome, {}).get("fauna_mix", [])
		if not mix.is_empty():
			kinds = []
			for k in mix:
				kinds.append(str(k))
	var total: int = Defs.BIOMES.get(Game.biome, Defs.BIOMES[Defs.BIOME_TEMPERATE]).gen.fauna
	for i in total:
		var placed := false
		for attempt in 40:
			var v := Vector2i(Game.rng.randi_range(4, Game.world.w - 5), Game.rng.randi_range(4, Game.world.h - 5))
			if Game.world.walkable(v) and v.distance_to(Game.world.cam_start) > 15.0:
				var a := Animal.new()
				a.id = Game.animal_seq
				Game.animal_seq += 1
				a.rng = Game.make_rng("anim%d" % a.id)
				# la jungle abrite plus de gros gibier, la toundra plus de lapins
				if Game.biome == Defs.BIOME_JUNGLE and Game.rng.randf() < 0.4:
					a.def_id = "deer"
				elif Game.biome == Defs.BIOME_TUNDRA and Game.rng.randf() < 0.5:
					a.def_id = "rabbit"
				else:
					a.def_id = kinds[Game.rng.randi() % kinds.size()]
				a.pos = Vector2(v.x + 0.5, v.y + 0.5)
				a.died.connect(Game._on_animal_died)
				Game.add_child(a)
				Game.animals.append(a)
				placed = true
				break
		if not placed:
			break
## Phases du tick (appelées par Game.sim_tick dans l'ordre : feux -> [défense, salles]
## -> plantes -> [climat] -> tick() = scanners/faune/reproduction).
func tick_fires(t: int) -> void:
	if t % 60 == 0:
		_fires_tick()

func tick_plants(t: int) -> void:
	if t % 120 == 0:
		_plants_tick()   # cadence 2 min : croissance x2 par passe (linéaire)

func tick(t: int) -> void:
	if t % 120 == 0:
		_deep_tick()   # vague 12 : scanners, pompe à humidité, sites miniers
	if t % 600 == 0:
		_animals_slow_tick()
	if t % 1200 == 0:
		_breeding_tick()

func _deep_tick() -> void:
	## Vague 12 : scanners (révèlent les filons / les gisements lointains) et
	## pompe à humidité (assèche eau et marais dans son rayon). Appelé toutes
	## les 120 ticks : coût O(bâtiments électriques), pas O(carte).
	if Game.power == null or Game.world == null or Game.power.powered.is_empty():
		return
	for idx in Game.power.powered:
		if not Game.power.powered[idx]:
			continue
		var b: Building = Game.world.buildings.get(idx)
		if b == null or b.blueprint:
			continue
		var v := Game.world.xy(idx)
		match b.def_id:
			Defs.B_GROUND_SCANNER:
				if Game.world.reveal_deep_near(v, 8) > 0:
					Game.toast_requested.emit("Le scanner géologique a repéré un filon profond.")
			Defs.B_MOISTURE_PUMP:
				Game.world.drain_near(v, 7, 1)
			Defs.B_LONG_SCANNER:
				if Game.world_map != null and Game.world_map.active_mining_sites() < 2:
					if Game.world_map.add_mining_site(Game.rng_event):
						Game.toast_requested.emit("Le scanner longue portée a localisé un gisement minier.")

func is_greenhouse_tile(v: Vector2i) -> bool:
	## Serre chauffée : tuile abritée avec un chauffage alimenté dans un rayon de 5 tuiles.
	if Game.world == null or Game.power == null or not Game.world.is_sheltered(v):
		return false
	for spot in Game.climate._temp_spots():
		if spot.delta > 0.0 and spot.delta < 10.0:  # chauffage électrique (+9 °C)
			if v.distance_to(Game.world.xy(spot.idx)) <= 5.0:
				return true
	return false

func _plants_tick() -> void:
	var world: GWorld = Game.world
	## Croissance : appelé tous les 120 ticks (l'incrément est ×120, la
	## vitesse reste identique — c'est le seul gros scan O(plantes)).
	var crop_mult: float = Game.research.crop_growth_mult() if Game.research != null else 1.0
	var amb := Game.ambient_temp()
	if world.shelter_dirty:
		world.recompute_shelter()
	# Tuiles de serre de la passe : abritées et à ≤ 5 tuiles d'un chauffage
	# branché — précalculées une fois (le test par plante était O(cultures ×
	# chauffages), cf. is_greenhouse_tile pour la sémantique exacte).
	var greenhouse := {}
	if Game.power != null:
		for spot in Game.climate._temp_spots():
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
	var hydro_set := Game.power.hydro if Game.power != null else {}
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
	var world: GWorld = Game.world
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
	for a in Game.animals:
		if a.dead or not a.tamed:
			continue
		if a.try_nuzzle():
			break
	# meute enragée : après le jour 10, de temps en temps, des prédateurs
	# assoiffés de sang surgissent près de la colonie
	if Game.tick >= 10 * Defs.TICKS_PER_DAY and Game.rng_event.randf() < 0.0015:
		_manhunter_pack()

func _manhunter_pack() -> void:
	## 2-3 loups ou ours enragés fondent sur la colonie.
	var w := Game.world
	if w == null:
		return
	var kinds := ["wolf", "wolf", "wolf", "bear"]
	var pack: Array[Animal] = []
	var size := clampi(2 + floori(float(Game.day()) / 12.0), 2, 4)
	for i in size:
		# un point d'entrée à 14-20 tuiles du camp
		var v := Vector2i(-1, -1)
		for attempt in 50:
			var ang := Game.rng_event.randf() * TAU
			var dist := Game.rng_event.randi_range(14, 20)
			var c := w.cam_start + Vector2i(roundi(cos(ang) * dist), roundi(sin(ang) * dist))
			if w.in_bounds(c) and w.walkable(c):
				v = c
				break
		if v == Vector2i(-1, -1):
			continue
		var a := spawn_animal(kinds[Game.rng_event.randi() % kinds.size()], v)
		a.manhunter = true
		a.food = 0.0
		pack.append(a)
	if pack.is_empty():
		return
	for p in Game.pawns:
		if not p.dead:
			p.add_thought("manhunter_fear", 1.0)
	Game.toast_requested.emit("Des bêtes enragées (%d) fondent sur la colonie ! Protégez le bétail !"
		% pack.size())
	Game.stats_changed.emit()

func _breeding_tick() -> void:
	## Reproduction (1200 ticks) : deux adultes apprivoisés d'une même espèce
	## → une portée. Plafond de bétail pour éviter l'explosion démographique.
	var tamed_count := 0
	for a in Game.animals:
		if not a.dead and a.tamed:
			tamed_count += 1
	if tamed_count >= 40:
		return
	# une seule espèce candidate par passe (tirée au sort)
	var species: Array[String] = []
	for a in Game.animals:
		if a.dead or not a.tamed or a.baby:
			continue
		if a.def_id in species:
			continue
		if a.def().get("breed", {}).is_empty():
			continue
		species.append(a.def_id)
	if species.is_empty():
		return
	var pick: String = species[Game.rng_event.randi() % species.size()]
	var adults: Array[Animal] = []
	for a in Game.animals:
		if not a.dead and a.tamed and not a.baby and a.def_id == pick \
				and a.pregnant_until < 0:
			adults.append(a)
	if adults.size() < 2:
		return
	if Game.rng_event.randf() > 0.22:
		return
	var mother: Animal = adults[Game.rng_event.randi() % adults.size()]
	mother.pregnant_until = Game.tick + int(float(mother.def().breed.gestation) * 0.55 * Defs.TICKS_PER_DAY)
	Game.toast_requested.emit("%s est pleine — la naissance approche."
		% mother.display_name())
