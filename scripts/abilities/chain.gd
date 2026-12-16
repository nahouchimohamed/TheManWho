extends Ability

## The chain: Q throws a hooked chain toward the mouse, whatever weapon is in hand.
##   ring (any node in group "grapple"): he is hauled to it and flung on past it
##   wall:  hauled to it, he clings (jump leaps off, S lets go; near the top he takes the ledge)
##   ceiling: hauled up to it, then drops
##   small enemy: dragged in to him.   big enemy: he is hauled to it.
## Delete this file to remove it. Look: scripts/weapons/chain_line.gd, clips chain_throw,
## chain_zip and wall_cling (design/hero/puppet.gd).

const RANGE := 340.0
const THROW_SPEED := 2400.0
const ZIP_SPEED := 860.0
const ZIP_MOST := 0.7          # seconds: gives up if something is in the way
const FLING := Vector2(0.75, -420.0)  # past a ring: sideways speed kept, and this upward speed
const CLING_TIME := 1.6
const CLING_SLIDE := 36.0
const CLIMB_SPEED := 130.0     # holding W while clinging walks him up the wall
const WALL_JUMP := Vector2(380.0, -560.0)
const COOLDOWN := 0.3
const RING_ASSIST := 48.0      # a ring this near the aim line is caught anyway
const FOE_ASSIST := 34.0       # and an enemy this near it
const HAND := {"throw": Vector2(31, -64), "zip": Vector2(24, -80), "cling": Vector2(6, -92)}  # his hand in each pose
const RELEASE := 0.09          # the hook leaves his hand as the arm snaps out
const BODY := Vector2(0, -40)  # the part of him that arrives at the target
const BACK_TIME := 0.12
const FOE_DAMAGE := 6.0
const FOE_POSTURE := 14.0

const ChainLine := preload("res://scripts/weapons/chain_line.gd")

enum Phase { THROW, ZIP, CLING, BACK }

var _phase := Phase.THROW
var _what := ""                # ring, wall, ceiling, foe, miss
var _tip := Vector2.ZERO       # where the hook is (world)
var _end := Vector2.ZERO       # where the hook is going (world)
var _normal := Vector2.ZERO
var _foe: Node = null
var _t := 0.0
var _cd := 0.0
var _line: Node2D


func _init() -> void:
	id = "chain"
	action = "chain"


func tick(_p: Node, delta: float) -> void:
	_cd = maxf(0.0, _cd - delta)


func hand(p: Node) -> Vector2:
	var at: Vector2 = HAND["cling" if _phase == Phase.CLING else "zip" if _phase == Phase.ZIP else "throw"]
	return p.global_position + Vector2(at.x * p.facing, at.y)


func try_start(p: Node) -> bool:
	if _cd > 0.0:
		return false
	var t = p._deathblow_target  # Q is also "spare" while the duel's end is offered
	if p.can_deathblow and is_instance_valid(t) and t.has_method("is_final_deathblow") and t.is_final_deathblow():
		return false
	var from := hand(p)
	var aim: Vector2 = p.aim_point()
	if absf(aim.x - p.global_position.x) > 4.0:
		p.facing = 1 if aim.x > p.global_position.x else -1
		from = hand(p)
	var dir := (aim - from).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(p.facing, 0)
	_resolve(p, from, dir)
	_t = 0.0
	_phase = Phase.THROW
	_tip = hand(p)
	_line = ChainLine.new()
	_line.z_index = 4
	_line.top_level = true
	p.add_child(_line)
	_line.global_position = Vector2.ZERO
	p.sprite.flip_h = p.facing < 0
	_play(p, "chain_throw", "jump")
	SFX.play("dash", 1.35)
	return true


func _foe_point(foe: Node) -> Vector2:
	return foe.global_position + (foe.body_center if foe is Creature else Vector2(0, -40))


## The enemy nearest the aim line, in reach and in sight.
func _foe_on_line(p: Node, from: Vector2, dir: Vector2) -> Node:
	var best: Node = null
	var best_off := FOE_ASSIST
	for foe in p.get_tree().get_nodes_in_group("combatants"):
		if foe == p or foe.is_dead:
			continue
		var to: Vector2 = _foe_point(foe) - from
		var off := absf(to.cross(dir))
		if to.dot(dir) > 0.0 and to.length() < RANGE and off < best_off and p._ray(from, _foe_point(foe)).is_empty():
			best = foe
			best_off = off
	return best


