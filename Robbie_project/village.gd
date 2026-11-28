@tool
extends Node2D
## Builds the murder mystery village from the layout data below.
## Coordinates come from the hand-drawn map (map pixels) and are multiplied by S.
## Edit BUILDINGS / DOORS / PATHS here. Each building interior is its own scene in res://interiors/.

signal entered_building(building_name: String)
signal left_building(building_name: String)

const LightUtil := preload("res://light_util.gd")
const PlayerScript := preload("res://player.gd")

const S := 4.0                       # world scale - bump this to make the whole village bigger
const PATH_W := 30.0                 # path width in map pixels
const DARKNESS := Color(0.07, 0.08, 0.10)

const GRASS := Color("1a2e1a")
const GRASS_DARK := Color("142414")
const PATH_COLOR := Color("6e5440")
const SQUARE_COLOR := Color("4a4038")
const SQUARE_LINE := Color("3a322b")
const STONE := Color("6a6460")
const WATER := Color("1e3a4a")
const WALL := Color("2b2420")
const ROOF := Color("4a2f2a")
const ROOF_DARK := Color("33201c")
const DOOR := Color("5c3b22")
const TREE := Color("1f3a20")
const TREE_DARK := Color("132613")
const TEXT := Color("e8dcc8")

const MAP := Rect2(15, 22, 1640, 838)
const SQUARE := Rect2(615, 235, 584, 498)
const FOUNTAIN := Vector2(899, 477)
const FOUNTAIN_OUTER := 95.0
const FOUNTAIN_INNER := 45.0

const BUILDINGS := {
	"School house": Rect2(215, 61, 195, 123),
	"Leatherworker": Rect2(570, 66, 196, 121),
	"Doctor": Rect2(929, 74, 183, 114),
	"Blacksmith": Rect2(1252, 70, 165, 120),
	"Landlord": Rect2(239, 240, 177, 97),
	"Lumberer": Rect2(1258, 220, 192, 98),
	"Butcher": Rect2(215, 378, 226, 82),
	"Baker": Rect2(1275, 344, 191, 117),
	"The Inn": Rect2(228, 494, 375, 241),
	"Townsfolk 1": Rect2(1296, 500, 198, 102),
	"Townsfolk 2": Rect2(1329, 630, 186, 130),
}

## Doors: [point on the building edge, direction facing out]. Each door gets an exit mat on the same side inside.
const DOORS := {
	"School house": [[Vector2(410, 160), Vector2.RIGHT]],
	"Leatherworker": [[Vector2(705, 187), Vector2.DOWN]],
	"Doctor": [[Vector2(1020, 188), Vector2.DOWN]],
	"Blacksmith": [[Vector2(1252, 130), Vector2.LEFT]],
	"Landlord": [[Vector2(416, 297), Vector2.RIGHT]],
	"Lumberer": [[Vector2(1258, 258), Vector2.LEFT]],
	"Butcher": [[Vector2(441, 420), Vector2.RIGHT]],
	"Baker": [[Vector2(1275, 395), Vector2.LEFT]],
	"The Inn": [[Vector2(603, 628), Vector2.RIGHT], [Vector2(228, 650), Vector2.LEFT]],
	"Townsfolk 1": [[Vector2(1296, 550), Vector2.LEFT]],
	"Townsfolk 2": [[Vector2(1329, 695), Vector2.LEFT]],
}

const PATHS := [
	[Vector2(410, 160), Vector2(480, 210), Vector2(600, 270), Vector2(625, 290)],   # School house
	[Vector2(416, 297), Vector2(625, 297)],                                           # Landlord
	[Vector2(705, 187), Vector2(705, 245)],                                           # Leatherworker
	[Vector2(1020, 188), Vector2(1028, 245)],                                         # Doctor
	[Vector2(1252, 130), Vector2(1225, 130), Vector2(1240, 258), Vector2(1258, 258)], # Blacksmith -> Lumberer
	[Vector2(1225, 130), Vector2(1160, 150), Vector2(1150, 245)],                     # Blacksmith -> square
	[Vector2(1258, 258), Vector2(1190, 258)],                                         # Lumberer
	[Vector2(1275, 395), Vector2(1190, 395)],                                         # Baker
	[Vector2(1296, 550), Vector2(1190, 550)],                                         # Townsfolk 1
	[Vector2(1329, 695), Vector2(1190, 695)],                                         # Townsfolk 2
	[Vector2(441, 420), Vector2(610, 415)],                                           # Butcher
	[Vector2(530, 418), Vector2(538, 494)],                                           # Butcher -> Inn
	[Vector2(603, 628), Vector2(625, 628)],                                           # Inn front door
	[Vector2(228, 650), Vector2(170, 675), Vector2(85, 700), Vector2(120, 770),
		Vector2(420, 800), Vector2(760, 820), Vector2(860, 770), Vector2(860, 725)],   # Inn back path
]

