## Everything drawn over the game: the countdown, the money, the map and the warnings.
extends Control

const FONT := preload("res://assets/ui/barlow.woff2")
const Match := preload("res://scripts/match.gd")
const City := preload("res://scripts/city.gd")
const PAPER := Color("eef1f5")
const HOT := Color("ff4632")
const MONEY := Color("7dffa8")
const MAP := 82.0  ## radius on screen
const MAP_REACH := 58.0  ## metres shown

var rules: Match
var player: Node3D
var hunters: Array = []
var city: Node3D
var camera_yaw := 0.0
var weather := ""
var shown_until := 0.0  ## while positive, the map shows every hunter
var _message := ""
var _message_left := 0.0
var _banner := ""
var _under := ""
var _banner_left := 0.0
var _banner_tint := HOT
var _flash := 0.0
var _hurt := 0.0
var _hurt_from := Vector3.ZERO
var _money_shown := 0.0
var _bump := 0.0
var _clock := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func reset() -> void:
	_message_left = 0.0
	_banner_left = 0.0
	_flash = 0.0
	_hurt = 0.0
	_money_shown = 0.0
	shown_until = 0.0


func say(text: String, seconds := 3.5) -> void:
	_message = text
	_message_left = seconds


func banner(title: String, under: String, tint := HOT, seconds := 3.4) -> void:
	_banner = title
	_under = under
	_banner_tint = tint
	_banner_left = seconds


func reveal() -> void:
	_flash = 1.0
	shown_until = 6.0


func hurt(from: Vector3) -> void:
	_hurt = 1.0
	_hurt_from = from


func bump() -> void:
	_bump = 1.0


func _process(delta: float) -> void:
	_clock += delta
	_message_left -= delta
	_banner_left -= delta
	shown_until -= delta
	_flash = maxf(0.0, _flash - delta * 0.45)
	_hurt = maxf(0.0, _hurt - delta * 1.3)
	_bump = maxf(0.0, _bump - delta * 5.0)
	if rules:
		_money_shown = move_toward(_money_shown, rules.money, delta * maxf(20000.0, absf(rules.money - _money_shown) * 2.5))
	if visible:
		queue_redraw()


