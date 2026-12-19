class_name PawnIdentity
extends RefCounted
## Identité : apparence, personnalité, priorités, caches de traits, compétences.
## Module de Pawn : le code est déplacé tel quel depuis pawn.gd ; l'état reste sur le colon
## (référence `p`), qui garde des méthodes de délégation pour l'API publique.

var p: Pawn


func _init(pawn: Pawn) -> void:
	p = pawn


# ================================================================ IDENTITÉ

func randomize_look(rng: RandomNumberGenerator) -> void:
	p.shirt = Color.from_hsv(rng.randf(), 0.55, rng.randf_range(0.5, 0.75))
	p.skin = PawnArt.random_skin(rng)
	p.hair = PawnArt.random_hair(rng)
	var gender := PawnArt.random_gender(rng)
	p.hair_style = PawnArt.random_hair_style(rng, gender)
	p.look = PawnArt.make_look(rng, "colon", "", gender)
	p.speed_mult = rng.randf_range(0.85, 1.15)
	p.pname = Game.unique_name(rng, p, gender)
	for sk in Defs.SKILLS:
		p.skills[sk] = {"lv": rng.randi_range(2, 8), "xp": 0.0, "passion": 0}
	p.priorities = {
		Defs.WORK_DEFENSE: 1, Defs.WORK_DOCTOR: 3, Defs.WORK_HAUL: 3,
		Defs.WORK_BUILD: 2, Defs.WORK_GROW: 2, Defs.WORK_CUT: 3,
		Defs.WORK_MINE: 2, Defs.WORK_DRILL: 3, Defs.WORK_COOK: 3, Defs.WORK_HUNT: 3,
		Defs.WORK_RESEARCH: 3, Defs.WORK_CRAFT: 3, Defs.WORK_FIREFIGHT: 1,
		Defs.WORK_ANIMALS: 3, Defs.WORK_CLEAN: 3,
	}
	_default_drug_policy()
	if p.schedule.is_empty():
		_default_schedule()

func _default_drug_policy() -> void:
	## Politique initiale : les drogues « sociales » (bière, herbe, ambroisie)
	## sont autorisées, les produits durs interdits (le joueur peut changer).
	for drug_id in Defs.DRUGS:
		p.drug_policy[drug_id] = bool(Defs.DRUGS[drug_id].get("policy", false))

func _default_schedule() -> void:
	## Tout « travail » par défaut (le cerveau gère faim/sommeil par besoins,
	## comme avant la vague 2). Le joueur affine via l'onglet Planning.
	p.schedule.clear()
	for i in 24:
		p.schedule.append(1)

func randomize_personality(rng: RandomNumberGenerator) -> void:
	## Histoire, traits, passions, âge et vêtements de départ.
	p.backstory = Defs.BACKSTORIES.keys()[rng.randi() % Defs.BACKSTORIES.size()]
	var bd: Dictionary = Defs.BACKSTORIES[p.backstory]
	for sk in bd.get("skills", {}):
		if p.skills.has(sk):
			p.skills[sk].lv = mini(20, p.skills[sk].lv + int(bd.skills[sk]))
		else:
			p.skills[sk] = {"lv": int(bd.skills[sk]), "xp": 0.0, "passion": 0}
	p.traits.clear()
	for t in bd.get("traits_forced", []):
		p.traits.append(t)
	# 1 à 2 traits aléatoires compatibles (ni doublon ni conflit)
	var extra := rng.randi_range(1, 2)
	var pool: Array = Defs.TRAITS.keys().duplicate()
	for i in extra:
		var tries := 0
		while tries < 12 and not pool.is_empty():
			tries += 1
			var t: String = pool[rng.randi() % pool.size()]
			if p.traits.has(t):
				pool.erase(t)
				continue
			var ok := true
			for mine in p.traits:
				var conflicts: Array = Defs.TRAITS[mine].get("conflicts", [])
				if conflicts.has(t) \
						or Defs.TRAITS[t].get("conflicts", []).has(mine):
					ok = false
					break
			if ok:
				p.traits.append(t)
				pool.erase(t)
				break
	# passions : celle de la backstory (1 flamme, 35 % deux) + 0-2 autres
	var main_passion: String = bd.get("passion", "")
	if not main_passion.is_empty() and p.skills.has(main_passion):
		p.skills[main_passion].passion = 2 if rng.randf() < 0.35 else 1
	var others: Array = Defs.SKILLS.keys().duplicate()
	others.erase(main_passion)
	for i in rng.randi_range(0, 2):
		var sk: String = others[rng.randi() % others.size()]
		p.skills[sk].passion = 1
	p.age = rng.randf_range(21.0, 47.0)
	# vêtements de départ : tunique + pantalon, parfois casquette ou veste cuir
	p.apparel = {}
	p._m_gear._wear("shirt_cloth" if rng.randf() > 0.15 else "vest_leather")
	p._m_gear._wear("pants_cloth")
	if rng.randf() < 0.35:
		p._m_gear._wear("cap_leather")
	if p.schedule.is_empty():
		_default_schedule()
	_refresh_trait_cache()
	assign_smart_priorities()

func assign_smart_priorities() -> void:
	## Adapte les priorités de travail (1..3) aux compétences et passions réelles du colon.
	p.priorities[Defs.WORK_DEFENSE] = 1
	p.priorities[Defs.WORK_FIREFIGHT] = 1
	p.priorities[Defs.WORK_HAUL] = 3
	p.priorities[Defs.WORK_CLEAN] = 3
	for work in Defs.WORKS:
		var sk_id = Defs.WORKS[work].get("skill", null)
		if sk_id == null or str(sk_id).is_empty():
			continue
		if work == Defs.WORK_DEFENSE:
			continue
		var score := p.skill_lv(str(sk_id)) + p.passion(str(sk_id)) * 4
		p.priorities[work] = 1 if score >= 10 else (2 if score >= 6 else 3)

func _refresh_trait_cache() -> void:
	## Agrège les effets des traits une fois pour toutes (les traits ne
	## changent pas en cours de partie).
	p.trait_work_mult = p.trait_float("work_mult", 1.0)
	p.trait_move_mult = p.trait_float("move_mult", 1.0)
	p.trait_mood_offset = 0.0
	p.trait_break_shift = 0.0
	p.hunger_rate = 100.0 / (2.0 * Defs.TICKS_PER_DAY) * p.trait_float("hunger_mult", 1.0)
	for t in p.traits:
		var d: Dictionary = Defs.TRAITS.get(t, {})
		p.trait_mood_offset += d.get("mood_offset", 0.0)
		p.trait_break_shift += d.get("break_shift", 0.0)

func gain_xp(skill: String, amount: float) -> void:
	if not Defs.SKILLS.has(skill):
		return
	if not p.skills.has(skill):
		p.skills[skill] = {"lv": 0, "xp": 0.0, "passion": 0}
	var s: Dictionary = p.skills[skill]
	# passions : ×1.5 (une flamme) ou ×2.25 (deux flammes) l'expérience gagnée
	var pp := int(s.get("passion", 0))
	if pp > 0:
		amount *= 1.5 if pp == 1 else 2.25
	s.xp += amount
	var need: float = 800.0 + s.lv * 300.0
	while s.xp >= need and s.lv < 20:
		s.xp -= need
		s.lv += 1
		need = 800.0 + s.lv * 300.0