## Where the hook will land and what it will catch.
func _resolve(p: Node, from: Vector2, dir: Vector2) -> void:
	_foe = null
	# A ring close to the line wins: they are small and the aim is quick.
	var best: Node2D = null
	var best_off := RING_ASSIST
	for ring in p.get_tree().get_nodes_in_group("grapple"):
		var to: Vector2 = ring.global_position - from
		var along := to.dot(dir)
		if along <= 0.0 or to.length() > RANGE:
			continue
		var off := absf(to.cross(dir))
		if off < best_off and p._ray(from, ring.global_position).is_empty():
			best = ring
			best_off = off
	if best:
		_what = "ring"
		_end = best.global_position
		return
	var foe := _foe_on_line(p, from, dir)
	if foe:
		_what = "foe"
		_foe = foe
		_end = _foe_point(foe)
		return
	var q := PhysicsRayQueryParameters2D.create(from, from + dir * RANGE, 1 | 4, [p.get_rid()])
	q.collide_with_areas = true
	var hit: Dictionary = p.get_world_2d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		_what = "miss"
		_end = from + dir * RANGE
		return
	_end = hit["position"]
	_normal = hit["normal"]
	var thing: Node = hit["collider"]
	while thing and not thing is Combatant and thing != p.get_tree().current_scene:
		thing = thing.get_parent()
	if hit["collider"] is Node and hit["collider"].is_in_group("no_grapple"):
		_what = "miss"  # a shut gate: the hook finds nothing to bite
	elif thing is Combatant and thing != p and not thing.is_dead:
		_what = "foe"
		_foe = thing
	elif absf(_normal.x) > 0.6:
		_what = "wall"
	elif _normal.y > 0.6:
		_what = "ceiling"
	else:
		_what = "miss"  # the floor: nothing to pull on


func process(p: Node, delta: float) -> bool:
	_t += delta
	match _phase:
		Phase.THROW:
			if _t < RELEASE:  # still winding up: the hook is in his hand
				_tip = hand(p)
				p.velocity.y = minf(p.velocity.y, 60.0)
				_draw(p)
				return true
			_tip = _tip.move_toward(_end, THROW_SPEED * delta)
			if _foe and is_instance_valid(_foe):
				_end = _foe_point(_foe)
			p.velocity.y = minf(p.velocity.y, 60.0)  # a beat of hang time in the air
			if _tip.distance_to(_end) < 1.0:
				_caught(p)
		Phase.ZIP:
			if not _zip(p, delta):
				return _finish(p)
		Phase.CLING:
			if not _cling(p, delta):
				return _finish(p)
		Phase.BACK:
			p.velocity.y = minf(p.velocity.y, 120.0)
			if _t >= BACK_TIME:
				return _finish(p)
			_tip = _tip.lerp(hand(p), clampf(_t / BACK_TIME, 0.0, 1.0))
	_draw(p)
	return true


func _caught(p: Node) -> void:
	_t = 0.0
	match _what:
		"ring", "wall", "ceiling":
			_phase = Phase.ZIP
			SFX.play("hit", 1.6)
			_play(p, "chain_zip", "dash")
		"foe":
			if _foe is Creature:  # small: dragged to him
				var pull := Vector2((p.global_position.x - _foe.global_position.x + p.facing * 50.0) * 3.4, -150.0)
				_foe.take_damage(FOE_DAMAGE, FOE_POSTURE)
				_foe.on_hit(pull, 0.6)
				SFX.play("hit", 1.3)
				_phase = Phase.BACK
			else:                # big: he goes to it
				_foe.take_damage(FOE_DAMAGE, FOE_POSTURE)
				_foe.on_hit(Vector2.ZERO, 0.6)
				_phase = Phase.ZIP
				_play(p, "chain_zip", "dash")
		_:
			_phase = Phase.BACK


