extends SceneTree
func _initialize() -> void:
	var t = load("res://scenes/title.tscn")
	var c = load("res://scenes/credits.tscn")
	if t == null or c == null:
		push_error("title/credits load fail")
		quit(1)
		return
	var n = t.instantiate()
	root.add_child(n)
	await process_frame
	print("TITLE_OK")
	quit(0)
