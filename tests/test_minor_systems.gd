extends Node
## Test des correctifs mineurs : échec de raid/caravane sans bord valide,
## déterminisme de new_game, suppressions pendant l'itération (sim_tick et
## explosion), hospitalité sans visiteur orphelin, récupération du .bak.

var failures := 0

## Pillard qui meurt pendant son propre tick (retiré de Game.raiders en pleine boucle).
class KillerRaider extends Raider:
	func tick() -> void:
		take_damage(99999.0)

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func make_raider(v: Vector2i, cls = Raider) -> Raider:
	var r: Raider = cls.new()
	r.id = Game.raider_seq
	Game.raider_seq += 1
	r.spawn_edge = v
	r.died.connect(Game._on_raider_died)
	Game.add_child(r)
	r.pos = Vector2(v.x + 0.5, v.y + 0.5)
	Game.raiders.append(r)
	return r

func animals_signature() -> Array:
	var sig := []
	for a in Game.animals:
		sig.append([a.id, a.def_id, a.pos])
	return sig

func _ready() -> void:
	# ------------------------------------------------ 1. raid/caravane sans bord
	Game.new_game(41)
	var w := Game.world
	var saved_terrain := w.terrain.duplicate()
	w.terrain.fill(Defs.WATER)   # plus aucune tuile franchissable
	var rc := Game.raid_count
	var tp := Game.threat_points()
	Game.tick = 5000
	Game.next_raid_tick = 0
	Game.start_raid(-1, "melee")
	check(Game.raid_count == rc, "raid sans bord : raid_count inchangé (%d)" % Game.raid_count)
	check(Game.threat_points() == tp, "raid sans bord : points de menace inchangés")
	check(Game.next_raid_tick > Game.tick, "raid sans bord : nouvel essai planifié dans le futur")
	check(Game.raiders.is_empty(), "raid sans bord : aucun pillard")
	Game.next_caravan_tick = 0
	var nc := Game.caravans.size()
	Game.spawn_caravan()
	check(Game.caravans.size() == nc, "caravane sans bord : aucune caravane créée")
	check(Game.next_caravan_tick > Game.tick, "caravane sans bord : nouvel essai planifié")
	# sim_tick ne rappelle plus start_raid à chaque tick
	var rc2 := Game.raid_count
	for i in 5:
		Game.sim_tick()
	check(Game.raid_count == rc2, "sim_tick : raid_count stable après échecs")
	# 5) avec un bord valide : le raid compte bien
	w.terrain = saved_terrain
	Game.next_raid_tick = 0
	Game.start_raid(3, "melee")
	check(Game.raid_count == rc + 1 and Game.raiders.size() == 3, "raid réussi : raid_count +1, 3 pillards")

	# ------------------------------------------------ 2. déterminisme new_game
	Game.new_game(123, Defs.BIOME_JUNGLE)
	var sig1 := animals_signature()
	var seq1 := Game.pawn_seq
	var aseq1 := Game.animal_seq
	Game.new_game(123, Defs.BIOME_JUNGLE)
	var sig2 := animals_signature()
	check(not sig1.is_empty() and sig1 == sig2, "même graine : mêmes animaux (ids, espèces, positions)")
	check(Game.pawn_seq == seq1 and Game.animal_seq == aseq1,
		"même graine : pawn_seq/animal_seq identiques (%d/%d)" % [Game.pawn_seq, Game.animal_seq])
	check(Game.pawns[0].id == 1, "pawn_seq repart de 1 (premier colon id %d)" % Game.pawns[0].id)
	Game.new_game(5)
	check(Game.biome == Defs.BIOME_TEMPERATE, "biome vide : retour au défaut (%s)" % Game.biome)

	# ------------------------------------------------ 3. suppressions pendant l'itération
	Game.new_game(7)
	Game.tick = 100
	Game.next_raid_tick = 99999999
	Game.next_caravan_tick = 99999999
	var ref := Game.world.cam_start + Vector2i(10, 10)
	var killer := make_raider(ref, KillerRaider)
	var r2 := make_raider(ref + Vector2i(1, 0))
	var r3 := make_raider(ref + Vector2i(2, 0))
	for r in [r2, r3]:
		r.surrendered = true
		r.surrender_at = Game.tick
		r.position = Vector2(-999, -999)
	Game.sim_tick()
	check(not Game.raiders.has(killer), "sim_tick : le pillard tueur est retiré")
	check(r2.position == r2.pos * Defs.TILE, "sim_tick : le pillard suivant reçoit son tick")
	check(r3.position == r3.pos * Defs.TILE, "sim_tick : le dernier pillard reçoit son tick")
	# explosion : tous les pillards proches meurent (aucun sauté)
	for r in Game.raiders.duplicate():
		r.queue_free()
	Game.raiders.clear()
	var boom := Game.world.cam_start + Vector2i(12, -12)
	var victims: Array[Raider] = []
	for i in 5:
		var rr := make_raider(boom)
		rr.hp = 1.0
		victims.append(rr)
	Combat.explode(boom, 3.0, 80.0, null)
	var dead_n := 0
	for rr in victims:
		if rr.dead:
			dead_n += 1
	check(dead_n == 5, "explosion : les 5 pillards sont tous touchés (%d)" % dead_n)

	# ------------------------------------------------ 4. hospitalité sans bord
	Game.new_game(9)
	Game.world.terrain.fill(Defs.WATER)
	var vis_before := Game.visitors.size()
	var vseq := Game.visitor_seq
	var qn := Game.quests.active.size()
	Game.quests._gen_hospitality()
	check(Game.visitors.size() == vis_before, "hospitalité ratée : aucun visiteur orphelin (%d)" % Game.visitors.size())
	check(Game.quests.active.size() == qn, "hospitalité ratée : aucune quête créée")
	check(Game.visitor_seq == vseq, "hospitalité ratée : visitor_seq restauré")

	# ------------------------------------------------ 5. récupération du .bak
	Game.new_game(11)
	Game.tick = 777
	var path := "user://test_minor_bak.save"
	check(SaveLoad.save_game(path, "Test bak"), "sauvegarde écrite")
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.rename_absolute(abs_path, abs_path + ".bak")   # crash simulé entre les 2 renommages
	check(not FileAccess.file_exists(path) and FileAccess.file_exists(path + ".bak"), ".bak seul présent")
	Game.tick = 0
	check(SaveLoad.load_game(path), "load_game réussit avec .bak seul")
	check(Game.tick == 777, "état restauré depuis le .bak (tick %d)" % Game.tick)
	check(FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"),
		"le .bak a été renommé en sauvegarde")
	# list_saves : .bak orphelin dans le dossier des emplacements
	var slot := SaveLoad.slot_path("test_minor_slot")
	SaveLoad.save_game(slot, "Slot bak")
	var abs_slot := ProjectSettings.globalize_path(slot)
	DirAccess.rename_absolute(abs_slot, abs_slot + ".bak")
	var found := false
	for m in SaveLoad.list_saves():
		if m.path == slot:
			found = true
	check(found and FileAccess.file_exists(slot), "list_saves : .bak orphelin récupéré et listé")
	DirAccess.remove_absolute(abs_path)
	DirAccess.remove_absolute(abs_slot)

	print("")
	print("---- SUCCÈS ----" if failures == 0 else "---- %d ÉCHEC(S) ----" % failures)
	get_tree().quit(0 if failures == 0 else 1)
