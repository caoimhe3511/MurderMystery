@tool
extends StaticBody2D
## A standing NPC. Walk up to them and press E to talk.
## Add one to any scene: drag npc.tscn into the room, then set character, colour and lines in the Inspector.
## The current story (stories.gd) decides what story characters say; "lines" is only used
## for characters the story doesn't mention.
## In lines, {victim} is replaced with the victim's name (e.g. "the {victim}" -> "the blacksmith").
## If this character is the victim, they don't appear.

@export var character := "Villager":
	set(v):
		character = v
		queue_redraw()

@export var color := Color("6a5a8a"):
	set(v):
		color = v
		queue_redraw()

@export var lines: PackedStringArray = PackedStringArray(["Hello, detective."])

const RADIUS := 16.0
const TALK_RANGE := 80.0

var facing := Vector2.DOWN


func _ready() -> void:
	queue_redraw()
	if Engine.is_editor_hint():
		return
	if Game.victim == character:
		queue_free()
		return

	var shape := CircleShape2D.new()
	shape.radius = RADIUS
	var col := CollisionShape2D.new()
	col.shape = shape
	add_child(col)

	var talk_shape := CircleShape2D.new()
	talk_shape.radius = TALK_RANGE
	var talk_col := CollisionShape2D.new()
	talk_col.shape = talk_shape
	var area := Area2D.new()
	area.add_child(talk_col)
	add_child(area)
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node) -> void:
	if body is CharacterBody2D:
		Game.set_nearby(self)


func _on_body_exited(body: Node) -> void:
	if body is CharacterBody2D:
		Game.clear_nearby(self)


func get_prompt() -> String:
	return "[E] Talk to %s" % character


func interact(player_pos: Vector2) -> void:
	facing = (player_pos - global_position).normalized()
	queue_redraw()
	Game.talk_to(character, lines)


func _draw() -> void:
	draw_circle(Vector2(0, 6), RADIUS * 0.9, Color(0, 0, 0, 0.35))        # shadow
	draw_circle(Vector2.ZERO, RADIUS, color)                               # body
	draw_arc(Vector2.ZERO, RADIUS, 0, TAU, 32, color.darkened(0.5), 2.0)
	draw_circle(Vector2.ZERO, 9.0, Color("d8b48a"))                        # head
	draw_circle(facing * (RADIUS - 3.0), 3.5, color.darkened(0.4))        # facing
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(-100, -RADIUS - 8), character, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, Color("e8dcc8"))
