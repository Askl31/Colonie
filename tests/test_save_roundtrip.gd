extends Node
## Test d'aller-retour de la sauvegarde : save → load → save doit produire deux
## fichiers équivalents (hors horodatage/label) ; chargement transactionnel
## (fichier tronqué/vide/absent sans effet sur la partie) ; écriture atomique.

const A := "user://rt_a.save"
const B := "user://rt_b.save"
const T := "user://rt_trunc.save"
const E := "user://rt_empty.save"
const BLOCKED := "user://rt_blocked.save"
const IGNORED := ["saved_unix", "save_label"]

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func read_save(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d = f.get_var()
	f.close()
	return d if d is Dictionary else {}

## Compare récursivement deux valeurs ; ajoute les chemins divergents à `out`.
func diff(a, b, path: String, out: Array) -> void:
	if out.size() >= 40:
		return
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k):
				out.append("%s/%s (absent après rechargement)" % [path, str(k)])
			else:
				diff(a[k], b[k], "%s/%s" % [path, str(k)], out)
		for k in b:
			if not a.has(k):
				out.append("%s/%s (nouveau après rechargement)" % [path, str(k)])
	elif (a is Array or a is PackedInt32Array or a is PackedByteArray or a is PackedFloat32Array) \
			and typeof(a) == typeof(b):
		if a.size() != b.size():
			out.append("%s (taille %d vs %d)" % [path, a.size(), b.size()])
			return
		for i in a.size():
			diff(a[i], b[i], "%s[%d]" % [path, i], out)
			if out.size() >= 40:
				return
	elif typeof(a) != typeof(b) or a != b:
		out.append("%s (%s vs %s)" % [path, str(a).left(40), str(b).left(40)])

func spawn_prisoner(at: Vector2i) -> Raider:
	var r := Raider.new()
	r.id = Game.raider_seq
	Game.raider_seq += 1
	r.spawn_edge = at
	r.died.connect(Game._on_raider_died)
	Game.add_child(r)
	r.pos = Vector2(at.x + 0.5, at.y + 0.5)
	Game.raiders.append(r)
	r.skin = Color(0.21, 0.33, 0.45)
	r.hair = Color(0.9, 0.1, 0.3)
	r.hair_style = 2
	r.surrendered = true
	r.surrender_at = Game.tick
	r.prisoner = true
	r.food = 42.0
	r.feedings = 2
	r.bed_tile = at + Vector2i(1, 1)
	return r

func cleanup() -> void:
	for p in [A, B, T, E, BLOCKED]:
		for suffix in ["", ".tmp", ".bak"]:
			var ap := ProjectSettings.globalize_path(p + suffix)
			if FileAccess.file_exists(p + suffix):
				DirAccess.remove_absolute(ap)
			elif DirAccess.dir_exists_absolute(ap):
				DirAccess.remove_absolute(ap)

