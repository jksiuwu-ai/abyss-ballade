class_name StageDirector
extends RefCounted
## Owns the continuous three-segment run:
##   SEGMENT -> BOSS_WARNING -> MINIBOSS -> EXPANDING -> SEGMENT -> ... -> FINAL_BOSS -> VICTORY
## and the failure path to DEFEAT.
##
## One director controls progress, state, continuous enemy spawning, arena width and
## boss triggers. CombatScene only renders/executes what this state machine asks for.
## All tunables come from CombatData.RUN_TUNING / SEGMENT_DEFS via StageDefinition.

signal state_changed(from_state: String, to_state: String)
signal segment_changed(index: int)

const Data = preload("res://scripts/combat/combat_data.gd")
const Formation = preload("res://scripts/combat/formation_spawner.gd")
const GridLayout = preload("res://scripts/combat/grid_layout.gd")

const STATE_INACTIVE := "inactive"
const STATE_SEGMENT := "segment"
const STATE_BOSS_WARNING := "boss_warning"
const STATE_MINIBOSS := "miniboss"
const STATE_EXPANDING := "expanding"
const STATE_FINAL_BOSS := "final_boss"
const STATE_VICTORY := "victory"
const STATE_DEFEAT := "defeat"

const FORMATION_PATTERNS := ["line", "v", "pincer"]
## Arena-widening slow motion lasts only the first 60% of the 2.0s expansion
## (1.2s game-time, 40% shorter than the old full-duration slow-mo).
const PREBOSS_SLOW_PORTION := 0.6

var combat = null
var state: String = STATE_INACTIVE
var segment_index: int = 0
var definition: StageDefinition = null

# Current segment progress (time driven + capped kill bonus).
var progress: float = 0.0
var time_progress: float = 0.0
var kill_progress_bonus: float = 0.0
var segment_elapsed: float = 0.0
var total_run_time: float = 0.0
var _segment_completed_emitted: bool = false

# Arena width multiplier and live half-width.
var arena_multiplier: float = 1.0
var arena_half_width: float = Data.BASE_LANE_HALF_WIDTH

# Boss encounter state.
var boss_enemy = null
var boss_is_final: bool = false
var boss_spawned: bool = false
var boss_warning_elapsed: float = 0.0
var boss_warning_total: float = 0.0

# Arena expansion / respite transition.
var transition_elapsed: float = 0.0
var transition_duration: float = 0.0
var transition_expand_duration: float = 0.0
var transition_from_multiplier: float = 1.0
var transition_to_multiplier: float = 1.0
var transition_from_zoom: float = 1.0
var transition_to_zoom: float = 1.0
var _expand_finished_emitted: bool = false
var _preboss_expanding: bool = false

# Final-boss pressure.
var player_min_z: float = Data.PLAYER_ZONE_MIN_Z
var pressure_front_z: float = Data.PLAYER_ZONE_MIN_Z
var pressure_started: bool = false
var pressure_elapsed: float = 0.0
var pressure_tick_timer: float = 0.0

# Guaranteed Fusion Reactor drop from each defeated mini-boss.
var reactor_drop_pending: bool = false
var reactor_drop_ready_to_collect: bool = false
var reactor_drop_position: Vector2 = Vector2.ZERO
var reactor_source_segment: int = -1
var reactor_collect_count: int = 0

# Continuous spawn director.
var spawn_timer: float = 0.0
var spawn_budget: float = 0.0
var formation_timer: float = 0.0
var _formation_queue: Array[Dictionary] = []
var _formation_elapsed: float = 0.0
var _spawn_rng := RandomNumberGenerator.new()

## QA/tests can disable portal/burst FX when bulk-sampling spawn pools. Always true in play.
var spawn_fx_enabled: bool = true

## QA/tests that only want to exercise another subsystem can pause automatic StageDirector
## logic (it is always false in normal play and resets on every run).
var director_paused: bool = false

# Scrolling layout: when true, segment progress & spawning are driven by ScrollManager
# distance instead of wall-clock time; fixed mode leaves this false and is untouched.
var scroll_driven: bool = false
var _scroll_spawn_dist_timer: float = 0.0
var _scroll_formation_timer: float = 0.0
const SCROLL_SPECIAL_INTERVAL_DIST := [18.0, 16.0, 14.0]


func reset_run(combat_ref) -> void:
	combat = combat_ref
	state = STATE_INACTIVE
	segment_index = 0
	definition = Data.run_segment(0)
	progress = 0.0
	time_progress = 0.0
	kill_progress_bonus = 0.0
	segment_elapsed = 0.0
	total_run_time = 0.0
	_segment_completed_emitted = false
	arena_multiplier = 1.0
	arena_half_width = float(Data.BASE_LANE_HALF_WIDTH)
	boss_enemy = null
	boss_is_final = false
	boss_spawned = false
	boss_warning_elapsed = 0.0
	boss_warning_total = 0.0
	transition_elapsed = 0.0
	transition_duration = 0.0
	transition_expand_duration = 0.0
	transition_from_multiplier = 1.0
	transition_to_multiplier = 1.0
	transition_from_zoom = 1.0
	transition_to_zoom = 1.0
	_expand_finished_emitted = false
	_preboss_expanding = false
	_sync_expansion_slow_motion(false)
	player_min_z = float(Data.PLAYER_ZONE_MIN_Z)
	pressure_front_z = float(Data.PLAYER_ZONE_MIN_Z)
	pressure_started = false
	pressure_elapsed = 0.0
	pressure_tick_timer = 0.0
	reactor_drop_pending = false
	reactor_drop_ready_to_collect = false
	reactor_drop_position = Vector2.ZERO
	reactor_source_segment = -1
	reactor_collect_count = 0
	spawn_timer = 0.0
	spawn_budget = 0.0
	formation_timer = 0.0
	_formation_queue.clear()
	_formation_elapsed = 0.0
	_spawn_rng.seed = int(Data.STAGE_RNG_SEED)
	spawn_fx_enabled = true
	director_paused = false
	scroll_driven = false
	_scroll_spawn_dist_timer = 0.0
	_scroll_formation_timer = 0.0
	if _has_combat_method("clear_pressure_feedback"):
		combat.clear_pressure_feedback()
	if _has_combat_method("set_pressure_line"):
		combat.set_pressure_line(false, float(Data.PLAYER_ZONE_MIN_Z), 0.0, float(Data.BASE_LANE_HALF_WIDTH))


## Called by CombatScene.start_run after all managers have reset.
func start_run() -> void:
	_spawn_rng.seed = int(Data.STAGE_RNG_SEED)
	spawn_fx_enabled = true
	director_paused = false
	total_run_time = 0.0
	reactor_drop_pending = false
	reactor_drop_ready_to_collect = false
	reactor_collect_count = 0
	reactor_source_segment = -1
	_enter_segment(0, true)


# ---------------------------------------------------------------------------
# Queries for HUD / CombatScene / tests
# ---------------------------------------------------------------------------
func segment_number() -> int:
	return segment_index + 1


func segment_count() -> int:
	return Data.stage_count()


func is_boss_state() -> bool:
	return state == STATE_MINIBOSS or state == STATE_FINAL_BOSS


func is_final_boss_active() -> bool:
	return state == STATE_FINAL_BOSS


func is_preboss_expanding() -> bool:
	return _preboss_expanding


func _sync_expansion_slow_motion(active: bool) -> void:
	if _has_combat_method("_set_arena_expansion_slow_motion"):
		combat._set_arena_expansion_slow_motion(active)


func get_player_min_z() -> float:
	return player_min_z


