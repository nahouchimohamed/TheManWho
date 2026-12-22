extends Ability

## A full bar on R: each weapon has one ultimate of its own. Delete this file to
## remove them all; a weapon missing from ULTS simply has none.
##   katana  - the iai stance, one flash through everything ahead; he flicks the
##             blade clean, and only then do they fall
##   spear   - a spinning sweep that cuts all around, ending in an overhead slam
##   bow     - a volley loosed into the sky that rains down where the mouse is
##   daggers - he blinks from foe to foe, cutting each, and comes back

const Arrow := preload("res://scripts/weapons/arrow.gd")

const Streak := preload("res://scripts/weapons/streak.gd")

const ULTS := {
	"katana": {"clip": "k_ult", "time": 1.5, "guard": 0.7},
	"spear": {"clip": "sp_ult", "time": 1.15},
	"bow": {"clip": "bw_ult", "time": 1.3},
	"daggers": {"clip": "dg_ult", "time": 1.3},
}
const SPIN := {"damage": 9.0, "posture": 14.0, "knock": [160, -60], "shake": 1.0, "stop": 0.04, "fx": "spark", "color": "#ffcf7a"}
const SLAM := {"damage": 42.0, "posture": 70.0, "knock": [380, -260], "shake": 3.2, "stop": 0.16, "fx": "vertical", "color": "#ffcf7a"}
const BLINK := {"damage": 20.0, "posture": 30.0, "knock": [60, -40], "shake": 1.4, "stop": 0.06, "fx": "line", "color": "#b99cff"}
const IAI := {"damage": 30.0, "posture": 46.0, "knock": [120, -200], "shake": 3.0, "stop": 0.14, "fx": "line", "color": "#dff0ff"}
const IAI_AT := 0.46      # the flash
const IAI_FALL := 1.16    # the blade is flicked clean: now they are cut
const IAI_REACH := 460.0
const SPIN_REACH := 150.0
const SLAM_REACH := 190.0
const RAIN_ARROWS := 22
const RAIN_WIDTH := 150.0
const BLINK_RANGE := 380.0
const BLINK_EVERY := 0.14
const GUARDED := 0.4       # he can't be hit only while winding up
const ON_BOSS := 0.45      # bosses take this share of an ultimate's damage and posture

var _kind := ""
var _t := 0.0
var _spin_next := 0.0
var _slammed := false
var _rain_at := Vector2.ZERO
var _rain_left := 0
var _rain_next := 0.0
var _marks: Array = []
var _home := Vector2.ZERO
var _flashed := false
var _fallen := false


func _init() -> void:
	floats = true
	id = "ultimate"
	action = "ultimate"
	invulnerable = true


func try_start(p: Node) -> bool:
	if p.power < p.POWER_MAX or p.scythe_left > 0.0 or not ULTS.has(p.weapon):
		return false
	_kind = p.weapon
	_t = 0.0
	invulnerable = true
	p.no_power = true
	_slammed = false
	_flashed = false
	_fallen = false
	_marks.clear()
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
	invulnerable = _t < float(u.get("guard", GUARDED))
	if p.power > 0.0:  # its own hits don't fill the bar back up
		p.spend_power(p.power)
	match _kind:
		"katana":
			p.velocity.x = 0.0
			if _t >= IAI_AT and not _flashed:
				_flashed = true
				_iai(p)
			if _t >= IAI_FALL and not _fallen:
				_fallen = true
				for f in _marks:
					if is_instance_valid(f) and not f.is_dead:
						var at: Vector2 = f.global_position + Vector2(0, -36)
						for i in 3:
							SlashFx.spawn(p, "line", at + Vector2(randf_range(-14, 14), randf_range(-20, 20)), p.facing).color = Color("#dff0ff")
						_hit(p, f, IAI)
				SFX.play("parry", 0.8)
				p.hit_landed.emit(p.global_position + Vector2(0, -40), Vector2(p.facing, 0), 0.18, 4.0)
		"spear":
			p.velocity.x = move_toward(p.velocity.x, 0.0, 3000.0 * delta)
			if _t >= _spin_next and _t < 0.7:  # the spin: everything around him, again and again
				_spin_next += 0.14
				for f in _foes_near(p, SPIN_REACH):
					_hit(p, f, SPIN)
			if _t >= 0.82 and not _slammed:
				_slammed = true
				for f in _foes_near(p, SLAM_REACH):
					_hit(p, f, SLAM)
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
				var x := _rain_at.x + (randf() + randf() - 1.0) * RAIN_WIDTH * 0.5  # thickest on the mark
				var from := Vector2(x - 60.0, _rain_at.y - 520.0)
				_arrow(p, from, Vector2(60.0, 520.0).normalized() * 1300.0, 14.0, 18.0)
		"daggers":
			p.velocity = Vector2.ZERO
			if _t >= _spin_next and not _marks.is_empty():
				_spin_next += BLINK_EVERY
				var f = _marks.pop_front()
				var spot := _spot_by(p, f) if is_instance_valid(f) and not f.is_dead else Vector2.INF
				if spot != Vector2.INF:
					p._ghost()
					var side := signf(spot.x - f.global_position.x)
					p.global_position = spot
					p.facing = -int(side)
					p.sprite.flip_h = p.facing < 0
					_hit(p, f, BLINK)
					SFX.play("dash", 1.6)
			elif _marks.is_empty() and _t >= _spin_next and _t < float(u["time"]) - 0.2:
				_spin_next = INF
				p._ghost()
				p.global_position = _home  # ...and he is back where he started
				SlashFx.spawn(p, "swap", p.global_position + Vector2(0, -40), p.facing).color = Color("#b99cff")
	if _t >= float(u["time"]):
		p.no_power = false
		return false
	return true


