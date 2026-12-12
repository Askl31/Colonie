class_name PowerGrid
extends RefCounted
## Réseau électrique (vague 5) : composantes connexes de bâtiments câblés,
## production (générateurs à bois, éoliennes), consommation (lampes, frigos,
## chauffages, clim, tourelles, hydroponie, portes auto), batteries tampon,
## blackout si la consommation dépasse production + réserve.
## Un tick réseau = 60 ticks de sim ; un tick tourelle = 15 ticks.

const FUEL_PER_TICK := 0.03 # bois brûlé par tick réseau (1 bois = 2000 ticks)
## Chance par passe qu'un câble exposé à la pluie prenne feu (court-circuit).
var shortcircuit_chance := 0.03

var dirty := true                 # topologie à recalculer
var node_comp: Dictionary[int, int] = {}       # idx bâtiment élec -> id de composante
var comps: Dictionary[int, Dictionary] = {}    # id composante -> {produce, consume, charge, capacity}
var comp_nodes: Dictionary[int, Array] = {}   # id composante -> idx de ses bâtiments (ordre de node_comp)
var powered: Dictionary[int, bool] = {}       # idx -> true : bâtiment alimenté ce tick
var hydro: Dictionary[int, bool] = {}          # idx des bassins hydroponiques alimentés
var charges: Dictionary[int, float] = {}      # idx batterie -> charge (persiste entre recalculs)
var cooldowns: Dictionary[int, int] = {}      # idx tourelle -> tick du prochain tir possible
var blackout_tile := Vector2i(-1, -1)  # premier consommateur éteint (alerte HUD)
var emp_until: Dictionary[int, int] = {}      # vague 13 : comp_id -> tick de fin de coupure EMP
var flare_until := -1                          # vague 14 : éruption solaire (tick de fin)

func mark_dirty() -> void:
	dirty = true

## Un bâtiment participe-t-il au réseau ? (définition avec champ power)
static func is_elec(b: Building) -> bool:
	return b != null and not b.blueprint and b.def().get("power", {}).size() > 0

## Recalcule les composantes connexes (4-voisins entre bâtiments élec).
## Les charges des batteries survivent (clé = tuile) ; les batteries disparues
## sont nettoyées.
func recompute() -> void:
	dirty = false
	node_comp.clear()
	comps.clear()
	comp_nodes.clear()
	var world := Game.world
	if world == null:
		return
	var to_visit: Array = []
	for idx in world.bcat("elec"):
		if is_elec(world.buildings.get(idx)):
			to_visit.append(idx)
	var comp_id := 0
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not to_visit.is_empty():
		var start: int = to_visit.pop_back()
		if node_comp.has(start):
			continue
		comp_id += 1
		var stats := {"produce": 0.0, "consume": 0.0, "charge": 0.0, "capacity": 0.0}
		var stack: Array = [start]
		node_comp[start] = comp_id
		var members: Array = [start]
		comp_nodes[comp_id] = members
		while not stack.is_empty():
			var idx: int = stack.pop_back()
			var b: Building = world.buildings[idx]
			var pw: Dictionary = b.def()["power"]
			if pw.has("produce"):
				stats.produce += unit_output(idx, b)
			if pw.has("consume"):
				stats.consume += pw.consume
			if pw.has("battery"):
				stats.charge += charges.get(idx, 0.0)
				stats.capacity += pw.battery
			var v := world.xy(idx)
			for d in dirs:
				var n: Vector2i = v + d
				if not world.in_bounds(n):
					continue
				var nidx := world.idx_of(n)
				var nb: Building = world.buildings.get(nidx)
				if nb != null and is_elec(nb) and not node_comp.has(nidx):
					node_comp[nidx] = comp_id
					members.append(nidx)
					stack.append(nidx)
		comps[comp_id] = stats
	# les charges des batteries disparues ne traînent pas
	for idx in charges.keys():
		if not node_comp.has(idx):
			charges.erase(idx)

## Production effective d'un bâtiment producteur : générateur (si du bois),
## éolienne selon la météo, turbine géothermique sur un geyser (vague 12) ou
## moulin à eau à côté d'une eau courante (vague 12).
func unit_output(idx: int, b: Building) -> float:
	var pw: Dictionary = b.def().get("power", {})
	if not pw.has("produce"):
		return 0.0
	if b.def().has("fuel_max"):
		return float(pw.produce) if b.fuel > 0.0 else 0.0
	if b.def_id == Defs.B_WIND:
		return wind_output()
	if b.def_id == Defs.B_STEAM_TURBINE:
		return float(pw.produce) if Game.world != null and Game.world.geysers.has(idx) else 0.0
	if b.def_id == Defs.B_WATERMILL:
		return float(pw.produce) if _near_water(idx) else 0.0
	return float(pw.produce)

