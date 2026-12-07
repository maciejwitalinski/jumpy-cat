extends Node
## Autoload `Lives`: the player's LivesSystem plus its persistence. With regen on the base pool and its timer are
## saved in user://lives.cfg and survive restarts; otherwise every run starts with BASE_LIVES.

const SAVE_PATH: String = "user://lives.cfg"

signal changed(lives: int, unlocked: bool)

var system: LivesSystem = LivesSystem.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	system.regen_minutes = Platform.regen_minutes
	system.lives_changed.connect(func(n: int, unlocked: bool) -> void: changed.emit(n, unlocked))
	if Platform.lives_regen_enabled:
		_load()
		tick()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		save()


static func now() -> int:
	return int(Time.get_unix_time_from_system())


## Applies time regeneration (no-op without regen).
func tick() -> void:
	if Platform.lives_regen_enabled and system.regen(now()) > 0:
		save()


func lives() -> int:
	return system.lives


## Lives the next run would start with.
func pool() -> int:
	if not Platform.lives_regen_enabled:
		return LivesSystem.BASE_LIVES
	tick()
	return system.pool_lives()


func seconds_to_next_life() -> int:
	return system.seconds_to_next_life(now()) if Platform.lives_regen_enabled else 0


func start_run() -> void:
	system.start_run(pool())
	save()


func lose_life() -> bool:
	tick()  # at full lives this starts the regen timer now
	var left: bool = system.lose_life()
	save()
	return left


func can_unlock_extra() -> bool:
	return system.can_unlock_extra()


func unlock_extra() -> void:
	system.unlock_extra()
	save()


func can_revive() -> bool:
	return system.can_revive()


func revive() -> void:
	system.revive()
	save()


## Menu refill by rewarded ad (empty pool).
func refill() -> void:
	system.refill()
	save()


func save() -> void:
	if not Platform.lives_regen_enabled:
		return
	var config := ConfigFile.new()
	config.set_value("lives", "lives", system.pool_lives())
	config.set_value("lives", "last_regen_unix", system.last_tick_unix)
	config.save(SAVE_PATH)


func _load() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		system.lives = LivesSystem.BASE_LIVES
		system.last_tick_unix = now()
		return
	system.lives = clampi(int(config.get_value("lives", "lives", LivesSystem.BASE_LIVES)), 0, LivesSystem.BASE_LIVES)
	system.last_tick_unix = int(config.get_value("lives", "last_regen_unix", now()))
