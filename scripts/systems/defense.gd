class_name DefenseSystem
extends RefCounted
## Vague 13 — défense active : pièges IED, mortier joueur, éteigneur à mousse
## et console de comms. Les effets sont pilotés depuis la boucle de simulation
## (`Game.sim_tick`) ; les pièges se déclenchent au déplacement des pillards
## (`Raider._check_traps`).

const CALL_DELAY := 6 * Defs.TICKS_PER_HOUR   # délai de réponse d'un appel (6 h)
const SHELL_FLIGHT_TICKS := 45                # temps de vol d'un obus de mortier
const SMOKE_TICKS := 1800                     # durée d'un nuage de fumée (30 s)
const SMOKE_VISION := 6.0                     # vision réduite dans la fumée
const EMP_DURATION := 2400                    # coupure EMP (40 s)

# Cache des besoins de ravitaillement des mortiers (non électriques) : recalculé
# au plus une fois par tick de simulation, pour ne pas scanner les bâtiments à
# chaque recherche de tâche.
static var _mortar_need_tick := -1
static var _mortar_needs: Array = []

# ---------------------------------------------------------------- pièges IED

## Déclenche le piège de la tuile `v` (pillard ou animal qui marche dessus).
## Renvoie true si un piège armé a explosé (usage unique : il est détruit).
static func trigger_trap(v: Vector2i, _victim = null) -> bool:
	var w := Game.world
	if w == null:
		return false
	var b: Building = w.building_at(v)
	if b == null or b.blueprint or not b.def().get("trap", false) or not b.armed:
		return false
	var kind: String = b.def().get("trap_kind", "incendiary")
	# le piège est retiré avant l'effet : l'explosion ne l'endommage pas lui-même
	b.armed = false
	w.remove_building(v)
	match kind:
		"incendiary":
			Combat.explode(v, 2.5, 18.0, null)
			_ignite_near(v, 2, 6)
		"emp":
			# le piège n'est pas un nœud du réseau : on coupe les réseaux dont
			# un nœud est dans un rayon de 3 tuiles autour de lui
			if Game.power != null:
				Game.power.emp_area(v, 3.0, EMP_DURATION)
			Combat.explode(v, 1.5, 6.0, null)
		"firefoam":
			_extinguish_near(v, 3)
			Combat.explode(v, 1.5, 6.0, null)
		"antigrain":
			Combat.explode(v, 4.0, 26.0, null)
		"smoke":
			add_smoke(v, 4.0, SMOKE_TICKS)
			Combat.explode(v, 1.5, 5.0, null)
	Game.log_event("Piège IED (%s) déclenché." % kind, "Raids")
	return true

# ---------------------------------------------------------------- mortier

## Le mortier peut-il tirer ? (bâtiment posé, obus en stock, portée 15–80)
static func mortar_can_fire(mortar_tile: Vector2i, target: Vector2i, shell: String) -> bool:
	var w := Game.world
	if w == null:
		return false
	var b: Building = w.building_at(mortar_tile)
	if b == null or b.blueprint or not b.def().get("mortar", false):
		return false
	var d: float = Vector2(mortar_tile).distance_to(Vector2(target))
	if d < float(b.def().get("range_min", 15.0)) or d > float(b.def().get("range_max", 80.0)):
		return false
	return int(b.shells.get(shell, 0)) > 0

## Ordre « Bombarder » : consomme un obus et programme l'impact (tir indirect,
## sans ligne de vue). Renvoie false si le tir est impossible.
static func bombard(mortar_tile: Vector2i, target: Vector2i, shell: String) -> bool:
	if not mortar_can_fire(mortar_tile, target, shell):
		return false
	var b: Building = Game.world.building_at(mortar_tile)
	b.shells[shell] = int(b.shells.get(shell, 0)) - 1
	Game.pending_shells.append({"tick": Game.tick + SHELL_FLIGHT_TICKS,
		"target": target, "shell": shell})
	Game.spawn_tracer(Vector2(mortar_tile.x + 0.5, mortar_tile.y + 0.5) * Defs.TILE,
		Vector2(target.x + 0.5, target.y + 0.5) * Defs.TILE, Color(0.92, 0.72, 0.34))
	toast_safe("Mortier : obus parti (impact dans ~1 s).")
	return true

## Impacts des obus en vol (appelé toutes les 15 ticks).
static func shell_tick() -> void:
	if Game.pending_shells.is_empty():
		return
	var keep: Array = []
	for s in Game.pending_shells:
		if Game.tick >= int(s.tick):
			_impact(s.target, s.shell)
		else:
			keep.append(s)
	Game.pending_shells.assign(keep)

static func _impact(target: Vector2i, shell: String) -> void:
	match shell:
		Defs.SHELL_HE:
			Combat.explode(target, 3.0, 30.0, null)
		Defs.SHELL_INC:
			Combat.explode(target, 2.5, 18.0, null)
			_ignite_near(target, 2, 8)
		Defs.SHELL_SMOKE:
			add_smoke(target, 4.0, SMOKE_TICKS)
	Game.log_event("Impact d'obus (%s)." % shell, "Raids")

