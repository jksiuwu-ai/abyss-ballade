extends SceneTree
## Gate test for the 30% smaller player body (visual only):
## - PLAYER_VISUAL_SCALE 0.70 drives CUTOUT_WORLD_HEIGHT (3.90 -> 2.73) and BASE_PIVOT_SCALE (1.08 -> 0.756)
## - 2.5D Rigby2D billboard sprite, legacy v2 cutout sprite and 3D models are all 70% of their old size
## - ground shadow / light anchors shrink with the body
## - gameplay untouched: catch_radius stays 1.32, stats, aim origin and feet anchor unchanged
## Usage: godot --headless --path . --script res://tools/test_player_visual_scale.gd

const Data = preload("res://scripts/combat/combat_data.gd")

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


func _near(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) <= eps


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _fresh(id: String) -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "fire", "nova", "toggle_autofire"]:
		Input.action_release(a)
	_hud._joystick_enabled = false
	_hud._release_all_joysticks()
	_hud._aim_touch_mode = false
	_hud._aim_last_dir = Vector2.ZERO
	_combat.start_run(id)
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null
	_combat.ball_pool.enabled = false
	_player.set_process(false)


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

	# 1) constants: exactly 70% of the original 3.90 world height / 1.08 pivot scale.
	var s: float = float(_player.PLAYER_VISUAL_SCALE)
	_check(_near(s, 0.70, 0.0001), "player_visual_scale_is_0_70", str(s))
	_check(_near(float(_player.CUTOUT_WORLD_HEIGHT), 2.73, 0.001) and _near(float(_player.CUTOUT_WORLD_HEIGHT) / 3.90, 0.70, 0.0005), "cutout_world_height_reduced_30pct", str(_player.CUTOUT_WORLD_HEIGHT))
	_check(_near(float(_player.BASE_PIVOT_SCALE), 0.756, 0.001) and _near(float(_player.BASE_PIVOT_SCALE) / 1.08, 0.70, 0.0005), "base_pivot_scale_reduced_30pct", str(_player.BASE_PIVOT_SCALE))
	_check(_near(float(_player.VESPER3D_SCALE), 1.032, 0.0005), "vesper3d_relative_scale_unchanged", str(_player.VESPER3D_SCALE))

	# 2) default 2.5D Rigby2D sprite: pixel_size scales body height 3.90 -> 2.73, feet offset untouched.
	var rig_spr: Sprite3D = _player.get_rig25d_sprite()
	_check(rig_spr != null and rig_spr.visible, "default_rig25d_sprite_visible")
	_check(_near(rig_spr.pixel_size, 2.73 / 448.0, 0.00002) and _near(rig_spr.pixel_size * 448.0, 2.73, 0.002), "rig25d_world_height_2_73", "px=%.6f h=%.3f" % [rig_spr.pixel_size, rig_spr.pixel_size * 448.0])
	_check(_near(rig_spr.offset.y, 236.0, 0.01), "rig25d_feet_offset_unchanged", str(rig_spr.offset))

	# 3) Ground shadow scales with the body (2.35 -> 1.645 quad).
	var shadow_q: QuadMesh = _player._cutout_shadow.mesh if _player._cutout_shadow != null else null
	_check(shadow_q != null and _near(shadow_q.size.x, 2.35 * 0.70, 0.002) and _near(shadow_q.size.y, 2.35 * 0.70, 0.002), "cutout_soft_shadow_scaled_70pct", str(shadow_q.size) if shadow_q != null else "null")

	# 4) Gameplay untouched: catch radius / stats / aim origin.
	_check(_near(float(_player.catch_radius), 1.32, 0.0001) and _near(float(_combat.stats.catch_radius), 1.32, 0.0001) and _near(float(Data.BASE_CATCH_RADIUS), 1.32, 0.0001), "catch_radius_unchanged_1_32", "p=%.3f stats=%.3f" % [float(_player.catch_radius), float(_combat.stats.catch_radius)])
	_check(_near(float(Data.STAT_BASE_CATCH_RADIUS), 1.32, 0.0001), "stat_base_catch_radius_unchanged")
	_player._sync_stats()
	_check(_near(float(_player.catch_radius), 1.32, 0.0001), "sync_stats_keeps_catch_radius_1_32", str(_player.catch_radius))
	var axz := Vector2(float(_player.position.x), float(_player.position.z))
	_check(_player.get_aim_origin().is_equal_approx(axz), "aim_origin_still_player_xz", str(_player.get_aim_origin()))
	var ring_scale: float = float(_player.catch_radius) * 1.15
	_check(ring_scale > 1.5 and ring_scale < 1.53, "catch_ring_world_factor_still_based_on_catch_radius", str(ring_scale))

	# 5) Legacy v2 cutout mode: same 70% sprite height and feet anchor.
	_player.set_rig25d_enabled(false, false)
	var cut_spr: Sprite3D = _player.get_cutout_sprite()
	_check(cut_spr != null and cut_spr.visible and not rig_spr.visible, "legacy_cutout_visible_when_rig25d_disabled")
	_check(_near(cut_spr.pixel_size, 2.73 / 448.0, 0.00002) and _near(cut_spr.offset.y, 236.0, 0.01), "legacy_cutout_height_2_73_feet_anchored", "px=%.6f off=%.1f" % [cut_spr.pixel_size, cut_spr.offset.y])
	_check(_player._cutout_shadow.visible, "legacy_cutout_shadow_visible")

	# 6) 3D modes: pivot scale 0.756 (0.70 x old 1.08), Vesper3D group stays 1.032 local;
	#    effective 3D height multiplier = 0.70 x old effective multiplier.
	_player.set_rig25d_enabled(false, true)
	await _frames(2)
	var pivot_s: float = _player._pivot.scale.x
	var v3d_s: float = _player._vesper3d_group.scale.x
	var eff: float = pivot_s * v3d_s
	var old_eff: float = 1.08 * 1.032
	_check(_near(pivot_s, 0.756, 0.03), "true_3d_pivot_scale_about_0_756", str(pivot_s))
	_check(_near(v3d_s, 1.032, 0.0005), "vesper3d_group_local_scale_1_032", str(v3d_s))
	_check(_near(eff / old_eff, 0.70, 0.004), "true_3d_effective_height_70pct_of_old", "eff=%.4f old=%.4f" % [eff, old_eff])
	_check(_near(_player._vesper_group.scale.x, 1.0, 0.0001), "procedural_3d_group_uses_pivot_scale")
	# Light anchors scaled along with the body (Vesper positions x0.70).
	var lantern_exp := Vector3(0.0, 1.40, 0.62) * 0.70
	var staff_exp := Vector3(0.78, 2.98, 0.10) * 0.70
	_check(_player._lantern_light.position.distance_to(lantern_exp) < 0.01, "lantern_light_anchor_scaled", str(_player._lantern_light.position))
	_check(_player._staff_light.position.distance_to(staff_exp) < 0.01, "staff_light_anchor_scaled", str(_player._staff_light.position))
	_check(_near(float(_player.catch_radius), 1.32, 0.0001), "catch_radius_unchanged_in_3d_mode", str(_player.catch_radius))

	# 7) Reset restores reduced pivot scale (not old 1.08).
	_player.reset_for_run()
	_player.set_process(false)
	_check(_near(_player._pivot.scale.x, 0.756, 0.03), "reset_keeps_reduced_pivot_scale", str(_player._pivot.scale.x))

	# Restore default rig mode for clean scene teardown.
	_player.set_rig25d_enabled(true, true)
	await _frames(1)
	_combat.get_tree().paused = false
	_hud._release_all_joysticks()
	_combat.queue_free()
	await _frames(2)
	print("PLAYER_VISUAL_SCALE_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
