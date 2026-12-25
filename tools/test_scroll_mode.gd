extends SceneTree
## Acceptance suite for the continuous forward-scrolling combat mode (BALL x PIT style)
## plus A/B compatibility with fixed mode. Run headless:
##   godot --headless --path . --script res://tools/test_scroll_mode.gd

const Data = preload("res://scripts/combat/combat_data.gd")
const Formation = preload("res://scripts/combat/formation_spawner.gd")
const Hud = preload("res://scripts/combat/hud.gd")
const HitShape = preload("res://scripts/combat/hit_shape.gd")
const CursorIcons = preload("res://scripts/combat/cursor_icons.gd")
const CursorManager = preload("res://scripts/combat/cursor_manager.gd")
const GridLayout = preload("res://scripts/combat/grid_layout.gd")

const BASELINE_UI_JSON := "res://tools/ui_layout_baseline.json"

var _scene
var _combat
var _hud
var _player
var _sd
var _sm
var _bm
var _dm
var _arena
var _events: Array = []
var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	_run()


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("PASS ", label, (" | " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("FAIL ", label, " | ", detail)


func _near(a: float, b: float, eps: float = 0.01) -> bool:
	return absf(a - b) <= eps


func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame


func _named(id: String) -> Array:
	var out: Array = []
	for ev in _events:
		if str(ev.id) == id:
			out.append(ev)
	return out


func _press_key(code: int) -> void:
	var down := InputEventKey.new()
	down.keycode = code
	down.physical_keycode = code
	down.pressed = true
	_hud._unhandled_input(down)
	await _frames(2)
	var up := InputEventKey.new()
	up.keycode = code
	up.physical_keycode = code
	up.pressed = false
	_hud._unhandled_input(up)
	await _frames(2)


func _fresh(scrolling: bool = true, live_cs: bool = false) -> void:
	if paused:
		paused = false
	if _combat.fusion_manager != null and bool(_combat.fusion_manager.reactor_open):
		_combat.fusion_manager.close_reactor()
	if _combat.upgrade_manager != null and bool(_combat.upgrade_manager.draft_active):
		var guard0: int = 0
		while bool(_combat.upgrade_manager.draft_active) and guard0 < 12:
			guard0 += 1
			_combat.upgrade_manager.choose(0)
		paused = false
	Engine.time_scale = 1.0
	Input.action_release("move_left")
	Input.action_release("move_right")
	Input.action_release("move_up")
	Input.action_release("move_down")
	_combat.start_run("wanderer")
	_combat.events.allow_random_crits = false
	_combat.set_layout_mode("scroll" if scrolling else "fixed")
	_sd = _combat.stage_director
	_sm = _combat.scroll_manager
	_bm = _combat.ball_pool
	_dm = _combat.drop_manager
	_sd.set_director_paused(not live_cs)
	_combat.set_process(live_cs)
	_player.set_process(false)
	_bm.enabled = false
	_clear_field()
	_events.clear()


func _clear_field() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null
	if _bm != null:
		_bm.enabled = false
		_bm.clear_active()
	if _dm != null:
		_dm.clear()
	if _sm != null:
		_sm.purge_obstacles(false)
	if _sd != null:
		_sd._clear_formation_queue()


func _make_steady() -> void:
	# Ramp to base speed (0.5s at accelerate 2.2 reaches exactly 1.10) then zero segment distance.
	_sm.tick(0.5)
	_sm.segment_distance = 0.0


func _spawn_static(kind: String, x: float, z: float, opts: Dictionary = {}) -> Node3D:
	var o: Dictionary = opts.duplicate()
	if not o.has("with_fx"):
		o["with_fx"] = false
	var e: Node3D = _combat._spawn_enemy(kind, x, z, o)
	if e != null:
		e.set_process(false)
	return e


func _event_recorder(id: String, payload: Dictionary) -> void:
	_events.append({"id": id, "payload": payload})


# ===========================================================================
func _run() -> void:
	Engine.time_scale = 1.0
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_hud = _combat.hud
	_player = _combat.player
	_sd = _combat.stage_director
	_sm = _combat.scroll_manager
	_bm = _combat.ball_pool
	_dm = _combat.drop_manager
	_arena = _combat.arena
	_combat.events.triggered.connect(_event_recorder)

	_test_setup_and_exports()
	_test_tile_pool_60s()
	_test_dynamic_top_boundary_zoom_and_pressure()
	_test_player_zone_and_scroll_independence()
	_test_aim_cone_and_launch()
	_test_enemy_lifecycle_and_pool()
	_test_scroll_formations()
	_test_ball_bounces_and_pool()
	_test_catch_immediate_and_miss_reload()
	_test_pickups_scroll_magnet_despawn_pool()
	await _test_boss_no_lock_reverse_expand_resume()
	await _test_final_boss_debug_and_f3()
	_test_final_boss_no_lock_and_adds()
	_test_low_hp_warning_effect()
	_test_draft_input_guard()
	_test_heal_orb_random_drops()
	_test_polygon_shapes_and_cursor()
	_test_phasef_grid_spawning()
	_test_phasef_sprite_animation_and_death_fx()
	await _test_pause_modals_keys_and_modes()
	await _test_ui_rects_and_baseline()
	await _test_max_density_smoke()

	_clear_field()
	_combat.get_tree().paused = false
	_scene.queue_free()
	await _frames(2)
	Engine.time_scale = 1.0
	print("SCROLL_MODE_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ===========================================================================
# 1. Setup / exported parameters / default mode under --script
# ===========================================================================
func _test_setup_and_exports() -> void:
	_check(_sm != null and _sm.get_script() != null and str(_sm.get_script().resource_path).ends_with("scroll_manager.gd"), "scroll_manager_node_present")
	_check(str(_combat.get_layout_mode()) == "fixed", "script_launch_defaults_to_fixed_layout", str(_combat.get_layout_mode()))
	var props_ok: bool = true
	var defs := {"scroll_speed": 1.10, "stage_length": 210.0, "spawn_distance": 1.0, "despawn_distance": 3.4, "accelerate": 2.2, "decelerate": 3.2, "reverse_speed": 0.8, "reverse_time": 0.6, "escape_damage": 3.0, "player_zone_min_z": 0.8, "player_zone_max_z": 6.0, "top_boundary_inset": 0.5, "escape_margin": 0.8}
	for k in defs.keys():
		if not _near(float(_sm.get(k)), float(defs[k]), 0.0001):
			props_ok = false
	_check(props_ok, "scroll_manager_exported_tunables_defaults", str(defs))
	var required: Array = ["distance_travelled", "lane_width", "is_scrolling", "current_speed", "segment_distance", "top_boundary_z", "escape_z", "despawn_z"]
	var missing: Array = []
	for p in required:
		if _sm.get(p) == null:
			missing.append(p)
	_check(missing.is_empty(), "scroll_manager_observable_state_fields", "missing=%s" % str(missing))
	_check(_near(_sm.get_spawn_z(), float(_sm.top_boundary_z) - 1.0, 0.001) and _near(_sm.despawn_z, 7.7, 0.001), "spawn_and_despawn_lines_match_plan", "spawn=%.2f despawn=%.2f" % [_sm.get_spawn_z(), _sm.despawn_z])
	_fresh(true)
	_check(str(_combat.get_layout_mode()) == "scroll" and bool(_sm.mode_active) and bool(_sd.scroll_driven), "explicit_scroll_mode_activates_scroll_director_and_manager")
	_check(_player.scroll_mode, "player_scroll_flag_on")
	_check(_arena.is_scroll_layout() and _arena._fixed_root != null and not _arena._fixed_root.visible, "scroll_arena_visible_fixed_arena_hidden")
	# Center gold trim lines + direction arrows are gone; the top wall has no visible geometry.
	var leftover_fx: Array = []
	for tile in _arena._scroll_tiles:
		if tile == null:
			continue
		for node_name in ["RunnerTrim", "DirChevronL", "DirChevronR"]:
			if tile.find_child(node_name, true, false) != null:
				leftover_fx.append(str(tile.name) + "/" + node_name)
	var wall_root = _arena._scroll_root.get_node_or_null("ScrollEnergyWall") if _arena._scroll_root != null else null
	if wall_root != null:
		for node_name2 in ["EnergyVeil", "EnergySeam", "EnergyRailMid", "EnergyRailTop", "EnergyTick", "EnergyPost", "EnergyChevL", "EnergyChevR"]:
			if wall_root.find_child(node_name2, true, false) != null:
				leftover_fx.append("ScrollEnergyWall/" + node_name2)
	_check(leftover_fx.is_empty(), "scroll_center_lines_and_all_top_wall_visuals_removed", str(leftover_fx))
	_check(wall_root != null and wall_root.get_child_count() == 0, "top_boundary_marker_has_no_visible_children", "children=%d" % (wall_root.get_child_count() if wall_root != null else -1))
	var curtain = _arena._scroll_root.find_child("FogCurtain", true, false) if _arena._scroll_root != null else null
	_check(curtain == null, "no_fog_curtain_or_black_back_wall", "found=%s" % (str(curtain.name) if curtain != null else "none"))
	var top_ground: float = float(_combat.get_screen_top_ground_z())
	var bottom_ground: float = float(_combat.get_screen_bottom_ground_z())
	_check(top_ground < -23.0 and top_ground > -23.8, "base_screen_top_ground_z_matches_camera", "top_ground=%.3f" % top_ground)
	_check(bottom_ground > 7.2 and bottom_ground < 7.8, "base_screen_bottom_ground_z_matches_camera", "bottom_ground=%.3f" % bottom_ground)
	_check(_near(float(_sm.top_boundary_z), top_ground + float(_sm.top_boundary_inset), 0.001), "top_boundary_tracks_screen_top_ground_plus_inset", "boundary=%.4f expected=%.4f" % [float(_sm.top_boundary_z), top_ground + float(_sm.top_boundary_inset)])
	_check(_near(float(_sm.escape_z), bottom_ground + float(_sm.escape_margin), 0.001), "escape_line_tracks_screen_bottom_ground_plus_margin", "escape=%.4f expected=%.4f" % [float(_sm.escape_z), bottom_ground + float(_sm.escape_margin)])
	_check(wall_root != null and _near(float(wall_root.position.z), float(_sm.top_boundary_z), 0.001), "top_boundary_marker_tracks_dynamic_boundary", "z=%.4f boundary=%.4f" % [(float(wall_root.position.z) if wall_root != null else 0.0), float(_sm.top_boundary_z)])
	_check(_near(float(_combat.get_ball_top_z()), float(_sm.top_boundary_z), 0.001) and _near(float(_combat.ball_pool.get_top_limit(0.0)), float(_sm.top_boundary_z), 0.001), "scroll_ball_bounce_boundary_matches_dynamic_wall", "top=%.4f" % float(_sm.top_boundary_z))
	_check(float(_sm.get_spawn_z()) < top_ground and _near(float(_sm.get_spawn_z()), float(_sm.top_boundary_z) - float(_sm.spawn_distance), 0.001), "spawn_line_beyond_screen_top_and_energy_wall", "spawn=%.4f top=%.4f" % [float(_sm.get_spawn_z()), top_ground])
	_check(_arena._scroll_bg_tiles.size() == 7, "scroll_background_has_7_parallax_clusters", "n=%d" % _arena._scroll_bg_tiles.size())
	# F8/overlay defaults
	_check(_near(_sm.debug_multiplier, 1.0, 0.001) and not _hud.is_scroll_debug_overlay_visible(), "f8_and_f9_default_off")


# ===========================================================================
# 2. 60s tile pool coverage / no seams / smooth speed
# ===========================================================================
func _tile_coverage_ok(tiles: Array, cover_lo: float, cover_hi: float) -> bool:
	var intervals: Array = []
	for t in tiles:
		if t == null or not is_instance_valid(t):
			return false
		intervals.append([float(t.position.z) - 4.6, float(t.position.z) + 4.6])
	intervals.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	if intervals.is_empty() or float(intervals[0][0]) > cover_lo + 0.0001:
		return false
	var reach: float = float(intervals[0][1])
	for i in range(1, intervals.size()):
		if float(intervals[i][0]) > reach + 0.0001:
			return false
		reach = maxf(reach, float(intervals[i][1]))
	return reach >= cover_hi - 0.0001


func _test_tile_pool_60s() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	var tiles: Array = _arena.get_scroll_tiles()
	_check(tiles.size() == 7, "tile_pool_has_7_tiles", "n=%d" % tiles.size())
	var spacing_ok: bool = true
	var span_ok: bool = true
	var centers: Array = []
	for t in tiles:
		centers.append(float(t.position.z))
	centers.sort()
	for i in range(1, centers.size()):
		if not _near(float(centers[i]) - float(centers[i - 1]), 9.2, 0.0001):
			spacing_ok = false
	span_ok = _near(float(centers[centers.size() - 1]) - float(centers[0]) + 9.2, 64.4, 0.0001)
	_check(spacing_ok and span_ok, "tiles_exact_9_2_spacing_and_64_4_pool_span", str(centers))
	_check(_near(_arena.SCROLL_TILE_LEN, 9.2, 0.0001) and _near(_arena.SCROLL_POOL_SPAN, 64.4, 0.0001) and int(_arena.SCROLL_TILE_COUNT) == 7, "tile_constants_len_9_2_span_64_4", "span=%.2f count=%d" % [float(_arena.SCROLL_POOL_SPAN), int(_arena.SCROLL_TILE_COUNT)])
	_check(_tile_coverage_ok(tiles, -50.2, 14.2), "tile_pool_covers_full_initial_span_at_reset", str(centers))
	_check(_near(float(_arena.SCROLL_WRAP_BACK_EDGE), -50.2, 0.0001) and _near(float(_arena.SCROLL_WRAP_FWD_EDGE), 14.2, 0.0001), "tile_wrap_edges_span_minus_50_2_to_14_2", "back=%.2f fwd=%.2f" % [float(_arena.SCROLL_WRAP_BACK_EDGE), float(_arena.SCROLL_WRAP_FWD_EDGE)])
	_make_steady()
	# Guaranteed cycle interval covers the far screen top (>= -38.4) AND near bottom/exit (<= +14.2).
	var live_lo: float = -40.95
	var live_hi: float = 14.15
	_check(_tile_coverage_ok(tiles, live_lo, live_hi), "tile_pool_covers_live_camera_frame_before_first_wrap")
	var dt: float = 1.0 / 60.0
	var speed_before: float = float(_sm.current_speed)
	var dist_start: float = float(_sm.distance_travelled)
	var coverage_fail: int = 0
	var spacing_fail: int = 0
	var jump_fail: int = 0
	var max_dz_err: float = 0.0
	var prev_z: Array = []
	for t in tiles:
		prev_z.append(float(t.position.z))
	var wrap0: int = int(_arena._scroll_wrap_forward)
	var steps: int = 3600  # 60 seconds at 60 Hz
	for si in steps:
		var prev_speed: float = float(_sm.current_speed)
		_sm.tick(dt)
		var dz: float = float(_sm.current_speed) * dt
		max_dz_err = maxf(max_dz_err, absf((float(_sm.current_speed) - prev_speed)) - float(_sm.accelerate) * dt * 1.0001)
		if si % 15 == 0 and not _tile_coverage_ok(tiles, live_lo, live_hi):
			coverage_fail += 1
		# measure spacing & jump relative to expected displacement
		var cs: Array = []
		for ti in tiles.size():
			var t = tiles[ti]
			cs.append(float(t.position.z))
			var actual_delta: float = float(t.position.z) - float(prev_z[ti])
			var allowed_a: float = dz
			var allowed_b: float = dz - 64.4
			var allowed_c: float = dz + 64.4
			if absf(actual_delta - allowed_a) > 0.0001 and absf(actual_delta - allowed_b) > 0.0001 and absf(actual_delta - allowed_c) > 0.0001:
				jump_fail += 1
			prev_z[ti] = float(t.position.z)
		cs.sort()
		for ci in range(1, cs.size()):
			if absf((float(cs[ci]) - float(cs[ci - 1])) - 9.2) > 0.0001:
				spacing_fail += 1
	_check(coverage_fail == 0, "tile_pool_continuous_live_coverage_60s", "fails=%d wraps=%d" % [coverage_fail, int(_arena._scroll_wrap_forward) - wrap0])
	_check(spacing_fail == 0 and jump_fail == 0, "tile_motion_no_jump_exact_spacing_60s", "spacing_fail=%d jump_fail=%d" % [spacing_fail, jump_fail])
	_check(absf((float(_sm.distance_travelled) - dist_start) - 66.0) < 0.15 and _near(float(_sm.current_speed), 1.10, 0.0001), "scroll_speed_1_10_for_60s_distance", "adv=%.3f speed=%.3f" % [float(_sm.distance_travelled) - dist_start, _sm.current_speed])
	var wraps: int = int(_arena._scroll_wrap_forward) - wrap0
	_check(wraps >= 6, "tile_pool_wrapped_multiple_times", "wraps=%d" % wraps)
	_check(float(speed_before) >= 1.099 and max_dz_err <= 0.0001, "speed_ramp_constant_at_base_no_jumps")
	# Small reverse motion keeps tile coverage continuous.
	var reverse_fail: bool = false
	_sm.reverse_pulse()
	for ri in 30:
		_sm.tick(1.0 / 60.0)
		if not _tile_coverage_ok(tiles, live_lo, live_hi):
			reverse_fail = true
	_check(not reverse_fail, "tile_pool_coverage_survives_small_reverse")
	# top boundary marker / gate seal / background nodes exist; no visible top wall or curtain
	_check(_arena._scroll_energy_mat != null and _arena._scroll_gate_glow_mat != null and _arena._scroll_gate_root != null and _arena._scroll_bg_tiles.size() == 7, "top_marker_gate_and_background_built")


# ===========================================================================
# 2b. Dynamic far-end energy wall + spawn line follow screen top at every zoom/pressure
# ===========================================================================
func _test_dynamic_top_boundary_zoom_and_pressure() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_make_steady()
	var tiles: Array = _arena.get_scroll_tiles()
	var wall_root = _arena._scroll_root.get_node_or_null("ScrollEnergyWall") if _arena._scroll_root != null else null
	var inset: float = float(_sm.top_boundary_inset)
	var base_ground: float = float(_combat.get_screen_top_ground_z())
	var base_bottom: float = float(_combat.get_screen_bottom_ground_z())
	var base_boundary: float = float(_sm.top_boundary_z)
	var base_escape: float = float(_sm.escape_z)
	var cam0: Vector3 = _combat.camera.position
	var rot0: Vector3 = _combat.camera.rotation
	var fov0: float = float(_combat.camera.fov)
	var pmin0: float = float(_combat.get_player_min_z())
	var pmax0: float = float(_combat.get_player_max_z())
	_check(_near(base_boundary, base_ground + inset, 0.001), "base_boundary_equals_screen_top_plus_inset", "ground=%.3f boundary=%.3f" % [base_ground, base_boundary])
	# Stage 2 scroll expansion: sides slide out, camera/ground window stays fixed.
	_combat.apply_arena_framing(float(Data.BASE_LANE_HALF_WIDTH) * 1.285714, 1.22, true)
	var ground_122: float = float(_combat.get_screen_top_ground_z())
	var bottom_122: float = float(_combat.get_screen_bottom_ground_z())
	_check(_combat.camera.position.is_equal_approx(cam0) and _combat.camera.rotation.is_equal_approx(rot0) and _near(float(_combat.camera.fov), fov0, 0.0001) and _near(float(_combat._cam_zoom_target), 1.0, 0.001), "stage2_scroll_expansion_keeps_fixed_telephoto_camera", "pos=%s fov=%.2f zoomT=%.2f" % [str(_combat.camera.position), float(_combat.camera.fov), float(_combat._cam_zoom_target)])
	_check(_near(float(_arena.scale.x), 1.0, 0.0001) and _near(float(_arena._scroll_left_pivots[0].position.x), -1.885714, 0.001) and _near(float(_arena._scroll_right_pivots[0].position.x), 1.885714, 0.001), "stage2_scroll_expansion_slides_sides_out_1_886_no_scale")
	_check(_near(ground_122, base_ground, 0.001) and _near(bottom_122, base_bottom, 0.001), "visible_ground_window_unchanged_at_stage2_expansion", "base=(%.3f,%.3f) stage2=(%.3f,%.3f)" % [base_ground, base_bottom, ground_122, bottom_122])
	_check(_near(float(_sm.top_boundary_z), base_boundary, 0.001) and wall_root != null and _near(float(wall_root.position.z), float(_sm.top_boundary_z), 0.001), "top_boundary_and_wall_unchanged_at_stage2_expansion", "boundary=%.4f wall=%.4f" % [float(_sm.top_boundary_z), float(wall_root.position.z) if wall_root != null else 0.0])
	_check(_near(float(_combat.get_ball_top_z()), float(_sm.top_boundary_z), 0.001) and _near(float(_combat.ball_pool.get_top_limit(0.0)), float(_sm.top_boundary_z), 0.001), "ball_bounce_boundary_unchanged_at_stage2_expansion")
	_check(_near(float(_combat.get_enemy_zone_bounds().x), float(_sm.top_boundary_z) - float(_sm.spawn_distance), 0.001) and float(_sm.get_spawn_z()) < ground_122, "spawn_line_unchanged_beyond_screen_at_stage2_expansion", "spawn=%.4f screen_top=%.4f" % [float(_sm.get_spawn_z()), ground_122])
	_check(_tile_coverage_ok(tiles, ground_122, bottom_122), "tile_pool_covers_fixed_window_at_stage2_expansion", "top=%.3f bottom=%.3f" % [ground_122, bottom_122])
	_check(_near(float(_sm.escape_z), base_escape, 0.001), "escape_line_tracks_fixed_screen_bottom_at_stage2_expansion", "escape=%.4f base=%.4f" % [float(_sm.escape_z), base_escape])
	_check(_near(float(_combat.get_player_min_z()), pmin0, 0.01) and _near(float(_combat.get_player_max_z()), pmax0, 0.01), "player_z_bounds_unchanged_at_stage2_expansion", "min=%.3f max=%.3f" % [float(_combat.get_player_min_z()), float(_combat.get_player_max_z())])
	# Stage 3 scroll expansion: still fixed camera, sides out 2.64 total.
	_combat.apply_arena_framing(float(Data.BASE_LANE_HALF_WIDTH) * 1.571429, 1.30, true)
	var ground_130: float = float(_combat.get_screen_top_ground_z())
	var bottom_130: float = float(_combat.get_screen_bottom_ground_z())
	_check(_combat.camera.position.is_equal_approx(cam0) and _combat.camera.rotation.is_equal_approx(rot0) and _near(float(_combat.camera.fov), fov0, 0.0001) and _near(float(_combat._cam_zoom_target), 1.0, 0.001), "stage3_scroll_expansion_keeps_fixed_telephoto_camera")
	_check(_near(float(_arena.scale.x), 1.0, 0.0001) and _near(float(_arena._scroll_left_pivots[0].position.x), -3.771429, 0.001) and _near(float(_arena._scroll_right_pivots[0].position.x), 3.771429, 0.001), "stage3_scroll_expansion_slides_sides_out_3_771_no_scale")
	_check(_near(ground_130, base_ground, 0.001) and _near(bottom_130, base_bottom, 0.001), "visible_ground_window_unchanged_at_stage3_expansion", "top=%.3f bottom=%.3f" % [ground_130, bottom_130])
	_check(_near(float(_sm.top_boundary_z), base_boundary, 0.001) and wall_root != null and _near(float(wall_root.position.z), float(_sm.top_boundary_z), 0.001), "top_boundary_and_wall_unchanged_at_stage3_expansion", "boundary=%.4f" % float(_sm.top_boundary_z))
	_check(float(_sm.get_spawn_z()) < ground_130, "spawn_line_stays_offscreen_at_stage3_expansion", "spawn=%.4f screen_top=%.4f" % [float(_sm.get_spawn_z()), ground_130])
	_check(_tile_coverage_ok(tiles, ground_130, bottom_130), "tile_pool_covers_fixed_window_at_stage3_expansion", "top=%.3f bottom=%.3f" % [ground_130, bottom_130])
	_check(_near(float(_sm.escape_z), base_escape, 0.001), "escape_line_tracks_fixed_screen_bottom_at_stage3_expansion", "escape=%.4f base=%.4f" % [float(_sm.escape_z), base_escape])
	_check(_near(float(_combat.get_player_min_z()), pmin0, 0.01) and _near(float(_combat.get_player_max_z()), pmax0, 0.01), "player_z_bounds_unchanged_at_stage3_expansion")
	# Final-boss pressure still gently pulls the camera back: boundary follows live camera.
	_combat.set_pressure_feedback(1.0, true)
	_combat._update_camera(4.0)
	var ground_pressure: float = float(_combat.get_screen_top_ground_z())
	_check(ground_pressure < base_ground - 0.03, "screen_top_ground_moves_under_final_pressure", "base=%.3f pressure=%.3f" % [base_ground, ground_pressure])
	_check(_near(float(_sm.top_boundary_z), ground_pressure + inset, 0.001) and wall_root != null and _near(float(wall_root.position.z), float(_sm.top_boundary_z), 0.001), "top_boundary_and_wall_track_final_pressure", "ground=%.4f boundary=%.4f wall=%.4f" % [ground_pressure, float(_sm.top_boundary_z), float(wall_root.position.z) if wall_root != null else 0.0])
	_check(_near(float(_combat.get_ball_top_z()), ground_pressure + inset, 0.001) and _near(float(_combat.ball_pool.get_top_limit(0.0)), ground_pressure + inset, 0.001), "ball_bounce_boundary_tracks_final_pressure")
	var bottom_pressure: float = float(_combat.get_screen_bottom_ground_z())
	_check(float(_sm.get_spawn_z()) < ground_pressure and _tile_coverage_ok(tiles, ground_pressure, bottom_pressure), "spawn_offscreen_and_tiles_cover_full_screen_under_final_pressure", "spawn=%.3f top=%.3f bottom=%.3f" % [float(_sm.get_spawn_z()), ground_pressure, bottom_pressure])
	_check(bottom_pressure > 8.7 and bottom_pressure < 9.0 and float(_sm.escape_z) > bottom_pressure, "escape_line_beyond_bottom_edge_under_final_pressure", "bottom=%.3f escape=%.3f" % [bottom_pressure, float(_sm.escape_z)])
	# ---- Dynamic bottom exit line across pressure.
	var expected_escape_pressure: float = bottom_pressure + float(_sm.escape_margin)
	_check(_near(float(_sm.escape_z), expected_escape_pressure, 0.001) and float(_sm.escape_z) > 9.4, "escape_line_tracks_final_pressure_screen_bottom", "escape=%.4f expected=%.4f" % [float(_sm.escape_z), expected_escape_pressure])
	_check(_near(float(_combat.get_enemy_zone_bounds().y), float(_sm.escape_z) + 1.0, 0.001), "enemy_zone_bottom_extends_to_escape_margin")
	# Fixed backup keeps the old fixed boundaries; reset to base scroll afterwards.
	_combat.clear_pressure_feedback()
	_combat.apply_arena_framing(float(Data.BASE_LANE_HALF_WIDTH), 1.0, true)
	_combat.set_layout_mode("fixed")
	_check(_near(float(_combat.get_ball_top_z()), float(_combat.BALL_TOP_Z), 0.001), "fixed_mode_top_boundary_unchanged", "top=%.3f" % float(_combat.get_ball_top_z()))
	_fresh(true)


# ===========================================================================
# 3. Player lower-zone bounds, W never changes scroll, auto-run pose
# ===========================================================================
func _test_player_zone_and_scroll_independence() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_make_steady()
	var half: float = float(_combat.get_lane_half_width())
	var base_min: float = float(_combat.get_scroll_player_min_z())
	var base_max: float = float(_combat.get_scroll_player_max_z())
	_check(base_min < -13.5 and base_max > 6.5, "scroll_player_walkable_bounds_span_visible_battlefield", "min=%.2f max=%.2f" % [base_min, base_max])
	_player.position = Vector3(0, 0, 4.3)
	Input.action_press("move_up")
	_player.process_input(4.0, half)
	Input.action_release("move_up")
	_check(_near(float(_player.position.z), base_min, 0.001) and float(_player.position.z) < -12.0, "scroll_player_can_move_to_far_top_battlefield", "z=%.3f min=%.3f" % [float(_player.position.z), base_min])
	Input.action_press("move_down")
	_player.process_input(6.0, half)
	Input.action_release("move_down")
	_check(_near(float(_player.position.z), base_max, 0.001) and float(_player.position.z) > 6.4, "scroll_player_can_move_to_bottom_battlefield", "z=%.3f max=%.3f" % [float(_player.position.z), base_max])
	Input.action_press("move_right")
	_player.process_input(2.0, half)
	Input.action_release("move_right")
	_check(_near(float(_player.position.x), 6.05, 0.001), "scroll_player_clamped_at_x_wall", "x=%.3f" % float(_player.position.x))
	Input.action_press("move_left")
	_player.process_input(4.0, half)
	Input.action_release("move_left")
	_check(_near(float(_player.position.x), -6.05, 0.001), "scroll_player_clamped_at_left_wall", "x=%.3f" % float(_player.position.x))
	# W held: scroll speed & distance advance identically to base speed.
	_player.position = Vector3(0, 0, 4.0)
	var dist0: float = float(_sm.distance_travelled)
	var speed0: float = float(_sm.current_speed)
	Input.action_press("move_up")
	var dt: float = 1.0 / 60.0
	for i in 60:
		_player.process_input(dt, half)
		_sm.tick(dt)
	Input.action_release("move_up")
	var d_adv: float = float(_sm.distance_travelled) - dist0
	_check(absf(d_adv - 1.10) < 0.02 and _near(float(_sm.current_speed), 1.10, 0.001) and absf(float(_sm.current_speed) - speed0) < 0.001, "holding_W_never_changes_scroll_speed", "adv=%.3f speed=%.3f" % [d_adv, _sm.current_speed])
	# Auto-run pose/reactivity is active even with no item movement input.
	_player._process(0.016)
	_check(float(_player.auto_run_ratio) > 0.8, "auto_run_ratio_active_while_scrolling", "ratio=%.2f" % _player.auto_run_ratio)
	# Expanded lane: X follows lane width; Z bounds stay locked to the fixed camera window.
	_combat.apply_arena_framing(6.6 * 1.285714, 1.22, true)
	_sm.tick(dt)
	_check(_near(float(_sm.lane_width), 6.6 * 1.285714 * 2.0, 0.001), "scroll_manager_lane_width_observable_follows_stage_width", "w=%.2f" % _sm.lane_width)
	var z122_min: float = float(_combat.get_player_min_z())
	var z122_max: float = float(_combat.get_player_max_z())
	_check(_near(z122_min, base_min, 0.01) and _near(z122_max, base_max, 0.01), "player_z_bounds_stay_fixed_with_fixed_scroll_camera", "min=%.2f max=%.2f" % [z122_min, z122_max])
	_player.position = Vector3(0, 0, z122_min)
	Input.action_press("move_right")
	_player.process_input(2.0, float(_combat.get_lane_half_width()))
	Input.action_release("move_right")
	_check(_near(float(_player.position.x), 6.6 * 1.285714 - 0.55, 0.001), "player_x_bound_follows_expanded_lane", "x=%.3f" % float(_player.position.x))
	Input.action_press("move_up")
	_player.process_input(2.0, float(_combat.get_lane_half_width()))
	Input.action_release("move_up")
	_check(_near(float(_player.position.z), z122_min, 0.001), "player_clamped_at_fixed_scroll_far_top_bound", "z=%.3f" % float(_player.position.z))
	Input.action_press("move_down")
	_player.process_input(8.0, float(_combat.get_lane_half_width()))
	Input.action_release("move_down")
	_check(_near(float(_player.position.z), z122_max, 0.001), "player_clamped_at_fixed_scroll_bottom_bound", "z=%.3f" % float(_player.position.z))
	# Switching back to fixed restores the original full-lane player bounds.
	_combat.set_layout_mode("fixed")
	_check(_near(float(_combat.get_player_min_z()), float(Data.PLAYER_ZONE_MIN_Z), 0.001) and _near(float(_combat.get_player_max_z()), float(Data.PLAYER_ZONE_MAX_Z), 0.001), "fixed_mode_restores_old_player_bounds")


# ===========================================================================
# 4. Aim extremes ±72, facing/staff alignment, no backward shots
# ===========================================================================
func _test_aim_cone_and_launch() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_player.set_process(false)
	_player.position = Vector3(0, 0, 4.3)
	_check(_near(float(Data.AIM_MAX_ANGLE_DEG), 72.0, 0.001), "aim_cone_constant_kept_at_72")
	_player.aim_dir = _player.clamp_aim_direction(Vector2(10.0, 0.0))
	var right_ang: float = rad_to_deg(atan2(float(_player.aim_dir.x), -float(_player.aim_dir.y)))
	_check(_near(right_ang, 72.0, 0.01), "aim_right_clamped_to_plus_72", "ang=%.3f" % right_ang)
	for i in 240:
		_player._update_facing(0.016)
	var want_right := Vector3(float(_player.aim_dir.x), 0.0, float(_player.aim_dir.y)).normalized()
	var face_right: Vector3 = _player.get_facing_forward()
	_check(face_right.dot(want_right) > 0.999 and _near(rad_to_deg(float(_player.get_facing_yaw())), -72.0, 0.2), "facing_and_staff_reach_right_extreme", "dot=%.4f yaw=%.2f" % [face_right.dot(want_right), rad_to_deg(float(_player.get_facing_yaw()))])
	_player.aim_dir = _player.clamp_aim_direction(Vector2(-10.0, 0.0))
	for i in 240:
		_player._update_facing(0.016)
	var want_left := Vector3(float(_player.aim_dir.x), 0.0, float(_player.aim_dir.y)).normalized()
	var face_left: Vector3 = _player.get_facing_forward()
	_check(face_left.dot(want_left) > 0.999 and _near(rad_to_deg(float(_player.get_facing_yaw())), 72.0, 0.2), "facing_and_staff_reach_left_extreme", "dot=%.4f yaw=%.2f" % [face_left.dot(want_left), rad_to_deg(float(_player.get_facing_yaw()))])
	var back_clamped: Vector2 = _player.clamp_aim_direction(Vector2(0, 1))
	_check(float(back_clamped.y) < -0.25, "backward_aim_folded_into_forward_cone", str(back_clamped))
	# Launched ball follows clamped aim (right extreme), never backwards.
	_bm.enabled = false
	_bm.clear_active()
	var def = Data.ball("small")
	var rt: Dictionary = _bm._spawn_ball("temp", def, null, {"state": "ready"}, 0, Vector2(want_right.x, want_right.z), Vector2(0.0, 4.3))
	var ball = rt.node
	if ball != null:
		ball.set_physics_process(false)
		var vn: Vector2 = ball.vel.normalized()
		_check(vn.x > 0.94 and vn.y < -0.3 and absf(vn.dot(Vector2(want_right.x, want_right.z))) > 0.999, "ball_launch_direction_matches_extreme_aim", "vel=%s" % str(vn))
	else:
		_check(false, "ball_launch_direction_matches_extreme_aim", "no ball")
	_bm._free_runtime_node(rt)
	_bm.clear_active()
	_player.aim_dir = Vector2(0, -1)
	_player._update_facing(0.016)


# ===========================================================================
# 5. Enemy lifecycle: spawn beyond wall, carried + own speed, escape, elite pin, boss excluded, pooling
# ===========================================================================
func _test_enemy_lifecycle_and_pool() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_make_steady()
	var dt: float = 1.0 / 60.0
	var e = _spawn_static("mireling", 0.0, float(_sm.get_spawn_z()))
	_check(e != null and _near(float(e.position.z), float(_sm.get_spawn_z()), 0.001), "enemy_spawns_beyond_top_boundary", "z=%.2f" % float(e.position.z))
	var d0: float = float(_sm.distance_travelled)
	for i in 60:
		_sm.tick(dt)
	var carried: float = float(e.position.z) - float(_sm.get_spawn_z())
	_check(absf(carried - (float(_sm.distance_travelled) - d0)) < 0.002 and carried > 1.0, "static_enemy_carried_at_scroll_speed", "carried=%.3f scroll=%.3f" % [carried, float(_sm.distance_travelled) - d0])
	# ---- Straight-down march: X fixed, Z = scroll carry + own speed, no chasing player X.
	_clear_field()
	_make_steady()
	_player.position = Vector3(5.4, 0, 4.0)
	var kinds: Array = ["mireling", "sporeling", "skitter", "brute", "gloamjelly", "thorncast", "sporevent"]
	var marchers: Array = []
	for ki in kinds.size():
		var mk: String = str(kinds[ki])
		var mx: float = -4.8 + float(ki) * 1.55
		var mz: float = -14.0
		var me = _spawn_static(mk, mx, mz)
		me._spawn_t = me._spawn_dur
		me.attack_timer = 99.0
		me.spawn_timer = 99.0
		marchers.append({"node": me, "kind": mk, "x": float(me.position.x), "z": mz, "speed": float(me.speed)})
	var d_m0: float = float(_sm.distance_travelled)
	for i in 30:
		_sm.tick(dt)
		for rec in marchers:
			rec.node._process(dt)
	var scroll_m0: float = float(_sm.distance_travelled) - d_m0
	var march_x_ok: bool = true
	var march_z_ok: bool = true
	var march_detail: String = ""
	for rec in marchers:
		var nd = rec.node
		var want_z: float = float(rec.z) + scroll_m0 + float(rec.speed) * 0.5
		if absf(float(nd.position.x) - float(rec.x)) > 0.001:
			march_x_ok = false
			march_detail += "%s x=%.3f->%.3f " % [str(rec.kind), float(rec.x), float(nd.position.x)]
		if absf(float(nd.position.z) - want_z) > 0.04:
			march_z_ok = false
			march_detail += "%s z=%.3f want=%.3f " % [str(rec.kind), float(nd.position.z), want_z]
	_check(march_x_ok, "all_nonboss_types_march_straight_x_fixed_when_player_off_axis", march_detail)
	_check(march_z_ok, "all_nonboss_types_descend_at_scroll_plus_own_speed", march_detail)
	# ---- Ranged fires while moving (no stop / no retreat / no strafe).
	_clear_field()
	_make_steady()
	_player.position = Vector3(0, 0, 4.3)
	var e_ranged = _spawn_static("thorncast", 0.0, -2.0)
	e_ranged._spawn_t = e_ranged._spawn_dur
	e_ranged.attack_timer = 0.0
	e_ranged.windup_left = 0.0
	_combat.projectiles.reset(_combat)
	var d_r0: float = float(_sm.distance_travelled)
	var saw_shot: bool = false
	var r_frames: int = 75
	for i in r_frames:
		_sm.tick(dt)
		e_ranged._process(dt)
		if _combat.projectiles.entries.size() > 0:
			saw_shot = true
	var scroll_r: float = float(_sm.distance_travelled) - d_r0
	var ranged_want_z: float = -2.0 + scroll_r + float(e_ranged.speed) * float(r_frames) * dt
	_check(saw_shot, "ranged_fires_while_marching")
	_check(_near(float(e_ranged.position.x), 0.0, 0.001) and _near(float(e_ranged.position.z), ranged_want_z, 0.04), "ranged_march_never_stops_retreats_or_strafes", "x=%.3f z=%.3f want=%.3f" % [float(e_ranged.position.x), float(e_ranged.position.z), ranged_want_z])
	_combat.projectiles.reset(_combat)
	# ---- Melee only strikes if the player happens to be in range; it still keeps marching.
	_clear_field()
	_make_steady()
	_player.position = Vector3(0, 0, 4.3)
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	_player.debug_invincible = true
	var e_melee = _spawn_static("mireling", 0.4, 3.1)
	e_melee._spawn_t = e_melee._spawn_dur
	e_melee.attack_timer = 0.0
	_events.clear()
	var d_ml0: float = float(_sm.distance_travelled)
	for i in 36:
		_sm.tick(dt)
		e_melee._process(dt)
	var melee_want_z: float = 3.1 + (float(_sm.distance_travelled) - d_ml0) + float(e_melee.speed) * 36.0 * dt
	var melee_atk: Array = _named("on_enemy_attack")
	_check(melee_atk.size() >= 1 and str(melee_atk[0].payload.get("attack", "")) == "melee", "melee_strikes_when_player_is_in_range_while_marching", "attacks=%d" % melee_atk.size())
	_check(_near(float(e_melee.position.x), 0.4, 0.001) and _near(float(e_melee.position.z), melee_want_z, 0.04), "melee_never_stops_or_chases_to_strike", "x=%.3f z=%.3f want=%.3f" % [float(e_melee.position.x), float(e_melee.position.z), melee_want_z])
	# ---- Spawner keeps producing adds while marching straight down.
	_clear_field()
	_make_steady()
	_player.position = Vector3(0, 0, 4.3)
	var e_sp = _spawn_static("sporevent", -2.0, -6.0)
	e_sp._spawn_t = e_sp._spawn_dur
	e_sp.spawn_timer = 0.05
	_events.clear()
	var d_sp0: float = float(_sm.distance_travelled)
	for i in 60:
		_sm.tick(dt)
		e_sp._process(dt)
	var sp_want_z: float = -6.0 + (float(_sm.distance_travelled) - d_sp0) + float(e_sp.speed) * 1.0
	_check(_named("on_enemy_summon").size() >= 1, "spawner_spawns_adds_while_marching")
	_check(_near(float(e_sp.position.x), -2.0, 0.001) and _near(float(e_sp.position.z), sp_want_z, 0.04), "spawner_march_never_holds_or_chases", "x=%.3f z=%.3f want=%.3f" % [float(e_sp.position.x), float(e_sp.position.z), sp_want_z])
	# ---- Scroll-mode separation/obstacles never deflect non-boss columns.
	_clear_field()
	_make_steady()
	var sep_a = _spawn_static("mireling", 0.0, -5.0)
	var sep_b = _spawn_static("mireling", 0.1, -5.05)
	var sep_obs = _sm.spawn_obstacle(0.0, -5.0)
	_combat._separate_enemies()
	# Phase F: same-column overlap in scroll mode keeps X untouched (no lateral deflection)
	# and queues the rear monster behind the front one by the sum of footprint depths + gap.
	var sep_need: float = float(sep_a.hit_half_extents.y) + float(sep_b.hit_half_extents.y) + 0.14
	_check(_near(float(sep_a.position.x), 0.0, 0.0001) and _near(float(sep_b.position.x), 0.1, 0.0001) and _near(float(sep_a.position.z), -5.0, 0.0001) and float(sep_b.position.z) <= float(sep_a.position.z) - sep_need + 0.001 and sep_obs != null, "scroll_columns_keep_x_and_queue_rear_without_overlap", "a=(%.3f,%.3f) b=(%.3f,%.3f) need_dz=%.3f" % [float(sep_a.position.x), float(sep_a.position.z), float(sep_b.position.x), float(sep_b.position.z), sep_need])
	_sm.purge_obstacles(false)
	# ---- One monster crossing dynamic escape_z: removed, no kill/score/drop, 3 HP, pooled.
	_clear_field()
	_sd.set_director_paused(true)
	_make_steady()
	_bm.enabled = false
	_bm.clear_active()
	_player.position = Vector3(0, 0, 4.3)
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	_player.debug_invincible = false
	var hp_before: float = float(_player.hp)
	var score_before: int = int(_combat.score)
	var kills_before: int = int(_combat.kills)
	var drops_before: int = int(_dm.gem_count() + _dm.pickup_count())
	var escapes_before: int = int(_sm.enemies_escaped)
	var reuse_before: int = int(_sm.pooled_escape_reuses)
	var pooled_before: int = int(_sm.pooled_enemy_count())
	_events.clear()
	var e_esc = _spawn_static("mireling", 0.0, float(_sm.escape_z) - 0.01)
	var node_esc = e_esc
	for i in 5:
		_sm.tick(dt)
	_check(_combat.enemies.find(node_esc) < 0 and (not is_instance_valid(node_esc) or node_esc.visible == false), "escaped_ordinary_enemy_removed_and_hidden", "")
	_check(int(_combat.kills) == kills_before and int(_combat.score) == score_before, "escaped_enemy_no_kill_no_score")
	_check(_dm.gem_count() + _dm.pickup_count() == drops_before, "escaped_enemy_spawns_no_drops")
	_check(_near(float(_player.hp), hp_before - 3.0, 0.001), "escape_costs_3_hp", "hp=%.2f before=%.2f" % [_player.hp, hp_before])
	_check(_near(float(_player.invuln), 0.0, 0.001), "escape_damage_does_not_grant_iframes", "invuln=%.3f" % float(_player.invuln))
	var esc_ev: Array = _named("on_enemy_escaped")
	var dmg_ev: Array = _named("on_player_damaged")
	var src_ok: bool = false
	if not dmg_ev.is_empty():
		var di = dmg_ev[0].payload.get("damage_info", {})
		src_ok = str(di.get("source", "")) == "escaped_enemy" and bool(di.get("ignore_invuln", false)) and (di.get("tags", []) as Array).has("escape")
	_check(esc_ev.size() == 1 and int(esc_ev[0].payload.get("total_escaped", -1)) == escapes_before + 1 and src_ok, "escape_event_and_unified_damage_info", "esc=%d dmg=%d" % [esc_ev.size(), dmg_ev.size()])
	_check(int(_sm.enemies_escaped) == escapes_before + 1 and int(_sm.pooled_enemy_count()) == pooled_before + 1, "escaped_enemy_stored_in_pool")
	# Pooled node is reused by the next scroll spawn of the same kind.
	var e_re = _spawn_static("mireling", 1.0, float(_sm.get_spawn_z()))
	_check(e_re == node_esc and int(_sm.pooled_escape_reuses) == reuse_before + 1 and bool(e_re.visible) and not bool(e_re.is_dead), "escaped_enemy_node_reused_from_pool", "same=%s reuses=%d" % [str(e_re == node_esc), int(_sm.pooled_escape_reuses)])
	# ---- Every monster deducts HP even inside an existing 0.62s i-frame window (same tick batch).
	_clear_field()
	_make_steady()
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.45
	_player.debug_invincible = false
	_events.clear()
	var hp_multi: float = float(_player.hp)
	var esc_batch_before: int = int(_sm.enemies_escaped)
	for bi in 3:
		_spawn_static("mireling", -1.5 + float(bi) * 1.5, float(_sm.escape_z) - 0.01)
	_sm.tick(dt)
	var dmg_batch: Array = _named("on_player_damaged")
	var all_bypass: bool = dmg_batch.size() == 3
	for dev in dmg_batch:
		var dinfo = dev.payload.get("damage_info", {})
		if not bool(dinfo.get("ignore_invuln", false)) or str(dinfo.get("source", "")) != "escaped_enemy":
			all_bypass = false
	_check(_named("on_enemy_escaped").size() == 3 and int(_sm.enemies_escaped) == esc_batch_before + 3, "same_tick_three_escapes_all_removed", "esc=%d" % _named("on_enemy_escaped").size())
	_check(_near(float(_player.hp), hp_multi - 9.0, 0.001), "every_escape_deducts_3_hp_inside_iframe_window", "hp=%.2f before=%.2f" % [_player.hp, hp_multi])
	_check(all_bypass and _near(float(_player.invuln), 0.45, 0.001), "escape_bypasses_iframes_without_refreshing_them", "invuln=%.3f dmg_ok=%s" % [float(_player.invuln), str(all_bypass)])
	_player.invuln = 0.0
	# ---- Elite walks out like every other non-boss and damages the player.
	_clear_field()
	_make_steady()
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	_player.debug_invincible = false
	_events.clear()
	var elite_before: int = int(_sm.enemies_escaped)
	var hp_elite: float = float(_player.hp)
	var e_elite = _spawn_static("mireling", 2.0, float(_sm.escape_z) - 0.4, {"elite": true, "elite_affix": "warded"})
	for i in 40:
		_sm.tick(dt)
	_check(_combat.enemies.find(e_elite) < 0 and int(_sm.enemies_escaped) == elite_before + 1, "elite_walks_out_of_bottom_edge", "escaped=%d" % (int(_sm.enemies_escaped) - elite_before))
	_check(_near(float(_player.hp), hp_elite - 3.0, 0.001), "elite_escape_costs_3_hp", "hp=%.2f before=%.2f" % [_player.hp, hp_elite])
	# ---- Boss is never carried / never escapes by scroll.
	_clear_field()
	_sd.set_director_paused(true)
	_make_steady()
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	_player.debug_invincible = false
	var boss_before: int = int(_sm.enemies_escaped)
	var boss = _spawn_static("gravemaw", 0.0, -13.6, {"stage_boss": true})
	_combat.boss_enemy = boss
	for i in 120:
		_sm.tick(dt)
	_check(_combat.enemies.find(boss) >= 0 and _near(float(boss.position.z), -13.6, 0.001) and int(_sm.enemies_escaped) == boss_before, "boss_excluded_from_carry_and_escape", "z=%.3f" % float(boss.position.z))


# ===========================================================================
# 5b. Scroll-mode spatial formations + obstacle_mix integration
# ===========================================================================
func _entry_radius(e: Dictionary) -> float:
	if str(e.get("type", "")) == "__obstacle__":
		return 0.68
	var k: String = str(e.get("type", ""))
	return float(Data.enemy(k).radius) if Data.has_enemy(k) else 0.72


func _test_scroll_formations() -> void:
	var patterns: Array = ["row", "block", "wedge", "side_columns", "big_escort", "obstacle_mix"]
	var all_ok: bool = true
	var overlap_ok: bool = true
	var wall_ok: bool = true
	var detail: String = ""
	for pattern in patterns:
		for half in [6.6, 6.6 * 1.285714, 6.6 * 1.571429]:
			for seg in [0, 1, 2]:
				var entries: Array = Formation.expand_scroll_group({"formation": pattern, "kind": "mireling", "count": 5, "center_x": 0.0}, float(half), 0, seg)
				if entries.size() != 5:
					all_ok = false
					detail += "%s size=%d; " % [pattern, entries.size()]
				var obs_count: int = 0
				for i in entries.size():
					var e: Dictionary = entries[i]
					if str(e.get("formation", "")) != str(pattern):
						all_ok = false
					if str(e.get("type", "")) == "__obstacle__":
						obs_count += 1
					var rad: float = _entry_radius(e)
					if absf(float(e.get("x", 0.0))) > float(half) - rad * 0.5:
						wall_ok = false
						detail += "%s wall x=%.2f half=%.2f; " % [pattern, float(e.x), float(half)]
					if i > 0 and float(e.get("dist", 0.0)) < float(entries[i - 1].get("dist", 0.0)) - 0.0001:
						all_ok = false
					for j in range(i + 1, entries.size()):
						var o: Dictionary = entries[j]
						if absf(float(e.get("dist", 0.0)) - float(o.get("dist", 0.0))) <= 0.02:
							var gap: float = absf(float(e.get("x", 0.0)) - float(o.get("x", 0.0)))
							var need: float = _entry_radius(e) + _entry_radius(o) + 0.05
							if gap < need:
								overlap_ok = false
								detail += "%s overlap half=%.1f seg=%d gap=%.2f need=%.2f; " % [pattern, float(half), seg, gap, need]
				if pattern == "obstacle_mix" and obs_count != 1:
					all_ok = false
					detail += "obstacle_mix obs=%d; " % obs_count
				elif pattern != "obstacle_mix" and obs_count != 0:
					all_ok = false
					detail += "%s unexpected obs; " % pattern
	_check(all_ok, "scroll_formations_entries_count_fields_sorted", detail)
	_check(overlap_ok, "scroll_formations_no_same_distance_overlap", detail)
	_check(wall_ok, "scroll_formations_no_wall_spawn_across_widths", detail)
	# big_escort includes a real big unit; obstacle_mix carries an obstacle entry.
	var be: Array = Formation.expand_scroll_group({"formation": "big_escort", "kind": "skitter", "count": 5, "center_x": 0.0}, 6.6, 0, 1)
	_check(str(be[0].get("type", "")) == "brute", "big_escort_uses_big_center_unit", str(be[0]))
	# Integration through StageDirector distance queue + spawned enemies at spawn_z.
	_fresh(true)
	_sd.set_director_paused(false)
	_combat.set_process(false)
	_player.set_process(false)
	_player.debug_invincible = true
	_bm.enabled = false
	_sd._scroll_spawn_dist_timer = 999.0
	_sd._scroll_formation_timer = 0.0
	_sd.spawn_budget = 8.0
	_sm.current_speed = float(_sm.scroll_speed)
	var dt: float = 1.0 / 60.0
	var max_alive_seen: int = 0
	var spawn_z_ok: bool = true
	for i in 120:
		_sm.tick(dt)
		_sd.update(dt)
		max_alive_seen = maxi(max_alive_seen, int(_combat.get_living_enemy_count()) + int(_sm.obstacle_count()))
		for e in _combat.enemies:
			if e != null and is_instance_valid(e) and float(e._spawn_t) < 0.2 and absf(float(e.position.z) - float(_sm.get_spawn_z())) > 0.9:
				# moving enemies may already have been carried; only flag impossible overshoot
				if float(e.position.z) < float(_sm.get_spawn_z()) - 0.1:
					spawn_z_ok = false
	var form_spawns: Array = _named("on_enemy_spawned")
	var any_formation: bool = false
	for ev in form_spawns:
		if str(ev.payload.get("formation", "")) != "":
			any_formation = true
	_check(any_formation and max_alive_seen >= 2, "scroll_formation_spawns_through_director_distance_queue", "spawned=%d max_payload=%d" % [form_spawns.size(), max_alive_seen])
	_check(spawn_z_ok, "scroll_formation_spawns_never_behind_spawn_line")


# ===========================================================================
# 6. Balls: top energy wall, side walls, enemy bounce, obstacle bounce, pooling
# ===========================================================================
func _test_ball_bounces_and_pool() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_make_steady()
	_player.position = Vector3(0, 0, 4.3)
	_bm.enabled = false
	_bm.clear_active()
	var def = Data.ball("small")
	var dt: float = 1.0 / 60.0
	# --- Invisible top bounce boundary (no visible wall/rail flash)
	_events.clear()
	var rt_top: Dictionary = _bm._spawn_ball("temp", def, null, {"state": "ready"}, 0, Vector2(0, -1), Vector2(0, float(_sm.top_boundary_z) + 1.2))
	var b_top = rt_top.node
	b_top.set_physics_process(false)
	var top_bounced: bool = false
	for i in 45:
		b_top._physics_process(dt)
		if float(b_top.vel.y) > 0.5:
			top_bounced = true
			break
	var top_wall_ev: Array = _named("on_ball_bounce_wall")
	var top_ev_ok: bool = false
	for ev in top_wall_ev:
		var n = ev.payload.get("normal", Vector2.ZERO)
		if n is Vector2 and float(n.y) > 0.5:
			top_ev_ok = true
	_check(top_bounced and top_ev_ok, "ball_bounces_off_top_energy_wall_at_ball_top_z", "vel.y=%.2f ev=%d" % [float(b_top.vel.y), top_wall_ev.size()])
	_check(_arena._scroll_energy_wall_root != null and _arena._scroll_energy_wall_root.get_child_count() == 0, "top_bounce_boundary_stays_invisible", "children=%d" % (_arena._scroll_energy_wall_root.get_child_count() if _arena._scroll_energy_wall_root != null else -1))
	_check(float(b_top.position.z) >= float(_sm.top_boundary_z) + 0.3, "ball_never_passes_top_boundary", "z=%.3f top=%.3f" % [float(b_top.position.z), float(_sm.top_boundary_z)])
	_check(_near(float(b_top.position.z), float(_sm.top_boundary_z) + float(b_top.collision_radius), 0.15), "ball_bounce_contact_near_dynamic_top_limit", "z=%.3f limit=%.3f" % [float(b_top.position.z), float(_sm.top_boundary_z) + float(b_top.collision_radius)])
	_bm._free_runtime_node(rt_top)
	_bm.clear_active()
	# --- Side wall bounce
	_events.clear()
	var wall_lim: float = _bm.get_wall_limit(0.342)
	var rt_side: Dictionary = _bm._spawn_ball("temp", def, null, {"state": "ready"}, 0, Vector2(1, -0.25).normalized(), Vector2(wall_lim - 0.25, -2.0))
	var b_side = rt_side.node
	b_side.set_physics_process(false)
	var side_bounced: bool = false
	for i in 30:
		b_side._physics_process(dt)
		if float(b_side.vel.x) < -0.5:
			side_bounced = true
			break
	_check(side_bounced and float(b_side.position.x) <= wall_lim + 0.01, "ball_bounces_off_side_wall", "x=%.3f limit=%.3f" % [float(b_side.position.x), wall_lim])
	_bm._free_runtime_node(rt_side)
	_bm.clear_active()
	# --- Enemy bounce + damage
	_clear_field()
	_make_steady()
	_events.clear()
	var brute = _spawn_static("brute", 0.0, -5.0)
	var brute_hp0: float = float(brute.hp)
	var rt_en: Dictionary = _bm._spawn_ball("temp", def, null, {"state": "ready"}, 0, Vector2(0, -1), Vector2(0, -3.2))
	var b_en = rt_en.node
	b_en.set_physics_process(false)
	var enemy_bounced: bool = false
	for i in 30:
		b_en._physics_process(dt)
		if float(b_en.vel.y) > 0.5:
			enemy_bounced = true
			break
	_check(enemy_bounced and float(brute.hp) < brute_hp0 and _named("on_ball_hit_enemy").size() == 1, "ball_bounces_off_enemy_and_deals_damage", "hp=%.1f ev=%d" % [float(brute.hp), _named("on_ball_hit_enemy").size()])
	_bm._free_runtime_node(rt_en)
	_bm.clear_active()
	# --- Obstacle bounce (solid pooled monolith)
	_clear_field()
	_make_steady()
	_events.clear()
	var obs = _sm.spawn_obstacle(0.0, -6.0)
	obs.set_process(false)
	var wall_ev_before: int = _named("on_ball_bounce_wall").size()
	var rt_ob: Dictionary = _bm._spawn_ball("temp", def, null, {"state": "ready"}, 0, Vector2(0, -1), Vector2(0, -4.2))
	var b_ob = rt_ob.node
	b_ob.set_physics_process(false)
	var obs_bounced: bool = false
	for i in 30:
		b_ob._physics_process(dt)
		if float(b_ob.vel.y) > 0.5:
			obs_bounced = true
			break
	_check(obs_bounced and _named("on_obstacle_bounce").size() == 1 and _sm.obstacle_count() == 1, "ball_bounces_off_scroll_obstacle", "vel.y=%.2f ev=%d" % [float(b_ob.vel.y), _named("on_obstacle_bounce").size()])
	_check(_named("on_ball_bounce_wall").size() == wall_ev_before, "obstacle_bounce_not_reported_as_wall_bounce")
	_bm._free_runtime_node(rt_ob)
	_bm.clear_active()
	# --- Obstacle pushes player out of its circle + recycled at despawn
	_player.position = Vector3(0.0, 0, float(obs.position.z))
	Input.action_release("move_up")
	_player.process_input(0.016, float(_combat.get_lane_half_width()))
	var pd: float = Vector2(float(_player.position.x), float(_player.position.z)).distance_to(Vector2(float(obs.position.x), float(obs.position.z)))
	_check(pd >= 0.42 + float(obs.radius) - 0.01, "obstacle_pushes_player_out", "dist=%.3f" % pd)
	_sm.current_speed = float(_sm.scroll_speed)
	var obs_before_pool: int = _sm._free_obstacles.size()
	for i in 900:
		_sm.tick(dt)
		if _sm.obstacle_count() == 0:
			break
	_check(_sm.obstacle_count() == 0 and _sm._free_obstacles.size() > obs_before_pool, "obstacle_recycled_at_despawn")
	# --- Ball pooling by ball id (scroll mode)
	_clear_field()
	_make_steady()
	_bm.enabled = false
	_bm.small_slots[0].state = "ready"
	_bm.small_slots[0].runtime = {}
	var launched_a: bool = bool(_bm._launch_small(0, Vector2(0, -1), Vector2(0, 4.3)))
	var rt_a: Dictionary = _bm.small_slots[0].runtime
	var node_a = rt_a.node
	_check(launched_a and rt_a.get("node", null) != null, "setup_direct_small_launch_returns_runtime")
	node_a.set_physics_process(false)
	var pooled0: int = int(_bm.pooled_ball_count())
	_bm._free_runtime_node(rt_a)
	_bm.small_slots[0].runtime = {}
	_bm.small_slots[0].state = "ready"
	var pooled1: int = int(_bm.pooled_ball_count())
	_check(pooled1 == pooled0 + 1 and not bool(node_a.visible) and not node_a.is_physics_processing(), "finished_ball_returned_to_pool_hidden", "pool=%d" % pooled1)
	var launched_b: bool = bool(_bm._launch_small(0, Vector2(0, -1), Vector2(0, 4.3)))
	var rt_b: Dictionary = _bm.small_slots[0].runtime
	var node_b = rt_b.node
	node_b.set_physics_process(false)
	_check(launched_b and node_b == node_a and int(_bm.pooled_ball_count()) == pooled0 and bool(node_b.visible) and int(rt_b.get("level", 0)) == 1, "ball_node_reused_from_pool_by_ball_id", "same=%s" % str(node_b == node_a))
	_bm._free_runtime_node(rt_b)
	_bm.small_slots[0].runtime = {}
	_bm.small_slots[0].state = "ready"
	_bm.clear_active()
	_check(int(_bm.pooled_ball_count()) == 0, "ball_pool_flushed_on_clear")


# ===========================================================================
# 6b. Catch immediate refire (scroll) vs fixed, miss reload cooldown
# ===========================================================================
func _prep_shooting_rig() -> void:
	for s in _bm.special_slots:
		s["state"] = "empty"
		s["runtime"] = {}
		s["timer_left"] = 0.0
	for s in _bm.small_slots:
		s["state"] = "ready"
		s["runtime"] = {}
		s["timer_left"] = 0.0
		s["ready_since"] = 0.0
	_bm.fire_timer = 0.0
	_bm.clock = 0.0
	_bm.catches = 0
	_bm.misses = 0
	_bm.total_fired = 0
	_bm.enabled = true


func _test_catch_immediate_and_miss_reload() -> void:
	# --- Scroll mode: catch refunds global fire gate -> next ready slot fires in same update.
	_fresh(true)
	_sd.set_director_paused(true)
	_make_steady()
	_player.position = Vector3(0, 0, 4.3)
	_prep_shooting_rig()
	var aim := Vector2(0, -1)
	_bm.update(0.016, true, aim, Vector2(0, 4.3))
	var n_small: int = _bm.small_slots.size()
	_check(n_small >= 2 and str(_bm.small_slots[0].state) == "in_flight" and int(_bm.total_fired) == 1, "first_small_ball_launched", "n=%d fired=%d" % [n_small, int(_bm.total_fired)])
	var rt0: Dictionary = _bm.small_slots[0].runtime
	var b0 = rt0.node
	b0.set_physics_process(false)
	var ft_before: float = float(_bm.fire_timer)
	b0.position = Vector3(0.0, 0.86, 3.1)  # within 1.32 catch radius of player at 4.3
	rt0["armed"] = true
	_bm.update(0.016, true, aim, Vector2(0, 4.3))
	_check(int(_bm.catches) == 1 and str(_bm.small_slots[0].state) == "ready", "catch_makes_slot_ready", "catches=%d state=%s" % [int(_bm.catches), str(_bm.small_slots[0].state)])
	_check(int(_bm.total_fired) == 2 and str(_bm.small_slots[1].state) == "in_flight" and ft_before > 0.4, "scroll_catch_immediate_refire_same_tick", "fired=%d ft_before=%.2f slot1=%s" % [int(_bm.total_fired), ft_before, str(_bm.small_slots[1].state)])
	if _bm.small_slots[1].runtime.get("node", null) != null:
		_bm.small_slots[1].runtime.node.set_physics_process(false)
	_bm.enabled = false
	_bm.clear_active()

	# --- Fixed mode contrast: catch readies the slot but the global gate still waits.
	_fresh(false)
	_sd.set_director_paused(true)
	_player.position = Vector3(0, 0, 4.3)
	_prep_shooting_rig()
	_bm.update(0.016, true, aim, Vector2(0, 4.3))
	var rt0f: Dictionary = _bm.small_slots[0].runtime
	var b0f = rt0f.node
	b0f.set_physics_process(false)
	var ft_fixed_before: float = float(_bm.fire_timer)
	b0f.position = Vector3(0.0, 0.86, 3.1)
	rt0f["armed"] = true
	_bm.update(0.016, true, aim, Vector2(0, 4.3))
	_check(int(_bm.catches) == 1 and int(_bm.total_fired) == 1 and float(_bm.fire_timer) > 0.3 and ft_fixed_before > 0.4, "fixed_catch_keeps_global_gate_unchanged", "fired=%d ft=%.2f" % [int(_bm.total_fired), float(_bm.fire_timer)])
	_bm.enabled = false
	_bm.clear_active()

	# --- Scroll mode miss below screen -> existing short reload, then ready & fires.
	_fresh(true)
	_sd.set_director_paused(true)
	_make_steady()
	_player.position = Vector3(0, 0, 4.3)
	_prep_shooting_rig()
	_bm.update(0.016, true, aim, Vector2(0, 4.3))
	var rt_m: Dictionary = _bm.small_slots[0].runtime
	var b_m = rt_m.node
	b_m.set_physics_process(false)
	b_m.position = Vector3(0.0, 0.86, 6.6)  # past BALL_MISS_Z = 6.3
	_bm.update(0.016, false, aim, Vector2(0, 4.3))
	var reload_total: float = float(_bm.small_slots[0].timer_total)
	_check(int(_bm.misses) == 1 and str(_bm.small_slots[0].state) == "reloading" and reload_total > 0.2 and reload_total < 0.6, "miss_below_screen_enters_short_reload", "misses=%d state=%s reload=%.3f" % [int(_bm.misses), str(_bm.small_slots[0].state), reload_total])
	var waits: float = 0.0
	while str(_bm.small_slots[0].state) == "reloading" and waits < 1.5:
		_bm.update(0.02, false, aim, Vector2(0, 4.3))
		waits += 0.02
	_check(str(_bm.small_slots[0].state) == "ready" and absf(waits - reload_total) < 0.08, "miss_reload_completes_in_expected_time", "waited=%.2f reload=%.2f" % [waits, reload_total])
	_bm.fire_timer = 0.0
	_bm.update(0.016, true, aim, Vector2(0, 4.3))
	var relaunched_any: bool = false
	for s in _bm.small_slots:
		if str(s.get("state", "")) == "in_flight":
			relaunched_any = true
	_check(int(_bm.total_fired) == 2 and relaunched_any, "ball_relaunches_after_reload", "fired=%d any=%s" % [int(_bm.total_fired), str(relaunched_any)])
	_bm.enabled = false
	_bm.clear_active()

	# --- Scroll mode: player at the new bottom battlefield edge can still fire/catch; miss line follows.
	_fresh(true)
	_sd.set_director_paused(true)
	_make_steady()
	_player.position = Vector3(0, 0, float(_combat.get_player_max_z()) - 0.05)
	var bottom_z: float = float(_player.position.z)
	_check(_near(float(_combat.get_ball_miss_z()), bottom_z + 0.35, 0.001), "ball_miss_line_follows_player_at_bottom", "miss=%.3f player=%.3f" % [float(_combat.get_ball_miss_z()), bottom_z])
	_prep_shooting_rig()
	var bottom_origin := Vector2(0, bottom_z)
	_bm.update(0.016, true, aim, bottom_origin)
	var rt_bt: Dictionary = _bm.small_slots[0].runtime
	var b_bt = rt_bt.node
	b_bt.set_physics_process(false)
	_check(str(_bm.small_slots[0].state) == "in_flight" and int(_bm.misses) == 0, "ball_fires_at_bottom_edge_without_instant_miss", "state=%s misses=%d" % [str(_bm.small_slots[0].state), int(_bm.misses)])
	b_bt.position = Vector3(0.0, 0.86, bottom_z - 0.4)
	rt_bt["armed"] = true
	_bm.update(0.016, true, aim, bottom_origin)
	_check(int(_bm.catches) == 1 and int(_bm.total_fired) == 2, "ball_catches_and_refires_at_bottom_edge", "catches=%d fired=%d" % [int(_bm.catches), int(_bm.total_fired)])
	if _bm.small_slots[1].runtime.get("node", null) != null:
		_bm.small_slots[1].runtime.node.set_physics_process(false)
	_bm.enabled = false
	_bm.clear_active()
	_prep_shooting_rig()
	_bm.update(0.016, true, aim, bottom_origin)
	var rt_bm2: Dictionary = _bm.small_slots[0].runtime
	var b_bm2 = rt_bm2.node
	b_bm2.set_physics_process(false)
	b_bm2.position = Vector3(0.0, 0.86, float(_combat.get_ball_miss_z()) + 0.15)
	_bm.update(0.016, false, aim, bottom_origin)
	_check(int(_bm.misses) == 1 and str(_bm.small_slots[0].state) == "reloading", "ball_misses_past_dynamic_line_at_bottom", "misses=%d state=%s" % [int(_bm.misses), str(_bm.small_slots[0].state)])
	_bm.enabled = false
	_bm.clear_active()


# ===========================================================================
# 7. Pickups: scroll drift, magnet collect, despawn/recycle/pool, fixed clamp
# ===========================================================================
func _test_pickups_scroll_magnet_despawn_pool() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_make_steady()
	_player.position = Vector3(0, 0, 4.3)
	_dm.clear()
	_dm._rng.seed = 123456
	var dt: float = 1.0 / 60.0
	# Non-magnet drift for gem + gold + shard far from player
	_dm.spawn_xp(Vector2(0.0, -8.0), 4)
	_dm.spawn_gold(Vector2(1.5, -8.0), 2, 1)
	_dm.spawn_material(Vector2(-1.5, -8.0), "ember_shard", 1)
	var gem = _dm.gems[0]
	var gold = _dm.gold_coins[0]
	var shard = _dm.shards[0]
	var gz0: float = float(gem.pos.y)
	var oz0: float = float(gold.pos.y)
	var sz0: float = float(shard.pos.y)
	var d0: float = float(_sm.distance_travelled)
	for i in 60:
		_sm.tick(dt)
		_dm.update(dt)
	var moved_scroll: float = float(_sm.distance_travelled) - d0
	_check(moved_scroll > 1.0 and float(gem.pos.y) - gz0 > 0.85, "xp_gem_drifts_with_scroll", "dz=%.3f scroll=%.3f" % [float(gem.pos.y) - gz0, moved_scroll])
	_check(float(gold.pos.y) - oz0 > 0.85 and float(shard.pos.y) - sz0 > 0.85, "gold_and_shard_drift_with_scroll", "gold=%.3f shard=%.3f" % [float(gold.pos.y) - oz0, float(shard.pos.y) - sz0])
	_check(_near(float(gem.pos.y) - gz0, moved_scroll, 0.2) and _near(float(gold.pos.y) - oz0, moved_scroll, 0.2), "pickup_drift_matches_scroll_distance", "gem=%.3f gold=%.3f scroll=%.3f" % [float(gem.pos.y) - gz0, float(gold.pos.y) - oz0, moved_scroll])
	# Magnet: gold placed within pickup_radius*2.5 (=3.75) flies in and is collected.
	_dm.clear()
	_events.clear()
	_player.position = Vector3(0, 0, 4.3)
	var gold_before: int = int(_combat.upgrade_manager.gold)
	var coins_before: int = int(_dm.total_gold_collected)
	_dm.spawn_gold(Vector2(0.6, 4.9), 3, 1)
	var g_mag = _dm.gold_coins[0]
	var start_d: float = Vector2(float(g_mag.pos.x), float(g_mag.pos.y)).distance_to(Vector2(0, 4.3))
	for i in 120:
		_sm.tick(dt)
		_dm.update(dt)
		if _dm.gold_coins.is_empty():
			break
	_check(_dm.gold_coins.is_empty() and int(_dm.total_gold_collected) == coins_before + 3 and int(_combat.upgrade_manager.gold) == gold_before + 3, "pickup_magnet_pulls_and_collects_gold", "start_dist=%.2f collected=%d" % [start_d, int(_dm.total_gold_collected) - coins_before])
	_check(_named("on_gold_collected").size() == 1, "pickup_magnet_emits_collect_event")
	# Despawn past scroll despawn line: removed with no XP and node recycled to pool.
	_dm.clear()
	_dm._rng.seed = 2222
	_player.position = Vector3(0, 0, 0.8)  # far from z=6.8 pickup (> magnet radius)
	_player.debug_invincible = true
	var xp_before: float = float(_combat.upgrade_manager.xp)
	var total_coll_before: int = int(_dm.total_collected)
	var pool_before: int = int(_dm.pooled_pickup_count())
	_dm.spawn_xp(Vector2(0.0, 7.0), 4)
	var gem_d = _dm.gems[0]
	gem_d.vel = Vector2.ZERO
	gem_d.magnet = false
	# Keep it outside the magnet radius by moving it sideways at spawn edge: use direct entry pos
	gem_d.pos = Vector2(5.4, 7.4)
	gem_d.node.position = Vector3(5.4, 0.08, 7.4)
	for i in 90:
		_sm.tick(dt)
		_dm.update(dt)
		if _dm.gems.is_empty():
			break
	_check(_dm.gems.is_empty() and int(_dm.total_collected) == total_coll_before and _near(float(_combat.upgrade_manager.xp), xp_before, 0.001), "pickup_despawns_past_recycle_line_no_xp", "gems=%d" % _dm.gem_count())
	_check(int(_dm.pooled_pickup_count()) == pool_before + 1, "despawned_pickup_recycled_to_pool", "pool=%d" % int(_dm.pooled_pickup_count()))
	# Pool reuse: spawn_xp again takes a pooled node.
	var pcount0: int = int(_dm.pooled_pickup_count())
	_player.position = Vector3(0, 0, 4.3)
	_dm.spawn_xp(Vector2(0.0, -2.0), 4)
	_check(int(_dm.pooled_pickup_count()) == pcount0 - 1 and _dm.gems.size() == 1, "pickup_pool_reused_on_next_spawn", "pool=%d" % int(_dm.pooled_pickup_count()))
	# Fixed mode keeps old floor clamp near z=4.2 (no scroll drift)
	_fresh(false)
	_sd.set_director_paused(true)
	_player.position = Vector3(0, 0, -5.0)
	_dm.clear()
	_dm.spawn_gold(Vector2(0.0, 4.1), 2, 1)
	var g_fix = _dm.gold_coins[0]
	g_fix.vel = Vector2.ZERO
	g_fix.magnet = false
	for i in 30:
		_dm.update(dt)
	_check(float(g_fix.pos.y) <= 4.21 and _dm.gold_coins.size() == 1, "fixed_pickup_floor_clamp_unchanged", "z=%.3f" % float(g_fix.pos.y))




# ===========================================================================
# 8. Boss no-lock / continuing adds / reverse pulse / expansion + reactor + resume
# ===========================================================================
func _test_boss_no_lock_reverse_expand_resume() -> void:
	_fresh(true)
	_sd.set_director_paused(false)
	_combat.set_process(false)
	_player.set_process(false)
	_player.debug_invincible = true
	_player.position = Vector3(0, 0, 4.0)
	_bm.enabled = false
	_sm.segment_distance = 208.8
	_sm.current_speed = float(_sm.scroll_speed)
	_sd._scroll_spawn_dist_timer = 999.0
	_sd._scroll_formation_timer = 999.0
	_sd.spawn_budget = 0.0
	_sm.spawn_obstacle(1.8, 0.5)
	var dt: float = 1.0 / 60.0
	var warned: bool = false
	for i in 300:
		_sm.tick(dt)
		_sd.update(dt)
		if str(_sd.state) == "boss_warning":
			warned = true
			break
	_check(warned and _near(float(_sd.progress), 1.0, 0.001) and _named("on_segment_completed").size() >= 1, "distance_full_triggers_boss_warning_and_segment_completed", "state=%s progress=%.3f" % [str(_sd.state), _sd.progress])
	var cam_base: Vector3 = _combat.camera.position
	var rot_base: Vector3 = _combat.camera.rotation
	var ground_base: float = float(_combat.get_screen_top_ground_z())
	var dist_warn0: float = float(_sm.distance_travelled)
	for i in 45:  # 0.75s into the 2.2s warning: still scrolling at full speed while the arena widens
		_combat._update_camera(dt)
		_sm.tick(dt)
		_sd.update(dt)
		_arena._update_scroll_visuals(dt)
	_check(float(_sm.current_speed) > 1.05 and bool(_sm.is_scrolling) and float(_sm.distance_travelled) > dist_warn0 + 0.75, "boss_warning_keeps_scrolling_forward", "spd=%.3f adv=%.3f" % [float(_sm.current_speed), float(_sm.distance_travelled) - dist_warn0])
	var warning_mid_mult: float = float(_sd.arena_multiplier)
	var warn_delta: float = 6.6 * (warning_mid_mult - 1.0)
	_check(warning_mid_mult > 1.0 and warning_mid_mult < 1.285714 and _near(float(_combat.lane_half_width), 6.6 * warning_mid_mult, 0.002) and _near(float(_combat._cam_zoom_target), 1.0, 0.001) and _near(float(_arena.scale.x), 1.0, 0.0001) and _near(float(_arena._scroll_right_pivots[0].position.x), warn_delta, 0.01) and _combat.camera.position.is_equal_approx(cam_base) and _combat.camera.rotation.is_equal_approx(rot_base) and _near(float(_combat.get_screen_top_ground_z()), ground_base, 0.001), "preboss_inworld_widening_runs_during_warning_with_fixed_camera", "mult=%.3f half=%.3f pivot=%.3f zoomT=%.3f" % [warning_mid_mult, _combat.lane_half_width, float(_arena._scroll_right_pivots[0].position.x), _combat._cam_zoom_target])
	_check(_sm.obstacle_count() == 1, "obstacles_not_purged_during_boss_warning", "n=%d" % _sm.obstacle_count())
	_check(not bool(_arena._scroll_gate_root.visible) and float(_arena._scroll_gate_target) < 0.01, "boss_gate_seal_stays_hidden_during_warning", "target=%.2f alpha=%.2f" % [float(_arena._scroll_gate_target), float(_arena._scroll_gate_alpha)])
	var spawned_boss: bool = false
	for i in 300:
		_combat._update_camera(dt)
		_sm.tick(dt)
		_sd.update(dt)
		_arena._update_scroll_visuals(dt)
		if str(_sd.state) == "miniboss" and _combat.boss_enemy != null:
			spawned_boss = true
			break
	_check(spawned_boss and str(_sd.state) == "miniboss" and _combat.boss_enemy != null and bool(_combat.boss_enemy.is_boss), "first_miniboss_spawns_after_warning", "boss=%s" % (str(_combat.boss_enemy.kind) if _combat.boss_enemy != null else "none"))
	_check(_near(float(_sd.arena_multiplier), 1.285714, 0.001) and _near(float(_combat.lane_half_width), 8.485714, 0.001) and _near(float(_combat.arena.scale.x), 1.0, 0.0001) and _near(float(_arena._scroll_right_pivots[0].position.x), 1.885714, 0.001) and _near(float(_combat._cam_zoom_target), 1.0, 0.001) and _combat.camera.position.is_equal_approx(cam_base) and _combat.camera.rotation.is_equal_approx(rot_base) and _near(float(_combat.get_screen_top_ground_z()), ground_base, 0.001), "preboss_widening_to_9_7_completes_inworld_before_miniboss_spawns", "mult=%.3f half=%.3f pivot=%.3f zoomT=%.3f" % [_sd.arena_multiplier, _combat.lane_half_width, float(_arena._scroll_right_pivots[0].position.x), _combat._cam_zoom_target])
	_check(_named("on_arena_expand_started").size() == 1 and _named("on_arena_expanded").size() == 1, "preboss_expand_events_fired_before_miniboss", "started=%d expanded=%d" % [_named("on_arena_expand_started").size(), _named("on_arena_expanded").size()])
	var boss = _combat.boss_enemy
	var boss_z0: float = float(boss.position.z)
	var entry_z: float = float(_sm.get_boss_entry_z())
	_check(_near(boss_z0, entry_z, 0.01) and boss_z0 > float(_sm.top_boundary_z) and boss_z0 < float(_player.position.z), "miniboss_spawns_at_dynamic_screen_entry_z", "z=%.3f entry=%.3f" % [boss_z0, entry_z])
	_check(float(_sm.current_speed) > 1.05 and bool(_sm.is_scrolling), "miniboss_spawn_does_not_lock_scroll", "spd=%.3f" % float(_sm.current_speed))
	_check(int(_sd.get_live_alive_cap()) == int(_sd.definition.max_alive_enemies), "miniboss_scroll_mode_reports_normal_alive_cap", "cap=%d" % int(_sd.get_live_alive_cap()))
	_check(_sm.obstacle_count() == 1 and float(_arena._scroll_gate_target) == 0.0 and not bool(_arena._scroll_gate_root.visible), "no_obstacle_purge_or_gate_seal_on_miniboss_spawn", "obs=%d gate=%.2f" % [_sm.obstacle_count(), float(_arena._scroll_gate_target)])
	# After the boss appears, normal small monsters keep spawning at the dynamic top spawn line.
	_events.clear()
	_sd._scroll_spawn_dist_timer = 0.0
	_sd._scroll_formation_timer = 999.0
	_sd.spawn_budget = 4.0
	_sm.tick(dt)
	_sd.update(dt)
	var new_mobs: Array = []
	for e0 in _combat.enemies:
		if e0 != null and is_instance_valid(e0) and not bool(e0.is_boss):
			new_mobs.append(e0)
	_check(new_mobs.size() >= 1, "normal_monsters_continue_spawning_after_miniboss_spawns", "mobs=%d" % new_mobs.size())
	var spawn_pos_ok: bool = new_mobs.size() >= 1
	for e1 in new_mobs:
		if absf(float(e1.position.z) - float(_sm.get_spawn_z())) > 0.02:
			spawn_pos_ok = false
	_check(spawn_pos_ok, "post_boss_spawns_use_dynamic_top_spawn_line", "z0=%.3f spawn=%.3f" % [float(new_mobs[0].position.z) if new_mobs.size() >= 1 else 0.0, float(_sm.get_spawn_z())])
	var dist_post0: float = float(_sm.distance_travelled)
	for i in 60:
		_sm.tick(dt)
		_sd.update(dt)
		_arena._update_scroll_visuals(dt)
	_check(float(_sm.distance_travelled) > dist_post0 + 1.0 and float(_sm.current_speed) > 1.05 and bool(_sm.is_scrolling), "miniboss_fight_keeps_scrolling_forward", "adv=%.3f spd=%.3f" % [float(_sm.distance_travelled) - dist_post0, float(_sm.current_speed)])
	_check(_near(float(boss.position.z), boss_z0, 0.001), "boss_excluded_from_scroll_carry_during_fight", "z=%.3f" % float(boss.position.z))
	# Boss still chases the player (exception to straight-down monsters).
	_player.position = Vector3(4.0, 0, 2.0)
	boss._spawn_t = boss._spawn_dur
	boss.attack_timer = 99.0
	boss.windup_left = 0.0
	boss.special_timer = 99.0
	boss.summon_timer = 99.0
	var bx0: float = float(boss.position.x)
	var bz0: float = float(boss.position.z)
	boss._process(0.5)
	_check(float(boss.position.x) > bx0 + 0.05 and float(boss.position.z) > bz0 + 0.1, "boss_still_chases_player_while_corridor_scrolls", "x=%.3f->%.3f z=%.3f->%.3f" % [bx0, float(boss.position.x), bz0, float(boss.position.z)])
	boss.set_process(false)
	# Reverse pulse triggered via boss phase event: scroll still runs, world steps back briefly then resumes.
	_sd.set_director_paused(true)
	var e_rev = _spawn_static("mireling", 0.0, 2.0)
	e_rev.position.z = 2.0
	var e_rev_z0: float = 2.0
	var boss_z_rev0: float = float(boss.position.z)
	_events.clear()
	_combat.events.trigger("on_boss_phase_changed", {"enemy": boss, "phase": 2, "name": "second", "color": Color.WHITE})
	_check(float(_sm.reverse_timer) > 0.3, "boss_phase_event_triggers_reverse_pulse", "timer=%.2f" % _sm.reverse_timer)
	var min_speed: float = 0.0
	var min_moved: float = 0.0
	for i in 80:  # 1.33s covers 0.6s reverse + return to full forward speed
		_sm.tick(dt)
		min_speed = minf(min_speed, float(_sm.current_speed))
		min_moved = minf(min_moved, float(e_rev.position.z) - e_rev_z0)
	_check(min_speed < -0.5 and min_moved < -0.1 and min_moved > -0.35, "reverse_pulse_moves_world_backward_briefly", "min_spd=%.2f min_dz=%.3f" % [min_speed, min_moved])
	_check(_near(float(boss.position.z), boss_z_rev0, 0.001), "boss_not_moved_by_reverse_pulse", "z=%.3f" % float(boss.position.z))
	_check(float(_sm.current_speed) > 1.0 and bool(_sm.is_scrolling) and float(_sm.reverse_timer) <= 0.0, "reverse_pulse_resumes_forward_scroll_during_boss", "spd=%.3f" % _sm.current_speed)
	# Final-pressure event still triggers a reverse pulse.
	_sm.reverse_timer = 0.0
	_combat.events.trigger("on_final_pressure_started", {})
	_check(float(_sm.reverse_timer) > 0.3, "final_pressure_event_triggers_reverse_pulse")
	_sm.reverse_timer = 0.0
	# Monster walking out under zero scroll carrier still escapes and damages (own descent alone).
	_player.debug_invincible = false
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0
	_events.clear()
	var hp_zero: float = float(_player.hp)
	var e_zero = _spawn_static("mireling", 1.0, float(_sm.escape_z) - 0.05)
	e_zero._spawn_t = e_zero._spawn_dur
	e_zero.attack_timer = 99.0
	for i in 6:
		e_zero._process(dt)
	var crossed_by_walk: bool = float(e_zero.position.z) >= float(_sm.escape_z)
	_sm._carry_enemies(0.0)
	_check(crossed_by_walk and _combat.enemies.find(e_zero) < 0, "own_march_crosses_escape_even_with_zero_scroll_dz", "z=%.3f escape=%.3f" % [float(e_zero.position.z), float(_sm.escape_z)])
	_check(_near(float(_player.hp), hp_zero - 3.0, 0.001) and _near(float(_player.invuln), 0.0, 0.001), "zero_scroll_escape_still_costs_3_hp_without_iframes", "hp=%.2f" % float(_player.hp))
	_player.debug_invincible = true
	# Defeat miniboss -> reactor drop + respire (arena already widened pre-boss) + modal + resume next segment.
	_events.clear()
	_sd.set_director_paused(false)
	var lethal: Dictionary = _combat.events.make_damage({"source": "test", "base_damage": 1000000.0, "multiplier": 1.0, "is_critical": false, "tags": ["test"], "status_effects": [], "aoe_radius": 0.0, "knockback": Vector2.ZERO, "origin": Vector2.ZERO})
	boss.take_damage_info(lethal)
	_check(str(_sd.state) == "expanding" and bool(_sd.reactor_drop_pending) and _named("on_miniboss_defeated").size() == 1 and _named("on_boss_respite_started").size() == 1 and _named("on_arena_expand_started").is_empty(), "miniboss_death_starts_respite_and_reactor_drop", "state=%s" % str(_sd.state))
	_check(_near(float(_sd.arena_multiplier), 1.285714, 0.001) and _near(float(_combat.lane_half_width), 8.485714, 0.001) and _named("on_arena_expanded").is_empty(), "respite_does_not_reexpand_preboss_widened_arena")
	var dist_after_death: float = float(_sm.distance_travelled)
	for i in 30:
		_sm.tick(dt)
		_arena._update_scroll_visuals(dt)
	var dist_exp_a: float = float(_sm.distance_travelled)
	for i in 30:
		_sm.tick(dt)
		_arena._update_scroll_visuals(dt)
	_check(dist_exp_a > dist_after_death and _near(float(_sm.distance_travelled), dist_exp_a, 0.0001) and absf(float(_sm.current_speed)) < 0.001, "scroll_decelerates_then_holds_during_respite", "moved=%.3f spd=%.4f" % [dist_exp_a - dist_after_death, float(_sm.current_speed)])
	_check(bool(_arena._scroll_gate_root.visible) and float(_arena._scroll_gate_target) > 0.5 and float(_arena._scroll_gate_alpha) > 0.5, "respite_shows_gate_seal", "alpha=%.2f" % float(_arena._scroll_gate_alpha))
	# Tick until next segment (through 2.2s respire; reactor modal pauses and is closed by the loop).
	var reactor_opened: bool = false
	var elapsed_exp: float = 0.0
	var guard_exp: int = 0
	while guarded_transition(elapsed_exp, guard_exp):
		guard_exp += 1
		if not paused:
			_sm.tick(dt)
		if not paused:
			_sd.update(dt)
		if paused and _combat.fusion_manager != null and bool(_combat.fusion_manager.reactor_open):
			reactor_opened = true
			_combat.fusion_manager.close_reactor()
			paused = false
		elapsed_exp += dt
		if _sd.segment_index == 1 and str(_sd.state) == "segment":
			break
	_check(str(_sd.state) == "segment" and int(_sd.segment_index) == 1, "respite_reaches_segment_2", "state=%s seg=%d elapsed=%.2f" % [str(_sd.state), int(_sd.segment_index), elapsed_exp])
	_check(reactor_opened and int(_sd.reactor_collect_count) == 1 and _named("on_reactor_collected").size() == 1, "guaranteed_reactor_modal_opened_and_collected", "opened=%s count=%d" % [str(reactor_opened), int(_sd.reactor_collect_count)])
	_check(warning_mid_mult > 1.0 and warning_mid_mult < 1.285714 and _near(float(_combat.lane_half_width), 6.6 * 1.285714, 0.02) and _near(float(_arena.scale.x), 1.0, 0.0001) and _near(float(_arena._scroll_right_pivots[0].position.x), 1.885714, 0.001) and _near(float(_combat._cam_zoom_target), 1.0, 0.001), "arena_widened_during_warning_stays_9_7_inworld_in_segment_2", "half=%.3f scale=%.3f pivot=%.3f" % [float(_combat.lane_half_width), float(_arena.scale.x), float(_arena._scroll_right_pivots[0].position.x)])
	_check(_near(float(_sm.segment_distance), 0.0, 0.05), "next_segment_resets_segment_distance", "seg_d=%.3f" % _sm.segment_distance)
	_check(_named("on_boss_respite_started").size() == 1 and _named("on_segment_started").size() == 1 and int(_named("on_segment_started")[0].payload.get("index", -1)) == 1 and _named("on_arena_expanded").is_empty(), "respite_resume_events_emitted", "seg_started=%d respire=%d" % [_named("on_segment_started").size(), _named("on_boss_respite_started").size()])
	_check(not paused and not bool(_combat.fusion_manager.reactor_open) and float(_sm.current_speed) <= 0.2, "scroll_held_at_zero_until_new_segment_resumes", "spd=%.3f" % float(_sm.current_speed))
	# Resume forward scroll after the new segment begins.
	var seg_d0: float = float(_sm.segment_distance)
	for i in 45:
		_sm.tick(dt)
		_sd.update(dt)
	_check(float(_sm.current_speed) > 0.8 and float(_sm.segment_distance) > seg_d0 + 0.25 and bool(_sm.is_scrolling) and float(_sd.progress) > 0.0, "scroll_reexcell_accelerates_after_expansion", "spd=%.3f seg_d=%.3f prog=%.4f" % [_sm.current_speed, _sm.segment_distance, _sd.progress])
	_check(_named("on_arena_expanded").is_empty() and _named("on_segment_started").size() == 1, "events_recorded_segment_started_once_without_postboss_expand", "seg_started=%d" % _named("on_segment_started").size())


func guarded_transition(elapsed: float, guard: int) -> bool:
	return elapsed < 6.0 and guard < 500


# ===========================================================================
# 9. Final boss + debug F3/F5 flows in scroll mode
# ===========================================================================
func _test_final_boss_debug_and_f3() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_combat.set_process(false)
	_player.set_process(false)
	_player.debug_invincible = true
	_bm.enabled = false
	# F3 in segment: snaps distance to full and starts warning.
	var ok_f3a: bool = bool(_combat.handle_debug_action("debug_checkpoint"))
	_check(ok_f3a and str(_sd.state) == "boss_warning" and _near(float(_sm.segment_distance), float(_sm.stage_length), 0.001) and bool(_sd._preboss_expanding), "f3_checkpoint_in_scroll_mode_starts_boss_warning_at_full_distance", "state=%s seg_d=%.2f" % [str(_sd.state), _sm.segment_distance])
	# F3 in warning: finishes pre-boss widening then spawns boss directly.
	var ok_f3b: bool = bool(_combat.handle_debug_action("debug_checkpoint"))
	_check(ok_f3b and str(_sd.state) == "miniboss" and _combat.boss_enemy != null, "f3_again_spawns_miniboss_in_scroll_mode", "state=%s" % str(_sd.state))
	_combat._update_camera(4.0)
	_check(_near(float(_sd.arena_multiplier), 1.285714, 0.001) and _near(float(_combat.lane_half_width), 8.485714, 0.001) and _near(float(_arena.scale.x), 1.0, 0.0001) and _near(float(_arena._scroll_right_pivots[0].position.x), 1.885714, 0.001) and _near(float(_combat._cam_zoom_target), 1.0, 0.001) and _combat.camera.position.is_equal_approx(_combat._base_cam_pos) and _combat.camera.rotation.is_equal_approx(_combat._base_cam_rot), "f3_before_boss_snaps_preboss_widening_inworld_fixed_camera", "half=%.3f pivot=%.3f zoomT=%.3f" % [_combat.lane_half_width, float(_arena._scroll_right_pivots[0].position.x), _combat._cam_zoom_target])
	if _combat.boss_enemy != null:
		_combat.boss_enemy.set_process(false)
	# F3 in miniboss: defeats boss -> respire (no new expansion).
	var ok_f3c: bool = bool(_combat.handle_debug_action("debug_checkpoint"))
	_check(ok_f3c and str(_sd.state) == "expanding" and _near(float(_combat.lane_half_width), 8.485714, 0.001), "f3_in_miniboss_defeats_to_respite_without_reexpanding", "state=%s" % str(_sd.state))
	# F3 in expanding: finishes expansion -> segment 2. (reactor modal opens if collected; close if paused by it)
	var ok_f3d: bool = bool(_combat.handle_debug_action("debug_checkpoint"))
	if paused:
		paused = false
		if _combat.fusion_manager != null and bool(_combat.fusion_manager.reactor_open):
			_combat.fusion_manager.close_reactor()
	_check(ok_f3d and int(_sd.segment_index) == 1 and str(_sd.state) == "segment", "f3_in_expanding_finishes_into_segment_2", "seg=%d state=%s paused=%s" % [int(_sd.segment_index), str(_sd.state), str(paused)])
	# Final boss via force segment 2 + F5; then F3 defeat -> victory/settlement and scroll stops.
	_clear_field()
	_sd.set_director_paused(true)
	_sd.debug_force_segment(2, true)
	_check(int(_sd.segment_index) == 2 and _near(float(_combat.lane_half_width), 6.6 * 1.571429, 0.01), "force_segment_3_sets_width_in_scroll_mode")
	_sm.tick(0.2)
	_check(_near(float(_sm.lane_width), 6.6 * 1.571429 * 2.0, 0.01), "scroll_lane_width_tracks_stage3_expansion")
	var ok_f5: bool = bool(_combat.handle_debug_action("debug_boss"))
	_check(ok_f5 and str(_sd.state) == "final_boss" and _combat.boss_enemy != null and _combat.boss_enemy.kind == "gravemaw", "f5_summons_final_boss_in_scroll_mode", "state=%s" % str(_sd.state))
	if _combat.boss_enemy != null:
		_combat.boss_enemy.set_process(false)
	_events.clear()
	var ok_f3e: bool = bool(_combat.handle_debug_action("debug_checkpoint"))
	_check(ok_f3e and str(_combat.state) == "victory" and str(_sd.state) == "victory", "f3_defeats_final_boss_to_victory", "combat=%s sd=%s" % [str(_combat.state), str(_sd.state)])
	_check(absf(float(_sm.current_speed)) < 0.001 and not bool(_sm.is_scrolling), "scroll_stops_on_victory", "spd=%.3f" % _sm.current_speed)
	_check(str(_combat.last_settlement.get("result", "")) == "victory" and _named("on_run_settled").size() >= 1, "victory_settlement_recorded", "result=%s" % str(_combat.last_settlement.get("result", "")))


# ===========================================================================
# 9b. Final boss no-lock + continues spawning adds while scrolling
# ===========================================================================
func _test_final_boss_no_lock_and_adds() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_combat.set_process(false)
	_player.set_process(false)
	_player.debug_invincible = true
	_player.position = Vector3(0, 0, 4.0)
	_bm.enabled = false
	_sd.debug_force_segment(2, true)
	_sm.tick(0.5)
	_arena._update_scroll_visuals(0.5)
	_sd._scroll_spawn_dist_timer = 999.0
	_sd._scroll_formation_timer = 999.0
	_sd.spawn_budget = 0.0
	_sm.spawn_obstacle(1.8, 0.5)
	var summoned: bool = bool(_sd.debug_summon_boss())
	var boss = _combat.boss_enemy
	_check(summoned and str(_sd.state) == "final_boss" and boss != null and str(boss.kind) == "gravemaw" and bool(boss.push_boss), "final_boss_spawns_in_scroll_mode", "state=%s" % str(_sd.state))
	var entry_z: float = float(_sm.get_boss_entry_z())
	_check(boss != null and _near(float(boss.position.z), entry_z, 0.01) and float(_sm.current_speed) > 1.05 and bool(_sm.is_scrolling), "final_boss_spawn_keeps_scroll_running_at_dynamic_entry", "z=%.3f entry=%.3f spd=%.3f" % [float(boss.position.z) if boss != null else 0.0, entry_z, float(_sm.current_speed)])
	_check(_sm.obstacle_count() == 1 and int(_arena._scroll_gate_target) == 0 and not bool(_arena._scroll_gate_root.visible), "final_boss_spawn_no_lock_no_purge_no_gate", "obs=%d gate=%.2f" % [_sm.obstacle_count(), float(_arena._scroll_gate_target)])
	_check(int(_sd.get_live_alive_cap()) == int(_sd.definition.max_alive_enemies), "final_boss_scroll_mode_reports_normal_alive_cap", "cap=%d" % int(_sd.get_live_alive_cap()))
	if boss == null:
		return
	boss.set_process(false)
	var boss_z0: float = float(boss.position.z)
	_sd._scroll_spawn_dist_timer = 0.0
	_sd._scroll_formation_timer = 999.0
	_sd.spawn_budget = 4.0
	_sd.set_director_paused(false)
	var dt: float = 1.0 / 60.0
	_sm.tick(dt)
	_sd.update(dt)
	var mobs: Array = []
	for e in _combat.enemies:
		if e != null and is_instance_valid(e) and not bool(e.is_boss):
			mobs.append(e)
	var at_spawn_ok: bool = mobs.size() >= 1
	for e2 in mobs:
		if absf(float(e2.position.z) - float(_sm.get_spawn_z())) > 0.02:
			at_spawn_ok = false
	_check(mobs.size() >= 1 and at_spawn_ok, "final_boss_spawns_keep_normal_mobs_spawning_at_top_line", "mobs=%d" % mobs.size())
	var dist0: float = float(_sm.distance_travelled)
	for i in 45:
		_sm.tick(dt)
		_sd.update(dt)
		_arena._update_scroll_visuals(dt)
	_check(float(_sm.distance_travelled) > dist0 + 0.7 and float(_sm.current_speed) > 1.05 and bool(_sm.is_scrolling), "final_boss_fight_keeps_scrolling_forward", "adv=%.3f spd=%.3f" % [float(_sm.distance_travelled) - dist0, float(_sm.current_speed)])
	_check(_near(float(boss.position.z), boss_z0, 0.001), "final_boss_excluded_from_scroll_carry", "z=%.3f" % float(boss.position.z))
	_check(not bool(_arena._scroll_gate_root.visible) and float(_arena._scroll_gate_target) < 0.01, "final_boss_gate_seal_never_shown", "target=%.2f" % float(_arena._scroll_gate_target))
	# Final-boss pressure uses the full walkable scroll battlefield (not the old fixed bounds).
	boss.position.z = float(_sd.definition.boss_push_limit_z) + 0.5
	_sd.update(0.016)
	var bmin: float = float(_combat.get_scroll_player_min_z())
	var bmax: float = float(_combat.get_scroll_player_max_z())
	var exp_front: float = clampf(float(boss.position.z) + float(_sd.definition.boss_pressure_clearance), bmin, maxf(bmin, bmax - 0.35))
	var pmin: float = float(_combat.get_player_min_z())
	_check(pmin > bmin + 5.0 and pmin < bmax and _near(pmin, exp_front, 0.02), "scroll_final_boss_pressure_front_uses_dynamic_bounds", "min=%.2f base=%.2f-%.2f exp=%.2f" % [pmin, bmin, bmax, exp_front])
	_player.position = Vector3(0, 0, bmin)
	_player.clamp_to_current_bounds()
	_check(_near(float(_player.position.z), pmin, 0.02), "scroll_player_clamped_by_pressure_front", "z=%.2f front=%.2f" % [float(_player.position.z), pmin])


# ===========================================================================
# 10. Pause / draft / reactor freeze, F7/F8/F9 keys, mode mapping, speed buttons
# ===========================================================================
func _test_pause_modals_keys_and_modes() -> void:
	# --- Freeze while paused
	_fresh(true, true)
	_player.set_process(true)
	_sd.set_director_paused(false)
	_bm.enabled = false
	_sm.tick(0.5)
	await _frames(8)
	var dist_p0: float = float(_sm.distance_travelled)
	var spd_p0: float = float(_sm.current_speed)
	var clock_p0: float = float(_bm.clock)
	_player.nova_cd = 4.0
	_player._process(0.016)
	var nova_p0: float = float(_player.nova_cd)
	var enemy_pos_0: Array = []
	for e in _combat.enemies:
		if e != null and is_instance_valid(e):
			enemy_pos_0.append(float(e.position.z))
	paused = true
	await _frames(8)
	_check(_near(float(_sm.distance_travelled), dist_p0, 0.0001) and _near(float(_sm.current_speed), spd_p0, 0.0001), "pause_freezes_scroll_distance_and_speed", "d=%.4f->%.4f" % [dist_p0, _sm.distance_travelled])
	_check(_near(float(_bm.clock), clock_p0, 0.0001) and _near(float(_player.nova_cd), nova_p0, 0.001), "pause_freezes_ball_clock_and_player_cooldowns", "clock %.3f->%.3f nova %.3f->%.3f" % [clock_p0, float(_bm.clock), nova_p0, float(_player.nova_cd)])
	var enemies_frozen: bool = true
	if enemy_pos_0.size() == _combat.enemies.size():
		for i in enemy_pos_0.size():
			var e = _combat.enemies[i]
			if e != null and is_instance_valid(e) and not _near(float(e.position.z), float(enemy_pos_0[i]), 0.0001):
				enemies_frozen = false
	_check(enemies_frozen, "pause_freezes_enemy_positions")
	var mode_before_pause: String = str(_combat.get_layout_mode())
	_check(not bool(_combat.handle_debug_action("layout_toggle")) and not bool(_combat.handle_debug_action("scroll_debug_x2")) and not bool(_combat.handle_debug_action("scroll_debug_overlay")), "debug_actions_blocked_while_paused")
	await _press_key(KEY_F7)
	await _press_key(KEY_F8)
	await _press_key(KEY_F9)
	_check(str(_combat.get_layout_mode()) == mode_before_pause and _near(float(_sm.debug_multiplier), 1.0, 0.001) and not _hud.is_scroll_debug_overlay_visible(), "f7_f8_f9_blocked_while_paused")
	paused = false
	await _frames(4)
	_check(float(_sm.distance_travelled) > dist_p0 + 0.0001, "scroll_resumes_after_unpause")
	await _frames(8)
	_check(float(_player.nova_cd) < nova_p0 - 0.0001 or float(_bm.clock) > clock_p0 + 0.0001, "player_and_ball_timers_resume_after_unpause")
	# --- Draft freeze
	var um = _combat.upgrade_manager
	var need: float = maxf(1.0, float(um.xp_to_next) - float(um.xp) + 0.01)
	um.add_xp(need)
	var dist_draft: float = float(_sm.distance_travelled)
	await _frames(6)
	_check(paused and bool(um.draft_active), "draft_opens_and_pauses_tree")
	_check(_near(float(_sm.distance_travelled), dist_draft, 0.0001) and not bool(_combat.handle_debug_action("layout_toggle")), "draft_freezes_scroll_and_blocks_debug_keys")
	var g: int = 0
	while bool(um.draft_active) and g < 12:
		g += 1
		um.choose(0)
	await _frames(3)
	paused = false
	await _frames(3)
	# --- Reactor freeze
	var fm = _combat.fusion_manager
	var opened: bool = bool(fm.open_reactor())
	var dist_reactor: float = float(_sm.distance_travelled)
	await _frames(6)
	_check(opened and paused and bool(fm.reactor_open), "reactor_opens_and_pauses_tree")
	_check(_near(float(_sm.distance_travelled), dist_reactor, 0.0001) and not bool(_combat.handle_debug_action("scroll_debug_x2")), "reactor_freezes_scroll_and_blocks_debug_keys")
	fm.close_reactor()
	paused = false
	await _frames(3)

	# --- F7 runtime toggle mapping (live, CombatScene process off for stable progress)
	_fresh(true, false)
	_sd.set_director_paused(false)
	_sm.tick(0.5)
	_sm.segment_distance = 60.0
	_sd.update(0.001)
	var prog_a: float = float(_sd.progress)
	_check(_near(prog_a, 60.0 / 210.0, 0.005), "setup_progress_60_of_210", "p=%.4f" % prog_a)
	_player.position = Vector3(0, 0, 4.0)
	_sm.spawn_obstacle(2.0, -2.0)
	_events.clear()
	await _press_key(KEY_F7)
	_check(str(_combat.get_layout_mode()) == "fixed" and not bool(_sd.scroll_driven) and not bool(_sm.mode_active), "f7_switches_scroll_to_fixed")
	_check(_sm.obstacle_count() == 0, "f7_to_fixed_purges_scroll_obstacles")
	_check(not _arena.is_scroll_layout() and _arena._fixed_root.visible and (not _arena._scroll_root.visible), "f7_fixed_arena_and_hidden_scroll_arena")
	_check(_near(float(_sd.progress), prog_a, 0.01) and _near(float(_sd.time_progress), prog_a, 0.01), "f7_scroll_to_fixed_preserves_progress", "p=%.4f->%.4f" % [prog_a, _sd.progress])
	_check(_near(float(_combat.get_player_max_z()), float(Data.PLAYER_ZONE_MAX_Z), 0.001) and _near(float(_combat.get_player_min_z()), float(Data.PLAYER_ZONE_MIN_Z), 0.001), "f7_fixed_player_bounds_restored")
	_check(_named("on_layout_mode_changed").size() == 1 and str(_named("on_layout_mode_changed")[0].payload.get("mode", "")) == "fixed", "f7_emits_layout_mode_event")
	_player.position = Vector3(0, 0, -5.0)
	await _press_key(KEY_F7)
	_check(str(_combat.get_layout_mode()) == "scroll" and bool(_sd.scroll_driven) and bool(_sm.mode_active), "f7_switches_fixed_to_scroll")
	_check(_near(float(_sm.segment_distance), prog_a * 210.0, 1.0) and _near(float(_sd.progress), prog_a, 0.01), "f7_fixed_to_scroll_maps_progress_to_distance", "seg_d=%.2f p=%.4f" % [_sm.segment_distance, _sd.progress])
	_check(_near(float(_combat.get_player_max_z()), float(_combat.get_scroll_player_max_z()), 0.001) and _near(float(_combat.get_player_min_z()), float(_combat.get_scroll_player_min_z()), 0.001), "f7_scroll_player_bounds_restored_dynamic")
	_check(float(_player.position.z) >= float(_combat.get_player_min_z()) - 0.001 and float(_player.position.z) <= float(_combat.get_player_max_z()) + 0.001 and _near(float(_player.position.z), -5.0, 0.001), "f7_keeps_player_in_full_battlefield", "z=%.2f" % float(_player.position.z))

	# --- F8 debug ×2 (scroll only)
	_fresh(true, false)
	_sd.set_director_paused(false)
	_sm.tick(0.5)
	_events.clear()
	await _press_key(KEY_F8)
	_check(_near(float(_sm.debug_multiplier), 2.0, 0.001), "f8_enables_scroll_speed_x2")
	_sm.tick(0.5)
	_check(_near(float(_sm.current_speed), 2.2, 0.01), "f8_x2_ramps_scroll_to_2_2", "spd=%.3f" % _sm.current_speed)
	await _press_key(KEY_F8)
	_check(_near(float(_sm.debug_multiplier), 1.0, 0.001), "f8_toggles_back_to_x1")
	_sm.tick(0.6)
	_check(_near(float(_sm.current_speed), 1.1, 0.01), "f8_x1_returns_to_base_speed", "spd=%.3f" % _sm.current_speed)
	# F8 in fixed mode returns false/no effect
	await _press_key(KEY_F7)
	var prev_m: float = float(_sm.debug_multiplier)
	await _press_key(KEY_F8)
	_check(str(_combat.get_layout_mode()) == "fixed" and _near(float(_sm.debug_multiplier), prev_m, 0.001), "f8_blocked_in_fixed_mode")

	# --- F9 debug overlay toggle + geometry
	_fresh(true, true)
	_check(not _hud.is_scroll_debug_overlay_visible(), "f9_overlay_default_off")
	await _press_key(KEY_F9)
	_check(_hud.is_scroll_debug_overlay_visible(), "f9_enables_debug_overlay")
	var dr: Rect2 = _hud._scroll_debug_overlay_rect()
	var left_panel: Rect2 = _hud._player_vital_panel_rect()
	var right_panel: Rect2 = _hud._combat_progress_panel_rect()
	var banner_band := Rect2(104.0, 154.0, 1072.0, 98.0)
	var speed_cluster: Rect2 = _hud._speed_controls_rect()
	var stick_l := Rect2(Hud.JOY_CENTER - Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R), Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R) * 2.0)
	var stick_r := Rect2(Hud.AIM_JOY_CENTER - Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R), Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R) * 2.0)
	_check(Rect2(0, 0, 1280, 720).encloses(dr) and not dr.intersects(left_panel) and not dr.intersects(right_panel) and not dr.intersects(banner_band) and not dr.intersects(speed_cluster) and not dr.intersects(stick_l) and not dr.intersects(stick_r), "debug_overlay_rect_clear_of_official_ui", str(dr))
	await _frames(2)
	await _press_key(KEY_F9)
	_check(not _hud.is_scroll_debug_overlay_visible(), "f9_toggles_overlay_back_off")

	# --- Speed buttons still intact in scroll mode, survive F7, reset on start_run
	_fresh(true, true)
	await _speed_click(2)
	_check(int(_combat.get_game_speed()) == 2 and _near(Engine.time_scale, 2.0, 0.001), "speed_button_2x_works_in_scroll_mode")
	await _press_key(KEY_F7)
	_check(int(_combat.get_game_speed()) == 2 and _near(Engine.time_scale, 2.0, 0.001) and str(_combat.get_layout_mode()) == "fixed", "f7_keeps_game_speed_selection")
	_combat.set_game_speed(1)
	Engine.time_scale = 1.0


