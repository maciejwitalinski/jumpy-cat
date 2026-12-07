extends Node

# REVIVE_OFFER: the last life is gone, the revive dialog waits (frozen). AD: a rewarded ad runs during play (frozen).
enum State { MENU, PLAY, PAUSED, GAME_OVER, REVIVE_OFFER, AD }
enum Event { START, PAUSE, RESUME, DEATH, RESTART, QUIT, OFFER_REVIVE, REVIVE, AD_START, AD_END }

signal state_changed(new_state: int)

var state: State = State.MENU


func _ready() -> void:
	get_window().size_changed.connect(_fit_aspect)
	_fit_aspect()
	Engine.time_scale = 0.0  # boot into MENU with the simulation frozen (physics ticks at delta 0; all gameplay is state-gated)


# Tall windows grow the view upward ("expand"); wide ones (desktop full screen) get bars instead, because the
# HUD is anchored to the left edge and the tower is only 640 units wide.
func _fit_aspect() -> void:
	var window: Window = get_window()
	var size: Vector2i = window.size
	var wide: bool = size.x > size.y
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP if wide else Window.CONTENT_SCALE_ASPECT_EXPAND


func transition(event: Event) -> bool:
	var next: int = _next_state(event)
	if next < 0:
		push_warning("GameFlow: event %d invalid in state %d" % [event, state])
		return false
	if next == state:
		return false
	state = next
	match state:
		State.MENU, State.PAUSED, State.REVIVE_OFFER, State.AD:
			Engine.time_scale = 0.0
		State.PLAY, State.GAME_OVER:
			Engine.time_scale = 1.0
	state_changed.emit(state)
	return true


func _next_state(event: Event) -> int:
	match state:
		State.MENU:
			if event == Event.START:
				return State.PLAY
		State.PLAY:
			if event == Event.PAUSE:
				return State.PAUSED
			if event == Event.DEATH:
				return State.GAME_OVER
			if event == Event.OFFER_REVIVE:
				return State.REVIVE_OFFER
			if event == Event.AD_START:
				return State.AD
		State.REVIVE_OFFER:
			if event == Event.REVIVE:
				return State.PLAY
			if event == Event.DEATH:
				return State.GAME_OVER
		State.AD:
			if event == Event.AD_END:
				return State.PLAY
		State.PAUSED:
			if event == Event.RESUME:
				return State.PLAY
			if event == Event.QUIT:
				return State.MENU
		State.GAME_OVER:
			if event == Event.RESTART:
				return State.PLAY
			if event == Event.QUIT:
				return State.MENU
	return -1
