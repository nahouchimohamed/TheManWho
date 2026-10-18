extends LevelArt

## Torii Path, "anime" art set: a moonlit night in deep navy and indigo, painted in flat
## cel-shaded shapes with clean outlines. Moonlight rims every shape from the upper
## left; stone lanterns, the farmhouse window and the shrine give warm light; the torii
## stays vermilion. Layered parallax (sky, mountains, misty forests), drifting mist,
## fireflies and falling petals.
##
## Everything is painted once at build time into InkCanvas nodes (static draw lists),
## so the per-frame cost is only a few transform / modulate updates. Layout comes from
## the gameplay positions in `layout`, exactly as in torii_path_ink.gd.

# --- Palette (one place to retune the whole look) --------------------------------------
const OUTLINE := Color(0.025, 0.03, 0.075)
const SKY_TOP := Color(0.025, 0.035, 0.1)
const SKY_MID := Color(0.07, 0.1, 0.24)
const SKY_HAZE := Color(0.2, 0.27, 0.46)
const MOON := Color(0.93, 0.95, 1.0)
const MOON_GLOW := Color(0.55, 0.68, 1.0)
const MOONLIT := Color(0.62, 0.72, 0.95)  # rim highlight colour
const MIST := Color(0.5, 0.6, 0.86)
const MOUNT_FAR := Color(0.16, 0.21, 0.4)
const MOUNT_MID := Color(0.11, 0.15, 0.31)
const TREES_FAR := Color(0.09, 0.13, 0.26)
const TREES_NEAR := Color(0.055, 0.08, 0.17)
const BAMBOO := Color(0.07, 0.13, 0.19)
const WOOD := Color(0.22, 0.2, 0.27)
const STONE := Color(0.36, 0.4, 0.53)
const ROOF := Color(0.12, 0.13, 0.22)
const GROUND_TOP := Color(0.25, 0.29, 0.41)
const GROUND_LOW := Color(0.15, 0.18, 0.28)
const GRASS := Color(0.06, 0.11, 0.16)
const SILHOUETTE := Color(0.015, 0.02, 0.055)
const VERMILION := Color(0.86, 0.2, 0.14)
const VERMILION_LIT := Color(1.0, 0.42, 0.3)
const LAMP := Color(1.0, 0.76, 0.42)
const BRASS := Color(0.55, 0.46, 0.33)
const PETAL := Color(0.96, 0.78, 0.86)
const FIREFLY := Color(1.0, 0.86, 0.45)
const LIGHT_OFF := Vector2(3.0, 3.0)  # base colour is shifted by this: rim on the upper left

const SCREEN_SHADER := "res://assets/shaders/anime_screen.gdshader"

const SCREEN_CX := 581.0  # camera centre in parallax (zoom-independent) space
const HORIZON := 470.0  # screen-space ground line used by parallax layers
const LEVEL_LEFT := -600.0
const LEVEL_RIGHT := 3600.0

var _rng := RandomNumberGenerator.new()
var _ground_y := 366.0
var _layout: Dictionary
var _camera: Camera2D
var _fore: Node2D
var _glows: Array[Sprite2D] = []
var _glow_base: Array[float] = []
var _drifters: Array[Node2D] = []
var _stars: Array[Node2D] = []
var _clock := 0.0
static var _glow_tex: Texture2D
static var _petal_tex: Texture2D


func build(arena: Node2D, layout: Dictionary) -> void:
	super.build(arena, layout)
	_layout = layout
	_ground_y = layout["ground_y"]
	_rng.seed = 7041
	_camera = arena.get_node_or_null("Camera2D")
	arena.add_child(_make_parallax())
	var back := InkCanvas.new()
	back.name = "AnimeBack"
	back.z_index = -2
	arena.add_child(back)
	_paint_world_back(back)
	var ground := InkCanvas.new()
	ground.name = "AnimeGround"
	ground.z_index = -1
	arena.add_child(ground)
	_paint_ground(ground)
	var lights := Node2D.new()
	lights.name = "AnimeLights"
	lights.z_index = -1
	arena.add_child(lights)
	_place_lights(lights)
	_fore = InkCanvas.new()
	_fore.name = "AnimeFore"
	_fore.z_index = 10
	arena.add_child(_fore)
	_paint_foreground(_fore)
	_add_screen_grade(arena)
	if _camera:
		_camera.add_child(_fireflies(Vector2(0, 60), Vector2(1150, 260), 46))
		_camera.add_child(_petals(Vector2(0, -620), Vector2(1300, 20), 26, 1.0))


func _process(delta: float) -> void:
	_clock += delta
	# Foreground slides a little faster than the world, for depth.
	if _fore and _camera:
		_fore.position.x = -(_camera.get_screen_center_position().x - SCREEN_CX) * 0.22
	for i in _glows.size():
		var f := 0.88 + 0.08 * sin(_clock * 6.1 + i * 1.7) + 0.04 * sin(_clock * 13.3 + i * 2.9)
		_glows[i].modulate.a = _glow_base[i] * f
	for i in _drifters.size():
		_drifters[i].position.x = sin(_clock * (0.05 + i * 0.023) + i * 1.3) * 70.0
	for i in _stars.size():
		_stars[i].modulate.a = 0.65 + 0.35 * sin(_clock * (0.9 + i * 0.6) + i * 2.0)


## World x the camera sees at the screen centre when a layer of `motion` shows `layer_x` there.
func _world_x(layer_x: float, motion: float) -> float:
	return (layer_x - SCREEN_CX) / motion + SCREEN_CX - 70.0


func _zone(world_x: float) -> String:
	var grove: Array = _layout.get("grove_shades", [1840.0])
	if world_x < 1150.0:
		return "road"
	if world_x < float(grove[0]) - 160.0:
		return "village"
	if world_x < float(_layout.get("boss_x", 2460.0)) - 120.0:
		return "grove"
	return "shrine"


# --- Cel painting helpers ----------------------------------------------------------