func _speed_click(mult: int) -> void:
	var r: Rect2 = _hud._speed_button_rect(mult)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = r.get_center()
	down.global_position = r.get_center()
	_hud._unhandled_input(down)
	await _frames(2)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = r.get_center()
	up.global_position = r.get_center()
	_hud._unhandled_input(up)
	await _frames(2)


# ===========================================================================
# 11. UI rects identical fixed vs scroll vs saved baseline JSON
# ===========================================================================
func _rect_arr(r: Rect2) -> Array:
	return [r.position.x, r.position.y, r.size.x, r.size.y]


func _ui_snapshot() -> Dictionary:
	var out: Dictionary = {
		"player_vital_panel": _rect_arr(_hud._player_vital_panel_rect()),
		"combat_progress_panel": _rect_arr(_hud._combat_progress_panel_rect()),
		"player_hp_bar": _rect_arr(_hud._player_hp_bar_rect()),
		"player_xp_bar": _rect_arr(_hud._player_xp_bar_rect()),
		"segment_rail": _rect_arr(_hud._segment_rail_rect()),
		"segment_progress": _rect_arr(_hud._segment_progress_rect()),
		"segment_cells": [_rect_arr(_hud._segment_cell_rect(0)), _rect_arr(_hud._segment_cell_rect(1)), _rect_arr(_hud._segment_cell_rect(2))],
		"segment_markers": [_hud._segment_marker_pos(0).x, _hud._segment_marker_pos(0).y, _hud._segment_marker_pos(1).x, _hud._segment_marker_pos(1).y, _hud._segment_marker_pos(2).x, _hud._segment_marker_pos(2).y],
		"segment_marker_labels": [_hud._segment_marker_label(0), _hud._segment_marker_label(1), _hud._segment_marker_label(2)],
		"boss_bar": _rect_arr(_hud._boss_bar_rect()),
		"speed_button_2x": _rect_arr(_hud._speed_button_rect(2)),
		"speed_button_3x": _rect_arr(_hud._speed_button_rect(3)),
		"speed_controls": _rect_arr(_hud._speed_controls_rect()),
		"banner_band": [104.0, 154.0, 1072.0, 98.0],
		"joy_center": [Hud.JOY_CENTER.x, Hud.JOY_CENTER.y],
		"aim_joy_center": [Hud.AIM_JOY_CENTER.x, Hud.AIM_JOY_CENTER.y],
		"joy_hit_r": Hud.JOY_HIT_R,
		"char_card_0": _rect_arr(_hud._char_card_rect(0)),
		"draft_card_0": _rect_arr(_hud._draft_card_rect(0)),
		"reactor_slot_0": _rect_arr(_hud._reactor_slot_rect(0)),
		"settlement": _rect_arr(_hud._settlement_rect()),
		"workshop_button": _rect_arr(_hud._workshop_button_rect()),
		"workshop_card_0": _rect_arr(_hud._workshop_card_rect(0)),
		"workshop_close": _rect_arr(_hud._workshop_close_rect()),
		"speed_caption": _hud._speed_caption_text(),
		"stage_status_label": _hud._stage_status_label(_sd),
		"window": [1280.0, 720.0],
	}
	return out


