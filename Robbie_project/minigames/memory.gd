extends Control
## Memory clue minigame: 16 cards (8 pairs) are shown face up for a few seconds, then turned over.
## Click two cards to flip them; a matching pair stays up. Match every pair to find the clue.
## The clue you're picking up is always one of the pairs. Too many wrong guesses and you lose
## (you can walk up and try again).
##
## Esc opens the pause menu as usual. "Give up" ends the minigame.

signal finished(won: bool)

var clue: Dictionary = {}   # filled in by Game.play_minigame

const COLS := 4
const ROWS := 4
const CARD := Vector2(96, 112)
const GAP := 12.0
const PREVIEW_TIME := 3.0    # seconds all cards are shown at the start
const MISTAKES := 8          # wrong pairs allowed
const FLIP_SPEED := 6.0

const GOLD := Color("e0b860")
const TEXT_COL := Color("e8dcc8")
const BACK := Color("5a1e1e")
const FACE := Color("efe2c4")
const TEXT_FONT := preload("res://menu/fonts/IMFellEnglish-Regular.ttf")
const TITLE_FONT := preload("res://menu/fonts/ManufacturingConsent-Regular.ttf")
const Stories := preload("res://stories.gd")

# A card is {"face": int (index into faces), "up": bool (target), "flip": float (0 = back, 1 = face), "matched": bool}
var cards: Array = []
var faces: Array = []        # Texture2D per pair (null = use a drawn shape instead)
var first := -1              # index of the first card turned this go
var busy := true             # true during the preview and while a wrong pair is shown
var over := false
var mistakes_left := MISTAKES

var board: Control
var status: Label
var message: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_pick_faces()
	_build_ui()
	_deal()
	_preview()


# ---------- setup ----------

## 8 pictures: the clue's own picture plus 7 other weapons from the game.
func _pick_faces() -> void:
	var ids := []
	for s in Stories.STORIES:
		for item in [s.weapon] + s.decoys:
			if not item.id in ids and item.id != clue.get("id", ""):
				ids.append(item.id)
	ids.shuffle()
	ids.push_front(clue.get("id", ""))
	for id in ids:
		var path := "res://weapons/%s.png" % id
		if ResourceLoader.exists(path):
			faces.append(load(path))
		if faces.size() == COLS * ROWS / 2:
			return
	while faces.size() < COLS * ROWS / 2:
		faces.append(null)   # not enough pictures: drawn symbols are used for the rest


func _deal() -> void:
	cards.clear()
	for i in faces.size():
		for _n in 2:
			cards.append({"face": i, "up": true, "flip": 0.0, "matched": false})
	cards.shuffle()


func _preview() -> void:
	message.text = "Memorise!"
	await get_tree().create_timer(PREVIEW_TIME).timeout
	message.text = ""
	for c in cards:
		c.up = false
	await get_tree().create_timer(0.3).timeout
	busy = false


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
	box.add_child(_label("Remember the cards, then find every matching pair.", TEXT_FONT, 20, TEXT_COL))

	board = Control.new()
	board.custom_minimum_size = Vector2(COLS * CARD.x + (COLS - 1) * GAP, ROWS * CARD.y + (ROWS - 1) * GAP)
	board.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	board.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	board.draw.connect(_draw_board)
	board.gui_input.connect(_on_board_input)
	box.add_child(board)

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
	status.text = "Wrong guesses left: %d" % mistakes_left
	status.add_theme_color_override("font_color", Color("e06050") if mistakes_left <= 2 else TEXT_COL)


# ---------- play ----------

func _process(delta: float) -> void:
	for c in cards:
		c.flip = move_toward(c.flip, 1.0 if c.up else 0.0, delta * FLIP_SPEED)
	board.queue_redraw()


func _card_rect(i: int) -> Rect2:
	var x := i % COLS
	var y := i / COLS
	return Rect2(Vector2(x * (CARD.x + GAP), y * (CARD.y + GAP)), CARD)


func _on_board_input(event: InputEvent) -> void:
	if busy or over:
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	for i in cards.size():
		if _card_rect(i).has_point(event.position):
			_turn(i)
			return


func _turn(i: int) -> void:
	var c: Dictionary = cards[i]
	if c.up or c.matched:
		return
	c.up = true
	if first == -1:
		first = i
		return
	var a: Dictionary = cards[first]
	first = -1
	if a.face == c.face:
		a.matched = true
		c.matched = true
		if cards.all(func(card): return card.matched):
			_end(true)
		return
	# wrong pair: show them for a moment, then turn them back over
	busy = true
	mistakes_left -= 1
	_update_status()
	await get_tree().create_timer(0.8).timeout
	a.up = false
	c.up = false
	if mistakes_left <= 0:
		_end(false)
		return
	await get_tree().create_timer(0.2).timeout
	busy = false


func _end(won: bool) -> void:
	over = true
	busy = true
	message.text = "Found it!" if won else "Out of guesses"
	await get_tree().create_timer(1.2).timeout
	finished.emit(won)


# ---------- drawing ----------

func _draw_board() -> void:
	for i in cards.size():
		var c: Dictionary = cards[i]
		var rect := _card_rect(i)
		# flip animation: the card gets thin, swaps side, then widens again
		var w: float = absf(c.flip * 2.0 - 1.0)
		var r := Rect2(rect.position + Vector2(rect.size.x * (1.0 - w) / 2.0, 0), Vector2(rect.size.x * w, rect.size.y))
		if r.size.x < 1.0:
			continue
		if c.flip > 0.5:
			_draw_face(r, c)
		else:
			_draw_back(r)


func _draw_back(r: Rect2) -> void:
	board.draw_rect(r, BACK)
	board.draw_rect(r.grow(-6), BACK.darkened(0.25))
	board.draw_rect(r, GOLD, false, 2.0)
	if r.size.x > 30:
		board.draw_string(TITLE_FONT, Vector2(r.position.x, r.get_center().y + 16), "?",
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 48, Color(GOLD, 0.8))


func _draw_face(r: Rect2, c: Dictionary) -> void:
	board.draw_rect(r, FACE)
	board.draw_rect(r, GOLD if c.matched else Color("8a7a6a"), false, 4.0 if c.matched else 2.0)
	var tex: Texture2D = faces[c.face]
	var pic := r.grow(-12)
	if tex:
		var side := minf(pic.size.x, pic.size.y)
		board.draw_texture_rect(tex, Rect2(pic.get_center() - Vector2(side, side) / 2.0, Vector2(side, side)), false)
	else:
		# fallback symbol if there's no picture
		var hue := float(c.face) / faces.size()
		board.draw_circle(pic.get_center(), minf(pic.size.x, pic.size.y) * 0.35, Color.from_hsv(hue, 0.6, 0.7))
