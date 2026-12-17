extends "res://scripts/rig/ronin_rig.gd"

## Offline animator for the sprite sheets: bends the cut-out layers of the character
## like soft meshes, driven by the game's own clips and springs. The game does not use it.

const PARTS := "res://design/hero/parts/"
const U := 9.5  # art pixels per rig unit
const FLOOR := Vector2(100, 667)
const CELL_PX := 10
const FAR := Color(0.6, 0.6, 0.66)

# Joints in sprite pixels of the right-facing view.
const HIP := Vector2(103, 372)
const KNEE := Vector2(99, 505)
const ANKLE := Vector2(89, 626)
const SHOULDER := Vector2(80, 202)
const ELBOW := Vector2(80, 290)
const HAND := Vector2(100, 405)
const WAIST := Vector2(100, 372)
const MID := Vector2(100, 290)
const NECK := Vector2(108, 155)
const SCABBARD := Vector2(45, 166)

var zones := false  # draw the colour-zone maps instead of the art
var armed := true  # false: no sword or sheath (villager)
var patch := true  # the hero's eyepatch
var long_hair := false
var facing_left := false
## Title key art only (profile "hero_title"): draw the eyepatch head on either side, and
## have the near hand hold the sheathed katana upright, its tip on the ground, at this
## angle (degrees, 180 = straight up) instead of carrying it on his back. Both are off
## for every in-game sheet.
var patch_always := false
var held_sword := 0.0

## Seated against a tree trunk (title key art): one looping breath, SIT_LOOP seconds.
const SIT_LOOP := 4.0

const BLADE_LEN := 340.0
const GUARD := 30.0  # from the right hand to the guard
## One leg through a sprint stride, after testSprite/rio-run.png: [phase, thigh, knee].
const STRIDE := [[0.0, -34.0, 12.0], [0.16, -6.0, 32.0], [0.34, 34.0, 16.0], [0.5, 40.0, 104.0], [0.68, -6.0, 118.0], [0.84, -56.0, 62.0]]

## One leg through a walking stride: [phase, thigh, knee].
const STEP := [[0.0, -25.0, 4.0], [0.14, -14.0, 15.0], [0.34, 2.0, 4.0], [0.52, 22.0, 9.0], [0.64, 20.0, 40.0], [0.8, -8.0, 56.0], [0.92, -26.0, 18.0]]

var _prev_angle := 0.0
# Jacket hem spring (degrees, positive = hem swings back), driven by body motion.
var _coat := 0.0
var _coat_v := 0.0
var _prev_hip_x := 0.0
var _prev_lean := 0.0
var _trail: Array = []  # recent [time, inner point, tip] of the blade while cutting
var _tex := {}
var _mesh := {}


func _init() -> void:
	has_scarf = false


func load_parts(as_zones: bool) -> void:
	zones = as_zones
	var names := ["head_patch", "head_plain", "torso", "arm_bare", "arm_glove", "leg", "hilt", "sheath", "sleeve"]
	if patch_always:
		names.append("head_patch_flip")  # emblem pre-mirrored, so it reads right in a mirrored sheet
	for n in names:
		var img := Image.load_from_file(PARTS + n + ("_id" if zones else "") + ".png")
		if not _mesh.has(n):
			_mesh[n] = _grid(img)
		if not zones:
			img.fix_alpha_edges()
			img.generate_mipmaps()
		_tex[n] = ImageTexture.create_from_image(img)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if zones else CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Scythe clips are named s_*.
func _is_scythe() -> bool:
	return String(animation).begins_with("s_") or (animation == &"transform" and _time >= TRANSFORM_AT)


## "sp_", "bw_", "ch_" or "" (katana). The scythe keeps its own "s_" test.
func _weapon() -> String:
	var clip := String(animation)
	for pre in ["sp_", "bw_", "ch_", "kd_", "dg_"]:
		if clip.begins_with(pre):
			return pre
	return ""


## The clip name without its weapon prefix: "sp_run" -> "run".
func _base_name() -> String:
	var clip := String(animation)
	if _weapon() != "":
		return clip.substr(3)
	return clip.substr(2) if clip.begins_with("s_") else clip


func is_drawn() -> bool:
	var clip := String(animation)
	if armed and (_weapon() != "" or clip.begins_with("k_")):  # "kd_": drawn, moving about
		return true
	if clip == "sheathe":
		return armed and _time < SHEATHED_AT
	if clip == "transform":
		return armed and _time >= TRANSFORM_AT  # the open hand first; then the scythe is there
	if armed and (clip.begins_with("s_") or clip.begins_with("f_")):
		return true
	return armed and resolve_clip(animation) in [&"swing", &"swing_b", &"parry", &"hurt", &"deathblow", &"dead",
		&"telegraph", &"strike", &"broken"]


func _grid(img: Image) -> Dictionary:
	var used := img.get_used_rect()
	var verts := PackedVector2Array()
	var index := {}
	var tris := PackedInt32Array()
	for y in range(used.position.y, used.end.y, CELL_PX):
		for x in range(used.position.x, used.end.x, CELL_PX):
			var cell := Rect2i(x, y, CELL_PX, CELL_PX).intersection(used)
			if img.get_region(cell).is_invisible():
				continue
			var ids: Array[int] = []
			for c in [cell.position, Vector2i(cell.end.x, cell.position.y), cell.end, Vector2i(cell.position.x, cell.end.y)]:
				if not index.has(c):
					index[c] = verts.size()
					verts.append(Vector2(c))
				ids.append(index[c])
			tris.append_array([ids[0], ids[1], ids[2], ids[0], ids[2], ids[3]])
	return {"verts": verts, "tris": tris, "size": Vector2(img.get_size())}


## Draws a part, moving every vertex with `bend` (rest position -> posed position).
func _part(n: String, bend: Callable, tint := Color.WHITE) -> void:
	var m: Dictionary = _mesh[n]
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for v: Vector2 in m.verts:
		points.append(bend.call(v) - FLOOR)
		uvs.append(v / m.size)
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), m.tris, points, PackedColorArray([tint]), uvs,
		PackedInt32Array(), PackedFloat32Array(), _tex[n].get_rid())


static func _bone(rest: Vector2, posed: Vector2, deg: float) -> Transform2D:
	return Transform2D(deg_to_rad(deg), posed) * Transform2D(0.0, -rest)


static func _soft(a: float, b: float, v: float) -> float:
	return smoothstep(a, b, v)


func _leg(side: String, waist: Vector2, shift: Vector2, tint: Color) -> void:
	var hip := waist + (HIP - WAIST) + shift
	var th := p("th_" + side)
	var shin := th + p("sh_" + side)
	var knee := hip + _dir(th) * HIP.distance_to(KNEE)
	var ankle := knee + _dir(shin) * KNEE.distance_to(ANKLE)
	var upper := _bone(HIP, hip, th - _angle_of(KNEE - HIP))
	var lower := _bone(KNEE, knee, shin - _angle_of(ANKLE - KNEE))
	var foot := _bone(ANKLE, ankle, shin * 0.35)
	_part("leg", func(v: Vector2) -> Vector2:
		var out: Vector2 = (upper * v).lerp(lower * v, _soft(KNEE.y - 34, KNEE.y + 34, v.y))
		return out.lerp(foot * v, _soft(ANKLE.y - 16, ANKLE.y + 10, v.y)), tint)


func _arm(n: String, shoulder: Vector2, upper_deg: float, lower_deg: float, tint: Color) -> void:
	var elbow := shoulder + _dir(upper_deg) * SHOULDER.distance_to(ELBOW)
	var upper := _bone(SHOULDER, shoulder, upper_deg - _angle_of(ELBOW - SHOULDER))
	var lower := _bone(ELBOW, elbow, lower_deg - _angle_of(HAND - ELBOW))
	_part(n, func(v: Vector2) -> Vector2:
		return (upper * v).lerp(lower * v, _soft(ELBOW.y - 18, ELBOW.y + 18, v.y)), tint)


## A katana piece: its texture starts at (24, 6) and points down.
func _blade_piece(n: String, at: Vector2, deg: float, size: Vector2) -> void:
	var t := Transform2D(deg_to_rad(deg), at) * Transform2D(0.0, size, 0.0, Vector2.ZERO) * Transform2D(0.0, Vector2(-24, -6))
	_part(n, func(v: Vector2) -> Vector2: return t * v)


func _draw() -> void:
	if _tex.is_empty():
		return
	var lean := p("torso") - 5.0
	var waist := _waist()
	if SPINS.has(animation):  # a full somersault around the hips
		var c := waist - FLOOR + Vector2(0, -60)
		var turn := TAU * smoothstep(SPINS[animation].x, SPINS[animation].y, _time)
		draw_set_transform_matrix(Transform2D(turn, c) * Transform2D(0.0, -c))
	var mid := waist + (MID - WAIST).rotated(deg_to_rad(lean * 0.5))
	var low := _bone(WAIST, waist, lean * 0.5)
	var high := _bone(MID, mid, lean)
	var shoulder: Vector2 = high * SHOULDER
	var neck: Vector2 = high * NECK
	var drawn := is_drawn()
	var run := animation in [&"run", &"s_run"]
	var sdir := _dir(p("sword"))
	var a := SHOULDER.distance_to(ELBOW)
	var b := ELBOW.distance_to(HAND)
	var fa := lean + p("ua_b")

	# Arms: [upper, lower] absolute angles for the near and far one.
	var near: Array
	var far: Array
	var near_hand := Vector2.ZERO
	var far_hand := Vector2.ZERO
	var off_hand := Vector2.ZERO
	var off_dir := Vector2.RIGHT
	if drawn:
		# Right hand at the guard, left hand near the end of the handle, whichever side is near.
		var grip := _grip(waist)
		var free_hand := shoulder + _dir(fa) * a + _dir(fa + p("la_b")) * (b - 18.0)
		var spread := SPEAR_HANDS if _weapon() == "sp_" else 50.0  # spear: hands far apart on the shaft
		var rear := free_hand.lerp(grip - sdir * spread, clampf(p("two_hand"), 0.0, 1.0))
		off_hand = free_hand
		off_dir = -_dir(fa + p("la_b"))
		if _weapon() == "bw_" and p("nock") > 0.5:
			rear = grip - sdir * (30.0 + 105.0 * p("draw"))
		near_hand = rear if facing_left else grip
		far_hand = grip if facing_left else rear
		near = _reach(shoulder, near_hand)
		far = _reach(shoulder + Vector2(14, -2), far_hand)
	else:
		var swing := sin(_time * 2.2) * 1.5
		var bend := -7.0
		var far_swing := -swing + 3.0
		var far_bend := -9.0
		if run:
			var wave := sin(_time * TAU / _period() + 0.5)
			swing = wave * 42.0 - 2.0
			bend = -88.0 - maxf(0.0, -wave) * 25.0
			far_swing = -wave * 42.0 - 2.0
			far_bend = -88.0 - maxf(0.0, wave) * 25.0
		elif animation == &"walk":
			var wave := cos(_time * TAU)
			swing = wave * 22.0 + 2.0
			bend = -14.0 - maxf(0.0, -wave) * 14.0
			far_swing = -wave * 22.0 + 2.0
			far_bend = -14.0 - maxf(0.0, wave) * 14.0
		elif _base_name() == "jump":  # arms thrown up with the take-off, then gathered
			var k := smoothstep(0.02, 0.2, _time)
			swing = lerpf(34.0, -68.0, k)
			bend = lerpf(-18.0, -62.0, k)
			far_swing = lerpf(-20.0, 52.0, k)
			far_bend = lerpf(-30.0, -56.0, k)
		elif animation == &"fall":
			swing = -55.0 + sin(_clock * 11.0) * 4.0
			bend = -30.0
			far_swing = 40.0
			far_bend = -40.0
		elif animation == &"apex":
			swing = -62.0
			bend = -40.0
			far_swing = 48.0
			far_bend = -48.0
		elif animation == &"land":
			var k := 1.0 - smoothstep(0.04, 0.16, _time)
			swing = lerpf(-4.0, 26.0, k)
			bend = lerpf(-10.0, -52.0, k)
			far_swing = lerpf(4.0, -34.0, k)
			far_bend = lerpf(-12.0, -48.0, k)
		elif animation == &"run_start":
			swing = 46.0
			bend = -64.0
			far_swing = -38.0
			far_bend = -86.0
		elif animation == &"run_stop":
			var k := 1.0 - smoothstep(0.08, 0.2, _time)
			swing = lerpf(2.0, -58.0, k)
			bend = lerpf(-8.0, -34.0, k)
			far_swing = lerpf(2.0, 44.0, k)
			far_bend = lerpf(-10.0, -30.0, k)
		elif animation == &"turn":
			swing = 30.0
			bend = -70.0
			far_swing = -44.0
			far_bend = -60.0
		elif animation == &"heal":
			var k := smoothstep(0.0, 0.3, _time)
			swing = lerpf(swing, -34.0, k)
			bend = lerpf(bend, -104.0, k)
			far_swing = lerpf(far_swing, -16.0, k)
			far_bend = lerpf(far_bend, -96.0, k)
		near = [lean * 0.4 + swing, lean * 0.4 + swing + bend]
		far = [lean * 0.4 + far_swing, lean * 0.4 + far_swing + far_bend]

	if not armed and not run and animation in [&"hurt", &"dead"]:
		near = [lean + p("ua_b"), lean + p("ua_b") + p("la_b")]
		far = [lean + p("ua_b") + 10.0, lean + p("ua_b") + p("la_b") + 6.0]
	if animation == &"sit_tree":
		near = [lean + p("ua_f"), lean + p("ua_f") + p("la_f")]
		far = [lean + p("ua_b"), lean + p("ua_b") + p("la_b")]
	if animation == &"transform" and _time < TRANSFORM_AT:  # the arm goes out, palm open, into the dark
		var k := smoothstep(0.05, 0.3, _time)
		near = [lerpf(near[0], -96.0, k), lerpf(near[1], -88.0, k)]
	if animation == &"snap":  # hand up before the chest, then the snap flicks it out
		var k := smoothstep(0.0, 0.14, _time)
		var flick := smoothstep(0.18, 0.24, _time)
		near = [lerpf(near[0], lerpf(-40.0, -78.0, flick), k), lerpf(near[1], lerpf(-160.0, -120.0, flick), k)]
	if animation == &"chain_throw":  # wound back, then flung out at the target
		var k := smoothstep(0.06, 0.11, _time)
		var w := smoothstep(0.0, 0.06, _time)
		near = [lerpf(lerpf(near[0], 60.0, w), -100.0, k), lerpf(lerpf(near[1], -40.0, w), -106.0, k)]
		far = [lerpf(far[0], 30.0, k), lerpf(far[1], -50.0, k)]
	elif animation == &"chain_zip":  # both hands on the chain, hauled along it
		var k := smoothstep(0.0, 0.08, _time)
		near = [lerpf(-100.0, -140.0, k), lerpf(-106.0, -148.0, k)]
		far = [lerpf(30.0, -126.0, k), lerpf(-50.0, -140.0, k)]
	elif animation == &"wall_cling":  # one hand up the chain, the other braced
		near = [-150.0, -164.0]
		far = [-60.0, -110.0]
	if animation == &"hang":  # both hands on the ledge above
		near = [-163.0, -171.0]
		far = [-153.0, -165.0]
	elif animation == &"climb":  # pull up, then push down on the ledge
		var k := smoothstep(0.0, 0.26, _time)
		near = [lerpf(-163.0, -20.0, k), lerpf(-171.0, -55.0, k)]
		far = [lerpf(-153.0, -5.0, k), lerpf(-165.0, -35.0, k)]
	elif animation == &"dash":  # arms streaming behind
		near = [62.0, 46.0]
		far = [78.0, 60.0]
	elif animation == &"double_jump":
		near = [-45.0, -110.0]
		far = [-25.0, -95.0]
	elif animation == &"drain":
		near = _drain_arm(_time)
	var far_art := "sleeve" if drawn else ("arm_bare" if facing_left else "arm_glove")
	if animation != &"sit_tree":  # seated: the far arm rests out of sight behind him
		_arm(far_art, shoulder + Vector2(14, -2), far[0], far[1], FAR)
	_leg("b", waist, Vector2(-10, -3), FAR)

	# Sheath across the back: close to the body at rest, streaming out behind when he moves.
	var mouth: Vector2 = high * SCABBARD
	var moving := run or _base_name() in ["run", "jump", "apex", "fall", "dash", "double_jump", "down", "chain_zip"]
	var scythe := _is_scythe()
	var walking := animation == &"walk"
	if moving:
		mouth = high * (SCABBARD + Vector2(22, 8))
	var sheath_deg := (26.0 + lean * 0.3 if moving else (3.0 if walking else lean - 13.0)) + _cloak * 0.08
	if armed and held_sword != 0.0:
		# Held upright in the near fist, tip on the ground: the fist sits on the scabbard.
		var hand := shoulder + _dir(near[0]) * a + _dir(near[1]) * (b - 14.0)
		var down := _dir(held_sword + 180.0)
		var length := 377.0 * 0.95
		var along := length - (FLOOR.y - 4.0 - hand.y) / maxf(down.y, 0.2)
		var at := hand - down * along
		_blade_piece("sheath", at, held_sword + 180.0, Vector2(1.15, 0.95))
		_blade_piece("hilt", at, held_sword, Vector2(1.25, 1.12))
	elif armed and not scythe:
		_blade_piece("sheath", mouth, sheath_deg, Vector2(1.15, 0.95 if moving or walking else 0.78))
	if armed and (not drawn or _weapon() not in ["", "kd_"]) and held_sword == 0.0:
		_blade_piece("hilt", mouth, sheath_deg + 180.0, Vector2(1.25, 1.12))

	_leg("f", waist, Vector2.ZERO, Color.WHITE)

	var pivot: Vector2 = low * Vector2(98, 300)
	var coat := _coat
	_part("torso", func(v: Vector2) -> Vector2:
		var out: Vector2 = (low * v).lerp(high * v, _soft(335.0, 245.0, v.y))
		var w := _soft(296.0, 380.0, v.y)
		if w <= 0.0:
			return out
		# The open front edge flaps less than the back of the coat.
		var back := 1.0 - 0.45 * _soft(100.0, 150.0, v.x)
		var turned := pivot + (out - pivot).rotated(deg_to_rad(coat * w * back))
		var flare := Vector2(-absf(coat) * 0.35, -absf(coat) * 0.12) * w * w * back
		return turned + flare)

	var tilt := (p("torso") + p("head") + _head_lag - 3.0) * 0.7
	var head := _bone(NECK, neck, tilt)
	var sway := _hair
	if long_hair:
		var nape: Vector2 = head * Vector2(62, 118)
		var tip := nape + Vector2(-34.0 - _hair * 1.2, 120.0)
		var lock_mid := nape.lerp(tip, 0.5) + Vector2(-16.0, 0.0)
		var hair_col := Color(1, 0, 1) if zones else Color(0.09, 0.08, 0.1)
		var lock := PackedVector2Array([nape + Vector2(20, -30) - FLOOR, nape + Vector2(-26, -26) - FLOOR, lock_mid + Vector2(-20, 0) - FLOOR,
			tip - FLOOR, lock_mid + Vector2(14, 0) - FLOOR, nape + Vector2(26, 8) - FLOOR])
		draw_colored_polygon(lock, hair_col)
		lock.append(lock[0])
		draw_polyline(lock, Color(0, 0, 0) if zones else Color(0.03, 0.02, 0.04), 4.0, not zones)
	var head_art := "head_plain" if facing_left or not patch else "head_patch"
	if patch and patch_always and facing_left:
		head_art = "head_patch_flip"
	_part(head_art, func(v: Vector2) -> Vector2:
		var loose := clampf(_soft(85.0, 30.0, v.x) + _soft(50.0, 0.0, v.y) * 0.7, 0.0, 1.0)
		return head * v + Vector2(-sway * 0.4, sway * 0.12) * loose)

	_deathblow_fx()
	if drawn:
		_trail_ribbon()
		match _weapon():
			"sp_":
				_draw_spear(_grip(waist), sdir)
			"bw_":
				_draw_bow(_grip(waist), sdir)
			"ch_":
				_draw_sickle(_grip(waist), sdir, far_hand)
			"dg_":  # near hand forward grip, the other reversed, the blade back along the forearm
				_draw_dagger(off_hand, off_dir, Color(0.82, 0.82, 0.9))
				_draw_dagger(_grip(waist), sdir, Color.WHITE)
			_:
				if scythe:
					_draw_scythe(_grip(waist), sdir)
				else:
					_draw_katana(_grip(waist), sdir)
		# A free hand hangs behind; a gripping one wraps over the handle.
		_fist(far_hand, sdir if p("two_hand") > 0.5 else _dir(far[1]), not facing_left, FAR)
		_arm("sleeve", shoulder, near[0], near[1], Color.WHITE)
		_fist(near_hand, sdir, facing_left, Color.WHITE)
	elif animation == &"drain":
		# The hand that loses its glove, then the other hand in front of it, pulling.
		_arm("arm_glove" if _time < GLOVE_OFF else "arm_bare", shoulder, near[0], near[1], Color.WHITE)
		var hand := shoulder + _dir(near[0]) * a + _dir(near[1]) * (b - 6.0)
		if _time > 0.3 and _time < 1.2:
			var pinch := shoulder + Vector2(16, -2)
			var reach := _reach(pinch, _glove_at(hand) + Vector2(12, 6))
			var lift := smoothstep(0.3, 0.55, _time) * (1.0 - smoothstep(1.0, 1.2, _time))
			_arm("sleeve", pinch, lerpf(8.0, reach[0], lift), lerpf(-12.0, reach[1], lift), Color(0.86, 0.86, 0.9))
			_fist(pinch + _dir(lerpf(8.0, reach[0], lift)) * a + _dir(lerpf(-12.0, reach[1], lift)) * (b - 18.0), _dir(lerpf(-12.0, reach[1], lift)), false, Color.WHITE)
		_drain_hand(hand)
	else:
		_arm("arm_glove" if facing_left else "arm_bare", shoulder, near[0], near[1], Color.WHITE)
	if animation == &"transform" and not zones:
		_transform_fx(shoulder + _dir(near[0]) * a + _dir(near[1]) * (b - 10.0) - FLOOR)


