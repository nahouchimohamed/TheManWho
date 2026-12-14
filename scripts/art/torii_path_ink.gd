extends LevelArt

## Torii Path, ink-wash art: grey painted depth layers (mountains, misty pines,
## bamboo), an inked ground path, stone lanterns, a farmhouse, the bamboo grove,
## a vermilion torii and a shrine. Everything is drawn in code from brush strokes,
## laid out from the gameplay positions in `layout`, so moving an encounter in
## arena.gd moves its dressing with it.

const INK := Color(0.04, 0.04, 0.045)
const SKY_TOP := Color(0.3, 0.31, 0.33)
const SKY_HAZE := Color(0.66, 0.66, 0.66)
const VERMILION := Color(0.78, 0.2, 0.14)
const LAMP := Color(1.0, 0.78, 0.45)
const SCREEN_CX := 581.0  # camera centre in parallax (zoom-independent) space
const HORIZON := 470.0  # screen-space ground line used by parallax layers
const LEVEL_LEFT := -600.0
const LEVEL_RIGHT := 3600.0

var _rng := RandomNumberGenerator.new()
var _ground_y := 366.0
var _layout: Dictionary
var _camera: Camera2D
var _fore: Node2D


func build(arena: Node2D, layout: Dictionary) -> void:
	super.build(arena, layout)
	_layout = layout
	_ground_y = layout["ground_y"]
	_rng.seed = 7041
	_camera = arena.get_node_or_null("Camera2D")
	arena.add_child(_make_parallax())
	var back := InkCanvas.new()
	back.name = "InkBack"
	back.z_index = -2
	arena.add_child(back)
	_paint_world_back(back)
	var ground := InkCanvas.new()
	ground.name = "InkGround"
	ground.z_index = -1
	arena.add_child(ground)
	_paint_ground(ground)
	_fore = InkCanvas.new()
	_fore.name = "InkFore"
	_fore.z_index = 10
	arena.add_child(_fore)
	_paint_foreground(_fore)
	LevelDressing._add_ink_filter(arena)
	if _camera:
		var ash := LevelDressing._make_ash()
		ash.color = Color(0.9, 0.9, 0.9, 0.5)
		ash.amount = 45
		_camera.add_child(ash)


func _process(_delta: float) -> void:
	# Foreground slides a little faster than the world, for depth.
	if _fore and _camera:
		_fore.position.x = -(_camera.get_screen_center_position().x - SCREEN_CX) * 0.22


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


# --- Parallax -----------------------------------------------------------------------

