class_name WorldMapSystem
extends RefCounted
## Carte du monde (vague 4) : sites procéduraux autour de la colonie —
## villages alliés, camps de bandits, ruines anciennes — et caravanes du
## joueur qui voyagent entre eux. Les caravanes sont simulées en coulisse :
## les colons membres quittent la carte (retirés de Game.pawns) et
## reviennent avec leur butin.
## Vague 15 : caravane avancée — provisions consommées en route (sinon malus),
## animaux de bât (capacité de butin), foraging, embuscades, campement ;
## routes entre sites proches et landmarks (bonus de foraging à proximité).

const TRAVEL_FACTOR := 8.0      # jours de trajet par unité de distance
const OUTPOST_INCOME := 12      # argent/jour produit par un avant-poste
const OUTPOST_COST_SILVER := 400
const OUTPOST_COST_WOOD := 100
const OUTPOST_COST_STONE := 100
# --- vague 15 : caravane avancée
const BASE_CAPACITY := 75       # poids de butin par colon sans animal de bât
const FOOD_PER_DAY := 1         # repas consommés par membre et par jour
const AMBUSH_BASE := 0.10       # probabilité d'embuscade par jour de route
const CAMP_DAY := 3             # premier jour de campement (récupération)
const CAMP_TICKS := 8 * 2500    # 8 h de pause
const FORAGE_CHANCE := 0.30     # chance de trouver à manger chaque jour
const LANDMARK_BONUS := 0.25     # bonus de foraging près d'un landmark

var sites: Array[Dictionary] = []      # {id, kind: home|settlement|camp|ruin|outpost|mine, name, faction, pos: Vector2, threat, cleared}
var caravans: Array[Dictionary] = []  # {id, site_id, pawn_datas, state: travel|return, arrive_tick, loot, report, days, …vague 15}
var routes: Array[Dictionary] = []    # vague 15 : {a: site_id, b: site_id} — sites proches reliés
var landmarks: Array[Dictionary] = [] # vague 15 : {name, pos: Vector2, kind}
var home := Vector2(0.5, 0.5)
var seq := 1
var caravan_seq := 1
var _outpost_tick := 0      # dernier encaissement des avant-postes

# ---------------------------------------------------------------- génération

func generate(rng: RandomNumberGenerator) -> void:
	sites.clear()
	caravans.clear()
	routes.clear()
	landmarks.clear()
	seq = 1
	caravan_seq = 1
	_outpost_tick = 0
	home = Vector2(0.5, 0.5)
	_add_site("home", "Votre colonie", "", home, 0)
	# villages alliés (une par faction non hostile)
	for fid in ["tribe", "merchants", "empire"]:
		var p := _free_spot(rng)
		if p != Vector2(-1, -1):
			_add_site("settlement", "Village %s" % Defs.FACTIONS[fid].name, fid, p, 0)
	# camps de bandits
	for i in rng.randi_range(2, 4):
		var p := _free_spot(rng)
		if p != Vector2(-1, -1):
			_add_site("camp", "Camp de %s" % Defs.FACTIONS["pirates"].name, "pirates", p,
				rng.randi_range(40, 90))
	# ruines anciennes
	for i in rng.randi_range(3, 6):
		var p := _free_spot(rng)
		if p != Vector2(-1, -1):
			_add_site("ruin", "Ruines anciennes", "", p, 0)
	# vague 15 : routes entre sites proches + landmarks pittoresques
	_gen_routes()
	for lm in [["lac", "Grand lac"], ["col", "Col des vents"], ["bosquet", "Bosquet sacré"]]:
		var lp := _free_spot(rng)
		if lp != Vector2(-1, -1):
			landmarks.append({"kind": lm[0], "name": lm[1], "pos": lp})

func _gen_routes() -> void:
	## Routes entre sites à moins de 0.25 de distance (graphe de déplacement).
	routes.clear()
	for i in sites.size():
		for j in range(i + 1, sites.size()):
			if (sites[i].pos as Vector2).distance_to(sites[j].pos) < 0.25:
				routes.append({"a": sites[i].id, "b": sites[j].id})

func _near_landmark(p: Vector2) -> bool:
	for lm in landmarks:
		if (lm.pos as Vector2).distance_to(p) < 0.12:
			return true
	return false