func get_live_alive_cap() -> int:
	# Scrolling boss fights keep the normal spawner running, so report its real alive cap.
	if scroll_driven and (state == STATE_SEGMENT or state == STATE_BOSS_WARNING or state == STATE_MINIBOSS or state == STATE_FINAL_BOSS):
		return definition.max_alive_enemies
	if state == STATE_MINIBOSS:
		return mini(definition.max_alive_enemies, definition.miniboss_max_alive)
	if state == STATE_SEGMENT:
		return definition.max_alive_enemies
	return 0


func get_boss_name() -> String:
	if boss_enemy != null and is_instance_valid(boss_enemy) and boss_enemy.definition != null:
		return str(boss_enemy.definition.display_name)
	if definition != null:
		return str(definition.boss.get("name", "首領"))
	return "首領"


func get_warning_time_left() -> float:
	if state != STATE_BOSS_WARNING:
		return 0.0
	return maxf(0.0, boss_warning_total - boss_warning_elapsed)


func get_transition_time_left() -> float:
	if state != STATE_EXPANDING:
		return 0.0
	return maxf(0.0, transition_duration - transition_elapsed)


func get_boss_push_ratio() -> float:
	if definition == null or boss_enemy == null or not is_instance_valid(boss_enemy):
		return 0.0
	var span: float = maxf(0.001, definition.boss_push_limit_z - definition.boss_spawn_z)
	return clampf((float(boss_enemy.position.z) - definition.boss_spawn_z) / span, 0.0, 1.0)


func set_director_paused(paused: bool) -> void:
	director_paused = paused


## Runtime layout switch (F7): maps progress both ways and converts pending spawn timers.
func set_scroll_driven(enabled: bool, normalized_progress: float = 0.0) -> void:
	scroll_driven = enabled
	# F7 layout switch: fixed mode restores Data bounds; scroll mode restores the live
	# battlefield bounds. Final-boss pressure keeps its live front across the switch.
	if state != STATE_FINAL_BOSS:
		player_min_z = _player_bound_min_z()
		pressure_front_z = player_min_z
	if combat == null or not _has_combat_method("get_scroll_manager"):
		return
	var sm = combat.get_scroll_manager()
	if sm == null or definition == null:
		return
	var p: float = clampf(normalized_progress, 0.0, 1.0)
	var speed: float = maxf(0.05, float(sm.scroll_speed))
	var idx: int = clampi(segment_index, 0, SCROLL_SPECIAL_INTERVAL_DIST.size() - 1)
	if state == STATE_SEGMENT:
		if enabled:
			sm.sync_progress(p)
			_scroll_spawn_dist_timer = maxf(0.0, spawn_timer) * speed
			_scroll_formation_timer = float(SCROLL_SPECIAL_INTERVAL_DIST[idx]) * 0.5
			_clear_formation_queue()
			_formation_elapsed = 0.0
			time_progress = p
			progress = p
			kill_progress_bonus = 0.0
		else:
			time_progress = p
			segment_elapsed = p * definition.segment_duration
			progress = minf(1.0, time_progress + kill_progress_bonus)
			spawn_timer = clampf(_scroll_spawn_dist_timer / speed, 0.0, definition.spawn_first_delay)
			if definition.special_formation_interval > 0.0:
				formation_timer = clampf(_scroll_formation_timer / speed, 0.2, definition.special_formation_interval)
			_clear_formation_queue()
			_formation_elapsed = 0.0


func room_description() -> String:
	return "segment=%d state=%s progress=%.3f half=%.3f mult=%.3f boss=%s" % [
		segment_index + 1, state, progress, arena_half_width, arena_multiplier, get_boss_name(),
	]


# ---------------------------------------------------------------------------
# Main update (called from CombatScene._process only while playing/unpaused)
# ---------------------------------------------------------------------------
func update(delta: float) -> void:
	if combat == null or not is_instance_valid(combat):
		return
	if str(combat.state) != "playing":
		return
	if director_paused or delta <= 0.0:
		return
	if _is_gameplay_paused():
		return

	total_run_time += delta

	# Deferred guaranteed reactor pickup (after the expansion transition).
	if reactor_drop_ready_to_collect:
		_try_collect_reactor_drop()

	match state:
		STATE_SEGMENT:
			_update_segment(delta)
		STATE_BOSS_WARNING:
			_update_boss_warning(delta)
		STATE_MINIBOSS:
			_update_miniboss(delta)
		STATE_EXPANDING:
			_update_expanding(delta)
		STATE_FINAL_BOSS:
			_update_final_boss(delta)
		_:
			pass


func _is_gameplay_paused() -> bool:
	if combat == null:
		return true
	var tree = combat.get_tree()
	if tree != null and tree.paused:
		return true
	if combat.upgrade_manager != null and bool(combat.upgrade_manager.draft_active):
		return true
	if combat.fusion_manager != null and bool(combat.fusion_manager.reactor_open):
		return true
	return false


# ---------------------------------------------------------------------------
# Segment combat
# ---------------------------------------------------------------------------
func _enter_segment(index: int, initial: bool) -> void:
	segment_index = clampi(index, 0, Data.stage_count() - 1)
	definition = Data.run_segment(segment_index)
	progress = 0.0
	time_progress = 0.0
	kill_progress_bonus = 0.0
	segment_elapsed = 0.0
	_segment_completed_emitted = false
	boss_enemy = null
	boss_spawned = false
	boss_is_final = bool(definition.boss.get("is_final", segment_index == Data.stage_count() - 1))
	boss_warning_elapsed = 0.0
	boss_warning_total = 0.0
	transition_elapsed = 0.0
	transition_duration = 0.0
	_expand_finished_emitted = false
	_preboss_expanding = false
	_sync_expansion_slow_motion(false)
	spawn_timer = definition.spawn_first_delay
	spawn_budget = minf(definition.spawn_budget_cap, definition.spawn_budget_per_sec * 1.5)
	formation_timer = definition.special_formation_interval
	_formation_queue.clear()
	_formation_elapsed = 0.0
	if scroll_driven and _has_combat_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			sm.begin_segment(segment_index)
			_scroll_spawn_dist_timer = definition.spawn_first_delay * float(sm.scroll_speed)
			var idx: int = clampi(segment_index, 0, SCROLL_SPECIAL_INTERVAL_DIST.size() - 1)
			_scroll_formation_timer = float(SCROLL_SPECIAL_INTERVAL_DIST[idx]) * 0.75
	player_min_z = float(Data.PLAYER_ZONE_MIN_Z)
	pressure_front_z = player_min_z
	pressure_started = false
	pressure_elapsed = 0.0
	pressure_tick_timer = 0.0
	arena_multiplier = definition.arena_width_multiplier
	arena_half_width = float(Data.BASE_LANE_HALF_WIDTH) * arena_multiplier
	if _has_combat_method("apply_arena_framing"):
		combat.apply_arena_framing(arena_half_width, definition.camera_zoom, initial)
	# Must run after camera framing: scroll-mode player bounds depend on the live framing.
	player_min_z = _player_bound_min_z()
	pressure_front_z = player_min_z
	if _has_combat_method("clear_pressure_feedback"):
		combat.clear_pressure_feedback()
	_set_state(STATE_SEGMENT)
	if _has_combat_method("_note_segment_reached"):
		combat._note_segment_reached(segment_index + 1)
	if combat.hud != null and combat.hud.has_method("show_banner"):
		combat.hud.show_banner("第 %d 區段 ／ 共 %d 區段" % [segment_index + 1, Data.stage_count()], definition.title, definition.subtitle, definition.color, 2.3, 0.0)
	if _has_combat_method("_sfx"):
		combat._sfx("segment_start")
	_trigger("on_segment_started", {
		"index": segment_index, "segment": segment_index + 1, "count": Data.stage_count(),
		"title": definition.title, "subtitle": definition.subtitle,
		"arena_width_multiplier": arena_multiplier, "lane_half_width": arena_half_width,
		"camera_zoom": definition.camera_zoom, "duration": definition.segment_duration,
		"enemy_pool": definition.enemy_pool.duplicate(true),
	})
	segment_changed.emit(segment_index)


