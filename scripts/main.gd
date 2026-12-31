## Puts the pieces together: the city, the hunt, the menus and the money.
extends Node

const Match := preload("res://scripts/match.gd")
const City := preload("res://scripts/city.gd")
const Weather := preload("res://scripts/weather.gd")
const Daylight := preload("res://scripts/daylight.gd")
const Runner := preload("res://scripts/runner.gd")
const Hunter := preload("res://scripts/hunter.gd")
const CameraRig := preload("res://scripts/camera_rig.gd")
const Controls := preload("res://scripts/controls.gd")
const Touch := preload("res://scripts/touch.gd")
const Hud := preload("res://scripts/hud.gd")
const Menus := preload("res://scripts/menus.gd")
const Sound := preload("res://scripts/sound.gd")
const Feel := preload("res://scripts/feel.gd")
const Save := preload("res://scripts/save.gd")
const Settings := preload("res://scripts/settings.gd")
const Updater := preload("res://scripts/updater.gd")

const SEED := 2024
const START := Vector3(4.0, 0.05, 21.8)
const KEYS := {KEY_J: "attack", KEY_Q: "dodge", KEY_SPACE: "jump", KEY_C: "crouch", KEY_E: "use"}
const HARM := Settings.HARM

var rules := Match.new()
var city: City
var daylight: Daylight
var weather := Weather.new()
var player: Runner
var hunters: Array[Hunter] = []
var camera_rig: CameraRig
var controls := Controls.new()
var touch: Touch
var hud: Hud
var menus: Menus
var sound: Sound
var feel: Feel
var updater: Updater
var playing := false
var touring := false  ## taking pictures: no menus of their own accord
var hour_shown := 19.6
var _random := RandomNumberGenerator.new()
var _asked := false
var _end := 0.0
var _won := false
var _arrivals := 0.0
var _slow_for := 0.0
var _view: Camera3D
var _told := {}


func _ready() -> void:
	get_tree().auto_accept_quit = true
	Settings.read()
	_random.randomize()
	city = City.new()
	add_child(city)
	city.build(SEED)
	daylight = Daylight.new()
	add_child(daylight)
	camera_rig = CameraRig.new()
	add_child(camera_rig)
	player = Runner.new()
	player.controls = controls
	player.camera = camera_rig
	add_child(player)
	camera_rig.target = player
	for i in Hunter.CAST.size():
		var hunter := Hunter.new()
		hunter.city = city
		hunter.target = player
		hunter.weather = weather
		add_child(hunter)
		hunter.setup(i)
		hunters.append(hunter)
	for hunter in hunters:
		hunter.others = hunters
		hunter.spotted.connect(_on_spotted)
		hunter.lost.connect(_on_lost)
		hunter.went_down.connect(_on_down)
		hunter.sound.connect(func(name: String, at: Vector3) -> void: sound.play_at(name, at))
	player.hunters = hunters
	sound = Sound.new()
	sound.ears = player
	add_child(sound)
	daylight.thunder.connect(func() -> void:
		await get_tree().create_timer(_random.randf_range(0.3, 1.4)).timeout
		sound.play("thunder", -8.0 if sound.indoors else 0.0))
	feel = Feel.new()
	add_child(feel)
	player.sound.connect(func(name: String) -> void: sound.play(name))
	player.struck.connect(_on_struck)
	player.hurt.connect(_on_hurt)
	player.caught.connect(_on_caught)
	rules_connect()
	_view = Camera3D.new()
	_view.fov = 52.0
	_view.far = 260.0
	add_child(_view)
	_screens()
	_apply_settings()
	player.reset(START)
	to_title()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			touring = true
			var shots: Node = load("res://scripts/shots.gd").new()
			add_child(shots)
			return
	if DisplayServer.get_name() != "headless":
		updater.check()


func rules_connect() -> void:
	rules.released.connect(func() -> void:
		hud.banner("THE HUNT IS ON", "Two hunters are on the street. Your tracker is live.")
		sound.play("reveal", -5.0))
	rules.warned.connect(func() -> void: hud.say("Your location goes out in ten seconds. Get ready to move."))
	rules.revealed.connect(_on_revealed)
	rules.paid.connect(func(amount: int) -> void:
		sound.play("cash")
		hud.say("Hour survived: +%s   %s" % [Match.cash(amount), Weather.ADVICE.get(weather.kind(rules.hour()), "")], 5.0))
	rules.survived.connect(func() -> void: _finish(true))


func _screens() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.player = player
	hud.hunters = hunters
	hud.city = city
	hud.rules = rules
	layer.add_child(hud)
	touch = Touch.new()
	touch.controls = controls
	touch.camera = camera_rig
	touch.pause_pressed.connect(pause)
	layer.add_child(touch)
	menus = Menus.new()
	menus.version = Updater.current_version()
	menus.process_mode = Node.PROCESS_MODE_ALWAYS
	menus.chosen.connect(_on_menu)
	menus.settings_changed.connect(_apply_settings)
	layer.add_child(menus)
	updater = Updater.new()
	updater.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(updater)
	updater.available.connect(func(info: Dictionary) -> void:
		if menus.current in ["title", "update"]:
			menus.update_offer(info))
	updater.progress.connect(menus.update_progress)
	updater.up_to_date.connect(func() -> void:
		if _asked:
			menus.notice("You have the newest version."))
	updater.failed.connect(func(message: String) -> void:
		if _asked or menus.current == "update":
			menus.notice(message))


