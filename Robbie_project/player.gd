extends CharacterBody2D
## Top-down detective. WASD / arrows to move, mouse to aim the torch, F to toggle it.

const LightUtil := preload("res://light_util.gd")

@export var speed := 300.0
const RADIUS := 16.0
const WALK_SOUND := "res://audio/walk.wav"             # outside in the village
const WALK_SOUND_INSIDE := "res://audio/wood_walk.wav"  # inside any building

var camera: Camera2D
var glow: PointLight2D
var torch: PointLight2D
var frozen := false
var facing := Vector2.RIGHT
var footsteps: AudioStreamPlayer


func _ready() -> void:
	var shape := CircleShape2D.new()
	shape.radius = RADIUS
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)

	camera = Camera2D.new()
	camera.zoom = Vector2(1.4, 1.4)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	add_child(camera)
	camera.make_current()

	# Small glow so you can always see your feet.
	glow = PointLight2D.new()
	glow.texture = LightUtil.radial_texture()
	glow.texture_scale = 1.6
	glow.energy = 0.55
	glow.color = Color(1.0, 0.85, 0.6)
	glow.shadow_enabled = true
	glow.range_item_cull_mask = 3
	add_child(glow)

	# Torch cone that follows the mouse and casts shadows.
	torch = PointLight2D.new()
	torch.texture = LightUtil.cone_texture()
	torch.texture_scale = 5.0
	torch.energy = 1.3
	torch.color = Color(1.0, 0.95, 0.8)
	torch.shadow_enabled = true
	torch.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	torch.range_item_cull_mask = 3
	add_child(torch)
	torch.position = Vector2(0, -20)
	add_child(preload("res://characters/detective_sprite.gd").new())

	footsteps = AudioStreamPlayer.new()
	var scene := get_tree().current_scene
	var inside := scene != null and scene.scene_file_path.begins_with("res://interiors/")
	var sound := WALK_SOUND_INSIDE if inside else WALK_SOUND
	if ResourceLoader.exists(sound):
		footsteps.stream = load(sound)
	add_child(footsteps)
	if not inside:
		footsteps.pitch_scale = 1.5   # outside steps play 1.5x faster
	


func set_camera_limits(r: Rect2) -> void:
	camera.limit_left = int(r.position.x)
	camera.limit_top = int(r.position.y)
	camera.limit_right = int(r.end.x)
	camera.limit_bottom = int(r.end.y)


func clear_camera_limits() -> void:
	camera.limit_left = -10000000
	camera.limit_top = -10000000
	camera.limit_right = 10000000
	camera.limit_bottom = 10000000


func teleport(pos: Vector2) -> void:
	global_position = pos
	velocity = Vector2.ZERO
	camera.reset_smoothing()


func _axis(neg_key: Key, pos_key: Key, neg_action: String, pos_action: String) -> float:
	var neg := Input.is_physical_key_pressed(neg_key) or Input.is_action_pressed(neg_action)
	var pos := Input.is_physical_key_pressed(pos_key) or Input.is_action_pressed(pos_action)
	return float(pos) - float(neg)


func _physics_process(_delta: float) -> void:
	if frozen or Game.in_dialogue or Game.inventory_open or Game.game_over or Game.in_minigame:
		velocity = Vector2.ZERO
		footsteps.stop()
		return
	var dir := Vector2(
		_axis(KEY_A, KEY_D, "ui_left", "ui_right"),
		_axis(KEY_W, KEY_S, "ui_up", "ui_down"))
	velocity = dir.normalized() * speed
	move_and_slide()

	# Footsteps: replay the sound while actually moving (not when pushing into a wall).
	var walking := get_real_velocity().length() > 10.0
	if walking and footsteps.stream and not footsteps.playing:
		footsteps.play()
	elif not walking and footsteps.playing:
		footsteps.stop()

	var to_mouse := get_global_mouse_position() - global_position
	if to_mouse.length() > 4.0:
		facing = to_mouse.normalized()
	torch.rotation = facing.angle()
	torch.position = Vector2(0, -20) + facing * 14.0
	queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F:
		torch.enabled = not torch.enabled


func _draw() -> void:
	pass
	#draw_circle(Vector2.ZERO, RADIUS, Color("3a3530"))                    # coat
	#draw_arc(Vector2.ZERO, RADIUS, 0, TAU, 32, Color("1a1612"), 2.0)
	#draw_circle(facing * 3.0, 10.0, Color("2a1f18"))                      # hat
	#draw_circle(facing * (RADIUS - 2.0), 4.0, Color("d8b48a"))           # face direction