func _update_segment(delta: float) -> void:
	segment_elapsed += delta
	if scroll_driven and _has_combat_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			var p: float = clampf(float(sm.segment_distance) / maxf(0.001, float(sm.stage_length)), 0.0, 1.0)
			time_progress = p
			progress = p
			kill_progress_bonus = 0.0
			if progress >= 1.0 - 0.000001:
				progress = 1.0
				time_progress = 1.0
				_begin_boss_warning()
				return
			_update_normal_spawning_scroll(sm)
			return
	time_progress = clampf(segment_elapsed / maxf(0.001, definition.segment_duration), 0.0, 1.0)
	progress = minf(1.0, time_progress + kill_progress_bonus)
	if progress >= 1.0 - 0.000001:
		progress = 1.0
		_begin_boss_warning()
		return
	_update_normal_spawning(delta, false)


## Called by CombatScene after an enemy's score/drops/death FX have been processed.
func notify_enemy_killed(enemy) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var is_stage_boss: bool = bool(enemy.get_meta("stage_boss", false)) or enemy == boss_enemy
	if is_stage_boss:
		_handle_boss_killed(enemy)
		return
	if state != STATE_SEGMENT:
		return
	if scroll_driven:
		return  # scrolling mode progress is pure distance; kill bonus is disabled
	if not bool(enemy.get_meta("director_progress", false)):
		return
	var bonus: float = definition.kill_progress_bonus
	if bool(enemy.get_meta("elite", false)):
		bonus *= 2.0
	kill_progress_bonus = minf(definition.max_kill_progress_bonus, kill_progress_bonus + bonus)
	progress = minf(1.0, time_progress + kill_progress_bonus)


func _begin_boss_warning() -> void:
	if state != STATE_SEGMENT:
		return
	if scroll_driven and _has_combat_method("get_scroll_manager"):
		var sm0 = combat.get_scroll_manager()
		if sm0 != null:
			sm0.sync_progress(1.0)
		# Scrolling mode never locks for a boss: keep spawn timers and the formation queue running.
	else:
		_clear_formation_queue()
		spawn_timer = 0.0
		_scroll_spawn_dist_timer = 0.0
		_scroll_formation_timer = 0.0
	progress = 1.0
	time_progress = 1.0
	_emit_segment_completed()
	boss_warning_elapsed = 0.0
	boss_warning_total = definition.boss_warning_duration
	boss_is_final = bool(definition.boss.get("is_final", segment_index == Data.stage_count() - 1))
	boss_spawned = false
	_set_state(STATE_BOSS_WARNING)
	var binfo: Dictionary = definition.boss
	var boss_name: String = str(binfo.get("name", "首領"))
	_trigger("on_boss_warning", {
		"index": segment_index, "segment": segment_index + 1, "is_final": boss_is_final,
		"boss_name": boss_name, "boss_kind": str(binfo.get("kind", "")),
		"duration": boss_warning_total,
	})
	# Pre-boss tension: widen the arena while the warning plays. Scroll mode slides the
	# side scenery outward under a fixed camera; fixed legacy keeps scale + camera pull-back.
	_begin_preboss_expansion()
	if combat.hud != null and combat.hud.has_method("show_banner"):
		var kicker: String = "警告 // 最終首領" if boss_is_final else "警告 // 小首領"
		var wcol: Color = Color("#ff526d") if boss_is_final else Color("#ffc857")
		combat.hud.show_banner(kicker, boss_name, str(binfo.get("subtitle", "")), wcol, boss_warning_total + 0.15, 0.0)
	if _has_combat_method("_sfx"):
		combat._sfx("boss_warning")


func _emit_segment_completed() -> void:
	if _segment_completed_emitted:
		return
	_segment_completed_emitted = true
	_trigger("on_segment_completed", {
		"index": segment_index, "segment": segment_index + 1, "progress": 1.0,
		"elapsed": segment_elapsed, "kill_bonus": kill_progress_bonus,
	})


func _update_boss_warning(delta: float) -> void:
	boss_warning_elapsed += delta
	if scroll_driven and combat != null and _has_combat_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			_update_normal_spawning_scroll(sm)
	_advance_preboss_expansion(delta)
	if boss_warning_elapsed >= boss_warning_total:
		_spawn_boss()


# ---------------------------------------------------------------------------
# Continuous enemy spawning (only state-owned source of spawns)
# ---------------------------------------------------------------------------
func _update_normal_spawning(delta: float, boss_active: bool) -> void:
	if combat == null or not is_instance_valid(combat):
		return
	var rate_mult: float = definition.miniboss_spawn_rate_multiplier if boss_active else 1.0
	var cap: int = _current_alive_cap(boss_active)
	var budget_rate: float = definition.spawn_budget_per_sec * rate_mult
	spawn_budget = minf(definition.spawn_budget_cap, spawn_budget + budget_rate * delta)

	_update_formation_queue(delta, boss_active)

	if not boss_active and definition.special_formation_interval > 0.0:
		formation_timer -= delta
		if formation_timer <= 0.0 and _formation_queue.is_empty():
			if _try_start_formation(cap):
				formation_timer = definition.special_formation_interval * _spawn_rng.randf_range(0.86, 1.14)
			else:
				formation_timer = 0.35

	spawn_timer -= delta
	var spawned_groups: int = 0
	while spawn_timer <= 0.0 and spawned_groups < 6:
		var alive: int = _alive_count()
		var reserved: int = _formation_queue.size()
		var slots: int = cap - alive - reserved
		if slots <= 0:
			spawn_timer = maxf(spawn_timer, 0.12)
			break
		var desired: int = _roll_group_size(progress if not boss_active else 1.0)
		desired = mini(desired, slots)
		if spawn_budget + 0.0001 < float(desired):
			spawn_timer = maxf(spawn_timer, 0.10)
			break
		for _i in desired:
			_spawn_normal(progress if not boss_active else 1.0)
		spawn_budget -= float(desired)
		var interval: float = _spawn_interval(progress if not boss_active else 1.0, boss_active)
		spawn_timer += interval * _spawn_rng.randf_range(0.88, 1.12)
		spawned_groups += 1
	if spawn_timer < 0.0:
		spawn_timer = 0.0


