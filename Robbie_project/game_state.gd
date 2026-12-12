extends Node
## Autoload "Game": picks a story when the game boots, remembers which door you used,
## handles the fade-to-black scene changes, dialogue (with voice lines), the clue inventory,
## clue minigames and accusing a suspect.
##
## Pacing of a case:  clue, clue  ->  interrogate  ->  clue, clue  ->  accuse
##   1. Find the 2 decoy items somewhere in the village. Suspects won't talk until you have both.
##   2. Question the suspects. Asking "Who do you think did it?" also gets you their lead:
##      one innocent points to the main clue in the victim's house, the other to the murder weapon,
##      and the killer gives a false lead.
##   3. Each lead makes its clue appear. Find both.
##   4. With all 4 clues you can accuse a suspect.

const Stories := preload("res://stories.gd")
const VILLAGE_SCENE := "res://main.tscn"
const VOICE_DIR := "res://voices"
const VOICE_EXTS := ["ogg", "wav", "mp3"]
const MINIGAME_DIR := "res://minigames"

## Set to 1-9 to always play that story (handy for testing). 0 = random.
const FORCE_STORY := 0

## Victim -> the house you start in (the crime scene). The barman lives at the inn.
const VICTIMS := {"Blacksmith": "Blacksmith", "Doctor": "Doctor", "Barman": "The Inn"}

var story: Dictionary = {}
var victim := ""
var building := ""        # building you are in (or just walked out of)
var location := ""
var door_index := 0       # which door of that building you used
var just_exited := false
var busy := false
var game_over := false
var _intro_pending := false

# Inventory: clue item dictionaries (see stories.gd), in the order found.
var inventory: Array = []
var inventory_open := false
var unlocked := {}        # "main" / "weapon" -> true once a suspect has given that lead
var leads: Array = []     # [{"from": suspect, "text": String, "building": String}]
var in_minigame := false
var minigame_layer: CanvasLayer

var fade: ColorRect
var hud: Label
var banner: Label
var inventory_panel: PanelContainer
var inventory_list: VBoxContainer
var end_panel: PanelContainer
var end_title: Label
var end_text: Label
var voice: AudioStreamPlayer

# Dialogue
var nearby: Node = null   # NPC or clue you can interact with (needs get_prompt() and interact(pos))
var in_dialogue := false
var dialogue_lines: Array = []   # [{"text": String, "voice": String}]
var dialogue_index := 0
var dialogue_then := Callable()  # called when the lines run out (e.g. to show a choice menu)
var dialogue_panel: PanelContainer
var dialogue_name: Label
var dialogue_text: Label
var dialogue_hint: Label
var choice_box: VBoxContainer
var choosing := false
var choice_index := 0
var choice_callback := Callable()
var talk_prompt: Label
var typing: Tween

const TEXT_COL := Color("e8dcc8")
const GOLD := Color("e0b860")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	voice = AudioStreamPlayer.new()
	add_child(voice)
	_build_ui()


## Interior scene for a building, e.g. "The Inn" -> res://interiors/the_inn.tscn
func scene_for(building_name: String) -> String:
	return "res://interiors/%s.tscn" % building_name.to_lower().replace(" ", "_")


# ---------- story ----------

## Picks a random story and starts at the crime scene. Called when the game boots and on R after an ending.
func new_game() -> void:
	if busy:
		return
	var stories: Array = Stories.STORIES.duplicate()
	if not story.is_empty() and stories.size() > 1:
		stories.erase(story)   # don't play the same case twice in a row
	story = Stories.STORIES[FORCE_STORY - 1] if FORCE_STORY > 0 else stories.pick_random()
	victim = story.victim
	inventory.clear()
	unlocked.clear()
	leads.clear()
	game_over = false
	inventory_open = false
	end_panel.visible = false
	inventory_panel.visible = false
	_intro_pending = true
	print("Story %d: %s killed the %s" % [story.id, story.killer, victim])   # for testing
	enter_building(VICTIMS[victim], 0)


