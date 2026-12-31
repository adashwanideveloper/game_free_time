## Weight: hit-stop, slow motion and phone vibration. The strongest request wins.
extends Node

var enabled := true
var vibrate := true
var _requests: Array[Dictionary] = []


## Runs the game at `speed` for `seconds` of real time.
func slow(speed: float, seconds: float) -> void:
	if enabled:
		_requests.append({"speed": speed, "left": seconds})
		_apply()


func buzz(milliseconds: int) -> void:
	if vibrate and OS.has_feature("mobile"):
		Input.vibrate_handheld(milliseconds)


func clear() -> void:
	_requests.clear()
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	if _requests.is_empty():
		return
	for request in _requests:
		request["left"] -= delta / Engine.time_scale
	_requests = _requests.filter(func(r: Dictionary) -> bool: return r["left"] > 0.0)
	_apply()


func _apply() -> void:
	var speed := 1.0
	for request in _requests:
		speed = minf(speed, request["speed"])
	Engine.time_scale = speed


func _exit_tree() -> void:
	Engine.time_scale = 1.0
