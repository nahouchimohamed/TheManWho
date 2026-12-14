extends SceneTree

## Windowed run: saves a screenshot at each level beat to the folder given after "--".

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	var arena = load("res://scenes/arena.tscn").instantiate()
	root.add_child(arena)
	await create_timer(1.3).timeout
	for x in [300.0, 1200.0, 1950.0, 2460.0, 2700.0]:
		arena.player.global_position.x = x
		arena.camera.global_position = arena.player.global_position + arena.CAM_OFFSET
		await create_timer(0.6).timeout
		var img := root.get_texture().get_image()
		img.save_png(out.path_join("beat_%d.png" % int(x)))
	arena.queue_free()
	await process_frame
	GameState_set_credits()
	await create_timer(21.0).timeout
	root.get_texture().get_image().save_png(out.path_join("credits.png"))
	quit(0)


func GameState_set_credits() -> void:
	var gs = root.get_node("GameState")
	gs.record_choice("saved_villager", true)
	gs.record_choice("spared_boss", true)
	gs.set_ending(gs.resolve_ending())
	var c = load("res://scenes/credits.tscn").instantiate()
	root.add_child(c)
