extends Node2D

## Something the chain can catch: a small iron ring that glows when he is in reach.
## Put one anywhere (a level lists them under "grapples": [[x, y], ...]).

const REACH := 340.0  # same as the chain (scripts/abilities/chain.gd)

var _t := 0.0
var _lit := 0.0


func _ready() -> void:
	add_to_group("grapple")
	z_index = 3


func _process(delta: float) -> void:
	_t += delta
	var p := get_tree().get_first_node_in_group("player") as Node2D
	var near := p != null and p.global_position.distance_to(global_position) < REACH
	_lit = move_toward(_lit, 1.0 if near else 0.0, delta * 4.0)
	queue_redraw()


func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(_t * 3.0)
	draw_circle(Vector2.ZERO, 22.0, Color(0.55, 0.75, 1.0, (0.08 + 0.1 * pulse) * (0.4 + _lit)))
	# The bracket it hangs from.
	draw_line(Vector2(0, -26), Vector2(0, -13), Color(0.04, 0.03, 0.07), 5.0)
	draw_line(Vector2(0, -26), Vector2(0, -13), Color(0.36, 0.36, 0.44), 2.0)
	draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 24, Color(0.04, 0.03, 0.07), 6.0, true)
	draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 24, Color(0.5, 0.52, 0.6).lerp(Color(0.75, 0.9, 1.0), _lit), 3.0, true)
	draw_arc(Vector2.ZERO, 12.0, -2.4, -1.2, 8, Color(1, 1, 1, 0.5 + 0.4 * _lit), 1.5, true)
