class_name Cine
extends CanvasLayer

## A short close-up: the camera eases in on the hero and black bars slide over the screen,
## then everything eases back. Works on whatever camera the level uses.

const BAR := 74.0
const EASE := 0.28

var _camera: Camera2D
var _subject: Node2D
var _zoom_from := Vector2.ONE
var _zoom := 1.7
var _hold := 1.0
var _t := 0.0
var _bars: Array = []


static func play(subject: Node2D, zoom: float, seconds: float) -> void:
	var camera := subject.get_viewport().get_camera_2d()
	if camera == null:
		return
	var cine := Cine.new()
	cine._camera = camera
	cine._subject = subject
	cine._zoom_from = camera.zoom
	cine._zoom = zoom
	cine._hold = maxf(0.0, seconds - EASE * 2.0)
	subject.add_child(cine)


func _ready() -> void:
	layer = 5
	process_priority = 100  # after the level has placed the camera for this frame
	for i in 2:
		var bar := ColorRect.new()
		bar.color = Color(0.01, 0.0, 0.02)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
		_bars.append(bar)


func _process(delta: float) -> void:
	_t += delta
	var total := EASE * 2.0 + _hold
	var w := smoothstep(0.0, EASE, _t) * (1.0 - smoothstep(total - EASE, total, _t))
	_camera.zoom = _zoom_from.lerp(Vector2(_zoom, _zoom), w)
	var focus := _subject.global_position + Vector2(0, -52)
	_camera.offset += (focus - _camera.global_position) * w
	var view := get_viewport().get_visible_rect().size
	for i in 2:
		var bar: ColorRect = _bars[i]
		bar.size = Vector2(view.x, BAR * w)
		bar.position = Vector2(0, 0 if i == 0 else view.y - BAR * w)
	if _t >= total:
		_camera.zoom = _zoom_from
		queue_free()
