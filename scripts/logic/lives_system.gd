class_name LivesSystem
extends RefCounted
## Lives of one player: the per-run count (0..MAX_LIVES), the padlock unlock (+4 by rewarded ad), the single
## revive per run and the optional time regeneration of the base pool. Pure logic: time is passed in, no nodes.

const BASE_LIVES: int = 5
const MAX_LIVES: int = 9
const REVIVE_LIVES: int = 5
const MAX_REVIVES_PER_RUN: int = 1
const REGEN_MINUTES: int = 15
const SHIELD_SECONDS: float = 10.0

signal lives_changed(lives: int, unlocked: bool)
signal out_of_lives

var lives: int = BASE_LIVES
var unlocked_extra: bool = false
var revives_used: int = 0
## Unix time the regen timer counts from (only meaningful while lives < BASE_LIVES).
var last_tick_unix: int = 0
var regen_minutes: int = REGEN_MINUTES


func start_run(initial_lives: int) -> void:
	lives = clampi(initial_lives, 0, BASE_LIVES)
	unlocked_extra = false
	revives_used = 0
	lives_changed.emit(lives, unlocked_extra)


## Returns true while lives are left (respawn), false when the last one is gone.
func lose_life() -> bool:
	lives = maxi(lives - 1, 0)
	lives_changed.emit(lives, unlocked_extra)
	if lives == 0:
		out_of_lives.emit()
		return false
	return true


func can_unlock_extra() -> bool:
	return lives == BASE_LIVES and not unlocked_extra


func unlock_extra() -> void:
	if not can_unlock_extra():
		return
	lives = MAX_LIVES
	unlocked_extra = true
	lives_changed.emit(lives, unlocked_extra)


func can_revive() -> bool:
	return lives == 0 and revives_used < MAX_REVIVES_PER_RUN


func revive() -> void:
	if not can_revive():
		return
	lives = REVIVE_LIVES
	revives_used += 1
	lives_changed.emit(lives, unlocked_extra)


## Refill of an empty pool outside a run (menu, rewarded ad).
func refill() -> void:
	lives = maxi(lives, BASE_LIVES)
	lives_changed.emit(lives, unlocked_extra)


## Pool kept between runs: the extra lives 6..9 never carry over.
func pool_lives() -> int:
	return mini(lives, BASE_LIVES)


## Adds the lives regenerated since `last_tick_unix` (never above BASE_LIVES). Returns the number gained.
func regen(now_unix: int) -> int:
	var period: int = maxi(regen_minutes, 1) * 60
	if now_unix < last_tick_unix:
		last_tick_unix = now_unix  # clock rolled back: no free lives, no negative timer
		return 0
	if lives >= BASE_LIVES:
		last_tick_unix = now_unix  # full: the timer does not run
		return 0
	var gained: int = mini((now_unix - last_tick_unix) / period, BASE_LIVES - lives)
	if gained <= 0:
		return 0
	lives += gained
	last_tick_unix = now_unix if lives >= BASE_LIVES else last_tick_unix + gained * period
	lives_changed.emit(lives, unlocked_extra)
	return gained


## Seconds until the next regenerated life, 0 when the pool is full.
func seconds_to_next_life(now_unix: int) -> int:
	if lives >= BASE_LIVES:
		return 0
	var period: int = maxi(regen_minutes, 1) * 60
	return clampi(period - (now_unix - last_tick_unix), 0, period)
