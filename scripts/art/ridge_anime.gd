extends LevelArt

## The Ridge, "anime" art set: the tutorial level before the Torii Path. The same moonlit
## night-blue cel look as torii_path_anime.gd (whose brushes it borrows): flat shapes,
## clean navy outlines, a moonlit rim on everything that faces the upper left.
##
## The ground is painted from the level rects (data/levels/ridge.json), so every walkable
## top is exactly where the collision is: an earth-and-grass band starts on the top line
## and rock fills everything below it. Floating platforms are stone slabs of the rect's
## size; thorn hazards are dark brambles with red barbs and a red glow.
##
## Everything is painted once in build() into InkCanvas draw lists (chunked along x so
## off-screen chunks are culled). Per frame only the parallax layers, the foreground,
## a few lights, the camera-following particles and the gate/shrine tweens move.
##
## Node names the gameplay may care about (all children of the arena):
##   RidgeBackdrop (CanvasLayer -50), RidgeGround_*, RidgeProps_*, RidgeLights,
##   RidgeGate (opens on event "gate_open"), RidgeShrine (lit on "shrine_rest"),
##   RidgeFore (z 10), RidgeFX (follows the camera), AnimeGrade (CanvasLayer 1).

const Painter := preload("res://scripts/art/torii_path_anime.gd")  # shared cel brushes

# --- Palette (one place to retune the whole look) --------------------------------------
const OUTLINE := Color(0.025, 0.03, 0.075)
const SKY_TOP := Color(0.02, 0.03, 0.09)
const SKY_MID := Color(0.07, 0.1, 0.24)
const SKY_HAZE := Color(0.22, 0.29, 0.5)
const VALLEY := Color(0.1, 0.13, 0.28)
const MOON_GLOW := Color(0.55, 0.68, 1.0)
const MOONLIT := Color(0.62, 0.72, 0.95)
const MIST := Color(0.5, 0.6, 0.86)
const MOUNT_FAR := Color(0.16, 0.21, 0.4)
const MOUNT_MID := Color(0.12, 0.16, 0.33)
const HILLS := Color(0.09, 0.125, 0.26)
const TREES_FAR := Color(0.11, 0.145, 0.28)
const TREES_NEAR := Color(0.08, 0.105, 0.21)
const RAVINE_BACK := Color(0.065, 0.085, 0.175)
const ROCK_LIT := Color(0.16, 0.19, 0.31)
const ROCK := Color(0.085, 0.1, 0.18)
const ROCK_DEEP := Color(0.025, 0.032, 0.075)
const EARTH := Color(0.27, 0.31, 0.44)
const EARTH_LOW := Color(0.16, 0.19, 0.3)
const GRASS := Color(0.07, 0.13, 0.18)
const PAMPAS := Color(0.42, 0.48, 0.66)
const SLAB := Color(0.21, 0.24, 0.37)
const ROOT := Color(0.05, 0.05, 0.09)
const THORN := Color(0.09, 0.025, 0.05)
const THORN_RED := Color(0.9, 0.14, 0.18)
const THORN_GLOW := Color(1.0, 0.12, 0.1)
const WOOD := Color(0.22, 0.17, 0.2)
const IRON := Color(0.15, 0.16, 0.23)
const STONE := Color(0.36, 0.4, 0.53)
const VERMILION := Color(0.86, 0.2, 0.14)
const VERMILION_LIT := Color(1.0, 0.42, 0.3)
const LAMP := Color(1.0, 0.76, 0.42)
const SHRINE_WARM := Color(1.0, 0.66, 0.32)
const BRASS := Color(0.55, 0.46, 0.33)
const SILHOUETTE := Color(0.012, 0.016, 0.045)
const SIGN_GLOW := Color(0.55, 0.75, 1.0)
const BLADE := Color(0.72, 0.78, 0.9)
const CLOTH := Color(0.66, 0.14, 0.15)
const PAPER := Color(0.93, 0.92, 0.85)
const LIGHT_OFF := Vector2(3.0, 3.0)

const SCREEN_SHADER := "res://assets/shaders/anime_screen.gdshader"

# --- Layers / composition ---------------------------------------------------------------
const BG_LAYER := -50  # CanvasLayer of the backdrop
const Z_BACK := -3  # ravine back wall, moon shafts
const Z_PROPS := -2  # lanterns, shrine, torii, signs (behind the ground's grass)
const Z_GROUND := -1  # rock, earth, grass, slabs, lights
const Z_HAZARD := 0  # brambles
const Z_GATE := 1
const Z_FX := 6
const Z_FORE := 10  # foreground silhouettes (transparent, bottom/top edges only)
const FORE_ALPHA := 0.88
const FORE_MOTION := 0.22  # foreground slides this much faster than the world
const VIEW := Vector2(1280, 720)  # design viewport
const ZOOM := 1.1  # gameplay camera zoom (only used to size the parallax strips)
const REF_CAM := Vector2(162, 280)  # camera centre at which the backdrop is composed
const CLIFF_X := -125.0  # where the world drops into the valley
const DEEP_Y := 1200.0
const CHUNK := 1000.0
const SAMPLE := 10.0  # skyline sampling step

# Backdrop layers: [motion_x, motion_y]
const M_FAR := Vector2(0.03, 0.02)
const M_MID := Vector2(0.07, 0.045)
const M_VALLEY := Vector2(0.11, 0.07)
const M_TREES_FAR := Vector2(0.28, 0.16)
const M_TREES_NEAR := Vector2(0.5, 0.28)

var _p: Painter
var _rng := RandomNumberGenerator.new()
var _layout: Dictionary
var _world: Node2D
var _solids: Array[Rect2] = []  # ground masses, sorted by x
var _floats: Array[Rect2] = []
var _hazards: Array[Rect2] = []
var _sky: PackedVector2Array  # skyline (top outline of the ground), left to right
var _mass: PackedVector2Array
var _segments: Array[Vector3] = []  # horizontal tops: (x0, x1, y)
var _ref: PackedFloat32Array  # smoothed skyline, one sample per SAMPLE px from _x0
var _x0 := -800.0
var _x1 := 7900.0
var _cam_l := 0.0
var _cam_r := 0.0
var _chunks := {}

var _bg_root: Node2D
var _bg_layers: Array = []  # [Node2D, Vector2 motion]
var _fore: Node2D
var _fx: Node2D
var _lights: Node2D
var _flicker: Array[Sprite2D] = []
var _flicker_base: Array[float] = []
var _pulse: Array[Sprite2D] = []
var _pulse_base: Array[float] = []
var _drifters: Array[Node2D] = []
var _stars: Array[Node2D] = []
var _sway: Array[Node2D] = []
var _clock := 0.0

var _gate: Node2D
var _gate_housing: Node2D
var _gate_pos := Vector2.ZERO
var _gate_open := false
var _shrine_pos := Vector2.ZERO
var _shrine_lit: Node2D
var _shrine_glow_i := -1
var _shrine_core_i := -1
var _shrine_rested := false
var _flash_at := {}


func build(arena: Node2D, layout: Dictionary) -> void:
	super.build(arena, layout)
	_world = arena
	_layout = layout
	_p = Painter.new()
	_p._rng.seed = 3117
	_rng.seed = 5150
	_read_layout()
	_make_backdrop(arena)
	_paint_back()
	_paint_props()
	_paint_ground()
	_paint_slabs()
	_paint_hazards()
	_lights = Node2D.new()
	_lights.name = "RidgeLights"
	_lights.z_index = Z_GROUND
	arena.add_child(_lights)
	_place_lights()
	_build_gate()
	_build_shrine_lights()
	_paint_foreground()
	_fx = Node2D.new()
	_fx.name = "RidgeFX"
	_fx.z_index = Z_FX
	arena.add_child(_fx)
	_fx.add_child(_p._fireflies(Vector2(0, 60), Vector2(640, 260), 40))
	_fx.add_child(_p._petals(Vector2(80, -560), Vector2(760, 20), 22, 1.0))
	_add_screen_grade(arena)
	_p.free()
	_p = null


# --- Layout -----------------------------------------------------------------------------

func _read_layout() -> void:
	for s in _layout.get("solids", []):
		var r: Array = s["rect"]
		var rect := Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		if s.get("floating", false):
			_floats.append(rect)
		else:
			_solids.append(rect)
	_solids.sort_custom(func(a: Rect2, b: Rect2): return a.position.x < b.position.x)
	for h in _layout.get("hazards", []):
		var r: Array = h["rect"]
		_hazards.append(Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])))
	var b: Array = _layout.get("bounds", [-420, -700, 7480, 1000])
	_cam_l = float(b[0]) + VIEW.x / ZOOM * 0.5
	_cam_r = float(b[2]) - VIEW.x / ZOOM * 0.5
	_x0 = float(b[0]) - 400.0
	_x1 = float(b[2]) + 400.0

	# Skyline: a step function along the tops of the ground masses.
	_sky = PackedVector2Array()
	for r in _solids:
		var x0 := maxf(r.position.x, CLIFF_X)
		if r.end.x <= x0:
			continue
		_add_pt(_sky, Vector2(x0, r.position.y))
		_add_pt(_sky, Vector2(r.end.x, r.position.y))
	# Beyond the right wall the path goes on down as stone steps (out of reach).
	var last := _sky[_sky.size() - 1]
	var sx := last.x + 12.0
	var sy := last.y
	_add_pt(_sky, Vector2(sx, sy))
	while sx < _x1:
		sy += 14.0
		_add_pt(_sky, Vector2(sx, sy))
		sx += 30.0
		_add_pt(_sky, Vector2(sx, sy))
	# Drop collinear points so every point is a corner.
	var clean := PackedVector2Array([_sky[0]])
	for i in range(1, _sky.size() - 1):
		var a := clean[clean.size() - 1]
		var c := _sky[i + 1]
		var p := _sky[i]
		if (is_equal_approx(a.y, p.y) and is_equal_approx(p.y, c.y)) or (is_equal_approx(a.x, p.x) and is_equal_approx(p.x, c.x)):
			continue
		clean.append(p)
	clean.append(_sky[_sky.size() - 1])
	_sky = clean
	for i in _sky.size() - 1:
		if is_equal_approx(_sky[i].y, _sky[i + 1].y):
			_segments.append(Vector3(_sky[i].x, _sky[i + 1].x, _sky[i].y))

	# The full rock mass: skyline, down to the deep, back up the cliff face.
	_mass = _sky.duplicate()
	_mass.append(Vector2(_sky[_sky.size() - 1].x, DEEP_Y))
	var top_y := _sky[0].y
	for p in [Vector2(-10, DEEP_Y), Vector2(-28, 1020), Vector2(-62, 880), Vector2(-48, 780), Vector2(-84, 660),
			Vector2(-74, 580), Vector2(-104, 512), Vector2(-96, top_y + 64), Vector2(-120, top_y + 32), Vector2(-132, top_y + 14)]:
		_mass.append(p)

	# Smoothed skyline, for depth shading that does not seam at the steps.
	var n := int((_x1 - _x0) / SAMPLE) + 1
	var raw := PackedFloat32Array()
	raw.resize(n)
	for i in n:
		raw[i] = _floor_at(_x0 + i * SAMPLE)
	_ref.resize(n)
	var rad := 12
	for i in n:
		var s := 0.0
		for k in range(-rad, rad + 1):
			s += raw[clampi(i + k, 0, n - 1)]
		_ref[i] = s / (rad * 2 + 1)


static func _add_pt(pts: PackedVector2Array, p: Vector2) -> void:
	if pts.is_empty() or not pts[pts.size() - 1].is_equal_approx(p):
		pts.append(p)


