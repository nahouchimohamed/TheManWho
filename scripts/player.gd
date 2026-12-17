extends Combatant

signal perfect_deflect
signal deathblow_ready_changed(ready: bool)
signal requested_deathblow
signal deathblow_hit
signal power_changed(value: float)

const DEFLECT_WINDOW := 0.28
const DEFLECT_POSTURE_TO_ENEMY := 38.0
const HURT_LOCK := 0.28
const INPUT_BUFFER := 0.2
const COUNTER_WINDOW := 0.45   # after a parry, a strike becomes the counter
const DASH_STRIKE_WINDOW := 0.12
const CHARGE_TIME := 0.32      # (kept for older checks) see HOLD_AFTER and HEAVY_READY
const HOLD_AFTER := 0.2        # strike held this long: he drops into the weapon's heavy stance
const HOLD_MOST := 2.5      # held this long, the heavy goes off by itself
const HEAVY_READY := 0.42      # in the stance this long: letting go looses the heavy attack
const DASH_BUFFER := 0.15
const PARRY_REPEAT := 0.5      # parrying again this soon after a miss gets a shorter window
const PARRY_SHRINK := [1.0, 0.55, 0.28]
const KNOCK_TIME := 0.12       # a hit carries him before his feet grip again
const MERCY_TIME := 0.6        # nothing more lands just after a hit
const RUN_BRAKE := 1300.0      # letting go slides into the stopping animation
const REACH := Vector2(130, 90)  # how near a broken enemy must be for a deathblow
const SWAP_FLOW_EVERY := 0.6
const ARROW_REGEN := 2.5       # seconds per arrow, up to two
const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.12
const ACCEL := 2100.0
const FRICTION := 2400.0
const AIR_ACCEL := 1350.0
const LAND_DUST_TIME := 0.14
const AIR_JUMP_SCALE := 0.9
const DASH_SPEED := 620.0
const DASH_TIME := 0.18
const DASH_COOLDOWN := 0.45
const GHOST_EVERY := 0.022
## Ledge grab, in pixels from the feet: the highest and lowest ledge top his hands reach.
const GRAB_TOP := 100.0
const GRAB_BOTTOM := 46.0
const HANG_DROP := 92.0      # origin below the ledge top while hanging
const SOLE := 6.0            # his origin rests this far below the ground (see the collider)
const CLIMB_TIME := 0.3
const REGRAB_DELAY := 0.3
const POWER_MAX := 100.0
const POWER_HIT := 12.0
const POWER_PARRY := 18.0
const POWER_DEATHBLOW := 30.0
const SCYTHE_TIME := 12.0
const TRANSFORM_TIME := 1.2
## Seconds standing with the blade out before he puts the katana away.
const SHEATHE_AFTER := 1.4

signal hit_landed(at: Vector2, dir: Vector2, stop: float, shake: float)
signal weapon_changed(id: String)
signal arrows_changed(left: int, most: int)

const Arrow := preload("res://scripts/weapons/arrow.gd")
const ChainFx := preload("res://scripts/weapons/chain_fx.gd")
const Streak := preload("res://scripts/weapons/streak.gd")
const WeaponWheel := preload("res://scripts/ui/weapon_wheel.gd")

enum State { IDLE, ATTACK, DEFLECT, HURT, DEATHBLOW, DEAD, DASH, HANG, CLIMB, ABILITY, AIM, HOLD }
enum Buffered { NONE, ATTACK, DEFLECT, DEATHBLOW }

var state: State = State.IDLE
var _state_timer: float = 0.0
var _attack_hit_done: bool = false
var _deathblow_target: Combatant = null
var can_deathblow: bool = false
var _hang_spent := false
var no_power := false  ## set by an ultimate: its hits do not fill the bar
var _buffer: Buffered = Buffered.NONE
var _buffer_timer: float = 0.0
var _deathblow_start: Vector2 = Vector2.ZERO
var _deathblow_end: Vector2 = Vector2.ZERO
var _parry_success_flash: float = 0.0
var _coyote: float = 0.0
var _jump_buffer: float = 0.0
var _was_on_floor: bool = true
var _land_squash: float = 0.0
var _air_jumps := 1
var _air_dash := true
var _dash_cd := 0.0
var _ghost_left := 0.0
var _regrab := 0.0
var _ledge := Vector2.ZERO   # the ledge's top corner while hanging or climbing
var _climb_from := Vector2.ZERO

var power := 0.0
var scythe_left := 0.0
var finisher: Dictionary = {}     # the deathblow being performed (see Finishers)
var _last_finisher := {}
var _combo := 0
var _combo_left := 0.0
var _move: Dictionary = {}        # current attack (data/moves)
var _hit_list: Array = []
var _sheathe_in := 0.0            # > 0: the katana is still drawn

var weapon := "katana"
var _last_weapon := ""
var arrows := 6
var hazards: Array = []           # Rect2: a level's thorns, which a down strike bounces off
var _abilities: Array = []
var _ability: Ability = null
var _wheel: CanvasLayer
var _queued := false              # strike pressed during a cut: chain at the cancel point
var _charge := -1.0               # >= 0 while strike is held for the charged blow
var _counter_left := 0.0
var _dash_strike_left := 0.0
var _bouncing := false            # rising from a pogo: releasing jump must not cut it
var _aim := Vector2.RIGHT
var _drawn := 0.0                 # how long the bow has been drawn
var _was_running := false
var _last_facing := 1
var _squash_now := Vector2.ONE
var _fall_speed := 0.0
var _dash_buffer := 0.0
var _parry_length := DEFLECT_WINDOW
var _parry_streak := 0
var _parry_again := 0.0
var _knock_left := 0.0
var _mercy := 0.0
var _broken: Array = []           # enemies whose posture is broken
var _pending_weapon := ""         # chosen while busy: taken as soon as possible
var _flow_cd := 0.0
var _arrow_wait := 0.0
var _loosing := false
var _held := 0.0                  # time in the heavy stance
var air_carry := 0.0             # > 0: in the air, his speed is not braked (a wall jump, a fling)
var aim_at := Vector2.INF         # set to aim somewhere other than the mouse (tests, a gamepad later)

## Art for the player (see CharacterView).
var sprite: CharacterView
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D
@onready var spark: Sprite2D = $ParrySpark
@onready var deathblow_prompt: Label = $DeathblowPrompt


func _ready() -> void:
	super._ready()
	add_to_group("player")
	max_health = 100.0
	max_posture = 100.0
	attack_shape.disabled = true
	spark.visible = false
	deathblow_prompt.visible = false
	collision_layer = 2
	collision_mask = 1
	attack_hitbox.monitoring = false  # moves query their own boxes (_cut_enemies)
	attack_hitbox.monitorable = false
	died.connect(_on_died)
	posture_broken.connect(_on_posture_broken)
	_abilities = MoveLib.abilities()
	_wheel = WeaponWheel.new()
	_wheel.player = self
	add_child(_wheel)
	_setup_sprite()
	_play_anim("idle")


