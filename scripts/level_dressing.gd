class_name LevelDressing
extends RefCounted

## Art-direction layer for the Torii Path, matched to the art.png reference:
## muted slate grade, pale brush-kanji backdrops, drifting ash, pixel torii and lanterns.

const SLATE_GRADE := Color(0.84, 0.86, 0.95)
const KANJI_TINT := Color(0.74, 0.74, 0.9, 0.16)
const VERMILION := Color(0.78, 0.26, 0.2)
const BRASS := Color(0.86, 0.68, 0.36)

## (x, glyph) — path, shadow, bamboo, blade.
const KANJI_BACKDROPS := [
	[260.0, "道"],
	[1400.0, "影"],
	[1980.0, "竹"],
	[2480.0, "刃"],
]


static func brush_font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Yu Mincho", "MS Mincho", "Noto Serif CJK JP", "Noto Sans CJK JP", "Yu Gothic", "MS Gothic"])
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.font_weight = 700
	return f


const SKY_TOP := Color(0.17, 0.18, 0.23)
const SKY_BOTTOM := Color(0.42, 0.44, 0.53)
const LEVEL_LEFT := -600.0
const LEVEL_WIDTH := 4200.0


static func build(arena: Node2D, ground_y: float, torii_x: float) -> void:
	_retire_old_backdrop(arena)
	arena.add_child(_make_parallax())
	_add_ground(arena, ground_y)

	var grade := CanvasModulate.new()
	grade.name = "SlateGrade"
	grade.color = SLATE_GRADE
	arena.add_child(grade)

	var layer := Node2D.new()
	layer.name = "Dressing"
	layer.z_index = -1
	arena.add_child(layer)
	arena.move_child(layer, 1)

	var font := brush_font()
	for entry in KANJI_BACKDROPS:
		var k := Label.new()
		k.text = entry[1]
		k.add_theme_font_override("font", font)
		k.add_theme_font_size_override("font_size", 260)
		k.add_theme_color_override("font_color", KANJI_TINT)
		k.position = Vector2(float(entry[0]) - 130.0, ground_y - 420.0)
		k.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(k)

	_add_torii(layer, torii_x, ground_y)
	for x in [900.0, 1340.0, 1560.0, 2300.0, 2620.0]:
		_add_lantern(layer, x, ground_y)

	_add_ink_filter(arena)

	var cam := arena.get_node_or_null("Camera2D")
	if cam:
		cam.add_child(_make_ash())


static func _add_torii(parent: Node2D, x: float, ground_y: float) -> void:
	var post_tex: Texture2D = load("res://assets/sprites/arena/torii_post.png")
	var beam_tex: Texture2D = load("res://assets/sprites/arena/torii_beam.png")
	var torii := Node2D.new()
	torii.name = "Torii"
	torii.position = Vector2(x, ground_y)
	parent.add_child(torii)
	for dx in [-70.0, 70.0]:
		var post := Sprite2D.new()
		post.texture = post_tex
		post.scale = Vector2(2, 2)
		post.offset = Vector2(0, -post_tex.get_height() / 2.0)
		post.position = Vector2(dx, 0)
		post.modulate = VERMILION.lightened(0.15)
		torii.add_child(post)
	var beam := Sprite2D.new()
	beam.texture = beam_tex
	beam.scale = Vector2(2, 2)
	beam.position = Vector2(0, -post_tex.get_height() * 2.0 - 4.0)
	beam.modulate = VERMILION.lightened(0.15)
	torii.add_child(beam)


static func _add_lantern(parent: Node2D, x: float, ground_y: float) -> void:
	var tex: Texture2D = load("res://assets/sprites/arena/lantern.png")
	var s := Sprite2D.new()
	s.texture = tex
	s.scale = Vector2(2, 2)
	s.position = Vector2(x, ground_y - tex.get_height())
	parent.add_child(s)
	var glow := PointLight2D.new()
	glow.texture = _radial_texture()
	glow.color = BRASS
	glow.energy = 0.9
	glow.texture_scale = 2.2
	glow.position = s.position + Vector2(0, -6)
	parent.add_child(glow)


static func _radial_texture() -> Texture2D:
	var g := GradientTexture2D.new()
	g.width = 128
	g.height = 128
	g.fill = GradientTexture2D.FILL_RADIAL
	g.fill_from = Vector2(0.5, 0.5)
	g.fill_to = Vector2(0.5, 0.0)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	g.gradient = grad
	return g


static func _make_ash() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "Ash"
	p.amount = 70
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(1200, 20)
	p.position = Vector2(0, -620)
	p.direction = Vector2(-0.3, 1)
	p.spread = 15.0
	p.gravity = Vector2(0, 18)
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 70.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.color = Color(0.85, 0.82, 0.9, 0.55)
	p.z_index = 5
	return p