## Walkable top of the ground mass at world x (floating slabs ignored).
func _floor_at(x: float) -> float:
	for r in _solids:
		if x >= r.position.x and x < r.end.x:
			return r.position.y
	if x < _solids[0].position.x:
		return _solids[0].position.y
	# Past the last mass: follow the painted stairs.
	for i in _sky.size() - 1:
		if x >= _sky[i].x and x < _sky[i + 1].x:
			return _sky[i].y
	return _sky[_sky.size() - 1].y


func _ref_at(x: float) -> float:
	var f := (x - _x0) / SAMPLE
	var i := clampi(int(f), 0, _ref.size() - 2)
	return lerpf(_ref[i], _ref[i + 1], clampf(f - i, 0.0, 1.0))


## Deepest (largest y) floor in [a, b].
func _lowest_floor(a: float, b: float) -> float:
	var y := -INF
	var x := a
	while x <= b:
		y = maxf(y, _floor_at(x))
		x += 25.0
	return y


func _highest_floor(a: float, b: float) -> float:
	var y := INF
	var x := a
	while x <= b:
		y = minf(y, _floor_at(x))
		x += 25.0
	return y


func _in_hazard(x: float, pad: float = 0.0) -> bool:
	for h in _hazards:
		if x > h.position.x - pad and x < h.end.x + pad:
			return true
	return false


func _props_of(kind: String) -> Array:
	var out := []
	for p in _layout.get("props", []):
		if p.get("type", "") == kind:
			out.append(p)
	return out


## Draw-list canvas for one paint pass, chunked along x. Passes are painted in order, so
## a later pass's chunks are always created (and drawn) after an earlier pass's.
func _cv(pass_name: String, x: float, z: int = Z_GROUND) -> InkCanvas:
	var idx := int(floor(x / CHUNK))
	var key := "%s:%d" % [pass_name, idx]
	if not _chunks.has(key):
		var c := InkCanvas.new()
		c.name = "Ridge_%s_%d" % [pass_name, idx + 10]
		c.z_index = z
		_world.add_child(c)
		_chunks[key] = c
	return _chunks[key]


## Poly split along chunk borders, each part into its own chunk (for big shapes).
func _poly_chunked(pass_name: String, poly: PackedVector2Array, col: Color, z: int = Z_GROUND) -> void:
	var minx := INF
	var maxx := -INF
	for p in poly:
		minx = minf(minx, p.x)
		maxx = maxf(maxx, p.x)
	var i0 := int(floor(minx / CHUNK))
	var i1 := int(floor(maxx / CHUNK))
	for i in range(i0, i1 + 1):
		var box := _box(i * CHUNK, -2000.0, (i + 1) * CHUNK, 3000.0)
		for part in Geometry2D.intersect_polygons(poly, box):
			_cv(pass_name, i * CHUNK + 1.0, z).poly(part, col)


static func _box(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])


func _cel(c: InkCanvas, pts: PackedVector2Array, base: Color, lit: Color, off: Vector2 = LIGHT_OFF, ink: Color = OUTLINE, w: float = 2.4) -> void:
	_p._cel(c, pts, base, lit, off, ink, w)


