class_name Tracer
extends Node2D
## Trace de tir éphémère : segment lumineux du tireur vers la cible, qui
## s'estompe en quelques ticks (rendu uniquement, sans effet sur la sim).

const LIFE := 16  # ticks de sim avant disparition

var from := Vector2.ZERO
var to := Vector2.ZERO
var color := Color(1.0, 0.93, 0.55)
var born := 0

func _init(f := Vector2.ZERO, t := Vector2.ZERO, c := Color(1.0, 0.93, 0.55)) -> void:
	from = f
	to = t
	color = c

func _ready() -> void:
	z_index = WorldView.Z_OVERLAY_TRACER
	born = Game.tick

func _process(_d: float) -> void:
	# NB : volontairement piloté par Game.tick (temps de simulation) et non
	# par un Tween : le tir reste affiché figé quand la sim est en pause
	# (vitesse 0), ce qu'un Tween temps réel ne reproduirait pas.
	if Game.tick - born > LIFE:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var frac := 1.0 - float(Game.tick - born) / LIFE
	var col := Color(color, 0.9 * frac)
	draw_line(from, to, col, 1.3)
	draw_line(from + Vector2(0, 1), to + Vector2(0, 1), Color(0.2, 0.12, 0.05, 0.5 * frac), 1.3)
	draw_circle(to, 2.6 * frac + 0.6, Color(1.0, 0.88, 0.66, 0.85 * frac))
