extends SceneTree

## Renders every clip of a rig to PNG frames for review (then tools/rig_gif.py makes GIFs).
## Run: Godot_v4.3-stable_win64.exe --path . -s res://tools/capture_rig.gd -- <out_folder> [rig_script]

const ZOOM := 3.0
const FPS := 30.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://rig"
	var rig_path: String = args[1] if args.size() > 1 else "res://scripts/rig/ronin_rig.gd"
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)

	var bg := ColorRect.new()
	bg.color = Color(0.36, 0.38, 0.46)
	bg.size = Vector2(1280, 720)
	root.add_child(bg)
	var ground := ColorRect.new()
	ground.color = Color(0.24, 0.25, 0.3)
	ground.position = Vector2(0, 380)
	ground.size = Vector2(1280, 340)
	root.add_child(ground)

	var rig = load(rig_path).new()
	rig.position = Vector2(250, 380)
	rig.scale = Vector2(ZOOM, ZOOM)
	root.add_child(rig)
	await process_frame
	# After entering the tree: Godot re-enables _process on ready.
	rig.set_process(false)

	var plan := {"idle": 2.0, "run": 1.0, "jump": 0.6, "fall": 0.6, "swing": 0.5, "swing_2": 0.5,
		"parry": 0.4, "hurt": 0.4, "deathblow": 0.9, "dead": 1.2}
	for clip in plan:
		var name: String = clip
		var real: String = "swing" if name.begins_with("swing") else name
		rig.body_velocity = Vector2(250, 0) if real == "run" else (Vector2(0, -300) if real == "jump" else Vector2.ZERO)
		rig.play(real, true)
		var frames := int(plan[clip] * FPS)
		for f in frames:
			rig.advance(1.0 / FPS)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("%s_%03d.png" % [name, f]))
		# settle between clips
		rig.play("idle", true)
		for _i in 6:
			rig.advance(1.0 / FPS)
	print("RIG_CAPTURE_DONE")
	quit(0)
