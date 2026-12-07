extends Node2D

const DEATH_SLOWMO_SCALE: float = 0.25
const DEATH_SLOWMO_MS: int = 400
const SPEED_LINES_COUNT: int = 6
const SPEED_LINES_TRIGGER_VY: float = 900.0
const BG_PARALLAX: float = 0.2
const BG_MAX_OFFSET: float = 100.0

var _player: Player
var _camera: CameraRig
var _floor_manager: FloorManager
var _score: ScoreSystem = ScoreSystem.new()
var _highscores: HighScores = HighScores.new()
var _dying: bool = false
var _slowmo_started_ms: int = 0
var _speed_line_nodes: Array[Polygon2D] = []
var _speed_line_active: Array[bool] = []
var _speed_line_speeds: Array[float] = []
var _combo_pop_tween: Tween = null
var _band: int = 0
var _restarting: bool = false
var _revive_busy: bool = false
var _revive_layer: CanvasLayer
var _revive_overlay: ColorRect
var _revive_info: Label
var _revive_msg: Label
var _revive_watch: Button
var _revive_decline: Button

@onready var _hud: HUD = $HUD
@onready var _menu: Menu = $Menu
@onready var _pause_overlay: ColorRect = $PauseLayer/Overlay
@onready var _game_over_overlay: ColorRect = $GameOverLayer/Overlay
@onready var _result_label: Label = $GameOverLayer/Overlay/ResultLabel
@onready var _wall_left: Node2D = $WallLeft
@onready var _wall_right: Node2D = $WallRight
@onready var _bg: Sprite2D = $BgLayer/Sky
@onready var _speed_lines: Node2D = $SpeedLines
@onready var _combo_pop: Label = $ComboPop


func _ready() -> void:
	_player = get_node("Player")
	_camera = get_node("Camera2D")
	_floor_manager = get_node("FloorManager")
	# walls draw over the shelves (hiding the ends of the full-width slabs); the cat stays in front of both
	_wall_left.z_index = 1
	_wall_right.z_index = 1
	_player.z_index = 2
	_hud.setup(_player, _score)
	_hud.stage_jump_requested.connect(_debug_jump_stage)
	_hud.unlock_requested.connect(_on_unlock_requested)
	_hud.debug_kill_requested.connect(_debug_kill)
	_player.combo_landed.connect(_on_combo_landed)
	_floor_manager.floor_reached.connect(_on_floor_reached)
	GameFlow.state_changed.connect(_on_flow_state_changed)
	_on_flow_state_changed(GameFlow.state)
	_floor_manager.generate_and_recycle(_camera.global_position.y, _camera.kill_line(), true)
	_setup_background()
	_setup_walls()
	_follow_walls()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_skin_overlays()
	_build_revive_dialog()
	ScreenFit.fit_overlay(_pause_overlay, _pause_overlay)
	ScreenFit.fit_overlay(_game_over_overlay, _game_over_overlay)
	_scale_overlay_layers()
	if TouchControls.is_mobile():
		$PauseLayer/Overlay/ResumeHintLabel.visible = false  # RESUME / MENU buttons only
	_apply_stage_palette(_band)
	_setup_speed_lines()
	if GameFlow.state == GameFlow.State.PLAY:
		Lives.start_run()  # restart from game over reloads the scene straight into PLAY


func _physics_process(delta: float) -> void:
	if _dying:
		_follow_walls()
		if Time.get_ticks_msec() - _slowmo_started_ms >= DEATH_SLOWMO_MS:
			_dying = false
			_after_death()
		return
	if GameFlow.state != GameFlow.State.PLAY:
		return
	_camera.follow_player(_player)
	_follow_walls()
	_floor_manager.generate_and_recycle(_camera.global_position.y, _camera.kill_line())
	_update_background()
	_update_speed_lines(delta)
	if _player.global_position.y > _camera.kill_line():
		if _player.shielded():
			_player.shield_bounce(_camera.kill_line())
		else:
			_begin_death()


func _notification(what: int) -> void:
	# tab hidden / app sent to background: pause (web and mobile players leave mid-run)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if is_inside_tree() and GameFlow.state == GameFlow.State.PLAY and not _dying:
			GameFlow.transition(GameFlow.Event.PAUSE)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_inside_tree():
		_on_back()  # Android back button / gesture (quit_on_go_back is off; the menu quits the app)