func _text(at: Vector2, text: String, font_size: int, color := PAPER, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(FONT, at, text, align, width, font_size, 6, Color(0, 0, 0, 0.55 * color.a))
	draw_string(FONT, at, text, align, width, font_size, color)


func _draw() -> void:
	if rules == null or player == null:
		return
	_draw_edges()
	_draw_clock()
	_draw_map()
	_draw_body()
	_draw_senses()
	var mid := size.x * 0.5
	if _banner_left > 0.0:
		var alpha := clampf(_banner_left, 0.0, 1.0)
		var y := size.y * 0.30
		draw_rect(Rect2(0, y - 52, size.x, 96), Color(0, 0, 0, 0.45 * alpha))
		draw_rect(Rect2(0, y - 52, size.x, 2), Color(_banner_tint, alpha * 0.8))
		draw_rect(Rect2(0, y + 42, size.x, 2), Color(_banner_tint, alpha * 0.8))
		_text(Vector2(0, y + 2), _banner, 46, Color(_banner_tint, alpha), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_text(Vector2(0, y + 31), _under, 21, Color(PAPER, alpha), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if _message_left > 0.0:
		_text(Vector2(mid - 420, size.y - 62), _message, 23, Color(PAPER, clampf(_message_left * 2.0, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, 840)
	if _bump > 0.0:
		var c := size * 0.5
		for way in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + way * 9.0, c + way * (18.0 + _bump * 5.0), Color(PAPER, _bump), 3.0, true)


func _draw_clock() -> void:
	var mid := size.x * 0.5
	var left := int(rules.left())
	var until := rules.until_reveal()
	var near := until <= Match.WARNING and rules.hour() < rules.hours - 1
	_text(Vector2(mid - 200, 48), "%02d:%02d:%02d" % [left / 3600, left / 60 % 60, left % 60], 44, HOT if near and fmod(_clock, 0.5) < 0.25 else PAPER, HORIZONTAL_ALIGNMENT_CENTER, 400)
	var wide := 250.0
	var bar := Rect2(mid - wide * 0.5, 60, wide, 5)
	draw_rect(bar.grow(2), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(bar.position, Vector2(wide * (1.0 - until / Match.HOUR), 5)), HOT if near else PAPER)
	var words := "LOCATION REVEAL IN %d" % ceili(until)
	if rules.hour() >= rules.hours - 1:
		words = "FINAL HOUR"
	elif rules.elapsed < Match.HEAD_START:
		words = "HUNTERS RELEASED IN %d" % ceili(Match.HEAD_START - rules.elapsed)
	_text(Vector2(mid - 200, 88), words, 18, HOT if near else Color(PAPER, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 400)
	_text(Vector2(size.x - 420, 48), Match.cash(int(_money_shown)), 34, MONEY, HORIZONTAL_ALIGNMENT_RIGHT, 320)
	_text(Vector2(size.x - 420, 74), "NEXT HOUR +%s" % Match.cash(Match.prize(rules.hour() + 1)), 17, Color(PAPER, 0.75), HORIZONTAL_ALIGNMENT_RIGHT, 320)
	_text(Vector2(size.x - 420, 97), weather, 17, Color("9fd4ff"), HORIZONTAL_ALIGNMENT_RIGHT, 320)


func _on_map(at: Vector3) -> Vector2:
	var to := at - player.global_position
	return Vector2(to.x, to.z).rotated(camera_yaw) / MAP_REACH * MAP


func _draw_map() -> void:
	var c := Vector2(110, 112)
	draw_circle(c, MAP + 3, Color(0.02, 0.025, 0.035, 0.72), true, -1.0, true)
	# Buildings: four to a block, clipped to the circle.
	var here := player.global_position
	for i in City.BLOCKS:
		for j in City.BLOCKS:
			for x in [-11.0, 11.0]:
				for z in [-11.0, 11.0]:
					var lot := Vector3((i + 0.5) * City.PITCH - City.HALF + x, 0, (j + 0.5) * City.PITCH - City.HALF + z)
					if absf(lot.x - here.x) > MAP_REACH + 14 or absf(lot.z - here.z) > MAP_REACH + 14:
						continue
					var shape := PackedVector2Array()
					for corner in [Vector3(-9, 0, -9), Vector3(9, 0, -9), Vector3(9, 0, 9), Vector3(-9, 0, 9)]:
						shape.append(_on_map(lot + corner))
					var open: bool = not city.room_at(lot).is_empty()
					for part in Geometry2D.intersect_polygons(shape, _circle()):
						for k in part.size():
							part[k] += c
						if part.size() > 2:
							draw_colored_polygon(part, Color(0.86, 0.72, 0.45, 0.62) if open else Color(0.36, 0.40, 0.47, 0.55))
	for spot: Dictionary in city.hides:
		var at := _on_map(spot["position"])
		if at.length() < MAP - 4:
			draw_rect(Rect2(c + at - Vector2(2.5, 2.5), Vector2(5, 5)), Color(0.55, 0.85, 1.0, 0.8))
	for kit: Dictionary in city.medkits:
		var at := _on_map(kit["position"])
		if not kit["used"] and at.length() < MAP - 5:
			draw_rect(Rect2(c + at - Vector2(4, 1.3), Vector2(8, 2.6)), MONEY)
			draw_rect(Rect2(c + at - Vector2(1.3, 4), Vector2(2.6, 8)), MONEY)
	for hunter: Node3D in hunters:
		if hunter.is_active() and (shown_until > 0.0 or hunter.is_chasing() or hunter.global_position.distance_to(here) < 16.0):
			var at := _on_map(hunter.global_position).limit_length(MAP - 5)
			draw_circle(c + at, 5.0 + 1.5 * sin(_clock * 9.0), HOT, true, -1.0, true)
	draw_colored_polygon([c + Vector2(0, -8), c + Vector2(6, 6), c + Vector2(0, 3), c + Vector2(-6, 6)], PAPER)
	draw_arc(c, MAP + 2, 0, TAU, 72, HOT if shown_until > 0.0 else Color(PAPER, 0.5), 2.0, true)
	var north := c + Vector2(0, -MAP - 2).rotated(camera_yaw)
	draw_circle(north, 9, Color(0.02, 0.025, 0.035, 0.9), true, -1.0, true)
	draw_string(FONT, north + Vector2(-9, 5), "N", HORIZONTAL_ALIGNMENT_CENTER, 18, 14, PAPER)


var _round := PackedVector2Array()


func _circle() -> PackedVector2Array:
	if _round.is_empty():
		for i in 40:
			_round.append(Vector2.from_angle(TAU * i / 40.0) * MAP)
	return _round


func _draw_body() -> void:
	var at := Vector2(212, 38)
	draw_rect(Rect2(at - Vector2(2, 2), Vector2(204, 14)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(at, Vector2(2.0 * player.health, 10)), HOT if player.health < 35.0 else PAPER)
	draw_rect(Rect2(at + Vector2(-2, 15), Vector2(154, 8)), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(at + Vector2(0, 17), Vector2(1.5 * player.stamina, 4)), Color("ffc24a"))
	var state := ""
	if player.is_hidden():
		state = "HIDDEN"
	elif hunters.any(func(h: Node) -> bool: return h.is_chasing()):
		state = "HUNTED"
	elif player.crouching:
		state = "SNEAKING"
	if state != "":
		_text(at + Vector2(0, 46), state, 18, {"HIDDEN": Color("8bd8ff"), "HUNTED": HOT}.get(state, Color(PAPER, 0.8)))


## A mark round the middle of the screen for every hunter who is starting to notice.
func _draw_senses() -> void:
	var c := size * 0.5
	for hunter: Node3D in hunters:
		if not hunter.is_active() or hunter.awareness < 0.06:
			continue
		var to := hunter.global_position - player.global_position
		var angle := Vector2(to.x, to.z).rotated(camera_yaw).angle()
		var chasing: bool = hunter.is_chasing()
		var tint := HOT if chasing else Color("ffd76a").lerp(HOT, hunter.awareness)
		var reach := 150.0
		draw_arc(c, reach, angle - 0.16, angle + 0.16, 16, Color(0, 0, 0, 0.35), 9.0, true)
		draw_arc(c, reach, angle - 0.16 * hunter.awareness, angle + 0.16 * hunter.awareness, 16, Color(tint, 0.9), 5.0, true)
		if chasing:
			var tip := c + Vector2.from_angle(angle) * (reach + 16.0)
			var side := Vector2.from_angle(angle + PI / 2) * 8.0
			draw_colored_polygon([tip + Vector2.from_angle(angle) * 10.0, tip + side, tip - side], tint)


func _draw_edges() -> void:
	var danger := maxf(_flash, _hurt * 0.8)
	if player.health < 35.0 and not player.is_down():
		danger = maxf(danger, 0.30 + 0.12 * sin(_clock * 6.0))
	var tint := HOT if danger > 0.0 else Color.BLACK
	_frame(150.0, Color(tint, danger * 0.6))
	if player.is_hidden():
		_frame(230.0, Color(0, 0, 0, 0.85))
	if _hurt > 0.0:
		var to := _hurt_from - player.global_position
		var angle := Vector2(to.x, to.z).rotated(camera_yaw).angle()
		draw_arc(size * 0.5, 190, angle - 0.4, angle + 0.4, 24, Color(HOT, _hurt), 10.0, true)


func _frame(wide: float, color: Color) -> void:
	if color.a <= 0.0:
		return
	var none := Color(color, 0.0)
	var a := [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
	var b := [Vector2(wide, wide), Vector2(size.x - wide, wide), size - Vector2(wide, wide), Vector2(wide, size.y - wide)]
	for i in 4:
		var k := (i + 1) % 4
		draw_polygon([a[i], a[k], b[k], b[i]], [color, color, none, none])
