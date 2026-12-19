class_name SaveLoad
## Sauvegarde/chargement binaire (FileAccess.store_var) de tout l'état de partie.
## VERSION 19 : vague 16 — tutoriel guidé (état + étape courante, écran de
## démarrage et options globales dans user://options.cfg).
## VERSION 18 : vague 15 — armure fine (slot ceinture dans apparel), flag
## interdit des piles, portes interdites, plans minifiables, caravane avancée
## (provisions, animaux de bât, routes, landmarks), étagères et hôpital.
## VERSION 17 : drogues (dépendances, tolérance, politiques), maladies et
## immunités, conteurs/scénarios, événements aléatoires et leçons — vague 14.
## VERSION 16 : défense active (pièges IED armés, obusiers des mortiers, charges
## des éteigneurs, fumée, obus en vol et appels de comms) — vague 13.
## VERSION 15 : minage profond (filons cachés, foreuse, scanners), géothermie
## (geysers), ponts et moulin à eau (vague 12).
## VERSION 14 : sols construisibles, saleté, salles (rôles) et besoins
## d'environnement (vague 11).
## VERSION 13 : structures complexes multi-tuiles (complex_sites).
## VERSION 12 : médecine/artisanat avancé (qualité meubles, serrures portes).
## VERSION 11 : interface avancée (historique, courbes stats, tenues Assign, options).
## VERSION 10 : menaces avancées (raids sapeurs/tireurs/sièges, mécanoïdes,
## infestations et ruches).
## VERSION 9 : animaux avancés (domestication, dressage, gestation, produits,
## enclos, restrictions par colon).
## VERSION 8 : électricité — charges des batteries, bois des générateurs,
## munitions des tourelles.
## VERSION 7 : environnement — biome, météo, carte du monde (sites + caravanes
## du joueur avec leurs colons embarqués), métier Lutte anti-incendie.
## Les sauvegardes v12 (et antérieures) sont chargées et migrées à la volée.

const PATH := "user://colonie.save"
const SAVES_DIR := "user://saves"
const VERSION := 19

static func slot_path(save_name: String) -> String:
	var clean := ""
	for i in save_name.length():
		var ch := save_name[i]
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch in ["_", "-"]:
			clean += ch
		elif ch == " ":
			clean += "_"
	if clean.is_empty():
		clean = "colonie_%d" % int(Time.get_unix_time_from_system())
	return "%s/%s.save" % [SAVES_DIR, clean]

