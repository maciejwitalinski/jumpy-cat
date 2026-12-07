class_name Menu
extends CanvasLayer

const TOP_COUNT: int = 5
const DIALOG: Rect2 = Rect2(95.0, 200.0, 450.0, 380.0)

var _highscores: HighScores = HighScores.new()
var _main_page: Control
var _scores_page: Control
var _scores_grid: GridContainer
var _hint_label: Label
var _choose_page: Control
var _cat_cells: Array[Control] = []
var _cat_names: Array[Label] = []
var _start_btn: Button
var _lives_label: Label
var _refilling: bool = false
var _starting: bool = false


func _ready() -> void:
	_build()
	ScreenFit.fit_overlay(self, $Dim)
	ScreenFit.scale_overlay(self)
	get_viewport().size_changed.connect(func() -> void: ScreenFit.scale_overlay(self))
	GameFlow.state_changed.connect(_on_flow_state_changed)
	visible = GameFlow.state == GameFlow.State.MENU
	if visible:
		_show_page("main")


func _build() -> void:
	UiSkin.dialog(self, DIALOG)
	_main_page = Control.new()
	_scores_page = Control.new()
	_choose_page = Control.new()
	for page: Control in [_main_page, _scores_page, _choose_page]:
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(page)

	_main_page.add_child(_title("JUMPY CAT", 46))
	# one tap from the menu into the game (last picked cat); the cat picker is optional
	_start_btn = UiSkin.button("PLAY", Rect2(140.0, 320.0, 360.0, 82.0))
	_start_btn.add_theme_font_size_override("font_size", 34)
	_start_btn.pressed.connect(_on_new_game)
	_main_page.add_child(_start_btn)
	var cats_btn: Button = UiSkin.button("CATS", Rect2(140.0, 414.0, 172.0, 72.0))
	cats_btn.add_theme_font_size_override("font_size", 26)
	cats_btn.pressed.connect(func() -> void: _show_page("choose"))
	_main_page.add_child(cats_btn)
	# Lives pool + next-life timer between the title and the buttons
	_lives_label = Label.new()
	_lives_label.position = Vector2(DIALOG.position.x, 288.0)
	_lives_label.size = Vector2(DIALOG.size.x, 30.0)
	_lives_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lives_label.visible = Platform.lives_regen_enabled
	UiSkin.label(_lives_label, 20, UiSkin.INK.lightened(0.15))
	_main_page.add_child(_lives_label)
	var scores_btn: Button = UiSkin.button("SCORES", Rect2(328.0, 414.0, 172.0, 72.0))
	scores_btn.add_theme_font_size_override("font_size", 26)
	scores_btn.pressed.connect(func() -> void: _show_page("scores"))
	_main_page.add_child(scores_btn)
	_hint_label = Label.new()
	_hint_label.text = "" if TouchControls.is_mobile() else "ENTER = play   C = cats"
	_hint_label.position = Vector2(DIALOG.position.x, 510.0)
	_hint_label.size = Vector2(DIALOG.size.x, 28.0)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UiSkin.label(_hint_label, 18, UiSkin.INK.lightened(0.25))
	_main_page.add_child(_hint_label)

	_scores_page.add_child(_title("BEST SCORES", 38))
	_scores_grid = GridContainer.new()
	_scores_grid.columns = 4
	_scores_grid.position = Vector2(115.0, 292.0)
	_scores_grid.size = Vector2(410.0, 180.0)
	_scores_grid.add_theme_constant_override("h_separation", 18)
	_scores_grid.add_theme_constant_override("v_separation", 0)
	_scores_page.add_child(_scores_grid)
	var back_btn: Button = UiSkin.button("BACK", Rect2(225.0, 488.0, 190.0, 52.0))
	back_btn.pressed.connect(func() -> void: _show_page("main"))
	_scores_page.add_child(back_btn)
	_build_choose_page()


