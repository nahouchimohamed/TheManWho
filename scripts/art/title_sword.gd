extends Control

## Dark title screen: a still picture (assets/title/dark_sword.png) with slow drifting motes.
## Replace the PNG to change the art. The earlier morning menu is title_morning.gd.

const PICTURE := "res://assets/title/dark_sword.png"


func _ready() -> void:
	var picture := TextureRect.new()
	picture.texture = load(PICTURE)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)

	var motes := CPUParticles2D.new()
	motes.position = Vector2(640, 420)
	motes.amount = 45
	motes.lifetime = 14.0
	motes.preprocess = 14.0
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = Vector2(700, 380)
	motes.direction = Vector2(-1.0, -0.25)
	motes.spread = 20.0
	motes.gravity = Vector2.ZERO
	motes.initial_velocity_min = 6.0
	motes.initial_velocity_max = 22.0
	motes.scale_amount_min = 1.0
	motes.scale_amount_max = 2.5
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(0.7, 0.8, 1.0, 0.0), Color(0.7, 0.8, 1.0, 0.55), Color(0.7, 0.8, 1.0, 0.55), Color(0.7, 0.8, 1.0, 0.0)])
	motes.color_ramp = fade
	add_child(motes)