static func save_game(path := PATH, label := "") -> bool:
	if Game.world == null:
		return false
	var dir_abs := ProjectSettings.globalize_path(path.get_base_dir())
	DirAccess.make_dir_recursive_absolute(dir_abs)
	var w := Game.world
	var plants := []
	for idx in w.plants:
		var p: Plant = w.plants[idx]
		plants.append([idx, p.def_id, p.growth])
	var buildings := []
	for idx in w.buildings:
		var b: Building = w.buildings[idx]
		buildings.append([idx, b.def_id, b.hp, b.blueprint, b.natural, b.delivered, b.work_left,
			b.bills.duplicate(true), b.fuel, b.ammo, b.quality, b.locked,
			b.armed, b.shells.duplicate(), b.foam_charges,
			b.forbidden, b.minified, b.minified_quality])   # v18 : allow/forbid & minifiables
	var items := []
	for idx in w.items:
		var ser := []
		for s: ItemStack in w.items[idx]:
			ser.append(s.serialize())
		items.append([idx, ser])
	# objets portés (retirés du monde) : sérialisés comme posés sous le colon,
	# sans toucher à l'état vivant (les jobs ne sont pas sauvegardés)
	for p in Game.pawns:
		if p.carrying.is_empty() or int(p.carrying.get("n", 0)) <= 0:
			continue
		var cs := ItemStack.new()
		cs.id = p.carrying.get("id", Defs.WOOD)
		cs.n = int(p.carrying.get("n", 0))
		cs.quality = int(p.carrying.get("quality", -1))
		cs.rot = ItemStack.fresh_rot(cs.id)
		var cidx: int = w.idx_of(p.tile())
		var merged := false
		for e in items:
			if e[0] == cidx:
				e[1].append(cs.serialize())
				merged = true
				break
		if not merged:
			items.append([cidx, [cs.serialize()]])
	var desig := {}
	for type in w.designations:
		var arr := []
		for idx in w.designations[type]:
			arr.append(idx)
		desig[type] = arr
	var pawns := []
	for p in Game.pawns:
		pawns.append(pawn_data(p))
	var raiders := []
	for r in Game.raiders:
		raiders.append({
			"id": r.id, "pos": [r.pos.x, r.pos.y], "hp": r.hp, "facing": r.facing,
			"fleeing": r.fleeing, "edge": r.spawn_edge,
			"shirt": r.shirt, "skin": r.skin, "hair": r.hair, "hair_style": r.hair_style, "look": r.get_look(),
			"surrendered": r.surrendered, "prisoner": r.prisoner, "food": r.food,
			"feedings": r.feedings, "bed": r.bed_tile, "recruit": r.recruit_until,
			"faction": r.faction,
			"role": r.role, "weapon": r.weapon, "explosives": r.explosives,
			"mech": r.mech, "mech_type": r.mech_type,
			"siege_until": r.siege_until, "mortar_cd": r.mortar_cd,
		})
	var allies := []
	for al in Game.allies:
		allies.append({
			"id": al.id, "pos": [al.pos.x, al.pos.y], "hp": al.hp, "facing": al.facing,
			"edge": al.spawn_edge, "leave_at": al.leave_at, "faction": al.faction,
		})
	var caravans := []
	for c in Game.caravans:
		caravans.append(c.serialize())
	var visitors := []
	for v in Game.visitors:
		visitors.append(v.serialize())
	var animals := []
	for a in Game.animals:
		animals.append({
			"id": a.id, "def_id": a.def_id, "pos": [a.pos.x, a.pos.y],
			"hp": a.hp, "hunt": a.hunt_flag,
			"aname": a.aname, "facing": a.facing, "food": a.food,
			"age_days": a.age_days, "baby": a.baby, "tamed": a.tamed,
			"tame_progress": a.tame_progress, "tame_flag": a.tame_flag,
			"slaughter": a.slaughter_flag, "train": a.train_flags.duplicate(),
			"master_id": (a.master.id if is_instance_valid(a.master) and not a.master.dead else -1),
			"pregnant": a.pregnant_until, "products": a.product_ready.duplicate(),
			"product_cd": a.product_cd, "manhunter": a.manhunter,
		})
	var data := {
		"version": VERSION,
		"save_label": label if not label.is_empty() else ("Sauvegarde rapide" if path == PATH else path.get_file().get_basename()),
		"saved_unix": int(Time.get_unix_time_from_system()),
		"tick": Game.tick,
		"next_id": w.next_id,
		"cam_start": w.cam_start,
		"terrain": w.terrain,
		"floors": w.floors,                       # vague 11
		"floor_plans": w.floor_plans.duplicate(),
		"filth": w.filth.duplicate(),
		"room_roles": w.room_roles.duplicate(),
		"deep": w.deep.duplicate(true),           # vague 12
		"geysers": w.geysers.duplicate(),         # vague 12
		"plants": plants,
		"buildings": buildings,
		"items": items,
		"stock_zones": w.stock_zones,
		"grow_zones": w.grow_zones,
		"pen_zones": w.pen_zones,
		"complex_sites": w.complex_sites.duplicate(),
		"designations": desig,
		"fires": w.fires.duplicate(),
		"pawns": pawns,
		"animals": animals,
		"raiders": raiders,
		"social": (Game.social.serialize() if Game.social != null else []),
		"research": (Game.research.serialize() if Game.research != null else {}),
		"factions": (Game.factions.serialize() if Game.factions != null else {}),
		"quests": (Game.quests.serialize() if Game.quests != null else {}),
		"caravans": caravans,
		"visitors": visitors,
		"allies": allies,
		"caravan_seq": Game.caravan_seq,
		"visitor_seq": Game.visitor_seq,
		"next_caravan_tick": Game.next_caravan_tick,
		"orbital_drop_tick": Game.orbital_drop_tick,
		"pawn_seq": Game.pawn_seq,
		"animal_seq": Game.animal_seq,
		"raider_seq": Game.raider_seq,
		"next_raid_tick": Game.next_raid_tick,
		"raid_count": Game.raid_count,
		# --- vague 4 : environnement
		"biome": Game.biome,
		"weather": (Game.weather_sys.serialize() if Game.weather_sys != null else {}),
		"world_map": (Game.world_map.serialize() if Game.world_map != null else {}),
		# --- vague 5 : électricité
		"power": (Game.power.serialize() if Game.power != null else {}),
		# --- vague 7 : infestations
		"infestation": (Game.infestation.serialize() if Game.infestation != null else {}),
		# --- vague 8 : historique, stats, tenues, options
		"history": Game.history.duplicate(true),
		"stats_history": Game.stats_history.duplicate(true),
		"outfits": Game.outfits.duplicate(true),
		# NB : vitesse par défaut et volume sont des options globales
		# (GameOptions, user://options.cfg), plus écrits dans les sauvegardes.
		# --- vague 13 : défense active
		"smoke_zones": Game.smoke_zones.duplicate(true),
		"pending_shells": Game.pending_shells.duplicate(true),
		"pending_calls": Game.pending_calls.duplicate(true),
		# --- vague 14 : conteurs, événements, leçons
		"storyteller": Game.storyteller,
		"scenario": Game.scenario,
		"events": (Game.events.serialize() if Game.events != null else {}),
		"lessons_seen": Game.lessons_seen.duplicate(),
		"lesson_queue": Game.lesson_queue.duplicate(),
		"active_lesson": Game.active_lesson,
		# --- vague 16 : tutoriel guidé
		"tutorial": (Game.tutorial.serialize() if Game.tutorial != null else {}),
	}
	return _write_atomic(path, data)

