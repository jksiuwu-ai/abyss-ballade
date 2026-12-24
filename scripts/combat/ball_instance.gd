class_name BallInstance
extends RefCounted
## An owned ball in a special slot: level, fuse/evolve flags, and its effect list.
## Phase 1 keeps effects empty; Phase 2 fills effects from the definition.

var uid: int = -1
var definition: BallDefinition = null
var level: int = 1
var fused: bool = false
var evolved: bool = false
var effects: Array = []


func _init(p_uid: int = -1, p_definition: BallDefinition = null, p_level: int = 1) -> void:
	uid = p_uid
	definition = p_definition
	level = p_level
	if definition != null:
		effects = definition.effects.duplicate(true)


func ball_id() -> String:
	return definition.id if definition != null else ""


func display_name() -> String:
	return definition.display_name if definition != null else "UNKNOWN"


func get_damage_multiplier() -> float:
	if definition == null:
		return 1.0
	return definition.damage_multiplier_for(level)


func get_speed_multiplier() -> float:
	return definition.speed_mult if definition != null else 1.0


func is_max_level() -> bool:
	if definition == null:
		return true
	return level >= definition.max_level
