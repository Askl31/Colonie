class_name HudGizmos
extends RefCounted
## Actions contextuelles de l'inspecteur (« gizmos ») : rangée de boutons icônes avec infobulle
## et raccourci, selon la sélection (colon, animal, bâtiment, objets, autres entités).
## Ne fait que brancher des actions qui existent déjà (Game, World, HUD) : aucune nouvelle mécanique.

const BTN_SIZE := Vector2(36, 32)

var hud: HUD
## Conteneur des boutons (placé en bas de l'inspecteur par HudInspector).
var row: HFlowContainer
## Entité suivie par la caméra (null = pas de suivi).
var follow_target: Object = null
var _last_cam := Vector2.ZERO
## Nombre de gizmos de la dernière construction (utile aux tests).
var count := 0


func _init(h: HUD) -> void:
	hud = h
	row = HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 5)
	row.add_theme_constant_override("v_separation", 4)


# ================================================================ construction

## Reconstruit la rangée pour la sélection donnée (Pawn, Animal, Raider, Visitor, Caravan,
## Vector2i). Retourne le nombre de gizmos.
func rebuild(sel) -> int:
	for c in row.get_children():
		row.remove_child(c)
		c.queue_free()
	if follow_target != null and follow_target != sel:
		follow_target = null
	var defs: Array = _defs_for(sel)
	for d in defs:
		row.add_child(_make_button(d))
	count = defs.size()
	row.visible = count > 0
	return count

func _make_button(d: Dictionary) -> Button:
	var b := Button.new()
	b.icon = TexGen.ui_icon(d.icon)
	b.expand_icon = false
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = BTN_SIZE
	b.set_meta("pad_x", 6)
	b.set_meta("pad_y", 4)
	b.name = "Gizmo_" + str(d.id)
	var tip: String = d.tip
	if d.get("key", "") != "":
		tip += "  [%s]" % d.key
	if d.get("desc", "") != "":
		tip += "\n" + d.desc
	b.tooltip_text = tip
	hud._apply_button_styles(b, d.get("active", false))
	b.disabled = d.get("disabled", false)
	var cb: Callable = d.cb
	b.pressed.connect(func():
		cb.call())
	return b

func _g(id: String, icon: String, tip: String, cb: Callable, extra := {}) -> Dictionary:
	var d := {"id": id, "icon": icon, "tip": tip, "cb": cb}
	d.merge(extra, true)
	return d

func _defs_for(sel) -> Array:
	var out: Array = []
	if sel is Pawn:
		out = _pawn_defs(sel)
	elif sel is Animal:
		out = _animal_defs(sel)
	elif sel is Raider or sel is Visitor or sel is Caravan:
		out.append(_center_def(sel))
		out.append(_follow_def(sel))
	elif sel is Vector2i:
		out = _tile_defs(sel)
	return out


# ================================================================ colon

func _pawn_defs(p: Pawn) -> Array:
	var out: Array = []
	var ref: Pawn = p
	out.append(_g("draft", "sword", "Démobiliser" if p.drafted else "Mobiliser", func():
		Game.toggle_draft(ref)
		hud._refresh_inspect(),
		{"key": "R", "active": p.drafted,
			"desc": "Contrôle manuel : clic droit pour déplacer, attaquer, soigner."}))
	out.append(_center_def(p))
	out.append(_follow_def(p))
	out.append(_g("work", "work", "Priorités de travail", func():
		open_work(ref),
		{"key": "F6", "desc": "Ouvre l'onglet Travail sur ce colon."}))
	out.append(_g("schedule", "schedule", "Planning", func():
		if hud.active_menu != "schedule":
			hud._toggle_menu("schedule"),
		{"key": "F7", "desc": "Ouvre l'onglet Planning."}))
	out.append(_g("access", "restrictions", "Zones autorisées", func():
		if hud.active_menu != "restrictions":
			hud._toggle_menu("restrictions"),
		{"desc": "Ouvre l'onglet Accès (zones, tenues)."}))
	return out

## Ouvre l'onglet Travail avec l'arborescence du colon dépliée.
func open_work(p: Pawn) -> void:
	hud.expanded_pawns[p.id] = true
	if hud.active_menu != "work":
		hud._toggle_menu("work")
	hud._rebuild_panels()


# ================================================================ animal

func _animal_defs(a: Animal) -> Array:
	var out: Array = []
	var ref: Animal = a
	out.append(_center_def(a))
	out.append(_follow_def(a))
	if a.manhunter:
		return out
	if a.tamed:
		out.append(_g("slaughter", "slaughter", "Annuler l'abattage" if a.slaughter_flag else "Abattre", func():
			ref.slaughter_flag = not ref.slaughter_flag
			hud._refresh_inspect(),
			{"active": a.slaughter_flag,
				"desc": "Un colon abattra l'animal (outil Abattre)."}))
		out.append(_g("release", "cancel", "Relâcher dans la nature", func():
			ref.release_to_wild()
			hud._refresh_inspect(),
			{"desc": "L'animal redevient sauvage."}))
	else:
		out.append(_g("hunt", "hunt", "Annuler la chasse" if a.hunt_flag else "Chasser", func():
			ref.hunt_flag = not ref.hunt_flag
			hud._refresh_inspect(),
			{"active": a.hunt_flag}))
		if a.def().get("tameable", false):
			out.append(_g("tame", "tame", "Annuler l'apprivoisement" if a.tame_flag else "Apprivoiser", func():
				ref.tame_flag = not ref.tame_flag
				hud._refresh_inspect(),
				{"active": a.tame_flag}))
	return out


