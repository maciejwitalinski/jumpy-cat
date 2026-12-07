class_name HUD
extends CanvasLayer

signal stage_jump_requested(direction: int)
signal unlock_requested
signal debug_kill_requested

const COMBO_FLASH_COLOR: Color = Color(0.95, 0.4, 0.05, 1)
const BAR_HEIGHT: float = 55.0
const COMBO_POP_SCALE: float = 1.3
const FLASH_UP_TIME: float = 0.08
const FLASH_DOWN_TIME: float = 0.18
const STAGE_HOLD_TIME: float = 0.9
const STAGE_FADE_TIME: float = 0.6
const TOGGLE_SIZE: float = 36.0
const TOGGLE_GAP: float = 6.0
const TOGGLE_TOP: float = 60.0
const DEBUG_LEFT: float = 44.0
const TOGGLE_RIGHT: float = 44.0  # keeps the icons clear of the tower wall
const PAW_SLOT_MAX: float = 30.0
const PAW_GAP: float = 8.0
const HINT_SECONDS: float = 6.0
const HINT_UNTIL_FLOOR: int = 3

var _score_system: ScoreSystem
var _last_combo: int = 0
var _combo_tween: Tween
var _stage_tween: Tween
var _badge: Control
var _music_btn: SoundToggle
var _sound_btn: SoundToggle
var _paws: PawBar
var _controls_hint: Label
var _hint_tween: Tween

@onready var _floor_label: Label = $FloorLabel
@onready var _combo_label: Label = $ComboLabel
@onready var _score_label: Label = $ScoreLabel
@onready var _stage_label: Label = $StageLabel


func _ready() -> void:
	var u: float = ScreenFit.ui_scale()
	scale = Vector2(u, u)
	offset = Vector2(0.0, ScreenFit.top_inset(self))
	var bar: Panel = UiSkin.panel(Rect2(0.0, 0.0, ScreenFit.ui_width(), BAR_HEIGHT), "ui_topbar", 44, 8)
	add_child(bar)
	move_child(bar, 0)
	_add_cat_badge()
	_add_sound_toggles()
	if DebugMode.enabled():
		_add_debug_arrows()
	_add_paws()
	_add_controls_hint()
	UiSkin.label(_floor_label, 22)
	UiSkin.label(_combo_label, 22, UiSkin.ORANGE.darkened(0.15))
	UiSkin.label(_score_label, 22)
	UiSkin.label(_stage_label, 26, UiSkin.ORANGE, UiSkin.OUTLINE_LIGHT, 8)
	if u != 1.0:
		_layout_for_phone()


## The phone UI canvas is narrower (ui_width), so the bar content is re-spaced and the cat's name is dropped.
func _layout_for_phone() -> void:
	var w: float = ScreenFit.ui_width()
	var left: float = 54.0
	var score_w: float = 130.0
	var right: float = w - 34.0  # clear of the bar's end ornament
	_set_label_box(_floor_label, left, left + 106.0)
	_set_label_box(_score_label, right - score_w, right)
	_set_label_box(_combo_label, left + 106.0, right - score_w)
	_set_label_box(_stage_label, w * 0.5 - 150.0, w * 0.5 + 150.0)


func _set_label_box(label: Label, x0: float, x1: float) -> void:
	label.offset_left = x0
	label.offset_right = x1


## Screen rect (in viewport units) covered by the music / sound toggles; touch controls ignore presses inside it.
static func toggles_rect(node: Node) -> Rect2:
	var width: float = TOGGLE_SIZE * 2.0 + TOGGLE_GAP
	return _viewport_rect(node, Rect2(ScreenFit.ui_width() - width - TOGGLE_RIGHT, TOGGLE_TOP, width, TOGGLE_SIZE))


## Screen rect covered by the debug stage arrows (used by touch controls to ignore presses on them).
static func debug_rect(node: Node) -> Rect2:
	if not DebugMode.enabled():
		return Rect2()
	# two arrows + the skull button under the first one
	return _viewport_rect(node, Rect2(DEBUG_LEFT, TOGGLE_TOP, TOGGLE_SIZE * 2.0 + TOGGLE_GAP, TOGGLE_SIZE * 2.0 + TOGGLE_GAP))


## HUD-canvas rect -> screen rect in viewport units (layer scale + status-bar inset), with a little slack.
static func _viewport_rect(node: Node, rect: Rect2) -> Rect2:
	var u: float = ScreenFit.ui_scale()
	return Rect2(rect.position * u + Vector2(0.0, ScreenFit.top_inset(node)), rect.size * u).grow(6.0)


