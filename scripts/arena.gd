extends Node2D

## Torii Path — first mini level.
## Road (tutorial shades) → villager ambush (timed) → bamboo grove → Ashen Blade
## (execute or spare) → shrine fork (take the blade or walk through the torii) → credits.

enum Beat { INTRO, PATH, AMBUSH, BOSS, FORK, ENDING }

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const GROUND_Y := 366.0

const ROAD_SHADES := [620.0, 980.0]
const GROVE_SHADES := [1840.0, 2020.0, 2180.0]
const VILLAGER_X := 1420.0
const CAPTOR_X := 1500.0
const AMBUSH_TRIGGER_X := 1150.0
const AMBUSH_TIME := 8.0
const BOSS_X := 2460.0
const TORII_X := 2720.0
const BLADE_PICKUP_RADIUS := 56.0
## Closer camera so characters read at a Gurei-like size.
const BASE_ZOOM := Vector2(1.1, 1.1)
const CAM_OFFSET := Vector2(70, -150)

var beat: Beat = Beat.INTRO
var _camera_shake: float = 0.0
var _hitstop_left: float = 0.0
var _taught_parry: bool = false
var _path_enemies: Array = []
var _captor: Combatant = null
var _boss: Combatant = null
var _hud_target: Combatant = null
var _ambush_started: bool = false
var _ambush_left: float = 0.0
var _blade_pickup: Node2D = null
var _finishing: bool = false

@onready var player: Combatant = $Player
@onready var ally = $Ally
@onready var camera: Camera2D = $Camera2D
@onready var hud = $HUD
@onready var threat: ColorRect = $ThreatBolt
@onready var fade: ColorRect = $UIFade/Fade
## All visuals of the level live here (see LevelArt); swapped via data/art_set.cfg.
var level_art: LevelArt
@onready var enemies_root: Node2D = $Enemies


func _ready() -> void:
	Engine.time_scale = 1.0
	fade.modulate.a = 1.0
	threat.visible = false
	var legacy := get_node_or_null("Enemy")
	if legacy:
		legacy.queue_free()

	ally.global_position = Vector2(VILLAGER_X, GROUND_Y)
	level_art = ArtLibrary.make_level_art("torii_path")
	add_child(level_art)
	level_art.build(self, {
		"ground_y": GROUND_Y, "torii_x": TORII_X, "villager_x": VILLAGER_X, "boss_x": BOSS_X,
		"road_shades": ROAD_SHADES, "grove_shades": GROVE_SHADES,
	})
	_spawn_level_enemies()
	hud.setup(player, null)
	hud.show_banner("Torii Path", 1.4)
	camera.zoom = BASE_ZOOM
	# Room above for sky and kanji; less dead ground below the path.
	camera.limit_top = -900
	camera.limit_bottom = 640

	player.perfect_deflect.connect(_on_perfect_deflect)
	player.requested_deathblow.connect(_on_deathblow)
	player.deathblow_hit.connect(_on_deathblow_hit)
	player.died.connect(_on_player_died)
	player.deathblow_ready_changed.connect(_on_deathblow_ready)
	ally.died.connect(_on_ally_died)

	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 0.0, 0.85)
	tw.tween_callback(func ():
		beat = Beat.PATH
		hud.set_hint("Walk the path — RMB parries as they strike")
	)


func _spawn_enemy(x: float, label: String, boss: bool = false) -> Combatant:
	var e: Combatant = ENEMY_SCENE.instantiate()
	enemies_root.add_child(e)
	e.global_position = Vector2(x, GROUND_Y)
	e.configure(boss, label)
	e.setup(player)
	e.attack_resolved.connect(_on_enemy_attack_resolved)
	if e.has_signal("telegraph_started"):
		e.telegraph_started.connect(_on_enemy_telegraph)
	return e


