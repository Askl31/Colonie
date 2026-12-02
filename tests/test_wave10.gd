extends Node
## Test de la vague 10 : structures complexes multi-tuiles, sélection multiple
## en draft (escouade) et sauvegarde v13.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(777)
	var w := Game.world

	# --- 1. Structure complexe multi-tuiles générée
	check(not w.complex_sites.is_empty(), "complexe multi-tuiles généré (%d)" % w.complex_sites.size())
	var rect: Rect2i = w.complex_sites[0]
	var ox := rect.position.x
	var oy := rect.position.y
	var vault_door := w.building_at(Vector2i(ox + 4, oy + 3))
	var outer_door := w.building_at(Vector2i(ox, oy + 3))
	var sarc := w.building_at(Vector2i(ox + 6, oy + 4))
	var bat := w.building_at(Vector2i(ox + 6, oy + 2))
	check(outer_door != null and outer_door.def_id == Defs.B_DOOR and not outer_door.locked,
		"porte d'entrée du complexe ouverte")
	check(vault_door != null and vault_door.def_id == Defs.B_DOOR and vault_door.locked,
		"porte de la chambre forte verrouillée")
	check(sarc != null and sarc.def_id == Defs.B_SARCOPHAGUS and bat != null and bat.def_id == Defs.B_BATTERY,
		"sarcophage et accumulateur ancien présents dans le complexe")
	check(not w.items_at(Vector2i(ox + 7, oy + 3)).is_empty(),
		"butin technologique présent dans la chambre forte")

	# --- 2. Sélection multiple et mobilisation d'escouade
	var p0: Pawn = Game.pawns[0]
	var p1: Pawn = Game.pawns[1]
	Game.select(p0)
	check(Game.selected_pawns.size() == 1, "sélection simple de 1 colon")
	Game.select_add(p1)
	check(Game.selected_pawns.size() == 2 and Game.selected_pawns.has(p0) and Game.selected_pawns.has(p1),
		"multi-sélection de 2 colons en escouade")
	Game.draft_squad(true)
	check(p0.drafted and p1.drafted, "toute l'escouade est mobilisée")
	# ordre groupé vers deux tuiles proches du camp
	var dest := w.cam_start + Vector2i(2, 0)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			w.remove_plant(dest + Vector2i(dx, dy))
			w.remove_building(dest + Vector2i(dx, dy))
	Game.draft_squad_order(dest)
	check(p0.job.get("kind", "") == "draft_move" and p1.job.get("kind", "") == "draft_move",
		"l'escouade entière reçoit l'ordre de déplacement")
	Game.draft_squad(false)
	check(not p0.drafted and not p1.drafted, "démobilisation groupée réussie")

	# --- 3. Sauvegarde / chargement v13
	var path := "user://test_wave10_v13.save"
	check(SaveLoad.save_game(path, "Test v13"), "sauvegarde v13 écrite")
	check(SaveLoad.load_game(path), "chargement v13 OK")
	check(Game.world.complex_sites.size() == 1 and Game.world.complex_sites[0] == rect,
		"emprise du complexe multi-tuiles conservée après load v13")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