## HUD-canvas rect of the paw bar: in the icon row, between the debug arrows (if any) and the sound toggles.
static func _paws_local_rect() -> Rect2:
	var left: float = DEBUG_LEFT + ((TOGGLE_SIZE * 2.0 + TOGGLE_GAP + PAW_GAP) if DebugMode.enabled() else 0.0)
	var right: float = ScreenFit.ui_width() - TOGGLE_SIZE * 2.0 - TOGGLE_GAP - TOGGLE_RIGHT - PAW_GAP
	var slot: float = minf(PAW_SLOT_MAX, (right - left) / float(PawBar.SLOTS))
	return Rect2(left, TOGGLE_TOP + (TOGGLE_SIZE - slot) * 0.5, slot * PawBar.SLOTS, slot)


## Screen rect of the paws / padlock (touch controls ignore presses inside it). Empty without lives: no dead zone.
static func paws_rect(node: Node) -> Rect2:
	if not Platform.lives_enabled:
		return Rect2()
	return _viewport_rect(node, _paws_local_rect())


func _add_paws() -> void:
	var rect: Rect2 = _paws_local_rect()
	_paws = PawBar.new()
	_paws.slot = rect.size.y
	_paws.position = rect.position
	_paws.size = rect.size
	_paws.unlock_requested.connect(unlock_requested.emit)
	_paws.visible = Platform.lives_enabled
	add_child(_paws)
	Lives.changed.connect(_on_lives_changed)
	_on_lives_changed(Lives.lives(), false)


## How to play, shown at the start of every run until the cat has climbed a few floors (keyboard instructions on
## desktop; on touch screens it names the two halves of the screen).
func _add_controls_hint() -> void:
	_controls_hint = Label.new()
	_controls_hint.text = "LEFT SIDE = MOVE      RIGHT SIDE = JUMP" if TouchControls.is_mobile() else "ARROWS or A / D = MOVE    SPACE or UP = JUMP    P = PAUSE"
	var h: float = ScreenFit.height(self) / ScreenFit.ui_scale()
	_controls_hint.position = Vector2(0.0, h * 0.42)  # above the cat on the start slab
	_controls_hint.size = Vector2(ScreenFit.ui_width(), 40.0)
	_controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls_hint.visible = false
	UiSkin.label(_controls_hint, 20 if TouchControls.is_mobile() else 22, UiSkin.CREAM, UiSkin.INK, 8)
	add_child(_controls_hint)


func _show_controls_hint() -> void:
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	_controls_hint.modulate = Color.WHITE
	_controls_hint.visible = true
	_hint_tween = create_tween()
	_hint_tween.tween_interval(HINT_SECONDS)
	_hint_tween.tween_callback(_hide_controls_hint)


func _hide_controls_hint() -> void:
	if not _controls_hint.visible:
		return
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	_hint_tween = create_tween()
	_hint_tween.tween_property(_controls_hint, "modulate:a", 0.0, 0.4)
	_hint_tween.tween_callback(func() -> void: _controls_hint.visible = false)


func _on_lives_changed(lives: int, _unlocked: bool) -> void:
	_paws.set_lives(lives, Lives.can_unlock_extra() and GameFlow.state == GameFlow.State.PLAY)


func _add_debug_arrows() -> void:
	var x: float = DEBUG_LEFT
	for dir: int in [1, -1]:  # up = next stage, down = previous stage
		var arrow := DebugArrow.new(dir)
		arrow.position = Vector2(x, TOGGLE_TOP)
		arrow.size = Vector2(TOGGLE_SIZE, TOGGLE_SIZE)
		arrow.pressed.connect(stage_jump_requested.emit.bind(dir))
		add_child(arrow)
		x += TOGGLE_SIZE + TOGGLE_GAP
	var skull := DebugArrow.new(0)  # lose a life now (tests respawn / revive / game over)
	skull.position = Vector2(DEBUG_LEFT, TOGGLE_TOP + TOGGLE_SIZE + TOGGLE_GAP)
	skull.size = Vector2(TOGGLE_SIZE, TOGGLE_SIZE)
	skull.pressed.connect(debug_kill_requested.emit)
	add_child(skull)


func _add_sound_toggles() -> void:
	var x: float = ScreenFit.ui_width() - TOGGLE_SIZE * 2.0 - TOGGLE_GAP - TOGGLE_RIGHT
	_music_btn = SoundToggle.new(SoundToggle.Kind.MUSIC, Audio.music_on)
	_sound_btn = SoundToggle.new(SoundToggle.Kind.SOUND, Audio.sound_on)
	for btn: SoundToggle in [_music_btn, _sound_btn]:
		btn.position = Vector2(x, TOGGLE_TOP)
		btn.size = Vector2(TOGGLE_SIZE, TOGGLE_SIZE)
		add_child(btn)
		x += TOGGLE_SIZE + TOGGLE_GAP
	_music_btn.toggled_to.connect(Audio.set_music_on)
	_sound_btn.toggled_to.connect(Audio.set_sound_on)


func _add_cat_badge() -> void:
	_badge = Control.new()
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_badge)
	_refresh_badge()


