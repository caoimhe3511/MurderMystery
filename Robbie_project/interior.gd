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

	var door := clampi(Game.door_index, 0, maxi(doors.size() - 1, 0))
	var spawn_pos := Vector2(n, n) * T * 0.5
	if not doors.is_empty():
		spawn_pos = (Vector2(_spawn_tile(door)) + Vector2(0.5, 0.5)) * T
	# Clues are placed from the first door, so they're in the same place whichever door you use.
	var first_door := spawn_pos if doors.is_empty() else (Vector2(_spawn_tile(0)) + Vector2(0.5, 0.5)) * T
	_spawn_clues(first_door)

	player = PlayerScript.new()
	player.name = "Detective"
	add_child(player)
	player.clear_camera_limits()
	player.teleport(spawn_pos)


## Places this building's clues (from the current story).
## Clues go on hand-placed Marker2D nodes in the room:
##   WeaponSpot - the killer's clue: the murder weapon, or the main clue in the victim's house.
##                If both are in the same room, the weapon gets WeaponSpot and the main clue
##                goes on free floor (or on a MainSpot marker, if the room has one).
##   Decoy1, Decoy2 - the decoy items, in the order they're listed in stories.gd
## A clue with no marker in this room is put on free floor the player can walk to.
## Locked clues (main clue / weapon before their lead) appear later via refresh_clues().
var _clue_spots := {}   # clue id -> position


func _spawn_clues(spawn_pos: Vector2) -> void:
	var clues := Game.clues_for(building_name)
	if clues.is_empty():
		return
	var unplaced := []
	var taken := []
	var decoy_count := 0
	for c in clues:
		var marker_name := "Decoy%d" % (decoy_count + 1)
		if c.searchable:
			var is_weapon: bool = c.item.id == Game.story.weapon.id
			var weapon_here: bool = Game.story.weapon.building == building_name
			marker_name = "WeaponSpot" if is_weapon or not weapon_here else "MainSpot"
		else:
			decoy_count += 1
		var marker := get_node_or_null(marker_name) as Node2D
		if marker:
			_clue_spots[c.item.id] = marker.position
			taken.append(marker.position)
		else:
			unplaced.append(c)
	if not unplaced.is_empty():
		var spots := _find_clue_spots(unplaced.size(), spawn_pos, taken)
		for i in unplaced.size():
			_clue_spots[unplaced[i].item.id] = spots[i]
	refresh_clues()


## Adds any clue that has become available (Game calls this when you get a lead).
func refresh_clues() -> void:
	for c in Game.clues_for(building_name):
		var id: String = c.item.id
		if not c.available or not _clue_spots.has(id) or has_node("Clue_%s" % id):
			continue
		var clue := ClueScript.new()
		clue.item = c.item
		clue.searchable = c.searchable
		clue.name = "Clue_%s" % id
		clue.position = _clue_spots[id]
		add_child(clue)


const CLUE_CELL := 24.0       # search grid (half a tile)
const CLEARANCE := 20.0       # free space needed around a clue (player radius is 16)
const CLUE_GAP := 110.0       # keep clues apart so their prompts don't overlap


## Fallback for clues without a marker: free, reachable floor away from the door, NPCs and
## the clues already placed ("taken").
func _find_clue_spots(count: int, spawn_pos: Vector2, taken: Array = []) -> Array:
	var spots := []

	var blockers := _collect_blockers()
	var npcs := []
	for child in get_children():
		if child.has_method("get_prompt"):
			npcs.append(child.position)
	var avoid := [spawn_pos] + taken
	for i in _doors().size():
		avoid.append((Vector2(_mat_tile(i)) + Vector2(0.5, 0.5)) * T)

	# Free cells inside the walls.
	var lo := T + CLEARANCE
	var hi := room_tiles * T - T - CLEARANCE
	var cells := int((hi - lo) / CLUE_CELL) + 1
	var free := {}
	for gx in cells:
		for gy in cells:
			var cell := Vector2i(gx, gy)
			if not _blocked(Vector2(lo, lo) + Vector2(cell) * CLUE_CELL, CLEARANCE, blockers):
				free[cell] = true

	# Flood fill from the door so we only use floor the player can actually reach.
	var start := Vector2i(((spawn_pos - Vector2(lo, lo)) / CLUE_CELL).round())
	var best := Vector2i(-1, -1)
	for cell in free:
		if best.x < 0 or Vector2(cell).distance_to(Vector2(start)) < Vector2(best).distance_to(Vector2(start)):
			best = cell
	var reachable := {}
	var queue := [best] if best.x >= 0 else []
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		if reachable.has(cell) or not free.has(cell):
			continue
		reachable[cell] = true
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			queue.append(cell + d)

	# Candidates: reachable, not on top of the door or an NPC. Prefer spots next to furniture.
	var candidates := []
	for cell in reachable:
		var p: Vector2 = Vector2(lo, lo) + Vector2(cell) * CLUE_CELL
		if _near_any(p, avoid, T * 1.8) or _near_any(p, npcs, 90.0):
			continue
		var score := 1.0 if _blocked(p, CLEARANCE + CLUE_CELL, blockers) else 0.0
		candidates.append([p, score])
	# Fixed order so clues land in the same place every time you enter.
	candidates.sort_custom(func(a, b): return a[0].y < b[0].y or (a[0].y == b[0].y and a[0].x < b[0].x))

	while spots.size() < count and not candidates.is_empty():
		# Pick the spot furthest from the door and the other clues (next to furniture wins ties).
		var pick := 0
		var pick_val := -INF
		for i in candidates.size():
			var p: Vector2 = candidates[i][0]
			var d := INF
			for q in spots + avoid:
				d = minf(d, p.distance_to(q))
			var val: float = minf(d, CLUE_GAP * 2.0) + candidates[i][1] * CLUE_GAP
			if val > pick_val:
				pick_val = val
				pick = i
		spots.append(candidates[pick][0])
		candidates.remove_at(pick)

	while spots.size() < count:   # room is completely full: fall back to the door
		push_warning("%s: no free floor for a clue - add ClueSpot markers" % building_name)
		spots.append(spawn_pos)
	return spots


func _near_any(p: Vector2, points: Array, dist: float) -> bool:
	for q in points:
		if p.distance_to(q) < dist:
			return true
	return false


## Every solid collision shape in the room (furniture, NPCs), as polygons / circles in room space.
func _collect_blockers() -> Array:
	var out := []
	var stack: Array = get_children()
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Area2D or node.name == "Walls":
			continue
		stack.append_array(node.get_children())
		if not (node is CollisionShape2D) or node.disabled or node.shape == null:
			continue
		if not (node.get_parent() is PhysicsBody2D):
			continue
		var xf: Transform2D = global_transform.affine_inverse() * node.global_transform
		var shape: Shape2D = node.shape
		if shape is CircleShape2D:
			out.append({"circle": xf.origin, "r": shape.radius * xf.get_scale().abs().x})
		else:
			var r: Rect2 = shape.get_rect()
			out.append({"poly": xf * PackedVector2Array([r.position, Vector2(r.end.x, r.position.y),
				r.end, Vector2(r.position.x, r.end.y)])})
	return out


func _blocked(p: Vector2, radius: float, blockers: Array) -> bool:
	for b in blockers:
		if b.has("circle"):
			if p.distance_to(b.circle) < b.r + radius:
				return true
			continue
		var poly: PackedVector2Array = b.poly
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
		for i in poly.size():
			var c := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
			if c.distance_to(p) < radius:
				return true
	return false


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