func stop(p: Node) -> void:
	_marks.clear()
	_rain_left = 0
	p.no_power = false


## A boss takes only part of it: one ultimate shouldn't end a duel by itself.
func _hit(p: Node, f: Node, m: Dictionary) -> void:
	if f.get("is_boss"):
		m = m.duplicate()
		m["damage"] = float(m["damage"]) * ON_BOSS
		m["posture"] = float(m["posture"]) * ON_BOSS
	p._strike(f, m)


## The flash: he is past everything ahead in one step, stopped by walls and edges.
func _iai(p: Node) -> void:
	var start: Vector2 = p.global_position
	var dir := float(p.facing)
	var far := start.x + dir * 260.0
	for f in _foes_near(p, IAI_REACH):
		if signf(f.global_position.x - start.x) == dir and absf(f.global_position.y - start.y) < 120.0:
			far = maxf(far * dir, (f.global_position.x + dir * 70.0) * dir) * dir
	var wall: Dictionary = p._ray(start + Vector2(0, -40), Vector2(far, start.y - 40.0))
	if not wall.is_empty():
		far = wall.position.x - dir * 26.0
	var end := start
	var x := far
	while absf(x - start.x) > 20.0:  # not over a pit: back off until there is floor
		var down: Dictionary = p._ray(Vector2(x, start.y - 60.0), Vector2(x, start.y + 80.0))
		if not down.is_empty() and p._fits(Vector2(x, down.position.y - 1.0)):
			end = Vector2(x, down.position.y - 1.0)
			break
		x -= dir * 30.0
	if end == start and not p.is_on_floor() and p._fits(Vector2(far, start.y)):
		end = Vector2(far, start.y)  # cast in the air: he flashes straight across
	for i in 6:  # afterimages along the way
		p.global_position = start.lerp(end, i / 6.0)
		p._ghost()
	p.global_position = end
	var s := Streak.new()
	s.from = start + Vector2(0, -40)
	s.to = end + Vector2(0, -40)
	s.color = Color("#dff0ff")
	s.top_level = true
	s.z_index = 5
	p.add_child(s)
	for f in p.get_tree().get_nodes_in_group("combatants"):
		if f == p or f.is_dead or f.is_in_group("player"):
			continue
		var lo := minf(start.x, end.x) - 30.0
		var hi := maxf(start.x, end.x) + 30.0
		if f.global_position.x >= lo and f.global_position.x <= hi and absf(f.global_position.y - start.y) < 120.0:
			_marks.append(f)
	SFX.play("dash", 0.8)
	Cine.play(p, 1.3, 0.8)


## Where he can stand beside a foe: in plain sight of where he started, on the floor.
func _spot_by(p: Node, f: Node) -> Vector2:
	if not p._ray(_home + Vector2(0, -40), f.global_position + Vector2(0, -30)).is_empty():
		return Vector2.INF  # a wall between them
	for side in [-1.0, 1.0] if _home.x < f.global_position.x else [1.0, -1.0]:
		var x: float = f.global_position.x + side * 46.0
		var down: Dictionary = p._ray(Vector2(x, f.global_position.y - 60.0), Vector2(x, f.global_position.y + 120.0))
		if down.is_empty():
			continue
		var feet := Vector2(x, down.position.y - 1.0)
		if p._fits(feet) and p._ray(_home + Vector2(0, -40), feet + Vector2(0, -40)).is_empty():
			return feet
	return Vector2.INF


func _foes_near(p: Node, reach: float) -> Array:
	var out := []
	for f in p.get_tree().get_nodes_in_group("combatants"):
		if f != p and not f.is_dead and f.global_position.distance_to(p.global_position) <= reach and not f.is_in_group("player"):
			out.append(f)
	return out


func _arrow(p: Node, at: Vector2, v: Vector2, damage: float, posture: float) -> void:
	var a := Arrow.new()
	a.shooter = p if damage > 0.0 else null
	a.no_power = true
	a.velocity = v
	a.damage = damage
	a.posture = posture
	a.z_index = 4
	a.top_level = true
	p.add_child(a)
	a.global_position = at
	a.rotation = v.angle()
