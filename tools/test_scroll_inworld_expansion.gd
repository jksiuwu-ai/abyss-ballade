extends SceneTree
## Scroll-mode arena expansion is in-world: side groups slide outward and floor wings are
## revealed while camera framing/size stays fixed. Fixed legacy mode keeps its old framing.

const Data = preload("res://scripts/combat/combat_data.gd")

var _scene
var _combat
var _arena
var _player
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
		print("FAIL ", label, (" | " + detail) if detail != "" else "")


func _near(a: float, b: float, eps: float = 0.01) -> bool:
	return absf(a - b) <= eps


func _mesh_min_abs_x(mi: MeshInstance3D) -> float:
	var aabb: AABB = mi.get_aabb()
	var xf: Transform3D = _arena._scroll_root.global_transform.affine_inverse() * mi.global_transform
	var worst: float = 999.0
	for i in 8:
		var c: Vector3 = aabb.position + Vector3(aabb.size.x * float(i & 1), aabb.size.y * float((i >> 1) & 1), aabb.size.z * float((i >> 2) & 1))
		worst = minf(worst, absf((xf * c).x))
	return worst


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_arena = _combat.arena
	_player = _combat.player
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.stage_director.set_director_paused(true)
	_player.set_process(false)
	await process_frame

	var cam: Camera3D = _combat.camera
	var cam_pos0: Vector3 = cam.position
	var cam_rot0: Vector3 = cam.rotation
	var fov0: float = cam.fov
	var zoom0: float = float(_combat._cam_zoom)
	var top0: float = float(_combat.get_screen_top_ground_z())
	var bot0: float = float(_combat.get_screen_bottom_ground_z())
	var pmin0: float = float(_combat.get_player_min_z())
	var pmax0: float = float(_combat.get_player_max_z())
	_check(_arena._scroll_left_pivots.size() == 7 and _arena._scroll_right_pivots.size() == 7, "seven_left_and_right_side_pivots")
	_check(_near(float(_arena.scale.x), 1.0, 0.0001) and _near(float(_arena._scroll_left_pivots[0].position.x), 0.0, 0.0001), "base_width_no_pivot_offset_no_arena_scale")
	_check(_arena._scroll_far_left_pivots.size() == 7 and _arena._scroll_far_right_pivots.size() == 7 and _near(float(_arena._scroll_far_left_pivots[0].position.x), 0.0, 0.0001) and _near(float(_arena._scroll_far_right_pivots[0].position.x), 0.0, 0.0001), "base_far_layer_pivots_at_zero")

	var tile0 = _arena._scroll_tiles[0]
	var wing_r = tile0.get_node_or_null("FloorWingR")
	var wing_l = tile0.get_node_or_null("FloorWingL")
	var wing_ok: bool = wing_r != null and wing_l != null
	var wing_aabb_ok: bool = false
	if wing_ok:
		var wr: AABB = (wing_r as MeshInstance3D).get_aabb()
		var wl: AABB = (wing_l as MeshInstance3D).get_aabb()
		wing_aabb_ok = wr.position.x <= 6.81 and wr.end.x >= 9.5 and wl.end.x >= -6.81 and wl.position.x <= -9.5
	_check(wing_ok and wing_aabb_ok, "floor_wings_cover_max_scroll_widening")

	# --- Stage 1 -> 2: lane 6.6 -> 7.92 (delta 1.32)
	_combat.apply_arena_framing(float(Data.BASE_LANE_HALF_WIDTH) * 1.2, 1.22, false)
	await process_frame
	_check(_near(float(_combat.lane_half_width), 7.92, 0.001) and _near(float(_combat.scroll_manager.lane_width), 15.84, 0.001), "stage2_lane_width_updates_to_7_92")
	_check(cam.position.is_equal_approx(cam_pos0) and cam.rotation.is_equal_approx(cam_rot0) and _near(cam.fov, fov0, 0.0001), "stage2_camera_pose_and_fov_unchanged_no_zoom", "pos=%s fov=%.2f" % [str(cam.position), cam.fov])
	_check(_near(float(_combat._cam_zoom_target), 1.0, 0.001) and _near(float(_combat._cam_zoom), 1.0, 0.001), "stage2_camera_zoom_target_stays_1")
	_check(_near(float(_arena.scale.x), 1.0, 0.0001) and _near(float(_arena.scale.y), 1.0, 0.0001) and _near(float(_arena.scale.z), 1.0, 0.0001), "stage2_arena_not_scaled_only_sides_move")
	_check(_near(float(_arena.get_scroll_lane_half_width()), 7.92, 0.001), "stage2_arena_reports_expanded_lane_width")
	var piv_ok: bool = true
	for i in 7:
		if not _near(float(_arena._scroll_left_pivots[i].position.x), -1.32, 0.001) or not _near(float(_arena._scroll_right_pivots[i].position.x), 1.32, 0.001):
			piv_ok = false
	_check(piv_ok, "stage2_every_tile_side_group_slides_out_1_32")
	var far_ok2: bool = true
	for i in 7:
		if not _near(float(_arena._scroll_far_left_pivots[i].position.x), -0.726, 0.001) or not _near(float(_arena._scroll_far_right_pivots[i].position.x), 0.726, 0.001):
			far_ok2 = false
	_check(far_ok2, "stage2_far_layer_follows_at_55_percent", "offset=%.3f" % float(_arena._scroll_far_right_pivots[0].position.x))
	var batch0 = _arena._scroll_tiles[0].get_node_or_null("ScrollSide_R/SideBatch_R")
	_check(batch0 != null and _near(_mesh_min_abs_x(batch0), 7.156 + 1.32, 0.04), "stage2_side_geometry_translates_without_stretch", "min_abs_x=%.3f" % (_mesh_min_abs_x(batch0) if batch0 != null else -1.0))
	var curb0 = _arena._scroll_tiles[0].get_node_or_null("ScrollSide_R/Curb")
	_check(curb0 != null and _near(float(curb0.global_position.x), 6.68 + 1.32, 0.01), "stage2_curb_aligns_with_expanded_wall_bound", "curb_x=%.3f" % (float(curb0.global_position.x) if curb0 != null else -1.0))
	_check(_near(float(_combat.get_screen_top_ground_z()), top0, 0.002) and _near(float(_combat.get_screen_bottom_ground_z()), bot0, 0.002), "stage2_vertical_ground_bounds_unchanged")
	_check(_near(float(_combat.get_player_min_z()), pmin0, 0.01) and _near(float(_combat.get_player_max_z()), pmax0, 0.01), "stage2_player_z_bounds_unchanged")
	_player.position = Vector3(0.0, 0.0, 4.3)
	Input.action_press("move_right")
	_player.process_input(2.0, float(_combat.lane_half_width))
	Input.action_release("move_right")
	_check(_near(float(_player.position.x), 7.92 - 0.55, 0.02), "stage2_player_x_bound_uses_new_width", "x=%.3f" % float(_player.position.x))

	# --- Mid-expansion value behaves continuously (sides slide smoothly, camera fixed)
	_combat.apply_arena_framing(6.6 + 0.66, 1.11, false)
	await process_frame
	_check(_near(float(_arena._scroll_right_pivots[0].position.x), 0.66, 0.001) and _near(float(_arena._scroll_far_right_pivots[0].position.x), 0.363, 0.001) and cam.position.is_equal_approx(cam_pos0) and _near(float(_arena.scale.x), 1.0, 0.0001), "mid_expansion_slides_sides_smoothly_without_zoom")

	# --- Stage 2 -> 3: lane 8.486 -> 10.371 (total delta 3.771)
	_combat.apply_arena_framing(float(Data.BASE_LANE_HALF_WIDTH) * 1.571429, 1.30, false)
	await process_frame
	_check(_near(float(_combat.lane_half_width), 10.371429, 0.001) and _near(float(_arena._scroll_right_pivots[0].position.x), 3.771429, 0.001) and _near(float(_arena._scroll_far_right_pivots[0].position.x), 2.074286, 0.001) and _near(float(_arena.scale.x), 1.0, 0.0001), "stage3_sides_slide_out_3_77_no_scale")
	_check(cam.position.is_equal_approx(cam_pos0) and cam.rotation.is_equal_approx(cam_rot0) and _near(cam.fov, fov0, 0.0001) and _near(float(_combat._cam_zoom_target), 1.0, 0.001), "stage3_camera_still_fixed")
	_check(_near(_mesh_min_abs_x(batch0), 7.156 + 3.771429, 0.04), "stage3_side_geometry_translated_by_3_77", "min_abs_x=%.3f" % _mesh_min_abs_x(batch0))
	_player.position = Vector3(0.0, 0.0, 4.3)
	Input.action_press("move_right")
	_player.process_input(2.0, float(_combat.lane_half_width))
	Input.action_release("move_right")
	_check(_near(float(_player.position.x), 10.371429 - 1.011429, 0.02), "stage3_player_x_bound_uses_new_width", "x=%.3f" % float(_player.position.x))
	_check(_near(float(_combat.get_screen_top_ground_z()), top0, 0.002) and _near(float(_combat.get_player_min_z()), pmin0, 0.01), "stage3_vertical_gameplay_window_unchanged")

	# --- Stage jump (F3/F5 checkpoint helper) snaps the director to stage 3 with sides out.
	_check(_combat.stage_director.debug_force_segment(2, true) and _near(float(_combat.lane_half_width), 10.371429, 0.001) and _near(float(_arena._scroll_right_pivots[0].position.x), 3.771429, 0.001), "stage_jump_snaps_to_stage3_width")
	await process_frame
	_check(cam.position.is_equal_approx(cam_pos0) and _near(cam.fov, fov0, 0.0001) and _near(float(_combat._cam_zoom_target), 1.0, 0.001), "stage_jump_keeps_fixed_scroll_camera")

	# --- F7 A/B: fixed legacy restores x-scale + zoom; scroll returns to in-world expansion
	_combat.set_layout_mode("fixed")
	await process_frame
	_check(_near(float(_arena.scale.x), 1.571429, 0.01) and float(_combat._cam_zoom_target) > 1.2 and float(cam.position.y) > cam_pos0.y * 1.1, "f7_fixed_restores_legacy_scale_and_zoom", "scale=%.2f zoom_t=%.2f cam_y=%.2f" % [_arena.scale.x, _combat._cam_zoom_target, cam.position.y])
	_combat.set_layout_mode("scroll")
	await process_frame
	_check(_near(float(_arena.scale.x), 1.0, 0.0001) and _near(float(_combat._cam_zoom_target), 1.0, 0.001) and cam.position.is_equal_approx(cam_pos0) and _near(float(_arena._scroll_right_pivots[0].position.x), 3.771429, 0.001), "f7_scroll_restores_fixed_camera_and_inworld_width")

	# --- Reset to stage 1 collapses sides again, camera remains fixed
	_combat.apply_arena_framing(float(Data.BASE_LANE_HALF_WIDTH), 1.0, true)
	await process_frame
	_check(_near(float(_arena._scroll_right_pivots[0].position.x), 0.0, 0.001) and _near(float(_arena._scroll_left_pivots[0].position.x), 0.0, 0.001) and _near(float(_arena._scroll_far_right_pivots[0].position.x), 0.0, 0.001) and _near(float(_arena._scroll_far_left_pivots[0].position.x), 0.0, 0.001) and _near(float(_combat.lane_half_width), 6.6, 0.001), "reset_collapses_side_groups_to_base")
	_check(cam.position.is_equal_approx(cam_pos0) and _near(float(_combat._cam_zoom_target), 1.0, 0.001), "reset_keeps_fixed_scroll_camera")

	print("SCROLL_INWORLD_EXPANSION_RESULT pass=%d fail=%d" % [_pass, _fail])
	_combat.queue_free()
	await process_frame
	quit(1 if _fail > 0 else 0)
