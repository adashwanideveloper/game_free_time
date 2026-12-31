## The hunted: run, sneak, roll, hide and, when there is no way out, fight.
extends CharacterBody3D

signal hurt(from: Vector3)
signal caught
signal struck(hunter: Node3D, heavy: bool)
signal sound(name: String)

const Body := preload("res://scripts/body.gd")
const Controls := preload("res://scripts/controls.gd")

const WALK := 1.7
const JOG := 4.2
const SPRINT := 6.7
const CROUCH := 1.9
const STAND := 1.75
const LOW := 1.1
const PUNCHES := [
	{"clip": "Punch_Jab", "time": 0.42, "hit": 0.17, "damage": 13.0},
	{"clip": "Punch_Cross", "time": 0.46, "hit": 0.18, "damage": 15.0},
	{"clip": "Melee_Hook", "time": 0.62, "hit": 0.25, "damage": 26.0},
]

var controls: Controls
var camera: Node3D
var body: Body
var hunters: Array = []
var health := 100.0
var stamina := 100.0
var harm := 1.0
var state := "move"  ## move, air, roll, punch, hit, hidden, busy, down
var crouching := false
var sprinting := false
var hide_spot := {}
var last_hidden := 0.0  ## seconds since climbing in
var invulnerable := 0.0
var _time := 0.0
var _combo := 0
var _landed := false
var _queued := false
var _winded := false
var _direction := Vector3.FORWARD
var _shape: CollisionShape3D
var _step := 0.0
var _after: Callable
var _since_hurt := 99.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 8
	_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	_shape.shape = capsule
	add_child(_shape)
	_set_height(STAND)
	body = Body.new()
	add_child(body)
	body.setup("runner")


func _set_height(tall: float) -> void:
	_shape.shape.height = tall
	_shape.position.y = tall * 0.5


func reset(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	health = 100.0
	stamina = 100.0
	hide_spot = {}
	crouching = false
	body.visible = true
	_shape.disabled = false  # the last run may have ended in a hiding place
	_set_height(STAND)
	_begin("move")
	body.play("Idle", 0.0)


func is_down() -> bool:
	return state == "down"


func is_hidden() -> bool:
	return state == "hidden"


## How far the noise of the feet carries, in metres.
func loudness() -> float:
	if state == "hidden" or state == "down":
		return 0.0
	var pace := Vector2(velocity.x, velocity.z).length()
	if crouching or pace < 0.5:
		return 0.0
	return 17.0 if pace > 5.4 else (8.0 if pace > 2.4 else 3.0)


func _begin(next: String) -> void:
	state = next
	_time = 0.0
	_landed = false


func _wished() -> Vector3:
	var wish := Basis(Vector3.UP, camera.yaw) * Vector3(controls.move.x, 0, controls.move.y)
	return wish.limit_length(1.0)


func _physics_process(delta: float) -> void:
	_time += delta
	_since_hurt += delta
	invulnerable = maxf(0.0, invulnerable - delta)
	if _since_hurt > 8.0 and state != "down":
		health = move_toward(health, maxf(health, 45.0), delta * 4.0)
	match state:
		"move":
			_move(delta)
		"air":
			_air(delta)
		"roll":
			_roll(delta)
		"punch":
			_punch(delta)
		"hit":
			_slow(delta, 9.0)
			if _time > 0.36:
				_begin("move")
		"busy":
			_slow(delta, 20.0)
			if _time > 0.8:
				_begin("move")
				if _after.is_valid():
					_after.call()
		"hidden":
			last_hidden += delta
			stamina = minf(100.0, stamina + delta * 14.0)
			velocity = Vector3.ZERO
			return
		"down":
			_slow(delta, 6.0)
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	move_and_slide()
	body.rotation.y = lerp_angle(body.rotation.y, atan2(-_direction.x, -_direction.z), minf(1.0, delta * 13.0))


func _slow(delta: float, rate: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, rate * delta)
	velocity.z = move_toward(velocity.z, 0.0, rate * delta)


func _move(delta: float) -> void:
	var wish := _wished()
	sprinting = controls.wants_sprint() and wish.length() > 0.3 and not crouching and not _winded
	if controls.consume("crouch"):
		if crouching and _roof_above():
			pass
		else:
			crouching = not crouching
			_set_height(LOW if crouching else STAND)
	if sprinting:
		stamina -= delta * 11.0
		if stamina <= 0.0:
			_winded = true
	else:
		stamina = minf(100.0, stamina + delta * (16.0 if wish.length() < 0.3 else 9.0))
		if stamina > 28.0:
			_winded = false
	var top := SPRINT if sprinting else (CROUCH if crouching else JOG)
	var goal := wish * top
	var grip := 22.0 if wish.length() > 0.1 else 26.0
	velocity.x = move_toward(velocity.x, goal.x, grip * delta)
	velocity.z = move_toward(velocity.z, goal.z, grip * delta)
	var pace := Vector2(velocity.x, velocity.z).length()
	if wish.length() > 0.1:
		_direction = wish.normalized()
	if crouching:
		body.play("Crouch_Fwd" if pace > 0.3 else "Crouch_Idle", 0.2, maxf(0.5, pace / 1.3) if pace > 0.3 else 1.0)
	elif pace > 5.2:
		body.play("Sprint", 0.18, pace / 6.6)
	elif pace > 2.3:
		body.play("Jog_Fwd", 0.18, pace / 4.0)
	elif pace > 0.3:
		body.play("Walk", 0.2, pace / 1.35)
	else:
		body.play("Idle", 0.25)
	if pace > 0.6:
		_step += pace * delta
		if _step > (2.2 if sprinting else 1.6):
			_step = 0.0
			if not crouching:
				sound.emit("step")

	if not is_on_floor():
		_begin("air")
		return
	if controls.consume("dodge") and stamina > 8.0:
		stamina -= 14.0
		if wish.length() > 0.1:
			_direction = wish.normalized()
		crouching = false
		invulnerable = 0.42
		_begin("roll")
		body.play("Roll", 0.06, 1.0, 0.72, true)
		sound.emit("swoosh")
	elif controls.consume("attack"):
		crouching = false
		_set_height(STAND)
		_combo = 0
		_swing()
	elif controls.consume("jump") and stamina > 6.0:
		stamina -= 6.0
		crouching = false
		_set_height(STAND)
		velocity.y = 6.1
		_begin("air")
		body.play("NinjaJump_Start", 0.08, 1.8, 0.0, true)
		sound.emit("swoosh")


func _roof_above() -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.6, 0), global_position + Vector3(0, STAND + 0.1, 0), 1)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _air(delta: float) -> void:
	var goal := _wished() * maxf(JOG, Vector2(velocity.x, velocity.z).length())
	velocity.x = move_toward(velocity.x, goal.x, 5.0 * delta)
	velocity.z = move_toward(velocity.z, goal.z, 5.0 * delta)
	if _time > 0.3:
		body.play("NinjaJump_Idle", 0.2)
	if is_on_floor() and _time > 0.12:
		sound.emit("step")
		_begin("move")