## Flat cel shape: outline, then the moonlit colour, then the base colour shifted by
## `off` and clipped to the shape, which leaves a crisp rim of light on the lit side.
func _cel(c: InkCanvas, pts: PackedVector2Array, base: Color, lit: Color, off: Vector2 = LIGHT_OFF, ink: Color = OUTLINE, w: float = 2.4) -> void:
	if pts.size() < 3:
		return
	if w > 0.0:
		var closed := pts.duplicate()
		closed.append(pts[0])
		c.line(closed, ink, w)
	c.poly(pts, lit)
	var moved := PackedVector2Array()
	for p in pts:
		moved.append(p + off)
	for part in Geometry2D.intersect_polygons(pts, moved):
		c.poly(part, base)


static func glow_texture() -> Texture2D:
	if _glow_tex == null:
		var gt := GradientTexture2D.new()
		gt.width = 128
		gt.height = 128
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
		gt.gradient = g
		_glow_tex = gt
	return _glow_tex


static func petal_texture() -> Texture2D:
	if _petal_tex == null:
		var img := Image.create(12, 8, false, Image.FORMAT_RGBA8)
		for y in 8:
			for x in 12:
				var u := (x + 0.5 - 6.0) / 6.0
				var v := (y + 0.5 - 4.0) / 4.0
				var d := u * u + v * v * (1.0 + 0.6 * u)
				var a := clampf((1.0 - d) * 3.0, 0.0, 1.0)
				var shade := 1.0 - 0.18 * maxf(v, 0.0)
				img.set_pixel(x, y, Color(shade, shade, shade, a))
		_petal_tex = ImageTexture.create_from_image(img)
	return _petal_tex


static func additive() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


## Soft additive light at `pos`. Flickering lights are animated in _process.
func _glow(parent: Node, pos: Vector2, radius: float, col: Color, alpha: float, flicker: bool = true) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = glow_texture()
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	s.material = additive()
	s.position = pos
	s.scale = Vector2.ONE * (radius * 2.0 / 128.0)
	s.modulate = Color(col, alpha)
	parent.add_child(s)
	if flicker:
		_glows.append(s)
		_glow_base.append(alpha)
	return s


func _fireflies(at: Vector2, extents: Vector2, amount: int) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "Fireflies"
	p.texture = glow_texture()
	p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	p.material = additive()
	p.amount = amount
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.position = at
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = extents
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.gravity = Vector2(0, -3)
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 22.0
	p.angular_velocity_min = 0.0
	p.tangential_accel_min = -8.0
	p.tangential_accel_max = 8.0
	p.scale_amount_min = 0.07
	p.scale_amount_max = 0.16
	p.color = FIREFLY
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.8, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	p.z_index = 6
	return p