func _spawn_level_enemies() -> void:
	for x in ROAD_SHADES:
		var e := _spawn_enemy(x, "Path Shade")
		e.defeated.connect(_on_path_enemy_defeated.bind(e))
		_path_enemies.append(e)

	_captor = _spawn_enemy(CAPTOR_X, "Shade Captor")
	_captor.face_toward(VILLAGER_X)
	_captor.defeated.connect(_on_captor_defeated)
	_path_enemies.append(_captor)

	for i in GROVE_SHADES.size():
		var e := _spawn_enemy(GROVE_SHADES[i], "Grove Shade")
		if i == GROVE_SHADES.size() - 1:
			# One tougher shade guards the grove exit.
			e.display_name = "Grove Warden"
			e.max_health = 80.0
			e.max_posture = 80.0
			e.health = e.max_health
			e.modulate = Color(0.75, 0.72, 0.95)
			e.remember_modulate()
		e.defeated.connect(_on_path_enemy_defeated.bind(e))
		_path_enemies.append(e)

	_boss = _spawn_enemy(BOSS_X, "Ashen Blade", true)
	_boss.defeated.connect(_on_boss_defeated)
	_boss.posture_broken.connect(_on_boss_posture_broken)


func _process(delta: float) -> void:
	if _hitstop_left > 0.0:
		_hitstop_left -= delta
		if _hitstop_left <= 0.0:
			Engine.time_scale = 1.0
			_hitstop_left = 0.0
		else:
			Engine.time_scale = 0.45

	if is_instance_valid(player) and not player.is_dead and beat != Beat.ENDING:
		var target := player.global_position + CAM_OFFSET
		camera.global_position = camera.global_position.lerp(target, 0.08)
		_update_hud_target()

	if _camera_shake > 0.0:
		_camera_shake = maxf(0.0, _camera_shake - delta * 16.0)
		camera.offset = Vector2(sin(Time.get_ticks_msec() * 0.035) * _camera_shake * 0.25, 0.0)
	else:
		camera.offset = Vector2.ZERO

	match beat:
		Beat.PATH:
			if not _ambush_started and player.global_position.x >= AMBUSH_TRIGGER_X:
				_start_ambush()
		Beat.AMBUSH:
			_tick_ambush(delta)
		Beat.FORK:
			_tick_fork()


# --- Choice 1: the villager ambush (timed) -----------------------------------

func _start_ambush() -> void:
	_ambush_started = true
	beat = Beat.AMBUSH
	_ambush_left = AMBUSH_TIME
	SFX.play("telegraph", 0.7)
	hud.show_banner("\"Please — someone!\"", 1.6)
	if is_instance_valid(_captor):
		_captor._aggro = true


func _tick_ambush(delta: float) -> void:
	if GameState.get_flag("villager_resolved"):
		return
	_ambush_left -= delta
	hud.set_hint("Save the villager — %d" % ceili(maxf(_ambush_left, 0.0)))
	if _ambush_left <= 0.0:
		_villager_lost()


func _on_captor_defeated() -> void:
	if GameState.get_flag("villager_resolved"):
		_check_path_cleared()
		return
	GameState.record_choice("villager_resolved", true)
	GameState.record_choice("saved_villager", true)
	ally.label.text = "Villager"
	hud.show_banner("\"Thank you... the shrine is ahead.\"", 2.0)
	hud.set_hint("Into the grove")
	beat = Beat.PATH
	_check_path_cleared()


func _villager_lost() -> void:
	GameState.record_choice("villager_resolved", true)
	GameState.record_choice("saved_villager", false)
	beat = Beat.PATH
	hud.set_hint("")
	var from: Vector2 = _captor.global_position if is_instance_valid(_captor) else ally.global_position + Vector2(60, 0)
	threat.visible = true
	threat.modulate = Color(0.85, 0.18, 0.12, 0.0)
	threat.size = Vector2(10, 52)
	threat.global_position = from + Vector2(0, -90)
	var tw := create_tween()
	tw.tween_property(threat, "modulate:a", 1.0, 0.15)
	tw.parallel().tween_property(threat, "global_position", ally.global_position + Vector2(2, -18), 0.35)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func ():
		threat.visible = false
		ally.play_death_cinematic()
		_shake(1.1)
		_hitstop(0.045)
		hud.show_banner("Too late", 1.6)
		level_art.set_mood("dim", 0.6)
	)