func _test_low_hp_warning_effect() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_combat.set_process(false)
	_player.set_process(false)
	_hud.set_process(false)
	_player.debug_invincible = false
	_player.invuln = 0.0
	_hud._low_hp_smooth = 0.0
	_player.hp = float(_player.max_hp) * 0.60
	_check(not _hud.is_low_hp_warning_active(), "low_hp_warning_off_at_60_percent", "hp=%.1f" % float(_player.hp))
	_player.hp = float(_player.max_hp) * 0.30
	_check(_hud.is_low_hp_warning_active(), "low_hp_warning_active_at_30_percent", "hp=%.1f" % float(_player.hp))
	_player.hp = float(_player.max_hp) * 0.20
	var before: float = float(_hud._low_hp_smooth)
	_hud._process(0.5)
	var smooth_after: float = float(_hud._low_hp_smooth)
	_check(_hud.is_low_hp_warning_active() and smooth_after > before + 0.35 and smooth_after > 0.6, "low_hp_vignette_intensity_ramps_past_threshold", "smooth=%.3f" % smooth_after)
	var shader_low: float = -1.0
	if _hud._vignette_mat != null:
		shader_low = float(_hud._vignette_mat.get_shader_parameter("low_hp"))
	_check(shader_low > 0.5, "low_hp_shader_uniform_driven_high", "low_hp=%.3f" % shader_low)
	var wr: Rect2 = _hud._low_hp_warning_rect()
	var screen := Rect2(0, 0, 1280, 720)
	var lp: Rect2 = _hud._player_vital_panel_rect()
	var rp: Rect2 = _hud._combat_progress_panel_rect()
	var banner := Rect2(104, 154, 1072, 98)
	var speed: Rect2 = _hud._speed_controls_rect()
	var debug_r := Rect2(8, 6, 304, 64)
	var stick_l := Rect2(Hud.JOY_CENTER - Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R), Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R) * 2.0)
	var stick_r := Rect2(Hud.AIM_JOY_CENTER - Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R), Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R) * 2.0)
	_check(wr == Rect2(520, 62, 240, 36) and screen.encloses(wr), "low_hp_warning_badge_rect_inside_screen", str(wr))
	_check(not wr.intersects(lp) and not wr.intersects(rp) and not wr.intersects(banner) and not wr.intersects(speed) and not wr.intersects(debug_r) and not wr.intersects(stick_l) and not wr.intersects(stick_r), "low_hp_warning_badge_clear_of_official_ui", str(wr))
	_player.hp = float(_player.max_hp) * 0.80
	_check(not _hud.is_low_hp_warning_active(), "low_hp_warning_off_after_heal", "hp=%.1f" % float(_player.hp))
	_hud._process(0.5)
	_check(float(_hud._low_hp_smooth) < smooth_after, "low_hp_vignette_decays_after_heal", "smooth=%.3f" % float(_hud._low_hp_smooth))
	_hud.set_process(true)
	_player.hp = float(_player.max_hp)
	_check(_hud.has_method("_draw_enemy_bars") and _near(float(Hud.LOW_HP_WARN_RATIO), 0.30, 0.001), "hud_keeps_telegraph_hook_and_30_percent_low_hp_threshold")
	var hud_src: String = str(_hud.get_script().source_code)
	var f0: int = hud_src.find("func _draw_enemy_bars")
	var f1: int = hud_src.find("\nfunc _draw_elite_overlays", f0 + 1)
	var bar_fn_src: String = hud_src.substr(f0, maxi(0, f1 - f0))
	_check(f0 >= 0 and f1 > f0 and not bar_fn_src.contains("e.hp") and not bar_fn_src.contains("bar_color") and not bar_fn_src.contains("is_slowed") and bar_fn_src.contains("windup_left") and bar_fn_src.contains("\"!\""), "enemy_overhead_health_bars_removed_attack_telegraph_kept")
	var ef0: int = hud_src.find("func _draw_elite_overlays")
	var ef1: int = hud_src.find("\nfunc _draw_floats", ef0 + 1)
	var elite_fn_src: String = hud_src.substr(ef0, maxi(0, ef1 - ef0))
	var df0: int = hud_src.find("\nfunc _draw() -> void:")
	var draw_fn_src: String = hud_src.substr(df0, maxi(0, ef0 - df0))
	_check(ef0 >= 0 and ef1 > ef0 and elite_fn_src.contains("is_elite") and elite_fn_src.contains("#FFD166") and elite_fn_src.contains("draw_colored_polygon(crown") and elite_fn_src.count("unproject_position(") == 1 and elite_fn_src.count("draw_polyline(") == 1 and not elite_fn_src.contains(".hp") and draw_fn_src.contains("_draw_elite_overlays()"), "elite_crown_kept_without_square_rim_or_hp_bar")


