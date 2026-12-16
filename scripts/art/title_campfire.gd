extends Control

## Title screen art, "anime" set: night on a hilltop. The hero sits on the ground with
## his back against a huge old tree, one knee up, his sheathed katana upright in his
## gloved fist; a campfire crackles in front of him. Below, across a misty valley and a
## river, a walled fantasy city glows: castle keeps, spires, a great tower crowned by a
## shining crystal, hundreds of lit windows, sky lanterns rising and airships drifting
## under a big moon. Firelight flickers warm on him, the trunk and the ground; the moon
## rims the far side.
##
## Life: breathing hero (rendered frames, crossfaded), flame shader, embers and smoke,
## noise-driven fire flicker, twinkling windows and stars, leaves on the wind, lanterns,
## airships, slow camera drift between depth layers.
## Pure decoration: the menu (left third) lives in title.gd.
##
## Swappable art: every file and placement an artist may want to change is here.

# --- Art files (swap these) ----------------------------------------------------------
## Seated hero: a character folder with a manifest.json (see scripts/view/strip_view.gd),
## rendered by design/hero/render_anim.gd hero_title + design/hero/export.py hero_title.
const HERO_MANIFEST := "res://assets/characters/hero_title/manifest.json"
const HERO_CLIP := "sit_tree"
const HERO_SIDE := "left"
## Optional painted backdrop (1280x720 or larger). When set and present it replaces the
## procedural sky, city and valley; the hilltop, tree, fire and hero stay.
const BACKDROP_TEXTURE := ""
const Painter := preload("res://scripts/art/torii_path_anime.gd")  # shared cel brushes and palette
const SCREEN_SHADER := "res://assets/shaders/anime_screen.gdshader"
const FLAME_SHADER := "res://assets/shaders/campfire_flame.gdshader"
const HERO_SHADER := "res://assets/shaders/hero_firelit.gdshader"

# --- Composition (1280x720 design space) ----------------------------------------------
const W := 1280.0
const H := 720.0
const MOON_POS := Vector2(872, 150)
const MOON_R := 60.0
const CITY_X := 640.0  # centre of the castle mound
const CITY_BASE := 524.0  # ground line of the city's outer wall
const CITY_LEFT := 404.0
const CITY_RIGHT := 905.0
const TOWER_X := 772.0  # the great tower with the crystal
const TOWER_TOP := 292.0
## The city is painted at full size around (CITY_X, CITY_BASE), then shrunk to CITY_SCALE
## and set down at CITY_AT: far away and far below the ledge.
const CITY_SCALE := 0.7
const CITY_AT := Vector2(520, 590)
const HORIZON_Y := 446.0  # foot of the far ranges; the valley floor starts below
const RIVER := [Vector2(210, 452), Vector2(290, 462), Vector2(326, 480), Vector2(322, 502), Vector2(360, 532), Vector2(430, 566), Vector2(490, 598), Vector2(560, 628), Vector2(620, 668), Vector2(660, 740)]
## The ledge (hill, tree, fire, hero) is laid out on a ground near y 620 and lifted by this.
const LEDGE_LIFT := 104.0
const EDGE_X := 690.0  # where the ledge breaks off into the cliff
const HERO_SEAT := Vector2(1050, 616)  # the manifest anchor (ground under his hips)
const HERO_HEIGHT_SCALE := 1.0  # on top of the manifest's own scale
## Hair region of a hero frame, in sheet pixels from the anchor (x0, y0, x1, y1), and how
## far (sheet pixels) it stirs in the wind.
const HERO_HAIR_RECT := Vector4(-10.0, -480.0, 170.0, -415.0)
const HERO_HAIR_WAVE := 1.8
const HERO_FIRE_FILL := 1.1  # warm fill on his body from the fire
const HERO_FIRE_RIM := 1.5  # warm rim on his fire-facing edges
const TREE_X := 1106.0  # left edge of the trunk at his back
const FIRE_POS := Vector2(768, 624)  # where the flames meet the logs
const FIRE_SIZE := Vector2(84.0, 118.0)  # main flame quad
const FIRE_REACH := 400.0  # how far the firelight carries onto the hero
const DRIFT := 6.0  # camera drift (px) at the nearest layer

# --- Palette ------------------------------------------------------------------------
const CITY_STONE := Color(0.2, 0.25, 0.45)
const CITY_LIT := Color(0.42, 0.5, 0.78)
const CITY_ROOF := Color(0.13, 0.16, 0.33)
const WINDOW := Color(1.0, 0.8, 0.46)
const CRYSTAL := Color(0.55, 0.95, 1.0)
const GROUND := Color(0.04, 0.06, 0.11)
const GROUND_LIT := Color(0.2, 0.27, 0.44)
const BARK := Color(0.06, 0.045, 0.07)
const BARK_LIT := Color(0.3, 0.28, 0.44)
const FOLIAGE := Color(0.035, 0.07, 0.13)
const FOLIAGE_LIT := Color(0.15, 0.25, 0.44)
const FIRE := Color(1.0, 0.55, 0.22)
const FIRE_HOT := Color(1.0, 0.76, 0.4)

var _p: Painter  # painter: the level art script, reused for its brushes and palette
var _layers: Array[Node2D] = []
var _depth: Array[float] = []
var _stars: Array[Node2D] = []
var _windows: Array[Node2D] = []
var _clouds: Array[Node2D] = []
var _airships: Array[Node2D] = []
var _crystal: Array[Sprite2D] = []
var _clock := 0.0
var _noise := FastNoiseLite.new()
var _flicker := 1.0
var _city: Node2D
var _sparkles: Array[Node2D] = []
var _shafts: Node2D

# Fire pieces driven by the flicker.
var _flames: Array[ColorRect] = []
var _fire_glows: Array[Sprite2D] = []
var _fire_glow_base: Array[float] = []
var _firelit: Node2D  # warm additive strokes on the surfaces facing the fire
var _warm_leaves: Node2D  # the same on the canopy's underside

# Hero: one frame of the sheet, crossfaded to the next.
var _hero: Sprite2D
var _hero_mat: ShaderMaterial
var _hero_anim := {}
var _hero_shadow: Sprite2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_p = Painter.new()
	_p._rng.seed = 7719
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.seed = 11

	var backdrop := _load_texture(BACKDROP_TEXTURE)
	if backdrop:
		var r := TextureRect.new()
		r.texture = backdrop
		r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(r)
	else:
		_paint_sky(_layer(0.06))
		_paint_far(_layer(0.14))
		_paint_valley(_layer(0.2))
		# The city is painted at full size, then set far away and far below.
		var city_layer := _layer(0.24)
		_city = Node2D.new()
		_city.scale = Vector2.ONE * CITY_SCALE
		_city.position = CITY_AT - Vector2(CITY_X, CITY_BASE) * CITY_SCALE
		city_layer.add_child(_city)
		_paint_city(_city)
		city_layer.add_child(_mist(CITY_AT.y + 12.0, 0.8, 24.0))
	_add_scrim()

	# The ledge: hilltop, tree, fire and hero, lifted high above the valley.
	var near := _layer(1.0)
	var ledge := Node2D.new()
	ledge.position.y = -LEDGE_LIFT
	near.add_child(ledge)
	_paint_hill(ledge)
	_paint_tree(ledge)
	_add_fire_light(ledge)
	_add_hero(ledge)
	_add_fire(ledge)
	_paint_canopy(near)
	_add_particles(ledge)
	add_child(_grade())
	_p.free()


func _process(delta: float) -> void:
	_clock += delta
	# Fire flicker: layered noise, never a clean sine.
	var n := _noise.get_noise_1d(_clock * 5.5) * 0.6 + _noise.get_noise_1d(_clock * 15.0 + 40.0) * 0.4
	_flicker = 1.0 + n * 0.32
	for f in _flames:
		(f.material as ShaderMaterial).set_shader_parameter("intensity", _flicker)
	for i in _fire_glows.size():
		_fire_glows[i].modulate.a = _fire_glow_base[i] * (0.82 + 0.3 * (_flicker - 0.8))
	if _firelit:
		_firelit.modulate.a = clampf(0.72 + (_flicker - 1.0) * 1.1, 0.35, 1.0)
	if _warm_leaves:
		_warm_leaves.modulate.a = clampf(0.8 + (_flicker - 1.0) * 0.8, 0.4, 1.0)
	if _hero_mat:
		_hero_mat.set_shader_parameter("fire_energy", 0.86 + (_flicker - 1.0) * 0.8)
		_step_hero()
	if _hero_shadow:
		_hero_shadow.modulate.a = 0.3 + (_flicker - 1.0) * 0.25
		_hero_shadow.scale.x = _hero.scale.x * (1.12 - (_flicker - 1.0) * 0.08)
	# Slow camera drift: near layers move more than far ones.
	var cx := sin(_clock * 0.09) * DRIFT
	var cy := sin(_clock * 0.063 + 1.2) * DRIFT * 0.35
	for i in _layers.size():
		_layers[i].position = Vector2(cx, cy) * _depth[i]
	for i in _stars.size():
		_stars[i].modulate.a = 0.6 + 0.4 * sin(_clock * (1.1 + i * 0.7) + i * 2.0)
	for i in _windows.size():
		var w := _noise.get_noise_1d(_clock * 0.9 + i * 13.7)
		_windows[i].modulate.a = clampf(0.78 + w * 0.6, 0.35, 1.0)
	for sp in _sparkles:
		var k := 0.5 + 0.5 * sin(_clock * float(sp.get_meta("rate")) + float(sp.get_meta("phase")))
		sp.modulate.a = 0.25 + 0.75 * k * k
	if _shafts:
		_shafts.modulate.a = 0.75 + 0.25 * sin(_clock * 0.4)
	for i in _clouds.size():
		_clouds[i].position.x = sin(_clock * (0.03 + i * 0.017) + i) * 30.0
	for s in _crystal:
		s.modulate.a = s.get_meta("base") * (0.8 + 0.2 * sin(_clock * 1.3))
	for i in _airships.size():
		var a := _airships[i]
		var speed: float = a.get_meta("speed")
		a.position.x -= speed * delta
		var x0: float = a.get_meta("x0")
		if a.position.x < x0 - 520.0:
			a.position.x = x0 + 60.0
		# Fade in at the right end and out at the left end of its run; bob gently.
		var u := (a.position.x - (x0 - 520.0)) / 580.0
		a.modulate.a = clampf(minf(u * 6.0, (1.0 - u) * 8.0), 0.0, 1.0)
		a.position.y = float(a.get_meta("y0")) + sin(_clock * 0.5 + i * 2.0) * 2.0