func suspect_names() -> Array:
	return [] if story.is_empty() else story.suspects.keys()


## Every clue in a building, unlocked or not: [{"item": Dictionary, "searchable": bool, "available": bool}]
## Decoys are always there. The main clue and the weapon only appear once a suspect has pointed you to them.
func clues_for(building_name: String) -> Array:
	var out := []
	if story.is_empty():
		return out
	if story.weapon.building == building_name:
		out.append({"item": story.weapon, "searchable": true, "available": unlocked.has("weapon")})
	if story.main.building == building_name:
		out.append({"item": story.main, "searchable": true, "available": unlocked.has("main")})
	for d in story.decoys:
		if d.building == building_name:
			out.append({"item": d, "searchable": false, "available": true})
	return out


func decoys_found() -> int:
	var n := 0
	for d in story.decoys:
		if has_clue(d.id):
			n += 1
	return n


## Step 2 starts once both decoys are found.
func can_interrogate() -> bool:
	return decoys_found() >= story.decoys.size()


## Step 4: every clue found.
func can_accuse() -> bool:
	return can_interrogate() and has_clue(story.main.id) and has_clue(story.weapon.id)


func has_clue(id: String) -> bool:
	for it in inventory:
		if it.id == id:
			return true
	return false


func add_clue(item: Dictionary) -> void:
	if not has_clue(item.id):
		inventory.append(item)
	update_hud()
	_refresh_inventory()


# ---------- minigames ----------

## Plays the minigame for a clue, then calls on_success if the player wins.
## The scene is res://minigames/<clue id>.tscn (or the clue's "minigame" path in stories.gd).
## No scene yet = the clue is just given to you. See minigames/README.md.
func play_minigame(item: Dictionary, on_success: Callable) -> void:
	var path: String = item.get("minigame", "%s/%s.tscn" % [MINIGAME_DIR, item.id])
	if not ResourceLoader.exists(path):
		on_success.call()
		return
	var game: Node = load(path).instantiate()
	if "clue" in game:
		game.clue = item
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	in_minigame = true
	_update_prompt()
	minigame_layer.add_child(game)
	var won: bool = await game.finished
	game.queue_free()
	in_minigame = false
	_update_prompt()
	if won:
		on_success.call()
	else:
		say("Detective", [{"text": "No luck. I'll have to try that again."}])


# ---------- scene changes ----------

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
	nearby = null
	_update_prompt()
	get_tree().paused = true
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 1.0, 0.25)
	await tw.finished

	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	location = title
	update_hud()
	get_tree().paused = false

	var tw2 := create_tween()
	tw2.tween_property(fade, "modulate:a", 0.0, 0.3)
	await tw2.finished
	busy = false
	show_banner(title)

	if _intro_pending:
		_intro_pending = false
		say("Case File", [
			{"text": story.intro},
			{"text": "Suspects: %s." % ", ".join(suspect_names())},
			{"text": "Search the village for clues first. Then question the suspects and follow their leads. Press I to see your clues and leads."},
		])


func update_hud() -> void:
	if story.is_empty():
		return
	hud.text = "The %s is dead. Find out who did it.\nSuspects: %s\n> %s\nWASD move  |  mouse aims torch  |  F torch  |  E interact  |  I clues (%d)\n%s" % [
		victim.to_lower(), ", ".join(suspect_names()), objective(), inventory.size(), location]


## What the player should do next (shown in the HUD).
func objective() -> String:
	if not can_interrogate():
		return "Search the village for clues (%d/%d)" % [decoys_found(), story.decoys.size()]
	if unlocked.size() < 2:
		return "Question the suspects - ask who they think did it (leads %d/2)" % unlocked.size()
	if not can_accuse():
		return "Follow your leads (clues %d/4)" % inventory.size()
	return "You have all the clues. Talk to a suspect to accuse them."


