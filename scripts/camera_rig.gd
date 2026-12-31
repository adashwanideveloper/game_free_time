## A close over-the-shoulder camera with weight: it lags, opens up in a sprint and shakes with every blow.
extends Node3D

const HEIGHT := 1.52
const REACH := 2.3
const SHOULDER := 0.72

var yaw := 0.0
var pitch := -0.12
var target: Node3D
var camera: Camera3D
var sprinting := false
var crowd := 0  ## hunters close by
var hidden := false  ## peeping out of a hiding place
var focus: Node3D  ## enemy to keep in frame
var sensitivity := 1.0
var _arm: SpringArm3D
var _idle := 0.0
var _trauma := 0.0
var _kick := 0.0
var _fov := 64.0
var _noise := FastNoiseLite.new()
var _clock := 0.0


func _ready() -> void:
	_noise.frequency = 1.0
	_arm = SpringArm3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.18
	_arm.shape = shape
	_arm.spring_length = REACH
	_arm.collision_mask = 1 | 8
	_arm.position.x = SHOULDER
	add_child(_arm)
	camera = Camera3D.new()
	camera.fov = 64.0
	camera.near = 0.08
	camera.far = 260.0
	_arm.add_child(camera)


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
	if hidden:
		reach = 3.4
		shoulder = 0.0
	var ease_in := 1.0 - exp(-delta * 5.0)
	_arm.spring_length = lerpf(_arm.spring_length, reach, ease_in)
	_arm.position.x = lerpf(_arm.position.x, shoulder, ease_in)
	_fov = lerpf(_fov, fov, ease_in)
	camera.fov = _fov - _kick * 0.9
	position = position.lerp(target.global_position + Vector3(0, HEIGHT, 0), 1.0 - exp(-delta * 13.0))
	rotation = Vector3(pitch, yaw, 0)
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