func _petals(at: Vector2, extents: Vector2, amount: int, size: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "Petals"
	p.texture = petal_texture()
	p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	p.amount = amount
	p.lifetime = 10.0
	p.preprocess = 10.0
	p.position = at
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = extents
	p.direction = Vector2(-0.6, 1)
	p.spread = 25.0
	p.gravity = Vector2(-6, 16)
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 70.0
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -120.0
	p.angular_velocity_max = 120.0
	p.tangential_accel_min = -12.0
	p.tangential_accel_max = 12.0
	p.scale_amount_min = 0.6 * size
	p.scale_amount_max = 1.3 * size
	p.color = PETAL
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.1, 0.85, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	p.z_index = 6
	return p


func _add_screen_grade(arena: Node2D) -> void:
	var layer := CanvasLayer.new()
	layer.name = "AnimeGrade"
	layer.layer = 1
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load(SCREEN_SHADER)
	rect.material = mat
	layer.add_child(rect)
	arena.add_child(layer)
	var hud := arena.get_node_or_null("HUD")
	if hud is CanvasLayer:
		hud.layer = 3


# --- Parallax -----------------------------------------------------------------------

func _make_parallax() -> ParallaxBackground:
	var bg := ParallaxBackground.new()
	bg.name = "AnimeParallax"
	bg.layer = -50
	bg.scroll_ignore_camera_zoom = true

	var sky_layer := ParallaxLayer.new()
	sky_layer.motion_scale = Vector2.ZERO
	sky_layer.add_child(_gradient_rect(Rect2(-300, -400, 1900, 1500), [SKY_TOP, SKY_TOP, SKY_MID, SKY_HAZE, SKY_HAZE], [0.0, 0.22, 0.42, 0.62, 1.0]))
	for k in 2:
		var stars := InkCanvas.new()
		_paint_stars(stars, Rect2(-200, -300, 1700, 760), 90)
		sky_layer.add_child(stars)
		_stars.append(stars)
	var moon_at := Vector2(330, 120)
	_glow(sky_layer, moon_at, 300.0, MOON_GLOW, 0.32, false)
	_glow(sky_layer, moon_at, 120.0, MOON_GLOW, 0.4, false)
	var moon := InkCanvas.new()
	_paint_moon(moon, moon_at, 48.0)
	sky_layer.add_child(moon)
	var clouds := InkCanvas.new()
	_cloud(clouds, Vector2(150, 190), 420.0, 16.0)
	_cloud(clouds, Vector2(800, 80), 520.0, 14.0)
	_cloud(clouds, Vector2(1220, 230), 380.0, 13.0)
	sky_layer.add_child(clouds)
	_drifters.append(clouds)
	bg.add_child(sky_layer)

	bg.add_child(_layer(0.06, func (c: InkCanvas, x0: float, x1: float):
		_paint_mountains(c, x0, x1, 300.0, 150.0, MOUNT_FAR, MOUNT_FAR.lerp(MOONLIT, 0.3), MOUNT_FAR.lerp(SKY_HAZE, 0.3))))
	bg.add_child(_mist_layer(0.09, 330.0, 0.4))
	bg.add_child(_layer(0.12, func (c: InkCanvas, x0: float, x1: float):
		_paint_mountains(c, x0, x1, 360.0, 110.0, MOUNT_MID, MOUNT_MID.lerp(MOONLIT, 0.22), MOUNT_MID.darkened(0.2))))
	bg.add_child(_mist_layer(0.15, 400.0, 0.5))
	bg.add_child(_layer(0.32, func (c: InkCanvas, x0: float, x1: float): _paint_trees(c, x0, x1, 0.32, TREES_FAR, 0.55)))
	bg.add_child(_mist_layer(0.35, 440.0, 0.42))
	bg.add_child(_layer(0.6, func (c: InkCanvas, x0: float, x1: float): _paint_trees(c, x0, x1, 0.6, TREES_NEAR, 0.85)))
	bg.add_child(_mist_layer(0.62, 470.0, 0.26))
	return bg


func _layer(motion: float, painter: Callable) -> ParallaxLayer:
	var layer := ParallaxLayer.new()
	layer.motion_scale = Vector2(motion, motion * 0.3)
	var c := InkCanvas.new()
	var x0 := (LEVEL_LEFT - SCREEN_CX) * motion + SCREEN_CX - 700.0
	var x1 := (LEVEL_RIGHT - SCREEN_CX) * motion + SCREEN_CX + 900.0
	painter.call(c, x0, x1)
	layer.add_child(c)
	return layer


func _mist_layer(motion: float, y: float, alpha: float) -> ParallaxLayer:
	var layer := ParallaxLayer.new()
	layer.motion_scale = Vector2(motion, motion * 0.3)
	var x0 := (LEVEL_LEFT - SCREEN_CX) * motion + SCREEN_CX - 900.0
	var x1 := (LEVEL_RIGHT - SCREEN_CX) * motion + SCREEN_CX + 1100.0
	var holder := Node2D.new()
	var clear := Color(MIST, 0.0)
	var mid := Color(MIST, alpha)
	holder.add_child(_gradient_rect(Rect2(x0, y - 110.0, x1 - x0, 300.0), [clear, mid, mid, Color(MIST, alpha * 0.5)], [0.0, 0.45, 0.7, 1.0]))
	layer.add_child(holder)
	_drifters.append(holder)
	return layer


func _gradient_rect(r: Rect2, cols: Array, offs: Array) -> TextureRect:
	var gt := GradientTexture2D.new()
	gt.width = 4
	gt.height = 256
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	g.colors = PackedColorArray(cols)
	gt.gradient = g
	var t := TextureRect.new()
	t.texture = gt
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.position = r.position
	t.size = r.size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _paint_stars(c: InkCanvas, r: Rect2, n: int) -> void:
	for i in n:
		var p := Vector2(_rng.randf_range(r.position.x, r.end.x), r.position.y + pow(_rng.randf(), 1.6) * r.size.y)
		var big := _rng.randf() < 0.08
		var a := _rng.randf_range(0.35, 0.9) * (1.0 - (p.y - r.position.y) / r.size.y * 0.7)
		c.disc(p, _rng.randf_range(0.7, 1.4) * (2.0 if big else 1.0), Color(0.85, 0.9, 1.0, a))
		if big:
			c.line(PackedVector2Array([p + Vector2(-5, 0), p + Vector2(5, 0)]), Color(0.85, 0.9, 1.0, a * 0.6), 1.0)
			c.line(PackedVector2Array([p + Vector2(0, -5), p + Vector2(0, 5)]), Color(0.85, 0.9, 1.0, a * 0.6), 1.0)


func _paint_moon(c: InkCanvas, at: Vector2, r: float) -> void:
	c.disc(at, r + 3.0, Color(MOON, 0.3))
	# Thin cool crescent of shade on the lower right, then the lit face.
	c.disc(at, r, Color(0.78, 0.83, 0.96))
	c.disc(at - Vector2(r, r) * 0.05, r * 0.95, MOON)
	# Flat cel "maria": faint blue-grey patches.
	var mare := Color(0.88, 0.9, 0.98)
	c.disc(at + Vector2(r * 0.22, r * 0.1), r * 0.26, mare)
	c.disc(at + Vector2(r * 0.38, -r * 0.18), r * 0.13, mare)
	c.disc(at + Vector2(-r * 0.28, r * 0.36), r * 0.15, mare)
	c.disc(at + Vector2(-r * 0.05, -r * 0.4), r * 0.1, mare)
	c.disc(at + Vector2(-r * 0.42, -r * 0.05), r * 0.08, mare)


## Cloud bank: a bumpy top made of arcs (tallest in the middle) over a flat, tapered
## base, with a moonlit rim along the top. Reads as a cel-painted night cloud.
func _cloud(c: InkCanvas, at: Vector2, w: float, h: float) -> void:
	var base := Color(0.11, 0.15, 0.32, 0.9)
	var lit := Color(0.42, 0.52, 0.8, 0.92)
	var pts := PackedVector2Array()
	var x := -w * 0.5
	while x < w * 0.5 - 4.0:
		var bw := minf(_rng.randf_range(0.6, 1.4) * h * 1.6, w * 0.5 - x)
		var u := (x + bw * 0.5) / w + 0.5
		var env := pow(sin(clampf(u, 0.0, 1.0) * PI), 0.8)
		var bh := h * env * _rng.randf_range(0.7, 1.15)
		for k in 7:
			var a := PI * k / 6.0
			pts.append(at + Vector2(x + bw * 0.5 - cos(a) * bw * 0.5, -env * h * 0.5 - sin(a) * bh))
		x += bw
	var n := pts.size()
	pts.append(at + Vector2(w * 0.5, 0))
	for k in 9:
		var u := 1.0 - k / 8.0
		pts.append(at + Vector2((u - 0.5) * w * 0.92, h * 0.28 + sin(u * 9.0) * 2.0))
	pts.append(at + Vector2(-w * 0.5, 0))
	if n > 2:
		_cel(c, pts, base, lit, Vector2(2, 4), Color(0, 0, 0, 0), 0.0)
		# A darker streak through the body for depth.
		c.poly(PackedVector2Array([at + Vector2(-w * 0.32, h * 0.12), at + Vector2(w * 0.3, h * 0.05), at + Vector2(w * 0.36, h * 0.16), at + Vector2(-w * 0.3, h * 0.22)]), Color(0.06, 0.09, 0.22, 0.6))


func _paint_mountains(c: InkCanvas, x0: float, x1: float, base_y: float, height: float, col: Color, lit: Color, ink: Color) -> void:
	var pts := PackedVector2Array()
	var ph := _rng.randf() * 10.0
	var x := x0
	while x <= x1:
		var h := 0.5 + 0.3 * sin(x * 0.004 + ph) + 0.15 * sin(x * 0.011 + ph * 2.0) + 0.05 * sin(x * 0.05)
		pts.append(Vector2(x, base_y - h * height))
		x += 14.0
	pts.append(Vector2(x1, 900))
	pts.append(Vector2(x0, 900))
	c.poly(pts, lit)
	# Base colour shifted right/down: the moon catches every left-facing slope.
	var moved := PackedVector2Array()
	for p in pts:
		moved.append(p + Vector2(6, 3))
	for part in Geometry2D.intersect_polygons(pts, moved):
		c.poly(part, col)
	# A few darker shadow facets running down the slopes, for a painted cel feel.
	var i := 6
	while i < pts.size() - 8:
		var top := pts[i]
		if pts[i + 1].y > top.y and pts[i - 1].y > top.y:  # a peak
			var drop := _rng.randf_range(0.35, 0.6) * height
			c.poly(PackedVector2Array([top + Vector2(2, 2), pts[i + 4] + Vector2(0, 2), top + Vector2(drop * 0.55, drop), top + Vector2(drop * 0.2, drop * 0.8)]), col.darkened(0.12))
		i += 1
	c.line(pts.slice(0, pts.size() - 2), ink, 2.0)


func _paint_trees(c: InkCanvas, x0: float, x1: float, motion: float, col: Color, scale: float) -> void:
	var lit := col.lerp(MOONLIT, 0.28)
	var x := x0
	while x < x1:
		var zone := _zone(_world_x(x, motion))
		var base := HORIZON + 30.0 * (1.0 - motion)
		match zone:
			"grove":
				_bamboo(c, Vector2(x, base + 200), (440.0 + _rng.randf() * 200.0) * scale, 7.0 * scale, col, lit)
				x += _rng.randf_range(28.0, 60.0) * scale
			"shrine":
				_cedar(c, Vector2(x, base + 200), (380.0 + _rng.randf() * 120.0) * scale, col, lit)
				x += _rng.randf_range(110.0, 180.0) * scale
			"village":
				if _rng.randf() < 0.5:
					_pine(c, Vector2(x, base + 200), (260.0 + _rng.randf() * 80.0) * scale, col, lit)
				x += _rng.randf_range(170.0, 260.0) * scale
			_:
				_pine(c, Vector2(x, base + 200), (240.0 + _rng.randf() * 140.0) * scale, col, lit)
				x += _rng.randf_range(140.0, 240.0) * scale


# --- Plants ---------------------------------------------------------------------

func _bamboo(c: InkCanvas, foot: Vector2, h: float, w: float, col: Color, lit: Color) -> void:
	var lean := _rng.randf_range(-0.06, 0.06)
	var top := foot + Vector2(h * lean, -h)
	var path := PackedVector2Array()
	for i in 9:
		var u := i / 8.0
		path.append(foot.lerp(top, u) + Vector2(sin(u * PI) * h * 0.02 * signf(lean), 0))
	c.stroke(path, w, w * 0.6, col)
	# Moonlit stripe down the left side of the stalk.
	var lit_path := PackedVector2Array()
	for p in path:
		lit_path.append(p + Vector2(-w * 0.28, 0))
	c.line(lit_path.slice(0, 7), lit, maxf(1.0, w * 0.22))
	# Nodes: short darker rings.
	var seg := _rng.randf_range(38.0, 58.0) * (w / 7.0)
	var y := seg
	while y < h - 10.0:
		var p := foot.lerp(top, y / h)
		c.line(PackedVector2Array([p + Vector2(-w * 0.6, 0), p + Vector2(w * 0.6, -1)]), col.darkened(0.35), 1.4)
		y += seg
	# Leaf sprays near the top: narrow drooping blades, a few catching the moon.
	for k in _rng.randi_range(2, 4):
		var at := foot.lerp(top, _rng.randf_range(0.55, 0.95))
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		for l in _rng.randi_range(3, 5):
			var len := _rng.randf_range(20.0, 34.0) * (w / 7.0)
			var a := deg_to_rad(_rng.randf_range(10.0, 50.0))
			var d := Vector2(side * cos(a), sin(a))
			var tip := at + d * len + Vector2(0, l * 3.0)
			c.stroke(PackedVector2Array([at, at.lerp(tip, 0.5) + Vector2(0, -2), tip]), 1.0, 0.2 + w * 0.5, lit if (side < 0.0 and l == 0) else col)


func _pine(c: InkCanvas, foot: Vector2, h: float, col: Color, lit: Color) -> void:
	var lean := _rng.randf_range(-0.25, 0.25)
	var trunk := PackedVector2Array()
	for i in 7:
		var u := i / 6.0
		trunk.append(foot + Vector2(h * lean * u * u + sin(u * 5.0) * h * 0.03, -h * u))
	c.stroke(trunk, h * 0.07, h * 0.02, col)
	# Flat cloud-like foliage pads, the classic Japanese pine shape.
	for k in _rng.randi_range(3, 5):
		var u := _rng.randf_range(0.45, 1.0)
		var at := trunk[int(u * 6.0)]
		var side := -1.0 if k % 2 == 0 else 1.0
		var reach := h * _rng.randf_range(0.15, 0.35)
		var branch_end := at + Vector2(side * reach, -h * 0.05)
		c.stroke(PackedVector2Array([at, at.lerp(branch_end, 0.5) + Vector2(0, -h * 0.03), branch_end]), h * 0.025, h * 0.01, col)
		_pad(c, branch_end, h * _rng.randf_range(0.14, 0.22), h * 0.06, col, lit)
	_pad(c, trunk[6], h * 0.16, h * 0.06, col, lit)


func _pad(c: InkCanvas, centre: Vector2, rx: float, ry: float, col: Color, lit: Color, ink_w: float = 0.0) -> void:
	var pts := PackedVector2Array()
	var n := 18
	for i in n:
		var a := TAU * i / n
		var bump := 1.0 + 0.18 * sin(a * 5.0 + _rng.randf() * 0.5)
		var y := sin(a) * ry * bump
		if y > 0.0:
			y *= 0.45  # flat underside
		pts.append(centre + Vector2(cos(a) * rx * bump, y))
	var off := Vector2(clampf(rx * 0.06, 2.0, 6.0), clampf(ry * 0.25, 2.0, 6.0))
	_cel(c, pts, col, lit, off, OUTLINE, ink_w)


func _cedar(c: InkCanvas, foot: Vector2, h: float, col: Color, lit: Color) -> void:
	c.stroke(PackedVector2Array([foot, foot + Vector2(0, -h * 0.5), foot + Vector2(0, -h)]), h * 0.06, h * 0.015, col)
	for k in 6:
		var y := -h * (0.3 + k * 0.12)
		var w := h * (0.2 - k * 0.025)
		var at := foot + Vector2(0, y)
		_cel(c, PackedVector2Array([at + Vector2(-w, h * 0.06), at + Vector2(0, -h * 0.1), at + Vector2(w, h * 0.06),
			at + Vector2(w * 0.4, h * 0.04), at + Vector2(-w * 0.4, h * 0.05)]), col, lit, Vector2(4, 3), OUTLINE, 0.0)


# --- World ----------------------------------------------------------------------

func _paint_world_back(c: InkCanvas) -> void:
	var g := _ground_y
	# Grove: close bamboo right behind the fighters.
	var grove: Array = _layout.get("grove_shades", [1840.0, 2180.0])
	var gx := float(grove[0]) - 220.0
	while gx < float(_layout.get("boss_x", 2460.0)) - 60.0:
		_bamboo(c, Vector2(gx, g + 6), _rng.randf_range(520.0, 700.0), 11.0, BAMBOO, BAMBOO.lerp(MOONLIT, 0.45))
		gx += _rng.randf_range(60.0, 140.0)
	# Road: a few dark pines and a broken wooden fence.
	for x in [180.0, 760.0, 1080.0]:
		_pine(c, Vector2(x, g + 4), _rng.randf_range(300.0, 360.0), Color(0.05, 0.08, 0.15), Color(0.2, 0.28, 0.46))
	_fence(c, 300.0, 560.0, g)
	_fence(c, 1580.0, 1720.0, g)
	# Village: the farmhouse the villager is fleeing.
	_house(c, float(_layout.get("villager_x", 1420.0)) - 150.0, g)
	# Lanterns.
	for x in _lantern_xs():
		_lantern(c, x, g)
	# Shrine and torii at the end.
	var tx := float(_layout.get("torii_x", 2720.0))
	_shrine(c, tx + 230.0, g)
	_torii(c, tx, g)


func _lantern_xs() -> Array:
	return [900.0, 1340.0, 1560.0, 2300.0, 2620.0]


## Warm light pools for the lanterns, farmhouse window and shrine (animated flicker).
func _place_lights(parent: Node2D) -> void:
	var g := _ground_y
	for x in _lantern_xs():
		_glow(parent, Vector2(x, g - 79), 120.0, LAMP, 0.32)
		_glow(parent, Vector2(x, g - 79), 34.0, LAMP, 0.55)
		_glow(parent, Vector2(x, g - 4), 70.0, LAMP, 0.12, false)
	var hx := float(_layout.get("villager_x", 1420.0)) - 150.0
	_glow(parent, Vector2(hx + 205, g - 81), 150.0, LAMP, 0.22)
	var tx := float(_layout.get("torii_x", 2720.0))
	_glow(parent, Vector2(tx + 230.0, g - 90), 170.0, LAMP, 0.2)
	_glow(parent, Vector2(tx, g - 150), 220.0, VERMILION, 0.08, false)


func _fence(c: InkCanvas, x0: float, x1: float, g: float) -> void:
	var col := WOOD
	var lit := WOOD.lerp(MOONLIT, 0.4)
	var x := x0
	while x <= x1:
		var tilt := _rng.randf_range(-6.0, 6.0)
		var h := _rng.randf_range(50.0, 66.0)
		_cel(c, PackedVector2Array([Vector2(x - 4, g), Vector2(x + 4, g), Vector2(x + 4 + tilt, g - h), Vector2(x - 4 + tilt, g - h + 3)]), col, lit, Vector2(2, 2))
		x += 46.0
	for y in [g - 44.0, g - 22.0]:
		_cel(c, PackedVector2Array([Vector2(x0 - 8, y - 3), Vector2(x1 + 8, y - 5), Vector2(x1 + 8, y + 1), Vector2(x0 - 8, y + 3)]), col.lightened(0.05), lit, Vector2(0, 2), OUTLINE, 2.0)


func _house(c: InkCanvas, x: float, g: float) -> void:
	var w := 300.0
	var wall := Color(0.27, 0.29, 0.4)
	var wall_lit := wall.lerp(MOONLIT, 0.35)
	_cel(c, PackedVector2Array([Vector2(x, g), Vector2(x + w, g), Vector2(x + w, g - 130), Vector2(x, g - 130)]), wall, wall_lit, Vector2(6, 0))
	# Shadow under the eaves.
	c.poly(PackedVector2Array([Vector2(x, g - 130), Vector2(x + w, g - 130), Vector2(x + w, g - 108), Vector2(x, g - 100)]), Color(0.08, 0.09, 0.17, 0.6))
	for k in 7:
		var px := x + 6 + k * (w - 12) / 6.0
		c.line(PackedVector2Array([Vector2(px, g), Vector2(px, g - 130)]), Color(0.1, 0.09, 0.14), 4.0)
	c.line(PackedVector2Array([Vector2(x, g - 34), Vector2(x + w, g - 34)]), Color(0.1, 0.09, 0.14), 4.0)
	# Glowing shoji window with lattice.
	var sx := x + 160.0
	c.inked(PackedVector2Array([Vector2(sx, g - 110), Vector2(sx + 90, g - 110), Vector2(sx + 90, g - 52), Vector2(sx, g - 52)]), Color(1.0, 0.82, 0.52), OUTLINE, 3.0)
	c.poly(PackedVector2Array([Vector2(sx, g - 110), Vector2(sx + 90, g - 110), Vector2(sx + 90, g - 100), Vector2(sx, g - 100)]), Color(0.95, 0.62, 0.35))
	for k in range(1, 4):
		c.line(PackedVector2Array([Vector2(sx + k * 22.5, g - 110), Vector2(sx + k * 22.5, g - 52)]), Color(0.3, 0.18, 0.12), 1.8)
	c.line(PackedVector2Array([Vector2(sx, g - 81), Vector2(sx + 90, g - 81)]), Color(0.3, 0.18, 0.12), 1.8)
	# Open door, dark inside with a sliver of warm light.
	c.inked(PackedVector2Array([Vector2(x + 50, g - 34), Vector2(x + 110, g - 34), Vector2(x + 110, g - 118), Vector2(x + 50, g - 118)]), Color(0.03, 0.035, 0.08))
	c.poly(PackedVector2Array([Vector2(x + 100, g - 36), Vector2(x + 108, g - 36), Vector2(x + 108, g - 116), Vector2(x + 100, g - 116)]), Color(0.75, 0.5, 0.28, 0.7))
	# Heavy thatched roof with a ragged hem.
	var roof := PackedVector2Array([Vector2(x - 60, g - 120), Vector2(x + 40, g - 250), Vector2(x + w - 40, g - 250), Vector2(x + w + 60, g - 120)])
	var hem := x + w + 60
	while hem > x - 60:
		roof.append(Vector2(hem, g - 120 + _rng.randf_range(-2.0, 8.0)))
		hem -= 18.0
	_cel(c, roof, ROOF, ROOF.lerp(MOONLIT, 0.4), Vector2(9, 5), OUTLINE, 3.0)
	for k in 14:
		var tx := x - 40 + k * (w + 80) / 14.0
		c.line(PackedVector2Array([Vector2(tx + 30, g - 236), Vector2(tx, g - 126)]), ROOF.darkened(0.3), 1.2)
	_cel(c, PackedVector2Array([Vector2(x + 30, g - 262), Vector2(x + w - 30, g - 262), Vector2(x + w - 40, g - 248), Vector2(x + 40, g - 248)]), ROOF.darkened(0.25), ROOF.lerp(MOONLIT, 0.5), Vector2(0, 3))


func _lantern(c: InkCanvas, x: float, g: float) -> void:
	var stone := STONE
	var lit := STONE.lerp(MOONLIT, 0.5)
	var off := Vector2(3, 2)
	_cel(c, PackedVector2Array([Vector2(x - 20, g), Vector2(x + 20, g), Vector2(x + 16, g - 12), Vector2(x - 16, g - 12)]), stone, lit, off)
	_cel(c, PackedVector2Array([Vector2(x - 6, g - 12), Vector2(x + 6, g - 12), Vector2(x + 5, g - 58), Vector2(x - 5, g - 58)]), stone.darkened(0.12), lit, off)
	_cel(c, PackedVector2Array([Vector2(x - 17, g - 58), Vector2(x + 17, g - 58), Vector2(x + 15, g - 66), Vector2(x - 15, g - 66)]), stone, lit, off)
	_cel(c, PackedVector2Array([Vector2(x - 12, g - 66), Vector2(x + 12, g - 66), Vector2(x + 12, g - 92), Vector2(x - 12, g - 92)]), stone.darkened(0.18), lit, off)
	c.poly(PackedVector2Array([Vector2(x - 7, g - 70), Vector2(x + 7, g - 70), Vector2(x + 7, g - 88), Vector2(x - 7, g - 88)]), LAMP)
	c.poly(PackedVector2Array([Vector2(x - 4, g - 73), Vector2(x + 4, g - 73), Vector2(x + 4, g - 85), Vector2(x - 4, g - 85)]), Color(1.0, 0.95, 0.8))
	_cel(c, PackedVector2Array([Vector2(x - 26, g - 90), Vector2(x - 6, g - 108), Vector2(x + 6, g - 108), Vector2(x + 26, g - 90), Vector2(x + 30, g - 94), Vector2(x - 30, g - 94)]), stone.darkened(0.08), lit, Vector2(3, 3))
	_cel(c, PackedVector2Array([Vector2(x - 4, g - 108), Vector2(x + 4, g - 108), Vector2(x, g - 118)]), stone, lit, Vector2(2, 1))
	# Warm light catching the cap's underside and the post.
	c.line(PackedVector2Array([Vector2(x - 24, g - 91), Vector2(x + 24, g - 91)]), Color(LAMP, 0.6), 1.6)


func _torii(c: InkCanvas, x: float, g: float) -> void:
	var red := VERMILION
	var lit := VERMILION_LIT
	var shade := VERMILION.darkened(0.3)
	var half := 78.0
	for side in [-1.0, 1.0]:
		var px: float = x + side * half
		_cel(c, PackedVector2Array([Vector2(px - 9, g), Vector2(px + 9, g), Vector2(px + 7, g - 200), Vector2(px - 7, g - 200)]), red, lit, Vector2(4, 0), OUTLINE, 3.0)
		# Shadow side of the post.
		c.poly(PackedVector2Array([Vector2(px + 3, g), Vector2(px + 9, g), Vector2(px + 7, g - 200), Vector2(px + 2, g - 200)]), shade)
		_cel(c, PackedVector2Array([Vector2(px - 12, g), Vector2(px + 12, g), Vector2(px + 12, g - 16), Vector2(px - 12, g - 16)]), Color(0.06, 0.06, 0.1), Color(0.3, 0.34, 0.5), Vector2(3, 2))
	# Nuki (tie beam) and gakuzuka.
	_cel(c, PackedVector2Array([Vector2(x - half - 22, g - 160), Vector2(x + half + 22, g - 160), Vector2(x + half + 22, g - 148), Vector2(x - half - 22, g - 148)]), red, lit, Vector2(0, 3), OUTLINE, 3.0)
	_cel(c, PackedVector2Array([Vector2(x - 5, g - 160), Vector2(x + 5, g - 160), Vector2(x + 5, g - 196), Vector2(x - 5, g - 196)]), red, lit, Vector2(3, 0), OUTLINE, 2.4)
	# Plaque.
	c.inked(PackedVector2Array([Vector2(x - 9, g - 192), Vector2(x + 9, g - 192), Vector2(x + 9, g - 166), Vector2(x - 9, g - 166)]), Color(0.08, 0.08, 0.13), OUTLINE, 2.0)
	c.line(PackedVector2Array([Vector2(x, g - 188), Vector2(x, g - 170)]), BRASS, 2.0)
	# Kasagi: upswept top beam, black-capped.
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	for i in 13:
		var u := i / 12.0
		var xx := lerpf(x - half - 46, x + half + 46, u)
		var lift := pow(absf(u - 0.5) * 2.0, 3.0) * 16.0
		top.append(Vector2(xx, g - 214 - lift))
		bot.append(Vector2(xx, g - 198 - lift * 0.7))
	bot.reverse()
	_cel(c, top + bot, red, lit, Vector2(0, 4), OUTLINE, 3.0)
	var cap := top.duplicate()
	for i in range(12, -1, -1):
		cap.append(top[i] + Vector2(0, 6))
	c.poly(cap, Color(0.05, 0.05, 0.09))
	var cap_lit := PackedVector2Array()
	for i in 13:
		cap_lit.append(top[i] + Vector2(0, 1))
	c.line(cap_lit, Color(0.35, 0.4, 0.6), 1.5)


func _shrine(c: InkCanvas, x: float, g: float) -> void:
	var wood := Color(0.24, 0.2, 0.26)
	var wood_lit := wood.lerp(MOONLIT, 0.35)
	_cel(c, PackedVector2Array([Vector2(x - 150, g), Vector2(x + 150, g), Vector2(x + 150, g - 26), Vector2(x - 150, g - 26)]), STONE.darkened(0.1), STONE.lerp(MOONLIT, 0.4), Vector2(0, 4))
	_cel(c, PackedVector2Array([Vector2(x - 120, g - 26), Vector2(x + 120, g - 26), Vector2(x + 120, g - 150), Vector2(x - 120, g - 150)]), wood, wood_lit, Vector2(6, 0))
	for k in 5:
		var px := x - 120 + k * 60.0
		c.line(PackedVector2Array([Vector2(px, g - 26), Vector2(px, g - 150)]), VERMILION.darkened(0.25), 6.0)
	# Warm interior glow through the doorway.
	c.inked(PackedVector2Array([Vector2(x - 50, g - 40), Vector2(x + 50, g - 40), Vector2(x + 50, g - 130), Vector2(x - 50, g - 130)]), Color(0.55, 0.32, 0.18))
	c.poly(PackedVector2Array([Vector2(x - 34, g - 40), Vector2(x + 34, g - 40), Vector2(x + 26, g - 110), Vector2(x - 26, g - 110)]), Color(0.95, 0.66, 0.36))
	# Rope and paper streamers over the doorway.
	c.line(PackedVector2Array([Vector2(x - 60, g - 136), Vector2(x, g - 126), Vector2(x + 60, g - 136)]), Color(0.82, 0.74, 0.55), 5.0)
	for k in 3:
		var sx := x - 36 + k * 36.0
		c.line(PackedVector2Array([Vector2(sx, g - 130), Vector2(sx + 4, g - 120), Vector2(sx - 2, g - 110), Vector2(sx + 3, g - 100)]), Color(0.95, 0.96, 1.0), 3.0)
	# Sweeping roof.
	var roof := PackedVector2Array()
	for i in 13:
		var u := i / 12.0
		var xx := lerpf(x - 210, x + 210, u)
		roof.append(Vector2(xx, g - 150 - pow(absf(u - 0.5) * 2.0, 2.4) * 24.0))
	var ridge := PackedVector2Array([Vector2(x + 110, g - 250), Vector2(x - 110, g - 250)])
	_cel(c, roof + ridge, ROOF, ROOF.lerp(MOONLIT, 0.45), Vector2(10, 6), OUTLINE, 3.0)
	_cel(c, PackedVector2Array([Vector2(x - 130, g - 262), Vector2(x + 130, g - 262), Vector2(x + 120, g - 248), Vector2(x - 120, g - 248)]), ROOF.darkened(0.3), ROOF.lerp(MOONLIT, 0.5), Vector2(0, 3))
	for k in 2:
		var cx := x - 70 + k * 140.0
		c.line(PackedVector2Array([Vector2(cx - 12, g - 276), Vector2(cx, g - 262), Vector2(cx + 12, g - 276)]), BRASS, 3.0)


func _paint_ground(c: InkCanvas) -> void:
	var g := _ground_y
	var x0 := LEVEL_LEFT
	var x1 := LEVEL_RIGHT
	# Below the path: an old dry-stone retaining wall (ishigaki), fading into shadow.
	c.poly(PackedVector2Array([Vector2(x0, g + 22), Vector2(x1, g + 22), Vector2(x1, g + 1200), Vector2(x0, g + 1200)]), Color(0.05, 0.065, 0.13))
	var row_y := g + 26.0
	var row := 0
	while row_y < g + 230.0:
		var rh := _rng.randf_range(20.0, 30.0)
		var depth := (row_y - g) / 230.0
		var base := Color(0.12, 0.145, 0.24).lerp(Color(0.05, 0.065, 0.13), depth)
		var lit := base.lerp(MOONLIT, 0.2 * (1.0 - depth))
		var bx := x0 - (row % 2) * 24.0
		while bx < x1:
			var bw := _rng.randf_range(34.0, 70.0)
			var j := 3.0
			var tone := _rng.randf_range(-0.025, 0.025)
			_cel(c, PackedVector2Array([
				Vector2(bx + j, row_y + _rng.randf_range(0, j)), Vector2(bx + bw * 0.5, row_y - _rng.randf_range(0, j)),
				Vector2(bx + bw - j, row_y + _rng.randf_range(0, j)), Vector2(bx + bw - _rng.randf_range(0, j), row_y + rh - j),
				Vector2(bx + bw * 0.5, row_y + rh - _rng.randf_range(0, j)), Vector2(bx + _rng.randf_range(0, j), row_y + rh - j),
			]), base.lightened(tone), lit.lightened(tone), Vector2(2.5, 2.5), OUTLINE, 2.2)
			bx += bw + 2.0
		row_y += rh + 2.0
		row += 1
	# Fade the wall into shadow toward the bottom of the screen.
	for k in 5:
		var y0 := g + 60.0 + k * 36.0
		c.poly(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y0 + 36.0), Vector2(x0, y0 + 36.0)]), Color(0.01, 0.015, 0.05, 0.12 + k * 0.1))
	# Packed-earth path: a lighter band with a wobbly outlined top edge.
	var top := PackedVector2Array()
	var x := x0
	while x <= x1:
		top.append(Vector2(x, g - 2.0 + sin(x * 0.05) * 1.2 + _rng.randf_range(-0.8, 0.8)))
		x += 12.0
	var band := top.duplicate()
	band.append(Vector2(x1, g + 26))
	band.append(Vector2(x0, g + 26))
	c.poly(band, GROUND_TOP)
	c.poly(PackedVector2Array([Vector2(x0, g + 12), Vector2(x1, g + 12), Vector2(x1, g + 26), Vector2(x0, g + 26)]), GROUND_LOW)
	c.line(top, OUTLINE, 3.0)
	# Moonlit lip just under the outline.
	var lip := PackedVector2Array()
	for p in top:
		lip.append(p + Vector2(0, 2.5))
	c.line(lip, GROUND_TOP.lerp(MOONLIT, 0.55), 1.6)
	c.line(PackedVector2Array([Vector2(x0, g + 25), Vector2(x1, g + 25)]), OUTLINE, 2.5)
	# Stones, ruts, grass and small night flowers along the path edge.
	x = x0
	while x < x1:
		var r := _rng.randf()
		if r < 0.25:
			var w := _rng.randf_range(10.0, 26.0)
			var y := g + _rng.randf_range(6.0, 18.0)
			_cel(c, PackedVector2Array([Vector2(x, y + 3), Vector2(x + w * 0.2, y - 3), Vector2(x + w * 0.8, y - 4), Vector2(x + w, y + 2), Vector2(x + w * 0.5, y + 4)]),
				Color(0.33, 0.37, 0.5), Color(0.55, 0.62, 0.8), Vector2(2, 2), OUTLINE, 1.6)
		elif r < 0.5:
			var y := g + _rng.randf_range(4.0, 20.0)
			c.line(PackedVector2Array([Vector2(x, y), Vector2(x + _rng.randf_range(20.0, 60.0), y + _rng.randf_range(-1.0, 1.0))]), Color(0.1, 0.12, 0.2, 0.7), 1.2)
		if _rng.randf() < 0.55:
			_tuft(c, Vector2(x, g + 1), _rng.randf_range(8.0, 18.0), GRASS)
			if _rng.randf() < 0.18:
				var fp := Vector2(x + _rng.randf_range(-4.0, 4.0), g - _rng.randf_range(8.0, 14.0))
				c.disc(fp, 2.2, Color(0.75, 0.82, 1.0))
				c.disc(fp, 0.9, Color(1.0, 0.9, 0.6))
		x += _rng.randf_range(18.0, 46.0)


