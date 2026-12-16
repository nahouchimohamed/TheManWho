extends Control

## Menu background as a looping video. Put a Theora clip at VIDEO_PATH (make one with
## tools/make_title_video.py). Without it the FALLBACK painted screen is shown instead.

const VIDEO_PATH := "res://assets/video/title.ogv"
const FALLBACK := "res://scripts/art/title_sword.gd"
const VIDEO_RATIO := 16.0 / 9.0
## Darkening behind the menu text on the left: opacity at the screen edge, and how far it reaches.
const SHADE_ALPHA := 0.45
const SHADE_WIDTH := 0.45


func _ready() -> void:
	var stream: VideoStream = load(VIDEO_PATH) if ResourceLoader.exists(VIDEO_PATH) else null
	if stream == null:
		_fill(load(FALLBACK).new(), self)
		return
	var cover := AspectRatioContainer.new()
	cover.ratio = VIDEO_RATIO
	cover.stretch_mode = AspectRatioContainer.STRETCH_COVER
	_fill(cover, self)
	var player := VideoStreamPlayer.new()
	player.stream = stream
	player.expand = true
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.add_child(player)
	player.finished.connect(player.play)
	player.play()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.02, 0.02, 0.08, SHADE_ALPHA))
	grad.set_color(1, Color(0.02, 0.02, 0.08, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	var shade := TextureRect.new()
	shade.texture = tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fill(shade, self)
	shade.anchor_right = SHADE_WIDTH


func _fill(c: Control, parent: Control) -> void:
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
