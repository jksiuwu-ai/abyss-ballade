extends EffectComponent
## Brood: own direct hits have a chance to loose a temporary small ball (pool-capped).

const Data = preload("res://scripts/combat/combat_data.gd")


func handles_event(event_id: String, payload: Dictionary) -> bool:
	return event_id == "on_ball_hit_enemy" and _is_own_direct_hit(payload)


func on_event(_event_id: String, payload: Dictionary) -> void:
	var enemy = payload.get("enemy", null)
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead:
		return
	var params: Dictionary = Data.EFFECT_PARAMS["brood"]
	var li: int = level_index()
	if not combat.events.chance(minf(0.95, float(params.chance[li]) * power_scale())):
		return
	if combat.ball_pool == null:
		return
	var rt: Dictionary = payload.get("runtime", {})
	var dir: Vector2 = rt.get("dir", Vector2(0, -1))
	if dir.length_squared() < 0.0001:
		dir = Vector2(0, -1)
	# Fan the spawn out either side of the parent ball's flight path.
	dir = dir.rotated(combat.events.random_range(-0.42, 0.42)).normalized()
	var hp = payload.get("hit_position", enemy.position)
	var origin := Vector2(float(hp.x), float(hp.z)) if hp is Vector3 else Vector2(float(enemy.position.x), float(enemy.position.z))
	var spawned: bool = combat.ball_pool.spawn_temp_ball(origin, dir, int(payload.get("source_uid", owner_uid)))
	if spawned:
		combat.events.trigger("on_brood_spawned", {"origin": origin, "owner_uid": owner_uid, "level": level})