func _ellipse(centre: Vector2, rx: float, ry: float, n: int = 20) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(centre + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


# --- Lights -----------------------------------------------------------------------------

func _glow(parent: Node, pos: Vector2, radius: float, col: Color, alpha: float, flicker: bool = true) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = Painter.glow_texture()
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	s.material = Painter.additive()
	s.position = pos
	s.scale = Vector2.ONE * (radius * 2.0 / 128.0)
	s.modulate = Color(col, alpha)
	parent.add_child(s)
	if flicker:
		_flicker.append(s)
		_flicker_base.append(alpha)
	return s


func _pulse_glow(parent: Node, pos: Vector2, radius: float, col: Color, alpha: float) -> Sprite2D:
	var s := _glow(parent, pos, radius, col, alpha, false)
	_pulse.append(s)
	_pulse_base.append(alpha)
	return s


func _place_lights() -> void:
	for p in _props_of("stone_lantern"):
		var x := float(p["x"])
		var g := float(p["y"])
		_glow(_lights, Vector2(x, g - 79), 130.0, LAMP, 0.3)
		_glow(_lights, Vector2(x, g - 79), 34.0, LAMP, 0.55)
		_glow(_lights, Vector2(x, g - 6), 80.0, LAMP, 0.14, false)
	for p in _props_of("torii"):
		_glow(_lights, Vector2(float(p["x"]), float(p["y"]) - 150.0), 240.0, VERMILION, 0.1, false)
	for p in _props_of("grave_sword"):
		_pulse_glow(_lights, Vector2(float(p["x"]) - 4.0, float(p["y"]) - 40.0), 60.0, SIGN_GLOW, 0.16)
	for h in _hazards:
		var x := h.position.x + 30.0
		while x < h.end.x - 10.0:
			_pulse_glow(_lights, Vector2(x, h.position.y + h.size.y * 0.6), 46.0 + _rng.randf() * 18.0, THORN_GLOW, 0.2)
			x += 70.0
	# Faint moonlight on the cliff edge.
	_glow(_lights, Vector2(CLIFF_X + 60.0, _floor_at(0.0) - 30.0), 220.0, MOON_GLOW, 0.08, false)


# --- Backdrop (screen space, parallax) --------------------------------------------------

func _bg_layer(motion: Vector2) -> Node2D:
	var n := Node2D.new()
	_bg_root.add_child(n)
	_bg_layers.append([n, motion])
	return n


## Layer-space x range a layer with `motion` must cover for every camera position.
func _urange(m: float) -> Vector2:
	return Vector2((_cam_l - REF_CAM.x) * m * ZOOM - 600.0, (_cam_r - REF_CAM.x) * m * ZOOM + VIEW.x + 600.0)


func _make_backdrop(arena: Node2D) -> void:
	var cl := CanvasLayer.new()
	cl.name = "RidgeBackdrop"
	cl.layer = BG_LAYER
	arena.add_child(cl)
	_bg_root = Node2D.new()
	cl.add_child(_bg_root)

	var sky := _bg_layer(Vector2.ZERO)
	sky.add_child(_p._gradient_rect(Rect2(-700, -400, VIEW.x + 1400, 1400),
		[SKY_TOP, SKY_TOP, SKY_MID, SKY_HAZE, VALLEY], [0.0, 0.29, 0.47, 0.66, 0.84]))
	for k in 2:
		var stars := InkCanvas.new()
		_p._paint_stars(stars, Rect2(-300, -60, VIEW.x + 600, 520), 110)
		sky.add_child(stars)
		_stars.append(stars)
	var moon_at := Vector2(250, 138)
	_glow(sky, moon_at, 340.0, MOON_GLOW, 0.3, false)
	_glow(sky, moon_at, 130.0, MOON_GLOW, 0.4, false)
	var moon := InkCanvas.new()
	_p._paint_moon(moon, moon_at, 54.0)
	sky.add_child(moon)
	var clouds := InkCanvas.new()
	_p._cloud(clouds, Vector2(140, 200), 460.0, 17.0)
	_p._cloud(clouds, Vector2(820, 96), 560.0, 15.0)
	_p._cloud(clouds, Vector2(1240, 250), 400.0, 13.0)
	sky.add_child(clouds)
	_drifters.append(clouds)

	var far := _bg_layer(M_FAR)
	var r := _urange(M_FAR.x)
	var c := InkCanvas.new()
	_p._paint_mountains(c, r.x, r.y, 470.0, 210.0, MOUNT_FAR, MOUNT_FAR.lerp(MOONLIT, 0.3), MOUNT_FAR.lerp(SKY_HAZE, 0.3))
	far.add_child(c)
	_bg_mist(M_FAR + Vector2(0.01, 0.0), 470.0, 0.36)

	var mid := _bg_layer(M_MID)
	r = _urange(M_MID.x)
	c = InkCanvas.new()
	_p._paint_mountains(c, r.x, r.y, 565.0, 150.0, MOUNT_MID, MOUNT_MID.lerp(MOONLIT, 0.24), MOUNT_MID.darkened(0.2))
	mid.add_child(c)
	_bg_mist(M_MID + Vector2(0.01, 0.0), 565.0, 0.42)

	var valley := _bg_layer(M_VALLEY)
	c = InkCanvas.new()
	_paint_valley(c, valley, _urange(M_VALLEY.x))
	valley.add_child(c)
	_bg_mist(M_VALLEY + Vector2(0.02, 0.0), 650.0, 0.45)

	var trees_far := _bg_layer(M_TREES_FAR)
	c = InkCanvas.new()
	_paint_tree_band(c, M_TREES_FAR, 600.0, TREES_FAR, 0.62, false)
	trees_far.add_child(c)
	_bg_mist(M_TREES_FAR + Vector2(0.01, 0.0), 680.0, 0.38, true)

	var trees_near := _bg_layer(M_TREES_NEAR)
	c = InkCanvas.new()
	_paint_tree_band(c, M_TREES_NEAR, 640.0, TREES_NEAR, 0.95, true)
	trees_near.add_child(c)
	_bg_mist(M_TREES_NEAR + Vector2(0.01, 0.0), 700.0, 0.34, true)


func _bg_mist(motion: Vector2, y: float, alpha: float, from_start: bool = false) -> void:
	var layer := _bg_layer(motion)
	var r := _urange(motion.x)
	var x0 := r.x - 300.0
	var holder := Node2D.new()
	var clear := Color(MIST, 0.0)
	var m := Color(MIST, alpha)
	holder.add_child(_p._gradient_rect(Rect2(x0, y - 110.0, r.y - x0 + 300.0, 320.0), [clear, m, m, Color(MIST, alpha * 0.6)], [0.0, 0.42, 0.62, 1.0]))
	layer.add_child(holder)
	_drifters.append(holder)


## Layer x of the cliff edge's screen position when the camera is as far left as it goes:
## trees and hills of nearer layers start right of it, so the valley stays open there.
func _layer_start(m: float) -> float:
	var edge_screen := VIEW.x * 0.5 + (CLIFF_X - _cam_l) * ZOOM
	return (_cam_l - REF_CAM.x) * m * ZOOM + edge_screen + 40.0


## The valley far below the ridge: forested hills, the tiny red torii on its hill where the
## journey starts (seen past the cliff edge), and the lantern-lit Torii Path near the end.
func _paint_valley(c: InkCanvas, layer: Node2D, r: Vector2) -> void:
	var torii_u := 175.0
	var path_u := (_cam_r - REF_CAM.x) * M_VALLEY.x * ZOOM + VIEW.x * 0.5 + 260.0
	var pts := PackedVector2Array()
	var x := r.x
	while x <= r.y:
		var y := 628.0 + 14.0 * sin(x * 0.011) + 8.0 * sin(x * 0.031 + 1.0)
		var d := (x - torii_u) / 230.0
		y -= 58.0 * exp(-d * d)
		pts.append(Vector2(x, y))
		x += 12.0
	var crest := pts.duplicate()
	pts.append(Vector2(r.y, 1200))
	pts.append(Vector2(r.x, 1200))
	_cel(c, pts, HILLS, HILLS.lerp(MOONLIT, 0.28), Vector2(5, 4), OUTLINE, 1.6)
	var i := 0
	while i < crest.size():
		var p := crest[i]
		if absf(p.x - torii_u) > 70.0:
			_p._pine(c, p + Vector2(0, 12), _p._rng.randf_range(34.0, 70.0), HILLS.darkened(0.15), HILLS.lerp(MOONLIT, 0.22))
		i += _p._rng.randi_range(3, 7)
	# The tiny torii and its lantern stair.
	var tc := InkCanvas.new()
	tc.position = Vector2(torii_u, 628.0 - 58.0 + 4.0)
	tc.scale = Vector2.ONE * 0.2
	_p._torii(tc, 0.0, 0.0)
	layer.add_child(tc)
	_glow(layer, tc.position + Vector2(0, -24), 60.0, VERMILION, 0.16, false)
	for k in 8:
		var u := k / 7.0
		var lp := Vector2(torii_u - 24.0 - u * 150.0 + sin(u * 5.0) * 14.0, 0.0)
		lp.y = 628.0 - 58.0 * exp(-pow((lp.x - torii_u) / 230.0, 2.0)) + 12.0 + u * 22.0
		c.disc(lp, 1.6 + u * 1.0, LAMP)
		_glow(layer, lp, 10.0 + u * 8.0, LAMP, 0.45)
	# The Torii Path itself, winding through the valley under the exit.
	for k in 22:
		var u := k / 21.0
		var lp := Vector2(path_u - 260.0 + u * 560.0, 660.0 + sin(u * 9.0) * 16.0 + u * 30.0)
		c.disc(lp, 1.8, LAMP)
		_glow(layer, lp, 14.0, LAMP, 0.4)


## A band of hills with cedars and pines on top (a misty forest below the ridge).
func _paint_tree_band(c: InkCanvas, m: Vector2, crest_y: float, col: Color, scale: float, near: bool) -> void:
	var r := _urange(m.x)
	var u0 := _layer_start(m.x)
	var lit := col.lerp(MOONLIT, 0.24)
	var pts := PackedVector2Array([Vector2(u0 - 80.0, 1300)])
	var x := u0 - 80.0
	while x <= r.y:
		var rise := clampf((x - u0 + 80.0) / 160.0, 0.0, 1.0)
		var y := crest_y + 20.0 * sin(x * 0.006 + crest_y) + 10.0 * sin(x * 0.019)
		pts.append(Vector2(x, lerpf(crest_y + 260.0, y, rise)))
		x += 16.0
	pts.append(Vector2(r.y, 1300))
	_cel(c, pts, col, lit, Vector2(5, 4), OUTLINE, 0.0)
	x = u0 + 10.0
	while x < r.y:
		var y := crest_y + 20.0 * sin(x * 0.006 + crest_y) + 10.0 * sin(x * 0.019) + 30.0
		var roll := _p._rng.randf()
		if roll < 0.55:
			_p._cedar(c, Vector2(x, y), (300.0 + _p._rng.randf() * 160.0) * scale, col, lit)
			x += _p._rng.randf_range(50.0, 120.0) * scale
		elif roll < 0.85:
			_p._pine(c, Vector2(x, y), (260.0 + _p._rng.randf() * 120.0) * scale, col, lit)
			x += _p._rng.randf_range(120.0, 220.0) * scale
		else:
			x += _p._rng.randf_range(140.0, 260.0) * scale  # a clearing
	if near:
		# A few dead snags catching the moon, for variety.
		for k in 10:
			var sx := _p._rng.randf_range(u0 + 100.0, r.y)
			var sy := crest_y + 40.0
			_snag(c, Vector2(sx, sy), _p._rng.randf_range(160.0, 240.0) * scale, col, lit)


func _snag(c: InkCanvas, foot: Vector2, h: float, col: Color, lit: Color) -> void:
	var lean := _rng.randf_range(-0.12, 0.12)
	var top := foot + Vector2(h * lean, -h)
	c.stroke(PackedVector2Array([foot, foot.lerp(top, 0.5) + Vector2(4, 0), top]), h * 0.06, h * 0.01, col)
	c.line(PackedVector2Array([foot + Vector2(-h * 0.02, 0), foot.lerp(top, 0.7) + Vector2(-h * 0.012, 0)]), lit, 1.2)
	for k in 3:
		var at := foot.lerp(top, _rng.randf_range(0.45, 0.85))
		var side := -1.0 if k % 2 == 0 else 1.0
		c.stroke(PackedVector2Array([at, at + Vector2(side * h * 0.12, -h * 0.1), at + Vector2(side * h * 0.2, -h * 0.12)]), h * 0.02, 1.0, col)


# --- Back of the world (behind the rock) ------------------------------------------------

func _paint_back() -> void:
	var c := InkCanvas.new()
	c.name = "RidgeBack"
	c.z_index = Z_BACK
	_world.add_child(c)
	# The ravine: a dark back wall of rock and roots, so it reads as a deep cut.
	var rav := Rect2()
	for r in _solids:
		if r.size.x >= 600.0 and r.position.y >= _floor_at(r.position.x - 10.0) + 40.0 and r.position.y > rav.position.y:
			rav = r
	if rav.size.x > 0.0:
		var pts := PackedVector2Array([Vector2(rav.position.x - 30.0, rav.position.y + 20.0)])
		var x := rav.position.x - 30.0
		while x <= rav.end.x + 30.0:
			var u := (x - rav.position.x) / rav.size.x
			var y := lerpf(_floor_at(rav.position.x - 20.0) + 30.0, _floor_at(rav.end.x + 20.0) + 70.0, u) + 26.0 * sin(u * 7.0) + _rng.randf_range(-8.0, 8.0) - sin(u * PI) * 30.0
			pts.append(Vector2(x, y))
			x += 22.0
		pts.append(Vector2(rav.end.x + 30.0, rav.position.y + 20.0))
		c.poly(pts, RAVINE_BACK)
		var rim := pts.slice(1, pts.size() - 1)
		c.line(rim, RAVINE_BACK.lerp(MOONLIT, 0.22), 2.0)
		for k in 70:
			var bc := Vector2(_rng.randf_range(rav.position.x - 20.0, rav.end.x + 20.0), _rng.randf_range(rav.position.y - 260.0, rav.position.y + 10.0))
			var bw := _rng.randf_range(30.0, 80.0)
			var bh := bw * _rng.randf_range(0.4, 0.7)
			for part in Geometry2D.intersect_polygons(_ellipse(bc, bw * 0.5, bh * 0.5, 7), pts):
				_cel(c, part, RAVINE_BACK.lightened(_rng.randf_range(-0.05, 0.04)), RAVINE_BACK.lerp(MOONLIT, 0.12), Vector2(2, 3), Color(OUTLINE, 0.5), 1.2)
		# Strata and roots on the back wall, low contrast.
		for k in 26:
			var sx := _rng.randf_range(rav.position.x, rav.end.x)
			var sy := _rng.randf_range(rav.position.y - 130.0, rav.position.y - 10.0)
			c.line(PackedVector2Array([Vector2(sx, sy), Vector2(sx + _rng.randf_range(30, 90), sy + _rng.randf_range(-6, 6))]), RAVINE_BACK.darkened(0.4), 2.0)
		for k in 18:
			var top := pts[_rng.randi_range(2, pts.size() - 3)]
			_root(c, top + Vector2(0, 4), _rng.randf_range(40.0, 120.0), RAVINE_BACK.darkened(0.45), Color(0, 0, 0, 0))
		# Mist pooling on the ravine floor, behind everything.
		var mist := _p._gradient_rect(Rect2(rav.position.x - 40.0, rav.position.y - 120.0, rav.size.x + 80.0, 130.0),
			[Color(MIST, 0.0), Color(MIST, 0.16), Color(MIST, 0.24)], [0.0, 0.6, 1.0])
		mist.z_index = Z_BACK
		_world.add_child(mist)
	# Mist rising out of the valley below the cliff edge.
	var vm := _p._gradient_rect(Rect2(_x0, _floor_at(0.0) + 40.0, CLIFF_X - _x0 + 60.0, 520.0),
		[Color(MIST, 0.0), Color(MIST, 0.1), Color(MIST, 0.18)], [0.0, 0.5, 1.0])
	vm.z_index = Z_BACK
	_world.add_child(vm)
	# Moonlight shafts slanting in from the upper left.
	var shafts := [Vector2(150, 400), Vector2(3260, 500), Vector2(5240, 180), Vector2(7160, 180)]
	for s in shafts:
		_shaft(s, 150.0 + _rng.randf() * 80.0, 0.07)


func _shaft(foot: Vector2, w: float, alpha: float) -> void:
	var poly := Polygon2D.new()
	poly.z_index = Z_BACK
	var top := foot + Vector2(-420, -900)
	poly.polygon = PackedVector2Array([top, top + Vector2(w * 0.6, 0), foot + Vector2(w * 0.5, 0), foot + Vector2(-w * 0.5, 0)])
	poly.vertex_colors = PackedColorArray([Color(MOON_GLOW, alpha), Color(MOON_GLOW, alpha), Color(MOON_GLOW, 0.0), Color(MOON_GLOW, 0.0)])
	poly.material = Painter.additive()
	_world.add_child(poly)


# --- Ground ------------------------------------------------------------------------------

func _paint_ground() -> void:
	# 1. The rock mass.
	_poly_chunked("body", _mass, ROCK)
	# 2. Layered stone, in rows under every walkable top.
	for seg in _segments:
		_stone_rows(seg)
	# 3. Fade into the deep, following a smoothed skyline (no seams at the steps).
	for k in 7:
		var d := 34.0 + k * 40.0
		var band := PackedVector2Array()
		var x := _x0
		while x <= _x1:
			band.append(Vector2(x, _ref_at(x) + d))
			x += 40.0
		band.append(Vector2(_x1, DEEP_Y + 100.0))
		band.append(Vector2(_x0, DEEP_Y + 100.0))
		for part in Geometry2D.intersect_polygons(band, _mass):
			_poly_chunked("shade", part, Color(ROCK_DEEP, 0.16 + k * 0.035))
	# The ravine sits deeper in shadow.
	for r in _solids:
		if r.position.y >= 480.0:
			var dark := _box(r.position.x, r.position.y + 30.0, r.end.x, DEEP_Y)
			for part in Geometry2D.intersect_polygons(dark, _mass):
				_poly_chunked("shade", part, Color(ROCK_DEEP, 0.3))
	# 4. Faces: moonlit rims on faces turned to the upper left, shadow on the others.
	for i in _sky.size() - 1:
		var a := _sky[i]
		var b := _sky[i + 1]
		if not is_equal_approx(a.x, b.x):
			continue
		var c := _cv("face", a.x)
		var y0 := minf(a.y, b.y)
		var y1 := maxf(a.y, b.y)
		if b.y < a.y:  # face turned left: catches the moon
			var path := PackedVector2Array()
			var y := y0
			while y <= y1:
				path.append(Vector2(a.x + 2.5 + _rng.randf_range(0.0, 1.5), y))
				y += 14.0
			path.append(Vector2(a.x + 2.5, y1))
			c.line(path, ROCK_LIT.lerp(MOONLIT, 0.55), 3.0)
			c.poly(PackedVector2Array([Vector2(a.x, y0), Vector2(a.x + 16.0, y0 + 8.0), Vector2(a.x + 10.0, y1), Vector2(a.x, y1)]), Color(MOONLIT, 0.07))
		else:
			c.poly(PackedVector2Array([Vector2(a.x - 22.0, y0 + 10.0), Vector2(a.x, y0), Vector2(a.x, y1 + 40.0), Vector2(a.x - 14.0, y1 + 40.0)]), Color(ROCK_DEEP, 0.45))
	# The cliff face into the valley catches the moon too.
	var cliff := PackedVector2Array()
	for k in range(_mass.size() - 1, _sky.size(), -1):
		cliff.append(_mass[k] + Vector2(3.0, 0.0))
	_cv("face", CLIFF_X).line(cliff, ROCK_LIT.lerp(MOONLIT, 0.5), 3.0)
	# 5. Earth band on every top.
	for seg in _segments:
		_earth_band(seg)
	# 6. Ink outline along the whole silhouette.
	var outline := _sky.duplicate()
	var cl := PackedVector2Array()
	for k in range(_mass.size() - 1, _sky.size(), -1):
		cl.append(_mass[k])
	outline = cl + outline
	var start := 0
	while start < outline.size() - 1:
		var end := start
		var cx := floorf(outline[start].x / CHUNK)
		while end < outline.size() - 1 and floorf(outline[end].x / CHUNK) == cx:
			end += 1
		_cv("edge", outline[start].x).line(outline.slice(start, end + 1), OUTLINE, 3.2)
		start = end
	# Moonlit lip under the outline on each top.
	for seg in _segments:
		var y := seg.z + 2.6
		_cv("edge", seg.x).line(PackedVector2Array([Vector2(seg.x + 2.0, y), Vector2(seg.y - 2.0, y)]), EARTH.lerp(MOONLIT, 0.6), 1.8)
	# 7. Roots hanging down the faces (many in the ravine), moss over edges, grass.
	_paint_roots()
	for seg in _segments:
		_grass_on(seg)


func _rock_poly(r: Rect2, j: float) -> PackedVector2Array:
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x
	var y1 := r.end.y
	var ch := minf(r.size.x, r.size.y) * 0.28
	return PackedVector2Array([
		Vector2(x0 + ch + _rng.randf_range(-j, j), y0 + _rng.randf_range(0, j)),
		Vector2(lerpf(x0, x1, 0.55), y0 - _rng.randf_range(0, j)),
		Vector2(x1 - ch + _rng.randf_range(-j, j), y0 + _rng.randf_range(0, j)),
		Vector2(x1 + _rng.randf_range(-j, 0), lerpf(y0, y1, 0.45)),
		Vector2(x1 - ch * 0.6, y1 - _rng.randf_range(0, j)),
		Vector2(lerpf(x0, x1, 0.4), y1 + _rng.randf_range(-j, 0)),
		Vector2(x0 + ch * 0.5, y1 - _rng.randf_range(0, j)),
		Vector2(x0 + _rng.randf_range(0, j), lerpf(y0, y1, 0.5)),
	])


func _stone_rows(seg: Vector3) -> void:
	# Natural rock: irregular boulders and slabs of varied size, packed in loose courses,
	# low contrast and fading into the dark so the walkable edge stays the brightest line.
	var x0 := seg.x
	var x1 := seg.y
	var top := seg.z
	var drop := maxf(_floor_at(x0 - 5.0) - top, _floor_at(x1 + 5.0) - top)
	var depth := maxf(250.0, drop + 140.0)
	var col_box := _box(x0, top + 15.0, x1, DEEP_Y)
	var y := top + 16.0
	while y < top + depth:
		var rh := _rng.randf_range(22.0, 44.0) * (1.0 + (y - top) / 300.0)
		var x := x0 - _rng.randf_range(0.0, 60.0)
		while x < x1:
			var bw := _rng.randf_range(0.9, 3.2) * rh
			var cx := x + bw * 0.5
			var cy := y + rh * 0.5 + _rng.randf_range(-4.0, 4.0)
			var f := clampf((cy - _ref_at(cx) - 10.0) / 280.0, 0.0, 1.0)
			if f < 0.95 and _rng.randf() > 0.06:
				var poly := PackedVector2Array()
				var n := _rng.randi_range(6, 9)
				var rot := _rng.randf() * TAU
				for i in n:
					var a := rot + TAU * i / n
					var rr := _rng.randf_range(0.82, 1.08)
					poly.append(Vector2(cx + cos(a) * bw * 0.5 * rr, cy + sin(a) * rh * 0.5 * rr))
				var tone := _rng.randf_range(-0.035, 0.03)
				var base := ROCK.lerp(ROCK_DEEP, f * 0.85).lightened(tone)
				var lit := ROCK_LIT.lerp(MOONLIT, 0.12 * (1.0 - f)).lerp(ROCK_DEEP, f * 0.75).lightened(tone)
				for part in Geometry2D.intersect_polygons(poly, col_box):
					for part2 in Geometry2D.intersect_polygons(part, _mass):
						_cel(_cv("stone", cx), part2, base, lit, Vector2(2.0, 3.0), Color(OUTLINE, 0.75), 1.5)
				if _rng.randf() < 0.12 and f < 0.6 and cx > x0 + 10.0 and cx < x1 - 10.0:
					var p0 := Vector2(cx + _rng.randf_range(-bw * 0.25, bw * 0.25), cy - rh * 0.3)
					var p1 := p0 + Vector2(_rng.randf_range(-6, 6), rh * 0.3)
					var p2 := p1 + Vector2(_rng.randf_range(-8, 8), rh * 0.3)
					_cv("stone", cx).line(PackedVector2Array([p0, p1, p2]), Color(OUTLINE, 0.7), 1.3)
			x += bw * _rng.randf_range(0.82, 0.98)
		y += rh * _rng.randf_range(0.8, 0.95)


func _earth_band(seg: Vector3) -> void:
	var x0 := seg.x
	var x1 := seg.y
	var y := seg.z
	var c := _cv("earth", (x0 + x1) * 0.5)
	if x1 - x0 > CHUNK:
		# Long tops: split so each piece lands in its own chunk.
		var x := x0
		while x < x1:
			var nx := minf(x1, floorf(x / CHUNK) * CHUNK + CHUNK)
			_earth_band(Vector3(x, nx, y))
			x = nx
		return
	var band := PackedVector2Array([Vector2(x0, y), Vector2(x1, y)])
	var low := PackedVector2Array()
	var x := x1
	while x >= x0:
		band.append(Vector2(x, y + 12.0 + 2.5 * sin(x * 0.07) + _rng.randf_range(-1.0, 1.0)))
		low.append(Vector2(x, y + 21.0 + 3.0 * sin(x * 0.045 + 2.0) + _rng.randf_range(-1.5, 1.5)))
		x -= 14.0
	band.append(Vector2(x0, y + 12.0))
	low.append(Vector2(x0, y + 21.0))
	var lowpoly := PackedVector2Array([Vector2(x0, y + 8.0), Vector2(x1, y + 8.0)]) + low
	c.poly(lowpoly, EARTH_LOW)
	c.poly(band, EARTH)
	var under := low.duplicate()
	c.line(under, Color(OUTLINE, 0.55), 2.0)
	# Pebbles and ruts in the earth.
	x = x0 + _rng.randf_range(6.0, 30.0)
	while x < x1 - 10.0:
		if _rng.randf() < 0.5:
			var w := _rng.randf_range(6.0, 16.0)
			var py := y + _rng.randf_range(6.0, 14.0)
			_cel(c, PackedVector2Array([Vector2(x, py + 2), Vector2(x + w * 0.2, py - 2), Vector2(x + w * 0.8, py - 3), Vector2(x + w, py + 1), Vector2(x + w * 0.5, py + 3)]),
				Color(0.33, 0.37, 0.5), Color(0.55, 0.62, 0.8), Vector2(1.5, 1.5), OUTLINE, 1.3)
		else:
			var py := y + _rng.randf_range(5.0, 16.0)
			c.line(PackedVector2Array([Vector2(x, py), Vector2(minf(x + _rng.randf_range(14.0, 40.0), x1 - 4.0), py + _rng.randf_range(-1.0, 1.0))]), Color(0.1, 0.12, 0.2, 0.6), 1.2)
		x += _rng.randf_range(24.0, 70.0)


func _grass_on(seg: Vector3) -> void:
	var x0 := seg.x
	var x1 := seg.y
	var y := seg.z
	var x := x0 + _rng.randf_range(0.0, 8.0)
	while x < x1:
		var c := _cv("grass", x)
		if not _in_hazard(x, 6.0):
			if _rng.randf() < 0.72:
				_p._tuft(c, Vector2(x, y + 1.0), _rng.randf_range(7.0, 16.0), GRASS)
			if _rng.randf() < 0.03:
				_pampas(c, Vector2(x, y + 1.0), _rng.randf_range(34.0, 52.0))
			elif _rng.randf() < 0.07:
				var fp := Vector2(x + _rng.randf_range(-3.0, 3.0), y - _rng.randf_range(7.0, 12.0))
				c.line(PackedVector2Array([Vector2(fp.x, y), fp]), GRASS, 1.2)
				c.disc(fp, 2.2, Color(0.75, 0.82, 1.0))
				c.disc(fp, 0.9, Color(1.0, 0.9, 0.6))
		x += _rng.randf_range(9.0, 24.0)
	# Grass and moss spilling over edges that drop away.
	for end in [Vector2(x0, -1.0), Vector2(x1, 1.0)]:
		var side: float = end.y
		var ex: float = end.x
		if _floor_at(ex + side * 6.0) > y + 8.0 and ex > CLIFF_X + 1.0 or (ex <= CLIFF_X + 1.0):
			_overhang(_cv("grass", ex), Vector2(ex, y), side)


## Grass and moss hanging over an edge (side -1: left edge, +1: right edge).
func _overhang(c: InkCanvas, corner: Vector2, side: float) -> void:
	for k in _rng.randi_range(4, 7):
		var at := corner + Vector2(-side * _rng.randf_range(0.0, 14.0), 2.0)
		var len := _rng.randf_range(8.0, 20.0)
		var tip := at + Vector2(side * _rng.randf_range(4.0, 9.0), len)
		c.stroke(PackedVector2Array([at, at + Vector2(side * 5.0, len * 0.3), tip]), 3.0, 0.4, GRASS if k % 3 else GRASS.lerp(MOONLIT, 0.35))
	c.poly(PackedVector2Array([corner + Vector2(-side * 16.0, 0.0), corner + Vector2(side * 2.0, 0.0), corner + Vector2(side * 3.0, 6.0), corner + Vector2(-side * 10.0, 4.0)]), GRASS)


func _pampas(c: InkCanvas, foot: Vector2, h: float) -> void:
	for k in _rng.randi_range(3, 5):
		var a := deg_to_rad(_rng.randf_range(-24.0, 14.0))
		var tip := foot + Vector2(sin(a) * h, -cos(a) * h) * _rng.randf_range(0.8, 1.1)
		var mid := foot.lerp(tip, 0.55) + Vector2(-3, 0)
		c.stroke(PackedVector2Array([foot, mid, tip]), 2.0, 0.6, GRASS.lerp(MOONLIT, 0.1))
		# Silvery plume bending with the wind.
		var plume := PackedVector2Array([tip, tip + Vector2(-5, -6), tip + Vector2(-12, -9), tip + Vector2(-19, -9)])
		c.stroke(plume, 5.0, 1.5, PAMPAS)
		c.stroke(PackedVector2Array([tip + Vector2(0, -1), tip + Vector2(-6, -7), tip + Vector2(-13, -10)]), 1.4, 0.4, Color(0.85, 0.9, 1.0, 0.55))
	for k in 5:
		var a := deg_to_rad(_rng.randf_range(-50.0, 50.0))
		var tip := foot + Vector2(sin(a), -cos(a)) * h * 0.4
		c.stroke(PackedVector2Array([foot, foot.lerp(tip, 0.5), tip]), 2.2, 0.2, GRASS)


func _root(c: InkCanvas, top: Vector2, len: float, col: Color, lit: Color) -> void:
	var path := PackedVector2Array()
	var sway := _rng.randf_range(-1.0, 1.0)
	for i in 7:
		var u := i / 6.0
		path.append(top + Vector2(sin(u * 3.0 + sway * 2.0) * 6.0 * u + sway * 8.0 * u * u, len * u))
	c.stroke(path, 3.4, 0.6, col)
	if lit.a > 0.0:
		c.line(path.slice(0, 4), lit, 1.0)
	# Little side rootlets.
	for k in 2:
		var at := path[_rng.randi_range(1, 4)]
		var s := -1.0 if _rng.randf() < 0.5 else 1.0
		c.stroke(PackedVector2Array([at, at + Vector2(s * 6, 8), at + Vector2(s * 8, 18)]), 1.6, 0.3, col)


func _paint_roots() -> void:
	for i in _sky.size() - 1:
		var a := _sky[i]
		var b := _sky[i + 1]
		if not is_equal_approx(a.x, b.x) or a.x > _solids[_solids.size() - 1].end.x:
			continue
		var y0 := minf(a.y, b.y)
		var y1 := maxf(a.y, b.y)
		var deep := y1 >= 480.0
		var n := int((y1 - y0) / (30.0 if deep else 60.0))
		var c := _cv("roots", a.x)
		var dir := 1.0 if b.y < a.y else -1.0  # which side of the face is rock
		for k in n:
			var top := Vector2(a.x + dir * _rng.randf_range(2.0, 10.0), y0 + _rng.randf_range(0.0, 20.0) + (k * 6.0 if deep else 0.0))
			_root(c, top, _rng.randf_range(30.0, 90.0 if deep else 55.0) * (1.4 if deep else 1.0), ROOT, ROCK_LIT.lerp(MOONLIT, 0.3))
			# Hang a bit off the face so they read as roots, not ledges.
			if deep and _rng.randf() < 0.5:
				_root(c, top + Vector2(-dir * 4.0, 6.0), _rng.randf_range(60.0, 140.0), ROOT, Color(0, 0, 0, 0))


# --- Floating slabs ----------------------------------------------------------------------

func _paint_slabs() -> void:
	for r in _floats:
		var c := _cv("slab", r.position.x)
		var x := r.position.x
		var y := r.position.y
		var w := r.size.x
		var h := r.size.y
		# Body: a stone slab with a short broken underside (keeps to the rect's width).
		var body := PackedVector2Array([
			Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h * 0.55), Vector2(x + w - 4.0, y + h),
			Vector2(x + w * 0.78, y + h + 6.0), Vector2(x + w * 0.6, y + h + 20.0), Vector2(x + w * 0.46, y + h + 28.0),
			Vector2(x + w * 0.36, y + h + 14.0), Vector2(x + w * 0.18, y + h + 5.0), Vector2(x + 3.0, y + h - 2.0), Vector2(x, y + h * 0.5),
		])
		_cel(c, body, SLAB.darkened(0.25), SLAB.lerp(MOONLIT, 0.45), Vector2(4, 3), OUTLINE, 3.0)
		# Faceted shading and a crack.
		c.poly(PackedVector2Array([Vector2(x + w * 0.5, y + h * 0.5), Vector2(x + w - 2.0, y + h * 0.6), Vector2(x + w - 5.0, y + h - 1.0), Vector2(x + w * 0.62, y + h + 17.0)]), Color(ROCK_DEEP, 0.5))
		c.line(PackedVector2Array([Vector2(x + w * 0.3, y + 10.0), Vector2(x + w * 0.34, y + h * 0.7), Vector2(x + w * 0.42, y + h + 10.0)]), Color(OUTLINE, 0.8), 1.4)
		# Earth top, moonlit lip, grass.
		c.poly(PackedVector2Array([Vector2(x + 1.0, y), Vector2(x + w - 1.0, y), Vector2(x + w - 1.0, y + 7.0), Vector2(x + w * 0.5, y + 9.0), Vector2(x + 1.0, y + 7.0)]), EARTH)
		c.line(PackedVector2Array([Vector2(x, y), Vector2(x + w, y)]), OUTLINE, 3.0)
		c.line(PackedVector2Array([Vector2(x + 2.0, y + 2.5), Vector2(x + w - 2.0, y + 2.5)]), EARTH.lerp(MOONLIT, 0.65), 1.8)
		var gx := x + 4.0
		while gx < x + w - 4.0:
			if _rng.randf() < 0.7:
				_p._tuft(c, Vector2(gx, y + 1.0), _rng.randf_range(6.0, 12.0), GRASS)
			gx += _rng.randf_range(8.0, 16.0)
		_overhang(c, Vector2(x, y), -1.0)
		_overhang(c, Vector2(x + w, y), 1.0)
		# Roots and moss trailing beneath.
		for k in 3:
			_root(c, Vector2(x + w * _rng.randf_range(0.3, 0.7), y + h + 8.0), _rng.randf_range(14.0, 34.0), ROOT, Color(0, 0, 0, 0))
		# Soft moonlight under the slab so it reads as floating.
		_glow(_world, Vector2(x + w * 0.5, y - 6.0), w * 0.7, MOON_GLOW, 0.06, false).z_index = Z_BACK


