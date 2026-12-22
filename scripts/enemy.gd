extends Combatant

signal attack_resolved(deflected: bool)
signal defeated
signal telegraph_started

enum Phase { IDLE, TELEGRAPH, STRIKE, RECOVER, BROKEN, DEAD }

const STRIKE_DAMAGE := 16.0
const STRIKE_DAMAGE_TRASH := 10.0
const STRIKE_POSTURE := 26.0
const STRIKE_POSTURE_TRASH := 16.0
const TELEGRAPH_TIME := 0.72
const TELEGRAPH_TIME_TRASH := 0.55
const STRIKE_ACTIVE_START := 0.04
const STRIKE_ACTIVE_END := 0.14
const STRIKE_TIME := 0.28
const RECOVER_TIME := 0.7
const ATTACK_RANGE := 78.0
const CHASE_RANGE := 420.0
const AGGRO_RANGE := 340.0
const FRAME := 128

@export var is_boss: bool = false
@export var display_name: String = "Shade"
## A practice dummy: stands, never attacks (the sandbox).
var passive := false

var phase: Phase = Phase.IDLE
var _phase_timer: float = 0.8
var _flinches := 0
var _flinch_since := -10.0
var _player: Combatant = null
var _strike_resolved: bool = false
var _combo_index: int = 0
var _aggro: bool = false
var _shoved := 0.0         # > 0: a hit is pushing him
var _shove := 0.0
var _squash: Tween

## Art for this enemy, from the active art set (see CharacterView). Gameplay only
## calls play(), cue() and flip_h on it.
var sprite: CharacterView
var _view_role := ""
@onready var strike_hitbox: Area2D = $StrikeHitbox
@onready var strike_shape: CollisionShape2D = $StrikeHitbox/CollisionShape2D


func _ready() -> void:
	super._ready()
	_apply_role_stats()
	health = max_health
	strike_shape.disabled = true
	collision_layer = 4
	collision_mask = 1
	strike_hitbox.monitoring = false
	strike_hitbox.monitorable = true
	strike_hitbox.collision_layer = 16
	strike_hitbox.collision_mask = 2
	died.connect(_on_died)
	posture_broken.connect(_on_posture_broken)
	posture_recovered.connect(_on_posture_recovered)
	_make_view()
	_play_anim("idle")


func _apply_role_stats() -> void:
	if is_boss:
		display_name = "Ashen Blade"
		max_health = 160.0
		max_posture = 120.0
		move_speed = 150.0
		_aggro = false
	else:
		if display_name == "" or display_name == "Shade":
			display_name = "Path Shade"
		max_health = 45.0
		max_posture = 55.0
		move_speed = 170.0
	remember_modulate()
	if is_inside_tree():
		_make_view()


func configure(as_boss: bool, name_override: String = "") -> void:
	is_boss = as_boss
	if name_override != "":
		display_name = name_override
	_apply_role_stats()
	health = max_health
	_emit_vitals()


func _make_view() -> void:
	var role := "boss" if is_boss else "shade"
	if role == _view_role and sprite != null:
		return
	if sprite != null:
		sprite.queue_free()
	_view_role = role
	sprite = ArtLibrary.make_view(role)
	# View origin sits at the feet: the bottom of the body collider.
	var col: CollisionShape2D = $CollisionShape2D
	sprite.position = Vector2(0, col.position.y + (col.shape as RectangleShape2D).size.y * 0.5)
	sprite.z_index = 2
	add_child(sprite)
	_fit_hurtbox()
	_play_anim("idle")


func setup(player: Combatant) -> void:
	_player = player


func _physics_process(delta: float) -> void:
	delta *= time_scale
	if not is_on_floor():
		velocity.y += gravity * delta
	_update_posture_decay(delta)

	if is_dead:
		velocity.x = 0.0
		_slide()
		return

	_phase_timer -= delta

	match phase:
		Phase.IDLE:
			_process_idle(delta)
		Phase.TELEGRAPH:
			_process_telegraph(delta)
		Phase.STRIKE:
			_process_strike(delta)
		Phase.RECOVER:
			_process_recover(delta)
		Phase.BROKEN:
			velocity.x = 0.0
			_play_anim("broken")
			if _phase_timer <= 0.0 and not is_dead:
				recover_posture()
		Phase.DEAD:
			velocity.x = 0.0

	if _shoved > 0.0:  # a hit shoves him, whatever he was doing
		_shoved -= delta
		velocity.x = _shove
		_shove = move_toward(_shove, 0.0, 1400.0 * delta)
	_slide()
	_update_facing_visual()