func _on_back() -> void:
	match GameFlow.state:
		GameFlow.State.PLAY:
			if not _dying:
				Audio.sfx("ui_pause")
				GameFlow.transition(GameFlow.Event.PAUSE)
		GameFlow.State.PAUSED:
			_resume()
		GameFlow.State.GAME_OVER:
			_quit_to_menu()


func _resume() -> void:
	if GameFlow.state == GameFlow.State.PAUSED:
		GameFlow.transition(GameFlow.Event.RESUME)


func _unhandled_input(event: InputEvent) -> void:
	if GameFlow.state == GameFlow.State.PLAY:
		if not _dying and (event.is_action_pressed("pause") or event.is_action_pressed("pause_toggle")):
			Audio.sfx("ui_pause")
			GameFlow.transition(GameFlow.Event.PAUSE)
	elif GameFlow.state == GameFlow.State.PAUSED:
		if event.is_action_pressed("pause"):
			GameFlow.transition(GameFlow.Event.QUIT)
			get_tree().reload_current_scene()
		elif event.is_action_pressed("start") or event.is_action_pressed("pause_toggle"):
			GameFlow.transition(GameFlow.Event.RESUME)
	elif GameFlow.state == GameFlow.State.REVIVE_OFFER:
		if event.is_action_pressed("start"):
			_on_revive_watch()
		elif event.is_action_pressed("pause"):
			_on_revive_decline()
	elif GameFlow.state == GameFlow.State.GAME_OVER:
		if _restarting:
			return
		if event.is_action_pressed("restart") or event.is_action_pressed("start"):
			_restart()
		elif event.is_action_pressed("pause"):
			_quit_to_menu()


func _begin_death() -> void:
	_dying = true
	_slowmo_started_ms = Time.get_ticks_msec()
	Engine.time_scale = DEATH_SLOWMO_SCALE
	_player.dead = true
	Audio.sfx("death")


# The death slow-mo is over: spend a life and respawn, offer the revive, or end the run.
func _after_death() -> void:
	Engine.time_scale = 1.0
	if not Platform.lives_enabled:
		_game_over()  # indie mode: a fall ends the run, like v1.0.0 - no respawn, no revive offer
		return
	if Lives.lose_life():
		_respawn()
	elif Lives.can_revive():
		GameFlow.transition(GameFlow.Event.OFFER_REVIVE)
		_show_revive()
	else:
		_game_over()


func _game_over() -> void:
	GameFlow.transition(GameFlow.Event.DEATH)
	Ads.note_game_over()
	_show_results()


## Back to the first floor of the current stage (e.g. 505 -> 501, stage 0 -> floor 1), with the respawn shield.
func _respawn() -> void:
	_place_at_floor(_band * TowerGenerator.BANDS_PER_STAGE + 1)
	_player.start_shield()
	_camera.kill_shake()
	if _combo_pop_tween != null and _combo_pop_tween.is_valid():
		_combo_pop_tween.kill()
	_hide_combo_pop()
	Audio.sfx("ui_start")


## Rebuilds the tower around `floor_number` and stands the cat on it (respawns and debug stage jumps).
func _place_at_floor(floor_number: int) -> void:
	var spec: FloorSpec = _floor_manager.jump_to_floor(floor_number)
	_player.respawn_at(Vector2(spec.x, spec.y - 40.0))
	_camera.snap_to(_player)
	_floor_manager.generate_and_recycle(_camera.global_position.y, _camera.kill_line())
	_follow_walls()
	_update_background()


func _quit_to_menu() -> void:
	if _restarting:
		return
	GameFlow.transition(GameFlow.Event.QUIT)
	get_tree().reload_current_scene()


# Game over -> next run: an ad break first if pacing allows (paced in Ads), then a fresh scene. With regen on an
# empty lives pool the player goes to the menu instead.
func _restart() -> void:
	if _restarting:
		return
	_restarting = true
	await Ads.maybe_interstitial("restart")
	if Platform.lives_regen_enabled and Lives.pool() == 0:
		GameFlow.transition(GameFlow.Event.QUIT)
	else:
		GameFlow.transition(GameFlow.Event.RESTART)
	get_tree().reload_current_scene()


