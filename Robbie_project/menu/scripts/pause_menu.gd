extends CanvasLayer

@onready var save_button = %SaveButton

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 110   # draw above the Game HUD (layer 100)
	hide()
	%ResumeButton.pressed.connect(resume)
	save_button.pressed.connect(_on_save_pressed)
	%MainMenuButton.pressed.connect(_on_main_menu_pressed)
	for b in [%ResumeButton, %SaveButton, %MainMenuButton]:
		UIStyle.style_button(b)

func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if not visible and (Game.in_dialogue or Game.inventory_open or Game.busy or _on_main_menu()):
		return
	if visible:
		resume()
	else:
		pause()
	get_viewport().set_input_as_handled()

func pause() -> void:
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
