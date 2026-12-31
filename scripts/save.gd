## One save slot, written to the app's private storage so it survives updates.
extends RefCounted

static var path := "user://save.json"


static func exists() -> bool:
	return FileAccess.file_exists(path)


static func read() -> Dictionary:
	if not exists():
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


static func write(data: Dictionary) -> void:
	# Write beside the old save first, so a crash cannot leave a half-written file.
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data))
	file.close()
	DirAccess.rename_absolute(path + ".tmp", path)


static func erase() -> void:
	if exists():
		DirAccess.remove_absolute(path)
