## The player's choices, kept apart from the career record.
extends RefCounted

const LEVELS := ["Low", "Medium", "High"]
const DIFFICULTIES := ["Easy", "Normal", "Brutal"]
const HARM := [0.45, 1.0, 1.6]

static var path := "user://settings.cfg"
static var quality := 1
static var look := 1.0  ## camera speed
static var volume := 1.0
static var vibrate := true
static var difficulty := 1
static var chosen := false  ## true once the player has picked a quality


static func read() -> void:
	quality = 1 if OS.has_feature("mobile") else 2
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--quality="):
			quality = clampi(int(argument.trim_prefix("--quality=")), 0, 2)
			return
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	chosen = file.has_section_key("game", "quality")
	quality = clampi(int(file.get_value("game", "quality", quality)), 0, 2)
	look = clampf(float(file.get_value("game", "look", look)), 0.4, 2.0)
	volume = clampf(float(file.get_value("game", "volume", volume)), 0.0, 1.0)
	difficulty = clampi(int(file.get_value("game", "difficulty", difficulty)), 0, 2)
	vibrate = bool(file.get_value("game", "vibrate", vibrate))


static func write() -> void:
	var file := ConfigFile.new()
	if chosen:
		file.set_value("game", "quality", quality)
	file.set_value("game", "look", look)
	file.set_value("game", "volume", volume)
	file.set_value("game", "vibrate", vibrate)
	file.set_value("game", "difficulty", difficulty)
	file.save(path)


## The screen keeps its full sharpness for buttons and text; only the 3D picture changes size.
static func apply(viewport: Viewport, world: Node) -> void:
	viewport.scaling_3d_scale = [0.62, 0.82, 1.0][quality]
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
	viewport.mesh_lod_threshold = [5.0, 2.5, 1.0][quality]
	world.set_quality(quality)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
