extends Ability

## A full bar on R: each weapon but the katana (which becomes the scythe, see
## scythe.gd) has one ultimate of its own. Delete this file to remove them all;
## a weapon missing from ULTS simply has none.
##   spear   - a spinning sweep that cuts all around, ending in an overhead slam
##   bow     - a volley loosed into the sky that rains down where the mouse is
##   daggers - he blinks from foe to foe, cutting each, and comes back

const Arrow := preload("res://scripts/weapons/arrow.gd")

const ULTS := {
	"spear": {"clip": "sp_ult", "time": 1.15},
	"bow": {"clip": "bw_ult", "time": 1.0},
	"daggers": {"clip": "dg_ult", "time": 1.3},
}
const SPIN := {"damage": 9.0, "posture": 14.0, "knock": [160, -60], "shake": 1.0, "stop": 0.04, "fx": "spark", "color": "#ffcf7a"}
const SLAM := {"damage": 42.0, "posture": 70.0, "knock": [380, -260], "shake": 3.2, "stop": 0.16, "fx": "vertical", "color": "#ffcf7a"}
const BLINK := {"damage": 20.0, "posture": 30.0, "knock": [60, -40], "shake": 1.4, "stop": 0.06, "fx": "line", "color": "#b99cff"}
const SPIN_REACH := 150.0
const SLAM_REACH := 190.0
const RAIN_ARROWS := 22
const RAIN_WIDTH := 150.0
const BLINK_RANGE := 380.0
const BLINK_EVERY := 0.14

var _kind := ""
var _t := 0.0
var _spin_next := 0.0
var _slammed := false
var _rain_at := Vector2.ZERO
var _rain_left := 0
var _rain_next := 0.0
var _marks: Array = []
var _home := Vector2.ZERO


func _init() -> void:
	id = "ultimate"
	action = "scythe"
	invulnerable = true


func try_start(p: Node) -> bool:
	if p.power < p.POWER_MAX or p.scythe_left > 0.0 or not ULTS.has(p.weapon):
		return false
	_kind = p.weapon
	_t = 0.0
	_slammed = false
	_spin_next = 0.12
	var u: Dictionary = ULTS[_kind]
	var clip := str(u["clip"])
	p.sprite.play(clip if p.sprite.has_anim(clip) else p._art("parry"), true)
	p.velocity = Vector2.ZERO
	p.spend_power(p.POWER_MAX)
	SFX.play("transform", 1.2)
	match _kind:
		"bow":
			_rain_at = p.aim_point()
			_rain_left = RAIN_ARROWS
			_rain_next = 0.38
			Cine.play(p, 1.2, 0.5)
		"daggers":
			_home = p.global_position
			_marks = _foes_near(p, BLINK_RANGE)
			_marks.sort_custom(func(a, b): return a.global_position.distance_to(_home) < b.global_position.distance_to(_home))
			_marks = _marks.slice(0, 5)
			var many := _marks.duplicate()
			while not many.is_empty() and _marks.size() < 5:  # few foes: he passes each again
				_marks.append(many[_marks.size() % many.size()])
			_spin_next = 0.25
			Cine.play(p, 1.35, 1.1)
		_:
			Cine.play(p, 1.25, 1.0)
	return true


func process(p: Node, delta: float) -> bool:
	_t += delta
	var u: Dictionary = ULTS[_kind]
	if p.power > 0.0:  # its own hits don't fill the bar back up
		p.spend_power(p.power)
	match _kind:
		"spear":
			p.velocity.x = move_toward(p.velocity.x, 0.0, 3000.0 * delta)
			if _t >= _spin_next and _t < 0.7:  # the spin: everything around him, again and again
				_spin_next += 0.14
				for f in _foes_near(p, SPIN_REACH):
					p._strike(f, SPIN)
			if _t >= 0.82 and not _slammed:
				_slammed = true
				for f in _foes_near(p, SLAM_REACH):
					p._strike(f, SLAM)
				SlashFx.spawn(p, "vertical", p.global_position + Vector2(p.facing * 90.0, -20.0), p.facing).color = Color("#ffcf7a")
				p.hit_landed.emit(p.global_position + Vector2(p.facing * 90.0, 0.0), Vector2(0, 1), 0.12, 4.0)
		"bow":
			p.velocity.x = move_toward(p.velocity.x, 0.0, 3000.0 * delta)
			if not p.is_on_floor():
				p.velocity.y = minf(p.velocity.y, 40.0)
			if _t >= 0.3 and _t - delta < 0.3:  # the volley goes up
				for i in 5:
					_arrow(p, p.global_position + Vector2(p.facing * 10.0, -70.0), Vector2(p.facing * 0.15 * (i - 2), -1.0).normalized() * 1400.0, 0.0, 0.0)
				SFX.play("dash", 1.4)
			while _rain_left > 0 and _t >= _rain_next:  # ...and comes down over the mark
				_rain_left -= 1
				_rain_next += 0.035
				var x := _rain_at.x + randf_range(-RAIN_WIDTH, RAIN_WIDTH) * 0.5
				var from := Vector2(x - 60.0, _rain_at.y - 520.0)
				_arrow(p, from, Vector2(60.0, 520.0).normalized() * 1300.0, 14.0, 18.0)
		"daggers":
			p.velocity = Vector2.ZERO
			if _t >= _spin_next and not _marks.is_empty():
				_spin_next += BLINK_EVERY
				var f = _marks.pop_front()
				if is_instance_valid(f) and not f.is_dead:
					p._ghost()
					var side := -1.0 if p.global_position.x > f.global_position.x else 1.0
					p.global_position = Vector2(f.global_position.x + side * 46.0, p.global_position.y)
					p.facing = -int(side)
					p.sprite.flip_h = p.facing < 0
					p._strike(f, BLINK)
					SFX.play("dash", 1.6)
			elif _marks.is_empty() and _t >= _spin_next and _t < float(u["time"]) - 0.2:
				_spin_next = INF
				p._ghost()
				SlashFx.spawn(p, "swap", p.global_position + Vector2(0, -40), p.facing).color = Color("#b99cff")
	return _t < float(u["time"])


func stop(_p: Node) -> void:
	_marks.clear()
	_rain_left = 0


func _foes_near(p: Node, reach: float) -> Array:
	var out := []
	for f in p.get_tree().get_nodes_in_group("combatants"):
		if f != p and not f.is_dead and f.global_position.distance_to(p.global_position) <= reach and not f.is_in_group("player"):
			out.append(f)
	return out


func _arrow(p: Node, at: Vector2, v: Vector2, damage: float, posture: float) -> void:
	var a := Arrow.new()
	a.shooter = p if damage > 0.0 else null
	a.velocity = v
	a.damage = damage
	a.posture = posture
	a.z_index = 4
	a.top_level = true
	p.add_child(a)
	a.global_position = at
	a.rotation = v.angle()
