extends EffectComponent
## Bomb: the direct hit detonates for AoE damage to nearby foes (excluding the
## primary target). BallPool only handles the generic consume + 3s cooldown.

const Data = preload("res://scripts/combat/combat_data.gd")
const Fx = preload("res://scripts/combat/fx.gd")


func handles_event(event_id: String, payload: Dictionary) -> bool:
	return event_id == "on_ball_hit_enemy" and _is_own_direct_hit(payload)


func on_event(_event_id: String, payload: Dictionary) -> void:
	var rt: Dictionary = payload.get("runtime", {})
	var state: Dictionary = rt.get("effect_state", {})
	if bool(state.get("bomb_detonated", false)):
		return
	state["bomb_detonated"] = true
	var primary = payload.get("enemy", null)
	var def: BallDefinition = rt.get("def", null)
	if def == null:
		return
	var hp = payload.get("hit_position", Vector3.ZERO)
	var hit_xz := Vector2(float(hp.x), float(hp.z)) if hp is Vector3 else Vector2.ZERO
	var params: Dictionary = Data.EFFECT_PARAMS["bomb"]
	var li: int = level_index()
	var ps: float = power_scale()
	var stats = combat.stats
	var radius: float = def.explosion_radius * float(params.radius[li]) * float(stats.aoe_radius_mult) * (1.0 + (ps - 1.0) * 0.35)
	var info_in: Dictionary = payload.get("damage_info", {})
	var hit_mult: float = float(info_in.get("multiplier", 1.0))
	var crit_mult: float = float(Data.CRIT_MULTIPLIER) if bool(info_in.get("is_critical", false)) else 1.0
	var burst_mult: float = hit_mult * crit_mult * float(params.damage[li]) * ps * float(stats.aoe_damage_mult)
	var dir_in: Vector2 = rt.get("dir", Vector2(0, -1))
	var src_uid: int = int(payload.get("source_uid", owner_uid))

	Fx.ring_pulse(combat.effects_root, Vector3(hit_xz.x, 0.06, hit_xz.y), def.ring_color, radius, 0.38, 0.2, 0.9)
	Fx.glow_flash(combat.effects_root, Vector3(hit_xz.x, 0.95, hit_xz.y), def.color, 2.0, 0.24, 0.4, 1.0, true)
	Fx.burst(combat.effects_root, Vector3(hit_xz.x, 0.8, hit_xz.y), def.color.lightened(0.15), 12, 3.2, 0.3, 0.4, -3.0, "spark")
	Fx.light_flash(combat.effects_root, Vector3(hit_xz.x, 0.5, hit_xz.y), def.light_color, 2.4, 5.0, 0.24)
	combat._sfx("kill_big", 1.28)
	combat.add_shake(0.09)

	for other in combat.get_enemies().duplicate():
		if other == null or not is_instance_valid(other) or other.is_dead or other == primary:
			continue
		var op := Vector2(float(other.position.x), float(other.position.z))
		var d: float = op.distance_to(hit_xz)
		if d > radius + float(other.radius) * 0.4:
			continue
		var odir: Vector2 = (op - hit_xz).normalized() if d > 0.01 else dir_in
		var info: Dictionary = combat.events.make_damage({
			"source": "bomb_burst", "source_uid": src_uid,
			"base_damage": float(stats.base_damage), "multiplier": burst_mult,
			"is_critical": false, "tags": ["ball", "special", "bomb", "aoe", "splash"],
			"status_effects": [], "aoe_radius": radius,
			"knockback": odir * (def.knockback * 0.65),
			"origin": hit_xz,
		})
		var sdmg: float = combat.effect_damage(other, info, def.color.lightened(0.2), 2, 0.5)
		Fx.burst(combat.effects_root, Vector3(op.x, 0.85, op.y), def.color, 5, 2.2, 0.26, 0.35, -2.0, "spark")
		combat.events.trigger("on_ball_hit_enemy", {
			"kind": str(payload.get("kind", "special")), "ball_id": def.id, "source": def.id,
			"level": int(payload.get("level", 1)), "slot_index": int(payload.get("slot_index", -1)),
			"source_uid": src_uid, "runtime": rt,
			"enemy": other, "damage_info": info, "applied_damage": sdmg,
			"hit_position": Vector3(op.x, 0.78, op.y), "normal": odir, "splash": true, "direct": false,
		})
		if other != null and is_instance_valid(other) and other.is_dead:
			continue
