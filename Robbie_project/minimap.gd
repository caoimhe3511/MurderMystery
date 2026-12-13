extends Control
# mini map in the top right, shows the village, where u are n where to go next. M hides it

const Village := preload("res://village.gd")
const MAP_W := 280.0
const PAD := 6.0
const GOLD := Color("e0b860")
const FRAME := Color("8a6a4a")
const BUILDING := Color("6a4a3a")

var shown := true
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var map_size := _map_size()
	size = map_size + Vector2(PAD * 2, PAD * 2 + 22)
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -size.x - 12
	offset_right = -12
	offset_top = 12
	offset_bottom = 12 + size.y


func _map_size() -> Vector2:
	var m: Rect2 = Village.MAP
	return Vector2(MAP_W, MAP_W * m.size.y / m.size.x)


func _unhandled_input(event: InputEvent) -> void:
	if Game.game_over:
		return   # M on the end screen means Main Menu, not "hide the map"
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M:
		shown = not shown


func _process(delta: float) -> void:
	_t += delta
	var in_world := _player() != null
	visible = shown and in_world and Game.hud.visible and not Game.game_over and not Game.accusing \
		and not Game.inventory_open and not Game.in_minigame and not Game.story.is_empty()
	if visible:
		queue_redraw()


# village coords -> map coords
func _m(p: Vector2) -> Vector2:
	var m: Rect2 = Village.MAP
	return (p - m.position) * (MAP_W / m.size.x) + Vector2(PAD, PAD)


func _draw() -> void:
	var k := MAP_W / Village.MAP.size.x
	var map_rect := Rect2(Vector2(PAD, PAD), _map_size())
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.05, 0.04, 0.85))
	draw_rect(Rect2(Vector2.ZERO, size), FRAME, false, 2.0)
	draw_rect(map_rect, Village.GRASS)

	for path in Village.PATHS:
		var pts := PackedVector2Array()
		for p in path:
			pts.append(_m(p))
		draw_polyline(pts, Village.PATH_COLOR, Village.PATH_W * k)
	draw_rect(Rect2(_m(Village.SQUARE.position), Village.SQUARE.size * k), Village.SQUARE_COLOR)
	draw_circle(_m(Village.FOUNTAIN), Village.FOUNTAIN_OUTER * k, Village.STONE)
	draw_circle(_m(Village.FOUNTAIN), (Village.FOUNTAIN_OUTER - 15) * k, Village.WATER)

	var targets := Game.map_targets()
	var target_buildings := {}
	for t in targets:
		target_buildings[t.building] = true
	var pulse := 0.55 + 0.45 * sin(_t * 4.0)
	var inside := _inside_building()

	for b in Village.BUILDINGS:
		var r: Rect2 = Village.BUILDINGS[b]
		var rect := Rect2(_m(r.position), r.size * k)
		draw_rect(rect, BUILDING)
		if target_buildings.has(b):
			draw_rect(rect, Color(GOLD, 0.35 + 0.4 * pulse))
			draw_rect(rect.grow(1.5), Color(GOLD, pulse), false, 2.0)
		if b == inside:
			draw_rect(rect.grow(3.0), Color(1, 1, 1, pulse), false, 2.0)

	# u, only in the village, inside a building its outline blinks instead
	var player := _player()
	if inside == "" and player:
		var p: Vector2 = player.global_position / Village.S
		draw_circle(_m(p), 5.0, Color.BLACK)
		draw_circle(_m(p), 3.5, Color.WHITE)

	var font := ThemeDB.fallback_font
	var line := "Explore the village" if targets.is_empty() else "Go to: " + ", ".join(targets.map(func(t): return t.label))
	draw_string(font, Vector2(PAD, size.y - 8), line, HORIZONTAL_ALIGNMENT_LEFT, size.x - PAD * 2, 13, GOLD)


# player can be nested (village y sorts it), so search for it
func _player() -> Node2D:
	var scene := get_tree().current_scene
	if scene == null:
		return null
	return scene.find_child("Detective", true, false) as Node2D


func _inside_building() -> String:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path == Game.VILLAGE_SCENE:
		return ""
	return Game.building
