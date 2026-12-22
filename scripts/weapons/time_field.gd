extends Node2D

## The snap's circle: a pale ring with slow clock marks, the inside washed cold.
## It opens out from him, and folds back in when it closes.

var radius := 300.0
var _open := 0.0
var _closing := false
var _clock := 0.0


func close() -> void:
	_closing = true


func _process(delta: float) -> void:
	_clock += delta
	_open = move_toward(_open, 0.0 if _closing else 1.0, delta * (5.0 if _closing else 4.0))
	if _closing and _open <= 0.0:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var e := 1.0 - pow(1.0 - _open, 3.0)
	var r := radius * e
	if r < 2.0:
		return
	draw_circle(Vector2.ZERO, r, Color(0.32, 0.42, 0.78, 0.13 * e))
	draw_circle(Vector2.ZERO, r * 0.6, Color(0.5, 0.6, 0.95, 0.05 * e))
	var pulse := 0.5 + 0.5 * sin(_clock * 2.0)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 96, Color(0.75, 0.85, 1.0, (0.5 + 0.25 * pulse) * e), 3.0, true)
	draw_arc(Vector2.ZERO, r - 10.0, 0.0, TAU, 96, Color(0.75, 0.85, 1.0, 0.18 * e), 1.5, true)
	for i in 12:  # clock marks, turning slowly
		var a := _clock * 0.25 + i * TAU / 12.0
		var d := Vector2.from_angle(a)
		var long := 18.0 if i % 3 == 0 else 9.0
		draw_line(d * (r - 4.0), d * (r - 4.0 - long), Color(0.85, 0.92, 1.0, 0.55 * e), 2.5, true)
	var hand := Vector2.from_angle(-_clock * 0.6 - PI / 2.0)  # one hand creeping round
	draw_line(Vector2.ZERO, hand * r * 0.35, Color(0.85, 0.92, 1.0, 0.25 * e), 3.0, true)