func _test_draft_input_guard() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_combat.set_process(false)
	_player.set_process(false)
	var um = _combat.upgrade_manager
	var hud = _hud
	um.add_xp(um.xp_to_next + Data.xp_to_next(2))
	_check(bool(um.draft_active) and int(um.pending_level_ups) == 2 and paused, "draft_guard_setup_two_pending_drafts")
	var picked0: int = int(um.picked_count)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = hud._draft_card_rect(0).get_center()
	hud._handle_draft_input(click)
	_check(int(um.picked_count) == picked0 and bool(um.draft_active), "draft_click_immediately_after_open_ignored")
	var k1 := InputEventKey.new()
	k1.keycode = KEY_1
	k1.pressed = true
	hud._handle_draft_input(k1)
	_check(int(um.picked_count) == picked0 and bool(um.draft_active), "draft_key_immediately_after_open_ignored")
	hud._draft_arm_now_for_test()
	hud._draft_wait_release = true
	hud._handle_draft_input(click)
	_check(int(um.picked_count) == picked0 and bool(um.draft_active), "draft_click_blocked_while_held_fire_not_released")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = click.position
	hud._handle_draft_input(release)
	_check(not bool(hud._draft_wait_release) and int(um.picked_count) == picked0, "draft_release_arms_without_selecting")
	hud._handle_draft_input(click)
	_check(int(um.picked_count) == picked0 + 1 and bool(um.draft_active) and int(um.pending_level_ups) == 1, "draft_deliberate_click_after_guard_selects_once")
	hud._handle_draft_input(click)
	_check(int(um.picked_count) == picked0 + 1 and bool(um.draft_active) and int(um.pending_level_ups) == 1, "draft_next_pending_draft_waits_for_new_guard")
	hud._draft_arm_now_for_test()
	hud._handle_draft_input(k1)
	_check(int(um.picked_count) == picked0 + 2 and not bool(um.draft_active) and not paused, "draft_key_after_guard_selects_second_pending_card")
	# Touch + emulated mouse: first pending draft selects once, duplicate event can't pick the next draft.
	var need_two: float = float(um.xp_to_next) + Data.xp_to_next(int(um.level) + 1)
	um.add_xp(need_two)
	hud._draft_arm_now_for_test()
	var picked1: int = int(um.picked_count)
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.pressed = true
	touch.position = hud._draft_card_rect(0).get_center()
	hud._handle_draft_input(touch)
	_check(int(um.picked_count) == picked1 + 1 and bool(um.draft_active) and int(um.pending_level_ups) == 1, "draft_touch_selects_first_pending_draft")
	hud._handle_draft_input(click)
	_check(int(um.picked_count) == picked1 + 1 and bool(um.draft_active) and int(um.pending_level_ups) == 1, "draft_emulated_mouse_after_touch_cannot_autopick_next_draft")
	hud._draft_arm_now_for_test()
	hud._handle_draft_input(k1)
	_check(int(um.picked_count) == picked1 + 2 and not bool(um.draft_active) and not paused, "draft_second_pending_closes_after_deliberate_key")
	_combat.get_tree().paused = false


