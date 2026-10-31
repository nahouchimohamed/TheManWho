class_name TimeCtl
extends RefCounted

## The one place that sets Engine.time_scale, so a hit freeze, the weapon wheel and the
## sandbox's slow motion never undo each other. The slowest request wins.

static var _asks := {}


static func hold(who: StringName, scale: float) -> void:
	_asks[who] = scale
	_apply()


static func release(who: StringName) -> void:
	_asks.erase(who)
	_apply()


static func reset() -> void:
	_asks.clear()
	_apply()


static func _apply() -> void:
	var s := 1.0
	for v in _asks.values():
		s = minf(s, float(v))
	Engine.time_scale = s
