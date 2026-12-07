class_name CameraRig
extends Camera2D

const SCREEN: float = 640.0
const LEAD_RATIO: float = 0.156
const KILL_LINE_OFFSET: float = 50.0
# World units at the bottom of the view covered by the on-screen touch controls (phones only).
const TOUCH_CONTROLS_MARGIN: float = 150.0
# How far below the highest camera position the view may sink to show a shelf the cat fell onto.
const MAX_DROP: float = 150.0
const DROP_SMOOTHING: float = 6.0

var _shake_tween: Tween = null
var _view_height: float = 0.0  # world height the camera was last anchored for
var _peak_y: float = 0.0  # highest (smallest y) camera position reached; the kill line hangs off it


func _ready() -> void:
	zoom = Vector2.ONE * ScreenFit.zoom()
	# keep the bottom of the view where it was on the square screen (plus room for the touch controls)
	var margin: float = TOUCH_CONTROLS_MARGIN if TouchControls.is_mobile() else 0.0
	global_position.y = SCREEN + margin - ScreenFit.world_height(self) * 0.5
	_peak_y = global_position.y
	_view_height = ScreenFit.world_height(self)


# The view changed height (window resize / rotation): keep the bottom edge where it was.
func reanchor() -> void:
	var height: float = ScreenFit.world_height(self)
	var shift: float = (_view_height - height) * 0.5
	global_position.y += shift
	_peak_y += shift
	_view_height = height


func follow_player(player: Node2D) -> void:
	var height: float = ScreenFit.world_height(self)
	var want_y: float = player.global_position.y - height * LEAD_RATIO
	_peak_y = minf(_peak_y, want_y)
	var cam_y: float = want_y
	if want_y > global_position.y:  # falling: sink gently, never further than MAX_DROP below the peak
		var target: float = minf(want_y, _peak_y + MAX_DROP)
		cam_y = lerpf(global_position.y, target, 1.0 - exp(-DROP_SMOOTHING * get_physics_process_delta_time()))
	elif want_y < global_position.y:
		cam_y = want_y
	global_position = Vector2(SCREEN * 0.5, cam_y)


# Debug teleports: drop the peak so the camera may go back down, and cut straight to the player.
func snap_to(player: Node2D) -> void:
	var want_y: float = player.global_position.y - ScreenFit.world_height(self) * LEAD_RATIO
	_peak_y = want_y
	global_position = Vector2(SCREEN * 0.5, want_y)


func kill_line() -> float:
	return global_position.y + ScreenFit.world_height(self) * 0.5 + KILL_LINE_OFFSET  # bottom of the view as it is now, so off-screen shelves are not safe


func shake(strength: float) -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	offset = Vector2.ZERO
	_shake_tween = create_tween()
	for _i in 5:
		_shake_tween.tween_property(self, "offset", Vector2(randf_range(-strength, strength), randf_range(-strength, strength)), 0.045)
	_shake_tween.tween_property(self, "offset", Vector2.ZERO, 0.045)


func kill_shake() -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	offset = Vector2.ZERO
