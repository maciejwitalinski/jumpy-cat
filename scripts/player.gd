class_name Player
extends CharacterBody2D

const GRAVITY: float = 1500.0
# Icy Tower feel: slow build-up to a top run speed, speed feeds the jump height, the wall bounce just mirrors the speed.
const RUN_ACCEL: float = 380.0
const FRICTION: float = 1300.0
# Ground deceleration while holding the opposite direction (the slow RUN_ACCEL only builds speed up).
const GROUND_BRAKE: float = 1700.0
const MAX_VX: float = 460.0
const AIR_CONTROL: float = 1000.0
const JUMP_SPEED_BONUS: float = 0.6
const EDGE_WINDOW: float = 32.0
const RUN_SPEED: float = 30.0
const RUN_VX: float = 190.0
const BASE_JUMP_VY: float = 700.0
const COMBO_IDLE_TIMEOUT: float = 0.3
const COMBO_RUN_KEEPALIVE_VX: float = 60.0
# Anti "jump in place": a landing after less sideways travel than this (px, summed over the whole airtime,
# wall bounces included) breaks the combo instead of growing it.
const COMBO_MIN_AIR_DX: float = 60.0
# Cut-out rig (scripts/cat_rig.gd) for ground and air; the wall bounce still plays the drawn frames.
const USE_RIG: bool = true
# Delay between the jump press and the take-off (0 = instant; the jump must stay instant).
const JUMP_WINDUP: float = 0.0
const LAND_CROUCH_TIME: float = 0.12
# How far the paws dip into the platform top (px); raise if the cat looks like it hovers.
const FOOT_SINK: float = 9.0
# Respawn shield: falling below the kill line launches the cat back up at this multiple of BASE_JUMP_VY.
const SHIELD_BOUNCE: float = 1.3
const SHIELD_BLINK: float = 0.24
const SHIELD_BLINK_FAST: float = 0.1
const SHIELD_FAST_FROM: float = 2.0
# Cat animations (art/clean.py + art/unify_cat.py frames). h = on-screen height of the unified canvas
# in px (the sheets draw the cat at different sizes, so each animation gets its own scale), start = first
# frame index, loop = wrap around (else the last frame holds), anchor = "ground" (paws on the collision
# bottom) or "center" (airborne, body centred on the collision box).
const ANIMS: Dictionary = {
	"idle": {"frames": ["cat_idle_0", "cat_idle_1", "cat_idle_2", "cat_idle_3"], "fps": 3.0, "h": 78.0, "loop": true, "anchor": "ground"},
	"walk": {"frames": ["cat_walk_0", "cat_walk_1", "cat_walk_2", "cat_walk_3", "cat_walk_4", "cat_walk_5", "cat_walk_6", "cat_walk_7", "cat_walk_8"], "fps": 12.0, "h": 60.0, "loop": true, "anchor": "ground"},
	"run": {"frames": ["cat_run_1", "cat_run_2", "cat_run_6", "cat_run_3", "cat_run_7", "cat_run_10", "cat_run_14", "cat_run_9"], "fps": 12.0, "h": 58.0, "loop": true, "anchor": "ground"},
	"crouch": {"frames": ["cat_pose_1"], "fps": 1.0, "h": 78.0, "loop": false, "anchor": "ground"},
	"launch": {"frames": ["cat_pose_2"], "fps": 1.0, "h": 78.0, "loop": false, "anchor": "ground"},
	"fall": {"frames": ["cat_pose_3"], "fps": 1.0, "h": 78.0, "loop": false, "anchor": "ground"},
	"wall": {"frames": ["cat_wall_0", "cat_wall_1", "cat_wall_2", "cat_wall_3", "cat_wall_4", "cat_wall_5"], "fps": 16.0, "h": 78.0, "loop": false, "anchor": "center", "start": 1},
}

enum SlideState { NO_SLIDE, SLIDING }

signal combo_changed(combo: int)
signal combo_landed(combo: int)
signal floor_landed(number: int, floor_type: String)

var combo_system: ComboSystem = ComboSystem.new()
var last_landed_floor_number: int = 0
var dead: bool = false
var shield_time_left: float = 0.0

var _slide_state: SlideState = SlideState.NO_SLIDE
var _slide_edge_x: float = 0.0
var _slide_dir: int = 0
var _combo_idle_timer: float = 0.0
var _air_dx: float = 0.0
var _flow_active: bool = false
var _facing: int = 1
var _anim: String = ""
var _anim_time: float = 0.0
var _land_timer: float = 0.0
var _wall_active: bool = false
var _wall_dir: int = 1
var _frames: Dictionary = {}
var _dust: DustPool = null
var _flowers: FlowerTrail = null
var _sprite_scale_base: Vector2 = Vector2.ONE
var _sprite_base_position: Vector2 = Vector2.ZERO
var _sprite_canvas_h: float = 1.0
var _scale_tween: Tween = null
var _rig: CatRig = null
var _windup: float = 0.0

