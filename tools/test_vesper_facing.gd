extends SceneTree
## Gate test: VESPER (first character, internal id "wanderer") procedural 3D model,
## character/model selection, aim-direction facing, reset/death behavior and
## legacy Rapidist/Piercer compatibility. No external assets are loaded.

const Data = preload("res://scripts/combat/combat_data.gd")
const Hud = preload("res://scripts/combat/hud.gd")

var _scene
var _combat
var _hud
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


func _silence_waves() -> void:
	_combat.wave_active = false
	_combat.spawn_queue.clear()
	_combat.spawn_cursor = 0
	_combat.intermission = 0.0
	_combat.pending_next = -1
	_clear_enemies()


func _fresh(id: String) -> void:
	_release_actions()
	_hud._joystick_enabled = false
	_hud._release_all_joysticks()
	_hud._aim_touch_mode = false
	_hud._aim_last_dir = Vector2.ZERO
	_combat.start_run(id)
	_combat.events.allow_random_crits = false
	_silence_waves()
	_combat.projectiles.clear()
	_combat.drop_manager.clear()
	_combat.ball_pool.enabled = false
	_player.set_process(false)


func _step_facing(dt: float, n: int) -> void:
	for i in n:
		_player._update_facing(dt)


func _aim_forward() -> Vector3:
	var a: Vector2 = _player.aim_dir
	return Vector3(a.x, 0.0, a.y).normalized()


func _aim_angle_err(dir: Vector2) -> float:
	var f: Vector3 = _player.get_facing_forward()
	var t: Vector3 = Vector3(dir.x, 0.0, dir.y).normalized()
	return f.distance_to(t)


func _node(path: String) -> Node:
	return _player._vesper_group.get_node_or_null(path)