## Scrolling mode: distance-driven normal spawning (budget/spacing converted from seconds
## to world units at scroll_speed so pacing matches the original per-second tuning).
func _update_normal_spawning_scroll(sm) -> void:
	# Forward scroll distance drives pacing; this also runs during boss/miniboss states.
	var adv: float = maxf(0.0, float(sm.scroll_dz))
	if adv <= 0.0:
		return
	if combat == null or not is_instance_valid(combat):
		return
	var speed: float = maxf(0.05, float(sm.scroll_speed))
	var cap: int = _current_alive_cap(false)
	var budget_rate: float = definition.spawn_budget_per_sec / speed
	spawn_budget = minf(definition.spawn_budget_cap, spawn_budget + budget_rate * adv)
	var prog: float = clampf(float(sm.segment_distance) / maxf(0.001, float(sm.stage_length)), 0.0, 1.0)

	_update_scroll_formation_queue(adv)

	if _formation_queue.is_empty():
		_scroll_formation_timer -= adv
		if _scroll_formation_timer <= 0.0:
			if _try_start_scroll_formation(cap):
				var idx: int = clampi(segment_index, 0, SCROLL_SPECIAL_INTERVAL_DIST.size() - 1)
				_scroll_formation_timer = float(SCROLL_SPECIAL_INTERVAL_DIST[idx]) * _spawn_rng.randf_range(0.88, 1.14)
			else:
				_scroll_formation_timer = 0.35 * speed

	_scroll_spawn_dist_timer -= adv
	var spawned_groups: int = 0
	while _scroll_spawn_dist_timer <= 0.0 and spawned_groups < 6:
		var alive: int = _alive_count()
		var reserved: int = _formation_queue.size()
		var slots: int = cap - alive - reserved
		if slots <= 0:
			_scroll_spawn_dist_timer = maxf(_scroll_spawn_dist_timer, 0.12 * speed)
			break
		var desired: int = _roll_group_size(prog)
		desired = mini(desired, slots)
		if spawn_budget + 0.0001 < float(desired):
			_scroll_spawn_dist_timer = maxf(_scroll_spawn_dist_timer, 0.10 * speed)
			break
		var spawned_here: int = 0
		for _i in desired:
			if _spawn_normal(prog):
				spawned_here += 1
			else:
				break
		if spawned_here <= 0:
			_scroll_spawn_dist_timer = maxf(_scroll_spawn_dist_timer, 0.12 * speed)
			break
		spawn_budget -= float(spawned_here)
		var interval: float = _spawn_interval(prog, false) * speed
		_scroll_spawn_dist_timer += interval * _spawn_rng.randf_range(0.88, 1.12)
		spawned_groups += 1
	if _scroll_spawn_dist_timer < 0.0:
		_scroll_spawn_dist_timer = 0.0


func _update_scroll_formation_queue(adv: float) -> void:
	if _formation_queue.is_empty():
		return
	_formation_elapsed += adv
	var cap: int = _current_alive_cap(false)
	while not _formation_queue.is_empty() and float(_formation_queue[0].get("dist", 0.0)) <= _formation_elapsed:
		var entry: Dictionary = _formation_queue[0]
		var next_kind: String = str(entry.get("type", ""))
		if next_kind != "__obstacle__" and _alive_count() >= cap:
			break
		if not _spawn_scroll_queue_entry(entry):
			break
		_formation_queue.pop_front()


func _spawn_scroll_queue_entry(entry: Dictionary) -> bool:
	var kind: String = str(entry.get("type", ""))
	var x: float = float(entry.get("x", 0.0))
	if kind == "__obstacle__":
		if _has_combat_method("get_scroll_manager"):
			var sm = combat.get_scroll_manager()
			if sm != null:
				sm.spawn_obstacle(x)
		return true
	var z_now: float = float(sm_now_spawn_z())
	var size: Vector2 = GridLayout.footprint_size(kind)
	if GridLayout.overlaps_active(Vector2(x, z_now), size, combat.get_enemies(), 0.04):
		return false
	_spawn_normal_at(kind, x, 1.0, {"formation": str(entry.get("formation", ""))})
	return true


func sm_now_spawn_z() -> float:
	if combat != null and _has_combat_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			return float(sm.get_spawn_z())
	return float(definition.spawn_z) if definition != null else -14.35


## Active enemies + pending grid formation entries (relative to the live spawn line). Normal
## scroll spawns check these blockers so they never take a cell already reserved by the queue.
func _scroll_reservation_blockers() -> Array:
	var out: Array = []
	if combat == null or not is_instance_valid(combat):
		return out
	for e in combat.get_enemies():
		out.append(e)
	if _formation_queue.is_empty():
		return out
	var z0: float = sm_now_spawn_z()
	for q in _formation_queue:
		if not (q is Dictionary):
			continue
		var k: String = str(q.get("type", ""))
		var half := Vector2(Data.TILE_WIDTH, Data.TILE_WIDTH) * 0.5
		if k != "__obstacle__" and Data.has_enemy(k):
			half = GridLayout.footprint_size(k) * 0.5
		out.append({
			"position": Vector3(float(q.get("x", 0.0)), 0.0, z0 - float(q.get("dist", 0.0))),
			"hit_half_extents": half,
		})
	return out


## Pick a kind from the current stage pool whose footprint is at most max_fw columns wide.
## Used for compact scroll formations (row/block/wedge) so 5 units always fit the grid.
func _pick_normal_kind_max_width(max_fw: int) -> String:
	if definition == null or definition.enemy_pool.is_empty():
		return str(Data.DEFAULT_ENEMY_ID)
	var total: float = 0.0
	for entry in definition.enemy_pool:
		if entry is Dictionary:
			var k: String = str(entry.get("kind", Data.DEFAULT_ENEMY_ID))
			if Data.has_enemy(k) and Data.enemy(k).footprint_tiles.x <= max_fw:
				total += maxf(0.0, float(entry.get("weight", 1.0)))
	if total <= 0.0:
		return _pick_normal_kind()
	var roll: float = _spawn_rng.randf() * total
	var acc: float = 0.0
	for entry in definition.enemy_pool:
		if entry is Dictionary:
			var k2: String = str(entry.get("kind", Data.DEFAULT_ENEMY_ID))
			if Data.has_enemy(k2) and Data.enemy(k2).footprint_tiles.x <= max_fw:
				acc += maxf(0.0, float(entry.get("weight", 1.0)))
				if roll <= acc:
					return k2
	return _pick_normal_kind()


## Scroll-mode special spatial formations (row / block / wedge / side columns / big+escort / obstacle mix).
func _try_start_scroll_formation(cap: int) -> bool:
	# Stage 1 budget cap (4) is below the nominal count (5): clamp formation size to afford it.
	var max_afford: int = maxi(3, int(floor(definition.spawn_budget_cap)))
	var count: int = clampi(maxi(3, definition.special_formation_count), 3, max_afford)
	var entries_cost: int = count
	if _alive_count() + entries_cost > cap:
		return false
	if spawn_budget + 0.0001 < float(entries_cost):
		return false
	var patterns: Array = ["row", "block", "wedge", "side_columns"]
	if segment_index >= 1:
		patterns.append_array(["big_escort", "obstacle_mix"])
	if segment_index >= 2:
		patterns.append_array(["block", "row", "obstacle_mix"])
	var pattern: String = str(patterns[_spawn_rng.randi_range(0, patterns.size() - 1)])
	# Compact row/block/wedge formations use width-1 monsters for escorts so 5 units always
	# fit Stage 1's 7 columns; big_escort places its dedicated L unit via the grid builder.
	var kind: String = _pick_normal_kind_max_width(1)
	var group: Dictionary = {"formation": pattern, "kind": kind, "count": count, "center_x": 0.0}
	var lane_half: float = _lane_half()
	var entries: Array = GridLayout.expand_scroll_grid_group(group, lane_half, segment_index)
	if entries.size() < 2:
		return false
	_formation_queue.clear()
	for e in entries:
		if e is Dictionary:
			_formation_queue.append(e)
	_formation_queue.sort_custom(func(a, b):
		if is_equal_approx(float(a.get("dist", 0.0)), float(b.get("dist", 0.0))):
			return float(a.get("x", 0.0)) < float(b.get("x", 0.0))
		return float(a.get("dist", 0.0)) < float(b.get("dist", 0.0))
	)
	_formation_elapsed = 0.0
	spawn_budget -= float(_formation_queue.size())
	return true


