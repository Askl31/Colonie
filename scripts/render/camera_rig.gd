class_name CameraRig
extends Camera2D
## Caméra fluide : zoom molette, pan clavier (ZQSD/WASD/flèches) et bouton milieu.

const PAN_SPEED := 900.0
var zoom_target := 1.75
var _mid_dragging := false
## Renseigné par main.gd : renvoie true quand un menu / la carte du monde est ouvert(e).
var ui_blocked: Callable = Callable()
## Renseigné par main.gd : key_reserved(keycode) -> true si la touche ne doit pas défiler.
var key_reserved: Callable = Callable()

func _ready() -> void:
	make_current()
	zoom = Vector2(zoom_target, zoom_target)

func _process(delta: float) -> void:
	# vague 16 : le tutoriel guidé fige la caméra hors des étapes qui l'autorisent
	if Game.tutorial != null and Game.tutorial.is_active() \
			and not Game.tutorial.camera_allowed():
		return
	# pan clavier (ZQSD + WASD + flèches) : désactivé pendant la saisie de texte ou un menu plein écran
	var dir := Vector2.ZERO
	if not _pan_blocked():
		if _key(KEY_W) or _key(KEY_Z) or _key(KEY_UP):
			dir.y -= 1.0
		if _key(KEY_S) or _key(KEY_DOWN):
			dir.y += 1.0
		if _key(KEY_A) or _key(KEY_Q) or _key(KEY_LEFT):
			dir.x -= 1.0
		if _key(KEY_D) or _key(KEY_RIGHT):
			dir.x += 1.0
	if dir != Vector2.ZERO:
		dir = dir.normalized()
		position += dir * PAN_SPEED * delta / zoom_target
	_clamp_to_map()
	# zoom fluide
	var z := lerpf(zoom.x, zoom_target, 12.0 * delta)
	zoom = Vector2(z, z)

func _unhandled_input(event: InputEvent) -> void:
	# vague 16 : idem _process — zoom molette et clic milieu bloqués
	if Game.tutorial != null and Game.tutorial.is_active() \
			and not Game.tutorial.camera_allowed():
		return
	if event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			zoom_target = clampf(zoom_target * 1.15, 0.55, 4.5)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			zoom_target = clampf(zoom_target / 1.15, 0.55, 4.5)
		elif e.button_index == MOUSE_BUTTON_MIDDLE:
			_mid_dragging = e.pressed
	elif event is InputEventMouseMotion and _mid_dragging:
		var m := event as InputEventMouseMotion
		position -= m.relative / zoom
		_clamp_to_map()

## Touche de défilement enfoncée et non réservée par l'interface (ex. lettres du panneau Ordres).
func _key(keycode: Key) -> bool:
	if key_reserved.is_valid() and bool(key_reserved.call(keycode)):
		return false
	return Input.is_key_pressed(keycode)

## Vrai si une saisie de texte a le focus ou si un menu plein écran est ouvert.
func _pan_blocked() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return true
	return ui_blocked.is_valid() and bool(ui_blocked.call())

func center_on(world_px: Vector2) -> void:
	position = world_px
	_clamp_to_map()

func _clamp_to_map() -> void:
	if Game.world == null:
		return
	var map_px := Vector2(Game.world.w * Defs.TILE, Game.world.h * Defs.TILE)
	var half := get_viewport_rect().size * 0.5 / zoom
	position.x = clampf(position.x, minf(half.x, map_px.x * 0.5), maxf(map_px.x - half.x, map_px.x * 0.5))
	position.y = clampf(position.y, minf(half.y, map_px.y * 0.5), maxf(map_px.y - half.y, map_px.y * 0.5))
