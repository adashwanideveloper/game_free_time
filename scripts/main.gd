## Puts the pieces together: the city and its people, the story, the hunters and the dead hour.
extends Node

const Story := preload("res://scripts/story.gd")
const City := preload("res://scripts/city.gd")
const Weather := preload("res://scripts/weather.gd")
const Daylight := preload("res://scripts/daylight.gd")
const Runner := preload("res://scripts/runner.gd")
const Hunter := preload("res://scripts/hunter.gd")
const Creature := preload("res://scripts/creature.gd")
const Officer := preload("res://scripts/officer.gd")
const Crowd := preload("res://scripts/crowd.gd")
const Projectile := preload("res://scripts/projectile.gd")
const Arms := preload("res://scripts/arms.gd")
const Fx := preload("res://scripts/fx.gd")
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
const Surfaces := preload("res://scripts/surfaces.gd")

const SEED := 2024
const START := Vector3(4.0, 0.05, 21.8)  ## where the title picture is taken
const KEYS := {KEY_J: "attack", KEY_Q: "dodge", KEY_SPACE: "jump", KEY_C: "crouch", KEY_E: "use", KEY_TAB: "swap", KEY_R: "reload", KEY_K: "aim", KEY_F: "light"}
const HARM := Settings.HARM
const HOLLOWS := 8
const CROWD := [8, 13, 18]  ## people near the player, by graphics quality
const CHIME := 34.0  ## seconds between the calls of the watch

var story := Story.new()
var city: City
var daylight: Daylight
var weather := Weather.new()
var player: Runner
var crowd: Crowd
var hunters: Array[Hunter] = []
var creatures: Array[Creature] = []
var officers: Array[Officer] = []
var foes: Array = []  ## all of them; shared with the player and the screen
var camera_rig: CameraRig
var flashlight: SpotLight3D
var controls := Controls.new()
var touch: Touch
var hud: Hud
var menus: Menus
var sound: Sound
var feel: Feel
var fx: Fx
var updater: Updater
var playing := false
var touring := false  ## taking pictures: no menus of their own accord
var hour_shown := 23.4
var home := {}  ## the player's flat
var goal := Vector3.INF  ## where the stage wants the player
var spawning := true  ## off in tests and pictures, which place everybody themselves
var _random := RandomNumberGenerator.new()
var _asked := false
var _end := 0.0
var _ending := ""  ## "dead", "arrested", "night" or "finished"
var _arrivals := 0.0
var _slow_for := 0.0
var _view: Camera3D
var _thing: Node3D  ## what the stage wants read
var _keeper_down := false
var _chime := 0.0
var _flicker := 0.0
var _dim := 0.0
var _boxes: Array = []
var _drops: Array = []  ## things made while playing