func _test_heal_orb_random_drops() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_combat.set_process(false)
	_player.set_process(false)
	_player.debug_invincible = true
	_player.hp = float(_player.max_hp) * 0.5
	_player.invuln = 0.0
	_dm.clear()
	_dm.heal_orb_pity = 0
	_dm.total_random_heal_orbs_spawned = 0
	_dm.set_drop_seed(123456)
	var mire_def = Data.enemy("mireling")
	for i in 400:
		_dm.spawn_enemy_drops(mire_def, Vector2.ZERO)
	var normal_random: int = int(_dm.total_random_heal_orbs_spawned)
	var normal_total_heals: int = int(_dm.total_heals_spawned)
	_check(normal_random > 8 and normal_random < 90, "normal_monsters_randomly_drop_heal_orbs_when_hurt", "random=%d/400 total_heal_motes=%d" % [normal_random, normal_total_heals])
	_dm.clear()
	_dm.heal_orb_pity = 0
	_dm.total_random_heal_orbs_spawned = 0
	_dm.set_drop_seed(654321)
	for i in 300:
		_dm.spawn_enemy_drops(mire_def, Vector2.ZERO, true)
	var elite_random: int = int(_dm.total_random_heal_orbs_spawned)
	var normal_rate: float = float(normal_random) / 400.0
	var elite_rate: float = float(elite_random) / 300.0
	_check(elite_random > 20 and elite_rate > normal_rate * 1.5, "elite_monsters_have_higher_random_heal_orb_chance", "elite=%d/300 (%.3f) normal=%.3f" % [elite_random, elite_rate, normal_rate])
	# Pity: with table heal disabled, the 18th hurt-state kill guarantees an orb.
	_dm.clear()
	_dm.set_drop_seed(777)
	_dm.heal_orb_pity = int(Data.HEAL_ORB_PITY_KILLS) - 1
	_dm.total_random_heal_orbs_spawned = 0
	_events.clear()
	var plain := EnemyDefinition.new()
	plain.id = "plain_drop_test"
	plain.xp = 0
	plain.gold_min = 0
	plain.gold_max = 0
	plain.material_chance = 0.0
	plain.heal_chance = 0.0
	plain.heal_amount = 0.0
	plain.boss = false
	var rolled_pity: Dictionary = _dm.spawn_enemy_drops(plain, Vector2(0.0, 1.0))
	var want_amount: float = maxf(float(Data.HEAL_ORB_MIN_HEAL), ceilf(float(_player.max_hp) * float(Data.HEAL_ORB_HEAL_PERCENT)))
	_check(int(_dm.total_random_heal_orbs_spawned) == 1 and bool(rolled_pity.get("heal_pity_trigger", false)) and _dm.heal_count() == 1 and _near(_dm.heal_on_floor(), want_amount, 0.001) and int(_dm.heal_orb_pity) == 0, "heal_orb_pity_guarantees_drop_and_resets", "orbs=%d floor=%.1f want=%.1f pity=%d" % [_dm.total_random_heal_orbs_spawned, _dm.heal_on_floor(), want_amount, int(_dm.heal_orb_pity)])
	var orb_ev: Array = _named("on_heal_orb_dropped")
	_check(orb_ev.size() == 1 and bool(orb_ev[0].payload.get("pity", false)) and _near(float(orb_ev[0].payload.get("amount", 0.0)), want_amount, 0.001), "heal_orb_dropped_event_payload", "events=%d" % orb_ev.size())
	# Full HP: no heal roll, no pity accumulation.
	_dm.clear()
	_player.hp = float(_player.max_hp)
	_dm.heal_orb_pity = 5
	_dm.total_random_heal_orbs_spawned = 0
	for i in 40:
		_dm.spawn_enemy_drops(plain, Vector2.ZERO, true)
	_check(int(_dm.total_random_heal_orbs_spawned) == 0 and _dm.heal_count() == 0 and int(_dm.heal_orb_pity) == 5, "full_hp_no_random_heal_orbs_or_pity_accumulation", "pity=%d" % int(_dm.heal_orb_pity))
	# Dropped orb is collected for real healing.
	_dm.clear()
	_player.hp = float(_player.max_hp) * 0.5
	_dm.spawn_heal(Vector2(0.6, 3.6), want_amount, 1)
	for i in 20:
		_dm.update(0.05)
	_check(_dm.heal_count() == 0 and _near(float(_player.hp), float(_player.max_hp) * 0.5 + want_amount, 0.01), "random_heal_orb_restores_hp_on_collect", "hp=%.1f" % float(_player.hp))
	_dm.clear()
	_player.hp = float(_player.max_hp)
	_player.invuln = 0.0


