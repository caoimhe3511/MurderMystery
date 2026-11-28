extends Node
## Autoload "Game": remembers the victim and which door you used, and handles
## the fade-to-black scene changes between the village and building interiors.

const VILLAGE_SCENE := "res://main.tscn"

## Victim -> the house you start in. The barman lives at the inn.
const VICTIMS := {"Blacksmith": "Blacksmith", "Doctor": "Doctor", "Barman": "The Inn"}

var victim := ""
var building := ""        # building you are in (or just walked out of)
var door_index := 0       # which door of that building you used
var just_exited := false
var busy := false

var fade: ColorRect
var hud: Label
var banner: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


## Interior scene for a building, e.g. "The Inn" -> res://interiors/the_inn.tscn
func scene_for(building_name: String) -> String:
	return "res://interiors/%s.tscn" % building_name.to_lower().replace(" ", "_")


func new_game() -> void:
	victim = VICTIMS.keys().pick_random()
	enter_building(VICTIMS[victim], 0)


func enter_building(building_name: String, door: int) -> void:
	if busy:
		return
	building = building_name
	door_index = door
	just_exited = false
	_change_scene(scene_for(building_name), building_name)


func exit_building(door: int) -> void:
	if busy:
		return
	door_index = door
	just_exited = true
	_change_scene(VILLAGE_SCENE, "Village")


func _change_scene(path: String, title: String) -> void:
	busy = true
	get_tree().paused = true
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 1.0, 0.25)
	await tw.finished

	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	update_hud(title)
	get_tree().paused = false

	var tw2 := create_tween()
	tw2.tween_property(fade, "modulate:a", 0.0, 0.3)
	await tw2.finished
	busy = false
	show_banner(title)


func update_hud(location: String) -> void:
	hud.text = "The %s is dead. Find out who did it.\nWASD move  |  mouse aims torch  |  F torch on/off\n%s" % [
		victim.to_lower(), location]


func show_banner(text: String) -> void:
	banner.text = text
	var tw := create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.3)
	tw.tween_interval(1.6)
	tw.tween_property(banner, "modulate:a", 0.0, 0.6)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)

	var text_col := Color("e8dcc8")

	hud = Label.new()
	hud.position = Vector2(16, 12)
	hud.add_theme_font_size_override("font_size", 18)
	hud.add_theme_color_override("font_color", text_col)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud)

	banner = Label.new()
	banner.anchor_right = 1.0
	banner.offset_top = 70
	banner.offset_bottom = 120
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 34)
	banner.add_theme_color_override("font_color", text_col)
	banner.add_theme_color_override("font_outline_color", Color.BLACK)
	banner.add_theme_constant_override("outline_size", 10)
	banner.modulate.a = 0.0
	layer.add_child(banner)

	# Starts black so the game opens straight into the victim's house.
	fade = ColorRect.new()
	fade.color = Color.BLACK
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.modulate.a = 1.0
	layer.add_child(fade)
