extends Control

## Title screen art, "anime" set: the hero sits on the edge of a dark cliff outcrop, his
## back to us, looking up at a huge moon over a misty valley. Far below, a vermilion
## torii on a hill with a lantern-lit stair; fireflies in the valley, cherry petals on
## the wind. He is backlit: the moon draws a cool rim on his hair, shoulders and sword.
## Subtle life: slow breathing from the hips, hair and jacket hem stirring, petals.
## Pure decoration: the menu (left third) lives in title.gd.
##
## Swappable art: every image and placement an artist may want to change is here.

# --- Art files (swap these) ----------------------------------------------------------
## Seated, seen-from-behind key art (built by design/hero/sit_back.py).
const HERO_TEXTURE := "res://assets/characters/hero/portrait_back_sitting.png"
## Point of the hero image that rests on the rock (fraction of width / height): the
## middle of the seat line. Breathing pivots here.
const HERO_ANCHOR := Vector2(0.498, 0.807)
## Hair and jacket-hem regions of the hero image (UV x0, y0, x1, y1) for the wind shader.
const HERO_HAIR_RECT := Vector4(0.27, 0.0, 0.7, 0.3)
const HERO_HEM_RECT := Vector4(0.22, 0.68, 0.78, 0.8)
## Optional painted backdrop (1280x720 or larger). When set and present it replaces the
## procedurally painted sky, mountains and valley; cliff, hero and particles stay.
const BACKDROP_TEXTURE := ""
const Painter := preload("res://scripts/art/torii_path_anime.gd")  # shared cel brushes and palette
const KEYART_SHADER := "res://assets/shaders/anime_keyart.gdshader"
const SCREEN_SHADER := "res://assets/shaders/anime_screen.gdshader"

# --- Composition (1280x720 design space) ----------------------------------------------
const W := 1280.0
const H := 720.0
const HERO_SEAT := Vector2(1000, 572)  # where HERO_ANCHOR sits on screen (cliff edge)
const HERO_HEIGHT := 362.0  # on-screen height of the whole hero image
const HERO_FLIP := false
const MOON_POS := Vector2(988, 282)  # he looks up at it: his head is silhouetted on it
const MOON_R := 150.0
const TORII_POS := Vector2(604, 594)  # far below in the valley
const TORII_SCALE := 0.24
const CLIFF_TIP := Vector2(742, 590)  # where the outcrop juts out over the valley
const CLIFF_EDGE_Y := 572.0  # height of the outcrop's far edge where he sits

var _p: Painter  # painter: the level art script, reused for its brushes and palette
var _drift: Array[Node2D] = []
var _stars: Array[Node2D] = []
var _lamps: Array[Sprite2D] = []
var _clock := 0.0
var _hero: Sprite2D
var _hero_scale := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_p = Painter.new()
	_p._rng.seed = 2024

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
		_paint_valley()

	add_child(_p._fireflies(Vector2(560, 630), Vector2(230, 60), 20))
	var far_petals: CPUParticles2D = _p._petals(Vector2(W * 0.55, -20), Vector2(700, 10), 22, 0.55)
	far_petals.modulate = Color(0.78, 0.8, 1.0, 0.6)
	add_child(far_petals)

	var cliff := InkCanvas.new()
	_paint_cliff(cliff)
	add_child(cliff)
	_add_hero()
	var lip := InkCanvas.new()  # grass on the near rock, in front of his hips' shadow
	_paint_cliff_grass(lip)
	add_child(lip)
	var branch := InkCanvas.new()
	_paint_cherry_branch(branch)
	add_child(branch)
	_drift.append(branch)

	# Near petals drift past him on the wind, right to left.
	var petals: CPUParticles2D = _p._petals(Vector2(1240, 160), Vector2(60, 220), 18, 1.2)
	petals.lifetime = 13.0
	petals.preprocess = 13.0
	petals.direction = Vector2(-1, 0.3)
	petals.gravity = Vector2(-4, 9)
	petals.initial_velocity_min = 45.0
	petals.initial_velocity_max = 90.0
	add_child(petals)
	add_child(_grade())
	_p.free()


