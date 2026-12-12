extends Control
## Example clue minigame: press E five times to find the clue, Esc to give up.
## Copy this as a starting point. The only requirement is the "finished" signal.

signal finished(won: bool)

var clue: Dictionary = {}   # filled in by the game
var presses := 0
var label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.8)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	label = Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 28)
	add_child(label)
	_update()


func _update() -> void:
	label.text = "Searching for: %s\n\nPress E (%d/5)\nEsc to give up" % [clue.get("name", "a clue"), presses]


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_E:
		presses += 1
		_update()
		if presses >= 5:
			finished.emit(true)
	elif event.physical_keycode == KEY_ESCAPE:
		finished.emit(false)
	get_viewport().set_input_as_handled()
