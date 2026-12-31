## Headless tests: rules first, then the real game driven through its controls.
## Run with: godot --headless --fixed-fps 60 -s tests/run.gd [-- --part=moves]
extends SceneTree

const Story := preload("res://scripts/story.gd")
const Arms := preload("res://scripts/arms.gd")
const Weather := preload("res://scripts/weather.gd")
const Updater := preload("res://scripts/updater.gd")
const Save := preload("res://scripts/save.gd")

var _failures := 0
var _main: Node
var player: Node
var controls: RefCounted


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_failures += 1


func _frames(seconds: float) -> void:
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _until(test: Callable, seconds: float) -> bool:
	for i in int(seconds * Engine.physics_ticks_per_second):
		if test.call():
			return true
		await physics_frame
	return test.call()


func _run() -> void:
	var parts := {"rules": _rules, "city": _city, "rooms": _rooms, "camera": _camera, "moves": _moves, "senses": _senses, "witness": _witness, "police": _police, "hiding": _hiding, "fight": _fight, "guns": _guns, "dead": _dead, "hunt": _hunt, "story": _story, "saves": _saves}
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			only = argument.trim_prefix("--part=")
	Save.path = "user://test-save%s.json" % only
	for part in parts:
		if only == "" or only == part:
			print(part)
			Save.erase()
			await parts[part].call()
			if _main:
				_main.queue_free()
				_main = null
				Engine.time_scale = 1.0
				paused = false
				await process_frame
	Save.erase()
	print("FAILURES: %d" % _failures)
	quit(1 if _failures > 0 else 0)


## Starts a stage with nobody about until a test sends someone in.
func _open(night := 0, stage := 0, at := Vector3(0, 0.05, 20)) -> void:
	_main = load("res://scripts/main.tscn").instantiate()
	root.add_child(_main)
	await process_frame
	_main.feel.enabled = false  # slow motion would make timings here depend on the computer
	_main.spawning = false
	player = _main.player
	controls = _main.controls
	_main._begin(night, stage, {}, [at.x, at.z])
	_hush()
	await _frames(0.2)


func _hush() -> void:
	_main.crowd.wanted = 0.0
	_main.crowd.clear()
	_main.crowd.frozen = _main.story.is_dead_hour()


func _rules() -> void:
	var story := Story.new()
	story.begin(0, 1)
	var from: float = story.time_of_day()
	story.tick(60.0)
	_check((story.time_of_day() - from) * 60.0 < 16.0, "a minute of play is no more than a quarter of an hour in the city")
	for i in 100:
		story.tick(60.0)
	_check(is_equal_approx(story.time_of_day(), 1.0) and story.index == 1, "the clock waits: nobody is hurried")
	var seen: Array = []
	story.struck.connect(func() -> void: seen.append("three"))
	story.night_over.connect(func() -> void: seen.append("over"))
	story.begin(0, 2)
	story.advance()
	_check(seen == ["three"] and story.is_dead_hour(), "then it strikes three")
	story.advance()
	for i in 61:
		story.tick(1.0)
	_check(seen == ["three", "over"], "whoever holds out sees the morning")
	var stages := 0
	var bad: Array = []
	for night: Dictionary in Story.NIGHTS:
		for stage: Dictionary in night["stages"]:
			stages += 1
			if stage.has("prop") and not ResourceLoader.exists("res://assets/props/%s.glb" % stage["prop"]):
				bad.append(stage["prop"])
			if stage["do"] in ["read", "choose"] and not (stage.has("note") and stage.has("prop") and stage.has("at")):
				bad.append(stage["goal"])
	_check(stages >= 25 and bad.is_empty(), "%d stages in %d nights, all complete %s" % [stages, Story.NIGHTS.size(), str(bad)])
	_check(Story.endless(9)[2]["hollow"] >= Story.endless(5)[2]["hollow"] and Story.endless(20).size() == 4, "after the story the nights go on, and get worse")
	var arms := Arms.new()
	_check(arms.open_box() == "" or arms.owned == ["fists"], "ammunition is no use without a gun")
	arms.give("pistol")
	arms.current = "pistol"
	var shots := 0
	while arms.use_round():
		shots += 1
	_check(shots > 0 and arms.loaded["pistol"] == 0, "a pistol holds %d shots" % shots)
	arms.add_ammo("pistol", 5)
	arms.reload()
	_check(arms.loaded["pistol"] == mini(5, shots) or arms.loaded["pistol"] > 0, "and is loaded again")
	var copy := Arms.new()
	copy.unpack(JSON.parse_string(JSON.stringify(arms.pack())))
	_check(copy.current == "pistol" and int(copy.loaded["pistol"]) == int(arms.loaded["pistol"]) and copy.owned == arms.owned, "weapons survive being saved")
	var weather := Weather.new()
	weather.hold("STORM")
	_check(is_equal_approx(weather.hearing(), 0.5) and weather.now["storm"] == 1.0, "a storm halves what they hear")
	weather.hold("FOG")
	_check(is_equal_approx(weather.sight(), 0.5) and is_equal_approx(weather.hearing(), 1.0), "fog halves what they see")
	_check(Updater.APK_NAMES[0] == "Hunted24.apk", "the updater looks for this game")


