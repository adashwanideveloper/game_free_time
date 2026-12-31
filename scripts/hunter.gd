## Someone paid to find you. Patrols, looks, listens, checks hiding places and calls the others.
extends CharacterBody3D

signal spotted(hunter: Node3D)
signal lost(hunter: Node3D)
signal sound(name: String, at: Vector3)
signal went_down(hunter: Node3D)

const Body := preload("res://scripts/body.gd")

## Every hunter has a name, a build and a temper.
const CAST := [
	{"name": "VALE", "look": "agent", "health": 80.0, "run": 6.0, "damage": 13.0, "sight": 38.0},
	{"name": "BRICK", "look": "brute", "health": 130.0, "run": 5.2, "damage": 21.0, "sight": 28.0},
	{"name": "ORLOV", "look": "agent", "health": 90.0, "run": 5.8, "damage": 15.0, "sight": 34.0},
	{"name": "DOZER", "look": "brute", "health": 150.0, "run": 5.0, "damage": 24.0, "sight": 26.0},
	{"name": "SABLE", "look": "agent", "health": 75.0, "run": 6.35, "damage": 12.0, "sight": 42.0},
	{"name": "KANE", "look": "brute", "health": 120.0, "run": 5.5, "damage": 19.0, "sight": 32.0},
]
const PATROL := 1.75
const REACH := 1.65
const OUT_COLD := 22.0

var who := {}
var body: Body
var city: Node3D
var target: Node3D
var others: Array = []
var weather: RefCounted
var state := "away"  ## away, patrol, hunt, chase, search, check, strike, hit, down
var health := 100.0
var awareness := 0.0  ## 0 nothing, 1 certain
var last_known := Vector3.ZERO
var exact := false  ## the last known place came from the reveal
var _time := 0.0
var _unseen := 0.0
var _path := PackedVector3Array()
var _goal := Vector3.INF
var _repath := 0.0
var _cooldown := 0.0
var _landed := false
var _facing := Vector3.FORWARD
var _checks: Array = []
var _checking := {}
var _look := 0.0
var _sees := false
var _step := 0.0
var _random := RandomNumberGenerator.new()


func setup(index: int) -> void:
	who = CAST[index % CAST.size()]
	_random.seed = index * 77 + 5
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
	body.setup(who["look"])
	body.scale = Vector3.ONE * (1.07 if who["look"] == "brute" else 1.0)
	leave_town()


func leave_town() -> void:
	state = "away"
	visible = false
	global_position = Vector3(0, -50, 0)
	set_physics_process(false)


func arrive(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	health = who["health"]
	awareness = 0.0
	visible = true
	set_physics_process(true)
	_go_to("patrol")


## Told exactly where to look.
func alert(at: Vector3, certain: bool) -> void:
	if not is_active() or state in ["chase", "strike", "hit"]:
		return
	last_known = at
	exact = certain
	_go_to("hunt")


func is_active() -> bool:
	return state != "away" and state != "down"


func is_chasing() -> bool:
	return state in ["chase", "strike"]


func _go_to(next: String) -> void:
	state = next
	_time = 0.0
	_landed = false
	_goal = Vector3.INF
	if next == "search":
		_checks = city.hides.filter(func(h: Dictionary) -> bool: return h["position"].distance_to(last_known) < (7.0 if exact else 11.0))
		_checks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["position"].distance_to(last_known) < b["position"].distance_to(last_known))
		_checks = _checks.slice(0, 2)


func _physics_process(delta: float) -> void:
	_time += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	if state != "down":
		_sense(delta)
	match state:
		"patrol":
			_patrol(delta)
		"hunt":
			_travel(last_known, who["run"] * 0.86, delta)
			if _flat(last_known) < 2.2 or _time > 45.0:
				_go_to("search")
		"chase":
			_chase(delta)
		"search":
			_search(delta)
		"check":
			_check(delta)
		"strike":
			_strike(delta)
		"hit":
			_stop(delta)
			if _time > 0.45:
				_go_to("chase")
		"down":
			_stop(delta)
			if _time > OUT_COLD:
				health = who["health"] * 0.7
				last_known = global_position
				_go_to("search")
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	move_and_slide()
	if state != "down":
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-_facing.x, -_facing.z), minf(1.0, delta * 9.0))


