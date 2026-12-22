extends Node

## Music autoload: plays one looping track per scene, read from data/audio.cfg,
## and crossfades between them. In a scene with enemies it switches to the
## battle track while an awake enemy is near the player, and to the boss track
## while the boss fight is on, without any hooks in gameplay code: it only
## reads public state (enemy is_boss / is_dead / phase / _aggro, arena beat).
##
## Fails safe: a missing config or audio file means silence, never an error.

const CONFIG_PATH := "res://data/audio.cfg"
const BUS_NAME := "Music"
const POLL_SEC := 0.25
const SILENT_DB := -60.0

var _tracks: Dictionary = {}        # name -> path
var _scenes: Dictionary = {}        # scene path -> track name
var _battle_track := ""
var _boss_track := ""
var _engage_distance := 560.0
var _calm_delay := 3.0
var _volume_db := -6.0
var _fade_sec := 1.5
var _resume: Array = []

var _players: Array[AudioStreamPlayer] = []
var _active := 0                    # index into _players of the audible one
var _current := ""                  # track name now playing ("" = silence)
var _positions: Dictionary = {}     # track name -> playback position to resume
var _streams: Dictionary = {}       # track name -> AudioStream (or null)
var _tweens: Array = [null, null]

var _scene: Node = null
var _scene_track := ""
var _scene_listed := false
var _poll_left := 0.0
var _calm_left := 0.0
var _fight_track := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_config()
	var bus := _ensure_bus()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = bus
		p.volume_db = SILENT_DB
		add_child(p)
		_players.append(p)


func _notification(what: int) -> void:
	# Stop as soon as the window is asked to close, while the audio thread still
	# runs, so the playback is released before the engine shuts down.
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_release()


func _exit_tree() -> void:
	_release()


func _release() -> void:
	for p in _players:
		p.stop()
		p.stream = null
	_streams.clear()


## Play a track by name right now (crossfade). "" fades to silence.
func play_track(track: String) -> void:
	_switch_to(track)


func current_track() -> String:
	return _current


# --- config --------------------------------------------------------------------

func _load_config() -> void:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(CONFIG_PATH) or cfg.load(CONFIG_PATH) != OK:
		push_warning("Music: %s missing or unreadable, music is off" % CONFIG_PATH)
		return
	if cfg.has_section("music"):
		for k in cfg.get_section_keys("music"):
			_tracks[k] = str(cfg.get_value("music", k, ""))
	if cfg.has_section("scenes"):
		for k in cfg.get_section_keys("scenes"):
			_scenes[k] = str(cfg.get_value("scenes", k, ""))
	_battle_track = str(cfg.get_value("combat", "battle", ""))
	_boss_track = str(cfg.get_value("combat", "boss", ""))
	_engage_distance = float(cfg.get_value("combat", "engage_distance", _engage_distance))
	_calm_delay = float(cfg.get_value("combat", "calm_delay", _calm_delay))
	_volume_db = float(cfg.get_value("settings", "volume_db", _volume_db))
	_fade_sec = maxf(0.05, float(cfg.get_value("settings", "crossfade_sec", _fade_sec)))
	var r = cfg.get_value("settings", "resume_tracks", [])
	if r is Array:
		_resume = r


## Pull the music down under something that must be heard (the snap's clock).
func duck(on: bool) -> void:
	var idx := AudioServer.get_bus_index(BUS_NAME)
	if idx < 0:
		return
	var from := AudioServer.get_bus_volume_db(idx)
	var to := _volume_db - 16.0 if on else _volume_db
	var tw := create_tween()
	tw.tween_method(func(v: float): AudioServer.set_bus_volume_db(idx, v), from, to, 0.35)


func _ensure_bus() -> String:
	var idx := AudioServer.get_bus_index(BUS_NAME)
	if idx < 0:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, BUS_NAME)
		AudioServer.set_bus_send(idx, "Master")
	AudioServer.set_bus_volume_db(idx, _volume_db)
	return BUS_NAME


func _stream_for(track: String) -> AudioStream:
	if _streams.has(track):
		return _streams[track]
	var s: AudioStream = null
	var path := str(_tracks.get(track, ""))
	if path != "" and ResourceLoader.exists(path):
		var res = load(path)
		if res is AudioStream:
			s = res
			if "loop" in s:
				s.set("loop", true)
	elif path != "":
		push_warning("Music: track '%s' file not found: %s" % [track, path])
	_streams[track] = s
	return s


