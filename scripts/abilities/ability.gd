class_name Ability
extends RefCounted

## One special power. Add a file in this folder to add one; delete it to remove it.
## The player calls try_start() when `action` is pressed while he is free, then
## process() every physics tick until it returns false.

var id := ""
var action := ""          # input action that starts it
var invulnerable := false # nothing lands on him while it runs
var hold := false         # keeps trying while the key is held
var floats := false       # used in the air, he hangs there until it is done


func try_start(_p: Node) -> bool:
	return false


func process(_p: Node, _delta: float) -> bool:
	return false


## Cut short (hurt, dead, level moved him).
func stop(_p: Node) -> void:
	pass


## Every tick, running or not (timers).
func tick(_p: Node, _delta: float) -> void:
	pass