func _test_ui_rects_and_baseline() -> void:
	_fresh(false)
	var fixed_snap: Dictionary = _ui_snapshot()
	_check(fixed_snap["player_vital_panel"] == [16.0, 116.0, 82.0, 350.0] and fixed_snap["combat_progress_panel"] == [1182.0, 116.0, 82.0, 350.0], "fixed_official_panels_exact_rects")
	_check(fixed_snap["speed_button_2x"] == [1146.0, 26.0, 56.0, 34.0] and fixed_snap["speed_button_3x"] == [1208.0, 26.0, 56.0, 34.0], "speed_buttons_exact_rects_preserved")
	_check(fixed_snap["segment_marker_labels"] == ["1", "2", "終"] and fixed_snap["speed_caption"] == "速度 1X" and fixed_snap["stage_status_label"] == "狩獵中", "localized_labels_preserved", "%s / %s / %s" % [str(fixed_snap["segment_marker_labels"]), fixed_snap["speed_caption"], fixed_snap["stage_status_label"]])
	_fresh(true)
	var scroll_snap: Dictionary = _ui_snapshot()
	var diff_keys: Array = []
	for k in fixed_snap.keys():
		if k == "stage_status_label":
			# Both are in segment state at fresh start; must match.
			pass
		if str(fixed_snap[k]) != str(scroll_snap.get(k)):
			diff_keys.append(k)
	_check(diff_keys.is_empty(), "ui_rects_and_labels_identical_fixed_vs_scroll", "diff=%s" % str(diff_keys))
	if FileAccess.file_exists(BASELINE_UI_JSON):
		var txt: String = FileAccess.get_file_as_string(BASELINE_UI_JSON)
		var parsed = JSON.parse_string(txt)
		if parsed is Dictionary:
			var base: Dictionary = parsed
			var mismatches: Array = []
			for k in base.keys():
				if k == "layout_at_start":
					continue
				if not scroll_snap.has(k):
					continue
				var a_v = base[k]
				var b_v = scroll_snap[k]
				var same: bool = false
				if a_v is Array and b_v is Array:
					same = (str(a_v) == str(b_v))
				else:
					same = str(a_v) == str(b_v)
				if not same:
					mismatches.append(k)
			_check(mismatches.is_empty(), "ui_rects_match_saved_fixed_baseline_json", "mismatch=%s" % str(mismatches))
		else:
			_check(false, "ui_rects_match_saved_fixed_baseline_json", "baseline json parse failed")
	else:
		_check(false, "ui_rects_match_saved_fixed_baseline_json", "baseline missing: " + BASELINE_UI_JSON)
	# Debug overlay default off and stays out of official layout.
	_check(not _hud.is_scroll_debug_overlay_visible() and not _hud._scroll_debug_overlay_rect().intersects(_hud._player_vital_panel_rect()) and not _hud._scroll_debug_overlay_rect().intersects(_hud._combat_progress_panel_rect()), "debug_overlay_off_by_default_and_clear_of_panels")