const LAMPS := [Vector2(645, 265), Vector2(1169, 265), Vector2(645, 703), Vector2(1169, 703)]

var trees: Array[Vector2] = []
var objects: Node2D
var player


func _ready() -> void:
	_compute_trees()
	queue_redraw()

	# Buildings, trees and lamp posts are drawn on light layer 2 so they are lit but don't shadow themselves.
	objects = Node2D.new()
	objects.name = "Objects"
	objects.light_mask = 2
	objects.draw.connect(_draw_objects)
	add_child(objects)

	if Engine.is_editor_hint():
		return

	# First launch: go straight into the victim's house.
	if Game.victim == "":
		Game.new_game.call_deferred()
		return

	var dark := CanvasModulate.new()
	dark.color = DARKNESS
	add_child(dark)

	_build_bounds()
	_build_buildings()
	_build_trees()
	_build_fountain()
	_build_lamps()
	_spawn_player()


# ---------- layout helpers ----------

func _sr(r: Rect2) -> Rect2:
	return Rect2(r.position * S, r.size * S)


func _compute_trees() -> void:
	trees.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261128
	var attempts := 0
	while trees.size() < 170 and attempts < 8000:
		attempts += 1
		var p := Vector2(rng.randf_range(MAP.position.x + 15, MAP.end.x - 15),
			rng.randf_range(MAP.position.y + 15, MAP.end.y - 15))
		if _tree_ok(p):
			trees.append(p)


func _tree_ok(p: Vector2) -> bool:
	for r in BUILDINGS.values():
		var rect: Rect2 = r
		if rect.grow(35).has_point(p):
			return false
	if SQUARE.grow(30).has_point(p):
		return false
	for path in PATHS:
		for i in path.size() - 1:
			var c := Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1])
			if c.distance_to(p) < PATH_W:
				return false
	for t in trees:
		if t.distance_to(p) < 28.0:
			return false
	return true


# ---------- drawing ----------

## Ground layer: grass, paths, square, fountain. Shadows fall on this.
func _draw() -> void:
	draw_rect(_sr(MAP), GRASS)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 1200:
		var p := Vector2(rng.randf_range(MAP.position.x, MAP.end.x - 3), rng.randf_range(MAP.position.y, MAP.end.y - 6))
		draw_rect(Rect2(p * S, Vector2(2, 5) * S), GRASS_DARK)

	for path in PATHS:
		var pts := PackedVector2Array()
		for p in path:
			pts.append(p * S)
		draw_polyline(pts, PATH_COLOR, PATH_W * S)
		for p in pts:
			draw_circle(p, PATH_W * S * 0.5, PATH_COLOR)

	var sq := _sr(SQUARE)
	draw_rect(sq, SQUARE_COLOR)
	var step := 24.0 * S
	var x := sq.position.x + step
	while x < sq.end.x:
		draw_line(Vector2(x, sq.position.y), Vector2(x, sq.end.y), SQUARE_LINE, 3.0)
		x += step
	var y := sq.position.y + step
	while y < sq.end.y:
		draw_line(Vector2(sq.position.x, y), Vector2(sq.end.x, y), SQUARE_LINE, 3.0)
		y += step

	var f := FOUNTAIN * S
	draw_circle(f, FOUNTAIN_OUTER * S, STONE)
	draw_circle(f, (FOUNTAIN_OUTER - 10) * S, WATER)
	draw_circle(f, FOUNTAIN_INNER * S, STONE)
	draw_circle(f, (FOUNTAIN_INNER - 10) * S, WATER.lightened(0.15))


## Object layer: buildings, doors, signs, trees, lamp posts.
func _draw_objects() -> void:
	for building_name in BUILDINGS:
		var r := _sr(BUILDINGS[building_name])
		objects.draw_rect(r, WALL)
		var roof := r.grow(-4 * S)
		objects.draw_rect(roof, ROOF)
		var yy := roof.position.y + 12 * S
		while yy < roof.end.y:
			objects.draw_line(Vector2(roof.position.x, yy), Vector2(roof.end.x, yy), ROOF_DARK, 1.5 * S)
			yy += 12 * S
		objects.draw_line(Vector2(roof.position.x, roof.get_center().y), Vector2(roof.end.x, roof.get_center().y), ROOF_DARK, 4 * S)

		for d in DOORS[building_name]:
			var pos: Vector2 = d[0]
			var dir: Vector2 = d[1]
			var size := Vector2(6, 24) if dir.x != 0.0 else Vector2(24, 6)
			var center := pos - dir * 3.0
			objects.draw_rect(Rect2((center - size * 0.5) * S, size * S), DOOR)

		var font := ThemeDB.fallback_font
		var fs := int(12 * S)
		var sign_rect := Rect2(r.get_center() - Vector2(r.size.x * 0.4, fs * 0.9), Vector2(r.size.x * 0.8, fs * 1.4))
		objects.draw_rect(sign_rect, Color("2a1f18"))
		objects.draw_string(font, Vector2(sign_rect.position.x, sign_rect.get_center().y + fs * 0.35), building_name,
			HORIZONTAL_ALIGNMENT_CENTER, sign_rect.size.x, fs, TEXT)

	for l in LAMPS:
		objects.draw_circle(l * S, 4 * S, Color("2a2420"))
		objects.draw_circle(l * S, 2 * S, Color("f0c070"))

	for t in trees:
		objects.draw_circle(t * S, 16 * S, TREE_DARK)
		objects.draw_circle(t * S + Vector2(-3, -3) * S, 11 * S, TREE)


