extends Node2D

## The Ridge: the tutorial level before the Torii Path (Hollow Knight King's Pass style).
## Everything about the level's shape lives in data/levels/ridge.json: platforms,
## thorns, shrines, hints, signs, enemies, the gate and the exit. This script builds
## invisible collision from it, spawns the enemies, teaches the controls as the player
## reaches each part, and hands the art the same data (LevelArt "level_ridge").

const LAYOUT_PATH := "res://data/levels/ridge.json"
const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const BASE_ZOOM := Vector2(1.1, 1.1)
const CAM_OFFSET := Vector2(0, -120)
const LOOK_AHEAD := 90.0
const HAZARD_DAMAGE := 15.0
const SIGN_RANGE := 46.0
const SHRINE_RANGE := 48.0

## Where the next load starts: survives the scene reload after a death.
static var resume_checkpoint := ""

var layout: Dictionary = {}
var level_art: LevelArt
var _enemies: Array = []
var _gates := {}
var _hazards: Array = []        # Rect2
var _hints: Array = []
var _hint_index := -1
var _signs_read := {}
var _safe_pos := Vector2.ZERO
var _respawning := false
var _finishing := false
var _camera_shake := 0.0
var _hitstop_left := 0.0
var _look := 0.0
var _taught_parry := false
var _warden: Combatant = null
var _warden_met := false
var _hud_target: Combatant = null
var _rested := {}
var _kill_y := 900.0

@onready var player: Combatant = $Player
@onready var camera: Camera2D = $Camera2D
@onready var hud = $HUD
@onready var fade: ColorRect = $UIFade/Fade
@onready var enemies_root: Node2D = $Enemies


func _ready() -> void:
	Engine.time_scale = 1.0
	fade.modulate.a = 1.0
	layout = _load_layout()
	_kill_y = float(layout.get("kill_y", 900.0))
	_build_collision()
	level_art = ArtLibrary.make_level_art("ridge")
	add_child(level_art)
	move_child(level_art, 0)
	level_art.build(self, layout)
	_spawn_enemies()
	_hints = layout.get("hints", []).duplicate()
	_hints.sort_custom(func (a, b): return float(a["x"]) < float(b["x"]))

	var start: Vector2 = _checkpoint_pos(resume_checkpoint)
	player.global_position = start
	_safe_pos = start
	if resume_checkpoint != "":
		_rested[resume_checkpoint] = true
		level_art.event(&"shrine_rest", {"id": resume_checkpoint})

	hud.setup(player, null)
	hud.set_hint("")
	_setup_camera()
	player.perfect_deflect.connect(_on_perfect_deflect)
	player.requested_deathblow.connect(_on_deathblow)
	player.deathblow_hit.connect(_on_deathblow_hit)
	player.deathblow_ready_changed.connect(_on_deathblow_ready)
	player.died.connect(_on_player_died)

	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 0.0, 1.2)
	if resume_checkpoint == "":
		tw.parallel().tween_callback(func (): hud.show_banner(str(layout.get("name", "The Ridge")), 2.2)).set_delay(0.5)


func _load_layout() -> Dictionary:
	var f := FileAccess.open(LAYOUT_PATH, FileAccess.READ)
	if f == null:
		push_error("Ridge: cannot read %s" % LAYOUT_PATH)
		return {}
	var data = JSON.parse_string(f.get_as_text())
	return data if data is Dictionary else {}


static func _rect(a: Array) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))


func _add_block(r: Rect2, node_name: String) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = r.size
	var col := CollisionShape2D.new()
	col.shape = shape
	col.position = r.get_center()
	body.add_child(col)
	add_child(body)
	return body


func _build_collision() -> void:
	for s in layout.get("solids", []):
		_add_block(_rect(s["rect"]), "Solid_" + str(s.get("id", "")))
	for w in layout.get("walls", []):
		_add_block(_rect(w["rect"]), "Wall_" + str(w.get("id", "")))
	for g in layout.get("gates", []):
		_gates[str(g["id"])] = _add_block(_rect(g["rect"]), "Gate_" + str(g["id"]))
	for h in layout.get("hazards", []):
		_hazards.append(_rect(h["rect"]))


func _checkpoint_pos(id: String) -> Vector2:
	for c in layout.get("checkpoints", []):
		if str(c["id"]) == id:
			return Vector2(float(c["pos"][0]), float(c["pos"][1]))
	var sp: Array = layout.get("spawn", [90, 400])
	return Vector2(float(sp[0]), float(sp[1]))


