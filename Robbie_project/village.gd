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

# ---------- pixel art (res://village_art/) ----------
const PX := 3.0                      # 1 art pixel = 3 world pixels (same as the furnished rooms)
const ART := "res://village_art/"
const GRASS_TEX := preload("res://village_art/grass.png")
const COBBLE_TEX := preload("res://village_art/cobble.png")
const ROOF_TEX := preload("res://village_art/roof.png")
const CHIMNEY_TEX := preload("res://village_art/chimney.png")
const OAK_TEX := preload("res://village_art/tree_oak.png")
const PINE_TEX := preload("res://village_art/tree_pine.png")
const LAMP_TEX := preload("res://village_art/lamp.png")
const ROOF_TEXTURES := {
	"red": preload("res://village_art/roof.png"),
	"brown": preload("res://village_art/roof_brown.png"),
	"slate": preload("res://village_art/roof_slate.png"),
}
const PROP_TEX := {
	"bench": preload("res://village_art/bench.png"),
	"stall": preload("res://village_art/stall.png"),
	"crate": preload("res://village_art/crate.png"),
	"barrel": preload("res://village_art/barrel.png"),
}
const FLOWER_TEX := [
	preload("res://village_art/flowers_white.png"),
	preload("res://village_art/flowers_purple.png"),
	preload("res://village_art/flowers_red.png"),
]
const ROCK_TEX := preload("res://village_art/rock.png")
const FLAG_TEX := preload("res://village_art/flagstone.png")
const PATH_STONES := [
	preload("res://village_art/path_stone_a.png"),
	preload("res://village_art/path_stone_b.png"),
]
const RUT := Color("665040")         # cart ruts - set to PATH_COLOR to hide them
const SHOW_PATH_STONES := false     # true = stepping stones down the middle of paths
const PLAZA_RING := Color("57514c")
const COBBLE_TINT := Color(0.72, 0.72, 0.78)
const KERB := Color("6a6460")
const SHOW_NAMES := false            # true = also show the old text name plates
const PATH_EDGE := Color("4a3828")
const PEBBLE := Color("8a6c50")
const PEBBLE_DARK := Color("4e3b2a")
const ROOF_EDGE := Color("2a1512")
const RIDGE := Color("5a2a22")
const SHADOW := Color(0, 0, 0, 0.35)
const STONE_DARK := Color("3c3a3c")
const WATER_LIGHT := Color("4c7896")

## Roof colour per building: "red", "brown" or "slate".
const ROOF_STYLE := {
	"School house": "slate",
	"Leatherworker": "brown",
	"Doctor": "slate",
	"Blacksmith": "brown",
	"Landlord": "red",
	"Lumberer": "brown",
	"Butcher": "red",
	"Baker": "red",
	"The Inn": "red",
	"Townsfolk 1": "brown",
	"Townsfolk 2": "slate",
}

## Props in map coordinates (bottom-centre of the sprite). No collision - purely decoration.
const PROPS := []   # e.g. ["barrel", Vector2(610, 606)] - kinds: bench, stall, crate, barrel

## Hanging sign next to each building's (first) door. Change these to match what each building is.
const SIGNS := {
	"School house": "book",
	"Leatherworker": "boot",
	"Doctor": "cross",
	"Blacksmith": "anvil",
	"Landlord": "key",
	"Lumberer": "axe",
	"Butcher": "meat",
	"Baker": "bread",
	"The Inn": "bed",
	"Townsfolk 1": "mug",
	"Townsfolk 2": "scissors",
}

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
var flowers: Array[Vector2] = []
var rocks: Array[Vector2] = []
var objects: Node2D
var ysort: Node2D             # trees, lamps, signs and the player - sorted by height so you walk behind/in front
var use_sprites := false      # true while playing: trees/lamps/signs become real nodes instead of drawings
var player


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_compute_trees()
	queue_redraw()

	# Buildings, trees and lamp posts are drawn on light layer 2 so they are lit but don't shadow themselves.
	objects = Node2D.new()
	objects.name = "Objects"
	objects.light_mask = 2
	objects.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	objects.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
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

	use_sprites = true
	ysort = Node2D.new()
	ysort.name = "YSort"
	ysort.y_sort_enabled = true
	add_child(ysort)
	_build_ysprites()
	objects.queue_redraw()

	_build_bounds()
	_build_buildings()
	_build_trees()
	_build_fountain()
	_build_lamps()
	_build_door_lights()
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
	flowers.clear()
	rocks.clear()
	attempts = 0
	while (flowers.size() < 90 or rocks.size() < 24) and attempts < 8000:
		attempts += 1
		var q := Vector2(rng.randf_range(MAP.position.x + 10, MAP.end.x - 10),
			rng.randf_range(MAP.position.y + 10, MAP.end.y - 10))
		if not _tree_ok(q):
			continue
		if flowers.size() < 90:
			flowers.append(q)
		else:
			rocks.append(q)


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