## Loads an imported texture, or a raw image file not imported yet (fresh art drop).
static func _load_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img:
			return ImageTexture.create_from_image(img)
	push_warning("title_campfire: missing art %s" % path)
	return null


func _layer(depth: float) -> Node2D:
	var n := Node2D.new()
	add_child(n)
	_layers.append(n)
	_depth.append(depth)
	return n


## Catmull-Rom through the points: smooth organic contours from a few control points.
static func _spline(pts: Array, steps: int = 6) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, n - 1)]
		for k in steps:
			var t := float(k) / steps
			out.append(0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t))
	out.append(pts[n - 1])
	return out


func _glow(parent: Node, pos: Vector2, radius: float, col: Color, alpha: float, squash := 1.0) -> Sprite2D:
	var s: Sprite2D = _p._glow(parent, pos, radius, col, alpha, false)
	s.scale.y *= squash
	return s


# --- Sky -------------------------------------------------------------------------------

func _paint_sky(l: Node2D) -> void:
	# Deep navy at the zenith, indigo and violet lower, a pale lavender glow at the horizon.
	l.add_child(_p._gradient_rect(Rect2(-80, -40, W + 160, H + 80),
		[Color(0.02, 0.03, 0.09), Color(0.06, 0.07, 0.2), Color(0.15, 0.13, 0.36), Color(0.36, 0.3, 0.56), Color(0.5, 0.42, 0.62)],
		[0.0, 0.25, 0.48, 0.62, 0.7]))
	for k in 2:
		var stars := InkCanvas.new()
		_p._paint_stars(stars, Rect2(-60, -10, W + 120, 440), 130)
		l.add_child(stars)
		_stars.append(stars)
	# A few bright sparkle stars with four-point glints.
	for k in 12:
		var at := Vector2(_p._rng.randf_range(60.0, 1200.0), _p._rng.randf_range(20.0, 330.0))
		if at.distance_to(MOON_POS) < MOON_R * 2.2:
			continue
		var sp := InkCanvas.new()
		var r := _p._rng.randf_range(4.0, 8.0)
		sp.poly(PackedVector2Array([at + Vector2(-r, 0), at + Vector2(-0.8, -0.8), at + Vector2(0, -r * 1.4), at + Vector2(0.8, -0.8),
			at + Vector2(r, 0), at + Vector2(0.8, 0.8), at + Vector2(0, r * 1.4), at + Vector2(-0.8, 0.8)]), Color(0.9, 0.94, 1.0, 0.9))
		sp.material = Painter.additive()
		l.add_child(sp)
		_glow(sp, at, r * 3.0, Color(0.7, 0.8, 1.0), 0.35)
		sp.set_meta("phase", _p._rng.randf() * TAU)
		sp.set_meta("rate", _p._rng.randf_range(0.6, 1.6))
		_sparkles.append(sp)
	# Moon: wide bloom, the disc, light shafts falling toward the valley.
	_glow(l, MOON_POS, MOON_R * 7.0, Color(0.5, 0.55, 1.0), 0.2)
	_glow(l, MOON_POS, MOON_R * 3.2, _p.MOON_GLOW, 0.38)
	_glow(l, MOON_POS, MOON_R * 1.6, Color(0.85, 0.9, 1.0), 0.5)
	_shafts = Node2D.new()
	_shafts.material = Painter.additive()
	for k in 6:
		var a := deg_to_rad(112.0 + k * 9.0 + _p._rng.randf_range(-3.0, 3.0))
		var d := Vector2(cos(a), sin(a))
		var wid := _p._rng.randf_range(16.0, 40.0)
		var reach := _p._rng.randf_range(420.0, 620.0)
		var poly := Polygon2D.new()
		poly.polygon = PackedVector2Array([MOON_POS + d.orthogonal() * 6.0, MOON_POS - d.orthogonal() * 6.0,
			MOON_POS + d * reach - d.orthogonal() * wid, MOON_POS + d * reach + d.orthogonal() * wid])
		var a0 := 0.07 if k % 2 == 0 else 0.045
		poly.vertex_colors = PackedColorArray([Color(0.7, 0.78, 1.0, a0), Color(0.7, 0.78, 1.0, a0), Color(0.7, 0.78, 1.0, 0.0), Color(0.7, 0.78, 1.0, 0.0)])
		_shafts.add_child(poly)
	for poly in _shafts.get_children():
		(poly as CanvasItem).material = Painter.additive()
	l.add_child(_shafts)
	var moon := InkCanvas.new()
	_p._paint_moon(moon, MOON_POS, MOON_R)
	l.add_child(moon)
	# Soft moonlit clouds: dark bodies with luminous edges on the moon side.
	for spec in [[Vector2(380, 92), 520.0, 34.0], [Vector2(1080, 300), 300.0, 26.0], [Vector2(620, 400), 460.0, 22.0], [Vector2(150, 300), 260.0, 20.0]]:
		var cloud := Node2D.new()
		_soft_cloud(cloud, spec[0], spec[1], spec[2])
		l.add_child(cloud)
		_clouds.append(cloud)


func _paint_far(l: Node2D) -> void:
	var far := InkCanvas.new()
	var haze := Color(0.3, 0.28, 0.52)
	_p._paint_mountains(far, -100.0, W + 100.0, HORIZON_Y, 150.0, haze, haze.lerp(Color(0.75, 0.75, 1.0), 0.3), haze.darkened(0.15))
	l.add_child(far)
	l.add_child(_mist(HORIZON_Y - 10.0, 0.4, 50.0))
	var isles := InkCanvas.new()
	_floating_isle(isles, Vector2(520, 300), 38.0)
	_floating_isle(isles, Vector2(470, 336), 15.0)
	_floating_isle(isles, Vector2(1010, 330), 22.0)
	l.add_child(isles)
	for spec in [[Vector2(620, 350), 3.2, 1.0], [Vector2(980, 400), 2.2, 0.7]]:
		var ship := InkCanvas.new()
		_airship(ship, spec[2])
		ship.position = spec[0]
		ship.set_meta("x0", spec[0].x)
		ship.set_meta("y0", spec[0].y)
		ship.set_meta("speed", spec[1])
		l.add_child(ship)
		_glow(ship, Vector2(0, 14) * spec[2], 16.0 * spec[2], _p.LAMP, 0.5)
		_airships.append(ship)


