class_name RoninRig
extends RigBase

## Ink style (after the Gurei references): grayscale fills, black outlines, red as the
## single accent colour.
##
## The player: a lean samurai, bare-faced, wild hair tied in a topknot, navy haori over
## grey hakama, red scarf, a katana in a two-handed grip and a second blade sheathed
## across his back. Drawn as shapes in code, animated by poses at full frame rate.
##
## Arms use two-bone IK: a pose places the grip (front hand) and the blade angle, and
## both arms reach the handle, so the hands always sit on the tsuka.
##
## Angles: limbs use Godot's convention around "hanging down" (_dir(0) = down,
## negative swings forward). Blade angles use the same _dir convention, unwrapped so
## swings never take the long way round: 180 = up, 230 = forward-up (chudan),
## 270 = forward, 300 = forward-down, 360 = down, 420 = back-down.

var S := 1.35  # draw scale (world px per rig unit)

var HAORI := Color(0.17, 0.17, 0.18)
var HAORI_SOFT := Color(0.25, 0.25, 0.26)
var HAKAMA := Color(0.52, 0.52, 0.52)
var HAKAMA_BACK := Color(0.37, 0.37, 0.38)
var BACK_LIMB := Color(0.24, 0.24, 0.25)
var RIM := Color(0.6, 0.6, 0.6)
var SKIN := Color(0.96, 0.94, 0.91)
var SKIN_SHADE := Color(0.76, 0.74, 0.71)
var HAIR := Color(0.06, 0.06, 0.06)
var HAIR_HI := Color(0.32, 0.32, 0.33)
var RED := Color(0.84, 0.15, 0.12)
var RED_DARK := Color(0.6, 0.1, 0.08)
var OBI := Color(0.84, 0.82, 0.78)
var STEEL := Color(0.97, 0.97, 0.97)
var STEEL_EDGE := Color(0.55, 0.55, 0.56)
var TSUBA := Color(0.62, 0.6, 0.57)
var SMEAR := Color(0.96, 0.97, 1.0)
var LACQUER := Color(0.1, 0.1, 0.1)
var LACQUER_HI := Color(0.84, 0.15, 0.12)
var WRAP := Color(0.12, 0.12, 0.12)

var OUTLINE := Color(0.03, 0.03, 0.03)
const LINE_W := 1.0  # ink outline width, rig units

const HIP_H := 30.0
const THIGH := 15.0
const SHIN := 14.0
const UPPER_ARM := 11.0
const FOREARM := 10.0
var BLADE := 34.0
const HANDLE := 9.0
const HAND_GAP := 4.5  # distance between the two hands on the handle

## Parts this character wears; variants (enemies, boss) switch them off or on.
var has_scarf := true
var has_back_sword := true
var has_hip_saya := true
var has_sode := true
var scarf_width := 1.0
var scarf_color := Color(0.84, 0.15, 0.12)

const SCARF_SEGS := 9
const SCARF_SEG_LEN := 5.5

var _swing_n: int = 0
var _cloak: float = 0.0
var _cloak_vel: float = 0.0
var _hair: float = 0.0
var _hair_vel: float = 0.0
var _head_lag: float = 0.0
var _head_vel: float = 0.0
var _last_torso: float = 6.0
var _scarf: PackedVector2Array = PackedVector2Array()
var _scarf_prev: PackedVector2Array = PackedVector2Array()
var _clock: float = 0.0

# Joint positions in body space, refreshed every frame.
var _j: Dictionary = {}


func base_pose() -> Dictionary:
	return {
		"hip_x": 0.0, "hip_y": 0.0, "torso": 6.0, "head": -3.0,
		"grip_x": 11.0, "grip_y": -12.0, "sword": 232.0, "two_hand": 1.0,
		"ua_b": 12.0, "la_b": -22.0,
		"th_b": 14.0, "sh_b": 10.0, "th_f": -16.0, "sh_f": 12.0,
		"smear": 0.0, "smear_grow": 0.0, "smear_a0": 0.0, "smear_a1": 0.0,
		"thrust": 0.0,
	}


