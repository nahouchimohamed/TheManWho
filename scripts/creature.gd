class_name Creature
extends Combatant

## Small enemies of the tutorial level (crawler, flyer). Built in code, no scene:
## a body collider, a hurtbox the player's strike can find, a CharacterView for the art
## (role from data/art_set.cfg), contact damage, knockback, and the same deathblow
## contract the shades use (posture break -> player.set_deathblow_target).

signal defeated

const CONTACT_COOLDOWN := 0.9
const STUN_TIME := 2.6
const HURT_TIME := 0.22
const KNOCKBACK := 260.0

var display_name := "Creature"
var passive := false     # a practice dummy: stays put, hurts nobody
var contact_damage := 8.0
var contact_posture := 10.0
## Body box (centered on body_center) used for collision, hurtbox and contact checks.
var body_size := Vector2(40, 24)
var body_center := Vector2(0, -12)
var sprite: CharacterView
var _player: Combatant = null
var _contact_cd := 0.0
var _hurt_left := 0.0
var _stun_left := 0.0
var _hurtbox: Area2D
var _role := ""


func _init_creature(role: String, health_max: float, posture_max: float) -> void:
	_role = role
	max_health = health_max
	max_posture = posture_max
	posture_decay_rate = 18.0


func _ready() -> void:
	super._ready()
	collision_layer = 4
	collision_mask = 1
	var shape := RectangleShape2D.new()
	shape.size = body_size
	var col := CollisionShape2D.new()
	col.shape = shape
	col.position = body_center
	add_child(col)
	_hurtbox = Area2D.new()
	_hurtbox.collision_layer = 4
	_hurtbox.collision_mask = 0
	_hurtbox.monitoring = false
	_hurtbox.monitorable = true
	var hcol := CollisionShape2D.new()
	var hshape := RectangleShape2D.new()
	hshape.size = body_size + Vector2(10, 10)
	hcol.shape = hshape
	hcol.position = body_center
	_hurtbox.add_child(hcol)
	add_child(_hurtbox)
	sprite = ArtLibrary.make_view(_role)
	sprite.z_index = 2
	add_child(sprite)
	died.connect(_on_died)
	posture_broken.connect(_on_posture_broken)
	posture_recovered.connect(_on_posture_recovered)
	_play("idle")


func setup(player: Combatant) -> void:
	_player = player


func _physics_process(delta: float) -> void:
	_update_posture_decay(delta)
	_contact_cd = maxf(0.0, _contact_cd - delta)
	if is_dead:
		velocity = velocity.move_toward(Vector2.ZERO, 900.0 * delta)
		if _uses_gravity():
			velocity.y += gravity * delta
		move_and_slide()
		return
	if _hurt_left > 0.0:
		_hurt_left -= delta
		velocity = velocity.move_toward(Vector2.ZERO, 1200.0 * delta)
		if _uses_gravity() and not is_on_floor():
			velocity.y += gravity * delta
		move_and_slide()
		if _hurt_left <= 0.0 and not is_posture_broken:
			_play("idle")
		return
	if is_posture_broken:
		_stun_left -= delta
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		_reel(delta)
		move_and_slide()
		_play("broken")
		if _stun_left <= 0.0:
			recover_posture()
		return
	if passive:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		velocity.y = velocity.y + gravity * delta if _uses_gravity() else 0.0
		move_and_slide()
		if is_instance_valid(_player):
			face_toward(_player.global_position.x)
		_play("idle")
	else:
		_behave(delta)
		_check_contact()
	sprite.flip_h = facing < 0


## How a stunned creature hangs: on the ground, unless a subclass says otherwise.
func _reel(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta


## Subclasses move here.
func _behave(_delta: float) -> void:
	pass


func _uses_gravity() -> bool:
	return true


## Extra damage/posture while attacking (a flyer's dive); 1.0 otherwise.
func _attack_power() -> float:
	return 1.0


func _check_contact() -> void:
	if _contact_cd > 0.0 or not is_instance_valid(_player) or _player.is_dead:
		return
	if _player.has_method("is_performing_deathblow") and _player.is_performing_deathblow():
		return
	var me := Rect2(global_position + body_center - body_size * 0.5, body_size)
	var them := Rect2(_player.global_position + Vector2(-10, -42), Vector2(20, 36))
	if not me.intersects(them):
		return
	_contact_cd = CONTACT_COOLDOWN
	var power := _attack_power()
	var result: Dictionary = _player.receive_enemy_attack(self, contact_damage * power, contact_posture * power)
	if result.get("dodged", false):
		return
	var away := signf(_player.global_position.x - global_position.x)
	if away == 0.0:
		away = 1.0
	if result.get("deflected", false):
		_knockback(-away, 0.7)
		_on_deflected()
	else:
		_player.velocity = Vector2(away * 260.0, -170.0)
		_on_hit_player()


func _on_deflected() -> void:
	pass


func _on_hit_player() -> void:
	pass


func take_damage(amount: float, posture_amount: float = 0.0) -> void:
	if is_dead:
		return
	super.take_damage(amount, posture_amount)
	if is_dead:
		return
	var from := 1.0
	if is_instance_valid(_player):
		from = signf(global_position.x - _player.global_position.x)
	_knockback(from if from != 0.0 else 1.0, 1.0)
	if not is_posture_broken:
		_play("hurt", true)


func on_hit(push: Vector2, strength: float = 1.0) -> void:
	if is_dead:
		return
	_hurt_left = HURT_TIME
	velocity = Vector2(push.x, push.y if push.y != 0.0 else -90.0 * strength)
	if sprite:
		sprite.scale = Vector2(1.0 + 0.16 * strength, 1.0 - 0.18 * strength)
		sprite.create_tween().tween_property(sprite, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _knockback(dir: float, strength: float) -> void:
	_hurt_left = HURT_TIME
	velocity = Vector2(dir * KNOCKBACK * strength, -90.0 * strength if _uses_gravity() else -40.0 * strength)


func _on_posture_broken() -> void:
	_stun_left = STUN_TIME
	_hurt_left = 0.0
	_play("broken", true)
	if is_instance_valid(_player) and _player.has_method("set_deathblow_target"):
		_player.set_deathblow_target(self)


func _on_posture_recovered() -> void:
	if is_instance_valid(_player) and _player.has_method("clear_deathblow_target"):
		_player.clear_deathblow_target()
	_play("idle")


func receive_deathblow() -> void:
	take_damage(999.0, 0.0)


func _on_died() -> void:
	_hurtbox.set_deferred("monitorable", false)
	set_deferred("collision_layer", 0)
	_play("dead", true)
	if is_instance_valid(_player) and _player.has_method("clear_deathblow_target"):
		_player.clear_deathblow_target()
	defeated.emit()
	get_tree().create_timer(1.4).timeout.connect(queue_free)


func _play(anim: String, restart: bool = false) -> void:
	if sprite == null:
		return
	if restart or sprite.animation != StringName(anim) or not sprite.is_playing():
		sprite.play(anim, restart)
