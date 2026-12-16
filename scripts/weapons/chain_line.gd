extends Node2D

## The grappling chain in world space: links from his hand to a hook. Top level, so set
## `from` and `to` in world coordinates and call queue_redraw().

const DARK := Color(0.05, 0.03, 0.08)
const STEEL := Color(0.66, 0.7, 0.82)
const GLINT := Color(0.86, 0.92, 1.0)

var from := Vector2.ZERO
var to := Vector2.ZERO
var slack := 0.0   # 1 = still uncoiling: the chain waves


func _draw() -> void:
	var span := to - from
	var length := span.length()
	if length < 2.0:
		return
	var dir := span / length
	var side := dir.orthogonal()
	var links := maxi(2, int(length / 7.0))
	for i in links:
		var u := float(i) / links
		var at := from.lerp(to, u) + side * sin(u * PI * 3.0) * 7.0 * slack * (1.0 - u)
		if i % 2 == 0:  # links face-on and edge-on by turns
			draw_arc(at, 3.6, 0.0, TAU, 8, DARK, 3.0, true)
			draw_arc(at, 3.6, 0.0, TAU, 8, STEEL, 1.3, true)
		else:
			draw_line(at - dir * 4.5, at + dir * 4.5, DARK, 3.6, true)
			draw_line(at - dir * 4.0, at + dir * 4.0, STEEL.darkened(0.15), 1.6, true)
	# The hook: a shank and two curved barbs.
	var sgn := 1.0 if dir.x >= 0.0 else -1.0
	var pts := PackedVector2Array()
	for q in [Vector2(-6, 0), Vector2(10, 0)]:
		pts.append(to + dir * q.x)
	draw_line(pts[0], pts[1], DARK, 5.0, true)
	draw_line(pts[0], pts[1], STEEL, 2.4, true)
	for s in [-1.0, 1.0]:
		var barb := PackedVector2Array()
		for k in 6:
			var a := float(k) / 5.0
			barb.append(to + dir * (10.0 - a * 12.0) + side * s * sgn * sin(a * PI * 0.8) * 9.0)
		draw_polyline(barb, DARK, 4.2, true)
		draw_polyline(barb, STEEL, 1.8, true)
	draw_circle(to + dir * 10.0, 1.6, GLINT)
