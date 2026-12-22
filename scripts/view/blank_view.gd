class_name BlankView
extends CharacterView

## Greybox art: a plain capsule with a facing tick. Used when an art set leaves a role
## empty, and by the "blank" set to prove gameplay runs with no art at all.

var height := 70.0
var width := 26.0
var color := Color(0.75, 0.75, 0.78)
var _anim_time := 0.0


func play(anim: StringName = &"", restart: bool = false) -> void:
	if anim != animation or restart:
		_anim_time = 0.0
	animation = anim
	queue_redraw()


func is_playing() -> bool:
	return _anim_time < 0.35


func _process(delta: float) -> void:
	_anim_time += delta * speed_scale


func _on_flip() -> void:
	queue_redraw()


func _draw() -> void:
	var f := -1.0 if flip_h else 1.0
	var h := height * (0.6 if animation in [&"dead", &"broken"] else 1.0)
	draw_rect(Rect2(-width * 0.5, -h, width, h), color)
	draw_rect(Rect2(-width * 0.5, -h, width, h), Color.BLACK, false, 2.0)
	draw_line(Vector2(0, -h * 0.8), Vector2(f * width, -h * 0.8), Color.BLACK, 3.0)
	draw_string(ThemeDB.fallback_font, Vector2(-width, -h - 6), String(animation), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.BLACK)
