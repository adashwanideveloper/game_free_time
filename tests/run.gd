## Headless tests: rules first, then the real game driven through its controls.
## Run with: godot --headless --fixed-fps 60 -s tests/run.gd [-- --part=moves]
extends SceneTree

const Match := preload("res://scripts/match.gd")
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
	var parts := {"rules": _rules, "city": _city, "rooms": _rooms, "weather": _weather, "moves": _moves, "senses": _senses, "hiding": _hiding, "fight": _fight, "hunt": _hunt, "ending": _ending}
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


## Starts a run with every hunter kept away until a test sends one in.
func _open(contract := 1) -> void:
	_main = load("res://scripts/main.tscn").instantiate()
	root.add_child(_main)
	await process_frame
	_main.feel.enabled = false  # slow motion would make timings here depend on the computer
	player = _main.player
	controls = _main.controls
	_main.start(contract)
	_main._arrivals = 99999.0
	await _frames(0.2)


func _rules() -> void:
	var rules := Match.new()
	rules.setup(0)
	var seen: Array = []
	rules.released.connect(func() -> void: seen.append("released"))
	rules.warned.connect(func() -> void: seen.append("warned"))
	rules.revealed.connect(func(hour: int) -> void: seen.append("reveal%d" % hour))
	rules.survived.connect(func() -> void: seen.append("survived"))
	for i in 60 * 61:
		rules.tick(1.0 / 60.0)
	_check(seen == ["released", "warned", "reveal1"], "the first hour: hunters released, a warning, then the reveal")
	_check(rules.money == 10000, "the first hour pays $10,000")
	for i in 60 * 60 * 6:
		rules.tick(1.0 / 60.0)
	_check(seen.count("warned") == 5 and seen.back() == "survived", "five reveals in six hours, none in the last, then freedom")
	_check(rules.money == Match.total(6) and rules.money == 210000, "six hours pay $210,000 in all")
	_check(Match.cash(3000000) == "$3,000,000", "money is written properly")
	for contract in 3:
		rules = Match.new()
		rules.setup(contract)
		rules.elapsed = rules.hours * 60.0 - 1.0
		_check(rules.hunters() == 6, "all six hunters are out by the end of contract %d" % contract)
	_check(is_equal_approx(rules.left(), 60.0), "the clock counts game time")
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
	_check(lost == 0, "every hiding place can be reached (%d cannot)" % lost)
	lost = 0
	for kit: Dictionary in city.medkits:
		var way: PackedVector3Array = city.path(_main.START, kit["position"])
		if way.is_empty() or Vector2(way[-1].x - kit["position"].x, way[-1].z - kit["position"].z).length() > 1.5:
			lost += 1
	_check(lost == 0, "every first aid box can be reached (%d cannot)" % lost)
	_check(city.path(Vector3(-105, 0, -84), Vector3(105, 0, 84)).size() > 5, "there is a way across the whole city")


func _rooms() -> void:
	await _open()
	var city: Node3D = _main.city
	var kinds: Array = city.rooms.map(func(r: Dictionary) -> String: return r["kind"])
	_check(city.rooms.size() >= 12 and "shop" in kinds and "diner" in kinds and "garage" in kinds, "%d buildings to enter, of every kind" % city.rooms.size())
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


func _short(way: PackedVector3Array, most: float) -> bool:
	var long := 0.0
	for i in range(1, way.size()):
		long += way[i - 1].distance_to(way[i])
	return way.size() > 1 and long < most


func _weather() -> void:
	var weather := Weather.new()
	weather.setup(7, 24)
	_check(weather.hours.size() == 24 and weather.hours[0] == "CLEAR", "every hour has its weather, and the first is clear")
	var again := Weather.new()
	again.setup(7, 24)
	_check(weather.hours == again.hours, "the same seed gives the same weather")
	var steady := true
	for i in 23:
		steady = steady and weather.hours[i] != weather.hours[i + 1]
	_check(steady, "it changes every hour")
	weather.hold("STORM")
	_check(is_equal_approx(weather.hearing(), 0.5) and weather.now["storm"] == 1.0, "a storm halves what they hear")
	weather.hold("FOG")
	_check(is_equal_approx(weather.sight(), 0.5) and is_equal_approx(weather.hearing(), 1.0), "fog halves what they see")
	await _open(2)
	_main.weather.hold("FOG")
	player.reset(Vector3(0, 0.05, 20))
	var hunter := _hunter(0, Vector3(0, 0.05, -4), Vector3(0, 0, 1))
	hunter.set_physics_process(false)
	await _frames(0.1)
	_check(not hunter._can_see(), "24 m is too far to see in fog")
	_main.weather.hold("CLEAR")
	_check(hunter._can_see(), "but not on a clear day")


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


