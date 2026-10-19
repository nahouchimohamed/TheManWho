extends SceneTree

## Deathblows, the power bar, the scythe and the life drain, played on the Ridge.
## Run: godot --path . -s res://tools/verify_powers.gd [-- shots=<folder>]

var _fails := 0
var _shots := ""
var _level
var _p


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


func _shot(name: String) -> void:
	if _shots == "":
		return
	await process_frame
	root.get_texture().get_image().save_png(_shots.path_join(name + ".png"))


func _place(at: Vector2) -> void:
	_p.reset_moves()
	_p.global_position = at
	_p.velocity = Vector2.ZERO
	_level.camera.global_position = at + Vector2(0, -120)
	await _frames(30)


## A fresh enemy beside him. Built by path so this script compiles before the autoloads.
func _spawn(kind: String, at: Vector2) -> Node:
	var foe: Node
	if kind == "crawler":
		foe = load("res://scripts/crawler.gd").new()
		foe.patrol = Vector2(at.x - 2, at.x + 2)
	elif kind == "flyer":
		foe = load("res://scripts/flyer.gd").new()
	else:
		foe = load("res://scenes/enemy.tscn").instantiate()
	_level.enemies_root.add_child(foe)
	foe.global_position = at
	if kind == "shade" or kind == "boss":
		foe.configure(kind == "boss", kind)
	foe.setup(_p)
	foe.set_physics_process(false)  # held still, so the test decides what happens
	return foe


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			_shots = a.substr(6)
	change_scene_to_file("res://scenes/ridge.tscn")
	await create_timer(1.6).timeout
	_level = current_scene
	_p = _level.player
	for e in _level._enemies:
		e.queue_free()
	_level._enemies.clear()

	# Every kind: deathblow from both sides, three different finishers, never a repeat.
	for kind in ["shade", "boss", "crawler", "flyer"]:
		var seen := {}
		var last := ""
		var repeated := false
		var broken_body := false
		var missed := 0
		for i in 12:
			var side := 1.0 if i % 2 == 0 else -1.0
			await _place(Vector2(600, 400))
			var y := 340.0 if kind == "flyer" else 400.0
			var foe = _spawn(kind, Vector2(600 + side * 60, y))
			if kind == "boss":
				foe.health = foe.max_health * 0.4  # the lethal second blow
			await _frames(2)
			_p.set_deathblow_target(foe)
			foe.is_posture_broken = true
			_p.set_deathblow_target(foe)
			await _tap("deathblow")
			var name: String = _p.finisher.get("name", "")
			seen[name] = true
			repeated = repeated or name == last
			last = name
			if i < 3:
				await _frames(int(float(_p.finisher["hit"]) * 60.0) + 2)
				await _shot("%s_%d" % [kind, i])
			await _frames(75)
			if not foe.is_dead:
				missed += 1
			broken_body = broken_body or _p.scale != Vector2.ONE or absf(_p.rotation) > 0.01
			foe.queue_free()
			await _frames(2)
		_check(seen.size() == 3, "%s: all three finishers used (%s)" % [kind, ", ".join(seen.keys())])
		_check(not repeated, "%s: never the same one twice in a row" % kind)
		_check(missed == 0, "%s: every deathblow kills (%d missed)" % [kind, missed])
		_check(not broken_body, "%s: he is never left mirrored" % kind)
	await _place(Vector2(600, 400))
	for dir in ["move_left", "move_right"]:
		Input.action_press(dir)
		await _frames(12)
		Input.action_release(dir)
		var want_left: bool = dir == "move_left"
		_check(_p.sprite.flip_h == want_left and _p.scale == Vector2.ONE, "after deathblows he faces %s" % dir.trim_prefix("move_"))

	# Power fills from hits.
	_p.power = 0.0
	await _place(Vector2(600, 400))
	_p.facing = 1
	var dummy = _spawn("shade", Vector2(648, 400))
	dummy.max_health = 999.0
	dummy.health = 999.0
	await _frames(3)
	await _tap("attack")
	await _frames(30)
	_check(_p.power > 0.0, "hitting fills the bar (%.0f)" % _p.power)
	await _tap("scythe")
	_check(_p.scythe_left <= 0.0, "no scythe until the bar is full")

	# Scythe: transform, three-hit combo, air spin, then back to the katana.
	_p.power = 100.0
	dummy.max_posture = 9999.0
	await _tap("scythe")
	await _frames(28)
	await _shot("transform")
	await _frames(70)
	_check(_p.scythe_left > 0.0 and String(_p.sprite.animation).begins_with("s_"), "R turns the katana into a scythe")
	await _shot("scythe_idle")
	var other = _spawn("shade", Vector2(690, 400))
	other.max_health = 999.0
	other.health = 999.0
	await _frames(3)
	var used := []
	var before: float = dummy.health
	var far_before: float = other.health
	for i in 3:
		await _tap("attack")
		used.append(String(_p.sprite.animation))
		await _frames(7)
		await _shot("scythe_%d" % i)
		await _frames(22)
	_check(used == ["s_swing1", "s_swing2", "s_swing3"], "three-hit combo (%s)" % ", ".join(used))
	_check(dummy.health < before and other.health < far_before, "its longer reach cuts both enemies")
	await _tap("jump")
	await _frames(8)
	await _tap("attack")
	await _frames(8)
	_check(String(_p.sprite.animation) == "s_spin", "spinning slash in the air")
	await _shot("scythe_spin")
	await _frames(60)
	_p.scythe_left = 0.05
	await _frames(20)
	_check(_p.scythe_left <= 0.0 and _p.power == 0.0 and not String(_p.sprite.animation).begins_with("s_"), "the scythe runs out")

	# Life drain.
	await _place(Vector2(600, 400))
	_p.power = 100.0
	_p.health = 40.0
	var boss = _spawn("boss", Vector2(500, 400))
	boss.health = 10.0
	await _frames(3)
	var hp: float = dummy.health
	await _tap("drain")
	await _frames(42)
	await _shot("drain_glove")
	await _frames(70)
	await _shot("drain_pull")
	await _frames(60)
	_check(dummy.health < hp, "drain takes their life (%.0f)" % (hp - dummy.health))
	_check(_p.health > 40.0, "and heals him (hp %.0f)" % _p.health)
	_check(not boss.is_dead and boss.health >= 1.0, "it cannot kill the boss (hp %.1f)" % boss.health)
	_check(_p.power == 50.0, "drain costs half the bar")
	_check(_p.state == _p.State.IDLE, "control returns after the drain")

	print("VERIFY_POWERS_DONE fails=", _fails)
	quit(1 if _fails > 0 else 0)