func _city() -> void:
	await _open()
	var city: Node3D = _main.city
	_check(city.hides.size() >= 20, "%d hiding places" % city.hides.size())
	_check(city.medkits.size() >= 8, "%d first aid boxes" % city.medkits.size())
	_check(city.open_place(_main.START).distance_to(_main.START * Vector3(1, 0, 1)) < 0.8, "the run starts in the open")
	var lost := 0
	for spot: Dictionary in city.hides:
		var way: PackedVector3Array = city.path(_main.START, spot["front"])
		if way.is_empty() or way[-1].distance_to(spot["front"] * Vector3(1, 0, 1)) > 2.0:
			lost += 1
			print("  hide ", spot["kind"], spot["front"], spot["position"], city.room_at(spot["position"]).get("name", "?"), city.room_at(spot["position"]).get("centre", 0), way[-1] if way else "no way")
	_check(lost == 0, "every hiding place can be reached (%d cannot)" % lost)
	lost = 0
	for kit: Dictionary in city.medkits:
		var way: PackedVector3Array = city.path(_main.START, kit["position"])
		if way.is_empty() or Vector2(way[-1].x - kit["position"].x, way[-1].z - kit["position"].z).length() > 1.5:
			lost += 1
			print("  kit ", kit["position"], way[-1] if way else "no way")
	_check(lost == 0, "every first aid box can be reached (%d cannot)" % lost)
	lost = 0
	for item: Dictionary in city.loot:
		var at: Vector3 = _main.city.open_place(item["position"])
		if Vector2(at.x - item["position"].x, at.z - item["position"].z).length() > 1.65 or city.path(_main.START, at).is_empty():
			lost += 1
	_check(city.loot.size() > 25 and lost == 0, "%d weapons and boxes of ammunition to find (%d out of reach)" % [city.loot.size(), lost])
	var found: Array = city.loot.map(func(i: Dictionary) -> String: return i["id"])
	_check(Arms.ALL.keys().all(func(id: String) -> bool: return id == "fists" or id in found), "every weapon lies somewhere")
	var wrong: Array = []
	for night in Story.NIGHTS.size() + 6:
		for stage: Dictionary in Story.NIGHTS[night]["stages"] if night < Story.NIGHTS.size() else Story.endless(night):
			if stage.has("at"):
				var room: Dictionary = _main._place_of(stage["at"])
				var spots: Array = city.clues.filter(func(c: Dictionary) -> bool: return city.rooms[c["room"]] == room)
				var goal: Vector3 = spots[mini(stage["at"][2], spots.size() - 1)]["position"] if stage["do"] in ["read", "choose"] else room["centre"]
				var at := _beside(goal)
				if at == Vector3.INF:
					wrong.append(stage["at"])
					print("  place ", goal, room["centre"], room["corner"])
	_check(wrong.is_empty(), "every place in the story can be reached %s" % str(wrong))
	_check(city.path(Vector3(-105, 0, -84), Vector3(105, 0, 84)).size() > 5, "there is a way across the whole city")


