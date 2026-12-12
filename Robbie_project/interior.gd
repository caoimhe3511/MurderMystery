@tool
extends Node2D
## A building interior scene. Each building has its own .tscn in res://interiors/
## using this script - open one and add furniture as child nodes.
## Exit mats are placed on the same side as the building's door(s) outside.

const LightUtil := preload("res://light_util.gd")
const PlayerScript := preload("res://player.gd")
const VillageScript := preload("res://village.gd")
const ClueScript := preload("res://clue.gd")

const T := 48.0
const DARKNESS := Color(0.07, 0.08, 0.10)
const FLOOR := Color("4a3a2a")
const FLOOR_LINE := Color("3d3022")
const WALL := Color("231d19")
const WALL_EDGE := Color("4a3c30")
const MAT := Color("6b2f2a")

@export var building_name := "":
	set(v):
		building_name = v
		queue_redraw()

## Room is room_tiles x room_tiles (walls included).
@export var room_tiles := 14:
	set(v):
		room_tiles = maxi(v, 6)
		queue_redraw()

var player


func _doors() -> Array:
	return VillageScript.DOORS.get(building_name, [])


func _mat_tile(i: int) -> Vector2i:
	var doors := _doors()
	var dir: Vector2 = doors[i][1]
	# Spread out several doors on the same side.
	var same_side := 0
	for j in i:
		if doors[j][1] == dir:
			same_side += 1
	var n := room_tiles
	var mid := n / 2 + same_side * 3
	if dir == Vector2.RIGHT:
		return Vector2i(n - 2, mid)
	if dir == Vector2.LEFT:
		return Vector2i(1, mid)
	if dir == Vector2.UP:
		return Vector2i(mid, 1)
	return Vector2i(mid, n - 2)


func _spawn_tile(i: int) -> Vector2i:
	var dir: Vector2 = _doors()[i][1]
	return _mat_tile(i) - Vector2i(dir) * 2


func _ready() -> void:
	queue_redraw()
	if Engine.is_editor_hint():
		return

	var dark := CanvasModulate.new()
	dark.color = DARKNESS
	add_child(dark)

	# Walls
	var body := StaticBody2D.new()
	body.name = "Walls"
	add_child(body)
	var n := float(room_tiles)
	_add_box(Rect2(0, 0, n, 1), body)
	_add_box(Rect2(0, n - 1, n, 1), body)
	_add_box(Rect2(0, 0, 1, n), body)
	_add_box(Rect2(n - 1, 0, 1, n), body)

	# Dim light in the middle so the room isn't pitch black.
	var light := PointLight2D.new()
	light.texture = LightUtil.radial_texture()
	light.texture_scale = room_tiles * T / 128.0
	light.energy = 0.35
	light.color = Color(1.0, 0.8, 0.55)
	light.position = Vector2(n, n) * T * 0.5
	add_child(light)

	# Exit mats -> back to the village
	var doors := _doors()
	for i in doors.size():
		var area := Area2D.new()
		area.name = "Exit%d" % i
		add_child(area)
		_add_box(Rect2(Vector2(_mat_tile(i)), Vector2.ONE), area)
		area.body_entered.connect(_on_exit_entered.bind(i))

	_spawn_clues()

	player = PlayerScript.new()
	player.name = "Detective"
	add_child(player)
	player.clear_camera_limits()
	var door := clampi(Game.door_index, 0, maxi(doors.size() - 1, 0))
	if doors.is_empty():
		player.teleport(Vector2(n, n) * T * 0.5)
	else:
		player.teleport((Vector2(_spawn_tile(door)) + Vector2(0.5, 0.5)) * T)

func _spawn_clues() -> void:
	var n := room_tiles
	var slots := [Vector2i(3, n - 4), Vector2i(n - 4, n - 4), Vector2i(3, 4), Vector2i(n - 4, 4)]
	var i := 0
	var decoy_count := 0
	for c in Game.clues_for(building_name):
		var clue := ClueScript.new()
		clue.item = c.item
		clue.searchable = c.searchable
		clue.name = "Clue_%s" % c.item.id

		var marker_name := "WeaponSpot"
		if not c.searchable:
			decoy_count += 1
			marker_name = "Decoy%d" % decoy_count
		var marker := get_node_or_null(marker_name) as Node2D
		if marker:
			clue.position = marker.position
		else:
			clue.position = (Vector2(slots[i % slots.size()]) + Vector2(0.5, 0.5)) * T
		add_child(clue)
		i += 1


func _add_box(tile_rect: Rect2, parent: Node) -> void:
	var r := Rect2(tile_rect.position * T, tile_rect.size * T)
	var shape := RectangleShape2D.new()
	shape.size = r.size
	var col := CollisionShape2D.new()
	col.shape = shape
	col.position = r.get_center()
	parent.add_child(col)


func _on_exit_entered(body: Node, door: int) -> void:
	if body == player:
		Game.exit_building(door)


func _draw() -> void:
	var size := Vector2(room_tiles, room_tiles) * T
	draw_rect(Rect2(Vector2.ZERO, size), FLOOR)
	var y := T
	while y < size.y - T:
		draw_line(Vector2(T, y), Vector2(size.x - T, y), FLOOR_LINE, 2.0)
		y += T * 0.5

	draw_rect(Rect2(0, 0, size.x, T), WALL)
	draw_rect(Rect2(0, size.y - T, size.x, T), WALL)
	draw_rect(Rect2(0, 0, T, size.y), WALL)
	draw_rect(Rect2(size.x - T, 0, T, size.y), WALL)
	draw_rect(Rect2(T, T, size.x - T * 2, size.y - T * 2), WALL_EDGE, false, 3.0)

	for i in _doors().size():
		draw_rect(Rect2(Vector2(_mat_tile(i)) * T + Vector2(4, 4), Vector2(T - 8, T - 8)), MAT)