func _process_idle(_delta: float) -> void:
	sprite.cue(&"recover")
	if not is_instance_valid(_player) or _player.is_dead:
		velocity.x = 0.0
		_play_anim("idle")
		return
	# Don't interrupt player deathblow
	if _player.has_method("is_performing_deathblow") and _player.is_performing_deathblow():
		velocity.x = 0.0
		_play_anim("idle")
		return

	var dist := absf(_player.global_position.x - global_position.x)
	face_toward(_player.global_position.x)
	if passive:
		velocity.x = 0.0
		_play_anim("idle")
		return

	if not _aggro and dist > AGGRO_RANGE:
		velocity.x = 0.0
		_play_anim("idle")
		return
	if dist <= AGGRO_RANGE:
		_aggro = true

	if dist > CHASE_RANGE:
		velocity.x = 0.0
		_play_anim("idle")
		return

	if dist > ATTACK_RANGE:
		velocity.x = facing * move_speed
		_play_anim("walk")
	else:
		velocity.x = 0.0
		_play_anim("idle")
		if _phase_timer <= 0.0:
			_start_telegraph()


func _process_telegraph(_delta: float) -> void:
	velocity.x = 0.0
	_play_anim("telegraph")
	var tele := TELEGRAPH_TIME if is_boss else TELEGRAPH_TIME_TRASH
	var t := 1.0 - clampf(_phase_timer / tele, 0.0, 1.0)
	# The art shows the wind-up (glint, tint...) so the parry can be timed by eye.
	sprite.cue(&"telegraph", t)
	if _phase_timer <= 0.0:
		_start_strike()


func _process_strike(_delta: float) -> void:
	velocity.x = facing * 55.0
	_play_anim("strike")
	sprite.cue(&"strike")

	var elapsed := STRIKE_TIME - _phase_timer
	var active := elapsed >= STRIKE_ACTIVE_START and elapsed <= STRIKE_ACTIVE_END
	strike_shape.disabled = not active
	strike_hitbox.monitoring = active

	if active and not _strike_resolved:
		_try_resolve_strike()

	if _phase_timer <= 0.0:
		strike_shape.disabled = true
		strike_hitbox.monitoring = false
		phase = Phase.RECOVER
		# Alternate recover length so rhythm isn't robotic
		_phase_timer = RECOVER_TIME if _combo_index % 2 == 0 else RECOVER_TIME * 0.75


func _process_recover(_delta: float) -> void:
	velocity.x = 0.0
	sprite.cue(&"recover")
	_play_anim("idle")
	if _phase_timer <= 0.0:
		phase = Phase.IDLE
		_combo_index += 1
		# Vary pause: sometimes presses again sooner
		match _combo_index % 3:
			0:
				_phase_timer = 0.85
			1:
				_phase_timer = 0.45
			_:
				_phase_timer = 1.1


func _start_telegraph() -> void:
	phase = Phase.TELEGRAPH
	_phase_timer = TELEGRAPH_TIME if is_boss else TELEGRAPH_TIME_TRASH
	_strike_resolved = false
	SFX.play("telegraph", randf_range(0.9, 1.05))
	telegraph_started.emit()


func _start_strike() -> void:
	phase = Phase.STRIKE
	_phase_timer = STRIKE_TIME
	_strike_resolved = false
	SFX.play("swing", randf_range(0.8, 0.9))


func _try_resolve_strike() -> void:
	if not is_instance_valid(_player) or _player.is_dead:
		_strike_resolved = true
		return
	var dx := absf(_player.global_position.x - global_position.x)
	var dy := absf(_player.global_position.y - global_position.y)
	if dx <= ATTACK_RANGE + 8.0 and dy <= 55.0:
		_strike_resolved = true
		var dmg := STRIKE_DAMAGE if is_boss else STRIKE_DAMAGE_TRASH
		var post := STRIKE_POSTURE if is_boss else STRIKE_POSTURE_TRASH
		var result: Dictionary = _player.receive_enemy_attack(self, dmg, post)
		if not result.get("dodged", false):
			attack_resolved.emit(bool(result.get("deflected", false)))


