class_name FlowerTrail
extends GPUParticles2D
## A short puff of little flowers (pink, yellow, white daisies, violets) from the paws at take-off on a high combo
## (one-shot, not a constant trail). More combo = more flowers. World-space particles, so they hang in the air as the cat shoots up.

const MIN_COMBO: int = 10
const MAX_COMBO: int = 60  # combo at which the puff is at full strength
const MIN_AMOUNT: int = 9
const MAX_AMOUNT: int = 20
const LIFETIME: float = 1.0
const FLOWER_PX: int = 26
# petal colour, centre colour: one atlas cell each, picked at random per particle
const VARIANTS: Array = [
	[Color(1.0, 0.5, 0.68), Color(1.0, 0.85, 0.3)],  # pink
	[Color(1.0, 0.86, 0.28), Color(0.95, 0.55, 0.15)],  # yellow
	[Color(1.0, 0.98, 0.94), Color(1.0, 0.8, 0.2)],  # white daisy (like the UI frames)
	[Color(0.72, 0.52, 0.92), Color(1.0, 0.9, 0.35)],  # violet
]


func _ready() -> void:
	one_shot = true
	explosiveness = 0.6  # most flowers leave at once, a few trail a moment behind
	randomness = 0.3
	amount = MIN_AMOUNT
	lifetime = LIFETIME
	local_coords = false
	emitting = false
	visibility_rect = Rect2(-200.0, -400.0, 400.0, 600.0)
	texture = _make_flower_atlas()
	var canvas_mat := CanvasItemMaterial.new()
	canvas_mat.particles_animation = true
	canvas_mat.particles_anim_h_frames = VARIANTS.size()
	canvas_mat.particles_anim_v_frames = 1
	canvas_mat.particles_anim_loop = false
	material = canvas_mat
	process_material = _make_material()


## Fires one puff if the combo is high enough. Call at take-off.
func puff(combo: int) -> void:
	if combo < MIN_COMBO:
		return
	var t: float = strength(combo)
	amount = roundi(lerpf(MIN_AMOUNT, MAX_AMOUNT, t))
	scale = Vector2.ONE * lerpf(0.8, 1.2, t)
	restart()
	emitting = true


## 0..1 puff strength for a combo (pure, testable).
static func strength(combo: int) -> float:
	return clampf(float(combo - MIN_COMBO) / float(MAX_COMBO - MIN_COMBO), 0.0, 1.0)


func _make_material() -> ParticleProcessMaterial:
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0.0, 1.0, 0.0)  # the cat shoots up, flowers stay behind and below it
	mat.spread = 55.0
	mat.gravity = Vector3(0.0, -50.0, 0.0)  # then float up lazily
	mat.initial_velocity_min = 15.0
	mat.initial_velocity_max = 60.0
	mat.damping_min = 20.0
	mat.damping_max = 40.0
	mat.angle_min = -180.0
	mat.angle_max = 180.0
	mat.angular_velocity_min = -120.0
	mat.angular_velocity_max = 120.0
	mat.anim_speed_min = 0.0
	mat.anim_speed_max = 0.0
	mat.anim_offset_min = 0.0
	mat.anim_offset_max = 0.999  # random flower variant per particle
	mat.scale_min = 0.6
	mat.scale_max = 1.0
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(14.0, 3.0, 0.0)  # paws are a bit apart
	var ramp := GradientTexture1D.new()
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	ramp.gradient = grad
	mat.color_ramp = ramp
	var grow := Curve.new()  # pops in, then shrinks away
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(0.2, 1.0))
	grow.add_point(Vector2(1.0, 0.3))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	mat.scale_curve = grow_tex
	return mat


## Atlas of VARIANTS.size() flowers (5 round petals + centre), drawn into an image: no art file needed.
func _make_flower_atlas() -> ImageTexture:
	var size: int = FLOWER_PX
	var img := Image.create(size * VARIANTS.size(), size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(size * 0.5, size * 0.5)
	var petal_r: float = size * 0.21
	var petal_d: float = size * 0.27
	var centre_r: float = size * 0.15
	for v in VARIANTS.size():
		var petal_col: Color = VARIANTS[v][0]
		var centre_col: Color = VARIANTS[v][1]
		for y in size:
			for x in size:
				var p := Vector2(x + 0.5, y + 0.5) - c
				var col := Color(0, 0, 0, 0)
				var best: float = 99.0
				for k in 5:
					var a: float = -PI * 0.5 + k * TAU / 5.0
					best = minf(best, p.distance_to(Vector2(cos(a), sin(a)) * petal_d) / petal_r)
				if best < 1.0:
					var edge: float = clampf((best - 0.7) / 0.3, 0.0, 1.0)  # soft darker rim
					col = petal_col.lerp(petal_col.darkened(0.18), edge)
				if p.length() < centre_r:
					col = centre_col
				if col.a > 0.0:
					img.set_pixel(v * size + x, y, col)
	return ImageTexture.create_from_image(img)
