extends CanvasLayer

@onready var player_hp: ProgressBar = $Root/PlayerPanel/HPBar
@onready var player_posture: ProgressBar = $Root/PlayerPanel/PostureBar
@onready var enemy_panel: Control = $Root/EnemyPanel
@onready var enemy_hp: ProgressBar = $Root/EnemyPanel/HPBar
@onready var enemy_posture: ProgressBar = $Root/EnemyPanel/PostureBar
@onready var hint: Label = $Root/Hint
@onready var banner: Label = $Root/Banner
@onready var player_label: Label = $Root/PlayerPanel/Label
@onready var enemy_label: Label = $Root/EnemyPanel/Label
@onready var vignette: ColorRect = $Root/Vignette

var _player: Combatant
var _enemy: Combatant
var _banner_token: int = 0
var _deathblow_ready: bool = false
var _low_hp: bool = false
var _power: ProgressBar
var _power_text: Label


func setup(player: Combatant, enemy: Combatant) -> void:
	_player = player
	_enemy = enemy
	enemy_panel.visible = enemy != null
	player_label.text = "YOU"
	enemy_label.text = "FOE"
	var ui_theme := ArtLibrary.ui_theme()
	if ui_theme:
		_apply_theme(ui_theme)
	else:
		_style_bar(player_hp, Color(0.62, 0.2, 0.18), Color(0.1, 0.08, 0.08))
		_style_bar(player_posture, Color(0.9, 0.76, 0.32), Color(0.1, 0.08, 0.08))
		_style_bar(enemy_hp, Color(0.62, 0.2, 0.18), Color(0.1, 0.08, 0.08))
		_style_bar(enemy_posture, Color(0.95, 0.78, 0.28), Color(0.1, 0.08, 0.08))
	vignette.color = Color(0.08, 0.04, 0.05, 0.1)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_player.health_changed.connect(_on_player_health)
	_player.posture_changed.connect(_on_player_posture)
	_player.health_changed.emit(_player.health, _player.max_health)
	_player.posture_changed.emit(_player.posture, _player.max_posture)
	if _player.has_signal("power_changed"):
		_add_power_bar()
		_player.power_changed.connect(_on_player_power)
		_on_player_power(_player.get("power"))
	if _player.has_signal("weapon_changed"):
		_add_weapon_label()
		_player.weapon_changed.connect(func (_id): _show_weapon())
		_player.arrows_changed.connect(func (_left, _most): _show_weapon())
	if enemy != null:
		set_enemy_target(enemy, "ASHEN BLADE")
	hint.text = "A/D move · Space jump · Shift dash · LMB strike (W/S aim) · RMB parry · Tab weapons · E deathblow · Q chain · R ultimate · G scythe · Z snap · F drain · C heal"
	if ui_theme == null:
		banner.add_theme_font_size_override("font_size", 22)
	banner.modulate = Color(1.0, 0.95, 0.88, 0.92)


func _process(_delta: float) -> void:
	if not _low_hp:
		return
	var pulse := 0.22 + 0.1 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008))
	vignette.color = Color(0.45, 0.05, 0.08, pulse)


func _add_power_bar() -> void:
	_power = ProgressBar.new()
	_power.show_percentage = false
	_power.max_value = 100.0
	_power.custom_minimum_size = Vector2(player_posture.size.x, 9)
	_style_bar(_power, Color(0.35, 0.55, 1.0), Color(0.05, 0.05, 0.12))
	_power_text = Label.new()
	_power_text.add_theme_font_size_override("font_size", 12)
	var box := player_posture.get_parent()
	box.add_child(_power)
	box.add_child(_power_text)
	if not box is Container:
		_power.position = player_posture.position + Vector2(0, player_posture.size.y + 5)
		_power.size = Vector2(player_posture.size.x, 9)
		_power_text.position = _power.position + Vector2(0, 11)


var _weapon_text: Label


func _add_weapon_label() -> void:
	_weapon_text = Label.new()
	_weapon_text.add_theme_font_size_override("font_size", 13)
	var box := player_posture.get_parent()
	box.add_child(_weapon_text)
	if not box is Container:
		_weapon_text.position = player_posture.position + Vector2(0, player_posture.size.y + 32)
	_show_weapon()


func _show_weapon() -> void:
	var w: Dictionary = MoveLib.weapon(_player.get("weapon"))
	var text := "Tab: %s" % str(w.get("name", ""))
	if w.has("ranged"):
		var n: int = _player.get("arrows")
		text += "  ·  arrows " + ("|".repeat(n) if n > 0 else "none")
	_weapon_text.text = text
	_weapon_text.modulate = Color(str(w.get("color", "#ffffff")))


func _on_player_power(value: float) -> void:
	_power.value = value
	if float(_player.get("scythe_left")) > 0.0:
		_power_text.text = "SCYTHE"
	elif value >= 100.0:
		_power_text.text = "R ultimate  ·  G scythe  ·  Z snap  ·  F drain  ·  C heal"
	elif value >= 50.0:
		_power_text.text = "Z snap  ·  F drain  ·  hold C heal"
	else:
		_power_text.text = ""
	_power.modulate = Color(1.5, 1.5, 1.6) if value >= 100.0 else Color.WHITE