func _tuft(c: InkCanvas, at: Vector2, h: float, col: Color) -> void:
	var lit := col.lerp(MOONLIT, 0.35)
	for k in _rng.randi_range(3, 6):
		var a := deg_to_rad(_rng.randf_range(-40.0, 40.0))
		var tip := at + Vector2(sin(a) * h, -cos(a) * h)
		var mid := at.lerp(tip, 0.5) + Vector2(sin(a) * h * 0.15, 0)
		c.stroke(PackedVector2Array([at + Vector2(k * 1.5 - 3, 0), mid, tip]), 2.4, 0.2, lit if a < -0.35 else col)


func _paint_foreground(c: InkCanvas) -> void:
	# Dark grass mounds and stalks at the bottom of the screen, in front of everything.
	var g := _ground_y
	var x := LEVEL_LEFT
	var col := SILHOUETTE
	var rim := Color(0.14, 0.2, 0.36)
	while x < LEVEL_RIGHT * 1.25:
		var w := _rng.randf_range(90.0, 200.0)
		var y := g + _rng.randf_range(182.0, 196.0)
		var pts := PackedVector2Array()
		for i in 11:
			var u := i / 10.0
			pts.append(Vector2(x + u * w, y - sin(u * PI) * _rng.randf_range(14.0, 24.0)))
		var ridge := pts.duplicate()
		pts.append(Vector2(x + w, g + 600))
		pts.append(Vector2(x, g + 600))
		c.poly(pts, col)
		c.line(ridge.slice(0, 6), rim, 1.5)
		for k in 7:
			_tuft(c, Vector2(x + _rng.randf() * w, y - 10.0), _rng.randf_range(16.0, 32.0), col)
		if _rng.randf() < 0.12:
			_bamboo(c, Vector2(x + w * 0.5, g + 400), 900.0, 18.0, col, rim)
		x += w + _rng.randf_range(160.0, 520.0)


