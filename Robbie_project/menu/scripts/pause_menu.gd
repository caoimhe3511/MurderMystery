extends CanvasLayer

const GOLD := Color("c9a227")
const PARCHMENT := Color("e8dcc0")
const TITLE_FONT := preload("res://menu/fonts/ManufacturingConsent-Regular.ttf")
const TEXT_FONT := preload("res://menu/fonts/IMFellEnglish-Regular.ttf")

@onready var save_button = %SaveButton
@onready var panel: PanelContainer = $CenterContainer/PanelContainer
@onready var menu_box: VBoxContainer = $CenterContainer/PanelContainer/VBoxContainer
var settings_box: VBoxContainer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 110   # draw above the Game HUD (layer 100)
	hide()
	%ResumeButton.pressed.connect(resume)
	save_button.pressed.connect(_on_save_pressed)
	%MainMenuButton.pressed.connect(_on_main_menu_pressed)

	# Settings button, placed between Save Game and Main Menu.
	var settings_button := Button.new()
	settings_button.text = "Settings"
	menu_box.add_child(settings_button)
	menu_box.move_child(settings_button, %MainMenuButton.get_index())
	settings_button.pressed.connect(_open_settings)

	for b in [%ResumeButton, %SaveButton, settings_button, %MainMenuButton]:
		UIStyle.style_button(b)
	_build_settings()

func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if not visible and (Game.in_dialogue or Game.inventory_open or Game.busy or _on_main_menu()):
		return
	if visible and settings_box.visible:
		_close_settings()   # Esc in Settings goes back to the pause menu
	elif visible:
		resume()
	else:
		pause()
	get_viewport().set_input_as_handled()

func pause() -> void:
	_close_settings()
	show()
	get_tree().paused = true
	save_button.text = "Save Game"

func resume() -> void:
	hide()
	get_tree().paused = false

func _on_save_pressed() -> void:
	SaveManager.save_game()
	save_button.text = "Saved!"

func _on_main_menu() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path == "res://menu/scenes/main_menu.tscn"

func _on_main_menu_pressed() -> void:
	resume()
	get_tree().change_scene_to_file("res://menu/scenes/main_menu.tscn")


# ---------- settings ----------

func _open_settings() -> void:
	menu_box.visible = false
	settings_box.visible = true

func _close_settings() -> void:
	settings_box.visible = false
	menu_box.visible = true

func _build_settings() -> void:
	settings_box = VBoxContainer.new()
	settings_box.add_theme_constant_override("separation", 18)
	settings_box.visible = false
	panel.add_child(settings_box)

	var title := Label.new()
	title.text = "Settings"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", TITLE_FONT)
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", GOLD)
	settings_box.add_child(title)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 14)
	settings_box.add_child(grid)

	_audio_row(grid, "Music", "music_on", "music_volume")
	_audio_row(grid, "Sound effects", "sfx_on", "sfx_volume")
	_audio_row(grid, "Voices", "voice_on", "voice_volume")
	_toggle_row(grid, "Show HUD", "show_hud")

	# Text speed: how fast dialogue types out.
	grid.add_child(_row_label("Text speed"))
	var speed := OptionButton.new()
	for s in GameSettings.TEXT_SPEEDS:
		speed.add_item(s)
	speed.select(int(GameSettings.values.text_speed))
	speed.add_theme_font_override("font", TEXT_FONT)
	speed.add_theme_font_size_override("font_size", 22)
	speed.item_selected.connect(func(i): GameSettings.set_value("text_speed", i))
	grid.add_child(speed)
	grid.add_child(Control.new())

	var back := Button.new()
	back.text = "Back"
	UIStyle.style_button(back)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_close_settings)
	settings_box.add_child(back)

func _row_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", TEXT_FONT)
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", PARCHMENT)
	return l

func _check(key: String) -> CheckButton:
	var c := CheckButton.new()
	c.button_pressed = GameSettings.values[key]
	c.toggled.connect(func(on): GameSettings.set_value(key, on))
	return c

## Label | on/off switch | volume slider
func _audio_row(grid: GridContainer, text: String, on_key: String, volume_key: String) -> void:
	grid.add_child(_row_label(text))
	grid.add_child(_check(on_key))
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = GameSettings.values[volume_key]
	slider.custom_minimum_size = Vector2(220, 0)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(v): GameSettings.set_value(volume_key, v))
	grid.add_child(slider)

## Label | on/off switch
func _toggle_row(grid: GridContainer, text: String, key: String) -> void:
	grid.add_child(_row_label(text))
	grid.add_child(_check(key))
	grid.add_child(Control.new())