## Écriture atomique : données dans `<chemin>.tmp`, puis remplacement du fichier
## cible. L'ancienne sauvegarde n'est jamais détruite tant que la nouvelle n'est
## pas en place (sous Windows, le rename vers un fichier existant échoue : on
## met l'ancien de côté en `.bak`, restauré si la bascule échoue).
static func _write_atomic(path: String, data: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_var(data)
	var err := f.get_error()
	f.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	if err != OK:
		DirAccess.remove_absolute(abs_tmp)
		return false
	var abs_path := ProjectSettings.globalize_path(path)
	var abs_bak := abs_path + ".bak"
	var had_old := FileAccess.file_exists(path)
	if had_old:
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.remove_absolute(abs_bak)
		if DirAccess.rename_absolute(abs_path, abs_bak) != OK:
			DirAccess.remove_absolute(abs_tmp)
			return false
	if DirAccess.rename_absolute(abs_tmp, abs_path) != OK:
		if had_old:
			DirAccess.rename_absolute(abs_bak, abs_path)   # restaure l'ancienne
		DirAccess.remove_absolute(abs_tmp)
		return false
	if had_old:
		DirAccess.remove_absolute(abs_bak)
	return true

# ---------------------------------------------------------------- colons (partagé avec la carte du monde)

## Sérialisation complète d'un colon (sauvegarde et caravanes du joueur).
static func pawn_data(p: Pawn) -> Dictionary:
	return {
		"id": p.id, "name": p.pname, "pos": [p.pos.x, p.pos.y], "facing": p.facing,
		"shirt": p.shirt, "skin": p.skin, "hair": p.hair, "hair_style": p.hair_style,
		"look": p.appearance().look,
		"speed": p.speed_mult,
		"needs": p.needs, "skills": p.skills, "priorities": p.priorities,
		"health": p.health.serialize(), "thoughts": p.thoughts, "tended": p.tended_until,
		"weapon": p.weapon, "wq": p.weapon_quality, "ammo": p.ammo_pouch,
		"drafted": p.drafted,
		"traits": p.traits, "backstory": p.backstory, "age": p.age,
		"schedule": p.schedule, "apparel": p.apparel,
		"allowed_zones": p.allowed_zones.duplicate(),
		"outfit": p.outfit,
		# --- vague 14 : drogues
		"addictions": p.addictions.duplicate(),
		"tolerance": p.tolerance.duplicate(),
		"drug_policy": p.drug_policy.duplicate(),
		# crise mentale en cours (reprise cohérente au chargement)
		"break_id": p.break_id, "break_until": p.break_until,
	}

## Reconstruit un colon depuis ses données (chargement, retour de caravane).
## Le nœud est ajouté à l'arbre et son signal pawn_died câblé ; l'appelant
## décide de l'ajouter à Game.pawns.
static func restore_pawn(pd: Dictionary, ver := VERSION) -> Pawn:
	var p := Pawn.new()
	p.id = pd["id"]
	p.pname = pd["name"]
	p.pos = Vector2(pd["pos"][0], pd["pos"][1])
	p.facing = pd["facing"]
	p.shirt = pd["shirt"]
	p.skin = pd["skin"]
	p.hair = pd["hair"]
	p.hair_style = pd.get("hair_style", 0)
	p.look = pd.get("look", {})  # anciennes sauvegardes : tiré de l'id à la demande
	p.speed_mult = pd["speed"]
	# NB : champs typés (Array[...]/Dictionary[...]) → conversion explicite
	# via assign() : l'assignation directe d'un Array/Dictionary non typé
	# (donnée désérialisée) vers un champ typé est refusée par GDScript.
	p.needs.assign(pd["needs"])
	p.skills.assign(pd["skills"])
	p.priorities.assign(pd["priorities"])
	if ver >= 3 and pd.has("health"):
		p.health = PawnHealth.deserialize(pd["health"])
	else:
		# migration v2 : seul l'hp global était stocké -> répartition
		p.health.set_total_hp(pd.get("hp", 100.0))
	p.thoughts.assign(pd["thoughts"])
	p.tended_until = pd.get("tended", -1)
	# v4 : arme équipée, munitions, mobilisation (v3 : sans arme)
	p.weapon = pd.get("weapon", "")
	p.weapon_quality = pd.get("wq", -1)
	p.ammo_pouch = pd.get("ammo", 0)
	p.drafted = pd.get("drafted", false)
	# v5 : personnalité (v4 et avant : régénérée, planning « tout travail »)
	p.traits.assign(pd.get("traits", []))
	p.backstory = pd.get("backstory", "")
	p.age = pd.get("age", 25.0)
	p.apparel.assign(pd.get("apparel", {}))
	if pd.has("schedule"):
		p.schedule.assign(pd["schedule"])
	else:
		p._default_schedule()
	if p.traits.is_empty() or p.backstory.is_empty():
		p.randomize_personality(Game.rng_event)
	# needs : joie absente avant la v5 → départ à 75 %
	if not p.needs.has("joy"):
		p.needs["joy"] = 75.0
	# skills : clé « passion » absente avant la v5
	for sk in p.skills:
		if not p.skills[sk].has("passion"):
			p.skills[sk]["passion"] = 0
	# métiers apparus avec les vagues 3-6 et 11 : priorité par défaut
	for wk in [Defs.WORK_RESEARCH, Defs.WORK_CRAFT, Defs.WORK_FIREFIGHT, Defs.WORK_ANIMALS,
			Defs.WORK_CLEAN, Defs.WORK_DRILL]:
		if not p.priorities.has(wk):
			p.priorities[wk] = 1 if wk == Defs.WORK_FIREFIGHT else 3
	p.allowed_zones.assign(pd.get("allowed_zones", []))
	p.outfit = pd.get("outfit", "anything")
	# v17 : drogues (absentes avant → politique par défaut, aucune dépendance)
	p.addictions.assign(pd.get("addictions", {}))
	p.tolerance.assign(pd.get("tolerance", {}))
	p._default_drug_policy()
	var pol = pd.get("drug_policy", {})
	if pol is Dictionary and not pol.is_empty():
		p.drug_policy.assign(pol)
	# crise mentale : id absent/inconnu → pas de crise ; sinon l'état ST_BREAK est
	# ré-imposé (cible et délais de la crise sont recalculés par Pawn)
	var brk := str(pd.get("break_id", ""))
	if not brk.is_empty() and Defs.MENTAL_BREAKS.has(brk):
		p.break_id = brk
		p.break_until = int(pd.get("break_until", Game.tick))
		p.state = Pawn.ST_BREAK
	p._refresh_trait_cache()
	p.pawn_died.connect(Game._on_pawn_died)
	Game.add_child(p)
	return p

static func load_game(path := PATH) -> bool:
	# 1) lecture + validation complètes AVANT de toucher à la partie en cours
	var data = _read_file(path)
	if not (data is Dictionary) or not _validate(data):
		return false
	var ver: int = data.get("version", 0)
	# 2) la partie en cours n'est purgée qu'une fois le fichier jugé sain
	# purger l'existant
	for p in Game.pawns:
		p.queue_free()
	for a in Game.animals:
		a.queue_free()
	for r in Game.raiders:
		r.queue_free()
	for c in Game.caravans:
		c.queue_free()
	for v in Game.visitors:
		v.queue_free()
	for al in Game.allies:
		al.queue_free()
	Game.pawns.clear()
	Game.animals.clear()
	Game.raiders.clear()
	Game.caravans.clear()
	Game.visitors.clear()
	Game.allies.clear()
	Game.selected = null
	Game.selected_pawns.clear()
	Game.selection_changed.emit()
	Game.reset_thermal_caches()
	var w := GWorld.new()
	w.setup()
	Game.world = w
	var saved_next_id: int = int(data["next_id"])
	w.next_id = 1   # les plantes/bâtiments restaurés reprennent des ids depuis 2 (leurs ids ne sont pas sauvegardés)
	w.cam_start = data["cam_start"]
	w.terrain = data["terrain"]
	# sols, saleté, rôles de salle (v14 ; absents avant → sols nus)
	if data.has("floors") and data["floors"].size() == w.w * w.h:
		w.floors = data["floors"]
	else:
		w.floors.fill(Defs.FLOOR_NONE)
	w.floor_plans.assign(data.get("floor_plans", {}))
	w.filth.assign(data.get("filth", {}))
	w.room_roles.assign(data.get("room_roles", {}))
	w.deep.assign(data.get("deep", {}))       # vague 12 (v14 et avant : vide)
	w.geysers.assign(data.get("geysers", {}))
	w.rooms_dirty = true
	for e in data["plants"]:
		var p := Plant.new()
		p.id = w.next_thing_id()
		p.def_id = e[1]
		p.growth = e[2]
		p.last_stage = clampi(int(p.growth * 4.0), 0, 4)
		w.plants[e[0]] = p
	for e in data["buildings"]:
		var b := Building.new()
		b.id = w.next_thing_id()
		b.def_id = e[1]
		b.hp = e[2]
		b.blueprint = e[3]
		b.natural = e[4]
		b.delivered = e[5]
		b.work_left = e[6]
		if e.size() >= 8:
			for bill in e[7]:
				b.bills.append(bill)  # v6 : commandes de fabrication
		if e.size() >= 9:
			b.fuel = e[8]       # v8 : bois chargé (générateur)
		if e.size() >= 10:
			b.ammo = e[9]       # v8 : munitions chargées (tourelle)
		if e.size() >= 11:
			b.quality = e[10]   # v12 : qualité du meuble
		if e.size() >= 12:
			b.locked = e[11]    # v12 : serrure de porte
		if e.size() >= 13:
			b.armed = e[12]     # v16 : piège armé
		if e.size() >= 14:
			b.shells.assign(e[13])   # v16 : obusiers du mortier
		if e.size() >= 15:
			b.foam_charges = e[14]   # v16 : charges de l'éteigneur
		if b.def().has("foam_max"):
			b.foam_max = int(b.def().foam_max)
			if e.size() < 15:
				b.foam_charges = b.foam_max   # migration v15 : charges pleines
		if e.size() >= 16:
			b.forbidden = e[15]       # v18 : passage interdit (portes)
		if e.size() >= 17:
			b.minified = e[16]        # v18 : installation d'un meuble démonté
			b.minified_quality = e[17]
		w.buildings[e[0]] = b
		w._index_building(e[0], b)   # index de catégories (même ordre que `buildings`)
	for e in data["items"]:
		var stacks := []
		if ver >= 3:
			for a in e[1]:
				stacks.append(ItemStack.deserialize(a))
		else:
			# migration v2 : dicts {id, n} -> ItemStack ; la péremption des
			# aliments démarre à partir de maintenant (fraîcheur pleine)
			for d in e[1]:
				var s := ItemStack.new()
				s.id = d["id"]
				s.n = d["n"]
				s.quality = -1
				s.rot = ItemStack.fresh_rot(s.id)
				stacks.append(s)
		w.set_item_stacks(e[0], stacks)
	# compteur d'ids : jamais en dessous de la valeur sauvegardée (stable d'un aller-retour à l'autre)
	w.next_id = maxi(saved_next_id, w.next_id)
	w.stock_zones.assign(data["stock_zones"])
	w.grow_zones.assign(data["grow_zones"])
	w.pen_zones.assign(data.get("pen_zones", []))
	w.complex_sites.assign(data.get("complex_sites", []))
	w.fires = data.get("fires", {})
	for type in data["designations"]:
		w.designations[type] = {}
		for idx in data["designations"][type]:
			w.designations[type][idx] = true
	w.prune_orphan_designations()
	Game.tick = data["tick"]
	Game.pawn_seq = data["pawn_seq"]
	Game.animal_seq = data["animal_seq"]
	Game.raider_seq = data.get("raider_seq", 1)
	Game.next_raid_tick = data.get("next_raid_tick", 0)
	Game.raid_count = data.get("raid_count", 0)
	Game.jobs = JobBoard.new(w)
	# relations sociales (v5 ; absentes avant → repartent de zéro)
	Game.social = SocialSystem.deserialize(data.get("social", []))
	# économie & progression (v6 ; absentes avant → vierges)
	Game.research = ResearchSystem.deserialize(data.get("research", {}))
	Game.factions = FactionSystem.deserialize(data.get("factions", {}))
	Game.quests = QuestSystem.deserialize(data.get("quests", {}))
	Game.next_caravan_tick = data.get("next_caravan_tick", 0)
	Game.orbital_drop_tick = data.get("orbital_drop_tick", -1)
	Game.caravan_seq = data.get("caravan_seq", 1)
	Game.visitor_seq = data.get("visitor_seq", 1)
	# environnement (v7 ; absentes avant → tempéré, ciel dégagé, sites neufs)
	Game.biome = data.get("biome", Defs.BIOME_TEMPERATE)
	Game.weather_sys = WeatherSystem.deserialize(data.get("weather", {}))
	Game.world_map = WorldMapSystem.deserialize(data.get("world_map", {}))
	if Game.world_map.sites.is_empty():
		Game.world_map.generate(Game.rng_event)
	# électricité (v8 ; absentes avant → réseau vierge) : état initial sans
	# consommer de bois ni recharger les batteries
	Game.power = PowerGrid.deserialize(data.get("power", {}))
	Game.power.prime()
	Game.infestation = InfestationSystem.deserialize(data.get("infestation", {}))
	# vague 14 : conteur, scénario, événements et leçons (absents avant → défauts)
	Game.storyteller = data.get("storyteller", "equilibre")
	Game.scenario = data.get("scenario", "crashlanded")
	Game.events = EventSystem.deserialize(data.get("events", {}))
	if Game.events.next_tick < 0:
		Game.events.setup(Game.storyteller)
	Game.lessons_seen.assign(data.get("lessons_seen", {}))
	Game.lesson_queue.assign(data.get("lesson_queue", []))
	Game.active_lesson = data.get("active_lesson", "")
	# interface avancée (v11 ; absentes avant → historique vierge, tenues par défaut)
	Game.history.assign(data.get("history", []))
	Game.stats_history.assign(data.get("stats_history", []))
	Game.outfits = data.get("outfits", Defs.OUTFITS.duplicate(true)).duplicate(true)
	# vitesse par défaut et volume : options globales, non restaurés ici
	# défense active (v16 ; absente avant → aucun nuage, obus ni appel en attente)
	Game.smoke_zones.assign(data.get("smoke_zones", []))
	Game.pending_shells.assign(data.get("pending_shells", []))
	Game.pending_calls.assign(data.get("pending_calls", []))
	Game.smoke_dirty = true
	# colons
	var pawn_by_id := {}
	for pd in data["pawns"]:
		var p := restore_pawn(pd, ver)
		Game.pawns.append(p)
		pawn_by_id[p.id] = p
	# animaux
	for ad in data["animals"]:
		var a := Animal.new()
		a.id = ad["id"]
		a.def_id = ad["def_id"]
		a.pos = Vector2(ad["pos"][0], ad["pos"][1])
		a.hunt_flag = ad.get("hunt", false)
		a.rng = Game.make_rng("anim%d" % a.id)
		a.died.connect(Game._on_animal_died)
		Game.add_child(a)
		Game.animals.append(a)
		# le _ready d'Animal règle hp depuis la def ; restaurer après
		a.hp = ad["hp"]
		a.aname = ad.get("aname", "")
		a.facing = ad.get("facing", 1)
		a.food = ad.get("food", 100.0)
		a.age_days = ad.get("age_days", 999.0)
		a.baby = ad.get("baby", false)
		a.tamed = ad.get("tamed", false)
		a.tame_progress = ad.get("tame_progress", 0.0)
		a.tame_flag = ad.get("tame_flag", false)
		a.slaughter_flag = ad.get("slaughter", false)
		a.train_flags.assign(ad.get("train", {}))
		var mid: int = int(ad.get("master_id", -1))
		if mid >= 0 and pawn_by_id.has(mid):
			a.master = pawn_by_id[mid]
		a.pregnant_until = ad.get("pregnant", -1)
		a.product_ready.assign(ad.get("products", {}))
		a.product_cd = ad.get("product_cd", 0)
		a.manhunter = ad.get("manhunter", false)
	# pillards (restaurer les champs APRÈS add_child : _ready les réinitialise)
	for rd in data.get("raiders", []):
		var r := Raider.new()
		r.id = rd["id"]
		r.fleeing = rd.get("fleeing", false)
		r.spawn_edge = rd.get("edge", Vector2i(3, 3))
		r.mech = rd.get("mech", false)
		r.mech_type = rd.get("mech_type", "")
		r.died.connect(Game._on_raider_died)
		Game.add_child(r)
		r.pos = Vector2(rd["pos"][0], rd["pos"][1])
		r.hp = rd["hp"]
		r.facing = rd.get("facing", 1)
		r.shirt = rd.get("shirt", Color(0.4, 0.15, 0.12))
		r.skin = rd.get("skin", r.skin)
		r.hair = rd.get("hair", r.hair)
		r.hair_style = rd.get("hair_style", 0)
		r.look = rd.get("look", {})
		# v4 : captivité (v3 : pillard simple)
		r.surrendered = rd.get("surrendered", false)
		r.surrender_at = Game.tick if r.surrendered else -1
		r.prisoner = rd.get("prisoner", false)
		r.food = rd.get("food", 100.0)
		r.feedings = rd.get("feedings", 0)
		r.bed_tile = rd.get("bed", Vector2i(-1, -1))
		r.recruit_until = rd.get("recruit", -1)
		r.faction = rd.get("faction", "pirates")
		r.role = rd.get("role", "melee")
		r.weapon = rd.get("weapon", "")
		r.explosives = rd.get("explosives", 0)
		r.siege_until = rd.get("siege_until", -1)
		r.mortar_cd = rd.get("mortar_cd", 0)
		Game.raiders.append(r)
	# renforts alliés (v6)
	for ad in data.get("allies", []):
		var al := Raider.new()
		al.id = ad["id"]
		al.friendly = true
		al.faction = ad.get("faction", "merchants")
		al.leave_at = ad.get("leave_at", -1)
		al.died.connect(Game._on_ally_gone)
		Game.add_child(al)
		al.pos = Vector2(ad["pos"][0], ad["pos"][1])
		al.hp = ad["hp"]
		al.facing = ad.get("facing", 1)
		al.spawn_edge = ad.get("edge", Vector2i(3, 3))
		Game.allies.append(al)
	# caravanes marchandes (v6)
	for cd in data.get("caravans", []):
		var c := Caravan.deserialize(cd)
		c.despawned.connect(Game._on_caravan_despawned)
		Game.add_child(c)
		Game.caravans.append(c)
	# visiteurs (v6)
	for vd in data.get("visitors", []):
		var vis := Visitor.deserialize(vd)
		vis.despawned.connect(Game._on_visitor_despawned)
		Game.add_child(vis)
		Game.visitors.append(vis)
	# vague 16 : reprise du tutoriel guidé (migration < v19 : pas de clé)
	if Game.tutorial != null:
		Game.tutorial.restore(data.get("tutorial", {}))
	Game.world_changed.emit()
	Game.selection_changed.emit()
	Game.stats_changed.emit()
	Game.raid_changed.emit()
	return true

## Récupération après un plantage en pleine écriture atomique : si la cible
## manque mais que `<chemin>.bak` existe, on le renomme en place de la cible.
static func _recover_bak(path: String) -> void:
	if FileAccess.file_exists(path) or not FileAccess.file_exists(path + ".bak"):
		return
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".bak"),
			ProjectSettings.globalize_path(path))

