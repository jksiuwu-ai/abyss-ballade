class_name StageDefinition
extends RefCounted
## Data object for one of the three continuous run segments.
## Every tunable used by StageDirector lives here (built from CombatData.RUN_TUNING +
## CombatData.SEGMENT_DEFS) so balance changes never need to be spread across scripts.

var index: int = 0
var id: String = ""
var title: String = ""
var subtitle: String = ""
var color: Color = Color.WHITE

# Core stage knobs (the values requested by the three-segment design).
var segment_duration: float = 180.0
var arena_width_multiplier: float = 1.0
var camera_zoom: float = 1.0
var max_alive_enemies: int = 24
var enemy_hp_multiplier: float = 1.0
var enemy_damage_multiplier: float = 1.0
var enemy_speed_multiplier: float = 1.0
var elite_chance: float = 0.02

# Continuous spawn director knobs.
var enemy_pool: Array = []
var spawn_interval_start: float = 1.5
var spawn_interval_end: float = 0.8
var spawn_budget_per_sec: float = 1.0
var spawn_budget_cap: float = 4.0
var spawn_group_max: int = 2
var spawn_first_delay: float = 0.8
var spawn_z: float = -14.35
var special_formation_interval: float = 0.0
var special_formation_count: int = 5
var kill_progress_bonus: float = 0.0025
var max_kill_progress_bonus: float = 0.15

# Elite variants (reuse existing models; stats/name/bar colour only, no body changes).
var elite_hp_multiplier: float = 1.75
var elite_damage_multiplier: float = 1.25
var elite_speed_multiplier: float = 1.08

# Boss/transition knobs.
var boss: Dictionary = {}
var boss_spawn_z: float = -13.6
var boss_warning_duration: float = 2.2
var miniboss_spawn_rate_multiplier: float = 0.5
var miniboss_max_alive: int = 10

# Final boss push / pressure knobs (used by segment index 2).
var boss_push_speed: float = 0.44
var boss_push_limit_z: float = 3.4
var boss_pressure_clearance: float = 2.15
var boss_pressure_grace: float = 1.2
var boss_pressure_tick_interval: float = 0.7
var boss_pressure_tick_damage: float = 7.0
var boss_track_speed: float = 0.32

# Arena expansion transition knobs.
var expand_duration: float = 2.0
var respite_duration: float = 2.2


static func from_dict(raw: Dictionary, tuning: Dictionary, stage_index: int) -> StageDefinition:
	var d := StageDefinition.new()
	d.index = stage_index
	d.id = "segment_%d" % (stage_index + 1)
	d.title = str(raw.get("title", "第 %d 區段" % (stage_index + 1)))
	d.subtitle = str(raw.get("subtitle", ""))
	d.color = raw.get("color", Color.WHITE)
	d.enemy_pool = raw.get("enemy_pool", []).duplicate(true)
	d.boss = raw.get("boss", {}).duplicate(true)

	d.segment_duration = _arr_f(tuning, "segment_durations", stage_index, 180.0)
	d.arena_width_multiplier = _arr_f(tuning, "arena_width_multipliers", stage_index, 1.0)
	d.camera_zoom = _arr_f(tuning, "camera_zooms", stage_index, 1.0)
	d.max_alive_enemies = int(_arr_f(tuning, "max_alive_enemies", stage_index, 24.0))
	d.enemy_hp_multiplier = _arr_f(tuning, "enemy_hp_multipliers", stage_index, 1.0)
	d.enemy_damage_multiplier = _arr_f(tuning, "enemy_damage_multipliers", stage_index, 1.0)
	d.enemy_speed_multiplier = _arr_f(tuning, "enemy_speed_multipliers", stage_index, 1.0)
	d.elite_chance = _arr_f(tuning, "elite_chances", stage_index, 0.02)

	d.spawn_interval_start = _arr_f(tuning, "spawn_interval_start", stage_index, 1.5)
	d.spawn_interval_end = _arr_f(tuning, "spawn_interval_end", stage_index, 0.8)
	d.spawn_budget_per_sec = _arr_f(tuning, "spawn_budget_per_sec", stage_index, 1.0)
	d.spawn_budget_cap = _arr_f(tuning, "spawn_budget_cap", stage_index, 4.0)
	d.spawn_group_max = int(_arr_f(tuning, "spawn_group_max", stage_index, 2.0))
	d.spawn_first_delay = _arr_f(tuning, "spawn_first_delay", stage_index, 0.8)
	d.spawn_z = float(tuning.get("spawn_z", -14.35))
	d.special_formation_interval = _arr_f(tuning, "special_formation_interval", stage_index, 0.0)
	d.special_formation_count = int(tuning.get("special_formation_count", 5))
	d.kill_progress_bonus = float(tuning.get("kill_progress_bonus", 0.0025))
	d.max_kill_progress_bonus = float(tuning.get("max_kill_progress_bonus", 0.15))

	d.elite_hp_multiplier = float(tuning.get("elite_hp_multiplier", 1.75))
	d.elite_damage_multiplier = float(tuning.get("elite_damage_multiplier", 1.25))
	d.elite_speed_multiplier = float(tuning.get("elite_speed_multiplier", 1.08))

	d.boss_spawn_z = float(tuning.get("boss_spawn_z", -13.6))
	d.boss_warning_duration = float(tuning.get("boss_warning_duration", 2.2))
	d.miniboss_spawn_rate_multiplier = float(tuning.get("miniboss_spawn_rate_multiplier", 0.5))
	d.miniboss_max_alive = int(_arr_f(tuning, "miniboss_max_alive", stage_index, 10.0))

	d.boss_push_speed = float(tuning.get("boss_push_speed", 0.44))
	d.boss_push_limit_z = float(tuning.get("boss_push_limit_z", 3.4))
	d.boss_pressure_clearance = float(tuning.get("boss_pressure_clearance", 2.15))
	d.boss_pressure_grace = float(tuning.get("boss_pressure_grace", 1.2))
	d.boss_pressure_tick_interval = float(tuning.get("boss_pressure_tick_interval", 0.7))
	d.boss_pressure_tick_damage = float(tuning.get("boss_pressure_tick_damage", 7.0))
	d.boss_track_speed = float(tuning.get("boss_track_speed", 0.32))

	d.expand_duration = float(tuning.get("expand_duration", 2.0))
	d.respite_duration = float(tuning.get("respite_duration", 2.2))
	return d


static func _arr_f(tuning: Dictionary, key: String, idx: int, fallback: float) -> float:
	var arr = tuning.get(key, [])
	if arr is Array and not arr.is_empty():
		return float(arr[clampi(idx, 0, arr.size() - 1)])
	return fallback


## Public helper for tools/tests that want plain dictionary inspection.
func to_dict() -> Dictionary:
	return {
		"index": index, "id": id, "title": title, "subtitle": subtitle, "color": color,
		"segment_duration": segment_duration, "arena_width_multiplier": arena_width_multiplier,
		"camera_zoom": camera_zoom, "max_alive_enemies": max_alive_enemies,
		"enemy_hp_multiplier": enemy_hp_multiplier, "enemy_damage_multiplier": enemy_damage_multiplier,
		"enemy_speed_multiplier": enemy_speed_multiplier, "elite_chance": elite_chance,
		"enemy_pool": enemy_pool.duplicate(true), "boss": boss.duplicate(true),
		"boss_push_speed": boss_push_speed, "boss_push_limit_z": boss_push_limit_z,
		"boss_warning_duration": boss_warning_duration,
		"expand_duration": expand_duration, "respite_duration": respite_duration,
	}
