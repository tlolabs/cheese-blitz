extends RefCounted

## The web shell provides synchronous storage for tab conflict detection and
## a read-only v1 import. The editor and native game use Godot's user folder.
const Game = preload("res://scripts/game.gd")
const SAVE_PATH := "user://cheese-blitz-v2.json"
var available := true
var conflict := false
var _web: Variant
var _loaded := ""
var _path: String

func _init(path := SAVE_PATH) -> void:
	_path = path
	if OS.has_feature("web"):
		_web = JavaScriptBridge.get_interface("CheeseSaves")

func pixel_ratio() -> float:
	return maxf(1.0, _web.pixelRatio()) if _web != null else 1.0

func _read() -> String:
	if _web != null:
		var raw: Variant = _web.read()
		if raw == null:
			available = false
			return ""
		return raw
	if not FileAccess.file_exists(_path):
		return ""
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		available = false
		return ""
	return file.get_as_text()

func current() -> bool:
	if not conflict and available:
		var now := _read()
		conflict = available and now != _loaded
	return not conflict

func load_game(game: Game) -> bool:
	available = true
	conflict = false
	_loaded = _read()
	var text := _loaded
	if _web != null:
		game.reduced_motion = _web.prefersReducedMotion()
	if text.is_empty() and _web != null and available:
		var legacy: Variant = _web.legacy()
		if legacy is String:
			text = legacy
	if text.is_empty():
		return false
	var dict: Variant = JSON.parse_string(text)
	if dict is Dictionary and not dict.has("reduced_motion"):
		dict.reduced_motion = game.reduced_motion
	if dict is Dictionary and game.restore(dict):
		# Snapshot the import once, even if the first launch ends before
		# the player touches the board. Later changes to v1 stay separate.
		if _loaded.is_empty():
			save(game)
		return true
	# Never overwrite an unrecognised v2 file.
	available = _loaded.is_empty()
	return false

func save(game: Game) -> bool:
	if not current() or not available:
		return false
	var next := JSON.stringify(game.snapshot())
	if next == _loaded:
		return true
	if _web != null:
		available = _web.write(next)
	else:
		var temporary := _path + ".tmp"
		var f := FileAccess.open(temporary, FileAccess.WRITE)
		if f == null:
			available = false
			return false
		f.store_string(next)
		f.flush()
		available = f.get_error() == OK
		f.close()
		if available:
			available = DirAccess.rename_absolute(temporary, _path) == OK
	if available:
		_loaded = next
	return available
