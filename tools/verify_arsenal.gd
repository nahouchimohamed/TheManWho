extends SceneTree

## Every weapon and new move, in the sandbox with real inputs.
## Run: godot --headless --path . -s res://tools/verify_arsenal.gd
## Windowed with `-- shots=<folder>` to also save pictures.

var _fails := 0
var _shots := ""
var box
var p


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _release() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "jump", "attack", "heal"]:
		Input.action_release(a)


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


func _shot(label: String) -> void:
	if _shots != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_shots.path_join(label + ".png"))


## A clean yard with him at x 500 facing right.
func _reset(weapon: String) -> void:
	_release()
	box.clear_dummies()
	p.reset_moves()
	p.global_position = Vector2(500, 402)
	p.velocity = Vector2.ZERO
	p.facing = 1
	await _frames(20)
	p.aim_at = Vector2.INF
	p.set_weapon(weapon)
	p._combo_left = 0.0
	await _frames(20)


## A dummy that takes anything, `dx` ahead of him.
func _dummy(type: String, dx: float, y := 400.0) -> Node:
	var foe = box.spawn_dummy(type, p.global_position.x + dx, y)
	foe.max_health = 999.0
	foe.health = 999.0
	foe.max_posture = 9999.0
	await _frames(12)
	return foe


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			_shots = a.substr(6)
	change_scene_to_file("res://scenes/sandbox.tscn")
	await create_timer(1.6).timeout
	box = current_scene
	p = box.player
	var lib = load("res://scripts/moves/move_library.gd")

	_check(lib.wheel().map(func (w): return w["id"]) == ["katana", "spear", "bow", "daggers"], "the wheel lists the weapons (the chain is its own button)")

	# Melee combos.
	for row in [["katana", ["swing", "swing_b", "k_3"], 60.0], ["spear", ["sp_1", "sp_2", "sp_3"], 100.0], ["daggers", ["dg_1", "dg_2", "dg_3"], 50.0]]:
		await _reset(row[0])
		_check(p.weapon == row[0], "%s in hand" % row[0])
		var foe = await _dummy("shade", row[2])
		var used := []
		var before: float = foe.health
		var hits := 0
		for i in 3:
			foe.global_position = Vector2(p.global_position.x + row[2], foe.global_position.y)
			await _frames(1)
			var hp: float = foe.health
			await _tap("attack")
			used.append(String(p.sprite.animation))
			await _frames(10)
			await _shot("%s_%d" % [row[0], i])
			await _frames(14)
			hits += 1 if foe.health < hp else 0
		_check(used == row[1], "%s combo %s" % [row[0], ", ".join(used)])
		_check(hits == 3 and foe.health < before, "%s: all three land (%d)" % [row[0], hits])

	# Up strike reaches overhead.
	await _reset("katana")
	var high = await _dummy("flyer", 16.0, 372.0)
	high.set_physics_process(false)
	high.global_position = p.global_position + Vector2(16, -96)
	await _frames(2)
	Input.action_press("move_up")
	await _tap("attack")
	await _frames(9)
	await _shot("up")
	Input.action_release("move_up")
	_check(high.health < 999.0, "up strike hits above him")

	# Down strike bounces: off a dummy, then off thorns.
	for thing in ["dummy", "thorns"]:
		await _reset("katana")
		if thing == "dummy":
			await _dummy("crawler", 14.0)
			p.global_position += Vector2(0, -90)
		else:
			p.global_position = Vector2(-100, 348)
		p.velocity = Vector2.ZERO
		await _frames(2)
		Input.action_press("move_down")
		await _tap("attack")
		var up := false
		for i in 24:
			await physics_frame
			if p.velocity.y < -250.0:
				up = true
				break
		await _shot("pogo_" + thing)
		_check(up, "down strike bounces off %s" % thing)
		Input.action_release("move_down")

	# Dash strike and parry counter.
	await _reset("katana")
	await _tap("dash")
	await _frames(10)
	await _tap("attack")
	_check(String(p.sprite.animation) == "k_dash", "strike out of a dash (%s)" % p.sprite.animation)
	await _reset("katana")
	var foe = await _dummy("shade", 60.0)
	await _tap("deflect")
	p.receive_enemy_attack(foe, 10.0, 10.0)
	await _tap("attack")
	_check(String(p.sprite.animation) == "k_counter", "strike after a parry is the counter (%s)" % p.sprite.animation)

	# Cancels: jump out of a cut.
	await _reset("katana")
	await _tap("attack")
	await _frames(13)
	await _tap("jump")
	await _frames(4)
	_check(not p.is_on_floor() and p.velocity.y < 0.0, "jump cancels a cut")

	# Katana heavy: hold into the stance, let go to dash through.
	await _reset("katana")
	var mark = await _dummy("shade", 120.0)
	var hx0: float = p.global_position.x
	Input.action_press("attack")
	await create_timer(0.75).timeout
	_check(p.state == p.State.HOLD and String(p.sprite.animation) == "k_heavy_hold", "holding strike sinks him into the katana stance (%s)" % p.sprite.animation)
	await _shot("katana_hold")
	Input.action_release("attack")
	await _frames(9)
	await _shot("katana_heavy")
	await _frames(40)
	_check(mark.health < 999.0 - 30.0 and p.global_position.x > mark.global_position.x, "letting go draws and cuts straight through (%.0f damage)" % (999.0 - mark.health))
	_check(p.global_position.x - hx0 < 260.0, "and he stops just past (%.0f px)" % (p.global_position.x - hx0))

	# Dagger heavy: a crouch, then a blink forward cutting many times.
	await _reset("daggers")
	var dm = await _dummy("shade", 120.0)
	Input.action_press("attack")
	await create_timer(0.75).timeout
	_check(String(p.sprite.animation) == "dg_heavy_hold", "holding strike crouches him with both daggers (%s)" % p.sprite.animation)
	await _shot("dagger_hold")
	Input.action_release("attack")
	await _frames(14)
	await _shot("dagger_heavy")
	await _frames(40)
	_check(999.0 - dm.health >= 24.0, "the flurry cuts again and again (%.0f damage)" % (999.0 - dm.health))
	await _reset("daggers")
	var dv = await _dummy("shade", 60.0)
	dv.max_health = 45.0
	dv.health = 45.0
	dv.max_posture = 50.0
	dv.add_posture(50.0)
	await _tap("jump")
	await _frames(10)
	await _tap("deathblow")
	_check(String(p.sprite.animation) == "dg_finisher_air", "a dagger deathblow from the air (%s)" % p.sprite.animation)
	await _frames(90)

	# Spear charge.
	await _reset("spear")
	var far = await _dummy("shade", 170.0)
	Input.action_press("attack")
	await _frames(50)
	Input.action_release("attack")
	await _frames(3)
	_check(String(p.sprite.animation) == "sp_charge", "holding strike charges the spear (%s)" % p.sprite.animation)
	await _frames(8)
	await _shot("spear_charge")

	# Bow heavy: hold past full draw, the arrow passes through two foes.
	await _reset("bow")
	var t1 = await _dummy("shade", 140.0)
	var t2 = await _dummy("shade", 220.0)
	var eye: Vector2 = p.global_position + Vector2(0, -46)
	p.aim_at = eye + ((t1.global_position + t2.global_position) * 0.5 + Vector2(0, -16) - eye) * 4.0  # through both bodies
	Input.action_press("attack")
	await create_timer(1.2).timeout
	await _shot("bow_heavy_draw")
	Input.action_release("attack")
	await _frames(6)
	await _shot("bow_heavy")
	await _frames(30)
	_check(999.0 - t1.health >= 30.0 and 999.0 - t2.health >= 30.0, "a full held shot pierces both (%.0f, %.0f)" % [999.0 - t1.health, 999.0 - t2.health])
	# Bow counter: strike right after a parry swings the bow, no aiming.
	await _reset("bow")
	var bf = await _dummy("shade", 60.0)
	await _tap("deflect")
	p.receive_enemy_attack(bf, 10.0, 10.0)
	await _tap("attack")
	_check(String(p.sprite.animation) == "bw_counter", "a bow strike after a parry is its counter (%s)" % p.sprite.animation)
	await _frames(40)

	# Bow: an arrow flies and hits; up aim; arrows run out and come back.
	await _reset("bow")
	var target = await _dummy("shade", 260.0)
	var had: int = p.arrows
	p.aim_at = Vector2(target.global_position.x, p.global_position.y - 40.0)  # the mouse, in a real game
	Input.action_press("attack")
	await _frames(40)
	await _shot("bow_draw")
	Input.action_release("attack")
	await _frames(5)
	await _shot("bow_arrow")
	await _frames(40)
	_check(target.health < 999.0, "an arrow hits at range (%.0f damage)" % (999.0 - target.health))
	_check(p.arrows == had - 1, "and costs one arrow")
	p.aim_at = p.global_position + Vector2(10, -400)
	Input.action_press("attack")
	await _frames(20)
	_check(String(p.sprite.animation) == "bw_aim_u", "the bow follows the mouse upward (%s)" % p.sprite.animation)
	await _shot("bow_up")
	Input.action_release("attack")
	await _frames(30)
	p.arrows = 0
	await _tap("attack")
	_check(p.state == p.State.IDLE, "no arrows, no shot")

	# The chain (Q): toward the aim point, whatever is in hand.
	await _reset("spear")
	p.global_position = Vector2(560, 394)
	await _frames(10)
	p.aim_at = Vector2(700, 170)
	await _tap("chain")
	var top := 999.0
	for i in 50:
		await physics_frame
		top = minf(top, p.global_position.y)
	await _shot("chain_ring")
	_check(top < 200.0, "the chain hauls him up to a ring (highest %.0f)" % top)
	await _reset("katana")
	p.global_position = Vector2(1400, 394)
	await _frames(10)
	p.aim_at = Vector2(1600, 250)
	await _tap("chain")
	await _frames(30)
	await _shot("chain_wall")
	_check(String(p.sprite.animation).ends_with("wall_cling") and not p.is_on_floor(), "it hooks a wall and he clings (%s)" % p.sprite.animation)
	await _tap("jump")
	await _frames(8)
	_check(p.velocity.x < -200.0 and p.velocity.y < 0.0, "and jumps off it")
	await _frames(60)
	await _reset("bow")
	p.global_position = Vector2(300, 394)
	var bug = await _dummy("crawler", 250.0)
	var gap: float = absf(bug.global_position.x - p.global_position.x)
	p.aim_at = bug.global_position + Vector2(0, -10)
	await _tap("chain")
	await _frames(40)
	_check(absf(bug.global_position.x - p.global_position.x) < gap - 120.0, "it drags a crawler in (%.0f -> %.0f)" % [gap, absf(bug.global_position.x - p.global_position.x)])
	p.aim_at = Vector2.INF

	# Swapping mid-cut flows into the new weapon; tap swaps back.
	await _reset("katana")
	await _tap("attack")
	await _frames(8)
	p.set_weapon("spear")
	await _frames(7)
	_check(p.weapon == "spear" and String(p.sprite.animation) == "sp_2", "swapping mid-cut carries the combo into the spear")
	await _frames(40)
	await _tap("swap")
	await _frames(4)
	_check(p.weapon == "katana", "tap swap goes back (%s)" % p.weapon)
	Input.action_press("swap")
	await create_timer(0.45, true, false, true).timeout
	_check(p._wheel.is_open() and Engine.time_scale < 0.5, "holding swap opens the wheel and slows time")
	Input.action_press("move_down")
	await _frames(3)
	await _shot("wheel")
	Input.action_release("swap")
	Input.action_release("move_down")
	await create_timer(0.2, true, false, true).timeout
	_check(p.weapon == "bow" and Engine.time_scale == 1.0, "letting go takes the chosen weapon (%s)" % p.weapon)

	# Heal.
	await _reset("katana")
	p.health = 45.0
	Input.action_press("heal")
	await _frames(30)
	await _shot("heal")
	await _frames(45)
	Input.action_release("heal")
	_check(p.health > 70.0, "holding heal closes wounds (%.0f)" % p.health)

	# Each weapon's own deathblow, and the two special ones.
	for row in [["katana", "f_"], ["spear", "sp_finisher"], ["bow", "bw_finisher"], ["air", "f_air"], ["parry", "f_counter"]]:
		var weapon: String = row[0] if row[0] in ["katana", "spear", "bow", "chain"] else "katana"
		await _reset(weapon)
		var victim = await _dummy("shade", 70.0)
		victim.max_health = 45.0
		victim.health = 45.0
		victim.max_posture = 50.0
		victim.add_posture(50.0)
		await _frames(3)
		if row[0] == "air":
			await _tap("jump")
			await _frames(10)
		if row[0] == "parry":
			p._counter_left = 0.3
		await _tap("deathblow")
		var clip := String(p.sprite.animation)
		await _frames(int(float(p.finisher.get("hit", 0.4)) * 60.0))
		await _shot("finish_" + row[0])
		await _frames(100)
		_check(clip.begins_with(row[1]) and victim.health <= 0.0, "%s deathblow (%s)" % [row[0], clip])

	# Reach, parry mashing and mercy.
	await _reset("katana")
	var distant = await _dummy("shade", 600.0)
	distant.max_posture = 50.0
	distant.add_posture(50.0)
	await _frames(4)
	_check(not p.can_deathblow, "no deathblow from across the yard")
	var near = await _dummy("shade", 60.0)
	near.max_posture = 50.0
	near.add_posture(50.0)
	var other = await _dummy("shade", -60.0)
	other.max_posture = 50.0
	other.add_posture(50.0)
	other.recover_posture()
	await _frames(4)
	_check(p.can_deathblow, "one enemy recovering leaves the other's deathblow")
	await _reset("katana")
	for i in 4:
		await _tap("deflect")
		await _frames(14)
	await _tap("deflect")
	await _frames(14)
	_check(p.state == p.State.DEFLECT and not p.is_deflecting(), "mashing parry shrinks its window")
	await _reset("katana")
	var brute = await _dummy("shade", 40.0)
	var x0: float = p.global_position.x
	p.receive_enemy_attack(brute, 5.0, 5.0)
	await _frames(12)
	_check(x0 - p.global_position.x > 15.0, "a hit throws him back (%.0f px)" % (x0 - p.global_position.x))
	var hp: float = p.health
	p.receive_enemy_attack(brute, 5.0, 5.0)
	_check(p.health == hp, "and nothing more lands for a moment")

	# The spear's own counter and air deathblow.
	await _reset("spear")
	var sfoe = await _dummy("shade", 70.0)
	await _tap("deflect")
	p.receive_enemy_attack(sfoe, 10.0, 10.0)
	await _tap("attack")
	_check(String(p.sprite.animation) == "sp_counter", "a spear strike after a parry is its counter (%s)" % p.sprite.animation)
	await _reset("spear")
	var sv = await _dummy("shade", 70.0)
	sv.max_health = 45.0
	sv.health = 45.0
	sv.max_posture = 50.0
	sv.add_posture(50.0)
	await _tap("jump")
	await _frames(10)
	await _tap("deathblow")
	_check(String(p.sprite.animation) == "sp_plunge", "a spear deathblow from the air is the impale (%s)" % p.sprite.animation)
	await _frames(int(0.4 * 60.0))
	await _shot("finish_spear_air")
	await _frames(80)

	# Ultimates: a full bar on R, one per weapon.
	for row in [["katana", "k_ult", 160.0], ["spear", "sp_ult", 70.0], ["bow", "bw_ult", 200.0], ["daggers", "dg_ult", 160.0]]:
		await _reset(row[0])
		var uf = await _dummy("shade", row[2])
		uf.global_position.x = p.global_position.x + row[2]
		p.aim_at = uf.global_position
		p.power = p.POWER_MAX
		await _tap("ultimate")
		_check(String(p.sprite.animation) == row[1], "%s ultimate plays its own move (%s)" % [row[0], p.sprite.animation])
		await create_timer(0.6).timeout
		await _shot("ult_" + row[0])
		await create_timer(1.0).timeout
		_check(999.0 - uf.health >= 30.0, "and it lands (%.0f damage)" % (999.0 - uf.health))
	# The shadow scythe comes from any weapon, the hand first.
	await _reset("spear")
	p.power = p.POWER_MAX
	await _tap("scythe")
	_check(p.scythe_left > 0.0 and String(p.sprite.animation) == "transform", "G summons the scythe with the spear in hand (%s)" % p.sprite.animation)
	await create_timer(0.3).timeout
	await _shot("scythe_summon")
	await create_timer(1.2).timeout
	p.scythe_left = 0.0
	await _frames(4)
	# Powers in the air hold him up until they are done.
	await _reset("katana")
	await _dummy("shade", 120.0)
	await _tap("jump")
	await _frames(12)
	var air_y: float = p.global_position.y
	await _tap("drain")
	await create_timer(1.0).timeout
	_check(p.state == p.State.ABILITY and absf(p.global_position.y - air_y) < 30.0, "drain cast in the air hangs there (moved %.0f px)" % (p.global_position.y - air_y))
	await create_timer(2.2).timeout

	# The snap: a circle of slow time until he snaps again.
	await _reset("katana")
	var slow = await _dummy("shade", 140.0)
	var lone = await _dummy("crawler", 600.0)
	await _tap("snap")
	_check(String(p.sprite.animation) == "snap", "Z snaps his fingers (%s)" % p.sprite.animation)
	await create_timer(0.5).timeout
	await _shot("snap_circle")
	_check(slow.time_scale < 0.5, "a foe in the circle is slowed (%.2f)" % slow.time_scale)
	_check(lone.time_scale > 0.99, "one outside it is not")
	await _tap("snap")
	await _frames(3)
	_check(slow.time_scale > 0.99, "snapping again lets time run")

	# A move switched off is not used; a weapon switched off leaves the wheel.
	await _reset("katana")
	lib.toggle("moves", "katana_2")
	lib.toggle("weapons", "bow")
	await _tap("attack")
	await _frames(14)
	await _tap("attack")
	await _frames(1)
	_check(String(p.sprite.animation) == "k_3", "a switched-off cut drops out of the combo (%s)" % p.sprite.animation)
	_check(lib.wheel().size() == 3, "a switched-off weapon leaves the wheel")
	lib.toggle("moves", "katana_2")
	lib.toggle("weapons", "bow")

	print("VERIFY_ARSENAL_DONE fails=", _fails)
	quit(1 if _fails > 0 else 0)
