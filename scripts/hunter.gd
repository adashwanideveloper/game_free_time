## The Vesper Group: paid to silence anyone who stays awake. They look, listen, check hiding
## places and call each other, but they never touch anyone while people are watching.
extends "res://scripts/walker.gd"

signal spotted(hunter: Node3D)
signal lost(hunter: Node3D)
signal went_down(hunter: Node3D)
signal fired(from: Vector3, to: Vector3)

const CAST := [
	{"name": "VALE", "look": "agent", "health": 110.0, "run": 6.1, "damage": 15.0, "sight": 38.0, "block": 0.60, "gun": "pistol"},
	{"name": "BRICK", "look": "brute", "health": 190.0, "run": 5.4, "damage": 25.0, "sight": 28.0, "block": 0.45, "weapon": "bat"},
	{"name": "ORLOV", "look": "agent", "health": 120.0, "run": 6.0, "damage": 22.0, "sight": 34.0, "block": 0.65, "weapon": "machete"},
	{"name": "DOZER", "look": "brute", "health": 220.0, "run": 5.2, "damage": 28.0, "sight": 26.0, "block": 0.50, "weapon": "crowbar"},
	{"name": "SABLE", "look": "agent", "health": 105.0, "run": 6.5, "damage": 14.0, "sight": 42.0, "block": 0.70, "gun": "pistol"},
	{"name": "KANE", "look": "brute", "health": 180.0, "run": 5.6, "damage": 27.0, "sight": 32.0, "block": 0.55, "weapon": "bat"},
]
const PATROL := 1.75
const REACH := 1.75
const OUT_COLD := 25.0
const SHADOW := 7.0  ## how far behind they walk while people are about

var who := {}
var weather: RefCounted
var crowd: Node  ## knows who is watching
var last_known := Vector3.ZERO
var exact := false  ## told, not guessed
var dead := false  ## not getting up again
var _unseen := 0.0
var _goal := Vector3.INF
var _cooldown := 0.0
var _landed := false
var _checks: Array = []
var _checking := {}
var _look := 0.0
var _sees := false
var _alone := 0.0
var _strike_at := 0.44
var _shots := 0


func setup(index: int) -> void:
	who = CAST[index % CAST.size()]
	build(who["look"], 1.07 if who["look"] == "brute" else 1.0)
	_random.seed = index * 77 + 5
	var arm: String = who.get("gun", who.get("weapon", "fists"))
	body.carry(arm)


func arrive(at: Vector3) -> void:
	appear(at)
	health = who["health"]
	dead = false
	_go_to("patrol")


## Told where to look.
func alert(at: Vector3, certain: bool) -> void:
	if not is_active() or state in ["chase", "strike", "hit", "block", "shoot", "shadow", "flee"]:
		return
	last_known = at
	exact = certain
	_go_to("hunt")


## Someone with a badge is here.
func run_off() -> void:
	if is_active():
		_go_to("flee")


func is_chasing() -> bool:
	return state in ["chase", "strike", "shoot", "block"]


## Too busy with a blow of his own to stop yours.
func is_open() -> bool:
	return state == "hit" or (state == "strike" and _landed) or awareness < 0.5


func unaware() -> bool:
	return is_active() and awareness < 0.6 and state in ["patrol", "search", "hunt", "check"]


func _go_to(next: String) -> void:
	state = next
	_time = 0.0
	_landed = false
	_goal = Vector3.INF
	if body.rig:
		body.rig.raised = next == "shoot"
	if next == "search":
		_checks = city.hides.filter(func(h: Dictionary) -> bool: return h["position"].distance_to(last_known) < (7.0 if exact else 11.0))
		_checks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["position"].distance_to(last_known) < b["position"].distance_to(last_known))
		_checks = _checks.slice(0, 3)


func _physics_process(delta: float) -> void:
	_time += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	if state != "down" and state != "flee":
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
		"shadow":
			_shadow(delta)
		"shoot":
			_shoot(delta)
		"search":
			_search(delta)
		"check":
			_check(delta)
		"strike":
			_strike(delta)
		"block":
			_stop(delta)
			_facing = _to(target.global_position)
			if _time > 0.34:
				# The answer comes straight away.
				_cooldown = 0.0
				_go_to("chase")
				if gap() < REACH + 0.3:
					_begin_strike(0.30)
		"hit":
			_stop(delta)
			if _time > 0.5:
				_go_to("chase")
		"flee":
			if _goal == Vector3.INF:
				_goal = city.away_from(target.global_position, 80.0, _random)
			_travel(_goal, 6.4, delta)
			if _flat(_goal) < 2.0 or _time > 30.0:
				arrive(global_position)
		"down":
			_stop(delta)
			if _time > OUT_COLD and not dead:
				health = who["health"] * 0.7
				last_known = global_position
				_go_to("search")
	finish_step(delta)


