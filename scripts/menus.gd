## Title, contracts, settings, help, pause, results and updates.
extends Control

signal chosen(action: String)
signal settings_changed

const Settings := preload("res://scripts/settings.gd")
const Match := preload("res://scripts/match.gd")
const FONT := preload("res://assets/ui/barlow.woff2")
const PAPER := Color("eef1f5")
const HOT := Color("ff4632")
const DIM := Color("aab3c0")
const MONEY := Color("7dffa8")

var current := ""
var career := {}
var version := ""
var _shade: ColorRect
var _list: VBoxContainer
var _bar: ProgressBar
var _back := "title"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade = ColorRect.new()
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)


func close() -> void:
	current = ""
	_shade.visible = false
	if _list:
		_list.queue_free()
		_list = null


func _open(name: String, dark: float, left := false) -> void:
	close()
	current = name
	_shade.visible = true
	_shade.color = Color(0.01, 0.012, 0.018, dark)
	_list = VBoxContainer.new()
	_list.alignment = BoxContainer.ALIGNMENT_CENTER
	_list.add_theme_constant_override("separation", 7)
	_list.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if left:
		_list.anchor_right = 0.0
		_list.offset_left = 92
		_list.offset_right = 552
	else:
		_list.offset_left = 120
		_list.offset_right = -120
	add_child(_list)


func _text(words: String, font_size: int, color := PAPER, left := false) -> Label:
	var label := Label.new()
	label.text = words
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override("shadow_outline_size", 5)
	_list.add_child(label)
	return label


func _gap(high: float) -> void:
	var space := Control.new()
	space.custom_minimum_size.y = high
	_list.add_child(space)


func _button(words: String, action: Variant, strong := false, note := "", left := false) -> Button:
	var button := Button.new()
	button.text = words
	button.custom_minimum_size = Vector2(440, 54)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if left else Control.SIZE_SHRINK_CENTER
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", 25)
	for look in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(HOT, 0.92) if strong else Color(0.09, 0.10, 0.13, 0.78)
		if look == "pressed":
			style.bg_color = style.bg_color.lightened(0.2)
		if look == "focus":
			style.draw_center = false
			style.border_color = PAPER
			style.set_border_width_all(2)
		style.border_width_left = 4
		if look != "focus":
			style.border_color = PAPER if strong else HOT
		style.set_corner_radius_all(3)
		style.content_margin_left = 20
		style.content_margin_right = 20
		button.add_theme_stylebox_override(look, style)
	button.pressed.connect(func() -> void:
		if action is Callable:
			action.call()
		else:
			chosen.emit(action))
	_list.add_child(button)
	if note != "":
		var label := Label.new()
		label.text = note
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.offset_right = -20
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", FONT)
		label.add_theme_font_size_override("font_size", 21)
		label.add_theme_color_override("font_color", MONEY if note.begins_with("$") else PAPER)
		button.add_child(label)
	return button


func title() -> void:
	_back = "title"
	_open("title", 0.18, true)
	_text("HUNTED", 104, PAPER, true).add_theme_constant_override("line_spacing", -20)
	_text("24 HOURS", 44, HOT, true)
	_text("Stay alive and the money is yours.\nEvery hour, they are told exactly where you are.", 21, DIM, true)
	_gap(12)
	_button("RUN", contracts, true, "", true).grab_focus()
	_button("SETTINGS", settings, false, "", true)
	_button("HOW TO SURVIVE", help, false, "", true)
	_button("CHECK FOR UPDATES", "update", false, "", true)
	if int(career.get("best", 0)) > 0:
		_text("Best run %s     Contracts survived %d" % [Match.cash(int(career["best"])), int(career.get("wins", 0))], 18, MONEY, true)
	_text("Version " + version, 15, Color(DIM, 0.7), true)


func contracts() -> void:
	_open("contracts", 0.62)
	_text("CHOOSE YOUR CONTRACT", 40)
	_text("One hour of the hunt is one minute of play. Each hour pays more than the last.", 20, DIM)
	_gap(14)
	for i in Match.CONTRACTS.size():
		var contract: Dictionary = Match.CONTRACTS[i]
		_button("%s   %d HOURS" % [contract["name"], contract["hours"]], "run%d" % i, i == 0, Match.cash(Match.total(contract["hours"]))).custom_minimum_size.x = 620
	_gap(8)
	_button("BACK", title)


