extends SceneTree

## Screenshots the tutorial creatures (crawler, flyer) next to the hero, every animation.
## Run: Godot_v4.3-stable_win64_console.exe --path . -s res://tools/capture_creatures.gd -- <out_folder> --art=anime

const MOMENTS := [0.03, 0.1, 0.18, 0.3, 0.45, 0.62]


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	DirAccess.make_dir_recursive_absolute(out)
	var stage := Node2D.new()
	root.add_child(stage)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.08, 0.13)
	bg.size = Vector2(4000, 4000)
	bg.position = Vector2(-2000, -2000)
	stage.add_child(bg)
	var ground := ColorRect.new()
	ground.color = Color(0.03, 0.03, 0.06)
	ground.size = Vector2(4000, 400)
	ground.position = Vector2(-2000, 0)
	stage.add_child(ground)
	var cam := Camera2D.new()
	cam.position = Vector2(640, -200)
	stage.add_child(cam)
	cam.make_current()
	var hero := ArtLibrary.make_view("player")
	hero.position = Vector2(110, 0)
	stage.add_child(hero)
	var roles := {"crawler": CharacterView.ANIMS["crawler"], "flyer": CharacterView.ANIMS["flyer"]}
	for role in roles:
		var anims: Array = roles[role]
		var views := []
		for i in anims.size():
			var v := ArtLibrary.make_view(role)
			var y := 0.0 if role == "crawler" else -150.0
			v.position = Vector2(250 + i * 170, y)
			v.flip_h = i % 2 == 1  # check the mirrored side too
			stage.add_child(v)
			views.append(v)
		for k in MOMENTS.size():
			for i in anims.size():
				views[i].play(anims[i], true)
			await create_timer(MOMENTS[k]).timeout
			await process_frame
			root.get_texture().get_image().save_png(out.path_join("%s_%d.png" % [role, k]))
		for v in views:
			v.queue_free()
	print("CAPTURE_DONE")
	quit(0)