# --- Hazards -----------------------------------------------------------------------------

func _paint_hazards() -> void:
	for h in _hazards:
		_brambles(h)


func _brambles(r: Rect2) -> void:
	var x0 := r.position.x
	var x1 := r.end.x
	var top := r.position.y
	var bot := r.end.y
	# A red haze behind the brambles, then a dark tangled mound along the bottom.
	_poly_chunked("thorns", PackedVector2Array([Vector2(x0 + 4, bot), Vector2(x0 + 10, top - 4), Vector2(x1 - 10, top - 4), Vector2(x1 - 4, bot)]), Color(THORN_RED, 0.1), Z_HAZARD)
	var x := x0
	while x < x1:
		var c := _cv("thorns", x, Z_HAZARD)
		var w := minf(_rng.randf_range(40.0, 80.0), x1 - x)
		var mound := PackedVector2Array()
		for i in 9:
			var u := i / 8.0
			mound.append(Vector2(x + u * w, bot - sin(u * PI) * r.size.y * _rng.randf_range(0.55, 0.85)))
		mound.append(Vector2(x + w, bot + 2.0))
		mound.append(Vector2(x, bot + 2.0))
		c.poly(mound, THORN)
		x += w * 0.7
	# Thorny stems arching up past the top line, with red barbs.
	x = x0 + 4.0
	while x < x1 - 4.0:
		var c := _cv("thorns", x, Z_HAZARD)
		var lean := _rng.randf_range(-0.6, 0.6)
		var hgt := r.size.y + _rng.randf_range(-2.0, 10.0)
		var foot := Vector2(x, bot)
		var tip := Vector2(clampf(x + lean * hgt, x0 + 2.0, x1 - 2.0), bot - hgt)
		var path := PackedVector2Array()
		for i in 6:
			var u := i / 5.0
			path.append(foot.lerp(tip, u) + Vector2(sin(u * PI) * lean * -10.0, 0))
		c.stroke(path, 5.5, 1.4, THORN)
		if _rng.randf() < 0.35:
			c.line(path.slice(2, 6), THORN_RED.darkened(0.45), 1.0)
		for i in range(1, 6):
			var p := path[i]
			var d := (path[i] - path[i - 1]).normalized()
			var nrm := d.orthogonal() * (1.0 if i % 2 == 0 else -1.0)
			var spike := p + nrm * 7.0 - d * 2.0
			c.poly(PackedVector2Array([p - d * 2.6, p + d * 2.6, spike]), THORN)
			if i >= 3 and _rng.randf() < 0.45:
				c.line(PackedVector2Array([p + nrm * 3.0, spike]), THORN_RED, 1.3)
		x += _rng.randf_range(8.0, 15.0)
	# Bright red barb tips on top, so the field reads as dangerous at a glance.
	x = x0 + 6.0
	while x < x1 - 6.0:
		var c := _cv("thorns", x, Z_HAZARD)
		var p := Vector2(x, top + _rng.randf_range(-4.0, 10.0))
		var a := deg_to_rad(_rng.randf_range(-40.0, 40.0))
		var d := Vector2(sin(a), -cos(a))
		c.poly(PackedVector2Array([p - d.orthogonal() * 3.6, p + d.orthogonal() * 3.6, p + d * 12.0]), THORN)
		c.line(PackedVector2Array([p + d * 5.0, p + d * 11.0]), THORN_RED.lightened(0.2), 1.6)
		x += _rng.randf_range(14.0, 26.0)
	# Thin dark outline along the base so it sits on the ground.
	_cv("thorns", x0, Z_HAZARD).line(PackedVector2Array([Vector2(x0, bot), Vector2(x1, bot)]), OUTLINE, 2.4)