func _near_water(idx: int) -> bool:
	var world := Game.world
	if world == null:
		return false
	var v := world.xy(idx)
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if world.t_at(v + d) == Defs.WATER:
			return true
	return false

## Puissance d'une éolienne selon la météo courante (vague 4).
func wind_output() -> float:
	var w := "clear"
	if Game.weather_sys != null:
		w = Game.weather_sys.current
	match w:
		"storm":
			return 900.0
		"rain":
			return 600.0
		"fog":
			return 300.0
	return 400.0

## Passe réseau (60 ticks) : production (le bois brûle au passage), batteries,
## blackout, tuiles réfrigérées, court-circuit sous la pluie.
func tick() -> void:
	if dirty:
		recompute()
	var world := Game.world
	if world == null:
		return
	powered.clear()
	blackout_tile = Vector2i(-1, -1)
	for comp_id in comps:
		var stats: Dictionary = comps[comp_id]
		var consume: float = stats.consume
		var produce := 0.0
		var batteries: Array = []
		for idx in comp_nodes[comp_id]:
			var b: Building = world.buildings[idx]
			var pw: Dictionary = b.def()["power"]
			if pw.has("produce"):
				produce += unit_output(idx, b)
				if b.def().has("fuel_max") and b.fuel > 0.0:
					# générateur à bois : le combustible brûle au passage
					b.fuel = maxf(0.0, b.fuel - FUEL_PER_TICK)
			if pw.has("battery"):
				batteries.append(idx)
		var balance := produce - consume
		var black := false
		if balance >= 0.0:
			# surplus : recharge des batteries (à tour de rôle, jusqu'à plafond)
			var left := balance
			for idx in batteries:
				if left <= 0.0:
					break
				var cap: float = world.buildings[idx].def()["power"]["battery"]
				var have: float = charges.get(idx, 0.0)
				var add: float = minf(left, cap - have)
				if add > 0.0:
					charges[idx] = have + add
					left -= add
		else:
			# déficit : puiser dans les batteries ; sinon blackout
			var need := -balance
			for idx in batteries:
				if need <= 0.0:
					break
				var have: float = charges.get(idx, 0.0)
				var take: float = minf(need, have)
				if take > 0.0:
					charges[idx] = have - take
					need -= take
			black = need > 0.01
		stats.produce = produce
		stats.charge = 0.0
		for idx in batteries:
			stats.charge += charges.get(idx, 0.0)
		stats["_black"] = black
		if black:
			# premier consommateur éteint pour l'alerte cliquable
			for idx in comp_nodes[comp_id]:
				if world.buildings[idx].def()["power"].has("consume"):
					blackout_tile = world.xy(idx)
					break
	# états alimentés : producteurs, batteries et câbles toujours actifs ;
	# les consommateurs s'éteignent si leur composante est en blackout
	for idx in node_comp:
		var pw: Dictionary = world.buildings[idx].def()["power"]
		powered[idx] = not (pw.has("consume") and comps[node_comp[idx]].get("_black", false))
	# vague 13 : coupure EMP — la composante reste hors tension jusqu'à l'échéance
	for comp_id in emp_until.keys():
		if Game.tick >= emp_until[comp_id]:
			emp_until.erase(comp_id)
	for idx in node_comp:
		if emp_until.has(node_comp[idx]):
			powered[idx] = false
	# vague 14 : éruption solaire — tous les appareils électriques s'éteignent
	if Game.tick < flare_until:
		for idx in node_comp:
			if world.buildings[idx].def()["power"].has("consume"):
				powered[idx] = false
	_refresh_refrigerated()
	_refresh_hydro()
	_shortcircuit()

## Carte des tuiles réfrigérées (3×3 autour de chaque frigo alimenté).
func _refresh_refrigerated() -> void:
	var world := Game.world
	world.refrigerated.fill(0)
	for idx in powered:
		if not powered[idx]:
			continue
		var b: Building = world.buildings.get(idx)
		if b == null or b.def_id != Defs.B_FRIDGE:
			continue
		var v := world.xy(idx)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var n := v + Vector2i(dx, dy)
				if world.in_bounds(n):
					world.refrigerated[world.idx_of(n)] = 1

