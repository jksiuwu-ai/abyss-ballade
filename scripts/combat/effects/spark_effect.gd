extends EffectComponent
## Spark: own direct hits chain to nearby foes within range, diminishing per jump.
## Uses CombatData.EFFECT_PARAMS["chain"]; chain hits are splash (never re-chain).

const Data = preload("res://scripts/combat/combat_data.gd")
const Fx = preload("res://scripts/combat/fx.gd")


func handles_event(event_id: String, payload: Dictionary) -> bool:
	return event_id == "on_ball_hit_enemy" and _is_own_direct_hit(payload)


func on_event(_event_id: String, payload: Dictionary) -> void:
	var hit_enemy = payload.get("enemy", null)
	if hit_enemy == null or not is_instance_valid(hit_enemy):
		return
	var params: Dictionary = Data.EFFECT_PARAMS["chain"]
	var li: int = level_index()
	var ps: float = power_scale()
	var jumps: int = int(params.jumps[li])
	var jump_range: float = float(params.range[li]) * (1.0 + (ps - 1.0) * 0.25)
	var falloff: float = float(params.falloff)
	var hit_mult: float = float(payload.get("damage_info", {}).get("multiplier", 1.0))
	var primary_hp := Vector2(float(hit_enemy.position.x), float(hit_enemy.position.z))
	var source_uid: int = int(payload.get("source_uid", owner_uid))

	# Candidate list: living enemies in range of the struck enemy, nearest first.
	var candidates: Array = []
	for other in combat.get_enemies():
		if other == null or not is_instance_valid(other) or other.is_dead or other == hit_enemy:
			continue
		var op := Vector2(float(other.position.x), float(other.position.z))
		var d: float = op.distance_to(primary_hp)
		if d <= jump_range + float(other.radius) * 0.35:
			candidates.append({"enemy": other, "dist": d})
	candidates.sort_custom(func(a, b): return float(a.dist) < float(b.dist))
	var count: int = mini(jumps, candidates.size())
	for i in count:
		var target = candidates[i].enemy
		if target == null or not is_instance_valid(target) or target.is_dead:
			continue
		var tp := Vector2(float(target.position.x), float(target.position.z))
		var dir: Vector2 = (tp - primary_hp).normalized() if tp.distance_squared_to(primary_hp) > 0.0001 else Vector2(0, 1)
		var mult: float = hit_mult * float(params.damage[li]) * ps * pow(falloff, float(i))
		var info: Dictionary = combat.events.make_damage({
			"source": "spark_chain", "source_uid": source_uid,
			"base_damage": float(combat.stats.base_damage), "multiplier": mult,
			"is_critical": false, "tags": ["ball", "special", "shock", "chain", "splash"],
			"status_effects": [], "aoe_radius": 0.0, "knockback": dir * 0.7,
			"origin": primary_hp,
		})
		var from3 := Vector3(primary_hp.x, 0.95, primary_hp.y)
		var to3 := Vector3(tp.x, 0.95, tp.y)
		Fx.lightning(combat.effects_root, from3, to3, Color("#ffe24a"), 0.11, 0.24)
		Fx.burst(combat.effects_root, to3, Color("#fff2a0"), 6, 2.4, 0.26, 0.32, -3.0, "spark")
		var applied: float = combat.effect_damage(target, info, Color("#ffe680"), 2, 0.5)
		combat.events.trigger("on_ball_hit_enemy", {
			"kind": "special", "ball_id": "spark", "source": "spark",
			"level": int(payload.get("level", 1)), "slot_index": int(payload.get("slot_index", -1)),
			"source_uid": source_uid, "runtime": payload.get("runtime", {}),
			"enemy": target, "damage_info": info, "applied_damage": applied,
			"hit_position": to3, "normal": -dir, "direct": false, "splash": true, "chain": true,
		})
