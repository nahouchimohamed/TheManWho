extends SceneTree

## Combat checks for the Ridge creatures with the real player: strikes kill a crawler,
## a flyer dives and hurts, a parried dive breaks the flyer and a deathblow kills it.
## Run: Godot_v4.3-stable_win64_console.exe --headless --path . -s res://tools/verify_ridge_combat.gd

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		_fails += 1


func _initialize() -> void:
	change_scene_to_file("res://scenes/ridge.tscn")
	await create_timer(1.6).timeout
	var level = current_scene
	var p = level.player
	var crawler: Crawler = null
	var flyer: Flyer = null
	for e in level._enemies:
		if e is Crawler and crawler == null:
			crawler = e
		elif e is Flyer and flyer == null:
			flyer = e
		else:
			e.queue_free()
	# 1) Strike a crawler on the high ledge until it dies.
	p.global_position = Vector2(1900, 244)
	crawler.global_position = Vector2(1960, 244)
	crawler.patrol = Vector2(1955, 1965)
	p.facing = 1
	await create_timer(0.4).timeout
	var swings := 0
	while is_instance_valid(crawler) and not crawler.is_dead and swings < 8:
		p.global_position.x = crawler.global_position.x - 40.0
		p.facing = 1
		Input.action_press("attack")
		await physics_frame
		Input.action_release("attack")
		await create_timer(0.45).timeout
		swings += 1
	_check(is_instance_valid(crawler) == false or crawler.is_dead, "crawler dies to strikes (%d swings)" % swings)
	# 2) A flyer notices, telegraphs and dives into the player.
	var hp: float = p.health
	p.global_position = Vector2(3200, 494)
	flyer.global_position = Vector2(3330, 380)
	flyer.home = flyer.global_position
	var saw := {}
	var t := 0.0
	while t < 5.0 and p.health == hp:
		await physics_frame
		t += 1.0 / 60.0
		saw[flyer.mode] = true
	_check(saw.has(Flyer.Mode.TELEGRAPH) and saw.has(Flyer.Mode.DIVE), "flyer telegraphs then dives")
	_check(p.health < hp, "an undodged dive hurts (hp %.0f -> %.0f)" % [hp, p.health])
	# 3) Parry the next dive: it breaks, then a deathblow kills it.
	await create_timer(0.4).timeout
	t = 0.0
	var parried := false
	while t < 8.0 and not flyer.is_posture_broken:
		await physics_frame
		t += 1.0 / 60.0
		if flyer.mode == Flyer.Mode.DIVE and flyer.global_position.distance_to(p.global_position + Vector2(0, -26)) < 110.0 and not parried:
			p.facing = 1 if flyer.global_position.x > p.global_position.x else -1
			Input.action_press("deflect")
			await physics_frame
			Input.action_release("deflect")
			parried = true
		elif flyer.mode != Flyer.Mode.DIVE:
			parried = false
	_check(flyer.is_posture_broken, "a parried dive breaks the flyer")
	_check(p.can_deathblow, "deathblow offered on the broken flyer")
	await create_timer(0.3).timeout
	Input.action_press("deathblow")
	await physics_frame
	Input.action_release("deathblow")
	await create_timer(1.0).timeout
	_check(not is_instance_valid(flyer) or flyer.is_dead, "deathblow kills the flyer")
	print("VERIFY_RIDGE_COMBAT_DONE fails=", _fails)
	quit(1 if _fails > 0 else 0)
