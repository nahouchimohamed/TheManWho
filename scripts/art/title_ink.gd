extends Control

## Title screen art, ink style: a moonlit valley in mist with a far-off torii, and the
## samurai standing on a cliff edge under a leaning pine, scarf in the wind.
## Pure decoration: the menu lives in title.gd.

const W := 1280.0
const H := 720.0
const INK := Color(0.04, 0.04, 0.045)

var _painter: Node  # the level's brush painter, reused for trees
var _mist: Array[Node2D] = []
var _clock := 0.0
var _hero: RigBase


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painter = load("res://scripts/art/torii_path_ink.gd").new()
	_painter._rng.seed = 33

	add_child(_sky())
	var far := InkCanvas.new()
	_painter._paint_mountains(far, -100.0, W + 100.0, 470.0, 230.0, Color(0.6, 0.6, 0.61))
	add_child(far)
	add_child(_mist_band(430.0, 0.55))
	var mid := InkCanvas.new()
	_painter._paint_mountains(mid, -100.0, W + 100.0, 560.0, 170.0, Color(0.46, 0.46, 0.47))
	var x := 40.0
	while x < 700.0:
		_painter._pine(mid, Vector2(x, 600.0), _painter._rng.randf_range(110.0, 170.0), Color(0.4, 0.4, 0.41))
		x += _painter._rng.randf_range(60.0, 130.0)
	add_child(mid)
	var torii := InkCanvas.new()
	torii.position = Vector2(470, 560)
	torii.scale = Vector2(0.32, 0.32)
	_painter._torii(torii, 0.0, 0.0)
	torii.modulate = Color(1, 1, 1, 0.75)
	add_child(torii)
	add_child(_mist_band(540.0, 0.7))
	add_child(_mist_band(640.0, 0.5))

	var cliff := InkCanvas.new()
	_paint_cliff(cliff)
	add_child(cliff)

	_hero = RoninRig.new()
	_hero.position = Vector2(938, 488)
	_hero.scale = Vector2(2.1, 2.1)
	_hero.flip_h = true  # looking out over the valley
	add_child(_hero)
	_hero.play(&"idle")

	add_child(_ash())
	add_child(_ink_filter())
	_painter.free()


func _process(delta: float) -> void:
	_clock += delta
	for i in _mist.size():
		var m := _mist[i]
		m.position.x = sin(_clock * (0.07 + i * 0.03) + i) * 60.0


func _sky() -> Control:
	var gt := GradientTexture2D.new()
	gt.width = 4
	gt.height = 256
	gt.fill_to = Vector2(0, 1)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0.22, 0.22, 0.24), Color(0.55, 0.55, 0.56), Color(0.7, 0.7, 0.7)])
	gt.gradient = g
	var r := TextureRect.new()
	r.texture = gt
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var moon := InkCanvas.new()
	moon.disc(Vector2(1010, 190), 120, Color(0.9, 0.9, 0.88, 0.1))
	moon.disc(Vector2(1010, 190), 92, Color(0.9, 0.9, 0.88, 0.95))
	r.add_child(moon)
	return r


func _mist_band(y: float, alpha: float) -> Node2D:
	var holder := Node2D.new()
	var gt := GradientTexture2D.new()
	gt.width = 4
	gt.height = 128
	gt.fill_to = Vector2(0, 1)
	var g := Gradient.new()
	var c := Color(0.75, 0.75, 0.75)
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(c, 0.0), Color(c, alpha), Color(c, 0.0)])
	gt.gradient = g
	var s := Sprite2D.new()
	s.texture = gt
	s.centered = false
	s.position = Vector2(-200, y - 90)
	s.scale = Vector2((W + 400) / 4.0, 180.0 / 128.0)
	holder.add_child(s)
	_mist.append(holder)
	return holder


func _paint_cliff(c: InkCanvas) -> void:
	# Rock outcrop on the right, the samurai at its lip.
	var rock := PackedVector2Array([
		Vector2(760, H + 10), Vector2(790, 600), Vector2(838, 540), Vector2(880, 500), Vector2(960, 486),
		Vector2(1060, 482), Vector2(1150, 470), Vector2(1240, 450), Vector2(W + 20, 440), Vector2(W + 20, H + 10),
	])
	c.inked(rock, Color(0.13, 0.13, 0.14), INK, 4.0)
	for seam in [
		[Vector2(850, 530), Vector2(900, 580), Vector2(880, 660)],
		[Vector2(1000, 500), Vector2(1040, 560), Vector2(1020, 640), Vector2(1060, 710)],
		[Vector2(1160, 480), Vector2(1180, 540), Vector2(1230, 600)],
	]:
		c.stroke(PackedVector2Array(seam), 3.0, 0.5, Color(0.07, 0.07, 0.07))
	# Ridge highlight where the moon catches the edge.
	c.stroke(PackedVector2Array([Vector2(840, 538), Vector2(880, 502), Vector2(960, 488), Vector2(1060, 484)]), 2.5, 1.0, Color(0.42, 0.42, 0.43))
	for k in 18:
		_painter._tuft(c, Vector2(850 + k * 24.0 + _painter._rng.randf_range(-6, 6), 500 - minf(k, 9.0) * 1.0), _painter._rng.randf_range(8.0, 16.0), Color(0.06, 0.06, 0.06))
	# Leaning pine over the drop.
	var trunk := PackedVector2Array([Vector2(1150, 474), Vector2(1120, 380), Vector2(1060, 300), Vector2(960, 250), Vector2(870, 236)])
	c.stroke(trunk, 26.0, 8.0, Color(0.06, 0.06, 0.065))
	c.stroke(PackedVector2Array([Vector2(1080, 320), Vector2(1110, 260), Vector2(1100, 210)]), 10.0, 3.0, Color(0.06, 0.06, 0.065))
	for pad in [[Vector2(880, 232), 90.0], [Vector2(1000, 250), 70.0], [Vector2(1100, 206), 60.0], [Vector2(790, 250), 55.0]]:
		_painter._pad(c, pad[0], pad[1], 18.0, Color(0.05, 0.05, 0.055))


func _ash() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 60
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(760, 10)
	p.position = Vector2(W * 0.5, -20)
	p.direction = Vector2(-0.4, 1)
	p.spread = 20.0
	p.gravity = Vector2(0, 10)
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 55.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.5
	p.color = Color(0.92, 0.92, 0.92, 0.6)
	return p


func _ink_filter() -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/ink_screen.gdshader")
	rect.material = mat
	return rect
