extends EffectComponent
## Ricochet Rune (passive, global): every wall bounce stacks next-hit damage on that
## ball; its next direct enemy hit consumes all stacks for bonus damage.

const Data = preload("res://scripts/combat/combat_data.gd")


func handles_event(event_id: String, _payload: Dictionary) -> bool:
	return event_id == "on_ball_bounce_wall"


func on_event(_event_id: String, payload: Dictionary) -> void:
	var rt = payload.get("runtime", null)
	if not (rt is Dictionary) or rt.is_empty():
		return
	var params: Dictionary = Data.EFFECT_PARAMS["ricochet_rune"]
	var li: int = level_index()
	var max_stacks: int = int(params.max_stacks[li])
	var state: Dictionary = rt.get("effect_state", {})
	var stacks: int = int(state.get("ricochet_stacks", 0))
	if stacks >= max_stacks:
		return
	stacks += 1
	state["ricochet_stacks"] = stacks
	rt["effect_state"] = state


func before_direct_hit(runtime: Dictionary, _enemy, info: Dictionary) -> void:
	if runtime == null or runtime.is_empty():
		return
	var state: Dictionary = runtime.get("effect_state", {})
	var stacks: int = int(state.get("ricochet_stacks", 0))
	if stacks <= 0:
		return
	var params: Dictionary = Data.EFFECT_PARAMS["ricochet_rune"]
	var li: int = level_index()
	var per_stack: float = float(params.per_stack[li])
	var bonus: float = float(stacks) * per_stack * power_scale() * float(combat.stats.passive_damage_mult)
	info["multiplier"] = float(info.get("multiplier", 1.0)) * (1.0 + bonus)
	info["ricochet_stacks"] = stacks
	if not info.has("tags"):
		info["tags"] = []
	if info["tags"] is Array and not info["tags"].has("ricochet"):
		info["tags"].append("ricochet")
	state["ricochet_stacks"] = 0
