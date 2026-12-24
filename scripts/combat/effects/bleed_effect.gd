extends EffectComponent
## Serrated: own hits add Bleed stacks. ANY direct ball hit on a Bleeding enemy
## triggers extra damage per existing Bleed stack (status damage scaling applies).

const Data = preload("res://scripts/combat/combat_data.gd")


func handles_event(event_id: String, payload: Dictionary) -> bool:
	return event_id == "on_ball_hit_enemy" and bool(payload.get("direct", false))


func on_event(_event_id: String, payload: Dictionary) -> void:
	var enemy = payload.get("enemy", null)
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead:
		return
	var params: Dictionary = Data.EFFECT_PARAMS["bleed"]
	var li: int = level_index()
	var ps: float = power_scale()
	var per_stack: float = float(params.per_stack[li]) * ps
	var max_stacks: int = int(ceil(float(params.max_stacks[li]) * ps))
	var stacks_add: int = int(ceil(float(params.stacks[li]) * ps))
	var duration: float = float(params.duration[li])
	var st: Dictionary = enemy.get_status("bleed")
	var existing: int = int(st.get("stacks", 0)) if not st.is_empty() else 0

	# 1) Extra bleed burst on any direct ball hit while stacks exist.
	if existing > 0:
		var extra_mult: float = per_stack * float(existing) * float(combat.stats.status_damage_mult)
		var info: Dictionary = combat.events.make_damage({
			"source": "bleed", "source_uid": owner_uid,
			"base_damage": float(combat.stats.base_damage), "multiplier": extra_mult,
			"is_critical": false, "tags": ["status", "bleed", "dot_trigger"],
			"status_effects": [], "aoe_radius": 0.0, "knockback": Vector2.ZERO,
			"origin": Vector2(float(enemy.position.x), float(enemy.position.z)),
		})
		combat.effect_damage(enemy, info, Color("#ff6b7a"), 1, 0.5)
		if not is_instance_valid(enemy) or enemy.is_dead:
			return
		st = enemy.get_status("bleed")
		existing = int(st.get("stacks", 0)) if not st.is_empty() else 0

	# 2) Only the ball(s) carrying this bleed effect add new stacks.
	if int(payload.get("source_uid", -1)) != owner_uid:
		return
	var new_total: int = mini(max_stacks, existing + stacks_add)
	var actual_add: int = maxi(0, new_total - existing)
	enemy.add_status("bleed", actual_add, duration, {"per_stack": per_stack})