func _process(delta: float) -> void:
	_clock += delta
	for i in _drift.size():
		_drift[i].position.x = sin(_clock * (0.06 + i * 0.025) + i) * (40.0 if i < _drift.size() - 1 else 4.0)
	for i in _stars.size():
		_stars[i].modulate.a = 0.6 + 0.4 * sin(_clock * (1.1 + i * 0.7) + i * 2.0)
	for i in _lamps.size():
		_lamps[i].modulate.a = 0.5 * (0.85 + 0.1 * sin(_clock * 5.3 + i * 1.9) + 0.05 * sin(_clock * 12.1 + i))
	if _hero:
		# Slow seated breathing: the back rises and widens a touch, pivoting at the hips.
		var b := sin(_clock * 1.5)
		_hero.scale = Vector2(_hero_scale * (1.0 + 0.003 * b) * (-1.0 if HERO_FLIP else 1.0), _hero_scale * (1.0 + 0.007 * b))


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
	push_warning("title_anime: missing art %s" % path)
	return null


# --- Valley --------------------------------------------------------------------------

func _paint_valley() -> void:
	add_child(_p._gradient_rect(Rect2(-200, 0, W + 400, H),
		[_p.SKY_TOP, _p.SKY_MID, Color(0.17, 0.22, 0.45), Color(0.32, 0.39, 0.64)], [0.0, 0.36, 0.68, 1.0]))
	for k in 2:
		var stars := InkCanvas.new()
		_p._paint_stars(stars, Rect2(-100, -10, W + 200, 520), 110)
		add_child(stars)
		_stars.append(stars)
	var glows := Node2D.new()
	add_child(glows)
	_p._glow(glows, MOON_POS, MOON_R * 4.6, _p.MOON_GLOW, 0.32, false)
	_p._glow(glows, MOON_POS, MOON_R * 2.0, _p.MOON_GLOW, 0.4, false)
	var moon := InkCanvas.new()
	_p._paint_moon(moon, MOON_POS, MOON_R)
	add_child(moon)
	var clouds := InkCanvas.new()
	_p._cloud(clouds, Vector2(MOON_POS.x + 120, MOON_POS.y - 92), 230.0, 12.0)
	_p._cloud(clouds, Vector2(300, 92), 520.0, 22.0)
	_p._cloud(clouds, Vector2(1240, 420), 300.0, 18.0)
	add_child(clouds)
	_drift.append(clouds)

	# The valley drops away below the cliff: far ranges sit low, under the horizon haze.
	var far := InkCanvas.new()
	_p._paint_mountains(far, -200.0, W + 200.0, 540.0, 190.0, _p.MOUNT_FAR, _p.MOUNT_FAR.lerp(_p.MOONLIT, 0.34), _p.MOUNT_FAR.lerp(_p.SKY_HAZE, 0.3))
	add_child(far)
	add_child(_mist_band(500.0, 0.5))
	var mid := InkCanvas.new()
	_p._paint_mountains(mid, -200.0, W + 200.0, 610.0, 130.0, _p.MOUNT_MID, _p.MOUNT_MID.lerp(_p.MOONLIT, 0.26), _p.MOUNT_MID.darkened(0.2))
	add_child(mid)
	add_child(_mist_band(575.0, 0.55))

	# The torii's hill with a lantern-lit stair winding up to it.
	var hill := InkCanvas.new()
	var hpts := PackedVector2Array()
	for i in 49:
		var x := lerpf(-160.0, 1000.0, i / 48.0)
		hpts.append(Vector2(x, _hill_y(x)))
	hpts.append(Vector2(1000, H + 40))
	hpts.append(Vector2(-160, H + 40))
	_p._cel(hill, hpts, _p.TREES_FAR, _p.TREES_FAR.lerp(_p.MOONLIT, 0.3), Vector2(5, 3), _p.OUTLINE, 2.0)
	var x := 60.0
	while x < 900.0:
		if absf(x - TORII_POS.x) > 90.0:
			_p._pine(hill, Vector2(x, _hill_y(x) + 14.0), _p._rng.randf_range(40.0, 72.0), _p.TREES_FAR.darkened(0.15), _p.TREES_FAR.lerp(_p.MOONLIT, 0.25))
		x += _p._rng.randf_range(36.0, 80.0)
	add_child(hill)
	var lamps := Node2D.new()
	add_child(lamps)
	_p._glow(lamps, TORII_POS + Vector2(0, -30), 110.0, _p.VERMILION, 0.16, false)
	var torii := InkCanvas.new()
	torii.position = TORII_POS
	torii.scale = Vector2.ONE * TORII_SCALE
	_p._torii(torii, 0.0, 0.0)
	add_child(torii)
	var stair := InkCanvas.new()
	for k in 9:
		var u := k / 8.0
		var sx := TORII_POS.x - 24.0 - u * 200.0 + sin(u * 5.0) * 20.0
		var p := Vector2(sx, _hill_y(sx) + 8.0 + u * 26.0)
		stair.disc(p, 2.0 + u * 1.4, _p.LAMP)
		stair.disc(p, 0.9 + u * 0.5, Color(1, 0.96, 0.85))
		var s: Sprite2D = _p._glow(lamps, p, 16.0 + u * 14.0, _p.LAMP, 0.5, false)
		_lamps.append(s)
	add_child(stair)
	add_child(_mist_band(650.0, 0.55))

	# Near hills framing the lower left, darkest layer of the valley.
	var near := InkCanvas.new()
	var npts := PackedVector2Array()
	for i in 31:
		var u := i / 30.0
		npts.append(Vector2(lerpf(-60.0, 820.0, u), 690.0 - sin(u * PI * 0.9 + 0.3) * 30.0 + u * 30.0))
	npts.append(Vector2(820, H + 20))
	npts.append(Vector2(-60, H + 20))
	var near_col := _p.TREES_NEAR.lerp(_p.TREES_FAR, 0.6)
	_p._cel(near, npts, near_col, near_col.lerp(_p.MOONLIT, 0.3), Vector2(5, 4), _p.OUTLINE, 2.0)
	for k in 24:
		_p._tuft(near, Vector2(k * 32.0 + _p._rng.randf_range(-8, 8), 692.0 - sin(k / 24.0 * PI * 0.9 + 0.3) * 30.0 + k * 1.2), _p._rng.randf_range(7.0, 13.0), near_col)
	add_child(near)
	# Haze pooled at the foot of the cliff: the valley floor is far below him.
	add_child(_mist_band(712.0, 0.4))


