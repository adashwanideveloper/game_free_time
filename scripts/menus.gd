## Title, notes, settings, help, pause, endings and updates.
extends Control

signal chosen(action: String)
signal settings_changed

const Settings := preload("res://scripts/settings.gd")
const FONT := preload("res://assets/ui/barlow.woff2")
const PAPER := Color("eef1f5")
const HOT := Color("ff4632")
const DIM := Color("aab3c0")
const GOLD := Color("f0c878")
const INK := Color("2a221a")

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
		label.add_theme_color_override("font_color", PAPER)
		button.add_child(label)
	return button


func title() -> void:
	_back = "title"
	_open("title", 0.22, true)
	_text("DEAD HOUR", 104, PAPER, true).add_theme_constant_override("line_spacing", -20)
	_text("Every night at three the city stops.\nPeople go missing in it. You are awake.", 22, DIM, true)
	_gap(14)
	var night := int(career.get("night", 0))
	if night > 0 or int(career.get("stage", 0)) > 0:
		_button("CONTINUE", "continue", true, "Night %d" % (night + 1), true).grab_focus()
		_button("NEW STORY", _sure, false, "", true)
	else:
		_button("PLAY", "new", true, "", true).grab_focus()
	_button("SETTINGS", settings, false, "", true)
	_button("HOW TO SURVIVE", help, false, "", true)
	_button("CHECK FOR UPDATES", "update", false, "", true)
	if int(career.get("nights", 0)) > 0:
		_text("Nights survived: %d" % int(career["nights"]), 18, GOLD, true)
	_text("Version " + version, 15, Color(DIM, 0.7), true)


func _sure() -> void:
	_open("sure", 0.7)
	_text("START THE STORY AGAIN?", 38)
	_text("Your weapons and the night you have reached will be lost.", 20, DIM)
	_gap(10)
	_button("START AGAIN", "new", true)
	_button("BACK", title).grab_focus()


## Something found: paper under a lamp.
func note(heading: String, words: String, choice := false) -> void:
	_open("note", 0.72)
	var sheet := PanelContainer.new()
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("cbbd9d")
	paper.border_color = Color("a8946c")
	paper.set_border_width_all(1)
	paper.border_width_bottom = 5
	paper.shadow_color = Color(0, 0, 0, 0.7)
	paper.shadow_size = 24
	paper.set_content_margin_all(34)
	sheet.add_theme_stylebox_override("panel", paper)
	sheet.custom_minimum_size.x = 820
	sheet.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_list.add_child(sheet)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 12)
	sheet.add_child(lines)
	for part: Array in [[heading, 32], [words, 22]]:
		var label := _text(part[0], part[1], INK)
		label.reparent(lines)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.remove_theme_color_override("font_shadow_color")
		label.remove_theme_constant_override("shadow_outline_size")
	_gap(12)
	if choice:
		_button("STOP THE CLOCK", "stop", true).grab_focus()
		_button("TAKE HER PLACE", "stay")
	else:
		_button("GO ON", "read", true).grab_focus()


func morning(number: int, words: String) -> void:
	_back = "title"
	_open("morning", 0.80)
	_text("4:00", 84, GOLD)
	_text("NIGHT %d IS OVER" % number, 26, PAPER)
	_gap(6)
	_text(words, 23, DIM)
	_gap(14)
	_button("NEXT NIGHT", "next", true).grab_focus()
	_button("TITLE", "title")


func fallen(heading: String, words: String) -> void:
	_back = "title"
	_open("fallen", 0.78)
	_text(heading, 84, HOT)
	_text(words, 23, DIM)
	_gap(14)
	_button("TRY AGAIN", "again", true, "From the last clue").grab_focus()
	_button("TITLE", "title")


func ending(heading: String, words: String) -> void:
	_back = "title"
	_open("ending", 0.90)
	_text(heading, 54, GOLD)
	_gap(4)
	_text(words, 23, PAPER)
	_gap(14)
	_text("The story is over. The nights are not.", 19, DIM)
	_button("GO ON INTO THE NIGHT", "next", true).grab_focus()
	_button("TITLE", "title")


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
		"THE STORY     Follow the gold mark. There is no hurry: the clock waits for you, until three.",
		"PEOPLE     The hunters never touch you while someone is watching. Alone in an alley or an empty house, they will. Tap TALK: people know more than they think.",
		"POLICE     Fighting and shooting in public brings them. They chase hunters away, and arrest you if you were the one shooting.",
		"THE DEAD HOUR     Everyone stops, the lights go out, and they come. Your watch chimes and gives you away. Your torch wakes the Hollow. Never look away from the Mourner. You cannot kill the Keeper, only slow him.",
		"FIGHTING     Bare hands will not save you. Hunters guard: strike while they swing or stagger, roll behind them, or sneak up crouched and end it with one blow.",
		"WEAPONS     Shops, garages, homes and offices hold different ones. Every building is open. Look for gold dots on the map.",
		"MOVING     Left thumb to move, push past the ring to sprint. Drag anywhere else to look. Blue squares on the map hide you, green crosses heal.",
	]:
		var label := _text(line, 21)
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
	_button("TITLE", "quit", false, "Progress is saved")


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
