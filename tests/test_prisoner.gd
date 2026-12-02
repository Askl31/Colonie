extends Node
## Test des prisonniers : reddition d'un pillard, capture vers un lit de
## prison, nourrissage, recrutement (nouveau colon) et libération.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func spawn_raider(v: Vector2i) -> Raider:
	# monde dependent: migre le point de spawn vers une tuile franchissable
	if not Game.world.walkable(v):
		for radius in range(1, 14):
			var found := false
			for dy in range(-radius, radius + 1):
				for dx in range(-radius, radius + 1):
					var n := v + Vector2i(dx, dy)
					if Game.world.walkable(n):
						v = n
						found = true
						break
				if found:
						break
			if found:
					break
	var r := Raider.new()
	r.id = Game.raider_seq
	Game.raider_seq += 1
	r.spawn_edge = v
	r.died.connect(Game._on_raider_died)
	Game.add_child(r)
	r.pos = Vector2(v.x + 0.5, v.y + 0.5)
	Game.raiders.append(r)
	return r

## Force la reddition : martèle de petits coups sous le seuil de PV.
func force_surrender(r: Raider, by: Pawn) -> void:
	for i in 80:
		if r.surrendered or r.dead:
			return
		r.hp = 10.0
		r.take_damage(1.0, by)

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world
	var start := w.cam_start
	var pawn: Pawn = Game.pawns[0]
	pawn.cancel_job()

	# --- 1. reddition d'un pillard gravement blessé
	var r := spawn_raider(start + Vector2i(6, 2))
	force_surrender(r, pawn)
	check(r.surrendered and not r.dead, "le pillard s'est rendu au lieu de mourir/fuir")
	check(not Game.raid_active(), "un pillard rendu n'est plus une menace active")

	# --- 2. lit de prison + capture automatique par un manœuvre
	var bed_v := start + Vector2i(-4, -2)
	w.add_building(bed_v, Defs.B_BED_PRISON, false)
	check(w.building_at(bed_v) != null and w.building_at(bed_v).def().get("prison", false),
		"lit de prison posé")
	var captured := false
	for i in 40:
		Game.sim_tick_for(150)
		if r.prisoner:
			captured = true
			break
	check(captured, "le pillard a été capturé et mené au lit")
	check(r.bed_tile == bed_v, "installé dans son lit de prison")
	check(r.pos.distance_to(Vector2(bed_v.x + 0.5, bed_v.y + 0.5)) < 1.0,
		"le prisonnier est physiquement au lit")

	# --- 3. nourrissage automatique quand il a faim
	r.food = 8.0
	w.add_item(start + Vector2i(0, 3), Defs.MEAL, 3)
	var fed := false
	for i in 40:
		Game.sim_tick_for(150)
		if r.food > 90.0:
			fed = true
			break
	check(fed, "le prisonnier affamé a été nourri (faim %.0f)" % r.food)
	check(r.feedings >= 1, "le repas compte pour le recrutement (%d)" % r.feedings)

	# --- 4. recrutement : il rejoint la colonie
	var pawns_before := Game.pawns.size()
	var recruited := false
	var new_pawn: Pawn = null
	for i in 50:
		r.recruit_until = 0  # contournement du délai pour le test
		if Game.recruit_prisoner(r):
			recruited = true
			break
	check(recruited, "le prisonnier a accepté le recrutement")
	check(Game.pawns.size() == pawns_before + 1,
		"un nouveau colon rejoint la colonie (%d → %d)" % [pawns_before, Game.pawns.size()])
	new_pawn = Game.pawns[Game.pawns.size() - 1]
	check(not new_pawn.dead and new_pawn.thoughts.has("recruited"),
		"le recruté est vivant et bienvenu (pensée 'recruited')")
	check(not Game.raiders.has(r), "le prisonnier n'est plus dans la liste des pillards")

	# --- 5. libération : le second prisonnier repart de lui-même
	var r2 := spawn_raider(start + Vector2i(6, 4))
	force_surrender(r2, pawn)
	check(r2.surrendered, "second pillard rendu")
	var captured2 := false
	for i in 40:
		Game.sim_tick_for(150)
		if r2.prisoner:
			captured2 = true
			break
	check(captured2, "second prisonnier capturé (lit libéré par le recrutement)")
	Game.release_prisoner(r2)
	check(not r2.prisoner and r2.fleeing, "libération : il reprend sa liberté et s'enfuit")
	var gone := false
	for i in 60:
		Game.sim_tick_for(150)
		if not Game.raiders.has(r2):
			gone = true
			break
	check(gone, "le prisonnier libéré a quitté la carte")

	# --- 6. sauvegarde/rechargement d'un prisonnier (v4)
	var r3 := spawn_raider(start + Vector2i(6, 6))
	force_surrender(r3, pawn)
	r3.prisoner = true
	r3.bed_tile = bed_v
	r3.food = 55.0
	r3.feedings = 2
	var path := "user://test_prisoner_v4.save"
	check(SaveLoad.save_game(path, "Test prisonnier v4"), "sauvegarde v4 écrite")
	check(SaveLoad.load_game(path), "chargement de la sauvegarde v4")
	var restored: Raider = null
	for rr in Game.raiders:
		if rr.prisoner:
			restored = rr
	check(restored != null, "le prisonnier est restauré au chargement")
	if restored != null:
		check(restored.food == 55.0 and restored.feedings == 2,
			"état de captivité conservé (faim %.0f, repas %d)" % [restored.food, restored.feedings])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_finish()

func _finish() -> void:
	var verdict := "ÉCHEC" if failures > 0 else "SUCCÈS"
	print("---- %s ----" % verdict)
	get_tree().quit(1 if failures > 0 else 0)