func _rooms() -> void:
	await _open()
	var city: Node3D = _main.city
	var kinds: Array = city.rooms.map(func(r: Dictionary) -> String: return r["kind"])
	_check(city.rooms.size() >= 50 and ["home", "shop", "diner", "garage", "office", "clinic"].all(func(k: String) -> bool: return k in kinds), "all %d buildings can be entered, of every kind" % city.rooms.size())
	var no_front := 0
	var no_back := 0
	for room: Dictionary in city.rooms:
		var centre: Vector3 = room["centre"]
		var block := Vector3(floorf(centre.x / 56.0) + 0.5, 0, floorf(centre.z / 56.0) + 0.5) * 56.0
		var out := (centre - block).sign()
		# Outside each door: the pavement on the street side, the alley at the back.
		for front: Vector3 in [centre + Vector3(out.x * 10.5, 0, 0), centre + Vector3(0, 0, out.z * 10.5)]:
			if not _short(city.path(centre, front), 19.0):
				no_front += 1
		for back: Vector3 in [centre - Vector3(out.x * 10.0, 0, 0), centre - Vector3(0, 0, out.z * 10.0)]:
			if not _short(city.path(centre, back), 14.0):
				no_back += 1
	_check(no_front == 0, "every building opens onto both streets (%d shut)" % no_front)
	_check(no_back == 0, "and onto the alleys (%d shut)" % no_back)
	# Walk in for real, through the back door of the first one.
	var centre: Vector3 = city.rooms[0]["centre"]
	var block := Vector3(floorf(centre.x / 56.0) + 0.5, 0, floorf(centre.z / 56.0) + 0.5) * 56.0
	var way: float = signf(centre.x - block.x)
	player.reset(centre - Vector3(way * 10.6, -0.05, 0))
	_main.camera_rig.yaw = 0.0
	controls.move = Vector2(way, 0)
	await _frames(1.6)
	controls.clear()
	_check(not city.room_at(player.global_position).is_empty() and absf(player.global_position.x - centre.x) < 7.0, "walks in through the back door")
	_check(_main.daylight.indoors, "no rain falls indoors")
	# Shop windows stop people, not eyes.
	var pane: Vector3 = city._panes.get_child(0).position
	var turn: float = city._panes.get_child(0).rotation.y
	var side := Vector3(0, 0, 0.6).rotated(Vector3.UP, turn)
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	_check(space.intersect_ray(PhysicsRayQueryParameters3D.create(pane - side, pane + side, 1)).is_empty(), "hunters can see through a shop window")
	_check(not space.intersect_ray(PhysicsRayQueryParameters3D.create(pane - side, pane + side, player.collision_mask)).is_empty(), "but nobody walks through it")
	_check(city.hides.any(func(h: Dictionary) -> bool: return h["kind"] == "locker"), "lockers to hide in")


## A place to stand from which a hand reaches this, in the same room.
func _beside(goal: Vector3) -> Vector3:
	var city: Node3D = _main.city
	var best := Vector3.INF
	for i in 25:
		var at: Vector3 = city.open_place(goal * Vector3(1, 0, 1) + Vector3(i % 5 - 2, 0, i / 5 - 2) * 0.9)
		if city.room_at(at) == city.room_at(goal) and at.distance_to(goal * Vector3(1, 0, 1)) < minf(1.9, best.distance_to(goal * Vector3(1, 0, 1))) and not city.path(_main.START, at).is_empty():
			best = at
	return best


func _short(way: PackedVector3Array, most: float) -> bool:
	var long := 0.0
	for i in range(1, way.size()):
		long += way[i - 1].distance_to(way[i])
	return way.size() > 1 and long < most


## The camera must never stand behind a wall or look into a building through one.
func _camera() -> void:
	await _open()
	var city: Node3D = _main.city
	var rig: Node3D = _main.camera_rig
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.09
	var bad := 0
	var tried := 0
	var out_of := 0
	player.set_physics_process(false)
	var spots: Array = []
	for i in range(0, city.rooms.size(), 3):
		var room: Dictionary = city.rooms[i]
		for offset: Vector3 in [Vector3(7.8, 0, 7.8), Vector3(-7.8, 0, 7.6), Vector3(-7.7, 0, -7.7), Vector3(0, 0, 0), Vector3(8.0, 0, 0), Vector3(0, 0, -8.0)]:
			spots.append(city.open_place(room["centre"] + offset))
			# And outside, with the back to the front of the house.
			spots.append(city.open_place(room["centre"] + offset.normalized() * 10.2 if offset != Vector3.ZERO else room["centre"] + Vector3(10.4, 0, 0)))
	for at: Vector3 in spots:
		player.global_position = at + Vector3(0, 0.05, 0)
		await physics_frame
		for turn in 8:
			rig.yaw = turn * TAU / 8.0
			rig.pitch = [-0.5, 0.0, 0.35][turn % 3]
			rig.snap()
			rig.update(0.016, Vector2.ZERO)
			var eye: Vector3 = rig.camera.global_position
			tried += 1
			var head := at + Vector3(0, 1.5, 0)
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(head, eye, 1)).is_empty():
				bad += 1
				print("  camera ", head, eye, _main.city.room_at(at).get("name", "street"))
			else:
				var query := PhysicsShapeQueryParameters3D.new()
				query.shape = ball
				query.transform = Transform3D(Basis.IDENTITY, eye)
				query.collision_mask = 1
				if not space.intersect_shape(query, 1).is_empty():
					out_of += 1
	_check(bad == 0, "the camera never stands behind a wall (%d of %d)" % [bad, tried])
	_check(out_of == 0, "or inside one (%d of %d)" % [out_of, tried])