## Bassins hydroponiques alimentés (croissance hors-sol accélérée).
func _refresh_hydro() -> void:
	hydro.clear()
	var world := Game.world
	for idx in powered:
		if not powered[idx]:
			continue
		var b: Building = world.buildings.get(idx)
		if b != null and b.def_id == Defs.B_HYDRO:
			hydro[idx] = true

## État initial sans effet de bord (après un chargement) : calcule les états
## alimentés à partir des charges/combustible tels quels — ne brûle rien, ne
## recharge rien.
func prime() -> void:
	if dirty:
		recompute()
	var world := Game.world
	if world == null:
		return
	powered.clear()
	blackout_tile = Vector2i(-1, -1)
	for comp_id in comps:
		var stats: Dictionary = comps[comp_id]
		var produce := 0.0
		for idx in comp_nodes[comp_id]:
			var b: Building = world.buildings[idx]
			var pw: Dictionary = b.def()["power"]
			if pw.has("produce"):
				produce += unit_output(idx, b)
		stats.produce = produce
		var deficit: float = stats.consume - produce
		var black := deficit > float(stats.charge) + 0.01
		stats["_black"] = black
		if black:
			for idx in comp_nodes[comp_id]:
				if world.buildings[idx].def()["power"].has("consume"):
					blackout_tile = world.xy(idx)
					break
	for idx in node_comp:
		var pw: Dictionary = world.buildings[idx].def()["power"]
		powered[idx] = not (pw.has("consume") and comps[node_comp[idx]].get("_black", false))
	_refresh_refrigerated()
	_refresh_hydro()

## Court-circuit : la pluie sur un câble non abrité peut déclencher un incendie.
func _shortcircuit() -> void:
	if shortcircuit_chance <= 0.0:
		return
	var w := "clear"
	if Game.weather_sys != null:
		w = Game.weather_sys.current
	if w != "rain" and w != "storm":
		return
	var world := Game.world
	var exposed: Array = []
	for idx in powered:
		if not powered[idx]:
			continue
		if world.buildings.get(idx) == null or world.buildings[idx].def_id != Defs.B_CABLE:
			continue
		var v := world.xy(idx)
		if not world.is_sheltered(v):
			exposed.append(v)
	if exposed.is_empty():
		return
	if Game.rng_event.randf() < shortcircuit_chance:
		var v: Vector2i = exposed[Game.rng_event.randi() % exposed.size()]
		world.ignite(v, 3600)

## Un bâtiment est-il alimenté ? (recalcule la topologie si besoin mais ne
## déclenche jamais une passe réseau — appelé par les coûts de déplacement)
func is_on(idx: int) -> bool:
	if dirty:
		recompute()
	if Game.tick < flare_until and Game.world != null:
		var fb: Building = Game.world.buildings.get(idx)
		if fb != null and fb.def().get("power", {}).has("consume"):
			return false
	var cid: int = node_comp.get(idx, -1)
	if emp_until.has(cid):
		if Game.tick >= emp_until[cid]:
			emp_until.erase(cid)
		else:
			return false
	return powered.get(idx, false)

## Coupure EMP (vague 13) : la composante contenant `idx` est hors tension
## pendant `ticks` ticks de simulation (les accumulateurs ne sont pas vidés).
func emp_component_at(idx: int, ticks: int) -> bool:
	## Renvoie true si une composante a été coupée.
	if dirty:
		recompute()
	var cid: int = node_comp.get(idx, -1)
	if cid < 0:
		return false
	_apply_emp(cid, ticks)
	Game.log_event("Coupure EMP sur un réseau électrique.", "Colonie")
	return true

## Coupure EMP de toutes les composantes ayant un nœud à ≤ `radius` tuiles de
## `center` (piège IED : le piège lui-même n'est pas un nœud du réseau).
## Renvoie le nombre de composantes coupées.
func emp_area(center: Vector2i, radius: float, ticks: int) -> int:
	if dirty:
		recompute()
	var hit := {}
	for idx in node_comp:
		if Vector2(Game.world.xy(idx)).distance_to(Vector2(center)) <= radius:
			hit[node_comp[idx]] = true
	for cid in hit:
		_apply_emp(cid, ticks)
	if not hit.is_empty():
		Game.log_event("Coupure EMP sur un réseau électrique.", "Colonie")
	return hit.size()

