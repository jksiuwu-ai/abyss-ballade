extends EffectComponent
## Venom: own direct hits apply/refresh Poison (max 5 stacks, 6s). Ticks once per second.

const Data = preload("res://scripts/combat/combat_data.gd")


func handles_event(event_id: String, payload: Dictionary) -> bool:
	return event_id == "on_ball_hit_enemy" and _is_own_direct_hit(payload)


func on_event(_event_id: String, payload: Dictionary) -> void:
	var enemy = payload.get("enemy", null)
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead:
		return
	var params: Dictionary = Data.EFFECT_PARAMS["venom"]
	var li: int = level_index()
	var ps: float = power_scale()
	var max_stacks: int = int(params["max_stacks"])
	var st: Dictionary = enemy.get_status("venom")
	var cur: int = int(st.get("stacks", 0)) if not st.is_empty() else 0
	var add: int = mini(1, maxi(0, max_stacks - cur))
	enemy.add_status("venom", add, float(params.duration), {
		"dps_mult": float(params.dps[li]) * ps,
		"tick_interval": float(params.tick),
	})


func on_status_tick(enemy, status_id: String, status: Dictionary, delta: float) -> void:
	if status_id != "venom":
		return
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead:
		return
	var interval: float = float(status.get("data", {}).get("tick_interval", 1.0))
	if interval <= 0.0:
		interval = 1.0
	var acc: float = float(status.get("tick_timer", 0.0)) + delta
	var guard: int = 0
	while acc >= interval and guard < 4:
		guard += 1
		acc -= interval
		if not is_instance_valid(enemy) or enemy.is_dead:
			break
		var params: Dictionary = Data.EFFECT_PARAMS["venom"]
		var li: int = level_index()
		var dps_mult: float = float(status.get("data", {}).get("dps_mult", float(params.dps[li]) * power_scale()))
		var mult: float = float(status.get("stacks", 1)) * dps_mult * float(combat.stats.status_damage_mult)
		var info: Dictionary = combat.events.make_damage({
			"source": "venom", "source_uid": owner_uid,
			"base_damage": float(combat.stats.base_damage), "multiplier": mult,
			"is_critical": false, "tags": ["status", "poison", "venom", "dot"],
			"status_effects": [], "aoe_radius": 0.0, "knockback": Vector2.ZERO,
			"origin": Vector2(float(enemy.position.x), float(enemy.position.z)),
		})
		combat.effect_damage(enemy, info, Color("#d38bff"), 1, 0.45)
	status["tick_timer"] = acc