func _setup_sprite() -> void:
	# Art comes from the active art set; gameplay only uses the CharacterView API.
	sprite = ArtLibrary.make_view("player")
	# View origin sits at the feet: the bottom of the body collider.
	var col: CollisionShape2D = $CollisionShape2D
	sprite.position = Vector2(0, col.position.y + (col.shape as RectangleShape2D).size.y * 0.5)
	sprite.z_index = 2
	add_child(sprite)
	spark.texture = load("res://assets/sprites/parry_spark.png")
	spark.centered = true
	spark.scale = Vector2(1.35, 1.35)


func _physics_process(delta: float) -> void:
	var on_floor := is_on_floor()
	if on_floor:
		_coyote = COYOTE_TIME
		_air_jumps = 1
		_air_dash = true
		_bouncing = false
		_hang_spent = false
		if not _was_on_floor and velocity.y >= 0.0:
			_land_squash = LAND_DUST_TIME
			_puff_dust(10 if _fall_speed < 500.0 else 18)
			if state == State.IDLE and absf(velocity.x) < 40.0 and sprite.has_anim(_art("land")):
				sprite.play(_art("land"), true)
			SFX.play("land", 1.0 if _fall_speed < 500.0 else 0.8)
	else:
		_coyote = maxf(0.0, _coyote - delta)
		_fall_speed = velocity.y
		if state == State.ABILITY and _ability and _ability.floats:
			velocity.y = move_toward(velocity.y, 0.0, 2400.0 * delta)  # a power cast in the air holds him there
		elif not state in [State.DASH, State.HANG, State.CLIMB, State.DEATHBLOW]:
			velocity.y += gravity * delta
	_dash_cd = maxf(0.0, _dash_cd - delta)
	_regrab = maxf(0.0, _regrab - delta)
	_combo_left = maxf(0.0, _combo_left - delta)
	_counter_left = maxf(0.0, _counter_left - delta)
	_dash_strike_left = maxf(0.0, _dash_strike_left - delta)
	_dash_buffer = maxf(0.0, _dash_buffer - delta)
	_parry_again = maxf(0.0, _parry_again - delta)
	_knock_left = maxf(0.0, _knock_left - delta)
	_flow_cd = maxf(0.0, _flow_cd - delta)
	if _mercy > 0.0:
		_mercy = maxf(0.0, _mercy - delta)
		sprite.modulate.a = 1.0 if _mercy <= 0.0 or fmod(_mercy, 0.14) > 0.06 else 0.35
	_tick_arrows(delta)
	if _pending_weapon != "":
		set_weapon(_pending_weapon)
	_tick_sheathe(delta)
	for a in _abilities:
		a.tick(self, delta)
	_was_on_floor = on_floor
	if _land_squash > 0.0:
		_land_squash = maxf(0.0, _land_squash - delta)

	if Input.is_action_just_pressed("jump"):
		_jump_buffer = JUMP_BUFFER
	else:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)

	# Variable jump cut
	if velocity.y >= 0.0:
		_bouncing = false
	if not _bouncing and not Input.is_action_pressed("jump") and velocity.y < 0.0 and state in [State.IDLE, State.ATTACK, State.AIM]:
		velocity.y *= 0.55

	_update_posture_decay(delta)

	if _buffer_timer > 0.0:
		_buffer_timer -= delta
		if _buffer_timer <= 0.0:
			_buffer = Buffered.NONE

	if _parry_success_flash > 0.0:
		_parry_success_flash -= delta
		spark.visible = _parry_success_flash > 0.0
		if _parry_success_flash <= 0.0:
			spark.visible = false

	if _wheel.is_open():  # choosing a weapon: hold still (the world is slowed)
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
		move_and_slide()
		_update_visuals(delta)
		return
	_capture_buffer_inputs()

	if is_dead:
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
		move_and_slide()
		return

	_state_timer -= delta
	_pick_target()
	_update_deathblow_prompt()

	if Input.is_action_just_pressed("dash"):
		_dash_buffer = DASH_BUFFER
	if _dash_buffer > 0.0:
		_try_dash()
	for a in _abilities:  # held ones start as soon as he is free
		if Input.is_action_just_pressed(a.action) or (a.hold and Input.is_action_pressed(a.action)):
			_try_ability(a)

	match state:
		State.IDLE:
			_process_idle(delta)
		State.ATTACK:
			_process_attack(delta)
		State.DEFLECT:
			_process_deflect(delta)
		State.HURT:
			_process_hurt(delta)
		State.DEATHBLOW:
			_process_deathblow(delta)
		State.DEAD:
			pass
		State.DASH:
			_process_dash(delta)
		State.HANG:
			_process_hang()
		State.CLIMB:
			_process_climb()
		State.ABILITY:
			_process_ability(delta)
		State.AIM:
			_process_aim(delta)
		State.HOLD:
			_process_hold(delta)

	if state in [State.HANG, State.CLIMB, State.DEATHBLOW]:  # placed by hand, no physics
		velocity = Vector2.ZERO
		_update_visuals(delta)
		return

	move_and_slide()
	_update_visuals(delta)


func _capture_buffer_inputs() -> void:
	if Input.is_action_just_pressed("deathblow"):
		_buffer = Buffered.DEATHBLOW
		_buffer_timer = INPUT_BUFFER
	elif Input.is_action_just_pressed("attack"):
		_buffer = Buffered.ATTACK
		_buffer_timer = INPUT_BUFFER
	elif Input.is_action_just_pressed("deflect"):
		_buffer = Buffered.DEFLECT
		_buffer_timer = INPUT_BUFFER


func _consume_buffer() -> bool:
	if _buffer == Buffered.NONE or _buffer_timer <= 0.0:
		return false
	var b := _buffer
	_buffer = Buffered.NONE
	_buffer_timer = 0.0
	match b:
		Buffered.DEATHBLOW:
			if can_deathblow:
				_start_deathblow()
				return true
		Buffered.ATTACK:
			_start_attack()
			return true
		Buffered.DEFLECT:
			_start_deflect()
			return true
	return false


func _apply_move_accel(delta: float, dir: float) -> void:
	if air_carry > 0.0 and not is_on_floor():
		air_carry -= delta
		if dir == 0.0 or signf(dir) == signf(velocity.x):
			return
	var rate := ACCEL if is_on_floor() else AIR_ACCEL
	if dir != 0.0:
		velocity.x = move_toward(velocity.x, dir * move_speed, rate * delta)
		facing = 1 if dir > 0.0 else -1
	else:
		velocity.x = move_toward(velocity.x, 0.0, (RUN_BRAKE if is_on_floor() else FRICTION) * delta)


func _try_jump() -> bool:
	if _jump_buffer <= 0.0:
		return false
	if not (is_on_floor() or _coyote > 0.0):
		return _try_air_jump()
	velocity.y = jump_velocity
	_puff_dust(6)
	_jump_buffer = 0.0
	_coyote = 0.0
	SFX.play("jump", randf_range(0.95, 1.05))
	return true


## A second press in mid air. Just above the ground the press is kept for a normal jump.
func _try_air_jump() -> bool:
	if _air_jumps <= 0 or not Input.is_action_just_pressed("jump"):
		return false
	if velocity.y > 0.0 and test_move(global_transform, Vector2(0, 16)):
		return false
	_air_jumps -= 1
	_jump_buffer = 0.0
	velocity.y = jump_velocity * AIR_JUMP_SCALE
	_puff_shadow(global_position + Vector2(0, -8), 18, Vector2(0, 1))
	sprite.play(_art("double_jump"), true)
	SFX.play("jump", 1.35)
	return true


