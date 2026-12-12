extends Control
## Match-3 clue minigame: the clue you're picking up starts at the top of the board.
## Swap neighbouring tiles to make rows or columns of 3+. Matched tiles vanish, everything
## above falls down, and the clue falls with it. Get the clue to the bottom row to win.
##
## Controls: click a tile then a neighbour, or drag a tile onto a neighbour.
## Esc opens the pause menu as usual. "Give up" ends the minigame (you can try again).

signal finished(won: bool)

var clue: Dictionary = {}   # filled in by Game.play_minigame

const COLS := 7
const ROWS := 8
const CELL := 60.0
const TYPES := 5
const MOVES := 25
const CLUE := -1             # tile type of the clue piece
const FALL_SPEED := 14.0     # cells per second
const SWAP_SPEED := 9.0

const GOLD := Color("e0b860")
const TEXT_COL := Color("e8dcc8")
const SLOT := Color(1, 1, 1, 0.06)
const TILE_COLORS := [Color("b8433a"), Color("3f7fb8"), Color("d8b13c"), Color("4f9a5a"), Color("8a5aa8")]
const TEXT_FONT := preload("res://menu/fonts/IMFellEnglish-Regular.ttf")
const TITLE_FONT := preload("res://menu/fonts/ManufacturingConsent-Regular.ttf")

# grid[x][y] = tile or null. A tile is {"type": int, "pos": Vector2 (drawn position, in cells), "dying": bool, "scale": float}
var grid := []
var selected := Vector2i(-1, -1)
var drag_from := Vector2i(-1, -1)
var drag_start := Vector2.ZERO
var busy := false
var over := false
var moves_left := MOVES
var speed := FALL_SPEED

var board: Control
var moves_label: Label
var message: Label
var clue_tex: Texture2D


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var icon_path := "res://weapons/%s.png" % clue.get("id", "")
	if ResourceLoader.exists(icon_path):
		clue_tex = load(icon_path)
	_build_ui()
	_new_board()


# ---------- UI ----------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.02, 0.88)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	center.add_child(box)

	var title := _label("Searching for: %s" % clue.get("name", "a clue"), TITLE_FONT, 40, GOLD)
	box.add_child(title)
	box.add_child(_label("Match 3 in a row to bring the clue down to the bottom.", TEXT_FONT, 20, TEXT_COL))

	board = Control.new()
	board.custom_minimum_size = Vector2(COLS * CELL, ROWS * CELL + 14)
	board.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	board.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	board.draw.connect(_draw_board)
	board.gui_input.connect(_on_board_input)
	box.add_child(board)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 30)
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(bottom)
	moves_label = _label("", TEXT_FONT, 24, TEXT_COL)
	bottom.add_child(moves_label)
	var give_up := Button.new()
	give_up.text = "Give up"
	UIStyle.style_button(give_up)
	give_up.focus_mode = Control.FOCUS_NONE
	give_up.pressed.connect(func(): if not over: _end(false))
	bottom.add_child(give_up)

	message = _label("", TITLE_FONT, 72, GOLD)
	message.set_anchors_preset(Control.PRESET_FULL_RECT)
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.add_theme_color_override("font_outline_color", Color.BLACK)
	message.add_theme_constant_override("outline_size", 12)
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(message)
	_update_moves()