func _ready() -> void:
	cleanup()
	Game.new_game(4242)
	Game.sim_tick_for(4000)
	var start := Game.world.cam_start
	spawn_prisoner(start + Vector2i(6, 3))
	var crisis: Pawn = Game.pawns[1]
	crisis.break_id = "wander_sad"
	crisis.break_until = Game.tick + 900
	crisis.state = Pawn.ST_BREAK
	var crisis_name := crisis.pname
	var until_before := crisis.break_until
	var tick_before := Game.tick
	check(Game.pawns.size() >= 1 and not Game.world.buildings.is_empty(), "partie de test préparée (tick %d)" % tick_before)

	# ---------------- 1. aller-retour save → load → save
	check(SaveLoad.save_game(A, "A"), "sauvegarde A écrite")
	check(not FileAccess.file_exists(A + ".tmp"), "aucun .tmp résiduel après écriture")
	check(SaveLoad.load_game(A), "chargement de A")
	check(SaveLoad.save_game(B, "B"), "sauvegarde B écrite")
	var da := read_save(A)
	var db := read_save(B)
	for k in IGNORED:
		da.erase(k)
		db.erase(k)
	var diffs := []
	diff(da, db, "", diffs)
	for d in diffs:
		print("   divergence : ", d)
	check(diffs.is_empty(), "A et B équivalentes (%d divergences)" % diffs.size())

	# ---------------- 2. champs précédemment perdus
	var pr2: Raider = null
	for r in Game.raiders:
		if r.prisoner:
			pr2 = r
	check(pr2 != null and pr2.skin.is_equal_approx(Color(0.21, 0.33, 0.45))
			and pr2.hair.is_equal_approx(Color(0.9, 0.1, 0.3)),
		"peau et cheveux du prisonnier conservés")
	var c2: Pawn = null
	for p in Game.pawns:
		if p.pname == crisis_name:
			c2 = p
	check(c2 != null and c2.break_id == "wander_sad" and c2.break_until == until_before
			and c2.state == Pawn.ST_BREAK, "crise mentale en cours conservée")
	Game.sim_tick_for(30)
	check(c2 != null and c2.break_id == "wander_sad", "la crise reprend sans incohérence")
	check(not read_save(A).has("default_speed") and not read_save(A).has("audio_volume"),
		"volume / vitesse par défaut non écrits dans la sauvegarde")
	Game.set_default_speed(3)
	check(SaveLoad.load_game(A) and Game.default_speed == 3,
		"le chargement n'écrase pas la vitesse par défaut")
	Game.set_default_speed(1)

	# ---------------- 3. chargement transactionnel
	var raw := FileAccess.get_file_as_bytes(A)
	var ft := FileAccess.open(T, FileAccess.WRITE)
	@warning_ignore("integer_division")
	ft.store_buffer(raw.slice(0, raw.size() / 2))
	ft.close()
	var fe := FileAccess.open(E, FileAccess.WRITE)
	fe.close()
	Game.new_game(777)
	Game.sim_tick_for(300)
	var n_pawns := Game.pawns.size()
	var t0 := Game.tick
	var w0 := Game.world
	var first_pawn: Pawn = Game.pawns[0]
	check(not SaveLoad.load_game(T), "fichier tronqué : load_game retourne false")
	check(Game.pawns.size() == n_pawns and Game.tick == t0 and Game.world == w0
			and is_instance_valid(first_pawn) and not first_pawn.is_queued_for_deletion(),
		"fichier tronqué : partie intacte (%d colons, tick %d)" % [n_pawns, t0])
	check(not SaveLoad.load_game(E), "fichier vide : false")
	check(not SaveLoad.load_game("user://rt_absent.save"), "fichier absent : false")
	check(Game.pawns.size() == n_pawns and Game.tick == t0 and Game.world == w0,
		"fichier vide/absent : partie intacte")
	# fichier bien formé mais sans clé indispensable
	var bad := read_save(A)
	bad.erase("pawns")
	var fb := FileAccess.open(T, FileAccess.WRITE)
	fb.store_var(bad)
	fb.close()
	check(not SaveLoad.load_game(T) and Game.pawns.size() == n_pawns and Game.world == w0,
		"clé 'pawns' manquante : false, partie intacte")

	# ---------------- 4. écriture atomique : échec simulé
	check(SaveLoad.save_game(BLOCKED, "ok"), "sauvegarde BLOCKED initiale")
	var before := FileAccess.get_file_as_bytes(BLOCKED)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BLOCKED + ".tmp"))
	check(not SaveLoad.save_game(BLOCKED, "ko"), "écriture impossible : save_game retourne false")
	var after := FileAccess.get_file_as_bytes(BLOCKED)
	check(before.size() > 0 and before == after, "ancienne sauvegarde intacte après échec")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(BLOCKED + ".tmp"))
	check(SaveLoad.save_game(BLOCKED, "re") and not FileAccess.file_exists(BLOCKED + ".bak"),
		"réécriture par-dessus l'existant : OK, aucun .bak résiduel")

	cleanup()
	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
