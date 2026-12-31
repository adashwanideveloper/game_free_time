## The one who stayed awake: run, sneak, roll, hide, and fight with whatever the city has to offer.
extends CharacterBody3D

signal hurt(from: Vector3)
signal caught
signal struck(foe: Node3D, heavy: bool, result: String)
signal sound(name: String)
signal fired(from: Vector3, to: Vector3, hit: Node3D)
signal hurled(from: Vector3, velocity: Vector3, id: String)
signal silenced(foe: Node3D)  ## taken from behind

const Body := preload("res://scripts/body.gd")
const Controls := preload("res://scripts/controls.gd")
const Arms := preload("res://scripts/arms.gd")

const WALK := 1.7
const JOG := 4.2
const SPRINT := 6.7
const CROUCH := 1.9
const STAND := 1.75
const LOW := 1.1
var controls: Controls
var camera: Node3D
var body: Body
var foes: Array = []  ## everyone who can be hit
var arms := Arms.new()
var health := 100.0
var stamina := 100.0
var harm := 1.0
var state := "move"  ## move, air, roll, punch, throw, hit, hidden, busy, down
var crouching := false
var sprinting := false
var hide_spot := {}
var last_hidden := 0.0  ## seconds since climbing in
var invulnerable := 0.0
var wanted := 0.0  ## seconds the police keep looking for you
var light_on := false
var aiming := false
var _aimed := 0.0  ## keeps the gun up for a moment after a shot
var _trigger := false
var _cool := 0.0
var _reloading := 0.0
var _random := RandomNumberGenerator.new()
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
	wanted = 0.0
	_put_away()
	body.carry(arms.current)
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


func is_armed() -> bool:
	return arms.current != "fists"


func is_raised() -> bool:
	return (aiming or _aimed > 0.0 or _trigger) and arms.kind() in ["gun", "rocket"] and state in ["move", "air"]


func _put_away() -> void:
	aiming = false
	_aimed = 0.0
	_trigger = false
	_reloading = 0.0


func take_up(id: String) -> void:
	arms.current = id
	_put_away()
	body.carry(id)
	_cool = 0.3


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
	wanted = maxf(0.0, wanted - delta)
	if _since_hurt > 12.0 and state != "down":
		health = move_toward(health, maxf(health, 30.0), delta * 3.0)
	_handle(delta)
	match state:
		"move":
			_move(delta)
		"air":
			_air(delta)
		"roll":
			_roll(delta)
		"punch":
			_punch(delta)
		"throw":
			_throw(delta)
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
	var raised := is_raised()
	sprinting = controls.wants_sprint() and wish.length() > 0.3 and not crouching and not _winded and not raised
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
	var top := SPRINT if sprinting else (CROUCH if crouching else (2.6 if raised else JOG))
	var goal := wish * top
	var grip := 22.0 if wish.length() > 0.1 else 26.0
	velocity.x = move_toward(velocity.x, goal.x, grip * delta)
	velocity.z = move_toward(velocity.z, goal.z, grip * delta)
	var pace := Vector2(velocity.x, velocity.z).length()
	var back := 1.0
	if raised:
		# The chest follows the gun; the legs go where they are told, backwards if need be.
		var ahead := Basis(Vector3.UP, camera.yaw) * Vector3.FORWARD
		var way := velocity * Vector3(1, 0, 1)
		var angle := ahead.signed_angle_to(way, Vector3.UP) if pace > 0.4 else 0.0
		if absf(angle) > 1.75:
			back = -1.0
			angle = wrapf(angle + PI, -PI, PI)
		_direction = ahead.rotated(Vector3.UP, clampf(angle, -0.9, 0.9))
	elif wish.length() > 0.1:
		_direction = wish.normalized()
	if raised and not crouching and pace > 0.3:
		body.play("Walk", 0.2, back * pace / 1.35)
	elif crouching:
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
	elif arms.kind() == "melee" and controls.consume("attack"):
		if _silence():
			return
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
	var move: Dictionary = arms.info()["moves"][_combo]
	body.swing(move["clip"], move["hit"])
	sound.emit("swoosh_heavy" if is_armed() or _combo == 2 else "swoosh")


func _nearest(reach: float) -> Node3D:
	var best: Node3D = null
	for hunter: Node3D in foes:
		var gap := global_position.distance_to(hunter.global_position)
		if hunter.is_active() and gap < reach:
			best = hunter
			reach = gap
	return best


func _punch(delta: float) -> void:
	var moves: Array = arms.info()["moves"]
	var move: Dictionary = moves[_combo % moves.size()]
	var heavy: bool = _combo == moves.size() - 1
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
		for foe: Node3D in foes:
			var to := foe.global_position - global_position
			if foe.is_active() and to.length() < float(arms.info()["reach"]) and to.normalized().dot(_direction) > 0.4:
				var result: String = foe.take_hit(move["damage"], global_position, heavy, "melee", arms.current)
				struck.emit(foe, heavy, result)
				if result == "block" and not is_armed():
					# Bare hands on a guard: that hurts you more.
					_begin("move")
					return
	if _time >= move["time"]:
		if _queued:
			_combo = (_combo + 1) % moves.size()
			_swing()
		else:
			_begin("move")


