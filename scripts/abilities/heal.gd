extends Ability

## Hold to kneel and close a wound with half the bar. A hit breaks it, and the power
## is only spent when it completes.

const COST := 50.0
const TIME := 0.9
const HEALTH := 34.0

var _done := 0.0
var _motes: CPUParticles2D


func _init() -> void:
	id = "heal"
	action = "heal"
	hold = true


func try_start(p: Node) -> bool:
	if not p.is_on_floor() or p.scythe_left > 0.0 or p.power < COST or p.health >= p.max_health:
		return false
	_done = 0.0
	p.velocity = Vector2.ZERO
	p.sprite.play("heal" if p.sprite.has_anim("heal") else "idle", true)
	SFX.play("drain", 1.5)
	_motes = CPUParticles2D.new()
	_motes.amount = 26
	_motes.lifetime = 0.7
	_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_motes.emission_sphere_radius = 34.0
	_motes.gravity = Vector2(0, -90)
	_motes.radial_accel_min = -80.0
	_motes.radial_accel_max = -50.0
	_motes.scale_amount_min = 1.5
	_motes.scale_amount_max = 3.5
	_motes.color = Color(0.65, 0.82, 1.0, 0.8)
	_motes.position = Vector2(0, -34)
	_motes.z_index = 3
	p.add_child(_motes)
	return true


func process(p: Node, delta: float) -> bool:
	p.velocity.x = move_toward(p.velocity.x, 0.0, 3000.0 * delta)
	if not Input.is_action_pressed(action):
		stop(p)
		return false
	_done += delta
	if _done < TIME:
		return true
	p.spend_power(COST)
	p.heal(HEALTH)
	SlashFx.spawn(p, "swap", p.global_position + Vector2(0, -40), p.facing)
	SFX.play("parry", 0.7)
	stop(p)
	return false


func stop(_p: Node) -> void:
	if is_instance_valid(_motes):
		_motes.queue_free()
	_motes = null
