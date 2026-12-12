class_name HudTools
extends RefCounted
## Outils et désignations (clic, rectangle, blueprints).
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD


func _init(h: HUD) -> void:
	hud = h


## Hauteur (en tuiles) dont le sprite d'une plante dépasse AU-DESSUS de sa tuile, par genre.
## Arbres : texture 68x88 à l'échelle ≤ 0.36, tronc ancré à y+8-78*sc+5 → cime à ≈ 15 px
## (< 1 tuile de 16 px) au-dessus de la tuile (world_view.gd `_sync_tile`). Les buissons et
## plantes sauvages ne dépassent pas de leur tuile.
const SPRITE_ROWS_ABOVE := {"tree": 1}

## Tuile de la plante (d'un des genres `kinds`) dont le sprite recouvre la tuile `v`.
## Priorité à la tuile elle-même, puis aux tuiles en dessous (la plus proche d'abord) dont
## le sprite remonte jusqu'à `v`. Renvoie Vector2i(-1, -1) si aucune.
func plant_covering(v: Vector2i, kinds: Array) -> Vector2i:
	var w := Game.world
	var max_rows := 0
	for k in kinds:
		max_rows = maxi(max_rows, int(SPRITE_ROWS_ABOVE.get(k, 0)))
	for d in range(0, max_rows + 1):
		var pv := v + Vector2i(0, d)
		if not w.in_bounds(pv):
			break
		var p: Plant = w.plant_at(pv)
		if p != null:
			var kind: String = p.def().kind
			if kind in kinds and d <= int(SPRITE_ROWS_ABOVE.get(kind, 0)):
				return pv
	return Vector2i(-1, -1)


func _set_tool(t: Dictionary) -> void:
	hud.tool = t
	if hud.view != null:
		hud.view.tool = t
	hud._refresh_tool_hint()

func _clear_tool() -> void:
	hud.tool = {}
	if hud.view != null:
		hud.view.tool = {}
	hud._refresh_tool_hint()

func cancel_tool() -> void:
	_clear_tool()
	if hud.view != null:
		hud.view.drag_start = Vector2i(-1, -1)

func get_tool() -> Dictionary:
	return hud.tool

func apply_tool_rect(a: Vector2i, b: Vector2i) -> void:
	if hud.tool.is_empty():
		return
	var w := Game.world
	var p0 := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var p1 := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	var rect := Rect2i(p0, p1 - p0 + Vector2i.ONE).intersection(Rect2i(2, 2, w.w - 4, w.h - 4))
	match hud.tool.get("kind", ""):
		"zone_stock":
			if rect.has_area():
				w.add_stock_zone(rect)
				_clear_tool()
				if hud.active_menu == "zones":
					hud._rebuild_panels()
				if hud.view != null:
					hud.view.zones_layer.queue_redraw()
		"zone_grow":
			if rect.has_area():
				w.add_grow_zone(rect, hud.tool.get("plant", Defs.P_RICE))
				_clear_tool()
				if hud.active_menu == "zones":
					hud._rebuild_panels()
				if hud.view != null:
					hud.view.zones_layer.queue_redraw()
		"zone_pen":
			if rect.has_area():
				w.add_pen_zone(rect)
				_clear_tool()
				if hud.active_menu == "zones":
					hud._rebuild_panels()
				if hud.view != null:
					hud.view.zones_layer.queue_redraw()
		"zone_restrict":
			var rp: Pawn = hud.tool.get("pawn", null)
			if rp != null and rect.has_area():
				rp.allowed_zones.append(rect)
				_clear_tool()
				hud._rebuild_panels()
				if hud.view != null:
					hud.view.zones_layer.queue_redraw()
		"zone_erase":
			if rect.has_area():
				w.erase_zone_rect(rect)
				_clear_tool()
				if hud.active_menu == "zones":
					hud._rebuild_panels()
				if hud.view != null:
					hud.view.zones_layer.queue_redraw()
		"build_floor":
			# chantiers de sol (vague 11) : un plan par tuile franchissable
			var fl_id: int = int(hud.tool.get("floor_id", Defs.FLOOR_WOOD))
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var fv := Vector2i(x, y)
					if w.walkable(fv) and w.building_at(fv) == null:
						w.set_floor_plan(fv, fl_id)
			_clear_tool()
			if hud.view != null:
				hud.view.items_layer.queue_redraw()
		"build":
			var def_id: String = hud.tool.def_id
			var d: Dictionary = Defs.BUILDINGS[def_id]
			if d.get("blocks", false):
				for y in range(rect.position.y, rect.position.y + rect.size.y):
					for x in range(rect.position.x, rect.position.x + rect.size.x):
						var edge := x == rect.position.x or y == rect.position.y \
								or x == rect.position.x + rect.size.x - 1 \
								or y == rect.position.y + rect.size.y - 1
						if edge:
							_place_blueprint(Vector2i(x, y), def_id)
			else:
				for y in range(rect.position.y, rect.position.y + rect.size.y):
					for x in range(rect.position.x, rect.position.x + rect.size.x):
						_place_blueprint(Vector2i(x, y), def_id)
			if hud.view != null:
				hud.view.items_layer.queue_redraw()
		"chop":
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var v := Vector2i(x, y)
					var p: Plant = w.plant_at(v)
					if p != null and p.def().kind == "tree":
						w.designate("chop", v)
			# clic simple sur la cime : l'arbre dessiné au-dessus de sa tuile (2.5D)
			if rect.size == Vector2i.ONE:
				var covered := plant_covering(rect.position, ["tree"])
				if covered.x >= 0:
					w.designate("chop", covered)
			if hud.view != null:
				hud.view.desig_layer.queue_redraw()
			_clear_tool()
		"mine":
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var v := Vector2i(x, y)
					var bl: Building = w.building_at(v)
					if bl != null and bl.natural:
						w.designate("mine", v)
			if hud.view != null:
				hud.view.desig_layer.queue_redraw()
			_clear_tool()
		"harvest":
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var v := Vector2i(x, y)
					var p: Plant = w.plant_at(v)
					if p != null and (p.def().kind == "bush" or p.def().kind == "wild"):
						w.designate("harvest", v)
			if hud.view != null:
				hud.view.desig_layer.queue_redraw()
			_clear_tool()
		"deconstruct":
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var v := Vector2i(x, y)
					var bl: Building = w.building_at(v)
					if bl != null and not bl.natural and not bl.blueprint:
						w.designate("deconstruct", v)
			if hud.view != null:
				hud.view.desig_layer.queue_redraw()
			_clear_tool()
		"cancel":
			var plans_changed := false
			for y in range(rect.position.y, rect.position.y + rect.size.y):
				for x in range(rect.position.x, rect.position.x + rect.size.x):
					var v := Vector2i(x, y)
					for type in ["chop", "mine", "harvest", "deconstruct", "loot"]:
						w.undesignate(type, v)
					if w.cancel_blueprint(v):
						plans_changed = true
					if w.cancel_floor_plan(v):
						plans_changed = true
			for a2 in Game.animals:
				if rect.has_point(a2.tile()):
					a2.hunt_flag = false
					a2.tame_flag = false
					a2.slaughter_flag = false
			if hud.view != null:
				hud.view.desig_layer.queue_redraw()
				if plans_changed:
					hud.view.items_layer.queue_redraw()
			_clear_tool()