func _make_parallax() -> ParallaxBackground:
	var bg := ParallaxBackground.new()
	bg.name = "InkParallax"
	bg.layer = -50
	bg.scroll_ignore_camera_zoom = true

	var sky_layer := ParallaxLayer.new()
	sky_layer.motion_scale = Vector2.ZERO
	sky_layer.add_child(_gradient_rect(Rect2(-300, -400, 1900, 1500), [SKY_TOP, SKY_TOP, SKY_HAZE, SKY_HAZE], [0.0, 0.3, 0.62, 1.0]))
	var moon := InkCanvas.new()
	moon.disc(Vector2(930, 120), 46, Color(0.86, 0.86, 0.84, 0.9))
	moon.disc(Vector2(930, 120), 62, Color(0.86, 0.86, 0.84, 0.12))
	sky_layer.add_child(moon)
	bg.add_child(sky_layer)

	bg.add_child(_layer(0.06, func (c: InkCanvas, x0: float, x1: float): _paint_mountains(c, x0, x1, 300.0, 150.0, Color(0.56, 0.56, 0.57))))
	bg.add_child(_layer(0.12, func (c: InkCanvas, x0: float, x1: float): _paint_mountains(c, x0, x1, 360.0, 110.0, Color(0.47, 0.47, 0.48))))
	bg.add_child(_mist_layer(0.15, 400.0, 0.55))
	bg.add_child(_layer(0.32, func (c: InkCanvas, x0: float, x1: float): _paint_trees(c, x0, x1, 0.32, Color(0.42, 0.42, 0.43), 0.55)))
	bg.add_child(_mist_layer(0.35, 440.0, 0.45))
	bg.add_child(_layer(0.6, func (c: InkCanvas, x0: float, x1: float): _paint_trees(c, x0, x1, 0.6, Color(0.27, 0.27, 0.28), 0.85)))
	bg.add_child(_mist_layer(0.62, 470.0, 0.25))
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
	var x0 := (LEVEL_LEFT - SCREEN_CX) * motion + SCREEN_CX - 700.0
	var x1 := (LEVEL_RIGHT - SCREEN_CX) * motion + SCREEN_CX + 900.0
	var haze := Color(SKY_HAZE, 0.0)
	var mid = Color(SKY_HAZE, alpha)
	layer.add_child(_gradient_rect(Rect2(x0, y - 110.0, x1 - x0, 300.0), [haze, mid, mid, Color(SKY_HAZE, alpha * 0.6)], [0.0, 0.4, 0.7, 1.0]))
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
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.position = r.position
	t.size = r.size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _paint_mountains(c: InkCanvas, x0: float, x1: float, base_y: float, height: float, col: Color) -> void:
	var pts = PackedVector2Array()
	var ph := _rng.randf() * 10.0
	var x := x0
	while x <= x1:
		var h = 0.5 + 0.3 * sin(x * 0.004 + ph) + 0.15 * sin(x * 0.011 + ph * 2.0) + 0.05 * sin(x * 0.05)
		pts.append(Vector2(x, base_y - h * height))
		x += 14.0
	pts.append(Vector2(x1, 900))
	pts.append(Vector2(x0, 900))
	c.poly(pts, col)
	# Dry-brush ridge line on top for a painted edge.
	var ridge = pts.slice(0, pts.size() - 2)
	c.line(ridge, col.darkened(0.12), 2.0)


func _paint_trees(c: InkCanvas, x0: float, x1: float, motion: float, col: Color, scale: float) -> void:
	var x := x0
	while x < x1:
		var zone := _zone(_world_x(x, motion))
		var base := HORIZON + 30.0 * (1.0 - motion)
		match zone:
			"grove":
				_bamboo(c, Vector2(x, base + 200), (440.0 + _rng.randf() * 200.0) * scale, 7.0 * scale, col)
				x += _rng.randf_range(28.0, 60.0) * scale
			"shrine":
				_cedar(c, Vector2(x, base + 200), (380.0 + _rng.randf() * 120.0) * scale, col)
				x += _rng.randf_range(110.0, 180.0) * scale
			"village":
				if _rng.randf() < 0.5:
					_pine(c, Vector2(x, base + 200), (260.0 + _rng.randf() * 80.0) * scale, col)
				x += _rng.randf_range(170.0, 260.0) * scale
			_:
				_pine(c, Vector2(x, base + 200), (240.0 + _rng.randf() * 140.0) * scale, col)
				x += _rng.randf_range(140.0, 240.0) * scale


# --- Plants ---------------------------------------------------------------------

func _bamboo(c: InkCanvas, foot: Vector2, h: float, w: float, col: Color) -> void:
	var lean = _rng.randf_range(-0.06, 0.06)
	var top = foot + Vector2(h * lean, -h)
	var path := PackedVector2Array()
	for i in 9:
		var u = i / 8.0
		path.append(foot.lerp(top, u) + Vector2(sin(u * PI) * h * 0.02 * signf(lean), 0))
	c.stroke(path, w, w * 0.6, col)
	# Nodes: short darker rings.
	var seg := _rng.randf_range(38.0, 58.0) * (w / 7.0)
	var y = seg
	while y < h - 10.0:
		var p = foot.lerp(top, y / h)
		c.line(PackedVector2Array([p + Vector2(-w * 0.6, 0), p + Vector2(w * 0.6, -1)]), col.darkened(0.25), 1.4)
		y += seg
	# Leaf sprays near the top: narrow drooping blades.
	for k in _rng.randi_range(2, 4):
		var at = foot.lerp(top, _rng.randf_range(0.55, 0.95))
		var side = -1.0 if _rng.randf() < 0.5 else 1.0
		for l in _rng.randi_range(3, 5):
			var len = _rng.randf_range(20.0, 34.0) * (w / 7.0)
			var a = deg_to_rad(_rng.randf_range(10.0, 50.0))
			var d = Vector2(side * cos(a), sin(a))
			var tip = at + d * len + Vector2(0, l * 3.0)
			c.stroke(PackedVector2Array([at, at.lerp(tip, 0.5) + Vector2(0, -2), tip]), 1.0, 0.2 + w * 0.5, col)