# --- Props -------------------------------------------------------------------------------

func _paint_props() -> void:
	for p in _layout.get("props", []):
		var x := float(p.get("x", 0.0))
		var g := float(p.get("y", _floor_at(x)))
		var c := _cv("props", x, Z_PROPS)
		match str(p.get("type", "")):
			"cliff_edge":
				_cliff_pine(c, Vector2(CLIFF_X + 34.0, g + 2.0))
			"sitting_rock":
				_sitting_rock(c, x, g)
			"stone_lantern":
				_p._lantern(c, x, g)
			"grave_sword":
				_grave_sword(c, x, g)
			"dead_tree":
				_dead_tree(c, x, g)
			"shrine":
				_shrine(c, x, g)
			"torii":
				var tc := InkCanvas.new()
				tc.name = "RidgeTorii"
				tc.z_index = Z_PROPS
				tc.position = Vector2(x, g)
				tc.scale = Vector2.ONE * 1.12
				_p._torii(tc, 0.0, 0.0)
				_world.add_child(tc)
	for s in _layout.get("signs", []):
		var x := float(s["x"])
		var near_prop := false
		for p in _props_of("grave_sword"):
			if absf(float(p["x"]) - x) < 40.0:
				near_prop = true
		if not near_prop:
			_sign_stone(_cv("props", x, Z_PROPS), x, _floor_at(x))


func _cliff_pine(c: InkCanvas, foot: Vector2) -> void:
	# A wind-bent pine growing from the cliff lip and leaning out over the valley.
	var col := Color(0.035, 0.05, 0.11)
	var lit := Color(0.22, 0.29, 0.48)
	var trunk := PackedVector2Array()
	for v in [Vector2(0, 0), Vector2(-6, -36), Vector2(-22, -72), Vector2(-52, -100), Vector2(-92, -116), Vector2(-132, -132), Vector2(-162, -160), Vector2(-178, -196)]:
		trunk.append(foot + v)
	_limb(c, trunk, 24.0, 8.0, col)
	var lit_path := PackedVector2Array()
	for i in 6:
		lit_path.append(trunk[i] + Vector2(-4.0, -3.0) * (1.0 - i / 7.0))
	c.line(lit_path, lit, 2.0)
	# A secondary limb reaching right, back over the ledge.
	var limb := PackedVector2Array([trunk[3], trunk[3] + Vector2(30, -40), trunk[3] + Vector2(70, -62)])
	_limb(c, limb, 9.0, 4.0, col)
	var pads := [[trunk[3] + Vector2(78, -70), 50.0], [trunk[4] + Vector2(-6, -26), 58.0], [trunk[5] + Vector2(-44, -14), 54.0],
		[trunk[6] + Vector2(10, -24), 46.0], [trunk[7] + Vector2(-20, -14), 62.0], [trunk[7] + Vector2(-90, 4), 44.0]]
	for pd in pads:
		var at: Vector2 = pd[0]
		_p._pad(c, at, pd[1], 20.0, col, lit, 2.0)
	# Exposed roots gripping the edge.
	for k in 4:
		_root(c, foot + Vector2(-k * 8.0, 4.0), _rng.randf_range(20.0, 40.0), col, Color(0, 0, 0, 0))


