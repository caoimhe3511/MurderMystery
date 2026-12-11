extends Node

const SAVE_PATH := "user://savegame.json"

var data := {}

func _ready() -> void:
	reset_data()
	

func reset_data() -> void:
	data = {
		"player_name": "Detective",
		"story": 1,
		"stage": 1,
		"clues": [],
		"weapons": [],
		"motives": []
	}

func new_game() -> void:
	reset_data()
	delete_save()

func save_game() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	print("Game saved")

func load_game() -> bool:
	if not has_save():
		return false
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var result = JSON.parse_string(file.get_as_text())
	file.close()
	if result is Dictionary:
		data = result
		return true
	return false

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
