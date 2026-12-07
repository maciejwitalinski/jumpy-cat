extends SceneTree
## Headless gameplay scenario with DummyAds (run with --lives, since lives are off by default): lost life ->
## respawn at stage start with shield, shield bounce, padlock unlock, last life -> revive offer -> revive,
## second out-of-lives -> game over.
## Run: tools/godot --headless --path . --script tests/test_flow.gd -- --lives   (exit code 0 = all passed)

var _failures: int = 0
var flow: Node
var lives: Node
var main: Node
var player: Node  # untyped: the test script compiles before the autoloads Player depends on


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond:
		_failures += 1


func _wait(seconds: float) -> void:
	await create_timer(seconds, true, false, true).timeout


func _kill() -> void:
	player.shield_time_left = 0.0
	player.velocity = Vector2(0.0, 600.0)
	player.global_position.y = main._camera.kill_line() + 20.0
	await _wait(0.75)  # death slow-mo is 400 ms wall clock


func _run() -> void:
	flow = root.get_node("GameFlow")
	lives = root.get_node("Lives")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _wait(0.2)
	player = main._player
	lives.start_run()
	flow.transition(flow.Event.START)
	await _wait(0.2)
	_check(lives.lives() == 5, "run starts with 5 lives")

	# padlock -> rewarded (dummy, 1 s) -> 9 lives
	main._on_unlock_requested()
	await _wait(0.1)
	_check(flow.state == flow.State.AD, "game frozen in AD state while the ad runs")
	await _wait(1.3)
	_check(flow.state == flow.State.PLAY and lives.lives() == 9, "unlock gives 9 lives (got %d)" % lives.lives())

	# go to stage 2 (floor 101) with the debug jump, then climb a bit and die
	main._debug_jump_stage(1)
	var stage_start: Vector2 = player.global_position
	_check(main._band == 1, "debug jump to stage 2")
	player.global_position.y -= 400.0
	main._camera.snap_to(player)
	await _kill()
	_check(lives.lives() == 8, "lost one life (8 left, got %d)" % lives.lives())
	_check(flow.state == flow.State.PLAY and not player.dead, "respawned, still playing")
	_check(absf(player.global_position.x - stage_start.x) < 2.0 and absf(player.global_position.y - stage_start.y) < 45.0, "respawn at stage start floor 101 (spawned 40 px above the slab, may have landed) (%s vs %s)" % [player.global_position, stage_start])
	_check(player.shield_time_left > 9.0, "shield running after respawn (%.2f)" % player.shield_time_left)

	# shield: falling below the kill line bounces instead of costing a life
	player.velocity = Vector2(50.0, 600.0)
	player.global_position.y = main._camera.kill_line() + 20.0
	await _wait(0.1)
	_check(lives.lives() == 8 and not player.dead, "shielded fall costs no life")
	_check(player.velocity.y < 0.0, "shielded fall bounces the cat up (vy %.0f)" % player.velocity.y)

	# spend the rest -> revive offer
	for i in 8:
		await _kill()
	_check(lives.lives() == 0, "all lives gone")
	_check(flow.state == flow.State.REVIVE_OFFER, "revive offered after the last life")
	_check(Engine.time_scale == 0.0, "frozen while the dialog waits")
	main._on_revive_watch()
	await _wait(1.3)
	_check(flow.state == flow.State.PLAY and lives.lives() == 5, "revive -> 5 lives, playing (state %d, lives %d)" % [flow.state, lives.lives()])
	_check(player.shield_time_left > 8.0, "shield after revive")

	# second time out of lives: no second revive
	for i in 5:
		await _kill()
	_check(flow.state == flow.State.GAME_OVER, "game over after the revive was used (state %d)" % flow.state)

	print("test_flow: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)
