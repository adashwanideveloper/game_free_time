## What walks in the dead hour.
## The Hollow are the missing people: slow, many, and quick over the last few steps.
## The Mourner moves only while nobody looks at her.
## The Keeper has a clock for a face, and does not stop.
extends "res://scripts/walker.gd"

signal went_down(creature: Node3D)
signal woke(creature: Node3D)

const KINDS := {
	"hollow": {"name": "THE HOLLOW", "health": 90.0, "walk": 1.6, "run": 7.1, "damage": 20.0, "reach": 1.6},
	"mourner": {"name": "THE MOURNER", "health": 200.0, "walk": 6.4, "run": 7.6, "damage": 45.0, "reach": 1.35},
	"keeper": {"name": "THE KEEPER", "health": 1500.0, "walk": 2.5, "run": 3.5, "damage": 55.0, "reach": 2.2},
}

var kind := "hollow"
var who := {}
var camera: Camera3D
var full := 90.0
var mortal := true  ## the Keeper only dies when the story lets him
var last_known := Vector3.ZERO
var _goal := Vector3.INF
var _cooldown := 0.0
var _landed := false
var _stagger := 0.0
var _voice := 3.0
var _frozen := false
var _lost := 0.0


func setup(of: String) -> void:
	kind = of
	who = KINDS[of]
	build(of, {"hollow": 1.0, "mourner": 1.08, "keeper": 1.22}[of])


func arrive(at: Vector3, toughness := 1.0) -> void:
	appear(at)
	full = float(who["health"]) * toughness
	health = full
	_cooldown = 0.0
	_stagger = 0.0
	_lost = 0.0
	_voice = _random.randf_range(1.0, 6.0)
	_facing = _to(target.global_position)
	_go_to("wander")


## The watch has chimed.
func alert(at: Vector3, _certain := true) -> void:
	last_known = at
	if state == "wander":
		_go_to("hunt")


func is_chasing() -> bool:
	return state in ["hunt", "strike", "lunge"] and gap() < 18.0


func is_open() -> bool:
	return true


func unaware() -> bool:
	return state == "wander" and kind == "hollow"


func _go_to(next: String) -> void:
	state = next
	_time = 0.0
	_landed = false
	_goal = Vector3.INF


func _gait(pace: float) -> void:
	match kind:
		"hollow":
			if pace > 3.0:
				body.play("Sprint", 0.15, pace / 6.0)
			elif pace > 0.2:
				body.play("Zombie_Walk_Fwd", 0.3, pace / 0.9)
			else:
				body.play("Zombie_Idle", 0.3)
		"mourner":
			body.play("Walk_Carry" if pace > 0.2 else "Idle_Torch", 0.2, pace / 1.4)
		_:
			body.play("Walk_Formal" if pace > 0.2 else "Idle", 0.3, pace / 1.5)


func _physics_process(delta: float) -> void:
	_time += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	_voice -= delta
	if _voice <= 0.0 and is_active() and not _frozen:
		_voice = _random.randf_range(4.0, 11.0) if kind == "hollow" else _random.randf_range(7.0, 14.0)
		sound.emit("tick" if kind == "keeper" else "moan", global_position)
	match state:
		"wander":
			_wander(delta)
		"hunt":
			_hunt(delta)
		"lunge":
			_travel(target.global_position, who["run"], delta)
			if _reaches():
				_begin_strike()
			elif _time > 2.6 or target.is_hidden():
				_cooldown = 1.2
				_go_to("hunt")
		"strike":
			_strike(delta)
		"hit":
			_stop(delta)
			if _time > (0.4 if kind == "hollow" else 0.7) + _stagger:
				_stagger = 0.0
				_go_to("hunt")
		"down":
			_stop(delta)
	if kind == "mourner" and is_active():
		_freeze(_watched())
	finish_step(delta)
	if kind == "mourner" and _frozen:
		velocity = Vector3.ZERO


func _reaches() -> bool:
	return gap() < float(who["reach"]) and not target.is_hidden() and sees_past_walls(global_position + Vector3(0, 1.2, 0), target.global_position + Vector3(0, 0.8, 0))


func _begin_strike() -> void:
	_go_to("strike")
	_facing = _to(target.global_position)
	match kind:
		"hollow":
			body.play("Zombie_Scratch", 0.08, 1.0, 1.0, true)
		"mourner":
			body.play("Push", 0.05, 1.0, 0.6, true)
			sound.emit("shriek", global_position)
		"keeper":
			body.swing("Melee_Hook", 0.62)
			sound.emit("swoosh_heavy", global_position)


func _wander(delta: float) -> void:
	# They feel footsteps, and light.
	var near: float = maxf(target.loudness() * 1.5, 13.0 if target.light_on else 6.5)
	if kind != "hollow" or (gap() < near and not target.is_hidden()):
		last_known = target.global_position
		_go_to("hunt")
		woke.emit(self)
		sound.emit("moan", global_position)
		return
	if _goal == Vector3.INF or _flat(_goal) < 1.4 or _time > 20.0:
		_time = 0.0
		_goal = city.open_place(global_position + Vector3(_random.randf_range(-12, 12), 0, _random.randf_range(-12, 12)))
	_travel(_goal, 0.8, delta)


