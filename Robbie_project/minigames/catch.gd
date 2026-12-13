extends Control
## Quick-reaction clue minigame: after a countdown, 7 items pop up one at a time in random spots.
## Each one fades away (the gold ring shows the time left). Click every item before it fades.
## The last item is always the clue you're picking up.
##
## Esc opens the pause menu as usual. "Give up" ends the minigame.

signal finished(won: bool)

var clue: Dictionary = {}   # filled in by Game.play_minigame

const ITEMS := 7
const LIFETIME := 2.0        # seconds before an item fades away
const INTERVAL := 0.85       # seconds between items appearing
const MISSES_ALLOWED := 0    # how many items you can let fade and still win
const SIZE := 88.0
const AREA := Vector2(840, 460)

const GOLD := Color("e0b860")
const TEXT_COL := Color("e8dcc8")
const FACE := Color("efe2c4")
const TEXT_FONT := preload("res://menu/fonts/IMFellEnglish-Regular.ttf")
const TITLE_FONT := preload("res://menu/fonts/ManufacturingConsent-Regular.ttf")
const Stories := preload("res://stories.gd")

# A target is {"tex": Texture2D, "pos": Vector2 (centre), "age": float, "state": "live"/"hit"/"missed", "fx": float}
var targets: Array = []
var pictures: Array = []
var spawned := 0
var caught := 0
var misses := 0
var running := false
var over := false
var spawn_timer := 0.0

var area: Control
var status: Label
var message: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_pick_pictures()
	_build_ui()
	_countdown()


# ---------- setup ----------

## 6 random weapon pictures, then the clue's own picture last.
func _pick_pictures() -> void:
	var ids := []
	for s in Stories.STORIES:
		for item in [s.weapon] + s.decoys:
			if not item.id in ids and item.id != clue.get("id", ""):
				ids.append(item.id)
	ids.shuffle()
	for id in ids:
		if pictures.size() == ITEMS - 1:
			break
		var path := "res://weapons/%s.png" % id
		if ResourceLoader.exists(path):
			pictures.append(load(path))
	while pictures.size() < ITEMS - 1:
		pictures.append(null)
	var clue_path := "res://weapons/%s.png" % clue.get("id", "")
	pictures.append(load(clue_path) if ResourceLoader.exists(clue_path) else null)


func _countdown() -> void:
	for text in ["3", "2", "1", "Go!"]:
		message.text = text
		await get_tree().create_timer(0.6).timeout
		if over:
			return
	message.text = ""
	running = true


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

	box.add_child(_label("Searching for: %s" % clue.get("name", "a clue"), TITLE_FONT, 40, GOLD))
	box.add_child(_label("Click each item before it fades away. Don't miss any!", TEXT_FONT, 20, TEXT_COL))

	area = Control.new()
	area.custom_minimum_size = AREA
	area.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	area.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	area.draw.connect(_draw_area)
	area.gui_input.connect(_on_area_input)
	box.add_child(area)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 30)
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(bottom)
	status = _label("", TEXT_FONT, 24, TEXT_COL)
	bottom.add_child(status)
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
	_update_status()


func _label(text: String, font: Font, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _update_status() -> void:
	status.text = "Caught: %d / %d" % [caught, ITEMS]


# ---------- play ----------

func _process(delta: float) -> void:
	if running and not over:
		spawn_timer -= delta
		if spawn_timer <= 0.0 and spawned < ITEMS:
			_spawn()
			spawn_timer = INTERVAL
		for t in targets:
			if t.state == "live":
				t.age += delta
				if t.age >= LIFETIME:
					t.state = "missed"
					misses += 1
					if misses > MISSES_ALLOWED:
						_end(false)
		if spawned == ITEMS and not over and targets.all(func(t): return t.state != "live"):
			_end(true)
	for t in targets:
		if t.state != "live":
			t.fx += delta
	targets = targets.filter(func(t): return t.state == "live" or t.fx < 0.4)
	area.queue_redraw()


## A new item somewhere in the play area, not on top of one that's still showing.
func _spawn() -> void:
	var margin := SIZE * 0.6
	var pos := Vector2.ZERO
	for attempt in 30:
		pos = Vector2(randf_range(margin, AREA.x - margin), randf_range(margin, AREA.y - margin))
		if targets.all(func(t): return t.state != "live" or t.pos.distance_to(pos) > SIZE * 1.3):
			break
	targets.append({"tex": pictures[spawned], "pos": pos, "age": 0.0, "state": "live", "fx": 0.0})
	spawned += 1


func _on_area_input(event: InputEvent) -> void:
	if not running or over:
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	# newest item first, in case two overlap
	for i in range(targets.size() - 1, -1, -1):
		var t: Dictionary = targets[i]
		if t.state == "live" and t.pos.distance_to(event.position) <= SIZE * 0.55:
			t.state = "hit"
			caught += 1
			_update_status()
			return


func _end(won: bool) -> void:
	if over:
		return   # already ending (e.g. two items faded in the same frame)
	over = true
	running = false
	Game.play_sfx(Game.SFX_WIN if won else Game.SFX_WRONG)
	message.text = "Found it!" if won else "Too slow!"
	await get_tree().create_timer(1.2).timeout
	finished.emit(won)


# ---------- drawing ----------

func _draw_area() -> void:
	area.draw_rect(Rect2(Vector2.ZERO, AREA), Color(1, 1, 1, 0.04))
	area.draw_rect(Rect2(Vector2.ZERO, AREA), Color(GOLD, 0.35), false, 2.0)
	for t in targets:
		var r := SIZE * 0.5
		var c: Vector2 = t.pos
		match t.state:
			"live":
				var left: float = 1.0 - t.age / LIFETIME
				var alpha := clampf(left * 1.6, 0.15, 1.0)   # fades out towards the end
				var pop := minf(1.0, t.age * 8.0)              # quick pop-in
				_draw_item(t, c, r * (0.6 + 0.4 * pop), alpha)
				area.draw_arc(c, r + 6, -PI / 2, -PI / 2 + TAU * left, 40, Color(GOLD, alpha), 4.0)
			"hit":
				var k: float = t.fx / 0.4
				_draw_item(t, c, r * (1.0 + 0.4 * k), 1.0 - k)
				area.draw_arc(c, r + 6 + 30 * k, 0, TAU, 40, Color(GOLD, 1.0 - k), 4.0)
			"missed":
				var k: float = t.fx / 0.4
				area.draw_circle(c, r * (1.0 - k), Color(0.3, 0.3, 0.3, 0.5 * (1.0 - k)))


func _draw_item(t: Dictionary, c: Vector2, r: float, alpha: float) -> void:
	area.draw_circle(c, r, Color(FACE, alpha))
	if t.tex:
		var side := r * 1.3
		area.draw_texture_rect(t.tex, Rect2(c - Vector2(side, side) / 2.0, Vector2(side, side)), false, Color(1, 1, 1, alpha))
	else:
		area.draw_circle(c, r * 0.4, Color(GOLD, alpha))
