class_name TowerGenerator
extends RefCounted

# difficulty ramps linearly from floor 1 to RAMP_FLOORS (the last stage), then stays at its hardest. Values are (start, end).
# Jump height: 700 px/s straight up = 163 units, +0.6 per px/s of horizontal speed; running (190) = 221, full speed (460) = 317.
# So gaps up to ~215 always stay reachable, but the late ones demand a run-up.
const RAMP_FLOORS: float = 1300.0  # floor where the last stage (forest) starts: every stage is harder than the one before, the forest is the hardest
const GAP_MIN_RAMP: Vector2 = Vector2(100.0, 150.0)
const GAP_MAX_RAMP: Vector2 = Vector2(170.0, 215.0)
const WIDTH_MIN_RAMP: Vector2 = Vector2(110.0, 80.0)
const WIDTH_MAX_RAMP: Vector2 = Vector2(280.0, 125.0)
# free space between the edges of two consecutive shelves: it forces a sideways jump (no climbing straight up), yet stays reachable
const EDGE_MIN_RAMP: Vector2 = Vector2(-60.0, 70.0)
const EDGE_MAX: float = 250.0
# never narrower than this after width_scale (the cat is ~78 units long)
const WIDTH_FLOOR: float = 80.0
const WALL_MARGIN: float = 0.0  # shelves may touch the walls
const MAX_SIDE_STREAK: int = 3
const SIDE_FLIP_CHANCE: float = 0.65
const TOWER_CENTER_X: float = 320.0
const BASE_Y: float = 624.0
# slabs reach past both screen edges (walls are 32 wide) so the cat never sees a corner to fall off
const FULL_WIDTH: float = 700.0
const UNBUILT: float = 1.0e12
const BANDS_PER_STAGE: int = 100
# the first shelves of every stage are wider (an easy start), easing back to normal size
const FOREST_WIDTH_FACTOR: float = 0.92  # the last stage (the forest) has narrower shelves than anything before
const WARMUP_FLOORS: int = 8
# giraffe stage: some shelves are necks growing out of a screen edge (the art shows a giraffe head on the free end)
const NECK_THEME: String = "giraffe"
const NECK_CHANCE: float = 0.45
const NECK_LEN_MIN_FRAC: float = 0.28  # of the walkable span
const NECK_LEN_MAX_FRAC: float = 0.5
const WARMUP_BONUS: float = 0.5  # +50 % width on the first shelf after the stage slab
# art-only theme bands: 100 floors per band; after the last one (forest) the cycle starts again from planks
const THEME_BANDS: Array[String] = ["planks", "giraffe", "barn", "plush", "cat_tree", "dollhouse", "street", "facade", "gutter", "winter", "mountain", "garden", "mushrooms", "forest"]

# walkable span between the walls; the game narrows it on phones (see ScreenFit)
var inner_left: float = 32.0
var inner_right: float = 608.0
# shelf width multiplier: phones zoom in, so shelves shrink by the same factor to keep the on-screen proportions
var width_scale: float = 1.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _floor_number: int = 0
var _top_y: float = UNBUILT
var _last_side: int = 0
var _side_streak: int = 0
var _prev_x: float = NAN  # NAN: the previous shelf was full width, nothing to keep clear of
var _prev_w: float = 0.0


func setup(rng_seed: int) -> void:
	_rng.seed = rng_seed
	reset()


func reset() -> void:
	_floor_number = 0
	_top_y = UNBUILT
	_last_side = 0
	_side_streak = 0
	_prev_x = NAN
	_prev_w = 0.0


func floor_count() -> int:
	return _floor_number


func generated_top_y() -> float:
	return _top_y


func next_floor() -> FloorSpec:
	_floor_number += 1
	# consume the same five draws on every floor so the stream stays seed-stable
	var gap: float = _rng.randf_range(_ramp(GAP_MIN_RAMP), gap_max())
	var width: float = maxf(_rng.randf_range(_ramp(WIDTH_MIN_RAMP), _ramp(WIDTH_MAX_RAMP)) * width_scale, WIDTH_FLOOR)
	var side_roll: float = _rng.randf()
	var offset: float = _rng.randf()
	var _type_roll: float = _rng.randf()
	if _floor_number == 1:
		_top_y = BASE_Y
		_last_side = 0
		_side_streak = 0
		_prev_x = NAN
		return _spec(1, TOWER_CENTER_X, BASE_Y, FULL_WIDTH)
	var gap_prev_y: float = _top_y
	_top_y = gap_prev_y - gap
	var is_band_start: bool = (_floor_number - 1) % BANDS_PER_STAGE == 0
	if is_band_start:
		_last_side = 0
		_side_streak = 0
		_prev_x = NAN
		return _spec(_floor_number, TOWER_CENTER_X, _top_y, FULL_WIDTH)
	if theme_for_floor(_floor_number) == THEME_BANDS[THEME_BANDS.size() - 1]:
		width = maxf(width * FOREST_WIDTH_FACTOR, WIDTH_FLOOR)
	var into_stage: int = (_floor_number - 1) % BANDS_PER_STAGE  # 1 = first shelf after the slab
	if into_stage <= WARMUP_FLOORS:
		width *= 1.0 + WARMUP_BONUS * (1.0 - float(into_stage - 1) / float(WARMUP_FLOORS))
	var side: int = _pick_side(side_roll)
	var lo: float = inner_left + WALL_MARGIN + width * 0.5
	var hi: float = inner_right - WALL_MARGIN - width * 0.5
	var x: float = lo + offset * (TOWER_CENTER_X - lo) if side < 0 else TOWER_CENTER_X + offset * (hi - TOWER_CENTER_X)
	x = _keep_reachable(x, width, lo, hi, side_roll, offset)
	var neck_side: int = 0
	if theme_for_floor(_floor_number) == NECK_THEME and _type_roll < NECK_CHANCE:
		var neck: Vector3 = _neck(side, width)  # x, length, side (side 0 = no neck fits)
		if neck.z != 0.0:
			x = neck.x
			width = neck.y
			neck_side = int(neck.z)
	_prev_x = x
	_prev_w = width
	var spec: FloorSpec = _spec(_floor_number, x, _top_y, width)
	spec.neck_side = neck_side
	return spec