func _ready() -> void:
	get_tree().auto_accept_quit = true
	Settings.read()
	_random.randomize()
	city = City.new()
	add_child(city)
	city.build(SEED)
	home = city.rooms_of("home", Vector3(11, 0, 39)).filter(func(r: Dictionary) -> bool: return r["lit"])[0]
	daylight = Daylight.new()
	add_child(daylight)
	camera_rig = CameraRig.new()
	add_child(camera_rig)
	flashlight = SpotLight3D.new()
	flashlight.light_color = Color("fff0d2")
	flashlight.spot_range = 24.0
	flashlight.spot_angle = 27.0
	flashlight.spot_angle_attenuation = 0.7
	flashlight.spot_attenuation = 0.8
	flashlight.light_specular = 0.4
	flashlight.visible = false
	camera_rig.camera.add_child(flashlight)
	flashlight.position = Vector3(0.18, -0.12, -0.5)
	player = Runner.new()
	player.controls = controls
	player.camera = camera_rig
	add_child(player)
	camera_rig.target = player
	fx = Fx.new()
	add_child(fx)
	crowd = Crowd.new()
	crowd.city = city
	crowd.player = player
	crowd.camera = camera_rig.camera
	add_child(crowd)
	for i in Hunter.CAST.size():
		var hunter := Hunter.new()
		hunter.weather = weather
		hunter.crowd = crowd
		_enlist(hunter, hunters)
		hunter.setup(i)
		hunter.spotted.connect(_on_spotted)
		hunter.lost.connect(_on_lost)
		hunter.went_down.connect(_on_down)
		hunter.fired.connect(func(from: Vector3, to: Vector3) -> void:
			fx.muzzle(from, (to - from).normalized())
			fx.tracer(from, to)
			crowd.panic(from, 32.0))
	for i in HOLLOWS + 3:
		var creature := Creature.new()
		creature.camera = camera_rig.camera
		_enlist(creature, creatures)
		creature.setup("hollow" if i < HOLLOWS else ("mourner" if i < HOLLOWS + 2 else "keeper"))
		creature.went_down.connect(_on_creature_down)
	for i in 2:
		var officer := Officer.new()
		officer.hunters = hunters
		_enlist(officer, officers)
		officer.setup(i)
		officer.arrested.connect(func() -> void: _finish("arrested"))
		officer.spoke.connect(func(words: String) -> void: hud.say(words, 3.0))
	player.foes = foes
	sound = Sound.new()
	sound.ears = player
	add_child(sound)
	daylight.thunder.connect(func() -> void:
		await get_tree().create_timer(_random.randf_range(0.3, 1.4)).timeout
		sound.play("thunder", -8.0 if sound.indoors else 0.0))
	feel = Feel.new()
	add_child(feel)
	player.sound.connect(func(name: String) -> void: sound.play(_floor(player.global_position) if name == "step" else name))
	player.struck.connect(_on_struck)
	player.hurt.connect(_on_hurt)
	player.caught.connect(func() -> void:
		sound.play("caught")
		feel.slow(0.3, 1.2)
		_finish("dead"))
	player.fired.connect(_on_fired)
	player.hurled.connect(_on_hurled)
	player.silenced.connect(func(_foe: Node3D) -> void:
		sound.play("hit_blade" if player.arms.info().get("blade", false) else "hit_heavy")
		feel.slow(0.2, 0.25))
	crowd.scream.connect(func(at: Vector3) -> void: sound.play_at("scream", at))
	crowd.called.connect(_on_called)
	story.began.connect(_on_stage)
	story.struck.connect(_on_three)
	story.resumed.connect(_on_four)
	story.night_over.connect(func() -> void: _finish("night"))
	story.finished.connect(func() -> void: _finish("finished"))
	_view = Camera3D.new()
	_view.fov = 50.0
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


func _enlist(one: CharacterBody3D, group: Array) -> void:
	one.city = city
	one.target = player
	one.others = foes
	one.sound.connect(func(name: String, at: Vector3) -> void:
		sound.play_at(_floor(at) if name == "step" else name, at))
	add_child(one)
	group.append(one)
	foes.append(one)


## What a foot lands on.
func _floor(at: Vector3) -> String:
	var room := city.room_at(at)
	if room.is_empty():
		return "step_wet" if weather.now["rain"] > 0.3 and _random.randf() < 0.45 else "step_stone"
	return "step_wood" if room["kind"] in ["home", "office"] else ("step_stone" if room["kind"] == "garage" else "step_tile")


func _screens() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.player = player
	hud.foes = foes
	hud.crowd = crowd
	hud.city = city
	hud.story = story
	layer.add_child(hud)
	touch = Touch.new()
	touch.controls = controls
	touch.camera = camera_rig
	touch.arms = player.arms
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
	crowd.setup(CROWD[level])


func _apply_settings() -> void:
	Settings.apply(get_viewport(), self)
	camera_rig.sensitivity = Settings.look
	feel.vibrate = Settings.vibrate
	player.harm = HARM[Settings.difficulty]


# --- Beginning, dying and going on ---------------------------------------------------------------