func _grip(waist: Vector2) -> Vector2:
	return waist + Vector2(p("grip_x"), p("grip_y")) * U


## Hip position. In grounded moves he is settled so the lower foot really touches the floor.
func _waist() -> Vector2:
	var waist := WAIST + Vector2(p("hip_x"), p("hip_y")) * U
	if _base_name() in ["run", "jump", "apex", "fall", "sit_tree", "dash", "double_jump", "hang", "climb", "spin", "down", "chain_zip", "wall_cling"] \
			or animation in [&"f_plunge", &"f_drive", &"f_air", &"k_down", &"k_air", &"sp_down", &"sp_air", &"sp_plunge", &"dg_down", &"dg_air", &"dg_finisher_air", &"bw_finisher_air"]:
		return waist
	# Whatever is lowest (a boot, or a knee when kneeling) rests on the floor.
	var lowest := -INF
	for side in ["f", "b"]:
		var th := p("th_" + side)
		var knee := HIP.y + p("hip_y") * U + _dir(th).y * HIP.distance_to(KNEE)
		var ankle := knee + _dir(th + p("sh_" + side)).y * KNEE.distance_to(ANKLE)
		lowest = maxf(lowest, maxf(ankle, knee + 22.0))
	return waist + Vector2(0, ANKLE.y - lowest)


func _period() -> float:
	return TAU / 13.0


static func _stride(u: float, table: Array = STRIDE) -> Vector2:
	u = fposmod(u, 1.0)
	var n := table.size()
	for i in n:
		var from: Array = table[i]
		var to: Array = table[(i + 1) % n]
		var end: float = to[0] if i < n - 1 else 1.0
		if u <= end:
			var t := (u - float(from[0])) / (end - float(from[0]))
			var before: Array = table[(i - 1 + n) % n]
			var after: Array = table[(i + 2) % n]
			return Vector2(cubic_interpolate(from[1], to[1], before[1], after[1], t), cubic_interpolate(from[2], to[2], before[2], after[2], t))
	return Vector2(table[0][1], table[0][2])


## Heavy stances: held while strike is held (each weapon its own). Key "" is the katana.
const HEAVY_HOLD := {
	"dg_": {"torso": 36.0, "head": -28.0, "hip_y": 21.0, "hip_x": 0.0, "th_f": -78.0, "sh_f": 98.0, "th_b": 50.0, "sh_b": 70.0,
		"grip_x": -4.0, "grip_y": -14.0, "sword": 118.0, "two_hand": 0.0, "ua_b": 54.0, "la_b": -36.0},
	"sp_": {"torso": 20.0, "head": -16.0, "hip_y": 17.0, "hip_x": -2.0, "th_f": -66.0, "sh_f": 70.0, "th_b": 54.0, "sh_b": 58.0,
		"grip_x": -2.0, "grip_y": -14.0, "sword": 266.0, "two_hand": 1.0},
	"": {"torso": 46.0, "head": -34.0, "hip_y": 19.0, "hip_x": 3.0, "th_f": -72.0, "sh_f": 84.0, "th_b": 64.0, "sh_b": 22.0,
		"grip_x": -4.0, "grip_y": -10.0, "sword": 72.0, "two_hand": 1.0, "edge": -1.0},
}


## How each extra weapon is held while moving about.
const CARRY := {
	"kd_": {"grip_x": 11.0, "grip_y": -12.0, "sword": 232.0, "two_hand": 1.0, "edge": 1.0},
	"sp_": {"grip_x": 13.0, "grip_y": -17.0, "sword": 252.0, "two_hand": 1.0},
	"bw_": {"grip_x": 9.0, "grip_y": -9.0, "sword": 292.0, "two_hand": 0.0},
	"ch_": {"grip_x": 9.0, "grip_y": -10.0, "sword": 318.0, "two_hand": 0.0, "edge": -1.0},
	"dg_": {"grip_x": 9.0, "grip_y": -13.0, "sword": 292.0, "two_hand": 0.0, "ua_b": -28.0, "la_b": -64.0},
}
const RUN_CARRY := {
	"kd_": {"grip_x": -5.0, "grip_y": -6.0, "sword": 432.0, "two_hand": 0.0},
	"sp_": {"grip_x": 9.0, "grip_y": -12.0, "sword": 262.0, "two_hand": 1.0},
	"bw_": {"grip_x": 3.0, "grip_y": -8.0, "sword": 318.0, "two_hand": 0.0},
	"ch_": {"grip_x": -3.0, "grip_y": -7.0, "sword": 404.0, "two_hand": 0.0},
	"dg_": {"grip_x": 2.0, "grip_y": -9.0, "sword": 304.0, "two_hand": 0.0, "ua_b": 52.0, "la_b": -50.0},
}


func procedural_pose(clip: StringName, t: float) -> Dictionary:
	var name := String(clip)
	for pre in CARRY:
		if not name.begins_with(pre):
			continue
		match name.substr(3):
			"run":
				return procedural_pose(&"run", t).merged(RUN_CARRY[pre], true)
			"dash":
				return procedural_pose(&"dash", t).merged(RUN_CARRY[pre], true)
			"idle":
				var breath := sin(t * TAU / 1.6)
				var d := {"th_f": -18.0, "sh_f": 16.0, "th_b": 18.0, "sh_b": 8.0, "hip_y": 1.5 + breath * 0.6,
					"torso": 5.0 + breath, "head": -4.0, "ua_b": 12.0, "la_b": -22.0}.merged(CARRY[pre], true)
				d["grip_y"] = float(d["grip_y"]) + breath * 0.5
				d["sword"] = float(d["sword"]) + breath * 1.5
				return d
	if clip == &"sit_tree":
		return sit_pose(t)
	if name.ends_with("heavy_hold"):  # the stance, breathing, the blade trembling slightly
		var pre := name.substr(0, name.length() - "heavy_hold".length())
		var b := sin(t * TAU / 1.2)
		var d: Dictionary = {"torso": 0.0, "head": 0.0, "hip_y": 0.0, "sword": 0.0, "grip_y": 0.0}.merged(HEAVY_HOLD.get(pre.trim_suffix("k_"), HEAVY_HOLD[""]), true)
		d["torso"] = float(d["torso"]) + b * 1.2
		d["hip_y"] = float(d["hip_y"]) + b * 0.5
		d["sword"] = float(d["sword"]) + sin(t * 37.0) * 0.6
		d["grip_y"] = float(d["grip_y"]) + b * 0.3
		return d
	if name.ends_with("wall_cling"):  # boots flat on the wall in front, knees bent
		var w := sin(t * TAU / 1.4)
		var d := {"th_f": -84.0 + w * 2.0, "sh_f": 70.0, "th_b": -56.0, "sh_b": 96.0, "torso": -16.0 + w, "head": -22.0, "hip_y": 0.0, "hip_x": 0.0}
		for pre in CARRY:
			if name.begins_with(pre):
				d.merge(CARRY[pre], true)
				d.merge({"two_hand": 0.0, "ua_b": -150.0, "la_b": -14.0, "sword": 330.0}, true)
		return d
	if clip == &"hang":  # dangling, with a slow sway
		var w := sin(t * TAU / 1.6)
		return {"th_f": -8.0 + w * 3.0, "sh_f": 26.0, "th_b": 10.0 + w * 3.0, "sh_b": 40.0, "torso": 2.0 + w, "head": -10.0, "hip_y": 0.0, "hip_x": 0.0}
	if clip == &"s_run":
		return procedural_pose(&"run", t).merged(SCYTHE_CARRY, true)
	if clip == &"s_idle":
		var sway := sin(t * TAU / 1.6)
		return {"th_f": -16.0, "sh_f": 14.0, "th_b": 16.0, "sh_b": 8.0, "hip_y": 1.0 + sway * 0.6, "torso": 5.0 + sway, "head": -4.0,
			"grip_x": 3.0, "grip_y": -3.0 + sway * 0.5, "sword": 25.0 + sway * 1.5, "two_hand": 0.0, "ua_b": 10.0, "la_b": -20.0, "edge": -1.0}
	if clip == &"s_dash":
		return procedural_pose(&"dash", t).merged({"grip_x": -5.0, "grip_y": -8.0, "sword": 66.0, "two_hand": 0.0, "edge": -1.0}, true)
	if clip == &"dash":  # stretched low and long
		return {"th_f": -58.0, "sh_f": 42.0, "th_b": 56.0, "sh_b": 34.0 + sin(t * 40.0) * 3.0, "torso": 48.0, "head": -36.0, "hip_y": 10.0, "hip_x": 4.0}
	if clip == &"run":
		var u := t / _period()
		var front := _stride(u)
		var back := _stride(u + 0.5)
		return {"th_f": front.x, "sh_f": front.y, "th_b": back.x, "sh_b": back.y,
			"hip_y": 1.0 + cos(u * TAU * 2.0) * 1.8, "torso": 24.0 + sin(u * TAU * 2.0) * 1.5, "head": -14.0}
	if clip == &"walk":
		var u := t
		var front := _stride(u, STEP)
		var back := _stride(u + 0.5, STEP)
		return {"th_f": front.x, "sh_f": front.y, "th_b": back.x, "sh_b": back.y,
			"hip_y": 0.5 + cos(u * TAU * 2.0) * 0.5, "torso": 7.0 + sin(u * TAU * 2.0) * 0.8, "head": -5.0}
	var d: Dictionary = super.procedural_pose(clip, t)
	d.merge({"th_f": -8.0, "sh_f": 7.0, "th_b": 8.0, "sh_b": 4.0}, true)
	return d


## Seated on the ground, back against a trunk: near knee up with the forearm draped
## over it, far leg stretched out, head lowered toward the view below. Slow breath
## (chest rises, shoulders lift) and a small drifting head motion, both looping.
func sit_pose(t: float) -> Dictionary:
	var u := t * TAU / SIT_LOOP
	var b := sin(u)
	var look := sin(u + 0.9) * 0.6 + sin(u * 2.0 + 0.4) * 0.4
	return {"hip_x": 0.0, "hip_y": 28.0, "torso": -15.0 + b * 1.6, "head": 19.0 - b * 1.4 + look * 1.6,
		"th_f": -134.0, "sh_f": 100.0 + b * 0.8, "th_b": -86.0, "sh_b": 10.0,
		"ua_f": -40.0 - b * 1.2, "la_f": -38.0 + b * 1.5, "ua_b": -8.0 - b * 0.8, "la_b": -40.0,
		"grip_x": 0.0, "grip_y": 0.0, "sword": 360.0, "two_hand": 0.0}


