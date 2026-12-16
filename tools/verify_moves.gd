extends SceneTree

## Drives double jump, shadow dash and ledge grab with real inputs on the Ridge.
## Run: godot --path . -s res://tools/verify_moves.gd [-- shots=<folder>]

var _fails := 0
var _shots := ""


func _check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		_fails += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


func _place(p, at: Vector2) -> void:
	for a in ["move_left", "move_right", "jump", "dash", "move_down"]:
		Input.action_release(a)
	p.reset_moves()
	p.global_position = at
	p.velocity = Vector2.ZERO
	await _frames(40)


func _shot(name: String) -> void:
	if _shots == "":
		return
	await process_frame
	root.get_texture().get_image().save_png(_shots.path_join(name + ".png"))


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			_shots = a.substr(6)
	change_scene_to_file("res://scenes/ridge.tscn")
	await create_timer(1.6).timeout
	var level = current_scene
	var p = level.player
	for e in level._enemies:
		e.queue_free()

	# One jump, then two.
	await _place(p, Vector2(300, 400))
	var single := await _peak(p, false)
	await _place(p, Vector2(300, 400))
	var double := await _peak(p, true)
	_check(double > single + 50.0, "double jump goes higher (%.0f then %.0f px)" % [single, double])
	await _place(p, Vector2(300, 400))
	Input.action_press("jump")
	await _frames(20)
	Input.action_release("jump")
	await _tap("jump")
	await _frames(8)
	var vy: float = p.velocity.y
	await _shot("double_jump")
	await _tap("jump")
	_check(p.velocity.y > vy, "no third jump")

	# Dash on the ground and in the air.
	await _place(p, Vector2(300, 400))
	p.facing = 1
	var x0: float = p.global_position.x
	await _tap("dash")
	await _frames(3)
	var hp: float = p.health
	var result: Dictionary = p.receive_enemy_attack(p, 20.0, 20.0)
	_check(result.get("dodged", false) and p.health == hp, "attacks pass through the dash")
	await _shot("dash")
	await _frames(20)
	_check(p.global_position.x - x0 > 90.0, "dash carries him %.0f px" % (p.global_position.x - x0))
	await _place(p, Vector2(300, 400))
	await _tap("jump")
	await _frames(6)
	await _tap("dash")
	var y0: float = p.global_position.y
	await _frames(5)
	_check(absf(p.global_position.y - y0) < 2.0, "air dash stays level")
	await _frames(30)
	_check(p.is_on_floor() or p._air_dash == false, "one air dash per jump")

	# Ledge grab on the tall wall (top y 10, ground y 180), then climb.
	await _place(p, Vector2(5900, 180))
	await _reach_wall(p)
	_check(p.state == p.State.HANG, "catches the ledge (at %s)" % p.global_position.round())
	await _frames(20)
	await _shot("hang")
	await _tap("jump")
	await _frames(8)
	await _shot("climb")
	await _frames(40)
	Input.action_release("move_right")
	_check(p.is_on_floor() and absf(p.global_position.y - 16.0) < 3.0, "climbs onto the wall (at %s)" % p.global_position.round())

	# Letting go drops him.
	await _place(p, Vector2(5900, 180))
	await _reach_wall(p)
	Input.action_release("move_right")
	await _frames(10)
	await _tap("move_down")
	await _frames(40)
	_check(p.state == p.State.IDLE and p.is_on_floor() and p.global_position.y > 170.0, "S lets go")

	print("VERIFY_MOVES_DONE fails=", _fails)
	quit(1 if _fails > 0 else 0)


func _peak(p, twice: bool) -> float:
	var from: float = p.global_position.y
	var best := from
	Input.action_press("jump")
	for i in 90:
		await physics_frame
		best = minf(best, p.global_position.y)
		if twice and p.velocity.y > -30.0 and i > 5:
			twice = false
			Input.action_release("jump")
			await physics_frame
			Input.action_press("jump")
	Input.action_release("jump")
	return from - best


## One jump toward the wall, falling short of its top.
func _reach_wall(p) -> void:
	Input.action_press("move_right")
	Input.action_press("jump")
	for i in 70:
		await physics_frame
		if p.state == p.State.HANG:
			break
	Input.action_release("jump")