func _free_spot(rng: RandomNumberGenerator) -> Vector2:
	for attempt in 60:
		var p := Vector2(rng.randf_range(0.08, 0.92), rng.randf_range(0.08, 0.92))
		if p.distance_to(home) < 0.14:
			continue
		var ok := true
		for s in sites:
			if (s.pos as Vector2).distance_to(p) < 0.10:
				ok = false
				break
		if ok:
			return p
	return Vector2(-1, -1)

func _add_site(kind: String, sname: String, faction: String, pos: Vector2, threat: int) -> void:
	sites.append({"id": seq, "kind": kind, "name": sname, "faction": faction,
		"pos": pos, "threat": threat, "cleared": false})
	seq += 1

func site_by_id(sid: int) -> Dictionary:
	for s in sites:
		if s.id == sid:
			return s
	return {}

func site_cleared(sid: int) -> bool:
	var s := site_by_id(sid)
	return not s.is_empty() and s.cleared

func camps() -> Array:
	var out := []
	for s in sites:
		if s.kind == "camp" and not s.cleared:
			out.append(s)
	return out

func active_mining_sites() -> int:
	## Gisements miniers encore exploitables (vague 12).
	var n := 0
	for s in sites:
		if s.kind == "mine" and not s.cleared:
			n += 1
	return n

func add_mining_site(rng: RandomNumberGenerator) -> bool:
	## Vague 12 : le scanner longue portée localise un gisement minier.
	var p := _free_spot(rng)
	if p == Vector2(-1, -1):
		return false
	_add_site("mine", "Gisement minier", "", p, 0)
	return true

# ---------------------------------------------------------------- caravanes

func travel_days(sid: int) -> int:
	var s := site_by_id(sid)
	if s.is_empty():
		return 0
	return clampi(roundi((s.pos as Vector2).distance_to(home) * TRAVEL_FACTOR), 1, 6)

func caravan_to(sid: int) -> bool:
	## Un de nos groupes est-il déjà en route vers ce site ?
	for c in caravans:
		if c.site_id == sid and c.state == "travel":
			return true
	return false

func send_caravan(sid: int, members: Array, pack_animals: Array = []) -> bool:
	## members : Array[Pawn] (non mobilisés, présents sur la carte).
	## Vague 15 : pack_animals — animaux de bât apprivoisés (cheval, dromadaire,
	## bœuf musqué) qui augmentent la capacité de butin. Les provisions sont
	## prises dans le stock : 1 repas/membre/jour de route (au mieux).
	var s := site_by_id(sid)
	if s.is_empty() or s.kind == "home" or members.is_empty():
		return false
	if s.kind == "settlement" and Game.factions.is_hostile(s.faction):
		return false
	# vague 15 : plusieurs caravanes vers un même village marchand sont OK ;
	# un seul groupe par site non marchand à la fois
	if s.kind != "settlement" and caravan_to(sid):
		return false
	var datas := []
	for p in members:
		if p == null or p.dead or p.drafted:
			return false
	if members.size() > 3:
		return false
	# vague 15 : provisions — repas du stock pour le trajet (aller-retour)
	var days := travel_days(sid)
	var food_need: int = members.size() * days * FOOD_PER_DAY
	var food_left: int = Game.take_items_global(Defs.SURVIVAL, food_need)
	food_left += Game.take_items_global(Defs.MEAL, maxi(0, food_need - food_left))
	# vague 15 : animaux de bât (uniquement apprivoisés, adultes, non porteurs)
	var animal_datas: Array = []
	var capacity := members.size() * BASE_CAPACITY
	var slow := 0.0
	for a in pack_animals:
		if a == null or a.dead or not a.tamed or a.baby:
			continue
		if not Defs.PACK_ANIMALS.has(a.def_id):
			continue
		animal_datas.append({
			"def_id": a.def_id, "hp": a.hp, "aname": a.aname,
			"age_days": a.age_days, "train": a.train_flags.duplicate(),
		})
		capacity += int(Defs.ANIMALS[a.def_id].get("carry", 40))
		slow += 0.05   # chaque bête de somme ralentit un peu la caravane
		Game.animals.erase(a)
		if Game.is_selected(a):
			Game.deselect()
		if a.master != null and is_instance_valid(a.master) and not a.master.dead:
			a.master = null
		a.queue_free()
	slow = minf(slow, 0.25)
	for p in members:
		datas.append(SaveLoad.pawn_data(p))
		p.leave_map()
		Game.pawns.erase(p)
		if Game.is_selected(p):
			Game.deselect()
		elif Game.selected_pawns.has(p):
			# membre de la multi-sélection sans être `selected` : retirer sans effacer le reste
			Game.selected_pawns.erase(p)
			Game.selection_changed.emit()
		p.queue_free()
	# la charge ralentit la route : arrivée décalée au prorata
	var arrive := Game.tick + int(roundi(days * Defs.TICKS_PER_DAY * (1.0 + slow)))
	caravans.append({
		"id": caravan_seq, "site_id": sid, "pawn_datas": datas,
		"state": "travel",
		"arrive_tick": arrive,
		"loot": [], "report": "", "days": days,
		# --- vague 15
		"food_left": food_left, "food_need": members.size() * FOOD_PER_DAY,
		"animals": animal_datas, "capacity": capacity,
		"speed_loss": slow, "leg": 0, "next_day_tick": Game.tick + Defs.TICKS_PER_DAY,
	})
	caravan_seq += 1
	var extra := ""
	if food_left < food_need:
		extra = " ATTENTION : provisions insuffisantes (%d/%d repas)." % [food_left, food_need]
	if not animal_datas.is_empty():
		extra += " %d animal%s de bât embarqué%s." % [animal_datas.size(),
			"s" if animal_datas.size() > 1 else "", "s" if animal_datas.size() > 1 else ""]
	Game.toast_requested.emit("Caravane partie pour « %s » (%d jour%s de route).%s"
		% [s.name, days, "s" if days > 1 else "", extra])
	Game.stats_changed.emit()
	Game.selection_changed.emit()
	return true

