extends SceneTree

## Headless check: every choice path resolves to its ending and title.
## Run: Godot_v4.3-stable_win64_console.exe --headless --path . -s res://tools/verify_endings.gd

var _fails := 0


func _check(cond: bool, msg: String) -> void:
	print(("PASS " if cond else "FAIL ") + msg)
	if not cond:
		_fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	var gs = root.get_node("GameState")

	# 1) Pure rule table.
	var cases := [
		[{"saved_villager": true, "spared_boss": true}, "kept_his_word"],
		[{"saved_villager": false, "spared_boss": true}, "lost_it_all"],
		[{"saved_villager": true, "boss_executed": true, "took_blade": true}, "became_the_blade"],
		[{"saved_villager": false, "boss_executed": true, "took_blade": true}, "became_the_blade"],
		[{"saved_villager": true, "boss_executed": true}, "walked_away"],
	]
	for c in cases:
		gs.reset_run()
		for k in c[0]:
			gs.record_choice(k, c[0][k])
		var got: String = gs.resolve_ending()
		gs.set_ending(got)
		_check(got == c[1], "rules %s -> %s (%s)" % [c[0], got, gs.resolved_title])

	# 2) Play the arena: save villager, spare boss, walk through torii.
	await _play(gs, true, "spare", false, "kept_his_word")
	# 3) Let the villager die, execute boss, take blade.
	await _play(gs, false, "execute", true, "became_the_blade")
	# 4) Save villager, execute, walk away.
	await _play(gs, true, "execute", false, "walked_away")
	# 5) Villager dies, spare boss.
	await _play(gs, false, "spare", false, "lost_it_all")

	print("VERIFY_DONE fails=", _fails)
	quit(1 if _fails > 0 else 0)


func _play(gs, save_villager: bool, boss_choice: String, take_blade: bool, expect: String) -> void:
	gs.reset_run()
	var arena = load("res://scenes/arena.tscn").instantiate()
	root.add_child(arena)
	await create_timer(1.2).timeout
	if not ("player" in arena):
		_check(false, "%s: arena script failed to load" % expect)
		arena.queue_free()
		return
	var p = arena.player
	p.global_position.x = 1200.0
	await _frames(3)
	_check(arena.beat == arena.Beat.AMBUSH, "%s: ambush starts" % expect)

	if save_villager:
		arena._captor.take_damage(999.0)
	else:
		arena._ambush_left = 0.01
		await create_timer(1.2).timeout
		arena._captor.take_damage(999.0)
	await _frames(3)
	_check(gs.get_flag("saved_villager") == save_villager, "%s: villager saved=%s" % [expect, save_villager])
	_check(ally_dead(arena) != save_villager, "%s: villager alive matches" % expect)

	for e in arena._path_enemies:
		if is_instance_valid(e) and not e.is_dead:
			e.take_damage(999.0)
	await _frames(3)
	_check(arena.beat == arena.Beat.BOSS, "%s: boss beat" % expect)

	var boss = arena._boss
	p.global_position.x = boss.global_position.x - 60.0
	boss.take_damage(boss.max_health * 0.6)
	boss.add_posture(9999.0)
	await _frames(2)
	_check(boss.is_final_deathblow() and boss.is_posture_broken, "%s: final break" % expect)

	if boss_choice == "spare":
		var ev := InputEventAction.new()
		ev.action = "spare"
		ev.pressed = true
		arena._unhandled_input(ev)
	else:
		boss.receive_deathblow()
	await _frames(3)
	_check(arena.beat == arena.Beat.FORK, "%s: fork reached" % expect)

	if take_blade:
		_check(is_instance_valid(arena._blade_pickup), "%s: blade dropped" % expect)
		gs.record_choice("took_blade", true)
		arena._finish_run(0.01)
	else:
		p.global_position.x = arena.TORII_X + 5.0
		await _frames(3)
	_check(arena._finishing, "%s: run finishing" % expect)
	var got: String = gs.resolve_ending()
	gs.set_ending(got)
	_check(got == expect, "%s: resolved %s -> \"%s\"" % [expect, got, gs.resolved_title])
	arena.set_process(false)
	arena.queue_free()
	await _frames(2)


func ally_dead(arena) -> bool:
	return arena.ally.is_dead