# a shelf glued to the wall on `side`: long enough that its free end is within reach of the previous shelf
func _neck(side: int, width: float) -> Vector3:
	var span: float = inner_right - inner_left
	var length: float = clampf(width * 1.6, span * NECK_LEN_MIN_FRAC, span * NECK_LEN_MAX_FRAC)
	if not is_nan(_prev_x):
		var prev_edge: float = _prev_x + _prev_w * 0.5 if side < 0 else _prev_x - _prev_w * 0.5
		var wall: float = inner_left if side < 0 else inner_right
		var free_gap: float = absf(prev_edge - wall) - length
		if free_gap > EDGE_MAX * 0.8:
			length += free_gap - EDGE_MAX * 0.8
		if length > span * NECK_LEN_MAX_FRAC:
			return Vector3.ZERO
	var x: float = inner_left + length * 0.5 if side < 0 else inner_right - length * 0.5
	return Vector3(x, length, float(side))


func gap_max() -> float:
	return _ramp(GAP_MAX_RAMP)


func _ramp(range_: Vector2) -> float:
	return lerpf(range_.x, range_.y, clampf((_floor_number - 1) / RAMP_FLOORS, 0.0, 1.0))


# the shelf must not sit above the previous one (a straight jump would do), nor so far away that it cannot be reached:
# it is picked anywhere in the free stretch left or right of the previous shelf (side = preferred direction)
func _keep_reachable(x: float, width: float, lo: float, hi: float, side_roll: float, offset: float) -> float:
	if is_nan(_prev_x):
		return x
	var half: float = (width + _prev_w) * 0.5
	var need: float = half + _ramp(EDGE_MIN_RAMP)
	var reach: float = half + EDGE_MAX
	var left := Vector2(maxf(lo, _prev_x - reach), minf(hi, _prev_x - need))
	var right := Vector2(maxf(lo, _prev_x + need), minf(hi, _prev_x + reach))
	var len_left: float = maxf(left.y - left.x, 0.0)
	var len_right: float = maxf(right.y - right.x, 0.0)
	if len_left + len_right < 1.0:  # cramped against a wall: take the side with more room
		return clampf(_prev_x + (need if (hi - _prev_x) >= (_prev_x - lo) else -need), lo, hi)
	# the side is drawn in proportion to the room on it, so shelves wander over the whole width instead of ping-ponging
	var span: Vector2 = left if side_roll * (len_left + len_right) < len_left else right
	return lerpf(span.x, span.y, offset)


func _pick_side(side_roll: float) -> int:
	var side: int
	if _last_side == 0:
		side = -1 if side_roll < SIDE_FLIP_CHANCE else 1
	elif _side_streak >= MAX_SIDE_STREAK:
		side = -_last_side
	elif side_roll < SIDE_FLIP_CHANCE:
		side = -_last_side
	else:
		side = _last_side
	if side == _last_side:
		_side_streak += 1
	else:
		_last_side = side
		_side_streak = 1
	return side


func _spec(number: int, x: float, y: float, width: float, floor_type: String = "normal") -> FloorSpec:
	var spec := FloorSpec.new()
	spec.number = number
	spec.x = x
	spec.y = y
	spec.width = width
	spec.type = floor_type
	spec.theme = theme_for_floor(number)
	return spec


# Stage index (0-based), unbounded: it keeps counting up after the themes start over.
func band_for_floor(floor_number: int) -> int:
	# no // in Godot 4.3 GDScript: float divide + truncate (floors only differ for negatives, clamped anyway)
	return maxi(int((floor_number - 1) / float(BANDS_PER_STAGE)), 0)


# Theme of a stage: the THEME_BANDS list loops (stage 15 = planks again).
static func theme_for_band(band: int) -> String:
	return THEME_BANDS[posmod(maxi(band, 0), THEME_BANDS.size())]


func theme_for_floor(floor_number: int) -> String:
	return theme_for_band(band_for_floor(floor_number))
