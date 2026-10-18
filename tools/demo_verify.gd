extends SceneTree
func _initialize() -> void:
	var arena_ps = load("res://scenes/arena.tscn")
	if arena_ps == null:
		push_error("arena load fail")
		quit(1)
		return
	var arena = arena_ps.instantiate()
	root.add_child(arena)
	await process_frame
	await process_frame
	await process_frame
	var enemies = arena.get_node("Enemies").get_children()
	print("DEMO_OK enemies=", enemies.size(), " zoom=", arena.camera.zoom, " frame=", arena.player.FRAME)
	var bosses = 0
	for e in enemies:
		if e.is_boss:
			bosses += 1
	print("bosses=", bosses, " trash=", enemies.size() - bosses)
	quit(0)
