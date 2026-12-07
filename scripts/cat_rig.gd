class_name CatRig
extends Node2D
## The cat as ONE skinned picture (art/cut_cat_mesh.py -> catmesh.png): a triangle mesh whose vertices follow a
## bone chain (linear blend skinning), so legs bend, the spine breathes and the tail waves with no seams.
## Driven procedurally: gait phase follows the ground speed, so the paws do not slide. Origin = paws on the
## ground, +x = facing direction (the whole node is flipped by scale.x). Coordinates below are texture pixels.

const PART_SCALE: float = 0.1
const ORIGIN: Vector2 = Vector2(390.0, 606.0)  # point of the texture that sits at the node origin (between the paws)
const PAD: float = 76.0  # transparent margin of the texture (art/cut_cats.py: 16 + MARGIN 60)
const GRID: float = 20.0  # mesh vertex spacing
const LAUNCH_TILT: float = 0.9  # rad of body pitch (applied half to each spine bone) at the moment of take-off
const TILT_RECOVER: float = 0.6  # seconds until the body is level again
const STRIDE_DIV: float = 18.0  # px/s of ground speed per rad/s of gait phase

# name, parent, joint (rotation pivot), segment a -> b (what the bone pulls), sigma (reach of its influence)
const BONES: Array = [
	["spine_rear", "", Vector2(230, 350), Vector2(170, 360), Vector2(330, 360), 100.0],
	["spine_front", "", Vector2(440, 350), Vector2(380, 360), Vector2(520, 350), 95.0],
	["head", "spine_front", Vector2(535, 270), Vector2(560, 240), Vector2(665, 150), 75.0],
	["tail_0", "spine_rear", Vector2(140, 290), Vector2(140, 290), Vector2(85, 225), 36.0],
	["tail_1", "tail_0", Vector2(85, 225), Vector2(85, 225), Vector2(75, 140), 34.0],
	["tail_2", "tail_1", Vector2(75, 140), Vector2(75, 140), Vector2(40, 90), 32.0],
	["hind_near_up", "", Vector2(200, 440), Vector2(200, 440), Vector2(200, 520), 34.0],
	["hind_near_low", "hind_near_up", Vector2(200, 520), Vector2(200, 520), Vector2(225, 590), 30.0],
	["hind_far_up", "", Vector2(300, 470), Vector2(300, 470), Vector2(310, 530), 28.0],
	["hind_far_low", "hind_far_up", Vector2(310, 530), Vector2(310, 530), Vector2(340, 580), 28.0],
	["front_near_up", "", Vector2(520, 450), Vector2(520, 450), Vector2(525, 530), 34.0],
	["front_near_low", "front_near_up", Vector2(525, 530), Vector2(525, 530), Vector2(550, 595), 30.0],
	["front_far_up", "", Vector2(590, 450), Vector2(590, 450), Vector2(600, 525), 28.0],
	["front_far_low", "front_far_up", Vector2(600, 525), Vector2(600, 525), Vector2(615, 585), 28.0],
]
const MAX_INFLUENCES: int = 3
const LEG_PREFIXES: Array = ["hind_near", "hind_far", "front_near", "front_far"]

