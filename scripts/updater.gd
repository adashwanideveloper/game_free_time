## Looks for a newer release on GitHub, downloads its APK and opens Android's installer.
extends Node

signal available(info: Dictionary)
signal progress(fraction: float)
signal ready_to_install
signal failed(message: String)
signal up_to_date

const REPO := "adashwanideveloper/game_free_time"
const API := "https://api.github.com/repos/" + REPO + "/releases/latest"
const PAGE := "https://github.com/" + REPO + "/releases/latest"
## Newest name first. Phones with the first versions look for the second name only.
const APK_NAMES := ["Hunted24.apk", "TheLastBusHome.apk"]
const APK_PATH := "user://update.apk"

var info := {}
var downloaded := false
var _check: HTTPRequest
var _download: HTTPRequest


## The build number is the last part of a version such as 1.0.7.
static func build_of(version: String) -> int:
	return version.trim_prefix("v").get_slice(".", 2).to_int()


## Returns details of the release if it is newer than current_build, otherwise {}.
static func parse_release(body: String, current_build: int) -> Dictionary:
	var json := JSON.new()
	if json.parse(body) != OK:
		return {}
	var data: Variant = json.data
	if not data is Dictionary or not data.has("tag_name"):
		return {}
	var build := build_of(str(data["tag_name"]))
	if build <= current_build:
		return {}
	for wanted in APK_NAMES:
		for asset in data.get("assets", []):
			if asset.get("name", "") != wanted:
				continue
			return {
				"build": build,
				"version": str(data["tag_name"]).trim_prefix("v"),
				"notes": str(data.get("body", "")),
				"url": str(asset.get("browser_download_url", "")),
				"size": int(asset.get("size", 0)),
			}
	return {}


static func current_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "1.0.0"))


func _ready() -> void:
	_check = HTTPRequest.new()
	_check.timeout = 30.0
	# A thread keeps the connection moving even when frames are slow.
	_check.use_threads = true
	add_child(_check)
	_check.request_completed.connect(_on_checked)
	_download = HTTPRequest.new()
	_download.download_file = APK_PATH
	_download.use_threads = true
	add_child(_download)
	_download.request_completed.connect(_on_downloaded)
	set_process(false)


func check() -> void:
	print("updater: checking, this is version ", current_version())
	_check.cancel_request()
	var headers := ["Accept: application/vnd.github+json", "User-Agent: hunted-24"]
	if _check.request(API, headers) != OK:
		failed.emit("Could not check for updates.")


func download() -> void:
	if info.is_empty():
		return
	if downloaded:
		install()
		return
	_download.cancel_request()
	if _download.request(info["url"], ["User-Agent: hunted-24"]) != OK:
		failed.emit("Could not start the download.")
		return
	print("updater: downloading")
	set_process(true)


## Android always asks the player to confirm before anything is installed.
func install() -> void:
	if OS.get_name() != "Android" or OS.shell_open(ProjectSettings.globalize_path(APK_PATH)) != OK:
		OS.shell_open(PAGE)


func _process(_delta: float) -> void:
	var total := maxi(1, int(info.get("size", 1)))
	progress.emit(clampf(float(_download.get_downloaded_bytes()) / total, 0.0, 1.0))


func _on_checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		# Offline is normal while travelling: stay quiet unless the player asked.
		print("updater: check failed, result %d, HTTP %d" % [result, code])
		failed.emit("Could not check for updates. Are you online?")
		return
	info = parse_release(body.get_string_from_utf8(), build_of(current_version()))
	downloaded = false
	print("updater: ", "no newer version" if info.is_empty() else "available " + str(info["version"]))
	if info.is_empty():
		if FileAccess.file_exists(APK_PATH):
			DirAccess.remove_absolute(APK_PATH)
		up_to_date.emit()
	else:
		available.emit(info)


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	set_process(false)
	var file := FileAccess.open(APK_PATH, FileAccess.READ)
	var complete := file != null and file.get_length() == int(info.get("size", -1))
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not complete:
		print("updater: download failed, result %d, HTTP %d" % [result, code])
		failed.emit("The download stopped. Please try again.")
		return
	file.close()
	downloaded = true
	print("updater: downloaded, opening the installer")
	ready_to_install.emit()
	install()