## The legs follow the stride exactly; a spring would cut the kicks short.
## Deathblows (f_*), scythe moves (s_*), the transformation and the drain.
func _add_specials(c: Dictionary, ready: Dictionary) -> void:
	# A pose from: torso, sword angle, grip x/y, and anything else.
	var k := func(torso: float, sword: float, gx: float, gy: float, extra: Dictionary = {}) -> Dictionary:
		return ready.merged({"torso": torso, "sword": sword, "grip_x": gx, "grip_y": gy}.merged(extra, true), true)
	var wide := {"th_f": -66.0, "sh_f": 64.0, "th_b": 52.0, "sh_b": 6.0, "hip_y": 9.0, "hip_x": 8.0}
	var tall := {"th_f": -24.0, "sh_f": 16.0, "th_b": 24.0, "sh_b": 8.0, "hip_y": 1.0}
	var low := {"th_f": -78.0, "sh_f": 104.0, "th_b": 30.0, "sh_b": 62.0, "hip_y": 15.0}
	var tuck := {"th_f": -96.0, "sh_f": 112.0, "th_b": -40.0, "sh_b": 112.0, "hip_y": 2.0}
	var up := {"edge": -1.0}
	var one := {"two_hand": 0.0, "ua_b": 36.0, "la_b": -20.0}
	var move := func(length: float, keys: Array) -> Dictionary: return {"length": length, "keys": keys}

	c["f_cross"] = move.call(0.8, [[0.0, ready], [0.12, k.call(-6.0, 130.0, 2.0, -34.0, tall), "out"], [0.2, k.call(24.0, 312.0, 18.0, -12.0, wide), "snap"],
		[0.28, k.call(16.0, 408.0, 4.0, -8.0, wide.merged(up))], [0.36, k.call(-6.0, 190.0, 14.0, -34.0, wide.merged(up)), "snap"], [0.8, k.call(4.0, 322.0, 14.0, -10.0, tall.merged(one))]])
	c["f_pass"] = move.call(0.9, [[0.0, ready], [0.14, k.call(30.0, 424.0, -6.0, -8.0, low), "out"], [0.22, k.call(34.0, 268.0, 22.0, -16.0, wide), "snap"],
		[0.5, k.call(14.0, 92.0, 6.0, -6.0, wide.merged(one))], [0.7, k.call(8.0, 350.0, 10.0, -8.0, tall.merged(one))], [0.9, k.call(4.0, 404.0, 2.0, -8.0, tall.merged(one))]])
	# One heavy cut: a slow raise, a held breath, then everything at once.
	c["f_sever"] = move.call(1.3, [[0.0, ready], [0.36, k.call(-9.0, 142.0, 2.0, -36.0, tall), "out"], [0.6, k.call(-15.0, 122.0, -1.0, -37.0, tall)],
		[0.69, k.call(30.0, 326.0, 22.0, -13.0, wide), "snap"], [1.02, k.call(33.0, 338.0, 21.0, -10.0, wide), "out"], [1.3, k.call(8.0, 330.0, 13.0, -11.0, tall)]])
	c["f_reverse"] = move.call(1.0, [[0.0, ready], [0.18, k.call(22.0, 262.0, 0.0, -14.0, low), "out"], [0.34, k.call(10.0, 200.0, 6.0, -30.0, wide), "linear"],
		[0.52, k.call(-4.0, 92.0, -16.0, -14.0, wide.merged(one)), "snap"], [0.85, k.call(-6.0, 94.0, -15.0, -13.0, wide.merged(one))], [1.0, k.call(4.0, 300.0, 8.0, -10.0, tall)]])
	c["f_plunge"] = move.call(0.75, [[0.0, ready], [0.18, k.call(-4.0, 356.0, 10.0, -34.0, tuck), "out"], [0.38, k.call(34.0, 362.0, 15.0, -4.0, low), "snap"],
		[0.55, k.call(38.0, 362.0, 15.0, -2.0, low)], [0.75, k.call(8.0, 300.0, 12.0, -14.0, tall)]])
	c["f_sweep"] = move.call(0.7, [[0.0, ready], [0.18, k.call(26.0, 438.0, -10.0, -4.0, low), "out"], [0.3, k.call(36.0, 272.0, 24.0, -2.0, low), "snap"],
		[0.45, k.call(20.0, 200.0, 14.0, -22.0, wide.merged(up))], [0.7, k.call(6.0, 250.0, 12.0, -16.0, tall)]])
	c["f_drive"] = move.call(0.8, [[0.0, ready], [0.14, k.call(24.0, 268.0, -8.0, -12.0, low), "out"], [0.28, k.call(14.0, 318.0, 4.0, -30.0, tuck)],
		[0.4, k.call(32.0, 338.0, 24.0, -12.0, wide), "snap"], [0.6, k.call(34.0, 340.0, 24.0, -10.0, wide)], [0.8, k.call(8.0, 290.0, 14.0, -14.0, tall)]])
	# Humans: a flat turning cut, and a straight run-through.
	c["f_turn"] = move.call(0.85, [[0.0, ready], [0.2, k.call(-8.0, 96.0, -6.0, -24.0, wide), "out"], [0.3, k.call(12.0, 214.0, 8.0, -28.0, wide), "linear"],
		[0.37, k.call(20.0, 276.0, 24.0, -22.0, wide), "linear"], [0.45, k.call(24.0, 338.0, 14.0, -16.0, wide), "out"], [0.85, k.call(10.0, 346.0, 12.0, -10.0, tall.merged(one))]])
	c["f_thrust"] = move.call(1.0, [[0.0, ready], [0.24, k.call(2.0, 268.0, -10.0, -22.0, wide), "out"], [0.34, k.call(28.0, 270.0, 26.0, -20.0, wide), "snap"],
		[0.62, k.call(30.0, 271.0, 27.0, -20.0, wide)], [0.74, k.call(0.0, 266.0, 0.0, -20.0, tall), "out"], [1.0, k.call(6.0, 336.0, 12.0, -10.0, tall.merged(one))]])
	# Small flyers hang stunned at sword height: one clean two-handed stroke each.
	c["f_flick"] = move.call(0.8, [[0.0, ready], [0.22, k.call(-7.0, 104.0, -3.0, -22.0, tall), "out"], [0.34, k.call(16.0, 278.0, 22.0, -18.0, wide), "snap"],
		[0.52, k.call(18.0, 312.0, 18.0, -15.0, wide), "out"], [0.8, k.call(7.0, 322.0, 13.0, -11.0, tall)]])
	c["f_pierce"] = move.call(0.8, [[0.0, ready], [0.24, k.call(-4.0, 266.0, -2.0, -17.0, tall), "out"], [0.34, k.call(19.0, 267.0, 24.0, -17.0, wide), "snap"],
		[0.56, k.call(20.0, 268.0, 24.0, -17.0, wide)], [0.8, k.call(5.0, 300.0, 13.0, -12.0, tall)]])
	c["f_snip"] = move.call(0.8, [[0.0, ready], [0.24, k.call(-8.0, 158.0, 4.0, -33.0, tall), "out"], [0.35, k.call(21.0, 318.0, 21.0, -13.0, wide), "snap"],
		[0.55, k.call(23.0, 334.0, 19.0, -11.0, wide), "out"], [0.8, k.call(7.0, 326.0, 13.0, -11.0, tall)]])

	c["sheathe"] = move.call(0.55, [[0.0, ready], [0.16, k.call(4.0, 250.0, 12.0, -20.0, tall.merged(one)), "out"],
		[0.34, k.call(0.0, 74.0, -4.0, -34.0, tall.merged(one)), "out"], [0.42, k.call(2.0, 40.0, -5.0, -30.0, tall.merged(one))],
		[0.55, {"torso": 6.0, "head": -3.0, "th_f": -8.0, "sh_f": 7.0, "th_b": 8.0, "sh_b": 4.0}, "out"]])
	for name in c.keys():
		if String(name).begins_with("f_"):
			var clip: Dictionary = c[name]
			clip["keys"].append([clip["length"] + 0.14, ready])
			clip["length"] += 0.14

	# Scythe: broad, heavy, sweeping.
	var hold: Dictionary = k.call(6.0, 25.0, -3.0, -3.0, {"two_hand": 0.0, "ua_b": 10.0, "la_b": -20.0, "edge": -1.0})
	var rest := hold.merged({"sword": 385.0}, true)  # the same pose, reached from the front
	c["s_swing1"] = move.call(0.34, [[0.0, hold], [0.08, k.call(-16.0, 108.0, -2.0, -34.0, tall), "out"], [0.18, k.call(24.0, 318.0, 20.0, -13.0, wide), "linear"], [0.34, k.call(26.0, 345.0, 16.0, -8.0, wide)]])
	c["s_swing2"] = move.call(0.34, [[0.0, k.call(26.0, 345.0, 16.0, -8.0, wide)], [0.08, k.call(24.0, 430.0, -4.0, -6.0, low.merged(up)), "out"],
		[0.19, k.call(-10.0, 188.0, 16.0, -36.0, wide.merged(up)), "linear"], [0.34, k.call(-14.0, 150.0, 6.0, -38.0, tall.merged(up))]])
	c["s_swing3"] = move.call(0.48, [[0.0, k.call(-14.0, 150.0, 6.0, -38.0, tall)], [0.18, k.call(-26.0, 66.0, -8.0, -38.0, tuck), "out"],
		[0.28, k.call(38.0, 336.0, 22.0, -6.0, low), "snap"], [0.38, k.call(40.0, 350.0, 20.0, -3.0, low)], [0.48, rest]])
	c["s_spin"] = move.call(0.4, [[0.0, hold], [0.06, k.call(20.0, 262.0, 16.0, -20.0, tuck), "out"], [0.34, k.call(22.0, 262.0, 18.0, -20.0, tuck)], [0.4, rest]])
	c["s_finisher"] = move.call(0.9, [[0.0, hold], [0.2, k.call(-24.0, 62.0, -8.0, -38.0, tuck), "out"], [0.36, k.call(40.0, 340.0, 22.0, -5.0, low), "snap"],
		[0.6, k.call(42.0, 352.0, 20.0, -3.0, low)], [0.9, rest]])
	for clip in ["jump", "fall", "parry", "hurt", "double_jump"]:
		var source: Dictionary = c[clip]
		var keys: Array = []
		for key in source["keys"]:
			var change: Dictionary = SCYTHE_CARRY if clip != "parry" and clip != "hurt" else {"two_hand": 1.0}
			keys.append([key[0], (key[1] as Dictionary).merged(change, true)] + (key as Array).slice(2))
		var copy := source.duplicate()
		copy["keys"] = keys
		c["s_" + clip] = copy
	for clip in ["s_idle", "s_run", "s_dash"]:
		c[clip] = {"loop": true, "procedural": true}

	# The scythe: his arm goes out, darkness gathers in the open hand and becomes the blade.
	var reach_out := {"torso": 10.0, "head": -8.0, "hip_y": 6.0, "hip_x": 4.0, "th_f": -44.0, "sh_f": 40.0, "th_b": 34.0, "sh_b": 8.0}
	c["transform"] = move.call(1.2, [[0.0, ready], [0.3, reach_out, "out"], [0.54, reach_out.merged({"torso": 13.0}, true)],
		[0.58, k.call(14.0, 262.0, 26.0, -22.0, wide), "snap"], [0.9, k.call(8.0, 250.0, 24.0, -26.0, wide), "out"], [1.2, hold, "out"]])
	c["snap"] = move.call(0.5, [[0.0, ready], [0.14, ready.merged({"torso": -4.0, "head": -6.0}, true), "out"],
		[0.24, ready.merged({"torso": 4.0, "head": 4.0}, true), "snap"], [0.5, ready, "smooth"]])
	_add_moves(c, ready, k, move, {"wide": wide, "tall": tall, "low": low, "tuck": tuck, "up": up, "one": one})
	var steady := {"torso": -3.0, "head": 4.0, "hip_y": 3.0, "th_f": -22.0, "sh_f": 20.0, "th_b": 22.0, "sh_b": 10.0}
	c["drain"] = move.call(2.6, [[0.0, {}], [0.3, steady, "out"], [1.05, steady.merged({"head": 8.0}, true)],
		[1.3, steady.merged({"torso": -10.0, "head": -12.0, "th_f": -30.0, "sh_f": 28.0}, true), "out"],
		[2.3, steady.merged({"torso": -13.0, "head": -15.0, "th_f": -30.0, "sh_f": 28.0}, true)], [2.6, steady]])