## Thick tapered limb along a path, drawn as one quad per segment (robust for curves).
func _limb(c: InkCanvas, path: PackedVector2Array, w0: float, w1: float, col: Color) -> void:
	var n := path.size()
	for i in n - 1:
		var wa := lerpf(w0, w1, float(i) / (n - 1)) * 0.5
		var wb := lerpf(w0, w1, float(i + 1) / (n - 1)) * 0.5
		var nrm := (path[i + 1] - path[i]).normalized().orthogonal()
		c.poly(PackedVector2Array([path[i] + nrm * wa, path[i + 1] + nrm * wb, path[i + 1] - nrm * wb, path[i] - nrm * wa]), col)
		c.disc(path[i + 1], wb, col)


func _sitting_rock(c: InkCanvas, x: float, g: float) -> void:
	var pts := PackedVector2Array([Vector2(x - 46, g + 4), Vector2(x - 40, g - 14), Vector2(x - 24, g - 28), Vector2(x + 2, g - 32),
		Vector2(x + 26, g - 27), Vector2(x + 42, g - 12), Vector2(x + 48, g + 4)])
	_cel(c, pts, ROCK_LIT.darkened(0.15), ROCK_LIT.lerp(MOONLIT, 0.5), Vector2(5, 4), OUTLINE, 2.6)
	c.poly(PackedVector2Array([Vector2(x + 8, g - 30), Vector2(x + 30, g - 24), Vector2(x + 42, g - 8), Vector2(x + 44, g + 4), Vector2(x + 18, g + 4)]), Color(ROCK_DEEP, 0.35))
	# Moss cap and a crack.
	c.poly(PackedVector2Array([Vector2(x - 26, g - 26), Vector2(x + 2, g - 32), Vector2(x + 24, g - 27), Vector2(x + 10, g - 24), Vector2(x - 12, g - 23)]), GRASS.lerp(MOONLIT, 0.25))
	c.line(PackedVector2Array([Vector2(x - 10, g - 20), Vector2(x - 6, g - 8), Vector2(x - 12, g + 2)]), OUTLINE, 1.4)


func _sign_stone(c: InkCanvas, x: float, g: float) -> void:
	var tilt := _rng.randf_range(-0.06, 0.06)
	var pts := PackedVector2Array()
	var corners := [Vector2(-15, 2), Vector2(15, 2), Vector2(16, -30), Vector2(10, -44), Vector2(0, -48), Vector2(-10, -45), Vector2(-16, -32)]
	for v in corners:
		pts.append(Vector2(x, g) + Vector2(v).rotated(tilt))
	_cel(c, pts, STONE.darkened(0.3), STONE.lerp(MOONLIT, 0.45), Vector2(4, 3), OUTLINE, 2.4)
	# Carved glyph columns, faintly lit.
	for k in 2:
		var cx := -4.0 + k * 8.0
		var y := -38.0
		while y < -8.0:
			var a := Vector2(x, g) + Vector2(cx - 2.0, y).rotated(tilt)
			var b := Vector2(x, g) + Vector2(cx + 2.0, y + _rng.randf_range(2.0, 5.0)).rotated(tilt)
			c.line(PackedVector2Array([a, b]), Color(0.06, 0.07, 0.14), 1.8)
			c.line(PackedVector2Array([a + Vector2(0.5, 1), b + Vector2(0.5, 1)]), Color(SIGN_GLOW, 0.5), 0.8)
			y += _rng.randf_range(5.0, 8.0)
	# Moss at the foot.
	c.poly(PackedVector2Array([Vector2(x - 18, g + 2), Vector2(x - 12, g - 6), Vector2(x - 4, g - 3), Vector2(x + 6, g - 7), Vector2(x + 17, g + 2)]), GRASS)
	_pulse_glow(_world, Vector2(x, g - 26), 46.0, SIGN_GLOW, 0.12).z_index = Z_PROPS


func _grave_sword(c: InkCanvas, x: float, g: float) -> void:
	# A low cairn of stones, then the blade driven into the earth at a slant.
	for k in 5:
		var sx := x - 26.0 + k * 13.0 + _rng.randf_range(-3, 3)
		var w := _rng.randf_range(10.0, 16.0)
		var hh := _rng.randf_range(6.0, 11.0)
		_cel(c, PackedVector2Array([Vector2(sx - w * 0.5, g + 2), Vector2(sx - w * 0.4, g - hh * 0.7), Vector2(sx, g - hh), Vector2(sx + w * 0.45, g - hh * 0.6), Vector2(sx + w * 0.5, g + 2)]),
			STONE.darkened(0.35), STONE.lerp(MOONLIT, 0.35), Vector2(2, 2), OUTLINE, 1.6)
	var ang := deg_to_rad(-12.0)
	var d := Vector2(sin(-ang), -1.0).normalized()  # up the blade
	var nrm := d.orthogonal()
	var base := Vector2(x, g + 4.0)
	var guard := base + d * 74.0
	_cel(c, PackedVector2Array([base - nrm * 2.0, guard - nrm * 3.0, guard + nrm * 3.0, base + nrm * 2.0]), BLADE.darkened(0.25), Color(0.97, 0.98, 1.0), nrm * 1.5 * -1.0 + Vector2(0, 0.5), OUTLINE, 2.0)
	c.line(PackedVector2Array([base + d * 6.0 - nrm * 0.5, guard - d * 2.0 - nrm * 1.0]), Color(0.97, 0.98, 1.0, 0.9), 1.0)
	# Tsuba and the wrapped hilt.
	_cel(c, PackedVector2Array([guard - nrm * 8.0 - d * 1.5, guard + nrm * 8.0 - d * 1.5, guard + nrm * 8.0 + d * 2.5, guard - nrm * 8.0 + d * 2.5]), BRASS.darkened(0.2), BRASS.lightened(0.25), Vector2(1, 1), OUTLINE, 1.8)
	var pommel := guard + d * 30.0
	_cel(c, PackedVector2Array([guard - nrm * 2.6 + d * 2.5, pommel - nrm * 2.4, pommel + nrm * 2.4, guard + nrm * 2.6 + d * 2.5]), Color(0.1, 0.09, 0.14), Color(0.3, 0.3, 0.42), Vector2(1, 1), OUTLINE, 1.8)
	for k in 5:
		var p := guard + d * (6.0 + k * 5.0)
		c.line(PackedVector2Array([p - nrm * 2.4, p + nrm * 2.4 + d * 2.0]), Color(0.35, 0.3, 0.4), 1.2)
	# The tattered cloth tied below the tsuba, swaying in the wind (its own node).
	var cloth := InkCanvas.new()
	cloth.z_index = Z_PROPS
	cloth.position = guard + d * 6.0
	var strip := PackedVector2Array([Vector2(0, -2), Vector2(14, 0), Vector2(30, 6), Vector2(44, 10), Vector2(40, 14), Vector2(48, 20), Vector2(34, 18), Vector2(26, 13), Vector2(20, 16), Vector2(12, 8), Vector2(0, 4)])
	_cel(cloth, strip, CLOTH.darkened(0.2), CLOTH.lightened(0.15), Vector2(0, 2), OUTLINE, 1.8)
	var knot := PackedVector2Array([Vector2(-4, -4), Vector2(4, -4), Vector2(4, 5), Vector2(-4, 5)])
	_cel(cloth, knot, CLOTH.darkened(0.3), CLOTH, Vector2(1, 1), OUTLINE, 1.6)
	_world.add_child(cloth)
	_sway.append(cloth)


func _dead_tree(c: InkCanvas, x: float, g: float) -> void:
	var col := Color(0.07, 0.07, 0.12)
	var lit := Color(0.32, 0.36, 0.52)
	var trunk := PackedVector2Array()
	for i in 8:
		var u := i / 7.0
		trunk.append(Vector2(x + sin(u * 4.0) * 14.0 + u * 20.0, g - u * 210.0))
	_limb(c, trunk, 28.0, 8.0, col)
	var lp := PackedVector2Array()
	for i in 6:
		lp.append(trunk[i] + Vector2(-9.0 + i * 1.2, 0))
	c.line(lp, lit, 2.2)
	# Roots spreading over the ground.
	for s in [-1.0, 1.0, -0.5, 0.6]:
		c.stroke(PackedVector2Array([Vector2(x, g - 10), Vector2(x + s * 24.0, g - 3), Vector2(x + s * 46.0, g + 2)]), 9.0, 2.0, col)
	_branches(c, trunk[4], deg_to_rad(-140.0), 90.0, 9.0, 3, col, lit)
	_branches(c, trunk[5], deg_to_rad(-40.0), 80.0, 8.0, 3, col, lit)
	_branches(c, trunk[7], deg_to_rad(-100.0), 60.0, 6.0, 3, col, lit)
	_branches(c, trunk[6], deg_to_rad(-160.0), 70.0, 6.0, 2, col, lit)
	# A shimenawa rope with paper shide: the tree was once sacred.
	var ry := g - 70.0
	c.stroke(PackedVector2Array([Vector2(x - 12, ry - 4), Vector2(x + 6, ry + 4), Vector2(x + 24, ry)]), 6.0, 5.0, Color(0.7, 0.62, 0.46))
	for k in 2:
		var sx := x - 4.0 + k * 16.0
		var sy := ry + 2.0
		c.poly(PackedVector2Array([Vector2(sx, sy), Vector2(sx + 5, sy), Vector2(sx + 5, sy + 6), Vector2(sx + 1, sy + 6), Vector2(sx + 1, sy + 12), Vector2(sx + 6, sy + 12), Vector2(sx + 6, sy + 18), Vector2(sx, sy + 18)]), PAPER)


func _branches(c: InkCanvas, at: Vector2, ang: float, len: float, w: float, depth: int, col: Color, lit: Color) -> void:
	var end := at + Vector2(cos(ang), sin(ang)) * len
	var mid := at.lerp(end, 0.5) + Vector2(cos(ang + 1.2), sin(ang + 1.2)) * len * 0.1
	c.stroke(PackedVector2Array([at, mid, end]), w, w * 0.35, col)
	if sin(ang) < -0.2:
		c.line(PackedVector2Array([at + Vector2(-1, -1), mid + Vector2(-1, -1)]), lit, 1.0)
	if depth > 1:
		_branches(c, end, ang - _rng.randf_range(0.3, 0.6), len * 0.62, w * 0.6, depth - 1, col, lit)
		_branches(c, mid, ang + _rng.randf_range(0.4, 0.8), len * 0.5, w * 0.5, depth - 1, col, lit)