## Height of the torii's hill at screen x (a smooth crest under the torii).
func _hill_y(x: float) -> float:
	var d := (x - TORII_POS.x) / 380.0
	return TORII_POS.y + 5.0 + d * d * 100.0


func _mist_band(y: float, alpha: float) -> Node2D:
	var holder := Node2D.new()
	var c := Color(_p.MIST, 0.0)
	holder.add_child(_p._gradient_rect(Rect2(-300, y - 80, W + 600, 160), [c, Color(_p.MIST, alpha), c], [0.0, 0.5, 1.0]))
	_drift.append(holder)
	return holder


# --- Cliff, hero, branch ---------------------------------------------------------------

## Height of the outcrop's far edge (its top silhouette) at screen x.
func _edge_y(x: float) -> float:
	var u := clampf((x - CLIFF_TIP.x) / (W + 40.0 - CLIFF_TIP.x), 0.0, 1.0)
	var y := lerpf(CLIFF_TIP.y, CLIFF_EDGE_Y - 60.0, pow(u, 1.8))
	y -= exp(-pow((x - 1225.0) / 55.0, 2.0)) * 34.0  # a shoulder of rock behind him, right
	y += sin(x * 0.045) * 2.5 + sin(x * 0.13) * 1.2  # chipped stone
	var d := (x - HERO_SEAT.x) / 80.0  # a shallow, flat seat where he sits
	return lerpf(y, CLIFF_EDGE_Y, exp(-d * d * 1.4))