## Movement transitions, the katana's extra cuts, and the other weapons.
func _add_moves(c: Dictionary, ready: Dictionary, k: Callable, move: Callable, s: Dictionary) -> void:
	var wide: Dictionary = s["wide"]
	var tall: Dictionary = s["tall"]
	var low: Dictionary = s["low"]
	var tuck: Dictionary = s["tuck"]
	var up: Dictionary = s["up"]
	var one: Dictionary = s["one"]
	var stand := {"torso": 6.0, "head": -3.0, "th_f": -8.0, "sh_f": 7.0, "th_b": 8.0, "sh_b": 4.0, "hip_y": 0.0, "hip_x": 0.0}

	# Movement: each of these is a short bridge between two of the loops.
	c["jump"] = move.call(0.3, [
		[0.0, {"th_f": -18.0, "sh_f": 16.0, "th_b": 30.0, "sh_b": 14.0, "torso": 14.0, "head": -10.0}],
		[0.1, {"th_f": -30.0, "sh_f": 34.0, "th_b": 24.0, "sh_b": 30.0, "torso": 8.0, "head": -12.0}, "out"],
		[0.3, {"th_f": -62.0, "sh_f": 86.0, "th_b": -6.0, "sh_b": 88.0, "torso": 11.0, "head": -6.0}]])
	c["apex"] = move.call(0.24, [
		[0.0, {"th_f": -62.0, "sh_f": 86.0, "th_b": -6.0, "sh_b": 88.0, "torso": 11.0}],
		[0.24, {"th_f": -44.0, "sh_f": 60.0, "th_b": 4.0, "sh_b": 66.0, "torso": 2.0, "head": -8.0}, "out"]])
	c["land"] = move.call(0.2, [
		[0.0, {"th_f": -40.0, "sh_f": 66.0, "th_b": 16.0, "sh_b": 62.0, "torso": 20.0, "head": -4.0, "hip_y": 9.0}],
		[0.05, {"th_f": -56.0, "sh_f": 98.0, "th_b": 24.0, "sh_b": 76.0, "torso": 30.0, "head": 4.0, "hip_y": 14.0}, "out"],
		[0.2, stand, "smooth"]])
	c["run_start"] = move.call(0.12, [
		[0.0, stand],
		[0.05, {"th_f": -30.0, "sh_f": 56.0, "th_b": 30.0, "sh_b": 30.0, "torso": 30.0, "head": -16.0, "hip_y": 7.0, "hip_x": 3.0}, "out"],
		[0.12, {"th_f": -34.0, "sh_f": 16.0, "th_b": 34.0, "sh_b": 30.0, "torso": 24.0, "head": -14.0, "hip_y": 2.0, "hip_x": 1.0}, "out"]])
	c["run_stop"] = move.call(0.22, [
		[0.0, {"th_f": -30.0, "sh_f": 20.0, "th_b": 30.0, "sh_b": 40.0, "torso": 8.0}],
		[0.07, {"th_f": -50.0, "sh_f": 16.0, "th_b": 12.0, "sh_b": 58.0, "torso": -13.0, "head": 2.0, "hip_y": 8.0, "hip_x": -5.0}, "out"],
		[0.22, stand, "smooth"]])
	c["turn"] = move.call(0.12, [
		[0.0, {"th_f": 30.0, "sh_f": 20.0, "th_b": -30.0, "sh_b": 30.0, "torso": -14.0, "head": 0.0, "hip_y": 7.0}],
		[0.12, {"th_f": -36.0, "sh_f": 44.0, "th_b": 36.0, "sh_b": 30.0, "torso": 24.0, "head": -14.0, "hip_y": 5.0}, "out"]])
	var kneel := {"torso": 14.0, "head": 16.0, "hip_y": 16.0, "th_f": -82.0, "sh_f": 104.0, "th_b": 4.0, "sh_b": 92.0}
	c["heal"] = move.call(1.0, [[0.0, stand], [0.28, kneel, "out"], [0.62, kneel.merged({"torso": 10.0, "head": 10.0}, true)],
		[1.0, kneel.merged({"torso": 4.0, "head": -14.0}, true), "out"]])

	# The chain (Q): thrown with the free hand, then hauled along it or hanging on a wall.
	var coil := {"torso": -8.0, "head": -10.0, "th_f": -26.0, "sh_f": 30.0, "th_b": 22.0, "sh_b": 14.0, "hip_y": 3.0, "hip_x": -2.0}
	var hurl := {"torso": 18.0, "head": -14.0, "th_f": -48.0, "sh_f": 44.0, "th_b": 40.0, "sh_b": 10.0, "hip_y": 6.0, "hip_x": 5.0}
	c["chain_throw"] = move.call(0.26, [[0.0, stand], [0.06, coil, "out"], [0.11, hurl, "snap"], [0.26, hurl.merged({"torso": 14.0}, true)]])
	var haul := {"torso": 34.0, "head": -34.0, "th_f": -26.0, "sh_f": 50.0, "th_b": 30.0, "sh_b": 62.0, "hip_y": 0.0, "hip_x": 0.0}
	c["chain_zip"] = move.call(0.3, [[0.0, hurl], [0.08, haul, "out"], [0.3, haul.merged({"torso": 38.0, "th_b": 38.0}, true)]])
	c["wall_cling"] = {"loop": true, "procedural": true}

	# Katana.
	c["k_3"] = move.call(0.52, [[0.0, ready], [0.1, k.call(-14.0, 108.0, -4.0, -34.0, tall), "out"], [0.17, k.call(-22.0, 82.0, -8.0, -35.0, tall)],
		[0.24, k.call(32.0, 318.0, 22.0, -10.0, wide), "snap"], [0.36, k.call(36.0, 346.0, 20.0, -5.0, low), "out"], [0.52, ready]])
	c["k_up"] = move.call(0.36, [[0.0, ready], [0.06, k.call(20.0, 384.0, 4.0, -8.0, low.merged(up)), "out"], [0.14, k.call(-8.0, 196.0, 14.0, -38.0, tall.merged(up)), "linear"],
		[0.22, k.call(-18.0, 150.0, 4.0, -39.0, tall.merged(up)), "out"], [0.36, ready]])
	c["k_down"] = move.call(0.36, [[0.0, ready], [0.05, k.call(-6.0, 180.0, 6.0, -36.0, tuck), "out"], [0.11, k.call(40.0, 368.0, 15.0, -6.0, tuck), "snap"],
		[0.26, k.call(42.0, 366.0, 15.0, -5.0, tuck)], [0.36, ready.merged(tuck, true)]])
	c["k_dash"] = move.call(0.42, [[0.0, k.call(40.0, 270.0, -2.0, -15.0, low)], [0.06, k.call(44.0, 270.0, 26.0, -17.0, wide), "snap"],
		[0.26, k.call(40.0, 272.0, 27.0, -17.0, wide)], [0.42, ready]])
	c["k_counter"] = move.call(0.46, [[0.0, ready], [0.08, k.call(20.0, 424.0, -10.0, -10.0, low.merged(up)), "out"], [0.16, k.call(6.0, 244.0, 26.0, -28.0, wide.merged(up)), "snap"],
		[0.24, k.call(-12.0, 160.0, 12.0, -38.0, wide.merged(up)), "out"], [0.34, k.call(-12.0, 154.0, 10.0, -38.0, tall.merged(up))], [0.46, ready]])
	# Heavy: sunk low, blade at his side and pointing back, both hands on the grip (looping);
	# then everything at once: he draws and dashes through in one flat cut.
	var iai := ready.merged(HEAVY_HOLD[""], true)
	var through := {"torso": 40.0, "head": -26.0, "hip_y": 13.0, "hip_x": 10.0, "th_f": -82.0, "sh_f": 74.0, "th_b": 70.0, "sh_b": -4.0}
	c["k_heavy_hold"] = {"loop": true, "procedural": true}
	c["k_heavy"] = move.call(0.62, [[0.0, iai], [0.05, k.call(34.0, 150.0, 8.0, -24.0, through.merged({"edge": -1.0}, true)), "in"],
		[0.11, k.call(40.0, 286.0, 26.0, -16.0, through), "snap"], [0.2, k.call(38.0, 300.0, 28.0, -15.0, through), "out"],
		[0.38, k.call(34.0, 304.0, 26.0, -14.0, through.merged(one, true))], [0.62, ready, "smooth"]])
	var flick := {"torso": 6.0, "head": -4.0, "hip_y": 8.0, "th_f": -40.0, "sh_f": 44.0, "th_b": 36.0, "sh_b": 12.0}
	c["k_ult"] = move.call(1.5, [[0.0, ready], [0.12, iai, "out"], [0.44, iai.merged({"hip_y": 23.0, "torso": 50.0}, true)],
		[0.5, k.call(40.0, 286.0, 26.0, -16.0, through), "snap"], [0.62, k.call(38.0, 300.0, 28.0, -15.0, through), "out"],
		[0.95, k.call(34.0, 304.0, 26.0, -14.0, through.merged(one, true))], [1.08, k.call(-4.0, 210.0, 14.0, -30.0, flick), "out"],
		[1.16, k.call(16.0, 336.0, 16.0, -8.0, flick), "snap"], [1.5, ready, "smooth"]])
	c["k_air"] = move.call(0.36, [[0.0, ready.merged(tuck, true)], [0.08, k.call(-10.0, 122.0, -2.0, -34.0, tuck), "out"], [0.17, k.call(24.0, 322.0, 20.0, -12.0, tuck), "linear"],
		[0.26, k.call(22.0, 352.0, 15.0, -7.0, tuck)], [0.36, ready.merged(tuck, true)]])
	c["f_air"] = move.call(0.9, [[0.0, ready.merged(tuck, true)], [0.2, k.call(-22.0, 70.0, -8.0, -37.0, tuck), "out"], [0.34, k.call(44.0, 366.0, 16.0, -4.0, low), "snap"],
		[0.66, k.call(46.0, 366.0, 16.0, -3.0, low)], [0.9, ready, "out"]])
	c["f_counter"] = move.call(0.96, [[0.0, ready], [0.12, k.call(24.0, 430.0, -10.0, -8.0, low), "out"], [0.3, k.call(16.0, 262.0, 24.0, -24.0, wide.merged(up)), "snap"],
		[0.46, k.call(-10.0, 170.0, 12.0, -38.0, wide.merged(up)), "out"], [0.7, k.call(4.0, 320.0, 12.0, -10.0, tall.merged(one))], [0.96, ready]])

	# Bow: five aim directions, each drawing over half a second and then holding.
	var idle_bow := ready.merged(CARRY["bw_"], true)
	var aims := {"f": [270.0, 16.0, -19.0, 2.0], "uf": [225.0, 12.0, -30.0, -8.0], "u": [180.0, 1.0, -36.0, -12.0],
		"df": [315.0, 14.0, -9.0, 14.0], "d": [356.0, 5.0, -3.0, 22.0]}
	for key in aims:
		var a: Array = aims[key]
		var at := {"sword": a[0], "grip_x": a[1], "grip_y": a[2], "torso": a[3], "head": -float(a[3]) * 0.3, "two_hand": 1.0, "nock": 1.0}
		c["bw_aim_" + key] = move.call(0.56, [[0.0, ready.merged(wide, true).merged(at, true).merged({"draw": 0.15}, true)],
			[0.2, ready.merged(wide, true).merged(at, true).merged({"draw": 0.75}, true), "out"],
			[0.56, ready.merged(wide, true).merged(at, true).merged({"draw": 1.0}, true), "out"]])
	var level := {"sword": 270.0, "grip_x": 16.0, "grip_y": -19.0, "torso": 4.0, "two_hand": 1.0, "nock": 1.0}
	c["bw_finisher"] = move.call(1.14, [[0.0, idle_bow], [0.24, idle_bow.merged(wide, true).merged(level, true).merged({"draw": 0.4}, true), "out"],
		[0.52, idle_bow.merged(wide, true).merged(level, true).merged({"draw": 1.1, "torso": -8.0}, true), "out"],
		[0.56, idle_bow.merged(wide, true).merged(level, true).merged({"draw": 0.0, "nock": 0.0, "two_hand": 0.0, "ua_b": 70.0, "la_b": -40.0, "torso": -14.0}, true), "snap"],
		[0.86, idle_bow.merged(wide, true).merged({"sword": 278.0, "grip_x": 15.0, "grip_y": -18.0, "nock": 0.0, "two_hand": 0.0, "ua_b": 60.0, "la_b": -40.0}, true)], [1.14, idle_bow]])

	var block := idle_bow.merged({"sword": 196.0, "grip_x": 14.0, "grip_y": -34.0, "torso": -6.0, "two_hand": 0.0, "ua_b": -60.0, "la_b": -70.0,
		"hip_y": 8.0, "th_f": -36.0, "sh_f": 44.0}, true)
	var sky := {"sword": 180.0, "grip_x": 1.0, "grip_y": -36.0, "torso": -14.0, "head": 4.0, "two_hand": 1.0, "nock": 1.0}
	c["bw_ult"] = move.call(1.0, [[0.0, idle_bow], [0.12, idle_bow.merged(wide, true).merged(sky, true).merged({"draw": 0.4}, true), "out"],
		[0.28, idle_bow.merged(wide, true).merged(sky, true).merged({"draw": 1.15}, true), "out"],
		[0.31, idle_bow.merged(wide, true).merged(sky, true).merged({"draw": 0.0, "nock": 0.0, "two_hand": 0.0, "ua_b": 150.0, "la_b": -20.0, "torso": -20.0}, true), "snap"],
		[0.7, idle_bow.merged(wide, true).merged({"sword": 200.0, "grip_x": 3.0, "grip_y": -34.0, "torso": -10.0, "ua_b": 120.0, "la_b": -30.0}, true)], [1.0, idle_bow, "smooth"]])
	c["bw_parry"] = move.call(0.28, [[0.0, idle_bow], [0.05, block, "snap"], [0.21, block], [0.28, idle_bow]])
	c["bw_counter"] = move.call(0.5, [[0.0, block], [0.08, idle_bow.merged(wide, true).merged({"sword": 340.0, "grip_x": 22.0, "grip_y": -8.0, "torso": 22.0, "ua_b": 70.0, "la_b": -30.0}, true), "snap"],
		[0.18, idle_bow.merged(wide, true).merged(level, true).merged({"draw": 0.9, "torso": 2.0}, true), "out"],
		[0.24, idle_bow.merged(wide, true).merged(level, true).merged({"draw": 0.0, "nock": 0.0, "two_hand": 0.0, "ua_b": 70.0, "la_b": -40.0, "torso": -12.0}, true), "snap"],
		[0.38, idle_bow.merged(wide, true).merged({"sword": 278.0, "grip_x": 15.0, "grip_y": -18.0, "ua_b": 60.0, "la_b": -40.0}, true)], [0.5, idle_bow]])
	var down_aim := {"sword": 356.0, "grip_x": 5.0, "grip_y": -3.0, "torso": 22.0, "head": -7.0, "two_hand": 1.0, "nock": 1.0}
	c["bw_finisher_air"] = move.call(1.0, [[0.0, idle_bow.merged(tuck, true)], [0.2, idle_bow.merged(tuck, true).merged(down_aim, true).merged({"draw": 0.5}, true), "out"],
		[0.42, idle_bow.merged(tuck, true).merged(down_aim, true).merged({"draw": 1.1}, true), "out"],
		[0.46, idle_bow.merged(tuck, true).merged(down_aim, true).merged({"draw": 0.0, "nock": 0.0, "two_hand": 0.0, "ua_b": -40.0, "la_b": -40.0, "torso": 10.0}, true), "snap"],
		[0.72, idle_bow.merged(s["low"], true).merged({"sword": 300.0, "ua_b": 40.0, "la_b": -40.0}, true), "out"], [1.0, idle_bow]])

	# Chain sickle. "thrown" hides the sickle head: the game draws it flying.
	var hook := ready.merged(CARRY["ch_"], true)
	var away := {"thrown": 1.0, "two_hand": 0.0, "ua_b": 30.0, "la_b": -20.0}
	c["ch_1"] = move.call(0.34, [[0.0, hook], [0.07, k.call(-12.0, 118.0, -4.0, -33.0, tall.merged(one)), "out"], [0.13, k.call(22.0, 300.0, 22.0, -18.0, wide.merged(one)), "linear"],
		[0.2, k.call(22.0, 340.0, 18.0, -12.0, wide.merged(one))], [0.34, hook]])
	c["ch_2"] = move.call(0.36, [[0.0, hook], [0.08, k.call(20.0, 412.0, -6.0, -9.0, low.merged(one).merged(up, true)), "out"],
		[0.15, k.call(-6.0, 222.0, 20.0, -32.0, wide.merged(one).merged(up, true)), "linear"], [0.22, k.call(-10.0, 180.0, 10.0, -38.0, tall.merged(one).merged(up, true))], [0.36, hook]])
	c["ch_throw"] = move.call(0.6, [[0.0, hook], [0.14, k.call(-14.0, 96.0, -10.0, -30.0, wide.merged(one)), "out"],
		[0.2, k.call(24.0, 270.0, 26.0, -21.0, wide.merged(away)), "snap"], [0.4, k.call(22.0, 272.0, 25.0, -21.0, wide.merged(away))],
		[0.48, k.call(0.0, 280.0, 4.0, -20.0, wide.merged(one))], [0.6, hook]])
	c["ch_up"] = move.call(0.42, [[0.0, hook], [0.08, k.call(18.0, 400.0, 0.0, -8.0, low.merged(one)), "out"], [0.14, k.call(-16.0, 178.0, 6.0, -43.0, tall.merged(away)), "snap"],
		[0.3, k.call(-16.0, 178.0, 6.0, -43.0, tall.merged(away))], [0.42, hook]])
	c["ch_down"] = move.call(0.4, [[0.0, hook.merged(tuck, true)], [0.07, k.call(-4.0, 190.0, 6.0, -36.0, tuck.merged(one)), "out"],
		[0.14, k.call(38.0, 372.0, 15.0, -6.0, tuck.merged(one)), "snap"], [0.28, k.call(38.0, 374.0, 15.0, -5.0, tuck.merged(one))], [0.4, hook.merged(tuck, true)]])
	c["ch_finisher"] = move.call(1.2, [[0.0, hook], [0.2, k.call(-14.0, 96.0, -10.0, -30.0, wide.merged(one)), "out"], [0.3, k.call(24.0, 270.0, 26.0, -21.0, wide.merged(away)), "snap"],
		[0.46, k.call(-12.0, 260.0, -6.0, -20.0, wide.merged(away)), "snap"], [0.56, k.call(30.0, 330.0, 24.0, -14.0, wide.merged(one)), "snap"],
		[0.8, k.call(32.0, 344.0, 22.0, -10.0, low.merged(one))], [1.2, hook]])

	# Every weapon's version of the shared moves.
	for pre in CARRY:
		var carry: Dictionary = CARRY[pre]
		for clip in ["jump", "apex", "fall", "land", "run_start", "run_stop", "turn", "double_jump", "parry", "hurt"]:
			var source: Dictionary = c[clip]
			var keys: Array = []
			for key in source["keys"]:
				var change: Dictionary = {} if clip == "parry" or clip == "hurt" else carry
				keys.append([key[0], (key[1] as Dictionary).merged(change, true)] + (key as Array).slice(2))
			var copy := source.duplicate()
			copy["keys"] = keys
			c[pre + clip] = copy
		for clip in ["idle", "run", "dash"]:
			c[pre + clip] = {"loop": true, "procedural": true}
		# The chain: the weapon stays in the near hand, the free hand throws.
		var free := {"two_hand": 0.0}
		for clip in ["chain_throw", "chain_zip"]:
			var keys: Array = []
			var arm: Array = {"chain_throw": [[0.0, 20.0, -30.0], [0.06, 60.0, -10.0], [0.11, -100.0, -6.0], [0.26, -98.0, -6.0]],  # la_b: bend at the elbow
				"chain_zip": [[0.0, -98.0, -6.0], [0.08, -138.0, -8.0], [0.3, -140.0, -8.0]]}[clip]
			for i in c[clip]["keys"].size():
				var key: Array = c[clip]["keys"][i]
				var hold: Dictionary = (key[1] as Dictionary).merged(carry, true).merged(free, true)
				hold["ua_b"] = arm[i][1]
				hold["la_b"] = arm[i][2]
				keys.append([key[0], hold] + key.slice(2))
			c[pre + clip] = {"length": c[clip]["length"], "keys": keys}
		c[pre + "wall_cling"] = {"loop": true, "procedural": true}
	_add_spear(c, ready, move, s)
	_add_daggers(c, ready, move, s)