func make_pickup(id: String, pos: Vector2) -> Node2D:
	if id != "ashen_blade":
		return super.make_pickup(id, pos)
	var root := Node2D.new()
	root.name = "AshenBladePickup"
	root.global_position = pos
	var glow := Sprite2D.new()
	glow.texture = glow_texture()
	glow.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	glow.material = additive()
	glow.scale = Vector2.ONE * 0.9
	glow.modulate = Color(MOON_GLOW, 0.35)
	root.add_child(glow)
	var c := InkCanvas.new()
	c.rotation = deg_to_rad(-8.0)
	_cel(c, PackedVector2Array([Vector2(-20, -1.5), Vector2(36, -2.5), Vector2(44, 0), Vector2(36, 1.5), Vector2(-20, 1.5)]), Color(0.72, 0.78, 0.9), Color(0.97, 0.98, 1.0), Vector2(0, 1.5), OUTLINE, 2.0)
	_cel(c, PackedVector2Array([Vector2(-24, -5), Vector2(-20, -5), Vector2(-20, 5), Vector2(-24, 5)]), BRASS, BRASS.lightened(0.3), Vector2(1, 1), OUTLINE, 2.0)
	_cel(c, PackedVector2Array([Vector2(-44, -2.2), Vector2(-24, -2.2), Vector2(-24, 2.2), Vector2(-44, 2.2)]), VERMILION, VERMILION_LIT, Vector2(0, 1.5), OUTLINE, 2.0)
	root.add_child(c)
	var label := Label.new()
	label.text = "Ashen Blade"
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.93, 0.95, 1.0))
	label.add_theme_color_override("font_outline_color", OUTLINE)
	label.add_theme_constant_override("outline_size", 4)
	label.position = Vector2(-36, -34)
	root.add_child(label)
	return root