func _moves() -> void:
	await _open()
	player.reset(Vector3(0, 0.05, 20))
	_main.camera_rig.yaw = 0.0
	controls.move = Vector2(0, -1)
	await _frames(1.0)
	var jog: float = 20.0 - player.global_position.z
	_check(jog > 3.0 and jog < 4.6, "jogs %.1f m in a second" % jog)
	controls.move = Vector2(0, -1.5)
	var from: float = player.global_position.z
	await _frames(1.0)
	var run: float = from - player.global_position.z
	_check(run > jog + 1.0, "sprints faster, %.1f m" % run)
	_check(player.stamina < 95.0, "sprinting costs stamina")
	controls.clear()
	await _frames(0.6)
	controls.press("crouch")
	await _frames(0.2)
	_check(player.crouching and player.loudness() == 0.0, "crouching is silent")
	controls.press("crouch")
	await _frames(0.2)
	controls.press("jump")
	var top := 0.0
	for i in 40:
		await physics_frame
		top = maxf(top, player.global_position.y)
	_check(top > 0.8, "jumps %.1f m" % top)
	await _frames(0.8)
	controls.move = Vector2(0, -1)
	controls.press("dodge")
	await _frames(0.15)
	_check(player.state == "roll" and not player.take_hit(20.0, Vector3.ZERO), "a roll slips a punch")
	controls.clear()
	await _frames(1.0)
	# Into a wall: the edge of the first building.
	player.reset(Vector3(0, 0.05, 18))
	controls.move = Vector2(1.5, 0)
	await _frames(4.0)
	_check(player.global_position.x < 9.0, "walls are solid")
	controls.clear()


func _hunter(index: int, at: Vector3, facing: Vector3) -> Node:
	var hunter: Node = _main.hunters[index]
	hunter.arrive(at)
	hunter._facing = facing
	return hunter


func _chaser(index: int, at: Vector3) -> Node:
	var hunter := _hunter(index, at, Vector3(0, 0, 1))
	hunter.awareness = 1.0
	hunter.last_known = player.global_position
	hunter._go_to("chase")
	return hunter


func _senses() -> void:
	await _open()
	var hunter := _hunter(1, Vector3(0, 0.05, 8), Vector3(0, 0, 1))
	hunter.set_physics_process(false)
	await _frames(0.1)
	_check(hunter._can_see(), "sees you in the open")
	hunter._facing = Vector3(0, 0, -1)
	_check(not hunter._can_see(), "has no eyes in the back of the head")
	hunter._facing = Vector3(0, 0, 1)
	_check(not _main.city.clear_walk(Vector3(0, 0, 8), Vector3(26, 0, 45)), "buildings block the way")
	_main.weather.hold("FOG")
	player.reset(Vector3(0, 0.05, 27))
	await _frames(0.1)
	_check(not hunter._can_see(), "19 m is too far to see in fog")
	player.reset(Vector3(0, 0.05, 20))
	_main.weather.hold("CLEAR")
	hunter.set_physics_process(true)
	hunter.state = "patrol"
	hunter._goal = player.global_position
	_check(await _until(func() -> bool: return hunter.is_chasing(), 4.0), "notices, then gives chase")
	_check(await _until(func() -> bool: return player.health < 100.0, 8.0), "runs you down and hits")
	hunter.leave_town()
	player.reset(Vector3(0, 0.05, 20))
	hunter = _hunter(1, Vector3(0, 0.05, -60), Vector3(0, 0, -1))
	hunter.alert(player.global_position, true)
	_check(await _until(func() -> bool: return hunter.global_position.distance_to(player.global_position) < 4.0, 30.0), "one who is told where you are gets there")