# ===========================================================================
# 12. Max density performance smoke + pools
# ===========================================================================
func _test_max_density_smoke() -> void:
	_fresh(true)
	_sd.set_director_paused(true)
	_make_steady()
	_player.position = Vector3(0, 0, 4.3)
	_player.debug_invincible = true
	# 48 enemies spread down the lane, static AI so density persists through the sample.
	var kinds: Array = ["mireling", "sporeling", "skitter", "mireling", "thorncast", "gloamjelly", "sporevent", "brute"]
	var placed: int = 0
	for row in 8:
		for col_i in 6:
			var kind: String = str(kinds[(row + col_i) % kinds.size()])
			var x: float = -5.2 + float(col_i) * 2.08
			var z: float = -15.6 + float(row) * 2.25
			var e = _spawn_static(kind, x, z)
			if e != null:
				placed += 1
	_check(placed == 48 and int(_combat.get_living_enemy_count()) == 48, "max_density_48_enemies_spawned", "n=%d" % placed)
	# 24 active balls
	var def = Data.ball("small")
	for bi in 24:
		var ang: float = -PI * 0.5 + (float(bi) - 11.5) * 0.06
		var rt_b: Dictionary = _bm._spawn_ball("temp", def, null, {}, -1, Vector2(cos(ang), sin(ang)), Vector2(0.0, 4.0))
		if rt_b.get("node", null) != null:
			rt_b.node.set_physics_process(false)
			rt_b.node.set_process(false)
	# Dense pickups + obstacles
	_dm.clear()
	for gi in 12:
		_dm.spawn_gold(Vector2(-4.0 + float(gi % 4) * 2.6, -4.0 + float(gi / 4) * 1.8), 9, 1)
	for mi in 48:
		_dm.spawn_material(Vector2(-5.0 + float(mi % 8) * 1.4, -12.0 + float((mi / 8) % 6) * 1.9), ["ember_shard", "frost_shard", "void_ash"][mi % 3], 1)
	for hi in 14:
		_dm.spawn_heal(Vector2(-5.0 + float(hi % 7) * 1.6, -10.0 + float(hi / 7) * 1.5), 8.0, 1)
	for oi in 8:
		_sm.spawn_obstacle(-5.6 + float(oi % 4) * 3.2, -14.0 + float(oi) * 1.8)
	for o in _sm.obstacles:
		if o != null and is_instance_valid(o):
			o.set_process(false)
	var counts_ok: bool = int(_combat.get_living_enemy_count()) == 48 and _bm.total_active_count() == 0 and _sm.obstacle_count() == 8 and _dm.gold_count() >= 12 and _dm.shard_count() == 48 and _dm.heal_count() == 14
	# Only 48+24+pickups relevant; active ball count isn't tracked for raw temp spawns (direct _spawn_ball).
	_check(_combat.get_living_enemy_count() == 48 and _sm.obstacle_count() == 8 and _dm.gold_count() >= 12 and _dm.shard_count() == 48 and _dm.heal_count() == 14, "max_density_payload_counts", "enemies=%d obstacles=%d gold=%d shards=%d heals=%d" % [_combat.get_living_enemy_count(), _sm.obstacle_count(), _dm.gold_count(), _dm.shard_count(), _dm.heal_count()])
	# Timed simulation: 180 ticks (3s at 60Hz) of scroll carry + enemy separation + drop updates.
	var dt: float = 1.0 / 60.0
	var t0: int = Time.get_ticks_usec()
	var samples: int = 180
	for si in samples:
		_sm.tick(dt)
		_combat._separate_enemies()
		_dm.update(dt)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var per_tick_ms: float = elapsed_ms / float(samples)
	_check(per_tick_ms < 12.0, "max_density_tick_cost_reasonable", "avg=%.3f ms/tick total=%.1f ms for %d ticks" % [per_tick_ms, elapsed_ms, samples])
	_check(_arena._scroll_tiles.size() == 7 and _arena._scroll_bg_tiles.size() == 7 and bool(_arena._scroll_built), "max_density_scroll_pool_intact")
	# Clean pools/state for next tests.
	_dm.clear()
	_clear_field()
	_sm.reset_run()


# ===========================================================================
# 19. Polygon monster hit shapes, bounces and custom cursor logic
# ===========================================================================
func _launch_manual_ball(origin: Vector2, dir: Vector2) -> Dictionary:
	var rt: Dictionary = _bm._spawn_ball("temp", Data.ball("small"), null, {"state": "ready"}, 0, dir, origin)
	var b = rt.get("node", null)
	if b != null:
		b.set_physics_process(false)
	return rt


func _test_polygon_shapes_and_cursor() -> void:
	# ---- Phase F geometry: circle vs axis-aligned footprint rectangle on all four sides + corner.
	var hrect := Vector2(0.8, 0.8)
	var top_hit: Dictionary = HitShape.circle_vs_rect(Vector2(0.0, 1.10), 0.34, hrect)
	_check(not top_hit.is_empty() and Vector2(top_hit.normal).y > 0.99 and _near(float(top_hit.penetration), 0.04, 0.002) and _near(Vector2(top_hit.point).y, 0.8, 0.002), "rect_top_face_normal_and_penetration", "%s" % str(top_hit))
	var bottom_hit: Dictionary = HitShape.circle_vs_rect(Vector2(0.0, -1.10), 0.34, hrect)
	var left_hit: Dictionary = HitShape.circle_vs_rect(Vector2(-1.10, 0.0), 0.34, hrect)
	var right_hit: Dictionary = HitShape.circle_vs_rect(Vector2(1.10, 0.0), 0.34, hrect)
	var sides_ok: bool = Vector2(bottom_hit.get("normal", Vector2.ZERO)).y < -0.99 and Vector2(left_hit.get("normal", Vector2.ZERO)).x < -0.99 and Vector2(right_hit.get("normal", Vector2.ZERO)).x > 0.99
	_check(sides_ok and _near(float(left_hit.get("penetration", 0.0)), 0.04, 0.002), "rect_bottom_left_right_face_normals", "b=%s l=%s r=%s" % [str(bottom_hit), str(left_hit), str(right_hit)])
	var corner_hit: Dictionary = HitShape.circle_vs_rect(Vector2(0.95, 0.95), 0.34, hrect)
	var corner_n: Vector2 = corner_hit.get("normal", Vector2.ZERO)
	_check(corner_n.x > 0.70 and corner_n.y > 0.70 and _near(corner_n.length(), 1.0, 0.001) and _near(float(corner_hit.get("penetration", 0.0)), 0.34 - sqrt(0.15 * 0.15 * 2.0), 0.003), "rect_corner_diagonal_normal", "n=(%.3f,%.3f) pen=%.3f" % [corner_n.x, corner_n.y, float(corner_hit.get("penetration", 0.0))])
	_check(HitShape.circle_vs_rect(Vector2(0.0, 1.30), 0.34, hrect).is_empty(), "rect_separated_circle_returns_empty")
	var inside_hit: Dictionary = HitShape.circle_vs_rect(Vector2(0.1, 0.0), 0.34, hrect)
	_check(not inside_hit.is_empty() and _near(float(inside_hit.penetration), 0.34 + 0.7, 0.002), "rect_inside_circle_pushes_out_nearest_face", str(inside_hit))

	# ---- Phase F grid calibration: fixed tile 1.8857u, columns 7 / 8 / 9, centred grid.
	var grid_ok: bool = _near(float(Data.TILE_WIDTH), 13.2 / 7.0, 0.0001) and GridLayout.cols_for_lane(6.6) == 7 and GridLayout.cols_for_lane(8.485714) == 9 and GridLayout.cols_for_lane(10.371429) == 11
	_check(grid_ok, "grid_tile_fixed_and_columns_7_9_11_with_lane_growth", "tile=%.4f cols=%d/%d/%d" % [float(Data.TILE_WIDTH), GridLayout.cols_for_lane(6.6), GridLayout.cols_for_lane(8.485714), GridLayout.cols_for_lane(10.371429)])
	_check(_near(GridLayout.col_center(6.6, 0), -3.0 * Data.TILE_WIDTH, 0.001) and _near(GridLayout.col_center(6.6, 3), 0.0, 0.001) and _near(GridLayout.col_center(6.6, 6), 3.0 * Data.TILE_WIDTH, 0.001) and _near(GridLayout.col_center(10.371429, 10) - GridLayout.col_center(10.371429, 0), 10.0 * Data.TILE_WIDTH, 0.001), "grid_columns_are_centred_with_expected_tile_spacing")
	var total_used_2: float = 9.0 * Data.TILE_WIDTH
	var total_used_3: float = 11.0 * Data.TILE_WIDTH
	_check(_near(total_used_2, 16.971429, 0.001) and _near(total_used_3, 20.742857, 0.001), "grid_stage2_stage3_exactly_fill_lane_no_side_margins")

	# ---- Data mapping: size_class / footprint_tiles / visual_scale / HP class / base colours / spawn weights.
	var expect_rows: Dictionary = {
		"mireling": ["M", Vector2i(1, 1), 1.0, 1.0, 34.0, 62.0],
		"skitter": ["S", Vector2i(1, 1), 1.0, 1.0, 34.0, 20.0],
		"brute": ["L", Vector2i(2, 1), 1.0, 2.0, 68.0, 7.0],
		"thorncast": ["M", Vector2i(1, 1), 1.0, 1.0, 34.0, 16.0],
		"gloamjelly": ["L", Vector2i(2, 1), 1.0, 2.0, 68.0, 14.0],
		"motejelly": ["S", Vector2i(1, 1), 1.0, 1.0, 34.0, 0.0],
		"sporevent": ["XL", Vector2i(2, 2), 1.0, 3.0, 102.0, 5.0],
		"sporeling": ["S", Vector2i(1, 1), 1.0, 1.0, 34.0, 22.0],
		"gravemaw": ["BOSS", Vector2i(4, 3), 1.0, 12.0, 408.0, 0.0],
	}
	var map_ok: bool = true
	var map_detail: String = ""
	for k in expect_rows.keys():
		var d: EnemyDefinition = Data.enemy(str(k))
		var row: Array = expect_rows[k]
		var ok_one: bool = d.size_class == str(row[0]) and d.footprint_tiles == row[1] and _near(d.visual_scale, float(row[2]), 0.001) and _near(d.hp_multiplier, float(row[3]), 0.001) and _near(d.hp, float(row[4]), 0.01) and _near(d.base_hp, 34.0, 0.01) and _near(d.spawn_weight, float(row[5]), 0.001)
		if not ok_one:
			map_ok = false
			map_detail += "%s(%s,%s,%.2f,%.2f,%.1f,w%.0f) " % [str(k), d.size_class, str(d.footprint_tiles), d.visual_scale, d.hp_multiplier, d.hp, d.spawn_weight]
	_check(map_ok, "enemy_defs_assign_size_class_footprint_hp_and_weights", map_detail)
	var w1: EnemyDefinition = EnemyDefinition.from_dict(Data.miniboss_def("bog_tyrant"))
	var w2: EnemyDefinition = EnemyDefinition.from_dict(Data.miniboss_def("thorn_oracle"))
	_check(w1.size_class == "MINIBOSS" and w1.footprint_tiles == Vector2i(3, 2) and _near(w1.hp, 680.0, 0.01) and _near(w1.hp_multiplier, 20.0, 0.001) and w2.size_class == "MINIBOSS" and w2.footprint_tiles == Vector2i(4, 2) and _near(w2.hp, 816.0, 0.01) and w1.cell_count() == 5 and w2.cell_count() == 6, "miniboss_defs_use_miniboss_class_footprint_and_hp", "%s/%s" % [str(w1.footprint_tiles), str(w2.footprint_tiles)])
	_check(str(Data.enemy("mireling").base_color).to_lower().begins_with("#9b6cff") or Data.enemy("mireling").base_color == Data.CLASS_BASE_COLORS["normal"], "base_color_regular_uses_violet_rim")
	_check(Data.enemy("thorncast").base_color == Data.CLASS_BASE_COLORS["ranged"] and Data.enemy("brute").base_color == Data.CLASS_BASE_COLORS["heavy"] and Data.enemy("gravemaw").base_color == Data.CLASS_BASE_COLORS["boss"], "base_colors_match_ranged_heavy_boss_roles")

	# ---- Runtime sprites: every monster has the final cel-shaded Sprite3D rig at its exact footprint.
	_fresh(true)
	_clear_field()
	var preview_kinds: Array = ["mireling", "skitter", "brute", "thorncast", "gloamjelly", "motejelly", "sporevent", "sporeling", "gravemaw"]
	var rig_ok: bool = true
	var rig_detail: String = ""
	for ki in preview_kinds.size():
		var kind: String = str(preview_kinds[ki])
		var e = _spawn_static(kind, 0.0, -6.0)
		if e == null:
			rig_ok = false
			rig_detail += "%s null; " % kind
			continue
		var spr = e.get_node_or_null("ModelPivot/MonsterSprite")
		var d: EnemyDefinition = Data.enemy(kind)
		var fw_exp: float = float(d.footprint_tiles.x) * d.visual_scale * Data.TILE_WIDTH
		var fd_exp: float = float(d.footprint_tiles.y) * d.visual_scale * Data.TILE_WIDTH
		var one_ok: bool = spr != null and spr is Sprite3D and spr.texture != null and spr.billboard == BaseMaterial3D.BILLBOARD_ENABLED and not spr.shaded and spr.double_sided and spr.visible
		if one_ok:
			var pv = e.get_node_or_null("PolyViewport/PolyVisual")
			one_ok = spr.texture is ViewportTexture
			one_ok = one_ok and pv != null and pv.has_method("count_polygons") and int(pv.call("count_polygons")) >= 40
			one_ok = one_ok and _near(e.hit_half_extents.x, fw_exp * 0.5, 0.002) and _near(e.hit_half_extents.y, fd_exp * 0.5, 0.002)
			one_ok = one_ok and _near(float(e._tex_world_w) * 0.85, fw_exp, 0.002) and e.get_node_or_null("ModelPivot/ShapeBody") == null and e.get_node_or_null("HitOutline") == null
		if not one_ok:
			rig_ok = false
			rig_detail += "%s rig/fp mismatch; " % kind
	_check(rig_ok, "monster_sprite_rig_textures_footprints_and_no_legacy_prisms", rig_detail)
	# Mini-bosses use 2048x1536 sprites and 3x2 / 4x2 footprints.
	_clear_field()
	var bt = _spawn_static("bog_tyrant", 0.0, -6.0, {"custom_def": Data.miniboss_def("bog_tyrant"), "stage_boss": true})
	var to = _spawn_static("thorn_oracle", 0.0, -6.0, {"custom_def": Data.miniboss_def("thorn_oracle"), "stage_boss": true})
	var minis_ok: bool = bt != null and to != null and bt.footprint_tiles == Vector2i(3, 2) and to.footprint_tiles == Vector2i(4, 2) and _near(bt.hit_half_extents.x, 3.0 * Data.TILE_WIDTH * 0.5, 0.002) and _near(to.hit_half_extents.y, 2.0 * Data.TILE_WIDTH * 0.5, 0.002)
	_check(minis_ok, "miniboss_runtime_footprints_3x2_and_4x2", "bt=%s to=%s" % [str(bt.footprint_tiles) if bt != null else "null", str(to.footprint_tiles) if to != null else "null"])

	# ---- Ball vs convex base polygons: every angled edge of a normal (pentagon) and large (octagon) monster.
	_clear_field()
	_make_steady()
	var dt: float = 1.0 / 60.0
	var poly_kinds: Array = ["mireling", "brute"]
	var poly_sides_ok: bool = true
	var poly_detail: String = ""
	var no_double_ok: bool = true
	for rk in poly_kinds:
		_clear_field()
		_make_steady()
		_events.clear()
		var enemy = _spawn_static(str(rk), 0.0, -5.0, {"hp": 100000.0})
		var epoly: PackedVector2Array = enemy.base_polygon_local
		var enormals: PackedVector2Array = HitShape.edge_normals(epoly)
		var center := Vector2(0.0, -5.0)
		for ei in epoly.size():
			_events.clear()
			_bm.clear_active()
			var ea: Vector2 = epoly[ei]
			var eb: Vector2 = epoly[(ei + 1) % epoly.size()]
			var emid: Vector2 = (ea + eb) * 0.5
			var en: Vector2 = enormals[ei]
			var enemy_hp0: float = float(enemy.hp)
			var rt_side: Dictionary = _launch_manual_ball(center + emid + en * (0.342 + 0.85), -en)
			var b_side = rt_side.get("node", null)
			var bounced: bool = false
			for i in 90:
				b_side._physics_process(dt)
				if b_side.vel.dot(en) > 0.5:
					bounced = true
					break
			var evs: Array = _named("on_ball_hit_enemy")
			var en_n: Vector2 = evs[0].payload.get("normal", Vector2.ZERO) if evs.size() > 0 else Vector2.ZERO
			var side_ok: bool = bounced and evs.size() == 1 and en_n.dot(-en) > 0.98 and float(enemy.hp) < enemy_hp0 and b_side.vel.dot(-en) < 0.2
			if not side_ok:
				poly_sides_ok = false
				poly_detail += "%s edge=%d n=(%.2f,%.2f) bounced=%s hits=%d v=(%.2f,%.2f) ev_n=(%.2f,%.2f); " % [str(rk), ei, en.x, en.y, str(bounced), evs.size(), float(b_side.vel.x), float(b_side.vel.y), en_n.x, en_n.y]
			if side_ok and str(rk) == "brute" and ei == 0:
				for i in 8:
					b_side._physics_process(dt)
				if _named("on_ball_hit_enemy").size() != 1 or b_side.vel.dot(en) <= 0.5:
					no_double_ok = false
			_bm._free_runtime_node(rt_side)
			_bm.clear_active()
	_check(poly_sides_ok, "ball_bounces_off_all_polygon_base_edges_of_normal_and_large_monsters", poly_detail)
	_check(no_double_ok, "polygon_base_bounce_single_hit_no_double_or_stick")

	# ---- Fast ball never tunnels through a footprint: sub-stepped contact.
	_clear_field()
	_make_steady()
	_events.clear()
	var brute_fast = _spawn_static("brute", 0.0, -5.0)
	var rt_fast: Dictionary = _launch_manual_ball(Vector2(0.0, -2.6), Vector2(0, -1))
	var b_fast = rt_fast.get("node", null)
	b_fast.vel = Vector2(0.0, -36.0)
	b_fast._launch_speed = 36.0
	for i in 4:
		if not bool(b_fast.finished):
			b_fast._physics_process(1.0 / 30.0)
	_check(_named("on_ball_hit_enemy").size() == 1 and float(b_fast.vel.y) > 1.0 and float(brute_fast.hp) < float(brute_fast.max_hp), "footprint_fast_ball_substep_prevents_tunneling", "vel=(%.2f,%.2f) hits=%d hp=%.1f" % [float(b_fast.vel.x), float(b_fast.vel.y), _named("on_ball_hit_enemy").size(), float(brute_fast.hp)])
	_bm._free_runtime_node(rt_fast)
	_bm.clear_active()

	# ---- Cursor icons: 32x32, transparent edges, opaque centres, sensible hotspots.
	var ic_arrow: ImageTexture = CursorIcons.arrow_texture()
	var ic_hand: ImageTexture = CursorIcons.hand_texture()
	var ic_ret: ImageTexture = CursorIcons.reticle_texture()
	var i_arrow: Image = ic_arrow.get_image()
	var i_hand: Image = ic_hand.get_image()
	var i_ret: Image = ic_ret.get_image()
	_check(ic_arrow.get_size() == Vector2(32, 32) and ic_hand.get_size() == Vector2(32, 32) and ic_ret.get_size() == Vector2(32, 32), "cursor_icons_are_32x32", "%s %s %s" % [str(ic_arrow.get_size()), str(ic_hand.get_size()), str(ic_ret.get_size())])
	_check(i_arrow.get_pixel(31, 0).a < 0.05 and i_arrow.get_pixel(5, 5).a > 0.9 and i_hand.get_pixel(0, 0).a < 0.05 and i_hand.get_pixel(10, 3).a > 0.9 and i_ret.get_pixel(0, 0).a < 0.05 and i_ret.get_pixel(16, 16).a > 0.9 and i_ret.get_pixel(16, 2).a > 0.9, "cursor_icons_have_crisp_alpha_and_centres")
	var hs_arrow: Vector2 = CursorIcons.hotspot("arrow")
	var hs_hand: Vector2 = CursorIcons.hotspot("hand")
	var hs_ret: Vector2 = CursorIcons.hotspot("reticle")
	var hs_ok: bool = hs_arrow.x >= 0.0 and hs_arrow.y >= 0.0 and hs_arrow.x < 32.0 and hs_arrow.y < 32.0 and hs_hand.x >= 0.0 and hs_hand.y >= 0.0 and hs_hand.x < 32.0 and hs_hand.y < 32.0 and _near(hs_ret.x, 16.0, 0.001) and _near(hs_ret.y, 16.0, 0.001)
	_check(hs_ok, "cursor_hotspots_inside_icon_and_reticle_centred", "arrow=%s hand=%s reticle=%s" % [str(hs_arrow), str(hs_hand), str(hs_ret)])

	# ---- Cursor mode state selection (pure logic, no Input calls in headless).
	_fresh(true)
	var cm = _combat.cursor_manager
	_check(cm != null and str(cm.current_mode) == "system" and not bool(cm.custom_available), "cursor_manager_present_and_falls_back_headless", "mode=%s available=%s" % [str(cm.current_mode) if cm != null else "null", str(cm.custom_available) if cm != null else "null"])
	var m_play: String = CursorManager.desired_mode_for(_combat, _hud, false, true)
	var m_pause: String = CursorManager.desired_mode_for(_combat, _hud, true, true)
	var m_nocustom: String = CursorManager.desired_mode_for(_combat, _hud, false, false)
	_check(m_play == "aim" and m_pause == "ui" and m_nocustom == "system", "cursor_mode_aim_in_play_arrow_on_pause_and_system_fallback", "%s/%s/%s" % [m_play, m_pause, m_nocustom])
	_combat.state = "victory"
	var m_end: String = CursorManager.desired_mode_for(_combat, _hud, false, true)
	_combat.state = "playing"
	_combat.upgrade_manager.draft_active = true
	var m_draft: String = CursorManager.desired_mode_for(_combat, _hud, false, true)
	_combat.upgrade_manager.draft_active = false
	_combat.fusion_manager.reactor_open = true
	var m_reactor: String = CursorManager.desired_mode_for(_combat, _hud, false, true)
	_combat.fusion_manager.reactor_open = false
	_hud._workshop_open = true
	var m_workshop: String = CursorManager.desired_mode_for(_combat, _hud, false, true)
	_hud._workshop_open = false
	_check(m_end == "ui" and m_draft == "ui" and m_reactor == "ui" and m_workshop == "ui", "cursor_mode_arrow_on_result_draft_reactor_workshop", "%s/%s/%s/%s" % [m_end, m_draft, m_reactor, m_workshop])
	var old_joy: bool = bool(_hud._joystick_enabled)
	_hud._joystick_enabled = true
	_hud._aim_touch_mode = false
	_hud._joy_touch_mode = false
	_hud._cursor_aim_blocked = false
	var m_mouse_ok: String = CursorManager.desired_mode_for(_combat, _hud, false, true)
	_hud._cursor_aim_blocked = true
	var m_touch_blocked: String = CursorManager.desired_mode_for(_combat, _hud, false, true)
	_hud._joystick_enabled = old_joy
	_hud._cursor_aim_blocked = false
	_check(m_mouse_ok == "aim" and m_touch_blocked == "ui", "cursor_mode_reticle_hides_on_touch_or_aim_blocked", "%s/%s" % [m_mouse_ok, m_touch_blocked])
	_fresh(true)