func clips() -> Dictionary:
	# Swing A: overhead cut from jodan (raised over the shoulder) down through the target.
	var a_up := {"torso": -8.0, "head": -4.0, "grip_x": -1.0, "grip_y": -31.0, "sword": 150.0,
		"hip_y": 2.0, "th_f": -22.0, "sh_f": 14.0, "th_b": 22.0, "sh_b": 10.0}
	var a_hit := {"torso": 20.0, "head": 6.0, "grip_x": 17.0, "grip_y": -15.0, "sword": 300.0,
		"hip_y": 6.0, "hip_x": 6.0, "th_f": -42.0, "sh_f": 32.0, "th_b": 32.0, "sh_b": 8.0}
	var a_follow := {"torso": 18.0, "head": 5.0, "grip_x": 12.0, "grip_y": -5.0, "sword": 340.0,
		"hip_y": 5.0, "hip_x": 5.0, "th_f": -38.0, "sh_f": 28.0, "th_b": 30.0, "sh_b": 8.0}
	_smear(a_up, 0.0, 0.0, 240.0, 390.0)
	_smear(a_hit, 1.0, 1.0, 240.0, 390.0)
	_smear(a_follow, 0.3, 1.0, 240.0, 390.0)

	# Swing B: rising cut (kiriage) from low at the hip up across the body.
	var b_low := {"torso": 14.0, "head": 2.0, "grip_x": -4.0, "grip_y": -4.0, "sword": 420.0,
		"hip_y": 6.0, "th_f": -32.0, "sh_f": 36.0, "th_b": 26.0, "sh_b": 18.0}
	var b_hit := {"torso": -6.0, "head": -8.0, "grip_x": 11.0, "grip_y": -33.0, "sword": 205.0,
		"hip_y": 1.0, "hip_x": 6.0, "th_f": -36.0, "sh_f": 22.0, "th_b": 28.0, "sh_b": 8.0}
	var b_follow := {"torso": -4.0, "head": -6.0, "grip_x": 6.0, "grip_y": -36.0, "sword": 185.0,
		"hip_y": 2.0, "hip_x": 4.0, "th_f": -32.0, "sh_f": 20.0, "th_b": 26.0, "sh_b": 8.0}
	_smear(b_low, 0.0, 0.0, 510.0, 295.0)
	_smear(b_hit, 1.0, 1.0, 510.0, 295.0)
	_smear(b_follow, 0.3, 1.0, 510.0, 295.0)

	# Parry: blade raised at a steep angle across the line of attack, weight sunk.
	var guard := {"torso": -4.0, "head": -6.0, "grip_x": 12.0, "grip_y": -22.0, "sword": 205.0,
		"hip_y": 5.0, "th_f": -32.0, "sh_f": 42.0, "th_b": 26.0, "sh_b": 16.0}

	# Deathblow: draw the blade back level at the hip, then drive a lunging thrust.
	var db_wind := {"torso": 22.0, "head": 4.0, "grip_x": -7.0, "grip_y": -12.0, "sword": 268.0,
		"hip_y": 8.0, "th_f": -50.0, "sh_f": 60.0, "th_b": 45.0, "sh_b": 10.0}
	var db_thrust := {"torso": 28.0, "head": 6.0, "grip_x": 21.0, "grip_y": -16.0, "sword": 272.0,
		"hip_y": 9.0, "hip_x": 10.0, "th_f": -65.0, "sh_f": 55.0, "th_b": 58.0, "sh_b": -5.0, "thrust": 1.0}
	var db_hold := db_thrust.duplicate()
	db_hold["thrust"] = 0.0
	db_hold["torso"] = 24.0
	var db_flick := {"torso": 8.0, "grip_x": 10.0, "grip_y": -8.0, "sword": 335.0, "hip_y": 3.0, "hip_x": 4.0,
		"two_hand": 0.0, "ua_b": 30.0, "la_b": -10.0}

	var hurt := {"torso": -18.0, "head": -14.0, "grip_x": 2.0, "grip_y": -10.0, "sword": 330.0, "two_hand": 0.0,
		"ua_b": 40.0, "la_b": -20.0, "hip_x": -4.0, "hip_y": 3.0, "th_f": -10.0, "sh_f": 20.0, "th_b": 20.0, "sh_b": 20.0}

	# Defeated: drops to one knee, leaning on the blade planted in the ground.
	var kneel := {"torso": 28.0, "head": 14.0, "hip_y": 16.0, "th_f": -70.0, "sh_f": 120.0, "th_b": 0.0, "sh_b": 90.0,
		"grip_x": 13.0, "grip_y": -8.0, "sword": 358.0}
	var slump := kneel.duplicate()
	slump["torso"] = 38.0
	slump["head"] = 24.0
	slump["two_hand"] = 0.0
	slump["ua_b"] = 10.0
	slump["la_b"] = -5.0

	return {
		"idle": {"loop": true, "procedural": true},
		"run": {"loop": true, "procedural": true},
		"jump": {"loop": true, "keys": [[0.0, {"th_f": -50.0, "sh_f": 70.0, "th_b": -10.0, "sh_b": 80.0,
			"grip_x": 9.0, "grip_y": -20.0, "sword": 245.0, "torso": 10.0}]]},
		"fall": {"loop": true, "keys": [[0.0, {"th_f": -20.0, "sh_f": 20.0, "th_b": 15.0, "sh_b": 30.0,
			"grip_x": 11.0, "grip_y": -16.0, "sword": 258.0, "torso": 4.0, "head": -6.0}]]},
		"swing": {"length": 0.38, "keys": [[0.0, {}], [0.08, a_up, "out"], [0.15, a_hit, "snap"],
			[0.26, a_follow], [0.38, {}]]},
		"swing_b": {"length": 0.38, "keys": [[0.0, {}], [0.08, b_low, "out"], [0.15, b_hit, "snap"],
			[0.26, b_follow], [0.38, {}]]},
		"parry": {"length": 0.28, "keys": [[0.0, {}], [0.05, guard, "snap"], [0.2, guard], [0.28, {}]]},
		"hurt": {"length": 0.3, "keys": [[0.0, {}], [0.06, hurt, "snap"], [0.3, hurt]]},
		"deathblow": {"length": 0.75, "keys": [[0.0, {}], [0.14, db_wind, "out"], [0.3, db_thrust, "snap"],
			[0.55, db_hold], [0.75, db_flick]]},
		"dead": {"length": 0.9, "keys": [[0.0, {}], [0.25, kneel, "out"], [0.9, slump]]},
	}


