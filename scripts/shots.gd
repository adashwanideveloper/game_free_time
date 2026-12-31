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
	var scenes := {"01": _title, "02": _street, "03": _alley, "04": _chase, "05": _fight, "06": _reveal, "07": _hiding, "08": _day, "09": _dusk, "10": _menus, "11": _caught, "20": _shop, "21": _diner, "22": _garage, "23": _fog, "24": _storm}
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


## Starts a run at a given moment and place, with every hunter under our control.
func _run(contract: int, seconds: float, at: Vector3, yaw: float, pitch := -0.08, sky := "RAIN") -> void:
	_main.start(contract)
	_main.rules.elapsed = seconds
	_main.rules.money = _main.rules.total(_main.rules.hour())
	_main.hud._money_shown = _main.rules.money
	_main._arrivals = 9999.0
	_main.player.reset(at)
	_main.player._direction = Vector3(-sin(yaw), 0, -cos(yaw))
	_main.player.body.rotation.y = yaw
	_main.camera_rig.yaw = yaw
	_main.camera_rig.pitch = pitch
	_main.camera_rig.snap()
	_main.hud.say("", 0.0)
	_main.weather.hold(sky)


func _hunter(index: int, at: Vector3, chasing := true) -> Node:
	var hunter: Node = _main.hunters[index]
	hunter.arrive(at)
	if chasing:
		hunter.last_known = _main.player.global_position
		hunter.awareness = 1.0
		hunter._go_to("chase")
	return hunter


func _title() -> void:
	await _wait(1.2)
	await _shot("01-title")


func _street() -> void:
	_run(1, 95.0, Vector3(1.4, 0.05, 36.0), -0.12)
	await _wait(1.0)
	await _shot("02-street")


func _alley() -> void:
	_run(1, 150.0, Vector3(28.6, 0.05, 45.5), 0.0)
	_main.controls.press("crouch")
	await _wait(1.0)
	_hunter(0, Vector3(28.2, 0.05, 37.0), false).awareness = 0.4
	await _wait(0.3)
	await _shot("03-alley")


func _chase() -> void:
	_run(2, 760.0, Vector3(1.5, 0.05, 10.0), PI + 0.5)
	_hunter(0, Vector3(0.0, 0.05, 2.0))
	_hunter(1, Vector3(3.0, 0.05, 0.0))
	_main.controls.move = Vector2(-0.45, -1.5)
	await _wait(1.0)
	_main.camera_rig.yaw = PI + 2.75
	_main.camera_rig.snap()
	await _shot("04-chase")
	_main.controls.clear()


func _fight() -> void:
	_run(1, 260.0, Vector3(0.6, 0.05, 28.0), 0.5)
	var hunter := _hunter(1, Vector3(0.0, 0.05, 26.5))
	hunter._cooldown = 9.0
	await _wait(0.5)
	_main.controls.press("attack")
	await _wait(0.20)
	await _shot("05-fight")


func _reveal() -> void:
	_run(1, 239.0, Vector3(-0.6, 0.05, -30.0), 0.0)
	_hunter(0, Vector3(-20.0, 0.05, -56.0), false)
	_hunter(2, Vector3(3.0, 0.05, -52.0), false)
	await _wait(1.5)
	await _shot("06-reveal")


func _hiding() -> void:
	_run(1, 300.0, Vector3(0, 0.05, 30.0), 0.0)
	var spot: Dictionary = _main.city.hides.filter(func(h: Dictionary) -> bool: return h["kind"] == "van")[0]
	_main.player.hide_in(spot)
	var out: Vector3 = (spot["front"] - spot["position"]).normalized()
	_main.camera_rig.yaw = atan2(-out.x, -out.z) + 0.35
	_hunter(4, _main.city.open_place(spot["front"] + out.rotated(Vector3.UP, 0.5) * 4.5) + Vector3(0, 0.05, 0), false)
	await _wait(0.5)
	await _shot("07-hiding")


func _day() -> void:
	_run(2, 100.0, Vector3(1.0, 0.05, 50.0), 0.0, -0.08, "CLEAR")
	await _wait(1.0)
	await _shot("08-day")


func _dusk() -> void:
	_run(0, 30.0, Vector3(-52.6, 0.05, 40.0), 0.25, -0.08, "CLEAR")
	await _wait(1.0)
	await _shot("09-dusk")


func _menus() -> void:
	_main.to_title()
	_main.menus.contracts()
	await _wait(0.3)
	await _shot("10-contracts")
	_main.menus.help()
	await _shot("11-help")
	_main.menus.settings()
	await _shot("12-settings")


func _caught() -> void:
	_run(1, 380.0, Vector3(2.0, 0.05, 20.0), 0.3)
	_main._finish(false)
	_main._results()
	await _wait(0.2)
	await _shot("13-caught")


## Stands inside the first building of a kind, looking at the streets or back into the room.
func _inside(kind: String, contract: int, seconds: float, u: float, v: float, look: Vector2, sky: String) -> Vector3:
	var room: Dictionary = _main.city.rooms.filter(func(r: Dictionary) -> bool: return r["kind"] == kind and r["lit"])[0]
	var centre: Vector3 = room["centre"]
	var corner := Vector2(1 if fposmod(centre.x + 112.0, 56.0) > 28.0 else -1, 1 if fposmod(centre.z + 112.0, 56.0) > 28.0 else -1)
	_run(contract, seconds, centre + Vector3(u * corner.x, 0.05, v * corner.y), atan2(-look.x * corner.x, -look.y * corner.y), -0.08, sky)
	return centre


func _shop() -> void:
	_inside("shop", 1, 150.0, 0.0, -5.0, Vector2(0.25, 1.0), "RAIN")
	await _wait(0.8)
	await _shot("20-shop")


func _diner() -> void:
	_inside("diner", 1, 200.0, 6.9, 0.0, Vector2(-1.0, -0.35), "RAIN")
	await _wait(0.8)
	await _shot("21-diner")


func _garage() -> void:
	_inside("garage", 1, 200.0, -6.0, 0.0, Vector2(1.0, 0.2), "RAIN")
	await _wait(0.8)
	await _shot("22-garage")


func _fog() -> void:
	_run(2, 1000.0, Vector3(1.0, 0.05, -20.0), 0.0, -0.06, "FOG")
	_hunter(0, Vector3(-1.5, 0.05, -34.0), false)
	await _wait(1.0)
	await _shot("23-fog")


func _storm() -> void:
	_run(1, 200.0, Vector3(-1.0, 0.05, -76.0), PI, -0.04, "STORM")
	await _wait(1.0)
	_main.daylight.strike()
	await _shot("24-storm")