func to_title() -> void:
	get_tree().paused = false
	playing = false
	story.running = false
	feel.clear()
	hud.visible = false
	touch.visible = false
	flashlight.visible = false
	menus.career = Save.read()
	hour_shown = 23.4
	weather.hold("OVERCAST")
	_clear_street()
	_wake_city()
	player.arms.unpack({})
	player.reset(START)
	player._direction = Vector3(0.35, 0, 1).normalized()
	_view.look_at_from_position(START + Vector3(0.6, 1.05, 3.1), START + Vector3(-1.15, 1.35, -1.5))
	_view.make_current()
	daylight.watcher = _view
	city.watcher = player
	crowd.wanted = 0.8
	crowd.fill()
	sound.mood = "quiet"
	menus.title()


func _clear_street() -> void:
	for one: Node in foes:
		one.leave_town()
	for drop in _drops:  # untyped: some have already burst
		if is_instance_valid(drop):
			drop.queue_free()
	_drops.clear()
	crowd.clear()


## Lights on, clocks going, everybody moving.
func _wake_city() -> void:
	city.power = 1.0
	crowd.frozen = false
	daylight.dead = 0.0


## Starts from the last checkpoint, or anew.
func start(fresh: bool) -> void:
	var career := Save.read()
	if fresh:
		career.erase("night")
		career.erase("stage")
		career.erase("arms")
		career.erase("place")
	_begin(int(career.get("night", 0)), int(career.get("stage", 0)), career.get("arms", {}), career.get("place", []))


func _begin(night: int, at_stage: int, arms: Dictionary, place: Array) -> void:
	get_tree().paused = false
	menus.close()
	_end = 0.0
	_ending = ""
	_clear_street()
	_wake_city()
	hud.reset()
	hud.visible = true
	touch.visible = true
	touch.release_all()
	controls.clear()
	controls.sprint_toggle = false
	for kit in city.medkits:
		kit["used"] = false
		kit["node"].visible = true
	for item in city.loot:
		item["taken"] = false
		item["node"].visible = night + 1 >= int(item.get("from", 1))
	player.arms.unpack(arms)
	player.light_on = false
	var at: Vector3 = Vector3(place[0], 0.05, place[1]) if place.size() == 2 else _at_home()
	player.reset(at)
	camera_rig.yaw = _homeward_yaw() if place.size() != 2 else camera_rig.yaw
	camera_rig.pitch = -0.1
	camera_rig.snap()
	camera_rig.camera.make_current()
	daylight.watcher = camera_rig.camera
	playing = true
	story.begin(night, at_stage)
	crowd.fill()
	if at_stage == 0:
		hud.banner("NIGHT %d" % (night + 1), story.title(), Hud.PAPER, 4.5)


func _at_home() -> Vector3:
	var corner: Vector2 = home["corner"]
	return home["centre"] + Vector3(1.0 * corner.x, 0.05, 1.0 * corner.y)


## Facing the child's room.
func _homeward_yaw() -> float:
	var corner: Vector2 = home["corner"]
	return atan2(corner.x * 0.55, corner.y)


func _place_of(at: Array) -> Dictionary:
	if at[0] == "home" and int(at[1]) == 0:
		return home
	var found := city.rooms_of(at[0], home["centre"]).filter(func(r: Dictionary) -> bool: return r != home)
	return found[mini(int(at[1]) - (1 if at[0] == "home" else 0), found.size() - 1)]


func _on_stage() -> void:
	var stage := story.stage()
	_arrivals = 6.0
	_keeper_down = false
	if _thing:
		_thing.queue_free()
		_thing = null
	goal = Vector3.INF
	if stage.has("at"):
		var room := _place_of(stage["at"])
		goal = room["centre"]
		if stage["do"] in ["read", "choose"]:
			var spots := city.clues.filter(func(c: Dictionary) -> bool: return city.rooms[c["room"]] == room)
			goal = spots[mini(stage["at"][2], spots.size() - 1)]["position"]
			_thing = load("res://assets/props/%s.glb" % stage["prop"]).instantiate()
			Surfaces.dress(_thing, "paint", not room["lit"])
			add_child(_thing)
			_thing.global_position = goal
			_thing.scale = Vector3.ONE * (2.4 if stage["prop"] == "watch" else 1.0)
	crowd.wanted = stage.get("people", 0.0)
	if stage.has("sky"):
		weather.turn(stage["sky"])
	hud.task(stage["goal"])
	if stage.has("say"):
		hud.tell(stage["say"])
	for hunter in hunters:
		if hunter.is_active() and hunters.find(hunter) >= int(stage.get("hunters", 0)) and not stage.get("dead", false):
			hunter.run_off()
	if stage["do"] == "survive" and not stage.get("dead", false):
		for hunter in hunters:
			hunter.alert(player.global_position, true)
		_arrivals = 1.0
	if playing and not touring:
		_save_checkpoint()