func _on_ally_died() -> void:
	# The villager's death is a choice outcome, not the end of the run.
	pass


# --- Path and boss -------------------------------------------------------------

func _alive_path_count() -> int:
	var n := 0
	for e in _path_enemies:
		if is_instance_valid(e) and not e.is_dead:
			n += 1
	return n


func _on_path_enemy_defeated(_e: Combatant) -> void:
	_check_path_cleared()


func _check_path_cleared() -> void:
	if beat == Beat.BOSS or beat == Beat.FORK or beat == Beat.ENDING:
		return
	if _alive_path_count() == 0 and GameState.get_flag("villager_resolved"):
		hud.show_banner("The gate waits...", 1.2)
		_begin_boss()


func _update_hud_target() -> void:
	var best: Combatant = null
	var best_d := 99999.0
	var candidates: Array = []
	for e in _path_enemies:
		if is_instance_valid(e) and not e.is_dead:
			candidates.append(e)
	if is_instance_valid(_boss) and not _boss.is_dead and (beat == Beat.BOSS or absf(player.global_position.x - _boss.global_position.x) < 360.0):
		candidates.append(_boss)

	for e in candidates:
		var d := absf(e.global_position.x - player.global_position.x)
		if d < best_d:
			best_d = d
			best = e

	if best != _hud_target:
		_hud_target = best
		if best != null:
			hud.set_enemy_target(best, best.display_name if "display_name" in best else "Foe")
		else:
			hud.hide_enemy()


func _begin_boss() -> void:
	if beat == Beat.BOSS:
		return
	beat = Beat.BOSS
	hud.show_banner("Ashen Blade", 1.8)
	hud.set_hint("Break his posture twice. The second time, you decide.")
	if is_instance_valid(_boss):
		_boss._aggro = true
		hud.set_enemy_target(_boss, "Ashen Blade")


# --- Choice 2: execute or spare ------------------------------------------------

func _on_boss_posture_broken() -> void:
	if is_instance_valid(_boss) and _boss.is_final_deathblow():
		hud.show_banner("\"...Finish it, or don't.\"", 1.6)
		hud.set_hint("E — execute   ·   Q — sheathe your blade and spare him")


func _unhandled_input(event: InputEvent) -> void:
	if beat != Beat.BOSS or not event.is_action_pressed("spare"):
		return
	if not is_instance_valid(_boss) or _boss.is_dead:
		return
	if not (_boss.is_posture_broken and _boss.is_final_deathblow()):
		return
	GameState.record_choice("spared_boss", true)
	GameState.duel_won = true
	_boss.yield_and_leave()
	hud.hide_enemy()
	hud.mark_deathblow_ready(false)
	hud.show_banner("\"You'd let me live? ...Then I owe you that much.\"", 2.4)
	_enter_fork(false)


func _on_boss_defeated() -> void:
	if beat != Beat.BOSS and beat != Beat.PATH:
		return
	Engine.time_scale = 1.0
	GameState.duel_won = true
	GameState.record_choice("boss_executed", true)
	hud.hide_enemy()
	hud.mark_deathblow_ready(false)
	hud.show_banner("The Ashen Blade falls.", 1.6)
	_enter_fork(true)


# --- Choice 3: the shrine fork -------------------------------------------------