func show_banner(text: String) -> void:
	banner.text = text
	var tw := create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.3)
	tw.tween_interval(1.6)
	tw.tween_property(banner, "modulate:a", 0.0, 0.6)


# ---------- talking to characters ----------

## Voice file for a line, e.g. res://voices/story_1/butcher_op2.ogg. "" if it hasn't been recorded.
func voice_path(character: String, key: String) -> String:
	var base := "%s/story_%d/%s_%s" % [VOICE_DIR, story.id, character.to_lower().replace(" ", "_"), key]
	for ext in VOICE_EXTS:
		if ResourceLoader.exists("%s.%s" % [base, ext]):
			return "%s.%s" % [base, ext]
	return ""


func _line(character: String, key: String, text: String) -> Dictionary:
	return {"text": text, "voice": voice_path(character, key)}


## Called by an NPC when you press E next to them.
func talk_to(character: String, fallback_lines: PackedStringArray) -> void:
	if story.suspects.has(character):
		var s: Dictionary = story.suspects[character]
		if not can_interrogate():
			say(character, [_line(character, "greeting", s.greeting),
				{"text": "(I should find some clues before I question the suspects.)", "speaker": "Detective"}])
			return
		say(character, [_line(character, "greeting", s.greeting)], _suspect_menu.bind(character))
	elif story.others.has(character):
		say(character, [_line(character, "line", story.others[character])])
	else:
		start_dialogue(character, fallback_lines)


func _suspect_menu(character: String) -> void:
	var options := []
	for q in Stories.QUESTIONS:
		options.append(q)
	if can_accuse():
		options.append("I'm accusing you of murder.")
	options.append("Goodbye.")
	choose(character, "What do you want to ask?", options, _on_suspect_choice.bind(character, can_accuse()))


func _on_suspect_choice(i: int, character: String, accuse_shown: bool) -> void:
	var s: Dictionary = story.suspects[character]
	if i == 2:
		# "Who do you think did it?" -> their opinion, then their lead.
		say(character, [_line(character, "op3", s.op3), _line(character, "lead", s.lead)],
			_got_lead.bind(character))
	elif i < 3:
		var key := "op%d" % (i + 1)
		say(character, [_line(character, key, s[key])], _suspect_menu.bind(character))
	elif i == 3 and accuse_shown:
		_accuse(character)
	else:
		say(character, [_line(character, "farewell", s.farewell)])


func _got_lead(character: String) -> void:
	var s: Dictionary = story.suspects[character]
	var known := false
	for l in leads:
		if l.from == character:
			known = true
	if not known:
		var target: String = s.lead_to
		var where := ""
		if target != "":
			unlocked[target] = true
			where = story[target].building
		leads.append({"from": character, "text": s.lead, "building": where})
		show_banner("New lead")
		update_hud()
		_refresh_inventory()
		# If the clue is in the room you're standing in, make it appear now.
		var scene := get_tree().current_scene
		if scene and scene.has_method("refresh_clues"):
			scene.refresh_clues()
	_suspect_menu(character)


func _accuse(character: String) -> void:
	if inventory.is_empty():
		say("Detective", [{"text": "I can't accuse anyone without evidence. I need to find the murder weapon first."}],
			_suspect_menu.bind(character))
		return
	var weapons := []
	for it in inventory:
		if it.get("kind", "weapon") == "weapon":
			weapons.append(it)
	var options := []
	for it in weapons:
		options.append(it.name)
	options.append("Never mind.")
	choose("Detective", "Which weapon did the %s use?" % character.to_lower(), options,
		_on_weapon_choice.bind(character, weapons))


func _on_weapon_choice(i: int, character: String, weapons: Array) -> void:
	if i >= weapons.size():
		_suspect_menu(character)
		return
	var item: Dictionary = weapons[i]
	var solved: bool = character == story.killer and item.id == story.weapon.id
	var line: Dictionary
	if character != story.killer or solved:
		line = _line(character, "ending", story.suspects[character].ending)
	else:
		line = {"text": "The %s doesn't match the wound. The %s walks free, and the real weapon is never found." % [
			item.name, character]}
	say("Case closed" if solved else "Wrong accusation", [line], _show_end.bind(solved))


