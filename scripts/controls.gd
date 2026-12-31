## What the player wants to do. Touch, keyboard and tests all write into this.
extends RefCounted

const BUFFER := 0.28

var move := Vector2.ZERO  ## x is right, y is backwards. Length above 1 means sprint.
var sprint_toggle := false
var sprint_key := false
var _pressed := {}


func press(action: String) -> void:
	_pressed[action] = BUFFER


## True once for each press. A press waits briefly, so combos feel responsive.
func consume(action: String) -> bool:
	if not _pressed.has(action):
		return false
	_pressed.erase(action)
	return true


func wants_sprint() -> bool:
	return sprint_toggle or sprint_key or move.length() > 1.4


func tick(delta: float) -> void:
	for action in _pressed.keys():
		_pressed[action] -= delta
		if _pressed[action] <= 0.0:
			_pressed.erase(action)


func clear() -> void:
	move = Vector2.ZERO
	sprint_key = false
	_pressed.clear()