func _choice(words: String, value: Callable, change: Callable) -> void:
	_button(words, func() -> void:
		change.call()
		Settings.write()
		settings_changed.emit()
		settings(), false, value.call())


func settings() -> void:
	_open("settings", 0.72)
	_text("SETTINGS", 40)
	_choice("Difficulty", func() -> String: return Settings.DIFFICULTIES[Settings.difficulty], func() -> void: Settings.difficulty = (Settings.difficulty + 1) % 3)
	_choice("Graphics", func() -> String: return Settings.LEVELS[Settings.quality], func() -> void:
		Settings.quality = (Settings.quality + 1) % 3
		Settings.chosen = true)
	_choice("Camera speed", func() -> String: return "%d%%" % roundi(Settings.look * 100), func() -> void: Settings.look = 0.6 if Settings.look >= 1.8 else Settings.look + 0.2)
	_choice("Volume", func() -> String: return "%d%%" % roundi(Settings.volume * 100), func() -> void: Settings.volume = 0.0 if Settings.volume >= 1.0 else Settings.volume + 0.25)
	_choice("Vibration", func() -> String: return "On" if Settings.vibrate else "Off", func() -> void: Settings.vibrate = not Settings.vibrate)
	_gap(8)
	_button("BACK", _return)


func _return() -> void:
	if _back == "pause":
		pause()
	else:
		title()


func help() -> void:
	_open("help", 0.78)
	_text("HOW TO SURVIVE", 40)
	_gap(4)
	for line in [
		"THE REVEAL     Every hour, all hunters get your exact position. Be ready to leave.",
		"THE MAP     Gold buildings are open: run through them. Blue squares hide you, green crosses heal. For six seconds after a reveal you see the hunters too.",
		"HIDING     Climb into bins, vans and lockers. If they saw you go in, they will pull you out.",
		"STEALTH     Stay out of the lamplight, crouch, and do not sprint near anyone. Rain covers your steps, fog covers you.",
		"FIGHTING     Three quick punches; the last one staggers. A beaten hunter is out cold for a while, not for good.",
		"ESCAPING     Roll through a punch, break the line of sight, then change direction.",
		"MOVING     Left thumb to move, push past the ring to sprint. Drag anywhere else to look.",
	]:
		var label := _text(line, 20)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_gap(8)
	_button("BACK", _return)


func pause() -> void:
	_back = "pause"
	_open("pause", 0.62)
	_text("PAUSED", 46)
	_gap(8)
	_button("CONTINUE", "resume", true).grab_focus()
	_button("SETTINGS", settings)
	_button("HOW TO SURVIVE", help)
	_button("GIVE UP", "quit")


func result(survived: bool, rules: Match, best: bool) -> void:
	_back = "title"
	_open("result", 0.70)
	_text("YOU SURVIVED" if survived else "CAUGHT", 78, MONEY if survived else HOT)
	_text("The hunters go home. The money is yours." if survived else "They got you in hour %d of %d." % [rules.hour() + 1, rules.hours], 23, DIM)
	_gap(8)
	_text(Match.cash(rules.money), 58, MONEY)
	_text("NEW BEST RUN" if best else "Your family keeps what you earned.", 20, PAPER)
	_gap(14)
	_button("RUN AGAIN", contracts, true).grab_focus()
	_button("TITLE", "title")


func update_offer(info: Dictionary) -> void:
	_open("update", 0.75)
	_text("A NEW VERSION IS READY", 38)
	_text("Version %s, %.0f MB" % [info["version"], int(info["size"]) / 1048576.0], 20, DIM)
	_text(str(info["notes"]).left(260), 19)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(440, 22)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.visible = false
	_list.add_child(_bar)
	_gap(8)
	_button("UPDATE NOW", "download", true).grab_focus()
	_button("LATER", "later")


func update_progress(fraction: float) -> void:
	if current == "update":
		_bar.visible = true
		_bar.value = fraction * 100.0


func notice(words: String) -> void:
	_open("notice", 0.75)
	_text(words, 26)
	_gap(8)
	_button("OK", "later", true).grab_focus()