func _apply_emp(cid: int, ticks: int) -> void:
	## Programme la coupure et l'applique tout de suite aux états alimentés
	## (sans repasser par tick() : pas de double consommation de combustible).
	emp_until[cid] = maxi(int(emp_until.get(cid, 0)), Game.tick + ticks)
	for idx in node_comp:
		if node_comp[idx] == cid:
			powered[idx] = false
	_refresh_refrigerated()

## Passe tourelle (15 ticks) : les tourelles alimentées avec munitions tirent
## sur le pillard le plus proche à portée et en ligne de vue.
func turret_tick() -> void:
	if dirty:
		recompute()
	var world := Game.world
	if world == null:
		return
	var any_hostile := not Game.raiders.is_empty()
	if not any_hostile:
		for a: Animal in Game.animals:
			if not a.dead and (a.manhunter or a.is_insect()):
				any_hostile = true
				break
	if not any_hostile:
		return
	for idx in powered:
		if not powered[idx]:
			continue
		var b: Building = world.buildings.get(idx)
		if b == null or b.def_id != Defs.B_TURRET:
			continue
		var d: Dictionary = b.def()
		if b.ammo <= 0:
			continue
		if cooldowns.get(idx, 0) > Game.tick:
			continue
		var from := world.xy(idx)
		var best = null
		var best_d := 1e9
		for r in Game.raiders:
			if r.dead or r.surrendered or r.friendly or r.prisoner:
				continue
			var dist: float = r.pos.distance_to(Vector2(from.x + 0.5, from.y + 0.5))
			if dist <= d.range and dist < best_d and Combat.has_los(world, from, r.tile()):
				best = r
				best_d = dist
		if best == null:
			for a: Animal in Game.animals:
				if a.dead or (not a.manhunter and not a.is_insect()):
					continue
				var dist: float = a.pos.distance_to(Vector2(from.x + 0.5, from.y + 0.5))
				if dist <= d.range and dist < best_d and Combat.has_los(world, from, a.tile()):
					best = a
					best_d = dist
		cooldowns[idx] = Game.tick + d.cd
		if best == null:
			continue
		b.ammo -= 1
		var from_px := Vector2(from.x + 0.5, from.y + 0.5) * Defs.TILE
		Game.spawn_tracer(from_px, best.pos * Defs.TILE)
		if Game.rng_event.randf() < d.prec:
			best.take_damage(d.dmg, null)
		else:
			Game.spawn_float_text(best.pos * Defs.TILE + Vector2(0, -18), "raté",
				Color(0.85, 0.85, 0.85, 0.9))

## Bilan d'une composante pour l'aperçu réseau (touche P).
func comp_info(idx: int) -> Dictionary:
	if not node_comp.has(idx):
		return {}
	return comps.get(node_comp[idx], {})

## Bâtiments élec ayant besoin d'être réapprovisionnés (bois / munitions).
func resupply_needs() -> Array:
	var out: Array = []
	var world := Game.world
	if world == null:
		return out
	for idx in node_comp:
		var b: Building = world.buildings.get(idx)
		if b == null:
			continue
		var d: Dictionary = b.def()
		if d.has("fuel_max") and b.fuel < d.fuel_max * 0.5:
			out.append({"idx": idx, "item_id": d.fuel_item, "want": int(d.fuel_max - b.fuel)})
		elif d.has("ammo_max") and b.ammo < d.ammo_max * 0.4:
			out.append({"idx": idx, "item_id": d.ammo_item, "want": int(d.ammo_max - b.ammo)})
		elif d.has("foam_max") and b.foam_charges < int(d.foam_max):   # vague 13
			out.append({"idx": idx, "item_id": d.get("foam_item", Defs.COMPONENT),
				"want": int(d.foam_max) - b.foam_charges})
	return out

# ---------------------------------------------------------------- sérialisation

func serialize() -> Dictionary:
	var ch := []
	for idx in charges:
		ch.append([idx, charges[idx]])
	var emp := []
	for cid in emp_until:
		emp.append([cid, emp_until[cid]])
	return {"charges": ch, "emp": emp, "flare_until": flare_until}

static func deserialize(data: Dictionary) -> PowerGrid:
	var g := PowerGrid.new()
	for e in data.get("charges", []):
		g.charges[e[0]] = e[1]
	for e in data.get("emp", []):
		g.emp_until[e[0]] = e[1]
	g.flare_until = int(data.get("flare_until", -1))
	return g
