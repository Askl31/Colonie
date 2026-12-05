class_name TutorialMarker
extends Node2D
## Anneau pulsant doré sur la tuile cible de l'étape courante du tutoriel
## guidé (vague 16) — dessiné dans le repère monde, centré caméra par main.gd.

var target_px := Vector2(-99999.0, -99999.0)
var _t := 0.0

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func hide_marker() -> void:
	target_px = Vector2(-99999.0, -99999.0)
	queue_redraw()

func _draw() -> void:
	if target_px.x < -9999.0:
		return
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	draw_arc(target_px, 14.0 + pulse * 4.0, 0.0, TAU, 40,
		Color(0.92, 0.76, 0.34, 0.45 + 0.45 * pulse), 2.5)
	draw_arc(target_px, 24.0 - pulse * 3.0, 0.0, TAU, 40,
		Color(0.92, 0.76, 0.34, 0.30), 1.5)
	draw_circle(target_px, 2.0, Color(0.95, 0.82, 0.5, 0.9))