func _save_checkpoint() -> void:
	var career := Save.read()
	career["night"] = story.night
	career["stage"] = story.index
	career["arms"] = player.arms.pack()
	# A stage of the dead hour begins on the pavement at the last safe place.
	var at := player.global_position
	career["place"] = [at.x, at.z]
	Save.write(career)


## The clocks strike three.
func _on_three() -> void:
	sound.play("toll")
	feel.buzz(600)
	camera_rig.shake(0.5)
	hud.banner("3:00", "The city has stopped.", Color("bcd6ff"), 4.5)
	for hunter in hunters:
		hunter.leave_town()
	for officer in officers:
		officer.leave_town()
	player.wanted = 0.0
	crowd.fill()
	crowd.frozen = true
	weather.turn("DEAD")
	player.light_on = true
	_chime = CHIME * 0.6
	_arrivals = 2.5
	create_tween().tween_property(city, "power", 0.0, 1.4)
	create_tween().tween_property(daylight, "dead", 1.0, 2.2)


func _on_four() -> void:
	for creature in creatures:
		creature.leave_town()
	crowd.frozen = false
	create_tween().tween_property(city, "power", 1.0, 1.0)
	create_tween().tween_property(daylight, "dead", 0.0, 1.5)


func _finish(how: String) -> void:
	if _end > 0.0 or not playing:
		return
	_ending = how
	_end = {"dead": 3.2, "arrested": 1.6}.get(how, 2.0)
	story.running = false
	touch.release_all()
	touch.visible = false
	if how in ["night", "finished"]:
		player.leave()
		_on_four()
		sound.play("chime")
	elif how == "arrested":
		player.state = "busy"
		player._after = Callable()
		sound.play("radio")


func _results() -> void:
	playing = false
	hud.visible = false
	feel.clear()
	sound.mood = "quiet"
	flashlight.visible = false
	var career := Save.read()
	match _ending:
		"night", "finished":
			career["nights"] = maxi(int(career.get("nights", 0)), story.night + 1)
			career["night"] = story.night + 1
			career["stage"] = 0
			career["arms"] = player.arms.pack()
			career.erase("place")
			if not touring:
				Save.write(career)
			menus.morning(story.night + 1, story.morning())
		"dead":
			menus.fallen("YOU DIED", "The hour took you. At four o'clock nobody will remember that you lived here." if story.is_dead_hour() or story.stage().get("dead", false) else "Two men carry something to a car. The street looks the other way.")
		"arrested":
			menus.fallen("ARRESTED", "They take your weapons and your watch. In the cell, at three o'clock, you fall asleep like everybody else.")


func _on_menu(action: String) -> void:
	sound.play("click")
	match action:
		"new":
			start(true)
		"continue", "again", "next":
			start(false)
		"title", "quit":
			to_title()
		"read":
			_resume()
			story.advance()
		"stop", "stay":
			get_tree().paused = false
			var career := Save.read()
			career["ending"] = action
			career["nights"] = maxi(int(career.get("nights", 0)), story.night + 1)
			career["night"] = Story.NIGHTS.size()
			career["stage"] = 0
			career["arms"] = player.arms.pack()
			career.erase("place")
			if not touring:
				Save.write(career)
			story.running = false
			playing = false
			hud.visible = false
			touch.visible = false
			_wake_city()
			for creature in creatures:
				creature.leave_town()
			sound.play("toll" if action == "stop" else "chime")
			sound.mood = "quiet"
			menus.ending(Story.ENDINGS[action][0], Story.ENDINGS[action][1])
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
			elif menus.current in ["settings", "help", "notice"]:
				menus.title()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if is_inside_tree() and playing and not touring:
				pause()


