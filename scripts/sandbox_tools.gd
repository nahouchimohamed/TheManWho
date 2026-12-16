extends Node

## Looking closely: slow motion, freeze and step, hitboxes, and switching moves off.
## Runs even while the yard is frozen.
##
##   V  slow motion (full / 35% / 10%)    P  freeze    O  one frame on
##   H  show hitboxes                     M  moves and weapons on / off

const SPEEDS := [1.0, 0.35, 0.1]

var yard: Node
var _speed := 0
var _boxes: Node2D
var _panel: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_boxes = Node2D.new()
	_boxes.z_index = 50
	_boxes.visible = false
	_boxes.draw.connect(_draw_boxes)
	add_child(_boxes)


func _process(_delta: float) -> void:
	if _boxes.visible:
		_boxes.queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_V:
			_speed = (_speed + 1) % SPEEDS.size()
			TimeCtl.hold(&"sandbox", SPEEDS[_speed])
			yard.hud.show_banner("Speed %d%%" % roundi(SPEEDS[_speed] * 100.0), 1.0)
		KEY_P:
			get_tree().paused = not get_tree().paused
		KEY_O:
			step()
		KEY_H:
			_boxes.visible = not _boxes.visible
		KEY_M:
			toggle_panel()


## One physics frame, then frozen again.
func step() -> void:
	if _panel:
		return
	get_tree().paused = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	get_tree().paused = true


func _draw_boxes() -> void:
	var p: Node = yard.player
	if p.state == p.State.ATTACK and not p._move.is_empty():
		var elapsed: float = float(p._move["length"]) - p._state_timer
		var live: bool = elapsed >= float(p._move["active"][0]) and elapsed <= float(p._move["active"][1])
		var r: Rect2 = p._move_rect()
		_boxes.draw_rect(r, Color(1, 0.3, 0.2, 0.3 if live else 0.08))
		_boxes.draw_rect(r, Color(1, 0.4, 0.3, 0.9), false, 1.0)
	_boxes.draw_rect(Rect2(p.global_position + Vector2(-10, -42), Vector2(20, 36)), Color(0.3, 1, 0.5, 0.8), false, 1.0)
	for foe in yard.enemies_root.get_children():
		if foe is Creature:
			_boxes.draw_rect(Rect2(foe.global_position + foe.body_center - foe.body_size * 0.5, foe.body_size), Color(1, 0.9, 0.3, 0.8), false, 1.0)
		elif foe is Combatant:
			_boxes.draw_rect(Rect2(foe.global_position + Vector2(-12, -52), Vector2(24, 52)), Color(1, 0.9, 0.3, 0.8), false, 1.0)
	for h in p.hazards:
		_boxes.draw_rect(h, Color(1, 0.2, 0.8, 0.8), false, 1.0)


func toggle_panel() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
		get_tree().paused = false
		return
	get_tree().paused = true  # so clicking a box does not also swing the sword
	_panel = CanvasLayer.new()
	_panel.layer = 30
	add_child(_panel)
	var back := PanelContainer.new()
	back.position = Vector2(300, 60)
	back.size = Vector2(680, 600)
	_panel.add_child(back)
	var scroll := ScrollContainer.new()
	back.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var head := Label.new()
	head.text = "On / off for this visit (M closes). To change one for good, edit its file in data/."
	list.add_child(head)
	for kind in ["weapons", "moves", "finishers"]:
		var title := Label.new()
		title.text = "— " + kind.to_upper() + " —"
		list.add_child(title)
		var grid := GridContainer.new()
		grid.columns = 3
		list.add_child(grid)
		for id in MoveLib.all(kind):
			var box := CheckBox.new()
			box.text = str(id)
			box.custom_minimum_size = Vector2(210, 0)
			box.button_pressed = MoveLib.enabled(kind, id)
			box.focus_mode = Control.FOCUS_NONE
			box.toggled.connect(func (_on): MoveLib.toggle(kind, id))
			grid.add_child(box)


func _exit_tree() -> void:
	TimeCtl.release(&"sandbox")
	get_tree().paused = false
	MoveLib.off.clear()
