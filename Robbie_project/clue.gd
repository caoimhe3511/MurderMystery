extends Node2D
## A clue in a room. Interiors spawn these from the current story (see Game.clues_for()).
## - Decoy items lie on the floor: walk up and press E to pick them up.
## - The real weapon is hidden in a searchable "spot" (cold store, tip jar...): press E to search it.
## Each clue plays its minigame first (see Game.play_minigame / minigames/README.md).
## Picked-up clues go into the inventory (I to open it).

const LightUtil := preload("res://light_util.gd")
const RANGE := 60.0

var item: Dictionary = {}   
var searchable := false        
var tex: Texture2D = null       

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var area := Area2D.new()
	var shape := CircleShape2D.new()
	shape.radius = RANGE
	var col := CollisionShape2D.new()
	col.shape = shape
	area.add_child(col)
	add_child(area)
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)

	# A faint glint so clues can be spotted in the dark.
	var glint := PointLight2D.new()
	glint.texture = LightUtil.radial_texture()
	glint.texture_scale = 0.5
	glint.energy = 0.6
	glint.color = Color(1.0, 0.9, 0.6)
	add_child(glint)

	if is_searched() and not searchable:
		queue_free()


func _on_body_entered(body: Node) -> void:
	if body is CharacterBody2D:
		Game.set_nearby(self)


func _on_body_exited(body: Node) -> void:
	if body is CharacterBody2D:
		Game.clear_nearby(self)


func is_searched() -> bool:
	return Game.has_clue(item.id)


func get_prompt() -> String:
	if searchable:
		if is_searched():
			return "%s (already searched)" % item.spot
		return "[E] Search the %s" % item.spot.to_lower()
	return "[E] Pick up %s" % item.name


func interact(_player_pos: Vector2) -> void:
	if searchable and is_searched():
		Game.start_dialogue("Detective", PackedStringArray(["Nothing else in the %s." % item.spot.to_lower()]))
		return
	Game.play_minigame(item, _on_found)


func _on_found() -> void:
	Game.add_clue(item)
	var lines := PackedStringArray()
	if searchable:
		lines.append("You search the %s..." % item.spot.to_lower())
	lines.append("Found: %s. %s" % [item.name, item.desc])
	Game.start_dialogue("Clue found", lines)
	if searchable:
		queue_redraw()
	else:
		Game.clear_nearby(self)
		queue_free()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if tex == null:
		var path := ""
		if searchable:
			path = "res://weapons/spots/%s.png" % item.spot.to_lower().replace(" ", "_")
		else:
			path = "res://weapons/%s.png" % item.id
		if ResourceLoader.exists(path):
			tex = load(path)

	if searchable:
		var tint := Color.WHITE if not is_searched() else Color(0.5, 0.5, 0.5)
		if tex:
			var s := tex.get_size() * 3.0
			draw_texture_rect(tex, Rect2(-s / 2.0, s), false, tint)
			draw_string(font, Vector2(-80, -s.y / 2.0 - 6), item.spot, HORIZONTAL_ALIGNMENT_CENTER, 160, 12, Color("c8b89c"))
		else:
			draw_rect(Rect2(-18, -14, 36, 28), Color("5a4632"))
	else:
		if tex:
			draw_texture_rect(tex, Rect2(-24, -24, 48, 48), false)
		else:
			draw_circle(Vector2.ZERO, 8.0, Color("c8a050"))