## The spear: front hand near the blade, rear hand far down the shaft, held across him.
## Short jabs, a sweeping cut, a lunging thrust; everything reaches.
func _add_spear(c: Dictionary, ready: Dictionary, move: Callable, s: Dictionary) -> void:
	var stance := {"torso": 6.0, "head": -4.0, "hip_y": 7.0, "th_f": -36.0, "sh_f": 38.0, "th_b": 34.0, "sh_b": 14.0}
	var rest: Dictionary = ready.merged(stance, true).merged(CARRY["sp_"], true)
	var lunge := {"hip_y": 11.0, "hip_x": 8.0, "th_f": -74.0, "sh_f": 66.0, "th_b": 62.0, "sh_b": -2.0}
	var tuck: Dictionary = s["tuck"]
	var sp := func(torso: float, sword: float, gx: float, gy: float, extra: Dictionary = {}) -> Dictionary:
		return rest.merged({"torso": torso, "sword": sword, "grip_x": gx, "grip_y": gy}.merged(extra, true), true)
	c["sp_1"] = move.call(0.34, [[0.0, rest], [0.07, sp.call(0.0, 262.0, 5.0, -16.0), "out"], [0.12, sp.call(20.0, 267.0, 27.0, -18.0, lunge), "snap"],
		[0.2, sp.call(19.0, 267.0, 26.0, -18.0, lunge)], [0.34, rest]])
	c["sp_2"] = move.call(0.44, [[0.0, rest], [0.1, sp.call(-10.0, 160.0, 4.0, -34.0, {"th_f": -30.0, "sh_f": 24.0}), "out"],
		[0.18, sp.call(22.0, 292.0, 18.0, -15.0, lunge), "linear"], [0.26, sp.call(24.0, 308.0, 17.0, -12.0, lunge), "out"], [0.44, rest]])
	c["sp_3"] = move.call(0.56, [[0.0, rest], [0.16, sp.call(8.0, 266.0, -3.0, -14.0, s["low"]), "out"], [0.23, sp.call(34.0, 268.0, 33.0, -17.0, lunge), "snap"],
		[0.4, sp.call(33.0, 268.0, 32.0, -17.0, lunge)], [0.56, rest]])
	c["sp_up"] = move.call(0.4, [[0.0, rest], [0.08, sp.call(12.0, 214.0, 6.0, -14.0, s["low"]), "out"], [0.15, sp.call(-10.0, 186.0, 8.0, -46.0, s["tall"]), "snap"],
		[0.26, sp.call(-10.0, 186.0, 8.0, -46.0, s["tall"])], [0.4, rest]])
	c["sp_down"] = move.call(0.42, [[0.0, rest.merged(tuck, true)], [0.07, sp.call(6.0, 300.0, 8.0, -30.0, tuck), "out"], [0.13, sp.call(26.0, 356.0, 10.0, -2.0, tuck), "snap"],
		[0.3, sp.call(26.0, 356.0, 10.0, -2.0, tuck)], [0.42, rest.merged(tuck, true)]])
	c["sp_air"] = move.call(0.4, [[0.0, rest.merged(tuck, true)], [0.08, sp.call(-12.0, 140.0, -2.0, -30.0, tuck), "out"], [0.18, sp.call(20.0, 300.0, 22.0, -18.0, tuck), "linear"],
		[0.28, sp.call(22.0, 330.0, 18.0, -12.0, tuck)], [0.4, rest.merged(tuck, true)]])
	c["sp_rush"] = move.call(0.42, [[0.0, sp.call(40.0, 268.0, 2.0, -15.0, s["low"])], [0.05, sp.call(44.0, 270.0, 30.0, -17.0, lunge), "snap"],
		[0.26, sp.call(42.0, 270.0, 30.0, -17.0, lunge)], [0.42, rest]])
	var brace: Dictionary = rest.merged(HEAVY_HOLD["sp_"], true)
	var far := {"hip_y": 13.0, "hip_x": 12.0, "th_f": -84.0, "sh_f": 70.0, "th_b": 72.0, "sh_b": -6.0}
	c["sp_heavy_hold"] = {"loop": true, "procedural": true}
	c["sp_charge"] = move.call(0.52, [[0.0, brace], [0.06, sp.call(44.0, 270.0, 36.0, -17.0, far), "snap"],
		[0.36, sp.call(42.0, 270.0, 35.0, -17.0, far)], [0.52, rest, "smooth"]])
	var guard: Dictionary = sp.call(-6.0, 204.0, 12.0, -30.0, {"hip_y": 9.0, "th_f": -40.0, "sh_f": 46.0})
	c["sp_parry"] = move.call(0.28, [[0.0, rest], [0.05, guard, "snap"], [0.21, guard], [0.28, rest]])
	c["sp_counter"] = move.call(0.5, [[0.0, guard], [0.08, sp.call(-12.0, 120.0, 2.0, -38.0, s["tall"]), "out"],
		[0.16, sp.call(24.0, 300.0, 22.0, -14.0, lunge), "snap"], [0.28, sp.call(34.0, 268.0, 32.0, -17.0, lunge), "snap"], [0.38, sp.call(32.0, 268.0, 31.0, -17.0, lunge)], [0.5, rest]])
	c["sp_finisher"] = move.call(1.14, [[0.0, rest], [0.26, sp.call(6.0, 268.0, -4.0, -16.0, s["low"]), "out"], [0.42, sp.call(36.0, 268.0, 33.0, -18.0, lunge), "snap"],
		[0.6, sp.call(32.0, 262.0, 30.0, -20.0, lunge)], [0.76, sp.call(-12.0, 200.0, 12.0, -40.0, s["tall"]), "snap"], [0.98, sp.call(-12.0, 198.0, 11.0, -41.0, s["tall"])], [1.14, rest]])
	var spin_keys := [[0.0, rest]]
	var t := 0.08
	for i in 8:  # the spear whirls around him twice, the body turning with it
		spin_keys.append([t, sp.call(-10.0 + 16.0 * (i % 2), 90.0 + 90.0 * i, 6.0, -22.0, s["wide"]), "linear"])
		t += 0.075
	spin_keys.append([0.78, sp.call(-24.0, 150.0, -4.0, -40.0, s["tall"]), "out"])
	spin_keys.append([0.86, sp.call(40.0, 340.0, 24.0, -6.0, s["low"]), "snap"])
	spin_keys.append([1.0, sp.call(40.0, 342.0, 23.0, -5.0, s["low"])])
	spin_keys.append([1.15, rest, "smooth"])
	c["sp_ult"] = move.call(1.15, spin_keys)
	c["sp_plunge"] = move.call(0.9, [[0.0, rest.merged(tuck, true)], [0.2, sp.call(-6.0, 330.0, 6.0, -36.0, tuck), "out"], [0.34, sp.call(30.0, 360.0, 10.0, 0.0, s["low"]), "snap"],
		[0.66, sp.call(32.0, 360.0, 10.0, 1.0, s["low"])], [0.9, rest, "out"]])


## Twin daggers: the near one held forward, the far one reversed along the forearm.
## Quick, low, never still: every key sets both arms (sword/grip for the near hand,
## ua_b/la_b for the far one).
func _add_daggers(c: Dictionary, ready: Dictionary, move: Callable, s: Dictionary) -> void:
	var crouch := {"torso": 16.0, "head": -10.0, "hip_y": 10.0, "th_f": -42.0, "sh_f": 54.0, "th_b": 38.0, "sh_b": 30.0}
	var rest: Dictionary = ready.merged(crouch, true).merged(CARRY["dg_"], true)
	var lunge := {"hip_y": 12.0, "hip_x": 8.0, "th_f": -72.0, "sh_f": 70.0, "th_b": 62.0, "sh_b": 4.0}
	var tuck: Dictionary = s["tuck"]
	var dg := func(torso: float, sword: float, gx: float, gy: float, ub: float, lb: float, extra: Dictionary = {}) -> Dictionary:
		return rest.merged({"torso": torso, "sword": sword, "grip_x": gx, "grip_y": gy, "ua_b": ub, "la_b": lb}.merged(extra, true), true)
	c["dg_1"] = move.call(0.3, [[0.0, rest], [0.05, dg.call(8.0, 196.0, 4.0, -30.0, 30.0, -60.0), "out"], [0.1, dg.call(22.0, 330.0, 20.0, -12.0, 40.0, -50.0, lunge), "linear"],
		[0.18, dg.call(22.0, 336.0, 19.0, -11.0, 40.0, -50.0, lunge)], [0.3, rest]])
	c["dg_2"] = move.call(0.3, [[0.0, rest], [0.05, dg.call(-6.0, 330.0, 2.0, -12.0, 76.0, -60.0), "out"], [0.1, dg.call(24.0, 340.0, 6.0, -10.0, -104.0, -8.0, lunge), "snap"],
		[0.18, dg.call(24.0, 340.0, 6.0, -10.0, -100.0, -10.0, lunge)], [0.3, rest]])
	c["dg_3"] = move.call(0.42, [[0.0, rest], [0.1, dg.call(-8.0, 168.0, 6.0, -38.0, -152.0, -22.0, s["tall"]), "out"],
		[0.17, dg.call(30.0, 330.0, 20.0, -8.0, -58.0, 30.0, lunge), "snap"], [0.28, dg.call(30.0, 334.0, 19.0, -7.0, -56.0, 30.0, lunge)], [0.42, rest]])
	c["dg_up"] = move.call(0.36, [[0.0, rest], [0.06, dg.call(20.0, 330.0, 6.0, -6.0, 30.0, -40.0, s["low"]), "out"],
		[0.13, dg.call(-10.0, 190.0, 8.0, -44.0, -170.0, -6.0, s["tall"]), "snap"], [0.24, dg.call(-10.0, 188.0, 8.0, -44.0, -168.0, -6.0, s["tall"])], [0.36, rest]])
	c["dg_down"] = move.call(0.38, [[0.0, rest.merged(tuck, true)], [0.06, dg.call(4.0, 260.0, 8.0, -30.0, -120.0, -20.0, tuck), "out"],
		[0.11, dg.call(30.0, 356.0, 8.0, -2.0, 6.0, 8.0, tuck), "snap"], [0.28, dg.call(30.0, 356.0, 8.0, -2.0, 6.0, 8.0, tuck)], [0.38, rest.merged(tuck, true)]])
	c["dg_air"] = move.call(0.4, [[0.0, rest.merged(tuck, true)], [0.04, dg.call(10.0, 270.0, 22.0, -20.0, -90.0, 0.0, tuck), "out"],
		[0.3, dg.call(10.0, 272.0, 22.0, -20.0, -90.0, 0.0, tuck)], [0.4, rest.merged(tuck, true)]])
	c["dg_rush"] = move.call(0.4, [[0.0, dg.call(36.0, 280.0, 4.0, -12.0, 40.0, -40.0, s["low"])], [0.04, dg.call(40.0, 274.0, 26.0, -16.0, -84.0, -10.0, lunge), "snap"],
		[0.24, dg.call(40.0, 274.0, 26.0, -16.0, -84.0, -10.0, lunge)], [0.4, rest]])
	var cross: Dictionary = dg.call(-4.0, 202.0, 10.0, -32.0, -140.0, -40.0, {"hip_y": 9.0})
	c["dg_parry"] = move.call(0.28, [[0.0, rest], [0.05, cross, "snap"], [0.21, cross], [0.28, rest]])
	c["dg_counter"] = move.call(0.46, [[0.0, cross], [0.08, dg.call(22.0, 330.0, 22.0, -12.0, 60.0, -40.0, lunge), "snap"],
		[0.16, dg.call(24.0, 250.0, 14.0, -24.0, -102.0, -10.0, lunge), "snap"], [0.26, dg.call(34.0, 272.0, 28.0, -17.0, -90.0, -6.0, lunge), "snap"],
		[0.34, dg.call(32.0, 272.0, 27.0, -17.0, -90.0, -6.0, lunge)], [0.46, rest]])
	c["dg_heavy_hold"] = {"loop": true, "procedural": true}
	var dart: Dictionary = dg.call(40.0, 274.0, 26.0, -16.0, -84.0, -10.0, lunge)
	c["dg_ult"] = move.call(1.3, [[0.0, rest], [0.14, dg.call(-10.0, 196.0, 8.0, -36.0, -150.0, -20.0, s["tall"]), "out"], [0.22, dart, "snap"],
		[0.34, dg.call(30.0, 330.0, 20.0, -10.0, 60.0, -40.0, lunge), "snap"], [0.46, dart, "snap"], [0.58, dg.call(30.0, 196.0, 10.0, -30.0, -110.0, -6.0, lunge), "snap"],
		[0.7, dart, "snap"], [0.82, dg.call(30.0, 330.0, 20.0, -10.0, 60.0, -40.0, lunge), "snap"], [0.98, dart, "snap"],
		[1.12, dg.call(4.0, 300.0, 4.0, -14.0, 70.0, -40.0, s["tall"]), "out"], [1.3, rest]])
	# The flurry: cut after cut, the hands taking turns, while he blinks forward.
	var keys := [[0.0, rest.merged(HEAVY_HOLD["dg_"], true)]]
	var t := 0.04
	for i in 7:
		var near_turn := i % 2 == 0
		keys.append([t, dg.call(30.0 + (i % 3) * 3.0, 330.0 if near_turn else 196.0, 22.0 if near_turn else 10.0, -12.0 if near_turn else -30.0,
			60.0 if near_turn else -110.0, -40.0 if near_turn else -6.0, lunge), "snap"])
		t += 0.06
	keys.append([0.5, dg.call(34.0, 272.0, 28.0, -17.0, -90.0, -6.0, lunge), "snap"])
	keys.append([0.72, rest, "smooth"])
	c["dg_heavy"] = move.call(0.72, keys)
	c["dg_finisher"] = move.call(1.0, [[0.0, rest], [0.2, dg.call(8.0, 200.0, 4.0, -32.0, -150.0, -20.0, s["tall"]), "out"],
		[0.3, dg.call(30.0, 330.0, 20.0, -10.0, -58.0, 30.0, lunge), "snap"], [0.44, dg.call(32.0, 272.0, 30.0, -18.0, -92.0, -4.0, lunge), "snap"],
		[0.7, dg.call(30.0, 272.0, 29.0, -18.0, -92.0, -4.0, lunge)], [0.82, dg.call(10.0, 120.0, 0.0, -24.0, 60.0, -40.0, s["tall"]), "snap"], [1.0, rest]])
	c["dg_finisher_air"] = move.call(0.9, [[0.0, rest.merged(tuck, true)], [0.1, dg.call(10.0, 270.0, 22.0, -20.0, -90.0, 0.0, tuck), "out"],
		[0.4, dg.call(30.0, 356.0, 10.0, -2.0, 6.0, 8.0, s["low"]), "snap"], [0.66, dg.call(30.0, 356.0, 10.0, -1.0, 6.0, 8.0, s["low"])], [0.9, rest, "out"]])


