extends SceneTree

## Windowed run: saves screenshots of the title screen to the folder given after "--".
## Example: Godot --path . -s res://tools/capture_title.gd -- C:/tmp/shots --art=anime

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	var title = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	await create_timer(2.6).timeout
	root.get_texture().get_image().save_png(out.path_join("title.png"))
	await create_timer(1.3).timeout
	root.get_texture().get_image().save_png(out.path_join("title_b.png"))
	quit(0)