func _build_choose_page() -> void:
	_choose_page.add_child(_title("CHOOSE YOUR CAT", 34))
	var cell_size: Vector2 = Vector2(118.0, 96.0)
	var origin: Vector2 = Vector2(DIALOG.position.x + (DIALOG.size.x - cell_size.x * 3.0) * 0.5, 292.0)
	for i in CatRoster.CATS.size():
		var cell := Control.new()
		cell.position = origin + Vector2(cell_size.x * (i % 3), cell_size.y * (i / 3))
		cell.size = cell_size
		var avatar: Control = UiSkin.avatar(i, 62.0)
		avatar.position = Vector2((cell_size.x - 62.0) * 0.5, 0.0)
		cell.add_child(avatar)
		var cat_name := Label.new()
		cat_name.text = CatRoster.name_of(i)
		cat_name.position = Vector2(0.0, 62.0)
		cat_name.size = Vector2(cell_size.x, 34.0)
		cat_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cat_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(cat_name)
		var hit := Button.new()
		hit.flat = true
		hit.focus_mode = Control.FOCUS_NONE
		hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hit.pressed.connect(_pick.bind(i))
		cell.add_child(hit)
		_choose_page.add_child(cell)
		_cat_cells.append(cell)
		_cat_names.append(cat_name)
	var back_btn: Button = UiSkin.button("BACK", Rect2(130.0, 490.0, 160.0, 52.0))
	back_btn.pressed.connect(func() -> void: _show_page("main"))
	_choose_page.add_child(back_btn)
	var play_btn: Button = UiSkin.button("PLAY", Rect2(350.0, 490.0, 160.0, 52.0))
	play_btn.pressed.connect(_start)
	_choose_page.add_child(play_btn)
	_pick(CatRoster.selected())


func _pick(index: int) -> void:
	CatRoster.select(index)
	for i in _cat_names.size():
		var chosen: bool = i == index
		UiSkin.label(_cat_names[i], 20 if chosen else 18, UiSkin.ORANGE if chosen else UiSkin.INK.lightened(0.2), UiSkin.OUTLINE_LIGHT if chosen else Color(0, 0, 0, 0), 6 if chosen else 0)
		_cat_cells[i].scale = Vector2.ONE * (1.08 if chosen else 1.0)
		_cat_cells[i].pivot_offset = _cat_cells[i].size * 0.5
	UiSkin.refresh_peeks(get_tree())


