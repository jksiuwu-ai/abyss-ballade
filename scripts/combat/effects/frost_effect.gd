extends EffectComponent
## Frost: own direct hits have a chance to Freeze. Frozen enemies stop moving/attacking
## and take increased damage from every source while the status lasts.

const Data = preload("res://scripts/combat/combat_data.gd")
const Fx = preload("res://scripts/combat/fx.gd")


func handles_event(event_id: String, payload: Dictionary) -> bool:
	return event_id == "on_ball_hit_enemy" and _is_own_direct_hit(payload)


func on_event(_event_id: String, payload: Dictionary) -> void:
	var enemy = payload.get("enemy", null)
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead:
		return
	var params: Dictionary = Data.EFFECT_PARAMS["frost"]
	var li: int = level_index()
	var ps: float = power_scale()
	if not combat.events.chance(minf(0.90, float(params.chance[li]) * ps)):
		return
	var duration: float = float(params.duration[li]) * (1.0 + (ps - 1.0) * 0.5)
	if bool(enemy.is_boss):
		duration *= 0.5
	var bonus: float = float(params.bonus[li]) * ps
	var existing: Dictionary = enemy.get_status("frozen")
	if not existing.is_empty():
		bonus = maxf(bonus, float(existing.get("data", {}).get("bonus", 0.0)))
		duration = maxf(duration, float(existing.get("timer", 0.0)))
	enemy.add_status("frozen", 0, duration, {"bonus": bonus})
	var pos := Vector3(float(enemy.position.x), 0.7, float(enemy.position.z))
	Fx.burst(combat.effects_root, pos, Color("#bdf5ff"), 8, 2.2, 0.26, 0.4, -2.0, "spark")
	Fx.ring_pulse(combat.effects_root, Vector3(pos.x, 0.06, pos.z), Color("#7fe8ff"), 1.15, 0.32, 0.25, 0.75)
	combat._float(Vector3(pos.x, float(enemy.bar_height) + 0.6, pos.z), "FROZEN", Color("#9beeff"), 1, 0.6)