# --- Shadow dash ----------------------------------------------------------------

func _try_dash() -> void:
	var from_shot := state == State.HURT and _loosing
	if not (from_shot or state in [State.IDLE, State.ATTACK, State.DEFLECT, State.AIM, State.HOLD]) or _dash_cd > 0.0:
		return
	if not is_on_floor():
		if not _air_dash:
			return
		_air_dash = false
	var dir := Input.get_axis("move_left", "move_right")
	if dir != 0.0:
		facing = 1 if dir > 0.0 else -1
	_dash_buffer = 0.0
	state = State.DASH
	_state_timer = DASH_TIME
	_dash_cd = DASH_COOLDOWN
	_ghost_left = 0.0
	spark.visible = false
	_queued = false
	_charge = -1.0
	velocity = Vector2(facing * DASH_SPEED, 0.0)
	sprite.flip_h = facing < 0
	sprite.play(_art("dash"), true)
	_puff_shadow(global_position + Vector2(0, -36), 26, Vector2(-facing, 0))
	SFX.play("dash", randf_range(0.95, 1.05))


func _process_dash(delta: float) -> void:
	velocity = Vector2(facing * DASH_SPEED, 0.0)
	_ghost_left -= delta
	if _ghost_left <= 0.0:
		_ghost_left = GHOST_EVERY
		_ghost()
		_puff_shadow(global_position + Vector2(-facing * 14, -34), 5, Vector2(-facing, 0))
	if _jump_buffer > 0.0 and (is_on_floor() or _coyote > 0.0 or _air_jumps > 0):
		state = State.IDLE  # a jump breaks out of the dash
		velocity.x = facing * move_speed
		_try_jump()
		return
	if _state_timer <= 0.0:
		velocity.x = facing * move_speed
		state = State.IDLE
		_dash_strike_left = DASH_STRIKE_WINDOW
		_consume_buffer()


## A fading shadow copy of him, left behind along the dash.
func _ghost() -> void:
	var g := sprite.snapshot()
	if g == null:
		return
	g.top_level = true
	g.z_index = 1
	add_child(g)
	g.global_position = sprite.global_position
	g.modulate = Color(0.16, 0.2, 0.55, 0.75)
	var tw := g.create_tween()
	tw.tween_property(g, "modulate", Color(0.02, 0.0, 0.1, 0.0), 0.28)
	tw.tween_callback(g.queue_free)


func _puff_shadow(at: Vector2, amount: int, dir: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.42
	p.explosiveness = 0.9
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 14.0
	p.direction = dir
	p.spread = 38.0
	p.gravity = Vector2(0, -50)
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 130.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 9.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0))
	p.scale_amount_curve = shrink
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	fade.colors = PackedColorArray([Color(0.3, 0.46, 0.95, 0.85), Color(0.05, 0.04, 0.14, 0.85), Color(0.02, 0.01, 0.06, 0.0)])
	p.color_ramp = fade
	p.top_level = true
	p.global_position = at
	p.z_index = 1
	add_child(p)
	p.emitting = true
	get_tree().create_timer(0.8).timeout.connect(p.queue_free)


# --- Ledge grab -----------------------------------------------------------------

func _ray(from: Vector2, to: Vector2) -> Dictionary:
	var q := PhysicsRayQueryParameters2D.create(from, to, collision_mask, [get_rid()])
	return get_world_2d().direct_space_state.intersect_ray(q)


## True when the body would not overlap the world with its feet at `feet`.
func _fits(feet: Vector2) -> bool:
	var col: CollisionShape2D = $CollisionShape2D
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = col.shape
	q.transform = Transform2D(0.0, feet + col.position + Vector2(0, -1))
	q.collision_mask = collision_mask
	q.exclude = [get_rid()]
	return get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()


## While falling toward a wall: is there a ledge top within reach of his hands?
func _try_grab() -> bool:
	if is_on_floor() or velocity.y < 0.0 or _regrab > 0.0 or test_move(global_transform, Vector2(0, 10)):
		return false
	var dir := Input.get_axis("move_left", "move_right")
	if dir != 0.0 and signf(dir) != float(facing):
		return false
	var feet := global_position
	# A ray that starts inside a taller wall reports nothing, which is what we want.
	var top := _ray(feet + Vector2(facing * 17, -GRAB_TOP), feet + Vector2(facing * 17, -GRAB_BOTTOM))
	if top.is_empty() or top.normal.y > -0.7 or (top.collider is Node and top.collider.is_in_group("no_grapple")):
		return false
	var y: float = top.position.y
	var face := _ray(Vector2(feet.x, y + 6.0), Vector2(feet.x + facing * 24.0, y + 6.0))
	if face.is_empty():
		return false
	var corner := Vector2(face.position.x, y)
	var hang := Vector2(corner.x - facing * 11.0, y + HANG_DROP)
	if not _fits(Vector2(corner.x + facing * 14.0, y + SOLE)) or not _fits(hang):
		return false
	_ledge = corner
	global_position = hang
	velocity = Vector2.ZERO
	state = State.HANG
	_air_jumps = 1
	_air_dash = true
	_jump_buffer = 0.0
	_charge = -1.0
	sprite.play("hang", true)
	SFX.play("land", 1.3)
	return true


func _process_hang() -> void:
	var away := Input.get_axis("move_left", "move_right") * facing < 0.0
	if Input.is_action_just_pressed("jump"):
		state = State.CLIMB
		_state_timer = CLIMB_TIME
		_climb_from = global_position
		_jump_buffer = 0.0
		sprite.play("climb", true)
		SFX.play("jump", 0.85)
	elif Input.is_action_just_pressed("move_down") or away:
		state = State.IDLE
		_regrab = REGRAB_DELAY


func _process_climb() -> void:
	var t := 1.0 - clampf(_state_timer / CLIMB_TIME, 0.0, 1.0)
	var end := Vector2(_ledge.x + facing * 14.0, _ledge.y + SOLE)
	global_position = Vector2(lerpf(_climb_from.x, end.x, smoothstep(0.55, 1.0, t)), lerpf(_climb_from.y, end.y, smoothstep(0.0, 0.7, t)))
	if _state_timer <= 0.0:
		global_position = end
		state = State.IDLE
		sprite.play("idle", true)


## Called by a level when it moves him (after falling into thorns).
func reset_moves() -> void:
	_stop_ability()
	sprite.modulate = Color.WHITE
	_pending_weapon = ""
	_dash_buffer = 0.0
	_mercy = 0.0
	_knock_left = 0.0
	sprite.modulate.a = 1.0
	_queued = false
	_charge = -1.0
	if not is_dead:
		state = State.IDLE
	_regrab = REGRAB_DELAY


