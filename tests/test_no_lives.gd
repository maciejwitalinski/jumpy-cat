extends SceneTree
## Headless check for the default indie mode (lives off): a fall ends the run at once - no respawn, no revive
## offer, no paw bar. The rest of the flow is untouched.
## Run: tools/godot --headless --path . --script tests/test_no_lives.gd   (exit code 0 = all passed)

var _failures: int = 0
var flow: Node
var lives: Node
var platform: Node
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


func _run() -> void:
	flow = root.get_node("GameFlow")
	lives = root.get_node("Lives")
	platform = root.get_node("Platform")
	_check(not platform.lives_enabled, "lives disabled by default")
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _wait(0.2)
	player = main._player
	lives.start_run()
	flow.transition(flow.Event.START)
	await _wait(0.2)
	_check(not main._hud._paws.visible, "paw bar hidden")

	# fall below the kill line: the run ends at once, like v1.0.0
	player.shield_time_left = 0.0
	player.velocity = Vector2(0.0, 600.0)
	player.global_position.y = main._camera.kill_line() + 20.0
	await _wait(0.75)  # death slow-mo is 400 ms wall clock
	_check(flow.state == flow.State.GAME_OVER, "a fall ends the run at once (state %d)" % flow.state)
	_check(not main._revive_overlay.visible, "no revive offer")
	_check(lives.lives() == 5, "the lives pool is untouched (no life spent)")

	print("test_no_lives: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)