class_name FoeRig
extends RoninRig

## Swordsman rig for enemies: the Ronin body with enemy animation states
## (idle walk telegraph strike broken dead) and readable wind-up cues.

var _tele := 0.0
var _flash := 0.0


func clips() -> Dictionary:
	var c := super.clips()
	# Wind-up: blade raised high over the head, weight back. Held while telegraphing.
	var raise := {"torso": -12.0, "head": -6.0, "grip_x": -4.0, "grip_y": -33.0, "sword": 140.0,
		"hip_x": -3.0, "hip_y": 3.0, "th_f": -26.0, "sh_f": 22.0, "th_b": 22.0, "sh_b": 12.0}
	var cut := {"torso": 24.0, "head": 6.0, "grip_x": 18.0, "grip_y": -12.0, "sword": 305.0,
		"hip_y": 7.0, "hip_x": 7.0, "th_f": -46.0, "sh_f": 36.0, "th_b": 34.0, "sh_b": 8.0}
	var thru := {"torso": 20.0, "head": 5.0, "grip_x": 12.0, "grip_y": -4.0, "sword": 345.0,
		"hip_y": 6.0, "hip_x": 6.0, "th_f": -40.0, "sh_f": 30.0, "th_b": 30.0, "sh_b": 8.0}
	_smear(raise, 0.0, 0.0, 230.0, 395.0)
	_smear(cut, 1.0, 1.0, 230.0, 395.0)
	_smear(thru, 0.25, 1.0, 230.0, 395.0)
	# Posture broken: staggered back, blade dropped low, head hanging.
	var reel := {"torso": -16.0, "head": 18.0, "grip_x": 4.0, "grip_y": -2.0, "sword": 352.0, "two_hand": 0.0,
		"ua_b": 25.0, "la_b": -5.0, "hip_x": -4.0, "hip_y": 7.0, "th_f": -30.0, "sh_f": 55.0, "th_b": 12.0, "sh_b": 40.0}
	c["telegraph"] = {"length": 0.5, "keys": [[0.0, {}], [0.22, raise, "out"], [0.5, raise]]}
	c["strike"] = {"length": 0.28, "keys": [[0.0, raise], [0.06, cut, "snap"], [0.18, thru], [0.28, thru]]}
	c["broken"] = {"length": 0.45, "keys": [[0.0, {}], [0.12, reel, "out"], [0.45, reel]]}
	c["walk"] = {"loop": true, "procedural": true}
	return c


func resolve_clip(clip: StringName) -> StringName:
	return clip


func procedural_pose(clip: StringName, t: float) -> Dictionary:
	if clip == &"walk":
		# Guarded advance: blade kept in chudan, short gliding steps.
		var ph := t * 9.0
		var s := sin(ph)
		var c := cos(ph)
		return {
			"th_f": -s * 26.0 - 8.0, "th_b": s * 26.0 - 4.0,
			"sh_f": 14.0 + 35.0 * maxf(0.0, c), "sh_b": 14.0 + 35.0 * maxf(0.0, -c),
			"hip_y": absf(s) * 1.2, "torso": 10.0, "head": -6.0,
			"grip_x": 11.0, "grip_y": -12.0 + s * 0.6, "sword": 236.0,
		}
	return super.procedural_pose(&"idle", t)


func cue(name: StringName, amount: float = 1.0) -> void:
	match name:
		&"telegraph":
			_tele = amount
		&"strike":
			_tele = 0.0
			_flash = 1.0
		&"broken", &"yield":
			_tele = 0.0
		_:
			_tele = 0.0


func _simulate(delta: float) -> void:
	super._simulate(delta)
	_flash = maxf(0.0, _flash - delta * 6.0)


## Wind-up glint on the blade tip, growing as the strike nears: the cue to parry.
func _draw_fx(B: Transform2D) -> void:
	if _tele <= 0.01:
		return
	var tip: Vector2 = _j["grip"] + _dir(_j["sword_a"]) * (BLADE - 2.0)
	draw_set_transform_matrix(B)
	var r := 3.0 + 9.0 * _tele
	var col := Color(1.0, 0.25, 0.18, 0.35 + 0.6 * _tele)
	draw_circle(tip, r * 0.45, col)
	for a in [0.0, 90.0]:
		var d := Vector2.from_angle(deg_to_rad(a + _tele * 40.0))
		draw_line(tip - d * r * 1.6, tip + d * r * 1.6, Color(1, 0.95, 0.9, 0.5 + 0.5 * _tele), 1.0, true)
	draw_circle(tip, r * 0.2, Color(1, 1, 1, 0.9))
