class_name ScreenFit
extends RefCounted
## The game is authored for 640x640. On tall (portrait) screens the viewport grows
## taller (stretch aspect "expand") and everything vertical adapts to it.

const BASE: float = 640.0
## The camera never scrolls sideways. Phones zoom in and the tower itself gets narrower (walls sit on the view
## edges, see left()/right()), so the cat and shelves are bigger without the view sliding left/right.
const MOBILE_ZOOM: float = 1.6


## UI (HUD, menus, dialogs, touch controls) is enlarged on phones; layers are scaled, so layouts are built in ui_width() units.
const MOBILE_UI_SCALE: float = 1.3


static func ui_scale() -> float:
	return MOBILE_UI_SCALE if TouchControls.is_mobile() else 1.0


## Width of the UI canvas in its own (pre-scale) units.
static func ui_width() -> float:
	return BASE / ui_scale()


## Scales a whole overlay layer around the screen centre (dialogs keep their position, just bigger).
static func scale_overlay(layer: CanvasLayer) -> void:
	var u: float = ui_scale()
	layer.scale = Vector2(u, u)
	layer.offset = Vector2(BASE * 0.5, height(layer) * 0.5) * (1.0 - u)


static func zoom() -> float:
	return MOBILE_ZOOM if TouchControls.is_mobile() else 1.0


## Visible height in WORLD units (camera zoom applied). UI/overlays use height() (viewport units) instead.
static func world_height(node: Node) -> float:
	return height(node) / zoom()


## Visible edges in world units (the camera is locked to x = 320).
static func left(node: Node) -> float:
	return BASE * 0.5 - world_width(node) * 0.5


static func right(node: Node) -> float:
	return BASE * 0.5 + world_width(node) * 0.5


## Visible width in world units.
static func world_width(_node: Node) -> float:
	return BASE / zoom()


static func height(node: Node) -> float:
	return maxf(BASE, node.get_viewport().get_visible_rect().size.y)


static func shift(node: Node) -> float:
	return (height(node) - BASE) * 0.5


## Stretches `dim` over the whole screen and re-centres the other Control children of `root`.
static func fit_overlay(root: Node, dim: Control) -> void:
	var dy: float = shift(root)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for child: Node in root.get_children():
		if child is Control and child != dim:
			(child as Control).position.y += dy


## Height (in viewport units) of the status bar / camera cutout, 0 off-device.
static func top_inset(node: Node) -> float:
	if not TouchControls.is_mobile():
		return 0.0
	var window_h: float = float(DisplayServer.window_get_size().y)
	if window_h <= 0.0:
		return 0.0
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	return float(safe.position.y) * node.get_viewport().get_visible_rect().size.y / window_h