func set_quality(level: int) -> void:
	daylight.set_quality(level)


func _apply_settings() -> void:
	Settings.apply(get_viewport(), self)
	camera_rig.sensitivity = Settings.look
	feel.vibrate = Settings.vibrate
	player.harm = HARM[Settings.difficulty]


# --- The run ------------------------------------------------------------------------------------

func to_title() -> void:
	get_tree().paused = false
	playing = false
	feel.clear()
	hud.visible = false
	touch.visible = false
	menus.career = Save.read()
	hour_shown = 19.6
	weather.hold("CLEAR")
	for hunter in hunters:
		hunter.leave_town()
	player.reset(START)
	player._direction = Vector3(0.35, 0, 1).normalized()
	_view.look_at_from_position(START + Vector3(0.6, 1.05, 3.1), START + Vector3(-1.15, 1.35, -1.5))
	_view.make_current()
	daylight.watcher = _view
	city.watcher = player
	sound.mood = "quiet"
	menus.title()


func start(contract: int) -> void:
	get_tree().paused = false
	menus.close()
	rules.over = false
	rules.elapsed = 0.0
	rules.money = 0
	rules.setup(contract)
	weather.setup(_random.randi(), rules.hours)
	hud.reset()
	hud.visible = true
	touch.visible = true
	touch.release_all()
	controls.clear()
	controls.sprint_toggle = false
	for hunter in hunters:
		hunter.leave_town()
	for kit in city.medkits:
		kit["used"] = false
		kit["node"].visible = true
	player.reset(START)
	camera_rig.yaw = 0.6
	camera_rig.pitch = -0.1
	camera_rig.snap()
	camera_rig.camera.make_current()
	daylight.watcher = camera_rig.camera
	playing = true
	_end = 0.0
	_arrivals = 0.0
	_told.clear()
	hud.say("Get off the main street. Find somewhere to hide before they arrive.", 6.0)


func _on_revealed(hour: int) -> void:
	hud.reveal()
	hud.banner("LOCATION REVEALED", "Hour %d of %d. Every hunter knows where you are." % [hour + 1, rules.hours])
	sound.play("reveal")
	feel.buzz(400)
	camera_rig.shake(0.3)
	for hunter in hunters:
		hunter.alert(player.global_position, true)


func _on_spotted(who: Hunter) -> void:
	if not _told.has(who):
		_told[who] = true
	hud.say("%s has seen you!" % who.who["name"], 2.5)
	feel.buzz(120)
	# The radio: anyone near comes to help.
	for hunter in hunters:
		if hunter != who and hunter.global_position.distance_to(who.global_position) < 50.0:
			hunter.alert(player.global_position, false)


func _on_lost(_who: Hunter) -> void:
	if not hunters.any(func(h: Hunter) -> bool: return h.is_chasing()):
		hud.say("They lost you. They are still looking.", 3.0)


func _on_down(who: Hunter) -> void:
	hud.say("%s is down, for now. Go." % who.who["name"], 3.0)
	feel.slow(0.25, 0.35)
	camera_rig.shake(0.35)


func _on_struck(_hunter: Hunter, heavy: bool) -> void:
	hud.bump()
	sound.play("hit_heavy" if heavy else "hit")
	feel.slow(0.05, 0.09 if heavy else 0.05)
	camera_rig.shake(0.42 if heavy else 0.22)
	camera_rig.kick(3.0 if heavy else 1.5)
	feel.buzz(35)


func _on_hurt(from: Vector3) -> void:
	hud.hurt(from)
	camera_rig.shake(0.5)
	feel.buzz(90)


func _on_caught() -> void:
	sound.play("caught")
	feel.slow(0.3, 1.2)
	_finish(false)


func _finish(won: bool) -> void:
	if _end > 0.0:
		return
	_won = won
	_end = 1.6 if won else 3.2
	rules.stop()
	touch.release_all()
	touch.visible = false
	if won:
		player.leave()
		for hunter in hunters:
			hunter.leave_town()
		sound.play("cash")


func _results() -> void:
	playing = false
	hud.visible = false
	var career := Save.read()
	var best: bool = rules.money > int(career.get("best", 0))
	career["best"] = maxi(rules.money, int(career.get("best", 0)))
	career["runs"] = int(career.get("runs", 0)) + 1
	career["wins"] = int(career.get("wins", 0)) + (1 if _won else 0)
	if not touring:
		Save.write(career)
	sound.mood = "quiet"
	menus.result(_won, rules, best and rules.money > 0)