func _title(text: String, font_size: int) -> Label:
	var title := Label.new()
	title.text = text
	title.position = Vector2(DIALOG.position.x, 228.0)
	title.size = Vector2(DIALOG.size.x, 64.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiSkin.label(title, font_size, UiSkin.ORANGE, UiSkin.OUTLINE_LIGHT, 10)
	return title


func _unhandled_input(event: InputEvent) -> void:
	if GameFlow.state != GameFlow.State.MENU:
		return
	if event.is_action_pressed("start"):
		if _choose_page.visible:
			_start()
		elif _main_page.visible:
			_on_new_game()
	elif _main_page.visible and event is InputEventKey and (event as InputEventKey).pressed and not event.is_echo() and (event as InputEventKey).physical_keycode == KEY_C:
		_show_page("choose")
	elif event.is_action_pressed("pause") and not _main_page.visible:
		_show_page("main")
	elif _choose_page.visible and event.is_action_pressed("move_right"):
		_pick(posmod(CatRoster.selected() + 1, CatRoster.CATS.size()))
	elif _choose_page.visible and event.is_action_pressed("move_left"):
		_pick(posmod(CatRoster.selected() - 1, CatRoster.CATS.size()))


# Android back button / gesture: sub-page -> main page, main page -> leave the app.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or not is_inside_tree() or GameFlow.state != GameFlow.State.MENU:
		return
	if _main_page.visible:
		get_tree().quit()
	else:
		_show_page("main")


func _process(_delta: float) -> void:
	if visible and _main_page.visible and Platform.lives_regen_enabled:
		_refresh_lives()


func _out_of_lives() -> bool:
	return Platform.lives_regen_enabled and Lives.pool() == 0


func _refresh_lives() -> void:
	var pool: int = Lives.pool()
	var text: String = "LIVES %d/%d" % [pool, LivesSystem.BASE_LIVES]
	var wait: int = Lives.seconds_to_next_life()
	if pool < LivesSystem.BASE_LIVES and wait > 0:
		text += "   next life in %d:%02d" % [wait / 60, wait % 60]
	_lives_label.text = text
	_start_btn.text = "WATCH AD  +5 LIVES" if pool == 0 else "PLAY"
	_start_btn.disabled = _refilling
	_start_btn.add_theme_font_size_override("font_size", 24 if pool == 0 else 34)


# No lives left: the start button becomes a rewarded ad that refills the pool.
func _on_new_game() -> void:
	if not _out_of_lives():
		_start()
		return
	if _refilling or not Ads.is_rewarded_ready():
		return
	_refilling = true
	var ok: bool = await Ads.show_rewarded("refill_menu")
	_refilling = false
	if ok:
		Lives.refill()
		Audio.sfx("ui_start")
	_refresh_lives()


func _start() -> void:
	if _out_of_lives():
		_show_page("main")
		return
	if _starting:
		return
	# Ad break before every gameplay start (paced in Ads)
	_starting = true
	await Ads.maybe_interstitial("start")
	_starting = false
	Lives.start_run()
	get_tree().call_group("player", "apply_cat")
	Audio.sfx("ui_start")
	GameFlow.transition(GameFlow.Event.START)


func _on_flow_state_changed(new_state: int) -> void:
	visible = new_state == GameFlow.State.MENU
	if visible:
		_show_page("main")


func _show_page(page: String) -> void:
	_main_page.visible = page == "main"
	_scores_page.visible = page == "scores"
	_choose_page.visible = page == "choose"
	if page == "main" and Platform.lives_regen_enabled:
		_refresh_lives()
	if page == "scores":
		_refresh_scores()


func _cell(text: String, bold: bool, align: HorizontalAlignment) -> Label:
	var cell := Label.new()
	cell.text = text
	cell.horizontal_alignment = align
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiSkin.label(cell, 18 if bold else 22, UiSkin.INK.lightened(0.3) if bold else UiSkin.INK)
	return cell


## "2026-11-12T14:19:36" -> "12.11.26 14:19" (empty for old entries without a date).
static func _format_date(iso: String) -> String:
	if iso.length() < 16:
		return ""
	return "%s.%s.%s %s" % [iso.substr(8, 2), iso.substr(5, 2), iso.substr(2, 2), iso.substr(11, 5)]


func _refresh_scores() -> void:
	_highscores.load_scores()
	for child: Node in _scores_grid.get_children():
		child.queue_free()
	var entries: Array[Dictionary] = _highscores.top()
	for head: String in ["#", "SCORE", "FLOOR", "DATE"]:
		_scores_grid.add_child(_cell(head, true, HORIZONTAL_ALIGNMENT_CENTER))
	if entries.is_empty():
		for text: String in ["", "no scores yet", "", ""]:
			_scores_grid.add_child(_cell(text, false, HORIZONTAL_ALIGNMENT_CENTER))
		return
	for i in mini(TOP_COUNT, entries.size()):
		var entry: Dictionary = entries[i]
		_scores_grid.add_child(_cell("%d." % (i + 1), false, HORIZONTAL_ALIGNMENT_CENTER))
		_scores_grid.add_child(_cell(str(entry["score"]), false, HORIZONTAL_ALIGNMENT_CENTER))
		_scores_grid.add_child(_cell(str(entry["floor"]), false, HORIZONTAL_ALIGNMENT_CENTER))
		var date_cell: Label = _cell(_format_date(str(entry["date"])), false, HORIZONTAL_ALIGNMENT_CENTER)
		UiSkin.label(date_cell, 18, UiSkin.INK)
		_scores_grid.add_child(date_cell)
