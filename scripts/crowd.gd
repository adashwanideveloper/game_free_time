## The people of the city. A few dozen bodies always near the player stand in for thousands.
## Knows who is watching, who screams and when the police are called.
extends Node3D

signal scream(at: Vector3)
signal called(at: Vector3)  ## someone has rung the police

const Citizen := preload("res://scripts/citizen.gd")
const SIGHT := 15.0  ## how far a witness sees well enough to be feared
const WALK := 21.7  ## pavement, from the middle of a block
const RUMOURS := [
	"My clock loses an hour every night. The shop says nothing is wrong with it.",
	"Do I know you? No... You just look like someone from the posters.",
	"My neighbour's flat is empty. Everyone says nobody ever lived there.",
	"Three in the morning? I am always asleep by then. Always. Funny, isn't it?",
	"I woke up on the stairs again. Standing. With my key in my hand.",
	"The men in black coats? City workers. Don't stare at them.",
	"There is a girl on the poster by the diner. I keep forgetting her name.",
	"They never do anything while people are around. So stay around people.",
	"St. Agnes has been closed for years. But I saw a light in there.",
	"I had two children. I think I had two.",
	"The old man in the clock shop stayed awake once. Once.",
	"If you hear a watch ticking and it isn't yours, walk away.",
	"Go home. And cover the clocks.",
	"The pawn shop sells things nobody remembers owning.",
	"The police took my statement. The next day they had never seen me.",
	"My wife hums a song I have never heard. She says I wrote it.",
	"Something was standing outside my window. It had no hour hand... no. I don't know.",
	"You look tired. Don't sleep. No, do. Do sleep.",
]

var city: Node3D
var player: Node3D
var camera: Camera3D
var people: Array[Citizen] = []
var wanted := 1.0  ## share of the people who are out tonight
var frozen := false:
	set(value):
		frozen = value
var size := 14
var watching := 0  ## witnesses right now
var _random := RandomNumberGenerator.new()
var _check := 0.0
var _place := 0.0
var _call := -1.0
var _called_at := Vector3.ZERO


func setup(count: int) -> void:
	size = count
	while people.size() < count:
		var one := Citizen.new()
		one.crowd = self
		add_child(one)
		one.setup(people.size())
		people.append(one)
	for i in people.size():
		if i >= count:
			people[i].leave()


func clear() -> void:
	frozen = false
	_call = -1.0
	for one in people:
		one.leave()


## Fills the streets at once, for the start of a scene.
func fill() -> void:
	for i in int(size * wanted):
		if people[i].state == "gone":
			_enter(people[i], 5.0)


func update(delta: float) -> void:
	var here := player.global_position
	for one in people:
		one.update(delta, here)
	_check -= delta
	if _check <= 0.0:
		_check = 0.2
		watching = _count(here)
	if _call > 0.0 and not frozen:
		_call -= delta
		if _call <= 0.0:
			called.emit(_called_at)
	_place -= delta
	if _place > 0.0 or frozen:
		return
	_place = 0.25
	var out := 0
	for one in people:
		if one.state == "gone":
			continue
		out += 1
		var far := one.position.distance_to(here)
		if far > 62.0 or (far > 42.0 and not _in_view(one.position)) or out > int(size * wanted) and far > 26.0:
			one.leave()
			out -= 1
	if out < int(size * wanted):
		for i in size:
			if people[i].state == "gone":
				_enter(people[i], 13.0)
				return


func _in_view(at: Vector3) -> bool:
	return camera != null and camera.is_inside_tree() and camera.is_position_in_frustum(at + Vector3(0, 1, 0))


func _count(here: Vector3) -> int:
	if frozen:
		return 0
	var room: Dictionary = city.room_at(here)
	var count := 0
	for one in people:
		if one.is_awake() and one.position.distance_to(here) < SIGHT and city.room_at(one.position) == room:
			count += 1
	return count


## Would anyone see it?
func watched(at: Vector3) -> bool:
	if at.distance_to(player.global_position) < 2.0:
		return watching > 0
	return _count(at) > 0