func _play_locomotion_anim(dir: float) -> void:
	var on_floor := is_on_floor()
	var moving := absf(dir) > 0.1
	var still := on_floor and not moving and absf(velocity.x) <= 40.0
	var turned := facing != _last_facing
	var was := _was_running
	_last_facing = facing
	_was_running = on_floor and moving
	var now := String(sprite.animation)
	if still and sprite.is_playing() and (now == "sheathe" or now.ends_with("land") or now.ends_with("run_stop")):
		return
	if not on_floor:
		if now.ends_with("double_jump") and sprite.is_playing():
			return
		if velocity.y < -140.0:
			_hold_anim("jump")
		elif velocity.y < 110.0 and sprite.has_anim(_art("apex")):
			_hold_anim("apex")
		else:
			_play_anim("fall")
		return
	# Short clips between standing and running, so he does not snap from one to the other.
	if moving:
		if turned and was:
			_play_once("turn")
			_squash_now = Vector2(0.5, 1.05)  # edge-on for an instant: reads as turning
		elif not was and not now.ends_with("turn"):
			_play_once("run_start")
		elif (now.ends_with("turn") or now.ends_with("run_start")) and sprite.is_playing():
			return
		else:
			_play_anim("run")
	elif was and absf(velocity.x) > 90.0 and sprite.has_anim(_art("run_stop")):
		_play_once("run_stop")
	elif absf(velocity.x) > 40.0:
		if not now.ends_with("run_stop"):
			_play_anim("run")
	else:
		_play_anim("idle")


## A one-shot that stays on its last frame until something else is wanted.
func _hold_anim(anim: String) -> void:
	if sprite.animation != StringName(_art(anim)):
		sprite.play(_art(anim), true)


func _play_once(anim: String) -> void:
	if sprite.has_anim(_art(anim)):
		sprite.play(_art(anim), true)
	else:
		_play_anim("run")


func _process_idle(delta: float) -> void:
	var dir := Input.get_axis("move_left", "move_right")
	_apply_move_accel(delta, dir)
	_try_jump()
	if _try_grab():
		return
	_play_locomotion_anim(dir)

	if _charge >= 0.0 and _tick_charge(delta):
		return
	if _consume_buffer():
		return
	if can_deathblow and Input.is_action_just_pressed("deathblow"):
		_start_deathblow()
		return
	if Input.is_action_just_pressed("attack"):
		_start_attack()
		return
	if Input.is_action_just_pressed("deflect"):
		_start_deflect()
		return


## The weapon in his hands (the scythe takes over while it lasts).
func current_weapon() -> Dictionary:
	return MoveLib.weapon("scythe" if scythe_left > 0.0 else weapon)


func set_weapon(id: String) -> void:
	if id == weapon or scythe_left > 0.0 or not MoveLib.enabled("weapons", id):
		return
	var cutting := state == State.ATTACK
	var early := cutting and float(_move["length"]) - _state_timer < float(_move.get("cancel", 0.0))
	if early or not state in [State.IDLE, State.ATTACK, State.AIM]:
		_pending_weapon = id
		return
	_pending_weapon = ""
	var mid_cut := cutting and _flow_cd <= 0.0
	if cutting and not mid_cut:
		_pending_weapon = id  # too soon to flow again: let the cut finish
		return
	_last_weapon = weapon
	weapon = id
	_sheathe_in = 0.0
	_charge = -1.0
	_queued = false
	state = State.IDLE
	SlashFx.spawn(self, "swap", global_position + Vector2(0, -40), facing).color = Color(str(current_weapon().get("color", "#ffffff")))
	SFX.play("sheathe", 1.25)
	weapon_changed.emit(id)
	if current_weapon().has("ranged"):
		arrows_changed.emit(arrows, int(current_weapon()["ranged"]["arrows"]))
	if mid_cut:  # swapping inside a combo: the new weapon carries the combo on
		_flow_cd = SWAP_FLOW_EVERY
		_combo_left = 0.45
		_start_attack()
	else:
		sprite.play(_art("idle"), true)


## Tap swap: the weapon before this one, or the next on the wheel.
func swap_back() -> void:
	_pending_weapon = ""
	var ids := MoveLib.wheel().map(func (w): return w["id"])
	if ids.is_empty():
		return
	var to := _last_weapon
	if to == "" or to == weapon or not to in ids:
		to = ids[(ids.find(weapon) + 1) % ids.size()]
	set_weapon(to)


# --- Attacks --------------------------------------------------------------------

## Which move a press of strike means right now.
func _choose_move() -> String:
	var w := current_weapon()
	var up := Input.is_action_pressed("move_up")
	var down := Input.is_action_pressed("move_down")
	var options := []
	if _counter_left > 0.0:
		options.append(w.get("counter", ""))
	if _dash_strike_left > 0.0 and is_on_floor():
		options.append(w.get("dash", ""))
	if up:
		options.append(w.get("up", ""))
	if not is_on_floor():
		if down:
			options.append(w.get("down", ""))
		options.append(w.get("air", ""))
	for id in options:
		if not MoveLib.move(id).is_empty():
			return id
	var combo: Array = w.get("combo", []).filter(func (id): return not MoveLib.move(id).is_empty())
	if combo.is_empty():
		return ""
	_combo = (_combo + 1) % combo.size() if _combo_left > 0.0 else 0
	return combo[_combo]


func _start_attack() -> void:
	var w := current_weapon()
	if w.has("ranged") and not (_counter_left > 0.0 and w.has("counter")):  # right after a parry the bow strikes instead
		_start_aim()
		return
	var held := Input.get_axis("move_left", "move_right")
	if held != 0.0:
		facing = 1 if held > 0.0 else -1
	var id := _choose_move()
	if id != "":
		_start_move(MoveLib.move(id))
	_charge = 0.0 if not MoveLib.move(_heavy_id()).is_empty() else -1.0


func _start_move(m: Dictionary) -> void:
	_move = m.duplicate()  # a copy: a move may note things on it while it runs
	state = State.ATTACK
	_state_timer = float(m["length"])
	_attack_hit_done = false
	_queued = false
	_counter_left = 0.0
	_dash_strike_left = 0.0
	_draw_blade()
	_hit_list.clear()
	sprite.flip_h = facing < 0
	var clip := str(m["clip"])
	sprite.play(clip if sprite.has_anim(clip) else "swing", true)
	if m.get("chain", false):  # the sickle flies to the far end of the hitbox
		var reach := Vector2(float(m["offset"][0]), float(m["offset"][1]))
		var half := Vector2(float(m["box"][0]), float(m["box"][1])) * 0.5
		var up := absf(reach.y) > absf(reach.x)
		var tip := reach + (Vector2(0, -half.y + 14.0) if up else Vector2(half.x - 14.0, 0))
		_throw_chain(Vector2(14, -84) if up else Vector2(44, -62), tip, float(m["active"][0]) - 0.04, float(m["active"][1]) - float(m["active"][0]))
	SFX.play(str(m.get("sound", "swing")), float(m.get("pitch", 1.0)) * randf_range(0.94, 1.06))


func _throw_chain(hand: Vector2, tip: Vector2, delay: float, hold: float) -> void:
	var fx := ChainFx.new()
	fx.from = Vector2(hand.x * facing, hand.y)
	fx.to = Vector2(tip.x * facing, tip.y)
	fx.delay = delay
	fx.hold = hold
	fx.z_index = 4
	add_child(fx)


func _heavy_id() -> String:
	var w := current_weapon()
	return str(w.get("heavy", w.get("charge", "")))