func _show_end(solved: bool) -> void:
	end_dialogue()
	game_over = true
	end_title.text = "CASE SOLVED" if solved else "CASE FAILED"
	end_title.add_theme_color_override("font_color", GOLD if solved else Color("c05040"))
	var weapon_name: String = story.weapon.name
	end_text.text = "The %s killed the %s with the %s.\n\nPress R to start a new case." % [
		story.killer, victim.to_lower(), weapon_name.to_lower()]
	end_panel.visible = true


# ---------- interaction & input ----------

func set_nearby(node: Node) -> void:
	nearby = node
	_update_prompt()


func clear_nearby(node: Node) -> void:
	if nearby == node:
		nearby = null
	_update_prompt()


func _update_prompt() -> void:
	var show_prompt := nearby != null and is_instance_valid(nearby) and not in_dialogue and not busy \
		and not inventory_open and not game_over and not in_minigame
	talk_prompt.visible = show_prompt
	if show_prompt:
		talk_prompt.text = nearby.get_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if in_minigame:
		return   # the minigame handles its own input
	var key: Key = event.physical_keycode
	var handled := true
	if game_over and not in_dialogue:
		if key == KEY_R:
			new_game()
		else:
			handled = false
	elif in_dialogue and choosing:
		if key == KEY_W or key == KEY_UP:
			_select_choice(choice_index - 1)
		elif key == KEY_S or key == KEY_DOWN:
			_select_choice(choice_index + 1)
		elif key == KEY_E or key == KEY_SPACE or key == KEY_ENTER:
			_pick_choice(choice_index)
		elif key >= KEY_1 and key <= KEY_9 and key - KEY_1 < choice_box.get_child_count():
			_pick_choice(key - KEY_1)
		else:
			handled = false
	elif in_dialogue:
		if key == KEY_E or key == KEY_SPACE or key == KEY_ENTER:
			_advance_dialogue()
		else:
			handled = false
	elif key == KEY_I or key == KEY_TAB:
		if not busy:
			_toggle_inventory()
	elif inventory_open and key == KEY_ESCAPE:
		_toggle_inventory()
	elif key == KEY_E and not busy and not inventory_open and nearby != null and is_instance_valid(nearby):
		var player := get_tree().current_scene.get_node_or_null("Detective") as Node2D
		var pos: Vector2 = player.global_position if player else nearby.global_position + Vector2.DOWN
		nearby.interact(pos)
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


# ---------- dialogue ----------

## Shows lines one at a time (E to continue). entries: [{"text": ..., "voice": optional audio path}].
## then: optional Callable run after the last line instead of closing the box.
func say(speaker: String, entries: Array, then := Callable()) -> void:
	if entries.is_empty():
		return
	dialogue_lines = []
	for e in entries:
		var text: String = e.text
		dialogue_lines.append({"text": text.replace("{victim}", victim.to_lower()), "voice": e.get("voice", ""),
			"speaker": e.get("speaker", speaker)})
	dialogue_index = 0
	dialogue_then = then
	in_dialogue = true
	_set_choosing(false)
	dialogue_name.text = speaker
	dialogue_panel.visible = true
	_update_prompt()
	_show_line()


## Plain text lines with no voice (used by NPCs the story doesn't cover, and clues).
func start_dialogue(speaker: String, lines: PackedStringArray) -> void:
	var entries := []
	for l in lines:
		entries.append({"text": l})
	say(speaker, entries)


func _show_line() -> void:
	var entry: Dictionary = dialogue_lines[dialogue_index]
	var line: String = entry.text
	dialogue_name.text = entry.speaker
	dialogue_text.text = line
	dialogue_text.visible_ratio = 0.0
	if typing:
		typing.kill()
	typing = create_tween()
	typing.tween_property(dialogue_text, "visible_ratio", 1.0, line.length() * 0.025)
	voice.stop()
	if entry.voice != "":
		voice.stream = load(entry.voice)
		voice.play()


