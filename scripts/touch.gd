## Multi-touch controls: a floating stick on the left, action buttons on the right,
## and dragging on empty space turns the camera.
extends Control

signal pause_pressed

const Controls := preload("res://scripts/controls.gd")
const FONT := preload("res://assets/ui/barlow.woff2")

const STICK_RADIUS := 86.0
const LOOK_SPEED := 0.0052
## Position measured from the bottom-right corner, then radius.
const BUTTONS := {
	"attack": {"at": Vector2(142, 146), "radius": 66.0, "icon": "fist"},
	"dodge": {"at": Vector2(292, 104), "radius": 50.0, "icon": "dodge"},
	"jump": {"at": Vector2(104, 292), "radius": 46.0, "icon": "jump"},
	"crouch": {"at": Vector2(256, 238), "radius": 46.0, "icon": "crouch"},
	"swap": {"at": Vector2(410, 60), "radius": 38.0, "icon": "swap"},
	"light": {"at": Vector2(60, 400), "radius": 34.0, "icon": "lantern"},
	"aim": {"at": Vector2(222, 368), "radius": 42.0, "icon": "aim"},
	"reload": {"at": Vector2(372, 172), "radius": 38.0, "icon": "reload"},
}
const PAPER := Color("eef1f5")
const HOT := Color("ff4632")

var controls: Controls
var camera: Node
var use_label := ""
var use_icon := "use"
var crouching := false
var light_on := false
var aiming := false
var arms: RefCounted
var in_hiding := false  ## in a hiding place only the camera and the way out work
var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick := Vector2.ZERO
var _look_finger := -1
var _held := {}  ## finger -> button
var _glow := {}  ## button -> brightness after a tap
var _icons := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for icon in ["fist", "blade", "gun", "blast", "aim", "reload", "swap", "lantern", "dodge", "jump", "crouch", "use", "hide", "medkit", "talk", "read", "sprint", "pause"]:
		_icons[icon] = load("res://assets/ui/icons/%s.svg" % icon)


func button_center(id: String) -> Vector2:
	match id:
		"use":
			return Vector2(size.x * 0.5 + 150, size.y - 190)
		"sprint":
			return Vector2(110, size.y - 338)
		"pause":
			return Vector2(size.x - 52, 50)
	return size - BUTTONS[id]["at"]


func _radius(id: String) -> float:
	return {"use": 48.0, "sprint": 42.0, "pause": 30.0}.get(id, 0.0) if not BUTTONS.has(id) else BUTTONS[id]["radius"]


func _buttons() -> Array:
	var ids: Array = ["pause"]
	if not in_hiding:
		ids += ["sprint"] + BUTTONS.keys().filter(_offered)
	if use_label != "":
		ids.push_front("use")
	return ids


## Buttons for guns appear with the gun.
func _offered(id: String) -> bool:
	match id:
		"aim":
			return arms.kind() in ["gun", "rocket"]
		"reload":
			return arms.can_reload()
		"swap":
			return arms.owned.size() > 1
	return true


func release_all() -> void:
	_stick_finger = -1
	_look_finger = -1
	_held.clear()
	_stick = Vector2.ZERO
	if controls:
		controls.move = Vector2.ZERO
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or controls == null:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _stick_finger:
			_stick = (event.position - _stick_origin) / STICK_RADIUS
			# Drag the base along if the thumb travels far past the sprint ring.
			if _stick.length() > 1.9:
				_stick_origin = event.position - _stick.limit_length(1.9) * STICK_RADIUS
			controls.move = _stick.limit_length(1.6)
		elif event.index == _look_finger or BUTTONS.has(_held.get(event.index, "")):
			# A finger that slides off a button keeps steering the camera.
			camera.turn(event.relative * LOOK_SPEED)


func _touch_down(finger: int, at: Vector2) -> void:
	for id: String in _buttons():
		if at.distance_to(button_center(id)) <= _radius(id) * 1.14:
			_held[finger] = id
			_glow[id] = 1.0
			match id:
				"sprint":
					controls.sprint_toggle = not controls.sprint_toggle
				"pause":
					pause_pressed.emit()
				_:
					controls.press(id)
			return
	if at.x < size.x * 0.42 and _stick_finger < 0 and not in_hiding:
		_stick_finger = finger
		_stick_origin = at
		_stick = Vector2.ZERO
	elif _look_finger < 0:
		_look_finger = finger


func _touch_up(finger: int) -> void:
	if finger == _stick_finger:
		_stick_finger = -1
		_stick = Vector2.ZERO
		controls.move = Vector2.ZERO
	elif finger == _look_finger:
		_look_finger = -1
	_held.erase(finger)


func _process(delta: float) -> void:
	for id in _glow:
		_glow[id] = maxf(0.0, _glow[id] - delta * 4.0)
	if visible:
		queue_redraw()


func _draw_button(id: String, icon: String, lit := false, tint := PAPER) -> void:
	var center := button_center(id)
	var press: float = maxf(_glow.get(id, 0.0), 1.0 if id in _held.values() else 0.0)
	var radius := _radius(id) * (1.0 - press * 0.07)
	draw_circle(center, radius, Color(0.02, 0.025, 0.035, 0.42), true, -1.0, true)
	if lit or press > 0.0:
		draw_circle(center, radius, Color(tint, 0.28 * maxf(press, 0.8 if lit else 0.0)), true, -1.0, true)
	draw_arc(center, radius, 0, TAU, 56, Color(tint, 0.85 if lit else 0.38), 2.0, true)
	var half := radius * 0.54
	draw_texture_rect(_icons[icon], Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0), false, Color(tint, 0.95))


func _draw() -> void:
	_draw_button("pause", "pause")
	if use_label != "":
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		var center := button_center("use")
		draw_arc(center, 53.0 + pulse * 6.0, 0, TAU, 56, Color(PAPER, 0.55 - pulse * 0.4), 3.0, true)
		_draw_button("use", use_icon, true)
		draw_string_outline(FONT, center + Vector2(60, 8), use_label.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 23, 6, Color(0, 0, 0, 0.6))
		draw_string(FONT, center + Vector2(60, 8), use_label.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 23, PAPER)
	if in_hiding:
		return
	for id: String in BUTTONS:
		if _offered(id):
			_draw_button(id, arms.info()["icon"] if id == "attack" else BUTTONS[id]["icon"], (id == "crouch" and crouching) or (id == "light" and light_on) or (id == "aim" and aiming))
	_draw_button("sprint", "sprint", controls != null and controls.wants_sprint(), HOT if controls != null and controls.wants_sprint() else PAPER)
	var held := _stick_finger >= 0
	var base := _stick_origin if held else Vector2(176, size.y - 166)
	var alpha := 0.75 if held else 0.26
	draw_circle(base, STICK_RADIUS, Color(0.02, 0.025, 0.035, 0.25), true, -1.0, true)
	draw_arc(base, STICK_RADIUS, 0, TAU, 64, Color(PAPER, alpha), 2.0, true)
	if held and _stick.length() > 0.2:
		var strong := _stick.length() > 1.4
		draw_arc(base, STICK_RADIUS + 6, _stick.angle() - 0.45, _stick.angle() + 0.45, 20, HOT if strong else Color(PAPER, 0.9), 5.0 if strong else 3.0, true)
	var knob := base + _stick.limit_length(1.0) * STICK_RADIUS
	draw_circle(knob, 34, Color(PAPER, alpha * 0.45), true, -1.0, true)
	draw_arc(knob, 34, 0, TAU, 40, Color(PAPER, alpha), 2.0, true)
