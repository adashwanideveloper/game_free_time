## Plays short scenes and saves a picture of each. Used by CI and for the README.
## Run with: godot --fixed-fps 60 -- --shots=/some/folder [--only=02,05]
extends Node

const Settings := preload("res://scripts/settings.gd")

var _folder := ""
var _main: Node


func _ready() -> void:
	_main = get_parent()
	Settings.quality = 2
	Settings.chosen = true
	var only: PackedStringArray = []
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_folder = argument.trim_prefix("--shots=")
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",")
		if argument.begins_with("--quality="):
			Settings.quality = int(argument.trim_prefix("--quality="))
	_main._apply_settings()
	DirAccess.make_dir_recursive_absolute(_folder)
	var scenes := {"01": _title, "02": _street, "03": _home, "04": _note, "05": _followed, "06": _fight, "07": _gun, "08": _frozen, "09": _hollow, "10": _mourner, "11": _keeper, "12": _bazooka, "13": _clinic, "14": _clocks, "15": _diner, "16": _office, "17": _garage, "18": _police, "19": _menus, "20": _shop, "21": _bedroom, "22": _alley}
	for key: String in scenes:
		if only.is_empty() or key in only:
			await scenes[key].call()
	get_tree().quit()


## Lets the game run without drawing, which is far quicker on a machine without a GPU.
## Needs --fixed-fps, and must go if the game ever uses GPU particles.
func _wait(seconds: float) -> void:
	RenderingServer.render_loop_enabled = false
	for i in int(seconds * 60.0):
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true


func _shot(shot_name: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_folder, shot_name])
	print("shot %s, %d triangles, %d draws" % [shot_name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])


## Opens a stage with everybody kept away, and puts the player somewhere.
func _open(night: int, stage: int, at: Vector3, yaw: float, pitch := -0.08, sky := "RAIN", people := 1.0) -> void:
	_main.spawning = false
	_main._begin(night, stage, {"owned": ["fists", "bat", "machete", "pistol", "rifle", "launcher"], "loaded": {"pistol": 8, "rifle": 5, "launcher": 1}, "spare": {"pistol": 24, "rifle": 10, "launcher": 2}, "current": "fists"}, [at.x, at.z])
	_main.story.elapsed = 110.0 if not _main.story.is_dead_hour() else 5.0
	_main.weather.hold(sky)
	_main.crowd.wanted = people
	if _main.story.is_dead_hour():
		await _wait(2.4)
	_main.player.reset(at)
	_main.player._direction = Vector3(-sin(yaw), 0, -cos(yaw))
	_main.player.body.rotation.y = yaw
	_main.camera_rig.yaw = yaw
	_main.camera_rig.pitch = pitch
	_main.camera_rig.snap()
	_main.hud.reset()


func _hunter(index: int, at: Vector3, chasing := true) -> Node:
	var hunter: Node = _main.hunters[index]
	hunter.arrive(at)
	if chasing:
		hunter.last_known = _main.player.global_position
		hunter.awareness = 1.0
		hunter._go_to("chase")
	return hunter


func _creature(index: int, at: Vector3) -> Node:
	var one: Node = _main.creatures[index]
	one.arrive(at)
	return one


func _arm(id: String) -> void:
	_main.player.take_up(id)


## A place in the first room of a kind: u and v grow towards its two streets.
func _in(kind: String, which: int, u: float, v: float, look: Vector2) -> Array:
	var room: Dictionary = _main._place_of([kind, which])
	var corner: Vector2 = room["corner"]
	return [room["centre"] + Vector3(u * corner.x, 0.05, v * corner.y), atan2(-look.x * corner.x, -look.y * corner.y)]


func _title() -> void:
	await _wait(1.2)
	await _shot("01-title")


func _street() -> void:
	await _open(0, 1, Vector3(-6.6, 0.05, 42.0), 0.12, -0.05)
	await _wait(3.0)
	await _shot("02-street")


func _home() -> void:
	var spot := _in("home", 0, 0.6, 1.4, Vector2(0.75, 1.0))
	await _open(0, 0, spot[0], spot[1])
	_main.hud.tell(_main.story.stage()["say"])
	await _wait(0.8)
	await _shot("03-home")


func _bedroom() -> void:
	var spot := _in("home", 0, -3.0, -5.0, Vector2(-1.0, -0.45))
	await _open(0, 0, spot[0], spot[1])
	await _wait(0.8)
	await _shot("21-room")


func _note() -> void:
	var spot := _in("home", 0, -4.0, -6.8, Vector2(0.0, -1.0))
	await _open(0, 0, spot[0], spot[1])
	await _wait(0.5)
	_main._read(_main.story.stage())
	await _shot("04-note")


func _followed() -> void:
	await _open(0, 2, Vector3(-6.4, 0.05, 30.0), 0.0, -0.05)
	await _wait(1.0)
	var hunter := _hunter(0, Vector3(-5.2, 0.05, 23.0), false)
	hunter.awareness = 1.0
	hunter.state = "shadow"
	await _wait(1.0)
	await _shot("05-followed")


func _alley() -> void:
	await _open(1, 2, Vector3(28.6, 0.05, 45.5), 0.0, -0.06, "RAIN", 0.0)
	_main.controls.press("crouch")
	await _wait(0.8)
	_hunter(2, Vector3(28.2, 0.05, 37.0), false).awareness = 0.4
	await _wait(0.3)
	await _shot("22-alley")