func _advance_dialogue() -> void:
	# First press finishes the typing, the next one moves on.
	if typing and typing.is_running():
		typing.kill()
		dialogue_text.visible_ratio = 1.0
		return
	dialogue_index += 1
	if dialogue_index < dialogue_lines.size():
		_show_line()
	elif dialogue_then.is_valid():
		var next := dialogue_then
		dialogue_then = Callable()
		next.call()
	else:
		end_dialogue()


func end_dialogue() -> void:
	in_dialogue = false
	_set_choosing(false)
	dialogue_panel.visible = false
	voice.stop()
	_update_prompt()


## Shows a menu of options in the dialogue box. callback(index) is called with the picked option.
func choose(speaker: String, prompt: String, options: Array, callback: Callable) -> void:
	in_dialogue = true
	dialogue_panel.visible = true
	dialogue_name.text = speaker
	if typing:
		typing.kill()
	dialogue_text.text = prompt.replace("{victim}", victim.to_lower())
	dialogue_text.visible_ratio = 1.0
	for c in choice_box.get_children():
		choice_box.remove_child(c)
		c.queue_free()
	for i in options.size():
		var b := Button.new()
		var text: String = options[i]
		b.text = "%d.  %s" % [i + 1, text.replace("{victim}", victim.to_lower())]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 19)
		b.pressed.connect(_pick_choice.bind(i))
		b.mouse_entered.connect(_select_choice.bind(i))
		choice_box.add_child(b)
	choice_callback = callback
	_set_choosing(true)
	_select_choice(0)
	_update_prompt()


func _set_choosing(on: bool) -> void:
	choosing = on
	choice_box.visible = on
	dialogue_hint.text = "W/S or 1-9 to choose, E to pick" if on else "[E] continue"


func _select_choice(i: int) -> void:
	var n := choice_box.get_child_count()
	if n == 0:
		return
	choice_index = wrapi(i, 0, n)
	for j in n:
		var b: Button = choice_box.get_child(j)
		var col := GOLD if j == choice_index else TEXT_COL
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_hover_color", col)


func _pick_choice(i: int) -> void:
	if not choosing:
		return
	var cb := choice_callback
	choice_callback = Callable()
	_set_choosing(false)
	cb.call(i)


# ---------- inventory ----------

func _toggle_inventory() -> void:
	inventory_open = not inventory_open
	inventory_panel.visible = inventory_open
	_refresh_inventory()
	_update_prompt()


func _refresh_inventory() -> void:
	for c in inventory_list.get_children():
		inventory_list.remove_child(c)
		c.queue_free()
	if story.is_empty():
		return
	inventory_list.add_child(_label("> " + objective(), 18, TEXT_COL))
	inventory_list.add_child(_label("Clues  %d/4" % inventory.size(), 24, GOLD))
	if inventory.is_empty():
		inventory_list.add_child(_label("No clues yet. Search the buildings around the village.", 17, TEXT_COL))
	for it in inventory:
		inventory_list.add_child(_label(it.name, 20, GOLD))
		var desc := _label(it.desc, 17, TEXT_COL)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inventory_list.add_child(desc)
	if can_interrogate():
		inventory_list.add_child(_label("Leads", 24, GOLD))
		if leads.is_empty():
			inventory_list.add_child(_label("Ask the suspects who they think did it.", 17, TEXT_COL))
		for l in leads:
			var text := "%s: %s" % [l.from, l.text]
			var lead := _label(text, 17, TEXT_COL)
			lead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			inventory_list.add_child(lead)


# ---------- UI ----------