func _count_meshes(n: Node) -> int:
	var c: int = 1 if n is MeshInstance3D else 0
	for ch in n.get_children():
		c += _count_meshes(ch)
	return c


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_hud = _combat.hud
	_player = _combat.player

	_test_character_data()
	_test_model_selection_and_structure()
	_test_facing_yaw_and_cone()
	await _test_web_aim_facing_integration()
	await _test_strafe_lean_local_frame()
	await _test_reset_death_and_legacy_facing()
	_test_damage_flash_on_vesper()

	_combat.get_tree().paused = false
	_hud._release_all_joysticks()
	_combat.queue_free()
	await _frames(2)
	print("VESPER_FACING_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ===========================================================================
# 1. Character data: VESPER replaces the first warden's look, id/stats intact
# ===========================================================================
func _test_character_data() -> void:
	_check(Data.character_ids() == ["wanderer", "rapidist", "piercer"], "character_ids_unchanged", str(Data.character_ids()))
	_check(Data.DEFAULT_CHARACTER_ID == "wanderer", "default_character_id_still_wanderer")
	var ch: CharacterDefinition = Data.character("wanderer")
	_check(ch.id == "wanderer", "vesper_keeps_internal_id_wanderer")
	_check(ch.display_name == "VESPER", "first_character_display_name_vesper", ch.display_name)
	_check(ch.tagline == "TWILIGHT HEXER" and ch.rules_text.contains("No special rules"), "vesper_tagline_and_rules", ch.tagline)
	_check(ch.model_id == "vesper", "vesper_model_id_data_driven", ch.model_id)
	_check(ch.color.b > ch.color.r and ch.color.r > ch.color.g and ch.color.b > 0.9, "vesper_card_color_is_violet", str(ch.color))
	_check(ch.starting_ball_id == "serrated", "vesper_starter_still_serrated", ch.starting_ball_id)
	_check(ch.endurance == 5 and ch.strength == 5 and ch.leadership == 5 and ch.speed == 5 and ch.dexterity == 5 and ch.intelligence == 5, "vesper_even_attributes_preserved")
	_check(_near(ch.fire_interval_mult, 1.0) and _near(ch.damage_mult, 1.0) and not ch.autofire_only and not ch.ignore_fire_penalty and not ch.pierce_enemies and _near(ch.aim_spread_deg, 0.0), "vesper_neutral_traits_preserved")
	var r: CharacterDefinition = Data.character("rapidist")
	var p: CharacterDefinition = Data.character("piercer")
	_check(r.display_name == "RAPIDIST" and r.starting_ball_id == "ember" and r.autofire_only and r.model_id == "orbwarden", "rapidist_data_and_model_unchanged", r.model_id)
	_check(p.display_name == "PIERCER" and p.starting_ball_id == "venom" and p.pierce_enemies and p.model_id == "orbwarden", "piercer_data_and_model_unchanged", p.model_id)
	# Character stats derived from the preserved attributes stay identical.
	var st: PlayerStats = PlayerStats.new()
	st.recalculate(ch, [], {})
	_check(_near(st.max_hp, 100.0) and _near(st.base_damage, 18.0) and _near(st.move_speed, 7.2) and _near(st.fire_interval, 0.58), "vesper_derived_stats_unchanged", "hp=%.0f dmg=%.1f spd=%.1f" % [st.max_hp, st.base_damage, st.move_speed])


# ===========================================================================
# 2. Model selection + Vesper rig structure / palette
# ===========================================================================
func _test_model_selection_and_structure() -> void:
	_fresh("wanderer")
	_check(_player.get_model_id() == "vesper" and _player.model_id == "vesper", "wanderer_run_selects_vesper_model", _player.model_id)
	_check(_player._vesper_group.visible and not _player._legacy_group.visible, "only_vesper_group_visible_for_wanderer")
	_check(_player.get_node_or_null("FacingRoot") == _player._facing_root and _player._facing_root.get_parent() == _player, "facing_root_under_player")
	_check(_player._pivot.name == "ModelPivot" and _player._pivot.get_parent() == _player._facing_root, "model_pivot_under_facing_root")
	_check(_player._catch_ring.get_parent() == _player and not _player._facing_root.is_ancestor_of(_player._catch_ring), "catch_ring_stays_on_ground_root")
	_check(_player._staff_light.get_parent() == _player._facing_root and _player._lantern_light.get_parent() == _player._facing_root, "staff_and_aura_lights_ride_facing_root")
	_check(_player._staff_orb == _player._vesper_orb and _player._vesper_group.is_ancestor_of(_player._staff_orb), "active_staff_orb_is_vesper_orb")
	_check(_player._vesper_group.get_parent() == _player._pivot and _player._legacy_group.get_parent() == _player._pivot, "both_model_groups_under_pivot")

	# Required silhouette parts (hair, horns, wings, bow, dress, stockings/boots, staff)
	var paths: Array = [
		"HairPivot", "HairPivot/HairCap", "HairPivot/HairCape", "HairPivot/HairLockA", "HairPivot/HairLockB",
		"HairPivot/HairLockC", "HairPivot/HairLockD", "HairPivot/HairHighlightA", "HairPivot/HairHighlightB",
		"HairPivot/HairSheenR", "HairPivot/SideLockL", "HairPivot/SideLockR",
		"HornR", "HornR/Base", "HornR/Mid", "HornR/Tip", "HornL", "HornL/Tip",
		"WingR", "WingR/Membrane", "WingR/Inner", "WingR/Wrist", "WingR/Claw",
		"WingL", "WingL/Membrane", "WingL/Inner", "WingL/Wrist",
		"RibbonBow", "RibbonBow/BowLoopL", "RibbonBow/BowLoopR", "RibbonBow/BowKnot", "RibbonBow/BowGem",
		"RibbonBow/BowTailL", "RibbonBow/BowTailR",
		"Skirt", "Underskirt", "HemFrill", "SkirtPanel", "Corset", "Bodice", "Head",
		"BootL", "BootR", "StockingL", "StockingR", "GloveL", "GloveR",
		"StaffShaft", "StaffRing", "StaffOrb", "StaffGlow", "LanternGlow", "OrbCrown", "OrbDrop",
		"StaffCrescentL", "StaffCrescentR", "StaffFinial",
	]
	var missing: Array = []
	for path in paths:
		if _node(str(path)) == null:
			missing.append(str(path))
	_check(missing.is_empty(), "vesper_required_parts_present", "count=%d missing=%s" % [paths.size(), str(missing)])
	var mesh_count: int = _count_meshes(_player._vesper_group)
	_check(mesh_count >= 110, "vesper_rich_procedural_mesh_count", "meshes=%d" % mesh_count)

	# Palette / material checks
	var hair_cap: MeshInstance3D = _node("HairPivot/HairCap")
	var hm: StandardMaterial3D = hair_cap.material_override if hair_cap != null else null
	_check(hm != null and maxf(hm.albedo_color.r, maxf(hm.albedo_color.g, hm.albedo_color.b)) < 0.25, "vesper_hair_base_is_near_black", str(hm.albedo_color) if hm != null else "null")
	var lock_b: MeshInstance3D = _node("HairPivot/HairLockB")
	var lbm: StandardMaterial3D = lock_b.material_override if lock_b != null else null
	_check(lbm != null and lbm.albedo_color.b > lbm.albedo_color.r and lbm.albedo_color.b < 0.45, "vesper_hair_secondary_lock_violet_tinted", str(lbm.albedo_color) if lbm != null else "null")
	var hl: MeshInstance3D = _node("HairPivot/HairHighlightA")
	var hlm: StandardMaterial3D = hl.material_override if hl != null else null
	_check(hlm != null and hlm.emission_enabled and hlm.emission.b > hlm.emission.r and hlm.emission.r > hlm.emission.g and hlm.emission.b > 0.7, "vesper_hair_has_purple_highlight", str(hlm.emission) if hlm != null else "null")
	var head: MeshInstance3D = _node("Head")
	var skin_m: StandardMaterial3D = head.material_override if head != null else null
	_check(skin_m != null and skin_m.albedo_color.r > 0.9 and skin_m.albedo_color.g > 0.8 and skin_m.albedo_color.b > 0.75 and skin_m.emission_enabled, "vesper_skin_pale_self_lit", str(skin_m.albedo_color) if skin_m != null else "null")
	var skirt: MeshInstance3D = _node("Skirt")
	var dsm: StandardMaterial3D = skirt.material_override if skirt != null else null
	_check(dsm != null and dsm.albedo_color.b > dsm.albedo_color.r and dsm.albedo_color.r > dsm.albedo_color.g, "vesper_dress_is_purple", str(dsm.albedo_color) if dsm != null else "null")
	var frill: MeshInstance3D = _node("HemFrill")
	var ftm: StandardMaterial3D = frill.material_override if frill != null else null
	_check(ftm != null and ftm.albedo_color.b > 0.55 and ftm.albedo_color.r > 0.55 and ftm.emission_enabled, "vesper_skirt_has_violet_trim", str(ftm.albedo_color) if ftm != null else "null")
	var horn_tip: MeshInstance3D = _node("HornR/Tip")
	var htm: StandardMaterial3D = horn_tip.material_override if horn_tip != null else null
	_check(htm != null and htm.emission_enabled and htm.emission.b > htm.emission.r and htm.emission.r > htm.emission.g and htm.emission_energy_multiplier >= 1.0, "vesper_horns_glow_violet", str(htm.emission) if htm != null else "null")
	var membrane: MeshInstance3D = _node("WingR/Membrane")
	var wmm: StandardMaterial3D = membrane.material_override if membrane != null else null
	_check(membrane != null and membrane.mesh is ArrayMesh and membrane.mesh.get_surface_count() >= 1, "vesper_wing_is_extruded_mesh")
	_check(wmm != null and wmm.cull_mode == BaseMaterial3D.CULL_DISABLED and wmm.emission_enabled and wmm.albedo_color.b > wmm.albedo_color.g, "vesper_wing_double_sided_purple_membrane", str(wmm.albedo_color) if wmm != null else "null")
	var orb: MeshInstance3D = _node("StaffOrb")
	var om: StandardMaterial3D = orb.material_override if orb != null else null
	_check(om != null and om.emission_enabled and om.emission.r > 0.85 and om.emission.b > 0.9 and om.emission_energy_multiplier >= 1.5, "vesper_staff_orb_glows_pink_violet", str(om.emission) if om != null else "null")
	var staff_glow: MeshInstance3D = _node("StaffGlow")
	var sgm: StandardMaterial3D = staff_glow.mesh.material if staff_glow != null and staff_glow.mesh is QuadMesh else null
	_check(sgm == _player._staff_glow_mat and _player._staff_glow_mat.albedo_color.b > _player._staff_glow_mat.albedo_color.g, "vesper_staff_glow_material_is_violet")
	_check(_player._staff_light.light_color.b > _player._staff_light.light_color.g and _player._lantern_light.light_color.b > _player._lantern_light.light_color.g, "vesper_lights_are_violet", str(_player._staff_light.light_color))
	_check(_player._staff_orb_home.is_equal_approx(Vector3(0.76, 2.86, -0.10)), "vesper_staff_orb_home_right_hand", str(_player._staff_orb_home))
	_check(_player._staff_orb.position.is_equal_approx(_player._staff_orb_home), "vesper_staff_orb_rest_position")
	# No legacy teal lantern / hood pieces in the Vesper group: every mesh uses a material.
	var no_null_mats: bool = true
	var stack: Array[Node] = [_player._vesper_group]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for chn in n.get_children():
			stack.append(chn)
		if n is MeshInstance3D and n.material_override == null and not (n.mesh is QuadMesh):
			no_null_mats = false
	_check(no_null_mats, "vesper_every_solid_mesh_has_material")

	# Switching characters swaps the visible model only
	_fresh("rapidist")
	_check(_player.get_model_id() == "orbwarden" and _player._legacy_group.visible and not _player._vesper_group.visible, "rapidist_uses_legacy_model_group")
	_check(_player._staff_orb == _player._legacy_orb and _player._legacy_group.is_ancestor_of(_player._staff_orb), "rapidist_staff_orb_is_legacy_orb")
	_check(_near(_player._staff_light.light_color.r, 0.36, 0.02) and _near(_player._staff_light.light_color.g, 0.96, 0.02) and _near(_player._staff_light.light_color.b, 0.90, 0.02), "rapidist_lights_restore_teal", str(_player._staff_light.light_color))
	_check(_player._accent.is_equal_approx(_player.TEAL), "rapidist_accent_restores_teal", str(_player._accent))
	_fresh("piercer")
	_check(_player.get_model_id() == "orbwarden" and _player._legacy_group.visible and not _player._vesper_group.visible, "piercer_uses_legacy_model_group")
	_fresh("wanderer")
	_check(_player.get_model_id() == "vesper" and _player._vesper_group.visible and not _player._legacy_group.visible, "wanderer_restores_vesper_group")
	_check(_player._staff_orb == _player._vesper_orb and _player._accent.b > _player._accent.g, "wanderer_restores_vesper_orb_and_accent")


# ===========================================================================
# 3. Facing math: smooth yaw, shortest arc, forward cone clamp untouched
# ===========================================================================
func _test_facing_yaw_and_cone() -> void:
	_fresh("wanderer")
	_check(_near(_player.get_facing_yaw(), 0.0, 0.0001) and _player.get_facing_forward().distance_to(Vector3(0, 0, -1)) < 0.0001, "facing_starts_forward")
	_check(_near(float(Data.AIM_MAX_ANGLE_DEG), 72.0, 0.001), "aim_cone_constant_still_72")
	# Right aim is clamped to +72 deg off forward and the model turns smoothly toward it.
	_player.aim_dir = _player.clamp_aim_direction(Vector2(10.0, 0.0))
	var right_dir: Vector2 = _player.aim_dir
	var right_target: float = atan2(-right_dir.x, -right_dir.y)
	_check(_near(rad_to_deg(right_target), -72.0, 0.05), "right_drag_clamps_to_minus72_yaw", "target=%.2f" % rad_to_deg(right_target))
	_player._update_facing(0.0)
	_check(_near(_player.get_facing_yaw(), 0.0, 0.0001), "zero_delta_does_not_turn")
	_player._update_facing(0.016)
	var yaw_one: float = _player.get_facing_yaw()
	_check(yaw_one < -0.05 and yaw_one > right_target + 0.05, "facing_turn_is_smooth_not_instant", "yaw=%.2f deg" % rad_to_deg(yaw_one))
	_step_facing(0.016, 60)
	_check(_near(_player.get_facing_yaw(), right_target, 0.001), "facing_reaches_right_target", "yaw=%.2f" % rad_to_deg(_player.get_facing_yaw()))
	_check(_aim_angle_err(right_dir) < 0.002, "facing_forward_aligns_with_right_aim", "err=%.4f" % _aim_angle_err(right_dir))
	_check(_near(_player._facing_root.rotation.y, _player.get_facing_yaw(), 0.0001) and _near(_player._facing_root.rotation.x, 0.0, 0.0001) and _near(_player._facing_root.rotation.z, 0.0, 0.0001), "facing_root_yaw_only")
	_check(_player.rotation.is_equal_approx(Vector3.ZERO) and _near(_player._pivot.rotation_degrees.y, 0.0, 0.0001), "player_root_and_pivot_yaw_untouched")

	# Swing across to the left: must cross through forward (shortest arc), not wrap around behind.
	_player.aim_dir = _player.clamp_aim_direction(Vector2(-10.0, 0.0))
	var left_dir: Vector2 = _player.aim_dir
	var left_target: float = atan2(-left_dir.x, -left_dir.y)
	_check(_near(rad_to_deg(left_target), 72.0, 0.05), "left_aim_clamps_to_plus72_yaw", "target=%.2f" % rad_to_deg(left_target))
	var prev: float = _player.get_facing_yaw()
	var max_step: float = 0.0
	var crossed_forward: bool = false
	for i in 40:
		_player._update_facing(0.016)
		var cur: float = _player.get_facing_yaw()
		max_step = maxf(max_step, absf(angle_difference(prev, cur)))
		if absf(cur) < 0.35:
			crossed_forward = true
		prev = cur
	_check(crossed_forward, "left_swing_uses_shortest_arc_via_forward")
	# 144 deg swing; exponential ease must still take multiple frames (an instant snap would be 144 deg).
	_check(max_step < deg_to_rad(40.0), "per_frame_turn_step_bounded", "max_step=%.2f deg" % rad_to_deg(max_step))
	_step_facing(0.016, 40)
	_check(_near(_player.get_facing_yaw(), left_target, 0.001) and _aim_angle_err(left_dir) < 0.002, "facing_reaches_left_target", "yaw=%.2f err=%.4f" % [rad_to_deg(_player.get_facing_yaw()), _aim_angle_err(left_dir)])
	_check(absf(angle_difference(_player.get_facing_yaw(), 0.0)) > 1.0, "left_facing_is_positive_yaw_side", "yaw=%.2f" % _player.get_facing_yaw())

	# Return to forward and check diagonals + behind-aim clamp.
	_player.aim_dir = Vector2(0.0, -1.0)
	_step_facing(0.016, 60)
	_check(_near(_player.get_facing_yaw(), 0.0, 0.001) and _player.get_facing_forward().distance_to(Vector3(0, 0, -1)) < 0.002, "facing_returns_to_forward")
	for case in [[Vector2(0.5, -0.866), 30.0], [Vector2(-0.5, -0.866), 30.0], [Vector2(0.0, 1.0), 72.0], [Vector2(-4.0, 3.0), 72.0], [Vector2(0.3, -5.0), 72.0]]:
		var raw: Vector2 = case[0]
		var want_mag: float = float(case[1])
		var cl: Vector2 = _player.clamp_aim_direction(raw)
		var clamped_angle: float = rad_to_deg(atan2(cl.x, -cl.y))
		_check(absf(clamped_angle) <= want_mag + 0.05 and cl.length() > 0.99, "clamp_keeps_forward_cone_%s" % str(raw), "angle=%.2f" % clamped_angle)
		_player.aim_dir = cl
		_step_facing(0.016, 80)
		_check(_aim_angle_err(cl) < 0.002, "facing_aligns_with_clamped_%s" % str(raw), "yaw=%.2f aim_angle=%.2f err=%.4f" % [rad_to_deg(_player.get_facing_yaw()), clamped_angle, _aim_angle_err(cl)])
		_check(absf(rad_to_deg(_player.get_facing_yaw())) <= 72.05, "facing_never_turns_past_cone_%s" % str(raw))
	_check(_player._facing_root.get_child_count() >= 3 and _player.rotation.is_equal_approx(Vector3.ZERO), "facing_rig_root_rotation_still_zero")


# ===========================================================================
# 4. Real-frame web aim stick -> aim_dir -> facing (idle + locked + moving)
# ===========================================================================
func _test_web_aim_facing_integration() -> void:
	_fresh("wanderer")
	# The web stick is the highest-priority aim source before the mouse cursor.
	_hud._joystick_enabled = true
	_hud._begin_aim_joystick(1, Hud.AIM_JOY_CENTER + Vector2(38.0, -10.0))
	_player.position = Vector3(-1.0, 0.0, 2.5)
	_player.set_process(true)
	await create_timer(0.45).timeout
	_check(_player.aim_dir.x > 0.85 and _player.aim_dir.y < -0.2, "web_stick_right_sets_clamped_aim", str(_player.aim_dir))
	_check(_aim_angle_err(_player.aim_dir) < 0.03, "web_stick_right_character_faces_right", "yaw=%.2f deg err=%.3f" % [rad_to_deg(_player.get_facing_yaw()), _aim_angle_err(_player.aim_dir)])
	_check(_near(_player._facing_root.rotation.y, _player.get_facing_yaw(), 0.0001) and _player.rotation.is_equal_approx(Vector3.ZERO), "web_stick_rotates_facing_root_only")
	# Drag across to the left while holding: model turns the other way.
	_hud._drag_aim_joystick(Hud.AIM_JOY_CENTER + Vector2(-38.0, -10.0))
	await create_timer(0.45).timeout
	_check(_player.aim_dir.x < -0.85 and _player.aim_dir.y < -0.2, "web_stick_left_sets_clamped_aim", str(_player.aim_dir))
	_check(_aim_angle_err(_player.aim_dir) < 0.03, "web_stick_left_character_faces_left", "yaw=%.2f deg err=%.3f" % [rad_to_deg(_player.get_facing_yaw()), _aim_angle_err(_player.aim_dir)])
	# Release: touch lock holds the last aim, autofire off means idle, yet facing still holds left.
	_hud._release_aim_joystick()
	# While the aim stick is active the player fires; switch autofire off after release.
	var held_dir: Vector2 = _player.aim_dir
	_player.autofire_enabled = false
	_combat.stats.autofire_only = false
	await create_timer(0.3).timeout
	_check(not _player.wants_to_fire(), "idle_without_autofire_or_stick_does_not_fire")
	_check(_player.aim_dir.distance_to(held_dir) < 0.02 and _aim_angle_err(_player.aim_dir) < 0.03, "facing_holds_lock_while_idle", "aim=%s yaw=%.2f" % [str(_player.aim_dir), rad_to_deg(_player.get_facing_yaw())])
	# Move with the left stick while the aim stays locked left: facing stays on aim.
	_hud._begin_joystick(0, Hud.JOY_CENTER + Vector2(18.0, -20.0))
	var x0: float = float(_player.position.x)
	await create_timer(0.3).timeout
	_check(absf(float(_player.position.x) - x0) > 0.05, "web_move_stick_still_moves_player", "dx=%.2f" % (float(_player.position.x) - x0))
	_check(_aim_angle_err(_player.aim_dir) < 0.03, "facing_tracks_aim_while_strafing", "yaw=%.2f" % rad_to_deg(_player.get_facing_yaw()))
	_hud._release_joystick()
	# Fresh upward drag turns back to forward (and stop process for later deterministic tests).
	_hud._begin_aim_joystick(1, Hud.AIM_JOY_CENTER + Vector2(0.0, -38.0))
	await create_timer(0.4).timeout
	_check(absf(_player.aim_dir.x) < 0.03 and _player.aim_dir.y < -0.99, "web_stick_up_aims_forward", str(_player.aim_dir))
	_check(_aim_angle_err(Vector2(0.0, -1.0)) < 0.03, "web_stick_up_faces_forward", "yaw=%.2f" % rad_to_deg(_player.get_facing_yaw()))
	_hud._release_all_joysticks()
	_hud._aim_touch_mode = false
	_hud._aim_last_dir = Vector2.ZERO
	_hud._joystick_enabled = false
	_player.set_process(false)
	_player.autofire_enabled = true
	_combat.stats.autofire_only = false


# ===========================================================================
# 5. Strafe / lean is expressed in the model's facing frame
# ===========================================================================
func _test_strafe_lean_local_frame() -> void:
	_fresh("wanderer")
	_hud._joystick_enabled = true
	_hud._aim_touch_mode = true
	_hud._aim_last_dir = Vector2(1.0, 0.0)  # lock aim to the right (clamped to 72 deg)
	_player.aim_dir = _player.clamp_aim_direction(Vector2(1.0, 0.0))
	_step_facing(0.016, 80)
	var right_dir: Vector2 = _player.aim_dir
	# Move along the facing direction (72 deg aim cone) with the web move stick -> pure forward lean.
	_player.position = Vector3(0.0, 0.0, 3.0)
	_hud._begin_joystick(0, Hud.JOY_CENTER + Vector2(38.0 * right_dir.x, 38.0 * right_dir.y))
	for i in 28:
		_player._process(0.016)
	_hud._release_joystick()
	_check(float(_player.position.x) > 0.6 and float(_player.position.z) < 2.8, "forward_aligned_move_works", "pos=(%.2f,%.2f)" % [_player.position.x, _player.position.z])
	_check(_aim_angle_err(right_dir) < 0.005, "facing_still_right_after_moving", "yaw=%.2f" % rad_to_deg(_player.get_facing_yaw()))
	_check(absf(_player._lean_z) < 0.8 and _player._lean_x < -4.5, "model_forward_lean_in_facing_frame", "lean_z=%.2f lean_x=%.2f" % [_player._lean_z, _player._lean_x])
	_check(absf(_player._pivot.rotation_degrees.y) < 0.001, "pivot_has_no_yaw_lean")
	# World-up (-Z) movement while facing 72 deg right is a sideways/backward diagonal in the model frame:
	# lateral lean appears and facing still follows aim only.
	_player.position = Vector3(0.0, 0.0, 3.0)
	Input.action_press("move_up")
	for i in 36:
		_player._process(0.016)
	Input.action_release("move_up")
	_check(_player.position.z < 2.6, "world_up_movement_still_works", "z=%.2f" % _player.position.z)
	_check(_aim_angle_err(right_dir) < 0.005, "strafe_does_not_steal_facing", "yaw=%.2f" % rad_to_deg(_player.get_facing_yaw()))
	_check(absf(_player._lean_z) > 1.8 and absf(_player._lean_x) < 2.0, "world_strafe_leans_sideways_in_facing_frame", "lean_z=%.2f lean_x=%.2f" % [_player._lean_z, _player._lean_x])
	_hud._release_all_joysticks()
	_hud._aim_touch_mode = false
	_hud._aim_last_dir = Vector2.ZERO
	_hud._joystick_enabled = false
	_player.set_process(false)


# ===========================================================================
# 6. Reset, death freeze, legacy characters facing + death tween cleanup
# ===========================================================================
func _test_reset_death_and_legacy_facing() -> void:
	_fresh("wanderer")
	_player.aim_dir = _player.clamp_aim_direction(Vector2(10.0, 0.0))
	_step_facing(0.016, 60)
	_check(_player.get_facing_yaw() < -1.0, "pre_reset_facing_is_right")
	# Reset same character in place
	_fresh("wanderer")
	_check(_near(_player.get_facing_yaw(), 0.0, 0.0001) and _near(_player._facing_target_yaw, 0.0, 0.0001) and _near(_player._facing_turn_vel, 0.0, 0.0001), "reset_clears_facing_state")
	_check(_player._facing_root.rotation.is_equal_approx(Vector3.ZERO), "reset_zeros_facing_root")
	_check(_near(_player._pivot.rotation_degrees.z, 0.0, 0.0001) and _near(_player._pivot.position.y, 0.0, 0.0001) and _player._pivot.visible, "reset_restores_pivot_pose")
	_check(_near(_player._pivot.scale.x, _player.BASE_PIVOT_SCALE, 0.0001) and _near(_player._pivot.scale.y, _player.BASE_PIVOT_SCALE, 0.0001), "reset_restores_pivot_scale")
	_check(_player._staff_orb == _player._vesper_orb and _player._staff_orb.position.is_equal_approx(_player._staff_orb_home), "reset_restores_staff_orb_position")
	_check(_near(_player._staff_light.light_energy, _player._staff_light_base_energy, 0.0001) and _near(_player._lantern_light.light_energy, _player._lantern_light_base_energy, 0.0001), "reset_restores_light_energy")
	_check(_wing_r_rest_ok(), "reset_restores_wing_rest_pose")

	# Rapidist and Piercer keep the legacy model but also face their aim.
	_fresh("rapidist")
	_player.aim_dir = _player.clamp_aim_direction(Vector2(10.0, 0.0))
	var rr_dir: Vector2 = _player.aim_dir
	_step_facing(0.016, 60)
	_check(_aim_angle_err(rr_dir) < 0.002 and _player.get_facing_yaw() < -1.0, "rapidist_faces_right_aim_legacy_model", "yaw=%.2f" % rad_to_deg(_player.get_facing_yaw()))
	_check(_player._legacy_group.visible and not _player._vesper_group.visible, "rapidist_keeps_legacy_visible_while_facing")
	_fresh("piercer")
	_player.aim_dir = _player.clamp_aim_direction(Vector2(-10.0, 0.0))
	var pl_dir: Vector2 = _player.aim_dir
	_step_facing(0.016, 60)
	_check(_aim_angle_err(pl_dir) < 0.002 and _player.get_facing_yaw() > 1.0, "piercer_faces_left_aim_legacy_model", "yaw=%.2f" % rad_to_deg(_player.get_facing_yaw()))

	# Death: facing and rig freeze even if aim changes; catch ring hides.
	_fresh("wanderer")
	_player.aim_dir = _player.clamp_aim_direction(Vector2(10.0, 0.0))
	_step_facing(0.016, 60)
	var dead_yaw: float = _player.get_facing_yaw()
	_player.play_death()
	_player.aim_dir = _player.clamp_aim_direction(Vector2(-10.0, 0.0))
	_player.set_process(true)
	await create_timer(0.25).timeout
	_check(not _player.alive and not _player._catch_ring.visible, "death_hides_catch_ring")
	_check(_near(_player.get_facing_yaw(), dead_yaw, 0.0001) and _near(_player._facing_root.rotation.y, dead_yaw, 0.0001), "death_freezes_facing")
	_check(_player._pivot.rotation_degrees.z < -5.0, "death_tween_still_tips_model", "rot_z=%.1f" % _player._pivot.rotation_degrees.z)
	_player.set_process(false)
	# Restart in the same scene cancels the death tween and restores everything.
	_fresh("wanderer")
	_check(_player.alive and _player._catch_ring.visible and _player._pivot.visible, "restart_restores_alive_and_visible")
	_check(_near(_player.get_facing_yaw(), 0.0, 0.0001), "restart_after_death_resets_facing")
	await create_timer(0.3).timeout
	_check(absf(_player._pivot.rotation_degrees.z) < 0.01 and absf(_player._pivot.position.y) < 0.01, "restart_kills_old_death_tween", "rot_z=%.2f y=%.2f" % [_player._pivot.rotation_degrees.z, _player._pivot.position.y])


func _wing_r_rest_ok() -> bool:
	if _player._wing_r == null or _player._wing_l == null:
		return false
	return _near(_player._wing_r.rotation_degrees.x, 32.0, 0.01) and _near(_player._wing_r.rotation_degrees.z, 8.0, 0.01) and _near(_player._wing_l.rotation_degrees.z, -8.0, 0.01)


# ===========================================================================
# 7. Hit flash covers the visible Vesper parts and restores cleanly
# ===========================================================================
func _test_damage_flash_on_vesper() -> void:
	_fresh("wanderer")
	_player.invuln = 0.0
	var applied: float = _player.apply_damage(5.0)
	_check(_near(applied, 5.0) and _near(_player.hp, 95.0), "vesper_takes_damage_normally", "hp=%.1f" % _player.hp)
	_check(_player._flash_on and _player._vesper_orb.material_override == _player._flash_mat and _node("Head").material_override == _player._flash_mat, "vesper_parts_use_hit_flash_override")
	_player._flash_left = 0.01
	_player._process(0.05)
	_check(not _player._flash_on and _player._vesper_orb.material_override == _player._vesper_orb.get_meta("base_mat") and _node("Head").material_override == _node("Head").get_meta("base_mat"), "vesper_flash_restores_base_materials")