static func _smear(d: Dictionary, alpha: float, grow: float, a0: float, a1: float) -> void:
	d["smear"] = alpha
	d["smear_grow"] = grow
	d["smear_a0"] = a0
	d["smear_a1"] = a1


func resolve_clip(clip: StringName) -> StringName:
	if clip == &"swing" and _swing_n % 2 == 0:
		return &"swing_b"
	return clip


func play(clip: StringName = &"", restart: bool = false) -> void:
	var starting := clip != animation or restart or not _playing
	if clip == &"swing" and starting:
		_swing_n += 1
	super.play(clip, restart)


func procedural_pose(clip: StringName, t: float) -> Dictionary:
	if clip == &"run":
		# One hand on the sword, blade trailing low behind; the free arm pumps.
		var ph := t * 13.0
		var s := sin(ph)
		var c := cos(ph)
		return {
			"th_f": -s * 40.0 - 6.0, "th_b": s * 40.0 - 6.0,
			"sh_f": 15.0 + 55.0 * maxf(0.0, c), "sh_b": 15.0 + 55.0 * maxf(0.0, -c),
			"hip_y": 1.5 * absf(s) - 1.5,
			"torso": 18.0 + sin(ph * 2.0) * 1.5, "head": -12.0,
			"grip_x": -5.0 + s * 3.0, "grip_y": -6.0, "sword": 432.0 + s * 5.0, "two_hand": 0.0,
			"ua_b": -s * 50.0 - 5.0, "la_b": -45.0 - maxf(0.0, s) * 35.0,
		}
	# Idle: chudan-no-kamae, blade toward the opponent's throat, slow breath.
	var b := sin(t * 2.2)
	return {
		"hip_y": b * 0.7, "torso": 6.0 + b * 1.0, "head": -3.0 - b * 0.8,
		"grip_x": 11.0 + b * 0.3, "grip_y": -12.0 + b * 0.6, "sword": 232.0 + b * 1.2,
	}


## Joint stiffness: hips and legs lead, the sword arm is quick, the head trails.
func spring_omega(key: String) -> float:
	if key.begins_with("smear") or key == "thrust":
		return 0.0
	match key:
		"hip_x", "hip_y":
			return 42.0
		"torso":
			return 32.0
		"head":
			return 22.0
		"grip_x", "grip_y", "sword":
			return 48.0
		"ua_b", "la_b", "two_hand":
			return 28.0
	if key.begins_with("th_") or key.begins_with("sh_"):
		return 46.0
	return 36.0


# --- Skeleton -------------------------------------------------------------------

func _facing() -> float:
	return -1.0 if flip_h else 1.0


func _body_xform() -> Transform2D:
	return Transform2D(0.0, Vector2(_facing() * S, S), 0.0, Vector2.ZERO)


static func _dir(deg: float) -> Vector2:
	return Vector2(0, 1).rotated(deg_to_rad(deg))


static func _up(deg: float) -> Vector2:
	return Vector2(0, -1).rotated(deg_to_rad(deg))


static func _angle_of(v: Vector2) -> float:
	# Inverse of _dir: the angle whose _dir points along v.
	return rad_to_deg(atan2(-v.x, v.y))


## Two-bone IK: returns [upper_abs_deg, lower_abs_deg, elbow, hand]. Elbow bends down.
static func _ik(shoulder: Vector2, target: Vector2, a: float, b: float) -> Array:
	var to := target - shoulder
	var d := clampf(to.length(), absf(a - b) + 0.01, a + b - 0.01)
	var base := to.angle()
	var cos_off := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var off := acos(cos_off)
	var e1 := shoulder + Vector2.from_angle(base + off) * a
	var e2 := shoulder + Vector2.from_angle(base - off) * a
	var elbow := e1 if e1.y > e2.y else e2
	var hand := shoulder + to.normalized() * d
	return [_angle_of(elbow - shoulder), _angle_of(hand - elbow), elbow, hand]