func _on_menu(action: String) -> void:
	sound.play("click")
	if action.begins_with("run"):
		start(int(action.trim_prefix("run")))
		return
	match action:
		"title":
			to_title()
		"quit":
			get_tree().paused = false
			rules.stop()
			to_title()
		"resume":
			_resume()
		"update":
			_asked = true
			updater.check()
		"download":
			_asked = true
			updater.download()
		"later":
			_asked = false
			menus.title()


func pause() -> void:
	if not playing or _end > 0.0 or get_tree().paused:
		return
	touch.release_all()
	menus.pause()
	get_tree().paused = true


func _resume() -> void:
	get_tree().paused = false
	menus.close()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if get_tree().paused and menus.current == "pause":
				_resume()
			elif playing:
				pause()
			elif menus.current == "title":
				get_tree().quit()
			else:
				menus.title()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if is_inside_tree() and playing and not touring:
				pause()


# --- Every frame ----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if playing:
		hour_shown = rules.time_of_day()
		weather.update(rules.elapsed / Match.HOUR)
		hud.weather = weather.kind(rules.elapsed / Match.HOUR)
	daylight.indoors = playing and not city.room_at(camera_rig.camera.global_position).is_empty()
	daylight.show_hour(hour_shown, weather.now, delta)
	city.update(delta, daylight.lamp_power)
	sound.raining = weather.now["rain"]
	sound.indoors = daylight.indoors
	hud.camera_yaw = camera_rig.yaw
	if not playing:
		return
	_keyboard()
	controls.tick(delta)
	if _end > 0.0:
		_end -= delta
		if _end <= 0.0:
			_results()
	else:
		rules.tick(delta)
		_send_hunters(delta)
		_offer_use()
	var chasing := hunters.filter(func(h: Hunter) -> bool: return h.is_chasing())
	var near := hunters.filter(func(h: Hunter) -> bool: return h.is_active() and h.global_position.distance_to(player.global_position) < 26.0)
	sound.mood = "chase" if not chasing.is_empty() else ("hunt" if not near.is_empty() or rules.until_reveal() < Match.WARNING else "quiet")
	sound.heartbeat = player.health < 35.0 or (player.is_hidden() and not near.is_empty())
	camera_rig.crowd = chasing.size()
	camera_rig.hidden = player.is_hidden()
	camera_rig.sprinting = player.sprinting
	camera_rig.focus = player._nearest(2.6) if player.state == "punch" else null
	camera_rig.update(delta, controls.move)
	touch.crouching = player.crouching
	touch.in_hiding = player.is_hidden()
	_watch_speed(delta)


func _keyboard() -> void:
	if DisplayServer.is_touchscreen_available() or DisplayServer.get_name() == "headless" or touring:
		return
	controls.move = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var walk := Vector2(int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)), int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	if walk != Vector2.ZERO:
		controls.move = walk.normalized()
	controls.sprint_key = Input.is_physical_key_pressed(KEY_SHIFT)


## On a computer, dragging with the mouse looks around.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask != 0 and playing and not DisplayServer.is_touchscreen_available():
		camera_rig.turn(event.relative * 0.004)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or not playing:
		return
	if event.physical_keycode == KEY_ESCAPE:
		pause()
	elif KEYS.has(event.physical_keycode):
		controls.press(KEYS[event.physical_keycode])


func _send_hunters(delta: float) -> void:
	_arrivals -= delta
	if _arrivals > 0.0:
		return
	var out := hunters.filter(func(h: Hunter) -> bool: return h.state != "away").size()
	if out < rules.hunters():
		_arrivals = 2.0
		var hunter := hunters[out]
		hunter.arrive(city.away_from(player.global_position, 62.0, _random) + Vector3(0, 0.05, 0))
		if out >= 2:
			hud.say("%s has joined the hunt." % hunter.who["name"])


func _offer_use() -> void:
	touch.use_label = ""
	if player.is_hidden():
		touch.use_label = "Get out"
		touch.use_icon = "use"
		if controls.consume("use"):
			player.leave()
		return
	if player.state != "move":
		return
	for kit in city.medkits:
		if not kit["used"] and player.health < 99.0 and player.global_position.distance_to(kit["position"]) < 1.5:
			touch.use_label = "First aid"
			touch.use_icon = "medkit"
			if controls.consume("use"):
				kit["used"] = true
				player.busy("Interact", func() -> void:
					player.health = minf(100.0, player.health + 60.0)
					kit["node"].visible = false
					sound.play("heal"))
			return
	for spot in city.hides:
		if player.global_position.distance_to(spot["front"]) < 1.5 or player.global_position.distance_to(spot["position"]) < 1.7:
			touch.use_label = "Hide"
			touch.use_icon = "hide"
			if controls.consume("use"):
				player.hide_in(spot)
			return


## A phone that cannot keep up gets a lighter picture, unless its owner chose one.
func _watch_speed(delta: float) -> void:
	if Settings.chosen or Settings.quality == 0 or touring or DisplayServer.get_name() == "headless":
		return
	_slow_for = _slow_for + delta if delta > 1.0 / 26.0 else maxf(0.0, _slow_for - delta * 2.0)
	if _slow_for > 4.0:
		_slow_for = 0.0
		Settings.quality -= 1
		_apply_settings()
