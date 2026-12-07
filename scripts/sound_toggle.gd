class_name SoundToggle
extends Control
## Small round HUD icon button: a speaker (all sounds) or a music note, with an orange slash while switched off.

signal toggled_to(on: bool)

enum Kind { MUSIC, SOUND }

var on: bool
var _kind: Kind


func _init(kind: Kind, initial_on: bool) -> void:
	_kind = kind
	on = initial_on
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


func _gui_input(event: InputEvent) -> void:
	var pressed: bool = false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		pressed = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if pressed:
		on = not on
		toggled_to.emit(on)
		queue_redraw()
		accept_event()


const RIM: Color = Color(0.85, 0.55, 0.15)


## Same look as the cat avatar in the top bar: round cream plate, orange rim, warm brown glyph.
func _draw() -> void:
	var s: float = size.x
	var c: Vector2 = size * 0.5
	var plate: Color = UiSkin.CREAM if on else UiSkin.CREAM.darkened(0.18)
	var ink: Color = UiSkin.INK if on else UiSkin.INK.lerp(plate, 0.45)
	draw_circle(c + Vector2(0.0, 2.0), s * 0.5, Color(UiSkin.INK, 0.25))
	draw_circle(c, s * 0.5, RIM if on else RIM.lerp(plate, 0.4))
	draw_circle(c, s * 0.5 - maxf(2.0, s * 0.07), plate)
	if _kind == Kind.SOUND:
		draw_colored_polygon(PackedVector2Array([
			Vector2(0.27, 0.41) * s, Vector2(0.38, 0.41) * s, Vector2(0.52, 0.28) * s,
			Vector2(0.52, 0.72) * s, Vector2(0.38, 0.59) * s, Vector2(0.27, 0.59) * s]), ink)
		if on:
			for r: float in [0.13, 0.23]:
				_round_arc(Vector2(0.52, 0.5) * s, r * s, ink, s * 0.06)
	else:
		draw_circle(Vector2(0.42, 0.67) * s, 0.1 * s, ink)
		var top := Vector2(0.52, 0.27) * s
		draw_line(Vector2(0.52, 0.67) * s, top, ink, s * 0.07)
		draw_line(top, Vector2(0.7, 0.4) * s, ink, s * 0.08)
		draw_circle(top, s * 0.035, ink)
		draw_circle(Vector2(0.7, 0.4) * s, s * 0.04, ink)
	if not on:
		var a := Vector2(0.24, 0.76) * s
		var b := Vector2(0.76, 0.24) * s
		draw_line(a, b, UiSkin.CREAM, s * 0.17)
		draw_line(a, b, UiSkin.ORANGE.darkened(0.1), s * 0.09)
		draw_circle(a, s * 0.045, UiSkin.ORANGE.darkened(0.1))
		draw_circle(b, s * 0.045, UiSkin.ORANGE.darkened(0.1))


func _round_arc(center: Vector2, radius: float, color: Color, width: float) -> void:
	draw_arc(center, radius, -PI / 3.0, PI / 3.0, 10, color, width, true)
	for angle: float in [-PI / 3.0, PI / 3.0]:
		draw_circle(center + Vector2.from_angle(angle) * radius, width * 0.5, color)