func _update_formation_queue(delta: float, boss_active: bool) -> void:
	if _formation_queue.is_empty():
		return
	_formation_elapsed += delta
	var cap: int = _current_alive_cap(boss_active)
	while not _formation_queue.is_empty() and float(_formation_queue[0].get("t", 0.0)) <= _formation_elapsed:
		if _alive_count() >= cap:
			break
		var entry: Dictionary = _formation_queue.pop_front()
		_spawn_normal_at(str(entry.get("type", "mireling")), float(entry.get("x", 0.0)), 1.0, {
			"formation": str(entry.get("formation", "")),
		})


func _try_start_formation(cap: int) -> bool:
	var count: int = maxi(3, definition.special_formation_count)
	if _alive_count() + count > cap:
		return false
	if spawn_budget + 0.0001 < float(count):
		return false
	var pattern: String = str(FORMATION_PATTERNS[_spawn_rng.randi_range(0, FORMATION_PATTERNS.size() - 1)])
	var kind: String = _pick_normal_kind()
	var group: Dictionary = {"formation": pattern, "kind": kind, "count": count, "time": 0.0, "center_x": 0.0}
	match pattern:
		"line":
			group["step"] = 0.10
			group["spacing"] = 1.15
		"v":
			group["step"] = 0.12
			group["spacing"] = 1.02
		_:
			group["step"] = 0.12
			group["spacing"] = 0.86
	var lane_half: float = _lane_half()
	var entries: Array = Formation.expand_group(group, lane_half, _spawn_rng.randi_range(0, 997))
	if entries.is_empty():
		return false
	_formation_queue.clear()
	for e in entries:
		if e is Dictionary:
			_formation_queue.append({
				"t": maxf(0.0, float(e.get("t", 0.0))), "type": str(e.get("type", kind)),
				"x": float(e.get("x", 0.0)), "formation": pattern,
			})
	_formation_queue.sort_custom(func(a, b): return float(a.t) < float(b.t))
	_formation_elapsed = 0.0
	spawn_budget -= float(_formation_queue.size())
	return not _formation_queue.is_empty()


func _clear_formation_queue() -> void:
	_formation_queue.clear()
	_formation_elapsed = 0.0


func _spawn_normal(prog: float, _boss_active: bool = false) -> bool:
	var kind: String = _pick_normal_kind()
	if scroll_driven and combat != null and is_instance_valid(combat):
		# Scroll mode: snap to a free grid column block at the spawn line. If every block is
		# currently occupied by a fresh monster, report failure and let the spawn timer retry.
		# Pending formation entries already reserved their cells, so normal spawns avoid them.
		var blockers: Array = _scroll_reservation_blockers()
		var spot: Dictionary = GridLayout.find_free_spot(_lane_half(), kind, blockers, sm_now_spawn_z(), _spawn_rng, 1)
		if spot.is_empty():
			return false
		return _spawn_normal_at(kind, float(spot.x), prog, {"z": float(spot.z)})
	var lim: float = maxf(0.8, _lane_half() - 0.82)
	var x: float = _spawn_rng.randf_range(-lim, lim)
	return _spawn_normal_at(kind, x, prog, {})


func _spawn_normal_at(kind: String, x: float, _prog: float, extra: Dictionary = {}) -> bool:
	if combat == null or not is_instance_valid(combat) or definition == null:
		return false
	if not Data.has_enemy(kind):
		kind = Data.DEFAULT_ENEMY_ID
	var opts: Dictionary = {
		"director_spawn": true, "director_progress": true,
		"with_fx": spawn_fx_enabled,
		"formation": str(extra.get("formation", "")),
		"hp_mult": definition.enemy_hp_multiplier,
		"damage_mult": definition.enemy_damage_multiplier,
		"speed_mult": definition.enemy_speed_multiplier,
	}
	# Elite chance: reuse the same model, apply stat/name/colour-variant affix only.
	if _spawn_rng.randf() < definition.elite_chance:
		var affix_ids: Array = Data.ELITE_AFFIXES.keys()
		if not affix_ids.is_empty():
			var affix_id: String = str(affix_ids[_spawn_rng.randi_range(0, affix_ids.size() - 1)])
			var affix: Dictionary = Data.elite_affix(affix_id)
			opts["elite"] = true
			opts["elite_affix"] = affix_id
			opts["elite_label"] = str(affix.get("label", "精英"))
			opts["hp_mult"] = float(opts.hp_mult) * definition.elite_hp_multiplier * float(affix.get("hp_mult", 1.0))
			opts["damage_mult"] = float(opts.damage_mult) * definition.elite_damage_multiplier * float(affix.get("damage_mult", 1.0))
			opts["speed_mult"] = float(opts.speed_mult) * definition.elite_speed_multiplier * float(affix.get("speed_mult", 1.0))
			opts["bar_color"] = affix.get("bar_color", Color("#ffe27a"))
			opts["body_color"] = affix.get("bar_color", Color("#ffe27a"))
	var sz: float = definition.spawn_z
	if scroll_driven and _has_combat_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			sz = float(sm.get_spawn_z())
	if extra.has("z"):
		sz = float(extra["z"])
	var spawned = combat._spawn_enemy(kind, x, sz, opts)
	return spawned != null


func _pick_normal_kind() -> String:
	if definition == null or definition.enemy_pool.is_empty():
		return str(Data.DEFAULT_ENEMY_ID)
	var total: float = 0.0
	for entry in definition.enemy_pool:
		if entry is Dictionary:
			total += maxf(0.0, float(entry.get("weight", 1.0)))
	if total <= 0.0:
		return str(Data.DEFAULT_ENEMY_ID)
	var roll: float = _spawn_rng.randf() * total
	var acc: float = 0.0
	for entry in definition.enemy_pool:
		if entry is Dictionary:
			acc += maxf(0.0, float(entry.get("weight", 1.0)))
			if roll <= acc:
				var kind: String = str(entry.get("kind", Data.DEFAULT_ENEMY_ID))
				if Data.has_enemy(kind):
					return kind
	return str(Data.DEFAULT_ENEMY_ID)


func _roll_group_size(prog: float) -> int:
	var max_g: int = maxi(1, definition.spawn_group_max)
	if max_g <= 1:
		return 1
	var p: float = clampf(prog, 0.0, 1.0)
	var roll: float = _spawn_rng.randf()
	var g: int = 1
	if roll < lerpf(0.25, 0.80, p):
		g = 2
	if max_g >= 3 and roll < lerpf(0.04, 0.48, p):
		g = 3
	if max_g >= 4 and roll < lerpf(0.0, 0.24, p):
		g = 4
	return mini(g, max_g)


func _spawn_interval(prog: float, boss_active: bool) -> float:
	var t: float = clampf(prog, 0.0, 1.0)
	var base_interval: float = lerpf(definition.spawn_interval_start, definition.spawn_interval_end, t)
	if boss_active:
		base_interval /= maxf(0.05, definition.miniboss_spawn_rate_multiplier)
	return base_interval


func _current_alive_cap(boss_active: bool) -> int:
	if boss_active:
		return maxi(1, mini(definition.max_alive_enemies, definition.miniboss_max_alive))
	return maxi(1, definition.max_alive_enemies)


func _alive_count() -> int:
	if combat != null and combat.has_method("get_living_enemy_count"):
		return int(combat.get_living_enemy_count())
	if combat != null and combat.enemies != null:
		return combat.enemies.size()
	return 0


func _lane_half() -> float:
	if combat != null and combat.has_method("get_lane_half_width"):
		return float(combat.get_lane_half_width())
	return arena_half_width