func found_outpost(sid: int) -> bool:
	## Fonde un avant-poste sur un site épuisé (ruine fouillée, camp rasé).
	var s := site_by_id(sid)
	if s.is_empty() or s.kind != "ruin" and s.kind != "camp":
		return false
	if not s.cleared or s.kind == "outpost":
		return false
	if Game.world.total_item(Defs.WOOD) < OUTPOST_COST_WOOD \
			or Game.world.total_item(Defs.STONE) < OUTPOST_COST_STONE:
		return false
	if Game.take_silver(OUTPOST_COST_SILVER) < OUTPOST_COST_SILVER:
		return false
	Game.take_items_global(Defs.WOOD, OUTPOST_COST_WOOD)
	Game.take_items_global(Defs.STONE, OUTPOST_COST_STONE)
	s.kind = "outpost"
	s.name = "Avant-poste"
	Game.toast_requested.emit("Un avant-poste est fondé : il rapportera %d argent par jour."
		% OUTPOST_INCOME)
	Game.stats_changed.emit()
	return true

# ---------------------------------------------------------------- simulation

func tick() -> void:
	## Appelé tous les 600 ticks (une heure in-game) depuis Game.sim_tick.
	for i in range(caravans.size() - 1, -1, -1):
		var c: Dictionary = caravans[i]
		# vague 15 : vie en route — chaque journée apporte son lot
		# (provisions, foraging, embuscades, campement)
		if c.state == "travel":
			_caravan_road_day(c)
		if Game.tick < c.arrive_tick:
			continue
		if c.state == "travel":
			_resolve_stop(c)
		else:
			_arrive_home(c)
			caravans.remove_at(i)
	# rente des avant-postes : encaissée toutes les 24 h
	if Game.tick - _outpost_tick >= Defs.TICKS_PER_DAY:
		_outpost_tick = Game.tick
		var income := 0
		for s in sites:
			if s.kind == "outpost":
				income += OUTPOST_INCOME
		if income > 0:
			Game.add_silver(income)
			Game.toast_requested.emit("Les avant-postes rapportent %d argent." % income)
			Game.stats_changed.emit()

