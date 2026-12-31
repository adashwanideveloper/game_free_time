## The police. They come when someone calls, and they arrest whoever they find with a weapon out.
extends "res://scripts/walker.gd"

signal arrested
signal spoke(words: String)

const REACH := 1.5

var hunters: Array = []
var last_known := Vector3.ZERO
var _goal := Vector3.INF
var _held := 0.0
var _look := 0.0
var _sees := false
var _unseen := 0.0
var _warned := false


func setup(index: int) -> void:
	build("police")
	body.carry("pistol")
	_random.seed = 900 + index


func arrive(at: Vector3, to: Vector3) -> void:
	appear(at)
	last_known = to
	_held = 0.0
	_warned = false
	_go_to("respond")


func is_chasing() -> bool:
	return state == "chase"


func unaware() -> bool:
	return false


func _go_to(next: String) -> void:
	state = next
	_time = 0.0
	_goal = Vector3.INF
	body.rig.raised = next == "chase"


func _physics_process(delta: float) -> void:
	_time += delta
	_look -= delta
	if _look <= 0.0:
		_look = 0.2
		var eye := global_position + Vector3(0, 1.65, 0)
		var to := target.global_position + Vector3(0, 1.2, 0)
		_sees = not target.is_hidden() and eye.distance_to(to) < 32.0 and (state == "chase" or _to(to).dot(_facing) > 0.2) and sees_past_walls(eye, to)
		# Attackers run when they see the uniform.
		for hunter: Node3D in hunters:
			if hunter.is_active() and (hunter.is_chasing() or hunter.state == "shadow") and hunter.global_position.distance_to(global_position) < 24.0 and sees_past_walls(eye, hunter.global_position + Vector3(0, 1.5, 0)):
				hunter.run_off()
	match state:
		"respond":
			_travel(last_known, 5.6, delta)
			if _flat(last_known) < 3.0 or _time > 40.0:
				_go_to("beat")
			_notice()
		"beat":
			if _goal == Vector3.INF or _flat(_goal) < 1.5:
				_goal = city.open_place(last_known + Vector3(_random.randf_range(-20, 20), 0, _random.randf_range(-20, 20)))
			_travel(_goal, 1.6, delta)
			_notice()
			if _time > 38.0 and gap() > 30.0:
				leave_town()
				return
		"chase":
			_chase(delta)
	finish_step(delta)


func _notice() -> void:
	if _sees and target.wanted > 0.0 and gap() < 28.0:
		if not _warned:
			_warned = true
			spoke.emit("POLICE! Put it down! On your knees!")
			sound.emit("radio", global_position)
		_unseen = 0.0
		_go_to("chase")


func _chase(delta: float) -> void:
	if target.is_down():
		_stop(delta)
		_gait(0.0)
		return
	_unseen = 0.0 if _sees else _unseen + delta
	if _sees:
		last_known = target.global_position
		target.wanted = maxf(target.wanted, 6.0)
		body.rig.aim = (target.global_position - global_position).normalized()
	if _unseen > 7.0 or target.wanted <= 0.0:
		_go_to("beat")
		return
	if gap() < REACH and _sees:
		_stop(delta)
		_facing = _to(target.global_position)
		_gait(0.0)
		_held += delta
		if _held > 0.9:
			_go_to("beat")
			arrested.emit()
	else:
		_held = maxf(0.0, _held - delta)
		_travel(last_known, 5.9, delta)


func take_hit(_amount: float, from: Vector3, _heavy: bool, _kind := "melee", _weapon := "fists") -> String:
	# Nobody wins a fight with the police; it only makes them angry.
	target.wanted = 30.0
	last_known = from
	if state != "chase":
		_go_to("chase")
	return "block"
