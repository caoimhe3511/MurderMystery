extends Node
# game autoload, picks the story, scenes, dialogue, journal, accusing etc
# pacing: clue clue -> interrogate -> clue clue -> accuse

const Stories := preload("res://stories.gd")
const VILLAGE_SCENE := "res://main.tscn"
## Background music. Village = outside, interior = inside any building. Missing files are just skipped.
const MUSIC_VILLAGE := "res://audio/memory_of_a_dream.wav"
const MUSIC_INTERIOR := "res://audio/WALTZ.wav"
const MUSIC_VOLUME_DB := -8.0
const WALTZ_VOLUME := 0.5   # waltz plays at 50% of the normal music volume
const VOICE_DIR := "res://voices"
const VOICE_EXTS := ["ogg", "wav", "mp3"]
const MINIGAME_DIR := "res://minigames"
## Used when a clue has no minigame of its own: one of these is picked at random each time.
## Sound effects (missing files are just skipped).
const SFX_PICKUP := "res://audio/invalid-rattle.wav"      # pressing E on a clue
const SFX_WRONG := "res://audio/wrong-answer-bright.wav"  # losing a minigame, wrong accusation
const SFX_WIN := "res://audio/perfect-warm.wav"           # winning a minigame, solving the case
const DEFAULT_MINIGAMES := ["res://minigames/match3.tscn", "res://minigames/memory.tscn", "res://minigames/catch.tscn"]
## Talking sounds: a short blip while a character's text types out, at a different pitch per character.
## Sounds come from res://audio/talk/tick_01, tick_02 ... (.wav/.ogg/.mp3), played in a random order.
## If that folder is empty, a built-in blip is used instead.
const TALK_DIR := "res://audio/talk"
const TALK_EVERY := 2          # one blip every 2 letters
const TALK_VOLUME_DB := -12.0
const NOT_SPOKEN := ["Case File", "Clue found", "Motive noted", "Case closed", "Wrong accusation"]

# 1-9 forces a story for testing, 0 = random
const FORCE_STORY := 0

# victim -> house u start in, barman lives at the inn
const VICTIMS := {"Blacksmith": "Blacksmith", "Doctor": "Doctor", "Barman": "The Inn"}

var story: Dictionary = {}
var victim := ""
var building := ""        # building ur in or just walked out of
var location := ""
var door_index := 0       # which door u used
var just_exited := false
var busy := false
var game_over := false
var _intro_pending := false

# inventory, clues in the order u found em
var inventory: Array = []
var inventory_open := false
var unlocked := {}        # "main" or "weapon" once a suspect gives the lead
var leads: Array = []     # leads u got off suspects
var in_minigame := false
var minigame_layer: CanvasLayer

var fade: ColorRect
var hud: Label
var banner: Label
var inventory_panel: PanelContainer
var inventory_list: VBoxContainer
var inventory_tab := 0                      # 0 = Clues, 1 = Weapons, 2 = Motives, 3 = Leads
var tab_buttons: Array[Button] = []
const TABS := ["Clues", "Weapons", "Motives", "Leads"]
const TAB_TYPES := ["clue", "weapon", "motive", "lead"]
var end_panel: PanelContainer
var end_stats: Label
# Case stats, shown on the end screen. Best times are kept in user://stats.cfg (one per story).
const STATS_PATH := "user://stats.cfg"
var case_time := 0.0          # seconds of actual play (not counting the pause menu or the case file)
var minigames_played := 0
var minigames_won := 0
var questions_asked := 0
# Intro screen (case file shown at the start of every case)
var intro_open := false
var intro_screen: Control
var intro_title: Label
var intro_text: Label
var intro_suspects: Label
# Accusation screen
var accusing := false
var accuse_panel: PanelContainer
var accuse_cols: Array[VBoxContainer] = []
var accuse_options := [[], [], []]   # suspect names, weapon items, motive items
var accuse_pick := [-1, -1, -1]      # selected index in each column (-1 = nothing picked)
var accuse_button: Button
var end_title: Label
var end_text: Label
var voice: AudioStreamPlayer
var music: AudioStreamPlayer
var talk: AudioStreamPlayer
var sfx: AudioStreamPlayer
var _talk_chars := 0           # letters shown when the last blip played
var _music_scene: Node = null   # scene the music was last chosen for