func _shrine(c: InkCanvas, x: float, g: float) -> void:
	_shrine_pos = Vector2(x, g)
	var wood := WOOD
	var wood_lit := wood.lerp(MOONLIT, 0.35)
	var roof := Color(0.12, 0.13, 0.22)
	# Two little stone foxes guarding it.
	for s in [-1.0, 1.0]:
		var fx: float = x + s * 76.0
		_cel(c, PackedVector2Array([Vector2(fx - 9, g), Vector2(fx + 9, g), Vector2(fx + 9, g - 8), Vector2(fx - 9, g - 8)]), STONE.darkened(0.3), STONE.lerp(MOONLIT, 0.35), Vector2(2, 2), OUTLINE, 1.8)
		var fox := PackedVector2Array([Vector2(fx - 7, g - 8), Vector2(fx + 7, g - 8), Vector2(fx + 6, g - 22), Vector2(fx + s * 3.0 + 2.0, g - 30),
			Vector2(fx + s * 3.0 + 4.0, g - 38), Vector2(fx + s * 3.0, g - 34), Vector2(fx + s * 3.0 - 4.0, g - 38), Vector2(fx + s * 3.0 - 3.0, g - 29), Vector2(fx - 6, g - 20)])
		_cel(c, fox, STONE.darkened(0.25), STONE.lerp(MOONLIT, 0.45), Vector2(2, 2), OUTLINE, 1.8)
		c.line(PackedVector2Array([Vector2(fx - 5, g - 20), Vector2(fx + 5, g - 20)]), CLOTH, 2.4)  # red bib
	# Stone plinth.
	_cel(c, PackedVector2Array([Vector2(x - 50, g + 1), Vector2(x + 50, g + 1), Vector2(x + 46, g - 14), Vector2(x - 46, g - 14)]), STONE.darkened(0.2), STONE.lerp(MOONLIT, 0.4), Vector2(0, 3))
	_cel(c, PackedVector2Array([Vector2(x - 40, g - 14), Vector2(x + 40, g - 14), Vector2(x + 38, g - 26), Vector2(x - 38, g - 26)]), STONE.darkened(0.1), STONE.lerp(MOONLIT, 0.45), Vector2(0, 3))
	# Wooden body with vermilion posts.
	_cel(c, PackedVector2Array([Vector2(x - 30, g - 26), Vector2(x + 30, g - 26), Vector2(x + 30, g - 84), Vector2(x - 30, g - 84)]), wood, wood_lit, Vector2(5, 0))
	for s in [-1.0, 1.0]:
		var px: float = x + s * 28.0
		_cel(c, PackedVector2Array([Vector2(px - 4, g - 26), Vector2(px + 4, g - 26), Vector2(px + 4, g - 86), Vector2(px - 4, g - 86)]), VERMILION.darkened(0.15), VERMILION_LIT, Vector2(2, 0), OUTLINE, 2.0)
	# Closed lattice doors with a warm slit of light between them.
	c.inked(PackedVector2Array([Vector2(x - 20, g - 30), Vector2(x + 20, g - 30), Vector2(x + 20, g - 76), Vector2(x - 20, g - 76)]), Color(0.1, 0.08, 0.1), OUTLINE, 2.0)
	c.poly(PackedVector2Array([Vector2(x - 1.5, g - 31), Vector2(x + 1.5, g - 31), Vector2(x + 1.5, g - 75), Vector2(x - 1.5, g - 75)]), SHRINE_WARM)
	for k in 3:
		var ly := g - 40.0 - k * 12.0
		c.line(PackedVector2Array([Vector2(x - 19, ly), Vector2(x + 19, ly)]), Color(0.3, 0.22, 0.2), 1.4)
	for k in [-12.0, -6.0, 6.0, 12.0]:
		c.line(PackedVector2Array([Vector2(x + k, g - 30), Vector2(x + k, g - 76)]), Color(0.3, 0.22, 0.2), 1.4)
	# Rope and paper streamers.
	c.line(PackedVector2Array([Vector2(x - 32, g - 82), Vector2(x, g - 76), Vector2(x + 32, g - 82)]), Color(0.82, 0.74, 0.55), 3.6)
	for k in 3:
		var sx := x - 18.0 + k * 18.0
		c.line(PackedVector2Array([Vector2(sx, g - 79), Vector2(sx + 3, g - 72), Vector2(sx - 1, g - 66), Vector2(sx + 2, g - 60)]), PAPER, 2.4)
	# Sweeping roof.
	var top := PackedVector2Array()
	for i in 11:
		var u := i / 10.0
		top.append(Vector2(lerpf(x - 58, x + 58, u), g - 84 - pow(absf(u - 0.5) * 2.0, 2.4) * 12.0))
	var ridge := PackedVector2Array([Vector2(x + 30, g - 124), Vector2(x - 30, g - 124)])
	_cel(c, top + ridge, roof, roof.lerp(MOONLIT, 0.45), Vector2(6, 4), OUTLINE, 2.6)
	_cel(c, PackedVector2Array([Vector2(x - 38, g - 130), Vector2(x + 38, g - 130), Vector2(x + 34, g - 122), Vector2(x - 34, g - 122)]), roof.darkened(0.3), roof.lerp(MOONLIT, 0.5), Vector2(0, 2), OUTLINE, 2.0)
	for s in [-1.0, 1.0]:
		var cx: float = x + s * 26.0
		c.line(PackedVector2Array([Vector2(cx - 7, g - 140), Vector2(cx, g - 130), Vector2(cx + 7, g - 140)]), BRASS, 2.4)
	# Offerings: a candle stub, a sake cup, a stacked pair of stones.
	_cel(c, PackedVector2Array([Vector2(x - 34, g - 26), Vector2(x - 28, g - 26), Vector2(x - 28, g - 38), Vector2(x - 34, g - 38)]), PAPER.darkened(0.2), PAPER, Vector2(1, 0), OUTLINE, 1.4)
	_cel(c, PackedVector2Array([Vector2(x + 26, g - 26), Vector2(x + 36, g - 26), Vector2(x + 38, g - 32), Vector2(x + 24, g - 32)]), Color(0.85, 0.85, 0.9), Color(1, 1, 1), Vector2(1, 1), OUTLINE, 1.4)


## The lit state of the shrine (shown when rested at) and its warm lights.
func _build_shrine_lights() -> void:
	if _shrine_pos == Vector2.ZERO:
		return
	var x := _shrine_pos.x
	var g := _shrine_pos.y
	var holder := Node2D.new()
	holder.name = "RidgeShrine"
	holder.z_index = Z_PROPS
	_world.add_child(holder)
	# Small warm glow even before resting: it should look inviting.
	_shrine_glow_i = _flicker.size()
	_glow(holder, Vector2(x, g - 52), 150.0, SHRINE_WARM, 0.14)
	_shrine_core_i = _flicker.size()
	_glow(holder, Vector2(x - 31, g - 42), 22.0, LAMP, 0.0)
	_shrine_lit = InkCanvas.new()
	var lc: InkCanvas = _shrine_lit
	# Doors opened: a warm interior, a round mirror, the candle lit.
	lc.inked(PackedVector2Array([Vector2(x - 20, g - 30), Vector2(x + 20, g - 30), Vector2(x + 20, g - 76), Vector2(x - 20, g - 76)]), Color(0.75, 0.42, 0.2), OUTLINE, 2.0)
	lc.poly(PackedVector2Array([Vector2(x - 15, g - 30), Vector2(x + 15, g - 30), Vector2(x + 12, g - 70), Vector2(x - 12, g - 70)]), SHRINE_WARM)
	lc.disc(Vector2(x, g - 52), 9.0, Color(1.0, 0.92, 0.7))
	lc.disc(Vector2(x, g - 52), 6.0, Color(1.0, 0.98, 0.9))
	for s in [-1.0, 1.0]:
		lc.inked(PackedVector2Array([Vector2(x + s * 20, g - 30), Vector2(x + s * 27, g - 32), Vector2(x + s * 27, g - 74), Vector2(x + s * 20, g - 76)]), Color(0.16, 0.11, 0.12), OUTLINE, 1.6)
	lc.poly(PackedVector2Array([Vector2(x - 33, g - 38), Vector2(x - 31, g - 46), Vector2(x - 29, g - 38)]), LAMP)
	lc.disc(Vector2(x - 31, g - 39.5), 1.4, Color(1, 0.97, 0.85))
	lc.line(PackedVector2Array([Vector2(x - 46, g - 14.5), Vector2(x + 46, g - 14.5)]), Color(SHRINE_WARM, 0.7), 1.6)
	lc.modulate.a = 0.0
	holder.add_child(lc)
	# Motes rising from the shrine once lit.
	var motes := _p._fireflies(Vector2(x, g - 60), Vector2(70, 50), 14)
	motes.name = "ShrineMotes"
	motes.color = SHRINE_WARM
	motes.gravity = Vector2(0, -14)
	motes.emitting = false
	motes.z_index = 0
	holder.add_child(motes)


# --- Gate --------------------------------------------------------------------------------

func _build_gate() -> void:
	var gates: Array = _layout.get("gates", [])
	if gates.is_empty():
		return
	var r: Array = gates[0]["rect"]
	var x := float(r[0])
	var y := float(r[1])
	var w := float(r[2])
	var h := float(r[3])
	_gate_pos = Vector2(x + w * 0.5, y + h)
	var root := Node2D.new()
	root.name = "RidgeGate"
	_world.add_child(root)
	# Posts behind the gate.
	var posts := InkCanvas.new()
	posts.z_index = Z_PROPS
	root.add_child(posts)
	for s in [-1.0, 1.0]:
		var px: float = x + w * 0.5 + s * (w * 0.5 + 9.0)
		_cel(posts, PackedVector2Array([Vector2(px - 8, y + h + 1), Vector2(px + 8, y + h + 1), Vector2(px + 7, y - 30), Vector2(px - 7, y - 30)]), WOOD.darkened(0.2), WOOD.lerp(MOONLIT, 0.35), Vector2(3, 0), OUTLINE, 2.4)
		_cel(posts, PackedVector2Array([Vector2(px - 11, y + h + 1), Vector2(px + 11, y + h + 1), Vector2(px + 10, y + h - 14), Vector2(px - 10, y + h - 14)]), STONE.darkened(0.3), STONE.lerp(MOONLIT, 0.35), Vector2(2, 2), OUTLINE, 2.0)
	# The barred panel, clipped so it can slide up into the housing.
	var clip := Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.position = Vector2(x - 6.0, y - 4.0)
	clip.size = Vector2(w + 12.0, h + 8.0)
	clip.z_index = Z_GATE
	root.add_child(clip)
	var panel := InkCanvas.new()
	panel.position = Vector2(6.0, 4.0)
	clip.add_child(panel)
	_gate = panel
	var bars := 3
	for k in bars:
		var bx := k * w / bars
		_cel(panel, PackedVector2Array([Vector2(bx + 0.5, 0), Vector2(bx + w / bars - 0.5, 0), Vector2(bx + w / bars - 0.5, h - 10), Vector2(bx + w / bars * 0.5, h), Vector2(bx + 0.5, h - 10)]),
			WOOD, WOOD.lerp(MOONLIT, 0.4), Vector2(2.5, 0), OUTLINE, 2.0)
	for by in [h * 0.12, h * 0.5, h * 0.84]:
		_cel(panel, PackedVector2Array([Vector2(-2, by), Vector2(w + 2, by), Vector2(w + 2, by + 9), Vector2(-2, by + 9)]), IRON, IRON.lerp(MOONLIT, 0.5), Vector2(0, 2), OUTLINE, 2.0)
		for k in 3:
			panel.disc(Vector2(w * (k + 0.5) / 3.0, by + 4.5), 1.6, IRON.lerp(MOONLIT, 0.7))
	# The warden's seal: a paper talisman with a red glyph.
	var ty := h * 0.26
	panel.inked(PackedVector2Array([Vector2(w * 0.5 - 7, ty), Vector2(w * 0.5 + 7, ty), Vector2(w * 0.5 + 7, ty + 40), Vector2(w * 0.5 - 7, ty + 40)]), PAPER, OUTLINE, 1.6)
	panel.line(PackedVector2Array([Vector2(w * 0.5, ty + 5), Vector2(w * 0.5, ty + 34)]), THORN_RED, 2.2)
	panel.line(PackedVector2Array([Vector2(w * 0.5 - 4, ty + 12), Vector2(w * 0.5 + 4, ty + 15)]), THORN_RED, 1.8)
	panel.line(PackedVector2Array([Vector2(w * 0.5 - 4, ty + 22), Vector2(w * 0.5 + 4, ty + 26)]), THORN_RED, 1.8)
	_pulse_glow(panel, Vector2(w * 0.5, ty + 20), 34.0, THORN_GLOW, 0.22)
	# Housing beam and small roof in front, which the panel slides up behind.
	var housing := InkCanvas.new()
	housing.z_index = Z_GATE
	root.add_child(housing)
	_gate_housing = housing
	var cx := x + w * 0.5
	_cel(housing, PackedVector2Array([Vector2(cx - 36, y - 18), Vector2(cx + 36, y - 18), Vector2(cx + 36, y + 2), Vector2(cx - 36, y + 2)]), WOOD.darkened(0.1), WOOD.lerp(MOONLIT, 0.4), Vector2(0, 3), OUTLINE, 2.6)
	var top := PackedVector2Array()
	for i in 9:
		var u := i / 8.0
		top.append(Vector2(lerpf(cx - 50, cx + 50, u), y - 18 - pow(absf(u - 0.5) * 2.0, 2.4) * 10.0))
	var rd := PackedVector2Array([Vector2(cx + 28, y - 40), Vector2(cx - 28, y - 40)])
	_cel(housing, top + rd, Color(0.12, 0.13, 0.22), Color(0.12, 0.13, 0.22).lerp(MOONLIT, 0.45), Vector2(5, 3), OUTLINE, 2.6)
	housing.line(PackedVector2Array([Vector2(cx - 34, y - 6), Vector2(cx + 34, y - 6)]), Color(OUTLINE, 0.7), 1.4)
	for s in [-1.0, 1.0]:
		housing.disc(Vector2(cx + s * 26.0, y - 8.0), 2.4, IRON.lerp(MOONLIT, 0.6))


