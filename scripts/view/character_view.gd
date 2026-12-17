class_name CharacterView
extends Node2D

## The only way gameplay talks to a character's art.
##
## Gameplay scripts (player.gd, enemy.gd, ally.gd) never touch sprites, rigs or
## textures. They call this small API; the art behind it is chosen in
## data/art_set.cfg and can be replaced without changing a line of gameplay:
##
##   play(anim, restart)  - show an animation state (see ANIMS below)
##   animation            - the state currently shown
##   is_playing()         - false once a one-shot animation has finished
##   flip_h               - true when facing left
##   scale                - gameplay squash/stretch (landing, jumping)
##   cue(name, amount)    - a moment the art may react to (telegraph, broken, ...)
##   body_velocity        - filled in automatically from the owning body
##
## Animation states each role is expected to handle (unknown ones may be ignored):
##   player:   idle run jump fall swing parry hurt deathblow dead double_jump hang climb dash
##   shade/boss: idle walk telegraph strike broken dead
##   villager: idle hurt dead
##   crawler:  idle walk hurt broken dead
##   flyer:    idle telegraph strike broken hurt dead
##
## Cues (amount is 0..1): telegraph, strike, recover, broken, hurt, yield.

signal animation_finished

const ANIMS := {
	"player": ["idle", "run", "jump", "fall", "swing", "parry", "hurt", "deathblow", "dead"],
	"enemy": ["idle", "walk", "telegraph", "strike", "broken", "dead"],
	"villager": ["idle", "hurt", "dead"],
	"crawler": ["idle", "walk", "hurt", "broken", "dead"],
	"flyer": ["idle", "telegraph", "strike", "broken", "hurt", "dead"],
}

var animation: StringName = &""
var speed_scale := 1.0  ## slowed time (the snap's circle) plays the art slower
var flip_h: bool = false:
	set(v):
		if v == flip_h:
			return  # gameplay sets this every tick; only react to real turns
		flip_h = v
		_on_flip()
var body_velocity: Vector2 = Vector2.ZERO


func play(anim: StringName = &"", _restart: bool = false) -> void:
	animation = anim


func is_playing() -> bool:
	return false


## Whether this art can draw `anim`; gameplay falls back to a basic one if not.
func has_anim(anim: String) -> bool:
	return anim in ANIMS["player"]


## Default reaction to gameplay cues: a readable tint. Art may override.
func cue(name: StringName, amount: float = 1.0) -> void:
	match name:
		&"telegraph":
			modulate = Color(1.0, 0.75 + 0.25 * amount, 0.55 + 0.2 * amount)
		&"strike":
			modulate = Color(1.0, 0.7, 0.65)
		&"broken":
			modulate = Color(1.0, 0.5, 0.5)
		&"hurt":
			modulate = Color(1.0, 0.65, 0.65)
		_:
			modulate = Color.WHITE


## A frozen copy of what is on screen (used for dash afterimages); null if the art can't.
func snapshot() -> Node2D:
	return null


func _on_flip() -> void:
	pass


func _physics_process(_delta: float) -> void:
	var parent := get_parent()
	if parent is CharacterBody2D:
		body_velocity = parent.velocity
