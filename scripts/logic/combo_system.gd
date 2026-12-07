class_name ComboSystem
extends RefCounted

const COMBO_CAP: int = 99
const JUMP_COMBO_CAP: int = 15
const JUMP_BONUS_PER_COMBO: float = 0.10
const SHAKE_MIN_COMBO: int = 5
const SHAKE_MIN_STRENGTH: float = 4.0
const SHAKE_MAX_STRENGTH: float = 14.0

var combo: int = 0


## Camera shake strength (px) for a combo landing: 0 below SHAKE_MIN_COMBO, then grows to SHAKE_MAX_STRENGTH at COMBO_CAP.
static func shake_strength(c: int) -> float:
	if c < SHAKE_MIN_COMBO:
		return 0.0
	var t: float = clampf(float(c - SHAKE_MIN_COMBO) / float(COMBO_CAP - SHAKE_MIN_COMBO), 0.0, 1.0)
	return lerpf(SHAKE_MIN_STRENGTH, SHAKE_MAX_STRENGTH, t)


func on_landing(floor_number: int, last_floor_number: int) -> bool:
	if last_floor_number <= 0:
		return false
	if floor_number > last_floor_number:
		combo = mini(combo + floor_number - last_floor_number, COMBO_CAP)
		return true
	if floor_number < last_floor_number:
		combo = 0
	return false


func jump_multiplier() -> float:
	return 1.0 + JUMP_BONUS_PER_COMBO * mini(combo, JUMP_COMBO_CAP)


func reset() -> void:
	combo = 0