## Strike held past HOLD_AFTER (once the swing allows): into the heavy stance.
func _tick_charge(delta: float, free: bool = true) -> bool:
	if not Input.is_action_pressed("attack"):
		_charge = -1.0
		return false
	_charge += delta
	if free and _charge >= HOLD_AFTER and not MoveLib.move(_heavy_id()).is_empty():
		_start_hold()
		return true
	return false


func _start_hold() -> void:
	state = State.HOLD
	_held = 0.0
	_charge = -1.0
	_queued = false
	_draw_blade()
	var clip := _art_or(str(current_weapon().get("heavy_hold", "")), "parry")
	sprite.play(clip, true)
	SFX.play("swing", 0.55)


## Crouched in the stance, gathering. Released once ready: the heavy blow; sooner: nothing.
func _process_hold(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, FRICTION * 2.0 * delta)
	if not is_on_floor():
		velocity.y = minf(velocity.y, 120.0)
	var before := _held
	_held += delta
	var tint := Color(str(current_weapon().get("color", "#ffffff")))
	if before < HEAVY_READY and _held >= HEAVY_READY:
		SlashFx.spawn(self, "swap", global_position + Vector2(facing * 10, -44), facing).color = tint
		SFX.play("telegraph", 1.6)
		_squash_now = Vector2(1.08, 0.94)
	sprite.modulate = Color(1, 1, 1, sprite.modulate.a).lerp(Color(tint.r * 1.5, tint.g * 1.5, tint.b * 1.5, sprite.modulate.a),
		0.35 * (0.5 + 0.5 * sin(_held * 30.0)) if _held >= HEAVY_READY else 0.0)
	if Input.is_action_just_pressed("deflect"):
		sprite.modulate = Color(1, 1, 1, sprite.modulate.a)
		_start_deflect()
		return
	if _jump_buffer > 0.0 and (is_on_floor() or _coyote > 0.0):
		sprite.modulate = Color(1, 1, 1, sprite.modulate.a)
		state = State.IDLE
		_try_jump()
		return
	if Input.is_action_pressed("attack") and _held < HOLD_MOST:
		return
	sprite.modulate = Color(1, 1, 1, sprite.modulate.a)
	if _held >= HEAVY_READY:
		_start_move(MoveLib.move(_heavy_id()))
	else:
		state = State.IDLE
		_combo_left = 0.0


## This weapon's version of a clip if the art has it, else `fallback`.
func _art_or(clip: String, fallback: String) -> String:
	if clip != "" and sprite.has_anim(clip):
		return clip
	var mine := _art(fallback)
	return mine if sprite.has_anim(mine) else fallback


func _move_rect() -> Rect2:
	var size := Vector2(float(_move["box"][0]), float(_move["box"][1]))
	var mid := global_position + Vector2(float(_move["offset"][0]) * facing, float(_move["offset"][1]))
	return Rect2(mid - size * 0.5, size)


func _cut_enemies() -> void:
	var r := _move_rect()
	var box := RectangleShape2D.new()
	box.size = r.size
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = box
	q.transform = Transform2D(0.0, r.get_center())
	q.collision_mask = 4
	q.collide_with_areas = true
	for found in get_world_2d().direct_space_state.intersect_shape(q, 24):
		var body: Object = found["collider"]
		var foe: Object = body if body is Combatant else (body.get_parent() if body is Area2D else null)
		if foe is Combatant and foe != self and not foe.is_dead and not foe in _hit_list:
			_hit_list.append(foe)
			_strike(foe, _move)
	if _move.has("pogo") and not _attack_hit_done:  # a down strike also bounces off thorns
		for h in hazards:
			if h.intersects(r):
				_attack_hit_done = true
				_pogo(float(_move["pogo"]))
				SlashFx.spawn(self, "spark", Vector2(r.get_center().x, h.position.y), facing)
				SFX.play("parry", 1.4)


func _pogo(speed: float) -> void:
	velocity.y = -speed
	_bouncing = true
	_air_jumps = 1
	_air_dash = true


func _strike(foe: Combatant, m: Dictionary) -> void:
	var body_at := foe.global_position + Vector2(0, -14 if foe is Creature else -40)
	var away := signf(foe.global_position.x - global_position.x)
	if away == 0.0:
		away = float(facing)
	SFX.play("hit", 1.12)
	var push := Vector2(float(m["knock"][0]) * away, float(m["knock"][1]))
	if m.get("pull", false):
		if foe is Creature:  # small ones are dragged to him
			push = Vector2((global_position.x - foe.global_position.x + facing * 60.0) * 6.0, -130.0)
		else:                # a big one stands fast, so he is pulled to it
			var gap := absf(foe.global_position.x - global_position.x) - 56.0
			if gap > 0.0:
				velocity = Vector2(away * gap * 7.0, -110.0)
				_bouncing = true
	if foe.is_posture_broken:
		foe.take_damage(float(m["damage"]) * 0.25, 0.0)
	else:
		foe.take_damage(float(m["damage"]), float(m["posture"]))
	foe.on_hit(push, float(m["shake"]))
	SlashFx.spawn(self, str(m.get("fx", "spark")), body_at, facing).color = Color(str(m.get("color", "#ffffff")))
	hit_landed.emit(body_at, Vector2(away, -0.2 if push.y >= 0.0 else -0.8), float(m["stop"]), float(m["shake"]))
	if not _attack_hit_done:
		_attack_hit_done = true
		if not no_power:
			_gain_power(POWER_HIT)  # once a move, however many times it cuts
			_add_arrow()
		if m.has("pogo"):
			_pogo(float(m["pogo"]))
		elif is_on_floor() and not m.get("pull", false):
			velocity.x = -facing * float(m.get("recoil", 0.0))


func _process_attack(delta: float) -> void:
	var length := float(_move["length"])
	var elapsed := length - _state_timer
	var from := float(_move["active"][0])
	var to := float(_move["active"][1])
	var cancel := float(_move.get("cancel", to))
	var lunge: Array = _move.get("lunge", [0, 0, 0])
	if not is_on_floor():
		if not _bouncing:
			var keep := facing  # steer, but the cut stays aimed where it started
			_apply_move_accel(delta, Input.get_axis("move_left", "move_right"))
			facing = keep
		if _move.get("hang", false) and (not _hang_spent or _move.has("_hung")):
			_hang_spent = true
			_move["_hung"] = true
			velocity.y = minf(velocity.y, 60.0)  # the spin hangs in the air, once a jump
	elif float(lunge[0]) != 0.0 and elapsed >= float(lunge[1]) and elapsed <= float(lunge[2]):
		velocity.x = facing * float(lunge[0])
		_move["_lunging"] = true
		if _move.get("ghosts", false):
			_ghost_left -= delta
			if _ghost_left <= 0.0:
				_ghost_left = GHOST_EVERY
				_ghost()
	elif _move.get("_lunging", false):  # the dash is over: he plants his feet
		_move["_lunging"] = false
		velocity.x = facing * minf(absf(velocity.x), 160.0)
	elif not _attack_hit_done:
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * 2.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * 0.5 * delta)  # the recoil slides
	if elapsed >= from and elapsed <= to:
		if _move.has("hits"):  # a flurry: the same foe can be cut once in each slice of the window
			var slot := int((elapsed - from) / ((to - from) / float(_move["hits"])))
			if slot != int(_move.get("_slot", 0)):
				_move["_slot"] = slot
				_hit_list.clear()
		_cut_enemies()
	if _move.has("streak") and elapsed >= from and not _move.has("_streak_from"):
		_move["_streak_from"] = global_position
	if _move.has("_streak_from") and elapsed > to and not _move.has("_streak_done"):
		_move["_streak_done"] = true
		var s := Streak.new()
		s.from = _move["_streak_from"] + Vector2(-facing * 20.0, -40.0)
		s.to = global_position + Vector2(facing * 50.0, -40.0)
		s.color = Color(str(_move["streak"]))
		s.top_level = true
		s.z_index = 5
		add_child(s)

	if _charge >= 0.0 and _tick_charge(delta, elapsed >= cancel):  # holding on charges through the swing
		return
	if Input.is_action_just_pressed("attack") and elapsed > 0.03:
		_queued = true
	# Parry breaks off any part of a cut but the blow itself; pressed during the blow,
	# it comes out the moment the blow is over.
	if (elapsed < from or elapsed > to) and (_buffer == Buffered.DEFLECT or Input.is_action_just_pressed("deflect")):
		_buffer = Buffered.NONE
		_start_deflect()
		return
	if elapsed >= cancel:
		if can_deathblow and (_buffer == Buffered.DEATHBLOW or Input.is_action_just_pressed("deathblow")):
			_buffer = Buffered.NONE
			_start_deathblow()
			return
		if _jump_buffer > 0.0 and (is_on_floor() or _coyote > 0.0 or _air_jumps > 0):
			if _try_jump():
				_end_attack()
				return
		if _queued:
			_buffer = Buffered.NONE
			_combo_left = 0.45
			_charge = -1.0
			_start_attack()
			return
	if _state_timer <= 0.0:
		_end_attack()
		_consume_buffer()


