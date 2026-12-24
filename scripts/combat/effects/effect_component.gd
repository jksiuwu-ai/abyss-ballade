class_name EffectComponent
extends RefCounted
## Small effect component base. Registered on CombatEvents either scoped to one
## BallInstance (owner_uid >= 0) or globally for passives (owner_uid = -1).
## Phase 4: evolved fusion orbs run components with evolved = true and scale
## effect potency through power_scale().

const GameData = preload("res://scripts/combat/combat_data.gd")

var combat = null
var owner_id: String = ""
var owner_uid: int = -1
var level: int = 1
var listen_global: bool = false
var evolved: bool = false


func setup(combat_ref, owner_id_ref: String, scope_uid: int, lvl: int, global: bool = false, evolved_flag: bool = false) -> void:
	combat = combat_ref
	owner_id = owner_id_ref
	owner_uid = scope_uid
	level = clampi(lvl, 1, 3)
	listen_global = global
	evolved = evolved_flag


func level_index() -> int:
	return clampi(level - 1, 0, 2)


func power_scale() -> float:
	if evolved:
		return float(GameData.EVOLVED_EFFECT_MULT)
	return 1.0


## Override: return true when this component wants `on_event` for this event/payload.
func handles_event(_event_id: String, _payload: Dictionary) -> bool:
	return false


func on_event(_event_id: String, _payload: Dictionary) -> void:
	pass


## Override: mutate DamageInfo before the primary ball hit is applied (e.g. Ricochet Rune).
func before_direct_hit(_runtime: Dictionary, _enemy, _info: Dictionary) -> void:
	pass


## Override: called by Enemy status ticking for every active status this enemy has.
func on_status_tick(_enemy, _status_id: String, _status: Dictionary, _delta: float) -> void:
	pass


## Helper: owns this hit? (primary direct hits from the ball that registered the component)
func _is_own_direct_hit(payload: Dictionary) -> bool:
	return bool(payload.get("direct", false)) and int(payload.get("source_uid", -9999)) == owner_uid