func _caravan_road_day(c: Dictionary) -> void:
	## Vague 15 : événements d'une journée de route (une fois par jour in-game).
	if Game.tick < int(c.get("next_day_tick", 0)):
		return
	c.next_day_tick = Game.tick + Defs.TICKS_PER_DAY
	c.leg = int(c.get("leg", 0)) + 1
	var rng := Game.rng_event
	var s := site_by_id(c.site_id)
	var msg := ""
	# --- provisions : chaque membre mange un repas
	var food: int = c.get("food_left", 0)
	var need: int = c.get("food_need", 1)
	if food >= need:
		c.food_left = food - need
	elif food > 0:
		c.food_left = 0
		msg = "Provisions épuisées — la caravane ressent la faim."
	else:
		msg = "Sans vivres, la caravane faiblit."
		for pd in c.pawn_datas:
			_injure_member(c, rng.randf_range(2.0, 5.0), pd)
	# --- foraging : cueillette en route (bonus près d'un landmark)
	if not s.is_empty():
		var chance := FORAGE_CHANCE + (LANDMARK_BONUS if _near_landmark(s.pos) else 0.0)
		if rng.randf() < chance:
			var found: int = rng.randi_range(1, 3)
			c.food_left = int(c.get("food_left", 0)) + found
			msg += " Cueillette : +%d repas trouvés." % found
	# --- embuscade : probabilité selon la menace du site et le conteur
	var threat: int = 0 if s.is_empty() else int(s.get("threat", 0))
	var amb_chance: float = AMBUSH_BASE + threat / 1000.0
	var st: Dictionary = Defs.STORYTELLERS.get(Game.storyteller, {})
	amb_chance *= float(st.get("event_mult", 1.0))
	if rng.randf() < amb_chance:
		msg += _resolve_ambush(c, threat)
	# --- campement : au 3ᵉ jour de trajet, une nuit de repos (8 h)
	if int(c.leg) == CAMP_DAY:
		c.arrive_tick += CAMP_TICKS
		for pd in c.pawn_datas:
			_rest_member(pd)
		msg += " La caravane campe pour la nuit."
	if not msg.is_empty():
		Game.toast_requested.emit("Caravane (jour %d) :%s" % [c.leg, msg])

func _resolve_ambush(c: Dictionary, threat: int) -> String:
	## Embuscade sur la route : résolution abstraite (force de frappe de la
	## caravane vs attaquants). Victoire = butin ; défaite = blessés et fuite.
	var rng := Game.rng_event
	var attack := 0.0
	for pd in c.pawn_datas:
		var sk: Dictionary = pd.get("skills", {})
		var melee: int = sk.get(Defs.SK_MELEE, {"lv": 0}).get("lv", 0)
		var shoot: int = sk.get(Defs.SK_SHOOT, {"lv": 0}).get("lv", 0)
		var hp_frac: float = _pd_hp(pd) / 100.0
		attack += float(melee + shoot + 4) * hp_frac
	var ambush_force: float = rng.randf_range(8.0, 20.0) + threat / 10.0
	if attack >= ambush_force:
		var silver: int = rng.randi_range(20, 60)
		c.loot.append([Defs.SILVER, silver])
		Game.factions.adjust("pirates", -2.0)
		return " Embuscade repoussée ! Butin : %d argent." % silver
	for pd in c.pawn_datas:
		_injure_member(c, rng.randf_range(10.0, 25.0), pd)
	return " Embuscade ! La caravane essuie des pertes et fuit."

func _rest_member(pd: Dictionary) -> void:
	## Une nuit de campement : léger regain de santé des membres embarqués.
	var health: Array = pd.get("health", [])
	if health.is_empty():
		return
	var parts: Array = health[0]
	for pe in parts:
		var hp_max: float = PawnHealth.PART_HP.get(pe[0], 20.0)
		pe[1] = minf(hp_max, maxf(0.0, float(pe[1])) + hp_max * 0.08)