func _senses() -> void:
	await _open(2)  # noon
	player.reset(Vector3(0, 0.05, 20))
	var hunter := _hunter(0, Vector3(0, 0.05, 8), Vector3(0, 0, 1))
	hunter.set_physics_process(false)
	await _frames(0.1)
	_check(hunter._can_see(), "sees you in the open")
	hunter._facing = Vector3(0, 0, -1)
	_check(not hunter._can_see(), "has no eyes in the back of the head")
	hunter._facing = Vector3(0, 0, 1)
	_check(not _main.city.clear_walk(Vector3(0, 0, 8), Vector3(26, 0, 45)), "buildings block the way")
	hunter.set_physics_process(true)
	hunter.state = "patrol"
	_check(await _until(func() -> bool: return hunter.is_chasing(), 3.0), "notices, then gives chase")
	_check(await _until(func() -> bool: return player.health < 100.0, 8.0), "runs you down and hits")
	hunter.leave_town()
	player.reset(Vector3(0, 0.05, 20))
	hunter = _hunter(1, Vector3(0, 0.05, -60), Vector3(0, 0, -1))
	_main._on_revealed(1)
	_check(hunter.state == "hunt" and hunter.last_known.distance_to(player.global_position) < 0.1, "the reveal gives your exact place")
	_check(await _until(func() -> bool: return hunter.global_position.distance_to(player.global_position) < 4.0, 30.0), "and the hunter gets there")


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
	_main.start(1)
	_main._arrivals = 99999.0
	await _frames(1.0)
	_check(player.global_position.y > -0.1, "a new run after giving up in a hiding place starts on solid ground")
	var kit: Dictionary = _main.city.medkits[0]
	player.reset(_main.city.open_place(kit["position"]) + Vector3(0, 0.05, 0))
	player.health = 30.0
	await _frames(0.2)
	_check(_main.touch.use_label == "First aid", "first aid offers itself")
	controls.press("use")
	await _frames(1.2)
	_check(player.health >= 89.0 and kit["used"], "and heals, once")


func _fight() -> void:
	await _open()
	player.reset(Vector3(0, 0.05, 20))
	var hunter := _hunter(0, Vector3(0, 0.05, 18.8), Vector3(0, 0, 1))
	player.harm = 0.0
	var full: float = hunter.health
	controls.press("attack")
	await _frames(0.5)
	_check(hunter.health < full, "a punch lands")
	var down := await _until(func() -> bool:
		controls.press("attack")
		return hunter.state == "down", 12.0)
	_check(down, "enough punches knock a hunter out")
	controls.clear()
	hunter._time = 21.5
	player.reset(Vector3(80, 0.05, 84))
	_check(await _until(func() -> bool: return hunter.is_active(), 2.0), "but only for a while")
	for one in _main.hunters:
		one.leave_town()
	player.reset(Vector3(0, 0.05, 20))
	player.harm = 1.0
	var pack: Array = []
	for i in 4:
		var one := _hunter(i, Vector3(-3.0 + 2.0 * i, 0.05, 16.0), Vector3(0, 0, 1))
		one.awareness = 1.0
		one.last_known = player.global_position
		one._go_to("chase")
		pack.append(one)
	var most := 0
	for i in 60 * 20:
		most = maxi(most, pack.filter(func(h: Node) -> bool: return h.state == "strike").size())
		if player.is_down():
			break
		await physics_frame
	_check(player.is_down(), "standing still among four hunters is the end")
	_check(most <= 2, "they strike at most two at a time")


## Nobody touches the controls: hunters must arrive, hear the reveal and find the player.
func _hunt() -> void:
	await _open(0)
	_main._arrivals = 0.0
	player.harm = 0.0
	_main.rules.elapsed = 17.0
	var nearest := INF
	for i in 4:
		await _frames(1.0)
		for hunter in _main.hunters:
			if hunter.is_active():
				nearest = minf(nearest, hunter.global_position.distance_to(player.global_position))
	_check(_main.hunters.filter(func(h: Node) -> bool: return h.is_active()).size() == 2, "two hunters start")
	_check(nearest > 45.0, "far away, %.0f m" % nearest)
	_main.rules.elapsed = maxf(_main.rules.elapsed, 59.0)
	_check(await _until(func() -> bool: return _main.hunters.any(func(h: Node) -> bool: return h.is_chasing()), 45.0), "after a reveal they find someone who stays put")
	_main.rules.elapsed = 125.0
	await _frames(5.0)
	_check(_main.hunters.filter(func(h: Node) -> bool: return h.state != "away").size() >= 4, "more join as the hours pass")
	var stuck: Array = _main.hunters.filter(func(h: Node) -> bool: return h.is_active() and (h.global_position.y < -1.0 or absf(h.global_position.x) > 125.0))
	_check(stuck.is_empty(), "nobody falls out of the city")


func _ending() -> void:
	await _open(0)
	_main.rules.elapsed = 359.0
	_main.rules.money = Match.total(5)
	await _frames(4.0)
	_check(_main.menus.current == "result" and _main._won, "surviving the last hour wins")
	_check(int(Save.read().get("best", 0)) == 210000 and int(Save.read().get("wins", 0)) == 1, "the career is saved")
	_main._on_menu("run1")
	await _frames(0.3)
	_check(_main.playing and _main.rules.hours == 12 and _main.rules.money == 0, "a new run starts clean")
	player.take_hit(500.0, Vector3.ZERO)
	await _frames(4.0)
	_check(_main.menus.current == "result" and not _main._won, "being caught ends the run")
	_main._on_menu("title")
	_check(_main.menus.current == "title" and not _main.playing, "back to the title")
	_main._on_menu("run0")
	await _frames(0.2)
	_main.pause()
	_check(paused and _main.menus.current == "pause", "pauses")
	_main._on_menu("resume")
	_check(not paused and _main.playing, "and carries on")
