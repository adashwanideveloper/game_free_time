## Anyone who finds their own way through the city: hunters, police and worse.
extends CharacterBody3D

signal sound(name: String, at: Vector3)

const Body := preload("res://scripts/body.gd")

var body: Body
var city: Node3D
var target: Node3D
var others: Array = []  ## keep apart from these
var state := "away"
var health := 100.0
var awareness := 0.0  ## 0 nothing, 1 certain
var _facing := Vector3.FORWARD
var _time := 0.0
var _path := PackedVector3Array()
var _repath := 0.0
var _step := 0.0
var _random := RandomNumberGenerator.new()


func build(look: String, size := 1.0) -> void:
	_random.randomize()
	collision_layer = 4
	collision_mask = 1 | 8
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	body = Body.new()
	add_child(body)
	body.setup(look)
	body.scale = Vector3.ONE * size
	leave_town()


func leave_town() -> void:
	state = "away"
	visible = false
	global_position = Vector3(0, -50, 0)
	set_physics_process(false)


func appear(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	awareness = 0.0
	_path.clear()
	_repath = 0.0
	visible = true
	set_physics_process(true)
	body.player.active = true


func is_active() -> bool:
	return state != "away" and state != "down"


func is_chasing() -> bool:
	return false


func hits_player(reach: float, damage: float, spread := 0.5) -> bool:
	var to := target.global_position - global_position
	return to.length() < reach and _to(target.global_position).dot(_facing) > spread and target.take_hit(damage, global_position)


func gap() -> float:
	return global_position.distance_to(target.global_position)


func sees_past_walls(from: Vector3, to: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


func finish_step(delta: float, turn := 9.0) -> void:
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	move_and_slide()
	if state != "down":
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-_facing.x, -_facing.z), minf(1.0, delta * turn))


func _flat(at: Vector3) -> float:
	return Vector2(at.x - global_position.x, at.z - global_position.z).length()


func _to(at: Vector3) -> Vector3:
	var way := (at - global_position) * Vector3(1, 0, 1)
	return way.normalized() if way.length() > 0.05 else _facing


func _stop(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)


## What the legs look like at a given speed.
func _gait(pace: float) -> void:
	if pace > 4.6:
		body.play("Sprint", 0.2, pace / 6.6)
	elif pace > 2.4:
		body.play("Jog_Fwd", 0.2, pace / 4.0)
	elif pace > 0.3:
		body.play("Walk", 0.25, pace / 1.35)
	else:
		body.play("Idle", 0.25)


func _travel(to: Vector3, speed: float, delta: float) -> void:
	_repath -= delta
	if _flat(to) < 14.0 and city.clear_walk(global_position, to):
		_path = PackedVector3Array([to])
		_repath = 0.0
	elif _repath <= 0.0 or _path.is_empty():
		_repath = (0.7 if is_chasing() else 1.6) * _random.randf_range(0.8, 1.2)
		_path = city.path(global_position, to)
	# Cut the corners the grid leaves behind.
	while _path.size() > 1 and (_flat(_path[0]) < 0.5 or city.clear_walk(global_position, _path[1])):
		_path.remove_at(0)
	if _path.is_empty():
		_stop(delta)
		_gait(0.0)
		return
	var way := _to(_path[0])
	for other: Node3D in others:
		var apart := global_position - other.global_position
		apart.y = 0.0
		if other != self and other.is_active() and apart.length() < 1.3 and apart.length() > 0.01:
			way = (way + apart.normalized() * (1.3 - apart.length()) * 1.2).normalized()
	_facing = _facing.lerp(way, minf(1.0, delta * 10.0)).normalized()
	velocity.x = move_toward(velocity.x, way.x * speed, 20.0 * delta)
	velocity.z = move_toward(velocity.z, way.z * speed, 20.0 * delta)
	var pace := Vector2(velocity.x, velocity.z).length()
	_gait(pace)
	_step += pace * delta
	if _step > (2.2 if pace > 4.6 else 1.5):
		_step = 0.0
		sound.emit("step", global_position)