func _floating_isle(c: InkCanvas, at: Vector2, w: float) -> void:
	var col := Color(0.16, 0.2, 0.38)
	var lit := Color(0.36, 0.44, 0.7)
	var ink := Color(0.09, 0.12, 0.25)
	var pts := PackedVector2Array([at + Vector2(-w, 0), at + Vector2(-w * 0.55, -w * 0.1), at + Vector2(0, -w * 0.13), at + Vector2(w * 0.6, -w * 0.08),
		at + Vector2(w, 0), at + Vector2(w * 0.78, w * 0.22), at + Vector2(w * 0.5, w * 0.3), at + Vector2(w * 0.36, w * 0.62), at + Vector2(w * 0.18, w * 0.5),
		at + Vector2(w * 0.04, w * 1.05), at + Vector2(-w * 0.16, w * 0.55), at + Vector2(-w * 0.34, w * 0.7), at + Vector2(-w * 0.5, w * 0.3), at + Vector2(-w * 0.82, w * 0.2)])
	_p._cel(c, pts, col, lit, Vector2(3, 2), ink, 1.2)
	c.poly(PackedVector2Array([at + Vector2(-w * 1.02, 1), at + Vector2(-w * 0.55, -w * 0.1), at + Vector2(0, -w * 0.13), at + Vector2(w * 0.6, -w * 0.08),
		at + Vector2(w * 1.02, 1), at + Vector2(w * 0.4, w * 0.1), at + Vector2(-w * 0.4, w * 0.12)]), Color(0.2, 0.28, 0.48))
	if w > 30.0:
		for t in [[-0.5, 0.42], [-0.3, 0.3], [0.35, 0.36]]:
			var foot: Vector2 = at + Vector2(w * t[0], -w * 0.1)
			c.disc(foot + Vector2(0, -w * t[1] * 0.5), w * t[1] * 0.4, Color(0.15, 0.21, 0.4))
			c.disc(foot + Vector2(-1, -w * t[1] * 0.55), w * t[1] * 0.2, Color(lit, 0.6))
		c.poly(PackedVector2Array([at + Vector2(w * 0.05, -w * 0.12), at + Vector2(w * 0.05, -w * 0.3), at + Vector2(w * 0.12, -w * 0.38), at + Vector2(w * 0.19, -w * 0.3), at + Vector2(w * 0.19, -w * 0.12)]), col)
		c.disc(at + Vector2(w * 0.12, -w * 0.22), 1.3, WINDOW)
	c.line(PackedVector2Array([at + Vector2(w * 0.9, w * 0.05), at + Vector2(w * 0.95, w * 0.6), at + Vector2(w * 0.93, w * 1.3)]), Color(0.62, 0.74, 1.0, 0.45), 1.4)
	c.disc(at + Vector2(w * 0.93, w * 1.32), 2.5, Color(0.62, 0.74, 1.0, 0.2))


func _airship(c: InkCanvas, s: float) -> void:
	var hull := Color(0.13, 0.15, 0.3)
	var lit := Color(0.4, 0.47, 0.74)
	var ink := Color(0.05, 0.06, 0.15)
	var t := Transform2D(0.0, Vector2(s, s), 0.0, Vector2.ZERO)
	var env := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		var x := cos(a) * 30.0
		# Blunt nose on the left (it flies left), tapering tail on the right.
		var y := sin(a) * 8.0 * (1.0 - 0.35 * maxf(0.0, cos(a)))
		env.append(Vector2(x, y - 6.0))
	_p._cel(c, t * env, hull, lit, Vector2(1.5, 2.0) * s, ink, 1.0)
	for fin in [[Vector2(22, -8), Vector2(34, -16), Vector2(33, -8)], [Vector2(22, -4), Vector2(34, 3), Vector2(33, -4)]]:
		c.inked(t * PackedVector2Array(fin), hull, ink, 1.0)
	for k in 4:  # envelope ribs
		var x := -18.0 + k * 11.0
		c.line(t * PackedVector2Array([Vector2(x, -13.5), Vector2(x + 1.0, 1.5)]), Color(ink, 0.6), 0.8)
	c.line(t * PackedVector2Array([Vector2(-12, 1), Vector2(-9, 8)]), ink, 0.8)
	c.line(t * PackedVector2Array([Vector2(12, 1), Vector2(9, 8)]), ink, 0.8)
	c.inked(t * PackedVector2Array([Vector2(-12, 8), Vector2(12, 8), Vector2(9, 14), Vector2(-10, 14)]), hull, ink, 1.0)
	for k in 4:
		c.disc(t * Vector2(-7.0 + k * 4.6, 11.0), 0.9 * s, WINDOW)
	c.disc(t * Vector2(30, -6), 1.2 * s, Color(1.0, 0.4, 0.3))


# --- City ------------------------------------------------------------------------------

## Height of the castle mound (the city climbs it) at screen x.
func _mound_y(x: float) -> float:
	var d := (x - CITY_X) / 150.0
	var e := (x - CITY_X) / 330.0
	return CITY_BASE - 70.0 * exp(-d * d) - 24.0 * exp(-e * e)


func _paint_city(l: Node2D) -> void:
	_glow(l, Vector2(CITY_X, CITY_BASE - 40), 360.0, Color(1.0, 0.62, 0.32), 0.24, 0.55)
	var hill := InkCanvas.new()
	var hp := PackedVector2Array()
	var x := CITY_LEFT
	while x <= CITY_RIGHT:
		hp.append(Vector2(x, minf(_mound_y(x) + 12.0, CITY_BASE)))
		x += 12.0
	hp.append(Vector2(CITY_RIGHT, CITY_BASE + 4.0))
	hp.append(Vector2(CITY_LEFT, CITY_BASE + 4.0))
	hill.poly(hp, Color(0.13, 0.14, 0.31))
	l.add_child(hill)

	var back := InkCanvas.new()  # castle, towers, houses
	var groups: Array[InkCanvas] = []
	for k in 6:
		groups.append(InkCanvas.new())
	var rng := _p._rng
	# Houses climbing the mound, back rows first (higher and hazier).
	for row in 7:
		var x0 := CITY_LEFT + 10.0 + row * 4.0
		x = x0 + rng.randf_range(0.0, 8.0)
		while x < CITY_RIGHT - 10.0:
			var w := rng.randf_range(8.0, 17.0)
			var y := _mound_y(x + w * 0.5) - 4.0 + row * 9.0
			if y > CITY_BASE + 4.0:
				x += w
				continue
			var hgt := rng.randf_range(10.0, 22.0) * (1.0 + 0.5 * exp(-pow((x - CITY_X) / 140.0, 2.0)))
			var haze := 0.25 - row * 0.03
			_house(back, groups, Vector2(x, y), w, hgt, haze)
			x += w + rng.randf_range(-2.0, 3.0)
	# The castle on the crown of the mound.
	var top := _mound_y(CITY_X)
	_keep(back, groups, Vector2(CITY_X - 4, top + 6), 66.0, 74.0, 44.0)
	for t in [[CITY_X - 58, 16.0, 96.0, 36.0], [CITY_X + 46, 14.0, 110.0, 40.0], [CITY_X - 28, 12.0, 126.0, 34.0],
			[CITY_X + 20, 11.0, 138.0, 32.0], [CITY_X - 100, 12.0, 62.0, 26.0], [CITY_X + 96, 11.0, 70.0, 26.0], [CITY_X - 150, 10.0, 36.0, 20.0]]:
		_tower(back, groups, Vector2(t[0], _mound_y(t[0]) + 8.0), t[1], t[2], t[3])
	_great_tower(back, groups, l)
	l.add_child(back)
	for g in groups:
		g.material = Painter.additive()
		l.add_child(g)
		_windows.append(g)

	# Outer wall with round towers along the foot of the mound, a lit gate.
	var wall := InkCanvas.new()
	var wall_top := PackedVector2Array()
	x = CITY_LEFT
	while x <= CITY_RIGHT:
		wall_top.append(Vector2(x, CITY_BASE - 8.0 - sin((x - CITY_LEFT) / (CITY_RIGHT - CITY_LEFT) * PI) * 6.0))
		x += 6.0
	var wp := wall_top.duplicate()
	wp.append(Vector2(CITY_RIGHT, CITY_BASE + 16.0))
	wp.append(Vector2(CITY_LEFT, CITY_BASE + 16.0))
	_p._cel(wall, wp, CITY_STONE.darkened(0.15), CITY_LIT, Vector2(0, 2), Color(0.08, 0.1, 0.22), 1.2)
	for i in range(0, wall_top.size() - 1, 2):  # crenellations
		var a := wall_top[i]
		wall.poly(PackedVector2Array([a, a + Vector2(3, 0), a + Vector2(3, -3), a + Vector2(0, -3)]), CITY_STONE.darkened(0.15))
	var gate_x := 612.0
	for tx in [CITY_LEFT + 6.0, 540.0, gate_x - 14.0, gate_x + 18.0, 700.0, 790.0, 880.0, 960.0, CITY_RIGHT - 6.0]:
		var ty := CITY_BASE - 8.0 - sin((tx - CITY_LEFT) / (CITY_RIGHT - CITY_LEFT) * PI) * 6.0
		var tw := 9.0
		_p._cel(wall, PackedVector2Array([Vector2(tx - tw, ty + 22), Vector2(tx - tw, ty - 12), Vector2(tx + tw, ty - 12), Vector2(tx + tw, ty + 22)]),
			CITY_STONE.darkened(0.1), CITY_LIT, Vector2(2, 0), Color(0.08, 0.1, 0.22), 1.0)
		_p._cel(wall, PackedVector2Array([Vector2(tx - tw - 2, ty - 12), Vector2(tx, ty - 30), Vector2(tx + tw + 2, ty - 12)]), CITY_ROOF, CITY_LIT, Vector2(2, 0), Color(0.08, 0.1, 0.22), 1.0)
		groups[int(tx) % 6].disc(Vector2(tx, ty - 3), 1.3, WINDOW)
	wall.poly(PackedVector2Array([Vector2(gate_x - 5, CITY_BASE + 14), Vector2(gate_x - 5, CITY_BASE - 2), Vector2(gate_x, CITY_BASE - 6), Vector2(gate_x + 5, CITY_BASE - 2), Vector2(gate_x + 5, CITY_BASE + 14)]), WINDOW)
	l.add_child(wall)
	# The foot of the wall dissolves into the valley mist.
	var fade := _glow(l, Vector2(CITY_X + 20.0, CITY_BASE + 10.0), (CITY_RIGHT - CITY_LEFT) * 0.62, _p.MIST, 0.7, 0.07)
	fade.material = null  # plain mist, soft on every side
	_glow(l, Vector2(gate_x, CITY_BASE + 4), 26.0, _p.LAMP, 0.6)
	# Haze at the foot of the city: it is far away.
	l.add_child(_mist(CITY_BASE + 6.0, 0.42, 40.0))