func _resolve_stop(c: Dictionary) -> void:
	## Arrivée à destination : commerce, fouille ou assaut selon le site.
	var s := site_by_id(c.site_id)
	if s.is_empty():
		c.state = "return"
		c.arrive_tick = Game.tick + int(c.days) * Defs.TICKS_PER_DAY
		return
	var rng := Game.rng_event
	match s.kind:
		"settlement":
			var mult := 1.0 + Game.factions.get_goodwill(s.faction) / 150.0
			if Game.research != null and Game.research.is_done("trade_negotiation"):
				mult *= 1.15
			var profit: int = roundi(rng.randf_range(40.0, 110.0) * maxf(0.5, mult))
			c.loot.append([Defs.SILVER, profit])
			c.report = "Mission commerciale réussie auprès de %s : +%d argent." % [
				Defs.FACTIONS[s.faction].name, profit]
			Game.factions.adjust(s.faction, 4.0)
		"ruin":
			var silver: int = rng.randi_range(40, 120)
			c.loot.append([Defs.SILVER, silver])
			if rng.randf() < 0.5:
				c.loot.append([Defs.MED2, rng.randi_range(1, 3)])
			if rng.randf() < 0.4:
				c.loot.append([Defs.STEEL, rng.randi_range(15, 40)])
			c.report = "Ruines fouillées : %d argent et des reliques mises au jour." % silver
			# un piège ancien blesse un membre
			if rng.randf() < 0.15 and not c.pawn_datas.is_empty():
				_injure_member(c, rng.randf_range(8.0, 18.0))
				c.report += " Un piège a blessé un membre."
			s.cleared = true
		"mine":
			var ores := [Defs.COMPONENT, Defs.GOLD, Defs.JADE, Defs.PLASTEEL, Defs.URANIUM]
			var ore: String = ores[rng.randi() % ores.size()]
			var n: int = rng.randi_range(20, 45)
			c.loot.append([ore, n])
			c.loot.append([Defs.STEEL, rng.randi_range(20, 40)])
			c.report = "Le gisement a livré %d %s et de l'acier." % [n, Defs.ITEMS[ore].name]
			s.cleared = true
		"camp":
			var attack := 0.0
			for pd in c.pawn_datas:
				var sk: Dictionary = pd.get("skills", {})
				var melee: int = sk.get(Defs.SK_MELEE, {"lv": 0}).get("lv", 0)
				var shoot: int = sk.get(Defs.SK_SHOOT, {"lv": 0}).get("lv", 0)
				var hp_frac: float = _pd_hp(pd) / 100.0
				attack += float(melee + shoot + 4) * hp_frac
			if attack >= float(s.threat):
				var silver: int = rng.randi_range(80, 200)
				c.loot.append([Defs.SILVER, silver])
				c.loot.append([Defs.STEEL, rng.randi_range(15, 40)])
				c.report = "Le camp de bandits est rasé ! Butin : %d argent et de l'acier." % silver
				s.cleared = true
				Game.factions.on_raid_defeated()
				for fid in ["tribe", "merchants", "empire"]:
					Game.factions.adjust(fid, 4.0)
			else:
				for pd in c.pawn_datas:
					_injure_member(c, rng.randf_range(20.0, 40.0), pd)
				c.report = "L'assaut a échoué : la caravane bat en retraite, blessée."
		"outpost":
			c.report = "Halte à l'avant-poste."
		_:
			c.report = ""
	c.state = "return"
	# vague 15 : le retour subit la même lenteur (bêtes de somme) et la
	# capacité limite le butin ramené
	var slow: float = float(c.get("speed_loss", 0.0))
	c.arrive_tick = Game.tick + int(roundi(int(c.days) * Defs.TICKS_PER_DAY * (1.0 + slow)))
	_cap_loot(c)
	c.next_day_tick = Game.tick + Defs.TICKS_PER_DAY
	c.leg = 0
	if not c.report.is_empty():
		Game.toast_requested.emit(c.report)
	Game.stats_changed.emit()

func _cap_loot(c: Dictionary) -> void:
	## Vague 15 : le butin ne dépasse pas la capacité de la caravane — le
	## surplus est laissé sur place (les piles les moins précieuses d'abord).
	var capacity: int = int(c.get("capacity", BASE_CAPACITY))
	var weight := 0
	var kept: Array = []
	var loot: Array = c.loot
	loot.sort_custom(func(a, b): return float(Defs.ITEMS[a[0]].value) > float(Defs.ITEMS[b[0]].value))
	for l in loot:
		if weight + int(l[1]) <= capacity:
			kept.append(l)
			weight += int(l[1])
	if kept.size() < loot.size():
		c.report += " (%d objets laissés sur place faute de portage.)" % (loot.size() - kept.size())
	c.loot = kept

func _pd_hp(pd: Dictionary) -> float:
	## Santé globale d'un colon sérialisé (somme pondérée des parties).
	var health: Array = pd.get("health", [])
	if health.is_empty():
		return 100.0
	var total := 0.0
	var max_total := 0.0
	for pe in health[0]:
		var part: String = pe[0]
		var weight: float = PawnHealth.PART_WEIGHT.get(part, 1.0)
		var hp_max: float = PawnHealth.PART_HP.get(part, 20.0)
		total += weight * maxf(0.0, float(pe[1]))
		max_total += weight * hp_max
	return total / max_total * 100.0 if max_total > 0.0 else 100.0

