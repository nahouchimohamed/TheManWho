class_name Crawler
extends Creature

## Patrols a stretch of ground, turning at its ends. Harmless until touched.

const SPEED := 53.0  # matches the walk sheet so the feet stay planted

var patrol := Vector2(-INF, INF)


func _init() -> void:
	_init_creature("crawler", 28.0, 30.0)
	display_name = "Crawler"
	contact_damage = 9.0
	contact_posture = 12.0
	body_size = Vector2(46, 22)
	body_center = Vector2(0, -11)


func _behave(delta: float) -> void:
	if global_position.x <= patrol.x:
		facing = 1
	elif global_position.x >= patrol.y:
		facing = -1
	velocity.x = move_toward(velocity.x, facing * SPEED, 600.0 * delta)
	if not is_on_floor():
		velocity.y += gravity * delta
	move_and_slide()
	if is_on_wall():
		facing = -facing
	_play("walk")
