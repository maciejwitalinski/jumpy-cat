class_name ScoreSystem
extends RefCounted

const FLOOR_POINTS: int = 100
const COMBO_POINTS_PER_COMBO: int = 50

signal floor_changed(highest_floor: int)
signal score_changed(score: int)

var highest_floor: int = 0
var combo_pts: int = 0
var combo_max: int = 0


func on_floor_reached(floor_number: int) -> void:
	if floor_number <= highest_floor:
		return
	highest_floor = floor_number
	floor_changed.emit(highest_floor)
	score_changed.emit(total())


func on_combo_landing(combo: int) -> void:
	combo_pts += COMBO_POINTS_PER_COMBO * combo
	combo_max = maxi(combo_max, combo)
	score_changed.emit(total())


func total() -> int:
	# floor 1 is the ground the cat starts on: points are only paid for the floors above it
	return maxi(highest_floor - 1, 0) * FLOOR_POINTS + combo_pts


func reset() -> void:
	highest_floor = 0
	combo_pts = 0
	combo_max = 0
