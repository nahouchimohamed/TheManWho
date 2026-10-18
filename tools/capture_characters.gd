extends SceneTree

## Screenshots the arena with every character of an art set playing its animations.
## Run: Godot_v4.3-stable_win64_console.exe --path . -s res://tools/capture_characters.gd -- <out_folder> --art=anime

const MOMENTS := [0.05, 0.12, 0.2, 0.3, 0.45, 0.7]


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	DirAccess.make_dir_recursive_absolute(out)
	var arena = load("res://scenes/arena.tscn").instantiate()
	root.add_child(arena)
	await create_timer(1.2).timeout
	var at: Vector2 = arena.player.global_position
	root.get_texture().get_image().save_png(out.path_join("arena_start.png"))
	var roles := {"player": CharacterView.ANIMS["player"], "shade": CharacterView.ANIMS["enemy"], "boss": CharacterView.ANIMS["enemy"],
		"villager": CharacterView.ANIMS["villager"]}
	for role in roles:
		var views := []
		var anims: Array = roles[role]
		for i in anims.size():
			var v := ArtLibrary.make_view(role)
			v.position = at + Vector2(-260 + (i % 5) * 130, -140 + (i / 5) * 150)
			v.flip_h = role != "player"
			arena.add_child(v)
			views.append(v)
		for k in MOMENTS.size():
			for i in anims.size():
				views[i].play(anims[i], true)
			await create_timer(MOMENTS[k]).timeout
			arena.camera.global_position = at + Vector2(0, -100)
			await process_frame
			root.get_texture().get_image().save_png(out.path_join("%s_%d.png" % [role, k]))
		for v in views:
			v.queue_free()
	print("CAPTURE_DONE")
	quit(0)