func _label(text: String, font: Font, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _update_moves() -> void:
	moves_label.text = "Moves left: %d" % moves_left
	moves_label.add_theme_color_override("font_color", Color("e06050") if moves_left <= 5 else TEXT_COL)


# ---------- board setup ----------

func _new_board() -> void:
	grid = []
	for x in COLS:
		grid.append([])
		for y in ROWS:
			grid[x].append(null)
	for x in COLS:
		for y in ROWS:
			grid[x][y] = _tile(_safe_type(x, y), Vector2(x, y - ROWS))   # start above the board and fall in
	grid[COLS / 2][0] = _tile(CLUE, Vector2(COLS / 2, -ROWS))
	if not _has_move():
		_new_board()


func _tile(type: int, pos: Vector2) -> Dictionary:
	return {"type": type, "pos": pos, "dying": false, "scale": 1.0}


## A random type that doesn't make 3 in a row with the tiles to the left or above.
func _safe_type(x: int, y: int) -> int:
	var options := range(TYPES)
	options.shuffle()
	for t in options:
		var row: bool = x >= 2 and _type_at(x - 1, y) == t and _type_at(x - 2, y) == t
		var col: bool = y >= 2 and _type_at(x, y - 1) == t and _type_at(x, y - 2) == t
		if not row and not col:
			return t
	return options[0]


func _type_at(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= COLS or y >= ROWS or grid[x][y] == null:
		return -99
	return grid[x][y].type


# ---------- animation ----------

func _process(delta: float) -> void:
	for x in COLS:
		for y in ROWS:
			var t = grid[x][y]
			if t == null:
				continue
			t.pos = t.pos.move_toward(Vector2(x, y), speed * delta)
			if t.dying:
				t.scale = move_toward(t.scale, 0.0, delta * 6.0)
	board.queue_redraw()


func _settled() -> bool:
	for x in COLS:
		for y in ROWS:
			var t = grid[x][y]
			if t != null and t.pos != Vector2(x, y):
				return false
	return true


func _wait_settle() -> void:
	while not _settled():
		await get_tree().process_frame


# ---------- input ----------

func _on_board_input(event: InputEvent) -> void:
	if busy or over:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var cell := Vector2i((event.position / CELL).floor())
		if event.pressed:
			if not _in_board(cell):
				return
			if selected != Vector2i(-1, -1) and _adjacent(selected, cell):
				var a := selected
				selected = Vector2i(-1, -1)
				_try_swap(a, cell)
			else:
				selected = cell
				drag_from = cell
				drag_start = event.position
		else:
			drag_from = Vector2i(-1, -1)
	elif event is InputEventMouseMotion and drag_from != Vector2i(-1, -1):
		var d: Vector2 = event.position - drag_start
		if d.length() > CELL * 0.5:
			var dir := Vector2i(signi(int(d.x)), 0) if absf(d.x) > absf(d.y) else Vector2i(0, signi(int(d.y)))
			var to := drag_from + dir
			var from := drag_from
			drag_from = Vector2i(-1, -1)
			selected = Vector2i(-1, -1)
			if _in_board(to):
				_try_swap(from, to)


func _in_board(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS


func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1


# ---------- game logic ----------

func _swap(a: Vector2i, b: Vector2i) -> void:
	var t = grid[a.x][a.y]
	grid[a.x][a.y] = grid[b.x][b.y]
	grid[b.x][b.y] = t


func _try_swap(a: Vector2i, b: Vector2i) -> void:
	busy = true
	speed = SWAP_SPEED
	_swap(a, b)
	await _wait_settle()
	if _find_matches().is_empty():
		_swap(a, b)   # no match: swap back
		await _wait_settle()
		speed = FALL_SPEED
		busy = false
		return
	speed = FALL_SPEED
	moves_left -= 1
	_update_moves()
	await _resolve()
	if over:
		return
	if moves_left <= 0:
		_end(false)
		return
	if not _has_move():
		await _shuffle()
	busy = false


## Clears matches, drops tiles, repeats until nothing matches. Stops early if the clue reaches the bottom.
func _resolve() -> void:
	while true:
		if _clue_at_bottom():
			_end(true)
			return
		var matches := _find_matches()
		if matches.is_empty():
			return
		for c in matches:
			grid[c.x][c.y].dying = true
		await get_tree().create_timer(0.18).timeout
		for c in matches:
			grid[c.x][c.y] = null
		_collapse()
		await _wait_settle()


func _find_matches() -> Array:
	var found := {}
	for y in ROWS:
		var x := 0
		while x < COLS:
			var t := _type_at(x, y)
			var run := 1
			while x + run < COLS and _type_at(x + run, y) == t:
				run += 1
			if t >= 0 and run >= 3:
				for i in run:
					found[Vector2i(x + i, y)] = true
			x += run
	for x in COLS:
		var y := 0
		while y < ROWS:
			var t := _type_at(x, y)
			var run := 1
			while y + run < ROWS and _type_at(x, y + run) == t:
				run += 1
			if t >= 0 and run >= 3:
				for i in run:
					found[Vector2i(x, y + i)] = true
			y += run
	return found.keys()


## Everything falls into the gaps; new tiles drop in from above.
func _collapse() -> void:
	for x in COLS:
		var write := ROWS - 1
		for y in range(ROWS - 1, -1, -1):
			if grid[x][y] != null:
				var t = grid[x][y]
				grid[x][y] = null
				grid[x][write] = t
				write -= 1
		var spawned := 0
		for y in range(write, -1, -1):
			spawned += 1
			grid[x][y] = _tile(randi() % TYPES, Vector2(x, -spawned))


func _clue_at_bottom() -> bool:
	for x in COLS:
		var t = grid[x][ROWS - 1]
		if t != null and t.type == CLUE:
			return true
	return false


func _has_move() -> bool:
	for x in COLS:
		for y in ROWS:
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var a := Vector2i(x, y)
				var b: Vector2i = a + d
				if not _in_board(b):
					continue
				_swap(a, b)
				var ok := not _find_matches().is_empty()
				_swap(a, b)
				if ok:
					return true
	return false


## No moves left on the board: re-roll every tile except the clue.
func _shuffle() -> void:
	message.text = "Shuffling..."
	await get_tree().create_timer(0.6).timeout
	while true:
		for x in COLS:
			for y in ROWS:
				if grid[x][y].type != CLUE:
					grid[x][y] = _tile(_safe_type(x, y), grid[x][y].pos)
		if _find_matches().is_empty() and _has_move():
			break
	message.text = ""


func _end(won: bool) -> void:
	over = true
	busy = true
	message.text = "Found it!" if won else "Out of moves"
	await get_tree().create_timer(1.2).timeout
	finished.emit(won)


# ---------- drawing ----------

func _draw_board() -> void:
	# slots
	for x in COLS:
		for y in ROWS:
			board.draw_rect(Rect2(x * CELL + 2, y * CELL + 2, CELL - 4, CELL - 4), SLOT)
	# goal line under the bottom row
	var goal_y := ROWS * CELL + 6
	board.draw_line(Vector2(0, goal_y), Vector2(COLS * CELL, goal_y), GOLD, 3.0)
	# tiles (clipped to the board so new tiles appear from the top edge)
	for x in COLS:
		for y in ROWS:
			var t = grid[x][y]
			if t == null or t.pos.y < -0.5:
				continue
			var center: Vector2 = (t.pos + Vector2(0.5, 0.5)) * CELL
			var r: float = CELL * 0.38 * t.scale
			if t.type == CLUE:
				_draw_clue(center, r)
			else:
				_draw_gem(t.type, center, r)
	# selection
	if selected != Vector2i(-1, -1):
		board.draw_rect(Rect2(Vector2(selected) * CELL + Vector2(3, 3), Vector2(CELL - 6, CELL - 6)), GOLD, false, 3.0)


func _draw_gem(type: int, c: Vector2, r: float) -> void:
	var col: Color = TILE_COLORS[type]
	var pts := PackedVector2Array()
	match type:
		0:   # circle
			for i in 20:
				pts.append(c + Vector2.from_angle(TAU * i / 20.0) * r)
		1:   # diamond
			pts = PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		2:   # square
			var s := r * 0.82
			pts = PackedVector2Array([c + Vector2(-s, -s), c + Vector2(s, -s), c + Vector2(s, s), c + Vector2(-s, s)])
		3:   # triangle
			pts = PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.95, r * 0.75), c + Vector2(-r * 0.95, r * 0.75)])
		_:   # hexagon
			for i in 6:
				pts.append(c + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * r)
	board.draw_colored_polygon(pts, col)
	var outline := pts.duplicate()
	outline.append(pts[0])
	board.draw_polyline(outline, col.darkened(0.45), 2.0)
	board.draw_circle(c + Vector2(-r * 0.3, -r * 0.3), r * 0.16, Color(1, 1, 1, 0.35))   # shine


func _draw_clue(c: Vector2, r: float) -> void:
	var pulse := 1.0 + sin(Time.get_ticks_msec() / 200.0) * 0.06
	var s := r * 1.2 * pulse
	var rect := Rect2(c - Vector2(s, s), Vector2(s, s) * 2)
	board.draw_rect(rect, Color("efe2c4"))
	board.draw_rect(rect, GOLD, false, 3.0)
	if clue_tex:
		board.draw_texture_rect(clue_tex, rect.grow(-4), false)
	else:
		board.draw_string(TITLE_FONT, c + Vector2(-9, 14), "?", HORIZONTAL_ALIGNMENT_CENTER, -1, 40, Color("3a2a1a"))