# ================================================================ tuile / bâtiment / objets

func _tile_defs(v: Vector2i) -> Array:
	var out: Array = []
	var w := Game.world
	if w == null:
		return out
	var b: Building = w.building_at(v)
	var v_ref := v
	if b != null:
		var b_ref: Building = b
		if b.blueprint:
			out.append(_g("cancel_plan", "cancel", "Annuler le plan", func():
				if Game.world.cancel_blueprint(v_ref):
					if hud.view != null:
						hud.view.items_layer.queue_redraw()
					hud._refresh_inspect(),
				{"desc": "Supprime le plan ; les matériaux livrés sont rendus."}))
		else:
			var d := b.def()
			if d.get("door", false):
				out.append(_g("lock", "lock", "Déverrouiller" if b.locked else "Verrouiller", func():
					b_ref.locked = not b_ref.locked
					Game.world.mark_dirty(v_ref)
					hud._refresh_inspect(),
					{"active": b.locked, "desc": "Porte verrouillée : personne ne passe sans clé."}))
				out.append(_g("forbid_door", "allow_door" if b.forbidden else "forbid_door",
						"Autoriser le passage" if b.forbidden else "Interdire le passage", func():
					b_ref.forbidden = not b_ref.forbidden
					Game.world.mark_dirty(v_ref)
					hud._refresh_inspect(),
					{"active": b.forbidden, "desc": "Interdit aux colons (les visiteurs et ennemis passent)."}))
			if not b.natural:
				var marked: bool = w.is_designated("deconstruct", v)
				out.append(_g("deconstruct", "demolish",
						"Annuler la démolition" if marked else "Démolir", func():
					if Game.world.is_designated("deconstruct", v_ref):
						Game.world.undesignate("deconstruct", v_ref)
					else:
						Game.world.designate("deconstruct", v_ref)
					if hud.view != null:
						hud.view.desig_layer.queue_redraw()
					hud._refresh_inspect(),
					{"active": marked, "desc": "Démonte le bâtiment (50 % remboursé)."}))
				if _buildable(b.def_id):
					var did: String = b.def_id
					out.append(_g("copy", "architect", "Construire le même", func():
						hud._set_tool({"kind": "build", "def_id": did}),
						{"desc": "Sélectionne cet outil de construction."}))
			if not b.recipes().is_empty():
				out.append(_g("bills", "scroll", "Commandes de fabrication", func():
					hud._m_inspector.scroll_to_bills(),
					{"desc": "Va aux commandes de ce poste de travail."}))
	var stacks: Array = w.items_at(v)
	if not stacks.is_empty():
		var fb: bool = w.tile_forbidden(v)
		out.append(_g("forbid_items", "allow" if fb else "forbid",
				"Autoriser les objets" if fb else "Interdire les objets", func():
			Game.world.set_tile_forbidden(v_ref, not Game.world.tile_forbidden(v_ref))
			hud._refresh_inspect(),
			{"active": fb, "desc": "Les colons ignorent les objets interdits (ramassage, repas, matériaux)."}))
	var cdef := _center_def(Vector2(v) + Vector2(0.5, 0.5))
	out.append(cdef)
	return out

## Vrai si ce bâtiment figure au menu de construction et est débloqué par la recherche.
func _buildable(def_id: String) -> bool:
	for cat in Defs.BUILD_MENU:
		if cat.items.has(def_id):
			return Game.research == null or Game.research.building_unlocked(def_id)
	return false


# ================================================================ caméra

## Gizmo « Centrer » : `target` est une entité à position `pos` (en tuiles) ou une position.
func _center_def(target) -> Dictionary:
	return _g("center", "target", "Centrer la caméra", func():
		center_on(_tile_pos(target)),
		{"desc": "Place la caméra sur la sélection."})

func _follow_def(target) -> Dictionary:
	var ref = target
	var on: bool = follow_target != null and follow_target == target
	return _g("follow", "eye", "Arrêter le suivi" if on else "Suivre avec la caméra", func():
		toggle_follow(ref)
		hud._refresh_inspect(),
		{"active": on, "desc": "La caméra suit la sélection (un déplacement manuel l'interrompt)."})

func _tile_pos(target) -> Vector2:
	if target is Vector2:
		return target
	if target is Object and "pos" in target:
		return target.pos
	return Vector2.ZERO

func _camera() -> Camera2D:
	if hud.view == null or not is_instance_valid(hud.view):
		return null
	return hud.view.get_viewport().get_camera_2d()

func center_on(tile_pos: Vector2) -> void:
	var cam := _camera()
	if cam == null:
		return
	if cam is CameraRig:
		(cam as CameraRig).center_on(tile_pos * Defs.TILE)
	else:
		cam.position = tile_pos * Defs.TILE

func toggle_follow(target: Object) -> void:
	if follow_target == target:
		follow_target = null
		return
	follow_target = target
	_last_cam = Vector2.INF   # force un recentrage immédiat
	tick()

## Appelé à chaque image par le HUD : fait suivre la cible par la caméra.
func tick() -> void:
	if follow_target == null:
		return
	if not is_instance_valid(follow_target) or (follow_target is Pawn and follow_target.dead) \
			or follow_target != Game.selected:
		follow_target = null
		return
	var cam := _camera()
	if cam == null:
		return
	# déplacement manuel de la caméra (clavier, glisser) : on arrête de suivre
	if _last_cam != Vector2.INF and cam.position.distance_to(_last_cam) > 4.0:
		follow_target = null
		hud._refresh_inspect()
		return
	center_on(_tile_pos(follow_target))
	_last_cam = cam.position