# --- What happens --------------------------------------------------------------------------------

func _on_spotted(who: Hunter) -> void:
	hud.say("%s has seen you!" % who.who["name"], 2.5)
	sound.play("reveal", -9.0)
	feel.buzz(120)
	# The radio: anyone near comes to help.
	for hunter in hunters:
		if hunter != who and hunter.global_position.distance_to(who.global_position) < 55.0:
			hunter.alert(player.global_position, false)


func _on_lost(_who: Hunter) -> void:
	if not hunters.any(func(h: Hunter) -> bool: return h.is_chasing()):
		hud.say("They lost you. They are still looking.", 3.0)


func _on_down(who: Hunter) -> void:
	hud.say("%s is dead." % who.who["name"] if who.dead else "%s is out cold. Not for long." % who.who["name"], 3.0)
	feel.slow(0.25, 0.3)
	camera_rig.shake(0.3)
	fx.burst("blood", who.global_position + Vector3(0, 1.2, 0), Vector3.UP, 1.2)
	var stage := story.stage()
	if story.running and stage["do"] == "beat" and stage["who"] is int and hunters.find(who) == int(stage["who"]):
		hud.say("You have what you came for.", 3.0)
		story.advance()


func _on_creature_down(who: Creature) -> void:
	fx.burst("black", who.global_position + Vector3(0, 1.0, 0), Vector3.UP, 1.5)
	var tween := who.create_tween()
	tween.tween_interval(2.5)
	tween.tween_callback(func() -> void:
		if who.state == "down":
			fx.burst("black", who.global_position + Vector3(0, 0.3, 0), Vector3.UP, 1.2)
			who.leave_town())
	if who.kind == "keeper":
		_keeper_down = true
		sound.play("toll")
		feel.slow(0.2, 1.0)
		if story.running and story.stage().get("who", "") is String and story.stage().get("who", "") == "keeper":
			story.advance()


func _on_struck(foe: Node3D, heavy: bool, result: String) -> void:
	var at := foe.global_position + Vector3(0, 1.3, 0) + (player.global_position - foe.global_position).normalized() * 0.25
	if result == "block":
		fx.burst("spark", at, Vector3.UP, 0.6)
		sound.play("hit")
		camera_rig.shake(0.15)
		return
	hud.bump()
	var armed := player.is_armed()
	sound.play("hit_blade" if player.arms.info().get("blade", false) else ("hit_heavy" if heavy or armed else "hit"))
	fx.burst("black" if foe is Creature else "blood", at, (foe.global_position - player.global_position).normalized() + Vector3.UP * 0.4, 1.0 if armed else 0.3)
	feel.slow(0.05, 0.10 if heavy or armed else 0.05)
	camera_rig.shake(0.42 if heavy else 0.24)
	camera_rig.kick(3.0 if heavy else 1.5)
	feel.buzz(35)
	crowd.panic(player.global_position, 22.0)


func _on_hurt(from: Vector3) -> void:
	hud.hurt(from)
	camera_rig.shake(0.5)
	feel.buzz(90)
	fx.burst("blood", player.global_position + Vector3(0, 1.2, 0), (player.global_position - from).normalized(), 0.6)
	crowd.panic(player.global_position, 18.0)


func _on_fired(from: Vector3, to: Vector3, hit: Node3D) -> void:
	var way := (to - from).normalized()
	sound.play(player.arms.info()["sound"])
	fx.muzzle(from, way)
	fx.tracer(from, to)
	camera_rig.shake(0.3 if player.arms.current == "rifle" else 0.18)
	feel.buzz(30)
	if hit:
		hud.bump()
		fx.burst("black" if hit is Creature else "blood", to, -way + Vector3.UP * 0.3, 1.0)
		sound.play_at("hit_flesh", to)
	else:
		fx.burst("dust", to, -way, 0.7)
		fx.burst("spark", to, -way, 0.3)
		sound.play_at("impact", to)
	_loud(from, 70.0)


