extends Ability

## The shadow scythe (G), whatever he holds: his arm goes out, darkness gathers in
## the open hand and becomes a scythe for a while (a full bar). Its attacks are
## data/weapons/scythe.json; its looks are the s_* clips.

const TRANSFORM_TIME := 1.2

var _left := 0.0


func _init() -> void:
	floats = true
	id = "scythe"
	action = "scythe"
	invulnerable = true


func try_start(p: Node) -> bool:
	if p.power < p.POWER_MAX or p.scythe_left > 0.0:
		return false
	_left = TRANSFORM_TIME
	p.scythe_left = p.SCYTHE_TIME
	p.sprite.play("transform", true)
	SFX.play("transform")
	Cine.play(p, 1.75, TRANSFORM_TIME + 0.15)
	return true


func process(p: Node, delta: float) -> bool:
	p.velocity.x = move_toward(p.velocity.x, 0.0, 4800.0 * delta)
	_left -= delta
	return _left > 0.0


## The scythe lasts SCYTHE_TIME; the bar empties with it.
func tick(p: Node, delta: float) -> void:
	if p.scythe_left <= 0.0 or p.is_running(self):
		return
	p.scythe_left = maxf(0.0, p.scythe_left - delta)
	p.power = p.POWER_MAX * p.scythe_left / p.SCYTHE_TIME
	p.power_changed.emit(p.power)
	if p.scythe_left <= 0.0:
		SlashFx.spawn(p, "dark", p.global_position + Vector2(0, -44), p.facing)
		SFX.play("transform", 1.5)
