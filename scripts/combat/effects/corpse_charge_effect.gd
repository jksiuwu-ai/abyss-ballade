extends EffectComponent
## Corpse Charge (passive, global): every enemy killed detonates, damaging nearby foes.

const Data = preload("res://scripts/combat/combat_data.gd")
const Fx = preload("res://scripts/combat/fx.gd")


func handles_event(event_id: String, _payload: Dictionary) -> bool:
	return event_id == "on_enemy_killed"


func on_event(_event_id: String, payload: Dictionary) -> void:
	var dead = payload.get("enemy", null)
	if dead == null or not is_instance_valid(dead):
		return
	var params: Dictionary = Data.EFFECT_PARAMS["corpse_charge"]
	var li: int = level_index()
	var stats = combat.stats
	var ps: float = power_scale()
	var radius: float = float(params.radius[li]) * (1.0 + (ps - 1.0) * 0.25) * float(stats.aoe_radius_mult)
	var center := Vector2(float(dead.position.x), float(dead.position.z))
	var mult: float = float(params.damage[li]) * ps * float(stats.passive_damage_mult) * float(stats.aoe_damage_mult)
	var color: Color = dead.body_color if dead.get("body_color") != null else Color("#ff6b81")

	Fx.burst(combat.effects_root, Vector3(center.x, 0.85, center.y), color, 10, 3.0, 0.3, 0.42, -3.0, "spark")
	Fx.ring_pulse(combat.effects_root, Vector3(center.x, 0.06, center.y), color, radius, 0.34, 0.2, 0.85)
	combat._sfx("kill", 0.82)

	for other in combat.get_enemies().duplicate():
		if other == null or not is_instance_valid(other) or other.is_dead or other == dead:
			continue
		var op := Vector2(float(other.position.x), float(other.position.z))
		var d: float = op.distance_to(center)
		if d > radius + float(other.radius) * 0.4:
			continue
		var dir: Vector2 = (op - center).normalized() if d > 0.01 else Vector2(0, 1)
		var info: Dictionary = combat.events.make_damage({
			"source": "corpse_charge", "source_uid": owner_uid,
			"base_damage": float(stats.base_damage), "multiplier": mult,
			"is_critical": false, "tags": ["passive", "corpse_charge", "aoe"],
			"status_effects": [], "aoe_radius": radius,
			"knockback": dir * 1.5, "origin": center,
		})
		combat.effect_damage(other, info, color.lightened(0.25), 2, 0.5)
