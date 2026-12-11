class_name UIStyle
extends RefCounted

const GOLD := Color("c9a227")
const PARCHMENT := Color("e8dcc0")
const BUTTON_FONT := preload("res://menu/fonts/IMFellEnglish-Regular.ttf")

static func make_box(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(4)
	box.content_margin_left = 24
	box.content_margin_right = 24
	box.content_margin_top = 10
	box.content_margin_bottom = 10
	return box

static func style_button(b: Button) -> void:
	b.custom_minimum_size = Vector2(250, 50)
	b.add_theme_stylebox_override("normal", make_box(Color(0.1, 0.07, 0.08, 0.85), Color(GOLD, 0.4)))
	b.add_theme_stylebox_override("hover", make_box(Color("420423ff"), GOLD))
	b.add_theme_stylebox_override("pressed", make_box(Color("420423ff"), GOLD))
	b.add_theme_stylebox_override("disabled", make_box(Color(0.05, 0.05, 0.05, 0.6), Color(0.3, 0.3, 0.3)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_override("font", BUTTON_FONT)
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", PARCHMENT)
	b.add_theme_color_override("font_hover_color", Color("ffd86b"))
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.4, 0.4, 0.4))
	b.mouse_entered.connect(func(): grow(b, 1.06))
	b.mouse_exited.connect(func(): grow(b, 1.0))

static func grow(b: Button, amount: float) -> void:
	b.pivot_offset = b.size / 2
	var t := b.create_tween()
	t.tween_property(b, "scale", Vector2(amount, amount), 0.12)