func _paint_cliff(c: InkCanvas) -> void:
	var stone := Color(0.045, 0.06, 0.125)
	var stone_lit := Color(0.32, 0.4, 0.64)
	var face := Color(0.03, 0.04, 0.095)
	var ink := Color(0.012, 0.016, 0.045)
	# Cliff face dropping into the valley on the left, under the tip.
	var face_pts := PackedVector2Array([CLIFF_TIP + Vector2(6, -2), CLIFF_TIP + Vector2(44, 12), Vector2(850, H + 30),
		Vector2(684, H + 30), Vector2(696, 690), Vector2(712, 646), Vector2(722, 626), CLIFF_TIP + Vector2(-8, 18)])
	_p._cel(c, face_pts, face, Color(0.2, 0.26, 0.46), Vector2(7, 2), _p.OUTLINE, 2.6)
	c.line(PackedVector2Array([CLIFF_TIP + Vector2(10, 18), Vector2(738, 650), Vector2(724, H + 10)]), ink, 1.6)
	c.line(PackedVector2Array([CLIFF_TIP + Vector2(26, 22), Vector2(770, 670), Vector2(776, H + 10)]), ink, 1.4)

	# Top of the outcrop: its far edge is the silhouette he sits on; the surface comes
	# toward us and fills the lower right.
	var top := PackedVector2Array()
	var x := CLIFF_TIP.x
	while x <= W + 40.0:
		top.append(Vector2(x, _edge_y(x)))
		x += 8.0
	var body := top.duplicate()
	body.append(Vector2(W + 40, H + 30))
	body.append(Vector2(840, H + 30))
	body.append(CLIFF_TIP + Vector2(44, 12))
	_p._cel(c, body, stone, stone_lit, Vector2(0, 3.0), _p.OUTLINE, 3.0)
	# Grazing moonlight just under the far edge, fading as the surface comes toward us.
	for band in [[4.0, 0.2], [12.0, 0.1], [30.0, 0.05]]:
		var b := PackedVector2Array()
		for p in top:
			b.append(p + Vector2(0, 2.5))
		for i in range(top.size() - 1, -1, -1):
			b.append(top[i] + Vector2(0, 2.5 + band[0] + sin(top[i].x * 0.03) * 2.0))
		c.poly(b, Color(stone_lit, band[1]))
	# Cel facets: broken slabs of the rock top, each lit on its far (upper) lip.
	var slabs := [
		[Vector2(832, 628), Vector2(920, 618), Vector2(958, 642), Vector2(890, 668), Vector2(820, 660)],
		[Vector2(1080, 612), Vector2(1170, 590), Vector2(1250, 602), Vector2(1210, 638), Vector2(1100, 646)],
		[Vector2(930, 680), Vector2(1050, 666), Vector2(1120, 696), Vector2(1010, H + 20), Vector2(920, H + 20)],
		[Vector2(1180, 560), Vector2(1236, 540), Vector2(W + 40, 534), Vector2(W + 40, 590), Vector2(1210, 600)],
	]
	for sl: Array in slabs:
		var pts := PackedVector2Array(sl)
		c.poly(pts, Color(0.025, 0.035, 0.08, 0.75))
		c.line(PackedVector2Array([pts[0], pts[1], pts[2]]), Color(stone_lit, 0.3), 1.4)
		c.line(PackedVector2Array([pts[2], pts[3], pts[4], pts[0]]), Color(ink, 0.8), 1.4)
	for pebble in [Vector2(870, 604), Vector2(1084, 598), Vector2(1150, 676), Vector2(860, 690)]:
		c.disc(pebble + Vector2(0, 1.5), 3.4, ink)
		c.disc(pebble, 3.0, Color(0.12, 0.15, 0.26))
		c.disc(pebble + Vector2(-0.8, -1.2), 1.4, Color(stone_lit, 0.6))
	# Bright moon rim on the far edge itself: he is lit from beyond.
	c.line(top, Color(_p.MOONLIT, 0.6), 1.6)


func _paint_cliff_grass(c: InkCanvas) -> void:
	# Tufts along the far edge (silhouetted against the valley), kept clear of the hero.
	var x := CLIFF_TIP.x + 20.0
	while x < W:
		if absf(x - HERO_SEAT.x) > 150.0:
			_p._tuft(c, Vector2(x, _edge_y(x) + 2.0), _p._rng.randf_range(8.0, 16.0), Color(0.04, 0.06, 0.12))
		x += _p._rng.randf_range(26.0, 54.0)
	for at in [Vector2(812, 704), Vector2(1196, 706), Vector2(1250, 694)]:
		_p._tuft(c, at, _p._rng.randf_range(14.0, 22.0), Color(0.03, 0.045, 0.1))