## Draws a texture repeated over a rect, at PX scale.
func _draw_tiled(ci: CanvasItem, tex: Texture2D, r: Rect2, tint := Color.WHITE) -> void:
	ci.draw_set_transform(r.position, 0.0, Vector2(PX, PX))
	ci.draw_texture_rect(tex, Rect2(Vector2.ZERO, r.size / PX), true, tint)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Draws a sprite with its bottom-centre at `foot`.
func _draw_sprite(ci: CanvasItem, tex: Texture2D, foot: Vector2, k := 1.0) -> void:
	var size := tex.get_size() * PX * k
	ci.draw_texture_rect(tex, Rect2(foot - Vector2(size.x * 0.5, size.y), size), false)


var _sign_cache := {}

func _sign_tex(kind: String) -> Texture2D:
	if not _sign_cache.has(kind):
		var path := ART + "sign_" + kind + ".png"
		_sign_cache[kind] = load(path) if ResourceLoader.exists(path) else null
	return _sign_cache[kind]


## Ground layer: grass, paths, square, fountain. Shadows fall on this.
func _draw() -> void:
	_draw_tiled(self, GRASS_TEX, _sr(MAP))

	# Paths: dark edge, dirt, then pebbles.
	for path in PATHS:
		var pts := PackedVector2Array()
		for p in path:
			pts.append(p * S)
		draw_polyline(pts, PATH_EDGE, (PATH_W + 4) * S)
		for p in pts:
			draw_circle(p, (PATH_W + 4) * S * 0.5, PATH_EDGE)
	for path in PATHS:
		var pts := PackedVector2Array()
		for p in path:
			pts.append(p * S)
		draw_polyline(pts, PATH_COLOR, PATH_W * S)
		for p in pts:
			draw_circle(p, PATH_W * S * 0.5, PATH_COLOR)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for path in PATHS:
		for i in path.size() - 1:
			var a: Vector2 = path[i]
			var b: Vector2 = path[i + 1]
			var n := int(a.distance_to(b) / 6.0)
			for k in n:
				var p := a.lerp(b, rng.randf()) + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * PATH_W * 0.35
				draw_rect(Rect2(p * S, Vector2(PX, PX)), PEBBLE if rng.randf() < 0.6 else PEBBLE_DARK)

	# Cart ruts and flat stepping stones down the middle of each path.
	for path in PATHS:
		for i in path.size() - 1:
			var a: Vector2 = path[i]
			var b: Vector2 = path[i + 1]
			var n := (b - a).normalized().orthogonal()
			for side in [-1.0, 1.0]:
				draw_line((a + n * side * PATH_W * 0.22) * S, (b + n * side * PATH_W * 0.22) * S, RUT, 1.5 * S)
			if not SHOW_PATH_STONES:
				continue
			var steps := int(a.distance_to(b) / 16.0)
			for k in steps:
				var t := (k + 0.5) / float(maxi(steps, 1))
				var sp := a.lerp(b, t) + n * rng.randf_range(-3.0, 3.0)
				_draw_sprite(self, PATH_STONES[(i + k) % 2], sp * S + Vector2(0, 3 * S), 1.0)

	# Square: stone floor with a stone border.
	var sq := _sr(SQUARE)
	_draw_tiled(self, FLAG_TEX, sq)
	draw_rect(sq.grow(2 * S), KERB, false, 4 * S)
	draw_rect(sq, STONE_DARK, false, 1.5 * S)

	# Fountain: stone rim, water with ripples, centre basin.
	var f := FOUNTAIN * S
	draw_circle(f, (FOUNTAIN_OUTER + 24) * S, STONE_DARK)
	draw_circle(f, (FOUNTAIN_OUTER + 22) * S, PLAZA_RING)
	draw_arc(f, (FOUNTAIN_OUTER + 12) * S, 0.0, TAU, 64, STONE_DARK, 1.5 * S)
	draw_circle(f, FOUNTAIN_OUTER * S, STONE_DARK)
	draw_circle(f, (FOUNTAIN_OUTER - 3) * S, STONE)
	draw_circle(f, (FOUNTAIN_OUTER - 10) * S, WATER)
	for rr in [70.0, 58.0]:
		draw_arc(f, rr * S, PI * 1.1, PI * 1.6, 12, WATER_LIGHT, 1.5 * S)
		draw_arc(f, rr * S, PI * 0.1, PI * 0.5, 12, WATER_LIGHT, 1.5 * S)
	draw_circle(f, FOUNTAIN_INNER * S, STONE_DARK)
	draw_circle(f, (FOUNTAIN_INNER - 3) * S, STONE)
	draw_circle(f, (FOUNTAIN_INNER - 10) * S, WATER.lightened(0.15))
	draw_circle(f, 6 * S, STONE)
	draw_circle(f + Vector2(-1, -1) * S, 3 * S, WATER_LIGHT)

	for i in flowers.size():
		_draw_sprite(self, FLOWER_TEX[i % FLOWER_TEX.size()], flowers[i] * S, 1.0)
	for r2 in rocks:
		_draw_sprite(self, ROCK_TEX, r2 * S, 1.0)


