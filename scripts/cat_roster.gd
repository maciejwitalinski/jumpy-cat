class_name CatRoster
extends RefCounted
## The playable cats and the one the player picked (saved between runs). Art per cat, all keyed by id:
## catmesh_<id> (skinned body), cat_peek_<id> (dialogs, avatar), cat_wall_<id>_0..5 (wall bounce frames).

const CATS: Array[Dictionary] = [
	{"id": "marmalade", "name": "Marmalade"},
	{"id": "pebble", "name": "Sir Purr"},
	{"id": "fjord", "name": "Pudding"},
	{"id": "maple", "name": "JSON"},  # id kept from the old Maine Coon (saved pick); art: grey-and-white Norwegian Forest cat
]
const SAVE_PATH: String = "user://cat.cfg"
const WALL_FRAMES: int = 6

static var _selected: int = -1


static func selected() -> int:
	if _selected < 0:
		_selected = 0
		var config := ConfigFile.new()
		if config.load(SAVE_PATH) == OK:
			var saved: String = config.get_value("cat", "id", "")
			for i in CATS.size():
				if CATS[i].id == saved:
					_selected = i
	return _selected


static func select(index: int) -> void:
	_selected = posmod(index, CATS.size())
	var config := ConfigFile.new()
	config.set_value("cat", "id", CATS[_selected].id)
	config.save(SAVE_PATH)


static func id_of(index: int = -1) -> String:
	return CATS[selected() if index < 0 else index].id


static func name_of(index: int = -1) -> String:
	return CATS[selected() if index < 0 else index].name


static func peek(index: int = -1) -> Texture2D:
	return ArtLoader.tex("cat_peek_" + id_of(index))


static func wall_frame_ids(index: int = -1) -> Array[String]:
	var ids: Array[String] = []
	for i in WALL_FRAMES:
		ids.append("cat_wall_%s_%d" % [id_of(index), i])
	return ids

