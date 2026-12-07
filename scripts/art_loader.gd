class_name ArtLoader
extends RefCounted

const MANIFEST: String = "res://assets/manifest.tsv"

static var _entries: Dictionary = {}
static var _cache: Dictionary = {}
static var _manifest_loaded: bool = false


static func tex(id: String) -> Texture2D:
	if not _manifest_loaded:
		_load_manifest()
	var entry: Dictionary = _entries.get(id, {})
	if entry.is_empty():
		return null
	var key: String = "%s|%s" % [id, entry.path]
	if _cache.has(key):
		return _cache[key]
	var texture: Texture2D = null
	if ResourceLoader.exists(entry.path):
		var loaded: Object = load(entry.path)
		if loaded is Texture2D:
			texture = loaded
	_cache[key] = texture
	return texture


static func target_size(id: String) -> Vector2:
	if not _manifest_loaded:
		_load_manifest()
	return (_entries.get(id, {}) as Dictionary).get("size", Vector2.ZERO)


# Optional 4th manifest column: where the walkable top surface starts, as a fraction of the sprite height.
static func surface(id: String) -> float:
	if not _manifest_loaded:
		_load_manifest()
	return (_entries.get(id, {}) as Dictionary).get("surface", 0.0)


static func has_manifest_entry(id: String) -> bool:
	if not _manifest_loaded:
		_load_manifest()
	return _entries.has(id)


static func _load_manifest() -> void:
	_manifest_loaded = true
	if not FileAccess.file_exists(MANIFEST):
		return
	var text: String = FileAccess.get_file_as_string(MANIFEST)
	# Compare the char code, not a "\ufeff" literal: in the exported APK (binary tokens) the invisible BOM literal becomes "",
	# begins_with("") is always true and the first manifest id lost its first letter (bg_barn -> g_barn).
	if not text.is_empty() and text.unicode_at(0) == 0xFEFF:
		text = text.substr(1)
	for line: String in text.split("\n"):
		line = line.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var parts: PackedStringArray = line.split("|")
		if parts.size() < 3:
			continue
		var id: String = parts[0].strip_edges()
		if id.is_empty():
			continue
		var path: String = parts[1].strip_edges()
		var dims: PackedStringArray = parts[2].strip_edges().to_lower().split("x")
		var size: Vector2 = Vector2.ZERO
		if dims.size() == 2:
			size = Vector2(dims[0].to_float(), dims[1].to_float())
		var surface: float = parts[3].strip_edges().to_float() if parts.size() >= 4 else 0.0
		_entries[id] = {"path": path, "size": size, "surface": surface}
