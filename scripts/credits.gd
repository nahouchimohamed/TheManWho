extends Control

@onready var fade: ColorRect = $Fade
@onready var letterbox_top: ColorRect = $LetterboxTop
@onready var letterbox_bottom: ColorRect = $LetterboxBottom
@onready var title_label: Label = $Center/TitleLabel
@onready var line_label: Label = $Center/LineLabel
@onready var continue_label: Label = $ContinueLabel

var _can_continue: bool = false


func _ready() -> void:
	Engine.time_scale = 1.0
	var ui_theme := ArtLibrary.ui_theme()
	if ui_theme:
		_apply_theme(ui_theme)
	continue_label.visible = false
	continue_label.text = "Press E or click to return"
	title_label.text = GameState.BASE_TITLE
	title_label.modulate.a = 0.0
	line_label.modulate.a = 0.0
	fade.modulate.a = 1.0
	_play_cinematic()


## Art-set theme (ArtLibrary.ui_theme()): themed fonts and outline, navy backdrop.
## The cinematic, its text and colours are unchanged.
func _apply_theme(t: Theme) -> void:
	theme = t
	if t.has_color(&"background", &"CreditsColors"):
		$Background.color = t.get_color(&"background", &"CreditsColors")
	if t.has_color(&"letterbox", &"CreditsColors"):
		letterbox_top.color = t.get_color(&"letterbox", &"CreditsColors")
		letterbox_bottom.color = letterbox_top.color
	if t.has_font(&"font", &"TitleLabel"):
		title_label.add_theme_font_override("font", t.get_font(&"font", &"TitleLabel"))
	title_label.add_theme_constant_override("outline_size", 8)


func _play_cinematic() -> void:
	var data: Dictionary = GameState.ending_data()
	var lines: Array = data["lines"].duplicate()
	if GameState.is_parry_master():
		lines.append(GameState.PARRY_MASTER_LINE)
	var kanji := _make_kanji(str(data["kanji"]), data["color"])

	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 0.28, 1.6)
	tw.parallel().tween_property(letterbox_top, "offset_bottom", 100.0, 1.4).from(0.0)
	tw.parallel().tween_property(letterbox_bottom, "offset_top", -100.0, 1.4).from(0.0)

	for line in lines:
		tw.tween_callback(func (): line_label.text = line)
		tw.tween_property(line_label, "modulate:a", 1.0, 1.1)
		tw.tween_interval(1.9)
		tw.tween_property(line_label, "modulate:a", 0.0, 0.75)

	# Title morph: the base title, then the name this run earned.
	tw.tween_callback(func ():
		title_label.text = GameState.BASE_TITLE
		title_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.8))
		title_label.add_theme_font_size_override("font_size", 52)
	)
	tw.tween_property(title_label, "modulate:a", 1.0, 1.3)
	tw.tween_interval(1.6)
	tw.tween_property(title_label, "modulate:a", 0.0, 0.85)
	tw.tween_interval(0.25)
	tw.tween_callback(func ():
		title_label.text = GameState.resolved_title
		title_label.add_theme_color_override("font_color", data["color"])
		title_label.add_theme_font_size_override("font_size", 44)
	)
	tw.tween_property(kanji, "modulate:a", 0.22, 1.6)
	tw.parallel().tween_property(title_label, "modulate:a", 1.0, 1.6)
	tw.tween_interval(1.3)

	tw.tween_callback(func ():
		line_label.text = "Ending — " + GameState.resolved_title
		line_label.add_theme_color_override("font_color", Color(0.7, 0.64, 0.58))
	)
	tw.tween_property(line_label, "modulate:a", 1.0, 1.1)
	tw.tween_interval(1.8)

	tw.tween_callback(func ():
		_can_continue = true
		continue_label.visible = true
		continue_label.modulate.a = 0.0
		create_tween().tween_property(continue_label, "modulate:a", 1.0, 0.9)
	)


func _make_kanji(glyph: String, tint: Color) -> Label:
	var k := Label.new()
	k.text = glyph
	k.add_theme_font_override("font", LevelDressing.brush_font())
	k.add_theme_font_size_override("font_size", 420)
	k.add_theme_color_override("font_color", tint.lightened(0.3))
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	k.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	k.set_anchors_preset(Control.PRESET_FULL_RECT)
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	k.modulate.a = 0.0
	add_child(k)
	move_child(k, 1)
	return k


func _unhandled_input(event: InputEvent) -> void:
	if not _can_continue:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("attack") or event.is_action_pressed("jump") or event.is_action_pressed("deathblow"):
		_can_continue = false
		var tw := create_tween()
		tw.tween_property(fade, "modulate:a", 1.0, 0.7)
		tw.tween_callback(func (): GameState.go_to_title())