# Padlock in the paw bar: rewarded ad -> lives 5 -> 9 for this run. The game is frozen while the ad runs.
func _on_unlock_requested() -> void:
	if GameFlow.state != GameFlow.State.PLAY or _dying or not Lives.can_unlock_extra() or Ads.busy:
		return
	if not Ads.is_rewarded_ready():
		_hud.show_message("NO AD RIGHT NOW")
		return
	GameFlow.transition(GameFlow.Event.AD_START)
	var ok: bool = await Ads.show_rewarded("unlock_paws")
	GameFlow.transition(GameFlow.Event.AD_END)
	if ok:
		Lives.unlock_extra()
		Audio.sfx("combo_bump", 1.2)
	else:
		_hud.show_message("NO AD RIGHT NOW")


func _build_revive_dialog() -> void:
	_revive_layer = CanvasLayer.new()
	_revive_layer.name = "ReviveLayer"
	add_child(_revive_layer)
	_revive_overlay = ColorRect.new()
	_revive_overlay.color = Color(0, 0, 0, 0.6)
	_revive_overlay.size = Vector2(640.0, 640.0)
	_revive_overlay.visible = false
	_revive_layer.add_child(_revive_overlay)
	UiSkin.dialog(_revive_overlay, Rect2(100.0, 210.0, 440.0, 330.0))
	var title := _dialog_label("OUT OF LIVES!", 228.0, 60.0)
	UiSkin.label(title, 38, UiSkin.ORANGE, UiSkin.OUTLINE_LIGHT, 10)
	_revive_info = _dialog_label("", 290.0, 60.0)
	UiSkin.label(_revive_info, 22)
	_revive_msg = _dialog_label("", 350.0, 26.0)
	UiSkin.label(_revive_msg, 18, UiSkin.ORANGE.darkened(0.2))
	_revive_watch = UiSkin.button("WATCH AD  +5", Rect2(140.0, 382.0, 360.0, 74.0))
	_revive_watch.pressed.connect(_on_revive_watch)
	_revive_overlay.add_child(_revive_watch)
	_revive_decline = UiSkin.button("NO THANKS", Rect2(215.0, 466.0, 210.0, 52.0))
	_revive_decline.add_theme_font_size_override("font_size", 22)
	_revive_decline.pressed.connect(_on_revive_decline)
	_revive_overlay.add_child(_revive_decline)
	ScreenFit.fit_overlay(_revive_overlay, _revive_overlay)


func _dialog_label(text: String, y: float, height: float) -> Label:
	var label := Label.new()
	label.text = text
	label.position = Vector2(110.0, y)
	label.size = Vector2(420.0, height)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_revive_overlay.add_child(label)
	return label


# No countdown: young players decide in their own time (Families policy, no pressure).
func _show_revive() -> void:
	var floor_number: int = _band * TowerGenerator.BANDS_PER_STAGE + 1
	_revive_info.text = "Watch an ad for 5 more lives\nand go on from floor %d" % floor_number
	_revive_msg.text = "" if Ads.is_rewarded_ready() else "No ad right now, sorry!"
	_refresh_revive_buttons()
	_revive_overlay.visible = true
	UiSkin.refresh_peeks(get_tree())


func _refresh_revive_buttons() -> void:
	var ready: bool = Ads.is_rewarded_ready() and not _revive_busy
	_revive_watch.disabled = not ready
	_revive_watch.modulate.a = 1.0 if ready else 0.45
	_revive_decline.disabled = _revive_busy


func _on_revive_watch() -> void:
	if _revive_busy or GameFlow.state != GameFlow.State.REVIVE_OFFER or not Ads.is_rewarded_ready():
		return
	_revive_busy = true
	_refresh_revive_buttons()
	var ok: bool = await Ads.show_rewarded("revive")
	_revive_busy = false
	if GameFlow.state != GameFlow.State.REVIVE_OFFER:
		return
	if ok:
		Lives.revive()
		_revive_overlay.visible = false
		GameFlow.transition(GameFlow.Event.REVIVE)
		_respawn()
	else:
		_revive_msg.text = "No ad right now, sorry!"
		_refresh_revive_buttons()