func _solve() -> void:
	var hips := Vector2(p("hip_x"), -HIP_H + p("hip_y"))
	var t := p("torso")
	# Curved spine: the lower back takes about half the lean, so the torso arcs.
	var mid := hips + _up(t * 0.5) * 10.0
	var chest := mid + _up(t) * 7.0
	var neck := chest + _up(t) * 4.5
	_j["hips"] = hips
	_j["mid"] = mid
	_j["chest"] = chest
	_j["torso"] = t
	_j["neck"] = neck
	_j["head_a"] = t + p("head") + _head_lag
	_j["head"] = neck + _up(_j["head_a"]) * 7.0

	var sword_a := p("sword")
	var sdir := _dir(sword_a)
	var grip := hips + Vector2(p("grip_x"), p("grip_y"))
	_j["sword_a"] = sword_a
	_j["grip"] = grip

	var sh_f := chest + Vector2(2.5, -1.0).rotated(deg_to_rad(t))
	var sh_b := chest + Vector2(-2.5, -1.0).rotated(deg_to_rad(t))
	_store_arm("f", sh_f, _ik(sh_f, grip, UPPER_ARM, FOREARM))
	var fk_a1 := t + p("ua_b")
	var fk_elbow := sh_b + _dir(fk_a1) * UPPER_ARM
	var fk_hand := fk_elbow + _dir(fk_a1 + p("la_b")) * FOREARM
	var target := fk_hand.lerp(grip - sdir * HAND_GAP, clampf(p("two_hand"), 0.0, 1.0))
	_store_arm("b", sh_b, _ik(sh_b, target, UPPER_ARM, FOREARM))

	for side in ["f", "b"]:
		var hip_j: Vector2 = hips + Vector2(2 if side == "f" else -2, 0)
		var l1: float = p("th_" + side)
		var knee: Vector2 = hip_j + _dir(l1) * THIGH
		var l2: float = l1 + p("sh_" + side)
		_j["hip_" + side] = hip_j
		_j["knee_" + side] = knee
		_j["shin_" + side] = l2
		_j["ankle_" + side] = knee + _dir(l2) * SHIN


func _store_arm(side: String, shoulder: Vector2, ik: Array) -> void:
	_j["sh_" + side] = shoulder
	_j["ua_" + side] = ik[0]
	_j["la_" + side] = ik[1]
	_j["elbow_" + side] = ik[2]
	_j["hand_" + side] = ik[3]


# --- Secondary motion ------------------------------------------------------------

## World scale of the rig, so the global-space scarf matches when the rig is scaled.
func _gscale() -> float:
	return absf(get_global_transform().get_scale().y)


func _simulate(delta: float) -> void:
	# A long frame (loading hitch) would blow up the explicit springs below.
	delta = minf(delta, 1.0 / 30.0)
	_clock += delta
	# Overlapping action: the head lags torso swings, then settles.
	var torso_now := p("torso")
	var kick := (torso_now - _last_torso)
	_last_torso = torso_now
	_head_vel += (-kick * 18.0 - _head_lag * 260.0 - _head_vel * 16.0) * delta
	_head_lag = clampf(_head_lag + _head_vel * delta, -14.0, 14.0)
	_solve()
	var fwd := body_velocity.x * _facing()
	# Cloth: damped spring that trails behind motion and lifts in the air.
	var target := clampf(fwd * 0.08, -12.0, 38.0) + clampf(-body_velocity.y * 0.04, -10.0, 18.0)
	target += sin(_clock * 3.0) * 1.5
	_cloak_vel += ((target - _cloak) * 120.0 - _cloak_vel * 12.0) * delta
	_cloak = clampf(_cloak + _cloak_vel * delta, -30.0, 50.0)
	# Topknot: lighter spring, so it whips with head turns and steps.
	var hair_target := clampf(fwd * 0.1, -10.0, 30.0) + clampf(body_velocity.y * 0.03, -15.0, 15.0) + sin(_clock * 4.0) * 2.0
	hair_target += _head_lag * 1.5
	_hair_vel += ((hair_target - _hair) * 200.0 - _hair_vel * 10.0) * delta
	_hair = clampf(_hair + _hair_vel * delta, -45.0, 45.0)

	# Scarf: verlet chain in global space, anchored at the neck.
	var gs := _gscale()
	var anchor := to_global(_body_xform() * (_j["neck"] + Vector2(-2, 1)))
	# Rebuild the chain on first use, or if the body jumped (spawn, teleport).
	if _scarf.size() == SCARF_SEGS and _scarf[0].distance_to(anchor) > 120.0 * gs:
		_scarf.resize(0)
	if _scarf.size() != SCARF_SEGS:
		_scarf.resize(SCARF_SEGS)
		_scarf_prev.resize(SCARF_SEGS)
		for i in SCARF_SEGS:
			_scarf[i] = anchor + Vector2(-_facing() * i * SCARF_SEG_LEN * S * gs, 0)
			_scarf_prev[i] = _scarf[i]
	var dt := minf(delta, 1.0 / 30.0)
	var wind := Vector2(-_facing() * 55.0, -6.0)
	for i in range(1, SCARF_SEGS):
		var cur := _scarf[i]
		var vel := (cur - _scarf_prev[i]) * 0.94
		_scarf_prev[i] = cur
		var flutter := Vector2(0, sin(_clock * 9.0 + i * 0.9) * 40.0 * (float(i) / SCARF_SEGS))
		_scarf[i] = cur + vel + (Vector2(0, 260.0) + wind + flutter) * gs * dt * dt
	_scarf[0] = anchor
	_scarf_prev[0] = anchor
	var seg := SCARF_SEG_LEN * S * gs
	for _iter in 4:
		for i in range(1, SCARF_SEGS):
			var d := _scarf[i] - _scarf[i - 1]
			var l := d.length()
			if l > 0.0001:
				_scarf[i] = _scarf[i - 1] + d / l * seg