func set_enemy_target(enemy: Combatant, label_text: String = "FOE") -> void:
	if _enemy != null and is_instance_valid(_enemy):
		if _enemy.health_changed.is_connected(_on_enemy_health):
			_enemy.health_changed.disconnect(_on_enemy_health)
		if _enemy.posture_changed.is_connected(_on_enemy_posture):
			_enemy.posture_changed.disconnect(_on_enemy_posture)
		if _enemy.has_signal("posture_broken") and _enemy.posture_broken.is_connected(_on_enemy_posture_broken):
			_enemy.posture_broken.disconnect(_on_enemy_posture_broken)
	_enemy = enemy
	_deathblow_ready = false
	if enemy == null or not is_instance_valid(enemy):
		enemy_panel.visible = false
		return
	enemy_panel.visible = true
	enemy_label.text = label_text.to_upper()
	enemy_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.9))
	enemy_posture.modulate = Color.WHITE
	enemy.health_changed.connect(_on_enemy_health)
	enemy.posture_changed.connect(_on_enemy_posture)
	if enemy.has_signal("posture_broken"):
		enemy.posture_broken.connect(_on_enemy_posture_broken)
	enemy.health_changed.emit(enemy.health, enemy.max_health)
	enemy.posture_changed.emit(enemy.posture, enemy.max_posture)


func _style_bar(bar: ProgressBar, fill: Color, bg: Color) -> void:
	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = bg
	bg_style.set_corner_radius_all(3)
	bg_style.content_margin_left = 1
	bg_style.content_margin_right = 1
	bg_style.content_margin_top = 1
	bg_style.content_margin_bottom = 1
	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = fill
	fill_style.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("background", bg_style)
	bar.add_theme_stylebox_override("fill", fill_style)
	bar.show_percentage = false


## Art-set theme (ArtLibrary.ui_theme()): brass-framed bars on navy plates, themed
## fonts. Only looks change; values, colours on events and visibility work as before.
func _apply_theme(t: Theme) -> void:
	$Root.theme = t
	for bar in [player_hp, enemy_hp]:
		bar.theme_type_variation = &"HealthBar"
		bar.show_percentage = false
	for bar in [player_posture, enemy_posture]:
		bar.theme_type_variation = &"PostureBar"
		bar.show_percentage = false
	for label: Label in [player_label, enemy_label]:
		label.theme_type_variation = &"HudLabel"
		label.remove_theme_font_size_override("font_size")
	hint.theme_type_variation = &"HintLabel"
	hint.remove_theme_color_override("font_color")
	hint.remove_theme_font_size_override("font_size")
	banner.theme_type_variation = &"BannerLabel"
	for c in ["font_color", "font_shadow_color"]:
		banner.remove_theme_color_override(c)
	banner.remove_theme_font_size_override("font_size")
	if t.has_stylebox(&"panel", &"HudPlate"):
		var plate := t.get_stylebox(&"panel", &"HudPlate")
		for panel: Control in [$Root/PlayerPanel, enemy_panel]:
			panel.draw.connect(func ():
				panel.draw_style_box(plate, Rect2(-12, -8, panel.size.x + 24, panel.get_combined_minimum_size().y + 18)))
			panel.queue_redraw()


func hide_enemy() -> void:
	enemy_panel.visible = false


func mark_deathblow_ready(ready: bool) -> void:
	_deathblow_ready = ready
	if ready and enemy_panel.visible:
		enemy_label.text = "DEATHBLOW"
		enemy_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35))
		enemy_posture.modulate = Color(1.35, 1.15, 0.55)
	elif enemy_panel.visible and _enemy != null and is_instance_valid(_enemy):
		var n := "FOE"
		if "display_name" in _enemy:
			n = str(_enemy.display_name)
		enemy_label.text = n.to_upper()
		enemy_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.9))


func show_banner(text: String, duration: float = 2.0) -> void:
	_banner_token += 1
	var token := _banner_token
	banner.text = text
	banner.modulate.a = 0.0
	banner.visible = true
	var tw := create_tween()
	tw.tween_property(banner, "modulate:a", 0.88, 0.2)
	tw.tween_interval(maxf(0.2, duration - 0.5))
	tw.tween_property(banner, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func ():
		if token == _banner_token:
			banner.visible = false
	)


func set_hint(text: String) -> void:
	hint.text = text


func _on_player_health(current: float, maximum: float) -> void:
	player_hp.max_value = maximum
	player_hp.value = current
	var ratio := 1.0 if maximum <= 0.0 else current / maximum
	_low_hp = ratio <= 0.35 and current > 0.0
	if not _low_hp:
		vignette.color = Color(0.08, 0.04, 0.05, 0.1)
	if ratio <= 0.35:
		player_hp.modulate = Color(1.25, 0.85, 0.85)
	else:
		player_hp.modulate = Color.WHITE


func _on_player_posture(current: float, maximum: float) -> void:
	player_posture.max_value = maximum
	player_posture.value = current
	if maximum > 0.0 and current / maximum > 0.7:
		player_posture.modulate = Color(1.2, 1.0, 0.7)
	else:
		player_posture.modulate = Color.WHITE


func _on_enemy_health(current: float, maximum: float) -> void:
	enemy_hp.max_value = maximum
	enemy_hp.value = current


func _on_enemy_posture(current: float, maximum: float) -> void:
	enemy_posture.max_value = maximum
	enemy_posture.value = current
	if _deathblow_ready:
		return
	if maximum > 0.0 and current / maximum > 0.85:
		enemy_posture.modulate = Color(1.3, 1.1, 0.5)
		enemy_label.text = "POSTURE BREAKING"
	elif enemy_panel.visible and _enemy != null and is_instance_valid(_enemy):
		enemy_posture.modulate = Color.WHITE
		var n := "FOE"
		if "display_name" in _enemy:
			n = str(_enemy.display_name)
		enemy_label.text = n.to_upper()


func _on_enemy_posture_broken() -> void:
	mark_deathblow_ready(true)
