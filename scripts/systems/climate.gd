class_name ClimateSystem
extends GameSystem
## Climat : températures ambiante/ressentie, caches thermiques, passe climatique,
## maladies et épidémies (extrait de game.gd).

func reset() -> void:
	## Invalide les caches ventilation/chaleur (nouvelle partie, chargement).
	reset_thermal_caches()

## Phases du tick : tick() = passe climatique (2 min) ; tick_diseases() = contagion,
## appelée plus tard dans la séquence (après le social).
func tick(t: int) -> void:
	if t % 120 == 0:
		_climate_tick()

func tick_diseases(t: int) -> void:
	if t % 250 == 0:
		_disease_tick()   # vague 14 : contagion des maladies

# ---------------------------------------------------------------- climat (vague 4)

## Température ambiante : moyenne du biome pour la saison + courbe jour/nuit
## (fraîche à l'aube, chaude en après-midi) + écart de la météo courante.
func ambient_temp() -> float:
	var b: Dictionary = Defs.BIOMES.get(Game.biome, Defs.BIOMES[Defs.BIOME_TEMPERATE])
	var base: float = b.temp[Game.quarter()]
	var curve := 6.0 * sin(PI * (Game.hour() - 4.0) / 14.0)
	var woff := Game.weather_sys.temp_offset() if Game.weather_sys != null else 0.0
	# vague 14 : un hiver volcanique refroidit toute la carte
	if Game.events != null and Game.events.is_active("volcanic_winter"):
		woff -= 8.0
	return base + curve + woff

## Température ressentie par un colon : abri (murs proches), feu de camp,
## chauffage ou climatisation branchée réchauffent/refroidissent, les
## vêtements isolent du froid.
func felt_temp(p: Pawn) -> float:
	var t := ambient_temp()
	if Game.world.is_sheltered(p.tile()):
		t += 5.0
	for spot in _temp_spots():
		# le cache peut référencer un bâtiment démonté depuis : vérifier
		if Game.world.buildings.has(spot.idx) and Game.world.xy(spot.idx).distance_to(p.tile()) <= 4:
			t += spot.delta
	# vague 15 : une ventilation alimentée relaie les appareils de température
	# à travers les murs (delta ×0.75 autour du vent, rayon 4)
	for vi in _vent_indices():
		var vv := Game.world.xy(vi)
		if vv.distance_to(p.tile()) > 4.0:
			continue
		for spot in _temp_spots():
			if not Game.world.buildings.has(spot.idx):
				continue
			var st := Game.world.xy(spot.idx)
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
	if Game.tick - _vent_cache_tick > 300 or _vent_cache_tick < 0:
		_vent_cache_tick = Game.tick
		_vent_cache.clear()
		if Game.power != null:
			for idx in Game.world.bcat("vent"):
				var b: Building = Game.world.buildings.get(idx)
				if b != null and not b.blueprint and b.def().get("vent", false) and Game.power.is_on(idx):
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
	if Game.tick - _warm_cache_tick > 300 or _warm_cache_tick < 0:
		_warm_cache_tick = Game.tick
		_warm_cache.clear()
		for idx in Game.world.bcat("heat"):
			var b: Building = Game.world.buildings.get(idx)
			if b == null or b.blueprint:
				continue
			if b.def().get("fire", false):
				_warm_cache.append({"idx": idx, "delta": 12.0})
			elif b.def_id == Defs.B_HEATER and Game.power != null and Game.power.is_on(idx):
				_warm_cache.append({"idx": idx, "delta": 9.0})
			elif b.def_id == Defs.B_COOLER and Game.power != null and Game.power.is_on(idx):
				_warm_cache.append({"idx": idx, "delta": -9.0})
	return _warm_cache

