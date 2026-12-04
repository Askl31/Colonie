class_name Explosion
extends Node2D
## Flash d'explosion : cercle de choc + gerbe orange qui s'estompe.

const LIFE := 0.5

var center := Vector2.ZERO
var radius := 32.0
var age := 0.0

func _init(c := Vector2.ZERO, r := 32.0) -> void:
	center = c
	radius = r
	z_index = WorldView.Z_OVERLAY_EXPLOSION

func _ready() -> void:
	## Flash piloté par un Tween (Godot 4) : plus de _process.
	var tw := create_tween()
	tw.tween_method(_advance, 0.0, LIFE, LIFE)
	tw.tween_callback(queue_free)

func _advance(a: float) -> void:
	age = a
	queue_redraw()

func _draw() -> void:
	var t := age / LIFE
	var col := Color(1.0, 0.72, 0.30, clampf(1.0 - t, 0.0, 1.0))
	# onde de choc
	draw_arc(center, radius * (0.35 + t * 0.75), 0, TAU, 40, Color(1.0, 0.9, 0.7, 0.85 * (1.0 - t)), 2.5)
	# boule de feu
	draw_circle(center, radius * 0.38 * (1.0 - t * 0.4), col)
	draw_circle(center, radius * 0.22 * (1.0 - t * 0.5), Color(1.0, 0.95, 0.75, 1.0 - t))
