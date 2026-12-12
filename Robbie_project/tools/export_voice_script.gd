extends SceneTree
## Writes res://voices/voice_script.csv: every voice line in every story, with the file name
## the game looks for. Hand this to whoever records the voices.
##
## Run from the project folder:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/export_voice_script.gd

const Stories := preload("res://stories.gd")


func _init() -> void:
	var f := FileAccess.open("res://voices/voice_script.csv", FileAccess.WRITE)
	f.store_csv_line(PackedStringArray(["file", "story", "character", "line_type", "text"]))
	var count := 0
	for story in Stories.STORIES:
		var victim: String = story.victim
		var folder := "story_%d" % story.id
		for character in story.suspects:
			var s: Dictionary = story.suspects[character]
			for key in ["greeting", "op1", "op2", "op3", "lead", "farewell", "ending"]:
				_row(f, folder, story.id, character, key, s[key], victim)
				count += 1
		for character in story.others:
			_row(f, folder, story.id, character, "line", story.others[character], victim)
			count += 1
	f.close()
	print("Wrote %d voice lines to res://voices/voice_script.csv" % count)
	quit()


func _row(f: FileAccess, folder: String, id: int, character: String, key: String, text: String, victim: String) -> void:
	var file := "%s/%s_%s.ogg" % [folder, character.to_lower().replace(" ", "_"), key]
	f.store_csv_line(PackedStringArray([file, str(id), character, key, text.replace("{victim}", victim.to_lower())]))
