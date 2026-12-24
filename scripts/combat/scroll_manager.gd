class_name ScrollManager
extends Node
## BALL x PIT-style continuous forward-scrolling combat driver (treadmill model).
## Owns the odometer, carrier speed/ramping, lane tile wrapping, carried pickups/
## obstacles, enemy leak handling and scroll-mode object pools. StageDirector owns
## the WHEN (segment vs boss state); this node owns the HOW FAST / WHERE.
## Forward / up-screen = -Z. World objects are carried toward +Z.

const Data = preload("res://scripts/combat/combat_data.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const ObstacleScript = preload("res://scripts/combat/scroll_obstacle.gd")

@export_group("Scrolling")
## Base forward scroll speed in world units per second. With the dynamic screen-top spawn
## line the base segment's common melee enemies take ~10.6-12.7s; zoomed-out later segments
## spawn farther up-screen, so later arrivals take longer (reported in the handoff).
@export var scroll_speed: float = 1.10
## Distance (world units) needed to finish one stage segment (pure distance progress).
@export var stage_length: float = 210.0
## Spawn line distance beyond the far/top energy boundary; 1.0u with a 0.5u inset keeps
## spawns 0.5u above the screen's top ground edge at every camera framing.
@export var spawn_distance: float = 1.0
## Recycle line distance below the player start z (player start 4.3 -> despawn 7.7).
@export var despawn_distance: float = 3.4
## Current corridor width in world units (observable; follows StageDirector arena width).
@export var lane_width: float = 13.6
## Speed up / slow down rates in world units per second squared.
@export var accelerate: float = 2.2
@export var decelerate: float = 3.2
## Scripted reverse-scroll pulse during boss phase changes / final pressure.
@export var reverse_speed: float = 0.8
@export var reverse_time: float = 0.6
## Unified-damage penalty each monster deals when it walks past the bottom screen edge.
## Every escape bypasses the player's invulnerability frames, so each monster always costs HP.
@export var escape_damage: float = 3.0
## Player lower-corridor movement zone while scrolling.
@export var player_zone_min_z: float = 0.8
@export var player_zone_max_z: float = 6.0
## Invisible far/top bounce boundary, kept this far below the screen's top ground
## intersection. Updated every frame from the live camera (fixed mode keeps BALL_TOP_Z).
@export var top_boundary_inset: float = 0.5
## Runtime far/top boundary; initial value matches the base zoom framing + inset.
@export var top_boundary_z: float = -22.9
@export var player_start_z: float = 4.3
## Bottom exit line: screen-bottom ground intersection + escape_margin, so a monster is
## fully past the bottom edge (body included) before it is removed and deals damage.
@export var escape_margin: float = 0.8
@export var escape_z: float = 8.28
@export var despawn_z: float = 7.7

# Observable runtime state.
var combat = null
var events = null
var mode_active: bool = false
var distance_travelled: float = 0.0
var segment_distance: float = 0.0
var current_speed: float = 0.0
var scroll_dz: float = 0.0
var segment_dz: float = 0.0
var is_scrolling: bool = false
var reverse_timer: float = 0.0
var debug_multiplier: float = 1.0
var enemies_escaped: int = 0
var pooled_escape_reuses: int = 0
var obstacles: Array = []

const MAX_OBSTACLES: int = 8
const ENEMY_POOL_CAP_PER_KIND: int = 12

var _obstacles_root: Node3D = null
var _free_obstacles: Array = []
var _enemy_pool_root: Node3D = null
var _pooled_enemies: Dictionary = {}
var _events_registered: bool = false
var _obstacle_seq: int = 0
var _lock_was_active: bool = false
var _base_top_boundary_z: float = -22.9
var _base_escape_z: float = 8.28

const ACTIVE_SCROLL_STATES := ["segment", "boss_warning", "miniboss", "final_boss"]


func _ready() -> void:
	_base_top_boundary_z = top_boundary_z
	_base_escape_z = escape_z
	_ensure_roots()


func _ensure_roots() -> void:
	if _obstacles_root == null or not is_instance_valid(_obstacles_root):
		_obstacles_root = Node3D.new()
		_obstacles_root.name = "ScrollObstacles"
		add_child(_obstacles_root)
	if _enemy_pool_root == null or not is_instance_valid(_enemy_pool_root):
		_enemy_pool_root = Node3D.new()
		_enemy_pool_root.name = "EscapedEnemyPool"
		add_child(_enemy_pool_root)


func setup(combat_ref, events_ref) -> void:
	combat = combat_ref
	events = events_ref
	_ensure_roots()
	if not _events_registered and events != null:
		_events_registered = true
		events.register("on_boss_phase_changed", _on_boss_phase_changed_event, "scroll_manager")
		events.register("on_final_pressure_started", _on_final_pressure_started_event, "scroll_manager")


func reset_run() -> void:
	distance_travelled = 0.0
	segment_distance = 0.0
	current_speed = 0.0
	scroll_dz = 0.0
	segment_dz = 0.0
	is_scrolling = false
	reverse_timer = 0.0
	debug_multiplier = 1.0
	enemies_escaped = 0
	pooled_escape_reuses = 0
	_lock_was_active = false
	_obstacle_seq = 0
	top_boundary_z = _base_top_boundary_z
	escape_z = _base_escape_z
	_sync_arena_top_boundary()
	purge_obstacles(false)
	_clear_pools()


func _clear_pools() -> void:
	_ensure_roots()
	for kind in _pooled_enemies.keys():
		var arr: Array = _pooled_enemies[kind]
		for e in arr:
			if e != null and is_instance_valid(e):
				e.queue_free()
	_pooled_enemies.clear()
	for o in _free_obstacles:
		if o != null and is_instance_valid(o):
			o.queue_free()
	_free_obstacles.clear()
	for o2 in obstacles:
		if o2 != null and is_instance_valid(o2):
			o2.queue_free()
	obstacles.clear()


func set_mode_active(active_now: bool, normalized_progress: float = -1.0) -> void:
	mode_active = active_now
	if active_now:
		if normalized_progress >= 0.0:
			sync_progress(normalized_progress)
	else:
		current_speed = 0.0
		scroll_dz = 0.0
		segment_dz = 0.0
		is_scrolling = false
		reverse_timer = 0.0
		debug_multiplier = 1.0
		# Obstacles are a scrolling-mode-only solid; remove them when leaving the mode.
		if not obstacles.is_empty():
			purge_obstacles(false)


func begin_segment(_index: int = 0) -> void:
	segment_distance = 0.0
	reverse_timer = 0.0
	_lock_was_active = false


func sync_progress(normalized: float) -> void:
	segment_distance = clampf(normalized, 0.0, 1.0) * stage_length


func toggle_debug_speed_x2() -> bool:
	debug_multiplier = 1.0 if debug_multiplier > 1.5 else 2.0
	return debug_multiplier > 1.5


func reverse_pulse() -> void:
	reverse_timer = maxf(reverse_timer, reverse_time)


## CombatScene feeds the live far/top screen boundary here every frame while scrolling.
func set_top_boundary_z(z: float) -> void:
	top_boundary_z = z
	_sync_arena_top_boundary()


## CombatScene feeds the live bottom-screen exit line here every frame while scrolling.
func set_escape_z(z: float) -> void:
	escape_z = z


func _sync_arena_top_boundary() -> void:
	if combat != null and combat.arena != null and combat.arena.has_method("set_scroll_top_boundary"):
		combat.arena.set_scroll_top_boundary(top_boundary_z)


func get_spawn_z() -> float:
	return top_boundary_z - spawn_distance


func get_enemy_zone_min_z() -> float:
	return get_spawn_z()


## Bosses keep screen-space chase AI while the corridor keeps scrolling; spawning them at
## 35% of the visible upstream depth keeps their entry timing consistent across camera zooms.
func get_boss_entry_z() -> float:
	var top_ground_z: float = top_boundary_z - top_boundary_inset
	return lerpf(top_ground_z, player_start_z, 0.35)


func get_player_min_z() -> float:
	return player_zone_min_z


func get_player_max_z() -> float:
	return player_zone_max_z


func get_segment_progress() -> float:
	return clampf(segment_distance / maxf(0.001, stage_length), 0.0, 1.0)


func get_scroll_delta_z() -> float:
	return scroll_dz


func _on_boss_phase_changed_event(_payload: Dictionary) -> void:
	if combat != null and combat.stage_director != null and combat.stage_director.is_boss_state():
		reverse_pulse()


func _on_final_pressure_started_event(_payload: Dictionary) -> void:
	if combat != null and combat.stage_director != null and combat.stage_director.is_boss_state():
		reverse_pulse()


# ---------------------------------------------------------------------------
# Main tick (called from CombatScene._process while playing & unpaused)
# ---------------------------------------------------------------------------
func tick(delta: float) -> void:
	if combat == null or not mode_active or str(combat.state) != "playing":
		return
	var sd = combat.stage_director
	var state_name: String = str(sd.state) if sd != null else "segment"
	var in_segment: bool = state_name == "segment"
	# Bosses/mini-bosses no longer lock the corridor: warnings and boss fights keep scrolling.
	var scroll_forward: bool = sd == null or ACTIVE_SCROLL_STATES.has(state_name)
	var field_locked: bool = not scroll_forward
	if combat.has_method("get_lane_half_width"):
		lane_width = float(combat.get_lane_half_width()) * 2.0

	var target_speed: float = 0.0
	if scroll_forward:
		target_speed = scroll_speed * debug_multiplier
	var reversing: bool = false
	if reverse_timer > 0.0:
		reverse_timer = maxf(0.0, reverse_timer - delta)
		target_speed = -reverse_speed
		reversing = true

	if reversing:
		current_speed = move_toward(current_speed, target_speed, decelerate * 1.7 * delta)
	elif target_speed * current_speed < 0.0:
		# Sign flip (e.g. entering expansion respite): decelerate through zero first.
		current_speed = move_toward(current_speed, 0.0, decelerate * delta)
	else:
		var rate: float = accelerate if absf(target_speed) > absf(current_speed) else decelerate
		current_speed = move_toward(current_speed, target_speed, rate * delta)

	scroll_dz = current_speed * delta
	segment_dz = scroll_dz if in_segment else 0.0
	if in_segment:
		segment_distance = clampf(segment_distance + scroll_dz, 0.0, stage_length)
	distance_travelled = maxf(0.0, distance_travelled + scroll_dz)
	is_scrolling = scroll_forward and absf(current_speed) > 0.01

	# Only the post-boss expansion/respite locks the corridor; boss fights never purge obstacles.
	if field_locked:
		if not obstacles.is_empty():
			purge_obstacles(true)
		_lock_was_active = true
	else:
		_lock_was_active = false

	_carry_enemies(scroll_dz)
	_carry_obstacles(scroll_dz)
	if combat.arena != null and combat.arena.has_method("advance_scroll"):
		combat.arena.advance_scroll(scroll_dz, current_speed)
	if combat.arena != null and combat.arena.has_method("set_scroll_gate_locked"):
		combat.arena.set_scroll_gate_locked(field_locked, reversing)


func _carry_enemies(dz: float) -> void:
	if combat == null or combat.enemies == null:
		return
	var escaped: Array = []
	var zmin: float = get_spawn_z()
	for e in combat.enemies.duplicate():
		if e == null or not is_instance_valid(e) or bool(e.is_dead):
			continue
		if bool(e.is_boss):
			continue
		if absf(dz) > 0.000001:
			# Grid queueing may hold a faster rear monster just behind the spawn line until
			# the unit ahead clears; allow a bounded staging area above the spawn line.
			var queue_floor: float = zmin - 8.0 * float(Data.TILE_WIDTH)
			e.position.z = maxf(float(e.position.z) + dz, queue_floor)
		# Every non-boss (elites included) exits at the bottom edge, even when scroll is zero.
		if float(e.position.z) >= escape_z:
			escaped.append(e)
	for e2 in escaped:
		if e2 == null or not is_instance_valid(e2) or bool(e2.is_dead) or bool(e2.is_boss):
			continue
		if combat.enemies.find(e2) < 0:
			continue
		_escape_enemy(e2)
		if str(combat.state) != "playing":
			break


func _escape_enemy(e) -> void:
	var epos := Vector2(float(e.position.x), float(e.position.z))
	var ekind: String = str(e.kind)
	combat.enemies.erase(e)
	enemies_escaped += 1
	# Recycle node before damage (damage may end the run).
	store_pooled_enemy(e)
	if events != null:
		events.trigger("on_enemy_escaped", {
			"kind": ekind, "position": epos, "damage": escape_damage,
			"total_escaped": enemies_escaped,
		})
	if str(combat.state) == "playing" and combat.has_method("damage_player_info") and events != null:
		var info: Dictionary = events.make_damage({
			"source": "escaped_enemy", "source_uid": -1,
			"base_damage": escape_damage, "multiplier": 1.0, "is_critical": false,
			"ignore_invuln": true,
			"tags": ["enemy", "escape"], "status_effects": [],
			"aoe_radius": 0.0, "knockback": Vector2.ZERO,
			"origin": Vector2(float(combat.player.position.x), float(combat.player.position.z)),
		})
		combat.damage_player_info(info)


func _carry_obstacles(dz: float) -> void:
	if obstacles.is_empty():
		return
	for i in range(obstacles.size() - 1, -1, -1):
		var o = obstacles[i]
		if o == null or not is_instance_valid(o):
			obstacles.remove_at(i)
			continue
		o.position.z = float(o.position.z) + dz
		if float(o.position.z) >= despawn_z:
			obstacles.remove_at(i)
			_release_obstacle(o, false)


# ---------------------------------------------------------------------------
# Obstacle pool
# ---------------------------------------------------------------------------
func spawn_obstacle(x: float, start_z: float = NAN) -> Node3D:
	_ensure_roots()
	if obstacles.size() >= MAX_OBSTACLES:
		return null
	var o = null
	while not _free_obstacles.is_empty() and o == null:
		var cand = _free_obstacles.pop_back()
		if cand != null and is_instance_valid(cand):
			o = cand
	if o == null:
		o = ObstacleScript.new()
		o.name = "ScrollObstacle"
		_obstacles_root.add_child(o)
	var z0: float = get_spawn_z() if is_nan(start_z) else start_z
	_obstacle_seq += 1
	o.activate(x, z0, _obstacle_seq)
	obstacles.append(o)
	return o


func _release_obstacle(o, crumble: bool = false) -> void:
	if o == null or not is_instance_valid(o):
		return
	if crumble and combat != null and combat.effects_root != null:
		var p := Vector3(float(o.position.x), 0.08, float(o.position.z))
		Fx.ring_pulse(combat.effects_root, p, Color("#b98cff"), 1.9, 0.4, 0.18, 0.85)
		Fx.burst(combat.effects_root, p + Vector3(0, 0.9, 0), Color("#8f7bff"), 12, 3.4, 0.34, 0.5, -2.0, "spark")
	if o.has_method("deactivate"):
		o.deactivate()
	if _free_obstacles.size() < MAX_OBSTACLES:
		_free_obstacles.append(o)
	elif o != null and is_instance_valid(o):
		o.queue_free()


func purge_obstacles(crumble: bool = true) -> void:
	for o in obstacles.duplicate():
		_release_obstacle(o, crumble)
	obstacles.clear()


func get_obstacles() -> Array:
	return obstacles


func obstacle_count() -> int:
	var n: int = 0
	for o in obstacles:
		if o != null and is_instance_valid(o):
			n += 1
	return n


# ---------------------------------------------------------------------------
# Escaped-enemy pool
# ---------------------------------------------------------------------------
func take_pooled_enemy(kind: String):
	_ensure_roots()
	var arr = _pooled_enemies.get(kind, [])
	while not arr.is_empty():
		var e = arr.pop_back()
		if e != null and is_instance_valid(e):
			pooled_escape_reuses += 1
			return e
	return null


func store_pooled_enemy(e) -> void:
	_ensure_roots()
	if e == null or not is_instance_valid(e):
		return
	var key: String = str(e.kind)
	var arr: Array = _pooled_enemies.get(key, [])
	if arr.size() >= ENEMY_POOL_CAP_PER_KIND:
		e.queue_free()
		return
	if e.has_method("prepare_for_pool"):
		e.prepare_for_pool()
	else:
		e.visible = false
		e.set_process(false)
	if e.get_parent() != _enemy_pool_root:
		e.reparent(_enemy_pool_root, false)
	arr.append(e)
	_pooled_enemies[key] = arr


func pooled_enemy_count() -> int:
	var n: int = 0
	for k in _pooled_enemies.keys():
		n += (_pooled_enemies[k] as Array).size()
	return n
