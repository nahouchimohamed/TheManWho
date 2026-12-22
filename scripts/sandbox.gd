extends "res://scripts/ridge.gd"

## A practice yard: put down dummies and try anything on them. Power is always full,
## the scythe stays until put away, and he cannot die. Dummies stand still unless told
## to fight back, and come back after they fall.
##
##   1 shade   2 crawler   3 flyer   4 boss      (appear in front of you)
##   B  break the nearest dummy's posture (then E)     T  fight back on/off
##   G  scythe on / off      X  clear      Esc  menu
##   V slow  P freeze  O step  H hitboxes  M moves on/off   (scripts/sandbox_tools.gd)

const SANDBOX_PATH := "res://data/levels/sandbox.json"
const KEYS := {KEY_1: "shade", KEY_2: "crawler", KEY_3: "flyer", KEY_4: "boss"}
const HELP := "1-4 dummies · B break · T fight back · X clear · V slow · P freeze · O step · H hitboxes · M moves · hold LMB heavy · Tab weapons · Q chain · R ultimate · G scythe · Z snap · Esc menu"
const RESPAWN_AFTER := 2.0
const Tools := preload("res://scripts/sandbox_tools.gd")

var tools: Node

var fight_back := false
var _cleared := 0       # times the yard was cleared; stops old dummies coming back


func _ready() -> void:
	resume_checkpoint = ""
	super._ready()
	hud.set_hint(HELP)
	tools = Tools.new()
	tools.yard = self
	add_child(tools)
	for i in 3:  # something to hit straight away
		spawn_dummy(["shade", "crawler", "flyer"][i], 460.0 + i * 170.0)


func _load_layout() -> Dictionary:
	var f := FileAccess.open(SANDBOX_PATH, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text()) if f else null
	return data if data is Dictionary else {}


func _spawn_enemies() -> void:
	pass


## Puts a dummy at world x, standing near height y.
func spawn_dummy(type: String, x: float, y: float = 400.0) -> Combatant:
	var foe: Combatant
	match type:
		"crawler":
			foe = Crawler.new()
		"flyer":
			foe = Flyer.new()
		_:
			foe = ENEMY_SCENE.instantiate()
	var at := Vector2(clampf(x, -340.0, 1850.0), y - (46.0 if type == "flyer" else 40.0))
	foe.position = at
	foe.set("passive", not fight_back)
	enemies_root.add_child(foe)
	if foe is Creature:
		foe.setup(player)
	else:
		foe.configure(type == "boss", "Dummy")
		foe.setup(player)
		foe.attack_resolved.connect(_on_enemy_attack_resolved)
	foe.defeated.connect(_respawn.bind(type, at.x, y, foe))
	_enemies.append(foe)
	return foe


func _respawn(type: String, x: float, y: float, old: Combatant) -> void:
	var round_at := _cleared
	await get_tree().create_timer(RESPAWN_AFTER).timeout
	if round_at != _cleared:
		return
	if is_instance_valid(old):
		_enemies.erase(old)
		old.queue_free()
	spawn_dummy(type, x, y)


func clear_dummies() -> void:
	_cleared += 1
	player.clear_deathblow_target()
	for foe in enemies_root.get_children():
		foe.queue_free()
	_enemies.clear()
	hud.hide_enemy()


func break_nearest() -> void:
	var best: Combatant = null
	for foe in enemies_root.get_children():
		if foe.is_dead or foe.is_queued_for_deletion():
			continue
		if best == null or foe.global_position.distance_to(player.global_position) < best.global_position.distance_to(player.global_position):
			best = foe
	if best == null:
		return
	if best.is_posture_broken:
		best.recover_posture()
	best.add_posture(best.max_posture)


func set_fight_back(on: bool) -> void:
	fight_back = on
	for foe in enemies_root.get_children():
		foe.set("passive", not on)
	hud.show_banner("Dummies fight back" if on else "Dummies stand still", 1.2)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	var key: int = event.physical_keycode
	if KEYS.has(key):
		spawn_dummy(KEYS[key], player.global_position.x + player.facing * 140.0, player.global_position.y)
	elif key == KEY_B:
		break_nearest()
	elif key == KEY_T:
		set_fight_back(not fight_back)
	elif key == KEY_X:
		clear_dummies()
	elif key == KEY_ESCAPE:
		GameState.go_to_title()


# Runs before the player's own tick (parents go first).
func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	var putting_away: bool = Input.is_action_just_pressed("scythe") and player.scythe_left > 0.0 and player.state == player.State.IDLE
	if putting_away:
		player.scythe_left = 0.0
		player.power = 0.0  # so the same key press does not bring it straight back
		SFX.play("transform", 1.5)
	elif player.scythe_left > 0.0:
		player.scythe_left = player.SCYTHE_TIME
	else:
		player.power = player.POWER_MAX
	player.power_changed.emit(player.power)
	if player.health < player.max_health * 0.4:
		player.health = player.max_health
		player.health_changed.emit(player.health, player.max_health)


func _on_deathblow_ready(ready: bool) -> void:
	hud.mark_deathblow_ready(ready)
	hud.set_hint("E — Deathblow" if ready else HELP)


func _on_enemy_telegraph() -> void:
	pass


func _on_perfect_deflect() -> void:
	_hitstop(0.045)
	_shake(1.1)