func _end_attack() -> void:
	state = State.IDLE
	_combo_left = 0.45
	if current_weapon().get("sheathe", false):
		_sheathe_in = SHEATHE_AFTER


# --- Bow ------------------------------------------------------------------------

func _start_aim() -> void:
	if arrows <= 0:
		SFX.play("ui_move", 0.6)
		return
	state = State.AIM
	_drawn = 0.0
	_queued = false
	_aim = Vector2(facing, 0)
	if aim_point().x != global_position.x:
		facing = 1 if aim_point().x > global_position.x else -1
	sprite.play("bw_aim_f", true)


func _process_aim(delta: float) -> void:
	var bow: Dictionary = current_weapon()["ranged"]
	_aim = (aim_point() - (global_position + Vector2(0, -46))).normalized()
	if _aim == Vector2.ZERO:
		_aim = Vector2(facing, 0)
	if absf(_aim.x) > 0.15:
		facing = 1 if _aim.x > 0.0 else -1
	# The arrow flies exactly at the mouse; the pose is the nearest of five drawn ones.
	var up := -_aim.y
	var pose := "u" if up > 0.92 else "uf" if up > 0.38 else "f" if up > -0.38 else "df" if up > -0.92 else "d"
	var clip := "bw_aim_" + pose
	if sprite.animation != StringName(clip):
		sprite.play(clip)
	sprite.flip_h = facing < 0
	var before := _drawn
	_drawn += delta
	if before < float(bow["full_draw"]) and _drawn >= float(bow["full_draw"]):
		SlashFx.spawn(self, "swap", global_position + Vector2(facing * 16, -46), facing).color = Color(str(current_weapon().get("color")))
		SFX.play("ui_move", 1.7)
	var heavy_at := float(bow["full_draw"]) + float(bow.get("heavy_after", 0.45))
	if bow.has("heavy") and before < heavy_at and _drawn >= heavy_at:  # held on: the heavy shot is ready
		SlashFx.spawn(self, "swap", global_position + Vector2(facing * 16, -46), facing).color = Color(0.55, 1.0, 0.7)
		SFX.play("parry", 1.5)
		sprite.modulate = Color(1.25, 1.4, 1.25)
	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
	else:
		if _drawn < 0.9:
			velocity.y = minf(velocity.y, 90.0)  # he hangs a moment while aiming
	_try_jump()
	if Input.is_action_just_pressed("deflect"):
		_start_deflect()
		return
	if Input.is_action_pressed("attack") or _drawn < float(bow["min_draw"]):
		return
	_loose(bow)


func _loose(bow: Dictionary) -> void:
	var u := clampf(inverse_lerp(float(bow["min_draw"]), float(bow["full_draw"]), _drawn), 0.0, 1.0)
	var arrow := Arrow.new()
	arrow.shooter = self
	arrow.velocity = _aim * lerpf(bow["speed"][0], bow["speed"][1], u)
	arrow.damage = lerpf(bow["damage"][0], bow["damage"][1], u)
	arrow.posture = lerpf(bow["posture"][0], bow["posture"][1], u)
	if bow.has("heavy") and _drawn >= float(bow["full_draw"]) + float(bow.get("heavy_after", 0.45)):
		var heavy: Dictionary = bow["heavy"]
		arrow.pierce = true
		arrow.velocity = _aim * float(heavy["speed"])
		arrow.damage = float(heavy["damage"])
		arrow.posture = float(heavy["posture"])
		hit_landed.emit(global_position + Vector2(0, -46), _aim, 0.05, 2.0)
	sprite.modulate = Color.WHITE
	arrow.z_index = 4
	arrow.top_level = true
	add_child(arrow)
	arrow.global_position = global_position + Vector2(0, -46) + _aim * 26.0
	arrow.rotation = _aim.angle()
	arrows -= 1
	arrows_changed.emit(arrows, int(bow["arrows"]))
	SFX.play("dash", 1.7)
	if not is_on_floor() and _aim.y > 0.5:
		_pogo(300.0)  # shooting downward lifts him
	elif is_on_floor():
		velocity.x = -facing * 60.0 * (0.5 + u)
	state = State.HURT  # a short follow-through, holding the pose
	_loosing = true
	_state_timer = 0.14


func arrow_hit(foe: Combatant, arrow: Node, at: Vector2) -> void:
	var dir: Vector2 = arrow.velocity.normalized()
	var share := 0.45 if arrow.get("no_power") and foe.get("is_boss") else 1.0  # an ultimate's rain on a boss
	if foe.is_posture_broken:
		foe.take_damage(arrow.damage * 0.25 * share, 0.0)
	else:
		foe.take_damage(arrow.damage * share, arrow.posture * share)
	foe.on_hit(Vector2(dir.x * 190.0, minf(0.0, dir.y * 160.0)), arrow.damage / 20.0)
	SlashFx.spawn(self, "spark", at, signf(dir.x) if dir.x != 0.0 else 1.0)
	SFX.play("hit", 1.4)
	hit_landed.emit(at, dir, 0.03 + arrow.damage * 0.0015, 0.5 + arrow.damage * 0.04)
	if not arrow.get("no_power"):
		_gain_power(POWER_HIT * 0.6)


## An empty quiver slowly finds two arrows again.
func _tick_arrows(delta: float) -> void:
	if arrows >= 2:
		_arrow_wait = 0.0
		return
	_arrow_wait += delta
	if _arrow_wait >= ARROW_REGEN:
		_arrow_wait = 0.0
		_add_arrow()