## The gloved arm: up in front of the chest while the glove comes off, then thrust out.
func _drain_arm(t: float) -> Array:
	var keys := [[0.0, 4.0, -8.0], [0.3, -34.0, -132.0], [1.05, -38.0, -126.0], [1.3, -78.0, -92.0], [2.3, -82.0, -98.0], [2.6, 0.0, -20.0]]
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			var u := smoothstep(0.0, 1.0, (t - keys[i - 1][0]) / (keys[i][0] - keys[i - 1][0]))
			return [lerpf(keys[i - 1][1], keys[i][1], u), lerpf(keys[i - 1][2], keys[i][2], u)]
	return [keys[-1][1], keys[-1][2]]


## Where the loose glove is: on the hand, drawn off its fingertips, then falling.
func _glove_at(hand: Vector2) -> Vector2:
	var tug := smoothstep(0.55, 0.9, _time)
	var at := hand + Vector2(10.0 + 78.0 * tug, -8.0 - 22.0 * sin(tug * PI))
	var fall := maxf(0.0, _time - 1.05)
	return at + Vector2(30.0 * fall, 900.0 * fall * fall)


func _drain_hand(hand: Vector2) -> void:
	var col := Color(0, 1, 1) if zones else Color(0.23, 0.22, 0.29)
	if _time >= GLOVE_OFF and _time < 1.55:  # the empty glove: cuff, palm, slack fingers
		var t := Transform2D(0.35 + maxf(0.0, _time - 1.05) * 6.0, _glove_at(hand) - FLOOR)
		_shape(t, [Vector2(-22, -10), Vector2(-6, -14), Vector2(10, -12), Vector2(30, -14), Vector2(32, -6), Vector2(16, -3), Vector2(34, 0),
			Vector2(33, 8), Vector2(14, 8), Vector2(26, 15), Vector2(20, 20), Vector2(-4, 14), Vector2(-22, 10)], col, 3.5)
		if not zones:
			draw_line(t * Vector2(-15, -10), t * Vector2(-15, 10), Color(0.62, 0.5, 0.3), 4.0, true)
			draw_line(t * Vector2(-6, -6), t * Vector2(12, -4), Color(0.42, 0.4, 0.5), 2.5, true)
	if zones:
		return
	var at := hand - FLOOR
	var flash := 1.0 - absf(_time - GLOVE_OFF - 0.06) / 0.14  # the seal comes loose
	if flash > 0.0:
		draw_arc(at, 20.0 + 40.0 * (1.0 - flash), 0.0, TAU, 32, Color(0.45, 0.62, 1.0, flash), 7.0 * flash, true)
	var grow := smoothstep(1.0, 1.35, _time) * (1.0 - smoothstep(2.3, 2.55, _time))
	if grow < 0.02:
		return
	var palm := at + Vector2(16, -2)
	for i in 14:  # black smoke curling in the open palm
		var a := i * 2.4 + _time * (3.0 + (i % 3))
		var r := (10.0 + (i % 5) * 7.0) * grow
		draw_circle(palm + Vector2(cos(a), sin(a) * 0.8) * r, (20.0 - (i % 5) * 2.5) * grow, Color(0.05, 0.02, 0.1, 0.45))
	draw_circle(palm, 13.0 * grow, Color(0.01, 0.0, 0.03, 0.95))
	draw_arc(palm, 18.0 * grow, _time * 7.0, _time * 7.0 + 4.0, 20, Color(0.55, 0.45, 1.0, 0.8), 3.0, true)


## Shadow gathers in his open hand; it bursts, and the scythe is in his grip.
func _transform_fx(palm: Vector2) -> void:
	# Shadow smoke gathers and coils around the open hand; at TRANSFORM_AT it bursts
	# and the scythe is in his grip, still trailing smoke.
	var t := _time
	var gather := smoothstep(0.1, TRANSFORM_AT, t)
	var fade := 1.0 - smoothstep(TRANSFORM_AT + 0.1, TRANSFORM_AT + 0.6, t)
	for i in 46:  # thick black smoke, curling in toward the hand
		var u := fposmod(t * 1.4 + i * 0.113, 1.0)
		var a := i * 2.4 + t * (3.0 + (i % 4))
		var r := (300.0 * (1.0 - u) + 30.0) * (1.0 - 0.45 * gather)
		var at := palm + Vector2(cos(a), sin(a) * 0.7) * r + Vector2(0, -u * 90.0)
		draw_circle(at, (26.0 + 46.0 * u) * maxf(gather, 0.25) * fade, Color(0.03, 0.01, 0.07, 0.55 * maxf(gather, 0.3) * fade))
	for i in 10:  # wisps trailing off the fingers after
		var u := fposmod(t * 2.2 + i * 0.31, 1.0)
		draw_circle(palm + Vector2(sin(i * 1.7 + t * 3.0) * 30.0, -u * 160.0), 18.0 * (1.0 - u) * fade, Color(0.08, 0.04, 0.16, 0.5 * fade))
	if t < TRANSFORM_AT:
		draw_circle(palm, 60.0 * gather, Color(0.01, 0.0, 0.03, 0.92))
		draw_arc(palm, 74.0 * gather, t * 8.0, t * 8.0 + 4.2, 28, Color(0.5, 0.45, 1.0, 0.85 * gather), 8.0, true)
		draw_arc(palm, 50.0 * gather, -t * 11.0, -t * 11.0 + 3.0, 24, Color(0.4, 0.55, 1.0, 0.6 * gather), 5.0, true)
	var burst := 1.0 - absf(t - TRANSFORM_AT) / 0.2
	if burst > 0.0:
		draw_circle(palm, 200.0 * burst, Color(0.03, 0.01, 0.08, 0.85 * burst))
		draw_arc(palm, 60.0 + 380.0 * (1.0 - burst), 0.0, TAU, 56, Color(0.5, 0.6, 1.0, burst), 18.0 * burst, true)

## A long dark haft with a great crescent blade, edged in blue light. `grip` is the hand,
## `sdir` points from the hand to the blade end; a spear point finishes the other end.
func _draw_scythe(grip: Vector2, sdir: Vector2) -> void:
	var e := 1.0 if p("edge") >= 0.0 else -1.0
	var side := sdir.rotated(PI / 2.0) * e
	var butt := grip - sdir * SCYTHE_BACK - FLOOR
	var top := grip + sdir * SCYTHE_REACH - FLOOR
	var ink := Color(0, 0, 0) if zones else Color(0.03, 0.02, 0.06)
	draw_line(butt, top, ink, 22.0, not zones)
	draw_line(butt, top, Color(0, 0, 0) if zones else Color(0.17, 0.18, 0.28), 14.0, not zones)
	var at := func(s: float, d: float) -> Vector2: return top + side * s + sdir * d
	var blade := PackedVector2Array([at.call(-40.0, 8.0), at.call(10.0, 46.0), at.call(100.0, 58.0), at.call(190.0, 30.0), at.call(268.0, -26.0),
		at.call(318.0, -112.0), at.call(244.0, -52.0), at.call(166.0, -18.0), at.call(90.0, -8.0), at.call(28.0, -30.0), at.call(-6.0, -34.0)])
	var spur := PackedVector2Array([at.call(-30.0, 20.0), at.call(-86.0, 16.0), at.call(-128.0, -30.0), at.call(-76.0, -10.0), at.call(-24.0, -14.0)])
	var spear := PackedVector2Array([butt - sdir * 84.0, butt - sdir * 30.0 + side * 20.0, butt + sdir * 4.0, butt - sdir * 30.0 - side * 20.0])
	for shape in [blade, spur, spear]:
		draw_colored_polygon(shape, Color(0, 0, 0) if zones else Color(0.09, 0.09, 0.18))
		var outline: PackedVector2Array = shape.duplicate()
		outline.append(shape[0])
		draw_polyline(outline, ink, 6.0, not zones)
	if zones:
		return
	var edge := PackedVector2Array([at.call(28.0, -26.0), at.call(90.0, -4.0), at.call(166.0, -14.0), at.call(244.0, -48.0), at.call(314.0, -107.0)])
	draw_polyline(edge, Color(0.3, 0.5, 1.0, 0.45), 24.0, true)
	draw_polyline(edge, Color(0.55, 0.78, 1.0), 10.0, true)
	draw_polyline(edge, Color(0.95, 0.98, 1.0), 3.0, true)
	draw_polyline(PackedVector2Array([at.call(24.0, 28.0), at.call(104.0, 40.0), at.call(182.0, 16.0)]), Color(0.34, 0.4, 0.66), 4.0, true)
	draw_polyline(PackedVector2Array([at.call(-40.0, -4.0), at.call(-116.0, -27.0)]), Color(0.55, 0.78, 1.0), 5.0, true)
	draw_line(butt - sdir * 70.0, butt - sdir * 12.0, Color(0.55, 0.78, 1.0), 4.0, true)
	for d in [-30.0, -52.0, -74.0]:  # bindings below the blade
		draw_line(at.call(-14.0, d), at.call(14.0, d + 8.0), Color(0.24, 0.36, 0.8), 8.0, true)
	draw_circle(top, 20.0, Color(0.6, 0.48, 0.28))
	draw_circle(top, 9.0, Color(0.4, 0.62, 1.0))
	draw_circle(butt, 13.0, Color(0.6, 0.48, 0.28))


func spring_omega(key: String) -> float:
	if key in ["edge", "draw", "nock", "thrown"] or (animation in [&"run", &"walk", &"s_run", &"sp_run", &"bw_run", &"ch_run", &"dg_run", &"kd_run"] and (key.begins_with("th_") or key.begins_with("sh_"))):
		return 0.0
	return super.spring_omega(key)


func base_pose() -> Dictionary:
	var d: Dictionary = super.base_pose()
	d["edge"] = 1.0  # which way the cutting edge faces
	d["draw"] = 0.0    # bowstring, 0 slack .. 1 full
	d["nock"] = 0.0    # 1: an arrow is on the string
	d["thrown"] = 0.0  # 1: the sickle head has left his hand
	return d


## Sword moves after testSprite/rio-asm_sword_quick_strike.png.
## sword angle: 180 up, 270 forward, 360 down, 90 back, 405 down and back.
func clips() -> Dictionary:
	var c: Dictionary = super.clips()
	var ready := {"torso": 8.0, "hip_y": 4.0, "grip_x": 12.0, "grip_y": -14.0, "sword": 222.0, "th_f": -28.0, "sh_f": 30.0, "th_b": 26.0, "sh_b": 8.0}
	var with := func(extra: Dictionary) -> Dictionary: return ready.merged(extra, true)

	# Strike (0.38 s; the game's hit window is 0.12-0.26): over the head, lunge, diagonal cut.
	var over: Dictionary = with.call({"torso": -8.0, "head": -3.0, "grip_x": 1.0, "grip_y": -36.0, "sword": 100.0, "hip_x": -3.0, "th_f": -40.0, "sh_f": 48.0})
	var chop: Dictionary = with.call({"torso": 10.0, "grip_x": 15.0, "grip_y": -29.0, "sword": 205.0, "hip_x": 4.0, "hip_y": 6.0, "th_f": -54.0, "sh_f": 50.0, "th_b": 40.0, "sh_b": 4.0})
	var lunge: Dictionary = with.call({"torso": 25.0, "head": 2.0, "grip_x": 18.0, "grip_y": -13.0, "sword": 300.0, "hip_x": 9.0, "hip_y": 9.0, "th_f": -68.0, "sh_f": 66.0, "th_b": 54.0, "sh_b": -2.0})
	var settle: Dictionary = lunge.merged({"sword": 308.0, "grip_y": -11.0, "torso": 27.0}, true)
	c["swing"] = {"length": 0.38, "keys": [[0.0, ready], [0.08, over, "out"], [0.125, chop, "linear"], [0.165, lunge, "linear"],
		[0.27, settle, "out"], [0.38, ready]]}

	# Return cut (0.38 s): from low behind, edge up, rising across.
	var coil: Dictionary = with.call({"torso": 18.0, "grip_x": 0.0, "grip_y": -9.0, "sword": 404.0, "edge": -1.0, "hip_y": 8.0, "th_f": -46.0, "sh_f": 52.0})
	var sweep: Dictionary = with.call({"torso": 10.0, "grip_x": 17.0, "grip_y": -15.0, "sword": 284.0, "edge": -1.0, "hip_x": 7.0, "hip_y": 6.0, "th_f": -54.0, "sh_f": 48.0, "th_b": 42.0, "sh_b": 4.0})
	var high: Dictionary = with.call({"torso": -5.0, "head": -7.0, "grip_x": 12.0, "grip_y": -33.0, "sword": 192.0, "edge": -1.0, "hip_x": 5.0, "th_f": -34.0, "sh_f": 24.0})
	c["swing_b"] = {"length": 0.38, "keys": [[0.0, ready], [0.08, coil, "out"], [0.125, sweep, "linear"], [0.17, high, "linear"], [0.28, high], [0.38, ready]]}

	var guard: Dictionary = with.call({"torso": -3.0, "grip_x": 12.0, "grip_y": -22.0, "sword": 202.0, "hip_y": 6.0, "th_f": -34.0, "sh_f": 42.0})
	c["parry"] = {"length": 0.28, "keys": [[0.0, ready], [0.05, guard, "snap"], [0.21, guard], [0.28, ready]]}

	# Hurt (0.3 s): the hit snaps him back, head whips, knees give, then he recovers.
	var hit: Dictionary = with.call({"torso": -36.0, "head": -26.0, "hip_x": -10.0, "hip_y": 3.0, "grip_x": 3.0, "grip_y": -9.0, "sword": 300.0,
		"two_hand": 0.3, "ua_b": 40.0, "la_b": -30.0, "th_f": -8.0, "sh_f": 14.0, "th_b": 30.0, "sh_b": 30.0})
	var reel: Dictionary = with.call({"torso": -14.0, "head": -10.0, "hip_x": -8.0, "hip_y": 9.0, "grip_x": 8.0, "grip_y": -11.0, "sword": 262.0,
		"two_hand": 0.7, "th_f": -26.0, "sh_f": 40.0, "th_b": 30.0, "sh_b": 22.0})
	c["hurt"] = {"length": 0.3, "keys": [[0.0, ready], [0.04, hit, "snap"], [0.14, reel, "out"], [0.3, with.call({"hip_y": 6.0})]]}

	# Deathblow (0.75 s; the game lands it at 0.32): coil low, explode into a thrust,
	# hold, rip the blade out in a rising cut, then flick it clean.
	var load: Dictionary = with.call({"torso": 20.0, "head": 2.0, "grip_x": -6.0, "grip_y": -14.0, "sword": 266.0, "hip_x": -4.0, "hip_y": 11.0,
		"th_f": -52.0, "sh_f": 74.0, "th_b": 44.0, "sh_b": 26.0})
	var stab: Dictionary = with.call({"torso": 28.0, "head": 4.0, "grip_x": 22.0, "grip_y": -18.0, "sword": 270.0, "hip_x": 13.0, "hip_y": 10.0,
		"th_f": -72.0, "sh_f": 64.0, "th_b": 60.0, "sh_b": -6.0})
	var push: Dictionary = stab.merged({"torso": 31.0, "grip_x": 24.0, "hip_x": 14.0}, true)
	var rip: Dictionary = with.call({"torso": -6.0, "head": -8.0, "grip_x": 13.0, "grip_y": -34.0, "sword": 150.0, "edge": -1.0, "hip_x": 9.0,
		"hip_y": 5.0, "th_f": -50.0, "sh_f": 40.0, "th_b": 40.0, "sh_b": 6.0})
	var flick: Dictionary = with.call({"torso": 6.0, "grip_x": 15.0, "grip_y": -10.0, "sword": 338.0, "two_hand": 0.0, "ua_b": 30.0, "la_b": -24.0,
		"hip_x": 6.0, "hip_y": 3.0, "th_f": -30.0, "sh_f": 24.0, "th_b": 28.0, "sh_b": 6.0})
	c["deathblow"] = {"length": 0.75, "keys": [[0.0, ready], [0.17, load, "out"], [0.23, stab, "snap"], [0.46, push], [0.55, rip, "snap"],
		[0.64, flick, "snap"], [0.75, flick]]}

	# Defeated (0.9 s): staggers, plants the blade, drops to one knee, slumps over it.
	var stagger: Dictionary = hit.merged({"torso": -16.0, "hip_x": -8.0}, true)
	var plant: Dictionary = with.call({"torso": 14.0, "head": 8.0, "grip_x": 14.0, "grip_y": -10.0, "sword": 356.0, "hip_x": -6.0, "hip_y": 8.0,
		"th_f": -40.0, "sh_f": 60.0, "th_b": 10.0, "sh_b": 40.0})
	var kneel := {"torso": 30.0, "head": 16.0, "hip_x": -4.0, "hip_y": 16.0, "th_f": -70.0, "sh_f": 120.0, "th_b": 0.0, "sh_b": 90.0,
		"grip_x": 13.0, "grip_y": -8.0, "sword": 358.0, "two_hand": 1.0}
	var slump: Dictionary = kneel.merged({"torso": 40.0, "head": 28.0, "two_hand": 0.0, "ua_b": 8.0, "la_b": -4.0, "hip_y": 17.0}, true)
	c["dead"] = {"length": 0.9, "keys": [[0.0, ready], [0.07, stagger, "snap"], [0.3, plant, "out"], [0.44, kneel, "in"], [0.9, slump, "out"]]}

	# Enemy moves: raise and hold, a fast cut, a dazed stagger.
	var raised: Dictionary = with.call({"torso": -6.0, "head": -4.0, "grip_x": 2.0, "grip_y": -35.0, "sword": 112.0, "hip_x": -2.0, "th_f": -36.0, "sh_f": 44.0})
	c["telegraph"] = {"length": 0.5, "keys": [[0.0, ready], [0.3, raised, "out"], [0.5, raised.merged({"torso": -8.0, "sword": 106.0}, true)]]}
	c["strike"] = {"length": 0.28, "keys": [[0.0, raised], [0.05, chop, "linear"], [0.09, lunge, "linear"], [0.2, settle, "out"], [0.28, settle]]}
	var daze: Dictionary = with.call({"torso": 30.0, "head": 22.0, "grip_x": 9.0, "grip_y": -4.0, "sword": 352.0, "two_hand": 0.0, "ua_b": 6.0,
		"la_b": -8.0, "hip_x": -3.0, "hip_y": 9.0, "th_f": -30.0, "sh_f": 50.0, "th_b": 24.0, "sh_b": 30.0})
	c["broken"] = {"length": 1.2, "loop": true, "keys": [[0.0, daze], [0.6, daze.merged({"torso": 34.0, "head": 26.0, "hip_y": 10.5}, true)], [1.2, daze]]}

	c["walk"] = {"loop": true, "procedural": true}
	c["hang"] = {"loop": true, "procedural": true}
	c["dash"] = {"loop": true, "procedural": true}
	var tuck := {"torso": 26.0, "head": 8.0, "hip_y": 2.0, "th_f": -100.0, "sh_f": 118.0, "th_b": -72.0, "sh_b": 122.0}
	var open := {"torso": 4.0, "head": -4.0, "hip_y": 0.0, "th_f": -40.0, "sh_f": 54.0, "th_b": 16.0, "sh_b": 30.0}
	c["double_jump"] = {"length": 0.34, "keys": [[0.0, open], [0.07, tuck, "out"], [0.24, tuck], [0.34, open, "out"]]}
	var pull := {"torso": 6.0, "head": -12.0, "th_f": -30.0, "sh_f": 60.0, "th_b": 10.0, "sh_b": 40.0}
	var knee := {"torso": 34.0, "head": -10.0, "th_f": -104.0, "sh_f": 108.0, "th_b": 20.0, "sh_b": 50.0}
	var rise := {"torso": 14.0, "head": -4.0, "th_f": -34.0, "sh_f": 46.0, "th_b": 24.0, "sh_b": 20.0}
	c["climb"] = {"length": 0.3, "keys": [[0.0, pull], [0.13, knee, "out"], [0.3, rise, "out"]]}
	c["sit_tree"] = {"loop": true, "procedural": true}
	_add_specials(c, ready)
	if not armed:
		# Unarmed (villager): flinch with arms up, then collapse to the ground.
		var cower := {"torso": -14.0, "head": -16.0, "hip_x": -5.0, "hip_y": 4.0, "two_hand": 0.0, "ua_b": -70.0, "la_b": -100.0,
			"th_f": -10.0, "sh_f": 20.0, "th_b": 24.0, "sh_b": 26.0}
		c["hurt"] = {"length": 0.4, "keys": [[0.0, {}], [0.06, cower, "snap"], [0.4, cower.merged({"torso": -6.0, "head": -8.0}, true)]]}
		var down := kneel.merged({"torso": 52.0, "head": 34.0, "two_hand": 0.0, "ua_b": -20.0, "la_b": -10.0}, true)
		c["dead"] = {"length": 0.9, "keys": [[0.0, {}], [0.08, cower, "snap"], [0.4, kneel.merged({"two_hand": 0.0}, true), "in"], [0.9, down, "out"]]}
	return c


