extends CanvasLayer

## Tap "swap" for the last weapon. Hold it: time slows, point with the mouse (or WASD)
## and let go. The wheel lists whatever is in data/weapons, so it fills itself.

const HOLD := 0.18
const SLOW := 0.12
const RADIUS := 132.0

var player: Node
var _held := false
var _since := 0
var _open := false
var _pick := -1
var _board: Control
var _list: Array = []


func _ready() -> void:
	layer = 20
	_board = Control.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_board.visible = false
	_board.draw.connect(_paint)
	add_child(_board)


func is_open() -> bool:
	return _open


func _process(_delta: float) -> void:
	if not is_instance_valid(player) or player.is_dead or not player.is_physics_processing():
		_close()
		_held = false
		return
	if Input.is_action_just_pressed("swap"):
		_held = true
		_since = Time.get_ticks_msec()
	if not _held:
		return
	if not Input.is_action_pressed("swap"):
		if not _open:
			player.swap_back()
		elif _pick >= 0 and _pick < _list.size():
			player.set_weapon(_list[_pick]["id"])
		_close()
		_held = false
		return
	if not _open and Time.get_ticks_msec() - _since >= HOLD * 1000.0:
		_list = MoveLib.wheel()
		_open = true
		_pick = -1
		_board.visible = true
		TimeCtl.hold(&"wheel", SLOW)
		SFX.play("ui_move")
	if _open:
		var aim := Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_up", "move_down"))
		var mouse := _board.get_local_mouse_position() - _board.size * 0.5
		if aim == Vector2.ZERO and mouse.length() > 30.0:
			aim = mouse
		if aim != Vector2.ZERO and not _list.is_empty():
			var i := posmod(roundi((aim.angle() + PI / 2.0) / (TAU / _list.size())), _list.size())
			if i != _pick:
				_pick = i
				SFX.play("ui_move", 1.2)
		_board.queue_redraw()


func _close() -> void:
	if _open:
		TimeCtl.release(&"wheel")
	_open = false
	if _board:
		_board.visible = false


func _paint() -> void:
	var c := _board.size * 0.5
	var font := ThemeDB.fallback_font
	_board.draw_rect(Rect2(Vector2.ZERO, _board.size), Color(0.02, 0.02, 0.06, 0.45))
	var n := _list.size()
	for i in n:
		var mid := -PI / 2.0 + i * TAU / n
		var half := PI / n - 0.03
		var pts := PackedVector2Array()
		for k in 13:
			pts.append(c + Vector2.from_angle(mid - half + half * 2.0 * k / 12.0) * (RADIUS + 46.0))
		for k in 13:
			pts.append(c + Vector2.from_angle(mid + half - half * 2.0 * k / 12.0) * (RADIUS - 58.0))
		var w: Dictionary = _list[i]
		var tint := Color(str(w.get("color", "#ffffff")))
		var on := i == _pick
		_board.draw_colored_polygon(pts, Color(tint, 0.34) if on else Color(0.05, 0.05, 0.11, 0.85))
		pts.append(pts[0])
		_board.draw_polyline(pts, tint if on or w["id"] == player.weapon else Color(tint, 0.35), 3.0 if on else 1.5, true)
		var at := c + Vector2.from_angle(mid) * (RADIUS - 6.0)
		_icon(w["id"], at + Vector2(0, -12), tint)
		_board.draw_string(font, at + Vector2(-70, 30), str(w["name"]), HORIZONTAL_ALIGNMENT_CENTER, 140, 15, Color.WHITE if on else Color(0.8, 0.82, 0.9))
	if _pick >= 0 and _pick < n:
		_board.draw_string(font, c + Vector2(-260, RADIUS + 82), str(_list[_pick].get("note", "")), HORIZONTAL_ALIGNMENT_CENTER, 520, 15, Color(0.9, 0.92, 1.0))


func _icon(id: String, at: Vector2, tint: Color) -> void:
	var line := func (a: Vector2, b: Vector2, w: float) -> void: _board.draw_line(at + a, at + b, tint, w, true)
	match id:
		"katana":
			line.call(Vector2(-20, 14), Vector2(20, -16), 3.0)
			line.call(Vector2(-14, 2), Vector2(-4, 14), 4.0)
		"spear":
			line.call(Vector2(-22, 16), Vector2(14, -11), 3.0)
			_board.draw_colored_polygon(PackedVector2Array([at + Vector2(24, -18), at + Vector2(10, -16), at + Vector2(17, -5)]), tint)
		"bow":
			_board.draw_arc(at + Vector2(-8, 0), 20.0, -1.2, 1.2, 16, tint, 3.0, true)
			line.call(Vector2(-1, -19), Vector2(-1, 19), 1.5)
			line.call(Vector2(-14, 0), Vector2(20, 0), 2.0)
		"chain":
			_board.draw_arc(at + Vector2(6, -6), 13.0, -2.6, 0.6, 16, tint, 4.0, true)
			for i in 5:
				_board.draw_arc(at + Vector2(-20 + i * 5, 16 - i * 4), 3.0, 0, TAU, 8, tint, 1.5, true)
		_:
			_board.draw_circle(at, 9.0, tint)


func _exit_tree() -> void:
	TimeCtl.release(&"wheel")