## Nobody dies in front of people.
func _witness() -> void:
	await _open(0, 1, Vector3(-6.4, 0.05, 30))
	var crowd: Node = _main.crowd
	for i in 3:
		crowd.people[i].enter(player.global_position + Vector3(-0.8 + 0.8 * i, 0, -4.0 - i), player.global_position + Vector3(0, 0, -20))
		crowd.people[i].state = "stand"
		crowd.people[i]._left = 99.0
	await _frames(0.4)
	_check(crowd.watching == 3, "%d people see you" % crowd.watching)
	var hunter := _chaser(1, Vector3(-6.0, 0.05, 40))
	await _frames(12.0)
	_check(hunter.state == "shadow" and player.health == 100.0, "a hunter only follows while they watch")
	_check(hunter.gap() > 3.0 and hunter.gap() < 14.0, "and keeps %.0f m away" % hunter.gap())
	_hush()
	_check(await _until(func() -> bool: return player.health < 100.0, 10.0), "alone, he attacks")
	hunter.leave_town()
	player.reset(Vector3(-6.4, 0.05, 30))
	_check(crowd.nearest(3.0) == null, "nobody left to talk to")
	crowd.people[0].enter(player.global_position + Vector3(0, 0, -1.4), Vector3(-6.4, 0, 0))
	crowd.people[0].state = "stand"
	crowd.people[0]._left = 99.0
	await _frames(0.3)
	_check(_main.touch.use_label == "Talk", "people can be spoken to (%s)" % _main.touch.use_label)
	controls.press("use")
	await _frames(0.2)
	_check(_main.hud._told.length() > 10, "and say something")
	_main.crowd.wanted = 1.0
	await _frames(12.0)
	var out: int = crowd.people.filter(func(p: Node) -> bool: return p.state != "gone").size()
	_check(out >= crowd.size - 3, "%d people walk about nearby" % out)


func _police() -> void:
	await _open(0, 1, Vector3(-6.4, 0.05, 30))
	var crowd: Node = _main.crowd
	for i in 3:
		crowd.people[i].enter(player.global_position + Vector3(0, 0, -7.0 - i * 2.0), player.global_position + Vector3(0, 0, -20))
	player.arms.give("pistol")
	player.take_up("pistol")
	await _frames(0.4)
	controls.press("attack")
	await _frames(0.4)
	_check(crowd.people[0].state == "flee" and player.wanted > 0.0, "a shot in the street makes people run")
	_check(await _until(func() -> bool: return _main.officers[0].is_active(), 9.0), "and someone calls the police")
	var hunter := _chaser(1, Vector3(-6.0, 0.05, 40))
	player.harm = 0.0
	_main.officers[0].arrive(Vector3(-6.4, 0.05, 21), player.global_position)
	if not await _until(func() -> bool: return hunter.state == "flee", 6.0):
		print("  officer ", _main.officers[0].state, _main.officers[0].global_position, _main.officers[0]._sees, hunter.state, hunter.global_position, player.global_position)
	_check(hunter.state == "flee", "hunters run from a uniform")
	player.wanted = 30.0
	_check(await _until(func() -> bool: return _main._ending == "arrested", 15.0), "whoever fires in public is arrested")
	await _frames(3.0)
	_check(_main.menus.current == "fallen", "and starts again from the last clue")


func _hiding() -> void:
	await _open()
	var spot: Dictionary = _main.city.hides[0]
	player.reset(spot["front"] * Vector3(1, 0, 1) + Vector3(0, 0.05, 0))
	await _frames(0.2)
	_check(_main.touch.use_label == "Hide", "a hiding place offers itself")
	controls.press("use")
	await _frames(0.2)
	_check(player.is_hidden(), "climbs in")
	var hunter := _hunter(0, _main.city.open_place(spot["front"] + (spot["front"] - spot["position"]).normalized() * 4.0) + Vector3(0, 0.05, 0), -(spot["front"] - spot["position"]).normalized())
	await _frames(2.0)
	_check(not hunter.is_chasing() and hunter.awareness < 0.2, "a hunter walks past")
	hunter._checking = spot
	hunter._go_to("check")
	_check(await _until(func() -> bool: return not player.is_hidden(), 12.0), "one who checks the place pulls you out")
	_check(player.health < 100.0, "and it hurts")
	hunter.leave_town()
	await _frames(1.0)
	player.hide_in(spot)
	_main.start(true)
	_hush()
	await _frames(1.0)
	_check(player.global_position.y > -0.1, "a new run after giving up in a hiding place starts on solid ground")
	var kit: Dictionary = _main.city.medkits[0]
	player.reset(_main.city.open_place(kit["position"]) + Vector3(0, 0.05, 0))
	player.health = 30.0
	await _frames(0.2)
	_check(_main.touch.use_label == "First aid", "first aid offers itself")
	controls.press("use")
	await _frames(1.2)
	_check(player.health >= 85.0 and kit["used"], "and heals, once")