func _spawn_enemies() -> void:
	for e in layout.get("enemies", []):
		var pos := Vector2(float(e["pos"][0]), float(e["pos"][1]))
		var foe: Combatant = null
		match str(e["type"]):
			"crawler":
				var c := Crawler.new()
				if e.has("patrol"):
					c.patrol = Vector2(float(e["patrol"][0]), float(e["patrol"][1]))
				foe = c
			"flyer":
				foe = Flyer.new()
			"shade", "warden":
				foe = ENEMY_SCENE.instantiate()
		if foe == null:
			continue
		foe.position = pos  # before add_child: a flyer remembers where it started
		enemies_root.add_child(foe)
		if foe is Creature:
			foe.setup(player)
			foe.defeated.connect(_on_enemy_defeated.bind(foe))
		else:
			foe.configure(false, str(e.get("name", "Shade")))
			foe.setup(player)
			if str(e["type"]) == "warden":
				foe.max_health = 90.0
				foe.max_posture = 75.0
				foe.health = foe.max_health
				foe.modulate = Color(0.78, 0.74, 0.98)
				foe.remember_modulate()
				_warden = foe
			foe.defeated.connect(_on_enemy_defeated.bind(foe))
			foe.attack_resolved.connect(_on_enemy_attack_resolved)
			foe.telegraph_started.connect(_on_enemy_telegraph)
		_enemies.append(foe)


func _setup_camera() -> void:
	var b: Array = layout.get("bounds", [-400, -700, 7400, 1000])
	camera.position_smoothing_enabled = false
	camera.zoom = BASE_ZOOM
	camera.limit_left = int(b[0])
	camera.limit_top = int(b[1])
	camera.limit_right = int(b[2])
	camera.limit_bottom = int(b[3]) - 120
	camera.global_position = player.global_position + CAM_OFFSET


# --- Per frame -------------------------------------------------------------------

func _process(delta: float) -> void:
	if _hitstop_left > 0.0:
		_hitstop_left -= delta
		Engine.time_scale = 1.0 if _hitstop_left <= 0.0 else 0.45
	_update_camera(delta)
	if _finishing or not is_instance_valid(player) or player.is_dead:
		return
	_update_hints()
	_update_signs()
	_update_shrines()
	_update_warden()
	_update_hud_target()
	_check_exit()


func _physics_process(_delta: float) -> void:
	if _respawning or _finishing or not is_instance_valid(player) or player.is_dead:
		return
	var feet: Vector2 = player.global_position
	var body := Rect2(feet + Vector2(-9, -40), Vector2(18, 38))
	for h in _hazards:
		if h.intersects(body):
			_hazard_hit()
			return
	if feet.y > _kill_y:
		_hazard_hit()
		return
	# Remember solid ground well away from any thorns, to put the player back on.
	if player.is_on_floor() and not _near_hazard(feet.x, 70.0):
		_safe_pos = feet


func _near_hazard(x: float, margin: float) -> bool:
	for h in _hazards:
		if x > h.position.x - margin and x < h.end.x + margin:
			return true
	return false


func _update_camera(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var dir := float(player.facing)
	_look = move_toward(_look, dir * LOOK_AHEAD, 160.0 * delta)
	var target: Vector2 = player.global_position + CAM_OFFSET + Vector2(_look, 0)
	var k := 1.0 - exp(-delta * 6.0)
	var ky := 1.0 - exp(-delta * (9.0 if player.velocity.y > 300.0 else 4.0))
	camera.global_position = Vector2(lerpf(camera.global_position.x, target.x, k), lerpf(camera.global_position.y, target.y, ky))
	if _camera_shake > 0.0:
		_camera_shake = maxf(0.0, _camera_shake - delta * 16.0)
		camera.offset = Vector2(sin(Time.get_ticks_msec() * 0.035), cos(Time.get_ticks_msec() * 0.041) * 0.5) * _camera_shake * 2.5
	else:
		camera.offset = Vector2.ZERO


func _update_hints() -> void:
	var x: float = player.global_position.x
	var idx := _hint_index
	while idx + 1 < _hints.size() and x >= float(_hints[idx + 1]["x"]):
		idx += 1
	if idx != _hint_index:
		_hint_index = idx
		if idx >= 0:
			hud.set_hint(str(_hints[idx]["text"]))


func _update_signs() -> void:
	for s in layout.get("signs", []):
		var id := str(s["id"])
		if _signs_read.has(id):
			continue
		if absf(player.global_position.x - float(s["x"])) < SIGN_RANGE:
			_signs_read[id] = true
			hud.show_banner(str(s["text"]), 4.2)


func _update_shrines() -> void:
	for c in layout.get("checkpoints", []):
		if not c.get("shrine", false):
			continue
		var id := str(c["id"])
		var pos := Vector2(float(c["pos"][0]), float(c["pos"][1]))
		if _rested.has(id) or player.global_position.distance_to(pos) > SHRINE_RANGE:
			continue
		_rested[id] = true
		resume_checkpoint = id
		player.health = player.max_health
		player.health_changed.emit(player.health, player.max_health)
		level_art.event(&"shrine_rest", {"id": id})
		level_art.event(&"checkpoint", {"id": id})
		SFX.play("parry", 0.6)
		hud.show_banner("Rested. The shrine will remember you.", 2.4)


func _update_warden() -> void:
	if _warden_met or not is_instance_valid(_warden):
		return
	if absf(player.global_position.x - _warden.global_position.x) < 420.0:
		_warden_met = true
		hud.show_banner(_warden.display_name, 1.8)
		hud.set_hint("Break its posture, then E — deathblow")


func _update_hud_target() -> void:
	var best: Combatant = null
	var best_d := 340.0
	for e in _enemies:
		if not is_instance_valid(e) or e.is_dead:
			continue
		var d: float = e.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = e
	if best != _hud_target:
		_hud_target = best
		if best != null:
			hud.set_enemy_target(best, str(best.display_name))
		else:
			hud.hide_enemy()


func _check_exit() -> void:
	var ex: Dictionary = layout.get("exit", {})
	if ex.is_empty():
		return
	if _rect(ex["rect"]).has_point(player.global_position + Vector2(0, -20)):
		_leave()


# --- Thorns, death, exit --------------------------------------------------------

func _hazard_hit() -> void:
	_respawning = true
	player.take_damage(HAZARD_DAMAGE, 0.0)
	SFX.play("hit", 0.8)
	_shake(1.2)
	_hitstop(0.06)
	if player.is_dead:
		return
	player.set_physics_process(false)
	player.reset_moves()
	player.velocity = Vector2.ZERO
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 1.0, 0.22)
	tw.tween_callback(func ():
		player.global_position = _safe_pos
		player.velocity = Vector2.ZERO
		camera.global_position = _safe_pos + CAM_OFFSET
	)
	tw.tween_interval(0.18)
	tw.tween_callback(func (): player.set_physics_process(true))
	tw.tween_property(fade, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func (): _respawning = false)