func _house(c: InkCanvas, groups: Array[InkCanvas], foot: Vector2, w: float, h: float, haze: float) -> void:
	var rng := _p._rng
	var wall_col := CITY_STONE.lerp(_p.SKY_HAZE, haze)
	var roof_col := CITY_ROOF.lerp(_p.SKY_HAZE, haze)
	var body := PackedVector2Array([foot, foot + Vector2(0, -h), foot + Vector2(w, -h), foot + Vector2(w, 0)])
	c.poly(body, wall_col)
	c.line(PackedVector2Array([foot + Vector2(0, -h), foot]), Color(CITY_LIT, 0.5), 1.0)
	var peak := foot + Vector2(w * 0.5, -h - rng.randf_range(5.0, 12.0))
	if rng.randf() < 0.25:  # a little turret instead of a gable
		peak = foot + Vector2(w * 0.5, -h - rng.randf_range(12.0, 20.0))
	c.poly(PackedVector2Array([foot + Vector2(-1.5, -h), peak, foot + Vector2(w + 1.5, -h)]), roof_col)
	c.line(PackedVector2Array([foot + Vector2(-1.5, -h), peak]), Color(CITY_LIT, 0.6), 1.0)
	for k in rng.randi_range(1, 3):
		if rng.randf() < 0.82:
			var at := foot + Vector2(rng.randf_range(2.0, w - 3.0), -rng.randf_range(3.0, h - 3.0))
			groups[rng.randi() % groups.size()].poly(PackedVector2Array([at, at + Vector2(1.8, 0), at + Vector2(1.8, 2.6), at + Vector2(0, 2.6)]), WINDOW)


func _tower(c: InkCanvas, groups: Array[InkCanvas], foot: Vector2, w: float, h: float, spire: float) -> void:
	var ink := Color(0.08, 0.1, 0.22)
	var top := foot + Vector2(0, -h)
	_p._cel(c, PackedVector2Array([foot + Vector2(-w * 0.5, 0), top + Vector2(-w * 0.5, 0), top + Vector2(w * 0.5, 0), foot + Vector2(w * 0.5, 0)]),
		CITY_STONE, CITY_LIT, Vector2(2.5, 0), ink, 1.2)
	_p._cel(c, PackedVector2Array([top + Vector2(-w * 0.5 - 3, 2), top + Vector2(0, -spire), top + Vector2(w * 0.5 + 3, 2)]), CITY_ROOF, CITY_LIT, Vector2(2.5, 0), ink, 1.2)
	c.line(PackedVector2Array([top + Vector2(0, -spire), top + Vector2(0, -spire - 7)]), ink, 1.0)
	c.poly(PackedVector2Array([top + Vector2(0, -spire - 7), top + Vector2(6, -spire - 5), top + Vector2(0, -spire - 3)]), Color(0.75, 0.25, 0.25))
	var y := 8.0
	while y < h - 6.0:
		if _p._rng.randf() < 0.75:
			var at := top + Vector2(-1.2, y)
			groups[_p._rng.randi() % groups.size()].poly(PackedVector2Array([at, at + Vector2(2.4, 0), at + Vector2(2.4, 3.6), at + Vector2(0, 3.6)]), WINDOW)
		y += _p._rng.randf_range(10.0, 16.0)


func _keep(c: InkCanvas, groups: Array[InkCanvas], foot: Vector2, w: float, h: float, roof: float) -> void:
	var ink := Color(0.08, 0.1, 0.22)
	var top := foot + Vector2(0, -h)
	_p._cel(c, PackedVector2Array([foot + Vector2(-w * 0.5, 0), top + Vector2(-w * 0.5, 0), top + Vector2(w * 0.5, 0), foot + Vector2(w * 0.5, 0)]),
		CITY_STONE, CITY_LIT, Vector2(3, 0), ink, 1.4)
	_p._cel(c, PackedVector2Array([top + Vector2(-w * 0.5 - 4, 2), top + Vector2(-w * 0.2, -roof), top + Vector2(w * 0.2, -roof), top + Vector2(w * 0.5 + 4, 2)]),
		CITY_ROOF, CITY_LIT, Vector2(3, 0), ink, 1.4)
	for row in 3:
		for col in 5:
			if _p._rng.randf() < 0.7:
				var at := top + Vector2(-w * 0.5 + 6.0 + col * (w - 12.0) / 4.0, 10.0 + row * 16.0)
				groups[(row + col) % groups.size()].poly(PackedVector2Array([at, at + Vector2(2.6, 0), at + Vector2(2.6, 5), at + Vector2(0, 5)]), WINDOW)
	# A great arched window glowing in the hall.
	var hall := top + Vector2(0, h * 0.62)
	groups[0].poly(PackedVector2Array([hall + Vector2(-4, 8), hall + Vector2(-4, 0), hall + Vector2(0, -5), hall + Vector2(4, 0), hall + Vector2(4, 8)]), WINDOW)


func _great_tower(c: InkCanvas, groups: Array[InkCanvas], l: Node2D) -> void:
	var ink := Color(0.08, 0.1, 0.22)
	var foot := Vector2(TOWER_X, _mound_y(TOWER_X) + 8.0)
	var neck := Vector2(TOWER_X, TOWER_TOP + 40.0)
	var pts := PackedVector2Array([foot + Vector2(-11, 0), Vector2(TOWER_X - 7, neck.y + 40), neck + Vector2(-4, 0), neck + Vector2(4, 0), Vector2(TOWER_X + 7, neck.y + 40), foot + Vector2(11, 0)])
	_p._cel(c, pts, CITY_STONE.lerp(CITY_LIT, 0.25), CITY_LIT.lerp(Color.WHITE, 0.2), Vector2(2.5, 0), ink, 1.2)
	for y in [neck.y + 40.0, neck.y + 100.0, foot.y - 50.0]:
		var hw := lerpf(4.0, 11.0, (y - neck.y) / (foot.y - neck.y)) + 4.0
		_p._cel(c, PackedVector2Array([Vector2(TOWER_X - hw, y), Vector2(TOWER_X + hw, y), Vector2(TOWER_X + hw - 2, y + 4), Vector2(TOWER_X - hw + 2, y + 4)]), CITY_ROOF, CITY_LIT, Vector2(1.5, 0), ink, 1.0)
	for side in [-1.0, 1.0]:  # a crown of fins cradling the crystal
		c.inked(PackedVector2Array([neck + Vector2(side * 3, 0), neck + Vector2(side * 12, -15), neck + Vector2(side * 7, -22), neck + Vector2(side * 2, -7)]), CITY_ROOF, ink, 1.0)
	var y2 := neck.y + 16.0
	while y2 < foot.y - 10.0:
		var at := Vector2(TOWER_X - 1.0, y2)
		groups[int(y2) % groups.size()].poly(PackedVector2Array([at, at + Vector2(2, 0), at + Vector2(2, 3.4), at + Vector2(0, 3.4)]), CRYSTAL.lerp(WINDOW, 0.6))
		y2 += 14.0
	# The crystal, floating above the crown, with its halo; light pools on the tower.
	var cr := Vector2(TOWER_X, TOWER_TOP)
	for g in [[170.0, 0.16, 1.0], [62.0, 0.4, 1.0], [24.0, 0.8, 1.0], [40.0, 0.3, 2.6]]:
		var s := _glow(l, cr + Vector2(0, (g[2] - 1.0) * 30.0), g[0], CRYSTAL, g[1], 1.0 / g[2] if g[2] > 1.0 else 1.0)
		if g[2] > 1.0:
			s.scale = Vector2(s.scale.x * 0.25, s.scale.y * g[2])
		s.set_meta("base", g[1])
		_crystal.append(s)
	var gem := InkCanvas.new()
	gem.inked(PackedVector2Array([cr + Vector2(0, -16), cr + Vector2(7.5, -2), cr + Vector2(0, 15), cr + Vector2(-7.5, -2)]), Color(0.72, 1.0, 1.0), ink, 1.4)
	gem.poly(PackedVector2Array([cr + Vector2(0, -16), cr + Vector2(0, 15), cr + Vector2(-7.5, -2)]), Color(0.36, 0.82, 0.96))
	gem.disc(cr + Vector2(-2, -5), 1.6, Color.WHITE)
	l.add_child(gem)


# --- Valley ----------------------------------------------------------------------------