# ---------- collisions & lights ----------

func _add_box(r: Rect2, parent: Node) -> void:
	var shape := RectangleShape2D.new()
	shape.size = r.size
	var col := CollisionShape2D.new()
	col.shape = shape
	col.position = r.get_center()
	parent.add_child(col)


func _add_circle(center: Vector2, radius: float, parent: Node) -> void:
	var shape := CircleShape2D.new()
	shape.radius = radius
	var col := CollisionShape2D.new()
	col.shape = shape
	col.position = center
	parent.add_child(col)


func _add_occluder(points: PackedVector2Array) -> void:
	var poly := OccluderPolygon2D.new()
	poly.polygon = points
	var occ := LightOccluder2D.new()
	occ.occluder = poly
	add_child(occ)


func _rect_points(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func _build_bounds() -> void:
	var walls := StaticBody2D.new()
	walls.name = "MapBounds"
	add_child(walls)
	var m := _sr(MAP)
	var t := 100.0
	_add_box(Rect2(m.position.x - t, m.position.y - t, m.size.x + t * 2, t), walls)
	_add_box(Rect2(m.position.x - t, m.end.y, m.size.x + t * 2, t), walls)
	_add_box(Rect2(m.position.x - t, m.position.y, t, m.size.y), walls)
	_add_box(Rect2(m.end.x, m.position.y, t, m.size.y), walls)


func _build_buildings() -> void:
	var body := StaticBody2D.new()
	body.name = "Buildings"
	add_child(body)
	for building_name in BUILDINGS:
		var r := _sr(BUILDINGS[building_name])
		_add_box(r, body)
		_add_occluder(_rect_points(r))

		var doors: Array = DOORS[building_name]
		for i in doors.size():
			var pos: Vector2 = doors[i][0]
			var dir: Vector2 = doors[i][1]
			var size := Vector2(10, 24) if dir.x != 0.0 else Vector2(24, 10)
			var center := pos + dir * 5.0
			var area := Area2D.new()
			area.name = "%sDoor%d" % [building_name.replace(" ", ""), i]
			add_child(area)
			_add_box(Rect2((center - size * 0.5) * S, size * S), area)
			area.body_entered.connect(_on_door_entered.bind(building_name, i))


func _build_trees() -> void:
	var body := StaticBody2D.new()
	body.name = "Trees"
	add_child(body)
	for t in trees:
		var c := t * S
		var trunk := 6.0 * S
		_add_circle(c, trunk, body)
		var pts := PackedVector2Array()
		for i in 8:
			pts.append(c + Vector2.RIGHT.rotated(TAU * i / 8.0) * trunk)
		_add_occluder(pts)


func _build_fountain() -> void:
	var body := StaticBody2D.new()
	body.name = "Fountain"
	add_child(body)
	_add_circle(FOUNTAIN * S, FOUNTAIN_OUTER * S, body)


func _build_lamps() -> void:
	var body := StaticBody2D.new()
	body.name = "Lamps"
	add_child(body)
	for l in LAMPS:
		_add_circle(l * S, 4 * S, body)
		var light := PointLight2D.new()
		light.texture = LightUtil.radial_texture()
		light.texture_scale = 3.5
		light.energy = 0.9
		light.color = Color(1.0, 0.7, 0.35)
		light.shadow_enabled = true
		light.range_item_cull_mask = 3
		light.position = l * S + Vector2(0, 6 * S)
		add_child(light)


# ---------- player & doors ----------

func _spawn_player() -> void:
	player = PlayerScript.new()
	player.name = "Detective"
	add_child(player)
	player.set_camera_limits(_sr(MAP))

	var pos := (FOUNTAIN + Vector2(0, FOUNTAIN_OUTER + 30)) * S
	if Game.just_exited and DOORS.has(Game.building):
		# Come back out of the door you went in through.
		var door: Array = DOORS[Game.building][Game.door_index]
		pos = (door[0] + door[1] * 30.0) * S
	player.teleport(pos)


func _on_door_entered(body: Node, building_name: String, door_index: int) -> void:
	if body == player:
		Game.enter_building(building_name, door_index)