@onready var _visual: ColorRect = $Visual
@onready var _sprite: Sprite2D = $Sprite


func _ready() -> void:
	_flow_active = GameFlow.state == GameFlow.State.PLAY
	GameFlow.state_changed.connect(_on_flow_state_changed)
	_visual.pivot_offset = _visual.size * 0.5
	_rig = CatRig.new()
	_rig.position = Vector2(0, 14.0 + FOOT_SINK)
	_rig.cat_id = CatRoster.id_of()
	_flowers = FlowerTrail.new()
	_flowers.name = "FlowerTrail"
	_flowers.position = Vector2(0, 18)  # paws
	add_child(_flowers)  # added before the rig so the flowers are drawn behind the cat
	add_child(_rig)
	_dust = DustPool.new()
	_dust.name = "DustPool"
	_dust.position = Vector2(0, 12)
	add_child(_dust)
	for anim: String in ANIMS:
		var frames: Array[Texture2D] = []
		for id: String in ANIMS[anim].frames:
			var tex: Texture2D = ArtLoader.tex(id)
			if tex != null:
				frames.append(tex)
		_frames[anim] = frames
	_load_wall_frames()
	add_to_group("player")


## Re-skins the player with the cat picked in the menu (body mesh and wall-bounce frames).
func apply_cat() -> void:
	_rig.set_cat(CatRoster.id_of())
	_load_wall_frames()


func _load_wall_frames() -> void:
	var frames: Array[Texture2D] = []
	for id: String in CatRoster.wall_frame_ids():
		var tex: Texture2D = ArtLoader.tex(id)
		if tex != null:
			frames.append(tex)
	if frames.size() > 0:
		_frames["wall"] = frames
	_anim = ""  # the layout of the next wall bounce is computed from the new frames


func _physics_process(delta: float) -> void:
	if dead:
		velocity.y += GRAVITY * delta
		move_and_slide()
		_update_visual_state()
		return
	if not _flow_active:
		return
	_update_shield(delta)
	var was_on_floor: bool = is_on_floor()
	if _slide_state == SlideState.NO_SLIDE:
		var axis := Input.get_axis("move_left", "move_right")
		var accel: float = RUN_ACCEL if is_on_floor() else AIR_CONTROL
		if axis != 0.0:
			if is_on_floor() and velocity.x * axis < 0.0:
				accel = GROUND_BRAKE
			velocity.x = move_toward(velocity.x, axis * MAX_VX, accel * delta)
		elif is_on_floor():
			velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
	if not is_on_floor():
		velocity.y += GRAVITY * delta
	_try_jump()
	var impact_vy: float = velocity.y
	var impact_vx: float = velocity.x
	var x_before: float = global_position.x
	move_and_slide()
	if not was_on_floor:
		_air_dx += absf(global_position.x - x_before)
	_handle_landing(was_on_floor, impact_vy)
	_handle_wall_bounce(impact_vx)
	_update_combo_decay(delta)
	_update_slide()
	_update_visual_state()


func _on_flow_state_changed(new_state: int) -> void:
	_flow_active = new_state == GameFlow.State.PLAY


## Puts the cat back in play at `pos` (respawn after a lost life / revive): standing still, no combo.
func respawn_at(pos: Vector2) -> void:
	dead = false
	global_position = pos
	velocity = Vector2.ZERO
	combo_system.reset()
	combo_changed.emit(0)
	last_landed_floor_number = 0
	_combo_idle_timer = 0.0
	_air_dx = 0.0
	_windup = 0.0
	_wall_active = false
	_end_slide()


func start_shield(seconds: float = LivesSystem.SHIELD_SECONDS) -> void:
	shield_time_left = seconds


func shielded() -> bool:
	return shield_time_left > 0.0 or DebugMode.infinite_shield()


## Shield save: the cat fell below the kill line, launch it back up from there (sideways speed kept).
func shield_bounce(kill_line_y: float) -> void:
	global_position.y = minf(global_position.y, kill_line_y)
	velocity.y = -BASE_JUMP_VY * SHIELD_BOUNCE
	_windup = 0.0
	_end_slide()
	_juice_scale(Vector2(0.8, 1.25))
	_flowers.puff(3)
	if _dust != null:
		_dust.burst(Vector2(0, 14), 1.2)
	Audio.sfx("bounce")


