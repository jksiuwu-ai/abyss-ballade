class_name PassiveInstance
extends RefCounted
## Owned passive relic in one of the 4 passive slots.

var uid: int = -1
var definition: PassiveDefinition = null
var level: int = 1


func _init(p_uid: int = -1, p_definition: PassiveDefinition = null, p_level: int = 1) -> void:
	uid = p_uid
	definition = p_definition
	level = p_level


func passive_id() -> String:
	return definition.id if definition != null else ""


func display_name() -> String:
	return definition.display_name if definition != null else "UNKNOWN"


func is_max_level() -> bool:
	if definition == null:
		return true
	return level >= definition.max_level
