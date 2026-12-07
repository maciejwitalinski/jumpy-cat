class_name Floor
extends StaticBody2D

const THICKNESS: float = 16.0
const WALL_WIDTH: float = 32.0
const BREAKABLE_FALL_GRAVITY: float = 1500.0
const BREAKABLE_FALL_FREE_TIME: float = 2.0
const BAND_START_EVERY: int = 100
const START_ART_ID: String = "floor_start"
const START_VISUAL_HEIGHT: float = 32.0
const SIGN_ART_PREFIX: String = "sign_"
const SIGN_OVERLAP: float = 2.0
# writable centre of the sign art, as a fraction of its size (tune once the art is final)
const SIGN_FIELD: Rect2 = Rect2(0.15, 0.25, 0.7, 0.66)

const COLOR_NORMAL: Color = Color(0.75, 0.78, 0.82, 1)
const COLOR_BREAKABLE: Color = Color(0.6, 0.6, 0.64, 1)
const COLOR_BREAKABLE_CRACKED: Color = Color(0.42, 0.4, 0.45, 1)
const CRACK_MODULATE: Color = Color(0.6, 0.58, 0.62, 1)

# per-theme tint multiplier for the shared placeholders/breakable look (white = untouched art)
const THEME_TINT: Dictionary = {}
# Tallest a shelf sprite is drawn (px); the sprite is stretched to the shelf width and top-aligned to the collision top.
const MAX_VISUAL_HEIGHT: float = 48.0
# extra vertical stretch of a shelf look (the flat mushroom caps are thin, so they are drawn thicker)
const SHELF_STRETCH: Dictionary = {"shelf_mushrooms": 1.5, "shelf_mushrooms_2": 1.5}
# Shelves narrowed for phones (width_scale) would get paper-thin if scaled uniformly, so they keep at least this height.
const MIN_VISUAL_HEIGHT: float = 26.0
# Giraffe necks are drawn at a fixed scale (as thick as the beams) and may be longer than the shelf: the surplus is the part
# inside the wall (off screen), the head stays on the free end.
const NECK_SCALE: float = 0.46
const BREAKABLE_MODULATE: Color = Color(0.9, 0.84, 0.8, 1)

enum BreakableState { INTACT, CRACKED, BROKEN }

signal broken(floor_node: Floor)
signal landed(floor_node: Floor)

@export var type: String = "normal"
@export var number: int = 0
@export var width: float = 110.0
@export var theme: String = "planks"
# giraffe stage: -1 / 1 = neck from the left / right screen edge (art flipped so the head faces inward), 0 = plain beam
var neck_side: int = 0

@onready var _collision: CollisionShape2D = $CollisionShape2D
@onready var _visual: ColorRect = $Visual
@onready var _tex_visual: Sprite2D = $TexVisual
@onready var _sign_plate: ColorRect = $SignPlate
@onready var _sign_sprite: Sprite2D = $SignSprite
@onready var _sign_label: Label = $SignLabel

var _breakable_state: BreakableState = BreakableState.INTACT
var _fall_velocity: float = 0.0
var _fall_elapsed: float = 0.0


func _ready() -> void:
	configure(number, width, type, theme)


func _physics_process(delta: float) -> void:
	if _breakable_state != BreakableState.BROKEN:
		return
	_fall_velocity += BREAKABLE_FALL_GRAVITY * delta
	position.y += _fall_velocity * delta
	_fall_elapsed += delta
	if _fall_elapsed >= BREAKABLE_FALL_FREE_TIME:
		queue_free()


func configure(new_number: int, new_width: float, new_type: String = "normal", new_theme: String = "planks") -> void:
	number = new_number
	width = new_width
	type = new_type
	theme = new_theme
	_breakable_state = BreakableState.INTACT
	_fall_velocity = 0.0
	_fall_elapsed = 0.0
	var shape := RectangleShape2D.new()
	shape.size = Vector2(width, THICKNESS)
	_collision.shape = shape
	_collision.one_way_collision = true
	_visual.offset_left = -width * 0.5
	_visual.offset_right = width * 0.5
	_visual.offset_top = -THICKNESS * 0.5
	_visual.offset_bottom = THICKNESS * 0.5 if not is_band_start() else -THICKNESS * 0.5 + START_VISUAL_HEIGHT
	_apply_visuals()
	_apply_sign()


func set_active(active: bool) -> void:
	if _breakable_state == BreakableState.BROKEN:
		return
	_collision.disabled = not active
	visible = active


func register_contact() -> BreakableState:
	if type != "breakable":
		return _breakable_state
	match _breakable_state:
		BreakableState.INTACT:
			_breakable_state = BreakableState.CRACKED
			_visual.color = _tinted(COLOR_BREAKABLE_CRACKED, _theme_tint())
			_tex_visual.modulate = _cracked_modulate()
			Audio.sfx("breakable_crack")
		BreakableState.CRACKED:
			_breakable_state = BreakableState.BROKEN
			_collision.disabled = true
			Audio.sfx("breakable_break")
			broken.emit(self)
	return _breakable_state


func note_landed() -> void:
	landed.emit(self)


func is_broken() -> bool:
	return _breakable_state == BreakableState.BROKEN


func x_left() -> float:
	return global_position.x - width * 0.5