func _place_blueprint(v: Vector2i, def_id: String) -> void:
	var w := Game.world
	if w.building_at(v) != null:
		return
	# vague 12 : seul le pont se pose sur l'eau
	if w.t_at(v) == Defs.WATER and not Defs.BUILDINGS[def_id].get("bridge", false):
		return
	# vague 13 : les pièges IED ne se posent pas côte à côte
	if Defs.BUILDINGS[def_id].get("trap", false):
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Building = w.building_at(v + d)
			if nb != null and nb.def().get("trap", false):
				return
	var plan := w.add_building(v, def_id, true)
	# vague 15 : meuble minifiable + item démonté disponible → installation
	# (l'item remplace les matériaux, travail ÷ 4)
	if plan != null and Defs.BUILDINGS[def_id].get("minifiable", false) \
			and w.total_item("minified_" + def_id) > 0:
		plan.minified = true
		plan.work_left *= 0.25

func apply_tool_click(v: Vector2i) -> bool:
	if hud.tool.is_empty():
		return false
	match hud.tool.get("kind", ""):
		"build":
			var def_id: String = hud.tool.def_id
			var d: Dictionary = Defs.BUILDINGS[def_id]
			if not d.get("blocks", false):
				_place_blueprint(v, def_id)
				if hud.view != null:
					hud.view.items_layer.queue_redraw()
				return true
		"build_floor":
			# clic simple : un chantier de sol sur la tuile
			var w := Game.world
			if w.walkable(v) and w.building_at(v) == null:
				w.set_floor_plan(v, int(hud.tool.get("floor_id", Defs.FLOOR_WOOD)))
				if hud.view != null:
					hud.view.items_layer.queue_redraw()
			return true
		"hunt":
			for a in Game.animals:
				if not a.dead and a.tile().distance_to(v) <= 1:
					a.hunt_flag = true
					_clear_tool()
					return true
		"tame":
			for a in Game.animals:
				if not a.dead and not a.tamed and not a.manhunter \
						and a.def().get("tameable", false) and a.tile().distance_to(v) <= 1:
					a.tame_flag = true
					_clear_tool()
					return true
		"slaughter":
			for a in Game.animals:
				if not a.dead and a.tamed and a.tile().distance_to(v) <= 1:
					a.slaughter_flag = true
					_clear_tool()
					return true
		"loot":
			# clic sur un sarcophage : désignation de fouille
			var bl: Building = Game.world.building_at(v)
			if bl != null and bl.def().get("loot", false):
				Game.world.designate("loot", v)
				if hud.view != null:
					hud.view.desig_layer.queue_redraw()
				_clear_tool()
				return true
		"bombard":
			# vague 13 : tir indirect — le mortier reste sélectionnable pour
			# enchaîner les tirs tant qu'il reste des obus.
			var mi: int = int(hud.tool.get("mortar", -1))
			if mi < 0:
				return false
			var mtile: Vector2i = Game.world.xy(mi)
			var shell: String = hud.tool.get("shell", Defs.SHELL_HE)
			if DefenseSystem.bombard(mtile, v, shell):
				return true
			hud.show_toast("Tir impossible : obus manquant, hors de portée (15–80) ou cible invalide.")
			return true
	return false

# ================================================================ sauvegarde
