class_name PawBar
extends Control
## Lives in the HUD: 9 paw slots, an opaque paw per life, a faint one per empty slot. While the extra slots 6..9 are
## still locked (lives == 5, not unlocked) a padlock plate with a "play" mark covers them: tapping it asks for a
## rewarded ad (`unlock_requested`).

signal unlock_requested

const SLOTS: int = LivesSystem.MAX_LIVES
const BASE: int = LivesSystem.BASE_LIVES
const LOSS_MS: float = 650.0
const GAIN_MS: float = 350.0
const PAW: Color = Color(0.93, 0.49, 0.1)
const PAW_EMPTY: Color = Color(1.0, 0.96, 0.84, 0.38)

var lives: int = BASE
var padlock: bool = false
var slot: float = 30.0
var _lost_slot: int = -1
var _lost_ms: int = 0
var _gain_from: int = -1
var _gain_ms: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


func set_lives(value: int, show_padlock: bool) -> void:
	var now: int = Time.get_ticks_msec()
	if value < lives:
		_lost_slot = value  # index of the paw that just went out
		_lost_ms = now
	elif value > lives:
		_gain_from = lives
		_gain_ms = now
	lives = value
	padlock = show_padlock
	queue_redraw()


## Rect (local units) of the padlock plate over slots 6..9.
func padlock_rect() -> Rect2:
	return Rect2(slot * BASE - 2.0, 0.0, slot * (SLOTS - BASE) + 2.0, slot)


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	if (_lost_slot >= 0 and now - _lost_ms < LOSS_MS) or (_gain_from >= 0 and now - _gain_ms < GAIN_MS):
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not padlock or not event is InputEventMouseButton:
		return
	var mb := event as InputEventMouseButton
	if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and padlock_rect().grow(4.0).has_point(mb.position):
		unlock_requested.emit()
		accept_event()


func _draw() -> void:
	var now: int = Time.get_ticks_msec()
	for i in SLOTS:
		var center := Vector2(slot * (i + 0.5), slot * 0.5)
		var r: float = slot * 0.5
		if i < lives:
			var k: float = 1.0
			if _gain_from >= 0 and i >= _gain_from:
				var t: float = clampf(float(now - _gain_ms) / GAIN_MS, 0.0, 1.0)
				k = 1.0 + 0.35 * sin(t * PI)
			_paw(center, r * k, PAW, 1.0)
		elif padlock and i >= BASE:
			continue  # under the padlock plate
		else:
			_paw(center, r, PAW_EMPTY, 0.0)
			if i == _lost_slot and now - _lost_ms < LOSS_MS:
				var t: float = clampf(float(now - _lost_ms) / LOSS_MS, 0.0, 1.0)
				_paw(center, r * (1.0 + 0.6 * t), Color(PAW, 1.0 - t), 1.0 - t)
	if padlock:
		_draw_padlock(padlock_rect())


## A cat paw: big pad + four toe beans, cream rim for contrast on any background.
func _paw(c: Vector2, r: float, color: Color, rim_alpha: float) -> void:
	var rim := Color(UiSkin.CREAM, rim_alpha * color.a if rim_alpha > 0.0 else 0.0)
	var pad_c: Vector2 = c + Vector2(0.0, r * 0.28)
	var toes: Array[Vector2] = [Vector2(-0.52, -0.12), Vector2(-0.19, -0.5), Vector2(0.19, -0.5), Vector2(0.52, -0.12)]
	if rim.a > 0.0:
		_ellipse(pad_c, Vector2(r * 0.5, r * 0.4) + Vector2.ONE * r * 0.1, rim)
		for toe: Vector2 in toes:
			draw_circle(c + toe * r, r * 0.25, rim)
	_ellipse(pad_c, Vector2(r * 0.5, r * 0.4), color)
	for toe: Vector2 in toes:
		draw_circle(c + toe * r, r * 0.17, color)


func _ellipse(c: Vector2, radii: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 20:
		var a: float = TAU * float(i) / 20.0
		points.append(c + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_colored_polygon(points, color)


## Cream plate, padlock in the middle, a small "watch" (play) mark: tap = rewarded ad for 4 more lives.
func _draw_padlock(rect: Rect2) -> void:
	var plate := StyleBoxFlat.new()
	plate.bg_color = UiSkin.CREAM
	plate.border_color = SoundToggle.RIM
	plate.set_border_width_all(2)
	plate.set_corner_radius_all(int(slot * 0.5))
	plate.shadow_color = Color(UiSkin.INK, 0.25)
	plate.shadow_offset = Vector2(0, 2)
	draw_style_box(plate, rect)
	for i in range(BASE, SLOTS):
		_paw(Vector2(slot * (i + 0.5), slot * 0.5), slot * 0.42, Color(UiSkin.INK, 0.13), 0.0)
	var c: Vector2 = rect.get_center() - Vector2(slot * 0.42, 0.0)
	var s: float = slot * 0.62
	draw_arc(c + Vector2(0.0, -s * 0.12), s * 0.26, PI, TAU, 12, UiSkin.INK, s * 0.11, true)
	draw_rect(Rect2(c + Vector2(-s * 0.38, -s * 0.12), Vector2(s * 0.76, s * 0.6)), UiSkin.GOLD.darkened(0.1))
	draw_rect(Rect2(c + Vector2(-s * 0.38, -s * 0.12), Vector2(s * 0.76, s * 0.6)), UiSkin.INK, false, 1.5)
	draw_circle(c + Vector2(0.0, s * 0.12), s * 0.08, UiSkin.INK)
	var p: Vector2 = rect.get_center() + Vector2(slot * 0.55, 0.0)
	draw_circle(p, slot * 0.34, UiSkin.ORANGE)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-slot * 0.1, -slot * 0.16), p + Vector2(slot * 0.17, 0.0), p + Vector2(-slot * 0.1, slot * 0.16)]), Color.WHITE)
