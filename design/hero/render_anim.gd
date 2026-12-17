extends SceneTree

## Renders character moves to raw frame strips; export.py turns them into game sheets.
## Run: Godot_v4.3-stable_win64_console.exe --path . -s res://design/hero/render_anim.gd -- <profile> [clip ...]
## Profiles: hero, boss, shade, villager, hero_title (seated title key art, larger render).

const Puppet := preload("res://design/hero/puppet.gd")
const RAW := "res://design/hero/out/raw/"
const CELL := Vector2i(720, 480)
const FOOT := Vector2(260, 440)
const ZOOM := 0.4
const DT := 1.0 / 120.0

## clip: [frames, fps, loops]
const HERO := {"idle": [48, 16.8, true], "walk": [24, 24.0, true], "run": [16, 33.1, true], "jump": [15, 48.0, false],
	"fall": [8, 12.0, true], "dead": [27, 30.0, false], "hang": [16, 10.0, true], "dash": [4, 24.0, true],
	"s_idle": [16, 10.0, true], "s_run": [16, 33.1, true], "s_jump": [4, 12.0, true], "s_fall": [4, 12.0, true], "s_dash": [4, 24.0, true],
	"deathblow": [23, 30.0, false],
	"f_cross": [46, 48.0, false],
	"f_pass": [51, 48.0, false],
	"f_turn": [49, 48.0, false],
	"f_sever": [70, 48.0, false],
	"f_reverse": [56, 48.0, false],
	"f_thrust": [56, 48.0, false],
	"f_plunge": [44, 48.0, false],
	"f_sweep": [41, 48.0, false],
	"f_drive": [46, 48.0, false],
	"f_flick": [46, 48.0, false],
	"f_pierce": [46, 48.0, false],
	"f_snip": [46, 48.0, false],
	"s_finisher": [44, 48.0, false],
	"sheathe": [27, 48.0, false],
	"s_swing1": [17, 48.0, false],
	"s_swing2": [17, 48.0, false],
	"s_swing3": [24, 48.0, false],
	"s_spin": [20, 48.0, false],
	"s_parry": [14, 48.0, false],
	"s_hurt": [15, 48.0, false],
	"s_double_jump": [17, 48.0, false],
	"double_jump": [17, 48.0, false],
	"swing": [19, 48.0, false],
	"swing_b": [19, 48.0, false],
	"parry": [14, 48.0, false],
	"hurt": [15, 48.0, false],
	"climb": [15, 48.0, false],
	"transform": [59, 48.0, false],
	"drain": [126, 48.0, false],
	"k_air": [18, 48.0, false],
	"k_heavy_hold": [16, 12.0, true],
	"k_heavy": [30, 48.0, false],
	"kd_idle": [20, 12.5, true],
	"kd_run": [16, 33.1, true],
	"kd_fall": [8, 12.0, true],
	"kd_dash": [4, 24.0, true],
	"kd_jump": [15, 48.0, false],
	"kd_apex": [13, 48.0, false],
	"kd_land": [11, 48.0, false],
	"kd_run_start": [7, 48.0, false],
	"kd_run_stop": [12, 48.0, false],
	"kd_turn": [7, 48.0, false],
	"kd_double_jump": [17, 48.0, false],
	"apex": [13, 48.0, false],
	"land": [11, 48.0, false],
	"run_start": [7, 48.0, false],
	"run_stop": [12, 48.0, false],
	"turn": [7, 48.0, false],
	"heal": [49, 48.0, false],
	"chain_throw": [13, 48.0, false], "chain_zip": [15, 48.0, false], "wall_cling": [14, 10.0, true],
	"sp_chain_throw": [13, 48.0, false], "sp_chain_zip": [15, 48.0, false], "sp_wall_cling": [14, 10.0, true],
	"bw_chain_throw": [13, 48.0, false], "bw_chain_zip": [15, 48.0, false], "bw_wall_cling": [14, 10.0, true],
	"kd_chain_throw": [13, 48.0, false], "kd_chain_zip": [15, 48.0, false], "kd_wall_cling": [14, 10.0, true],
	"k_3": [26, 48.0, false],
	"k_up": [18, 48.0, false],
	"k_down": [18, 48.0, false],
	"k_dash": [21, 48.0, false],
	"k_counter": [23, 48.0, false],
	"f_air": [44, 48.0, false],
	"f_counter": [47, 48.0, false],
	"sp_idle": [20, 12.5, true],
	"sp_run": [16, 33.1, true],
	"sp_fall": [8, 12.0, true],
	"sp_dash": [4, 24.0, true],
	"sp_jump": [15, 48.0, false],
	"sp_apex": [13, 48.0, false],
	"sp_land": [11, 48.0, false],
	"sp_run_start": [7, 48.0, false],
	"sp_run_stop": [12, 48.0, false],
	"sp_turn": [7, 48.0, false],
	"sp_double_jump": [17, 48.0, false],
	"sp_parry": [14, 48.0, false],
	"sp_hurt": [15, 48.0, false],
	"bw_idle": [20, 12.5, true],
	"bw_run": [16, 33.1, true],
	"bw_fall": [8, 12.0, true],
	"bw_dash": [4, 24.0, true],
	"bw_jump": [15, 48.0, false],
	"bw_apex": [13, 48.0, false],
	"bw_land": [11, 48.0, false],
	"bw_run_start": [7, 48.0, false],
	"bw_run_stop": [12, 48.0, false],
	"bw_turn": [7, 48.0, false],
	"bw_double_jump": [17, 48.0, false],
	"bw_parry": [14, 48.0, false],
	"bw_hurt": [15, 48.0, false],
	"ch_idle": [20, 12.5, true],
	"ch_run": [16, 33.1, true],
	"ch_fall": [8, 12.0, true],
	"ch_dash": [4, 24.0, true],
	"ch_jump": [15, 48.0, false],
	"ch_apex": [13, 48.0, false],
	"ch_land": [11, 48.0, false],
	"ch_run_start": [7, 48.0, false],
	"ch_run_stop": [12, 48.0, false],
	"ch_turn": [7, 48.0, false],
	"ch_double_jump": [17, 48.0, false],
	"ch_parry": [14, 48.0, false],
	"ch_hurt": [15, 48.0, false],
	"sp_1": [19, 48.0, false],
	"sp_2": [23, 48.0, false],
	"sp_3": [28, 48.0, false],
	"sp_charge": [26, 48.0, false],
	"sp_up": [20, 48.0, false],
	"sp_down": [21, 48.0, false],
	"sp_finisher": [49, 48.0, false],
	"sp_air": [20, 48.0, false],
	"sp_rush": [21, 48.0, false],
	"bw_counter": [24, 48.0, false],
	"bw_ult": [48, 48.0, false],
	"sp_ult": [55, 48.0, false],
	"k_ult": [72, 48.0, false],
	"snap": [24, 48.0, false],
	"dg_ult": [62, 48.0, false],
	"bw_finisher_air": [48, 48.0, false],
	"dg_idle": [20, 12.5, true],
	"dg_run": [16, 33.1, true],
	"dg_fall": [8, 12.0, true],
	"dg_dash": [4, 24.0, true],
	"dg_jump": [15, 48.0, false],
	"dg_apex": [13, 48.0, false],
	"dg_land": [11, 48.0, false],
	"dg_run_start": [7, 48.0, false],
	"dg_run_stop": [12, 48.0, false],
	"dg_turn": [7, 48.0, false],
	"dg_double_jump": [17, 48.0, false],
	"dg_parry": [14, 48.0, false],
	"dg_hurt": [15, 48.0, false],
	"dg_1": [15, 48.0, false],
	"dg_2": [15, 48.0, false],
	"dg_3": [21, 48.0, false],
	"dg_up": [18, 48.0, false],
	"dg_down": [19, 48.0, false],
	"dg_air": [20, 48.0, false],
	"dg_rush": [20, 48.0, false],
	"dg_counter": [23, 48.0, false],
	"dg_heavy_hold": [16, 12.0, true],
	"dg_heavy": [35, 48.0, false],
	"dg_finisher": [49, 48.0, false],
	"dg_finisher_air": [44, 48.0, false],
	"dg_chain_throw": [13, 48.0, false],
	"dg_chain_zip": [15, 48.0, false],
	"dg_wall_cling": [14, 10.0, true],
	"sp_heavy_hold": [16, 12.0, true],
	"sp_counter": [24, 48.0, false],
	"sp_plunge": [44, 48.0, false],
	"bw_aim_f": [28, 48.0, false],
	"bw_aim_uf": [28, 48.0, false],
	"bw_aim_u": [28, 48.0, false],
	"bw_aim_df": [28, 48.0, false],
	"bw_aim_d": [28, 48.0, false],
	"bw_finisher": [49, 48.0, false],
	"ch_1": [17, 48.0, false],
	"ch_2": [18, 48.0, false],
	"ch_throw": [30, 48.0, false],
	"ch_up": [21, 48.0, false],
	"ch_down": [20, 48.0, false],
	"ch_finisher": [52, 48.0, false]}
