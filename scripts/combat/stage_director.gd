class_name StageDirector
extends RefCounted
## Owns the stage catalog lookup and spawn queue generation for the current run.
## CombatScene remains the thin facade exposing wave_* fields for HUD/tools/tests.

const Data = preload("res://scripts/combat/combat_data.gd")
const Formation = preload("res://scripts/combat/formation_spawner.gd")

var combat = null
var stage_index: int = 0


func reset_run(combat_ref) -> void:
	combat = combat_ref
	stage_index = 0


func stage_count() -> int:
	return Data.stage_count()


func stage_def(index: int) -> Dictionary:
	return Data.stage_def(index)


func arena_half_width(index: int) -> float:
	return float(stage_def(index).get("arena_half_width", Data.BASE_LANE_HALF_WIDTH))


func camera_zoom(index: int) -> float:
	return float(stage_def(index).get("camera_zoom", 1.0))


func is_boss_stage(index: int) -> bool:
	return bool(stage_def(index).get("boss", false))


func build_spawn_queue(index: int) -> Array:
	var def: Dictionary = stage_def(index)
	var lane_half: float = float(def.get("arena_half_width", Data.BASE_LANE_HALF_WIDTH))
	return Formation.expand_stage(def, lane_half)


func on_stage_started(index: int) -> void:
	stage_index = clampi(index, 0, stage_count() - 1)
