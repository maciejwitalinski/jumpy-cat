class_name AdsBackend
extends Node
## One ad network. Every show_* call must end with exactly one `finished` emission (also on errors / no fill),
## so the game can never hang waiting for an ad.

signal finished(ok: bool)


func is_rewarded_ready() -> bool:
	return false


## Emits finished(true) only when the reward was earned.
func show_rewarded(_placement: String) -> void:
	finished.emit.call_deferred(false)


func show_interstitial(_placement: String) -> void:
	finished.emit.call_deferred(true)


func loading_finished() -> void:
	pass


func gameplay_start() -> void:
	pass


func gameplay_stop() -> void:
	pass