## A noise nobody can miss.
func _loud(at: Vector3, reach: float) -> void:
	crowd.panic(at, 38.0)
	for one: Node3D in foes:
		if one is Officer or one.global_position.distance_to(at) > reach:
			continue
		one.alert(at, false)


func _on_hurled(from: Vector3, velocity: Vector3, id: String) -> void:
	var thing := Projectile.new()
	add_child(thing)
	_drops.append(thing)
	thing.launch(id, from, velocity)
	thing.bounced.connect(func(at: Vector3) -> void: sound.play_at("bounce", at))
	thing.burst.connect(_explode)
	if id == "launcher":
		sound.play("shot_rocket")
		fx.muzzle(from, velocity.normalized())
		camera_rig.shake(0.6)
		_loud(from, 70.0)


func _explode(at: Vector3, id: String) -> void:
	var info: Dictionary = Arms.ALL[id]
	var reach: float = info["radius"]
	fx.explode(at)
	sound.play_at("explosion", at, 10.0)
	camera_rig.shake(clampf(1.4 - at.distance_to(player.global_position) * 0.045, 0.1, 1.0))
	feel.buzz(250)
	for one: Node3D in foes:
		var far := one.global_position.distance_to(at)
		if one.is_active() and far < reach and one.sees_past_walls(at + Vector3(0, 0.4, 0), one.global_position + Vector3(0, 1.2, 0)):
			one.take_hit(float(info["damage"]) * (1.0 - 0.7 * far / reach), at, true, "rocket", id)
			hud.bump()
	var near := player.global_position.distance_to(at)
	if near < reach * 0.8:
		player.take_hit(75.0 * (1.0 - near / reach), at)
	_loud(at, 90.0)


func _on_called(at: Vector3) -> void:
	if story.is_dead_hour() or not playing:
		return
	hud.say("Someone has called the police.", 3.0)
	sound.siren(16.0)
	for officer in officers:
		if not officer.is_active():
			officer.arrive(city.away_from(at, 38.0, _random) + Vector3(0, 0.05, 0), at)
		else:
			officer.last_known = at


# --- Every frame ----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if playing and story.running:
		hour_shown = story.time_of_day()
	weather.ease(delta)
	daylight.indoors = playing and not city.room_at(camera_rig.camera.global_position).is_empty()
	daylight.show_hour(hour_shown, weather.now, delta)
	city.update(delta, daylight.lamp_power)
	crowd.update(delta)
	sound.raining = weather.now["rain"]
	sound.indoors = daylight.indoors
	hud.camera_yaw = camera_rig.yaw
	hud.goal = goal
	if not playing:
		sound.people = 0.4
		sound.dead = false
		sound.whisper = 0.0
		return
	_keyboard()
	controls.tick(delta)
	if _end > 0.0:
		_end -= delta
		if _end <= 0.0:
			_results()
	elif story.running:
		story.tick(delta)
		if story.running:
			_reach_goal()
			if spawning:
				_send(delta)
			_offer_use()
			_watch(delta)
	_moods()
	camera_rig.hidden = player.is_hidden()
	camera_rig.sprinting = player.sprinting
	camera_rig.aiming = player.aiming
	camera_rig.low = player.crouching
	camera_rig.focus = player._nearest(2.6) if player.state == "punch" else null
	camera_rig.update(delta, controls.move)
	player.body.visible = not player.is_hidden() and not camera_rig.too_close
	_light(delta)
	touch.crouching = player.crouching
	touch.in_hiding = player.is_hidden()
	touch.light_on = player.light_on
	touch.aiming = player.aiming
	_watch_speed(delta)


func _moods() -> void:
	var here := player.global_position
	var close := INF
	var chased := 0
	for one: Node3D in foes:
		if not one.is_active():
			continue
		if one.is_chasing():
			chased += 1
		if one is Creature:
			close = minf(close, one.gap())
	var near := hunters.any(func(h: Hunter) -> bool: return h.is_active() and h.global_position.distance_to(here) < 24.0)
	sound.dead = story.is_dead_hour()
	sound.whisper = clampf(1.0 - close / 22.0, 0.0, 1.0)
	sound.people = clampf(crowd.watching / 5.0, 0.0, 1.0)
	sound.mood = "chase" if chased > 0 else ("hunt" if near else ("" if sound.dead else "quiet"))
	sound.heartbeat = player.health < 35.0 or (player.is_hidden() and (near or close < 14.0))
	camera_rig.crowd = chased
	hud.dread = clampf(1.0 - close / 16.0, 0.0, 1.0)


