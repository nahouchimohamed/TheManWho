extends Node2D

## The line a drawing cut leaves in the air: bright, thin, gone in a breath.
## Top level: `from` and `to` are world positions.

var from := Vector2.ZERO
var to := Vector2.ZERO
var color := Color.WHITE
var life := 0.42
var _t := 0.0


func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var k := _t / life
	var a := 1.0 - k
	var dir := (to - from).normalized()
	# It draws itself out from the start in the first instant, then thins and fades.
	var head := from.lerp(to, minf(1.0, _t / 0.05))
	var tail := from.lerp(to, smoothstep(0.3, 1.0, k))
	draw_line(tail, head, Color(color, 0.25 * a), 18.0 * (1.0 - k * 0.6), true)
	draw_line(tail, head, Color(color, 0.8 * a), 5.0 * (1.0 - k * 0.5), true)
	draw_line(tail, head, Color(1, 1, 1, a), 1.6, true)
	for i in 5:  # a few sparks shed along it
		var u := fposmod(i * 0.23 + 0.1, 1.0)
		var at := tail.lerp(head, u) + dir.orthogonal() * sin(i * 3.1) * 10.0 * k
		draw_circle(at, 2.0 * a, Color(1, 1, 1, a))