## The Ashen Blade left on the ground after an execution.
static func make_blade_pickup(pos: Vector2) -> Node2D:
	var root := Node2D.new()
	root.name = "AshenBladePickup"
	root.global_position = pos
	var blade := ColorRect.new()
	blade.color = Color(0.82, 0.84, 0.9)
	blade.size = Vector2(56, 4)
	blade.position = Vector2(-28, -2)
	root.add_child(blade)
	var hilt := ColorRect.new()
	hilt.color = VERMILION
	hilt.size = Vector2(14, 6)
	hilt.position = Vector2(-42, -3)
	root.add_child(hilt)
	var label := Label.new()
	label.text = "Ashen Blade"
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", BRASS)
	label.position = Vector2(-36, -30)
	root.add_child(label)
	return root


## The old backdrop was a single 1280px picture plus props placed only near the start,
## so the level ended visually around x≈1050. Hide it; the parallax below spans the level.
static func _retire_old_backdrop(arena: Node2D) -> void:
	var par := arena.get_node_or_null("Parallax")
	if par:
		for c in par.get_children():
			if c.name != "Dim":
				c.visible = false
	for n in ["GroundTiles", "RockFace"]:
		var node := arena.get_node_or_null(n)
		if node:
			node.visible = false


static func _make_parallax() -> ParallaxBackground:
	var bg := ParallaxBackground.new()
	bg.name = "SlateParallax"
	bg.layer = -50
	# Layers are placed in screen space, independent of the gameplay camera zoom.
	bg.scroll_ignore_camera_zoom = true

	# Sky: fixed gradient that always fills the screen.
	var sky_layer := ParallaxLayer.new()
	sky_layer.motion_scale = Vector2.ZERO
	var sky := TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.width = 4
	gt.height = 256
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var grad := Gradient.new()
	grad.set_color(0, SKY_TOP)
	grad.set_color(1, SKY_BOTTOM)
	gt.gradient = grad
	sky.texture = gt
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	sky.position = Vector2(-200, -200)
	sky.size = Vector2(2600, 1600)
	sky_layer.add_child(sky)
	bg.add_child(sky_layer)

	bg.add_child(_tiled_layer("res://assets/sprites/arena/mountain.png", 0.15, 3.0, 430.0, Color(0.36, 0.38, 0.48), 0))
	bg.add_child(_tiled_layer("res://assets/sprites/arena/mist.png", 0.25, 3.0, 450.0, Color(0.7, 0.72, 0.82, 0.35), 0))
	bg.add_child(_tiled_layer("res://assets/sprites/arena/bamboo.png", 0.5, 2.5, 470.0, Color(0.3, 0.31, 0.36), 70))
	bg.add_child(_tiled_layer("res://assets/sprites/arena/pine.png", 0.7, 3.0, 478.0, Color(0.38, 0.39, 0.44), 140))
	return bg


## A horizontally repeating strip. gap adds transparent spacing between tiles.
static func _tiled_layer(path: String, motion: float, scale: float, y: float, tint: Color, gap: int) -> ParallaxLayer:
	var tex: Texture2D = load(path)
	var tile_w := tex.get_width() + gap
	var layer := ParallaxLayer.new()
	layer.motion_scale = Vector2(motion, motion * 0.3)
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.centered = false
	spr.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	spr.region_enabled = true
	spr.region_rect = Rect2(0, 0, tile_w * 40, tex.get_height())
	if gap > 0:
		# Pad the texture so the repeat leaves space between tiles.
		var img := tex.get_image()
		var padded := Image.create(tile_w, tex.get_height(), false, Image.FORMAT_RGBA8)
		padded.blit_rect(img, Rect2i(0, 0, tex.get_width(), tex.get_height()), Vector2i.ZERO)
		spr.texture = ImageTexture.create_from_image(padded)
	spr.scale = Vector2(scale, scale)
	spr.position = Vector2(LEVEL_LEFT * motion - 400.0, y - tex.get_height() * scale)
	spr.modulate = tint
	layer.add_child(spr)
	return layer


static func _add_ground(arena: Node2D, ground_y: float) -> void:
	var tex: Texture2D = load("res://assets/sprites/arena/ground.png")
	var ground := Sprite2D.new()
	ground.name = "GroundStrip"
	ground.texture = tex
	ground.centered = false
	ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	ground.region_enabled = true
	ground.region_rect = Rect2(0, 0, LEVEL_WIDTH / 2.0, tex.get_height())
	ground.scale = Vector2(2, 2)
	ground.position = Vector2(LEVEL_LEFT, ground_y - 8.0)
	ground.z_index = -1
	arena.add_child(ground)
	var fill := ColorRect.new()
	fill.color = Color(0.1, 0.1, 0.13)
	fill.position = Vector2(LEVEL_LEFT, ground_y - 8.0 + tex.get_height() * 2.0 - 2.0)
	fill.size = Vector2(LEVEL_WIDTH, 900)
	fill.z_index = -1
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.add_child(fill)


## Screen-space ink filter between the world and the HUD.
static func _add_ink_filter(arena: Node2D) -> void:
	var layer := CanvasLayer.new()
	layer.name = "InkFilter"
	layer.layer = 1
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/ink_screen.gdshader")
	rect.material = mat
	layer.add_child(rect)
	arena.add_child(layer)
	var hud := arena.get_node_or_null("HUD")
	if hud is CanvasLayer:
		hud.layer = 3