func _hunt(delta: float) -> void:
	if target.is_down():
		_stop(delta)
		_gait(0.0)
		return
	if target.is_hidden():
		# The dead cannot smell a closed door, but the Keeper knows.
		if kind == "keeper" and _flat(target.hide_spot["front"]) < 1.6:
			target.leave()
			return
		_lost += delta
		if _lost > 5.0 and kind == "hollow":
			_lost = 0.0
			_go_to("wander")
			return
	else:
		_lost = 0.0
		last_known = target.global_position
	if _reaches() and _cooldown <= 0.0:
		_begin_strike()
		return
	if kind == "hollow" and gap() < (9.0 if target.sprinting else 6.5) and _cooldown <= 0.0 and not target.is_hidden() and city.clear_walk(global_position, target.global_position):
		sound.emit("moan", global_position)
		_go_to("lunge")
		return
	if kind == "keeper" and gap() > 34.0 and _cooldown <= 0.0:
		# He is simply there, at the next corner.
		_cooldown = 6.0
		var ahead: Vector3 = target.global_position + Vector3(_random.randf_range(-1, 1), 0, _random.randf_range(-1, 1)).normalized() * 19.0
		global_position = city.open_place(ahead.clamp(Vector3.ONE * -110.0, Vector3.ONE * 110.0)) + Vector3(0, 0.05, 0)
		_path.clear()
		sound.emit("toll", global_position)
	var goal := last_known
	if target.is_hidden() and kind == "keeper":
		goal = target.hide_spot["front"]
	if _flat(goal) < 0.8:
		_stop(delta)
		_gait(0.0)
	else:
		_travel(goal, who["run"] if kind != "hollow" and gap() > 12.0 else who["walk"] * _haste(), delta)


## Running wakes something in them: the louder the steps, the faster they come.
func _haste() -> float:
	if kind != "hollow":
		return 1.0
	return 2.6 if target.sprinting and gap() < 24.0 else 1.6


func _strike(delta: float) -> void:
	var lands: float = {"hollow": 0.34, "mourner": 0.16, "keeper": 0.62}[kind]
	body.swing_at(_time)
	_stop(delta)
	if _time < lands - 0.08:
		_facing = _to(target.global_position)
		if kind == "hollow" and gap() > 1.0:
			# Falls on whoever is running, instead of stopping to swing.
			var speed := 6.4 if target.velocity.length() > 4.0 else 2.6
			velocity.x = _facing.x * speed
			velocity.z = _facing.z * speed
	if not _landed and _time >= lands:
		_landed = true
		if hits_player(float(who["reach"]) + 0.45, who["damage"], 0.4):
			sound.emit("hit_heavy" if kind == "keeper" else "hit_flesh", global_position)
		if kind == "mourner":
			# One touch, then she is somewhere else.
			_vanish(26.0)
			return
	if _time > lands + (0.75 if kind == "hollow" else 0.65):
		_cooldown = _random.randf_range(0.5, 1.4)
		_go_to("hunt")


func _vanish(far: float) -> void:
	var angle := _random.randf() * TAU
	global_position = city.open_place((target.global_position + Vector3(cos(angle), 0, sin(angle)) * far).clamp(Vector3.ONE * -110.0, Vector3.ONE * 110.0)) + Vector3(0, 0.05, 0)
	_path.clear()
	_cooldown = 3.0
	_go_to("hunt")


## Is she on the screen, with nothing in between?
func _watched() -> bool:
	if camera == null or target.is_hidden():
		return false
	var chest := global_position + Vector3(0, 1.3, 0)
	var to := chest - camera.global_position
	return to.length() < 45.0 and to.normalized().dot(-camera.global_basis.z) > 0.72 and sees_past_walls(camera.global_position, chest)


func _freeze(still: bool) -> void:
	if still:
		velocity = Vector3.ZERO
	if still == _frozen:
		return
	_frozen = still
	# A statue: she stops between one frame and the next.
	body.player.active = not still
	set_physics_process(true)
	if still and gap() < 12.0:
		sound.emit("whisper", global_position)


func _travel(to: Vector3, speed: float, delta: float) -> void:
	if _frozen:
		_stop(1.0)
		return
	super(to, speed, delta)


func take_hit(amount: float, from: Vector3, heavy: bool, how := "melee", _weapon := "fists") -> String:
	if not is_active():
		return ""
	last_known = from
	if kind == "keeper" and not mortal:
		# He can be slowed, not stopped.
		_stagger = minf(_stagger + amount / 90.0, 3.0)
		if _stagger > 1.0 and state != "hit":
			_go_to("hit")
			body.play("Hit_Knockback", 0.08, 0.6, 0.0, true)
		return "block"
	health -= amount
	if health <= 0.0:
		state = "down"
		_time = 0.0
		_frozen = false
		body.player.active = true
		body.play("Death01", 0.1, 1.0 if kind != "keeper" else 0.6)
		sound.emit("death_hollow", global_position)
		went_down.emit(self)
	elif kind == "mourner":
		if health < full * 0.5 and not _landed:
			full *= 0.5
			sound.emit("shriek", global_position)
			_vanish(30.0)
	elif kind == "hollow" and (heavy or how != "melee" or _random.randf() < 0.5):
		_go_to("hit")
		body.play("Hit_Knockback" if heavy or how != "melee" else "Hit_Chest", 0.05, 1.0, 0.0, true)
	elif kind == "keeper":
		_stagger += amount / 400.0
		if _stagger > 0.6 and state != "hit":
			_stagger = 0.4
			_go_to("hit")
			body.play("Hit_Chest", 0.08, 0.8, 0.0, true)
	return "hit"
