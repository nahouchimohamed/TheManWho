extends SceneTree

## A scripted tour of the moves in the sandbox, for recording a short video:
##   godot --path . --write-movie out.avi --fixed-fps 30 -s res://tools/showcase.gd
## Then convert out.avi with ffmpeg.

var box
var p


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


func _hold(action: String, s: float) -> void:
	Input.action_press(action)
	await _wait(s)
	Input.action_release(action)


func _say(text: String) -> void:
	box.hud.show_banner(text, 2.0)


func _yard(weapon: String, foes: Array) -> void:
	box.clear_dummies()
	p.reset_moves()
	p.global_position = Vector2(420, 402)
	p.velocity = Vector2.ZERO
	p.facing = 1
	p.aim_at = Vector2.INF
	await _frames(6)
	p.set_weapon(weapon)
	for f in foes:
		var d = box.spawn_dummy(f[0], p.global_position.x + f[1])
		d.max_health = 9999.0
		d.health = 9999.0
		d.max_posture = 99999.0
	await _frames(20)


func _combo() -> void:
	for i in 3:
		await _tap("attack")
		await _wait(0.34)
	await _wait(0.3)


func _parry(foe) -> void:
	await _tap("deflect")
	p.receive_enemy_attack(foe, 10.0, 10.0)
	await _wait(0.12)
	await _tap("attack")
	await _wait(0.7)


func _ultimate() -> void:
	p.power = p.POWER_MAX
	await _tap("ultimate")
	await _wait(1.9)


func _initialize() -> void:
	change_scene_to_file("res://scenes/sandbox.tscn")
	await _wait(1.2)
	box = current_scene
	p = box.player
	box.hud.set_hint("")

	# Katana
	await _yard("katana", [["shade", 110.0], ["shade", 260.0]])
	_say("The Katana")
	await _wait(0.8)
	await _combo()
	await _parry(box.enemies_root.get_child(0))
	await _hold("attack", 0.7)  # heavy: the low draw, dashing through
	await _wait(0.9)
	p.global_position.x = 420
	p.facing = 1
	_say("Ultimate - Iai")
	await _ultimate()

	# Spear
	await _yard("spear", [["shade", 140.0], ["crawler", 240.0]])
	_say("The Spear")
	await _wait(0.8)
	await _combo()
	await _hold("attack", 0.7)
	await _wait(0.9)
	p.global_position.x = 420
	_say("Ultimate - Whirl and slam")
	box.enemies_root.get_child(0).global_position.x = 500
	await _ultimate()

	# Bow
	await _yard("bow", [["shade", 260.0], ["shade", 340.0]])
	_say("The Bow")
	await _wait(0.6)
	var foe = box.enemies_root.get_child(0)
	p.aim_at = foe.global_position + Vector2(0, -40)
	await _hold("attack", 0.7)
	await _wait(0.5)
	var eye: Vector2 = p.global_position + Vector2(0, -46)
	var mid: Vector2 = (box.enemies_root.get_child(0).global_position + box.enemies_root.get_child(1).global_position) * 0.5 + Vector2(0, -16)
	p.aim_at = eye + (mid - eye) * 4.0
	_say("Hold for a piercing shot")
	await _hold("attack", 1.25)
	await _wait(0.8)
	p.aim_at = box.enemies_root.get_child(1).global_position
	_say("Ultimate - Arrow rain")
	await _ultimate()

	# Twin daggers
	await _yard("daggers", [["shade", 90.0], ["shade", 230.0], ["flyer", 330.0]])
	_say("Twin Daggers")
	await _wait(0.8)
	await _combo()
	await _hold("attack", 0.7)  # the blink flurry
	await _wait(1.0)
	p.global_position.x = 420
	_say("Ultimate - Shadow dash")
	await _ultimate()

	# Chain and the rings
	await _yard("katana", [])
	p.global_position = Vector2(560, 402)
	_say("The Chain")
	await _wait(0.6)
	p.aim_at = Vector2(700, 170)
	await _tap("chain")
	await _wait(1.2)
	p.aim_at = Vector2(900, 110)
	await _tap("chain")
	await _wait(1.4)
	p.aim_at = Vector2.INF
	await _wait(0.8)

	# The snap
	await _yard("katana", [["shade", 120.0], ["crawler", 200.0]])
	box.set_fight_back(true)
	_say("Snap - time slows")
	await _wait(0.5)
	await _tap("snap")
	await _wait(1.0)
	await _combo()
	await _wait(0.6)
	await _tap("snap")
	box.set_fight_back(false)
	await _wait(0.6)

	# The shadow scythe
	await _yard("spear", [["shade", 140.0], ["shade", 240.0]])
	_say("The Shadow Scythe")
	p.power = p.POWER_MAX
	await _tap("scythe")
	await _wait(1.5)
	await _combo()
	await _wait(1.0)
	quit()