## Lit le fichier entier ; null si absent, vide, tronqué ou illisible.
static func _read_file(path: String):
	_recover_bak(path)
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() <= 0:
		return null
	# get_var lit d'abord une longueur (entier 32 bits) puis autant d'octets :
	# on vérifie que le fichier n'est pas tronqué avant, pour éviter l'erreur moteur.
	if f.get_length() < 4:
		return null
	var payload_len: int = f.get_32()
	if payload_len < 0 or payload_len > f.get_length() - f.get_position():
		return null
	f.seek(0)
	var data = f.get_var()
	var err := f.get_error()
	if err != OK and err != ERR_FILE_EOF:
		return null
	return data

## Contrôle les clés indispensables que load_game lit sans valeur par défaut.
static func _validate(data: Dictionary) -> bool:
	var ver: int = int(data.get("version", 0))
	if ver < 2 or ver > VERSION:
		return false
	for k in ["next_id", "cam_start", "tick", "pawn_seq", "animal_seq"]:
		if not data.has(k):
			return false
	for k in ["plants", "buildings", "items", "pawns", "animals", "stock_zones", "grow_zones"]:
		if not (data.get(k) is Array):
			return false
	if not (data.get("designations") is Dictionary):
		return false
	var terr = data.get("terrain")
	if not (terr is PackedInt32Array or terr is Array) or terr.size() != Defs.MAP_W * Defs.MAP_H:
		return false
	for pd in data["pawns"]:
		if not (pd is Dictionary):
			return false
		for k in ["id", "name", "pos", "facing", "shirt", "skin", "hair", "speed",
				"needs", "skills", "priorities", "thoughts"]:
			if not pd.has(k):
				return false
	for ad in data["animals"]:
		if not (ad is Dictionary):
			return false
		for k in ["id", "def_id", "pos", "hp"]:
			if not ad.has(k):
				return false
	for rd in data.get("raiders", []):
		if not (rd is Dictionary):
			return false
		for k in ["id", "pos", "hp"]:
			if not rd.has(k):
				return false
	return true