## Object layer: buildings, doors, signs, trees, lamp posts.
func _draw_objects() -> void:
	for building_name in BUILDINGS:
		var r := _sr(BUILDINGS[building_name])
		# shadow, roof tiles, eaves, ridge, chimney
		objects.draw_rect(Rect2(r.position + Vector2(3, 4) * S, r.size), SHADOW)
		objects.draw_rect(r, ROOF_EDGE)
		var roof := r.grow(-2 * S)
		_draw_tiled(objects, ROOF_TEXTURES.get(ROOF_STYLE.get(building_name, "red"), ROOF_TEX), roof)
		var ridge := Rect2(roof.position.x, roof.get_center().y - 3 * S, roof.size.x, 6 * S)
		# sunlit top slope, shaded bottom slope
		objects.draw_rect(Rect2(roof.position, Vector2(roof.size.x, ridge.position.y - roof.position.y)), Color(1, 0.9, 0.7, 0.06))
		objects.draw_rect(Rect2(Vector2(roof.position.x, ridge.end.y), Vector2(roof.size.x, roof.end.y - ridge.end.y)), Color(0, 0, 0, 0.25))
		objects.draw_rect(roof, ROOF_EDGE, false, 2 * S)
		objects.draw_rect(ridge, RIDGE)
		objects.draw_rect(Rect2(ridge.position, Vector2(ridge.size.x, 1.5 * S)), ROOF.lightened(0.25))
		objects.draw_rect(Rect2(ridge.position + Vector2(0, ridge.size.y - 1.5 * S), Vector2(ridge.size.x, 1.5 * S)), ROOF_EDGE)
		_draw_sprite(objects, CHIMNEY_TEX, Vector2(r.end.x - 30 * S, ridge.position.y + 2 * S), 1.2)

		# doors
		for d in DOORS[building_name]:
			var pos: Vector2 = d[0]
			var dir: Vector2 = d[1]
			var size := Vector2(6, 24) if dir.x != 0.0 else Vector2(24, 6)
			var center := pos - dir * 3.0
			var door_r := Rect2((center - size * 0.5) * S, size * S)
			objects.draw_rect(door_r.grow(1.5 * S), Color("1a120c"))
			objects.draw_rect(door_r, DOOR)
			objects.draw_rect(door_r.grow(-1.5 * S), DOOR.lightened(0.12), false, 1.0 * S)
			objects.draw_circle(door_r.get_center() + dir.orthogonal() * size.length() * 0.3 * S, 1.2 * S, Color("d4b058"))

		# hanging sign beside the first door (a real node while playing)
		var sign_tex := _building_sign(building_name)
		if sign_tex and not use_sprites:
			_draw_sprite(objects, sign_tex, _sign_foot(building_name), 2.6)

		if SHOW_NAMES:
			var font := ThemeDB.fallback_font
			var fs := int(12 * S)
			var sign_rect := Rect2(r.get_center() - Vector2(r.size.x * 0.4, fs * 0.9), Vector2(r.size.x * 0.8, fs * 1.4))
			objects.draw_rect(sign_rect, Color("2a1f18"))
			objects.draw_string(font, Vector2(sign_rect.position.x, sign_rect.get_center().y + fs * 0.35), building_name,
				HORIZONTAL_ALIGNMENT_CENTER, sign_rect.size.x, fs, TEXT)

	# props (benches, stalls, crates, barrels)
	for prop in PROPS:
		var ptex: Texture2D = PROP_TEX.get(prop[0])
		if ptex:
			var pfoot: Vector2 = prop[1] * S
			objects.draw_circle(pfoot, ptex.get_width() * PX * 0.3, SHADOW)
			_draw_sprite(objects, ptex, pfoot, 1.0)

	# lamps
	for l in LAMPS:
		objects.draw_circle(l * S + Vector2(0, 2 * S), 5 * S, SHADOW)
		if not use_sprites:
			_draw_sprite(objects, LAMP_TEX, l * S + Vector2(0, 2 * S), 1.0)

	# trees, back to front so they overlap nicely
	var sorted := trees.duplicate()
	sorted.sort_custom(func(a, b): return a.y < b.y)
	for t in sorted:
		var c: Vector2 = t * S
		objects.draw_circle(c + Vector2(0, 2 * S), 9 * S, SHADOW)
		if not use_sprites:
			_draw_sprite(objects, _tree_tex(t), c + Vector2(0, 3 * S), 1.3)