## Passe climatique (tous les 120 ticks) : hypothermie / coup de chaleur,
## pensées associées. Les vêtements chauds décalent le seuil de froid.
func _climate_tick() -> void:
	if Game.world.shelter_dirty:
		Game.world.recompute_shelter()
	for p in Game.pawns:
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
		if Game.weather_sys != null and Game.weather_sys.current == "rain" \
				and not Game.world.is_sheltered(p.tile()) and p.state != Pawn.ST_SLEEP:
			if Game.rng_event.randf() < 0.10:
				p.add_thought("drenched", 0.4)
		elif Game.weather_sys != null and Game.weather_sys.current == "storm" \
				and p.has_trait("nervous") and Game.rng_event.randf() < 0.15:
			p.add_thought("storm_fear", 0.4)
		# vague 9 : beauté d'intérieur & auto-équipement d'uniforme
		if Game.world.is_sheltered(p.tile()) and Game.world.beauty_around(p.tile()) >= 16.0:
			p.add_thought("beautiful_room", 0.4)
		if p.outfit != "anything" and not p.outfit_satisfied() and Game.tick % 600 == 0:
			Game.equip_outfit_from_stock(p)
	# vague 14 : effets persistants des événements + maladies endémiques
	if Game.events != null:
		if Game.events.is_active("toxic_fallout"):
			for p in Game.pawns:
				if not p.dead and not Game.world.is_sheltered(p.tile()):
					p.health.add_hediff("toxic_buildup", "torso", 0.35, int(Defs.TICKS_PER_DAY))
					p.add_thought("toxic_fallout", 0.5)
		if Game.events.is_active("volcanic_winter"):
			for p in Game.pawns:
				if not p.dead:
					p.add_thought("volcanic_winter", 0.5)
		if Game.events.is_active("psychic_drone"):
			for p in Game.pawns:
				if not p.dead:
					p.add_thought("psychic_drone", 0.5)
		elif Game.events.is_active("psychic_soothe"):
			for p in Game.pawns:
				if not p.dead:
					p.add_thought("psychic_soothe", 0.5)
	# maladies endémiques : paludisme en jungle, maladie du sommeil en climat chaud
	if Game.tick >= 5 * Defs.TICKS_PER_DAY and Game.rng_event.randf() < 0.00025:
		for p in Game.pawns:
			if p.dead or p.health.has_hediff("malaria") or p.health.is_immune("malaria"):
				continue
			if Game.biome == Defs.BIOME_JUNGLE:
				p.health.add_disease("malaria")
				p.add_thought("sick", 1.0)
				Game.log_event("%s a contracté le paludisme." % p.pname, "info", "disease")
				break
	if Game.tick >= 7 * Defs.TICKS_PER_DAY and Game.rng_event.randf() < 0.00018:
		for p in Game.pawns:
			if p.dead or p.health.has_hediff("sleeping_sickness") \
					or p.health.is_immune("sleeping_sickness"):
				continue
			if Game.biome in [Defs.BIOME_JUNGLE, Defs.BIOME_ARID]:
				p.health.add_disease("sleeping_sickness")
				p.add_thought("sick", 1.0)
				Game.log_event("%s souffre de la maladie du sommeil." % p.pname, "info", "disease")
				break
	# vague 9 : grippe saisonnière en automne/hiver
	if Game.tick >= 8 * Defs.TICKS_PER_DAY and (Game.quarter() in [2, 3]) and Game.rng_event.randf() < 0.0007:
		trigger_flu_outbreak(1)

func trigger_flu_outbreak(count := 1) -> int:
	## Déclenche une épidémie de grippe sur `count` colons sains.
	var hit := 0
	for p: Pawn in Game.pawns:
		if hit >= count:
			break
		if p.dead or p.health.has_hediff("flu"):
			continue
		p.health.add_hediff("flu", "torso", 4.0, 2 * Defs.TICKS_PER_DAY)
		p.add_thought("sick", 1.5)
		hit += 1
	if hit > 0:
		Game.toast_requested.emit("Épidémie : %d colon(s) ont attrapé la grippe !" % hit)
		Game.log_event("Grippe : %d colon(s) malade(s)." % hit, "info", "disease")
		Game.stats_changed.emit()
	return hit

# ---------------------------------------------------------------- maladies (vague 14)

func _disease_tick() -> void:
	## Contagion des maladies (toutes les 250 ticks) : un colon malade contamine
	## ses voisins proches s'ils ne sont ni immunisés ni déjà atteints.
	for p in Game.pawns:
		if p.dead:
			continue
		for h in p.health.hediffs:
			var d: Dictionary = h.def()
			var contagion: float = float(d.get("contagious", 0.0))
			if contagion <= 0.0:
				continue
			var radius: float = float(d.get("contagion_range", 3.5))
			if Game.rng_event.randf() > contagion:
				continue
			for o in Game.pawns:
				if o == p or o.dead:
					continue
				if o.pos.distance_to(p.pos) > radius:
					continue
				if o.health.has_hediff(h.id) or o.health.is_immune(h.id):
					continue
				if Game.rng_event.randf() < 0.35:
					o.health.add_disease(h.id)
					o.add_thought("sick", 1.0)
					Game.toast_requested.emit("%s a contaminé %s (%s) !"
						% [p.pname.split(" ")[0], o.pname.split(" ")[0], d.get("name", h.id)])
					Game.log_event("%s a contaminé %s : %s." % [p.pname, o.pname,
						d.get("name", h.id)], "info", "disease")

## Déclenche une épidémie de peste contagieuse sur `count` colons sains.
func trigger_plague_outbreak(count := 1) -> int:
	var hit := 0
	for p: Pawn in Game.pawns:
		if hit >= count:
			break
		if p.dead or p.health.has_hediff("plague") or p.health.is_immune("plague"):
			continue
		p.health.add_disease("plague")
		p.add_thought("sick", 1.5)
		hit += 1
	if hit > 0:
		Game.toast_requested.emit("PESTE : %d colon(s) contaminé(s) — isolez-les !" % hit)
		Game.log_event("Peste : %d colon(s) malade(s)." % hit, "info", "disease")
		Game.stats_changed.emit()
	return hit