func _roll(delta: float) -> void:
	var speed := lerpf(8.2, 3.2, clampf(_time / 0.72, 0.0, 1.0))
	velocity.x = _direction.x * speed
	velocity.z = _direction.z * speed
	_set_height(LOW)
	if _time > 0.60:
		if _roof_above():
			crouching = true
		else:
			_set_height(STAND)
		_begin("move")


func _swing() -> void:
	var near := _nearest(3.2)
	if near:
		_direction = (near.global_position - global_position) * Vector3(1, 0, 1)
		_direction = _direction.normalized()
	elif _wished().length() > 0.1:
		_direction = _wished().normalized()
	_begin("punch")
	_queued = false
	stamina = maxf(0.0, stamina - 5.0)
	body.swing(PUNCHES[_combo]["clip"], PUNCHES[_combo]["hit"])
	sound.emit("swoosh_heavy" if _combo == 2 else "swoosh")


func _nearest(reach: float) -> Node3D:
	var best: Node3D = null
	for hunter: Node3D in hunters:
		var gap := global_position.distance_to(hunter.global_position)
		if hunter.is_active() and gap < reach:
			best = hunter
			reach = gap
	return best


func _punch(delta: float) -> void:
	var move: Dictionary = PUNCHES[_combo]
	body.swing_at(_time)
	var near := _nearest(2.6)
	var push := 2.6 if _time < move["hit"] and (near == null or global_position.distance_to(near.global_position) > 1.05) else 0.0
	velocity.x = move_toward(velocity.x, _direction.x * push, 30 * delta)
	velocity.z = move_toward(velocity.z, _direction.z * push, 30 * delta)
	if controls.consume("attack"):
		_queued = true
	if controls.consume("dodge") and _time > move["hit"] and stamina > 8.0:
		controls.press("dodge")
		_begin("move")
		return
	if not _landed and _time >= move["hit"]:
		_landed = true
		for hunter: Node3D in hunters:
			var to := hunter.global_position - global_position
			if hunter.is_active() and to.length() < 1.75 and to.normalized().dot(_direction) > 0.4:
				hunter.take_hit(move["damage"], global_position, _combo == 2)
				struck.emit(hunter, _combo == 2)
	if _time >= move["time"]:
		if _queued:
			_combo = (_combo + 1) % PUNCHES.size()
			_swing()
		else:
			_begin("move")


func take_hit(amount: float, from: Vector3) -> bool:
	if state == "down" or invulnerable > 0.0:
		return false
	if state == "hidden":
		leave()
	health -= amount * harm
	_since_hurt = 0.0
	hurt.emit(from)
	sound.emit("hurt")
	var away := (global_position - from) * Vector3(1, 0, 1)
	velocity = away.normalized() * 3.4
	if health <= 0.0:
		health = 0.0
		_begin("down")
		body.play("Death01", 0.12)
		caught.emit()
		return true
	invulnerable = 0.45
	_begin("hit")
	body.play("Hit_Head" if amount > 16.0 else "Hit_Chest", 0.05, 1.0, 0.0, true)
	return true


# --- Hiding and helping yourself ------------------------------------------------------------

func hide_in(spot: Dictionary) -> void:
	hide_spot = spot
	last_hidden = 0.0
	velocity = Vector3.ZERO
	_begin("hidden")
	crouching = false
	body.visible = false
	_shape.disabled = true
	global_position = spot["position"]
	sound.emit("lid")


func leave() -> void:
	if state != "hidden":
		return
	var out: Vector3 = hide_spot["front"] - hide_spot["position"]
	global_position = hide_spot["front"] * Vector3(1, 0, 1) + Vector3(0, 0.02, 0)
	_direction = out.normalized()
	body.rotation.y = atan2(-_direction.x, -_direction.z)
	hide_spot = {}
	_shape.disabled = false
	_set_height(STAND)
	body.visible = true
	body.play("Idle", 0.0)
	_begin("move")
	sound.emit("lid")


func busy(clip: String, after: Callable) -> void:
	_after = after
	_begin("busy")
	body.play(clip, 0.12, 1.0, 1.0, true)
