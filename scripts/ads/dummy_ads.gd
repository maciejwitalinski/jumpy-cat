class_name DummyAds
extends AdsBackend
## Desktop / editor / tests: a fake one-second "ad" screen. The rewarded result is picked on the command line:
## `-- --ad=ok` (default), `--ad=fail` (closed early, no reward) or `--ad=nofill` (no ad available).

const DURATION: float = 1.0

var result: String = "ok"
var _layer: CanvasLayer


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--ad="):
			result = arg.trim_prefix("--ad=")


func is_rewarded_ready() -> bool:
	return result != "nofill"


func show_rewarded(placement: String) -> void:
	_show("REWARDED AD\n(%s)" % placement, result == "ok")


func show_interstitial(placement: String) -> void:
	_show("AD BREAK\n(%s)" % placement, true)


func _show(text: String, ok: bool) -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 100
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.05, 0.08, 0.92)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(dim)
	var label := Label.new()
	label.text = text
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiSkin.label(label, 32, Color.WHITE)
	_layer.add_child(label)
	add_child(_layer)
	# wall-clock timer: the game is frozen (time_scale 0) while an ad runs
	await get_tree().create_timer(DURATION, true, false, true).timeout
	_layer.queue_free()
	_layer = null
	finished.emit(ok)