func _update_shield(delta: float) -> void:
	if shield_time_left <= 0.0 and not DebugMode.infinite_shield():
		modulate.a = 1.0
		return
	shield_time_left = maxf(shield_time_left - delta, 0.0)
	if shield_time_left <= 0.0 and not DebugMode.infinite_shield():
		modulate.a = 1.0
		return
	var period: float = SHIELD_BLINK_FAST if shield_time_left < SHIELD_FAST_FROM and not DebugMode.infinite_shield() else SHIELD_BLINK
	var t: float = Time.get_ticks_msec() / 1000.0
	modulate.a = 0.45 if fmod(t, period * 2.0) < period else 1.0


func _try_jump() -> void:
	if _windup > 0.0:
		_windup -= get_physics_process_delta_time()
		if _windup <= 0.0:
			_windup = 0.0
			if is_on_floor():
				_launch()
		return
	if Input.is_action_just_pressed("jump") and is_on_floor():
		if JUMP_WINDUP <= 0.0:
			_launch()
		else:
			_windup = JUMP_WINDUP
			_juice_scale(Vector2(1.18, 0.8))


func _launch() -> void:
	velocity.y = -(BASE_JUMP_VY + JUMP_SPEED_BONUS * absf(velocity.x)) * combo_system.jump_multiplier()
	_juice_scale(Vector2(0.8, 1.25))
	_flowers.puff(combo_system.combo)
	Audio.sfx("jump_release")


func _handle_landing(was_on_floor: bool, impact_vy: float) -> void:
	if was_on_floor or not is_on_floor():
		return
	var moved_sideways: bool = _air_dx >= COMBO_MIN_AIR_DX
	_air_dx = 0.0
	var collision := get_last_slide_collision()
	if collision == null:
		return
	var landing_floor: Object = collision.get_collider()
	if not (landing_floor is Floor):
		return
	var landing_x: float = global_position.x
	var near_left: bool = landing_x - landing_floor.x_left() <= EDGE_WINDOW
	var near_right: bool = landing_floor.x_right() - landing_x <= EDGE_WINDOW
	var toward_left: bool = near_left and velocity.x < 0.0
	var toward_right: bool = near_right and velocity.x > 0.0
	var vx_toward_edge: bool = toward_left or toward_right
	var was_broken: bool = false
	if landing_floor.type == "breakable":
		was_broken = landing_floor.register_contact() == Floor.BreakableState.BROKEN
	var combo_gained: bool = false
	if moved_sideways:
		combo_gained = combo_system.on_landing(landing_floor.number, last_landed_floor_number)
	else:
		combo_system.reset()
	if vx_toward_edge and not was_broken:
		_combo_idle_timer = 0.0
	last_landed_floor_number = landing_floor.number
	landing_floor.note_landed()
	floor_landed.emit(last_landed_floor_number, landing_floor.type)
	combo_changed.emit(combo_system.combo)
	if combo_gained:
		combo_landed.emit(combo_system.combo)
	Audio.sfx("land")
	_land_timer = LAND_CROUCH_TIME
	_juice_scale(Vector2(1.3, 0.7))
	if impact_vy > 100.0 and _dust != null:
		_dust.burst(Vector2(0, 14), clampf(impact_vy / 900.0, 0.3, 1.5))
	if vx_toward_edge and not was_broken:
		_start_slide(landing_floor, -1.0 if near_left and toward_left else 1.0)


func _start_slide(landing_floor: Floor, dir: float) -> void:
	_slide_state = SlideState.SLIDING
	_slide_dir = int(dir)
	_slide_edge_x = landing_floor.x_left() if dir < 0.0 else landing_floor.x_right()


func _update_slide() -> void:
	if _slide_state != SlideState.SLIDING:
		return
	var past_edge: bool = (_slide_dir > 0 and global_position.x > _slide_edge_x) or (_slide_dir < 0 and global_position.x < _slide_edge_x)
	if past_edge:
		Audio.sfx("slide_complete")
		_end_slide()
	elif not is_on_floor():
		_end_slide()


func _end_slide() -> void:
	_slide_state = SlideState.NO_SLIDE
	_slide_dir = 0
	_slide_edge_x = 0.0


func _update_combo_decay(delta: float) -> void:
	if combo_system.combo <= 0:
		_combo_idle_timer = 0.0
		return
	if not is_on_floor():
		_combo_idle_timer = 0.0
		return
	if _slide_state == SlideState.SLIDING or absf(velocity.x) >= COMBO_RUN_KEEPALIVE_VX:
		_combo_idle_timer = 0.0
		return
	_combo_idle_timer += delta
	if _combo_idle_timer >= COMBO_IDLE_TIMEOUT:
		_combo_idle_timer = 0.0
		combo_system.reset()
		combo_changed.emit(0)


