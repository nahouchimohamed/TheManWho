class_name RigBase
extends CharacterView

## Shared cutout-rig engine: poses are dictionaries of joint values; animations are
## keyframed poses (or procedural cycles) sampled every frame at full frame rate and
## cross-faded on change. Subclasses define BASE pose, clips, and _draw the parts.
## As a CharacterView it plugs into gameplay through the art set (data/art_set.cfg).

const BLEND_TIME := 0.06
const SPRING_ZETA := 0.62

var _time: float = 0.0
var _playing: bool = false
var _pose: Dictionary = {}
var _blend_from: Dictionary = {}
var _blend_t: float = 1.0
var _variant: int = 0
var _clips: Dictionary = {}
var _vel: Dictionary = {}


func _ready() -> void:
	_pose = base_pose().duplicate()
	_clips = clips()


## Override: neutral pose with every joint key.
func base_pose() -> Dictionary:
	return {}


## Override: clip name -> {"length": float, "loop": bool, "keys": [[t, pose, ease], ...]}
## or {"loop": true, "procedural": true} for cycles computed in procedural_pose().
func clips() -> Dictionary:
	return {}


## Override: spring stiffness (rad/s) per pose key; 0 = follow the pose exactly.
func spring_omega(_key: String) -> float:
	return 0.0


## Override to swap a clip for a variant (e.g. alternate slashes).
func resolve_clip(clip: StringName) -> StringName:
	return clip


## Override for procedural clips (idle, run).
func procedural_pose(_clip: StringName, _t: float) -> Dictionary:
	return {}


func play(clip: StringName = &"", restart: bool = false) -> void:
	if clip == &"":
		clip = animation
	if clip == animation and _playing and not restart:
		return
	if clip == animation and restart:
		_variant += 1
	_blend_from = _pose.duplicate()
	_blend_t = 0.0
	animation = clip
	_time = 0.0
	_playing = true


func is_playing() -> bool:
	return _playing


func _on_flip() -> void:
	queue_redraw()


func variant() -> int:
	return _variant


func clip_time() -> float:
	return _time


func _process(delta: float) -> void:
	advance(delta)


## Step the rig by delta seconds (also used by capture tools for fixed steps).
func advance(delta: float) -> void:
	var parent := get_parent()
	if parent is CharacterBody2D:
		body_velocity = parent.velocity
	var resolved := resolve_clip(animation)
	var c: Dictionary = _clips.get(resolved, {})
	if _playing:
		_time += delta
		if not c.get("loop", false) and _time >= float(c.get("length", 0.0)):
			_time = float(c.get("length", 0.0))
			_playing = false
			animation_finished.emit()
	var target := _sample(c, resolved)
	_blend_t = minf(1.0, _blend_t + delta / BLEND_TIME)
	var k := _smooth(_blend_t)
	# Each joint chases its goal through a slightly under-damped spring: motion eases in,
	# overshoots a touch and settles, and joints with lower stiffness trail the others
	# (hips lead, then chest, arms, head), which reads as one body moving, not hinges.
	var steps := maxi(1, ceili(delta * 120.0))
	var h := delta / steps
	for key in target:
		var from: float = _blend_from.get(key, target[key])
		var goal := lerpf(from, target[key], k)
		var w := spring_omega(key)
		if w <= 0.0 or not _pose.has(key):
			_pose[key] = goal
			continue
		var x: float = _pose[key]
		var v: float = _vel.get(key, 0.0)
		for _i in steps:
			v += (w * w * (goal - x) - 2.0 * SPRING_ZETA * w * v) * h
			x += v * h
		_pose[key] = x
		_vel[key] = v
	_simulate(delta)
	if _on_screen():
		queue_redraw()


## Only redraw while near the visible screen: off-screen characters cost nothing.
func _on_screen() -> bool:
	if not is_inside_tree():
		return true
	var vp := get_viewport()
	if vp == null:
		return true
	var screen := get_global_transform_with_canvas().origin
	var size := vp.get_visible_rect().size
	return screen.x > -250.0 and screen.x < size.x + 250.0 and screen.y > -300.0 and screen.y < size.y + 300.0


## Override for secondary motion (cloth, scarf).
func _simulate(_delta: float) -> void:
	pass


func _sample(c: Dictionary, resolved: StringName) -> Dictionary:
	var base := base_pose()
	if c.is_empty():
		return base
	if c.get("procedural", false):
		return _merge(base, procedural_pose(resolved, _time))
	var keys: Array = c["keys"]
	if keys.size() == 1:
		return _merge(base, keys[0][1])
	var t := _time
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if t <= float(b[0]) or i == keys.size() - 2:
			var span := maxf(0.0001, float(b[0]) - float(a[0]))
			var u := clampf((t - float(a[0])) / span, 0.0, 1.0)
			var ease_name: String = b[2] if b.size() > 2 else "smooth"
			u = _ease(u, ease_name)
			var pa := _merge(base, a[1])
			var pb := _merge(base, b[1])
			var out := {}
			for key in pa:
				out[key] = lerpf(pa[key], pb.get(key, pa[key]), u)
			return out
	return _merge(base, keys[-1][1])


static func _merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate()
	for k in over:
		out[k] = over[k]
	return out


static func _smooth(u: float) -> float:
	return u * u * (3.0 - 2.0 * u)


static func _ease(u: float, kind: String) -> float:
	match kind:
		"out":
			return 1.0 - pow(1.0 - u, 3.0)
		"in":
			return u * u * u
		"linear":
			return u
		"snap":
			return 1.0 - pow(1.0 - u, 5.0)
		_:
			return _smooth(u)


func p(key: String) -> float:
	return float(_pose.get(key, 0.0))
