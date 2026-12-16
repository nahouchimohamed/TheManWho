extends Node2D

## The sickle in flight: out along its chain, a beat at full stretch, and back.
## A child of whoever throws it, so the chain stays in his hand while he moves.

var from := Vector2.ZERO    # his hand, local
var to := Vector2.ZERO      # full stretch, local
var delay := 0.1
var out := 0.08
var hold := 0.14
var back := 0.1
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	if _t > delay + out + hold + back:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := _t - delay
	if t < 0.0:
		return
	var u := 1.0
	if t < out:
		u = 1.0 - pow(1.0 - t / out, 3.0)
	elif t > out + hold:
		u = 1.0 - (t - out - hold) / back
	var head := from.lerp(to, u)
	var dir := (to - from).normalized()
	var side := dir.orthogonal()
	var links := maxi(2, int(from.distance_to(head) / 7.0))
	for i in links:
		var at := from.lerp(head, float(i) / links) + side * sin(float(i) / links * PI) * 5.0 * (1.0 - u)
		if i % 2 == 0:  # links seen face-on and edge-on by turns
			draw_arc(at, 3.6, 0.0, TAU, 8, Color(0.05, 0.03, 0.08), 3.0, true)
			draw_arc(at, 3.6, 0.0, TAU, 8, Color(0.66, 0.68, 0.8), 1.3, true)
		else:
			draw_line(at - dir * 4.5, at + dir * 4.5, Color(0.05, 0.03, 0.08), 3.6, true)
			draw_line(at - dir * 4.0, at + dir * 4.0, Color(0.55, 0.57, 0.7), 1.6, true)
	var blade := PackedVector2Array()
	for p in [Vector2(-4, -3), Vector2(8, 2), Vector2(18, 0), Vector2(22, -13), Vector2(13, -7), Vector2(3, -6)]:
		blade.append(head + dir * p.x - side * p.y * (1.0 if dir.x >= 0.0 else -1.0))
	draw_colored_polygon(blade, Color(0.72, 0.74, 0.9))
	blade.append(blade[0])
	draw_polyline(blade, Color(0.06, 0.03, 0.1), 2.0, true)
	draw_circle(head + dir * 12.0, 9.0, Color(0.7, 0.45, 1.0, 0.28 * u))
