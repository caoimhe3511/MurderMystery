@tool
extends Sprite2D
## Pixel-art body for an NPC. Put this under an NPC and it picks the right
## character from its name. Two frames = a little "breathing" idle.

const SHEET := preload("res://characters/characters.png")
const NAMES := ["Barman", "Baker", "Innkeeper", "Doctor", "Widow Maggie", "Barber",
		"Blacksmith", "Lumberer", "Leatherworker", "Butcher", "Landlord", "School Master"]

## Leave empty to use the NPC's name automatically.
@export var who: String = "":
	set(v):
		who = v
		_apply()

var _t := 0.0


func _ready() -> void:
	texture = SHEET
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hframes = 2
	vframes = NAMES.size()
	scale = Vector2(3, 3)
	offset = Vector2(0, -8)   # moves the body up so the feet sit on the NPC's spot
	_apply()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	if _t > 0.6:
		_t = 0.0
		frame = frame ^ 1   # swap between frame 0 and 1 of this row


func _apply() -> void:
	if not is_node_ready():
		return
	var n := who if who != "" else _guess_name()
	var i := _index_of(n)
	visible = i >= 0
	if i >= 0:
		frame = i * 2


func _guess_name() -> String:
	var p := get_parent()
	if p == null:
		return ""
	for prop in ["npc_name", "display_name", "character_name", "title"]:
		var v: Variant = p.get(prop)
		if v is String and v != "":
			return v
	return String(p.name)


func _norm(s: String) -> String:
	return s.to_lower().replace(" ", "").replace("_", "")


func _index_of(n: String) -> int:
	var key := _norm(n)
	if key == "":
		return -1
	for i in NAMES.size():
		var nm := _norm(NAMES[i])
		if key == nm or key.contains(nm) or nm.contains(key):
			return i
	return -1