## Avatar and name of the cat being played, left of the floor counter.
func _refresh_badge() -> void:
	for child: Node in _badge.get_children():
		child.queue_free()
	var avatar: Control = UiSkin.avatar(CatRoster.selected(), 38.0)
	avatar.position = Vector2(46.0 if ScreenFit.ui_scale() == 1.0 else 10.0, 8.0)
	_badge.add_child(avatar)
	if ScreenFit.ui_scale() != 1.0:
		return
	var cat_name := Label.new()
	cat_name.text = CatRoster.name_of()
	cat_name.position = Vector2(88.0, 8.0)
	cat_name.size = Vector2(92.0, 38.0)
	cat_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cat_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	cat_name.clip_text = true
	_badge.add_child(cat_name)
	# the biggest font (max 18) in which the name still fits the badge on one line
	var font: Font = cat_name.get_theme_font("font")
	var font_size: int = 18
	while font_size > 10 and font.get_string_size(cat_name.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > cat_name.size.x - 4.0:
		font_size -= 1
	UiSkin.label(cat_name, font_size, UiSkin.ORANGE.darkened(0.2))


func setup(player: Player, score_system: ScoreSystem) -> void:
	_score_system = score_system
	score_system.floor_changed.connect(_on_floor_changed)
	score_system.score_changed.connect(_on_score_changed)
	player.combo_changed.connect(_on_combo_changed)
	GameFlow.state_changed.connect(_on_flow_state_changed)
	_on_floor_changed(score_system.highest_floor)
	_on_score_changed(score_system.total())
	if GameFlow.state == GameFlow.State.PLAY:
		_show_controls_hint()  # restart from game over reloads straight into PLAY


func _on_floor_changed(highest_floor: int) -> void:
	_floor_label.text = "FLOOR %d" % highest_floor
	if highest_floor >= HINT_UNTIL_FLOOR and _controls_hint != null:
		_hide_controls_hint()


func _on_score_changed(score: int) -> void:
	_score_label.text = "SCORE %d" % score


func _on_combo_changed(combo: int) -> void:
	_combo_label.text = "COMBO x%d" % combo
	if combo > _last_combo:
		_flash_combo()
	_last_combo = combo


func _on_flow_state_changed(new_state: int) -> void:
	# game-time Tweens: kill + reset them when leaving PLAY so they cannot freeze mid-flash
	if new_state == GameFlow.State.PLAY:
		_refresh_badge()
		if _score_system != null and _score_system.highest_floor < HINT_UNTIL_FLOOR:
			_show_controls_hint()
	elif _controls_hint != null:
		_controls_hint.visible = false
	_on_lives_changed(Lives.lives(), false)
	if new_state != GameFlow.State.PLAY:
		if _combo_tween != null and _combo_tween.is_valid():
			_combo_tween.kill()
		_set_combo_color(UiSkin.ORANGE.darkened(0.15))
		_combo_label.scale = Vector2.ONE
		if _stage_tween != null and _stage_tween.is_valid():
			_stage_tween.kill()
		_hide_stage()


func show_stage(band: int) -> void:
	var stage: int = maxi(band, 0)
	show_message("STAGE %d — %s" % [stage + 1, TowerGenerator.theme_for_band(stage).replace("_", " ").to_upper()])


## Short banner under the top bar (stage names, "no ad right now").
func show_message(text: String) -> void:
	_stage_label.text = text
	_stage_label.modulate = Color(1, 1, 1, 1)
	_stage_label.visible = true
	if _stage_tween != null and _stage_tween.is_valid():
		_stage_tween.kill()
	_stage_tween = create_tween()
	_stage_tween.tween_interval(STAGE_HOLD_TIME)
	_stage_tween.tween_property(_stage_label, "modulate:a", 0.0, STAGE_FADE_TIME).set_ease(Tween.EASE_IN)
	_stage_tween.tween_callback(_hide_stage)


func _hide_stage() -> void:
	_stage_label.visible = false
	_stage_label.modulate = Color(1, 1, 1, 1)


func _flash_combo() -> void:
	if _combo_tween != null and _combo_tween.is_valid():
		_combo_tween.kill()
	_combo_label.pivot_offset = _combo_label.size * 0.5
	var rest: Color = UiSkin.ORANGE.darkened(0.15)
	_set_combo_color(rest)
	_combo_tween = create_tween()
	_combo_tween.set_parallel(true)
	_combo_tween.tween_method(_set_combo_color, rest, COMBO_FLASH_COLOR, FLASH_UP_TIME)
	_combo_tween.tween_property(_combo_label, "scale", Vector2(COMBO_POP_SCALE, COMBO_POP_SCALE), FLASH_UP_TIME)
	_combo_tween.chain().tween_method(_set_combo_color, COMBO_FLASH_COLOR, rest, FLASH_DOWN_TIME)
	_combo_tween.parallel().tween_property(_combo_label, "scale", Vector2.ONE, FLASH_DOWN_TIME)


func _set_combo_color(color: Color) -> void:
	_combo_label.add_theme_color_override("font_color", color)