func _gait(pace: float) -> void:
	if pace > 0.3 and pace <= 2.4 and who["look"] == "agent":
		body.play("Walk_Formal", 0.25, pace / 1.35)
	else:
		super(pace)


# --- Senses -----------------------------------------------------------------------------------

func _sense(delta: float) -> void:
	_look -= delta
	if _look <= 0.0:
		_look = 0.12
		_sees = _can_see()
	var far := gap()
	if _sees:
		_unseen = 0.0
		awareness = minf(1.0, awareness + delta * lerpf(5.0, 0.6, clampf(far / float(who["sight"]), 0.0, 1.0)))
	else:
		_unseen += delta
		awareness = maxf(0.0, awareness - delta * 0.2)
		if far < target.loudness() * weather.hearing() and state in ["patrol", "search", "check"]:
			awareness = minf(0.9, awareness + delta * 1.1)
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
	if not is_chasing() and state != "shadow":
		far *= lerpf(0.42, 1.0, city.brightness(target.global_position)) * (0.55 if target.crouching else 1.0)
		if Vector3(to.x, 0, to.z).normalized().dot(_facing) < 0.42 and to.length() > 1.8:
			return false
	return to.length() <= far and sees_past_walls(eye, eye + to)


# --- What to do about it ------------------------------------------------------------------------

func _patrol(delta: float) -> void:
	if _goal == Vector3.INF or _flat(_goal) < 1.6 or _time > 40.0:
		_time = 0.0
		var near := target.global_position + Vector3(_random.randf_range(-48, 48), 0, _random.randf_range(-48, 48))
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
	elif _unseen > 6.0 or _flat(last_known) < 1.2:
		exact = false
		_go_to("search")
		lost.emit(self)
		return
	if crowd.watched(target.global_position):
		_go_to("shadow")
		return
	var far := gap()
	if who.has("gun") and _sees and _cooldown <= 0.0 and far > 3.2 and far < 24.0:
		_shots = _random.randi_range(1, 3)
		_go_to("shoot")
		return
	if far < REACH and _sees:
		_facing = _to(target.global_position)
		if _cooldown <= 0.0 and not _crowded():
			_begin_strike(0.44)
		else:
			# Waiting for an opening: circle, never stand in a row.
			var side := _facing.cross(Vector3.UP) * (1.0 if get_instance_id() % 2 else -1.0)
			velocity.x = side.x * 1.2
			velocity.z = side.z * 1.2
			body.play("Walk", 0.25, 0.9)
		return
	_travel(_flank(), who["run"], delta)


## Each comes from another side, so there is always one behind you.
func _flank() -> Vector3:
	if _unseen > 0.5 or gap() < 2.6 or gap() > 12.0:
		return last_known
	var pack := others.filter(func(o: Node) -> bool: return o.is_active() and o.is_chasing())
	if pack.size() < 2:
		return last_known
	var angle := TAU * pack.find(self) / pack.size()
	var to := city.open_place(last_known + Vector3(cos(angle), 0, sin(angle)) * 1.6) as Vector3
	return to if city.clear_walk(to, last_known) else last_known


func _begin_strike(after: float) -> void:
	_go_to("strike")
	_strike_at = after
	var clip := "Melee_Hook" if _random.randf() < 0.4 else "Punch_Cross"
	if who.has("weapon"):
		clip = ["Sword_Regular_A", "Sword_Regular_B"][_random.randi() % 2]
	body.swing(clip, after)
	sound.emit("swoosh", global_position)


## Never more than two blows at once: more would be a wall, not a fight.
func _crowded() -> bool:
	return others.filter(func(o: Node) -> bool: return o != self and o.state == "strike").size() >= 2


