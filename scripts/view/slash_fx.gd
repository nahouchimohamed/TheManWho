class_name SlashFx
extends Node2D

## Short-lived slash and impact effects, drawn in code. Also the life-drain smoke.

const LIFE := 0.4

var kind := "cross"
var dir := 1.0
var color := Color(0.88, 0.94, 1.0)
var targets: Array = []   # where the smoke comes from, local positions (kind "drain")
var _t := 0.0
static var _soft: GradientTexture2D


static func spawn(parent: Node, fx: String, at: Vector2, facing: float) -> SlashFx:
	var node := SlashFx.new()
	node.kind = fx
	node.dir = facing
	node.top_level = true
	node.z_index = 1 if fx == "drain" else 6  # smoke stays behind the fighters
	parent.add_child(node)
	node.global_position = at
	return node


func _process(delta: float) -> void:
	_t += delta
	if kind != "drain" and _t >= LIFE:
		queue_free()
		return
	queue_redraw()


## A tapered blade of light from a to b, growing fast and then thinning.
func _cut(a: Vector2, b: Vector2, width: float, delay: float = 0.0) -> void:
	var u := (_t - delay) / (LIFE - delay)
	if u <= 0.0 or u >= 1.0:
		return
	var tip := a.lerp(b, minf(u * 5.0, 1.0))
	var w := width * (1.0 - u)
	var side := (b - a).orthogonal().normalized()
	var mid := a.lerp(tip, 0.5)
	if a.distance_to(tip) < 2.0 or w < 0.4:
		return
	draw_colored_polygon(PackedVector2Array([a, mid + side * w * 2.2, tip, mid - side * w * 2.2]), Color(0.3, 0.45, 1.0, 0.35 * (1.0 - u)))
	draw_colored_polygon(PackedVector2Array([a, mid + side * w, tip, mid - side * w]), Color(color, 1.0 - u * 0.6))


## A soft round puff of smoke.
func _puff(at: Vector2, radius: float, tint: Color) -> void:
	if _soft == null:
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = fade
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 64
		_soft.height = 64
	draw_texture_rect(_soft, Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, tint)


## Shadow torn off each enemy, billowing and drifting into his open hand.
func _smoke() -> void:
	var rise := minf(_t * 3.0, 1.0)
	for k in targets.size():
		var from: Vector2 = targets[k]
		var side := from.orthogonal().normalized()
		for i in 80:
			var u := fposmod(_t * (0.75 + 0.06 * (i % 5)) + i * 0.618 + k * 0.31, 1.0)
			var swell := sin(u * PI)
			var wander := sin(u * 7.0 + i * 1.7 + _t * 2.2) * 20.0 * swell + ((i % 7) - 3) * 6.0 * (1.0 - u)
			var at := from.lerp(Vector2.ZERO, u * u * (3.0 - 2.0 * u)) + side * wander + Vector2(0, -34.0 * swell)
			var r := (5.5 + (i % 4) * 3.0) * (0.55 + swell * 0.9) * (1.0 - u * 0.5)
			var a := rise * minf(u * 6.0, 1.0) * (1.0 - u * 0.35)
			# Each puff trails a short tail, so it reads as smoke being pulled.
			var back := from.normalized() * r * 1.3
			_puff(at, r * 1.6, Color(0.45, 0.4, 0.75, 0.13 * a))  # faint fringe, so it reads at night
			_puff(at + back, r * 0.7, Color(0.0, 0.0, 0.02, 0.55 * a))
			_puff(at, r, Color(0.0, 0.0, 0.02, 0.7 * a))
		for i in 9:  # dark wisps still clinging to the enemy
			var u := fposmod(_t * 1.1 + i * 0.29, 1.0)
			_puff(from + Vector2(sin(i * 2.3 + _t * 3.0) * 18.0, 14.0 - 46.0 * u), 13.0 * (1.0 - u) + 4.0, Color(0.03, 0.0, 0.07, 0.8 * (1.0 - u) * rise))
	_puff(Vector2.ZERO, 20.0 + sin(_t * 11.0) * 3.0, Color(0.38, 0.24, 0.66, 0.45))
	_puff(Vector2.ZERO, 12.0, Color(0.02, 0.0, 0.05, 0.95))


