class_name HudOffscreen
extends Control
## Indicateurs hors écran : flèches au bord de l'écran vers les pillards et les incendies
## situés hors du champ de la caméra ; un clic centre la caméra sur la cible.

const MAX_ARROWS := 8
const MERGE_PX := 52.0
const BTN := 30.0
const C_RAID := Color(0.86, 0.16, 0.12, 0.96)
const C_FIRE := Color(0.94, 0.48, 0.12, 0.96)

var hud: HUD
var arrows: Array = []   # {btn, tri, count, icon}
var shown_count := 0     # nombre de flèches affichées à la dernière mise à jour (tests)


func setup(h: HUD) -> void:
	hud = h
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_d: float) -> void:
	update_arrows()


## Cibles [{pos (px monde), kind, ref}] : pillards hostiles et foyers d'incendie.
func collect_targets() -> Array:
	var out := []
	if Game.world == null:
		return out
	for r: Raider in Game.raiders:
		if is_instance_valid(r) and not r.dead and not r.friendly:
			out.append({"pos": r.pos * Defs.TILE, "kind": "raid", "ref": r})
	var n := 0
	for idx in Game.world.fires:
		var t: Vector2i = Game.world.xy(idx)
		out.append({"pos": (Vector2(t) + Vector2(0.5, 0.5)) * Defs.TILE, "kind": "fire", "ref": t})
		n += 1
		if n >= 80:
			break
	return out


## Projette une position monde sur l'écran puis la ramène au bord du rectangle `inner`
## si elle est hors de `view`. Renvoie {"on": bool, "pos": Vector2, "dir": Vector2}.
static func edge_point(screen_pos: Vector2, view: Rect2, inner: Rect2) -> Dictionary:
	if view.has_point(screen_pos):
		return {"on": true, "pos": screen_pos, "dir": Vector2.ZERO}
	var c := view.get_center()
	var d := screen_pos - c
	if d.length() < 0.001:
		d = Vector2.RIGHT
	var tx := INF
	var ty := INF
	if absf(d.x) > 0.001:
		tx = ((inner.end.x if d.x > 0.0 else inner.position.x) - c.x) / d.x
	if absf(d.y) > 0.001:
		ty = ((inner.end.y if d.y > 0.0 else inner.position.y) - c.y) / d.y
	var t := minf(tx, ty)
	return {"on": false, "pos": c + d * t, "dir": d.normalized()}


func update_arrows() -> void:
	var vp := get_viewport()
	if vp == null or Game.world == null:
		_show_n(0)
		return
	var vsize := vp.get_visible_rect().size
	var view := Rect2(Vector2.ZERO, vsize)
	var inner := Rect2(Vector2(26, 96), vsize - Vector2(52, 96 + 66))
	var ct := vp.get_canvas_transform()
	var groups := {}     # clé de cellule -> {pos, dir, kind, n, ref}
	for t: Dictionary in collect_targets():
		var sp: Vector2 = ct * (t.pos as Vector2)
		var ep := edge_point(sp, view.grow(-4.0), inner)
		if ep.on:
			continue
		var key := "%s:%d:%d" % [t.kind, int(ep.pos.x / MERGE_PX), int(ep.pos.y / MERGE_PX)]
		if groups.has(key):
			groups[key].n += 1
		else:
			groups[key] = {"pos": ep.pos, "dir": ep.dir, "kind": t.kind, "n": 1, "ref": t.ref}
	var list := groups.values()
	# les pillards d'abord (plus graves que les incendies)
	list.sort_custom(func(a, b): return (a.kind != "raid") < (b.kind != "raid"))
	var n := mini(list.size(), MAX_ARROWS)
	_show_n(n)
	for i in n:
		_place(arrows[i], list[i])


func _show_n(n: int) -> void:
	shown_count = n
	while arrows.size() < n:
		arrows.append(_make_arrow())
	for i in arrows.size():
		(arrows[i].btn as Control).visible = i < n


func _make_arrow() -> Dictionary:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(BTN, BTN)
	btn.size = Vector2(BTN, BTN)
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(func():
		if btn.has_meta("ref"):
			hud._m_bars.focus_target(btn.get_meta("ref")))
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(16, 16)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = Vector2(16, 16)
	icon.position = Vector2((BTN - 16.0) / 2.0, (BTN - 16.0) / 2.0)
	btn.add_child(icon)
	var count := Label.new()
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
	count.add_theme_color_override("font_color", Color.WHITE)
	count.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	count.add_theme_constant_override("outline_size", 3)
	count.position = Vector2(BTN - 6.0, BTN - 12.0)
	btn.add_child(count)
	var tri := Polygon2D.new()
	tri.polygon = PackedVector2Array([Vector2(9, 0), Vector2(-4, -8), Vector2(-4, 8)])
	btn.add_child(tri)
	add_child(btn)
	return {"btn": btn, "tri": tri, "count": count, "icon": icon, "kind": ""}


func _place(a: Dictionary, g: Dictionary) -> void:
	var btn: Button = a.btn
	var col: Color = C_RAID if g.kind == "raid" else C_FIRE
	if a.kind != g.kind:
		a.kind = g.kind
		var sb := HUD.style_button(Color(col.r * 0.55, col.g * 0.55, col.b * 0.55, 0.95), col, 15, 0)
		sb.set_corner_radius_all(15)
		sb.set_border_width_all(2)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", HUD.style_button(Color(col.r * 0.8, col.g * 0.8, col.b * 0.8, 0.98), HUD.C_GOLD, 15, 0))
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		(a.icon as TextureRect).texture = TexGen.ui_icon("fire" if g.kind == "fire" else "warning")
		(a.tri as Polygon2D).color = col.lightened(0.25)
	btn.position = (g.pos as Vector2) - Vector2(BTN, BTN) / 2.0
	var tri: Polygon2D = a.tri
	tri.position = Vector2(BTN, BTN) / 2.0 + (g.dir as Vector2) * (BTN / 2.0 + 6.0)
	tri.rotation = (g.dir as Vector2).angle()
	(a.count as Label).text = str(g.n) if g.n > 1 else ""
	btn.set_meta("ref", g.ref)
	btn.tooltip_text = "%s hors écran%s\nClic : centrer la caméra" % [
			("%d pillard%s" % [g.n, "s" if g.n > 1 else ""]) if g.kind == "raid"
			else ("%d foyer%s d'incendie" % [g.n, "s" if g.n > 1 else ""]),
			"" if g.n <= 1 else " (groupe)"]
