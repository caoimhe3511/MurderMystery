extends Sprite2D
## The detective's body. Add it as a child of the player.
## It watches how the player moves and picks the right direction + walk frames.
## Sheet rows: 0 = down (front), 1 = up (back), 2 = side (faces right, flipped for left)

const SHEET := preload("res://characters/detective.png")
const WALK := [1, 0, 2, 0]      # frames used while walking
const STEP_TIME := 0.14         # seconds per walk frame

var _row := 0
var _t := 0.0
var _step := 0
var _last_pos := Vector2.ZERO


func _ready() -> void:
	texture = SHEET
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hframes = 3
	vframes = 3
	scale = Vector2(3, 3)
	offset = Vector2(0, -8)
	_last_pos = global_position


func _process(delta: float) -> void:
	var move := global_position - _last_pos
	_last_pos = global_position

	if move.length() > 0.1:
		if absf(move.x) > absf(move.y):
			_row = 2
			flip_h = move.x < 0
		else:
			_row = 0 if move.y > 0 else 1
			flip_h = false
		_t += delta
		if _t > STEP_TIME:
			_t = 0.0
			_step = (_step + 1) % WALK.size()
		frame = _row * 3 + WALK[_step]
	else:
		_step = 0
		frame = _row * 3   # standing still
