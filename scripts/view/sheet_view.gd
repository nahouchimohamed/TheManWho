class_name SheetView
extends CharacterView

## Classic art: frame animation from a sprite sheet. Configured entirely from
## data/art_set.cfg, so new sheets can be dropped in without code.

var _sprite: AnimatedSprite2D


## settings: sheet, frame_w, frame_h, fps, offset_y, scale, anims {name: [frames]},
## speeds {name: fps}, loops {name: bool}
func setup(settings: Dictionary) -> void:
	_sprite = AnimatedSprite2D.new()
	add_child(_sprite)
	var tex: Texture2D = load(settings["sheet"])
	_sprite.sprite_frames = SpriteFramesUtil.from_sheet(tex, int(settings.get("frame_w", 128)),
		int(settings.get("frame_h", 128)), settings["anims"], float(settings.get("fps", 10.0)))
	for a in settings.get("speeds", {}):
		_sprite.sprite_frames.set_animation_speed(a, float(settings["speeds"][a]))
	for a in settings.get("loops", {}):
		_sprite.sprite_frames.set_animation_loop(a, bool(settings["loops"][a]))
	_sprite.offset = Vector2(0, float(settings.get("offset_y", -64.0)))
	var sc := float(settings.get("scale", 1.0))
	_sprite.scale = Vector2(sc, sc)
	_sprite.animation_finished.connect(func (): animation_finished.emit())


func play(anim: StringName = &"", restart: bool = false) -> void:
	animation = anim
	if _sprite == null or not _sprite.sprite_frames.has_animation(anim):
		return
	if restart or _sprite.animation != anim or not _sprite.is_playing():
		_sprite.play(anim)
		if restart:
			_sprite.frame = 0


func is_playing() -> bool:
	return _sprite != null and _sprite.is_playing()


func _on_flip() -> void:
	if _sprite:
		_sprite.flip_h = flip_h
