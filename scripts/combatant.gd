extends CharacterBody2D
class_name Combatant

signal died
signal posture_broken
signal posture_recovered
signal health_changed(current: float, maximum: float)
signal posture_changed(current: float, maximum: float)

@export var max_health: float = 100.0
@export var max_posture: float = 100.0
@export var posture_decay_rate: float = 12.0
@export var posture_decay_delay: float = 1.2
@export var move_speed: float = 220.0
@export var jump_velocity: float = -420.0
@export var facing: int = 1

var health: float
var posture: float
var is_dead: bool = false
var is_posture_broken: bool = false
var _posture_decay_timer: float = 0.0
var _base_modulate: Color = Color.WHITE
var _flash_tween: Tween
var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")


func _ready() -> void:
	add_to_group("combatants")
	health = max_health
	posture = 0.0
	_base_modulate = modulate
	_emit_vitals()


## Slowed time: 1 is normal. Set by the snap's circle (scripts/abilities/snap.gd).
var time_scale := 1.0


func set_time_scale(v: float) -> void:
	if is_equal_approx(v, time_scale):
		return
	time_scale = v
	var view = get("sprite")
	if view is CharacterView:
		view.speed_scale = v


## move_and_slide, but only as far as slowed time allows.
func _slide() -> void:
	if time_scale >= 0.999:
		move_and_slide()
		return
	var keep := velocity
	velocity *= time_scale
	move_and_slide()
	velocity = velocity / time_scale if time_scale > 0.001 else keep


func _physics_process(delta: float) -> void:
	delta *= time_scale
	if is_dead:
		return
	if not is_on_floor():
		velocity.y += gravity * delta
	_update_posture_decay(delta)


func remember_modulate() -> void:
	_base_modulate = modulate


func _play_hit_flash() -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	modulate = Color(1.55, 1.45, 1.35, 1.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(self, "modulate", _base_modulate, 0.12)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _update_posture_decay(delta: float) -> void:
	if is_posture_broken or posture <= 0.0:
		return
	_posture_decay_timer -= delta
	if _posture_decay_timer <= 0.0:
		posture = maxf(0.0, posture - posture_decay_rate * delta)
		posture_changed.emit(posture, max_posture)


## The body's answer to a normal hit: thrown along `push` (pixels per second).
## `strength` 1.0 is an ordinary cut. Subclasses override.
func on_hit(_push: Vector2, _strength: float = 1.0) -> void:
	pass


func face_toward(x: float) -> void:
	var dir := signi(int(x - global_position.x))
	if dir != 0:
		facing = dir


func take_damage(amount: float, posture_amount: float = 0.0) -> void:
	if is_dead:
		return
	health = maxf(0.0, health - amount)
	_play_hit_flash()
	health_changed.emit(health, max_health)
	if posture_amount > 0.0:
		add_posture(posture_amount)
	if health <= 0.0:
		_die()


## Life drain: takes health with no flinch or posture, never below `leave`. Returns what was taken.
func drain(amount: float, leave: float = 0.0) -> float:
	if is_dead:
		return 0.0
	var got := clampf(amount, 0.0, maxf(0.0, health - leave))
	health -= got
	health_changed.emit(health, max_health)
	if health <= 0.0:
		_die()
	return got


func add_posture(amount: float) -> void:
	if is_dead or is_posture_broken:
		return
	posture = minf(max_posture, posture + amount)
	_posture_decay_timer = posture_decay_delay
	posture_changed.emit(posture, max_posture)
	if posture >= max_posture:
		_break_posture()


func _break_posture() -> void:
	is_posture_broken = true
	posture = max_posture
	posture_changed.emit(posture, max_posture)
	posture_broken.emit()


func recover_posture() -> void:
	is_posture_broken = false
	posture = 0.0
	_posture_decay_timer = posture_decay_delay
	posture_changed.emit(posture, max_posture)
	posture_recovered.emit()


func _die() -> void:
	is_dead = true
	died.emit()


func _emit_vitals() -> void:
	health_changed.emit(health, max_health)
	posture_changed.emit(posture, max_posture)
