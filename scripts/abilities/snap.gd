extends Ability

## The snap (Z): he snaps his fingers and a circle opens around him. Inside it,
## time crawls for everyone but him. It follows him and stays until he snaps again
## or the power bar runs dry. Look: clip "snap" (design/hero/puppet.gd) and
## scripts/weapons/time_field.gd. Delete this file to remove the power.

const TimeField := preload("res://scripts/weapons/time_field.gd")

const START_COST := 20.0   # the bar needs at least this much to open the circle
const DRAIN := 9.0         # power per second while it is open
const RADIUS := 300.0
const SLOW := 0.18         # how fast time runs inside for everyone else
const SNAP_TIME := 0.36
const OPEN_AT := 0.22      # the moment the fingers click

var _t := 0.0
var _field: Node2D = null
var _slowed: Array = []
var _closed_on := -1
var _tick_in := 0.0
var _tock := false
const TICK_EVERY := 0.5


func _init() -> void:
	floats = true
	id = "snap"
	action = "snap"


func is_open() -> bool:
	return is_instance_valid(_field)


func try_start(p: Node) -> bool:
	if is_open() or _closed_on == Engine.get_physics_frames():
		return false  # the second snap is handled in tick(), whatever he is doing
	if p.power < START_COST:
		SFX.play("ui_move", 0.6)
		return false
	_t = 0.0
	p.velocity.x = 0.0
	p.sprite.play("snap", true)
	return true


func process(p: Node, delta: float) -> bool:
	var before := _t
	_t += delta
	p.velocity.x = move_toward(p.velocity.x, 0.0, 3000.0 * delta)
	if before < OPEN_AT and _t >= OPEN_AT:
		_open(p)
	return _t < SNAP_TIME


func tick(p: Node, delta: float) -> void:
	if not is_open():
		return
	if p.is_dead or p.power <= 0.0 or Input.is_action_just_pressed(action):  # a second snap lets time run again
		if Input.is_action_just_pressed(action):
			SFX.play("parry", 0.7)
		close(p)
		return
	p.spend_power(DRAIN * delta)
	_tick_in -= delta
	if _tick_in <= 0.0:  # the clock, over the music
		_tick_in = TICK_EVERY
		_tock = not _tock
		SFX.play("tock" if _tock else "tick")
	_field.global_position = p.global_position + Vector2(0, -40)
	var inside := []
	for f in p.get_tree().get_nodes_in_group("combatants"):
		if f == p or f.is_dead:
			continue
		if f.global_position.distance_to(_field.global_position) <= RADIUS:
			inside.append(f)
			f.set_time_scale(SLOW)
	for f in _slowed:
		if is_instance_valid(f) and not f in inside:
			f.set_time_scale(1.0)
	_slowed = inside


func close(_p: Node) -> void:
	for f in _slowed:
		if is_instance_valid(f):
			f.set_time_scale(1.0)
	_slowed.clear()
	_closed_on = Engine.get_physics_frames()
	if is_open():
		Music.duck(false)
		_field.close()
	_field = null


func _open(p: Node) -> void:
	_field = TimeField.new()
	_field.radius = RADIUS
	_field.top_level = true
	_field.z_index = -1
	p.get_parent().add_child(_field)
	_field.global_position = p.global_position + Vector2(0, -40)
	_tick_in = 0.0
	Music.duck(true)
	SFX.play("parry", 0.5)
	SFX.play("transform", 1.8)
	p.hit_landed.emit(_field.global_position, Vector2.ZERO, 0.03, 1.2)