## A shot, a blow, a body on the ground.
func panic(at: Vector3, reach: float, crime := true) -> void:
	if frozen:
		return
	var screams := 0
	for one in people:
		if one.is_awake() and one.position.distance_to(at) < reach and city.room_at(one.position) == city.room_at(at):
			one.scare(at)
			screams += 1
			if screams <= 2:
				scream.emit(one.position)
	watching = _count(player.global_position)
	if crime and screams > 0 and _call <= 0.0:
		_call = _random.randf_range(4.0, 7.0)
		_called_at = at


func nearest(reach: float) -> Citizen:
	var best: Citizen = null
	for one in people:
		var far := one.position.distance_to(player.global_position)
		if far < reach and one.state in ["walk", "stand", "sit"]:
			best = one
			reach = far
	return best


func rumour() -> String:
	return RUMOURS[_random.randi() % RUMOURS.size()]


# --- Pavements ----------------------------------------------------------------------------------

func _enter(one: Citizen, nearest_allowed: float) -> void:
	var here := player.global_position
	# Some sit in the diners.
	if _random.randf() < 0.35:
		var free: Array = city.seats.filter(func(s: Dictionary) -> bool:
			var far: float = s["position"].distance_to(here)
			return far < 40.0 and (nearest_allowed < 10.0 or not _in_view(s["position"])) and not people.any(func(p: Citizen) -> bool: return p.state == "sit" and p.position.distance_to(s["position"]) < 0.8))
		if not free.is_empty():
			var seat: Dictionary = free[_random.randi() % free.size()]
			one.enter(seat["position"], seat["position"], true, seat["turn"])
			return
	for i in 14:
		var corners := _corners(here + Vector3(_random.randf_range(-45, 45), 0, _random.randf_range(-45, 45)))
		var a: int = _random.randi() % 4
		var from: Vector3 = corners[a]
		var to: Vector3 = corners[(a + (1 if _random.randf() < 0.5 else 3)) % 4]
		var at := from.lerp(to, _random.randf_range(0.05, 0.95))
		var far := at.distance_to(here)
		var seen := nearest_allowed > 10.0 and _in_view(at)
		if far < (44.0 if seen else nearest_allowed) or far > (58.0 if seen else 38.0):
			continue
		one.enter(at, to)
		return


func _middle(at: Vector3) -> Vector3:
	var side: float = city.PITCH * (city.BLOCKS - 1) * 0.5
	return Vector3(clampf(roundf((at.x + side) / city.PITCH) * city.PITCH - side, -side, side), 0, clampf(roundf((at.z + side) / city.PITCH) * city.PITCH - side, -side, side))


func _corners(at: Vector3) -> Array[Vector3]:
	var c := _middle(at)
	return [c + Vector3(-WALK, 0, -WALK), c + Vector3(WALK, 0, -WALK), c + Vector3(WALK, 0, WALK), c + Vector3(-WALK, 0, WALK)]


## Along the block, or across the street.
func next_corner(corner: Vector3, _from: Vector3, random: RandomNumberGenerator) -> Vector3:
	var c := _middle(corner)
	var side := (corner - c).sign()
	if random.randf() < 0.3:
		var over: Vector3 = c + (Vector3(side.x, 0, 0) if random.randf() < 0.5 else Vector3(0, 0, side.z)) * city.PITCH
		if _middle(over).distance_to(over) < 1.0:
			# To the corner facing this one.
			var way: Vector3 = (over - c).normalized()
			return corner + way * (city.PITCH - WALK * 2.0)
	var flip := Vector3(-1, 1, 1) if random.randf() < 0.5 else Vector3(1, 1, -1)
	return c + side * flip * WALK


func corner_away(at: Vector3, from: Vector3) -> Vector3:
	var best := _corners(at)[0]
	for corner in _corners(at):
		if corner.distance_to(from) - corner.distance_to(at) * 0.6 > best.distance_to(from) - best.distance_to(at) * 0.6:
			best = corner
	return best
