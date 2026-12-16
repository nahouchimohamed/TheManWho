extends Node2D

## One arrow in flight. It sticks in walls and is spent on the first enemy.

const GRAVITY := 260.0

var velocity := Vector2.ZERO
var damage := 10.0
var posture := 10.0
var shooter: Node2D
var no_power := false  ## an ultimate's arrow: fills no bar
var pierce := false  ## a heavy shot: flies flat and passes through every enemy in its way
var _life := 1.6
var _stuck := false
var _passed: Array = []
var _cut: Array = []
var _trail: Array = []  # recent positions, for the glowing tail


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	if _stuck:
		modulate.a = minf(1.0, _life * 2.0)
		return
	if not pierce:
		velocity.y += GRAVITY * delta
	_trail.push_front(global_position)
	if _trail.size() > (10 if pierce else 6):
		_trail.pop_back()
	queue_redraw()
	var to := global_position + velocity * delta
	var from := global_position
	for _i in 6:  # a piercing arrow keeps going past each foe it has cut
		var q := PhysicsRayQueryParameters2D.create(from, to, 1 | 4)
		q.collide_with_areas = true
		q.exclude = _passed
		var hit := get_world_2d().direct_space_state.intersect_ray(q)
		if not hit:
			break
		var body: Object = hit["collider"]
		var foe: Object = body if body is Combatant else (body.get_parent() if body is Area2D else null)
		if foe is Combatant:
			_passed.append(hit["rid"])
			if foe.is_dead or foe in _cut:
				continue
			_cut.append(foe)
			if is_instance_valid(shooter):
				shooter.arrow_hit(foe, self, hit["position"])
			if not pierce:
				queue_free()
				return
			continue
		if body is Area2D:
			_passed.append(hit["rid"])
			continue
		global_position = hit["position"]
		_stuck = true
		_life = 0.8
		return
	global_position = to
	rotation = velocity.angle()


func _draw() -> void:
	# The glowing tail, drawn in the arrow's own frame.
	if not _stuck and _trail.size() > 1:
		var pts := PackedVector2Array()
		for at in _trail:
			pts.append(to_local(at) + Vector2(-30, 0).rotated(0.0))
		var tail := Color(0.55, 1.0, 0.7) if pierce else Color(0.8, 0.92, 1.0)
		draw_polyline(pts, Color(tail, 0.18), 9.0 if pierce else 5.0, true)
		draw_polyline(pts, Color(tail, 0.5), 2.5, true)
	if pierce:
		draw_circle(Vector2(6, 0), 9.0, Color(0.55, 1.0, 0.7, 0.35))
	draw_line(Vector2(-36, 0), Vector2(2, 0), Color(0.04, 0.03, 0.04), 4.5, true)
	draw_line(Vector2(-35, 0), Vector2(1, 0), Color(0.62, 0.5, 0.32), 2.0, true)
	draw_colored_polygon(PackedVector2Array([Vector2(14, 0), Vector2(2, -5), Vector2(-1, 0), Vector2(2, 5)]), Color(0.05, 0.04, 0.05))
	draw_colored_polygon(PackedVector2Array([Vector2(12, 0), Vector2(3, -3.2), Vector2(1, 0), Vector2(3, 3.2)]), Color(0.9, 0.95, 1.0))
	for s in [-1.0, 1.0]:  # white feathers with black bars
		draw_colored_polygon(PackedVector2Array([Vector2(-36, 0), Vector2(-40, 6.5 * s), Vector2(-26, 5 * s), Vector2(-22, 0)]), Color(0.93, 0.9, 0.86))
		draw_line(Vector2(-33, 1.5 * s), Vector2(-35, 5.5 * s), Color(0.08, 0.06, 0.06), 1.5, true)
		draw_line(Vector2(-27, 1.5 * s), Vector2(-28, 4.5 * s), Color(0.08, 0.06, 0.06), 1.5, true)