func _paint_valley(l: Node2D) -> void:
	var top := HORIZON_Y + 6.0
	l.add_child(_p._gradient_rect(Rect2(-100, top, W + 200, H + 60 - top),
		[Color(0.3, 0.28, 0.52), Color(0.16, 0.16, 0.34), Color(0.09, 0.1, 0.22), Color(0.05, 0.06, 0.15)], [0.0, 0.2, 0.5, 1.0]))
	var hills := InkCanvas.new()  # low hills on the far side of the valley
	_p._paint_mountains(hills, -100.0, W + 100.0, top + 28.0, 36.0, Color(0.24, 0.23, 0.46), Color(0.4, 0.4, 0.7), Color(0, 0, 0, 0))
	l.add_child(hills)
	l.add_child(_mist(top + 24.0, 0.32, 26.0))
	_paint_river(l)
	# Copses at every distance: small and hazy far off, larger and darker near.
	var bands := [[top + 40.0, 2.4, 0.0], [top + 58.0, 3.0, 0.15], [top + 84.0, 3.8, 0.3], [top + 118.0, 4.8, 0.45], [top + 160.0, 6.0, 0.6], [top + 214.0, 7.5, 0.8]]
	for b in bands:
		var f := InkCanvas.new()
		var col := Color(0.2, 0.2, 0.4).lerp(Color(0.04, 0.05, 0.12), b[2])
		_forest(f, b[0], b[1], col, 0.25 - b[2] * 0.2)
		l.add_child(f)
	var road := InkCanvas.new()
	var rp := _spline([Vector2(-20, 690), Vector2(100, 650), Vector2(220, 620), Vector2(330, 600), Vector2(CITY_AT.x - 90, CITY_AT.y + 8)], 6)
	road.line(rp, Color(0.24, 0.26, 0.44, 0.7), 1.6)
	for i in range(3, rp.size() - 2, 3):
		road.disc(rp[i] + Vector2(0, -1.5), 0.9, WINDOW)
	l.add_child(road)
	l.add_child(_mist(top + 120.0, 0.22, 40.0))
	# The valley's left wall: a dark spur falling away toward the bottom left corner.
	var ridge := InkCanvas.new()
	var rp2 := PackedVector2Array()
	for i in 17:
		var u := i / 16.0
		rp2.append(Vector2(lerpf(-80.0, 300.0, u), lerpf(560.0, H + 30.0, pow(u, 1.6)) + sin(u * 11.0) * 5.0))
	rp2.append(Vector2(-80, H + 60))
	_p._cel(ridge, rp2, Color(0.045, 0.05, 0.13), Color(0.2, 0.24, 0.45), Vector2(3, 2), Color(0, 0, 0, 0), 0.0)
	l.add_child(ridge)
	l.add_child(_mist(H - 10.0, 0.22, 50.0))


func _river_x(y: float) -> float:
	if y <= RIVER[0].y:
		return RIVER[0].x
	for i in RIVER.size() - 1:
		var a: Vector2 = RIVER[i]
		var b: Vector2 = RIVER[i + 1]
		if y <= b.y:
			return lerpf(a.x, b.x, clampf((y - a.y) / (b.y - a.y), 0.0, 1.0))
	return RIVER[-1].x


func _paint_river(l: Node2D) -> void:
	var c := InkCanvas.new()
	var path := _spline(RIVER, 10)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in path.size():
		var d := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var nrm := d.orthogonal()
		var w := lerpf(1.2, 14.0, pow(clampf((path[i].y - HORIZON_Y) / (H - HORIZON_Y), 0.0, 1.0), 1.4))
		left.append(path[i] + nrm * w)
		right.append(path[i] - nrm * w)
	var back := right.duplicate()
	back.reverse()
	c.poly(left + back, Color(0.24, 0.26, 0.5))
	var inner := PackedVector2Array()
	for i in path.size():
		inner.append(path[i].lerp(left[i], 0.4))
	for i in range(path.size() - 1, -1, -1):
		inner.append(path[i].lerp(right[i], 0.3))
	c.poly(inner, Color(0.42, 0.46, 0.76))
	for i in 18:
		var k := _p._rng.randi_range(path.size() / 3, path.size() - 2)
		var at := path[k].lerp(left[k], _p._rng.randf_range(-0.6, 0.6))
		c.line(PackedVector2Array([at, at + Vector2(_p._rng.randf_range(2.0, 5.0), 0)]), Color(WINDOW, 0.55) if i % 3 == 0 else Color(0.9, 0.93, 1.0, 0.55), 1.0)
	l.add_child(c)


func _mist(y: float, alpha: float, half: float) -> Node2D:
	var holder := Node2D.new()
	var c := Color(_p.MIST, 0.0)
	holder.add_child(_p._gradient_rect(Rect2(-160, y - half, W + 320, half * 2.0), [c, Color(_p.MIST, alpha), c], [0.0, 0.5, 1.0]))
	return holder


## Darkens the left side a touch, under the menu.
func _add_scrim() -> void:
	var gt := GradientTexture2D.new()
	gt.width = 256
	gt.height = 4
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0.01, 0.015, 0.05, 0.42), Color(0.01, 0.015, 0.05, 0.2), Color(0.01, 0.015, 0.05, 0.0)])
	gt.gradient = g
	var t := TextureRect.new()
	t.texture = gt
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.position = Vector2(-80, -40)
	t.size = Vector2(700, H + 80)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)


# --- Hilltop, tree -------------------------------------------------------------------

func _ground_y(x: float) -> float:
	var u := clampf((x - EDGE_X) / 120.0, 0.0, 1.0)
	return lerpf(646.0, 624.0, sqrt(u)) + sin(x * 0.05) * 1.2 - maxf(0.0, x - 980.0) * 0.03


func _paint_hill(l: Node2D) -> void:
	var c := InkCanvas.new()
	# Cliff face: the rock drops away under the edge, far down out of frame.
	var face := PackedVector2Array([Vector2(EDGE_X, _ground_y(EDGE_X)), Vector2(EDGE_X + 30, _ground_y(EDGE_X + 30) + 4), Vector2(W + 80, 660),
		Vector2(W + 80, H + 140)])
	for pt in _cliff_edge(0.0):
		face.append(pt)
	_p._cel(c, face, Color(0.05, 0.055, 0.12), Color(0.26, 0.3, 0.52), Vector2(6, 0), _p.OUTLINE, 2.6)
	for k in 7:  # vertical cracks and ledges in the rock
		var x0 := EDGE_X - 10.0 + k * 22.0
		var crack := PackedVector2Array([Vector2(x0, 680 + k * 3), Vector2(x0 - 8, 730 + k * 5), Vector2(x0 - 4, 790)])
		c.line(crack, Color(0.01, 0.012, 0.03, 0.9), 2.0)
		c.line(_offset_path(crack, -4.0, -4.0), Color(0.3, 0.34, 0.58, 0.35), 1.2)
	var top := PackedVector2Array()
	var x := EDGE_X
	while x <= W + 80.0:
		top.append(Vector2(x, _ground_y(x)))
		x += 8.0
	var body := top.duplicate()
	body.append(Vector2(W + 80, H + 140))
	for pt in _cliff_edge(14.0):
		body.append(pt)
	_p._cel(c, body, GROUND, GROUND_LIT, Vector2(4, 3), _p.OUTLINE, 2.4)
	# The front of the ledge falls into a dark rock face below its grassy top.
	c.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW  # the shading below stays on the rock
	var shade := _p._gradient_rect(Rect2(EDGE_X - 220, 652, W - EDGE_X + 320, 130), [Color(0.01, 0.01, 0.04, 0.0), Color(0.01, 0.01, 0.04, 0.75), Color(0.01, 0.01, 0.04, 0.9)], [0.0, 0.35, 1.0])
	c.add_child(shade)
	var cracks := InkCanvas.new()
	for k in 9:
		var x0 := EDGE_X + 10.0 + k * 62.0 + _p._rng.randf_range(-12.0, 12.0)
		var crack := PackedVector2Array([Vector2(x0, 672 + k % 3 * 6), Vector2(x0 - 6, 720), Vector2(x0 - 2, 790)])
		cracks.line(crack, Color(0.0, 0.0, 0.02, 0.9), 2.0)
		cracks.line(_offset_path(crack, -4.0, -4.0), Color(0.3, 0.34, 0.58, 0.25), 1.2)
	c.add_child(cracks)
	x = EDGE_X + 10.0
	while x < W:
		if absf(x - FIRE_POS.x) > 64.0:
			_p._tuft(c, Vector2(x, _ground_y(x) + 2.0), _p._rng.randf_range(7.0, 15.0), Color(0.035, 0.055, 0.11))
		x += _p._rng.randf_range(14.0, 34.0)
	for k in 16:
		var at := Vector2(_p._rng.randf_range(EDGE_X + 40.0, 1240.0), 0.0)
		at.y = _ground_y(at.x) + _p._rng.randf_range(14.0, 50.0)
		if at.distance_to(FIRE_POS) > 80.0:
			_p._tuft(c, at, _p._rng.randf_range(8.0, 16.0), Color(0.03, 0.045, 0.09))
	for spec in [[Vector2(EDGE_X + 22, 640), 9.0], [Vector2(905, 664), 8.0], [Vector2(700, 662), 6.0]]:
		_stone(c, spec[0], spec[1])
	l.add_child(c)