## Rest: a full quiver.
func refill() -> void:
	var most := int(MoveLib.weapon("bow").get("ranged", {}).get("arrows", 6))
	arrows = most
	arrows_changed.emit(arrows, most)


func _add_arrow() -> void:
	var most := int(MoveLib.weapon("bow").get("ranged", {}).get("arrows", 6))
	if arrows < most:
		arrows += 1
		arrows_changed.emit(arrows, most)


func _process_deflect(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, FRICTION * 3.0 * delta)
	if _jump_buffer > 0.0 and (is_on_floor() or _coyote > 0.0):
		state = State.IDLE
		_try_jump()
		return
	# No automatic spark — only on successful parry via _parry_success_flash
	if _state_timer <= 0.0:
		if _parry_success_flash <= 0.0:
			spark.visible = false
		state = State.IDLE
		_consume_buffer()
	elif _counter_left > 0.0 and Input.is_action_just_pressed("attack"):
		_start_attack()  # strike straight out of the parry
	elif _counter_left > 0.0 and can_deathblow and Input.is_action_just_pressed("deathblow"):
		_start_deathblow()


func _process_hurt(delta: float) -> void:
	if _knock_left <= 0.0:
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
	if _state_timer <= 0.0:
		state = State.IDLE
		_loosing = false
		_consume_buffer()


func _process_deathblow(_delta: float) -> void:
	velocity = Vector2.ZERO
	var length: float = finisher["time"]
	var elapsed := length - _state_timer
	_follow_path(elapsed)

	if elapsed >= float(finisher["hit"]) and not _attack_hit_done:
		_attack_hit_done = true
		_land_deathblow()

	if _state_timer <= 0.0:
		spark.visible = false
		can_deathblow = false
		_deathblow_target = null
		deathblow_ready_changed.emit(false)
		state = State.IDLE
		if scythe_left <= 0.0 and current_weapon().get("sheathe", false):
			_sheathe()


func _sheathe() -> void:
	_sheathe_in = 0.0
	sprite.play("sheathe", true)
	SFX.play("sheathe", randf_range(0.96, 1.04))


func _tick_sheathe(delta: float) -> void:
	if _sheathe_in <= 0.0 or state != State.IDLE:
		return
	if scythe_left > 0.0 or weapon != "katana":
		_sheathe_in = 0.0
		return
	_sheathe_in -= delta
	if _sheathe_in <= 0.0 and is_on_floor() and absf(velocity.x) < 40.0:
		_sheathe()


## The katana is out (it stays out until he has been at ease a while).
func _draw_blade() -> void:
	if current_weapon().get("sheathe", false):
		_sheathe_in = SHEATHE_AFTER


## Moves him along the finisher's path, never into a wall.
func _follow_path(t: float) -> void:
	var from_t := 0.0
	var from := _deathblow_start
	for key in finisher["path"]:
		var base_y := _deathblow_end.y if finisher.get("air", false) else _deathblow_start.y
		var to := Vector2(_deathblow_end.x + facing * float(key[1]), base_y + float(key[2]))
		if t <= float(key[0]):
			var u := clampf((t - from_t) / maxf(float(key[0]) - from_t, 0.001), 0.0, 1.0)
			var at := from.lerp(to, u * u * (3.0 - 2.0 * u))
			if _fits(at):
				global_position = at
			return
		from_t = float(key[0])
		from = to


func _land_deathblow() -> void:
	if not is_instance_valid(_deathblow_target) or _deathblow_target.is_dead:
		return
	var foe := _deathblow_target
	var at := foe.global_position + Vector2(0, -16 if foe is Creature else -40)
	SlashFx.spawn(self, finisher["fx"], at, facing)
	_puff_shadow(at, 22, Vector2(facing, -0.4))
	SFX.play("hit", 0.7)
	if foe.has_method("receive_deathblow"):
		foe.receive_deathblow()
	else:
		foe.take_damage(999.0, 0.0)
	_react(foe, finisher["react"] if foe.is_dead else "stagger")
	_gain_power(POWER_DEATHBLOW)
	deathblow_hit.emit()