## People are about. Smile, keep up, wait.
func _shadow(delta: float) -> void:
	if target.is_hidden() or target.is_down() or _unseen > 9.0:
		exact = false
		_go_to("search")
		lost.emit(self)
		return
	if _unseen < 0.8:
		last_known = target.global_position
	_alone = 0.0 if crowd.watched(target.global_position) else _alone + delta
	if _alone > 1.1:
		_alone = 0.0
		_cooldown = 0.4
		_go_to("chase")
		return
	if gap() < SHADOW and _sees:
		_stop(delta)
		_facing = _to(target.global_position)
		body.play("Idle_FoldArms" if who["look"] == "brute" else "Idle_TalkingPhone", 0.4)
	else:
		_travel(last_known, 5.2 if gap() > 15.0 else 2.0, delta)


func _shoot(delta: float) -> void:
	_stop(delta)
	_facing = _to(target.global_position)
	body.play("Idle", 0.2)
	var chest: Vector3 = target.global_position + Vector3(0, 0.7 if target.crouching else 1.2, 0)
	body.rig.aim = (chest - global_position - Vector3(0, 1.45, 0)).normalized()
	if not _sees or crowd.watched(target.global_position):
		_cooldown = 0.6
		_go_to("chase")
	elif _time > 0.85:
		_time = 0.45
		_shots -= 1
		body.rig.recoil()
		var from := body.rig.muzzle()
		# Harder to hit when far away, running or rolling.
		var chance := clampf(1.05 - gap() * 0.03, 0.25, 0.85) * (0.55 if target.velocity.length() > 5.0 else 1.0)
		var hit := _random.randf() < chance
		var to := chest + (Vector3.ZERO if hit else Vector3(_random.randf_range(-1, 1), _random.randf_range(-0.2, 0.8), _random.randf_range(-1, 1)).normalized() * 0.9)
		fired.emit(from, to)
		sound.emit("shot_pistol", global_position)
		if hit:
			target.take_hit(who["damage"], global_position)
		if _shots <= 0:
			_cooldown = _random.randf_range(2.0, 3.6)
			_go_to("chase")


func _strike(delta: float) -> void:
	body.swing_at(_time)
	_stop(delta)
	if _time < _strike_at - 0.12:
		_facing = _to(target.global_position)
		if gap() > 1.2:
			velocity = _facing * (6.0 if target.velocity.length() > 4.0 else 2.4)
	if not _landed and _time >= _strike_at:
		_landed = true
		if hits_player(REACH + 0.4, who["damage"]):
			sound.emit("hit_blade" if who.get("weapon", "") == "machete" else "hit_heavy", global_position)
	if _time > _strike_at + 0.48:
		_cooldown = _random.randf_range(0.35, 0.9)
		_go_to("chase")


func _search(delta: float) -> void:
	if not _checks.is_empty():
		_checking = _checks.pop_front()
		state = "check"
		_time = 0.0
		return
	if _time > 16.0:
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
				target.take_hit(30.0, global_position - _facing)
				awareness = 1.0
				_unseen = 0.0
				last_known = target.global_position
				_cooldown = 0.8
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


## `kind` is melee, gun, rocket or throw. Returns "hit", "block" or "".
func take_hit(amount: float, from: Vector3, heavy: bool, kind := "melee", weapon := "fists") -> String:
	if not is_active():
		return ""
	var open := is_open()
	awareness = 1.0
	last_known = from
	_unseen = 0.0
	if kind == "melee" and not open and state != "block" and _to(from).dot(_facing) > 0.1:
		if _random.randf() < float(who["block"]) * (1.0 if weapon == "fists" else 0.55):
			_go_to("block")
			_facing = _to(from)
			body.play("Sword_Block" if who.has("weapon") else "Idle_Shield", 0.06, 1.6, 0.0, true)
			sound.emit("hit", global_position)
			return "block"
	health -= amount
	_facing = _to(from)
	velocity = -_facing * (3.6 if heavy else 1.4)
	if health <= 0.0:
		state = "down"
		_time = 0.0
		# Fists only put him to sleep.
		dead = kind != "melee" or weapon != "fists"
		if body.rig:
			body.rig.raised = false
		body.play("Death01", 0.1)
		sound.emit("thud", global_position)
		if dead:
			sound.emit("death_man", global_position)
		went_down.emit(self)
	elif heavy or kind != "melee" or who["look"] != "brute":
		_go_to("hit")
		body.play("Hit_Knockback" if heavy else "Hit_Chest", 0.05, 1.0, 0.0, true)
	return "hit"