# Cats drawn on their own (not edited from the ginger one) have other proportions: their own origin and bones
# (name -> [joint, a, b, sigma]; coordinates are texture pixels from the top-left of the cat's bounding box).
# Optional "size": on-screen size multiplier (1.0 = default), see `size_scale`.
const CAT_RIGS: Dictionary = {
	"marmalade": {  # the storybook (toon) ginger, art/raw/cat_marmalade_stand.png; coordinates = texture px minus PAD
		"origin": Vector2(359, 620),
		"bones": {
			"spine_rear": [Vector2(224, 324), Vector2(154, 344), Vector2(294, 324), 100.0],
			"spine_front": [Vector2(464, 324), Vector2(374, 334), Vector2(544, 314), 95.0],
			"head": [Vector2(564, 244), Vector2(584, 194), Vector2(714, 174), 85.0],
			"tail_0": [Vector2(134, 304), Vector2(134, 304), Vector2(84, 224), 50.0],
			"tail_1": [Vector2(84, 224), Vector2(84, 224), Vector2(64, 124), 48.0],
			"tail_2": [Vector2(64, 124), Vector2(64, 124), Vector2(34, 49), 46.0],
			"hind_near_up": [Vector2(154, 444), Vector2(154, 444), Vector2(139, 534), 38.0],
			"hind_near_low": [Vector2(139, 534), Vector2(139, 534), Vector2(164, 609), 32.0],
			"hind_far_up": [Vector2(244, 504), Vector2(244, 504), Vector2(259, 554), 30.0],
			"hind_far_low": [Vector2(259, 554), Vector2(259, 554), Vector2(299, 589), 30.0],
			"front_near_up": [Vector2(534, 464), Vector2(534, 464), Vector2(539, 544), 38.0],
			"front_near_low": [Vector2(539, 544), Vector2(539, 544), Vector2(554, 609), 32.0],
			"front_far_up": [Vector2(594, 474), Vector2(594, 474), Vector2(599, 544), 30.0],
			"front_far_low": [Vector2(599, 544), Vector2(599, 544), Vector2(614, 584), 30.0],
		},
	},
	"pebble": {
		"origin": Vector2(364, 596),
		"bones": {
			"spine_rear": [Vector2(229, 300), Vector2(159, 320), Vector2(299, 300), 100.0],
			"spine_front": [Vector2(469, 300), Vector2(379, 310), Vector2(549, 290), 95.0],
			"head": [Vector2(569, 220), Vector2(589, 170), Vector2(719, 150), 85.0],
			"tail_0": [Vector2(139, 280), Vector2(139, 280), Vector2(89, 200), 50.0],
			"tail_1": [Vector2(89, 200), Vector2(89, 200), Vector2(69, 100), 48.0],
			"tail_2": [Vector2(69, 100), Vector2(69, 100), Vector2(39, 25), 46.0],
			"hind_near_up": [Vector2(159, 420), Vector2(159, 420), Vector2(144, 510), 38.0],
			"hind_near_low": [Vector2(144, 510), Vector2(144, 510), Vector2(169, 585), 32.0],
			"hind_far_up": [Vector2(249, 480), Vector2(249, 480), Vector2(264, 530), 30.0],
			"hind_far_low": [Vector2(264, 530), Vector2(264, 530), Vector2(304, 565), 30.0],
			"front_near_up": [Vector2(539, 440), Vector2(539, 440), Vector2(544, 520), 38.0],
			"front_near_low": [Vector2(544, 520), Vector2(544, 520), Vector2(559, 585), 32.0],
			"front_far_up": [Vector2(599, 450), Vector2(599, 450), Vector2(604, 520), 30.0],
			"front_far_low": [Vector2(604, 520), Vector2(604, 520), Vector2(619, 560), 30.0],
		},
	},
	"fjord": {
		"origin": Vector2(435, 641),
		"bones": {
			"spine_rear": [Vector2(285, 379), Vector2(215, 379), Vector2(355, 369), 100.0],
			"spine_front": [Vector2(515, 369), Vector2(435, 379), Vector2(605, 359), 100.0],
			"head": [Vector2(655, 259), Vector2(685, 219), Vector2(815, 189), 90.0],
			"tail_0": [Vector2(185, 309), Vector2(185, 309), Vector2(105, 239), 60.0],
			"tail_1": [Vector2(105, 239), Vector2(105, 239), Vector2(75, 129), 60.0],
			"tail_2": [Vector2(75, 129), Vector2(75, 129), Vector2(55, 29), 65.0],
			"hind_near_up": [Vector2(205, 489), Vector2(205, 489), Vector2(210, 569), 42.0],
			"hind_near_low": [Vector2(210, 569), Vector2(210, 569), Vector2(245, 634), 36.0],
			"hind_far_up": [Vector2(325, 519), Vector2(325, 519), Vector2(340, 579), 34.0],
			"hind_far_low": [Vector2(340, 579), Vector2(340, 579), Vector2(375, 619), 32.0],
			"front_near_up": [Vector2(605, 499), Vector2(605, 499), Vector2(625, 579), 42.0],
			"front_near_low": [Vector2(625, 579), Vector2(625, 579), Vector2(645, 639), 36.0],
			"front_far_up": [Vector2(685, 509), Vector2(685, 509), Vector2(710, 579), 34.0],
			"front_far_low": [Vector2(710, 579), Vector2(710, 579), Vector2(735, 619), 32.0],
		},
	},
	"maple": {  # JSON: grey-and-white Norwegian Forest cat on chroma green (art/raw/cat_maple_stand.png, legs apart)
		"origin": Vector2(414, 558),
		"size": 1.15,  # a big cat: drawn bigger in game (rig and wall frames)
		"bones": {
			"spine_rear": [Vector2(304, 334), Vector2(224, 344), Vector2(374, 334), 100.0],
			"spine_front": [Vector2(484, 324), Vector2(404, 329), Vector2(584, 314), 100.0],
			"head": [Vector2(614, 224), Vector2(644, 174), Vector2(764, 154), 90.0],
			"tail_0": [Vector2(224, 264), Vector2(224, 264), Vector2(154, 164), 70.0],
			"tail_1": [Vector2(154, 164), Vector2(154, 164), Vector2(114, 84), 70.0],
			"tail_2": [Vector2(114, 84), Vector2(114, 84), Vector2(44, 19), 70.0],
			"hind_near_up": [Vector2(219, 414), Vector2(219, 414), Vector2(214, 484), 38.0],
			"hind_near_low": [Vector2(214, 484), Vector2(214, 484), Vector2(214, 539), 32.0],
			"hind_far_up": [Vector2(294, 444), Vector2(294, 444), Vector2(299, 494), 30.0],
			"hind_far_low": [Vector2(299, 494), Vector2(299, 494), Vector2(319, 529), 30.0],
			"front_near_up": [Vector2(604, 424), Vector2(604, 424), Vector2(604, 489), 38.0],
			"front_near_low": [Vector2(604, 489), Vector2(604, 489), Vector2(614, 539), 32.0],
			"front_far_up": [Vector2(659, 434), Vector2(659, 434), Vector2(669, 489), 30.0],
			"front_far_low": [Vector2(669, 489), Vector2(669, 489), Vector2(679, 524), 30.0],
		},
	},

}