func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.05, 0.94)
	style.border_color = Color("8a6a4a")
	style.set_border_width_all(3)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(18)
	return style


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)

	hud = Label.new()
	hud.position = Vector2(16, 12)
	hud.add_theme_font_size_override("font_size", 18)
	hud.add_theme_color_override("font_color", TEXT_COL)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud)

	banner = Label.new()
	banner.anchor_right = 1.0
	banner.offset_top = 70
	banner.offset_bottom = 120
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 34)
	banner.add_theme_color_override("font_color", TEXT_COL)
	banner.add_theme_color_override("font_outline_color", Color.BLACK)
	banner.add_theme_constant_override("outline_size", 10)
	banner.modulate.a = 0.0
	layer.add_child(banner)

	_build_inventory_ui(layer)
	_build_dialogue_ui(layer)
	_build_end_ui(layer)

	# Minigames are drawn on top of the game UI.
	minigame_layer = CanvasLayer.new()
	minigame_layer.layer = 101
	add_child(minigame_layer)

	# Starts black so the game opens straight into the victim's house.
	fade = ColorRect.new()
	fade.color = Color.BLACK
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.modulate.a = 1.0
	layer.add_child(fade)


func _build_inventory_ui(layer: CanvasLayer) -> void:
	inventory_panel = PanelContainer.new()
	inventory_panel.anchor_left = 0.5
	inventory_panel.anchor_right = 0.5
	inventory_panel.anchor_top = 0.5
	inventory_panel.anchor_bottom = 0.5
	inventory_panel.offset_left = -320
	inventory_panel.offset_right = 320
	inventory_panel.offset_top = -230
	inventory_panel.offset_bottom = 230
	inventory_panel.add_theme_stylebox_override("panel", _panel_style())
	inventory_panel.visible = false
	layer.add_child(inventory_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	inventory_panel.add_child(box)
	box.add_child(_label("Case notes", 28, GOLD))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	inventory_list = VBoxContainer.new()
	inventory_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inventory_list.add_theme_constant_override("separation", 4)
	scroll.add_child(inventory_list)

	var hint := _label("[I] close", 14, Color("8a7a6a"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(hint)


func _build_end_ui(layer: CanvasLayer) -> void:
	end_panel = PanelContainer.new()
	end_panel.anchor_left = 0.5
	end_panel.anchor_right = 0.5
	end_panel.anchor_top = 0.5
	end_panel.anchor_bottom = 0.5
	end_panel.offset_left = -300
	end_panel.offset_right = 300
	end_panel.offset_top = -110
	end_panel.offset_bottom = 110
	end_panel.add_theme_stylebox_override("panel", _panel_style())
	end_panel.visible = false
	layer.add_child(end_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	end_panel.add_child(box)
	end_title = _label("", 36, GOLD)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(end_title)
	end_text = _label("", 19, TEXT_COL)
	end_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(end_text)


func _build_dialogue_ui(layer: CanvasLayer) -> void:
	talk_prompt = Label.new()
	talk_prompt.anchor_left = 0.0
	talk_prompt.anchor_right = 1.0
	talk_prompt.anchor_top = 1.0
	talk_prompt.anchor_bottom = 1.0
	talk_prompt.offset_top = -70
	talk_prompt.offset_bottom = -40
	talk_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	talk_prompt.add_theme_font_size_override("font_size", 20)
	talk_prompt.add_theme_color_override("font_color", TEXT_COL)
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
	dialogue_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN   # grows upwards for long menus
	dialogue_panel.add_theme_stylebox_override("panel", _panel_style())
	dialogue_panel.visible = false
	layer.add_child(dialogue_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	dialogue_panel.add_child(box)

	dialogue_name = _label("", 22, GOLD)
	box.add_child(dialogue_name)

	dialogue_text = _label("", 20, TEXT_COL)
	dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(dialogue_text)

	choice_box = VBoxContainer.new()
	choice_box.add_theme_constant_override("separation", 0)
	choice_box.visible = false
	box.add_child(choice_box)

	dialogue_hint = _label("[E] continue", 14, Color("8a7a6a"))
	dialogue_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(dialogue_hint)
