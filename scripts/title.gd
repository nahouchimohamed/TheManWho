extends Control

## Title screen: menu only. The picture behind it comes from the art set
## (screen_title in data/art_set.cfg).

const PAPER := Color(0.95, 0.94, 0.9)
const DIM := Color(0.72, 0.71, 0.68)
const RED := Color(0.8, 0.16, 0.12)

var _starting: bool = false
var _items: Array[Label] = []
var _focus := 0
var _marks: Array[Control] = []
var _bright := PAPER
var _dim := DIM
var _accent := RED

@onready var fade: ColorRect = $Fade
@onready var title_label: Label = $Menu/Title


func _ready() -> void:
	var art := ArtLibrary.make_screen_art("title")
	add_child(art)
	move_child(art, 0)

	var font := LevelDressing.brush_font()
	title_label.text = GameState.BASE_TITLE
	var ui_theme := ArtLibrary.ui_theme()
	if ui_theme:
		_apply_theme(ui_theme)
	else:
		title_label.add_theme_font_override("font", font)
		$Menu/Subtitle.add_theme_font_override("font", font)
	$Seal/Glyph.add_theme_font_override("font", font)
	for item in [$Menu/Items/Begin, $Menu/Items/Sandbox, $Menu/Items/Quit]:
		if not ui_theme:
			item.add_theme_font_override("font", font)
		_items.append(item)
		var mark := ColorRect.new()
		mark.color = _accent
		mark.size = Vector2(0, 3)
		mark.position = Vector2(0, 34)
		item.add_child(mark)
		_marks.append(mark)
		item.mouse_filter = Control.MOUSE_FILTER_STOP
		item.mouse_entered.connect(_set_focus.bind(_items.size() - 1))
		item.gui_input.connect(_on_item_input.bind(_items.size() - 1))
	_set_focus.call_deferred(0)
	_place_seal.call_deferred()

	fade.modulate.a = 1.0
	create_tween().tween_property(fade, "modulate:a", 0.0, 1.4)
	# Menu fades in a beat after the picture.
	$Menu.modulate.a = 0.0
	$Seal.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_interval(0.6)
	tw.tween_property($Menu, "modulate:a", 1.0, 1.0)
	tw.parallel().tween_property($Seal, "modulate:a", 1.0, 1.0)


## Art-set theme (ArtLibrary.ui_theme()): fonts, colours and sizes come from the theme
## instead of the scene's built-in overrides. Menu behaviour is unchanged.
func _apply_theme(t: Theme) -> void:
	theme = t
	var styled := {
		title_label: &"TitleLabel",
		$Menu/Subtitle: &"SubtitleLabel",
		$Menu/Items/Begin: &"MenuItem",
		$Menu/Items/Sandbox: &"MenuItem",
		$Menu/Items/Quit: &"MenuItem",
		$Controls: &"HintLabel",
	}
	for label: Label in styled:
		label.theme_type_variation = styled[label]
		for c in ["font_color", "font_shadow_color", "font_outline_color"]:
			label.remove_theme_color_override(c)
		label.remove_theme_font_size_override("font_size")
		label.remove_theme_constant_override("shadow_offset_x")
		label.remove_theme_constant_override("shadow_offset_y")
	if t.has_color(&"font_focus_color", &"MenuItem"):
		_bright = t.get_color(&"font_focus_color", &"MenuItem")
	if t.has_color(&"font_color", &"MenuItem"):
		_dim = t.get_color(&"font_color", &"MenuItem")
	if t.has_color(&"accent_color", &"MenuItem"):
		_accent = t.get_color(&"accent_color", &"MenuItem")
	if t.has_color(&"fade", &"TitleColors"):
		fade.color = t.get_color(&"fade", &"TitleColors")


## Red seal stamped just after the title text, whatever font the system provides.
func _place_seal() -> void:
	var f := title_label.get_theme_font("font")
	var w := f.get_string_size(title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_label.get_theme_font_size("font_size")).x
	$Seal.position = $Menu.position + title_label.position + Vector2(w + 22.0, 18.0)


func _set_focus(i: int) -> void:
	_focus = i
	for k in _items.size():
		var on := k == i
		_items[k].add_theme_color_override("font_color", _bright if on else _dim)
		var w := _items[k].size.x if on else 0.0
		create_tween().tween_property(_marks[k], "size:x", maxf(w, 0.0), 0.18)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _on_item_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_activate(i)


func _activate(i: int) -> void:
	if _starting:
		return
	if i == 2:
		get_tree().quit()
		return
	_starting = true
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 1.0, 0.6)
	tw.tween_callback(func ():
		if i == 1:
			GameState.go_to_sandbox()
		else:
			GameState.go_to_ridge())


func _unhandled_input(event: InputEvent) -> void:
	if _starting:
		return
	if event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
		_set_focus(posmod(_focus + (1 if event.is_action_pressed("ui_down") else -1), _items.size()))
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("attack"):
		_activate(_focus)