var cat_id: String = "marmalade"
## On-screen size multiplier of the current cat (CAT_RIGS "size"); Player multiplies PART_SCALE and the wall frames by it.
var size_scale: float = 1.0
var _bones: Array = BONES
var _origin: Vector2 = ORIGIN
var _poly: Polygon2D
var _rest: PackedVector2Array = PackedVector2Array()  # rest-pose vertices, relative to ORIGIN
var _bone_ids: Array = []  # per vertex: PackedInt32Array
var _bone_weights: Array = []  # per vertex: PackedFloat32Array
var _index: Dictionary = {}  # bone name -> index in BONES
var _angles: PackedFloat32Array = PackedFloat32Array()
var _offsets: PackedVector2Array = PackedVector2Array()
var _phase: float = 0.0
var _time: float = 0.0
var _tail_phase: float = 0.0  # integrated, so a changing wag speed never makes the phase jump
var _pose: float = 0.0  # smoothed 0 idle .. 1 run
var _air: float = 0.0  # smoothed 0 ground .. 1 airborne
var squash: Vector2 = Vector2.ONE  # take-off stretch / landing squash, tweened by Player (feet stay on the ground)
var _state: String = ""
var _state_time: float = 0.0  # seconds since the current state began (sequences the take-off)


func _ready() -> void:
	scale = Vector2.ONE * PART_SCALE
	_poly = Polygon2D.new()
	add_child(_poly)
	_load_cat()


## Switches to another cat's picture (and its bone overrides) and rebuilds the mesh.
func set_cat(new_id: String) -> void:
	cat_id = new_id
	if _poly != null:
		_load_cat()


func _load_cat() -> void:
	_bones = BONES.duplicate(true)
	var rig: Dictionary = CAT_RIGS.get(cat_id, {})
	_origin = rig.get("origin", ORIGIN)
	size_scale = rig.get("size", 1.0)
	var overrides: Dictionary = rig.get("bones", {})
	for i in _bones.size():
		var bone: Array = _bones[i]
		if overrides.has(bone[0]):
			var o: Array = overrides[bone[0]]
			_bones[i] = [bone[0], bone[1], o[0], o[1], o[2], o[3]]
	_index.clear()
	for i in _bones.size():
		_index[_bones[i][0]] = i
	_angles.resize(_bones.size())
	_angles.fill(0.0)
	_offsets.resize(_bones.size())
	_offsets.fill(Vector2.ZERO)
	_bone_ids.clear()
	_bone_weights.clear()
	var texture: Texture2D = ArtLoader.tex("catmesh_" + cat_id)
	if texture == null:
		_poly.texture = null
		return
	_poly.texture = texture
	_build_mesh(texture.get_image())
	_skin()