## A player who fights back as well as a plain attack button allows. Returns the seconds they lasted.
func _brawl(pack: Array, seconds: float) -> float:
	for i in int(seconds * 60.0):
		if player.is_down():
			return i / 60.0
		if pack.all(func(h: Node) -> bool: return not h.is_active()):
			break
		if i % 6 == 0:
			controls.press("attack")
		await physics_frame
	return seconds


func _fight() -> void:
	await _open()
	var hunter := _hunter(0, Vector3(0, 0.05, 18.8), Vector3(0, 0, -1))
	player.harm = 0.0
	var full: float = hunter.health
	controls.press("attack")
	await _frames(0.5)
	_check(hunter.health < full, "a punch lands")
	await _brawl([hunter], 60.0)
	_check(hunter.state == "down" and not hunter.dead, "enough punches knock a hunter out")
	controls.clear()
	hunter._time = hunter.OUT_COLD - 1.0
	player.reset(Vector3(80, 0.05, 84))
	_check(await _until(func() -> bool: return hunter.is_active(), 2.0), "but only for a while")
	player.harm = 1.0
	var lost := 0
	var most := 0
	for round in 4:
		for one in _main.hunters:
			one.leave_town()
		player.reset(Vector3(0, 0.05, 20))
		await _brawl([_chaser(round, Vector3(-3, 0.05, 15)), _chaser(round + 2, Vector3(3, 0.05, 15))], 60.0)
		lost += int(player.is_down())
	_check(lost >= 3, "bare hands lose against two hunters, %d times out of 4" % lost)
	for one in _main.hunters:
		one.leave_town()
	player.reset(Vector3(0, 0.05, 20))
	var pack: Array = []
	for i in 4:
		pack.append(_chaser(i, Vector3(-3.0 + 2.0 * i, 0.05, 16.0)))
	var long := 20.0
	for i in 60 * 20:
		most = maxi(most, pack.filter(func(h: Node) -> bool: return h.state == "strike").size())
		if player.is_down():
			long = i / 60.0
			break
		await physics_frame
	_check(long < 12.0, "standing still among four hunters is the end within %.0f s" % long)
	_check(most <= 2, "they strike at most two at a time")
	for one in _main.hunters:
		one.leave_town()
	# From behind, in the dark.
	player.reset(Vector3(0, 0.05, 20))
	hunter = _hunter(3, Vector3(0, 0.05, 18.7), Vector3(0, 0, -1))
	hunter.set_physics_process(false)
	controls.press("crouch")
	await _frames(0.2)
	controls.press("attack")
	await _frames(1.5)
	_check(not hunter.is_active(), "an unaware hunter falls to one blow from behind")


