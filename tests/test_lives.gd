extends SceneTree
## Headless checks for LivesSystem and the respawn cost at high floors.
## Run: tools/godot --headless --path . --script tests/test_lives.gd   (exit code 0 = all passed)

var _failures: int = 0


func _init() -> void:
	_test_lose_and_revive()
	_test_unlock()
	_test_regen()
	_test_jump_to_floor_cost()
	print("test_lives: %s" % ("OK" if _failures == 0 else "%d FAILED" % _failures))
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, what: String) -> void:
	if not cond:
		_failures += 1
		printerr("FAIL: " + what)


func _test_lose_and_revive() -> void:
	var l := LivesSystem.new()
	l.start_run(5)
	for i in 4:
		_check(l.lose_life(), "life %d left" % i)
	_check(not l.lose_life(), "last life gone")
	_check(l.lives == 0, "0 lives")
	_check(l.can_revive(), "first revive allowed")
	l.revive()
	_check(l.lives == LivesSystem.REVIVE_LIVES, "revive gives 5")
	for i in 5:
		l.lose_life()
	_check(not l.can_revive(), "only one revive per run")
	l.start_run(5)
	_check(l.revives_used == 0 and l.lives == 5, "new run resets revives")
	l.start_run(12)
	_check(l.lives == LivesSystem.BASE_LIVES, "start_run clamps to base")


func _test_unlock() -> void:
	var l := LivesSystem.new()
	l.start_run(5)
	_check(l.can_unlock_extra(), "padlock at 5")
	l.unlock_extra()
	_check(l.lives == 9 and l.unlocked_extra, "unlock -> 9")
	_check(not l.can_unlock_extra(), "padlock gone after unlock")
	_check(l.pool_lives() == 5, "extras do not carry over")
	l.start_run(5)
	l.lose_life()
	_check(not l.can_unlock_extra(), "no padlock below 5")
	l.unlock_extra()
	_check(l.lives == 4, "unlock ignored below 5")


func _test_regen() -> void:
	var l := LivesSystem.new()
	l.regen_minutes = 15
	var t0: int = 1_000_000
	l.lives = 5
	l.regen(t0)
	_check(l.last_tick_unix == t0, "full pool: timer parked at now")
	l.lives = 2
	_check(l.regen(t0 + 14 * 60) == 0, "nothing before 15 min")
	_check(l.seconds_to_next_life(t0 + 14 * 60) == 60, "60 s to next life")
	_check(l.regen(t0 + 15 * 60) == 1 and l.lives == 3, "+1 after 15 min")
	_check(l.last_tick_unix == t0 + 15 * 60, "timer carries the remainder")
	_check(l.regen(t0 + 40 * 60) == 1 and l.lives == 4, "+1 at 30 min (40 min elapsed)")
	_check(l.seconds_to_next_life(t0 + 40 * 60) == 5 * 60, "remainder kept: 5 min left")
	_check(l.regen(t0 + 10 * 3600) == 1 and l.lives == 5, "never above base")
	_check(l.seconds_to_next_life(t0 + 10 * 3600) == 0, "full: no timer")
	l.lives = 1
	l.last_tick_unix = t0 + 20000
	_check(l.regen(t0) == 0 and l.last_tick_unix == t0, "clock rollback: no lives, timer reset")
	_check(l.seconds_to_next_life(t0) == 15 * 60, "rollback: full period left")


func _test_jump_to_floor_cost() -> void:
	var gen := TowerGenerator.new()
	gen.inner_left = 32.0
	gen.inner_right = 608.0
	var start: int = Time.get_ticks_usec()
	gen.setup(12345)
	for i in 1501:
		gen.next_floor()
	var ms: float = float(Time.get_ticks_usec() - start) / 1000.0
	print("replaying 1501 floors: %.1f ms" % ms)
	_check(ms < 50.0, "respawn at floor 1501 replays the seed in < 50 ms (took %.1f)" % ms)
