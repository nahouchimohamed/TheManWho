extends SceneTree

## Saves the menu picture without any menu text, to use as a reference image.
## Run: Godot --path . --resolution 1920x1080 -s res://tools/capture_reference.gd -- <out.png>

func _initialize() -> void:
	var art: Control = load("res://scripts/art/title_morning.gd").new()
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(art)
	await create_timer(2.5).timeout
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit(0)