# dialogue
var nearby: Node = null   # npc or clue ur standing next to
var in_dialogue := false
var dialogue_lines: Array = []   # lines being said rn
var dialogue_index := 0
var dialogue_then := Callable()  # runs when the lines finish, eg the question menu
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
	music = AudioStreamPlayer.new()
	music.volume_db = MUSIC_VOLUME_DB
	add_child(music)
	talk = AudioStreamPlayer.new()
	talk.stream = _load_talk_sounds()
	talk.volume_db = TALK_VOLUME_DB
	add_child(talk)
	_build_ui()
	# Settings (volume, text speed, HUD) are loaded and applied before anything plays.
	GameSettings.load_and_apply()
	voice.bus = "Voice"
	music.bus = "Music"
	talk.bus = "Voice"   # the Voices setting controls talking sounds too
	sfx = AudioStreamPlayer.new()
	sfx.bus = "SFX"      # the Sound effects setting controls these
	add_child(sfx)
	# Pause menu lives here so Esc works in every scene (village and all interiors).
	var pause_menu := preload("res://menu/scenes/pause_menu.tscn").instantiate()
	pause_menu.name = "PauseMenu"
	add_child(pause_menu)


# ---------- sound effects ----------

## Plays a one-off sound effect, e.g. Game.play_sfx(Game.SFX_WIN). Minigames call this too.
func play_sfx(path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	sfx.stream = load(path)
	sfx.play()


# ---------- talking sounds ----------

## Plays a blip every few letters while a character's line is typing out.
## Silent for narration (Case File etc.), when a recorded voice line is playing, and with "Instant" text speed.
func _update_talk_sound() -> void:
	if not in_dialogue or typing == null or not typing.is_running():
		return
	if voice.playing or dialogue_name.text in NOT_SPOKEN:
		return
	var shown := dialogue_text.visible_characters
	if shown - _talk_chars < TALK_EVERY:
		return
	_talk_chars = shown
	if dialogue_text.text[shown - 1].strip_edges() != "":
		talk.play()


## All the tick_XX sounds in a randomizer: each play picks one at random, never the same twice in a row.
func _load_talk_sounds() -> AudioStream:
	var r := AudioStreamRandomizer.new()
	r.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	r.random_pitch = 1.0   # keep each character's own pitch
	for i in range(1, 21):
		for ext in VOICE_EXTS:
			var path := "%s/tick_%02d.%s" % [TALK_DIR, i, ext]
			if ResourceLoader.exists(path):
				r.add_stream(-1, load(path))
	return r if r.streams_count > 0 else _make_blip()


## The same character always gets the same pitch (between 0.75 and 1.35).
func _talk_pitch(speaker: String) -> float:
	return 0.75 + float(absi(speaker.hash()) % 61) / 100.0


## Built-in blip: 50 ms soft tone, made in code so no sound file is needed.
func _make_blip() -> AudioStreamWAV:
	var rate := 22050
	var length := int(rate * 0.05)
	var data := PackedByteArray()
	data.resize(length * 2)
	for i in length:
		var t := float(i) / rate
		var envelope := minf(1.0, i / 40.0) * (1.0 - float(i) / length)
		var wave := sin(TAU * 330.0 * t) * 0.7 + signf(sin(TAU * 330.0 * t)) * 0.12
		data.encode_s16(i * 2, int(clampf(wave * envelope, -1.0, 1.0) * 20000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


# ---------- music ----------

## Picks the music whenever the scene changes: village track outside, waltz inside a building,
## nothing on the menus (the main menu plays its own).
func _process(delta: float) -> void:
	_update_talk_sound()
	if not story.is_empty() and not game_over and not intro_open and not get_tree().paused:
		case_time += delta
	var scene := get_tree().current_scene
	if scene == _music_scene:
		return
	_music_scene = scene
	if scene == null:
		return
	if scene.scene_file_path == VILLAGE_SCENE:
		play_music(MUSIC_VILLAGE)
	elif scene.scene_file_path.begins_with("res://interiors/"):
		play_music(MUSIC_INTERIOR)
	else:
		music.stop()


func play_music(path: String) -> void:
	if music.playing and music.stream and music.stream.resource_path == path:
		return   # already playing this track, don't restart it
	if not ResourceLoader.exists(path):
		push_warning("Music file not found: " + path)
		music.stop()
		return
	music.stream = load(path)
	music.volume_db = MUSIC_VOLUME_DB + (linear_to_db(WALTZ_VOLUME) if path == MUSIC_INTERIOR else 0.0)
	music.play()


# building name -> its interior scene
func scene_for(building_name: String) -> String:
	return "res://interiors/%s.tscn" % building_name.to_lower().replace(" ", "_")


# story

# picks a random story n starts u at the crime scene
func new_game() -> void:
	if busy:
		return
	var stories: Array = Stories.STORIES.duplicate()
	if not story.is_empty() and stories.size() > 1:
		stories.erase(story)   # no repeats back to back
	story = Stories.STORIES[FORCE_STORY - 1] if FORCE_STORY > 0 else stories.pick_random()
	victim = story.victim
	inventory.clear()
	unlocked.clear()
	leads.clear()
	game_over = false
	inventory_open = false
	end_panel.visible = false
	inventory_panel.visible = false
	accusing = false
	accuse_panel.visible = false
	intro_screen.visible = false
	intro_open = false
	case_time = 0.0
	minigames_played = 0
	minigames_won = 0
	questions_asked = 0
	_intro_pending = true
	print("Story %d: %s killed the %s" % [story.id, story.killer, victim])   # testing
	enter_building(VICTIMS[victim], 0)


func suspect_names() -> Array:
	return [] if story.is_empty() else story.suspects.keys()


# every clue in a building, locked or not
func clues_for(building_name: String) -> Array:
	var out := []
	if story.is_empty():
		return out
	if story.weapon.building == building_name:
		out.append({"item": story.weapon, "searchable": true, "available": unlocked.has("weapon")})
	for d in story.decoys:
		if d.building == building_name:
			out.append({"item": d, "searchable": false, "available": true})
	return out


# the 4 clues: 2 decoys, the statement, the weapon
func story_clues() -> Array:
	return story.decoys + [statement_item(), story.weapon]


# witness statement clue, goes in the clues tab
func statement_item() -> Dictionary:
	var witness: String = story.main.witness
	return {"id": story.main.id, "name": story.main.name, "type": "clue",
		"desc": "%s: “%s”" % [witness, story.others[witness]]}


func clues_found() -> int:
	var n := 0
	for c in story_clues():
		if has_clue(c.id):
			n += 1
	return n


func decoys_found() -> int:
	var n := 0
	for d in story.decoys:
		if has_clue(d.id):
			n += 1
	return n


# step 2, need both decoys first
func can_interrogate() -> bool:
	return decoys_found() >= story.decoys.size()


# step 4, got everything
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


# minigames

# plays the clue minigame (minigames/<clue id>.tscn), otherwise a random default one, otherwise a free clue
func play_minigame(item: Dictionary, on_success: Callable) -> void:
	play_sfx(SFX_PICKUP)
	var path: String = item.get("minigame", "%s/%s.tscn" % [MINIGAME_DIR, item.id])
	if not ResourceLoader.exists(path):
		var options := DEFAULT_MINIGAMES.filter(func(p): return ResourceLoader.exists(p))
		path = options.pick_random() if not options.is_empty() else ""
	if path == "" or not ResourceLoader.exists(path):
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
	minigames_played += 1
	if won:
		minigames_won += 1
	game.queue_free()
	in_minigame = false
	_update_prompt()
	if won:
		on_success.call()
	else:
		say("Detective", [{"text": "No luck. I'll have to try that again."}])


# scene changes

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

	# A new case: put the case file up while the screen is still black, so the room never shows first.
	var intro := _intro_pending
	if intro:
		_intro_pending = false
		show_intro()

	var tw2 := create_tween()
	tw2.tween_property(fade, "modulate:a", 0.0, 0.3)
	await tw2.finished
	busy = false
	if not intro:
		show_banner(title)   # with the case file up, the banner shows when it closes instead


# ---------- intro screen ----------

## Full-screen case file at the start of a case: the victim, what happened, the suspects and how to solve it.
func show_intro() -> void:
	intro_title.text = "The Murder of the %s" % victim
	intro_text.text = story.intro
	intro_suspects.text = "   ·   ".join(suspect_names())
	intro_open = true
	in_dialogue = true   # freezes the detective and blocks the pause menu, like dialogue does
	_update_prompt()
	intro_screen.modulate.a = 1.0
	intro_screen.visible = true


func close_intro() -> void:
	if not intro_open:
		return
	intro_open = false
	var t := create_tween()
	t.tween_property(intro_screen, "modulate:a", 0.0, 0.3)
	t.tween_callback(func():
		intro_screen.visible = false
		in_dialogue = false
		_update_prompt()
		show_banner(location))


func update_hud() -> void:
	if story.is_empty():
		return
	hud.text = "The %s is dead. Find out who did it.\nSuspects: %s\n> %s\nWASD move  |  mouse aims torch  |  F torch  |  E interact  |  I clues (%d)\n%s" % [
		victim.to_lower(), ", ".join(suspect_names()), objective(), inventory.size(), location]


# what to do next, shows in the hud
func objective() -> String:
	if not can_interrogate():
		return "Search the village for clues (%d/%d)" % [decoys_found(), story.decoys.size()]
	if unlocked.size() < 2:
		return "Question the suspects - ask who they think did it (leads %d/2)" % unlocked.size()
	if not can_accuse():
		return "Follow your leads (clues %d/4)" % clues_found()
	return "You have all the clues. Talk to a suspect to accuse them (you need their motive too)."


# where the minimap marks, nothing while ur looking for the first 2 clues so u still explore
func map_targets() -> Array:
	var out := []
	if story.is_empty() or game_over or not can_interrogate():
		return out
	if unlocked.size() < 2:
		for who in suspect_names():
			var asked := false
			for l in leads:
				if l.from == who:
					asked = true
			if not asked:
				_add_target(out, who)
	elif not can_accuse():
		if not has_clue(story.main.id):
			_add_target(out, story.main.witness)
		if not has_clue(story.weapon.id):
			var b: String = story.weapon.building
			var place := "the inn" if b == "The Inn" else ("the school house" if b == "School house" else "the %s's" % b)
			out.append({"building": b, "label": "search " + place})
	else:
		for who in suspect_names():
			_add_target(out, who)
	return out


func _add_target(out: Array, who: String) -> void:
	for b in homes_of(who):
		out.append({"building": b, "label": who})
		return


var _homes := {}   # character -> buildings they're in, read off the interior scenes

# which buildings a character stands in
func homes_of(who: String) -> Array:
	if _homes.is_empty():
		var buildings: Dictionary = load("res://village.gd").BUILDINGS
		for b in buildings:
			var scene := load(scene_for(b)) as PackedScene
			if scene == null:
				continue
			var st := scene.get_state()
			for i in st.get_node_count():
				for j in st.get_node_property_count(i):
					if st.get_node_property_name(i, j) == "character":
						var c: String = st.get_node_property_value(i, j)
						if not _homes.has(c):
							_homes[c] = []
						_homes[c].append(b)
	return _homes.get(who, [])


func show_banner(text: String) -> void:
	banner.text = text
	var tw := create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.3)
	tw.tween_interval(1.6)
	tw.tween_property(banner, "modulate:a", 0.0, 0.6)


# talking

# voice file for a line, blank if its not recorded yet
func voice_path(character: String, key: String) -> String:
	var base := "%s/story_%d/%s_%s" % [VOICE_DIR, story.id, character.to_lower().replace(" ", "_"), key]
	for ext in VOICE_EXTS:
		if ResourceLoader.exists("%s.%s" % [base, ext]):
			return "%s.%s" % [base, ext]
	return ""


func _line(character: String, key: String, text: String) -> Dictionary:
	return {"text": text, "voice": voice_path(character, key)}


# npc calls this when u press E
func talk_to(character: String, fallback_lines: PackedStringArray) -> void:
	if character == story.main.witness:
		_talk_to_witness(character)
	elif story.suspects.has(character):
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


# witness wont talk till a suspect sends u to them
func _talk_to_witness(character: String) -> void:
	if not unlocked.has("main"):
		say(character, [{"text": "Not now, detective. Maybe later."}])
		return
	say(character, [_line(character, "line", story.others[character])], _got_statement)


func _got_statement() -> void:
	var item := statement_item()
	if has_clue(item.id):
		end_dialogue()
		return
	add_clue(item)
	say("Clue found", [{"text": "Added to your journal: %s." % item.name}])


func _suspect_menu(character: String) -> void:
	var options := []
	for q in Stories.QUESTIONS:
		options.append(q)
	if can_accuse():
		options.append("I'm accusing someone of murder.")
	options.append("Goodbye.")
	choose(character, "What do you want to ask?", options, _on_suspect_choice.bind(character, can_accuse()))


func _on_suspect_choice(i: int, character: String, accuse_shown: bool) -> void:
	var s: Dictionary = story.suspects[character]
	if i < 3:
		questions_asked += 1
	if i == 2:
		# who did it -> their opinion then the lead
		say(character, [_line(character, "op3", s.op3), _line(character, "lead", s.lead)],
			_got_lead.bind(character))
	elif i < 3:
		var key := "op%d" % (i + 1)
		var then := _suspect_menu.bind(character)
		if i == 0 and not has_clue(motive_for(character).id):
			then = _found_motive.bind(character)
		say(character, [_line(character, key, s[key])], then)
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
			where = story.weapon.building if target == "weapon" else story.main.witness
		leads.append({"from": character, "text": s.lead, "building": where})
		show_banner("New lead")
		update_hud()
		_refresh_inventory()
		# if the clues in this room spawn it now
		var scene := get_tree().current_scene
		if scene and scene.has_method("refresh_clues"):
			scene.refresh_clues()
	_suspect_menu(character)


## A suspect's motive. Uses "motive" from stories.gd if the scriptwriter has added one, e.g.
##   "motive": {"name": "Cheated over a pig", "desc": "..."}
## otherwise falls back to their answer to "What was your business with the victim?".
func motive_for(character: String) -> Dictionary:
	var s: Dictionary = story.suspects[character]
	var m: Dictionary = s.get("motive", {})
	return {
		"id": "motive_" + character.to_lower().replace(" ", "_"),
		"name": m.get("name", "%s's motive" % character),
		"desc": m.get("desc", s.op1),
		"type": "motive",
	}


func _found_motive(character: String) -> void:
	var m := motive_for(character)
	add_clue(m)
	say("Motive noted", [{"text": "Added to your journal: %s." % m.name}], _suspect_menu.bind(character))


func weapons_found() -> Array:
	return inventory.filter(func(it): return it.get("type", "weapon") == "weapon")


func motives_found() -> Array:
	return inventory.filter(func(it): return it.get("type", "weapon") == "motive")


# accuse option opens the accuse screen
func _accuse(character: String) -> void:
	open_accusation(character)


# ---------- accusation screen ----------

func open_accusation(preselect := "") -> void:
	end_dialogue()
	accusing = true
	in_dialogue = true   # freezes the player, hides prompts and blocks the pause menu
	accuse_options = [suspect_names(), weapons_found(), motives_found()]
	accuse_pick = [accuse_options[0].find(preselect), -1, -1]
	_refresh_accusation()
	accuse_panel.visible = true
	_update_prompt()


func close_accusation() -> void:
	accusing = false
	in_dialogue = false
	accuse_panel.visible = false
	_update_prompt()


func _accuse_pick(col: int, i: int) -> void:
	accuse_pick[col] = i
	_refresh_accusation()


func _refresh_accusation() -> void:
	var empty_text := ["", "No weapons found yet.", "No motives found yet.\nAsk suspects about their business with the {victim}."]
	for col in 3:
		var list := accuse_cols[col]
		for c in list.get_children():
			list.remove_child(c)
			c.queue_free()
		var opts: Array = accuse_options[col]
		if opts.is_empty():
			var l := _label(empty_text[col].replace("{victim}", victim.to_lower()), 16, Color(TEXT_COL, 0.6))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			list.add_child(l)
		for i in opts.size():
			var picked: bool = accuse_pick[col] == i
			var text: String = opts[i] if col == 0 else opts[i].name
			var b := Button.new()
			b.text = ("> " if picked else "   ") + text
			b.flat = true
			b.focus_mode = Control.FOCUS_NONE
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 19)
			b.add_theme_color_override("font_color", GOLD if picked else TEXT_COL)
			b.add_theme_color_override("font_hover_color", GOLD)
			b.pressed.connect(_accuse_pick.bind(col, i))
			list.add_child(b)
	accuse_button.disabled = -1 in accuse_pick


func _on_accuse_pressed() -> void:
	if -1 in accuse_pick:
		return
	var suspect: String = accuse_options[0][accuse_pick[0]]
	var weapon: Dictionary = accuse_options[1][accuse_pick[1]]
	var motive: Dictionary = accuse_options[2][accuse_pick[2]]
	close_accusation()
	resolve_accusation(suspect, weapon, motive)


## Compares the choice with the real killer, weapon and motive, then shows the right ending.
func resolve_accusation(suspect: String, weapon: Dictionary, motive: Dictionary) -> void:
	var right_suspect: bool = suspect == story.killer
	var right_weapon: bool = weapon.id == story.weapon.id
	var right_motive: bool = motive.id == motive_for(story.killer).id
	var solved: bool = right_suspect and right_weapon and right_motive
	play_sfx(SFX_WIN if solved else SFX_WRONG)
	var line: Dictionary
	if solved or not right_suspect:
		line = _line(suspect, "ending", story.suspects[suspect].ending)
	elif not right_weapon:
		line = {"text": "The %s doesn't match the wound. The %s walks free, and the real weapon is never found." % [
			weapon.name, suspect]}
	else:
		line = {"text": "You have the weapon, but not the reason. \"%s\" doesn't hold up in front of the village, and the %s walks free." % [
			motive.name, suspect]}
	say("Case closed" if solved else "Wrong accusation", [line], _show_end.bind(solved))


## From the end-of-case screen back to the title screen.
func go_to_main_menu() -> void:
	end_panel.visible = false
	game_over = false
	get_tree().change_scene_to_file("res://menu/scenes/main_menu.tscn")


## "12:05" style time.
func format_time(seconds: float) -> String:
	var s := int(seconds)
	return "%d:%02d" % [s / 60, s % 60]


## Stats block for the end screen. A solved case also checks and saves the best time for this story.
func _stats_text(solved: bool) -> String:
	var lines := [
		"Time taken:  %s" % format_time(case_time),
		"Clues found:  %d / %d" % [clues_found(), story_clues().size()],
		"Minigames won:  %d / %d" % [minigames_won, minigames_played],
		"Questions asked:  %d" % questions_asked,
	]
	var cfg := ConfigFile.new()
	cfg.load(STATS_PATH)
	var key := "story_%d" % story.id
	var best: float = cfg.get_value("best_times", key, -1.0)
	if solved:
		if best < 0.0 or case_time < best:
			cfg.set_value("best_times", key, case_time)
			cfg.save(STATS_PATH)
			lines.append("New best time for this case!" if best >= 0.0 else "First time solving this case!")
		else:
			lines.append("Best time for this case:  %s" % format_time(best))
	elif best >= 0.0:
		lines.append("Best time for this case:  %s" % format_time(best))
	return "\n".join(lines)


func _show_end(solved: bool) -> void:
	end_dialogue()
	game_over = true
	end_title.text = "CASE SOLVED" if solved else "CASE FAILED"
	end_title.add_theme_color_override("font_color", GOLD if solved else Color("c05040"))
	var weapon_name: String = story.weapon.name
	end_stats.text = _stats_text(solved)
	end_text.text = "The %s killed the %s with the %s." % [
		story.killer, victim.to_lower(), weapon_name.to_lower()]
	end_panel.visible = true


# input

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
		return   # minigame does its own input
	var key: Key = event.physical_keycode
	var handled := true
	if intro_open:
		if key in [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			close_intro()
	elif game_over and not in_dialogue:
		if key == KEY_R:
			new_game()
		elif key == KEY_M:
			go_to_main_menu()
		else:
			handled = false
	elif accusing:
		if key == KEY_ESCAPE:
			close_accusation()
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
	elif inventory_open and (key == KEY_A or key == KEY_LEFT):
		_set_inventory_tab(inventory_tab - 1)
	elif inventory_open and (key == KEY_D or key == KEY_RIGHT):
		_set_inventory_tab(inventory_tab + 1)
	elif inventory_open and key >= KEY_1 and key < KEY_1 + TABS.size():
		_set_inventory_tab(key - KEY_1)
	elif key == KEY_E and not busy and not inventory_open and nearby != null and is_instance_valid(nearby):
		var player := get_tree().current_scene.get_node_or_null("Detective") as Node2D
		var pos: Vector2 = player.global_position if player else nearby.global_position + Vector2.DOWN
		nearby.interact(pos)
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


# dialogue

# shows lines one by one, then runs after the last one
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


# plain lines no voice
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
	typing = null
	var type_time := line.length() * GameSettings.seconds_per_char()
	if type_time > 0.0:
		typing = create_tween()
		typing.tween_property(dialogue_text, "visible_ratio", 1.0, type_time)
	else:
		dialogue_text.visible_ratio = 1.0   # "Instant" text speed
	voice.stop()
	if entry.voice != "":
		voice.stream = load(entry.voice)
		voice.play()
	_talk_chars = 0
	talk.pitch_scale = _talk_pitch(entry.speaker)


func _advance_dialogue() -> void:
	# first press skips the typing, next one moves on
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


# choice menu, callback gets the index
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


# inventory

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
	# Item type: "clue", "weapon" or "motive". Items with no "type" (the story's weapon and decoys) are weapons.
	var wanted: String = TAB_TYPES[inventory_tab]
	var shown := 0
	if wanted == "lead":
		for l in leads:
			shown += 1
			var lead := _label("%s: %s" % [l.from, l.text], 17, TEXT_COL)
			lead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			inventory_list.add_child(lead)
	for it in inventory:
		if it.get("type", "weapon") != wanted:
			continue
		shown += 1
		var row := HBoxContainer.new()
		var icon_path := "res://weapons/%s.png" % it.id
		if ResourceLoader.exists(icon_path):
			var icon := TextureRect.new()
			icon.texture = load(icon_path)
			icon.custom_minimum_size = Vector2(48, 48)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			row.add_child(icon)
		var name_label := _label(it.name, 21, GOLD)
		name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(name_label)
		inventory_list.add_child(row)
		var desc := _label(it.desc, 17, TEXT_COL)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inventory_list.add_child(desc)
	if shown == 0:
		var empty_text: String = ["No clues yet. Follow the suspects' leads.",
			"No weapons yet. Search the buildings around the village.",
			"No motives yet. Ask the suspects about their business with the victim.",
			"No leads yet. Ask the suspects who they think did it."][inventory_tab]
		var empty := _label(empty_text, 18, Color(TEXT_COL, 0.6))
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inventory_list.add_child(empty)
	for i in tab_buttons.size():
		var b := tab_buttons[i]
		var n := leads.size() if TAB_TYPES[i] == "lead" else _count_type(TAB_TYPES[i])
		b.text = "%s (%d)" % [TABS[i], n]
		var col := GOLD if i == inventory_tab else Color(TEXT_COL, 0.6)
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_hover_color", GOLD)


func _count_type(type: String) -> int:
	var n := 0
	for it in inventory:
		if it.get("type", "weapon") == type:
			n += 1
	return n


func _set_inventory_tab(i: int) -> void:
	inventory_tab = wrapi(i, 0, TABS.size())
	_refresh_inventory()


# ui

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

	layer.add_child(preload("res://minimap.gd").new())
	_build_inventory_ui(layer)
	_build_dialogue_ui(layer)
	_build_accusation_ui(layer)
	_build_intro_ui(layer)
	_build_end_ui(layer)

	# minigames go on top of the ui
	minigame_layer = CanvasLayer.new()
	minigame_layer.layer = 101
	add_child(minigame_layer)

	# starts black so u open straight into the victims house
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
	box.add_child(_label("Journal", 28, GOLD))

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 18)
	box.add_child(tabs)
	for i in TABS.size():
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(_set_inventory_tab.bind(i))
		tabs.add_child(b)
		tab_buttons.append(b)
	box.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	inventory_list = VBoxContainer.new()
	inventory_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inventory_list.add_theme_constant_override("separation", 4)
	scroll.add_child(inventory_list)

	var hint := _label("A/D or 1-4 switch tab   |   [I] close", 14, Color("8a7a6a"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(hint)


func _build_accusation_ui(layer: CanvasLayer) -> void:
	accuse_panel = PanelContainer.new()
	accuse_panel.anchor_left = 0.5
	accuse_panel.anchor_right = 0.5
	accuse_panel.anchor_top = 0.5
	accuse_panel.anchor_bottom = 0.5
	accuse_panel.offset_left = -470
	accuse_panel.offset_right = 470
	accuse_panel.offset_top = -260
	accuse_panel.offset_bottom = 260
	accuse_panel.add_theme_stylebox_override("panel", _panel_style())
	accuse_panel.visible = false
	layer.add_child(accuse_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	accuse_panel.add_child(box)
	box.add_child(_label("Accuse", 30, GOLD))
	box.add_child(_label("Who did it, with what, and why? You only get one chance.", 17, TEXT_COL))
	box.add_child(HSeparator.new())

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 24)
	box.add_child(cols)
	for title in ["Suspect", "Weapon", "Motive"]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 6)
		cols.add_child(col)
		col.add_child(_label(title, 22, GOLD))
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		col.add_child(scroll)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		accuse_cols.append(list)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 30)
	box.add_child(buttons)
	var cancel := Button.new()
	cancel.text = "Not yet"
	UIStyle.style_button(cancel)
	cancel.pressed.connect(close_accusation)
	buttons.add_child(cancel)
	accuse_button = Button.new()
	accuse_button.text = "Accuse"
	UIStyle.style_button(accuse_button)
	accuse_button.pressed.connect(_on_accuse_pressed)
	buttons.add_child(accuse_button)


func _build_intro_ui(layer: CanvasLayer) -> void:
	const WINE := Color(0.259, 0.016, 0.137)
	const MENU_GOLD := Color(0.788, 0.635, 0.153)
	const PARCHMENT := Color(0.91, 0.863, 0.753)
	var title_font := preload("res://menu/fonts/ManufacturingConsent-Regular.ttf")
	var text_font := preload("res://menu/fonts/IMFellEnglish-Regular.ttf")
	var italic_font := preload("res://menu/fonts/IMFellEnglish-Italic.ttf")

	intro_screen = Control.new()
	intro_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	intro_screen.visible = false
	layer.add_child(intro_screen)

	# same wine-to-black background as the main menu
	var grad := Gradient.new()
	grad.colors = PackedColorArray([WINE, Color.BLACK])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	var bg := TextureRect.new()
	bg.texture = tex
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro_screen.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro_screen.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(820, 0)
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)

	var make := func(text: String, font: Font, size: int, color: Color) -> Label:
		var l := Label.new()
		l.text = text
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_color_override("font_color", color)
		return l

	var heading: Label = make.call("Case File", title_font, 84, MENU_GOLD)
	heading.add_theme_color_override("font_shadow_color", Color.BLACK)
	heading.add_theme_color_override("font_outline_color", Color(0.227, 0.051, 0.063))
	heading.add_theme_constant_override("outline_size", 6)
	box.add_child(heading)
	intro_title = make.call("", italic_font, 30, PARCHMENT)
	box.add_child(intro_title)

	var divider := ColorRect.new()
	divider.color = MENU_GOLD
	divider.custom_minimum_size = Vector2(420, 2)
	divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(divider)

	intro_text = make.call("", text_font, 23, PARCHMENT)
	box.add_child(intro_text)

	box.add_child(make.call("Suspects", title_font, 36, MENU_GOLD))
	intro_suspects = make.call("", italic_font, 26, PARCHMENT)
	box.add_child(intro_suspects)

	box.add_child(make.call("How to solve it", title_font, 36, MENU_GOLD))
	var steps: Label = make.call(
		"1.  Search the village for clues.\n" +
		"2.  Question the suspects. Ask who they think did it to get a lead.\n" +
		"3.  Follow your leads: find the witness and the murder weapon.\n" +
		"4.  Accuse the killer: choose the suspect, the weapon and the motive.",
		text_font, 21, PARCHMENT)
	steps.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	steps.custom_minimum_size = Vector2(640, 0)
	steps.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(steps)
	box.add_child(make.call("WASD move  ·  E talk / search  ·  I journal  ·  F torch  ·  Esc pause",
		italic_font, 18, Color(PARCHMENT, 0.7)))

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	box.add_child(spacer)
	var begin := Button.new()
	begin.text = "Begin Investigation  [E]"
	UIStyle.style_button(begin)
	begin.focus_mode = Control.FOCUS_NONE
	begin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	begin.pressed.connect(close_intro)
	box.add_child(begin)


func _build_end_ui(layer: CanvasLayer) -> void:
	end_panel = PanelContainer.new()
	end_panel.anchor_left = 0.5
	end_panel.anchor_right = 0.5
	end_panel.anchor_top = 0.5
	end_panel.anchor_bottom = 0.5
	end_panel.offset_left = -300
	end_panel.offset_right = 300
	end_panel.offset_top = -150
	end_panel.offset_bottom = 150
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
	end_stats = _label("", 18, Color(TEXT_COL, 0.85))
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(end_stats)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 30)
	box.add_child(buttons)
	var again := Button.new()
	again.text = "New Case (R)"
	UIStyle.style_button(again)
	again.focus_mode = Control.FOCUS_NONE
	again.pressed.connect(new_game)
	buttons.add_child(again)
	var menu := Button.new()
	menu.text = "Main Menu (M)"
	UIStyle.style_button(menu)
	menu.focus_mode = Control.FOCUS_NONE
	menu.pressed.connect(go_to_main_menu)
	buttons.add_child(menu)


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
