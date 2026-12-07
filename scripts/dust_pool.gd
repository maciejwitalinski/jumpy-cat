class_name DustPool
extends Node2D

const DEFAULT_COUNT: int = 4
const BASE_AMOUNT: int = 24
const MIN_AMOUNT: int = 8
const MAX_AMOUNT: int = 96
const DEFAULT_LIFETIME: float = 0.35
const RECLAIM_GRACE_MS: int = 700  # safety net if `finished` never arrives (culling, pause, no GPU)
const VISIBILITY_RECT: Rect2 = Rect2(-80.0, -80.0, 160.0, 160.0)
const COLOR_WHITE: Color = Color(1, 1, 1, 1)

@export var emitter_count: int = DEFAULT_COUNT
@export var dust_color: Color = Color(0.96, 0.88, 0.74, 1)

var _emitters: Array[GPUParticles2D] = []
var _busy: Array[bool] = []
var _fired_at: Array[int] = []
var _cursor: int = 0
var _built: bool = false


func _ready() -> void:
	if not _built:
		setup(emitter_count, BASE_AMOUNT, DEFAULT_LIFETIME)


func _exit_tree() -> void:
	stop_all()  # a burst must not outlive the scene that owns this pool


func setup(count: int = DEFAULT_COUNT, amount: int = BASE_AMOUNT, lifetime: float = DEFAULT_LIFETIME, local_coords: bool = true) -> void:
	_clear_pool()
	for i in maxi(count, 1):
		var emitter := GPUParticles2D.new()
		emitter.name = "Burst%d" % i
		emitter.amount = clampi(amount, MIN_AMOUNT, MAX_AMOUNT)
		emitter.lifetime = lifetime
		emitter.one_shot = true
		emitter.explosiveness = 1.0
		emitter.randomness = 0.25
		emitter.local_coords = local_coords
		emitter.visibility_rect = VISIBILITY_RECT
		emitter.texture = _make_sprite()
		emitter.process_material = _make_material(lifetime, i)
		emitter.emitting = false
		add_child(emitter)
		emitter.finished.connect(_on_emitter_finished.bind(emitter))
		_emitters.append(emitter)
		_busy.append(false)
		_fired_at.append(0)
	_cursor = 0
	_built = true


func burst(origin_offset: Vector2 = Vector2.ZERO, strength: float = 1.0) -> void:
	var idx: int = _pick_slot()
	if idx < 0:
		return
	var emitter: GPUParticles2D = _emitters[idx]
	emitter.visible = true
	emitter.position = origin_offset
	emitter.amount = clampi(int(BASE_AMOUNT * clampf(strength, 0.4, 3.0)), MIN_AMOUNT, MAX_AMOUNT)
	emitter.speed_scale = clampf(strength, 0.7, 1.6)
	_busy[idx] = true
	_fired_at[idx] = Time.get_ticks_msec()
	_cursor = (idx + 1) % _emitters.size()
	emitter.emitting = true
	emitter.restart()  # restart() is the reliable one_shot re-trigger; emitting-only can lag one GPU frame


func stop_all() -> void:
	for i in _emitters.size():
		_emitters[i].emitting = false
		_busy[i] = false


func emitter_total() -> int:
	return _emitters.size()


func active_burst_count() -> int:
	var total: int = 0
	for i in _busy.size():
		if _busy[i]:
			total += 1
	return total


func _pick_slot() -> int:
	var count: int = _emitters.size()
	if count == 0:
		return -1
	var now: int = Time.get_ticks_msec()
	for i in count:
		var idx: int = (_cursor + i) % count
		if not _busy[idx] or now - _fired_at[idx] >= RECLAIM_GRACE_MS:
			return idx
	var oldest: int = 0  # every emitter is mid-burst: recycle the longest-running one
	for i in count:
		if _fired_at[i] < _fired_at[oldest]:
			oldest = i
	return oldest


func _on_emitter_finished(emitter: GPUParticles2D) -> void:
	var idx: int = _emitters.find(emitter)
	if idx < 0:
		return
	_busy[idx] = false
	emitter.emitting = false


func _clear_pool() -> void:
	for i in _emitters.size():
		_emitters[i].queue_free()
	_emitters.clear()
	_busy.clear()
	_fired_at.clear()
	_cursor = 0


func _make_material(lifetime: float, index: int) -> ParticleProcessMaterial:
	var speed: float = 340.0 * maxf(lifetime, 0.05)  # keeps the burst radius stable when lifetime is tuned
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0.0, -1.0, 0.0)
	mat.spread = 72.0
	mat.gravity = Vector3(0.0, 240.0, 0.0)
	mat.initial_velocity_min = speed * 0.35 + index * 4.0
	mat.initial_velocity_max = speed * 1.0 + index * 6.0
	mat.damping_min = 24.0
	mat.damping_max = 70.0
	mat.angle_min = -45.0
	mat.angle_max = 45.0
	mat.scale_min = 0.5
	mat.scale_max = 1.3
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 9.0
	mat.color = dust_color
	mat.color_ramp = _make_alpha_ramp()
	return mat


func _make_alpha_ramp() -> GradientTexture1D:
	var ramp := GradientTexture1D.new()
	ramp.width = 32
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	ramp.gradient = grad
	return ramp


func _make_sprite() -> GradientTexture2D:
	var tex := GradientTexture2D.new()
	tex.width = 24
	tex.height = 24
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(dust_color.r, dust_color.g, dust_color.b, 0.55), Color(dust_color.r, dust_color.g, dust_color.b, 0.0)])
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex
