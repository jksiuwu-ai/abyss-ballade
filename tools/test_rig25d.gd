extends SceneTree
## Headless gate test for the VESPER 2.5D 5-direction rig (VesperRig25D):
## - 5 direction frames (-72 / -48 / 0 / +48 / +72), 2048px textures, manifest + orb anchors
## - single visible view (no ghosting)
## - direction state machine boundaries -60 / -24 / +24 / +60 with 3 deg hysteresis
## - residual aim lean clamped to +-12 deg (visual 0.55) around the feet pivot
## - idle / run / cast / hit procedural animation, cast orb boost, hit flash, reset_state
## - API compatibility getters (view count, visible ids, weights, active anim, orb position)
##
## Usage: godot --headless --path . --script res://tools/test_rig25d.gd

const Rig = preload("res://scripts/combat/rig25d/vesper_rig25d.gd")

var _rig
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


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	_rig = Rig.new()
	_rig.name = "VesperRig25D"
	root.add_child(_rig)
	await _frames(3)
	await _test_structure()
	await _test_direction_switch()
	await _test_residual_lean()
	await _test_animations()
	await _test_orb_and_flash()
	await _test_reset_and_api()
	print("RIG25D_TEST_DONE pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func _active() -> Variant:
	return _rig.get_active_view_node()


func _visible_count() -> int:
	var c: int = 0
	for v in _rig.views:
		if v.visible and v.modulate.a > 0.99:
			c += 1
	return c


func _assert_single(index: int, label: String) -> void:
	var ok_idx: bool = _rig.get_active_index() == index
	var ok_vis: bool = _rig.get_visible_view_ids() == [Rig.VIEW_IDS[index]] and _visible_count() == 1
	_check(ok_idx and ok_vis, label, "active=%d visible=%s" % [_rig.get_active_index(), str(_rig.get_visible_view_ids())])


func _test_structure() -> void:
	_check(_rig.rig_ready, "rig_ready")
	_check(_rig.get_view_count() == 5, "five_views", str(_rig.get_view_count()))
	var ids: Array = []
	for v in _rig.views:
		ids.append(v.view_id)
	_check(ids == Rig.VIEW_IDS, "view_ids_order", str(ids))
	_check(Rig.KEY_ANGLES == [-72.0, -48.0, 0.0, 48.0, 72.0], "key_angles")
	_check(Rig.BIN_BOUNDARIES == [-60.0, -24.0, 24.0, 60.0], "bin_boundaries")
	_check(_near(Rig.HYSTERESIS_DEG, 3.0), "hysteresis_3deg")
	_check(Rig.LEAN_MAX_DEG == 12.0, "lean_max_12deg")
	for v in _rig.views:
		_check(v.built and v.texture != null, "built_%s" % v.view_id)
		_check(v.texture.get_width() == 2048 and v.texture.get_height() == 2048, "tex_2048_%s" % v.view_id)
		_check(v.body != null and v.orb_glow != null and v.flash_sprite != null, "nodes_%s" % v.view_id)
		_check(v.orb_glow.material is CanvasItemMaterial and v.orb_glow.material.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD, "orb_additive_%s" % v.view_id)
	_check(_rig.get_animation_names() == ["idle", "run", "cast", "hit"], "anim_names", str(_rig.get_animation_names()))
	_assert_single(2, "initial_aim_0")
	_check(_rig.get_active_view_id() == "aim_0", "initial_view_id")
	var orb_pos: Vector2 = _rig.get_active_orb_local_position()
	var exp_orb: Vector2 = _active().pivot.position + _active().orb_local
	_check(orb_pos.is_equal_approx(exp_orb), "orb_local_position", str(orb_pos))
	_check(_active().orb_glow.position.is_equal_approx(_active().orb_local), "orb_glow_anchor")


func _test_direction_switch() -> void:
	# exact bins (jumping across several bins steps through them)
	var cases := [[-72.0, 0], [-48.0, 1], [0.0, 2], [48.0, 3], [72.0, 4]]
	for c in cases:
		_rig.set_aim_deg(c[0])
		await _frames(1)
		_assert_single(c[1], "exact_%d" % int(c[0]))
	# boundary -60 (bin0 / bin1): enter bin0 at <= -63, go back at >= -57
	_rig.set_aim_deg(-48.0)
	await _frames(1)
	_rig.set_aim_deg(-62.0)
	await _frames(1)
	_assert_single(1, "hyst_-60_hold_1_at_-62")
	_rig.set_aim_deg(-64.0)
	await _frames(1)
	_assert_single(0, "hyst_-60_enter_0_at_-64")
	_rig.set_aim_deg(-58.0)
	await _frames(1)
	_assert_single(0, "hyst_-60_hold_0_at_-58")
	_rig.set_aim_deg(-56.0)
	await _frames(1)
	_assert_single(1, "hyst_-60_back_to_1_at_-56")
	# boundary -24 (bin1 / bin2): enter bin1 at <= -27, back at >= -21
	_rig.set_aim_deg(0.0)
	await _frames(1)
	_rig.set_aim_deg(-25.0)
	await _frames(1)
	_assert_single(2, "hyst_-24_hold_2_at_-25")
	_rig.set_aim_deg(-28.0)
	await _frames(1)
	_assert_single(1, "hyst_-24_enter_1_at_-28")
	_rig.set_aim_deg(-22.0)
	await _frames(1)
	_assert_single(1, "hyst_-24_hold_1_at_-22")
	_rig.set_aim_deg(-20.0)
	await _frames(1)
	_assert_single(2, "hyst_-24_back_to_2_at_-20")
	# boundary +24 (bin2 / bin3)
	_rig.set_aim_deg(25.0)
	await _frames(1)
	_assert_single(2, "hyst_24_hold_2_at_25")
	_rig.set_aim_deg(28.0)
	await _frames(1)
	_assert_single(3, "hyst_24_enter_3_at_28")
	_rig.set_aim_deg(22.0)
	await _frames(1)
	_assert_single(3, "hyst_24_hold_3_at_22")
	_rig.set_aim_deg(20.0)
	await _frames(1)
	_assert_single(2, "hyst_24_back_to_2_at_20")
	# boundary +60 (bin3 / bin4)
	_rig.set_aim_deg(48.0)
	await _frames(1)
	_rig.set_aim_deg(62.0)
	await _frames(1)
	_assert_single(3, "hyst_60_hold_3_at_62")
	_rig.set_aim_deg(64.0)
	await _frames(1)
	_assert_single(4, "hyst_60_enter_4_at_64")
	_rig.set_aim_deg(58.0)
	await _frames(1)
	_assert_single(4, "hyst_60_hold_4_at_58")
	_rig.set_aim_deg(56.0)
	await _frames(1)
	_assert_single(3, "hyst_60_back_to_3_at_56")
	# weights one-hot
	_rig.set_aim_deg(0.0)
	await _frames(1)
	var w: PackedFloat32Array = _rig.get_current_weights()
	_check(w == PackedFloat32Array([0.0, 0.0, 1.0, 0.0, 0.0]), "weights_onehot_aim_0", str(w))
	# view change signal
	var seen: Array = []
	var cb := func(index: int, vid: String) -> void:
		seen.append([index, vid])
	_rig.view_changed.connect(cb)
	_rig.set_aim_deg(70.0)
	await _frames(1)
	_check(seen.size() == 1 and seen[0][0] == 4 and seen[0][1] == "aim_p72", "view_changed_signal", str(seen))
	_rig.view_changed.disconnect(cb)


func _test_residual_lean() -> void:
	_rig.reset_state()
	await _frames(2)
	_rig.set_aim_deg(24.0)
	await _frames(1)
	_assert_single(2, "lean_hold_0_at_24")
	var v = _active()
	_check(_near(v.residual_deg, 24.0, 0.01) and _near(v.target_lean_deg, 12.0, 0.01), "lean_clamped_12_at_aim24", "res=%.2f target=%.2f" % [v.residual_deg, v.target_lean_deg])
	for i in 45:
		await process_frame
	_check(absf(v.smooth_residual - 12.0) <= 1.0, "lean_smoothed_toward_12", "smooth=%.2f" % v.smooth_residual)
	var rot_deg: float = v.pivot.rotation_degrees
	_check(rot_deg > 4.5 and rot_deg < 8.5, "lean_visual_rotation_~6.6deg", "rot=%.2f" % rot_deg)
	# negative side: aim -30 lands in aim_m48 bin, residual = -30 - (-48) = +18 -> target lean +12
	_rig.set_aim_deg(-30.0)
	await _frames(1)
	_assert_single(1, "lean_bin_m48_at_-30")
	v = _active()
	_check(_near(v.residual_deg, 18.0, 0.01) and _near(v.target_lean_deg, 12.0, 0.01), "lean_m48_target_12_at_-30", "res=%.2f target=%.2f" % [v.residual_deg, v.target_lean_deg])
	# other views have zero residual
	var others_zero := true
	for i in _rig.views.size():
		if i != _rig.get_active_index() and not _near(_rig.views[i].residual_deg, 0.0):
			others_zero = false
	_check(others_zero, "inactive_views_zero_residual")
	# aim -64 crosses the -60 boundary (+3 deg hysteresis -> -63) into aim_m72, residual = -64 - (-72) = +8
	_rig.set_aim_deg(-64.0)
	await _frames(30)
	_assert_single(0, "aim_-64_lands_bin_m72")
	v = _active()
	_check(_near(v.residual_deg, 8.0, 0.01) and _near(v.target_lean_deg, 8.0, 0.01), "m72_residual_8_at_-64", "res=%.2f" % v.residual_deg)
	_check(v.pivot.rotation_degrees > 2.5 and v.pivot.rotation_degrees < 6.0, "m72_positive_visual_rotation", "rot=%.2f" % v.pivot.rotation_degrees)
	# aim -82 residual clamped to -12 -> negative visual rotation
	_rig.set_aim_deg(-82.0)
	await _frames(30)
	v = _active()
	_check(_near(v.residual_deg, -10.0, 0.01) and _near(v.target_lean_deg, -10.0, 0.01), "m72_residual_-10_at_-82", "res=%.2f" % v.residual_deg)
	_check(v.pivot.rotation_degrees < -3.5 and v.pivot.rotation_degrees > -7.0, "m72_negative_visual_rotation", "rot=%.2f" % v.pivot.rotation_degrees)


func _test_animations() -> void:
	_rig.reset_state()
	await _frames(2)
	_check(_rig.get_active_anim() == "idle", "anim_initial_idle")
	var v = _active()
	var y0: float = v.pivot.position.y
	_rig.set_motion(true, 0.8)
	await _frames(3)
	_check(_rig.base_anim == "run" and v.anim == "run" and _rig.get_active_anim() == "run", "motion_run")
	var saw_bounce := false
	for i in 20:
		await process_frame
		if absf(v.pivot.position.y - y0) > 1.0:
			saw_bounce = true
	_check(saw_bounce, "run_bounce_moves_pivot")
	_rig.set_motion(false, 0.0)
	await _frames(2)
	_check(_rig.base_anim == "idle" and v.anim == "idle", "motion_back_to_idle")
	# cast override
	_rig.play_cast()
	await _frames(2)
	_check(_rig.get_active_anim() == "cast" and v.anim == "cast" and v.cast_t >= 0.0, "cast_override_active")
	await create_timer(0.75).timeout
	_check(_rig.get_active_anim() == "idle" and v.anim == "idle" and v.cast_t < 0.0, "cast_override_finishes")
	# hit override
	_rig.play_hit()
	await _frames(2)
	_check(_rig.get_active_anim() == "hit" and v.anim == "hit" and v.flash > 0.3, "hit_override_active", "flash=%.2f" % v.flash)
	await create_timer(0.5).timeout
	_check(_rig.get_active_anim() == "idle" and v.anim == "idle" and v.flash <= 0.01, "hit_override_finishes")
	# force_animation manual hold
	_rig.force_animation("run")
	await _frames(2)
	_check(v.anim == "run" and _rig.get_active_anim() == "run", "force_animation_run")
	_rig.force_animation("idle")
	await _frames(2)
	_check(v.anim == "idle", "force_animation_idle")


func _test_orb_and_flash() -> void:
	_rig.reset_state()
	await _frames(4)
	var v = _active()
	var base_scale: float = v.orb_glow.scale.x
	var base_alpha: float = v.orb_glow.modulate.a
	_check(base_scale > 0.2 and base_scale < 1.0 and v.orb_glow.visible, "orb_glow_scale", "scale=%.2f" % base_scale)
	_rig.force_animation("cast")
	await create_timer(0.25).timeout
	_check(v.orb_glow.scale.x > base_scale * 1.25, "cast_orb_glow_boost", "scale=%.2f base=%.2f" % [v.orb_glow.scale.x, base_scale])
	_check(v.orb_glow.modulate.a > base_alpha + 0.15, "cast_orb_glow_alpha", "a=%.2f base=%.2f" % [v.orb_glow.modulate.a, base_alpha])
	_rig.reset_state()
	await _frames(2)
	_check(not v.flash_sprite.visible and v.flash <= 0.001, "flash_idle_off")
	_rig.play_hit()
	await _frames(2)
	_check(v.flash_sprite.visible and v.flash > 0.3 and float(v.flash_mat.get_shader_parameter("flash")) > 0.3, "hit_flash_overlay_on")
	await create_timer(0.5).timeout
	_check(not v.flash_sprite.visible and v.flash <= 0.01, "hit_flash_overlay_off")


func _test_reset_and_api() -> void:
	_rig.set_aim_deg(70.0)
	_rig.set_motion(true, 0.5)
	await _frames(3)
	_rig.reset_state()
	await _frames(2)
	_assert_single(2, "reset_state_aim_0")
	_check(_near(_rig.get_aim_deg(), 0.0) and _rig.get_active_anim() == "idle", "reset_state_clean")
	_check(_rig.get_active_view_id() == "aim_0", "reset_state_view_id")
	# orb position differs per view and is finite
	var positions: Array = []
	for c in [[-72.0, 0], [-48.0, 1], [0.0, 2], [48.0, 3], [72.0, 4]]:
		_rig.set_aim_deg(c[0])
		await _frames(1)
		var p: Vector2 = _rig.get_active_orb_local_position()
		positions.append(p)
		_check(p.x > 256.0 and p.y < 492.0 and p.y > 0.0, "orb_pos_onscreen_%s" % Rig.VIEW_IDS[c[1]], str(p))
	var distinct := true
	for i in range(1, positions.size()):
		if positions[i].distance_to(positions[i - 1]) < 3.0:
			distinct = false
	_check(distinct, "orb_positions_per_view_distinct")