func _enter_fork(blade_dropped: bool) -> void:
	beat = Beat.FORK
	if blade_dropped and is_instance_valid(_boss):
		_blade_pickup = level_art.make_pickup("ashen_blade", _boss.global_position + Vector2(0, -6))
		add_child(_blade_pickup)
		hud.set_hint("E — take the Ashen Blade   ·   or walk on through the torii →")
	else:
		hud.set_hint("Walk on through the torii →")


func _tick_fork() -> void:
	if _finishing:
		return
	if is_instance_valid(_blade_pickup):
		var near := absf(player.global_position.x - _blade_pickup.global_position.x) <= BLADE_PICKUP_RADIUS
		_blade_pickup.modulate = Color(1.3, 1.15, 0.9) if near else Color.WHITE
		if near and Input.is_action_just_pressed("deathblow"):
			GameState.record_choice("took_blade", true)
			_blade_pickup.queue_free()
			SFX.play("deathblow", 0.7)
			_shake(1.2)
			hud.show_banner("The blade is warm in your hand.", 1.6)
			_finish_run(1.8)
			return
	if player.global_position.x >= TORII_X:
		hud.show_banner("You pass beneath the torii.", 1.6)
		_finish_run(1.6)


func _finish_run(delay: float) -> void:
	if _finishing:
		return
	_finishing = true
	beat = Beat.ENDING
	hud.set_hint("")
	player.set_physics_process(false)
	await get_tree().create_timer(delay).timeout
	Engine.time_scale = 1.0
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 1.0, 1.4)
	tw.tween_callback(func (): GameState.finish_run())


# --- Feedback ------------------------------------------------------------------

func _on_perfect_deflect() -> void:
	_hitstop(0.045)
	_shake(1.15)
	_parry_zoom_punch()
	if beat == Beat.BOSS:
		GameState.record_choice("boss_parries", int(GameState.get_flag("boss_parries", 0)) + 1)
	if not _taught_parry:
		_taught_parry = true
		hud.set_hint("Good — fill their gold posture bar, then press E")


func _on_deathblow_hit() -> void:
	_hitstop(float(player.get("finisher").get("stop", 0.1)))
	_shake(float(player.get("finisher").get("shake", 1.6)))


func _on_deathblow() -> void:
	_hitstop(0.08)
	_shake(float(player.get("finisher").get("shake", 1.6)) * 0.5)
	var punch := create_tween()
	punch.tween_property(camera, "zoom", BASE_ZOOM * float(player.get("finisher").get("zoom", 1.16)), 0.08)
	punch.tween_property(camera, "zoom", BASE_ZOOM, 0.28)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if beat != Beat.AMBUSH:
		hud.set_hint("")


func _parry_zoom_punch() -> void:
	var base := BASE_ZOOM
	var tw := create_tween()
	tw.tween_property(camera, "zoom", base * 1.06, 0.05)
	tw.tween_property(camera, "zoom", base, 0.18)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _on_deathblow_ready(ready: bool) -> void:
	if ready and (beat == Beat.PATH or beat == Beat.BOSS):
		var final_boss: bool = beat == Beat.BOSS and is_instance_valid(_boss) and _boss.is_posture_broken and _boss.is_final_deathblow()
		if not final_boss:
			hud.set_hint("E — Deathblow")
		hud.mark_deathblow_ready(true)
	elif not ready:
		hud.mark_deathblow_ready(false)


func _on_enemy_telegraph() -> void:
	if (beat == Beat.PATH or beat == Beat.BOSS) and not _taught_parry:
		hud.set_hint("RMB now — parry!")


func _on_enemy_attack_resolved(deflected: bool) -> void:
	if not deflected:
		_shake(0.7)


func _hitstop(duration: float) -> void:
	_hitstop_left = maxf(_hitstop_left, duration)


func _shake(amount: float) -> void:
	_camera_shake = maxf(_camera_shake, amount)


func _on_player_died() -> void:
	Engine.time_scale = 1.0
	hud.show_banner("Fallen...", 1.5)
	await get_tree().create_timer(1.8).timeout
	GameState.go_to_title()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