func _injure_member(c: Dictionary, dmg: float, pd := {}) -> void:
	## Applique des dégâts abstraits à un colon de la caravane (données
	## sérialisées : la santé est réduite au prorata).
	var target: Dictionary = pd
	if target.is_empty() and not c.pawn_datas.is_empty():
		target = c.pawn_datas[Game.rng_event.randi() % c.pawn_datas.size()]
	if target.is_empty():
		return
	var health: Array = target.get("health", [])
	if health.is_empty():
		return
	var parts: Array = health[0]
	var total_w := 0.0
	for pe in parts:
		total_w += PawnHealth.PART_WEIGHT.get(pe[0], 1.0)
	var share := dmg / maxf(1.0, total_w)
	for pe in parts:
		pe[1] = maxf(0.0, float(pe[1]) - share)

func _arrive_home(c: Dictionary) -> void:
	## Retour au bercail : les colons réintègrent la carte, le butin tombe.
	var drop := Game.world.cam_start + Vector2i(-2, -2)
	for pd in c.pawn_datas:
		var p := SaveLoad.restore_pawn(pd)
		p.pos = Vector2(drop.x + 0.5, drop.y + 0.5)
		drop += Vector2i(1, 0)
		if drop.x > Game.world.cam_start.x + 3:
			drop = Vector2i(Game.world.cam_start.x - 2, drop.y + 1)
		Game.pawns.append(p)
	# vague 15 : les animaux de bât reviennent avec la caravane
	# (spawn_animal les ajoute déjà à Game.animals)
	for ad in c.get("animals", []):
		var a := Game.spawn_animal(ad.def_id, drop, false)
		if a != null:
			a.tamed = true
			a.aname = ad.get("aname", "")
			a.age_days = float(ad.get("age_days", 999))
			a.hp = minf(float(Defs.ANIMALS[ad.def_id].hp), float(ad.get("hp", 1e9)))
			a.train_flags.assign(ad.get("train", {}))
			drop += Vector2i(1, 0)
			if drop.x > Game.world.cam_start.x + 3:
				drop = Vector2i(Game.world.cam_start.x - 2, drop.y + 1)
	for l in c.loot:
		Game.world.add_item(Game.world.cam_start + Vector2i(1, -2), l[0], int(l[1]))
	Game.toast_requested.emit("La caravane est de retour ! %d colon%s rentrent au bercail."
		% [c.pawn_datas.size(), "s" if c.pawn_datas.size() > 1 else ""])
	Game.stats_changed.emit()
	Game.selection_changed.emit()

# ---------------------------------------------------------------- sérialisation

func serialize() -> Dictionary:
	var sites_ser := []
	for s in sites:
		sites_ser.append(s.duplicate(true))
	var caravans_ser := []
	for c in caravans:
		caravans_ser.append({
			"id": c.id, "site_id": c.site_id, "pawn_datas": c.pawn_datas,
			"state": c.state, "arrive_tick": c.arrive_tick, "loot": c.loot,
			"report": c.report, "days": c.days,
			# vague 15 : caravane avancée
			"food_left": c.get("food_left", 0), "food_need": c.get("food_need", 1),
			"animals": c.get("animals", []), "capacity": c.get("capacity", BASE_CAPACITY),
			"speed_loss": c.get("speed_loss", 0.0), "leg": c.get("leg", 0),
			"next_day_tick": c.get("next_day_tick", 0),
		})
	return {"sites": sites_ser, "caravans": caravans_ser, "seq": seq,
		"caravan_seq": caravan_seq, "outpost_tick": _outpost_tick,
		"routes": routes.duplicate(true), "landmarks": landmarks.duplicate(true)}

static func deserialize(d: Dictionary) -> WorldMapSystem:
	var m := WorldMapSystem.new()
	for s in d.get("sites", []):
		m.sites.append(s)
	for c in d.get("caravans", []):
		m.caravans.append(c)
	m.seq = d.get("seq", 1)
	m.caravan_seq = d.get("caravan_seq", 1)
	m._outpost_tick = d.get("outpost_tick", 0)
	# v18 : routes & landmarks (régénérées vides sur les saves antérieures)
	for r in d.get("routes", []):
		m.routes.append(r)
	for lm in d.get("landmarks", []):
		m.landmarks.append(lm)
	return m
