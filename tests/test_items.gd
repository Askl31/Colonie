extends Node
## Test des piles d'objets (ItemStack) : fusion par qualité, péremption,
## prélèvement, sérialisation.

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(42)
	var w := Game.world
	var v := Vector2i(10, 10)

	# --- 1. dépôt et fusion de piles de même qualité
	w.add_item(v, Defs.WOOD, 30)
	w.add_item(v, Defs.WOOD, 20)
	var stacks: Array = w.items_at(v)
	check(stacks.size() == 1 and stacks[0].n == 50, "fusion de piles de même qualité (n=%d)" % stacks[0].n)
	check(stacks[0].quality == -1, "qualité -1 par défaut")
	check(stacks[0].rot == -1, "bois non périssable (rot=-1)")

	# --- 2. qualités distinctes : piles séparées
	w.add_item(v, Defs.WOOD, 7, 2)
	w.add_item(v, Defs.WOOD, 9, 3)
	w.add_item(v, Defs.WOOD, 4, 2)
	stacks = w.items_at(v)
	check(stacks.size() == 3, "3 piles (qualités -1, 2, 3) — %d trouvées" % stacks.size())
	var q2 := w.take_items(v, Defs.WOOD, 100)  # quality-agnostique : prend partout
	check(q2 == 70, "take_items prélève toutes qualités confondues (%d)" % q2)
	check(w.items_at(v).is_empty(), "tuile vidée après prélèvement complet")

	# --- 3. péremption : la viande pourrit à échéance
	var vm := Vector2i(12, 10)
	w.add_item(vm, Defs.MEAT, 5)
	var meat: ItemStack = w.items_at(vm)[0]
	check(meat.is_perishable(), "viande périssable (rot=%d)" % meat.rot)
	check(meat.rot == 6 * Defs.TICKS_PER_DAY, "fraîcheur initiale = 6 jours")
	# faire vieillir la viande jusqu'à pourrissement (tick_items est appelé
	# toutes les 60 ticks : 360000/60 = 6000 appels)
	for i in 6000:
		w.tick_items()
	var rotten_stacks: Array = w.items_at(vm)
	check(rotten_stacks.size() == 1 and rotten_stacks[0].id == Defs.ROTTEN,
		"viande convertie en nourriture avariée")
	check(rotten_stacks[0].n == 5, "quantité conservée à la conversion (%d)" % rotten_stacks[0].n)
	check(w.total_item(Defs.MEAT) == 0, "plus aucune viande fraîche sur cette tuile")
	check(not rotten_stacks[0].is_perishable(), "la nourriture avariée ne pourrit plus")

	# --- 4. fusion conservatrice de la fraîcheur
	var vo := Vector2i(14, 10)
	w.add_item(vo, Defs.MEAT, 3)
	w.items_at(vo)[0].rot = 600  # pile déjà très abîmée
	w.add_item(vo, Defs.MEAT, 2)  # viande fraîche déposée dessus
	var merged: ItemStack = w.items_at(vo)[0]
	check(merged.n == 5, "fusion des viandes (n=%d)" % merged.n)
	check(merged.rot == 600, "la pile fusionnée garde la fraîcheur la plus courte (rot=%d)" % merged.rot)

	# --- 5. sérialisation ItemStack
	var s := ItemStack.new()
	s.id = Defs.MEAL
	s.n = 4
	s.quality = 4
	s.rot = 12345
	var ser: Array = s.serialize()
	var back := ItemStack.deserialize(ser)
	check(back.id == s.id and back.n == s.n and back.quality == s.quality and back.rot == s.rot,
		"sérialisation/désérialisation ItemStack intacte")
	# vague 15 : 5ᵉ champ = flag interdit (forbid) ; les saves antérieures à
	# 4 champs restent lisibles (désérialisation par défaut autorisée)
	check(ser.size() == 5, "format de sérialisation compact (5 champs, forbid en v18)")
	check(not back.forbidden, "pile autorisée par défaut")
	s.forbidden = true
	check(ItemStack.deserialize(s.serialize()).forbidden, "flag interdit sérialisé")
	var old_ser: Array = [s.id, s.n, s.quality, s.rot]
	check(not ItemStack.deserialize(old_ser).forbidden,
		"save à 4 champs (≤ v17) acceptée : pile autorisée")

	# --- 6. la simulation fait vieillir les piles (intégration Game.sim_tick)
	var vr := Vector2i(16, 10)
	w.add_item(vr, Defs.MEAT, 2)
	w.items_at(vr)[0].rot = 300
	Game.sim_tick_for(400)  # >= 5 appels de tick_items (1 toutes les 60 ticks)
	check(w.items_at(vr)[0].id == Defs.ROTTEN, "sim_tick convertit la viande périmée")

	# --- 7. find_item_stacks retrouve les piles
	var found := w.find_item_stacks(Defs.ROTTEN)
	check(found.size() >= 2, "find_item_stacks voit les piles avariées (%d)" % found.size())

	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
