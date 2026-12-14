class_name InkCanvas
extends Node2D

## A node that draws a list of prepared ink shapes. Shapes are built once by the
## level art (brush strokes, washes, blobs) and drawn every frame without allocation.

var cmds: Array = []


func poly(pts: PackedVector2Array, col: Color) -> void:
	if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
		cmds.append([0, pts, col])


func line(pts: PackedVector2Array, col: Color, w: float) -> void:
	cmds.append([1, pts, col, w])


func disc(c: Vector2, r: float, col: Color) -> void:
	cmds.append([2, c, r, col])


## Polygon with an ink outline (outline drawn under, slightly larger).
func inked(pts: PackedVector2Array, col: Color, ink: Color = Color(0.04, 0.04, 0.04), w: float = 2.4) -> void:
	var closed := pts.duplicate()
	closed.append(pts[0])
	line(closed, ink, w)
	poly(pts, col)


## Tapered brush stroke along a path: width goes w0 -> w1 (with a belly in the middle).
func stroke(path: PackedVector2Array, w0: float, w1: float, col: Color) -> void:
	if path.size() < 2:
		return
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var n := path.size()
	for i in n:
		var u := float(i) / (n - 1)
		var d: Vector2
		if i == 0:
			d = path[1] - path[0]
		elif i == n - 1:
			d = path[n - 1] - path[n - 2]
		else:
			d = path[i + 1] - path[i - 1]
		var nrm := d.normalized().orthogonal()
		var w := lerpf(w0, w1, u) * (1.0 + 0.25 * sin(u * PI)) * 0.5
		left.append(path[i] + nrm * w)
		right.append(path[i] - nrm * w)
	right.reverse()
	poly(left + right, col)


func _draw() -> void:
	for c in cmds:
		match c[0]:
			0:
				draw_colored_polygon(c[1], c[2])
			1:
				draw_polyline(c[1], c[2], c[3], true)
			2:
				draw_circle(c[1], c[2], c[3])
