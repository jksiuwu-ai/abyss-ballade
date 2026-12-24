class_name BallInstance
extends RefCounted
## An owned ball in a special slot: level, fusion/evolution flags and effect list.

const Data = preload("res://scripts/combat/combat_data.gd")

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
		if definition.is_fusion:
			fused = true


func ball_id() -> String:
	return definition.id if definition != null else ""


func display_name() -> String:
	if definition == null:
		return "UNKNOWN"
	return definition.display_name + (" APEX" if evolved else "")


func get_damage_multiplier() -> float:
	if definition == null:
		return 1.0
	var m: float = definition.damage_multiplier_for(level)
	if evolved:
		m *= float(Data.EVOLVED_DAMAGE_MULT)
	return m


func get_speed_multiplier() -> float:
	var s: float = definition.speed_mult if definition != null else 1.0
	if evolved:
		s *= float(Data.EVOLVED_SPEED_MULT)
	return s


func get_reload_multiplier() -> float:
	return float(Data.EVOLVED_RELOAD_MULT) if evolved else 1.0


func is_fusion() -> bool:
	return definition != null and definition.is_fusion


func is_max_level() -> bool:
	if definition == null:
		return true
	return evolved or level >= definition.max_level