## The cliff's left silhouette from the bottom of the frame up to the ledge's edge:
## broken rock steps that widen toward the base. `inset` moves it right.
func _cliff_edge(inset: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var steps := [[H + 140.0, -150.0], [840.0, -118.0], [812.0, -104.0], [800.0, -84.0], [772.0, -78.0], [756.0, -56.0],
		[734.0, -50.0], [716.0, -34.0], [696.0, -28.0], [680.0, -14.0], [664.0, -8.0]]
	for st in steps:
		pts.append(Vector2(EDGE_X + st[1] + inset, st[0]))
	return pts


func _stone(c: InkCanvas, at: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 9:
		var a := PI + PI * i / 8.0
		pts.append(at + Vector2(cos(a) * r * 1.3, sin(a) * r * (0.75 + 0.15 * sin(i * 2.3))))
	_p._cel(c, pts, Color(0.09, 0.1, 0.17), Color(0.3, 0.34, 0.5), Vector2(2, 2), _p.OUTLINE, 1.6)


func _paint_tree(l: Node2D) -> void:
	var c := InkCanvas.new()
	c.name = "Tree"
	var ink := _p.OUTLINE
	# Limbs: one great bough sweeping left over the scene, others climbing out of frame.
	var limbs := [
		[[Vector2(1150, 250), Vector2(1110, 190), Vector2(1040, 140), Vector2(950, 104), Vector2(860, 76), Vector2(770, 52)], 66.0, 10.0],
		[[Vector2(1010, 132), Vector2(970, 150), Vector2(930, 156)], 16.0, 5.0],
		[[Vector2(890, 88), Vector2(850, 108), Vector2(822, 116)], 12.0, 4.0],
		[[Vector2(1200, 240), Vector2(1190, 120), Vector2(1214, -40)], 96.0, 60.0],
	]
	for lb in limbs:
		var path := _spline(lb[0], 6)
		c.stroke(path, lb[1] + 6.0, lb[2] + 5.0, ink)
		c.stroke(path, lb[1], lb[2], BARK)
		c.line(_offset_path(path, -lb[1] * 0.4, -lb[2] * 0.4), Color(BARK_LIT, 0.6), 1.8)
	# Trunk: a gnarled left contour (his back rests on it); the rest runs off frame.
	var left := _spline(_trunk_contour(), 6)
	var trunk := left.duplicate()
	trunk.append(Vector2(W + 80, 140))
	trunk.append(Vector2(W + 80, 700))
	_p._cel(c, trunk, BARK, BARK_LIT, Vector2(5, 0), ink, 3.0)
	# Bark: long twisting furrows, a burl and a knot hollow.
	for k in 8:
		var x0 := TREE_X + 18.0 + k * 19.0
		var furrow := []
		for j in 9:
			var y := 640.0 - j * 62.0
			furrow.append(Vector2(x0 + sin(j * 0.8 + k * 1.7) * 9.0 - (640.0 - y) * 0.06 + (640.0 - y) * 0.01 * (k - 2), y))
		c.line(_spline(furrow, 4), Color(0.015, 0.015, 0.035, 0.9), 2.6 - k * 0.15)
		c.line(_offset_path(_spline(furrow, 4), 5.0, 5.0), Color(BARK_LIT, 0.22), 1.2)
	var knot := Vector2(TREE_X + 70, 330)
	c.poly(_ellipse(knot, 12, 19, 16), Color(0.01, 0.01, 0.025))
	c.line(_ellipse(knot + Vector2(-2, 0), 15, 22, 16), Color(BARK_LIT, 0.5), 1.8)
	# Roots spreading over the ground around him.
	for r in _roots():
		var path := _spline(r[0], 6)
		c.stroke(path, r[1] + 5.0, r[2] + 4.0, ink)
		c.stroke(path, r[1], r[2], BARK)
		c.line(_offset_path(path, -r[1] * 0.35, -r[2] * 0.35), Color(BARK_LIT, 0.55), 1.4)
	# Firelight washing up the trunk's fire-facing side (clipped to the tree).
	var wash := _glow(c, Vector2(TREE_X + 10.0, 500.0), 190.0, FIRE, 0.4, 1.5)
	wash.material = Painter.additive()
	_fire_glows.append(wash)
	_fire_glow_base.append(0.4)
	c.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	# Soft contact shadow where he sits.
	c.poly(_ellipse(HERO_SEAT + Vector2(-40, 2), 120, 8, 20), Color(0.0, 0.0, 0.02, 0.5))
	l.add_child(c)


func _trunk_pt(y: float, dx := 0.0) -> Vector2:
	return Vector2(TREE_X + dx + (616.0 - y) * -0.05, y)


static func _ellipse(at: Vector2, rx: float, ry: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(at + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## The path moved sideways (toward its left normal), from w0 at the start to w1 at the end.
static func _offset_path(path: PackedVector2Array, w0: float, w1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := path.size()
	for i in n:
		var d := (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		out.append(path[i] + d.orthogonal() * lerpf(w0, w1, float(i) / (n - 1)) * 0.5)
	return out


func _paint_canopy(l: Node2D) -> void:
	var c := InkCanvas.new()
	c.name = "Canopy"
	var rng := _p._rng
	var clusters := [
		[Vector2(1250, 40), 140.0, 80.0], [Vector2(1110, 24), 120.0, 64.0], [Vector2(980, 14), 104.0, 50.0], [Vector2(866, 6), 84.0, 36.0],
		[Vector2(784, 0), 52.0, 26.0], [Vector2(1190, 120), 96.0, 52.0], [Vector2(1060, 96), 84.0, 40.0], [Vector2(950, 74), 64.0, 30.0],
		[Vector2(1250, 170), 50.0, 40.0], [Vector2(1000, 128), 44.0, 22.0], [Vector2(1120, 150), 50.0, 26.0],
	]
	var puffs: Array = []  # [centre, radius, variant]
	for cl in clusters:
		var at: Vector2 = cl[0]
		var rx: float = cl[1]
		var ry: float = cl[2]
		var count := int(rx / 15.0) + 2
		for k in count:
			var o := Vector2(rng.randf_range(-rx, rx), rng.randf_range(-ry * 0.6, ry * 0.7))
			if (o.x / rx) * (o.x / rx) + (o.y / ry) * (o.y / ry) > 1.0:
				o *= 0.6
			puffs.append([at + o, rng.randf_range(0.34, 0.5) * (rx + ry) * 0.5, rng.randi()])
	puffs.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	for pf in puffs:
		c.poly(_scallop(pf[0], pf[1] + 3.0, pf[2]), _p.OUTLINE)
	# Back to front (top to bottom): each clump's lit lip, then its body over it.
	for pf in puffs:
		c.poly(_scallop(pf[0] + Vector2(-1.0, -3.0), pf[1], pf[2]), FOLIAGE_LIT)
		c.poly(_scallop(pf[0] + Vector2(0.5, 0.5), pf[1] * 0.96, pf[2]), FOLIAGE)
		c.poly(_scallop(pf[0] + Vector2(2.0, pf[1] * 0.35), pf[1] * 0.6, pf[2] + 3), FOLIAGE.darkened(0.35))
	for k in 46:  # scattered lit leaves on the upper halves
		var pf: Array = puffs[rng.randi() % puffs.size()]
		var at: Vector2 = pf[0] + Vector2(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.85, -0.2)) * pf[1]
		c.poly(_leaf(at, rng.randf_range(2.6, 4.2), rng.randf_range(-0.8, 0.8)), FOLIAGE_LIT.lerp(Color(0.5, 0.6, 0.85), rng.randf() * 0.5))
	for k in 12:  # hanging leaf strands
		var x := rng.randf_range(990.0, 1250.0)
		var y0 := 80.0 + (x - 820.0) * 0.16 + rng.randf_range(0.0, 36.0)
		var ln := rng.randf_range(18.0, 50.0)
		var strand := PackedVector2Array([Vector2(x, y0), Vector2(x - 3, y0 + ln * 0.5), Vector2(x - 1, y0 + ln)])
		c.line(strand, _p.OUTLINE, 1.6)
		for j in 4:
			var at := strand[0].lerp(strand[2], (j + 1) / 4.5)
			c.poly(_leaf(at, 4.0, 0.5 if j % 2 == 0 else -0.5), FOLIAGE.lerp(FOLIAGE_LIT, 0.5))
	l.add_child(c)
	# Firelight catching the underside of the lowest clumps.
	var warm := InkCanvas.new()
	warm.material = Painter.additive()
	for pf in puffs:
		var p: Vector2 = pf[0]
		var d := p.distance_to(FIRE_POS)
		if p.y > 70.0 and d < 640.0:
			warm.poly(_scallop(p + Vector2(0, pf[1] * 0.5), pf[1] * 0.45, pf[2]), Color(FIRE, 0.14 * (1.0 - d / 640.0)))
	l.add_child(warm)
	_warm_leaves = warm




# --- Campfire and its light -------------------------------------------------------------

func _add_fire_light(l: Node2D) -> void:
	# Light pooled on the ground and in the air around the fire (additive, flickering).
	for spec in [[FIRE_POS + Vector2(30, 6), 330.0, 0.5, 0.24], [FIRE_POS + Vector2(60, -40), 440.0, 0.17, 0.75], [FIRE_POS + Vector2(0, -26), 130.0, 0.38, 1.0]]:
		var s := _glow(l, spec[0], spec[1], FIRE, spec[2], spec[3])
		_fire_glows.append(s)
		_fire_glow_base.append(spec[2])
	# Warm edges on everything that faces the fire: trunk, roots, stones, ground crest.
	_firelit = InkCanvas.new()
	_firelit.material = Painter.additive()
	var c := _firelit as InkCanvas
	var edge := _spline(_trunk_contour().slice(1, 8), 6)
	c.line(_offset_path(edge, -5.0, -3.0), Color(FIRE_HOT, 0.6), 2.6)
	for r in _roots():
		c.line(_offset_path(_spline(r[0], 6), -r[1] * 0.3, -r[2] * 0.3), Color(FIRE_HOT, 0.45), 2.0)
	var crest := PackedVector2Array()
	var x := FIRE_POS.x - 260.0
	while x < FIRE_POS.x + 300.0:
		crest.append(Vector2(x, _ground_y(x) + 1.5))
		x += 8.0
	c.line(crest, Color(FIRE, 0.3), 2.0)
	l.add_child(_firelit)


func _add_fire(l: Node2D) -> void:
	var c := InkCanvas.new()
	c.name = "Campfire"
	var f := FIRE_POS
	# Ash bed and the back half of the stone ring.
	c.poly(_ellipse(f + Vector2(0, 4), 46, 11, 20), Color(0.05, 0.03, 0.04))
	var ring := []
	for i in 11:
		var a := TAU * i / 11.0 + 0.2
		ring.append([f + Vector2(cos(a) * 48.0, 6.0 + sin(a) * 12.0), sin(a)])
	for st in ring:
		if st[1] < 0.0:
			_fire_stone(c, st[0], 9.0, st[1])
	# Logs: a crossed pile, ends glowing.
	for lg in [[Vector2(-34, 6), Vector2(26, -12)], [Vector2(30, 8), Vector2(-22, -14)], [Vector2(-12, 10), Vector2(8, -22)]]:
		var a: Vector2 = f + lg[0]
		var b: Vector2 = f + lg[1]
		c.stroke(PackedVector2Array([a, a.lerp(b, 0.5), b]), 13.0, 10.0, _p.OUTLINE)
		c.stroke(PackedVector2Array([a, a.lerp(b, 0.5), b]), 10.0, 7.0, Color(0.2, 0.12, 0.1))
		c.line(PackedVector2Array([a + Vector2(0, -3), b + Vector2(0, -3)]), Color(0.9, 0.42, 0.16, 0.8), 1.6)
		c.disc(a, 4.2, Color(0.95, 0.45, 0.15))
		c.disc(a, 2.0, Color(1.0, 0.85, 0.5))
	l.add_child(c)
	var coals := Node2D.new()
	l.add_child(coals)
	var s := _glow(coals, f + Vector2(0, -2), 40.0, Color(1.0, 0.45, 0.15), 0.8, 0.5)
	_fire_glows.append(s)
	_fire_glow_base.append(0.8)
	# Flames: one main tongue and two smaller ones, each with its own noise seed.
	for spec in [[Vector2(-15, 3), 0.66, 3.7], [Vector2(17, 3), 0.6, 7.1], [Vector2(0, 0), 1.0, 0.0]]:
		var q := ColorRect.new()
		var size: Vector2 = FIRE_SIZE * float(spec[1])
		q.size = size
		q.position = f + spec[0] - Vector2(size.x * 0.5, size.y - 6.0)
		q.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = load(FLAME_SHADER)
		m.set_shader_parameter("seed", spec[2])
		m.set_shader_parameter("speed", 1.0 + float(spec[2]) * 0.05)
		q.material = m
		l.add_child(q)
		_flames.append(q)
	var front := InkCanvas.new()
	for st in ring:
		if st[1] >= 0.0:
			_fire_stone(front, st[0], 10.0, st[1])
	l.add_child(front)


func _fire_stone(c: InkCanvas, at: Vector2, r: float, depth: float) -> void:
	var pts := _ellipse(at, r * 1.1, r * 0.7, 10)
	_p._cel(c, pts, Color(0.1, 0.09, 0.12), Color(0.3, 0.32, 0.46), Vector2(2, 2), _p.OUTLINE, 1.6)
	# Inner face lit by the fire: the side toward the ring's centre.
	var toward := (FIRE_POS - at).normalized()
	c.disc(at + toward * r * 0.45 + Vector2(0, -r * 0.15), r * 0.42, Color(0.95, 0.5, 0.22, 0.85 if depth < 0.0 else 0.55))


func _add_particles(l: Node2D) -> void:
	# Embers: sparks leap out of the fire and curl away on the warm air.
	var em := CPUParticles2D.new()
	em.name = "Embers"
	em.texture = Painter.glow_texture()
	em.material = Painter.additive()
	em.amount = 46
	em.lifetime = 2.6
	em.preprocess = 3.0
	em.position = FIRE_POS + Vector2(0, -30)
	em.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	em.emission_rect_extents = Vector2(22, 10)
	em.direction = Vector2(0, -1)
	em.spread = 22.0
	em.gravity = Vector2(-6, -26)
	em.initial_velocity_min = 30.0
	em.initial_velocity_max = 85.0
	em.damping_min = 6.0
	em.damping_max = 14.0
	em.tangential_accel_min = -28.0
	em.tangential_accel_max = 28.0
	em.scale_amount_min = 0.035
	em.scale_amount_max = 0.085
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.1, 0.5, 1.0])
	ramp.colors = PackedColorArray([Color(1.0, 0.95, 0.7, 0.0), Color(1.0, 0.85, 0.5, 1.0), Color(1.0, 0.5, 0.18, 0.85), Color(0.8, 0.2, 0.08, 0.0)])
	em.color_ramp = ramp
	l.add_child(em)
	# Smoke: soft, cool-grey puffs rising and widening, drifting with the breeze.
	var sm := CPUParticles2D.new()
	sm.name = "Smoke"
	sm.texture = Painter.glow_texture()
	sm.amount = 18
	sm.lifetime = 7.0
	sm.preprocess = 7.0
	sm.position = FIRE_POS + Vector2(0, -80)
	sm.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	sm.emission_rect_extents = Vector2(10, 6)
	sm.direction = Vector2(-0.2, -1)
	sm.spread = 12.0
	sm.gravity = Vector2(-5, -4)
	sm.initial_velocity_min = 16.0
	sm.initial_velocity_max = 26.0
	sm.scale_amount_min = 0.4
	sm.scale_amount_max = 0.7
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.6))
	sm.scale_amount_curve = grow
	var sramp := Gradient.new()
	sramp.offsets = PackedFloat32Array([0.0, 0.15, 0.6, 1.0])
	sramp.colors = PackedColorArray([Color(0.5, 0.45, 0.5, 0.0), Color(0.45, 0.46, 0.6, 0.16), Color(0.36, 0.42, 0.62, 0.1), Color(0.3, 0.36, 0.56, 0.0)])
	sm.color_ramp = sramp
	l.add_child(sm)
	# Leaves loosed from the canopy, drifting down across the scene.
	var leaves: CPUParticles2D = _p._petals(Vector2(1000, 60), Vector2(260, 60), 16, 1.0)
	leaves.color = Color(0.62, 0.72, 0.95)
	leaves.direction = Vector2(-1, 0.4)
	leaves.gravity = Vector2(-6, 12)
	leaves.initial_velocity_min = 20.0
	leaves.initial_velocity_max = 50.0
	leaves.lifetime = 14.0
	leaves.preprocess = 14.0
	leaves.z_index = 0
	l.add_child(leaves)
	# Spirit motes: tiny cyan lights hanging in the air on the hill and over the valley.
	var motes: CPUParticles2D = _p._fireflies(Vector2(900, 520), Vector2(280, 80), 18)
	motes.color = Color(0.6, 0.92, 1.0)
	motes.z_index = 0
	l.add_child(motes)
	# Sky lanterns rising from the city (far layer drift is close enough at this depth).
	var lan := CPUParticles2D.new()
	lan.name = "SkyLanterns"
	lan.texture = Painter.glow_texture()
	lan.material = Painter.additive()
	lan.amount = 26
	lan.lifetime = 40.0
	lan.preprocess = 40.0
	lan.position = Vector2(CITY_X, CITY_BASE - 30)
	lan.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	lan.emission_rect_extents = Vector2(240, 20)
	lan.direction = Vector2(0, -1)
	lan.spread = 15.0
	lan.gravity = Vector2(-0.4, -0.3)
	lan.initial_velocity_min = 4.0
	lan.initial_velocity_max = 8.0
	lan.tangential_accel_min = -0.4
	lan.tangential_accel_max = 0.4
	lan.scale_amount_min = 0.04
	lan.scale_amount_max = 0.075
	var lramp := Gradient.new()
	lramp.offsets = PackedFloat32Array([0.0, 0.08, 0.7, 1.0])
	lramp.colors = PackedColorArray([Color(1, 0.8, 0.5, 0.0), Color(1, 0.8, 0.5, 1.0), Color(1, 0.7, 0.4, 0.7), Color(1, 0.6, 0.3, 0.0)])
	lan.color_ramp = lramp
	if _city:
		_city.add_child(lan)


# --- Hero ------------------------------------------------------------------------------

func _add_hero(l: Node2D) -> void:
	var text := FileAccess.get_file_as_string(HERO_MANIFEST)
	var m = JSON.parse_string(text) if text != "" else null
	if not m is Dictionary or not m.get("anims", {}).has(HERO_CLIP):
		push_warning("title_campfire: cannot read %s" % HERO_MANIFEST)
		return
	var side: String = HERO_SIDE if HERO_SIDE in m.get("sides", []) else String(m["sides"][0])
	var tex := _load_texture(HERO_MANIFEST.get_base_dir().path_join(side + "/" + HERO_CLIP + ".png"))
	if tex == null:
		return
	var a: Dictionary = m["anims"][HERO_CLIP]
	var anchor: Array = m["anchor"][side]
	var s := float(m.get("scale", 1.0)) * HERO_HEIGHT_SCALE
	_hero_anim = {"frames": int(a["frames"]), "columns": int(a["columns"]), "fps": float(a["fps"])}
	_hero = Sprite2D.new()
	_hero.name = "Hero"
	_hero.texture = tex
	_hero.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_hero.centered = false
	_hero.hframes = int(a["columns"])
	_hero.vframes = ceili(float(a["frames"]) / float(a["columns"]))
	_hero.offset = -Vector2(float(anchor[0]), float(anchor[1]))
	_hero.position = HERO_SEAT
	_hero.scale = Vector2(s, s)
	# His shadow thrown by the fire onto the trunk behind him (clipped to the trunk).
	var tree: Node = l.get_node_or_null("Tree")
	if tree:
		(tree as CanvasItem).clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		_hero_shadow = Sprite2D.new()
		_hero_shadow.texture = tex
		_hero_shadow.centered = false
		_hero_shadow.hframes = _hero.hframes
		_hero_shadow.vframes = _hero.vframes
		_hero_shadow.offset = _hero.offset
		_hero_shadow.position = HERO_SEAT + Vector2(34, 6)
		_hero_shadow.scale = Vector2(s * 1.12, s * 1.1)
		_hero_shadow.skew = -0.12
		_hero_shadow.modulate = Color(0, 0, 0, 0.3)
		_hero_shadow.self_modulate = Color(0.0, 0.0, 0.02)
		tree.add_child(_hero_shadow)
	_hero_mat = ShaderMaterial.new()
	_hero_mat.shader = load(HERO_SHADER)
	_hero_mat.set_shader_parameter("fire_fill", HERO_FIRE_FILL)
	_hero_mat.set_shader_parameter("fire_rim", HERO_FIRE_RIM)
	_hero_mat.set_shader_parameter("fire_rim_width", 7.0)
	_hero_mat.set_shader_parameter("moon_rim", 0.7)
	_hero_mat.set_shader_parameter("hair_rect", HERO_HAIR_RECT)
	_hero_mat.set_shader_parameter("hair_wave", HERO_HAIR_WAVE)
	_hero_mat.set_shader_parameter("grid", Vector2(_hero.hframes, _hero.vframes))
	_hero.material = _hero_mat
	l.add_child(_hero)
	_step_hero()


## Picks the frame for the clock and the crossfade toward the next one.
func _step_hero() -> void:
	if _hero == null or _hero_anim.is_empty():
		return
	var n: int = _hero_anim["frames"]
	var cols: int = _hero_anim["columns"]
	var t := _clock * float(_hero_anim["fps"])
	var f := int(floor(t)) % n
	var g := (f + 1) % n
	_hero.frame = f
	var rows := float(_hero.vframes)
	_hero_mat.set_shader_parameter("next_step", Vector2(float(g % cols - f % cols) / cols, float(floori(float(g) / cols) - floori(float(f) / cols)) / rows))
	_hero_mat.set_shader_parameter("blend", t - floor(t))
	# Fire position in the sprite's own pixels (what the shader's VERTEX uses).
	_hero_mat.set_shader_parameter("fire_local", (FIRE_POS + Vector2(0, -36) - _hero.position) / _hero.scale)
	_hero_mat.set_shader_parameter("fire_radius", FIRE_REACH / _hero.scale.x)
	if _hero_shadow:
		_hero_shadow.frame = f


func _grade() -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load(SCREEN_SHADER)
	mat.set_shader_parameter("vignette", 1.0)
	rect.material = mat
	return rect


func _forest(c: InkCanvas, y: float, r: float, col: Color, haze: float) -> void:
	var lit := col.lerp(_p.MOONLIT, 0.1 + haze * 0.5)
	var rng := _p._rng
	var x := -80.0 + rng.randf() * 60.0
	while x < W + 80.0:
		var n := rng.randi_range(2, 7)
		var crowns: Array = []
		var jy := rng.randf_range(-2.5, 2.5) * r
		for k in n:
			var cx := x + k * r * 1.1 + rng.randf_range(-1.0, 1.0)
			var cy := y + jy + sin(k * 1.7) * r * 0.5 - r * rng.randf_range(0.5, 1.2)
			if absf(cx - _river_x(cy + r)) < r + 14.0:
				continue
			if absf(cx - CITY_AT.x) < 170.0 and cy < CITY_AT.y + 14.0:
				continue
			crowns.append(Vector2(cx, cy))
		for t in crowns:
			c.disc(t + Vector2(-0.8, -1.0), r, lit)
		for t in crowns:
			c.disc(t + Vector2(0.4, 0.5), r * 0.97, col)
			c.poly(PackedVector2Array([t + Vector2(-r * 0.98, 0), t + Vector2(r * 0.98, 0), t + Vector2(r * 0.7, r * 1.1), t + Vector2(-r * 0.7, r * 1.1)]), col)
		x += n * r * 1.1 + rng.randf_range(r * 6.0, r * 22.0)


func _trunk_contour() -> Array:
	return [Vector2(1040, 634), Vector2(1080, 626), _trunk_pt(600, -30.0), _trunk_pt(540, -24.0), _trunk_pt(470, -10.0), _trunk_pt(400, 6.0),
		_trunk_pt(330, -2.0), _trunk_pt(270, -14.0), Vector2(1080, 214), Vector2(1040, 170)]


func _roots() -> Array:
	return [[[Vector2(1140, 612), Vector2(1100, 628), Vector2(1040, 636), Vector2(980, 640)], 22.0, 4.0],
		[[Vector2(1200, 620), Vector2(1220, 650), Vector2(1270, 668)], 34.0, 12.0],
		[[Vector2(1130, 628), Vector2(1118, 660), Vector2(1140, 694), Vector2(1160, 740)], 28.0, 10.0]]


func _leafy(at: Vector2, r: float, variant: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := clampi(int(r * 0.9), 10, 30)
	for i in n * 2:
		var a := TAU * i / (n * 2) + variant * 0.37
		var k := 1.0 if i % 2 == 0 else 0.86
		pts.append(at + Vector2(cos(a), sin(a) * 0.86) * r * k)
	return pts


func _leaf(at: Vector2, size: float, ang: float) -> PackedVector2Array:
	var t := Transform2D(ang, at)
	return t * PackedVector2Array([Vector2(-size, 0), Vector2(0, -size * 0.45), Vector2(size, 0), Vector2(0, size * 0.45)])


func _soft_cloud(parent: Node2D, at: Vector2, w: float, h: float) -> void:
	var rng := _p._rng
	var to_moon := (MOON_POS - at).normalized()
	var n := int(w / 26.0)
	var blobs: Array = []
	for k in n:
		var u := float(k) / maxf(n - 1, 1)
		var env := sin(u * PI)
		var p := at + Vector2((u - 0.5) * w, -env * h * rng.randf_range(0.2, 0.6) + rng.randf_range(-4.0, 4.0))
		blobs.append([p, h * (0.6 + env * 0.9) * rng.randf_range(0.8, 1.2)])
	for b in blobs:
		var s := _glow(parent, b[0], b[1] * 1.6, Color(0.12, 0.12, 0.3), 0.55, 0.55)
		s.material = null
	for b in blobs:
		var s := _glow(parent, b[0] + to_moon * b[1] * 0.35 + Vector2(0, -b[1] * 0.2), b[1] * 0.9, Color(0.62, 0.62, 0.95), 0.16, 0.5)
		s.material = Painter.additive()


func _scallop(at: Vector2, r: float, variant: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var bumps := 7 + variant % 4
	var phase := float(variant % 97) * 0.13
	for i in 56:
		var a := TAU * i / 56.0
		var k := 0.84 + 0.16 * sqrt(absf(sin(a * bumps * 0.5 + phase)))
		pts.append(at + Vector2(cos(a), sin(a) * 0.82) * r * k)
	return pts