## Obusiers à réapprovisionner (bâtiments mortier non électriques). Le scan est
## coûteux (tous les bâtiments) : cache throttlé à 120 ticks, et recalculé si
## l'horloge recule (nouvelle partie / chargement).
static func mortar_supply_needs() -> Array:
	if _mortar_need_tick <= Game.tick and Game.tick - _mortar_need_tick < 120:
		return _mortar_needs
	_mortar_need_tick = Game.tick
	_mortar_needs = []
	var w := Game.world
	if w == null:
		return _mortar_needs
	for idx in w.bcat("mortar"):
		var b: Building = w.buildings.get(idx)
		if b == null or b.blueprint or not b.def().get("mortar", false):
			continue
		var item_id: String = b.def().get("shell_item", Defs.SHELL_HE)
		var cap: int = int(b.def().get("shell_max", 15))
		var have := 0
		for sid in b.shells:
			have += int(b.shells[sid])
		if have < cap * 0.4:
			_mortar_needs.append({"idx": idx, "item_id": item_id, "want": cap - have})
	return _mortar_needs

# ---------------------------------------------------------------- éteigneur

## Passe des éteigneurs à mousse (60 ticks) : un éteigneur alimenté et chargé
## éteint automatiquement un feu dans sa salle.
static func popper_tick() -> void:
	if Game.power == null or Game.world == null:
		return
	for idx in Game.power.powered:
		if not Game.power.powered[idx]:
			continue
		var b: Building = Game.world.buildings.get(idx)
		if b == null or b.blueprint or not b.def().get("power", {}).get("popper", false):
			continue
		if b.foam_charges <= 0:
			continue
		var v := Game.world.xy(idx)
		var room: Room = Game.world.room_at(v)
		var fire_tile := _find_fire_in_room(v, room, 6)
		if fire_tile == Vector2i(-1, -1):
			continue
		Game.world.extinguish(fire_tile)
		b.foam_charges -= 1
		toast_safe("Éteigneur à mousse : feu éteint.")

static func _find_fire_in_room(center: Vector2i, room: Room, radius: int) -> Vector2i:
	var w := Game.world
	for idx in w.fires:
		var v := w.xy(idx)
		if v.distance_to(center) > radius:
			continue
		if room == null or w.room_at(v) == room:
			return v
	return Vector2i(-1, -1)

# ---------------------------------------------------------------- console de comms

## Appel depuis une console de comms alimentée. Programme une réponse après
## `CALL_DELAY` (sauf le marchand orbital, qui garde son propre délai d'1 jour).
static func request_call(console_idx: int, kind: String) -> bool:
	if Game.power == null or not Game.power.is_on(console_idx):
		return false
	match kind:
		"reinforcements":
			if Game.factions == null \
					or Game.factions.get_goodwill("merchants") < FactionSystem.ALLY_GOODWILL:
				toast_safe("Les colporteurs refusent : goodwill insuffisant.")
				return false
			if Game.take_silver(FactionSystem.ALLY_SILVER) < FactionSystem.ALLY_SILVER:
				toast_safe("Pas assez d'argent (200 requis).")
				return false
			Game.pending_calls.append({"kind": kind, "tick": Game.tick + CALL_DELAY})
			toast_safe("Renforts demandés : réponse dans quelques heures.")
		"trader":
			return Game.call_orbital_trader()
		"quest":
			if Game.quests == null or not Game.quests.can_request():
				toast_safe("Aucune quête disponible pour l'instant.")
				return false
			Game.pending_calls.append({"kind": kind, "tick": Game.tick + CALL_DELAY})
			toast_safe("Quête demandée : réponse dans quelques heures.")
		_:
			return false
	return true

## Réponses aux appels arrivées à échéance (60 ticks).
static func calls_tick() -> void:
	if Game.pending_calls.is_empty():
		return
	var keep: Array = []
	for c in Game.pending_calls:
		if Game.tick >= int(c.tick):
			match c.kind:
				"reinforcements":
					Game.spawn_allies(2)
				"quest":
					if Game.quests != null:
						Game.quests.request_quest()
		else:
			keep.append(c)
	Game.pending_calls.assign(keep)

# ---------------------------------------------------------------- fumée

static func add_smoke(center: Vector2i, radius: float, ticks: int) -> void:
	Game.smoke_zones.append({"cx": center.x, "cy": center.y, "radius": radius,
		"until": Game.tick + ticks})
	Game.smoke_dirty = true

## Une tuile est-elle dans un nuage de fumée actif ?
static func smoke_at(v: Vector2i) -> bool:
	for z in Game.smoke_zones:
		if Game.tick < int(z.until) \
				and Vector2(v).distance_to(Vector2(int(z.cx), int(z.cy))) <= float(z.radius):
			return true
	return false

## Purge des nuages expirés (60 ticks).
static func smoke_tick() -> void:
	if Game.smoke_zones.is_empty():
		return
	var keep: Array = []
	for z in Game.smoke_zones:
		if Game.tick < int(z.until):
			keep.append(z)
		else:
			Game.smoke_dirty = true
	Game.smoke_zones.assign(keep)

# ---------------------------------------------------------------- utilitaires

static func _ignite_near(center: Vector2i, radius: int, max_fires: int) -> void:
	var w := Game.world
	var lit := 0
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if lit >= max_fires:
				return
			var v := center + Vector2i(dx, dy)
			if w.in_bounds(v) and w.ignite(v, 2400):
				lit += 1

static func _extinguish_near(center: Vector2i, radius: int) -> void:
	var w := Game.world
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var v := center + Vector2i(dx, dy)
			if w.in_bounds(v):
				w.extinguish(v)

static func toast_safe(text: String) -> void:
	Game.toast_requested.emit(text)