func _build_mesh(image: Image) -> void:
	var size: Vector2 = Vector2(image.get_size()) - Vector2(PAD, PAD) * 2.0  # the picture without its margin
	var points := PackedVector2Array()
	var y: float = -PAD
	while y < size.y + PAD:
		var x: float = -PAD
		while x < size.x + PAD:
			if _covered(image, Vector2(x, y), GRID):
				points.append(Vector2(x, y))
			x += GRID
		y += GRID
	for point in points:
		_compute_weights(point)
	var triangles: PackedInt32Array = Geometry2D.triangulate_delaunay(points)
	var kept := PackedInt32Array()
	for t in range(0, triangles.size(), 3):
		var a: Vector2 = points[triangles[t]]
		var b: Vector2 = points[triangles[t + 1]]
		var c: Vector2 = points[triangles[t + 2]]
		# a triangle spanning two legs is only kept where it is solid fur all over, never across the gap between them
		if _joins_two_legs(triangles[t], triangles[t + 1], triangles[t + 2]) and not (_covered(image, (a + b) / 2.0, 0.0) and _covered(image, (b + c) / 2.0, 0.0) and _covered(image, (a + c) / 2.0, 0.0) and _covered(image, (a + b + c) / 3.0, 0.0)):
			continue
		if _covered(image, (a + b + c) / 3.0, 8.0) and a.distance_to(b) < GRID * 2.2 and b.distance_to(c) < GRID * 2.2 and a.distance_to(c) < GRID * 2.2:
			kept.append_array([triangles[t], triangles[t + 1], triangles[t + 2]])
	var polygons: Array = []
	for t in range(0, kept.size(), 3):
		polygons.append(PackedInt32Array([kept[t], kept[t + 1], kept[t + 2]]))
	_poly.polygons = []
	_poly.polygon = points
	var uv := PackedVector2Array()
	for p in points:
		uv.append(p + Vector2(PAD, PAD))
	_poly.uv = uv
	_poly.polygons = polygons
	_rest.resize(points.size())
	for i in points.size():
		_rest[i] = points[i] - _origin


func _leg_of(vertex: int) -> int:
	var bone_name: String = _bones[(_bone_ids[vertex] as PackedInt32Array)[0]][0]
	for i in LEG_PREFIXES.size():
		if bone_name.begins_with(LEG_PREFIXES[i]):
			return i
	return -1


func _joins_two_legs(a: int, b: int, c: int) -> bool:
	var legs: Array = [_leg_of(a), _leg_of(b), _leg_of(c)]
	var found: int = -1
	for leg: int in legs:
		if leg < 0:
			continue
		if found >= 0 and leg != found:
			return true
		found = leg
	return false


func _covered(image: Image, p: Vector2, reach: float) -> bool:
	for offset: Vector2 in [Vector2.ZERO, Vector2(reach, 0), Vector2(-reach, 0), Vector2(0, reach), Vector2(0, -reach)]:
		var q: Vector2 = p + offset + Vector2(PAD, PAD)
		if q.x >= 0 and q.y >= 0 and q.x < image.get_width() and q.y < image.get_height() and image.get_pixelv(Vector2i(q)).a > 0.2:
			return true
	return false


func _compute_weights(p: Vector2) -> void:
	var scored: Array = []
	for i in _bones.size():
		var bone: Array = _bones[i]
		var d: float = _segment_distance(p, bone[3], bone[4])
		scored.append([i, exp(-pow(d / float(bone[5]), 2.0))])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var ids := PackedInt32Array()
	var weights := PackedFloat32Array()
	var total: float = 0.0
	for k in MAX_INFLUENCES:
		ids.append(scored[k][0])
		weights.append(scored[k][1])
		total += scored[k][1]
	for k in MAX_INFLUENCES:
		weights[k] = weights[k] / maxf(total, 0.0001)
	_bone_ids.append(ids)
	_bone_weights.append(weights)


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var t: float = clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _bone_transforms() -> Array[Transform2D]:
	var globals: Array[Transform2D] = []
	for i in _bones.size():
		var joint: Vector2 = _bones[i][2] - _origin
		var rot := Transform2D(_angles[i], Vector2.ZERO)
		var local := Transform2D(_angles[i], joint - rot.basis_xform(joint) + _offsets[i])
		var parent: String = _bones[i][1]
		globals.append(local if parent == "" else globals[_index[parent]] * local)
	return globals


func _skin() -> void:
	var transforms: Array[Transform2D] = _bone_transforms()
	var out := PackedVector2Array()
	out.resize(_rest.size())
	for v in _rest.size():
		var ids: PackedInt32Array = _bone_ids[v]
		var weights: PackedFloat32Array = _bone_weights[v]
		var sum := Vector2.ZERO
		for k in MAX_INFLUENCES:
			sum += (transforms[ids[k]] * _rest[v]) * weights[k]
		out[v] = sum + _origin  # polygon coordinates are texture pixels (the node origin sits at ORIGIN)
	_poly.polygon = out
	_poly.position = -_origin