func _tree_tex(t: Vector2) -> Texture2D:
	return PINE_TEX if int(t.x * 7 + t.y * 13) % 3 == 0 else OAK_TEX


func _building_sign(building_name: String) -> Texture2D:
	var kind: String = SIGNS.get(building_name, "")
	return _sign_tex(kind) if kind != "" else null


func _sign_foot(building_name: String) -> Vector2:
	var d0: Array = DOORS[building_name][0]
	var dpos: Vector2 = d0[0]
	var ddir: Vector2 = d0[1]
	var side := ddir.orthogonal() if ddir.y == 0.0 else Vector2.RIGHT
	return (dpos + ddir * 12.0 + side * 26.0) * S + Vector2(0, 14 * S)


## A sprite whose origin is at its feet, so y-sorting puts it in front of / behind the player correctly.
func _add_ysprite(tex: Texture2D, foot: Vector2, k := 1.0) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sp.scale = Vector2(PX, PX) * k
	sp.offset = Vector2(0, -tex.get_height() * 0.5)
	sp.position = foot
	sp.light_mask = 2
	ysort.add_child(sp)
	return sp


func _build_ysprites() -> void:
	for t in trees:
		_add_ysprite(_tree_tex(t), t * S + Vector2(0, 3 * S), 1.3)
	for l in LAMPS:
		_add_ysprite(LAMP_TEX, l * S + Vector2(0, 2 * S), 1.0)
	var posts := StaticBody2D.new()
	posts.name = "SignPosts"
	add_child(posts)
	for building_name in BUILDINGS:
		var tex := _building_sign(building_name)
		if tex:
			var foot := _sign_foot(building_name)
			_add_ysprite(tex, foot, 2.6)
			_add_circle(foot - Vector2(0, 2 * S), 5 * S, posts)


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
		var trunk := 8.0 * S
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
		_add_circle(l * S, 5 * S, body)
		var light := PointLight2D.new()
		light.texture = LightUtil.radial_texture()
		light.texture_scale = 3.5
		light.energy = 0.9
		light.color = Color(1.0, 0.7, 0.35)
		light.shadow_enabled = true
		light.range_item_cull_mask = 3
		light.position = l * S + Vector2(0, 6 * S)
		add_child(light)


## A small warm light outside every door so the village glows at night.
func _build_door_lights() -> void:
	for building_name in DOORS:
		for d in DOORS[building_name]:
			var pos: Vector2 = d[0]
			var dir: Vector2 = d[1]
			var light := PointLight2D.new()
			light.texture = LightUtil.radial_texture()
			light.texture_scale = 1.6
			light.energy = 0.6
			light.color = Color(1.0, 0.72, 0.4)
			light.range_item_cull_mask = 3
			light.position = (pos + dir * 14.0) * S
			add_child(light)


# ---------- player & doors ----------

func _spawn_player() -> void:
	player = PlayerScript.new()
	player.name = "Detective"
	if ysort:
		ysort.add_child(player)
	else:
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
