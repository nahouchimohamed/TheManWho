class_name Flyer
extends Creature

## Hovers near its roost, closes in on the player, telegraphs (wings up, eye glint),
## then dives at where the player was. After a dive it glides low for a moment:
## the opening to strike it. A parried dive breaks its posture: it drops, stunned,
## ready for a deathblow.

enum Mode { ROOST, STALK, TELEGRAPH, DIVE, GLIDE }

const NOTICE_RANGE := 380.0
const LOSE_RANGE := 640.0
const STALK_SPEED := 120.0
const TELEGRAPH_TIME := 0.45
const DIVE_SPEED := 560.0
const DIVE_TIME := 0.55
const GLIDE_TIME := 0.75
const COOLDOWN := 1.1
const REEL_HEIGHT := 52.0   # stunned, it hangs where his blade is

var home := Vector2.ZERO
var mode: Mode = Mode.ROOST
var _t := 0.0
var _cooldown := 0.8
var _dive_dir := Vector2.ZERO
var _bob := 0.0


func _init() -> void:
	_init_creature("flyer", 22.0, 30.0)
	display_name = "Flyer"
	contact_damage = 7.0
	contact_posture = 10.0
	body_size = Vector2(30, 24)
	body_center = Vector2.ZERO


func _ready() -> void:
	super._ready()
	home = global_position
	_bob = randf() * TAU


func _uses_gravity() -> bool:
	return is_dead


## Stunned: it sinks to sword height above whatever is under it and wobbles there.
func _reel(delta: float) -> void:
	_bob += delta * 9.0
	var ray := PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0, 400), 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	var rest_y: float = hit["position"].y - REEL_HEIGHT if hit else global_position.y
	velocity.y = clampf((rest_y - global_position.y) * 8.0, -260.0, 260.0) + sin(_bob) * 10.0


func _attack_power() -> float:
	return 1.6 if mode == Mode.DIVE else 1.0


func _behave(delta: float) -> void:
	_t += delta
	_bob += delta * 5.0
	_cooldown = maxf(0.0, _cooldown - delta)
	var p := _player
	var has_player := is_instance_valid(p) and not p.is_dead
	var to_player := (p.global_position + Vector2(0, -30) - global_position) if has_player else Vector2.ZERO
	match mode:
		Mode.ROOST:
			_steer(home + Vector2(sin(_bob * 0.4) * 30.0, sin(_bob) * 8.0), 90.0, delta)
			_play("idle")
			if has_player and to_player.length() < NOTICE_RANGE:
				mode = Mode.STALK
		Mode.STALK:
			if not has_player or to_player.length() > LOSE_RANGE:
				mode = Mode.ROOST
			else:
				var side := -signf(to_player.x) if to_player.x != 0.0 else 1.0
				var spot := p.global_position + Vector2(side * 150.0, -120.0 + sin(_bob) * 10.0)
				_steer(spot, STALK_SPEED, delta)
				facing = 1 if to_player.x > 0.0 else -1
				_play("idle")
				if _cooldown <= 0.0 and to_player.length() < 260.0:
					mode = Mode.TELEGRAPH
					_t = 0.0
					velocity = Vector2.ZERO
					SFX.play("telegraph", randf_range(1.15, 1.3))
					_play("telegraph", true)
		Mode.TELEGRAPH:
			# Rear back and up, away from the player, while the eye flares.
			velocity = velocity.move_toward(Vector2(-facing * 40.0, -50.0), 400.0 * delta)
			sprite.cue(&"telegraph", clampf(_t / TELEGRAPH_TIME, 0.0, 1.0))
			if _t >= TELEGRAPH_TIME:
				mode = Mode.DIVE
				_t = 0.0
				var target := (p.global_position + Vector2(0, -26)) if has_player else global_position + Vector2(facing * 100.0, 80.0)
				_dive_dir = (target - global_position).normalized()
				SFX.play("swing", randf_range(1.2, 1.35))
				_play("strike", true)
		Mode.DIVE:
			velocity = _dive_dir * DIVE_SPEED
			facing = 1 if _dive_dir.x > 0.0 else -1
			if _t >= DIVE_TIME or is_on_floor() or is_on_wall():
				_start_glide()
		Mode.GLIDE:
			velocity = velocity.move_toward(Vector2(facing * 40.0, -10.0), 500.0 * delta)
			_play("idle")
			if _t >= GLIDE_TIME:
				mode = Mode.STALK
				_cooldown = COOLDOWN
	move_and_slide()


func _start_glide() -> void:
	mode = Mode.GLIDE
	_t = 0.0
	velocity = Vector2(_dive_dir.x * 120.0, -60.0)


func _steer(to: Vector2, speed: float, delta: float) -> void:
	var want := (to - global_position).limit_length(speed)
	if (to - global_position).length() < 6.0:
		want = Vector2.ZERO
	velocity = velocity.move_toward(want, 420.0 * delta)


func _on_deflected() -> void:
	mode = Mode.GLIDE
	_t = 0.0


func _on_hit_player() -> void:
	if mode == Mode.DIVE:
		_start_glide()


func _on_posture_recovered() -> void:
	super._on_posture_recovered()
	mode = Mode.STALK
	_cooldown = COOLDOWN
	velocity = Vector2(0, -160)
