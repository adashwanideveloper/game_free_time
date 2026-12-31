## A close over-the-shoulder camera with weight: it lags, opens up in a sprint and shakes with every blow.
## It feels its way from the head to the shoulder and back from there, so there is never
## a wall between it and the player, and it cannot look into a house from outside.
extends Node3D

const HEIGHT := 1.52
const REACH := 2.3
const SHOULDER := 0.62
const SOLID := 1 | 8

var yaw := 0.0
var pitch := -0.12
var target: Node3D
var camera: Camera3D
var sprinting := false
var crowd := 0  ## hunters close by
var hidden := false  ## peeping out of a hiding place
var aiming := false
var low := false  ## the player is crouching
var too_close := false  ## the player's own back would fill the picture
var focus: Node3D  ## enemy to keep in frame
var sensitivity := 1.0
var _reach := REACH
var _side := SHOULDER
var _back := REACH  ## how far it could go last frame
var _ball := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _idle := 0.0
var _trauma := 0.0
var _kick := 0.0
var _fov := 64.0
var _noise := FastNoiseLite.new()
var _clock := 0.0


func _ready() -> void:
	_noise.frequency = 1.0
	_ball.radius = 0.17
	_query.shape = _ball
	_query.collision_mask = SOLID
	camera = Camera3D.new()
	camera.fov = 64.0
	camera.near = 0.08
	camera.far = 260.0
	add_child(camera)


## How much of the way from one point to the other is free.
func _free(from: Vector3, by: Vector3) -> float:
	_query.transform = Transform3D(Basis(), from)
	_query.motion = by
	return get_world_3d().direct_space_state.cast_motion(_query)[0]


func _place(delta: float) -> void:
	var head := position
	var look := Basis.from_euler(Vector3(pitch, yaw, 0))
	var out := look.x * _side
	if hidden:
		# The hiding place itself is solid, so look on from just in front of it.
		head = target.hide_spot["front"] * Vector3(1, 0, 1) + Vector3(0, 1.45, 0)
		camera.global_position = head + look.z * _reach * _free(head, look.z * _reach)
		too_close = false
		return
	var pivot := head + out * maxf(0.0, _free(head, out) - 0.02)
	var room := _reach * _free(pivot, look.z * _reach)
	# In at once, out again gently.
	_back = room if room < _back else lerpf(_back, room, 1.0 - exp(-delta * 7.0))
	var place := pivot + look.z * _back
	# Never look round the corner of something that hides the player.
	camera.global_position = head + (place - head) * _free(head, place - head)
	too_close = camera.global_position.distance_to(head) < 0.62


func turn(by: Vector2) -> void:
	yaw = wrapf(yaw - by.x * sensitivity, -PI, PI)
	pitch = clampf(pitch - by.y * sensitivity, -0.95, 0.5)
	_idle = 0.0


func shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


## A quick push in, for heavy hits.
func kick(amount: float) -> void:
	_kick = maxf(_kick, amount)


func snap() -> void:
	if target:
		position = target.global_position + Vector3(0, HEIGHT, 0)
	rotation = Vector3(pitch, yaw, 0)
	_trauma = 0.0
	_back = 0.0
	if is_inside_tree():
		_place(10.0)


func update(delta: float, moving: Vector2) -> void:
	if target == null:
		return
	_idle += delta
	_clock += delta
	if _idle > 1.0 and moving.length() > 0.3 and focus == null:
		# After a moment without camera input, drift round behind a player who is moving sideways.
		yaw = wrapf(yaw - moving.normalized().x * delta * 0.9, -PI, PI)
	if focus and is_instance_valid(focus) and _idle > 0.35:
		var to := focus.global_position - target.global_position
		if to.length() > 0.6:
			# Turned a little past the enemy, so the hero's back does not hide it.
			var wanted := atan2(-to.x, -to.z) + 0.34
			yaw = lerp_angle(yaw, wanted, 1.0 - exp(-delta * 2.4))
	_kick = move_toward(_kick, 0.0, delta * 3.2)
	var reach := REACH + minf(crowd, 3) * 0.22
	var fov := 64.0 + (7.0 if sprinting else 0.0)
	var shoulder := SHOULDER
	if aiming:
		reach = 1.35
		fov = 46.0
	if hidden:
		reach = 1.9
	var ease_in := 1.0 - exp(-delta * 5.0)
	_reach = lerpf(_reach, reach, ease_in)
	_side = lerpf(_side, shoulder, ease_in)
	_fov = lerpf(_fov, fov, ease_in)
	camera.fov = _fov - _kick * 0.9
	var goal := target.global_position + Vector3(0, HEIGHT if not low else 1.05, 0)
	position = position.lerp(goal, 1.0 - exp(-delta * 13.0))
	if not hidden:
		# Lagging behind must not leave it on the far side of a wall.
		var lag := position - goal
		position = goal + lag * _free(goal, lag)
	rotation = Vector3(pitch, yaw, 0)
	_place(delta)
	_trauma = maxf(0.0, _trauma - delta * 1.7)
	var power := _trauma * _trauma
	camera.rotation = Vector3(
		_noise.get_noise_2d(_clock * 22.0, 0.0) * 0.075,
		_noise.get_noise_2d(_clock * 22.0, 50.0) * 0.06,
		_noise.get_noise_2d(_clock * 22.0, 99.0) * 0.09) * power
	camera.h_offset = _noise.get_noise_2d(_clock * 19.0, 150.0) * power * 0.16
	camera.v_offset = _noise.get_noise_2d(_clock * 19.0, 200.0) * power * 0.16


func eye() -> Vector3:
	return camera.global_position


func forward() -> Vector3:
	return -Basis.from_euler(Vector3(pitch, yaw, 0)).z
