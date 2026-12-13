extends Node
const Stories := preload("res://stories.gd")
const SAVE_PATH := "user://savegame.json"


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> void:
	if Game.story.is_empty():
		return
	var clue_ids := []
	for it in Game.inventory:
		clue_ids.append(it.id)
	var data := {
		"story_id": Game.story.id,
		"clues": clue_ids,
		"building": Game.building,
		"in_village": Game.location == "Village",
		"door": Game.door_index,
		"unlocked": Game.unlocked.keys(),
		"leads": Game.leads,
		"stats": {"time": Game.case_time, "played": Game.minigames_played,
			"won": Game.minigames_won, "questions": Game.questions_asked},
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))


func load_game() -> bool:
	if not has_save():
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var data: Variant = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return false

	var id := clampi(int(data.get("story_id", 1)), 1, Stories.STORIES.size())
	Game.story = Stories.STORIES[id - 1]
	Game.victim = Game.story.victim

	Game.inventory.clear()
	var all_items: Array = Game.story_clues()
	for suspect in Game.story.suspects:
		all_items.append(Game.motive_for(suspect))
	for clue_id in data.get("clues", []):
		for it in all_items:
			if it.id == clue_id:
				Game.inventory.append(it)

	Game.unlocked.clear()
	for key in data.get("unlocked", []):
		Game.unlocked[str(key)] = true
	Game.leads.clear()
	for l in data.get("leads", []):
		Game.leads.append(l)

	var stats: Dictionary = data.get("stats", {})
	Game.case_time = float(stats.get("time", 0.0))
	Game.minigames_played = int(stats.get("played", 0))
	Game.minigames_won = int(stats.get("won", 0))
	Game.questions_asked = int(stats.get("questions", 0))

	Game.game_over = false
	Game.inventory_open = false
	Game.end_panel.visible = false
	Game.accusing = false
	Game.accuse_panel.visible = false
	Game.inventory_panel.visible = false
	Game.update_hud()

	if data.get("in_village", false):
		Game.building = str(data.get("building", ""))
		Game.door_index = int(data.get("door", 0))
		Game.just_exited = true
		Game._change_scene(Game.VILLAGE_SCENE, "Village")
	else:
		var b := str(data.get("building", ""))
		if b == "":
			b = Game.VICTIMS[Game.victim]
		Game.enter_building(b, 0)
	return true


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
