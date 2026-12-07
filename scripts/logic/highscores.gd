class_name HighScores
extends RefCounted

const MAX_ENTRIES: int = 10
const SAVE_PATH: String = "user://highscores.json"

var entries: Array[Dictionary] = []


func _init() -> void:
	load_scores()


func load_scores() -> void:
	entries.clear()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("highscores: cannot open %s (%d)" % [SAVE_PATH, FileAccess.get_open_error()])
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_ARRAY:
		push_warning("highscores: malformed file %s, starting empty" % SAVE_PATH)
		return
	for record: Variant in parsed:
		if typeof(record) != TYPE_DICTIONARY:
			continue
		entries.append(_normalize(record))
	_sort_and_trim()


func submit(entry: Dictionary) -> int:
	var record: Dictionary = _normalize(entry)
	entries.append(record)
	_sort_and_trim()
	_save()
	return _rank_of(record)


func top() -> Array[Dictionary]:
	return entries.duplicate(true)


func save_scores() -> void:
	_save()


func _rank_of(record: Dictionary) -> int:
	var rank: int = 1
	for stored: Dictionary in entries:
		if _by_score(stored, record):
			rank += 1
	return rank if rank <= MAX_ENTRIES else 0


func _save() -> void:
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("highscores: cannot write %s (%d)" % [SAVE_PATH, FileAccess.get_open_error()])
		return
	file.store_string(JSON.stringify(entries, "\t"))


func _normalize(record: Dictionary) -> Dictionary:
	return {
		"score": int(record.get("score", 0)),
		"floor": int(record.get("floor", 0)),
		"combo_max": int(record.get("combo_max", 0)),
		"date": str(record.get("date", "")),
	}


func _sort_and_trim() -> void:
	entries.sort_custom(_by_score)
	if entries.size() > MAX_ENTRIES:
		entries.resize(MAX_ENTRIES)


func _by_score(a: Dictionary, b: Dictionary) -> bool:
	if int(a["score"]) != int(b["score"]):
		return int(a["score"]) > int(b["score"])
	if int(a["floor"]) != int(b["floor"]):
		return int(a["floor"]) > int(b["floor"])
	return int(a["combo_max"]) > int(b["combo_max"])
