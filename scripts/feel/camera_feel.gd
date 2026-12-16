class_name CameraFeel
extends Node

## Camera follow, look-ahead, shake, zoom punches and the hit freeze, shared by the
## levels. All of it runs on real time, so it feels the same at any frame rate and
## keeps moving while the game is frozen on a hit.

const HITSTOP_SCALE := 0.05
const LOOK_AHEAD := 80.0
const FOLLOW := 9.0        # how fast the camera closes on him, per second
const SHAKE_DECAY := 14.0

var camera: Camera2D
var target: Node2D
var offset := Vector2(0, -120)
var base_zoom := Vector2(1.1, 1.1)
var follow := true

var _stop_left := 0.0
var _shake := 0.0
var _kick := Vector2.ZERO
var _look := 0.0
var _fall_look := 0.0
var _last_usec := 0
var _punch := 1.0        # current zoom kick, eased on real time
var _punch_goal := 1.0
var _punch_in := 0.06
var _punch_back := 0.25
var _punched := false


func setup(cam: Camera2D, who: Node2D, cam_offset: Vector2, zoom: Vector2) -> void:
	camera = cam
	target = who
	offset = cam_offset
	base_zoom = zoom
	camera.position_smoothing_enabled = false
	camera.zoom = zoom
	camera.global_position = who.global_position + cam_offset


func snap() -> void:
	_look = 0.0
	_fall_look = 0.0
	camera.global_position = target.global_position + offset


func hitstop(duration: float) -> void:
	_stop_left = maxf(_stop_left, duration)
	TimeCtl.hold(&"hitstop", HITSTOP_SCALE)


## `dir` pushes the view the way the blow went.
func shake(amount: float, dir := Vector2.ZERO) -> void:
	_shake = maxf(_shake, amount)
	if dir != Vector2.ZERO:
		_kick = dir.normalized() * amount * 4.0


func punch(factor: float, into := 0.06, back := 0.25) -> void:
	_punch_goal = factor
	_punch_in = into
	_punch_back = back
	_punched = true


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var real := clampf((now - _last_usec) / 1000000.0, 0.0, 0.05) if _last_usec > 0 else 0.0
	_last_usec = now
	if _stop_left > 0.0:
		_stop_left -= real
		if _stop_left <= 0.0:
			TimeCtl.release(&"hitstop")
	if camera == null or not is_instance_valid(target):
		return
	if _punched:  # leaves the zoom to cutaways (Cine) otherwise
		var rising := _punch_goal > 1.0
		_punch = move_toward(_punch, _punch_goal, real * maxf(absf(_punch_goal - 1.0), 0.04) / (_punch_in if rising else _punch_back))
		camera.zoom = base_zoom * _punch
		if is_equal_approx(_punch, _punch_goal):
			if rising:
				_punch_goal = 1.0
			else:
				_punched = false
	if follow and not target.get("is_dead"):
		var vel: Vector2 = target.get("velocity")
		var facing := float(target.get("facing"))
		# Look ahead only as far as he is actually moving, so turning on the spot does not swing the view.
		var want := facing * LOOK_AHEAD * clampf(absf(vel.x) / 200.0, 0.35, 1.0)
		_look = lerpf(_look, want, 1.0 - exp(-real * 3.0))
		_fall_look = lerpf(_fall_look, 70.0 if vel.y > 450.0 else 0.0, 1.0 - exp(-real * 4.0))
		var goal: Vector2 = target.global_position + offset + Vector2(_look, _fall_look)
		var kx := 1.0 - exp(-real * FOLLOW)
		var on_floor: bool = target.call("is_on_floor")
		var ky := 1.0 - exp(-real * (FOLLOW if on_floor or vel.y > 300.0 else 3.5))
		camera.global_position = Vector2(lerpf(camera.global_position.x, goal.x, kx), lerpf(camera.global_position.y, goal.y, ky))
	_shake = maxf(0.0, _shake - real * SHAKE_DECAY)
	_kick = _kick.lerp(Vector2.ZERO, 1.0 - exp(-real * 18.0))
	var t := now * 0.000001
	camera.offset = _kick + Vector2(sin(t * 47.0) + sin(t * 71.0) * 0.5, cos(t * 53.0) * 0.7) * _shake * 1.8


func _exit_tree() -> void:
	TimeCtl.release(&"hitstop")
