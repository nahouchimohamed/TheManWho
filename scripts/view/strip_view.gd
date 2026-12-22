class_name StripView
extends CharacterView

## A character drawn from a folder of frame sheets described by a manifest.json.
## To give a character a new look, replace its folder (assets/characters/<name>/):
## no code changes. Manifest format (all sizes in sheet pixels):
##
##   "frame":   {"right": [w, h], "left": [w, h]}  size of one frame for each side
##   "anchor":  {"right": [x, y], ...}             the point between the feet, inside a frame
##   "scale":   0.69                               sheet pixels -> world pixels
##                                                 (an anim may override frame, anchor, scale)
##   "sides":   ["right", "left"]                  folders present; a missing side is mirrored
##   "anims":   {"idle": {"frames": 48, "columns": 8, "fps": 16.8, "loop": true}, ...}
##              each one is <side>/<name>.png (+ optional <side>/<name>_zones.png)
##   "aliases": {"walk": "run"}                    a game animation drawn with another sheet
##   "alternate": {"swing": ["swing", "swing_b"]}  sheets used in turn each time it plays
##   "sounds":  {"run": [[0, "footstep"], [8, "footstep"]]}  sound effects played on frames
##   "zones":   {"jacket": {"id": 1, "color": [r, g, b], "ref": [r, g, b]}, ...}
##              recolourable clothing; *_zones.png red channel = id * 40
##   "light":   {"rim": [r,g,b,a], "rim_width": 2, "dir": [x,y], "lift": [r,g,b], "gain": 1.2}
##              an edge of moonlight and a lift, so dark clothes still read at night
##
## Recolour clothing with set_zone_color("jacket", Color(...)); clear_zone_colors() resets.

const PALETTE_SHADER := preload("res://assets/shaders/palette_zones.gdshader")
const MAX_ZONES := 8
## Used when an art folder lacks a sheet, so older or partial art still works.
const FALLBACKS := {"double_jump": "jump", "hang": "fall", "climb": "jump", "dash": "run"}

var _dir := ""
var _m: Dictionary = {}
var _spr: Sprite2D
var _mat: ShaderMaterial
var _tex := {}  # "side/name" -> Texture2D (null when missing)
var _sheet := ""  # sheet currently shown
var _time := 0.0
var _playing := false
var _turn := {}  # alternate counters
var _colors := {}
var _last_frame := -1


## Returns false when the manifest cannot be used.
func setup(manifest_path: String) -> bool:
	var text := FileAccess.get_file_as_string(manifest_path)
	var data = JSON.parse_string(text) if text != "" else null
	if not data is Dictionary or not data.has("anims"):
		push_warning("StripView: cannot read %s" % manifest_path)
		return false
	_m = data
	_dir = manifest_path.get_base_dir()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_spr = Sprite2D.new()
	_spr.centered = false
	var s := float(_m.get("scale", 1.0))
	_spr.scale = Vector2(s, s)
	_mat = ShaderMaterial.new()
	_mat.shader = PALETTE_SHADER
	_spr.material = _mat
	add_child(_spr)
	_apply_light()
	_apply_colors()
	play(&"idle")
	return true


func play(anim: StringName = &"", restart: bool = false) -> void:
	var starting := anim != animation or restart or not _playing
	animation = anim
	if not starting:
		return
	var name := String(_m.get("aliases", {}).get(String(anim), String(anim)))
	if not _m["anims"].has(name):
		name = FALLBACKS.get(name, name)
	var alt: Array = _m.get("alternate", {}).get(name, [])
	if not alt.is_empty():
		var n: int = _turn.get(name, 0)
		_turn[name] = n + 1
		name = alt[n % alt.size()]
	_sheet = name
	_time = 0.0
	_last_frame = -1
	_playing = _m["anims"].has(name)
	_show()


func is_playing() -> bool:
	return _playing


func has_anim(anim: String) -> bool:
	return _m.get("anims", {}).has(String(_m.get("aliases", {}).get(anim, anim)))


func set_zone_color(zone: String, color: Color) -> void:
	_colors[zone] = color
	_apply_colors()


func clear_zone_colors() -> void:
	_colors.clear()
	_apply_colors()


func _process(delta: float) -> void:
	if not _playing:
		return
	_time += delta * speed_scale
	var a: Dictionary = _m["anims"][_sheet]
	var length := float(a["frames"]) / float(a["fps"])
	if not a.get("loop", false) and _time >= length:
		_time = length
		_playing = false
		_show()
		animation_finished.emit()
		return
	_show()


