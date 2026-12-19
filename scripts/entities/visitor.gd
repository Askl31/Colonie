class_name Visitor
extends Node2D
## Visiteur (quête d'hospitalité) : rejoint la colonie, y séjourne quelques
## jours — les manœuvres l'apportent à manger comme un prisonnier — puis
## repart. Une bonne hospitalité vaut argent et réputation.

var id := 0
var faction := "tribe"
var pname := "Visiteur"
var pos := Vector2(0.5, 0.5)
var facing := 1
var dead := false
var state := "arrive"          # arrive | stay | leave
var leave_at := -1             # fin du séjour
var food := 80.0               # faim (comme un prisonnier)
var starved_once := false      # est tombé à plat ventre (échec de l'hospitalité)
var shirt := Color()
var hair := Color()
var skin := Color()
var hair_style := 0
var look: Dictionary = {}
var spawn_edge := Vector2i.ZERO
var camp_tile := Vector2i.ZERO
var path := PackedVector2Array()
var path_i := 0
var wander_cd := 0

signal despawned(visitor)

func _ready() -> void:
	z_index = WorldView.z_for_pos_y(pos.y)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var fc: Color = Defs.FACTIONS[faction].c
	shirt = Color(fc.r, fc.g, fc.b, 1.0).lightened(0.15)

func get_look() -> Dictionary:
	if look.is_empty():
		look = PawnArt.make_look_seeded(id, "visitor", faction, Defs.gender_of_name(pname))
	PawnArt.ensure_gender(look, pname)
	return look

func appearance() -> Dictionary:
	return {"look": get_look(), "gear": "", "age": 30.0, "kind": "visitor"}

func tile() -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.y))

func feed(nut: float) -> void:
	food = minf(100.0, food + nut * 100.0)

func tick() -> void:
	if dead:
		return
	var world := Game.world
	# faim : nourri par les manœuvres (job « feed » comme les prisonniers)
	food = maxf(0.0, food - 100.0 / (2.0 * Defs.TICKS_PER_DAY))
	if food <= 0.0:
		starved_once = true
	match state:
		"arrive":
			if path_i >= path.size():
				path = PathFinder.find_path(world, tile(), camp_tile)
				path_i = 1
				if path.is_empty():
					state = "leave"
					return
			_move(0.055)
			if tile().distance_to(camp_tile) <= 3:
				state = "stay"
		"stay":
			# patiente près du camp, brève promenade de temps en temps
			if Game.tick >= wander_cd and path_i >= path.size():
				wander_cd = Game.tick + rng_range(1500, 4000)
				var v := camp_tile + Vector2i(randi_range(-4, 4), randi_range(-4, 4))
				if world.walkable(v):
					path = PathFinder.find_path(world, tile(), v)
					path_i = 1
			_move(0.04)
			if Game.tick >= leave_at:
				state = "leave"
				path = PackedVector2Array()
				path_i = 0
		"leave":
			if path_i >= path.size():
				path = PathFinder.find_path(world, tile(), spawn_edge)
				path_i = 1
				if path.is_empty():
					_despawn()
					return
			_move(0.062)
			if tile().distance_to(spawn_edge) < 2.0:
				_despawn()
	position = pos * Defs.TILE

func rng_range(a: int, b: int) -> int:
	return Game.rng_event.randi_range(a, b)

func _move(speed: float) -> void:
	var budget := speed
	while budget > 0.0 and path_i < path.size():
		var target_v := Vector2(path[path_i].x + 0.5, path[path_i].y + 0.5)
		var to := target_v - pos
		var d := to.length()
		if d <= budget:
			pos = target_v
			budget -= d
			path_i += 1
		else:
			pos += to / d * budget
			facing = 1 if to.x > 0.01 else (-1 if to.x < -0.01 else facing)
			budget = 0.0

func _despawn() -> void:
	if dead:
		return
	dead = true
	Game.world.unreserve("v%d" % id)
	despawned.emit(self)