func _fight() -> void:
	await _open(1, 2, Vector3(-1.5, 0.05, 32.0), 0.45, -0.06, "RAIN", 0.0)
	_arm("bat")
	var one := _hunter(1, Vector3(-2.2, 0.05, 30.4))
	one._cooldown = 9.0
	_hunter(2, Vector3(-0.2, 0.05, 28.0))._cooldown = 9.0
	await _wait(0.4)
	_main.controls.press("attack")
	await _wait(0.36)
	await _shot("06-fight")


func _gun() -> void:
	await _open(2, 0, Vector3(-1.0, 0.05, 30.0), 0.1, -0.02, "STORM", 0.0)
	_arm("pistol")
	_main.player.aiming = true
	_hunter(0, Vector3(-1.0, 0.05, 18.0))
	_hunter(3, Vector3(-3.2, 0.05, 21.0))
	await _wait(0.5)
	_main.controls.press("attack")
	await _wait(0.05)
	await _shot("07-gun")
	_main.player.aiming = false


func _frozen() -> void:
	await _open(0, 3, Vector3(-6.6, 0.05, 42.0), 0.1, -0.05, "DEAD")
	await _wait(0.4)
	await _shot("08-dead-hour")


func _hollow() -> void:
	await _open(0, 3, Vector3(0.0, 0.05, 30.0), 0.0, -0.05, "DEAD")
	_arm("machete")
	for i in 5:
		_creature(i, Vector3(-3.4 + 1.7 * i, 0.05, 22.6 - 1.4 * (i % 3)))
	await _wait(0.5)
	await _shot("09-hollow")


func _mourner() -> void:
	await _open(1, 4, Vector3(0.0, 0.05, 30.0), 0.0, -0.04, "DEAD")
	_creature(8, Vector3(1.3, 0.05, 25.6))
	await _wait(0.4)
	await _shot("10-mourner")


func _keeper() -> void:
	await _open(2, 5, Vector3(-1.5, 0.05, 60.0), 0.0, 0.02, "DEAD")
	_creature(10, Vector3(-1.0, 0.05, 53.6)).mortal = false
	await _wait(0.6)
	await _shot("11-keeper")


func _bazooka() -> void:
	await _open(4, 2, Vector3(0.0, 0.05, 40.0), 0.0, -0.02, "DEAD")
	_arm("launcher")
	_main.player.aiming = true
	_creature(10, Vector3(0.7, 0.05, 27.0)).mortal = true
	for i in 3:
		_creature(i, Vector3(-3.0 + 3.0 * i, 0.05, 25.0))
	await _wait(0.4)
	_main.controls.press("attack")
	await _wait(0.2)
	await _shot("12-bazooka")
	await _wait(0.12)
	await _shot("23-explosion")
	_main.player.aiming = false


func _clinic() -> void:
	var spot := _in("ST. AGNES", 0, 1.0, 1.0, Vector2(-0.5, 1.0))
	await _open(3, 3, spot[0], spot[1], -0.08, "DEAD")
	await _wait(0.5)
	await _shot("13-clinic")


func _clocks() -> void:
	var spot := _in("CLOCKS", 0, 1.0, -4.0, Vector2(0.9, -0.9))
	await _open(1, 1, spot[0], spot[1])
	await _wait(0.6)
	await _shot("14-clocks")


func _diner() -> void:
	var spot := _in("diner", 0, 1.0, -7.0, Vector2(0.45, 1.0))
	await _open(0, 1, spot[0], spot[1])
	await _wait(0.8)
	await _shot("15-diner")


func _office() -> void:
	var spot := _in("VESPER GROUP", 0, 0.0, -7.6, Vector2(0.4, 1.0))
	await _open(1, 3, spot[0], spot[1])
	await _wait(0.6)
	await _shot("16-office")


func _garage() -> void:
	var spot := _in("GARAGE", 0, -5.0, 0.0, Vector2(1.0, 0.4))
	await _open(2, 0, spot[0], spot[1])
	await _wait(0.6)
	await _shot("17-garage")


func _shop() -> void:
	var spot := _in("PAWN SHOP", 0, 0.0, -4.6, Vector2(-1.0, 0.1))
	await _open(0, 2, spot[0], spot[1])
	await _wait(0.6)
	await _shot("20-pawn-shop")


func _police() -> void:
	await _open(1, 2, Vector3(-6.0, 0.05, 40.0), 0.1, -0.05)
	_arm("pistol")
	_main.player.wanted = 20.0
	_main.officers[0].arrive(Vector3(-5.0, 0.05, 32.0), _main.player.global_position)
	_main.officers[1].arrive(Vector3(-7.2, 0.05, 30.5), _main.player.global_position)
	await _wait(0.7)
	await _shot("18-police")


func _menus() -> void:
	await _open(0, 0, Vector3(-6.0, 0.05, 40.0), 0.1)
	_main.menus.help()
	await _shot("19-help")
	_main.menus.settings()
	await _shot("19-settings")
	_main.menus.morning(1, _main.Story.NIGHTS[0]["morning"])
	await _shot("19-morning")
	_main.menus.fallen("YOU DIED", "The hour took you. At four o'clock nobody will remember that you lived here.")
	await _shot("19-fallen")