func _pine(c: InkCanvas, foot: Vector2, h: float, col: Color) -> void:
	var lean = _rng.randf_range(-0.25, 0.25)
	var trunk = PackedVector2Array()
	for i in 7:
		var u = i / 6.0
		trunk.append(foot + Vector2(h * lean * u * u + sin(u * 5.0) * h * 0.03, -h * u))
	c.stroke(trunk, h * 0.07, h * 0.02, col)
	# Flat cloud-like foliage pads, the classic Japanese pine shape.
	for k in _rng.randi_range(3, 5):
		var u = _rng.randf_range(0.45, 1.0)
		var at = trunk[int(u * 6.0)]
		var side = -1.0 if k % 2 == 0 else 1.0
		var reach = h * _rng.randf_range(0.15, 0.35)
		var branch_end = at + Vector2(side * reach, -h * 0.05)
		c.stroke(PackedVector2Array([at, at.lerp(branch_end, 0.5) + Vector2(0, -h * 0.03), branch_end]), h * 0.025, h * 0.01, col)
		_pad(c, branch_end, h * _rng.randf_range(0.14, 0.22), h * 0.06, col)
	_pad(c, trunk[6], h * 0.16, h * 0.06, col)


func _pad(c: InkCanvas, centre: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts = PackedVector2Array()
	var n := 18
	for i in n:
		var a = TAU * i / n
		var bump = 1.0 + 0.18 * sin(a * 5.0 + _rng.randf() * 0.5)
		var y = sin(a) * ry * bump
		if y > 0.0:
			y *= 0.45  # flat underside
		pts.append(centre + Vector2(cos(a) * rx * bump, y))
	c.poly(pts, col)


func _cedar(c: InkCanvas, foot: Vector2, h: float, col: Color) -> void:
	c.stroke(PackedVector2Array([foot, foot + Vector2(0, -h * 0.5), foot + Vector2(0, -h)]), h * 0.06, h * 0.015, col)
	for k in 6:
		var y = -h * (0.3 + k * 0.12)
		var w = h * (0.2 - k * 0.025)
		var at = foot + Vector2(0, y)
		c.poly(PackedVector2Array([at + Vector2(-w, h * 0.06), at + Vector2(0, -h * 0.1), at + Vector2(w, h * 0.06),
			at + Vector2(w * 0.4, h * 0.04), at + Vector2(-w * 0.4, h * 0.05)]), col)


# --- World ----------------------------------------------------------------------

func _paint_world_back(c: InkCanvas) -> void:
	var g := _ground_y
	# Grove: close bamboo right behind the fighters.
	var grove: Array = _layout.get("grove_shades", [1840.0, 2180.0])
	var gx := float(grove[0]) - 220.0
	while gx < float(_layout.get("boss_x", 2460.0)) - 60.0:
		_bamboo(c, Vector2(gx, g + 6), _rng.randf_range(520.0, 700.0), 11.0, Color(0.13, 0.13, 0.14))
		gx += _rng.randf_range(60.0, 140.0)
	# Road: a few dark pines and a broken wooden fence.
	for x in [180.0, 760.0, 1080.0]:
		_pine(c, Vector2(x, g + 4), _rng.randf_range(300.0, 360.0), Color(0.12, 0.12, 0.13))
	_fence(c, 300.0, 560.0, g)
	_fence(c, 1580.0, 1720.0, g)
	# Village: the farmhouse the villager is fleeing.
	_house(c, float(_layout.get("villager_x", 1420.0)) - 150.0, g)
	# Lanterns.
	for x in [900.0, 1340.0, 1560.0, 2300.0, 2620.0]:
		_lantern(c, x, g)
	# Shrine and torii at the end.
	var tx = float(_layout.get("torii_x", 2720.0))
	_shrine(c, tx + 230.0, g)
	_torii(c, tx, g)


func _fence(c: InkCanvas, x0: float, x1: float, g: float) -> void:
	var col := Color(0.3, 0.29, 0.28)
	var x := x0
	while x <= x1:
		var tilt = _rng.randf_range(-6.0, 6.0)
		var h = _rng.randf_range(50.0, 66.0)
		c.inked(PackedVector2Array([Vector2(x - 4, g), Vector2(x + 4, g), Vector2(x + 4 + tilt, g - h), Vector2(x - 4 + tilt, g - h + 3)]), col)
		x += 46.0
	for y in [g - 44.0, g - 22.0]:
		c.inked(PackedVector2Array([Vector2(x0 - 8, y - 3), Vector2(x1 + 8, y - 5), Vector2(x1 + 8, y + 1), Vector2(x0 - 8, y + 3)]), col.lightened(0.08), INK, 2.0)


func _house(c: InkCanvas, x: float, g: float) -> void:
	var w = 300.0
	var wall := Color(0.36, 0.35, 0.34)
	# Raised floor and posts.
	c.inked(PackedVector2Array([Vector2(x, g), Vector2(x + w, g), Vector2(x + w, g - 130), Vector2(x, g - 130)]), wall)
	for k in 7:
		var px = x + 6 + k * (w - 12) / 6.0
		c.line(PackedVector2Array([Vector2(px, g), Vector2(px, g - 130)]), INK, 3.0)
	c.line(PackedVector2Array([Vector2(x, g - 34), Vector2(x + w, g - 34)]), INK, 3.0)
	# Glowing shoji window with lattice.
	var sx = x + 160.0
	c.inked(PackedVector2Array([Vector2(sx, g - 110), Vector2(sx + 90, g - 110), Vector2(sx + 90, g - 52), Vector2(sx, g - 52)]), Color(0.86, 0.78, 0.6))
	for k in range(1, 4):
		c.line(PackedVector2Array([Vector2(sx + k * 22.5, g - 110), Vector2(sx + k * 22.5, g - 52)]), INK, 1.6)
	c.line(PackedVector2Array([Vector2(sx, g - 81), Vector2(sx + 90, g - 81)]), INK, 1.6)
	# Open door, dark inside.
	c.inked(PackedVector2Array([Vector2(x + 50, g - 34), Vector2(x + 110, g - 34), Vector2(x + 110, g - 118), Vector2(x + 50, g - 118)]), Color(0.07, 0.07, 0.07))
	# Heavy thatched roof with a ragged hem.
	var roof = PackedVector2Array([Vector2(x - 60, g - 120), Vector2(x + 40, g - 250), Vector2(x + w - 40, g - 250), Vector2(x + w + 60, g - 120)])
	var hem = x + w + 60
	while hem > x - 60:
		roof.append(Vector2(hem, g - 120 + _rng.randf_range(-2.0, 8.0)))
		hem -= 18.0
	c.inked(roof, Color(0.24, 0.23, 0.22), INK, 3.0)
	for k in 14:
		var tx = x - 40 + k * (w + 80) / 14.0
		c.line(PackedVector2Array([Vector2(tx + 30, g - 236), Vector2(tx, g - 126)]), Color(0.18, 0.18, 0.17), 1.2)
	c.inked(PackedVector2Array([Vector2(x + 30, g - 262), Vector2(x + w - 30, g - 262), Vector2(x + w - 40, g - 248), Vector2(x + 40, g - 248)]), Color(0.15, 0.15, 0.15))


func _lantern(c: InkCanvas, x: float, g: float) -> void:
	var stone := Color(0.5, 0.5, 0.49)
	c.inked(PackedVector2Array([Vector2(x - 20, g), Vector2(x + 20, g), Vector2(x + 16, g - 12), Vector2(x - 16, g - 12)]), stone)
	c.inked(PackedVector2Array([Vector2(x - 6, g - 12), Vector2(x + 6, g - 12), Vector2(x + 5, g - 58), Vector2(x - 5, g - 58)]), stone.darkened(0.1))
	c.inked(PackedVector2Array([Vector2(x - 17, g - 58), Vector2(x + 17, g - 58), Vector2(x + 15, g - 66), Vector2(x - 15, g - 66)]), stone)
	c.inked(PackedVector2Array([Vector2(x - 12, g - 66), Vector2(x + 12, g - 66), Vector2(x + 12, g - 92), Vector2(x - 12, g - 92)]), stone.darkened(0.15))
	c.poly(PackedVector2Array([Vector2(x - 7, g - 70), Vector2(x + 7, g - 70), Vector2(x + 7, g - 88), Vector2(x - 7, g - 88)]), LAMP)
	c.disc(Vector2(x, g - 79), 40, Color(LAMP, 0.08))
	c.disc(Vector2(x, g - 79), 20, Color(LAMP, 0.12))
	c.inked(PackedVector2Array([Vector2(x - 26, g - 90), Vector2(x - 6, g - 108), Vector2(x + 6, g - 108), Vector2(x + 26, g - 90), Vector2(x + 30, g - 94), Vector2(x - 30, g - 94)]), stone.darkened(0.05))
	c.inked(PackedVector2Array([Vector2(x - 4, g - 108), Vector2(x + 4, g - 108), Vector2(x, g - 118)]), stone)


func _torii(c: InkCanvas, x: float, g: float) -> void:
	var red := VERMILION
	var half := 78.0
	for side in [-1.0, 1.0]:
		var px = x + side * half
		c.inked(PackedVector2Array([Vector2(px - 9, g), Vector2(px + 9, g), Vector2(px + 7, g - 200), Vector2(px - 7, g - 200)]), red, INK, 3.0)
		c.inked(PackedVector2Array([Vector2(px - 12, g), Vector2(px + 12, g), Vector2(px + 12, g - 16), Vector2(px - 12, g - 16)]), INK.lightened(0.08))
	# Nuki (tie beam) and gakuzuka.
	c.inked(PackedVector2Array([Vector2(x - half - 22, g - 160), Vector2(x + half + 22, g - 160), Vector2(x + half + 22, g - 148), Vector2(x - half - 22, g - 148)]), red, INK, 3.0)
	c.inked(PackedVector2Array([Vector2(x - 5, g - 160), Vector2(x + 5, g - 160), Vector2(x + 5, g - 196), Vector2(x - 5, g - 196)]), red, INK, 2.4)
	# Kasagi: upswept top beam, black-capped.
	var top = PackedVector2Array()
	var bot := PackedVector2Array()
	for i in 13:
		var u = i / 12.0
		var xx = lerpf(x - half - 46, x + half + 46, u)
		var lift := pow(absf(u - 0.5) * 2.0, 3.0) * 16.0
		top.append(Vector2(xx, g - 214 - lift))
		bot.append(Vector2(xx, g - 198 - lift * 0.7))
	bot.reverse()
	c.inked(top + bot, red, INK, 3.0)
	var cap = top.duplicate()
	for i in range(12, -1, -1):
		cap.append(top[i] + Vector2(0, 5))
	c.poly(cap, INK)


func _shrine(c: InkCanvas, x: float, g: float) -> void:
	var wood := Color(0.3, 0.29, 0.28)
	c.inked(PackedVector2Array([Vector2(x - 150, g), Vector2(x + 150, g), Vector2(x + 150, g - 26), Vector2(x - 150, g - 26)]), Color(0.42, 0.42, 0.41))
	c.inked(PackedVector2Array([Vector2(x - 120, g - 26), Vector2(x + 120, g - 26), Vector2(x + 120, g - 150), Vector2(x - 120, g - 150)]), wood)
	for k in 5:
		var px = x - 120 + k * 60.0
		c.line(PackedVector2Array([Vector2(px, g - 26), Vector2(px, g - 150)]), INK, 4.0)
	c.inked(PackedVector2Array([Vector2(x - 50, g - 40), Vector2(x + 50, g - 40), Vector2(x + 50, g - 130), Vector2(x - 50, g - 130)]), Color(0.05, 0.05, 0.05))
	# Rope and paper streamers over the doorway.
	c.line(PackedVector2Array([Vector2(x - 60, g - 136), Vector2(x, g - 126), Vector2(x + 60, g - 136)]), Color(0.75, 0.72, 0.62), 5.0)
	for k in 3:
		var sx = x - 36 + k * 36.0
		c.line(PackedVector2Array([Vector2(sx, g - 130), Vector2(sx + 4, g - 120), Vector2(sx - 2, g - 110), Vector2(sx + 3, g - 100)]), Color(0.92, 0.92, 0.9), 3.0)
	# Sweeping roof.
	var roof = PackedVector2Array()
	for i in 13:
		var u = i / 12.0
		var xx = lerpf(x - 210, x + 210, u)
		roof.append(Vector2(xx, g - 150 - pow(absf(u - 0.5) * 2.0, 2.4) * 24.0 + 0.0))
	var ridge = PackedVector2Array([Vector2(x + 110, g - 250), Vector2(x - 110, g - 250)])
	c.inked(roof + ridge, Color(0.16, 0.16, 0.16), INK, 3.0)
	c.inked(PackedVector2Array([Vector2(x - 130, g - 262), Vector2(x + 130, g - 262), Vector2(x + 120, g - 248), Vector2(x - 120, g - 248)]), INK.lightened(0.1))
	for k in 2:
		var cx = x - 70 + k * 140.0
		c.line(PackedVector2Array([Vector2(cx - 12, g - 276), Vector2(cx, g - 262), Vector2(cx + 12, g - 276)]), INK, 3.0)


func _paint_ground(c: InkCanvas) -> void:
	var g := _ground_y
	var x0 := LEVEL_LEFT
	var x1 := LEVEL_RIGHT
	# Below the path: an old dry-stone retaining wall (ishigaki), fading into shadow.
	c.poly(PackedVector2Array([Vector2(x0, g + 22), Vector2(x1, g + 22), Vector2(x1, g + 1200), Vector2(x0, g + 1200)]), Color(0.13, 0.13, 0.135))
	var row_y := g + 26.0
	var row := 0
	while row_y < g + 230.0:
		var rh := _rng.randf_range(20.0, 30.0)
		var shade := lerpf(0.3, 0.16, (row_y - g) / 230.0)
		var bx := x0 - (row % 2) * 24.0
		while bx < x1:
			var bw := _rng.randf_range(34.0, 70.0)
			var j := 3.0
			c.inked(PackedVector2Array([
				Vector2(bx + j, row_y + _rng.randf_range(0, j)), Vector2(bx + bw * 0.5, row_y - _rng.randf_range(0, j)),
				Vector2(bx + bw - j, row_y + _rng.randf_range(0, j)), Vector2(bx + bw - _rng.randf_range(0, j), row_y + rh - j),
				Vector2(bx + bw * 0.5, row_y + rh - _rng.randf_range(0, j)), Vector2(bx + _rng.randf_range(0, j), row_y + rh - j),
			]), Color(shade, shade, shade * 1.02).lightened(_rng.randf_range(-0.03, 0.03)), INK, 2.2)
			bx += bw + 2.0
		row_y += rh + 2.0
		row += 1
	c.poly(PackedVector2Array([Vector2(x0, g + 150), Vector2(x1, g + 150), Vector2(x1, g + 240), Vector2(x0, g + 240)]), Color(0.05, 0.05, 0.055, 0.45))
	# Packed-earth path: a lighter band with a wobbly inked top edge.
	var top = PackedVector2Array()
	var x := x0
	while x <= x1:
		top.append(Vector2(x, g - 2.0 + sin(x * 0.05) * 1.2 + _rng.randf_range(-0.8, 0.8)))
		x += 12.0
	var band = top.duplicate()
	band.append(Vector2(x1, g + 26))
	band.append(Vector2(x0, g + 26))
	c.poly(band, Color(0.36, 0.36, 0.36))
	# Darker lower half of the path, then the rim line.
	c.poly(PackedVector2Array([Vector2(x0, g + 12), Vector2(x1, g + 12), Vector2(x1, g + 26), Vector2(x0, g + 26)]), Color(0.24, 0.24, 0.245))
	c.line(top, INK, 3.0)
	# Stones, ruts and grass along the path edge.
	x = x0
	while x < x1:
		var r = _rng.randf()
		if r < 0.25:
			var w = _rng.randf_range(10.0, 26.0)
			var y = g + _rng.randf_range(6.0, 18.0)
			c.inked(PackedVector2Array([Vector2(x, y + 3), Vector2(x + w * 0.2, y - 3), Vector2(x + w * 0.8, y - 4), Vector2(x + w, y + 2), Vector2(x + w * 0.5, y + 4)]),
				Color(0.46, 0.46, 0.45), INK, 1.6)
		elif r < 0.55:
			var y = g + _rng.randf_range(4.0, 20.0)
			c.line(PackedVector2Array([Vector2(x, y), Vector2(x + _rng.randf_range(20.0, 60.0), y + _rng.randf_range(-1.0, 1.0))]), Color(0.18, 0.18, 0.18, 0.6), 1.2)
		if _rng.randf() < 0.55:
			_tuft(c, Vector2(x, g + 1), _rng.randf_range(8.0, 18.0), Color(0.12, 0.12, 0.12))
		x += _rng.randf_range(18.0, 46.0)


func _tuft(c: InkCanvas, at: Vector2, h: float, col: Color) -> void:
	for k in _rng.randi_range(3, 6):
		var a = deg_to_rad(_rng.randf_range(-40.0, 40.0))
		var tip = at + Vector2(sin(a) * h, -cos(a) * h)
		var mid = at.lerp(tip, 0.5) + Vector2(sin(a) * h * 0.15, 0)
		c.stroke(PackedVector2Array([at + Vector2(k * 1.5 - 3, 0), mid, tip]), 2.4, 0.2, col)


func _paint_foreground(c: InkCanvas) -> void:
	# Dark grass mounds and stalks at the bottom of the screen, in front of everything.
	var g := _ground_y
	var x := LEVEL_LEFT
	var col := Color(0.03, 0.03, 0.035)
	while x < LEVEL_RIGHT * 1.25:
		var w = _rng.randf_range(90.0, 200.0)
		var y = g + _rng.randf_range(182.0, 196.0)
		var pts = PackedVector2Array()
		for i in 11:
			var u = i / 10.0
			pts.append(Vector2(x + u * w, y - sin(u * PI) * _rng.randf_range(14.0, 24.0)))
		pts.append(Vector2(x + w, g + 600))
		pts.append(Vector2(x, g + 600))
		c.poly(pts, col)
		for k in 7:
			_tuft(c, Vector2(x + _rng.randf() * w, y - 10.0), _rng.randf_range(16.0, 32.0), col)
		if _rng.randf() < 0.12:
			_bamboo(c, Vector2(x + w * 0.5, g + 400), 900.0, 18.0, col)
		x += w + _rng.randf_range(160.0, 520.0)


func make_pickup(id: String, pos: Vector2) -> Node2D:
	if id != "ashen_blade":
		return super.make_pickup(id, pos)
	var root := Node2D.new()
	root.name = "AshenBladePickup"
	root.global_position = pos
	var c := InkCanvas.new()
	c.rotation = deg_to_rad(-8.0)
	c.inked(PackedVector2Array([Vector2(-20, -1.5), Vector2(36, -2.5), Vector2(44, 0), Vector2(36, 1.5), Vector2(-20, 1.5)]), Color(0.92, 0.92, 0.94), INK, 2.0)
	c.inked(PackedVector2Array([Vector2(-24, -5), Vector2(-20, -5), Vector2(-20, 5), Vector2(-24, 5)]), Color(0.55, 0.55, 0.54), INK, 2.0)
	c.inked(PackedVector2Array([Vector2(-44, -2.2), Vector2(-24, -2.2), Vector2(-24, 2.2), Vector2(-44, 2.2)]), VERMILION, INK, 2.0)
	c.disc(Vector2(10, 0), 40, Color(1, 1, 1, 0.06))
	root.add_child(c)
	var label := Label.new()
	label.text = "Ashen Blade"
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.92, 0.9, 0.86))
	label.position = Vector2(-36, -34)
	root.add_child(label)
	return root