## Cuts shove him and his body gives; a committed swing is not interrupted, so
## parrying still matters.
func on_hit(push: Vector2, strength: float = 1.0) -> void:
	if is_dead:
		return
	_shove = push.x * (0.45 if is_boss else 1.0)
	_shoved = 0.14
	if push.y < 0.0 and not is_boss:
		velocity.y = push.y
	if sprite == null:
		return
	if _squash and _squash.is_valid():
		_squash.kill()
	var lean := signf(push.x) * 0.13 * minf(strength, 1.6) * (0.5 if is_boss else 1.0)
	sprite.rotation = lean
	sprite.scale = Vector2(1.0 + 0.07 * strength, 1.0 - 0.08 * strength)
	_squash = sprite.create_tween().set_parallel(true)
	_squash.tween_property(sprite, "rotation", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_squash.tween_property(sprite, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if phase == Phase.IDLE or phase == Phase.RECOVER:
		# Poise: the first few hits in a short while hold him back; after that he
		# fights through them, so mashing can't keep a boss from ever attacking.
		var now := Time.get_ticks_msec() / 1000.0
		if now - _flinch_since > 1.2:
			_flinch_since = now
			_flinches = 0
		_flinches += 1
		if not is_boss or _flinches <= 3:
			_phase_timer = maxf(_phase_timer, 0.3)


## The hurtbox is the whole figure, head to feet (the body collider stays short,
## for walking). Sizes are the drawn figures': shade 85 px tall, the boss 105.
const HURT_SIZE := {"shade": Vector2(26, 84), "boss": Vector2(32, 104)}


func _fit_hurtbox() -> void:
	var col: CollisionShape2D = $CollisionShape2D
	var feet := col.position.y + (col.shape as RectangleShape2D).size.y * 0.5
	var size: Vector2 = HURT_SIZE["boss" if is_boss else "shade"]
	var box := RectangleShape2D.new()
	box.size = size
	var hurt: CollisionShape2D = $Hurtbox/CollisionShape2D
	hurt.shape = box
	hurt.position = Vector2(0, feet - size.y * 0.5)


func _update_facing_visual() -> void:
	sprite.flip_h = facing < 0
	strike_hitbox.position.x = 38.0 * facing


func _play_anim(anim: String) -> void:
	if sprite == null:
		return
	if sprite.animation != StringName(anim) or not sprite.is_playing():
		sprite.play(anim)


func _on_posture_broken() -> void:
	phase = Phase.BROKEN
	_phase_timer = 3.6
	strike_shape.set_deferred("disabled", true)
	strike_hitbox.set_deferred("monitoring", false)
	velocity = Vector2.ZERO
	_play_anim("broken")
	sprite.cue(&"broken")
	if is_instance_valid(_player) and _player.has_method("set_deathblow_target"):
		_player.set_deathblow_target(self)


func _on_posture_recovered() -> void:
	if is_dead:
		return
	phase = Phase.IDLE
	_phase_timer = 0.7
	sprite.cue(&"recover")
	_play_anim("idle")
	if is_instance_valid(_player) and _player.has_method("clear_deathblow_target"):
		_player.clear_deathblow_target()


func _on_died() -> void:
	phase = Phase.DEAD
	strike_shape.set_deferred("disabled", true)
	sprite.cue(&"recover")
	_play_anim("dead")
	if is_instance_valid(_player) and _player.has_method("clear_deathblow_target"):
		_player.clear_deathblow_target()
	defeated.emit()


## Bosses take two deathblows: the first only wounds, the second is lethal.
func is_final_deathblow() -> bool:
	return not is_boss or health <= max_health * 0.5


func receive_deathblow() -> void:
	if is_dead:
		return
	if is_final_deathblow():
		take_damage(999.0, 0.0)
		return
	take_damage(max_health * 0.55, 0.0)
	recover_posture()
	_phase_timer = 1.2


## Spared: kneel, then fade out of the level.
func yield_and_leave() -> void:
	if is_dead:
		return
	is_dead = true
	phase = Phase.DEAD
	strike_shape.disabled = true
	strike_hitbox.monitoring = false
	_play_anim("broken")
	sprite.cue(&"yield")
	if is_instance_valid(_player) and _player.has_method("clear_deathblow_target"):
		_player.clear_deathblow_target()
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(self, "modulate:a", 0.0, 1.2)
	tw.tween_callback(func (): visible = false)


func face_toward(x: float) -> void:
	var dir := signi(int(x - global_position.x))
	if dir != 0:
		facing = dir
