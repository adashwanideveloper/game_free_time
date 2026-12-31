## Someone who lives here: walks home, makes a call, stops to talk, runs from trouble.
## At three o'clock they all stop where they are.
extends Node3D

const Body := preload("res://scripts/body.gd")
const LOOKS := ["civ_man", "civ_woman", "civ_worker", "civ_young", "civ_old"]
const IDLES := ["Idle", "Idle_TalkingPhone", "Idle_FoldArms", "Idle_Talking", "Idle_No"]

var body: Body
var state := "gone"  ## gone, walk, stand, sit, flee
var asked := false  ## has already told you something
var _pace := 1.3
var _corner := Vector3.ZERO  ## walking towards
var _lane := 0.0
var _left := 0.0
var _clip := "Idle"
var _random := RandomNumberGenerator.new()
var _ticks := 0.0
var _way := Vector3.FORWARD
var crowd: Node


func setup(index: int) -> void:
	_random.seed = index * 131 + 7
	body = Body.new()
	add_child(body)
	body.setup(LOOKS[index % LOOKS.size()])
	body.scale = Vector3.ONE * _random.randf_range(0.93, 1.03)
	body.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for part in body.skeleton.find_children("*", "MeshInstance3D", true, false):
		part.lod_bias = 0.55
		part.visibility_range_end = 62.0
	leave()


func leave() -> void:
	state = "gone"
	visible = false
	position = Vector3(0, -60, 0)


func is_awake() -> bool:
	return state in ["walk", "stand", "sit"] and not crowd.frozen


## Comes in at a place on the pavement, on the way to a corner.
func enter(at: Vector3, corner: Vector3, seat := false, turn := 0.0) -> void:
	position = at
	_corner = corner
	_lane = _random.randf_range(-0.7, 0.7)
	_pace = _random.randf_range(1.05, 1.6)
	asked = false
	visible = true
	if seat:
		state = "sit"
		_clip = ["Sitting_Idle", "Sitting_Talking"][_random.randi() % 2]
		body.rotation.y = turn
		body.play(_clip, 0.0)
		body.player.advance(_random.randf() * 3.0)
	else:
		state = "walk"
		_left = _random.randf_range(8.0, 30.0)
		_way = (_goal() - position).normalized()
		body.rotation.y = atan2(-_way.x, -_way.z)
		body.play("Walk", 0.0, _pace / 1.35)
		body.player.advance(_random.randf())


func scare(from: Vector3) -> void:
	if state == "gone" or state == "flee" or crowd.frozen:
		return
	state = "flee"
	_left = _random.randf_range(9.0, 15.0)
	_corner = crowd.corner_away(position, from)
	_lane = _random.randf_range(-1.2, 1.2)


func _goal() -> Vector3:
	# People keep to their own side of the pavement.
	var way := (_corner - position) * Vector3(1, 0, 1)
	return _corner + Vector3(-way.z, 0, way.x).normalized() * _lane


func update(delta: float, player: Vector3) -> void:
	if state == "gone" or crowd.frozen:
		return
	# Far away, a few pictures a second are enough.
	_ticks += delta
	var far := position.distance_to(player)
	if _ticks < (0.0 if far < 14.0 else (0.05 if far < 28.0 else 0.11)):
		return
	var step := _ticks
	_ticks = 0.0
	match state:
		"walk":
			_left -= step
			if _left <= 0.0:
				state = "stand"
				_left = _random.randf_range(5.0, 16.0)
				_clip = IDLES[_random.randi() % IDLES.size()]
				body.play(_clip, 0.3)
			else:
				_go(_pace, step, player)
		"stand":
			_left -= step
			if far < 3.0:
				# They look at whoever comes close.
				var to := player - position
				body.rotation.y = lerp_angle(body.rotation.y, atan2(-to.x, -to.z), minf(1.0, step * 3.0))
			if _left <= 0.0:
				state = "walk"
				_left = _random.randf_range(10.0, 34.0)
				body.play("Walk", 0.3, _pace / 1.35)
		"flee":
			_left -= step
			_go(5.6, step, player)
			if _left <= 0.0:
				state = "walk"
				_left = 20.0
				body.play("Walk", 0.3, _pace / 1.35)
	body.player.advance(step)


func _go(speed: float, step: float, player: Vector3) -> void:
	var to := (_goal() - position) * Vector3(1, 0, 1)
	if to.length() < 1.2:
		_corner = crowd.next_corner(_corner, position, _random)
		return
	var way := to.normalized()
	# Step round the player instead of through them.
	var apart := (position - player) * Vector3(1, 0, 1)
	if apart.length() < 1.2:
		way = (way + apart.normalized() * 1.6).normalized()
	_way = _way.lerp(way, minf(1.0, step * 6.0)).normalized()
	position += _way * speed * step
	body.rotation.y = lerp_angle(body.rotation.y, atan2(-_way.x, -_way.z), minf(1.0, step * 8.0))
	if speed > 4.0:
		body.play("Sprint", 0.15, speed / 6.6)
	else:
		body.play("Walk", 0.3, speed / 1.35)