## The torch fails when they are near.
func _light(delta: float) -> void:
	if controls.consume("light"):
		player.light_on = not player.light_on
		sound.play("click")
	_flicker -= delta
	_dim -= delta
	if hud.dread > 0.1 and _flicker < 0.0:
		_flicker = _random.randf_range(0.15, 1.6 - 1.2 * hud.dread)
		_dim = _random.randf_range(0.03, 0.09)
	flashlight.visible = player.light_on and not player.is_hidden()
	flashlight.light_energy = 1.8 if _dim > 0.0 else 7.0


## The watch is the only clock still going, and it says so.
func _watch(delta: float) -> void:
	if not story.is_dead_hour():
		return
	_chime -= delta
	if _chime <= 0.0:
		_chime = CHIME
		sound.play("chime")
		hud.say("The watch chimes. They know where you are.", 3.0)
		for creature in creatures:
			if creature.is_active():
				creature.alert(player.global_position)


func _reach_goal() -> void:
	var stage := story.stage()
	if goal == Vector3.INF:
		return
	var room := city.room_at(goal)
	match stage["do"]:
		"go":
			if city.room_at(player.global_position) == room and player.global_position.distance_to(goal) < 7.5:
				sound.play("heal")
				story.advance()
		"survive":
			pass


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


## Keeps as many of each on the street as the stage asks for.
func _send(delta: float) -> void:
	_arrivals -= delta
	if _arrivals > 0.0:
		return
	_arrivals = 2.5
	var stage := story.stage()
	if not story.is_dead_hour():
		var wanted: int = stage.get("hunters", 0)
		var out := 0
		for hunter in hunters:
			if hunter.is_active() or (hunter.state == "down" and not hunter.dead):
				out += 1
		# The one the stage is about always comes first.
		for i in hunters.size():
			var hunter := hunters[i]
			if out < wanted and (hunter.state == "away" or (hunter.state == "down" and hunter._time > 40.0)):
				hunter.arrive(city.away_from(player.global_position, 46.0, _random) + Vector3(0, 0.05, 0))
				if stage["do"] in ["survive", "beat"]:
					hunter.alert(player.global_position, true)
				return
		return
	_arrivals = 1.1
	# Whoever is left behind turns up again further on.
	for creature in creatures:
		if creature.is_active() and creature.kind != "keeper" and creature.gap() > 34.0 and not player.is_hidden():
			creature.leave_town()
	for kind in ["hollow", "mourner", "keeper"]:
		var wanted: int = int(stage.get(kind, 0))
		if kind == "keeper" and _keeper_down:
			continue
		if kind == "hollow" and Settings.quality == 0:
			wanted = mini(wanted, 5)
		var those := creatures.filter(func(c: Creature) -> bool: return c.kind == kind)
		if those.filter(func(c: Creature) -> bool: return c.is_active()).size() >= wanted:
			continue
		for creature: Creature in those:
			if creature.state == "away":
				var at := _unseen_place(13.0 if kind == "hollow" else 20.0, 30.0)
				if at == Vector3.INF:
					return
				creature.mortal = kind != "keeper" or stage.get("mortal", false)
				creature.arrive(at, story.toughness())
				if stage["do"] == "survive" or kind != "hollow":
					creature.alert(player.global_position)
				if kind == "keeper":
					hud.say("Tick. Tick. Tick.", 3.0)
				return