## Two-bone reach. Elbows hang down; with the hands raised they point forward.
func _reach(shoulder: Vector2, target: Vector2) -> Array:
	var a := SHOULDER.distance_to(ELBOW)
	var b := ELBOW.distance_to(Vector2(ELBOW.x, 396.0))
	var to := target - shoulder
	var d := clampf(to.length(), absf(a - b) + 0.1, a + b - 0.1)
	var off := acos(clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0))
	var one := shoulder + Vector2.from_angle(to.angle() + off) * a
	var two := shoulder + Vector2.from_angle(to.angle() - off) * a
	var elbow := one if (one.x > two.x if to.y < -30.0 else one.y > two.y) else two
	return [_angle_of(elbow - shoulder), _angle_of(shoulder + to.normalized() * d - elbow)]


func _shape(t: Transform2D, pts: Array, col: Color, line := 4.0) -> void:
	var v := _xf(t, pts)
	draw_colored_polygon(v, col)
	v.append(v[0])
	draw_polyline(v, Color(0, 0, 0) if zones else Color(0.05, 0.03, 0.04), line, not zones)


## A closed hand around the handle: fingers curled over it, thumb on top.
func _fist(at: Vector2, along: Vector2, gloved: bool, tint: Color) -> void:
	var t := Transform2D(deg_to_rad(_angle_of(along)), at - FLOOR)
	var col := Color(0.15, 0.15, 0.19) if gloved else Color(0.95, 0.78, 0.66)
	var dark := col.darkened(0.3)
	if zones:
		col = Color(0, 1, 1) if gloved else Color(0, 0, 0)
	elif tint != Color.WHITE:
		col *= tint
		dark *= tint
	_shape(t, [Vector2(-13, -15), Vector2(3, -18), Vector2(14, -10), Vector2(15, 9), Vector2(7, 17), Vector2(-10, 15), Vector2(-16, 1)], col)
	if not zones:
		for y in [-7.0, 1.0, 9.0]:
			draw_polyline(_xf(t, [Vector2(-14, y), Vector2(-4, y - 1.0), Vector2(3, y + 1.0)]), dark, 2.5, true)
	_shape(t, [Vector2(2, -16), Vector2(13, -12), Vector2(12, 3), Vector2(6, 6), Vector2(3, -2)], col, 3.0)


const SPEAR_REACH := 440.0   # front hand to spear point
const SPEAR_BACK := 330.0    # front hand to the butt
const SPEAR_HANDS := 165.0   # front hand to rear hand along the shaft


## A yari: black lacquered shaft with brass bands, a steel collar, a long straight blade
## with a raised ridge, a red horsehair tassel and a capped butt.
func _draw_spear(grip: Vector2, sdir: Vector2) -> void:
	var side := sdir.rotated(PI / 2.0)
	var butt := grip - sdir * SPEAR_BACK - FLOOR
	var neck := grip + sdir * (SPEAR_REACH - 136.0) - FLOOR
	var ink := Color(0, 0, 0) if zones else Color(0.04, 0.03, 0.04)
	draw_line(butt, neck, ink, 18.0, not zones)
	draw_line(butt, neck, Color(0, 0, 0) if zones else Color(0.17, 0.1, 0.09), 10.0, not zones)
	var at := func(along: float, across: float) -> Vector2: return neck + sdir * along + side * across
	var blade := PackedVector2Array([at.call(16.0, -10.0), at.call(40.0, -15.0), at.call(118.0, -9.0), at.call(150.0, 0.0),
		at.call(118.0, 9.0), at.call(40.0, 15.0), at.call(16.0, 10.0)])
	draw_colored_polygon(blade, Color(0, 0, 0) if zones else Color(0.6, 0.65, 0.76))
	var outline := blade.duplicate()
	outline.append(blade[0])
	draw_polyline(outline, ink, 5.0, not zones)
	if zones:
		return
	draw_line(butt + sdir * 6.0, neck, Color(0.36, 0.2, 0.16, 0.7), 3.0, true)  # lacquer shine
	draw_colored_polygon(PackedVector2Array([at.call(18.0, 0.0), at.call(40.0, -13.0), at.call(118.0, -8.0), at.call(148.0, 0.0)]), Color(0.86, 0.9, 0.98))
	draw_line(at.call(20.0, 0.0), at.call(146.0, 0.0), Color(0.42, 0.46, 0.58), 2.0, true)  # the ridge
	var collar := PackedVector2Array([at.call(-26.0, -12.0), at.call(18.0, -12.0), at.call(18.0, 12.0), at.call(-26.0, 12.0)])
	draw_colored_polygon(collar, Color(0.5, 0.52, 0.6))
	collar.append(collar[0])
	draw_polyline(collar, ink, 4.0, true)
	draw_line(at.call(-20.0, -10.0), at.call(12.0, -10.0), Color(0.88, 0.9, 0.96), 3.0, true)
	for d in [-60.0, -200.0, -390.0]:  # brass bands
		draw_line(at.call(d, -10.0), at.call(d, 10.0), Color(0.74, 0.58, 0.3), 9.0, true)
	for i in 9:  # the tassel hangs from below the collar, swinging with the cloth
		var x := (i - 4) * 4.5
		var from: Vector2 = at.call(-30.0, x * 0.4)
		var tip := from + Vector2(x * 0.6 - _coat * 1.4, 54.0 + (i % 3) * 10.0)
		draw_line(from, tip, Color(0.5, 0.06, 0.08), 7.0, true)
		draw_line(from, tip, Color(0.82, 0.16, 0.14), 4.0, true)
	draw_circle(butt, 11.0, ink)
	draw_circle(butt, 8.0, Color(0.74, 0.58, 0.3))


const DAGGER_LEN := 150.0


## A short curved blade: dark steel, a violet edge that glows faintly, a wrapped grip.
func _draw_dagger(hand: Vector2, along: Vector2, tint: Color) -> void:
	var side := along.rotated(PI / 2.0)
	var at := func(a: float, s: float) -> Vector2: return hand - FLOOR + along * a + side * s
	var ink := Color(0, 0, 0) if zones else Color(0.03, 0.02, 0.05)
	var grip_line := PackedVector2Array([at.call(-34.0, 0.0), at.call(12.0, 0.0)])
	draw_polyline(grip_line, ink, 14.0, not zones)
	draw_polyline(grip_line, Color(0, 0, 0) if zones else Color(0.22, 0.16, 0.26) * tint, 8.0, not zones)
	var blade := PackedVector2Array([at.call(16.0, -9.0), at.call(70.0, -12.0), at.call(124.0, -20.0), at.call(DAGGER_LEN, -30.0),
		at.call(118.0, -6.0), at.call(70.0, 6.0), at.call(16.0, 8.0)])
	draw_colored_polygon(blade, Color(0, 0, 0) if zones else Color(0.32, 0.33, 0.42) * tint)
	var outline := blade.duplicate()
	outline.append(blade[0])
	draw_polyline(outline, ink, 4.0, not zones)
	if zones:
		return
	var edge := PackedVector2Array([at.call(18.0, 6.0), at.call(70.0, 5.0), at.call(118.0, -7.0), at.call(DAGGER_LEN - 4.0, -28.0)])
	draw_polyline(edge, Color(0.6, 0.4, 1.0, 0.35 * tint.r), 12.0, true)
	draw_polyline(edge, Color(0.8, 0.7, 1.0) * tint, 3.0, true)
	draw_line(at.call(14.0, -13.0), at.call(14.0, 13.0), ink, 9.0, true)  # guard
	draw_line(at.call(14.0, -11.0), at.call(14.0, 11.0), Color(0.6, 0.55, 0.72) * tint, 4.0, true)
	for k in 3:
		var a := -26.0 + k * 12.0
		draw_line(at.call(a, -5.0), at.call(a + 6.0, 5.0), Color(0.5, 0.42, 0.62) * tint, 2.5, true)
	draw_circle(at.call(-36.0, 0.0), 6.0, Color(0.6, 0.55, 0.72) * tint)


## A tall recurve held at its grip; `sdir` is where it shoots.
func _draw_bow(grip: Vector2, sdir: Vector2) -> void:
	# A yumi: tall, black lacquer, held a third of the way up, so the upper limb is long.
	var side := sdir.rotated(PI / 2.0)  # +side is down the bow
	var pull := p("draw")
	var at := func(across: float, along: float) -> Vector2: return grip - FLOOR + side * across + sdir * along
	var up_len := 270.0 - 14.0 * pull
	var down_len := 150.0 - 8.0 * pull
	var limb := PackedVector2Array()
	for i in 29:
		var u := i / 14.0 - 1.0  # -1 top tip, 0 grip, 1 bottom tip
		var reach := up_len if u < 0.0 else down_len
		var bend := -u * u * (40.0 + 26.0 * pull) + 30.0 * maxf(0.0, absf(u) - 0.82) * 6.0
		limb.append(at.call(u * reach, bend + 12.0))
	var ink := Color(0, 0, 0) if zones else Color(0.03, 0.02, 0.03)
	draw_polyline(limb, ink, 17.0, not zones)
	draw_polyline(limb, Color(0, 0, 0) if zones else Color(0.12, 0.07, 0.07), 9.0, not zones)
	if zones:
		return
	draw_polyline(limb, Color(0.36, 0.18, 0.14, 0.55), 3.0, true)  # lacquer sheen
	# Rattan bindings along the limbs, red at the tips.
	for f in [-0.86, -0.62, -0.38, 0.4, 0.7]:
		var i := int(round((f + 1.0) * 14.0))
		var a: Vector2 = limb[i]
		var d: Vector2 = (limb[i + 1] - limb[i - 1]).normalized()
		var n := d.rotated(PI / 2.0)
		var col := Color(0.72, 0.16, 0.14) if absf(f) > 0.8 else Color(0.78, 0.66, 0.42)
		draw_line(a + n * 7.0, a - n * 7.0, col, 4.0, true)
	var tips := [limb[0], limb[limb.size() - 1]]
	var nocked := p("nock") > 0.5
	var hand: Vector2 = at.call(0.0, -(30.0 + 105.0 * pull)) if nocked else at.call(0.0, -34.0)
	var glow := clampf(pull - 0.7, 0.0, 0.3) / 0.3
	if glow > 0.0:
		draw_polyline(PackedVector2Array([tips[0], hand, tips[1]]), Color(0.6, 1.0, 0.7, 0.3 * glow), 9.0, true)
	draw_polyline(PackedVector2Array([tips[0], hand, tips[1]]), Color(0.9, 0.92, 0.96), 3.0, true)
	draw_line(at.call(-26.0, 12.0), at.call(24.0, 12.0), ink, 18.0, true)  # leather grip
	draw_line(at.call(-24.0, 12.0), at.call(22.0, 12.0), Color(0.5, 0.3, 0.2), 11.0, true)
	for k in 4:
		var y := -18.0 + k * 12.0
		draw_line(at.call(y, 6.0), at.call(y + 6.0, 18.0), Color(0.3, 0.17, 0.12), 2.5, true)
	if nocked:
		var tip: Vector2 = hand + sdir * 210.0
		if glow > 0.0:
			draw_line(hand, tip + sdir * 30.0, Color(0.6, 1.0, 0.7, 0.35 * glow), 14.0, true)
		draw_line(hand, tip, ink, 10.0, true)
		draw_line(hand, tip, Color(0.62, 0.5, 0.32), 5.0, true)
		var head := PackedVector2Array([tip + sdir * 42.0, tip + sdir * 8.0 + side * 12.0, tip, tip + sdir * 8.0 - side * 12.0])
		draw_colored_polygon(head, ink)
		draw_colored_polygon(PackedVector2Array([tip + sdir * 36.0, tip + sdir * 10.0 + side * 8.0, tip + sdir * 4.0, tip + sdir * 10.0 - side * 8.0]), Color(0.9, 0.94, 1.0))
		for s in [-1.0, 1.0]:  # fletching: white feathers, black barred
			var f := PackedVector2Array([hand + sdir * 4.0, hand - sdir * 4.0 + side * 18.0 * s, hand + sdir * 44.0 + side * 13.0 * s, hand + sdir * 56.0])
			draw_colored_polygon(f, Color(0.92, 0.9, 0.86))
			draw_line(hand + sdir * 20.0 + side * 3.0 * s, hand + sdir * 14.0 + side * 15.0 * s, Color(0.1, 0.08, 0.08), 4.0, true)
			draw_line(hand + sdir * 36.0 + side * 3.0 * s, hand + sdir * 32.0 + side * 12.0 * s, Color(0.1, 0.08, 0.08), 4.0, true)