func _pose_bone(bone: String, angle: float, offset: Vector2 = Vector2.ZERO) -> void:
	var i: int = _index[bone]
	_angles[i] = angle
	_offsets[i] = offset


## state: idle / walk / run / launch / fall / crouch. speed = |vx| in px/s.
func animate(state: String, speed: float, delta: float) -> void:
	if _poly == null or _poly.texture == null:
		return
	_time += delta
	if state != _state:
		_state = state
		_state_time = 0.0
	_state_time += delta
	var on_ground: bool = state in ["idle", "walk", "run", "crouch"]
	_air = move_toward(_air, 0.0 if on_ground else 1.0, delta * 9.0)
	_pose = move_toward(_pose, clampf(speed / 360.0, 0.0, 1.0), delta * 5.0)
	_phase += speed * delta / STRIDE_DIV
	var gait: float = (1.0 - _air) * clampf(speed / 40.0, 0.0, 1.0)
	var swing: float = lerpf(0.3, 0.5, _pose) * gait
	var bend: float = lerpf(0.4, 0.65, _pose) * gait
	# diagonal pairs: near front + far hind, far front + near hind
	var legs: Array = [["front_near", 0.0, true], ["front_far", PI, true], ["hind_near", PI, false], ["hind_far", 0.0, false]]
	for leg: Array in legs:
		var ph: float = _phase + float(leg[1])
		var front: bool = leg[2]
		var up: float = swing * sin(ph)
		var low: float = bend * maxf(-cos(ph), 0.0)
		if state == "crouch":
			# gathering for the jump (or absorbing a landing): all four legs fold under the body
			var fold: float = smoothstep(0.0, 0.07, _state_time)
			up = lerpf(up, -0.45 if front else 0.55, fold)
			low = lerpf(low, 0.85 if front else 1.0, fold)
		elif state == "launch":
			# take-off sequence: the forelegs swing up and forward first, the hind legs then push off and trail behind
			var t: float = _state_time
			if front:
				var reach: float = smoothstep(0.0, 0.18, t)
				var tuck: float = smoothstep(0.5, 0.95, t)
				up = lerpf(up, lerpf(-1.25, -0.7, tuck), reach)
				low = lerpf(low, 0.7, reach)
			else:
				var push: float = smoothstep(0.12, 0.34, t)  # the hind paws leave the ground last
				var settle: float = smoothstep(0.45, 0.9, t)
				up = lerpf(up, lerpf(0.95, 0.45, settle), push)
				low = lerpf(low, lerpf(0.1, 0.7, settle), push)
		elif state == "fall":
			up = lerpf(up, -0.2 if front else 0.2, _air)
			low = lerpf(low, 0.15, _air)
		_pose_bone(leg[0] + "_up", up)
		_pose_bone(leg[0] + "_low", low)
	var drop: float = 0.0
	if state == "crouch":
		drop = 60.0 * smoothstep(0.0, 0.07, _state_time)
	elif state == "idle":
		drop = sin(_time * 2.2) * 3.0
	drop += absf(sin(_phase)) * -10.0 * _pose * (1.0 - _air)
	# nose-up tilt: strongest right at take-off, then straightens out linearly
	var launch_tilt: float = -LAUNCH_TILT * (1.0 - clampf(_state_time / TILT_RECOVER, 0.0, 1.0))
	var pitch: float = launch_tilt if state == "launch" else lerpf(0.0, 0.12, _air)
	_pose_bone("spine_rear", pitch * 0.5, Vector2(0, drop))
	_pose_bone("spine_front", pitch * 0.5, Vector2(0, drop))
	_pose_bone("head", (launch_tilt * 0.2 if state == "launch" else lerpf(0.0, 0.12, _air)) + sin(_phase * 2.0 + 1.0) * 0.05 * _pose + sin(_time * 1.3) * 0.02)
	var wag: float = lerpf(0.12, 0.16, _pose)
	var speed_t: float = lerpf(1.3, 2.2, _pose)
	_tail_phase += speed_t * delta
	var lean: float = 0.0 + 0.35 * _pose - 0.3 * _air * (1.0 if state == "fall" else -1.0)
	_pose_bone("tail_0", lean + sin(_tail_phase) * wag)
	_pose_bone("tail_1", lean * 0.5 + sin(_tail_phase - 0.9) * wag)
	_pose_bone("tail_2", lean * 0.3 + sin(_tail_phase - 1.8) * wag * 1.2)
	_skin()