## Hauled along the chain. False when he has arrived (or cannot get there).
func _zip(p: Node, _delta: float) -> bool:
	var target := _end
	if _what == "foe":
		if not is_instance_valid(_foe):
			return false
		target = _foe.global_position + Vector2(-p.facing * 52.0, -40.0)
	elif _what == "wall":
		target = _end + _normal * 14.0 + Vector2(0, 18)  # hands at the hook
	var body: Vector2 = p.global_position + BODY
	var gap := target - body
	if gap.length() < 18.0 or _t > ZIP_MOST:
		return _arrive(p)
	p.velocity = gap.normalized() * ZIP_SPEED
	if _what == "wall" and p.is_on_wall():  # at the wall already: run up (or down) it to the hook
		if absf(gap.y) < 18.0:
			return _arrive(p)
		p.velocity = Vector2(-_normal.x * 60.0, signf(gap.y) * ZIP_SPEED)
		return true
	if p.get_slide_collision_count() > 0 and _t > 0.06 and p.get_real_velocity().length() < ZIP_SPEED * 0.3:
		return _arrive(p)  # pressed against something: as far as the chain gets him
	p._bouncing = true
	return true


func _arrive(p: Node) -> bool:
	p._air_jumps = 1
	p._air_dash = true
	match _what:
		"ring":
			p.velocity = Vector2(p.velocity.x * FLING.x, FLING.y)
			p._bouncing = true
			p.air_carry = 0.3
			SlashFx.spawn(p, "swap", _end, p.facing).color = Color(0.7, 0.85, 1.0)
			return false
		"wall":
			_phase = Phase.CLING
			_t = 0.0
			p.facing = -1 if _normal.x > 0.0 else 1
			p.sprite.flip_h = p.facing < 0
			p.velocity = Vector2.ZERO
			_play(p, "wall_cling", "hang")
			SFX.play("land", 1.3)
			return true
		"foe":
			p.velocity = Vector2(0, -120)
			return false
	p.velocity = Vector2(p.velocity.x * 0.3, 0.0)
	return false


func _cling(p: Node, delta: float) -> bool:
	_tip = _end
	p.velocity = Vector2(-_normal.x * 30.0, CLING_SLIDE if _t > 0.35 else 0.0)  # pressed to the wall
	if Input.is_action_just_pressed("jump") or p._jump_buffer > 0.0:
		p._jump_buffer = 0.0
		p.facing = 1 if _normal.x > 0.0 else -1
		p.sprite.flip_h = p.facing < 0
		p.velocity = Vector2(signf(_normal.x) * WALL_JUMP.x, WALL_JUMP.y)
		p._bouncing = true
		p.air_carry = 0.22  # the push off the wall is not braked at once
		SFX.play("jump", 1.1)
		_play(p, "jump", "jump")
		return false
	if Input.is_action_just_pressed("move_down") or _t > CLING_TIME or p.is_on_floor():
		return false
	if Input.is_action_pressed("move_up"):
		_t = minf(_t, 0.3)  # climbing keeps him on the wall
		p.velocity.y = 0.0
		if p._try_grab():
			return false
		p.velocity.y = -CLIMB_SPEED
	if p._try_grab():  # near the top: he takes the ledge instead
		return false
	return true


func _finish(p: Node) -> bool:
	_cd = COOLDOWN
	if _line:
		_line.queue_free()
		_line = null
	if p.state == p.State.ABILITY:
		p.sprite.play(p._art("fall") if not p.is_on_floor() else p._art("idle"))
	return false


func stop(p: Node) -> void:
	_finish(p)


func _draw(p: Node) -> void:
	if _line:
		_line.from = hand(p)
		_line.to = _tip
		_line.slack = 1.0 - clampf((_t - RELEASE) / 0.12, 0.0, 1.0) if _phase == Phase.THROW else 0.0
		_line.visible = _phase != Phase.THROW or _t >= RELEASE
		_line.queue_redraw()


func _play(p: Node, clip: String, fallback: String) -> void:
	var name: String = p._art(clip)
	p.sprite.play(name if p.sprite.has_anim(name) else (clip if p.sprite.has_anim(clip) else fallback), true)