func _on_revive_decline() -> void:
	if _revive_busy or GameFlow.state != GameFlow.State.REVIVE_OFFER:
		return
	_revive_overlay.visible = false
	_game_over()


func _on_combo_landed(combo: int) -> void:
	_score.on_combo_landing(combo)
	Audio.sfx("combo_bump", 1.0 + minf(float(combo), 10.0) * 0.04)
	var shake_strength: float = ComboSystem.shake_strength(combo)
	if shake_strength > 0.0:
		_camera.shake(shake_strength)
	_show_combo_pop(combo)


func _show_combo_pop(combo: int) -> void:
	_combo_pop.text = "+%d combo" % combo
	_combo_pop.modulate = Color(1, 1, 1, 1)
	_combo_pop.visible = true
	_combo_pop.position = _player.global_position + Vector2(-70, -52)
	if _combo_pop_tween != null and _combo_pop_tween.is_valid():
		_combo_pop_tween.kill()
	_combo_pop_tween = create_tween()
	_combo_pop_tween.set_parallel(true)
	_combo_pop_tween.tween_property(_combo_pop, "position", _combo_pop.position + Vector2(0, -50), 0.55)
	_combo_pop_tween.tween_property(_combo_pop, "modulate:a", 0.0, 0.55).set_ease(Tween.EASE_IN)
	_combo_pop_tween.chain().tween_callback(_hide_combo_pop)


func _hide_combo_pop() -> void:
	_combo_pop.visible = false
	_combo_pop.modulate = Color(1, 1, 1, 1)


func _setup_background() -> void:
	_set_background_theme(TowerGenerator.THEME_BANDS[0])


func _set_background_theme(theme: String) -> void:
	var id: String = "bg_" + theme
	var texture: Texture2D = ArtLoader.tex(id)
	if texture != null:
		_bg.texture = texture
		var w: float = texture.get_size().x if texture.get_size().x > 0.0 else ArtLoader.target_size(id).x
		if w > 0.0:
			var h: float = texture.get_size().y if texture.get_size().y > 0.0 else ArtLoader.target_size(id).y
			var s: float = maxf(640.0 / w, (ScreenFit.height(self) + 2.0 * BG_MAX_OFFSET) / maxf(h, 1.0))
			_bg.scale = Vector2(s, s)
	else:
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color(0.98, 0.86, 0.62, 1), Color(0.95, 0.72, 0.6, 1)])
		var gradient_texture := GradientTexture2D.new()
		gradient_texture.gradient = gradient
		gradient_texture.width = 128
		gradient_texture.height = 1024
		gradient_texture.fill = GradientTexture2D.FILL_LINEAR
		gradient_texture.fill_from = Vector2(0, 0)
		gradient_texture.fill_to = Vector2(0, 1)
		_bg.texture = gradient_texture
		_bg.scale = Vector2(640.0 / 128.0, (ScreenFit.height(self) + 2.0 * BG_MAX_OFFSET) / 1024.0)


func _update_background() -> void:
	var half: float = ScreenFit.height(self) * 0.5
	_bg.position = Vector2(320.0, half + clampf((half - _camera.global_position.y) * BG_PARALLAX, -BG_MAX_OFFSET, BG_MAX_OFFSET))


func _apply_stage_palette(band: int) -> void:
	var theme: String = TowerGenerator.theme_for_band(band)
	_set_background_theme(theme)
	_set_wall_theme(theme)


func _scale_overlay_layers() -> void:
	ScreenFit.scale_overlay($PauseLayer)
	ScreenFit.scale_overlay($GameOverLayer)
	if _revive_layer != null:
		ScreenFit.scale_overlay(_revive_layer)


# The window can change shape at any time (desktop resize, phone rotation): rebuild everything sized by the view height.
func _on_viewport_resized() -> void:
	_scale_overlay_layers()
	_camera.reanchor()
	_apply_stage_palette(_band)
	_setup_walls()
	_update_background()


func _setup_walls() -> void:
	var height: float = ScreenFit.world_height(self)
	_wall_left.position.x = ScreenFit.left(self) + Floor.WALL_WIDTH * 0.5
	_wall_right.position.x = ScreenFit.right(self) - Floor.WALL_WIDTH * 0.5
	for wall: Node2D in [_wall_left, _wall_right]:
		((wall.get_node("CollisionShape2D") as CollisionShape2D).shape as RectangleShape2D).size.y = height
		var color_visual: ColorRect = wall.get_node("Visual")
		color_visual.offset_top = -height * 0.5
		color_visual.offset_bottom = height * 0.5
	_set_wall_theme(TowerGenerator.theme_for_band(_band))