static func _read_meta(path: String, is_quick: bool) -> Dictionary:
	_recover_bak(path)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var data = f.get_var()
	if not (data is Dictionary):
		return {}
	var t := int(data.get("tick", 0))
	var h := fmod(6.0 + float(t) / Defs.TICKS_PER_HOUR, 24.0)
	var d := 1 + int((t + 6.0 * Defs.TICKS_PER_HOUR) / Defs.TICKS_PER_DAY)
	return {
		"path": path,
		"label": str(data.get("save_label", "Sauvegarde rapide" if is_quick else path.get_file().get_basename())),
		"day": d,
		"hour_str": "%02dh%02d" % [int(h), int(fmod(h, 1.0) * 60.0)],
		"pawns": data.get("pawns", []).size(),
		"unix": int(data.get("saved_unix", FileAccess.get_modified_time(path))),
		"is_quick": is_quick,
	}

## Métadonnées de la sauvegarde rapide ({} si aucune) — écran de démarrage.
static func quick_meta() -> Dictionary:
	_recover_bak(PATH)
	if not FileAccess.file_exists(PATH):
		return {}
	return _read_meta(PATH, true)

static func list_saves() -> Array:
	var out := []
	_recover_bak(PATH)
	if FileAccess.file_exists(PATH):
		var m := _read_meta(PATH, true)
		if not m.is_empty():
			out.append(m)
	var dir := DirAccess.open(SAVES_DIR)
	if dir != null:
		# on collecte d'abord les noms de base (un .bak orphelin compte comme sa
		# sauvegarde : _read_meta le restaure ; lister modifierait le dossier)
		var names: Array[String] = []
		dir.list_dir_begin()
		var fname := dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir():
				var base := fname.trim_suffix(".bak")
				if base.ends_with(".save") and not names.has(base):
					names.append(base)
			fname = dir.get_next()
		dir.list_dir_end()
		for n in names:
			var m := _read_meta("%s/%s" % [SAVES_DIR, n], false)
			if not m.is_empty():
				out.append(m)
	out.sort_custom(func(a, b): return a.unix > b.unix)
	return out

static func delete_save(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK
