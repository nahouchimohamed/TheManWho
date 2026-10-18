extends SceneTree

## Windowed preview of The Ridge's level art (no gameplay): builds the art from
## data/levels/ridge.json, draws white 20x48 markers where the player can stand, and
## saves screenshots along the level, then after "gate_open" and "shrine_rest".
## Example:
##   Godot --path . --resolution 1920x1080 -s res://tools/capture_ridge_art.gd -- C:/tmp/shots --art=anime
## Add --clean for shots without markers.

var _cam: Camera2D
var _art: LevelArt
var _layout: Dictionary


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = "user://"
	var art_set := "anime"
	var markers := true
	for a in args:
		if a.begins_with("--art="):
			art_set = a.substr(6)
		elif a == "--clean":
			markers = false
		elif not a.begins_with("--"):
			out = a
	DirAccess.make_dir_recursive_absolute(out)
	_layout = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/ridge.json"))
	var cfg := ConfigFile.new()
	cfg.load("res://data/art_set.cfg")
	var path: String = str(cfg.get_value(art_set, "level_ridge", "res://scripts/art/ridge_anime.gd"))

	var world := Node2D.new()
	world.name = "World"
	root.add_child(world)
	_cam = Camera2D.new()
	_cam.name = "Camera2D"
	_cam.zoom = Vector2(1.1, 1.1)
	var b: Array = _layout["bounds"]
	_cam.limit_left = int(b[0])
	_cam.limit_top = int(b[1])
	_cam.limit_right = int(b[2])
	_cam.limit_bottom = int(b[3]) - 120
	world.add_child(_cam)
	await process_frame
	_cam.make_current()
	_art = load(path).new()
	_art.name = "LevelArt"
	world.add_child(_art)
	world.move_child(_art, 0)
	_art.build(world, _layout)
	if markers:
		_add_markers(world)

	var xs := [160, 900, 1500, 2300, 3100, 3500, 4000, 4750, 5300, 6100, 6800, 7200]
	for x in xs:
		await _shot(float(x), out.path_join("ridge_%04d.png" % x))
	# Events.
	await _shot(6700.0, out.path_join("gate_closed.png"))
	_art.event(&"gate_open", {"id": "warden_gate"})
	await create_timer(0.3).timeout
	await _save(out.path_join("gate_opening.png"))
	await create_timer(1.0).timeout
	await _save(out.path_join("gate_open.png"))
	await _shot(5260.0, out.path_join("shrine_before.png"))
	_art.event(&"shrine_rest", {"id": "summit_shrine"})
	_art.event(&"checkpoint", {"id": "summit_shrine"})
	await create_timer(0.2).timeout
	await _save(out.path_join("shrine_flare.png"))
	await create_timer(1.8).timeout
	await _save(out.path_join("shrine_lit.png"))
	_art.event(&"checkpoint", {"id": "edge"})
	quit(0)


func _floor_at(x: float) -> float:
	for s in _layout["solids"]:
		var r: Array = s["rect"]
		if not s.get("floating", false) and x >= r[0] and x < r[0] + r[2]:
			return float(r[1])
	return 400.0


func _shot(x: float, file: String) -> void:
	_cam.position = Vector2(x, _floor_at(x) - 120.0)
	for k in 4:
		await process_frame
	await create_timer(0.25).timeout
	await _save(file)


func _marker(parent: Node, foot: Vector2, col: Color = Color.WHITE) -> void:
	var m := ColorRect.new()
	m.color = col
	m.size = Vector2(20, 48)
	m.position = foot - Vector2(10, 48)
	m.z_index = 2
	parent.add_child(m)


func _add_markers(world: Node2D) -> void:
	var sp: Array = _layout["spawn"]
	_marker(world, Vector2(sp[0], sp[1]), Color(0.6, 1.0, 0.6))
	for s in _layout["solids"]:
		var r: Array = s["rect"]
		var x0 := maxf(float(r[0]), -90.0)
		_marker(world, Vector2(x0 + 14.0, r[1]))
		_marker(world, Vector2(float(r[0]) + r[2] - 14.0, r[1]))
	for h in _layout["hazards"]:
		var r: Array = h["rect"]
		var outline := Line2D.new()
		outline.points = PackedVector2Array([Vector2(r[0], r[1]), Vector2(r[0] + r[2], r[1]), Vector2(r[0] + r[2], r[1] + r[3]), Vector2(r[0], r[1] + r[3]), Vector2(r[0], r[1])])
		outline.width = 1.0
		outline.default_color = Color(1, 1, 0, 0.7)
		outline.z_index = 3
		world.add_child(outline)


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(file)
