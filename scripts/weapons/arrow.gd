extends Node2D

## One arrow in flight. It sticks in walls and is spent on the first enemy.

const GRAVITY := 260.0

var velocity := Vector2.ZERO
var damage := 10.0
var posture := 10.0
var shooter: Node2D
var _life := 1.6
var _stuck := false


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return
	if _stuck:
		modulate.a = minf(1.0, _life * 2.0)
		return
	velocity.y += GRAVITY * delta
	var to := global_position + velocity * delta
	var q := PhysicsRayQueryParameters2D.create(global_position, to, 1 | 4)
	q.collide_with_areas = true
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	if hit:
		var body: Object = hit["collider"]
		var foe: Object = body if body is Combatant else (body.get_parent() if body is Area2D else null)
		if foe is Combatant and not foe.is_dead:
			if is_instance_valid(shooter):
				shooter.arrow_hit(foe, self, hit["position"])
			queue_free()
			return
		if not body is Area2D:
			global_position = hit["position"]
			_stuck = true
			_life = 0.8
			return
	global_position = to
	rotation = velocity.angle()


func _draw() -> void:
	draw_line(Vector2(-34, 0), Vector2(2, 0), Color(0.06, 0.04, 0.05), 4.0, true)
	draw_line(Vector2(-33, 0), Vector2(1, 0), Color(0.55, 0.42, 0.26), 2.0, true)
	draw_colored_polygon(PackedVector2Array([Vector2(12, 0), Vector2(0, -4.5), Vector2(0, 4.5)]), Color(0.9, 0.94, 1.0))
	for s in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([Vector2(-34, 0), Vector2(-40, 6 * s), Vector2(-28, 4 * s), Vector2(-24, 0)]), Color(0.78, 0.18, 0.16))
	if not _stuck:
		draw_line(Vector2(-90, 0), Vector2(-36, 0), Color(0.8, 0.9, 1.0, 0.3), 2.0, true)
