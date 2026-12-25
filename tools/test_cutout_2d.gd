extends SceneTree
## Headless gate test for the v2 2D cutout VESPER rig:
## - 5 rear aim views at -72/-40/0/+40/+72, single visible view (no double-view ghosting)
## - threshold + hysteresis direction switching, subtle bin-local upper-body lean
## - continuous weighted body mesh + rigid leg cutout sprites animated under leg bones (run)
## - idle/run/cast/hit animations, orb pulse, hit flash, SubViewport -> billboard Sprite3D
## - F6 2D / existing 3D backup toggle, gameplay stats untouched

const Data = preload("res://scripts/combat/combat_data.gd")
const CombatInput = preload("res://scripts/combat/combat_input.gd")

var _scene
var _combat
var _hud
var _player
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


func _release_actions() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "fire", "nova", "toggle_autofire"]:
		Input.action_release(a)


func _clear_enemies() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null


func _fresh(id: String) -> void:
	_release_actions()
	_hud._joystick_enabled = false
	_hud._release_all_joysticks()
	_hud._aim_touch_mode = false
	_hud._aim_last_dir = Vector2.ZERO
	_combat.start_run(id)
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	_clear_enemies()
	_combat.projectiles.clear()
	_combat.drop_manager.clear()
	_combat.ball_pool.enabled = false
	_player.set_process(false)
	_rig = _player.get_cutout_rig()
	if _rig != null:
		_rig.set_process(false)


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_hud = _combat.hud
	_player = _combat.player

	_fresh("wanderer")
	# Legacy v2 cutout gate: force old 3D-default / legacy-cutout semantics (final default is now 2.5D Rigby2D).
	_player.set_rig25d_enabled(false)
	await _frames(2)
	_test_default_mode_and_f6()
	if not _player.cutout_2d_enabled:
		_player.toggle_cutout_mode()
	_fresh("wanderer")
	_test_structure()
	await _test_direction_switch_no_ghost_and_hysteresis()
	_test_animation_tracks_and_overrides()
	_test_player_hooks_reset_and_death()
	_test_other_characters_and_backup_restore()

	_combat.get_tree().paused = false
	_hud._release_all_joysticks()
	_combat.queue_free()
	await _frames(2)
	print("CUTOUT_2D_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ===========================================================================
# 1. Rig structure
# ===========================================================================
func _test_structure() -> void:
	_check(_rig != null and bool(_rig.rig_ready), "cutout_rig_ready")
	_check(_rig.get_view_count() == 5, "five_direction_view_rigs", str(_rig.get_view_count()))
	_check(_rig.VIEW_IDS == ["aim_-72", "aim_-40", "aim_0", "aim_+40", "aim_+72"], "v2_bin_ids", str(_rig.VIEW_IDS))
	_check(_rig.KEY_ANGLES == [-72.0, -40.0, 0.0, 40.0, 72.0], "v2_bin_key_angles", str(_rig.KEY_ANGLES))
	var names: Array[String] = _rig.get_bone_names()
	for b in ["hips", "torso", "head", "hair_left", "hair_right", "wing_left", "wing_right", "arm_left", "arm_right", "skirt", "leg_left", "leg_right", "staff"]:
		_check(names.has(b), "bone_required_" + b)
	var anims: Array[String] = _rig.get_animation_names()
	for a in ["idle", "run", "cast", "hit"]:
		_check(anims.has(a), "animation_required_" + a, str(anims))

	var v0 = _rig.views[0]
	_check(v0.skeleton is Skeleton2D, "view_has_skeleton2d")
	_check(v0.strips.size() == 32, "mesh_grid_32_strips", str(v0.strips.size()))
	var total_bones: int = 0
	var total_verts: int = 0
	var max_err: float = 0.0
	for s in v0.strips:
		var poly: Polygon2D = s
		total_bones += poly.get_bone_count()
		total_verts += poly.polygon.size()
		var n: int = poly.polygon.size()
		for vi in range(0, n, 3):
			var sum: float = 0.0
			for bi in range(poly.get_bone_count()):
				var w: PackedFloat32Array = poly.get_bone_weights(bi)
				if vi < w.size():
					sum += w[vi]
			max_err = maxf(max_err, absf(sum - 1.0))
	_check(total_bones > 100, "weighted_bones_across_strips", str(total_bones))
	_check(total_verts >= 32 * 66, "enough_mesh_vertices", str(total_verts))
	_check(max_err < 0.03, "vertex_weights_normalized", "max_err=%.4f" % max_err)

	var weight_alias := {"torso": "torso_aim", "head": "head_aim"}
	for key in ["torso", "head", "hair_left", "hair_right", "wing_left", "wing_right", "skirt"]:
		var found: bool = false
		var wkey: String = str(weight_alias.get(key, key))
		for s in v0.strips:
			var poly: Polygon2D = s
			for bi in range(poly.get_bone_count()):
				var pth: String = String(poly.get_bone_path(bi))
				if pth.ends_with("/" + wkey) or pth == wkey:
					var w2: PackedFloat32Array = poly.get_bone_weights(bi)
					var mw2: float = 0.0
					for x in w2:
						mw2 = maxf(mw2, x)
					if mw2 > 0.08:
						found = true
						break
			if found:
				break
		_check(found, "body_mesh_has_weights_" + wkey)
	# Rigid cutout legs: Sprite2D layers parented to leg_left/leg_right bones (no leg mesh weights).
	_check(v0.leg_left_sprite != null and v0.leg_left_sprite.get_parent() == v0.bones["leg_left"], "leg_left_sprite_under_leg_left_bone")
	_check(v0.leg_right_sprite != null and v0.leg_right_sprite.get_parent() == v0.bones["leg_right"], "leg_right_sprite_under_leg_right_bone")
	_check(v0.leg_left_sprite.texture != null and v0.leg_right_sprite.texture != null, "leg_cutout_textures_loaded")
	_check(_near(v0.leg_left_sprite.z_index, 1.0) and _near(v0.mesh_root.z_index, 2.0), "legs_drawn_behind_body_mesh", "legs=%s body=%s" % [str(v0.leg_left_sprite.z_index), str(v0.mesh_root.z_index)])
	_check(v0.leg_left_sprite.texture.resource_path.contains("leg_left_texture.png") and v0.leg_right_sprite.texture.resource_path.contains("leg_right_texture.png"), "leg_texture_paths_v2")
	# Verify no vertex in the body mesh is weighted to legs or arm/staff (those parts stay rigid/separate).
	var leg_mesh_weight: float = 0.0
	for s in v0.strips:
		var poly2: Polygon2D = s
		for bi in range(poly2.get_bone_count()):
			var pth2: String = String(poly2.get_bone_path(bi))
			if pth2.get_file() in ["leg_left", "leg_right", "arm_left", "arm_right", "staff", "staff_aim"]:
				for x in poly2.get_bone_weights(bi):
					leg_mesh_weight = maxf(leg_mesh_weight, x)
	_check(leg_mesh_weight < 0.0005, "legs_are_not_mesh_skinned", str(leg_mesh_weight))

	_check(v0.orb_glow != null and v0.orb_glow.get_parent() == v0.bones["torso_aim"], "orb_glow_is_separate_pulsing_overlay")
	_check(v0.flash_overlay != null, "hit_flash_overlay_exists")
	var idle_anim: Animation = v0.anim_player.get_animation("idle")
	var cast_anim: Animation = v0.anim_player.get_animation("cast")
	var hit_anim: Animation = v0.anim_player.get_animation("hit")
	var run_anim: Animation = v0.anim_player.get_animation("run")
	var cast_paths: Array[String] = []
	for ti in range(cast_anim.get_track_count()):
		cast_paths.append(String(cast_anim.track_get_path(ti)))
	var hit_paths: Array[String] = []
	for ti in range(hit_anim.get_track_count()):
		hit_paths.append(String(hit_anim.track_get_path(ti)))
	var run_paths: Array[String] = []
	for ti in range(run_anim.get_track_count()):
		run_paths.append(String(run_anim.track_get_path(ti)))
	_check(cast_paths.any(func(p): return p.contains("OrbGlow:scale")), "cast_animates_orb_scale")
	_check(hit_paths.any(func(p): return p.contains("FlashOverlay:modulate")), "hit_animates_flash")
	_check(run_paths.any(func(p): return p.contains("leg_left:rotation")) and run_paths.any(func(p): return p.contains("leg_right:rotation")), "run_animates_leg_rotations")
	_check(run_paths.any(func(p): return p.contains("leg_left:position")) and run_paths.any(func(p): return p.contains("leg_right:position")), "run_animates_leg_lifts")
	_check(run_paths.any(func(p): return p.contains("hair_left:rotation")) and run_paths.any(func(p): return p.contains("skirt:rotation")), "run_animates_hair_and_skirt")
	_check(idle_anim.loop_mode == Animation.LOOP_LINEAR and run_anim.loop_mode == Animation.LOOP_LINEAR, "idle_run_loop")
	_check(cast_anim.loop_mode == Animation.LOOP_NONE and hit_anim.loop_mode == Animation.LOOP_NONE, "cast_hit_one_shot")

	var vp: SubViewport = _player.get_cutout_viewport()
	var sp: Sprite3D = _player.get_cutout_sprite()
	_check(vp != null and vp.size == Vector2i(512, 512) and vp.transparent_bg, "subviewport_512_transparent")
	_check(sp != null and sp.texture == vp.get_texture(), "sprite3d_uses_subviewport_texture")
	_check(sp.billboard == BaseMaterial3D.BILLBOARD_ENABLED, "sprite3d_billboard_enabled")
	_check(not sp.shaded and sp.double_sided, "sprite3d_unshaded_double_sided")
	_check(sp.get_parent() == _player, "cutout_sprite_on_player_root")
	_check(_player._cutout_shadow != null and _player._cutout_shadow.visible, "soft_cutout_shadow_visible")
	_check(_near(sp.offset.y, 236.0, 0.01), "sprite_texture_offset_feet_alignment", str(sp.offset))
	_check(_near(sp.pixel_size, float(_player.CUTOUT_WORLD_HEIGHT) / 448.0, 0.00001), "sprite_pixel_size_matches_height", str(sp.pixel_size))


# ===========================================================================
# 2. Default 2D mode + F6 wiring / toggle
# ===========================================================================
func _test_default_mode_and_f6() -> void:
	# New default: true-3D GLB model is visible; 2D v2 cutout is the F6 alternative; legacy 3D is fallback only.
	var v3d = _player.get_vesper3d_model()
	_check(v3d != null and bool(v3d.model_ready), "vesper3d_model_ready_by_default")
	_check(not _player.cutout_2d_enabled and not _player.is_cutout_mode_enabled(), "default_mode_is_true_3d_not_2d")
	_check(not _player.is_cutout_showing() and not _player.get_cutout_sprite().visible, "cutout_hidden_in_default_3d_mode")
	_check(_player.get_cutout_viewport().render_target_update_mode == SubViewport.UPDATE_DISABLED, "cutout_viewport_paused_in_default_3d_mode")
	_check(v3d.visible and v3d.is_active(), "vesper3d_visible_and_active_default")
	_check(_player.get_vesper3d_group() != null and _player.get_vesper3d_group().visible, "vesper3d_group_visible_default")
	_check(_player._vesper_group.position.y <= -900.0, "legacy_3d_parked_offscreen_in_default_3d_mode", str(_player._vesper_group.position.y))
	_check(not _player._legacy_group.visible, "legacy_orbwarden_hidden")
	_check(not _player._staff_light.visible and not _player._lantern_light.visible, "legacy_3d_lights_hidden_in_new_3d_mode")
	_check(v3d.get_orb_light() != null and v3d.get_orb_light().visible, "vesper3d_orb_light_visible_in_new_3d_mode")
	_check(_player.get_model_id() == "vesper" and _player.model_id == "vesper", "model_id_still_vesper")
	_check(_hud._debug_action_for_key(KEY_F1) == "debug_level_up" and _hud._debug_action_for_key(KEY_F5) == "debug_boss", "f1_f5_still_wired")
	_check(_hud._debug_action_for_key(KEY_F6) == "cutout_toggle", "f6_maps_to_cutout_toggle")
	_check(_hud._debug_action_for_key(KEY_F7) == "layout_toggle" and _hud._debug_action_for_key(KEY_F9) == "scroll_debug_overlay", "f7_f9_still_wired")
	_check(CombatInput.ACTIONS.has("debug_cutout_2d") and CombatInput.ACTIONS["debug_cutout_2d"].has(KEY_F6), "combat_input_f6_action")
	var ev := InputEventKey.new()
	ev.keycode = KEY_F6
	ev.physical_keycode = KEY_F6
	ev.pressed = true
	_hud._unhandled_input(ev)
	_check(_player.cutout_2d_enabled and _player.is_cutout_showing() and _player.get_cutout_sprite().visible, "hud_f6_event_switches_3d_to_2d")
	_check(not v3d.visible and not v3d.is_active(), "vesper3d_hidden_in_2d_mode")
	_check(_player.get_cutout_viewport().render_target_update_mode == SubViewport.UPDATE_ALWAYS, "cutout_viewport_updating_in_2d_mode")
	_check(_player._vesper_group.position.y <= -900.0, "legacy_3d_stays_parked_in_2d_mode")
	_hud._unhandled_input(ev)
	_check(not _player.cutout_2d_enabled and v3d.visible and v3d.is_active(), "hud_f6_event_switches_2d_back_to_new_3d")
	_check(not _player.get_cutout_sprite().visible and _player.get_cutout_viewport().render_target_update_mode == SubViewport.UPDATE_DISABLED, "cutout_hidden_after_f6_back_to_3d")
	var ok: bool = bool(_combat.handle_debug_action("cutout_toggle"))
	_check(ok and _player.cutout_2d_enabled and not v3d.visible, "handle_debug_action_cutout_toggle_to_2d")
	ok = bool(_combat.handle_debug_action("cutout_toggle"))
	_check(ok and not _player.cutout_2d_enabled and v3d.visible and v3d.is_active(), "handle_debug_action_cutout_toggle_to_new_3d")
	_check(_player.get_model_id() == "vesper", "f6_does_not_change_character_or_stats")
	_check(_near(_player.max_hp, 100.0, 0.01) and _near(_player.catch_radius, 1.32, 0.001), "player_stats_unchanged_after_f6")
	_rig.set_process(false)


# ===========================================================================
# 3. Direction switching: single visible view, no ghost, hysteresis, subtle residual
# ===========================================================================
func _visible_view_count() -> int:
	var c: int = 0
	for v in _rig.views:
		if v.visible and v.modulate.a > 0.01:
			c += 1
	return c


func _assert_single_view(index: int, label: String) -> void:
	var vis: Array[String] = _rig.get_visible_view_ids()
	_check(_rig.get_active_index() == index and vis.size() == 1 and vis[0] == _rig.VIEW_IDS[index], label, "active=%d visible=%s" % [_rig.get_active_index(), str(vis)])
	for i in range(_rig.views.size()):
		var v = _rig.views[i]
		if i == index:
			_check(v.visible and _near(v.modulate.a, 1.0, 0.001), label + "_active_opaque_%d" % i)
		else:
			_check(not v.visible and _near(v.modulate.a, 0.0, 0.001), label + "_hidden_%d" % i)


func _test_direction_switch_no_ghost_and_hysteresis() -> void:
	_rig.set_process(false)
	# Exact bins
	var keys := [-72.0, -40.0, 0.0, 40.0, 72.0]
	for i in keys.size():
		_rig.reset_state()
		_rig.set_aim_deg(keys[i])
		_assert_single_view(i, "bin_exact_%d_%s" % [i, _rig.VIEW_IDS[i]])
		_check(_visible_view_count() == 1, "no_ghost_exactly_one_visible_at_%d" % i, str(_visible_view_count()))
		var w: PackedFloat32Array = _rig.get_current_weights()
		_check(_near(w[i], 1.0, 0.001), "one_hot_weight_at_bin_%d" % i, str(w))
		var active = _rig.views[i]
		_check(_near(active.bones["torso_aim"].rotation, 0.0, 0.0001) and active.bones["torso_aim"].position.length() < 0.001, "zero_lean_residual_at_key_%d" % i)
	# Jump 0 -> -72 -> +72 directly: only one view visible at each state, no blend, no pivot tilt.
	_rig.reset_state()
	_rig.set_aim_deg(-72.0)
	_assert_single_view(0, "jump_to_left_extreme_single_view")
	_rig.set_aim_deg(72.0)
	_assert_single_view(4, "jump_to_right_extreme_single_view")
	_check(_visible_view_count() == 1, "no_ghost_after_jump_extremes", str(_visible_view_count()))
	# Hysteresis around left boundary -20 (between -40 and 0 bins): enter at <= -23, leave at >= -17.
	_rig.reset_state()
	_rig.set_aim_deg(-21.0)
	_assert_single_view(2, "hysteresis_left_hold_center_at_-21")
	_rig.set_aim_deg(-24.0)
	_assert_single_view(1, "hysteresis_left_enter_bin_-40_at_-24")
	_rig.set_aim_deg(-18.0)
	_assert_single_view(1, "hysteresis_left_still_bin_-40_at_-18")
	_rig.set_aim_deg(-16.0)
	_assert_single_view(2, "hysteresis_left_return_center_at_-16")
	# Symmetric right boundary +20.
	_rig.reset_state()
	_rig.set_aim_deg(21.0)
	_assert_single_view(2, "hysteresis_right_hold_center_at_+21")
	_rig.set_aim_deg(24.0)
	_assert_single_view(3, "hysteresis_right_enter_bin_+40_at_+24")
	_rig.set_aim_deg(18.0)
	_assert_single_view(3, "hysteresis_right_still_bin_+40_at_+18")
	_rig.set_aim_deg(16.0)
	_assert_single_view(2, "hysteresis_right_return_center_at_+16")
	# Boundary -56 / +56: crossing into the extreme bin from centre needs |angle| >= 59.
	_rig.reset_state()
	_rig.set_aim_deg(-58.0)
	_assert_single_view(1, "extreme_left_center_to_-58_holds_aim_-40")
	_rig.set_aim_deg(-59.0)
	_assert_single_view(0, "extreme_left_enter_at_-59")
	_rig.set_aim_deg(-58.0)
	_assert_single_view(0, "extreme_left_hold_at_-58")
	_rig.reset_state()
	_rig.set_aim_deg(58.0)
	_assert_single_view(3, "extreme_right_center_to_+58_holds_aim_+40")
	_rig.set_aim_deg(59.0)
	_assert_single_view(4, "extreme_right_enter_at_+59")
	_rig.set_aim_deg(58.0)
	_assert_single_view(4, "extreme_right_hold_at_+58")
	# Continuous intra-bin residual only on active view; hidden views stay zero.
	_rig.reset_state()
	_rig.set_aim_deg(-50.0)
	_assert_single_view(1, "mid_bin_-50_uses_aim_-40")
	var act = _rig.views[1]
	_check(absf(act.bones["torso_aim"].rotation) > 0.002 and absf(act.bones["torso_aim"].rotation) < deg_to_rad(3.0), "subtle_torso_aim_lean_inside_bin", str(rad_to_deg(act.bones["torso_aim"].rotation)))
	_check(absf(_rig.views[2].bones["torso_aim"].rotation) < 0.0001, "hidden_view_residual_reset")
	# No full-rig pivot rotation wrapper nodes anymore.
	_check(_rig.views[0].get_parent() == _rig, "views_are_direct_children_no_pivot_wrapper")
	_rig.reset_state()


# ===========================================================================
# 4. Animation tracks, orb pulse, white hit flash, leg walking, override state
# ===========================================================================
func _test_animation_tracks_and_overrides() -> void:
	_rig.reset_state()
	_rig.set_process(false)
	var v = _rig.views[2]
	var ap: AnimationPlayer = v.anim_player
	# Orb pulse: idle peak, cast peak
	ap.play("idle"); ap.seek(0.65, true); ap.pause()
	_check(v.orb_glow.scale.x > 1.05, "idle_orb_pulses_up", str(v.orb_glow.scale))
	ap.play("cast"); ap.seek(0.45, true); ap.pause()
	_check(v.orb_glow.scale.x > 1.25 and v.orb_glow.scale.x < 1.5, "cast_orb_bright_scale_pulse", str(v.orb_glow.scale))
	# Hit white flash + recoil
	ap.play("hit"); ap.seek(0.06, true); ap.pause()
	_check(v.flash_overlay.modulate.a > 0.6, "hit_flash_white_peak", str(v.flash_overlay.modulate.a))
	_check(v.bones["torso"].rotation < -0.003, "hit_torso_recoils_subtle", str(v.bones["torso"].rotation))
	_check(v.bones["hair_left"].rotation > 0.006 or v.bones["hair_right"].rotation < -0.006, "hit_hair_swings_subtle")
	ap.seek(0.42, true); ap.pause()
	_check(v.flash_overlay.modulate.a < 0.1, "hit_flash_fades_out", str(v.flash_overlay.modulate.a))
	# Run: rigid cutout legs alternate swing + lift under leg bones
	var ll_rest: Vector2 = v.bones["leg_left"].rest.origin
	var lr_rest: Vector2 = v.bones["leg_right"].rest.origin
	ap.play("run"); ap.seek(0.155, true); ap.pause()
	var p1: Dictionary = v.get_leg_motion_probe()
	_check(float(p1.leg_left_rot) > 0.12 and float(p1.leg_right_rot) < -0.12, "run_legs_alternate_swing_A", "L=%.3f R=%.3f" % [p1.leg_left_rot, p1.leg_right_rot])
	_check((p1.leg_left_pos as Vector2).y < ll_rest.y - 3.0 and _near((p1.leg_right_pos as Vector2).y, lr_rest.y, 0.1), "run_left_leg_lifts_A", "L=%s R=%s" % [str(p1.leg_left_pos), str(p1.leg_right_pos)])
	ap.seek(0.465, true); ap.pause()
	var p2: Dictionary = v.get_leg_motion_probe()
	_check(float(p2.leg_left_rot) < -0.12 and float(p2.leg_right_rot) > 0.12, "run_legs_alternate_swing_B", "L=%.3f R=%.3f" % [p2.leg_left_rot, p2.leg_right_rot])
	_check((p2.leg_right_pos as Vector2).y < lr_rest.y - 3.0 and _near((p2.leg_left_pos as Vector2).y, ll_rest.y, 0.1), "run_right_leg_lifts_B", "L=%s R=%s" % [str(p2.leg_left_pos), str(p2.leg_right_pos)])
	_check((v.leg_left_sprite.get_parent() == v.bones["leg_left"]) and (v.leg_right_sprite.get_parent() == v.bones["leg_right"]), "leg_sprites_follow_leg_bones")
	ap.seek(0.31, true); ap.pause()
	var p3: Dictionary = v.get_leg_motion_probe()
	_check(absf(float(p3.leg_left_rot)) < 0.02 and absf(float(p3.leg_right_rot)) < 0.02, "run_legs_pass_center_at_mid_cycle")
	# Leg animation exists in all five views
	for i in 5:
		var vv = _rig.views[i]
		_check(vv.leg_left_sprite != null and vv.leg_right_sprite != null, "view_%d_has_cutout_legs" % i)
	# Controller override state machine
	_rig.reset_state()
	_rig.force_animation("idle")
	_rig.set_motion(true, 0.4)
	_check(_rig.get_active_anim() == "run", "motion_run_switches_animation", _rig.get_active_anim())
	_rig.play_cast()
	_check(_rig.override_anim == "cast" and _rig.get_active_anim() == "cast", "play_cast_override", _rig.get_active_anim())
	_rig._process(0.5)
	_check(_rig.override_anim == "cast", "cast_override_still_playing_halfway")
	_rig._process(0.5)
	_check(_rig.override_anim == "" and _rig.get_active_anim() == "run", "cast_override_returns_to_base_run", _rig.get_active_anim())
	_rig.set_motion(false)
	_check(_rig.get_active_anim() == "idle", "motion_idle_switches_back", _rig.get_active_anim())
	_rig.play_hit()
	_check(_rig.override_anim == "hit", "play_hit_override")
	_rig._process(0.6)
	_check(_rig.override_anim == "" and _rig.get_active_anim() == "idle", "hit_override_returns_to_idle")
	_rig.reset_state()


# ===========================================================================
# 5. Player hooks: aim mapping, cast/hit hooks, reset & death
# ===========================================================================
func _test_player_hooks_reset_and_death() -> void:
	var degs := [-72.0, -40.0, 0.0, 40.0, 72.0]
	var expected_idx := [0, 1, 2, 3, 4]
	_rig.set_process(false)
	for i in degs.size():
		var rad: float = deg_to_rad(degs[i])
		var dir := Vector2(sin(rad), -cos(rad))
		_rig.reset_state()
		_player.aim_dir = _player.clamp_aim_direction(dir)
		_player._update_facing(0.2)
		_player._update_cutout_visual()
		var ang: float = _rig.get_aim_deg()
		var expected_ang: float = rad_to_deg(atan2(_player.aim_dir.x, -_player.aim_dir.y))
		_check(_near(ang, expected_ang, 0.15), "player_aim_maps_to_rig_angle_%d" % int(degs[i]), "rig=%.2f aim=%.2f" % [ang, expected_ang])
		_assert_single_view(expected_idx[i], "player_aim_selects_bin_%d" % int(degs[i]))
		_check(_visible_view_count() == 1, "player_aim_single_visible_%d" % int(degs[i]))
	_check(absf(rad_to_deg(atan2(_player.clamp_aim_direction(Vector2(-1.0, 0.0)).x, -_player.clamp_aim_direction(Vector2(-1.0, 0.0)).y))) <= float(Data.AIM_MAX_ANGLE_DEG) + 0.01, "gameplay_aim_clamp_preserved")
	# Movement state drives run/idle (legs move when the player moves; aim does not trigger run).
	_rig.reset_state()
	_player.aim_dir = Vector2(0.0, -1.0)
	_player.moving_amount = 1.0
	_player.auto_run_ratio = 0.0
	_player._update_cutout_visual()
	_check(_rig.get_active_anim() == "run" and _rig.base_anim == "run", "player_moving_triggers_run_and_legs", _rig.get_active_anim())
	_player.moving_amount = 0.0
	_player._update_cutout_visual()
	_check(_rig.get_active_anim() == "idle" and _rig.base_anim == "idle", "player_stopped_returns_idle_legs", _rig.get_active_anim())
	# cast_nova hook
	_rig.reset_state()
	_player.aim_dir = Vector2(0.0, -1.0)
	_player._update_cutout_visual()
	_player.nova_cd = 0.0
	var cast_ok: bool = _player.cast_nova()
	_check(cast_ok and _rig.override_anim == "cast", "cast_nova_triggers_cast_animation", _rig.override_anim)
	# damage hook
	_player.invuln = 0.0
	_rig.override_anim = ""
	_player.hp = _player.max_hp
	var applied: float = _player.apply_damage(1.0)
	_check(applied > 0.0 and _rig.override_anim == "hit", "damage_triggers_hit_animation", _rig.override_anim)
	# fresh run reset (F6 choice persists -> 2D stays active and resets to idle; new 3D hidden + reset)
	_fresh("wanderer")
	var v3d = _player.get_vesper3d_model()
	_check(_rig != null and _rig.override_anim == "" and _rig.get_active_anim() == "idle", "new_run_resets_rig_to_idle")
	_check(_player.is_cutout_showing() and _player.get_cutout_sprite().visible, "new_run_shows_cutout")
	_check(v3d != null and not v3d.visible and v3d.get_active_anim() == "idle" and v3d.get_override_anim() == "", "new_run_resets_and_hides_new_3d_in_2d_mode")
	# death hides cutout + shadow; restart restores
	_player.play_death()
	_check(not _player.alive and not _player.get_cutout_sprite().visible and not _player._cutout_shadow.visible, "death_hides_cutout_and_shadow")
	_check(v3d != null and not v3d.visible and not v3d.is_active(), "death_keeps_new_3d_hidden")
	_fresh("wanderer")
	_check(_player.alive and _player.get_cutout_sprite().visible and _player._cutout_shadow.visible, "restart_restores_cutout")


# ===========================================================================
# 6. Other characters keep legacy model; F6 choice persists to 3D backup
# ===========================================================================
func _test_other_characters_and_backup_restore() -> void:
	var v3d = _player.get_vesper3d_model()
	_fresh("rapidist")
	_check(_player.get_model_id() == "orbwarden" and _player._legacy_group.visible, "rapidist_keeps_legacy_model")
	_check(not _player.get_cutout_sprite().visible and not _player._cutout_shadow.visible, "cutout_hidden_for_rapidist")
	_check(not _player._vesper_group.visible, "vesper_group_hidden_for_rapidist")
	_check(not _player.get_vesper3d_group().visible and not v3d.visible and not v3d.is_active(), "vesper3d_hidden_for_rapidist")
	_check(_player._legacy_group.visible and _player._staff_light.visible, "legacy_orbwarden_lights_on_for_rapidist")
	_fresh("piercer")
	_check(_player.get_model_id() == "orbwarden" and _player._legacy_group.visible and not _player.get_cutout_sprite().visible, "piercer_keeps_legacy_model_no_cutout")
	_check(not v3d.visible and not v3d.is_active(), "vesper3d_hidden_for_piercer")
	_fresh("wanderer")
	_check(_player.get_cutout_sprite().visible and _player.is_cutout_showing(), "wanderer_restores_cutout_while_in_2d_mode")
	_check(not v3d.visible and not v3d.is_active(), "vesper3d_still_hidden_while_in_2d_mode")
	# F6 to new 3D, then start a fresh run: the F6 choice persists
	_player.toggle_cutout_mode()
	_check(not _player.cutout_2d_enabled and v3d.visible and v3d.is_active(), "f6_on_switches_to_new_3d")
	_check(_player._vesper_group.position.y <= -900.0, "legacy_3d_remains_parked_in_new_3d_mode")
	_fresh("wanderer")
	_check(not _player.cutout_2d_enabled and not _player.get_cutout_sprite().visible, "f6_3d_choice_persists_across_run_start")
	_check(v3d.visible and v3d.is_active() and _near(_player._vesper_group.position.y, -1000.0, 0.001), "new_3d_visible_after_run_start")
	_check(v3d.get_orb_light() != null and v3d.get_orb_light().visible, "new_3d_orb_light_visible_after_run_start")
	_check(not _player._staff_light.visible and not _player._lantern_light.visible, "legacy_3d_lights_off_in_new_3d_after_run_start")
	_player.toggle_cutout_mode()
	_check(_player.cutout_2d_enabled and _player.get_cutout_sprite().visible and not v3d.visible, "f6_returns_to_2d_again")
	_combat.get_tree().paused = false