# --- scene watching --------------------------------------------------------------

func _process(delta: float) -> void:
	_poll_left -= delta
	if _poll_left > 0.0:
		return
	_poll_left = POLL_SEC
	var tree := get_tree()
	if tree == null:
		return
	var scene := tree.current_scene
	if scene != _scene:
		_scene = scene
		_fight_track = ""
		_calm_left = 0.0
		_scene_listed = false
		_scene_track = ""
		if is_instance_valid(scene) and _scenes.has(scene.scene_file_path):
			_scene_listed = true
			_scene_track = _scenes[scene.scene_file_path]
	if not is_instance_valid(_scene):
		return
	var want := _scene_track if _scene_listed else _current
	var fight := _fight_state(_scene)
	if fight != "":
		_fight_track = fight
		_calm_left = _calm_delay
	elif _fight_track != "":
		_calm_left -= POLL_SEC
		if _calm_left <= 0.0:
			_fight_track = ""
	if _fight_track != "":
		want = _fight_track
	if want != _current:
		_switch_to(want)


## Returns the boss track, the battle track, or "" for no fight.
func _fight_state(scene: Node) -> String:
	if _battle_track == "" and _boss_track == "":
		return ""
	var enemies := _find_enemies(scene)
	if enemies.is_empty():
		return ""
	var player := _find_player(scene)
	var beat_name := _beat_name(scene)
	if beat_name in ["FORK", "ENDING", "INTRO"]:
		return ""
	var battle := false
	for e in enemies:
		if not is_instance_valid(e) or e.get("is_dead") == true:
			continue
		var ph = e.get("phase")
		var awake: bool = e.get("_aggro") == true or (ph is int and ph != 0)
		var dist := INF
		if player != null and e is Node2D:
			dist = (e as Node2D).global_position.distance_to(player.global_position)
		if e.get("is_boss") == true:
			if _boss_track != "" and (beat_name == "BOSS" or (awake and dist < _engage_distance * 1.6)):
				return _boss_track
			continue
		if awake and dist < _engage_distance:
			battle = true
	return _battle_track if battle else ""


func _find_enemies(scene: Node) -> Array:
	var out: Array = []
	var root := scene.get_node_or_null("Enemies")
	if root != null:
		for c in root.get_children():
			if "is_boss" in c and "is_dead" in c:
				out.append(c)
	for n in get_tree().get_nodes_in_group("enemies"):
		if n not in out and "is_dead" in n:
			out.append(n)
	return out


func _find_player(scene: Node) -> Node2D:
	var p = scene.get("player")
	if p is Node2D and is_instance_valid(p):
		return p
	var n := scene.get_node_or_null("Player")
	if n is Node2D:
		return n
	var g := get_tree().get_first_node_in_group("player")
	return g as Node2D


func _beat_name(scene: Node) -> String:
	var b = scene.get("beat")
	if b == null or scene.get_script() == null:
		return ""
	var consts: Dictionary = scene.get_script().get_script_constant_map()
	var e = consts.get("Beat")
	if e is Dictionary:
		for k in e:
			if e[k] == b:
				return str(k)
	return ""


# --- playback ------------------------------------------------------------------

func _switch_to(track: String) -> void:
	if track == _current:
		return
	var old := _players[_active]
	if _current != "" and old.playing and _current in _resume:
		_positions[_current] = old.get_playback_position()
	_fade(_active, SILENT_DB, true)
	_current = track
	var stream := _stream_for(track) if track != "" else null
	if stream == null:
		return
	_active = 1 - _active
	var p := _players[_active]
	p.stop()
	p.stream = stream
	p.volume_db = SILENT_DB
	var from := 0.0
	if track in _resume:
		from = float(_positions.get(track, 0.0))
		var length := stream.get_length()
		if length > 0.0:
			from = fmod(from, length)
	p.play(from)
	_fade(_active, 0.0, false)


func _fade(i: int, to_db: float, stop_after: bool) -> void:
	var p := _players[i]
	if _tweens[i] != null and _tweens[i].is_valid():
		_tweens[i].kill()
	var tw := create_tween()
	_tweens[i] = tw
	var from_lin := db_to_linear(p.volume_db)
	var to_lin := db_to_linear(to_db)
	tw.tween_method(func(v: float): p.volume_db = linear_to_db(maxf(v, 0.0001)), from_lin, to_lin, _fade_sec)
	if stop_after:
		tw.tween_callback(p.stop)
