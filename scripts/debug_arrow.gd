class_name DebugArrow
extends Control
## Round HUD button with an up or down arrow (dir 1 / -1) or a skull (dir 0 = lose a life), same look as SoundToggle.
## Debug mode only.

signal pressed

var _dir: int


func _init(dir: int) -> void:
	_dir = dir
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			pressed.emit()
			accept_event()


func _draw() -> void:
	var s: float = size.x
	var c: Vector2 = size * 0.5
	draw_circle(c + Vector2(0.0, 2.0), s * 0.5, Color(UiSkin.INK, 0.25))
	draw_circle(c, s * 0.5, SoundToggle.RIM)
	draw_circle(c, s * 0.5 - maxf(2.0, s * 0.07), UiSkin.CREAM)
	if _dir == 0:
		_draw_skull(c, s)
		return
	var d: float = float(_dir)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(0.0, -0.22 * s * d), c + Vector2(0.24 * s, 0.1 * s * d), c + Vector2(0.09 * s, 0.1 * s * d),
		c + Vector2(0.09 * s, 0.24 * s * d), c + Vector2(-0.09 * s, 0.24 * s * d), c + Vector2(-0.09 * s, 0.1 * s * d),
		c + Vector2(-0.24 * s, 0.1 * s * d)]), UiSkin.INK)


func _draw_skull(c: Vector2, s: float) -> void:
	draw_circle(c + Vector2(0.0, -0.05 * s), 0.24 * s, UiSkin.INK)
	draw_rect(Rect2(c + Vector2(-0.14 * s, 0.08 * s), Vector2(0.28 * s, 0.16 * s)), UiSkin.INK)
	for x: float in [-0.09, 0.09]:
		draw_circle(c + Vector2(x * s, -0.05 * s), 0.065 * s, UiSkin.CREAM)
	for x: float in [-0.07, 0.0, 0.07]:
		draw_line(c + Vector2(x * s, 0.15 * s), c + Vector2(x * s, 0.24 * s), UiSkin.CREAM, maxf(1.0, 0.03 * s))