func _open_gate() -> void:
	if _gate == null or _gate_open:
		return
	_gate_open = true
	var h := _gate_pos.y - (_gate.get_parent() as Control).position.y
	var tw := create_tween()
	tw.tween_property(_gate, "position:y", _gate.position.y + 4.0, 0.08)  # a jolt as the bar gives
	tw.tween_property(_gate, "position:y", _gate.position.y - h - 10.0, 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	if _gate_housing:
		var shake := create_tween()
		for k in 6:
			shake.tween_property(_gate_housing, "position:x", (2.0 if k % 2 == 0 else -2.0) * (1.0 - k / 6.0), 0.06)
		shake.tween_property(_gate_housing, "position:x", 0.0, 0.06)
	_dust(_gate_pos, Vector2(36, 4), 46)
	_dust(_gate_pos + Vector2(0, -250), Vector2(30, 6), 18)


func _dust(at: Vector2, extents: Vector2, amount: int) -> void:
	var p := CPUParticles2D.new()
	p.texture = Painter.glow_texture()
	p.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	p.one_shot = true
	p.explosiveness = 0.75
	p.amount = amount
	p.lifetime = 1.3
	p.position = at
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = extents
	p.direction = Vector2(0, -1)
	p.spread = 85.0
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 95.0
	p.gravity = Vector2(0, 30)
	p.damping_min = 30.0
	p.damping_max = 60.0
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.32
	p.color = Color(0.6, 0.66, 0.82, 0.55)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	p.z_index = Z_GATE + 1
	_world.add_child(p)
	p.emitting = true
	get_tree().create_timer(2.5).timeout.connect(p.queue_free)


# --- Events ------------------------------------------------------------------------------

func event(name: StringName, data: Dictionary = {}) -> void:
	var id := str(data.get("id", ""))
	match name:
		&"gate_open":
			_open_gate()
		&"shrine_rest", &"checkpoint":
			if _is_shrine(id):
				_light_shrine()
			else:
				_checkpoint_flash(id)


func _is_shrine(id: String) -> bool:
	for c in _layout.get("checkpoints", []):
		if str(c.get("id", "")) == id:
			return c.get("shrine", false)
	return false


func _light_shrine() -> void:
	if _shrine_lit == null:
		return
	var instant := _clock < 0.25  # resumed at the shrine: just be lit
	var flare := _glow(_shrine_lit.get_parent(), _shrine_pos + Vector2(0, -56), 260.0, SHRINE_WARM, 0.0, false)
	var t := create_tween()
	if not instant:
		t.tween_property(flare, "modulate:a", 0.75, 0.15)
		t.tween_property(flare, "modulate:a", 0.0, 1.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t.tween_callback(flare.queue_free)
		var grow := create_tween()
		grow.tween_property(flare, "scale", flare.scale * 1.35, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_dust(_shrine_pos + Vector2(0, -40), Vector2(40, 30), 10)
	else:
		flare.queue_free()
	if _shrine_rested:
		return
	_shrine_rested = true
	var dur := 0.01 if instant else 0.9
	create_tween().tween_property(_shrine_lit, "modulate:a", 1.0, dur)
	create_tween().tween_method(func(v: float): _flicker_base[_shrine_glow_i] = v, _flicker_base[_shrine_glow_i], 0.42, dur)
	create_tween().tween_method(func(v: float): _flicker_base[_shrine_core_i] = v, 0.0, 0.7, dur)
	var motes := _shrine_lit.get_parent().get_node_or_null("ShrineMotes")
	if motes:
		motes.emitting = true


func _checkpoint_flash(id: String) -> void:
	var pos := Vector2.INF
	for c in _layout.get("checkpoints", []):
		if str(c.get("id", "")) == id:
			var p: Array = c["pos"]
			pos = Vector2(float(p[0]), float(p[1]))
	if pos == Vector2.INF or _clock < 0.25:
		return
	if _flash_at.has(id) and _clock - float(_flash_at[id]) < 1.0:
		return  # shrine_rest and checkpoint arrive together
	_flash_at[id] = _clock
	var s := _glow(_lights, pos + Vector2(0, -40), 120.0, MOON_GLOW, 0.0, false)
	var t := create_tween()
	t.tween_property(s, "modulate:a", 0.45, 0.15)
	t.tween_property(s, "modulate:a", 0.0, 1.1)
	t.tween_callback(s.queue_free)


func set_mood(mood: String, amount: float, seconds: float = 1.2) -> void:
	super.set_mood(mood, amount, seconds)
	if mood == "dim" and _bg_root:
		var c := Color(1.0 - amount * 0.7, 1.0 - amount * 0.75, 1.0 - amount * 0.7)
		_bg_root.create_tween().tween_property(_bg_root, "modulate", c, seconds)


# --- Foreground ---------------------------------------------------------------------------

func _paint_foreground() -> void:
	var c := InkCanvas.new()
	c.name = "RidgeFore"
	c.z_index = Z_FORE
	c.modulate.a = FORE_ALPHA
	_world.add_child(c)
	_fore = c
	var f := FORE_MOTION
	var u := _cam_l * (1.0 + f) - f * REF_CAM.x - 800.0
	var u1 := _cam_r * (1.0 + f) - f * REF_CAM.x + 900.0
	var rim := Color(0.14, 0.2, 0.36)
	var next_branch := u + 700.0
	while u < u1:
		var cam_x := (u + f * REF_CAM.x) / (1.0 + f)  # camera x that sees this at screen centre
		var w := _rng.randf_range(100.0, 220.0)
		var gy := _lowest_floor(cam_x - 260.0, cam_x + 260.0)
		var y := gy + _rng.randf_range(176.0, 192.0)
		var pts := PackedVector2Array()
		for i in 11:
			var t := i / 10.0
			pts.append(Vector2(u + t * w, y - sin(t * PI) * _rng.randf_range(14.0, 26.0)))
		var ridge := pts.duplicate()
		pts.append(Vector2(u + w, y + 500.0))
		pts.append(Vector2(u, y + 500.0))
		c.poly(pts, SILHOUETTE)
		c.line(ridge.slice(0, 6), rim, 1.5)
		for k in 6:
			_p._tuft(c, Vector2(u + _rng.randf() * w, y - 10.0), _rng.randf_range(16.0, 34.0), SILHOUETTE)
		if _rng.randf() < 0.3:
			_pampas_dark(c, Vector2(u + w * 0.5, y - 12.0), _rng.randf_range(50.0, 80.0))
		if u > next_branch:
			# A pine bough reaching in from the top of the screen.
			var hy := _highest_floor(cam_x - 300.0, cam_x + 300.0) - 470.0
			_bough(c, Vector2(u, hy), _rng.randf_range(160.0, 260.0), rim)
			next_branch = u + _rng.randf_range(1500.0, 2400.0)
		u += w + _rng.randf_range(220.0, 620.0)


func _pampas_dark(c: InkCanvas, foot: Vector2, h: float) -> void:
	for k in 4:
		var a := deg_to_rad(_rng.randf_range(-26.0, 10.0))
		var tip := foot + Vector2(sin(a), -cos(a)) * h * _rng.randf_range(0.8, 1.1)
		c.stroke(PackedVector2Array([foot, foot.lerp(tip, 0.5) + Vector2(-4, 0), tip]), 3.0, 0.8, SILHOUETTE)
		c.stroke(PackedVector2Array([tip, tip + Vector2(-8, -8), tip + Vector2(-20, -12)]), 7.0, 2.0, Color(0.06, 0.08, 0.16))


func _bough(c: InkCanvas, at: Vector2, len: float, rim: Color) -> void:
	var path := PackedVector2Array()
	for i in 6:
		var t := i / 5.0
		path.append(at + Vector2(t * len, 40.0 + t * 50.0 - t * t * 30.0))
	c.stroke(path, 16.0, 4.0, SILHOUETTE)
	for k in 4:
		var p := path[1 + k]
		_p._pad(c, p + Vector2(0, 14), _rng.randf_range(40.0, 60.0), 16.0, SILHOUETTE, rim)
	c.poly(PackedVector2Array([at + Vector2(-40, -200), at + Vector2(30, -200), path[1], at + Vector2(-40, 60)]), SILHOUETTE)


# --- Screen grade ---------------------------------------------------------------------------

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
	if hud is CanvasLayer and hud.layer <= 1:
		hud.layer = 3


# --- Per frame ------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	var cam := get_viewport().get_camera_2d()
	if cam:
		var c := cam.get_screen_center_position()
		var z := cam.zoom.x
		var vs := get_viewport().get_visible_rect().size
		var pad := (vs - VIEW) * 0.5
		for l in _bg_layers:
			var m: Vector2 = l[1]
			(l[0] as Node2D).position = Vector2(-(c.x - REF_CAM.x) * m.x * z, -(c.y - REF_CAM.y) * m.y * z) + pad
		if _fore:
			_fore.position.x = -(c.x - REF_CAM.x) * FORE_MOTION
		if _fx:
			_fx.position = c
	for i in _flicker.size():
		var f := 0.88 + 0.08 * sin(_clock * 6.1 + i * 1.7) + 0.04 * sin(_clock * 13.3 + i * 2.9)
		_flicker[i].modulate.a = _flicker_base[i] * f
	for i in _pulse.size():
		_pulse[i].modulate.a = _pulse_base[i] * (0.7 + 0.3 * sin(_clock * 2.1 + i * 1.3))
	for i in _drifters.size():
		_drifters[i].position.x = sin(_clock * (0.05 + i * 0.021) + i * 1.3) * 60.0
	for i in _stars.size():
		_stars[i].modulate.a = 0.65 + 0.35 * sin(_clock * (0.9 + i * 0.6) + i * 2.0)
	for i in _sway.size():
		_sway[i].rotation = 0.12 + sin(_clock * 2.3 + i) * 0.16 + sin(_clock * 5.7 + i * 2.0) * 0.05