# --- Senses -----------------------------------------------------------------------------------

func _sense(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = 0.12
		_sees = _can_see()
	var gap := global_position.distance_to(target.global_position)
	if _sees:
		_unseen = 0.0
		awareness = minf(1.0, awareness + delta * lerpf(4.5, 0.55, clampf(gap / float(who["sight"]), 0.0, 1.0)))
	else:
		_unseen += delta
		awareness = maxf(0.0, awareness - delta * 0.22)
		if gap < target.loudness() * weather.hearing() and state in ["patrol", "search", "check"]:
			awareness = minf(0.9, awareness + delta * 0.9)
			if awareness > 0.55:
				last_known = target.global_position
				exact = false
				_go_to("hunt")
	if awareness >= 1.0 and _sees:
		last_known = target.global_position
		if state in ["patrol", "hunt", "search", "check"]:
			exact = false
			_go_to("chase")
			spotted.emit(self)
			sound.emit("radio", global_position)


func _can_see() -> bool:
	if target.is_hidden() or target.is_down():
		return false
	var eye := global_position + Vector3(0, 1.65, 0)
	var to: Vector3 = target.global_position + Vector3(0, 0.75 if target.crouching else 1.35, 0) - eye
	var far: float = who["sight"] * weather.sight()
	if not is_chasing():
		far *= lerpf(0.42, 1.0, city.brightness(target.global_position)) * (0.55 if target.crouching else 1.0)
		if Vector3(to.x, 0, to.z).normalized().dot(_facing) < 0.42 and to.length() > 1.8:
			return false
	if to.length() > far:
		return false
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + to, 1)).is_empty()


# --- What to do about it ------------------------------------------------------------------------

func _patrol(delta: float) -> void:
	if _goal == Vector3.INF or _flat(_goal) < 1.6 or _time > 40.0:
		_time = 0.0
		var near := target.global_position + Vector3(_random.randf_range(-60, 60), 0, _random.randf_range(-60, 60))
		_goal = city.open_place(near.clamp(Vector3.ONE * -110.0, Vector3.ONE * 110.0))
	_travel(_goal, PATROL, delta)


func _chase(delta: float) -> void:
	if target.is_down():
		_stop(delta)
		body.play("Idle_FoldArms", 0.4)
		return
	if target.is_hidden():
		# Seen climbing in: go straight there.
		if target.last_hidden < 3.0 and _unseen < 3.5:
			_checking = target.hide_spot
			_go_to("check")
		else:
			exact = false
			_go_to("search")
			lost.emit(self)
		return
	if _unseen < 0.8:
		last_known = target.global_position
	elif _unseen > 5.0 or _flat(last_known) < 1.2:
		exact = false
		_go_to("search")
		lost.emit(self)
		return
	var gap := global_position.distance_to(target.global_position)
	if gap < REACH and _sees:
		_facing = _to(target.global_position)
		if _cooldown <= 0.0 and not _crowded():
			_go_to("strike")
			body.swing("Melee_Hook" if who["look"] == "brute" or _random.randf() < 0.4 else "Punch_Cross", 0.42)
			sound.emit("swoosh", global_position)
		else:
			_stop(delta)
			body.play("Idle", 0.2)
		return
	_travel(last_known, who["run"], delta)


## Two at a time is a fight; more is a wall.
func _crowded() -> bool:
	var busy := 0
	for other: Node in others:
		if other != self and other.state == "strike":
			busy += 1
	return busy >= 2