const ENEMY := {"idle": [48, 16.8, true], "walk": [24, 24.0, true], "telegraph": [15, 30.0, false], "strike": [9, 30.0, false],
	"broken": [24, 20.0, true], "dead": [27, 30.0, false]}
## Title key art: one slow breathing loop (6 fps; the title crossfades between frames).
const HERO_TITLE := {"sit_tree": [24, 6.0, true]}
const VILLAGER := {"idle": [48, 16.8, true], "hurt": [12, 30.0, false], "dead": [27, 30.0, false]}
const PROFILES := {
	"hero": {"clips": HERO, "sides": ["right", "left"], "armed": true, "patch": true, "cell": Vector2i(720, 560), "foot": Vector2(260, 520)},
	"boss": {"clips": ENEMY, "sides": ["right"], "armed": true},
	"shade": {"clips": ENEMY, "sides": ["right"], "armed": true},
	"villager": {"clips": VILLAGER, "sides": ["right"], "armed": false},
	# Faces left (into the picture) with the eyepatch shown; katana held upright in his fist.
	"hero_title": {"clips": HERO_TITLE, "sides": ["left"], "armed": true, "patch": true, "patch_always": true,
		"held_sword": 172.0, "cell": Vector2i(1000, 860), "foot": Vector2(380, 790), "zoom": 1.6},
}