## The enemy's body answers the blow. Only its art moves, so any art set works.
func _react(foe: Combatant, how: String) -> void:
	var view = foe.get("sprite")
	if not view is Node2D:
		return
	var home: Vector2 = view.position
	var tw: Tween = view.create_tween()
	match how:
		"launch":
			tw.tween_property(view, "position", home + Vector2(facing * 50, -90), 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
			tw.parallel().tween_property(view, "rotation", facing * 2.6, 0.45)
			tw.tween_property(view, "position", home + Vector2(facing * 80, 0), 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		"fly":
			tw.tween_property(view, "position", home + Vector2(facing * 120, -18), 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
			tw.parallel().tween_property(view, "rotation", facing * 1.3, 0.3)
		"slam":
			tw.tween_property(view, "scale", Vector2(1.45, 0.35), 0.07)
			tw.tween_property(view, "scale", Vector2(1.2, 0.7), 0.25)
		"fall":
			tw.tween_interval(0.14)  # a held breath before the body gives way
			tw.tween_property(view, "rotation", facing * 1.45, 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		_:  # a boss shaken by his first deathblow
			tw.tween_property(view, "position", home + Vector2(facing * 34, 0), 0.08)
			tw.tween_property(view, "position", home, 0.4).set_ease(Tween.EASE_IN_OUT)
			return
	tw.parallel().tween_property(view, "modulate", Color(0.25, 0.3, 0.7, 0.0), 0.5).set_delay(0.45)


func _start_deflect() -> void:
	state = State.DEFLECT
	_state_timer = DEFLECT_WINDOW
	_charge = -1.0
	_parry_streak = mini(_parry_streak + 1, PARRY_SHRINK.size() - 1) if _parry_again > 0.0 else 0
	_parry_length = DEFLECT_WINDOW * float(PARRY_SHRINK[_parry_streak])
	_parry_again = PARRY_REPEAT
	_draw_blade()
	spark.visible = false
	sprite.play(_art("parry"), true)


func _start_deathblow() -> void:
	_charge = -1.0
	if not is_instance_valid(_deathblow_target):
		return
	face_toward(_deathblow_target.global_position.x)
	var context := []
	if not is_on_floor():
		context.append("air")
	if _counter_left > 0.0:
		context.append("parry")
	var armed := "katana" if scythe_left > 0.0 else weapon
	finisher = Finishers.pick(Finishers.kind_of(_deathblow_target), _last_finisher, armed, context)
	state = State.DEATHBLOW
	_state_timer = finisher["time"]
	_attack_hit_done = false
	_counter_left = 0.0
	_deathblow_start = global_position
	_deathblow_end = _deathblow_target.global_position
	sprite.flip_h = facing < 0
	var clip := str(current_weapon().get("finisher_clip", finisher["clip"]))
	sprite.play(clip if sprite.has_anim(clip) else "deathblow", true)
	if clip == "ch_finisher":
		var gap := absf(_deathblow_end.x - global_position.x)
		_throw_chain(Vector2(44, -62), Vector2(maxf(gap, 80.0), -40), 0.22, 0.14)
	SFX.play("deathblow")
	requested_deathblow.emit()


# --- Power: the bar, the scythe and the life drain ------------------------------

func _gain_power(amount: float) -> void:
	if scythe_left > 0.0:
		return
	power = minf(POWER_MAX, power + amount)
	power_changed.emit(power)


## The animation name for his current weapon.
func _art(anim: String) -> String:
	var prefix := str(current_weapon().get("prefix", ""))
	if prefix == "" and _sheathe_in > 0.0:
		prefix = "kd_"
	return prefix + anim if prefix != "" and sprite.has_anim(prefix + anim) else anim


# --- Abilities (scripts/abilities) ----------------------------------------------

func _try_ability(a: Ability) -> void:
	if state != State.IDLE or not a.try_start(self):
		return
	state = State.ABILITY
	_ability = a
	_charge = -1.0
	if a.floats and not is_on_floor():
		velocity.y = minf(velocity.y, 0.0)
	_sheathe_in = 0.0


func _process_ability(delta: float) -> void:
	if _ability == null or not _ability.process(self, delta):
		_ability = null
		if state == State.ABILITY:  # it may have handed him on (a ledge grab)
			state = State.IDLE


## What he is aiming at, in the world: the mouse unless something set aim_at.
func aim_point() -> Vector2:
	return aim_at if aim_at != Vector2.INF else get_global_mouse_position()


func is_running(a: Ability) -> bool:
	return _ability == a


func _stop_ability() -> void:
	if _ability:
		_ability.stop(self)
		_ability = null


func spend_power(amount: float) -> void:
	power = maxf(0.0, power - amount)
	power_changed.emit(power)


func heal(amount: float) -> void:
	health = minf(max_health, health + amount)
	health_changed.emit(health, max_health)


func is_deflecting() -> bool:
	return state == State.DEFLECT and _state_timer > 0.0 and DEFLECT_WINDOW - _state_timer <= _parry_length


func is_performing_deathblow() -> bool:
	return state == State.DEATHBLOW


func receive_enemy_attack(attacker: Combatant, damage: float, posture_on_hit: float) -> Dictionary:
	if is_dead or state == State.DEATHBLOW:
		return {"deflected": false, "killed": false}
	if state == State.DASH or (_ability and _ability.invulnerable):  # nothing lands on him
		return {"deflected": false, "killed": false, "dodged": true}

	if is_deflecting():
		perfect_deflect.emit()
		_gain_power(POWER_PARRY)
		attacker.add_posture(DEFLECT_POSTURE_TO_ENEMY)
		velocity.x = -facing * 28.0
		_counter_left = COUNTER_WINDOW
		_parry_success_flash = 0.16
		spark.visible = true
		SFX.play("parry", randf_range(0.98, 1.08))
		return {"deflected": true, "killed": false}

	if _mercy > 0.0:
		return {"deflected": false, "killed": false, "dodged": true}
	take_damage(damage, posture_on_hit if not is_posture_broken else posture_on_hit * 0.5)
	state = State.HURT
	_loosing = false
	if not (is_posture_broken and _state_timer > HURT_LOCK):
		_state_timer = HURT_LOCK
	_mercy = MERCY_TIME
	_draw_blade()
	_stop_ability()
	_charge = -1.0
	_queued = false
	_play_anim("hurt")
	SFX.play("hit", randf_range(0.9, 1.05))
	var away := signf(global_position.x - attacker.global_position.x)
	velocity = Vector2((away if away != 0.0 else float(-facing)) * 240.0, -120.0)
	_knock_left = KNOCK_TIME
	spark.visible = false
	return {"deflected": false, "killed": is_dead}


func set_deathblow_target(target: Combatant) -> void:
	if target != null and not target in _broken:
		_broken.append(target)
	_pick_target()


## An enemy recovered or died: the others still count.
func clear_deathblow_target() -> void:
	_pick_target()


func _in_reach(foe: Combatant) -> bool:
	var gap := foe.global_position - global_position
	if absf(gap.x) > REACH.x or absf(gap.y) > REACH.y:
		return false
	return _ray(global_position + Vector2(0, -30), foe.global_position + Vector2(0, -20)).is_empty()


func _pick_target() -> void:
	if state == State.DEATHBLOW:
		return
	_broken = _broken.filter(func (f): return is_instance_valid(f) and not f.is_queued_for_deletion() and f.is_posture_broken and not f.is_dead)
	var best: Combatant = null
	for foe: Combatant in _broken:
		if _in_reach(foe) and (best == null or global_position.distance_squared_to(foe.global_position) < global_position.distance_squared_to(best.global_position)):
			best = foe
	_deathblow_target = best
	if can_deathblow != (best != null):
		can_deathblow = best != null
		deathblow_ready_changed.emit(can_deathblow)


func _update_deathblow_prompt() -> void:
	deathblow_prompt.visible = can_deathblow and not state in [State.DEATHBLOW, State.ABILITY]
	if deathblow_prompt.visible:
		var final_boss: bool = is_instance_valid(_deathblow_target) and "is_boss" in _deathblow_target \
			and _deathblow_target.is_boss and _deathblow_target.is_final_deathblow()
		deathblow_prompt.text = "E Execute  ·  Q Spare" if final_boss else "E — Deathblow"
		deathblow_prompt.position = Vector2(-70, -78)
		deathblow_prompt.modulate = Color(1.0, 0.85, 0.4, 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.01))


func _update_visuals(delta: float) -> void:
	sprite.flip_h = facing < 0
	if _parry_success_flash <= 0.0:
		spark.position = Vector2(26.0 * facing, -30.0)
	# Squash on landing, stretch on the rise, eased so it never pops.
	var want := Vector2.ONE
	if _land_squash > 0.0:
		var k := _land_squash / LAND_DUST_TIME
		want = Vector2(1.0 + 0.09 * k, 1.0 - 0.12 * k)
	elif not is_on_floor() and state == State.IDLE and not String(sprite.animation).ends_with("double_jump"):
		var k := clampf(-velocity.y / 450.0, -0.4, 1.0)
		want = Vector2(1.0 - 0.05 * k, 1.0 + 0.07 * k)
	_squash_now = _squash_now.lerp(want, 1.0 - exp(-delta * 28.0))
	sprite.scale = _squash_now


func _play_anim(anim: String) -> void:
	anim = _art(anim)
	if sprite.animation != StringName(anim) or not sprite.is_playing():
		sprite.play(anim)


func _on_died() -> void:
	state = State.DEAD
	scythe_left = 0.0
	_stop_ability()
	_play_anim("dead")


func _on_posture_broken() -> void:
	state = State.HURT
	_state_timer = 0.9
	_play_anim("hurt")
	get_tree().create_timer(0.85).timeout.connect(func ():
		if not is_dead:
			recover_posture()
			if state == State.HURT:
				state = State.IDLE
	)


## Ink-grey dust puff at the feet (jump, landing).
func _puff_dust(amount: int) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.45
	p.explosiveness = 0.95
	p.direction = Vector2(0, -1)
	p.spread = 80.0
	p.gravity = Vector2(0, 60)
	p.initial_velocity_min = 30.0
	p.initial_velocity_max = 85.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.color = Color(0.82, 0.8, 0.77, 0.7)
	p.top_level = true
	p.global_position = global_position + Vector2(0, -6)
	p.z_index = 3
	add_child(p)
	p.emitting = true
	get_tree().create_timer(0.8).timeout.connect(p.queue_free)