func _on_player_died() -> void:
	Engine.time_scale = 1.0
	hud.show_banner("Fallen...", 1.5)
	await get_tree().create_timer(1.7).timeout
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 1.0, 0.6)
	await tw.finished
	get_tree().reload_current_scene()


func _leave() -> void:
	if _finishing:
		return
	_finishing = true
	resume_checkpoint = ""
	hud.set_hint("")
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 1.0, 1.1)
	tw.tween_callback(func (): GameState.go_to_arena())


# --- Combat feedback ------------------------------------------------------------

func _on_enemy_defeated(foe: Combatant) -> void:
	if foe == _warden:
		for g in layout.get("gates", []):
			if str(g.get("opens_when", "")) == "warden_defeated":
				_open_gate(str(g["id"]))
		hud.hide_enemy()
		hud.show_banner("The gate opens.", 2.0)
		hud.set_hint("The Torii Path lies below →")


func _open_gate(id: String) -> void:
	if not _gates.has(id):
		return
	var body: StaticBody2D = _gates[id]
	_gates.erase(id)
	body.queue_free()
	level_art.event(&"gate_open", {"id": id})
	SFX.play("deathblow", 0.55)
	_shake(1.4)


func _on_perfect_deflect() -> void:
	_hitstop(0.045)
	_shake(1.1)
	var tw := create_tween()
	tw.tween_property(camera, "zoom", BASE_ZOOM * 1.06, 0.05)
	tw.tween_property(camera, "zoom", BASE_ZOOM, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if not _taught_parry:
		_taught_parry = true
		hud.set_hint("Parried! Each parry fills its gold posture bar. When it breaks — E")


func _on_deathblow_hit() -> void:
	_hitstop(float(player.get("finisher").get("stop", 0.1)))
	_shake(float(player.get("finisher").get("shake", 1.6)))


func _on_deathblow() -> void:
	_hitstop(0.08)
	_shake(float(player.get("finisher").get("shake", 1.6)) * 0.5)
	var punch := create_tween()
	punch.tween_property(camera, "zoom", BASE_ZOOM * float(player.get("finisher").get("zoom", 1.16)), 0.08)
	punch.tween_property(camera, "zoom", BASE_ZOOM, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _on_deathblow_ready(ready: bool) -> void:
	hud.mark_deathblow_ready(ready)
	if ready:
		hud.set_hint("E — Deathblow")
	elif _hint_index >= 0 and not _warden_met:
		hud.set_hint(str(_hints[_hint_index]["text"]))


func _on_enemy_telegraph() -> void:
	if not _taught_parry:
		hud.set_hint("RMB now — parry!")


func _on_enemy_attack_resolved(deflected: bool) -> void:
	if not deflected:
		_shake(0.7)


func _hitstop(duration: float) -> void:
	_hitstop_left = maxf(_hitstop_left, duration)


func _shake(amount: float) -> void:
	_camera_shake = maxf(_camera_shake, amount)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
