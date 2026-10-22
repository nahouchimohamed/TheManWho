extends SceneTree

## The practice yard: dummies stand still, power stays full, deathblows work, they return.
## Windowed with `-- shots=<folder>` to also save pictures.

var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	_run()


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


func _shot(label: String) -> void:
	if shots != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots + "/" + label + ".png")


func _run() -> void:
	change_scene_to_file("res://scenes/sandbox.tscn")
	await _frames(100)
	var box = current_scene
	var player = box.player
	var foes: Array = box.enemies_root.get_children()
	_check(foes.size() == 3, "three dummies to start")
	var spots := foes.map(func (f): return f.global_position.x)
	await _frames(240)
	var still := true
	for i in 3:
		still = still and absf(foes[i].global_position.x - spots[i]) < 4.0
	_check(still and player.health == player.max_health, "dummies stand still and do no harm")
	_check(player.power == player.POWER_MAX, "power is full without earning it")

	await _tap("scythe")
	await _frames(200)
	_check(player.scythe_left > player.SCYTHE_TIME - 0.1, "the scythe stays")
	await _shot("scythe_idle")
	Input.action_press("move_right")
	await _frames(14)
	await _shot("scythe_run")
	Input.action_release("move_right")
	await _frames(30)
	await _tap("scythe")
	await _frames(10)
	_check(player.scythe_left == 0.0 and player.power == player.POWER_MAX, "R again puts it away")

	for type in ["shade", "crawler", "flyer", "boss"]:
		box.clear_dummies()
		await _frames(5)
		player.global_position = Vector2(500, 394)
		var foe = box.spawn_dummy(type, 570.0)
		await _frames(40)
		box.break_nearest()
		await _frames(3)
		if type in ["flyer", "boss"]:
			await _frames(30)
			if type == "flyer":
				var up: float = 400.0 - foe.global_position.y
				_check(absf(up - 52.0) < 14.0, "stunned flyer hangs at sword height (%d px up)" % int(up))
		await _tap("deathblow")
		if type in ["flyer", "boss"]:
			await _frames(16 if type == "flyer" else 38)
			await _shot(type + "_blow")
			await _frames(80)
		else:
			await _frames(110)
		_check(not is_instance_valid(foe) or foe.is_dead or foe.health < foe.max_health, "%s: break, then deathblow" % type)
	box.clear_dummies()
	await _frames(5)
	var victim = box.spawn_dummy("shade", 600.0)
	victim.take_damage(999.0)
	await _frames(180)
	var alive: Array = box.enemies_root.get_children().filter(func (f): return not f.is_dead)
	_check(alive.size() == 1, "a fallen dummy comes back")
	box.set_fight_back(true)
	player.global_position = Vector2(alive[0].global_position.x - 60.0, 394)
	var hp: float = player.health
	await _frames(240)
	_check(player.health < hp, "fighting back, it hits him")
	print("VERIFY_SANDBOX_DONE fails=%d" % fails)
	quit()
