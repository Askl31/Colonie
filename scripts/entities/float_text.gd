class_name FloatText
extends Node2D
## Petit texte flottant haute netteté avec contour noir (dégâts, soins).

var text := ""
var color := Color.WHITE
var age := 0.0

const LIFE := 1.0

func _init(t := "", c := Color.WHITE) -> void:
	text = t
	color = c
	z_index = 40

func _process(delta: float) -> void:
	age += delta
	if age >= LIFE:
		queue_free()
		return
	position.y -= 20.0 * delta
	queue_redraw()

func _draw() -> void:
	var alpha := clampf(1.0 - pow(age / LIFE, 2.2), 0.0, 1.0)
	var font := ThemeDB.fallback_font
	# Rastérisation haute définition (32 px) réduite pour rester nette même en fort zoom
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(0.28, 0.28))
	draw_string_outline(font, Vector2(-60, 0), text, HORIZONTAL_ALIGNMENT_CENTER,
			120.0, 32, 7, Color(0.04, 0.03, 0.02, alpha * 0.94))
	draw_string(font, Vector2(-60, 0), text, HORIZONTAL_ALIGNMENT_CENTER,
			120.0, 32, Color(color.r, color.g, color.b, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