## A short sickle in the near hand, its chain slung to a weight.
func _draw_sickle(grip: Vector2, sdir: Vector2, other: Vector2) -> void:
	var e := 1.0 if p("edge") >= 0.0 else -1.0
	var side := sdir.rotated(PI / 2.0) * e
	var ink := Color(0, 0, 0) if zones else Color(0.04, 0.03, 0.06)
	var butt := grip - sdir * 46.0 - FLOOR
	var top := grip + sdir * 96.0 - FLOOR
	var gone := p("thrown") > 0.5
	draw_line(butt, top, ink, 20.0, not zones)
	draw_line(butt, top, Color(0, 0, 0) if zones else Color(0.2, 0.16, 0.24), 12.0, not zones)
	if not gone:
		var at := func(s: float, d: float) -> Vector2: return top + side * s + sdir * d
		var blade := PackedVector2Array([at.call(-10.0, -6.0), at.call(46.0, 14.0), at.call(104.0, 2.0), at.call(142.0, -52.0),
			at.call(94.0, -20.0), at.call(46.0, -14.0), at.call(8.0, -30.0)])
		draw_colored_polygon(blade, Color(0, 0, 0) if zones else Color(0.62, 0.66, 0.8))
		var outline := blade.duplicate()
		outline.append(blade[0])
		draw_polyline(outline, ink, 5.0, not zones)
		if not zones:
			draw_polyline(PackedVector2Array([at.call(12.0, -26.0), at.call(48.0, -10.0), at.call(94.0, -15.0), at.call(138.0, -47.0)]), Color(0.92, 0.88, 1.0), 4.0, true)
	if zones:
		return
	# Links from the haft to the free hand (or trailing out after the thrown head).
	var from := butt
	var to := (grip + sdir * 300.0 - FLOOR) if gone else (other - FLOOR)
	var sag := 6.0 if gone else 96.0
	var steps := 16
	for i in steps + 1:
		var u := float(i) / steps
		var link := from.lerp(to, u) + Vector2(0, sin(u * PI) * sag)
		draw_arc(link, 8.0, 0.0, TAU, 10, ink, 6.0, true)
		draw_arc(link, 8.0, 0.0, TAU, 10, Color(0.6, 0.62, 0.72), 2.5, true)
	if not gone:
		draw_circle(to, 17.0, ink)
		draw_circle(to, 12.0, Color(0.55, 0.45, 0.8))


## Curved single-edged blade with brass collar, dark back, bright edge and temper line.
func _draw_katana(grip: Vector2, sdir: Vector2) -> void:
	var guard := grip + sdir * GUARD
	var e := 1.0 if p("edge") >= 0.0 else -1.0
	var t := Transform2D(deg_to_rad(p("sword")), guard - FLOOR) * Transform2D(0.0, Vector2(e, 1.0), 0.0, Vector2.ZERO)
	var spine: Array = []
	var edge: Array = []
	var temper: Array = []
	for i in 15:
		var u := i / 14.0
		var bow := 36.0 * u * u
		spine.append(Vector2(bow + 6.0 - u * 1.5, 8.0 + u * BLADE_LEN))
		edge.append(Vector2(bow - 7.0 + u * 2.0, 8.0 + u * (BLADE_LEN - 24.0)))
		temper.append(Vector2(bow - 2.0 + sin(u * 40.0) * 1.3 + u, 8.0 + u * (BLADE_LEN - 26.0)))
	var outline: Array = spine.duplicate()
	for i in range(edge.size() - 1, -1, -1):
		outline.append(edge[i])
	_shape(t, outline, Color(0, 0, 0) if zones else Color(0.56, 0.61, 0.71), 4.0)
	if not zones:
		var face: Array = temper.duplicate()
		for i in range(edge.size() - 1, -1, -1):
			face.append(edge[i])
		draw_colored_polygon(_xf(t, face), Color(0.93, 0.95, 1.0))
		var wave: Array = []  # a soft misty hamon along the temper line
		for i in 29:
			var u := i / 28.0
			wave.append(Vector2(36.0 * u * u - 3.0 + sin(u * 70.0) * 2.2 + u, 14.0 + u * (BLADE_LEN - 34.0)))
		draw_polyline(_xf(t, wave), Color(1.0, 1.0, 1.0, 0.55), 3.0, true)
		draw_polyline(_xf(t, temper), Color(0.72, 0.77, 0.88), 2.0, true)
	_blade_piece("hilt", guard, p("sword") + 180.0, Vector2(1.1, 1.05))
	# Habaki: a brass collar where the blade leaves the guard.
	_shape(t, [Vector2(-8, 4), Vector2(8, 4), Vector2(7, 24), Vector2(-7, 24)], Color(0, 0, 0) if zones else Color(0.8, 0.62, 0.3), 3.0)
	# Tsuba: a round dark iron guard with a gold rim, seen edge-on as an oval.
	var disc: Array = []
	for i in 16:
		var a := TAU * i / 16.0
		disc.append(Vector2(cos(a) * 24.0, 1.0 + sin(a) * 6.0))
	_shape(t, disc, Color(0, 0, 0) if zones else Color(0.14, 0.12, 0.14), 3.0)
	if not zones:
		draw_polyline(_xf(t, disc.slice(8, 16) + [disc[0]]), Color(0.86, 0.68, 0.32), 2.5, true)


## Clip: [start, end, direction the blade must turn (+1 forward/down, -1 rising)].
const TRAILS := {&"swing": Vector3(0.09, 0.21, 1), &"swing_b": Vector3(0.08, 0.19, -1), &"deathblow": Vector3(0.46, 0.6, -1), &"strike": Vector3(0.0, 0.12, 1),
	&"f_cross": Vector3(0.12, 0.4, 0), &"f_pass": Vector3(0.14, 0.26, 0), 
	&"f_sever": Vector3(0.6, 0.73, 1), &"f_reverse": Vector3(0.34, 0.56, 0), &"f_plunge": Vector3(0.18, 0.4, 1), &"f_sweep": Vector3(0.18, 0.46, 0),
	&"f_drive": Vector3(0.28, 0.44, 1), &"f_turn": Vector3(0.2, 0.46, 0), &"f_thrust": Vector3(0.24, 0.36, 0), &"f_flick": Vector3(0.22, 0.38, 0), &"f_snip": Vector3(0.24, 0.39, 0),
	&"s_swing1": Vector3(0.08, 0.22, 1), &"s_swing2": Vector3(0.08, 0.23, -1), &"s_swing3": Vector3(0.18, 0.34, 1), &"s_spin": Vector3(0.04, 0.38, 0),
	&"s_finisher": Vector3(0.2, 0.4, 1),
	&"k_3": Vector3(0.17, 0.3, 1), &"k_up": Vector3(0.06, 0.2, -1), &"k_down": Vector3(0.05, 0.14, 1), &"k_dash": Vector3(0.0, 0.12, 0),
	&"k_counter": Vector3(0.08, 0.24, 0), &"k_air": Vector3(0.08, 0.22, 1), &"k_heavy": Vector3(0.04, 0.22, 1), &"f_air": Vector3(0.2, 0.36, 1), &"f_counter": Vector3(0.12, 0.46, 0),
	&"sp_2": Vector3(0.1, 0.26, 1), &"sp_up": Vector3(0.08, 0.16, 0), &"sp_finisher": Vector3(0.6, 0.78, 0), &"sp_air": Vector3(0.08, 0.28, 1),
	&"sp_counter": Vector3(0.08, 0.18, 1), &"sp_plunge": Vector3(0.2, 0.36, 1),
	&"bw_counter": Vector3(0.06, 0.12, 1), &"sp_ult": Vector3(0.08, 0.95, 1), &"k_ult": Vector3(0.46, 0.62, 1), &"dg_ult": Vector3(0.2, 1.0, 0),
	&"dg_1": Vector3(0.04, 0.14, 1), &"dg_3": Vector3(0.1, 0.2, 1), &"dg_up": Vector3(0.06, 0.16, -1), &"dg_down": Vector3(0.06, 0.13, 1),
	&"dg_air": Vector3(0.04, 0.3, 0), &"dg_rush": Vector3(0.0, 0.1, 0), &"dg_counter": Vector3(0.06, 0.28, 0), &"dg_heavy": Vector3(0.02, 0.5, 0),
	&"dg_finisher": Vector3(0.2, 0.6, 0), &"dg_finisher_air": Vector3(0.1, 0.5, 0),
	&"ch_1": Vector3(0.07, 0.2, 1), &"ch_2": Vector3(0.11, 0.22, -1), &"ch_down": Vector3(0.07, 0.16, 1), &"ch_finisher": Vector3(0.46, 0.62, 0)}
## Weapon keys for carrying the scythe in the air.
const SCYTHE_CARRY := {"grip_x": -3.0, "grip_y": -8.0, "sword": 45.0, "two_hand": 0.0, "edge": -1.0}
const SCYTHE_REACH := 320.0   # hand to blade end
const SCYTHE_BACK := 240.0    # hand to the spear end
const TRANSFORM_AT := 0.55    # seconds into "transform" when the blade changes shape
const GLOVE_OFF := 0.66       # seconds into "drain" when the glove leaves the hand
const SHEATHED_AT := 0.44
## Somersaults: clip -> start and end of the turn.
const SPINS := {&"double_jump": Vector2(0.0, 0.3), &"s_double_jump": Vector2(0.0, 0.3), &"s_spin": Vector2(0.05, 0.36),
	&"sp_double_jump": Vector2(0.0, 0.3), &"bw_double_jump": Vector2(0.0, 0.3), &"ch_double_jump": Vector2(0.0, 0.3), &"kd_double_jump": Vector2(0.0, 0.3),
	&"dg_double_jump": Vector2(0.0, 0.3), &"dg_air": Vector2(0.04, 0.3), &"dg_finisher_air": Vector2(0.1, 0.4)}


func _simulate(delta: float) -> void:
	super._simulate(delta)
	if animation == &"sit_tree":
		# Still air by the fire: cloth and hair just stir, in step with the loop.
		var w := _clock * TAU / SIT_LOOP
		_hair = sin(w * 2.0) * 2.0 + sin(w * 3.0 + 1.0) * 1.0
		_coat = sin(w + 0.6) * 1.5
		_cloak = 0.0
		return
	# Jacket: swings back when the hips drive forward or the chest whips, lifts when airborne.
	var hip_v := (p("hip_x") - _prev_hip_x) * U / maxf(delta, 0.001)
	var lean_v := (p("torso") - _prev_lean) / maxf(delta, 0.001)
	_prev_hip_x = p("hip_x")
	_prev_lean = p("torso")
	var fwd := body_velocity.x * _facing()
	var target := clampf(hip_v * 0.05 + lean_v * 0.03 + fwd * 0.07 + absf(body_velocity.y) * 0.05, -18.0, 55.0)
	target += sin(_clock * 2.6) * 1.2
	_coat_v += ((target - _coat) * 140.0 - _coat_v * 11.0) * delta
	_coat = clampf(_coat + _coat_v * delta, -25.0, 65.0)

	var angle := p("sword")
	var from := _prev_angle
	_prev_angle = angle
	var window: Vector3 = TRAILS.get(resolve_clip(animation), Vector3(-1, -1, 0))
	while not _trail.is_empty() and _trail[0][0] < _clock - 0.08:
		_trail.pop_front()
	var turned := absf(angle - from) if window.z == 0.0 else (angle - from) * window.z
	if _time < window.x or _time > window.y or turned < 3.0:
		return
	var grip := _grip(_waist())
	for k in 6:
		var u := (k + 1) / 6.0
		var dir := _dir(lerpf(from, angle, u))
		var guard := grip + dir * GUARD
		if _weapon() == "sp_":
			_trail.append([_clock - delta * (1.0 - u), grip + dir * (SPEAR_REACH - 160.0), grip + dir * (SPEAR_REACH + 10.0)])
		elif _weapon() == "ch_":
			_trail.append([_clock - delta * (1.0 - u), grip + dir * 60.0, grip + dir * 190.0])
		elif _weapon() == "dg_":
			_trail.append([_clock - delta * (1.0 - u), grip + dir * 40.0, grip + dir * (DAGGER_LEN + 20.0)])
		elif _is_scythe():
			_trail.append([_clock - delta * (1.0 - u), grip + dir * (SCYTHE_REACH - 90.0), grip + dir * (SCYTHE_REACH + 90.0)])
		else:
			_trail.append([_clock - delta * (1.0 - u), guard + dir * BLADE_LEN * 0.55, guard + dir * BLADE_LEN])


## Deathblow effects: speed lines on the lunge, a burst of light where the blade lands.
func _deathblow_fx() -> void:
	if zones or animation != &"deathblow":
		return
	var t := _time
	var grip := _grip(_waist())
	if t > 0.16 and t < 0.32:
		var k := 1.0 - absf(t - 0.22) / 0.1
		for i in 7:
			var y := -380.0 + i * 46.0 + sin(i * 7.3) * 12.0
			var x0 := WAIST.x - 230.0 - (i % 3) * 40.0
			draw_line(Vector2(x0, y), Vector2(x0 + 170.0 + (i % 2) * 60.0, y), Color(0.9, 0.95, 1.0, 0.7 * k), 7.0, true)
	if t > 0.22 and t < 0.44:
		var u := (t - 0.22) / 0.22
		var tip := grip + _dir(p("sword")) * (GUARD + BLADE_LEN * 0.8) - FLOOR
		var a := 1.0 - u
		for i in 10:
			var ang := i * TAU / 10.0 + 0.3
			var ray := (210.0 + 150.0 * (i % 2)) * (0.6 + u * 0.8)
			var d := Vector2.from_angle(ang)
			draw_colored_polygon(PackedVector2Array([tip + d.orthogonal() * 14.0 * a, tip + d * ray, tip - d.orthogonal() * 14.0 * a]),
				Color(1.0, 0.97, 0.9, 0.9 * a))
		draw_arc(tip, 90.0 + u * 260.0, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.75 * a), 18.0 * a + 2.0, true)
		draw_circle(tip, 70.0 * a, Color(1.0, 1.0, 1.0, a))


## A crescent along the path the blade has just taken, fading towards its tail.
func _trail_ribbon() -> void:
	if zones or _trail.size() < 3:
		return
	var n := _trail.size()
	for i in range(1, n):
		var a: Array = _trail[i - 1]
		var b: Array = _trail[i]
		var ua := float(i - 1) / (n - 1)
		var ub := float(i) / (n - 1)
		var quad := PackedVector2Array([(a[2] as Vector2) - FLOOR, (b[2] as Vector2) - FLOOR,
			(b[2] as Vector2).lerp(b[1], ub) - FLOOR, (a[2] as Vector2).lerp(a[1], ua) - FLOOR])
		var tint: Color = {"sp_": Color(1.0, 0.84, 0.55), "ch_": Color(0.72, 0.52, 1.0), "dg_": Color(0.7, 0.55, 1.0)}.get(_weapon(), Color(0.36, 0.52, 1.0) if _is_scythe() else Color(0.88, 0.94, 1.0))
		var ca := Color(tint, 0.75 * ua)
		var cb := Color(tint, 0.75 * ub)
		if not Geometry2D.triangulate_polygon(quad).is_empty():
			draw_polygon(quad, PackedColorArray([ca, cb, cb, ca]))
