class_name TouchControls
extends CanvasLayer
## Translucent on-screen controls drawn over the game (touch devices only).
## Left half: floating analog stick (hold and steer left/right). Right half: hold to jump.

const STICK_RADIUS: float = 70.0
const STICK_DEADZONE: float = 0.12
const JUMP_RADIUS: float = 64.0
const EDGE_MARGIN: float = 110.0
const BOTTOM_MARGIN: float = 150.0
const PAUSE_SIZE: Vector2 = Vector2(52.0, 44.0)
const COLOR_IDLE: Color = Color(1, 1, 1, 0.14)
const COLOR_DOWN: Color = Color(1, 1, 1, 0.32)
const COLOR_GLYPH: Color = Color(1, 1, 1, 0.6)

var _stick_finger: int = -1
var _stick_origin: Vector2 = Vector2.ZERO
var _stick_pos: Vector2 = Vector2.ZERO
var _jump_finger: int = -1

@onready var _canvas: Control = $Canvas
# sizes enlarged on phones together with the rest of the UI
var _stick_radius: float = STICK_RADIUS * ScreenFit.ui_scale()
var _jump_radius: float = JUMP_RADIUS * ScreenFit.ui_scale()
var _edge_margin: float = EDGE_MARGIN * ScreenFit.ui_scale()
var _bottom_margin: float = BOTTOM_MARGIN * ScreenFit.ui_scale()


static func is_mobile() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") or DisplayServer.is_touchscreen_available() or OS.get_cmdline_user_args().has("--touch")


func _ready() -> void:
	visible = is_mobile()
	set_process_input(visible)
	_canvas.draw.connect(_draw_controls)
	GameFlow.state_changed.connect(func(_s: int) -> void: _release_all())


func _exit_tree() -> void:
	_release_all()


func _pause_rect() -> Rect2:
	var size: Vector2 = PAUSE_SIZE * ScreenFit.ui_scale()
	var top: float = (HUD.TOGGLE_TOP + HUD.TOGGLE_SIZE) * ScreenFit.ui_scale() + 14.0 + ScreenFit.top_inset(self)
	return Rect2(Vector2(_canvas.size.x - size.x - 8.0, top), size)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_press(touch.index, touch.position)
		else:
			_release(touch.index)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _stick_finger:
			_stick_pos = drag.position
			_apply_stick()
			_canvas.queue_redraw()


func _press(index: int, pos: Vector2) -> void:
	match GameFlow.state:
		GameFlow.State.MENU:
			pass  # the menu has its own buttons
		GameFlow.State.PAUSED:
			pass  # RESUME / MENU buttons on the pause dialog
		GameFlow.State.GAME_OVER:
			pass  # PLAY AGAIN / MENU buttons on the game over dialog
		GameFlow.State.PLAY:
			if HUD.toggles_rect(self).has_point(pos) or HUD.debug_rect(self).has_point(pos) or HUD.paws_rect(self).has_point(pos):
				pass  # HUD buttons handle this tap themselves
			elif _pause_rect().grow(8.0).has_point(pos):
				_tap("pause")
			elif pos.x < _canvas.size.x * 0.5:
				if _stick_finger == -1:
					_stick_finger = index
					_stick_origin = pos
					_stick_pos = pos
					_canvas.queue_redraw()
			elif _jump_finger == -1:
				_jump_finger = index
				Input.action_press("jump")
				_canvas.queue_redraw()


func _release(index: int) -> void:
	if index == _stick_finger:
		_stick_finger = -1
		_apply_stick()
	elif index == _jump_finger:
		_jump_finger = -1
		Input.action_release("jump")
	_canvas.queue_redraw()


func _apply_stick() -> void:
	var x: float = 0.0
	if _stick_finger != -1:
		x = clampf((_stick_pos.x - _stick_origin.x) / _stick_radius, -1.0, 1.0)
		if absf(x) < STICK_DEADZONE:
			x = 0.0
	if x < 0.0:
		Input.action_release("move_right")
		Input.action_press("move_left", -x)
	elif x > 0.0:
		Input.action_release("move_left")
		Input.action_press("move_right", x)
	else:
		Input.action_release("move_left")
		Input.action_release("move_right")


func _release_all() -> void:
	_stick_finger = -1
	_jump_finger = -1
	for action: String in ["move_left", "move_right", "jump"]:
		Input.action_release(action)
	if is_instance_valid(_canvas):
		_canvas.queue_redraw()


func _tap(action: String) -> void:
	for pressed in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = pressed
		Input.parse_input_event(ev)


func _draw_controls() -> void:
	var size: Vector2 = _canvas.size
	if GameFlow.state != GameFlow.State.PLAY:
		return
	var origin: Vector2 = _stick_origin if _stick_finger != -1 else Vector2(_edge_margin, size.y - _bottom_margin)
	var knob: Vector2 = origin
	if _stick_finger != -1:
		knob = origin + Vector2(clampf(_stick_pos.x - origin.x, -_stick_radius, _stick_radius), 0.0)
	_canvas.draw_circle(origin, _stick_radius, COLOR_IDLE)
	_canvas.draw_arc(origin, _stick_radius, 0.0, TAU, 48, COLOR_GLYPH * Color(1, 1, 1, 0.5), 2.0)
	_canvas.draw_circle(knob, _stick_radius * 0.45, COLOR_DOWN if _stick_finger != -1 else COLOR_IDLE)
	_draw_arrow(origin + Vector2(-_stick_radius - 18.0, 0.0), -1.0)
	_draw_arrow(origin + Vector2(_stick_radius + 18.0, 0.0), 1.0)
	var jump_center := Vector2(size.x - _edge_margin, size.y - _bottom_margin)
	_canvas.draw_circle(jump_center, _jump_radius, COLOR_DOWN if _jump_finger != -1 else COLOR_IDLE)
	_canvas.draw_arc(jump_center, _jump_radius, 0.0, TAU, 48, COLOR_GLYPH * Color(1, 1, 1, 0.5), 2.0)
	_canvas.draw_colored_polygon(PackedVector2Array([jump_center + Vector2(0, -22), jump_center + Vector2(-24, 12), jump_center + Vector2(24, 12)]), COLOR_GLYPH)
	var pause := _pause_rect()
	_canvas.draw_rect(pause, COLOR_IDLE)
	var u: float = ScreenFit.ui_scale()
	_canvas.draw_rect(Rect2(pause.position + Vector2(16, 11) * u, Vector2(7, 22) * u), COLOR_GLYPH)
	_canvas.draw_rect(Rect2(pause.position + Vector2(29, 11) * u, Vector2(7, 22) * u), COLOR_GLYPH)


func _draw_arrow(at: Vector2, dir: float) -> void:
	_canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(10 * dir, 0), at + Vector2(-6 * dir, -12), at + Vector2(-6 * dir, 12)]), COLOR_GLYPH * Color(1, 1, 1, 0.7))
