extends Ability

## The soul drain: the glove comes off and nearby enemies' life pours into his hand.
## Look: clip "drain" (design/hero/puppet.gd), smoke in SlashFx "drain".

const COST := 50.0
const TIME := 2.6
const FROM := 1.3       # the glove is off and the hand is out; the pull starts
const TO := 2.3
const RANGE := 230.0
const PER_SECOND := 34.0
const HEAL := 0.6       # health gained per point drained

var _left := 0.0
var _fx: SlashFx


func _init() -> void:
	id = "drain"
	action = "drain"
	invulnerable = true


func targets(p: Node) -> Array:
	var circle := CircleShape2D.new()
	circle.radius = RANGE
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = circle
	q.transform = Transform2D(0.0, p.global_position + Vector2(0, -30))
	q.collision_mask = 4
	var found: Array = []
	for hit in p.get_world_2d().direct_space_state.intersect_shape(q, 16):
		var foe = hit["collider"]
		if foe is Combatant and foe != p and not foe.is_dead and not foe in found:
			found.append(foe)
	return found


func try_start(p: Node) -> bool:
	if not p.is_on_floor() or p.scythe_left > 0.0 or p.power < COST:
		return false
	var found := targets(p)
	if found.is_empty():
		return false
	p.spend_power(COST)
	p.face_toward(found[0].global_position.x)
	p.velocity = Vector2.ZERO
	p.sprite.flip_h = p.facing < 0
	p.sprite.play("drain", true)
	_left = TIME
	Cine.play(p, 1.8, FROM + 0.35)  # close on the glove, then back out for the pull
	return true


func process(p: Node, delta: float) -> bool:
	p.velocity.x = 0.0
	_left -= delta
	var elapsed := TIME - _left
	if elapsed >= FROM and elapsed <= TO:
		if _fx == null:
			SFX.play("drain")
			_fx = SlashFx.spawn(p, "drain", p.global_position + Vector2(p.facing * 32, -54), p.facing)
		var ends: Array = []
		for foe in targets(p):
			var boss: bool = "is_boss" in foe and foe.is_boss
			var got: float = foe.drain(PER_SECOND * delta, 1.0 if boss else 0.0)
			p.heal(got * HEAL)
			ends.append(foe.global_position + Vector2(0, -16 if foe is Creature else -44) - _fx.global_position)
		_fx.targets = ends
	elif elapsed > TO:
		stop(p)
	return _left > 0.0


func stop(_p: Node) -> void:
	if is_instance_valid(_fx):
		_fx.queue_free()
	_fx = null