func _guns() -> void:
	await _open()
	player.harm = 0.0
	player.arms.give("pistol")
	player.take_up("pistol")
	_main.camera_rig.yaw = 0.0
	_main.camera_rig.pitch = 0.0
	_main.camera_rig.snap()
	var hunter := _hunter(1, Vector3(0, 0.05, 8.0), Vector3(0, 0, 1))
	hunter.set_physics_process(false)
	await _frames(0.3)
	var full: float = hunter.health
	var before: int = player.arms.loaded["pistol"]
	controls.press("attack")
	await _frames(0.6)
	_check(player.arms.loaded["pistol"] == before - 1, "a shot costs a round")
	_check(hunter.health < full, "and hits a man at 12 m")
	for i in 40:
		if not hunter.is_active():
			break
		player.arms.spare["pistol"] = 20
		controls.press("attack")
		await _frames(0.5)
	_check(hunter.dead, "enough of them kill him")
	hunter.set_physics_process(true)
	hunter._time = 60.0
	await _frames(0.5)
	_check(hunter.state == "down", "and he does not get up")
	for one in _main.hunters:
		one.leave_town()
	player.arms.give("launcher")
	player.take_up("launcher")
	player.reset(Vector3(0, 0.05, 20))
	var pack: Array = []
	for i in 3:
		var one := _hunter(i, Vector3(-1.5 + 1.5 * i, 0.05, 3.0), Vector3(0, 0, 1))
		one.set_physics_process(false)
		pack.append(one)
	await _frames(0.3)
	controls.press("attack")
	await _frames(3.0)
	_check(pack.all(func(h: Node) -> bool: return h.health < h.who["health"] * 0.4 or not h.is_active()), "a rocket hits everyone near")
	_check(player.health == 100.0, "but not the one who fires it 17 m away")
	# Picking one up.
	var item: Dictionary = _main.city.loot.filter(func(l: Dictionary) -> bool: return l["id"] == "pistol")[0]
	for one in _main.hunters:
		one.leave_town()
	player.arms.unpack({})
	item["taken"] = false
	item["node"].visible = true
	player.reset(_main.city.open_place(item["position"]) + Vector3(0, 0.05, 0))
	await _frames(0.2)
	_check(_main.touch.use_label.begins_with("Take"), "a weapon on a counter offers itself")
	controls.press("use")
	await _frames(0.3)
	_check("pistol" in player.arms.owned and player.arms.current == "pistol", "and is in the hand")


func _creature(index: int, at: Vector3) -> Node:
	var one: Node = _main.creatures[index]
	one.arrive(at)
	return one


func _dead() -> void:
	await _open(0, 3)
	_check(_main.crowd.frozen and _main.sound.dead == _main.story.is_dead_hour(), "at three everyone stands still")
	_check(await _until(func() -> bool: return _main.city.power < 0.01, 3.0), "and the lights go out")
	player.harm = 0.2
	var hollow := _creature(0, Vector3(0, 0.05, 10))
	_check(await _until(func() -> bool: return player.health < 100.0, 20.0), "the Hollow come to the light")
	hollow.take_hit(500.0, player.global_position, true, "gun", "pistol")
	_check(hollow.state == "down", "and can be put down")
	hollow.leave_town()
	_main.camera_rig.yaw = 0.0
	_main.camera_rig.pitch = 0.0
	player.reset(Vector3(0, 0.05, 20))
	await _frames(0.3)
	var mourner := _creature(8, Vector3(0, 0.05, 8))
	await _frames(0.2)
	var at: Vector3 = mourner.global_position
	await _frames(3.0)
	_check(mourner.global_position.distance_to(at) < 0.1, "the Mourner stands still while you look at her")
	_main.camera_rig.yaw = PI
	await _frames(0.8)
	_check(mourner.global_position.distance_to(at) > 1.0, "and comes when you look away")
	mourner.leave_town()
	player.reset(Vector3(0, 0.05, 20))
	var keeper := _creature(10, Vector3(0, 0.05, 4))
	keeper.mortal = false
	for i in 60:
		keeper.take_hit(100.0, player.global_position, true, "rocket", "launcher")
	_check(keeper.is_active() and keeper.health == keeper.full, "the Keeper cannot be killed")
	player.harm = 1.0
	if not await _until(func() -> bool: return player.health < 60.0, 25.0):
		print("  keeper ", keeper.state, keeper.gap(), " health ", player.health)
	_check(player.health < 60.0, "but he can kill")


## Nobody touches the controls: hunters must arrive and find the player.
func _hunt() -> void:
	await _open(2, 2, Vector3(0, 0.05, 20))
	player.harm = 0.0
	_main.spawning = true
	_main._arrivals = 0.0
	var nearest := INF
	var most := 0
	for i in 16:
		var before: int = _main.hunters.filter(func(h: Node) -> bool: return h.is_active()).size()
		await _frames(1.0)
		var out: Array = _main.hunters.filter(func(h: Node) -> bool: return h.is_active())
		if out.size() > before:
			nearest = minf(nearest, out.map(func(h: Node) -> float: return h.gap()).min() if before == 0 else nearest)
		most = maxi(most, out.size())
	_check(most == 4, "%d hunters come, as many as the stage asks for" % most)
	_check(nearest > 35.0, "from far away, %.0f m" % nearest)
	_check(await _until(func() -> bool: return _main.hunters.any(func(h: Node) -> bool: return h.is_chasing()), 40.0), "they find someone who stays put")
	var stuck: Array = _main.hunters.filter(func(h: Node) -> bool: return h.is_active() and (h.global_position.y < -1.0 or absf(h.global_position.x) > 125.0))
	_check(stuck.is_empty(), "nobody falls out of the city")
	_main._begin(1, 4, {}, [0.0, 20.0])
	player.harm = 0.0
	_main._arrivals = 0.0
	await _frames(14.0)
	var walking: Array = _main.creatures.filter(func(c: Node) -> bool: return c.is_active())
	_check(walking.size() == 4 and walking.any(func(c: Node) -> bool: return c.kind == "mourner"), "in the dead hour others come (%d)" % walking.size())
	_check(not _main.hunters.any(func(h: Node) -> bool: return h.is_active()), "and the hunters are gone")


