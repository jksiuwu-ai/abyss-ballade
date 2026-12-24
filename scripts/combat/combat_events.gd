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
]

var _rng := RandomNumberGenerator.new()
var _handlers: Dictionary = {}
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


func trigger(event_id: String, payload: Dictionary = {}) -> void:
	var data: Dictionary = payload.duplicate(false)
	data["event_id"] = event_id
	triggered.emit(event_id, data)
	if not _handlers.has(event_id):
		return
	var handlers: Dictionary = _handlers[event_id].duplicate()
	for key in handlers.keys():
		var cb = handlers[key]
		if cb is Callable and cb.is_valid():
			var arg_count: int = cb.get_argument_count()
			if arg_count >= 1:
				cb.call(data)
			else:
				cb.call()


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
	}
	var forced_crit = params.get("is_critical", null)
	if forced_crit is bool:
		info["is_critical"] = forced_crit
	elif allow_random_crits:
		var chance: float = float(params.get("crit_chance", 0.0))
		if chance > 0.0 and _rng.randf() < clampf(chance, 0.0, 1.0):
			info["is_critical"] = true
	return info
