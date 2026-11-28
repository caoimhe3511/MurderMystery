extends RefCounted
## Generates the light textures in code so the project needs no image assets.

static var _radial: Texture2D
static var _cone: Texture2D


## Soft round glow (lamps, fires, the light around the player).
static func radial_texture() -> Texture2D:
	if _radial == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 256
		t.height = 256
		_radial = t
	return _radial


## Torch cone pointing right (+X) from the centre of the texture.
static func cone_texture() -> Texture2D:
	if _cone == null:
		var size := 256
		var c := 128.0
		var half := deg_to_rad(28.0)
		var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
		for y in size:
			for x in size:
				var d := Vector2(x - c, y - c)
				var dist := d.length()
				var a := 0.0
				if dist < c and d.x >= 0.0:
					var ang := absf(d.angle())
					var edge := clampf((half - ang) / (half * 0.35), 0.0, 1.0)
					var fall := pow(1.0 - dist / c, 0.8)
					a = edge * fall
				img.set_pixel(x, y, Color(1, 1, 1, a))
		_cone = ImageTexture.create_from_image(img)
	return _cone