# ---------------------------------------------------------------------------
# Boss warnings + boss spawn
# ---------------------------------------------------------------------------
func _spawn_boss() -> void:
	if combat == null or not is_instance_valid(combat) or definition == null:
		return
	# Safety: always finish the pre-boss widening before the boss enters.
	_complete_preboss_expansion(false)
	var binfo: Dictionary = definition.boss
	var kind: String = str(binfo.get("kind", "gravemaw"))
	var opts: Dictionary = {"stage_boss": true, "director_spawn": true, "director_progress": false}
	var final_boss: bool = bool(binfo.get("is_final", segment_index == Data.stage_count() - 1))
	if Data.has_enemy(kind):
		# Original final boss (GRAVEMAW), scaled by the active segment's multipliers.
		opts["hp_mult"] = definition.enemy_hp_multiplier
		opts["damage_mult"] = definition.enemy_damage_multiplier
		opts["speed_mult"] = definition.enemy_speed_multiplier
	else:
		var custom: Dictionary = Data.miniboss_def(kind)
		if custom.is_empty():
			kind = "gravemaw"
			final_boss = true
			opts["hp_mult"] = definition.enemy_hp_multiplier
			opts["damage_mult"] = definition.enemy_damage_multiplier
			opts["speed_mult"] = definition.enemy_speed_multiplier
		else:
			opts["custom_def"] = custom.duplicate(true)
	if final_boss:
		opts["push_boss"] = true
		opts["push_speed"] = definition.boss_push_speed
		opts["push_limit_z"] = definition.boss_push_limit_z
		opts["push_track_speed"] = definition.boss_track_speed
	var boss_spawn_z: float = definition.boss_spawn_z
	if scroll_driven and _has_combat_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			boss_spawn_z = float(sm.get_boss_entry_z())
	# Reserve an unoccupied footprint block for the boss on the tile grid: snap X to the
	# footprint-aligned column block nearest the arena centre (e.g. GRAVEMAW 6 cols on the
	# 9-column Stage 3 grid) and, if active monsters overlap the preferred entry row, stage
	# the boss further upstream until a free 6x3 block is found.
	var boss_x: float = 0.0
	if combat != null and _has_combat_method("get_enemies"):
		var bdef: EnemyDefinition = null
		if opts.get("custom_def", null) is Dictionary:
			bdef = EnemyDefinition.from_dict(opts["custom_def"])
		elif Data.has_enemy(kind):
			bdef = Data.enemy(kind)
		if bdef != null:
			var lane_h: float = _lane_half()
			var cols: int = GridLayout.cols_for_lane(lane_h)
			var fw: int = mini(bdef.footprint_tiles.x, cols)
			var start_col: int = clampi(int(floor(float(cols - fw) * 0.5)), 0, maxi(0, cols - fw))
			boss_x = GridLayout.block_center(lane_h, start_col, fw)
			var bsize: Vector2 = Vector2(bdef.footprint_tiles) * bdef.visual_scale * Data.TILE_WIDTH
			for k in 12:
				var try_z: float = boss_spawn_z - float(k) * Data.TILE_WIDTH
				if not GridLayout.overlaps_active(Vector2(boss_x, try_z), bsize, combat.get_enemies(), 0.06):
					boss_spawn_z = try_z
					break
	boss_enemy = combat._spawn_enemy(kind, boss_x, boss_spawn_z, opts)
	if boss_enemy == null:
		return
	boss_spawned = true
	boss_is_final = final_boss
	if final_boss:
		pressure_elapsed = 0.0
		pressure_started = false
		pressure_tick_timer = 0.0
		pressure_front_z = _player_bound_min_z()
		_set_player_min_z(pressure_front_z)
		_set_state(STATE_FINAL_BOSS)
		if _has_combat_method("set_pressure_line"):
			combat.set_pressure_line(true, pressure_front_z, 0.0, arena_half_width)
		_trigger("on_final_boss_spawned", {
			"enemy": boss_enemy, "boss_name": str(binfo.get("name", "GRAVEMAW")),
			"kind": kind, "push_speed": definition.boss_push_speed,
			"push_limit_z": definition.boss_push_limit_z, "segment": segment_index + 1,
		})
		_trigger("on_boss_spawned", {"enemy": boss_enemy, "is_final": true, "boss_name": str(binfo.get("name", "GRAVEMAW")), "segment": segment_index + 1})
		if combat.hud != null and combat.hud.has_method("show_banner"):
			combat.hud.show_banner("最終首領", str(binfo.get("name", "GRAVEMAW")), str(binfo.get("subtitle", "")), Color("#ff526d"), 2.3, 0.0)
	else:
		if not scroll_driven:
			# Fixed backup keeps the original boss-lock spawn pacing; scroll mode keeps spawning.
			_clear_formation_queue()
			spawn_timer = maxf(spawn_timer, 0.8)
			spawn_budget = minf(spawn_budget, 2.0)
		_set_state(STATE_MINIBOSS)
		_trigger("on_miniboss_spawned", {
			"enemy": boss_enemy, "boss_name": str(binfo.get("name", "小首領")),
			"kind": kind, "segment": segment_index + 1,
		})
		_trigger("on_boss_spawned", {"enemy": boss_enemy, "is_final": false, "boss_name": str(binfo.get("name", "小首領")), "segment": segment_index + 1})
		if combat.hud != null and combat.hud.has_method("show_banner"):
			combat.hud.show_banner("小首領", str(binfo.get("name", "小首領")), str(binfo.get("subtitle", "")), definition.color.lightened(0.12), 2.3, 0.0)


func _update_miniboss(delta: float) -> void:
	if boss_enemy == null or not is_instance_valid(boss_enemy) or boss_enemy.is_dead:
		return
	if scroll_driven and _has_combat_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			_update_normal_spawning_scroll(sm)
			return
	_update_normal_spawning(delta, true)


# ---------------------------------------------------------------------------
# Boss defeat / victory / guaranteed reactor drop / arena expansion
# ---------------------------------------------------------------------------
func _handle_boss_killed(enemy) -> void:
	if state == STATE_FINAL_BOSS or boss_is_final:
		boss_enemy = null
		boss_spawned = false
		_clear_formation_queue()
		_set_player_min_z(_player_bound_min_z())
		if _has_combat_method("set_pressure_line"):
			combat.set_pressure_line(false, player_min_z, 0.0, arena_half_width)
		if _has_combat_method("clear_pressure_feedback"):
			combat.clear_pressure_feedback()
		_set_state(STATE_VICTORY)
		_trigger("on_stage_cleared", {
			"segment_count": Data.stage_count(), "boss_name": get_boss_name_of(enemy),
			"time": total_run_time, "enemy": enemy,
		})
		if _has_combat_method("_trigger_victory"):
			combat._trigger_victory()
		return
	if state == STATE_MINIBOSS:
		boss_enemy = null
		boss_spawned = false
		_clear_formation_queue()
		spawn_timer = 0.0
		spawn_budget = 0.0
		var drop_pos := Vector2(float(enemy.position.x), float(enemy.position.z))
		reactor_drop_pending = true
		reactor_drop_ready_to_collect = false
		reactor_drop_position = drop_pos
		reactor_source_segment = segment_index
		_trigger("on_miniboss_defeated", {
			"segment": segment_index + 1, "enemy": enemy, "boss_name": get_boss_name_of(enemy),
			"reactor_position": drop_pos, "reactor_dropped": true,
		})
		if _has_combat_method("spawn_reactor_drop"):
			combat.spawn_reactor_drop(drop_pos)
		if _has_combat_method("_sfx"):
			combat._sfx("upgrade", 0.9)
		if combat.hud != null and combat.hud.has_method("show_banner"):
			combat.hud.show_banner("小首領倒下", "融合反應爐已掉落", "短暫喘息後進入下一區段", Color("#ffc857"), 2.0, 0.0)
		_begin_respite()