func _handle_wall_bounce(impact_vx: float) -> void:
	for i in get_slide_collision_count():
		var collision: KinematicCollision2D = get_slide_collision(i)
		var collider: Object = collision.get_collider()
		if collider == null or collider is Floor:
			continue
		var normal: Vector2 = collision.get_normal()
		if absf(normal.x) < 0.5 or impact_vx * normal.x >= 0.0:
			continue
		velocity.x = -impact_vx
		Audio.sfx("bounce")
		if not is_on_floor():
			_wall_active = true
			_anim_time = 0.0
			_wall_dir = 1 if normal.x < 0.0 else -1
		break


func _select_anim() -> String:
	if _wall_active:
		return "wall"
	if _windup > 0.0:
		return "crouch"
	if is_on_floor() or _slide_state == SlideState.SLIDING:
		var speed: float = absf(velocity.x)
		if _land_timer > 0.0 and speed <= RUN_SPEED:
			return "crouch"
		if speed > RUN_VX:
			return "run"
		return "walk" if speed > RUN_SPEED else "idle"
	return "launch" if velocity.y < 0.0 else "fall"


func _anim_frame(anim: String, frames: Array) -> Texture2D:
	var def: Dictionary = ANIMS[anim]
	var start: int = def.get("start", 0)
	var index: int = start + int(_anim_time * float(def.fps))
	if def.loop:
		index = start + (index - start) % maxi(frames.size() - start, 1)
	elif index >= frames.size():
		index = frames.size() - 1
		if anim == "wall":
			_wall_active = false
	return frames[mini(index, frames.size() - 1)] as Texture2D


func _update_visual_state() -> void:
	var delta: float = get_physics_process_delta_time()
	_land_timer = maxf(_land_timer - delta, 0.0)
	if velocity.x > 5.0:
		_facing = 1
	elif velocity.x < -5.0:
		_facing = -1
	var anim: String = _select_anim()
	if anim != _anim:
		_anim_time = 0.0
	_anim_time += delta * (clampf(absf(velocity.x) / 260.0, 0.8, 1.7) if anim == "run" else 1.0)
	var rigged: bool = USE_RIG and anim != "wall"
	_rig.visible = rigged
	if rigged:
		var part: float = CatRig.PART_SCALE * _rig.size_scale
		_rig.scale = Vector2(part * _facing * _rig.squash.x, part * _rig.squash.y)
		_rig.animate(anim, absf(velocity.x) if is_on_floor() else absf(velocity.x) * 0.5, delta)
		_sprite.visible = false
		_visual.visible = false
		_anim = anim
		return
	var frames: Array = _frames.get(anim, [])
	var texture: Texture2D = _anim_frame(anim, frames) if not frames.is_empty() else null
	if _wall_active or anim == "wall":
		_sprite.flip_h = _wall_dir < 0
	else:
		_sprite.flip_h = _facing < 0
	_sprite.texture = texture
	_sprite.visible = texture != null
	_visual.visible = texture == null
	if texture != null and anim != _anim:
		_apply_anim_layout(anim, texture)
	_anim = anim


# One scale per animation (its unified canvas), so frames never jitter; paws sit on the collision bottom.
func _apply_anim_layout(anim: String, texture: Texture2D) -> void:
	var def: Dictionary = ANIMS[anim]
	_sprite_canvas_h = maxf(texture.get_size().y, 1.0)
	var k: float = float(def.h) * _rig.size_scale / _sprite_canvas_h
	_sprite_scale_base = Vector2(k, k)
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	_sprite.scale = _sprite_scale_base
	if def.anchor == "center":
		_sprite_base_position = Vector2(0, 2.0)
	else:
		_sprite_base_position = Vector2(0, 14.0 + FOOT_SINK - float(def.h) * 0.5)
	_sprite.position = _sprite_base_position


func _sprite_base_height() -> float:
	return _sprite_canvas_h * _sprite_scale_base.y


func _juice_scale(squash: Vector2) -> void:
	_sprite.scale = _sprite_scale_base * squash
	_sprite.position = _sprite_base_position + Vector2(0, _sprite_base_height() * 0.5 * (1.0 - squash.y))
	_visual.scale = squash
	_rig.squash = squash
	_visual.position = Vector2(0, 14.0 * (1.0 - squash.y))
	if _scale_tween != null and _scale_tween.is_valid():
		_scale_tween.kill()
	_scale_tween = create_tween()
	_scale_tween.set_parallel(true)
	_scale_tween.set_trans(Tween.TRANS_BACK)
	_scale_tween.set_ease(Tween.EASE_OUT)
	_scale_tween.tween_property(_sprite, "scale", _sprite_scale_base, 0.22)
	_scale_tween.tween_property(_sprite, "position", _sprite_base_position, 0.22)
	_scale_tween.tween_property(_visual, "scale", Vector2.ONE, 0.22)
	_scale_tween.tween_property(_rig, "squash", Vector2.ONE, 0.22)
	_scale_tween.tween_property(_visual, "position", Vector2.ZERO, 0.22)
