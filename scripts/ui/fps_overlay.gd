class_name FpsOverlay
extends CanvasLayer
## Compteur d'images par seconde discret (coin haut-droit, à gauche du panneau de ressources), autonome :
## visible selon l'option `show_fps` de GameOptions (panneau Graphismes).

var label: Label
var _acc := 0.0

func _init() -> void:
	layer = 90
	label = Label.new()
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color(0.80, 0.86, 0.78, 0.85))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	label.offset_left = -290
	label.offset_right = -206
	label.offset_top = 3
	label.visible = false
	add_child(label)

func _process(delta: float) -> void:
	var on := bool(GameOptions.get_value("show_fps"))
	label.visible = on
	if not on:
		return
	_acc += delta
	if _acc >= 0.25 or label.text.is_empty():
		_acc = 0.0
		label.text = "%d FPS" % roundi(Engine.get_frames_per_second())