func _set_wall_theme(theme: String) -> void:
	var id: String = "wall_" + theme
	var wall_texture: Texture2D = ArtLoader.tex(id)
	var size: Vector2 = wall_texture.get_size() if wall_texture != null else Vector2.ZERO
	if size.x <= 0.0 or size.y <= 0.0:
		size = ArtLoader.target_size(id)
	var has_art: bool = wall_texture != null and size.x > 0.0 and size.y > 0.0
	for wall: Node2D in [_wall_left, _wall_right]:
		var tex_visual: Sprite2D = wall.get_node("TexVisual")
		var color_visual: ColorRect = wall.get_node("Visual")
		tex_visual.visible = has_art
		color_visual.visible = not has_art
		if has_art:
			tex_visual.texture = wall_texture
			# uniform scale (no stretch); the strip repeats vertically, mirrored so the joints are seamless
			var k: float = 32.0 / size.x
			tex_visual.texture_repeat = CanvasItem.TEXTURE_REPEAT_MIRROR
			tex_visual.region_enabled = true
			tex_visual.region_rect = Rect2(0.0, 0.0, size.x, ScreenFit.world_height(self) / k)
			tex_visual.scale = Vector2(k, k)
			tex_visual.flip_h = wall == _wall_right  # mirrored so both walls face into the tower


func _setup_speed_lines() -> void:
	for _i in SPEED_LINES_COUNT:
		var line := Polygon2D.new()
		line.polygon = PackedVector2Array([Vector2(0, 0), Vector2(3, 0), Vector2(3, 44), Vector2(0, 44)])
		line.color = Color(1, 1, 1, 0.28)
		line.visible = false
		_speed_lines.add_child(line)
		_speed_line_nodes.append(line)
		_speed_line_active.append(false)
		_speed_line_speeds.append(0.0)


func _update_speed_lines(delta: float) -> void:
	var fast: bool = absf(_player.velocity.y) > SPEED_LINES_TRIGGER_VY
	var cam: Vector2 = _camera.global_position
	for i in _speed_line_nodes.size():
		var line: Polygon2D = _speed_line_nodes[i]
		if fast and not _speed_line_active[i]:
			line.position = cam + Vector2(randf_range(-260.0, 260.0), randf_range(-240.0, 80.0))
			_speed_line_speeds[i] = randf_range(900.0, 1400.0)
		_speed_line_active[i] = fast
		line.visible = fast
		if not fast:
			continue
		line.position += Vector2(0.0, _speed_line_speeds[i] * delta)
		if line.position.y > cam.y + 340.0:
			line.position = cam + Vector2(randf_range(-260.0, 260.0), randf_range(-320.0, -260.0))