func _add_hero() -> void:
	var tex := _load_texture(HERO_TEXTURE)
	if tex == null:
		return
	_hero = Sprite2D.new()
	_hero.name = "HeroKeyArt"
	_hero.texture = tex
	_hero.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_hero.centered = false
	_hero.offset = Vector2(-tex.get_width() * HERO_ANCHOR.x, -tex.get_height() * HERO_ANCHOR.y)
	_hero.position = HERO_SEAT
	_hero_scale = HERO_HEIGHT / float(tex.get_height())
	_hero.scale = Vector2.ONE * _hero_scale
	var mat := ShaderMaterial.new()
	mat.shader = load(KEYART_SHADER)
	# Backlit by the moon: a darker night grade, a strong cool rim facing the moon.
	var head := HERO_SEAT + Vector2(0, -HERO_HEIGHT * (HERO_ANCHOR.y - 0.15))
	var to_moon := (MOON_POS - head).normalized()
	if HERO_FLIP:
		to_moon.x = -to_moon.x
	mat.set_shader_parameter("light_dir", to_moon)
	mat.set_shader_parameter("night_tint", Vector3(0.74, 0.8, 0.98))
	mat.set_shader_parameter("rim_color", Color(0.8, 0.9, 1.0))
	mat.set_shader_parameter("rim_width", 7.0)
	mat.set_shader_parameter("rim_inset", 2.5)
	mat.set_shader_parameter("rim_strength", 0.75)
	mat.set_shader_parameter("bounce_color", Color(0.45, 0.55, 0.9))
	mat.set_shader_parameter("bounce_strength", 0.12)
	mat.set_shader_parameter("hair_rect", HERO_HAIR_RECT)
	mat.set_shader_parameter("hair_wave", 0.004)
	mat.set_shader_parameter("hem_rect", HERO_HEM_RECT)
	mat.set_shader_parameter("hem_wave", 0.0025)
	mat.set_shader_parameter("wind_speed", 1.9)
	_hero.material = mat
	add_child(_hero)


func _paint_cherry_branch(c: InkCanvas) -> void:
	# Branch reaching in from the top-right corner, framing the moon.
	var bark := Color(0.08, 0.06, 0.1)
	var limb := PackedVector2Array([Vector2(W + 40, 30), Vector2(1220, 44), Vector2(1150, 40), Vector2(1080, 58), Vector2(1000, 50)])
	c.stroke(limb, 22.0, 6.0, bark)
	c.stroke(PackedVector2Array([Vector2(1180, 44), Vector2(1150, 12), Vector2(1110, -6)]), 9.0, 3.0, bark)
	c.stroke(PackedVector2Array([Vector2(1100, 54), Vector2(1070, 80), Vector2(1040, 92)]), 7.0, 2.0, bark)
	var pink := Color(0.86, 0.5, 0.66)
	var pink_lit := Color(1.0, 0.84, 0.92)
	var pink_dark := Color(0.5, 0.26, 0.42)
	for cluster in [[Vector2(1250, 22), 50.0], [Vector2(1165, 12), 44.0], [Vector2(1095, 46), 36.0], [Vector2(1040, 88), 26.0],
			[Vector2(1005, 48), 28.0], [Vector2(1205, 66), 32.0], [Vector2(1120, -6), 34.0]]:
		var at: Vector2 = cluster[0]
		var r: float = cluster[1]
		for k in 9:  # outline and shadowed back puffs
			var o := Vector2(_p._rng.randf_range(-r, r), _p._rng.randf_range(-r * 0.35, r * 0.5))
			var pr := r * _p._rng.randf_range(0.26, 0.4)
			c.disc(at + o, pr + 2.0, _p.OUTLINE)
			c.disc(at + o, pr, pink_dark)
		for k in 8:  # mid puffs
			var o := Vector2(_p._rng.randf_range(-r * 0.85, r * 0.7), _p._rng.randf_range(-r * 0.45, r * 0.3))
			var pr := r * _p._rng.randf_range(0.2, 0.32)
			c.disc(at + o, pr, pink)
			c.disc(at + o + Vector2(-pr, -pr) * 0.3, pr * 0.55, pink_lit)
		for k in 5:  # tiny blossoms with a bright centre
			var o := Vector2(_p._rng.randf_range(-r, r), _p._rng.randf_range(-r * 0.4, r * 0.4))
			c.disc(at + o, 3.0, pink_lit)
			c.disc(at + o, 1.2, Color(1.0, 0.92, 0.6))


func _grade() -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load(SCREEN_SHADER)
	mat.set_shader_parameter("vignette", 1.0)
	rect.material = mat
	return rect
