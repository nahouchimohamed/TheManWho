extends SceneTree

## Plays the Ridge tutorial with real inputs and physics: every jump in the level must
## be makeable. Small enemies are removed first (combat is tested separately), the
## warden is defeated by script, then the bot walks out of the exit.
## Run: Godot_v4.3-stable_win64_console.exe --headless --path . -s res://tools/verify_ridge.gd
## Add  -- shots=<folder>  to also save screenshots on the way (windowed run).

## dir: walk direction; x: walk until this x; jump: then jump (held) and keep walking
## until landed. Coordinates match data/levels/ridge.json.
const ROUTE := [
	{"dir": 1, "x": 700, "jump": true},
	{"dir": 1, "x": 1140, "jump": true},
	{"dir": 1, "x": 1585, "jump": true},
	{"dir": 1, "x": 3505, "jump": true},
	{"dir": -1, "x": 3575, "jump": true},
	{"dir": 1, "x": 3455, "jump": true},
	{"dir": 1, "x": 3640, "jump": true},
	{"dir": 1, "x": 4385, "jump": true, "hold": 0.12},
	{"dir": 1, "x": 4610, "jump": true, "hold": 0.2},
	{"dir": 1, "x": 4820, "jump": true, "hold": 0.12},
	{"dir": 1, "x": 5020, "jump": true, "hold": 0.12},
	{"dir": 1, "x": 5405, "jump": true, "double": true},
	{"dir": 1, "x": 5880, "jump": true, "double": true},
	{"dir": 1, "x": 7200, "jump": false},
]

var _fails := 0
var _shots := ""


func _check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		_fails += 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			_shots = a.substr(6)
	change_scene_to_file("res://scenes/ridge.tscn")
	await create_timer(1.6).timeout
	var level = current_scene
	_check(level != null and level.name == "Ridge", "ridge scene loads")
	var p = level.player
	_check(p.global_position.distance_to(Vector2(90, 400)) < 10.0, "player at spawn")
	var hp_start: float = p.health
	var small := 0
	for e in level._enemies:
		if e is Creature:
			small += 1
		if e != level._warden:
			e.queue_free()
	_check(small == 6, "6 creatures spawned (%d)" % small)
	_check(level._warden != null, "warden spawned")
	await physics_frame

	var t0 := Time.get_ticks_msec()
	for i in ROUTE.size():
		var step: Dictionary = ROUTE[i]
		var ok: bool = await _walk(p, int(step["dir"]), float(step["x"]), 12.0)
		if not ok:
			_check(false, "step %d: reached x %.0f (stuck at %s)" % [i, step["x"], p.global_position])
			break
		if step["jump"]:
			var landed: bool = await _jump(p, int(step["dir"]), float(step.get("hold", 0.42)), step.get("double", false))
			_check(landed, "step %d: jump from x %.0f landed at %s" % [i, step["x"], p.global_position.round()])
		await _shot("route_%02d" % i)
	_release_all()
	_check(p.health == hp_start, "no thorn hits on the route (hp %.0f)" % p.health)
	_check(p.global_position.x > 7100.0, "reached the warden's ground (x %.0f)" % p.global_position.x)
	print("route time %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))

	# Gate holds until the warden falls.
	var walked: bool = await _walk(p, 1, 7800.0, 3.0)
	_check(not walked and p.global_position.x < 7700.0, "closed gate blocks the way (x %.0f)" % p.global_position.x)
	_release_all()
	if is_instance_valid(level._warden):
		level._warden.take_damage(999.0)
	await create_timer(0.3).timeout
	_check(level._gates.is_empty(), "gate opened after the warden fell")
	await _shot("gate_open")
	await _walk(p, 1, 8100.0, 8.0)
	_release_all()
	await create_timer(1.8).timeout
	_check(current_scene != null and current_scene.name == "Arena", "exit leads to the Torii Path (%s)" % (current_scene.name if current_scene else "none"))

	# Thorns: falling in hurts and puts the player back on safe ground.
	change_scene_to_file("res://scenes/ridge.tscn")
	await create_timer(1.6).timeout
	level = current_scene
	p = level.player
	for e in level._enemies:
		if e is Creature:
			e.queue_free()
	p.global_position = Vector2(1100, 330)
	await create_timer(0.6).timeout
	p.global_position = Vector2(1255, 450)
	await create_timer(1.5).timeout
	_check(p.health < p.max_health, "thorns hurt (hp %.0f)" % p.health)
	_check(p.global_position.x < 1180.0 and p.global_position.y <= 350.0 and p.is_on_floor(), "put back on safe ground at %s" % p.global_position.round())

	# Shrine heals and becomes the checkpoint.
	p.take_damage(30.0)
	p.global_position = Vector2(5240, 175)
	await create_timer(0.5).timeout
	_check(p.health == p.max_health, "shrine heals")
	_check(level.resume_checkpoint == "summit_shrine", "shrine is the checkpoint")
	level.resume_checkpoint = ""

	print("VERIFY_RIDGE_DONE fails=", _fails)
	quit(1 if _fails > 0 else 0)


func _walk(p, dir: int, x: float, timeout: float) -> bool:
	Input.action_release("move_left" if dir > 0 else "move_right")
	Input.action_press("move_right" if dir > 0 else "move_left")
	var t := 0.0
	while (p.global_position.x < x if dir > 0 else p.global_position.x > x):
		await physics_frame
		t += 1.0 / 60.0
		if t > timeout:
			return false
	return true


func _jump(p, dir: int, hold: float, double := false) -> bool:
	Input.action_release("move_left" if dir > 0 else "move_right")
	Input.action_press("move_right" if dir > 0 else "move_left")
	Input.action_press("jump")
	var t := 0.0
	var left_ground := false
	while t < 3.0:
		await physics_frame
		t += 1.0 / 60.0
		if t > hold:
			Input.action_release("jump")
		if double and left_ground and p.velocity.y > -40.0:
			double = false
			Input.action_release("jump")
			await physics_frame
			Input.action_press("jump")
			hold = t + 0.45
		if not p.is_on_floor():
			left_ground = true
		elif left_ground and t > 0.12:
			return true
	return false


func _release_all() -> void:
	for a in ["move_left", "move_right", "jump"]:
		Input.action_release(a)


func _shot(name: String) -> void:
	if _shots == "":
		return
	await process_frame
	root.get_texture().get_image().save_png(_shots.path_join(name + ".png"))