var vp: SubViewport


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var profile_name: String = args.pop_front() if not args.is_empty() else "hero"
	var profile: Dictionary = PROFILES[profile_name]
	DirAccess.make_dir_recursive_absolute(RAW)
	vp = SubViewport.new()
	var cell: Vector2i = profile.get("cell", CELL)
	var foot: Vector2 = profile.get("foot", FOOT)
	var zoom: float = profile.get("zoom", ZOOM)
	vp.size = cell
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var clips: Dictionary = profile["clips"]
	var meta := {"cell": [cell.x, cell.y], "foot": [foot.x, foot.y], "sides": profile["sides"], "clips": {}}
	if profile.has("zoom"):
		meta["zoom"] = zoom
	for c in clips:
		meta["clips"][c] = {"frames": clips[c][0], "fps": clips[c][1], "loop": clips[c][2]}
	FileAccess.open(RAW + profile_name + "_meta.json", FileAccess.WRITE).store_string(JSON.stringify(meta))

	for zones in [false, true]:
		vp.msaa_2d = Viewport.MSAA_DISABLED if zones else Viewport.MSAA_8X
		for side in profile["sides"]:
			for clip in clips:
				if not args.is_empty() and clip not in args:
					continue
				var rig: Node2D = Puppet.new()
				rig.armed = profile["armed"]
				rig.patch = profile.get("patch", false)
				rig.long_hair = profile_name == "villager"
				rig.facing_left = side == "left"
				rig.patch_always = profile.get("patch_always", false)
				rig.held_sword = profile.get("held_sword", 0.0)
				rig.load_parts(zones)
				rig.position = foot
				rig.scale = Vector2(zoom, zoom)
				vp.add_child(rig)
				await process_frame
				rig.set_process(false)
				await _render(rig, clip, clips[clip], "%s%s_%s_%s" % ["id_" if zones else "", profile_name, side, clip])
				rig.free()
	print("RENDER_DONE")
	quit(0)


static func _comes_from(clip: String) -> String:
	if clip.begins_with("s_"):
		return "s_idle"
	var pre := ""
	for p in ["sp_", "bw_", "ch_", "kd_", "dg_"]:
		if clip.begins_with(p):
			pre = p
	var base := clip.substr(pre.length())
	if base.ends_with("_heavy"):
		return base + "_hold"
	if clip == "sp_charge":
		return "sp_heavy_hold"
	if clip == "dg_heavy":
		return "dg_heavy_hold"
	if clip.ends_with("_counter"):
		return pre + "parry"
	return pre + str({"run_stop": "run", "turn": "run", "land": "fall", "apex": "jump", "chain_zip": "fall"}.get(base, "idle"))


func _render(rig: Node2D, clip: String, spec: Array, file: String) -> void:
	var real := "swing" if clip == "swing_b" else clip
	var speed := {"walk": Vector2(90, 0), "run": Vector2(250, 0), "jump": Vector2(0, -300), "fall": Vector2(0, 300), "dash": Vector2(600, 0), "double_jump": Vector2(0, -300), "s_run": Vector2(250, 0), "s_jump": Vector2(0, -300), "s_fall": Vector2(0, 300), "s_dash": Vector2(600, 0)}
	var base := clip.substr(3) if clip.substr(0, 3) in ["sp_", "bw_", "ch_", "kd_", "dg_"] else clip
	rig.body_velocity = speed.get(base, speed.get({"apex": "fall", "run_start": "run", "k_dash": "dash", "k_heavy": "dash", "rush": "dash", "charge": "dash", "heavy": "dash"}.get(base, ""), Vector2.ZERO))
	var frames: int = spec[0]
	var fps: float = spec[1]
	var loops: bool = spec[2]
	# Loops are warmed up so the last frame flows into the first; moves start from idle.
	rig.play(real if loops else _comes_from(clip), true)
	var warm := 4.0 * frames / fps if loops else 1.0
	for i in roundi(warm / DT):
		rig.advance(DT)
	if not loops:
		rig._swing_n = 1 if clip == "swing_b" else 0
		rig.play(real, true)
	var cell := vp.size
	var strip := Image.create(cell.x * frames, cell.y, false, Image.FORMAT_RGBA8)
	var step := 1.0 / fps
	for f in frames:
		# The first frame of a move is its start pose; each later one is one step on.
		if f > 0 or loops:
			var n := ceili(step / DT)
			for i in n:
				rig.advance(step / n)
		else:
			rig.advance(0.0001)
		rig.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		strip.blit_rect(img, Rect2i(Vector2i.ZERO, cell), Vector2i(f * cell.x, 0))
	var out := FileAccess.open(RAW + file + ".bin", FileAccess.WRITE)
	out.store_buffer(strip.get_data())
	out.close()