# --- Drawing ---------------------------------------------------------------------
#
# The body is built from smooth curves, not rigid boxes: limbs and the spine are
# tapered tubes along Catmull-Rom curves (so elbows, knees and the back bend in arcs),
# clothes are rounded closed curves, and each group gets one ink outline around its
# whole silhouette. The outline is drawn twice, the second time nudged down, so the
# line is heavier on the shadow side like a brush stroke.

var _B := Transform2D.IDENTITY
var _ink := false
var _ink_e := 0.0


func _draw() -> void:
	if _j.is_empty():
		_solve()
	var B := _body_xform()
	var groups := [
		func ():
			if has_scarf:
				_draw_scarf()
			if has_back_sword:
				_draw_back_sword()
			_draw_arm("b", BACK_LIMB, HAORI_SOFT.darkened(0.25))
			_draw_leg("b", HAKAMA_BACK),
		func ():
			_draw_leg("f", HAKAMA)
			_draw_torso()
			_draw_skirt()
			if has_hip_saya:
				_draw_hip_saya(),
		func (): _draw_head(),
		func ():
			_draw_sword()
			_draw_arm("f", HAORI, HAORI_SOFT),
	]
	for g in groups:
		# Ink pass, nudged down a touch so the line is heavier on the shadow side.
		_ink = true
		_B = B * Transform2D(0.0, Vector2(0.1, 0.3))
		_ink_e = LINE_W * 1.0
		g.call()
		_ink = false
		_ink_e = 0.0
		_B = B
		g.call()
	_draw_smear(B)
	_draw_fx(B)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## Override for extra effects drawn on top (telegraph glints etc).
func _draw_fx(_B: Transform2D) -> void:
	pass


func _body() -> void:
	draw_set_transform_matrix(_B)


func _at(pos: Vector2, deg: float) -> void:
	draw_set_transform_matrix(_B * Transform2D(deg_to_rad(deg), pos))


