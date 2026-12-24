class_name CombatEvents
extends RefCounted
## Central combat event bus + DamageInfo factory (Phase 1 trigger foundation).
## Phase 2 effect components subscribe here; ball.gd and enemy.gd never hardcode effects.

signal triggered(event_id: String, payload: Dictionary)

const EVENTS := [
	"on_ball_fired",
	"on_ball_hit_enemy",
	"on_ball_bounce_wall",
	"on_ball_caught",
	"on_ball_expired",
	"on_enemy_killed",
	"on_player_damaged",
	"on_level_up",
	"on_upgrade_chosen",
	"on_xp_collected",
	"on_brood_spawned",
	"on_run_started",
	"on_stage_state_changed",
	"on_segment_started",
	"on_segment_completed",
	"on_boss_warning",
	"on_boss_spawned",
	"on_miniboss_spawned",
	"on_miniboss_defeated",
	"on_arena_expand_started",
	"on_arena_expanded",
	"on_boss_respite_started",
	"on_heal_orb_dropped",
	"on_reactor_collected",
	"on_final_boss_spawned",
	"on_final_pressure_started",
	"on_stage_cleared",
	"on_enemy_spawned",
	"on_enemy_summon",
	"on_enemy_split",
	"on_enemy_attack",
	"on_enemy_projectile_fired",
	"on_enemy_projectile_hit",
	"on_boss_phase_changed",
	"on_game_speed_changed",
	"on_ball_fused",
	"on_ball_fissioned",
	"on_ball_evolved",
	"on_gold_collected",
	"on_material_collected",
	"on_heal_collected",
	"on_run_settled",
	"on_meta_purchased",
	"on_obstacle_bounce",
	"on_enemy_escaped",
	"on_layout_mode_changed",
	"on_scroll_debug_changed",
]

var _rng := RandomNumberGenerator.new()
var _handlers: Dictionary = {}
var _components: Array = []
var allow_random_crits: bool = true


func _init() -> void:
	_rng.randomize()


## Register an effect-component callback. `key` lets a component unregister itself later.
func register(event_id: String, callback: Callable, key: String = "") -> void:
	if not _handlers.has(event_id):
		_handlers[event_id] = {}
	_handlers[event_id][key if key != "" else str(callback.hash())] = callback


func unregister(event_id: String, key: String) -> void:
	if _handlers.has(event_id):
		_handlers[event_id].erase(key)


func clear_components() -> void:
	_components.clear()


func add_component(component) -> void:
	if component != null:
		_components.append(component)


func component_count() -> int:
	return _components.size()


func chance(probability: float) -> bool:
	return _rng.randf() < clampf(probability, 0.0, 1.0)


func random_range(from: float, to: float) -> float:
	return _rng.randf_range(from, to)


func random_int(from: int, to: int) -> int:
	return _rng.randi_range(from, to)


## Called by BallPool before applying a direct ball hit: components may adjust info.multiplier.
func apply_hit_modifiers(runtime: Dictionary, enemy, info: Dictionary) -> void:
	for comp in _components:
		if comp != null:
			comp.before_direct_hit(runtime, enemy, info)


## Called by Enemy for each status while it is active.
func tick_status(enemy, status_id: String, status: Dictionary, delta: float) -> void:
	for comp in _components.duplicate():
		if comp != null:
			comp.on_status_tick(enemy, status_id, status, delta)


func trigger(event_id: String, payload: Dictionary = {}) -> void:
	var data: Dictionary = payload.duplicate(false)
	data["event_id"] = event_id
	triggered.emit(event_id, data)
	if not _handlers.has(event_id):
		# still dispatch to components below
		pass
	else:
		var handlers: Dictionary = _handlers[event_id].duplicate()
		for key in handlers.keys():
			var cb = handlers[key]
			if cb is Callable and cb.is_valid():
				var arg_count: int = cb.get_argument_count()
				if arg_count >= 1:
					cb.call(data)
				else:
					cb.call()
	for comp in _components.duplicate():
		if comp == null:
			continue
		if comp.handles_event(event_id, data):
			comp.on_event(event_id, data)


## Unified DamageInfo builder. Required fields:
## source, base_damage, multiplier, is_critical, tags, status_effects, aoe_radius, knockback.
func make_damage(params: Dictionary) -> Dictionary:
	var tags: Array = []
	if params.has("tags"):
		for t in params.get("tags", []):
			tags.append(str(t))
	var statuses: Array = []
	if params.has("status_effects"):
		for st in params.get("status_effects", []):
			if st is Dictionary:
				statuses.append(st.duplicate(true))
	var kb = params.get("knockback", Vector2.ZERO)
	var kb_vec: Vector2 = kb if kb is Vector2 else Vector2.ZERO
	var info := {
		"source": str(params.get("source", "unknown")),
		"source_uid": int(params.get("source_uid", -1)),
		"base_damage": float(params.get("base_damage", 0.0)),
		"multiplier": float(params.get("multiplier", 1.0)),
		"is_critical": false,
		"tags": tags,
		"status_effects": statuses,
		"aoe_radius": float(params.get("aoe_radius", 0.0)),
		"knockback": kb_vec,
		"origin": params.get("origin", Vector2.ZERO),
		"ignore_invuln": bool(params.get("ignore_invuln", false)),
	}
	var forced_crit = params.get("is_critical", null)
	if forced_crit is bool:
		info["is_critical"] = forced_crit
	elif allow_random_crits:
		var chance: float = float(params.get("crit_chance", 0.0))
		if chance > 0.0 and _rng.randf() < clampf(chance, 0.0, 1.0):
			info["is_critical"] = true
	return info