func _strike(delta: float) -> void:
	body.swing_at(_time)
	_stop(delta)
	if _time < 0.30:
		_facing = _to(target.global_position)
	if not _landed and _time >= 0.42:
		_landed = true
		var to := target.global_position - global_position
		if to.length() < REACH + 0.35 and _to(target.global_position).dot(_facing) > 0.5 and target.take_hit(who["damage"], global_position):
			sound.emit("hit_heavy" if who["look"] == "brute" else "hit", global_position)
	if _time > 0.85:
		_cooldown = _random.randf_range(0.5, 1.1)
		_go_to("chase")


func _search(delta: float) -> void:
	if not _checks.is_empty():
		_checking = _checks.pop_front()
		state = "check"
		_time = 0.0
		return
	if _time > 14.0:
		_go_to("patrol")
		return
	if _goal == Vector3.INF or _flat(_goal) < 1.2:
		_goal = city.open_place(last_known + Vector3(_random.randf_range(-13, 13), 0, _random.randf_range(-13, 13)))
	_travel(_goal, 2.9, delta)


func _check(delta: float) -> void:
	var front: Vector3 = _checking["front"] * Vector3(1, 0, 1)
	if _landed:
		_stop(delta)
		_facing = _to(_checking["position"])
		body.play("Interact", 0.15, 1.6)
		if _time > 1.0:
			if target.is_hidden() and target.hide_spot == _checking:
				target.leave()
				target.take_hit(25.0, global_position - _facing)
				awareness = 1.0
				_unseen = 0.0
				last_known = target.global_position
				_cooldown = 1.0
				_go_to("chase")
				spotted.emit(self)
			else:
				state = "search"
				_time = 0.0
				_landed = false
		return
	_travel(front, 3.6, delta)
	if _flat(front) < 0.9:
		_landed = true
		_time = 0.0
		sound.emit("lid", global_position)
	elif _time > 25.0:
		_go_to("search")
		_checks.clear()


func take_hit(amount: float, from: Vector3, heavy: bool) -> void:
	if not is_active():
		return
	health -= amount
	awareness = 1.0
	last_known = from
	_unseen = 0.0
	_facing = _to(from)
	velocity = -_facing * (3.6 if heavy else 1.4)
	if health <= 0.0:
		state = "down"
		_time = 0.0
		body.play("Death01", 0.1)
		sound.emit("thud", global_position)
		went_down.emit(self)
	elif heavy or who["look"] != "brute":
		_go_to("hit")
		body.play("Hit_Knockback" if heavy else "Hit_Chest", 0.05, 1.0, 0.0, true)


# --- Legs -----------------------------------------------------------------------------------------

func _flat(at: Vector3) -> float:
	return Vector2(at.x - global_position.x, at.z - global_position.z).length()


func _to(at: Vector3) -> Vector3:
	var way := (at - global_position) * Vector3(1, 0, 1)
	return way.normalized() if way.length() > 0.05 else _facing


func _stop(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)


func _travel(to: Vector3, speed: float, delta: float) -> void:
	_repath -= delta
	var direct: bool = _flat(to) < 14.0 and city.clear_walk(global_position, to)
	if direct:
		_path = PackedVector3Array([to])
		_repath = 0.0
	elif _repath <= 0.0 or _path.is_empty():
		_repath = 0.7 if state == "chase" else 1.6
		_path = city.path(global_position, to)
	# Cut the corners the grid leaves behind.
	while _path.size() > 1 and (_flat(_path[0]) < 0.5 or city.clear_walk(global_position, _path[1])):
		_path.remove_at(0)
	if _path.is_empty():
		_stop(delta)
		body.play("Idle", 0.2)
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
	if pace > 4.6:
		body.play("Sprint", 0.2, pace / 6.6)
	elif pace > 2.4:
		body.play("Jog_Fwd", 0.2, pace / 4.0)
	elif pace > 0.3:
		body.play("Walk_Formal" if who["look"] == "agent" else "Walk", 0.25, pace / 1.35)
	else:
		body.play("Idle", 0.25)
	_step += pace * delta
	if _step > (2.2 if pace > 4.6 else 1.5):
		_step = 0.0
		sound.emit("step", global_position)