static func _cr(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


static func _spline(ctrl: PackedVector2Array, per: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := ctrl.size()
	for i in n - 1:
		var p0 := ctrl[maxi(i - 1, 0)]
		var p3 := ctrl[mini(i + 2, n - 1)]
		for k in per:
			out.append(_cr(p0, ctrl[i], ctrl[i + 1], p3, float(k) / per))
	out.append(ctrl[n - 1])
	return out


static func _closed_spline(ctrl: PackedVector2Array, per: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := ctrl.size()
	for i in n:
		for k in per:
			out.append(_cr(ctrl[(i - 1 + n) % n], ctrl[i], ctrl[(i + 1) % n], ctrl[(i + 2) % n], float(k) / per))
	return out


## Tapered tube along a smooth curve. radii has one entry per control point.
## Drawn as one thick curved stroke per span plus round joints: few draw commands.
func _tube(ctrl: PackedVector2Array, radii: Array, col: Color) -> void:
	var per := 4
	var pts := _spline(ctrl, per)
	var c := OUTLINE if _ink else col
	var segs := ctrl.size() - 1
	for i in segs:
		var span := pts.slice(i * per, i * per + per + 1)
		var w := (float(radii[i]) + float(radii[i + 1])) + _ink_e * 2.0
		draw_polyline(span, c, w)
	for i in ctrl.size():
		draw_circle(ctrl[i], float(radii[i]) + _ink_e, c)


## Rounded closed shape through the control points.
func _blob(ctrl: PackedVector2Array, col: Color, per: int = 4) -> void:
	_poly(_closed_spline(ctrl, per), col)


func _poly(pts: PackedVector2Array, col: Color) -> void:
	if Geometry2D.triangulate_polygon(pts).is_empty():
		return  # degenerate this frame: skip rather than error
	if _ink:
		draw_colored_polygon(pts, OUTLINE)
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, OUTLINE, _ink_e * 2.0, true)
	else:
		draw_colored_polygon(pts, col)


## Detail line, drawn only in the fill pass (inside the silhouette).
func _line(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	if not _ink:
		draw_line(a, b, col, w, true)


func _disc(c: Vector2, r: float, col: Color) -> void:
	_poly(_ellipse(c, r, r, 14), col)


static func _ellipse(c: Vector2, rx: float, ry: float, n: int = 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * float(i) / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func _xf(xf: Transform2D, local: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in local:
		out.append(xf * v)
	return out


func _draw_leg(side: String, col: Color) -> void:
	_body()
	var hip_j: Vector2 = _j["hip_" + side]
	var knee: Vector2 = _j["knee_" + side]
	var ankle: Vector2 = _j["ankle_" + side]
	# Foot first, so the hakama hem falls over it.
	var fx := Transform2D(deg_to_rad(float(_j["shin_" + side]) * 0.25), ankle)
	_blob(_xf(fx, [Vector2(-2.2, -0.6), Vector2(4.2, -0.4), Vector2(6.2, 1.0), Vector2(5.6, 2.4), Vector2(-2.4, 2.4)]),
		Color(0.9, 0.89, 0.86) if side == "f" else Color(0.6, 0.6, 0.58), 3)
	_line(fx * Vector2(-2.6, 2.5), fx * Vector2(6.0, 2.5), Color(0.12, 0.1, 0.09), 1.1)
	# Hakama leg: one tube through hip, knee and ankle that flares at the hem.
	_tube(PackedVector2Array([hip_j, knee, ankle + Vector2(0, -1.2)]), [4.8, 4.4, 5.6], col)
	var d := (ankle - knee).normalized()
	_line(knee + d * 2.0 + d.orthogonal() * -0.8, ankle - d * 2.5 + d.orthogonal() * -1.6, col.lightened(0.14), 0.6)


func _draw_arm(side: String, col: Color, sleeve_col: Color) -> void:
	_body()
	var sh: Vector2 = _j["sh_" + side]
	var el: Vector2 = _j["elbow_" + side]
	var hand: Vector2 = _j["hand_" + side]
	_tube(PackedVector2Array([sh, el, hand]), [3.0, 2.5, 2.0], col)
	# Wide haori sleeve hanging from the upper arm under gravity, trailing with motion.
	var g := _dir(_cloak * 0.35)
	_blob(PackedVector2Array([
		sh + Vector2(0.5, -2.8), el + Vector2(0.6, -1.4), el + g * 7.0 + Vector2(1.0, 0),
		el + g * 8.5 + Vector2(-2.5, 0), sh.lerp(el, 0.35) + g * 6.0, sh + Vector2(-3.2, 0.8),
	]), sleeve_col, 4)
	# Forearm comes out of the sleeve opening.
	_tube(PackedVector2Array([el, hand]), [2.5, 2.0], col)
	if side == "f" and has_sode:
		# Sode: lacquered shoulder plate, laced in red.
		var d := (el - sh).normalized()
		var n := d.orthogonal()
		_blob(PackedVector2Array([sh - d * 2.2 + n * 3.8, sh - d * 2.2 - n * 4.0, sh + d * 6.5 - n * 4.6, sh + d * 7.0 + n * 4.2]), LACQUER, 3)
		for k in 2:
			var c := sh + d * (0.8 + k * 2.8)
			_line(c + n * 3.6, c - n * 3.8, RED, 0.7)
	_disc(hand, 2.5, SKIN if side == "f" else SKIN_SHADE)


func _draw_torso() -> void:
	_body()
	var hips: Vector2 = _j["hips"]
	var mid: Vector2 = _j["mid"]
	var chest: Vector2 = _j["chest"]
	var neck: Vector2 = _j["neck"]
	_tube(PackedVector2Array([hips + Vector2(0, 1.5), mid, chest, neck]), [6.8, 6.0, 7.4, 3.4], HAORI)
	var cx := Transform2D(deg_to_rad(_j["torso"]), chest)
	# Pale inner collar in the V of the kimono, and the crest on the back.
	_poly(_xf(cx, [Vector2(0.2, -5.6), Vector2(4.6, -5.0), Vector2(2.4, 2.6)]), Color(0.78, 0.76, 0.72))
	_poly(_xf(cx, [Vector2(1.8, -5.6), Vector2(4.6, -5.0), Vector2(2.8, -1.4)]), SKIN_SHADE)
	if not _ink:
		draw_arc(cx * Vector2(-3.6, -0.5), 1.8, 0.0, TAU, 14, Color(0.72, 0.7, 0.66, 0.85), 0.6, true)


func _draw_skirt() -> void:
	_body()
	var hips: Vector2 = _j["hips"]
	var tilt := deg_to_rad(float(_j["torso"]) * 0.4)
	var kf: Vector2 = _j["knee_f"]
	var kb: Vector2 = _j["knee_b"]
	# Haori tails: the hem follows the knees, so the cloth covers the hips as legs move.
	var trail := Transform2D(deg_to_rad(_cloak * 0.6), hips)
	var hem_f := trail * (hips.lerp(kf, 0.6) - hips + Vector2(3.2, 0))
	var hem_b := trail * (hips.lerp(kb, 0.6) - hips + Vector2(-3.6, 0))
	var hem_mid := (hem_f + hem_b) * 0.5 + Vector2(0, 2.0)
	_blob(PackedVector2Array([
		hips + Vector2(-6.6, -3.0).rotated(tilt), hips + Vector2(6.4, -3.0).rotated(tilt),
		hem_f, hem_mid, hem_b,
	]), HAORI, 5)
	# Obi across the waist, over the seam between jacket and tails.
	if not _ink:
		var a: Vector2 = hips.lerp(_j["mid"], 0.12)
		var b: Vector2 = hips.lerp(_j["mid"], 0.45)
		draw_line(a, b, OBI, 12.6)
		draw_line(a.lerp(b, 0.5) + Vector2(-6.0, 0).rotated(tilt), a.lerp(b, 0.5) + Vector2(-9.5, 3.5).rotated(tilt), OBI.darkened(0.2), 2.2, true)


## Second blade, sheathed across the back: hilt over the back shoulder.
func _draw_back_sword() -> void:
	_at(_j["hips"], float(_j["torso"]) * 0.75 + _cloak * 0.08)
	var low := Vector2(-3, 7)
	var high := Vector2(-12, -26)
	var d := (high - low).normalized()
	var n := d.orthogonal()
	_blob(PackedVector2Array([low + n * 1.7, high + n * 1.7, high - n * 1.7, low - n * 1.7]), LACQUER, 2)
	_line(low + n * 1.1, high + n * 1.1, LACQUER_HI, 0.6)
	_disc(low, 1.9, TSUBA)
	_blob(PackedVector2Array([high + n * 3.4, high + n * 3.4 + d * 1.2, high - n * 3.4 + d * 1.2, high - n * 3.4]), TSUBA, 2)
	var top := high + d * 11.0
	_blob(PackedVector2Array([high + n * 1.4 + d * 1.2, top + n * 1.3, top - n * 1.3, high - n * 1.4 + d * 1.2]), WRAP, 2)
	for k in 3:
		var c := high + d * (2.8 + k * 2.8)
		_line(c + n * 1.4, c - n * 1.4 + d * 1.0, RED_DARK, 0.8)
	_disc(top, 1.3, TSUBA.darkened(0.2))


## Empty scabbard of the fighting sword, thrust through the obi.
func _draw_hip_saya() -> void:
	_at(_j["hips"], float(_j["torso"]) * 0.5 + _cloak * 0.15)
	var front := Vector2(4, -5)
	var back := Vector2(-17, 4)
	var d := (back - front).normalized()
	var n := d.orthogonal()
	_blob(PackedVector2Array([front + n * 1.5, back + n * 1.3, back - n * 1.3, front - n * 1.5]), LACQUER, 2)
	_line(front + n * 0.9, back + n * 0.8, LACQUER_HI, 0.6)
	_disc(back, 1.5, TSUBA)
	_disc(front, 1.7, LACQUER_HI)


func _draw_head() -> void:
	var head: Vector2 = _j["head"]
	var ha: float = _j["head_a"]
	_at(head, ha)
	# Topknot: brushy strands from the crown, whipping with the hair spring.
	var base := Vector2(-3.2, -8.2)
	var sway := -25.0 + _hair
	for s in [[-10.0, 9.0, 1.7], [12.0, 7.0, 1.5], [-32.0, 7.5, 1.3]]:
		var a1: float = sway + float(s[0])
		var mid := base + _up(a1 - 25.0) * float(s[1]) * 0.5
		var tip := mid + _up(a1 - 55.0 - _hair * 0.3) * float(s[1]) * 0.6
		_tube(PackedVector2Array([base, mid, tip]), [float(s[2]), float(s[2]) * 0.7, 0.15], HAIR)
	_disc(base + Vector2(0, 0.6), 1.9, RED_DARK)

	# Face: rounded skull and jaw in profile, small nose.
	_blob(PackedVector2Array([
		Vector2(-6, -5), Vector2(-1, -8.4), Vector2(4.5, -7.4), Vector2(7.0, -3.6), Vector2(7.4, -0.8),
		Vector2(8.4, 2.0), Vector2(7.2, 3.0), Vector2(7.2, 5.0), Vector2(5.2, 7.4), Vector2(1.2, 7.8),
		Vector2(-2.8, 5.4), Vector2(-6.4, 1.8),
	]), SKIN, 3)
	_blob(PackedVector2Array([Vector2(-2.2, 5.4), Vector2(1.4, 7.6), Vector2(5.2, 7.2), Vector2(3.4, 6.0), Vector2(0.2, 5.0)]), SKIN_SHADE, 3)
	_blob(_ellipse(Vector2(-1.8, 0.8), 1.5, 2.1, 8), SKIN_SHADE, 2)
	# Hair: swept back from the brow, ragged at the nape, a loose strand at the temple.
	_blob(PackedVector2Array([
		Vector2(-6.8, 4.6), Vector2(-8.6, -0.8), Vector2(-6.6, -6.6), Vector2(-2.0, -9.8), Vector2(3.6, -9.4),
		Vector2(6.8, -6.8), Vector2(5.2, -6.6), Vector2(2.6, -6.8), Vector2(0.4, -5.0), Vector2(-0.8, -1.6),
		Vector2(-3.4, -1.8), Vector2(-4.4, 2.2),
	]), HAIR, 3)
	for strand in [[Vector2(-6.4, 3.2), Vector2(-9.2, 5.8), Vector2(-11.0, 6.4)], [Vector2(-6.0, 4.6), Vector2(-7.6, 7.4), Vector2(-9.0, 9.0)]]:
		_tube(PackedVector2Array(strand), [1.4, 0.9, 0.15], HAIR)
	# Gurei-style face: a thin angled brow and one narrow, stern eye stroke.
	if not _ink:
		draw_line(Vector2(4.4, -3.6), Vector2(6.9, -2.9), HAIR, 0.7, true)
		draw_polyline(PackedVector2Array([Vector2(4.7, -0.9), Vector2(5.8, -1.35), Vector2(6.8, -0.95)]), Color(0.07, 0.06, 0.06), 0.75, true)
		draw_line(Vector2(5.6, 4.6), Vector2(6.9, 4.4), SKIN_SHADE.darkened(0.35), 0.6, true)
		draw_polyline(PackedVector2Array([Vector2(-1.5, 5.6), Vector2(1.8, 7.2), Vector2(5.2, 6.8)]), Color(0.3, 0.27, 0.27, 0.5), 1.0, true)


func _draw_sword() -> void:
	var grip: Vector2 = _j["grip"]
	var sdir := _dir(_j["sword_a"])
	_at(grip + sdir * 2.0, _j["sword_a"])
	_poly(PackedVector2Array([Vector2(-1.4, -HANDLE), Vector2(1.4, -HANDLE), Vector2(1.5, 0), Vector2(-1.5, 0)]), WRAP)
	for k in 4:
		var y := -HANDLE + 1.2 + k * 2.0
		_line(Vector2(-1.4, y), Vector2(1.4, y + 1.0), RED_DARK, 0.7)
	_disc(Vector2(0, -HANDLE), 1.4, TSUBA.darkened(0.25))
	_poly(_ellipse(Vector2(0, 0.6), 3.8, 1.2, 12), TSUBA)
	_poly(PackedVector2Array([
		Vector2(-1.0, 1.2), Vector2(1.3, 1.2), Vector2(2.0, 14), Vector2(2.0, 26), Vector2(1.0, BLADE - 1.0),
		Vector2(-0.2, BLADE), Vector2(0.4, 26), Vector2(0.2, 14),
	]), STEEL)
	if not _ink:
		draw_polyline(PackedVector2Array([Vector2(1.3, 1.2), Vector2(2.0, 14), Vector2(2.0, 26), Vector2(1.0, BLADE - 1.0)]), STEEL_EDGE, 0.6, true)


func _draw_smear(B: Transform2D) -> void:
	var a := p("smear")
	if a > 0.02:
		# Arc around the front shoulder; smear angles are blade angles + 90 (screen angle).
		var c: Vector2 = _j["sh_f"]
		var a0 := p("smear_a0")
		var a1 := lerpf(a0, p("smear_a1"), clampf(p("smear_grow"), 0.0, 1.0))
		var outer := 46.0
		var n := 22
		var pts := PackedVector2Array()
		for i in n + 1:
			var u := float(i) / n
			pts.append(c + Vector2.from_angle(deg_to_rad(lerpf(a0, a1, u))) * outer)
		for i in range(n, -1, -1):
			var u := float(i) / n
			var thick := 2.0 + 13.0 * pow(u, 1.6) * (1.0 - u * 0.25)
			pts.append(c + Vector2.from_angle(deg_to_rad(lerpf(a0, a1, u))) * (outer - thick))
		draw_set_transform_matrix(B)
		if not Geometry2D.triangulate_polygon(pts).is_empty():
			draw_colored_polygon(pts, Color(SMEAR, 0.85 * a))
	var th := p("thrust")
	if th > 0.02:
		var tip: Vector2 = _j["grip"] + _dir(_j["sword_a"]) * 6.0
		draw_set_transform_matrix(B)
		draw_colored_polygon(PackedVector2Array([
			tip + Vector2(-4, -0.6), tip + Vector2(52, -3.0), tip + Vector2(72, 0), tip + Vector2(52, 3.0), tip + Vector2(-4, 0.6)
		]), Color(SMEAR, 0.8 * th))


func _draw_scarf() -> void:
	if _scarf.size() < 2:
		return
	draw_set_transform_matrix(get_global_transform().affine_inverse())
	var gs := _gscale()
	var saved := _ink_e
	_ink_e = saved * S * gs
	var radii := []
	for i in _scarf.size():
		radii.append(lerpf(2.1, 0.5, float(i) / (_scarf.size() - 1)) * S * gs * scarf_width)
	# Tube through the chain points; strokes and discs never fail on a twisted chain.
	var c := OUTLINE if _ink else scarf_color
	for i in _scarf.size():
		var r: float = radii[i] + _ink_e
		draw_circle(_scarf[i], r, c)
		if i > 0:
			draw_line(_scarf[i - 1], _scarf[i], c, radii[i - 1] + radii[i] + 2.0 * _ink_e)
	_ink_e = saved