func get_boss_name_of(enemy) -> String:
	if enemy != null and is_instance_valid(enemy) and enemy.get("definition") != null and enemy.definition != null:
		return str(enemy.definition.display_name)
	return get_boss_name()


func _begin_preboss_expansion() -> void:
	if _preboss_expanding or segment_index >= Data.stage_count() - 1:
		return
	var next_def: StageDefinition = Data.run_segment(segment_index + 1)
	transition_from_multiplier = arena_multiplier
	transition_to_multiplier = next_def.arena_width_multiplier
	transition_from_zoom = float(combat.get_stage_camera_zoom_target()) if _has_combat_method("get_stage_camera_zoom_target") else definition.camera_zoom
	transition_to_zoom = next_def.camera_zoom
	transition_expand_duration = maxf(0.05, float(definition.expand_duration))
	transition_duration = transition_expand_duration
	transition_elapsed = 0.0
	_expand_finished_emitted = false
	_preboss_expanding = true
	_sync_expansion_slow_motion(true)
	_trigger("on_arena_expand_started", {
		"from_multiplier": transition_from_multiplier, "to_multiplier": transition_to_multiplier,
		"expand_duration": transition_expand_duration, "respite_duration": 0.0,
		"total_duration": transition_expand_duration, "next_segment": segment_index + 2,
		"next_title": next_def.title, "pre_boss": true,
	})
	# Scroll-mode widening is an in-world slide: keep the camera truly fixed (no shake).
	if not scroll_driven and _has_combat_method("add_shake"):
		combat.add_shake(0.18)
	if _has_combat_method("_sfx"):
		combat._sfx("arena_expand")


func _advance_preboss_expansion(delta: float) -> void:
	if not _preboss_expanding:
		return
	transition_elapsed = minf(transition_expand_duration, transition_elapsed + delta)
	if transition_elapsed >= transition_expand_duration * PREBOSS_SLOW_PORTION - 0.000001:
		_sync_expansion_slow_motion(false)
	var expand_t: float = clampf(transition_elapsed / maxf(0.001, transition_expand_duration), 0.0, 1.0)
	var eased: float = expand_t * expand_t * (3.0 - 2.0 * expand_t)
	arena_multiplier = lerpf(transition_from_multiplier, transition_to_multiplier, eased)
	arena_half_width = float(Data.BASE_LANE_HALF_WIDTH) * arena_multiplier
	var zoom: float = lerpf(transition_from_zoom, transition_to_zoom, eased)
	if _has_combat_method("apply_arena_framing"):
		combat.apply_arena_framing(arena_half_width, zoom, false)
	if transition_elapsed >= transition_expand_duration - 0.000001:
		_complete_preboss_expansion(false)


func _complete_preboss_expansion(snap_camera: bool = false) -> void:
	if not _preboss_expanding:
		return
	_preboss_expanding = false
	_sync_expansion_slow_motion(false)
	transition_elapsed = transition_expand_duration
	arena_multiplier = transition_to_multiplier
	arena_half_width = float(Data.BASE_LANE_HALF_WIDTH) * arena_multiplier
	if _has_combat_method("apply_arena_framing"):
		combat.apply_arena_framing(arena_half_width, transition_to_zoom, snap_camera)
	if not _expand_finished_emitted:
		_expand_finished_emitted = true
		_trigger("on_arena_expanded", {
			"multiplier": arena_multiplier, "lane_half_width": arena_half_width,
			"segment": segment_index + 2, "pre_boss": true,
		})
		if not scroll_driven and _has_combat_method("add_shake"):
			combat.add_shake(0.26)
		if _has_combat_method("arena_expand_fx"):
			combat.arena_expand_fx(arena_half_width)


## Post-boss reactor transition: no more widening (that already happened before the boss).
func _begin_respite() -> void:
	if segment_index >= Data.stage_count() - 1:
		return
	if _preboss_expanding:
		_complete_preboss_expansion(false)
	transition_from_multiplier = arena_multiplier
	transition_to_multiplier = arena_multiplier
	transition_from_zoom = float(combat.get_stage_camera_zoom_target()) if _has_combat_method("get_stage_camera_zoom_target") else definition.camera_zoom
	transition_to_zoom = transition_from_zoom
	transition_expand_duration = 0.0
	transition_duration = maxf(0.05, float(definition.respite_duration))
	transition_elapsed = 0.0
	_expand_finished_emitted = true
	spawn_timer = 0.0
	spawn_budget = 0.0
	_clear_formation_queue()
	_set_state(STATE_EXPANDING)
	_trigger("on_boss_respite_started", {
		"duration": transition_duration, "next_segment": segment_index + 2,
	})


func _update_expanding(delta: float) -> void:
	# The STATE_EXPANDING slot is now the post-boss respire/collect phase; widths were
	# already expanded during the pre-boss warning.
	transition_elapsed += delta
	if transition_elapsed >= transition_duration - 0.000001:
		_finish_expansion()

func _finish_expansion() -> void:
	var had_reactor: bool = reactor_drop_pending
	reactor_drop_pending = false
	arena_multiplier = transition_to_multiplier
	arena_half_width = float(Data.BASE_LANE_HALF_WIDTH) * arena_multiplier
	_enter_segment(segment_index + 1, false)
	if had_reactor:
		reactor_drop_ready_to_collect = true
		_try_collect_reactor_drop()


func _try_collect_reactor_drop() -> bool:
	if not reactor_drop_ready_to_collect:
		return false
	var ok: bool = true
	if _has_combat_method("collect_reactor_drop"):
		ok = bool(combat.collect_reactor_drop())
	if ok:
		reactor_drop_ready_to_collect = false
		reactor_collect_count += 1
		_trigger("on_reactor_collected", {
			"position": reactor_drop_position, "source_segment": reactor_source_segment + 1,
			"segment": segment_index + 1, "count": reactor_collect_count,
		})
		return true
	return false


# ---------------------------------------------------------------------------
# Final boss push / pressure line / lingering damage
# ---------------------------------------------------------------------------
func _update_final_boss(delta: float) -> void:
	if boss_enemy == null or not is_instance_valid(boss_enemy) or boss_enemy.is_dead:
		return
	if scroll_driven and _has_combat_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			_update_normal_spawning_scroll(sm)
	var bz: float = float(boss_enemy.position.z)
	var limit_z: float = definition.boss_push_limit_z
	var front: float = bz + definition.boss_pressure_clearance
	# Scroll mode uses the live walkable battlefield bounds (zoomed screen edges); fixed mode
	# keeps the original Data bounds.
	var low_z: float = _player_bound_min_z()
	var high_z: float = maxf(low_z, _player_bound_max_z() - 0.35)
	var clamped_front: float = clampf(front, low_z, high_z)
	_set_player_min_z(clamped_front)
	pressure_front_z = clamped_front
	var push_ratio: float = get_boss_push_ratio()
	if _has_combat_method("set_pressure_line"):
		combat.set_pressure_line(true, pressure_front_z, push_ratio, arena_half_width)
	if _has_combat_method("set_pressure_feedback"):
		combat.set_pressure_feedback(push_ratio, pressure_started)
	var at_limit: bool = bz >= limit_z - 0.03
	if not at_limit:
		return
	pressure_elapsed += delta
	if not pressure_started:
		if pressure_elapsed >= definition.boss_pressure_grace:
			pressure_started = true
			pressure_tick_timer = 0.0
			_trigger("on_final_pressure_started", {
				"grace": definition.boss_pressure_grace,
				"tick_interval": definition.boss_pressure_tick_interval,
				"tick_damage": definition.boss_pressure_tick_damage,
				"front_z": pressure_front_z,
			})
			if combat.hud != null and combat.hud.has_method("show_banner"):
				combat.hud.show_banner("通道步步進逼", "壓迫傷害", "在被牆壁壓碎前擊倒 GRAVEMAW", Color("#ff526d"), 2.1, 0.0)
			if _has_combat_method("add_shake"):
				combat.add_shake(0.45)
			if _has_combat_method("_sfx"):
				combat._sfx("boss_roar", 0.78)
	if not pressure_started:
		return
	pressure_tick_timer += delta
	var interval: float = maxf(0.1, definition.boss_pressure_tick_interval)
	var guard: int = 0
	while pressure_tick_timer >= interval and guard < 8:
		pressure_tick_timer -= interval
		guard += 1
		if combat == null or str(combat.state) != "playing":
			break
		_apply_pressure_tick()
		if state == STATE_DEFEAT:
			break


