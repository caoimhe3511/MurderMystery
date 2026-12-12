extends Control

const GOLD := Color("c9a227")
const PARCHMENT := Color("e8dcc0")
const BUTTON_FONT := preload("res://menu/fonts/IMFellEnglish-Regular.ttf")

@onready var buttons := [
	$CenterContainer/VBoxContainer/NewGameButton,
	$CenterContainer/VBoxContainer/ContinueButton,
	$CenterContainer/VBoxContainer/QuitButton,
]

func _ready() -> void:
	_set_game_hud(false)
	$CenterContainer/VBoxContainer/NewGameButton.pressed.connect(_on_new_game_pressed)
	$CenterContainer/VBoxContainer/ContinueButton.pressed.connect(_on_continue_pressed)
	$CenterContainer/VBoxContainer/QuitButton.pressed.connect(_on_quit_pressed)
	for b in buttons:
		style_button(b)
	fade_in()
	flicker()
	$CenterContainer/VBoxContainer/ContinueButton.disabled = not SaveManager.has_save()
	var music := AudioStreamPlayer.new()
	music.stream = preload("res://audio/DARKNESS.wav")
	music.volume_db = -30.0
	music.bus = "Music"
	add_child(music)
	music.play()
	create_tween().tween_property(music, "volume_db", -6.0, 2.0)   # fade in over 2 seconds

func make_box(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(4)
	box.content_margin_left = 24
	box.content_margin_right = 24
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box

func style_button(b: Button) -> void:
	b.add_theme_stylebox_override("normal", make_box(Color(0.1, 0.07, 0.08, 0.85), Color(GOLD, 0.4)))
	b.add_theme_stylebox_override("hover", make_box(Color("420423ff"), GOLD))
	b.add_theme_stylebox_override("pressed", make_box(Color("420423ff"), GOLD))
	b.add_theme_stylebox_override("disabled", make_box(Color(0.05, 0.05, 0.05, 0.6), Color(0.3, 0.3, 0.3)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_override("font", BUTTON_FONT)
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", PARCHMENT)
	b.add_theme_color_override("font_hover_color", Color("ffd86b"))
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.4, 0.4, 0.4))
	b.mouse_entered.connect(func(): grow(b, 1.06))
	b.mouse_exited.connect(func(): grow(b, 1.0))

func grow(b: Button, amount: float) -> void:
	b.pivot_offset = b.size / 2
	var t := create_tween()
	t.tween_property(b, "scale", Vector2(amount, amount), 0.12)

func fade_in() -> void:
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 1.2)

func flicker() -> void:
	var t := create_tween()
	t.tween_property($Vignette, "modulate:a", randf_range(0.8, 1.0), randf_range(0.08, 0.3))
	t.finished.connect(flicker)
func _on_new_game_pressed() -> void:
	SaveManager.delete_save()
	_set_game_hud(true)
	Game.new_game()

func _on_continue_pressed() -> void:
	_set_game_hud(true)
	if not SaveManager.load_game():
		_set_game_hud(false)

func _on_quit_pressed() -> void:
	get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and event.keycode == KEY_F9:
		SaveManager.delete_save()
		$CenterContainer/VBoxContainer/ContinueButton.disabled = true
		print("Save deleted")

func _set_game_hud(on: bool) -> void:
	for child in Game.get_children():
		if child is CanvasLayer and child.name != "PauseMenu":
			child.visible = on
