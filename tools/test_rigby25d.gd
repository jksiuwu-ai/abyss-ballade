extends SceneTree
## Headless gate test for the Rigby2D-powered VESPER 2.5D rig (VesperRigby25D):
## - 5 RigbySkeleton2D views load from assets/characters/demon_girl/rigby25d/<view>/<view>.skel
## - one visible view, direction bins -60/-24/+24/+60 with 3 deg hysteresis, view_changed signal
## - residual lean clamp +-12 deg (visual 0.55) around feet centre
## - idle/run/cast/hit clips exist on each skeleton; play/queue overrides via wrapper
## - procedural orb glow boost during cast, hit tint pulse during hit, reset_state, API getters
##
## Usage: godot --headless --path . --script res://tools/test_rigby25d.gd

const Rig = preload("res://scripts/combat/rigby25d/vesper_rigby25d.gd")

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
	if not ClassDB.class_exists("RigbySkeleton2D"):
		print("FAIL rigby2d_addon_registered")
		print("RIGBY25D_TEST_DONE pass=0 fail=1")
		quit(1)
		return
	_check(true, "rigby2d_addon_registered")
	_rig = Rig.new()
	_rig.name = "VesperRigby25D"
	root.add_child(_rig)
	await _frames(4)
	await _test_structure()
	await _test_direction_switch()
	await _test_residual_lean()
	await _test_animations()
	await _test_orb_flash_reset()
	print("RIGBY25D_TEST_DONE pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func _active():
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
	_check(Rig.VIEW_IDS == ["aim_m72", "aim_m48", "aim_0", "aim_p48", "aim_p72"], "view_ids")
	_check(Rig.KEY_ANGLES == [-72.0, -48.0, 0.0, 48.0, 72.0], "key_angles")
	_check(Rig.BIN_BOUNDARIES == [-60.0, -24.0, 24.0, 60.0], "bin_boundaries")
	for v in _rig.views:
		_check(v.built and v.rig != null, "built_%s" % v.view_id)
		_check(v.rig.get_class() == "RigbySkeleton2D", "rigby_node_%s" % v.view_id)
		_check(v.rig.get("skeleton_file") == "res://assets/characters/demon_girl/rigby25d/%s/%s.skel" % [v.view_id, v.view_id], "skel_path_%s" % v.view_id)
		var anims: Array = []
		for a in v.rig.call("get_animation_names"):
			anims.append(str(a))
		_check(anims.has("idle") and anims.has("run") and anims.has("cast") and anims.has("hit"), "anims_4_%s" % v.view_id, str(anims))
		_check(v.rig.call("get_bone_names").size() == 9, "bones_9_%s" % v.view_id)
		_check(v.orb_glow != null and v.orb_glow.visible, "orb_glow_%s" % v.view_id)
		_check(v.orb_glow.position.is_equal_approx(v.orb_local), "orb_anchor_%s" % v.view_id)
		_check(v.orb_local.x > 60.0 and v.orb_local.x < 220.0 and v.orb_local.y < -150.0 and v.orb_local.y > -300.0, "orb_sensible_%s" % v.view_id, str(v.orb_local))
	_assert_single(2, "initial_aim_0")
	_check(_rig.get_active_view_id() == "aim_0", "initial_view_id")
	_check(_rig.get_animation_names() == ["idle", "run", "cast", "hit"], "wrapper_anim_names")


func _test_direction_switch() -> void:
	for c in [[-72.0, 0], [-48.0, 1], [0.0, 2], [48.0, 3], [72.0, 4]]:
		_rig.set_aim_deg(c[0])
		await _frames(1)
		_assert_single(c[1], "exact_%d" % int(c[0]))
	# -60 boundary (bin0 / bin1): enter bin0 at <= -63, back at >= -57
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
	_assert_single(1, "hyst_-60_back_1_at_-56")
	# -24 boundary (bin1 / bin2)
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
	_assert_single(2, "hyst_-24_back_2_at_-20")
	# +24 boundary (bin2 / bin3)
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
	_assert_single(2, "hyst_24_back_2_at_20")
	# +60 boundary (bin3 / bin4)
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
	_assert_single(3, "hyst_60_back_3_at_56")
	# signal + weights
	_rig.set_aim_deg(0.0)
	await _frames(1)
	var w: PackedFloat32Array = _rig.get_current_weights()
	_check(w == PackedFloat32Array([0.0, 0.0, 1.0, 0.0, 0.0]), "weights_onehot", str(w))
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
	await _frames(3)
	_rig.set_aim_deg(24.0)
	await _frames(2)
	_assert_single(2, "lean_hold_0_at_24")
	var v = _active()
	_check(_near(v.residual_deg, 24.0) and _near(v.target_lean_deg, 12.0), "lean_target_12_at_24", "res=%.2f target=%.2f" % [v.residual_deg, v.target_lean_deg])
	for i in 45:
		await process_frame
	_check(absf(v.smooth_residual - 12.0) <= 1.0, "lean_smoothed_toward_12", "smooth=%.2f" % v.smooth_residual)
	var rot: float = v.rotation_degrees
	_check(rot > 4.5 and rot < 7.5, "lean_visual_rotation_~6.6", "rot=%.2f" % rot)
	_rig.set_aim_deg(-30.0)
	await _frames(2)
	_assert_single(1, "lean_bin_m48_at_-30")
	v = _active()
	_check(_near(v.residual_deg, 18.0) and _near(v.target_lean_deg, 12.0), "m48_target_12_at_-30")
	var zero_ok := true
	for i in _rig.views.size():
		if i != _rig.get_active_index() and not _near(_rig.views[i].residual_deg, 0.0):
			zero_ok = false
	_check(zero_ok, "inactive_views_zero_residual")


func _test_animations() -> void:
	_rig.reset_state()
	await _frames(3)
	_check(_rig.get_active_anim() == "idle", "anim_initial_idle")
	var v = _active()
	_check(str(v.rig.call("get_current_animation", 0)) == "idle", "rigby_current_idle", str(v.rig.call("get_current_animation", 0)))
	_rig.set_motion(true, 0.8)
	await _frames(3)
	_check(_rig.base_anim == "run" and _rig.get_active_anim() == "run", "motion_run")
	_check(str(v.rig.call("get_current_animation", 0)) == "run", "rigby_current_run", str(v.rig.call("get_current_animation", 0)))
	_rig.set_motion(false, 0.0)
	await _frames(3)
	_check(_rig.base_anim == "idle" and str(v.rig.call("get_current_animation", 0)) == "idle", "motion_idle")
	_rig.play_cast()
	await _frames(2)
	_check(_rig.get_active_anim() == "cast" and str(v.rig.call("get_current_animation", 0)) == "cast", "cast_override_active")
	await create_timer(0.85).timeout
	_check(_rig.get_active_anim() == "idle" and str(v.rig.call("get_current_animation", 0)) == "idle", "cast_override_finishes")
	_rig.play_hit()
	await _frames(2)
	_check(_rig.get_active_anim() == "hit" and v.flash > 0.3, "hit_override_active", "flash=%.2f" % v.flash)
	await create_timer(0.55).timeout
	_check(_rig.get_active_anim() == "idle" and v.flash <= 0.01, "hit_override_finishes")
	_rig.force_animation("run")
	await _frames(2)
	_check(_rig.get_active_anim() == "run" and str(v.rig.call("get_current_animation", 0)) == "run", "force_run")
	_rig.force_animation("idle")
	await _frames(2)
	_check(_rig.get_active_anim() == "idle", "force_idle")


func _test_orb_flash_reset() -> void:
	_rig.reset_state()
	await _frames(4)
	var v = _active()
	var base_scale: float = v.orb_glow.scale.x
	_check(base_scale > 0.1 and base_scale < 1.5, "orb_scale_sane", str(base_scale))
	_rig.force_animation("cast")
	await create_timer(0.3).timeout
	_check(v.orb_glow.scale.x > base_scale * 1.25, "cast_orb_boost", "scale=%.2f base=%.2f" % [v.orb_glow.scale.x, base_scale])
	_check(v.orb_glow.modulate.a > 0.7, "cast_orb_alpha", str(v.orb_glow.modulate.a))
	await create_timer(0.5).timeout
	_rig.reset_state()
	await _frames(3)
	_check(v.rig.modulate == Color(1, 1, 1, 1), "reset_modulate_clean")
	_rig.play_hit()
	await _frames(3)
	_check(v.flash > 0.3 and v.rig.modulate != Color(1, 1, 1, 1), "hit_flash_tint", "mod=%s" % str(v.rig.modulate))
	await create_timer(0.55).timeout
	_check(v.flash <= 0.001 and v.rig.modulate == Color(1, 1, 1, 1), "hit_tint_off")
	_rig.set_aim_deg(72.0)
	_rig.set_motion(true, 0.5)
	await _frames(3)
	_rig.reset_state()
	await _frames(2)
	_assert_single(2, "reset_state_aim_0")
	_check(_near(_rig.get_aim_deg(), 0.0) and _rig.get_active_anim() == "idle", "reset_state_clean")
	# orb positions on screen sensible for all 5 views
	for c in [[-72.0, "aim_m72"], [-48.0, "aim_m48"], [0.0, "aim_0"], [48.0, "aim_p48"], [72.0, "aim_p72"]]:
		_rig.set_aim_deg(c[0])
		await _frames(1)
		var p: Vector2 = Vector2(256.0, 492.0) + _rig.get_active_orb_local_position()
		_check(p.x > 300.0 and p.x < 470.0 and p.y > 180.0 and p.y < 330.0, "orb_onscreen_%s" % c[1], str(p))