## Plays every stage of every night, with the buttons a player would press.
func _story() -> void:
	await _open(0, 0)
	player.harm = 0.0
	var stuck: Array = []
	for night in Story.NIGHTS.size() + 1:
		for i in 12:
			_hush()
			if not await _play_stage():
				stuck.append("%d/%d" % [night + 1, _main.story.index + 1])
				break
			if not _main.story.running:
				break
		if not stuck.is_empty():
			break
		if night == Story.NIGHTS.size() - 1:
			_check(_main.menus.current == "ending", "the last night ends in a choice, and an ending")
			_check(Save.read().get("ending", "") == "stop", "which is remembered")
		else:
			await _until(func() -> bool: return _main.menus.current == "morning", 4.0)
			_check(_main.menus.current == "morning" and int(Save.read()["night"]) == night + 1, "night %d can be played to the end" % (night + 1))
		_main._on_menu("next")
		player.harm = 0.0
		await _frames(0.2)
	_check(stuck.is_empty(), "no stage is a dead end %s" % str(stuck))


func _play_stage() -> bool:
	var story: RefCounted = _main.story
	var index: int = story.index
	var stage: Dictionary = story.stage()
	match stage["do"]:
		"read", "choose":
			player.reset(_beside(_main.goal) + Vector3(0, 0.05, 0))
			await _frames(0.15)
			controls.press("use")
			if not await _until(func() -> bool: return _main.menus.current == "note" and paused, 1.0):
				return false
			_main._on_menu("stop" if stage["do"] == "choose" else "read")
		"go":
			player.reset(_main.city.open_place(_main.goal) + Vector3(0, 0.05, 0))
		"survive":
			story.elapsed = float(stage["seconds"]) - 0.1
		"beat":
			var foe: Node = _main.hunters[stage["who"]] if stage["who"] is int else _main.creatures[10]
			foe.arrive(player.global_position + Vector3(2, 0, 0))
			if stage["who"] is String:
				foe.mortal = stage.get("mortal", false)
			foe.take_hit(9999.0, player.global_position, true, "gun", "rifle")
	return await _until(func() -> bool: return story.index != index or not story.running, 1.0)


func _saves() -> void:
	await _open(0, 1, Vector3(0, 0.05, 20))
	player.arms.give("bat")
	_main.story.advance()
	var saved := Save.read()
	_check(int(saved["stage"]) == 2 and "bat" in saved["arms"]["owned"], "every clue is a checkpoint")
	player.take_hit(500.0, Vector3.ZERO)
	await _until(func() -> bool: return _main.menus.current == "fallen", 6.0)
	_check(_main.menus.current == "fallen", "dying ends it")
	_main._on_menu("again")
	await _frames(0.3)
	_check(_main.playing and _main.story.index == 2 and player.health == 100.0 and "bat" in player.arms.owned, "and you go on from the last clue")
	_check(player.global_position.distance_to(Vector3(0, 0, 20)) < 2.0, "where you found it")
	_main.pause()
	_check(paused and _main.menus.current == "pause", "pauses")
	_main._on_menu("resume")
	_check(not paused and _main.playing, "and carries on")
	_main._on_menu("title")
	_check(_main.menus.current == "title" and not _main.playing, "back to the title")
	_main._on_menu("continue")
	await _frames(0.2)
	_check(_main.story.index == 2, "CONTINUE knows where you were")
	_main._on_menu("new")
	await _frames(0.2)
	_check(_main.story.index == 0 and player.arms.owned == ["fists"] and _main.city.room_at(player.global_position) == _main.home, "a new story starts at home with empty hands")