## Somewhere near, but not in front of the camera.
func _unseen_place(near: float, far: float) -> Vector3:
	for i in 16:
		var angle := _random.randf() * TAU
		if goal != Vector3.INF and i % 3 != 2 and player.global_position.distance_to(goal) > 12.0:
			# Mostly between you and the place you want to reach.
			angle = atan2(goal.z - player.global_position.z, goal.x - player.global_position.x) + _random.randf_range(-0.8, 0.8)
		var at := city.open_place((player.global_position + Vector3(cos(angle), 0, sin(angle)) * _random.randf_range(near, far)).clamp(Vector3.ONE * -110.0, Vector3.ONE * 110.0)) + Vector3(0, 0.05, 0)
		var gone := at.distance_to(player.global_position)
		if gone < near * 0.8:
			continue
		# Beyond the torch nobody sees them come.
		if gone > 23.0 or not camera_rig.camera.is_position_in_frustum(at + Vector3(0, 1, 0)) or not hunters[0].sees_past_walls(camera_rig.eye(), at + Vector3(0, 1.2, 0)):
			return at
	return Vector3.INF


func _use(label: String, icon: String) -> bool:
	touch.use_label = label
	touch.use_icon = icon
	return controls.consume("use")


func _offer_use() -> void:
	touch.use_label = ""
	if player.is_hidden():
		if _use("Get out", "use"):
			player.leave()
		return
	if player.state != "move":
		return
	var here := player.global_position
	var stage := story.stage()
	if _thing and stage["do"] in ["read", "choose"] and Vector2(goal.x - here.x, goal.z - here.z).length() < 2.0 and city.room_at(here) == city.room_at(goal):
		if _use("Mira" if stage["do"] == "choose" else "Look", "read"):
			_read(stage)
		return
	for item in city.loot:
		if not item["taken"] and item["node"].visible and Vector2(item["position"].x - here.x, item["position"].z - here.z).length() < 1.7:
			var id: String = item["id"]
			var words: String = "Ammunition" if id == "ammo" else Arms.ALL[id]["name"].capitalize()
			if _use("Take: " + words, "gun" if id == "ammo" else Arms.ALL[id]["icon"]):
				_take(item)
			return
	for kit in city.medkits:
		if not kit["used"] and player.health < 99.0 and here.distance_to(kit["position"]) < 1.5:
			if _use("First aid", "medkit"):
				kit["used"] = true
				player.busy("Interact", func() -> void:
					player.health = minf(100.0, player.health + 60.0)
					kit["node"].visible = false
					sound.play("heal"))
			return
	for spot in city.hides:
		if here.distance_to(spot["front"]) < 1.5 or here.distance_to(spot["position"]) < 1.7:
			if _use("Hide", "hide"):
				player.hide_in(spot)
			return
	if crowd.frozen:
		return
	var someone := crowd.nearest(1.9)
	if someone and not someone.asked:
		if _use("Talk", "talk"):
			someone.asked = true
			someone.state = "stand"
			someone._left = 5.0
			someone.body.play("Idle_Talking", 0.3)
			hud.tell("\"%s\"" % crowd.rumour())


func _take(item: Dictionary) -> void:
	var id: String = item["id"]
	if id == "ammo":
		var fed := player.arms.open_box()
		if fed == "":
			hud.say("You have no use for this now.", 2.0)
			return
		hud.say("+%d  %s" % [Arms.BOX[fed], Arms.ALL[fed]["name"]], 2.5)
	else:
		player.arms.give(id)
		player.take_up(id)
		hud.say("%s. Tap the arrows to change weapons." % Arms.ALL[id]["name"], 3.5)
	item["taken"] = true
	item["node"].visible = false
	sound.play("reload")


func _read(stage: Dictionary) -> void:
	sound.play("page")
	touch.release_all()
	controls.clear()
	menus.note(stage["note"][0], stage["note"][1], stage["do"] == "choose")
	get_tree().paused = true


## A phone that cannot keep up gets a lighter picture, unless its owner chose one.
func _watch_speed(delta: float) -> void:
	if Settings.chosen or Settings.quality == 0 or touring or DisplayServer.get_name() == "headless":
		return
	_slow_for = _slow_for + delta if delta > 1.0 / 26.0 else maxf(0.0, _slow_for - delta * 2.0)
	if _slow_for > 4.0:
		_slow_for = 0.0
		Settings.quality -= 1
		_apply_settings()