func res_key() -> String:
	return "v%d" % id

func is_here() -> bool:
	return not dead and state != "leave"

func serialize() -> Dictionary:
	return {"id": id, "faction": faction, "name": pname, "pos": [pos.x, pos.y],
		"state": state, "leave_at": leave_at, "food": food, "starved": starved_once,
		"edge": spawn_edge, "camp": camp_tile,
		"shirt": shirt, "skin": skin, "hair": hair, "hair_style": hair_style,
		"look": get_look()}

static func deserialize(d: Dictionary) -> Visitor:
	var v := Visitor.new()
	v.id = d.get("id", 0)
	v.faction = d.get("faction", "tribe")
	v.pname = d.get("name", "Visiteur")
	v.pos = Vector2(d["pos"][0], d["pos"][1])
	v.state = d.get("state", "arrive")
	v.leave_at = d.get("leave_at", -1)
	v.food = d.get("food", 80.0)
	v.starved_once = d.get("starved", false)
	v.spawn_edge = d.get("edge", Vector2i.ZERO)
	v.camp_tile = d.get("camp", Vector2i.ZERO)
	v.shirt = d.get("shirt", Color(0.4, 0.5, 0.35))
	v.skin = d.get("skin", Color.from_hsv(0.07, 0.4, 0.6))
	v.hair = d.get("hair", Color(0.2, 0.16, 0.1))
	v.hair_style = d.get("hair_style", 1)
	v.look = d.get("look", {})
	return v

## Signature de rendu : le visiteur n'a pas d'animation continue, il ne
## redessine que si un élément lu par _draw change (perf rendu).
var _r_sel := false
var _r_leave := false
var _r_facing := 0
var _r_food := -1
var _r_shirt := Color()
var _r_skin := Color()
var _r_hair := Color()
var _r_hair_style := -1

func _process(_d: float) -> void:
	position = pos * Defs.TILE
	z_index = WorldView.z_for_pos_y(pos.y)
	var sel: bool = Game.is_selected(self)
	var leaving: bool = state == "leave"
	if sel != _r_sel or leaving != _r_leave or facing != _r_facing \
			or roundi(food * 0.2) != _r_food or shirt != _r_shirt or skin != _r_skin \
			or hair != _r_hair or hair_style != _r_hair_style:
		_r_sel = sel
		_r_leave = leaving
		_r_facing = facing
		_r_food = roundi(food * 0.2)
		_r_shirt = shirt
		_r_skin = skin
		_r_hair = hair
		_r_hair_style = hair_style
		queue_redraw()

func _draw() -> void:
	draw_texture_rect(TexGen.shadow(), Rect2(-8.5, -2.5, 17.0, 9.5), false)
	if Game.is_selected(self):
		draw_arc(Vector2(0, -5), 10.5, 0, TAU, 28, Color(1.0, 0.82, 0.25, 0.9), 1.4)
	if state != "leave":
		# marque de invitado : chevron de faction au-dessus
		draw_line(Vector2(-3, -24), Vector2(0, -20), Color(0.55, 0.85, 0.55, 0.9), 1.2)
		draw_line(Vector2(3, -24), Vector2(0, -20), Color(0.55, 0.85, 0.55, 0.9), 1.2)
	var body: Texture2D = TexGen.pawn(shirt, skin, hair, hair_style, false, appearance())
	draw_texture_rect(body, Rect2(-7.5, -14.0, 15.0, 20.0), false)
	# faim du visiteur (barre verte sous le corps)
	var frac := clampf(food / 100.0, 0.0, 1.0)
	draw_rect(Rect2(-8, 9.5, 16, 3), Color(0.06, 0.05, 0.04, 0.88))
	draw_rect(Rect2(-7.5, 10.0, 15.0 * frac, 2.0),
		Color(0.45, 0.72, 0.92) if frac > 0.3 else Color(0.92, 0.5, 0.24))