func _draw() -> void:
	var u := clampf(_t / LIFE, 0.0, 1.0)
	match kind:
		"swap":  # a weapon change: a quick closing ring of its colour
			draw_arc(Vector2.ZERO, 62.0 * (1.0 - u) + 6.0, u * 5.0, u * 5.0 + TAU * 0.8, 32, Color(color, 1.0 - u), 5.0 * (1.0 - u) + 1.0, true)
		"spark":  # a normal hit: a hard white star and a few streaks thrown onward
			var k := clampf(_t / 0.11, 0.0, 1.0)
			if k < 1.0:  # a four-pointed glint, gone in a tenth of a second
				for i in 4:
					var d := Vector2.from_angle(i * PI / 2.0 + 0.35)
					var long := (24.0 if i % 2 == 0 else 14.0) * (1.0 - k * 0.5)
					draw_colored_polygon(PackedVector2Array([d.orthogonal() * 3.0, d * long, -d.orthogonal() * 3.0]), Color(1, 1, 1, 1.0 - k))
			for i in 7:
				var a := (i - 3) * 0.34 + (PI if dir < 0.0 else 0.0)
				var d := Vector2.from_angle(a)
				_cut(d * (6.0 + u * 30.0), d * (30.0 + u * (70.0 + (i % 3) * 26.0)), 2.6)
			_cut(Vector2(-4 * dir, -30), Vector2(4 * dir, 30), 3.5)
		"cross":
			_cut(Vector2(-58 * dir, -52), Vector2(58 * dir, 40), 8.0)
			_cut(Vector2(-58 * dir, 40), Vector2(58 * dir, -52), 8.0, 0.07)
		"vertical":
			_cut(Vector2(0, -150), Vector2(0, 46), 13.0)
			_cut(Vector2(-90, 24), Vector2(90, 24), 4.0, 0.08)
		"horizontal":
			_cut(Vector2(-100 * dir, 6), Vector2(100 * dir, -2), 9.0)
		"rising":
			_cut(Vector2(-42 * dir, 46), Vector2(34 * dir, -110), 11.0)
		"line":
			_cut(Vector2(-150 * dir, 0), Vector2(150 * dir, -8), 7.0)
			_cut(Vector2(-110 * dir, -16), Vector2(120 * dir, -22), 3.0, 0.05)
		"flurry":
			for i in 7:
				var d := Vector2.from_angle(i * 2.4) * 70.0
				_cut(-d, d, 4.5, i * 0.022)
		"ring":
			draw_arc(Vector2.ZERO, 24.0 + u * 90.0, 0.0, TAU, 40, Color(color, 1.0 - u), 10.0 * (1.0 - u) + 1.0, true)
			_cut(Vector2(-70 * dir, -40), Vector2(70 * dir, 40), 7.0)
		"burst":
			for i in 10:
				var d := Vector2.from_angle(i * TAU / 10.0 + 0.3)
				_cut(d * 8.0, d * (70.0 + 40.0 * (i % 2)), 4.0)
			draw_circle(Vector2.ZERO, 26.0 * (1.0 - u), Color(1, 1, 1, 1.0 - u))
		"dark":  # the weapon changing shape
			draw_circle(Vector2.ZERO, 20.0 + u * 70.0, Color(0.03, 0.02, 0.1, 0.7 * (1.0 - u)))
			draw_arc(Vector2.ZERO, 20.0 + u * 80.0, 0.0, TAU, 48, Color(0.35, 0.55, 1.0, 1.0 - u), 7.0 * (1.0 - u) + 1.0, true)
			for i in 8:
				var d := Vector2.from_angle(i * TAU / 8.0 + u * 2.0)
				_cut(d * 20.0, d * 100.0, 3.5)
		"drain":
			_smoke()