func snapshot() -> Node2D:
	if _spr == null or not _spr.visible:
		return null
	var copy := Sprite2D.new()
	for key in ["texture", "hframes", "vframes", "frame", "centered", "offset", "flip_h", "scale", "texture_filter"]:
		copy.set(key, _spr.get(key))
	return copy


func _on_flip() -> void:
	_show()


func _side() -> String:
	var want := "left" if flip_h else "right"
	return want if want in _m.get("sides", ["right"]) else "right"


func _texture(key: String) -> Texture2D:
	if not _tex.has(key):
		var path := _dir.path_join(key + ".png")
		_tex[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex[key]


func _show() -> void:
	if _spr == null or not _m["anims"].has(_sheet):
		return
	var a: Dictionary = _m["anims"][_sheet]
	var side := _side()
	var mirrored := flip_h and side == "right"
	var tex := _texture(side + "/" + _sheet)
	if tex == null:
		_spr.visible = false
		return
	_spr.visible = true
	if _spr.texture != tex:
		_spr.texture = tex
		_spr.hframes = int(a["columns"])
		_spr.vframes = ceili(float(a["frames"]) / float(a["columns"]))
		var zones := _texture(side + "/" + _sheet + "_zones")
		_mat.set_shader_parameter("zones", zones)
		_mat.set_shader_parameter("has_zones", zones != null)
	var frames := int(a["frames"])
	var f := int(_time * float(a["fps"]))
	f = f % frames if a.get("loop", false) else mini(f, frames - 1)
	_spr.frame = f
	if f != _last_frame:
		_last_frame = f
		_frame_sounds(f)
	# A clip may bring its own frame size, anchor and scale.
	var frame_of = a.get("frame", _m["frame"])
	var anchor_of = a.get("anchor", _m["anchor"])
	var size: Array = frame_of[side] if frame_of is Dictionary else frame_of
	var anchor: Array = anchor_of[side] if anchor_of is Dictionary else anchor_of
	var s := float(a.get("scale", _m.get("scale", 1.0)))
	_spr.scale = Vector2(s, s)
	if _spr.flip_h != mirrored:
		_spr.flip_h = mirrored
		_apply_light()
	var ax := float(size[0]) - float(anchor[0]) if mirrored else float(anchor[0])
	_spr.offset = -Vector2(ax, float(anchor[1]))


func _apply_light() -> void:
	var l: Dictionary = _m.get("light", {})
	if l.is_empty():
		return
	var d: Array = l.get("dir", [0, -1])
	# Flipping mirrors the sheet, so the light's side flips with it to stay put in the world.
	_mat.set_shader_parameter("light_dir", Vector2(float(d[0]) * (-1.0 if _spr.flip_h else 1.0), float(d[1])).normalized())
	var r: Array = l.get("rim", [1, 1, 1, 0])
	_mat.set_shader_parameter("rim_color", Color(r[0], r[1], r[2], r[3]))
	_mat.set_shader_parameter("rim_width", float(l.get("rim_width", 2.0)))
	var lf: Array = l.get("lift", [0, 0, 0])
	_mat.set_shader_parameter("lift", Vector3(lf[0], lf[1], lf[2]))
	_mat.set_shader_parameter("gain", float(l.get("gain", 1.0)))


func _apply_colors() -> void:
	if _mat == null:
		return
	var tints := PackedColorArray()
	var refs := PackedFloat32Array()
	tints.resize(MAX_ZONES)
	refs.resize(MAX_ZONES)
	for zone in _m.get("zones", {}):
		var z: Dictionary = _m["zones"][zone]
		var i := int(z["id"])
		if i <= 0 or i >= MAX_ZONES:
			continue
		var ref: Array = z.get("ref", z["color"])
		refs[i] = (0.299 * float(ref[0]) + 0.587 * float(ref[1]) + 0.114 * float(ref[2])) / 255.0
		if _colors.has(zone):
			tints[i] = Color(_colors[zone], 1.0)
		else:
			tints[i] = Color(0, 0, 0, 0)  # alpha 0: keep the drawn colour
	_mat.set_shader_parameter("tints", tints)
	_mat.set_shader_parameter("ref_lum", refs)


func _frame_sounds(f: int) -> void:
	for ev in _m.get("sounds", {}).get(_sheet, []):
		if int(ev[0]) == f and is_inside_tree() and is_visible_in_tree():
			var sfx := get_node_or_null("/root/SFX")
			if sfx:
				sfx.play(String(ev[1]), randf_range(0.92, 1.08))