func _skin_overlays() -> void:
	var pause_title: Label = $PauseLayer/Overlay/PauseLabel
	var pause_hint: Label = $PauseLayer/Overlay/ResumeHintLabel
	var over_title: Label = $GameOverLayer/Overlay/GameOverLabel
	UiSkin.dialog(_pause_overlay, Rect2(130.0, 235.0, 380.0, 230.0))
	UiSkin.dialog(_game_over_overlay, Rect2(110.0, 215.0, 420.0, 355.0))
	for node: Label in [pause_title, pause_hint, over_title, _result_label]:
		_pause_overlay.move_child(node, -1) if node.get_parent() == _pause_overlay else _game_over_overlay.move_child(node, -1)
	pause_title.position.y = 252.0
	UiSkin.label(pause_title, 38, UiSkin.ORANGE, UiSkin.OUTLINE_LIGHT, 10)
	pause_hint.position.y = 404.0
	UiSkin.label(pause_hint, 17, UiSkin.INK.lightened(0.25))
	var resume: Button = UiSkin.button("RESUME", Rect2(152.0, 318.0, 196.0, 66.0))
	resume.add_theme_font_size_override("font_size", 26)
	resume.pressed.connect(_resume)
	_pause_overlay.add_child(resume)
	var pause_menu: Button = UiSkin.button("MENU", Rect2(360.0, 318.0, 128.0, 66.0))
	pause_menu.add_theme_font_size_override("font_size", 26)
	pause_menu.pressed.connect(_quit_to_menu)
	_pause_overlay.add_child(pause_menu)
	over_title.position.y = 232.0
	UiSkin.label(over_title, 38, UiSkin.ORANGE, UiSkin.OUTLINE_LIGHT, 10)
	_result_label.position.y = 300.0
	UiSkin.label(_result_label, 24)
	# what now: big buttons (mouse / touch) plus the keys on desktop
	var again: Button = UiSkin.button("PLAY AGAIN", Rect2(135.0, 412.0, 225.0, 66.0))
	again.add_theme_font_size_override("font_size", 26)
	again.pressed.connect(_restart)
	_game_over_overlay.add_child(again)
	var menu: Button = UiSkin.button("MENU", Rect2(372.0, 412.0, 133.0, 66.0))
	menu.add_theme_font_size_override("font_size", 26)
	menu.pressed.connect(_quit_to_menu)
	_game_over_overlay.add_child(menu)
	if not TouchControls.is_mobile():
		var keys := Label.new()
		keys.text = "ENTER or R = play again      ESC = menu"
		keys.position = Vector2(110.0, 500.0)
		keys.size = Vector2(420.0, 30.0)
		keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		keys.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiSkin.label(keys, 17, UiSkin.INK.lightened(0.25))
		_game_over_overlay.add_child(keys)


func _show_results() -> void:
	Audio.sfx("game_over")
	var rank: int = _highscores.submit({
		"score": _score.total(),
		"floor": _score.highest_floor,
		"combo_max": _score.combo_max,
		"date": Time.get_datetime_string_from_system(),
	})
	var lines: Array[String] = [
		"SCORE %d" % _score.total(),
		"FLOOR %d   MAX COMBO x%d" % [_score.highest_floor, _score.combo_max],
	]
	if rank == 1:
		lines.append("NEW RECORD")
	elif rank > 0:
		lines.append("RANK %d" % rank)
	_result_label.text = "\n".join(lines)
	_game_over_overlay.visible = true


func _follow_walls() -> void:
	_wall_left.position.y = _camera.global_position.y
	_wall_right.position.y = _camera.global_position.y


func _on_flow_state_changed(new_state: int) -> void:
	_menu.visible = new_state == GameFlow.State.MENU
	_pause_overlay.visible = new_state == GameFlow.State.PAUSED
	if _revive_overlay != null and new_state != GameFlow.State.REVIVE_OFFER:
		_revive_overlay.visible = false
	UiSkin.refresh_peeks(get_tree())
	if new_state == GameFlow.State.PLAY or new_state == GameFlow.State.MENU:
		_game_over_overlay.visible = false
	if new_state != GameFlow.State.PLAY:
		_camera.kill_shake()
		if _combo_pop_tween != null and _combo_pop_tween.is_valid():
			_combo_pop_tween.kill()
		_hide_combo_pop()


func _on_floor_reached(floor_number: int) -> void:
	_score.on_floor_reached(floor_number)
	# debug stage jumps can go back down, so the stage then follows the floor the cat stands on
	var reference: int = floor_number if DebugMode.enabled() else _score.highest_floor
	var new_band: int = _floor_manager.generator.band_for_floor(reference)
	if new_band > _band or (DebugMode.enabled() and new_band != _band):
		_enter_stage(new_band)


func _enter_stage(band: int) -> void:
	_band = band
	_hud.show_stage(band)
	Audio.set_band(band)
	_apply_stage_palette(band)


# Debug: die right now, as if the cat fell below the kill line (ignores the shield).
func _debug_kill() -> void:
	if GameFlow.state != GameFlow.State.PLAY or _dying:
		return
	_player.shield_time_left = 0.0
	_begin_death()


# Debug: skip to the first floor of the next / previous stage.
func _debug_jump_stage(direction: int) -> void:
	if GameFlow.state != GameFlow.State.PLAY or _dying:
		return
	var stage: int = maxi(_band + direction, 0)
	_place_at_floor(stage * TowerGenerator.BANDS_PER_STAGE + 1)
	if stage != _band:
		_enter_stage(stage)
