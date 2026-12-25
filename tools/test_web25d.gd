extends SceneTree
## Headless gate test for the Web flipbook 2.5D rig (VesperWeb25D):
## baked frame atlases (3 sheets, 180 frames), 5 views, direction hysteresis, lean, clip frames,
## cast/hit overrides, orb glow boost, flash tint, reset_state, API mirrored from VesperRigby25D.
## Usage: godot --headless --path . --script res://tools/test_web25d.gd

const Rig = preload("res://scripts/combat/rigby25d/vesper_web25d.gd")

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
	_rig.name = "VesperWeb25D"
	root.add_child(_rig)
	await _frames(4)
	_check(_rig.rig_ready, "web_rig_ready")
	_check(_rig.get_view_count() == 5, "five_views")
	_check(_rig.sheets.size() == 3, "three_sheets", str(_rig.sheets.size()))
	_check(_rig.frames_db["views"]["aim_0"]["clips"]["idle"].size() == 10, "idle_10_frames")
	_check(_rig.frames_db["views"]["aim_0"]["clips"]["run"].size() == 10, "run_10_frames")
	_check(_rig.frames_db["views"]["aim_0"]["clips"]["cast"].size() == 10, "cast_10_frames")
	_check(_rig.frames_db["views"]["aim_0"]["clips"]["hit"].size() == 6, "hit_6_frames")
	for v in _rig.views:
		_check(v.built and v.sprite != null and v.orb_glow != null, "built_%s" % v.view_id)
		_check(v.sprite.region_rect.size == Vector2(256, 256), "tile_256_%s" % v.view_id)
		_check(v.sprite.texture != null and v.sprite.texture.get_width() == 2048, "sheet_2048_%s" % v.view_id)
	_check(_rig.get_active_index() == 2 and _rig.get_active_view_id() == "aim_0", "initial_aim_0")
	_check(_rig.get_visible_view_ids() == ["aim_0"], "initial_visible")
	# bins + hysteresis
	for c in [[-72.0, 0], [-48.0, 1], [0.0, 2], [48.0, 3], [72.0, 4]]:
		_rig.set_aim_deg(c[0])
		await _frames(1)
		_check(_rig.get_active_index() == c[1] and _rig.get_visible_view_ids() == [Rig.VIEW_IDS[c[1]]], "bin_%d" % int(c[0]))
	_rig.set_aim_deg(0.0)
	await _frames(1)
	_rig.set_aim_deg(-25.0)
	await _frames(1)
	_check(_rig.get_active_index() == 2, "hyst_-24_hold_2_at_-25")
	_rig.set_aim_deg(-28.0)
	await _frames(1)
	_check(_rig.get_active_index() == 1, "hyst_-24_enter_1_at_-28")
	_rig.set_aim_deg(-22.0)
	await _frames(1)
	_check(_rig.get_active_index() == 1, "hyst_-24_hold_1_at_-22")
	_rig.set_aim_deg(-20.0)
	await _frames(1)
	_check(_rig.get_active_index() == 2, "hyst_-24_back_2_at_-20")
	_rig.set_aim_deg(64.0)
	await _frames(1)
	_check(_rig.get_active_index() == 4, "hyst_60_enter_4_at_64")
	_rig.set_aim_deg(58.0)
	await _frames(1)
	_check(_rig.get_active_index() == 4, "hyst_60_hold_4_at_58")
	_rig.set_aim_deg(56.0)
	await _frames(1)
	_check(_rig.get_active_index() == 3, "hyst_60_back_3_at_56")
	# lean
	_rig.reset_state()
	await _frames(2)
	_rig.set_aim_deg(24.0)
	await _frames(2)
	var v = _rig.get_active_view_node()
	_check(_near(v.residual_deg, 24.0) and _near(v.target_lean_deg, 12.0), "lean_target_12")
	for i in 45:
		await process_frame
	_check(absf(v.rotation_degrees - 6.6) < 1.0, "lean_rotation_~6.6", "rot=%.2f" % v.rotation_degrees)
	# frames advance during idle
	_rig.reset_state()
	await _frames(2)
	var f0: int = _rig.get_active_frame_index()
	await create_timer(0.45).timeout
	var f1: int = _rig.get_active_frame_index()
	_check(f0 != f1, "idle_frames_advance", "%d -> %d" % [f0, f1])
	# run clip + base anim
	_rig.set_motion(true, 1.0)
	await _frames(2)
	_check(_rig.get_active_anim() == "run" and _near(_rig.anim_t, 0.0, 0.15), "motion_run_resets_frames")
	await create_timer(0.3).timeout
	_check(_rig.get_active_anim() == "run", "run_stays")
	_rig.set_motion(false, 0.0)
	await _frames(2)
	_check(_rig.get_active_anim() == "idle", "motion_idle")
	# cast override
	_rig.force_animation("cast")
	await _frames(2)
	_check(_rig.get_active_anim() == "cast", "cast_active")
	await create_timer(0.3).timeout
	_check(v.orb_glow.scale.x > v.base_orb_scale * 1.2, "cast_orb_boost", "%.2f vs %.2f" % [v.orb_glow.scale.x, v.base_orb_scale])
	await create_timer(0.5).timeout
	_check(_rig.get_active_anim() == "idle", "cast_finishes")
	# hit override
	_rig.force_animation("hit")
	await _frames(2)
	_check(_rig.get_active_anim() == "hit" and v.flash > 0.3, "hit_active_flash")
	await create_timer(0.55).timeout
	_check(_rig.get_active_anim() == "idle" and v.flash <= 0.001, "hit_finishes")
	# reset + orb positions
	_rig.set_aim_deg(72.0)
	_rig.set_motion(true, 0.5)
	await _frames(2)
	_rig.reset_state()
	await _frames(2)
	_check(_rig.get_active_index() == 2 and _near(_rig.get_aim_deg(), 0.0) and _rig.get_active_anim() == "idle", "reset_state")
	for c in [[-72.0, "aim_m72"], [-48.0, "aim_m48"], [0.0, "aim_0"], [48.0, "aim_p48"], [72.0, "aim_p72"]]:
		_rig.set_aim_deg(c[0])
		await _frames(1)
		var p: Vector2 = Vector2(256.0, 492.0) + _rig.get_active_orb_local_position()
		_check(p.x > 300.0 and p.x < 470.0 and p.y > 180.0 and p.y < 330.0, "orb_onscreen_%s" % c[1], str(p))
	print("WEB25D_TEST_DONE pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