func _apply_pressure_tick() -> void:
	if combat == null or not _has_combat_method("damage_player_info") or combat.events == null:
		return
	var uid: int = -1
	var origin := Vector2(0.0, pressure_front_z)
	if boss_enemy != null and is_instance_valid(boss_enemy):
		uid = int(boss_enemy.get_instance_id())
		origin = Vector2(float(boss_enemy.position.x), float(boss_enemy.position.z))
	var info: Dictionary = combat.events.make_damage({
		"source": "final_pressure", "source_uid": uid,
		"base_damage": definition.boss_pressure_tick_damage, "multiplier": 1.0,
		"is_critical": false, "tags": ["enemy", "pressure", "dot"], "status_effects": [],
		"aoe_radius": 0.0, "knockback": Vector2.ZERO, "origin": origin,
	})
	combat.damage_player_info(info)


# ---------------------------------------------------------------------------
# Run end
# ---------------------------------------------------------------------------
func on_run_ended(result: String) -> void:
	_clear_formation_queue()
	pressure_started = false
	pressure_elapsed = 0.0
	pressure_tick_timer = 0.0
	_set_player_min_z(_player_bound_min_z())
	if combat != null and _has_combat_method("set_pressure_line"):
		combat.set_pressure_line(false, player_min_z, 0.0, arena_half_width)
	if combat != null and _has_combat_method("clear_pressure_feedback"):
		combat.clear_pressure_feedback()
	if result == "victory":
		_set_state(STATE_VICTORY)
	else:
		_set_state(STATE_DEFEAT)


# ---------------------------------------------------------------------------
# Debug F3 / F5 support (all state/width/pool updates go through the same machine)
# ---------------------------------------------------------------------------
## F3: advance to the current segment's end / next checkpoint, never skipping the
## reactor/expansion flow silently. Repeated presses step through warning -> boss -> next.
func debug_jump_to_checkpoint() -> bool:
	if combat == null or str(combat.state) != "playing":
		return false
	match state:
		STATE_SEGMENT:
			segment_elapsed = definition.segment_duration
			time_progress = 1.0
			progress = 1.0
			if scroll_driven and _has_combat_method("get_scroll_manager"):
				var sm = combat.get_scroll_manager()
				if sm != null:
					sm.sync_progress(1.0)
			_begin_boss_warning()
			return true
		STATE_BOSS_WARNING:
			_complete_preboss_expansion(true)
			boss_warning_elapsed = boss_warning_total
			_spawn_boss()
			return boss_enemy != null
		STATE_MINIBOSS, STATE_FINAL_BOSS:
			return _debug_defeat_active_boss()
		STATE_EXPANDING:
			transition_elapsed = transition_duration
			_finish_expansion()
			return true
		_:
			return false


func _debug_defeat_active_boss() -> bool:
	if boss_enemy == null or not is_instance_valid(boss_enemy) or boss_enemy.is_dead:
		return false
	if combat == null or combat.events == null:
		return false
	var info: Dictionary = combat.events.make_damage({
		"source": "debug_checkpoint", "source_uid": -2,
		"base_damage": float(boss_enemy.hp) + 100000.0, "multiplier": 1.0,
		"is_critical": false, "tags": ["debug"], "status_effects": [],
		"aoe_radius": 0.0, "knockback": Vector2.ZERO,
		"origin": Vector2(float(boss_enemy.position.x), float(boss_enemy.position.z)),
	})
	boss_enemy.take_damage_info(info)
	return true


## QA/helper: directly enter a segment with matching arena width/camera/pool (not bound to F-keys).
func debug_force_segment(index: int, snap_camera: bool = true) -> bool:
	if combat == null or str(combat.state) != "playing":
		return false
	_enter_segment(clampi(index, 0, Data.stage_count() - 1), snap_camera)
	return true


## F5: immediately summon the current segment's boss (mini-boss 1/2 or final boss).
func debug_summon_boss() -> bool:
	if combat == null or str(combat.state) != "playing":
		return false
	if state == STATE_EXPANDING or state == STATE_FINAL_BOSS or state == STATE_MINIBOSS:
		return false
	if state != STATE_SEGMENT and state != STATE_BOSS_WARNING:
		return false
	if boss_enemy != null and is_instance_valid(boss_enemy) and not boss_enemy.is_dead:
		return false
	if state == STATE_SEGMENT:
		segment_elapsed = definition.segment_duration
		time_progress = 1.0
		progress = 1.0
		if scroll_driven and _has_combat_method("get_scroll_manager"):
			var sm = combat.get_scroll_manager()
			if sm != null:
				sm.sync_progress(1.0)
		_emit_segment_completed()
		_begin_preboss_expansion()
	if not scroll_driven:
		_clear_formation_queue()
		spawn_timer = 0.0
		spawn_budget = 0.0
	_complete_preboss_expansion(true)
	boss_warning_elapsed = boss_warning_total
	var binfo: Dictionary = definition.boss
	boss_is_final = bool(binfo.get("is_final", segment_index == Data.stage_count() - 1))
	_spawn_boss()
	return boss_enemy != null


# ---------------------------------------------------------------------------
# Internal helpers
# ---------------------------------------------------------------------------
func _set_state(next_state: String) -> void:
	if state == next_state:
		return
	var prev: String = state
	state = next_state
	state_changed.emit(prev, next_state)
	_trigger("on_stage_state_changed", {
		"from": prev, "to": next_state, "segment_index": segment_index,
		"segment": segment_index + 1,
	})


func _player_bound_min_z() -> float:
	if scroll_driven and _has_combat_method("get_scroll_player_min_z"):
		return float(combat.get_scroll_player_min_z())
	return float(Data.PLAYER_ZONE_MIN_Z)


func _player_bound_max_z() -> float:
	if scroll_driven and _has_combat_method("get_scroll_player_max_z"):
		return float(combat.get_scroll_player_max_z())
	return float(Data.PLAYER_ZONE_MAX_Z)


func _set_player_min_z(z: float) -> void:
	var low: float = _player_bound_min_z()
	player_min_z = clampf(z, low, maxf(low + 0.01, _player_bound_max_z() - 0.25))


func _has_combat_method(method_name: String) -> bool:
	return combat != null and is_instance_valid(combat) and combat.has_method(method_name)


func _trigger(event_id: String, payload: Dictionary) -> void:
	if combat != null and is_instance_valid(combat) and combat.events != null:
		combat.events.trigger(event_id, payload)


static func _roman(n: int) -> String:
	var numerals: Array = ["I", "II", "III", "IV", "V", "VI"]
	return str(numerals[clampi(n - 1, 0, numerals.size() - 1)])
