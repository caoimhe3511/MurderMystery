extends Control

const INK := Color("2b1a12")
const BLOOD := Color("7a0f12")
const PAPER := Color("e8dcc0")
const TITLE_FONT := preload("res://menu/fonts/ManufacturingConsent-Regular.ttf")
const TEXT_FONT := preload("res://menu/fonts/IMFellEnglish-Regular.ttf")
const ITALIC_FONT := preload("res://menu/fonts/IMFellEnglish-Italic.ttf")

const STORY_1_CLUES := [
	"Clue 1",
	"Clue 2",
	"Clue 3",
	"Clue 4",
]

func _ready() -> void:
	style_case_file()
	UIStyle.style_button(%FindClueButton)
	%FindClueButton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	%FindClueButton.pressed.connect(_on_find_clue_pressed)
	show_clues()
	fade_in()

func style_case_file() -> void:
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.border_color = BLOOD
	paper.set_border_width_all(3)
	paper.set_corner_radius_all(6)
	paper.set_content_margin_all(32)
	paper.shadow_color = Color(0, 0, 0, 0.6)
	paper.shadow_size = 20
	%CaseFile.add_theme_stylebox_override("panel", paper)
	%CaseFile.custom_minimum_size = Vector2(620, 0)

	%CaseTitle.add_theme_font_override("font", TITLE_FONT)
	%CaseTitle.add_theme_font_size_override("font_size", 48)
	%CaseTitle.add_theme_color_override("font_color", BLOOD)
	%CaseTitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	%InfoLabel.add_theme_font_override("font", ITALIC_FONT)
	%InfoLabel.add_theme_font_size_override("font_size", 22)
	%InfoLabel.add_theme_color_override("font_color", INK)
	%InfoLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	%HintLabel.add_theme_font_override("font", ITALIC_FONT)
	%HintLabel.add_theme_font_size_override("font_size", 18)
	%HintLabel.add_theme_color_override("font_color", Color(PAPER, 0.5))

func fade_in() -> void:
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.8)

func show_clues() -> void:
	for child in %ClueList.get_children():
		child.queue_free()
	var clues: Array = SaveManager.data["clues"]
	%InfoLabel.text = "Clues found: " + str(clues.size()) + " of " + str(STORY_1_CLUES.size())
	if clues.is_empty():
		add_clue_line("No clues yet. Search the room, Detective.", true)
	for clue in clues:
		add_clue_line("•  " + clue, false)
	if clues.size() >= STORY_1_CLUES.size():
		%FindClueButton.disabled = true
		%FindClueButton.text = "All clues found"

func add_clue_line(text: String, faded: bool) -> void:
	var line := Label.new()
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_override("font", ITALIC_FONT if faded else TEXT_FONT)
	line.add_theme_font_size_override("font_size", 22)
	line.add_theme_color_override("font_color", Color(INK, 0.5) if faded else INK)
	%ClueList.add_child(line)

func _on_find_clue_pressed() -> void:
	var clues: Array = SaveManager.data["clues"]
	if clues.size() >= STORY_1_CLUES.size():
		return
	clues.append(STORY_1_CLUES[clues.size()])
	show_clues()
	var newest := %ClueList.get_child(%ClueList.get_child_count() - 1) as Label
	newest.add_theme_color_override("font_color", BLOOD)
	newest.modulate.a = 0.0
	create_tween().tween_property(newest, "modulate:a", 1.0, 0.6)