## From behind, on someone who has not noticed: over before it starts.
func _silence() -> bool:
	if not crouching:
		return false
	var foe := _nearest(1.9)
	if foe == null or not foe.unaware():
		return false
	_direction = ((foe.global_position - global_position) * Vector3(1, 0, 1)).normalized()
	if foe._facing.dot(_direction) < 0.2:
		return false
	_begin("busy")
	_after = Callable()
	body.play("Melee_Hook" if not is_armed() else "Sword_Attack", 0.08, 1.4, 0.0, true)
	foe.take_hit(999.0, global_position, true, "melee", "silent")
	silenced.emit(foe)
	return true


# --- Guns -------------------------------------------------------------------------------------

func _handle(delta: float) -> void:
	_cool = maxf(0.0, _cool - delta)
	_aimed = maxf(0.0, _aimed - delta)
	if state in ["down", "hidden"]:
		return
	if controls.consume("swap") and state == "move":
		var before := arms.current
		arms.next()
		if arms.current != before:
			take_up(arms.current)
			sound.emit("reload" if arms.is_ranged() else "swoosh")
	if controls.consume("aim"):
		aiming = not aiming and arms.is_ranged()
	if _reloading > 0.0:
		_reloading -= delta
		if _reloading <= 0.0:
			arms.reload()
	if arms.kind() == "melee":
		return
	if controls.consume("reload"):
		_load()
	if state in ["move", "air"] and controls.consume("attack"):
		_trigger = true
	if arms.kind() == "throw":
		if _trigger and _cool <= 0.0 and state == "move":
			_trigger = false
			if arms.use_round():
				_begin("throw")
				_direction = Basis(Vector3.UP, camera.yaw) * Vector3.FORWARD
				body.swing("OverhandThrow", 0.38)
				sound.emit("pin")
			else:
				sound.emit("empty")
		return
	var rig := body.rig
	rig.raised = is_raised()
	if rig.raised:
		rig.aim = camera.forward()
		if state == "move" and not _trigger and _aimed <= 0.0 and not aiming:
			rig.raised = false
	if _trigger and _cool <= 0.0 and _reloading <= 0.0 and rig.ready_to_fire > 0.9:
		_trigger = false
		if arms.use_round():
			_fire()
		else:
			sound.emit("empty")
			_load()


func _load() -> void:
	if _reloading <= 0.0 and arms.can_reload():
		_reloading = float(arms.info()["reload"])
		if body.rig:
			body.rig.loading = _reloading
		if _reloading <= 0.0:
			arms.reload()
		else:
			sound.emit("bolt" if arms.current == "rifle" else "reload")


func _fire() -> void:
	var gun := arms.info()
	_cool = float(gun["rate"])
	_aimed = 1.6
	wanted = maxf(wanted, 14.0)
	var eye: Vector3 = camera.eye()
	var way: Vector3 = camera.forward()
	var space := get_world_3d().direct_space_state
	var goal := eye + way * 90.0
	var seen := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye + way * 1.2, goal, 1 | 4, [get_rid()]))
	if not seen.is_empty():
		goal = seen["position"]
	var helped := _help(eye, way)
	if helped != Vector3.ZERO and (seen.is_empty() or not (seen["collider"] in foes)):
		goal = helped
	var from := body.rig.muzzle()
	body.rig.recoil()
	camera.pitch = minf(0.5, camera.pitch + float(gun["kick"]))
	if arms.kind() == "rocket":
		hurled.emit(from, (goal - from).normalized() * 34.0, "launcher")
		return
	var spread := float(gun["spread"]) * (0.4 if aiming else 1.0) * from.distance_to(goal)
	goal += Vector3(_random.randf_range(-1, 1), _random.randf_range(-1, 1), _random.randf_range(-1, 1)) * spread
	# From the chest, so a barrel poking through a wall gains nothing.
	var chest := global_position + Vector3(0, 0.8 if crouching else 1.4, 0)
	var line := (goal - chest).normalized()
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, chest + line * 95.0, 1 | 4, [get_rid()]))
	var end: Vector3 = hit.get("position", chest + line * 95.0)
	var foe: Node3D = hit["collider"] if not hit.is_empty() and hit["collider"] in foes else null
	if foe:
		var head: bool = end.y - foe.global_position.y > 1.52
		foe.take_hit(float(gun["damage"]) * (2.0 if head else 1.0), global_position, arms.current == "rifle" or head, "gun", arms.current)
	fired.emit(from, end, foe)
	if int(arms.loaded[arms.current]) == 0:
		_load.call_deferred()


## Thumbs are not mice: a shot close to someone goes to them.
func _help(eye: Vector3, way: Vector3) -> Vector3:
	var best := cos(deg_to_rad(3.0 if aiming else 9.0))
	var goal := Vector3.ZERO
	for foe: Node3D in foes:
		if not foe.is_active():
			continue
		var chest := foe.global_position + Vector3(0, 1.15, 0)
		var to := chest - eye
		if to.length() < 60.0 and to.normalized().dot(way) > best:
			if get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, chest, 1)).is_empty():
				best = to.normalized().dot(way)
				goal = chest
	return goal


func _throw(delta: float) -> void:
	body.swing_at(_time)
	_slow(delta, 14.0)
	if not _landed and _time >= 0.38:
		_landed = true
		wanted = maxf(wanted, 20.0)
		var way: Vector3 = camera.forward()
		hurled.emit(global_position + Vector3(0, 1.6, 0) + _direction * 0.4, Vector3(way.x, maxf(way.y, -0.4) + 0.32, way.z).normalized() * 15.0, "grenade")
		_cool = 1.0
		arms.reload()
	if _time > 0.8:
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
	_put_away()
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
	_put_away()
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
	_put_away()
	_begin("busy")
	body.play(clip, 0.12, 1.0, 1.0, true)
