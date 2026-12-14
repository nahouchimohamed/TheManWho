class_name VillagerRig
extends RoninRig

## The villager: an unarmed farmer in a pale patched kimono and a straw hat,
## cowering. States: idle (cower), hurt, dead.


func _init() -> void:
	S = 1.2
	HAORI = Color(0.78, 0.76, 0.72)
	HAORI_SOFT = Color(0.84, 0.82, 0.78)
	HAKAMA = Color(0.55, 0.54, 0.52)
	HAKAMA_BACK = Color(0.42, 0.42, 0.41)
	BACK_LIMB = Color(0.62, 0.6, 0.57)
	OBI = Color(0.3, 0.29, 0.28)
	has_scarf = false
	has_back_sword = false
	has_hip_saya = false
	has_sode = false


func clips() -> Dictionary:
	var hurt := {"torso": -22.0, "head": -18.0, "hip_x": -5.0, "hip_y": 4.0, "ua_b": 120.0, "la_b": -40.0,
		"grip_x": 8.0, "grip_y": -30.0, "th_f": -14.0, "sh_f": 24.0, "th_b": 22.0, "sh_b": 20.0}
	var fall := {"torso": -60.0, "head": -20.0, "hip_x": -8.0, "hip_y": 14.0, "ua_b": 140.0, "la_b": -10.0,
		"grip_x": -14.0, "grip_y": -18.0, "th_f": -60.0, "sh_f": 60.0, "th_b": -30.0, "sh_b": 70.0}
	var down := {"torso": -88.0, "head": -10.0, "hip_x": -10.0, "hip_y": 24.0, "ua_b": 160.0, "la_b": 0.0,
		"grip_x": -22.0, "grip_y": -8.0, "th_f": -85.0, "sh_f": 30.0, "th_b": -80.0, "sh_b": 40.0}
	return {
		"idle": {"loop": true, "procedural": true},
		"hurt": {"length": 0.3, "keys": [[0.0, {}], [0.08, hurt, "snap"], [0.3, hurt]]},
		"dead": {"length": 0.8, "keys": [[0.0, hurt], [0.25, fall, "in"], [0.55, down, "snap"], [0.8, down]]},
	}


func procedural_pose(_clip: StringName, t: float) -> Dictionary:
	# Cowering: crouched, hands raised to the face, trembling.
	var tr := sin(t * 23.0) * 0.6
	return {
		"torso": 18.0 + tr, "head": 14.0, "hip_y": 8.0, "hip_x": -2.0,
		"grip_x": 9.0, "grip_y": -31.0 + tr, "two_hand": 1.0,
		"th_f": -48.0, "sh_f": 70.0, "th_b": 10.0, "sh_b": 70.0,
	}


func cue(name: StringName, _amount: float = 1.0) -> void:
	if name == &"hurt":
		play(&"hurt", true)


func _draw_sword() -> void:
	pass  # unarmed


func _draw_head() -> void:
	var head: Vector2 = _j["head"]
	_at(head, _j["head_a"])
	_blob(PackedVector2Array([Vector2(-5.5, -4), Vector2(0, -7.5), Vector2(5.5, -5), Vector2(7.0, 0.0),
		Vector2(7.6, 2.4), Vector2(6.4, 5.6), Vector2(2.0, 7.4), Vector2(-3.0, 5.2), Vector2(-6.0, 1.0)]), SKIN, 3)
	_blob(PackedVector2Array([Vector2(-6.4, 3.0), Vector2(-7.2, -2.0), Vector2(-4.0, -6.4), Vector2(-1.0, -4.0),
		Vector2(-2.4, 0.0), Vector2(-4.0, 3.4)]), HAIR, 3)
	if not _ink:
		draw_polyline(PackedVector2Array([Vector2(4.2, -1.8), Vector2(5.4, -0.6), Vector2(6.8, -1.6)]), Color(0.1, 0.1, 0.1), 0.7, true)
		draw_arc(Vector2(5.6, 4.0), 1.0, PI, TAU, 6, Color(0.2, 0.2, 0.2), 0.6, true)
	# Straw kasa, wide and pointed.
	_blob(PackedVector2Array([Vector2(-14.0, -2.0), Vector2(0.0, -14.0), Vector2(14.0, -2.4),
		Vector2(12.0, -0.8), Vector2(-12.0, -0.6)]), Color(0.72, 0.68, 0.58), 2)
	for k in 4:
		_line(Vector2(0.0, -13.0), Vector2(-11.0 + k * 7.2, -1.2), Color(0.55, 0.51, 0.43), 0.5)
