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

# Dialogue
var nearby_npc: Node = null
var in_dialogue := false
var dialogue_lines: PackedStringArray = PackedStringArray()
var dialogue_index := 0
var dialogue_panel: PanelContainer
var dialogue_name: Label
var dialogue_text: Label
var talk_prompt: Label
var typing: Tween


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
	nearby_npc = null
	_update_prompt()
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

	_build_dialogue_ui(layer, text_col)

	# Starts black so the game opens straight into the victim's house.
	fade = ColorRect.new()
	fade.color = Color.BLACK
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.modulate.a = 1.0
	layer.add_child(fade)


# ---------- dialogue ----------

func set_nearby_npc(npc: Node) -> void:
	nearby_npc = npc
	_update_prompt()


func clear_nearby_npc(npc: Node) -> void:
	if nearby_npc == npc:
		nearby_npc = null
	_update_prompt()


func _update_prompt() -> void:
	var show_prompt := nearby_npc != null and is_instance_valid(nearby_npc) and not in_dialogue and not busy
	talk_prompt.visible = show_prompt
	if show_prompt:
		talk_prompt.text = "[E] Talk to %s" % nearby_npc.character


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: Key = event.physical_keycode
	if in_dialogue:
		if key == KEY_E or key == KEY_SPACE or key == KEY_ENTER:
			_advance_dialogue()
			get_viewport().set_input_as_handled()
	elif key == KEY_E and not busy and nearby_npc != null and is_instance_valid(nearby_npc):
		var player := get_tree().current_scene.get_node_or_null("Detective") as Node2D
		var pos: Vector2 = player.global_position if player else nearby_npc.global_position + Vector2.DOWN
		nearby_npc.talk(pos)
		get_viewport().set_input_as_handled()


func start_dialogue(speaker: String, lines: PackedStringArray) -> void:
	if lines.is_empty():
		return
	dialogue_lines = PackedStringArray()
	for line in lines:
		dialogue_lines.append(line.replace("{victim}", victim.to_lower()))
	dialogue_index = 0
	in_dialogue = true
	dialogue_name.text = speaker
	dialogue_panel.visible = true
	_update_prompt()
	_show_line()


func _show_line() -> void:
	var line := dialogue_lines[dialogue_index]
	dialogue_text.text = line
	dialogue_text.visible_ratio = 0.0
	if typing:
		typing.kill()
	typing = create_tween()
	typing.tween_property(dialogue_text, "visible_ratio", 1.0, line.length() * 0.025)


func _advance_dialogue() -> void:
	# First press finishes the typing, the next one moves on.
	if typing and typing.is_running():
		typing.kill()
		dialogue_text.visible_ratio = 1.0
		return
	dialogue_index += 1
	if dialogue_index >= dialogue_lines.size():
		end_dialogue()
	else:
		_show_line()


func end_dialogue() -> void:
	in_dialogue = false
	dialogue_panel.visible = false
	_update_prompt()


func _build_dialogue_ui(layer: CanvasLayer, text_col: Color) -> void:
	talk_prompt = Label.new()
	talk_prompt.anchor_left = 0.0
	talk_prompt.anchor_right = 1.0
	talk_prompt.anchor_top = 1.0
	talk_prompt.anchor_bottom = 1.0
	talk_prompt.offset_top = -70
	talk_prompt.offset_bottom = -40
	talk_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	talk_prompt.add_theme_font_size_override("font_size", 20)
	talk_prompt.add_theme_color_override("font_color", text_col)
	talk_prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	talk_prompt.add_theme_constant_override("outline_size", 6)
	talk_prompt.visible = false
	layer.add_child(talk_prompt)

	dialogue_panel = PanelContainer.new()
	dialogue_panel.anchor_left = 0.0
	dialogue_panel.anchor_right = 1.0
	dialogue_panel.anchor_top = 1.0
	dialogue_panel.anchor_bottom = 1.0
	dialogue_panel.offset_left = 60
	dialogue_panel.offset_right = -60
	dialogue_panel.offset_top = -190
	dialogue_panel.offset_bottom = -30
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.05, 0.94)
	style.border_color = Color("8a6a4a")
	style.set_border_width_all(3)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(18)
	dialogue_panel.add_theme_stylebox_override("panel", style)
	dialogue_panel.visible = false
	layer.add_child(dialogue_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	dialogue_panel.add_child(box)

	dialogue_name = Label.new()
	dialogue_name.add_theme_font_size_override("font_size", 22)
	dialogue_name.add_theme_color_override("font_color", Color("e0b860"))
	box.add_child(dialogue_name)

	dialogue_text = Label.new()
	dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dialogue_text.add_theme_font_size_override("font_size", 20)
	dialogue_text.add_theme_color_override("font_color", text_col)
	box.add_child(dialogue_text)

	var hint := Label.new()
	hint.text = "[E] continue"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color("8a7a6a"))
	box.add_child(hint)