# ===========================================================================
# 20. Phase F: grid formations, grid-aligned normal spawns and no overlaps
# ===========================================================================
func _test_phasef_grid_spawning() -> void:
	var patterns: Array = ["row", "block", "wedge", "side_columns", "big_escort", "obstacle_mix"]
	var lane_halfs: Array = [6.6, 8.485714, 10.371429]
	var grid_form_ok: bool = true
	var grid_detail: String = ""
	for half in lane_halfs:
		var cols: int = GridLayout.cols_for_lane(float(half))
		for pat in patterns:
			var entries: Array = GridLayout.expand_scroll_grid_group({"formation": str(pat), "kind": "mireling", "count": 5}, float(half), 1)
			var cells: Dictionary = {}
			var one_ok: bool = entries.size() == 5
			var big_n: int = 0
			var obs_n: int = 0
			for e in entries:
				var k: String = str(e.get("type", ""))
				if k == "__obstacle__":
					obs_n += 1
				elif k == "brute":
					big_n += 1
				var fw: int = 1 if k == "__obstacle__" else GridLayout.reserved_cells(k).x
				var fh: int = 1 if k == "__obstacle__" else GridLayout.reserved_cells(k).y
				var col: int = int(e.get("col", -1))
				var row: int = int(e.get("row", -1))
				if not GridLayout.try_reserve(cells, cols, col, row, fw, fh):
					one_ok = false
				if col < 0 or col + fw > cols or row < 0:
					one_ok = false
				var x: float = float(e.get("x", 0.0))
				if absf(x) + float(fw) * Data.TILE_WIDTH * 0.5 > float(half) + 0.02:
					one_ok = false
				if not _near(float(e.get("dist", -1.0)), float(row) * Data.TILE_WIDTH, 0.001):
					one_ok = false
			if str(pat) == "big_escort" and big_n != 1:
				one_ok = false
			if str(pat) == "obstacle_mix" and obs_n != 1:
				one_ok = false
			if not one_ok:
				grid_form_ok = false
				grid_detail += "%s@%.2f size=%d big=%d obs=%d; " % [str(pat), float(half), entries.size(), big_n, obs_n]
	_check(grid_form_ok, "grid_scroll_formations_reserve_cells_across_patterns_and_lane_widths", grid_detail)
	# Wave edge case: formation entries sorted by dist then x.
	var sorted_ok: bool = true
	for pat in patterns:
		var es: Array = GridLayout.expand_scroll_grid_group({"formation": str(pat), "kind": "skitter", "count": 5}, 6.6, 1)
		for i in range(1, es.size()):
			if float(es[i - 1].get("dist", 0.0)) > float(es[i].get("dist", 0.0)) + 0.0001:
				sorted_ok = false
			if _near(float(es[i - 1].get("dist", 0.0)), float(es[i].get("dist", 0.0)), 0.0001) and float(es[i - 1].get("x", 0.0)) > float(es[i].get("x", 0.0)) + 0.0001:
				sorted_ok = false
	_check(sorted_ok, "grid_scroll_formations_sorted_by_dist_then_x")

	# Formation queue reserves cells: normal spawns and queued entries never overlap each other.
	_fresh(true)
	_clear_field()
	_make_steady()
	_sd.set_director_paused(true)
	_sd.spawn_budget = 60.0
	_sd._formation_queue.clear()
	var started: bool = _sd._try_start_scroll_formation(12)
	var reserved: Array = []
	var z_line: float = float(_sm.get_spawn_z())
	for q in _sd._formation_queue:
		if not (q is Dictionary):
			continue
		var qk: String = str(q.get("type", ""))
		if qk == "__obstacle__" or not Data.has_enemy(qk):
			continue
		var qsz: Vector2 = GridLayout.footprint_size(qk)
		reserved.append({"position": Vector3(float(q.get("x", 0.0)), 0.0, z_line - float(q.get("dist", 0.0))), "hit_half_extents": qsz * 0.5})
	var queue_ok: bool = started and reserved.size() >= 2
	var normal_n: int = 0
	for step in 20:
		var before_n: int = _combat.enemies.size()
		if not _sd._spawn_normal(0.5):
			break
		if _combat.enemies.size() > before_n:
			normal_n += 1
			var ne = _combat.enemies[_combat.enemies.size() - 1]
			if GridLayout.overlaps_active(Vector2(float(ne.position.x), float(ne.position.z)), ne.hit_half_extents * 2.0, reserved, -0.001):
				queue_ok = false
	_check(queue_ok, "queued_scroll_formation_cells_are_reserved_against_normal_spawns", "started=%s reserved=%d normals=%d" % [str(started), reserved.size(), normal_n])
	# Rows are distance-driven: every tile of scroll advance also moves the live spawn line.
	_sd._update_scroll_formation_queue(0.0)
	for step in 8:
		_sm.set_top_boundary_z(float(_sm.top_boundary_z) + Data.TILE_WIDTH)
		_sd._update_scroll_formation_queue(Data.TILE_WIDTH)
	var q_alive: Array = []
	for e in _combat.get_enemies():
		if e != null and is_instance_valid(e):
			q_alive.append(e)
	var q_overlap_ok: bool = _sd._formation_queue.is_empty() and q_alive.size() >= 3
	for i in q_alive.size():
		for j in range(i + 1, q_alive.size()):
			var a = q_alive[i]
			var b = q_alive[j]
			if absf(float(a.position.x) - float(b.position.x)) < float(a.hit_half_extents.x) + float(b.hit_half_extents.x) - 0.02 and absf(float(a.position.z) - float(b.position.z)) < float(a.hit_half_extents.y) + float(b.hit_half_extents.y) - 0.02:
				q_overlap_ok = false
	_check(q_overlap_ok, "queued_formations_fill_reserved_cells_without_overlap", "queue=%d alive=%d normals=%d" % [_sd._formation_queue.size(), q_alive.size(), normal_n])
	_sd.set_director_paused(false)


	# Actual normal scroll spawns snap to free grid column blocks and never spawn overlapping.
	_fresh(true)
	_clear_field()
	_make_steady()
	_sd._spawn_rng.seed = 777
	var known: Dictionary = {}
	var spawned: int = 0
	var align_ok: bool = true
	var spawn_overlap_ok: bool = true
	var spawn_z_ok: bool = true
	var align_detail: String = ""
	for step in 60:
		var before_ids: Dictionary = {}
		for e in _combat.enemies:
			if e != null and is_instance_valid(e):
				before_ids[e.get_instance_id()] = true
		var got: bool = _sd._spawn_normal(0.5)
		if got:
			for e in _combat.enemies:
				if e == null or not is_instance_valid(e) or before_ids.has(e.get_instance_id()):
					continue
				spawned += 1
				known[e.get_instance_id()] = true
				var fw: int = int(e.footprint_tiles.x)
				var cols: int = GridLayout.cols_for_lane(float(_combat.lane_half_width))
				var aligned: bool = false
				for cs in range(0, cols - fw + 1):
					if absf(float(e.position.x) - GridLayout.block_center(float(_combat.lane_half_width), cs, fw)) <= 0.01:
						aligned = true
				if not aligned:
					align_ok = false
					align_detail += "%s x=%.3f; " % [str(e.kind), float(e.position.x)]
				if not _near(float(e.position.z), float(_sm.get_spawn_z()), 0.02):
					spawn_z_ok = false
				for o in _combat.enemies:
					if o == null or o == e or not is_instance_valid(o):
						continue
					if absf(float(e.position.x) - float(o.position.x)) < float(e.hit_half_extents.x) + float(o.hit_half_extents.x) - 0.02 and absf(float(e.position.z) - float(o.position.z)) < float(e.hit_half_extents.y) + float(o.hit_half_extents.y) - 0.02:
						spawn_overlap_ok = false
		_sm.tick(0.14)
		_combat._separate_enemies()
	var alive_list: Array = []
	for e in _combat.get_enemies():
		if e != null and is_instance_valid(e):
			alive_list.append(e)
	for i in alive_list.size():
		for j in range(i + 1, alive_list.size()):
			var a = alive_list[i]
			var b = alive_list[j]
			if absf(float(a.position.x) - float(b.position.x)) < float(a.hit_half_extents.x) + float(b.hit_half_extents.x) - 0.02 and absf(float(a.position.z) - float(b.position.z)) < float(a.hit_half_extents.y) + float(b.hit_half_extents.y) - 0.02:
				spawn_overlap_ok = false
	_check(spawned >= 8 and align_ok and spawn_z_ok, "scroll_normal_spawns_snap_to_free_grid_column_blocks", "spawned=%d align=%s z=%s %s" % [spawned, str(align_ok), str(spawn_z_ok), align_detail])
	_check(spawn_overlap_ok, "scroll_spawned_and_separated_monsters_never_overlap_footprints", "alive=%d" % alive_list.size())

	# Boss entry reserves a footprint-aligned 3x2 block and stages upstream if monsters block it.
	_clear_field()
	_fresh(true)
	_clear_field()
	_make_steady()
	_sd.set_director_paused(true)
	var lane_h: float = float(_combat.lane_half_width)
	var entry_z: float = float(_sm.get_boss_entry_z())
	for c in range(2, 5):
		_spawn_static("mireling", GridLayout.col_center(lane_h, c), entry_z)
	_sd._spawn_boss()
	var boss_e = _sd.boss_enemy
	var boss_entry_ok: bool = boss_e != null and boss_e.footprint_tiles == Vector2i(3, 2) and _near(float(boss_e.position.x), GridLayout.block_center(lane_h, 2, 3), 0.001) and float(boss_e.position.z) < entry_z - 0.5
	if boss_entry_ok:
		for o in _combat.get_enemies():
			if o == boss_e or o == null or not is_instance_valid(o):
				continue
			if absf(float(o.position.x) - float(boss_e.position.x)) < float(boss_e.hit_half_extents.x) + float(o.hit_half_extents.x) - 0.001 and absf(float(o.position.z) - float(boss_e.position.z)) < float(boss_e.hit_half_extents.y) + float(o.hit_half_extents.y) - 0.001:
				boss_entry_ok = false
	_check(boss_entry_ok, "boss_entry_reserves_aligned_block_and_shifts_upstream_when_blocked", "boss=%s z=%.2f entry=%.2f" % [str(boss_e.position) if boss_e != null else "null", float(boss_e.position.z) if boss_e != null else 0.0, entry_z])
	_clear_field()
	_fresh(true)


func _test_phasef_sprite_animation_and_death_fx() -> void:
	_fresh(true)
	_clear_field()
	_sd.set_director_paused(true)
	_make_steady()
	var kinds: Array = ["mireling", "skitter", "sporeling", "thorncast", "brute", "gloamjelly", "motejelly", "sporevent", "bog_tyrant", "thorn_oracle", "gravemaw"]
	var anim_ok: bool = true
	var anim_detail: String = ""
	for k in kinds:
		var opts: Dictionary = {"with_fx": false}
		if str(k) == "bog_tyrant" or str(k) == "thorn_oracle":
			opts["custom_def"] = Data.miniboss_def(str(k))
		var e = _combat._spawn_enemy(str(k), 0.0, -5.0, opts)
		if e == null:
			anim_ok = false
			anim_detail += "%s=null; " % str(k)
			continue
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e._spawn_pulse = 0.0
		var spr: Sprite3D = e.get_node_or_null("ModelPivot/MonsterSprite")
		var base_aligned := false
		if spr != null:
			var top_exp: float = 0.135
			match e.base_form:
				"altar":
					top_exp = 0.26
				"wall":
					top_exp = 0.21
				"shield":
					top_exp = 0.17
				"energy":
					top_exp = 0.15
			base_aligned = _near(spr.position.y, top_exp, 0.002) and _near(spr.offset.y / spr.texture.get_height(), 0.46, 0.002)
		if not base_aligned:
			anim_ok = false
			anim_detail += "%s base-align; " % str(k)
		for step in 72:
			e._anim_t = float(step) * 0.07
			e.windup_left = 0.0
			e._lunge_left = 0.0
			e._hit_punch = 0.0
			e._update_visual(0.0, 1.0, 1.0, false)
			var sc: Vector3 = e._pivot.scale
			if sc.x < 0.949 or sc.x > 1.051 or sc.y < 0.949 or sc.y > 1.051 or sc.z < 0.949 or sc.z > 1.051 or e._pivot.rotation_degrees.length() > 0.001:
				anim_ok = false
				anim_detail += "%s scale=%s; " % [str(k), str(sc)]
				break
		_combat.enemies.erase(e)
		e.queue_free()
	_check(anim_ok, "all_monsters_float_and_squash_within_5_percent_keeping_base_anchored", anim_detail)

	# Windup pulls the body back and brightens the telegraph/glow.
	_clear_field()
	var wb = _spawn_static("brute", 0.0, -5.0)
	wb._spawn_t = wb._spawn_dur
	wb.windup_left = wb.windup_total * 0.5
	wb._update_visual(0.0, 0.0, 0.0, false)
	var windup_ok: bool = float(wb._pivot.position.z) < -0.02 and float(wb._pivot.scale.y) < 0.99 and wb._ring_mat.albedo_color.a > 0.4
	_check(windup_ok, "attack_windup_leans_back_squashes_and_glows", "z=%.3f sy=%.3f ring_a=%.2f" % [float(wb._pivot.position.z), float(wb._pivot.scale.y), wb._ring_mat.albedo_color.a])
	_combat.enemies.erase(wb)
	wb.queue_free()

	# Hit flash: 0.06s white modulate + brief squash, footprint/grid position unchanged.
	_clear_field()
	var hb = _spawn_static("mireling", float(GridLayout.col_center(float(_combat.lane_half_width), 2)), -5.0)
	hb._spawn_t = hb._spawn_dur
	var hp0: Vector3 = hb.position
	var ha0: Vector2 = hb.hit_half_extents
	hb.take_damage(3.0, "test")
	hb._update_visual(0.0, 0.0, 0.0, false)
	var hit_ok: bool = _near(hb.hit_flash_left, 0.06, 0.0001) and hb._sprite.modulate.r > 2.0 and float(hb._pivot.scale.y) < 0.99 and float(hb._pivot.scale.x) > 1.01 and hb.position.is_equal_approx(hp0) and hb.hit_half_extents.is_equal_approx(ha0)
	_check(hit_ok, "hit_flash_point_06s_squash_without_moving_footprint", "flash=%.3f mod=%.2f sy=%.3f sx=%.3f" % [hb.hit_flash_left, hb._sprite.modulate.r, hb._pivot.scale.y, hb._pivot.scale.x])
	_combat.enemies.erase(hb)
	hb.queue_free()

	# Death FX: soul orb + base crack + cull from active enemies.
	_clear_field()
	_make_steady()
	var fx_n0: int = _combat.effects_root.get_child_count()
	var victim = _combat._spawn_enemy("skitter", 0.0, -5.0, {"with_fx": false})
	victim.set_process(false)
	victim.take_damage(999.0, "test")
	var got_soul: bool = false
	var got_crack: bool = false
	for fi in range(fx_n0, _combat.effects_root.get_child_count()):
		var fx_node = _combat.effects_root.get_child(fi)
		var fkind: String = str(fx_node.get_meta("fx_kind", ""))
		if fkind == "soul_orb":
			got_soul = true
		if fkind == "base_crack":
			got_crack = true
	_check(got_soul and got_crack and bool(victim.is_dead) and not _combat.enemies.has(victim), "death_spawns_soul_orb_and_base_crack_and_culls_enemy", "soul=%s crack=%s fx_added=%d" % [str(got_soul), str(got_crack), _combat.effects_root.get_child_count() - fx_n0])
	_clear_field()
	_sd.set_director_paused(false)
	_fresh(true)
