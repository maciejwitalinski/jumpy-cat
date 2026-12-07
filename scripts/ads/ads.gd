extends Node
## Autoload `Ads`: one API over the ad backend (DummyAds).
## Mutes all audio while an ad runs; the caller freezes the game (GameFlow AD / REVIVE_OFFER states).
## Placements: unlock_paws, revive, refill_menu, restart.

signal ad_started
signal ad_finished

var busy: bool = false
var _backend: AdsBackend
var _gameplay: bool = false
var _game_overs_since_break: int = 0
var _last_interstitial_ms: int = -1
var _last_rewarded_ms: int = -1
var _show_id: int = 0
var _played_once: bool = false  # no break before the first game of a session

## Safety net: a backend that never reports back (broken SDK, lost callback) must not freeze the game forever.
const WATCHDOG_SECONDS: float = 120.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_backend = DummyAds.new()
	_backend.name = "Backend"
	add_child(_backend)
	GameFlow.state_changed.connect(_on_flow_state_changed)
	_backend.loading_finished.call_deferred()


func backend_name() -> String:
	return _backend.get_class() if _backend.get_script() == null else (_backend.get_script() as Script).get_global_name()


func is_rewarded_ready() -> bool:
	return not busy and _backend.is_rewarded_ready()


## Awaitable. True only when the player watched the ad to the end (reward earned).
func show_rewarded(placement: String) -> bool:
	if not is_rewarded_ready():
		return false
	_begin()
	_arm_watchdog(false)
	_backend.show_rewarded(placement)
	var ok: bool = await _backend.finished
	_last_rewarded_ms = Time.get_ticks_msec()
	_end()
	return ok


## Count a finished run for the interstitial pacing.
func note_game_over() -> void:
	_game_overs_since_break += 1


## Awaitable. Shows a break between runs when the platform's pacing allows it; returns at once otherwise.
func maybe_interstitial(placement: String) -> void:
	if busy or not _interstitial_due():
		return
	_begin()
	_arm_watchdog(true)
	_backend.show_interstitial(placement)
	await _backend.finished
	_last_interstitial_ms = Time.get_ticks_msec()
	_game_overs_since_break = 0
	_end()


func _interstitial_due() -> bool:
	if not Platform.interstitials_enabled or not _played_once:
		return false
	var now: int = Time.get_ticks_msec()
	var min_ms: int = Platform.interstitial_min_seconds * 1000
	if _game_overs_since_break < Platform.interstitial_every_n:
		return false
	if _last_interstitial_ms >= 0 and now - _last_interstitial_ms < min_ms:
		return false
	if _last_rewarded_ms >= 0 and now - _last_rewarded_ms < min_ms:
		return false  # never right after a rewarded ad
	return true


func _arm_watchdog(result: bool) -> void:
	_show_id += 1
	var id: int = _show_id
	await get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout
	if busy and id == _show_id:
		push_warning("Ads: no answer from the ad backend after %d s, giving up" % int(WATCHDOG_SECONDS))
		_backend.finished.emit(result)


func _begin() -> void:
	busy = true
	_set_gameplay(false)
	Audio.set_ad_muted(true)
	ad_started.emit()


func _end() -> void:
	busy = false
	Audio.set_ad_muted(false)
	ad_finished.emit()
	_on_flow_state_changed(GameFlow.state)


func _on_flow_state_changed(new_state: int) -> void:
	if new_state == GameFlow.State.PLAY:
		_played_once = true
	if not busy:
		_set_gameplay(new_state == GameFlow.State.PLAY)


func _set_gameplay(on: bool) -> void:
	if on == _gameplay:
		return
	_gameplay = on
	if on:
		_backend.gameplay_start()
	else:
		_backend.gameplay_stop()