func is_band_start() -> bool:
	return number > 0 and (number - 1) % BAND_START_EVERY == 0


func x_right() -> float:
	return global_position.x + width * 0.5


func top_y() -> float:
	return global_position.y - THICKNESS * 0.5


func _theme_tint() -> Color:
	return THEME_TINT.get(theme, Color.WHITE)


func _tinted(base: Color, tint: Color) -> Color:
	return Color(base.r * tint.r, base.g * tint.g, base.b * tint.b, base.a * tint.a)


func _cracked_modulate() -> Color:
	return _tinted(Color.WHITE, CRACK_MODULATE)


# A theme may ship several shelf looks: shelf_<theme>, shelf_<theme>_2, shelf_<theme>_3, ...
# The look is picked by floor number, so a given floor always looks the same.
func _shelf_tex_id() -> String:
	var base: String = "shelf_" + theme
	if is_band_start() and ArtLoader.has_manifest_entry(base + "_main"):
		return base + "_main"  # full-width slab, drawn wider than the screen
	if neck_side != 0 and ArtLoader.has_manifest_entry("neck_" + theme):
		base = "neck_" + theme
	var ids: Array[String] = [base]
	var n: int = 2
	while ArtLoader.has_manifest_entry("%s_%d" % [base, n]):
		ids.append("%s_%d" % [base, n])
		n += 1
	return ids[number % ids.size()]


func _apply_visuals() -> void:
	var tint: Color = _theme_tint()
	var color: Color = _tinted(COLOR_BREAKABLE if type == "breakable" else COLOR_NORMAL, tint)
	var tex_id: String = _shelf_tex_id()
	var texture: Texture2D = ArtLoader.tex(tex_id)
	var modulate: Color = Color.WHITE
	if type == "breakable":
		modulate = _cracked_modulate() if _breakable_state == BreakableState.CRACKED else BREAKABLE_MODULATE
	_visual.color = color
	_visual.visible = texture == null
	_tex_visual.texture = texture
	_tex_visual.visible = texture != null
	_tex_visual.modulate = modulate
	_tex_visual.flip_h = neck_side > 0
	_tex_visual.position = Vector2.ZERO
	_tex_visual.scale = Vector2.ONE
	if texture != null:
		var base: Vector2 = texture.get_size()
		if base.x <= 0.0 or base.y <= 0.0:
			base = ArtLoader.target_size(tex_id)
		if base.x > 0.0 and base.y > 0.0:
			var sx: float = width / base.x
			var neck: bool = neck_side != 0 and tex_id.begins_with("neck_")
			if neck:
				sx = NECK_SCALE
			var sy: float = sx if (tex_id.ends_with("_main") or neck) else clampf(sx, MIN_VISUAL_HEIGHT / base.y, MAX_VISUAL_HEIGHT / base.y)
			sy *= SHELF_STRETCH.get(tex_id, 1.0)
			_tex_visual.scale = Vector2(sx, sy)
			# align the sprite's walkable surface (not its bbox top: flowers/pots stick out) with the collision top
			var surface_px: float = ArtLoader.surface(tex_id) * base.y * sy
			var shift: float = 0.0
			if neck:  # head end flush with the free end of the shelf, the rest reaches into the wall
				shift = -float(neck_side) * (width - base.x * sx) * 0.5
			_tex_visual.position = Vector2(shift, -THICKNESS * 0.5 - surface_px + base.y * sy * 0.5)


# milestone sign: every 10th floor (10, 20, 30...) hangs a themed frame with its number right under the platform;
# without sign art for the theme it falls back to the flat plate above the platform
func _apply_sign() -> void:
	var show_sign: bool = number > 0 and number % 10 == 0
	_sign_plate.visible = false
	_sign_sprite.visible = false
	_sign_label.visible = show_sign
	if not show_sign:
		return
	_sign_label.text = str(number)
	var sign_tex: Texture2D = ArtLoader.tex(SIGN_ART_PREFIX + theme)
	if sign_tex != null:
		var sign_size: Vector2 = ArtLoader.target_size(SIGN_ART_PREFIX + theme)
		_sign_sprite.texture = sign_tex
		_sign_sprite.scale = sign_size / sign_tex.get_size()
		_sign_sprite.position = Vector2(-sign_size.x * 0.5, THICKNESS * 0.5 - SIGN_OVERLAP)
		_sign_sprite.visible = true
		# number sits in the plain centre of the frame, below the hanging cords
		_sign_label.size = Vector2(sign_size.x * SIGN_FIELD.size.x, sign_size.y * SIGN_FIELD.size.y)
		_sign_label.position = _sign_sprite.position + sign_size * SIGN_FIELD.position
		return
	var plate_size := Vector2(34.0, 22.0)
	_sign_plate.visible = true
	_sign_plate.offset_left = -plate_size.x * 0.5
	_sign_plate.offset_right = plate_size.x * 0.5
	_sign_plate.offset_top = -THICKNESS * 0.5 - 30.0
	_sign_plate.offset_bottom = _sign_plate.offset_top + plate_size.y
	_sign_label.position = Vector2(-plate_size.x * 0.5, _sign_plate.offset_top + 3.0)
	_sign_label.size = Vector2(plate_size.x, plate_size.y - 6.0)
