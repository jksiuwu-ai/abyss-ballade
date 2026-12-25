extends SceneTree
## Integration gate test for the Player-wired 2.5D Rigby2D rig (F6 alternate):
## - default game mode untouched (3D new GLB, legacy cutout F6 alternate, rig25d disabled)
## - set_rig25d_enabled(true): builds VesperRigby25D inside the 512 SubViewport + billboard Sprite3D,
##   hides legacy cutout & 3D, enables viewport + shadow, rig_ready, 5 views
## - Player aim -> rig direction bins; cast_nova() -> cast; apply_damage() -> hit
## - F6 (toggle_cutout_mode) switches 3D <-> 2.5D rig; other wardens hide it; re-enabling legacy works
## Usage: godot --headless --path . --script res://tools/test_player_rig25d.gd

const Data = preload("res://scripts/combat/combat_data.gd")
const RigbyScript = preload("res://scripts/combat/rigby25d/vesper_rigby25d.gd")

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
	_combat.projectiles.clear()
	_combat.drop_manager.clear()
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

	# 1) new default mode: 2.5D Rigby2D rig is the VESPER default, built at startup, 3D hidden
	_check(_player.rig25d_enabled and _player.cutout_2d_enabled, "default_is_rig25d_mode")
	_rig = _player.get_rig25d_rig()
	_check(_rig != null and bool(_rig.rig_ready), "rig25d_built_by_default_and_ready")
	_check(_rig.get_script() == RigbyScript, "default_desktop_uses_vesper_rigby25d")
	_check(_player.get_rig25d_sprite() != null and _player.get_rig25d_sprite().visible, "default_rig25d_sprite_visible")
	_check(not _player.get_cutout_sprite().visible, "legacy_cutout_hidden_by_default")
	_check(not _player._vesper3d_showing() and not _player._vesper3d_group.visible, "default_new_3d_hidden")
	_check(_player.get_rig25d_viewport().render_target_update_mode == SubViewport.UPDATE_ALWAYS, "default_rig25d_viewport_active")

	# 2) set_rig25d_enabled(true) is idempotent and keeps the built rig
	_check(_player.set_rig25d_enabled(true), "set_rig25d_enabled_returns_true")
	await _frames(2)
	_check(_player.get_rig25d_rig() == _rig, "rig25d_reuses_built_rig")
	_check(_player.rig25d_enabled and _player.cutout_2d_enabled, "rig25d_mode_active_and_2d_enabled")
	_check(_rig != null and bool(_rig.rig_ready), "rig25d_built_and_ready")
	_check(_rig.get_script() == RigbyScript, "desktop_uses_vesper_rigby25d")
	_check(_rig.get_view_count() == 5 and _rig.get_active_index() == 2, "rig25d_five_views_aim0", str(_rig.get_active_index()))
	_check(_player.get_rig25d_sprite().visible, "rig25d_sprite_visible")
	_check(_player.get_rig25d_sprite().texture == _player.get_rig25d_viewport().get_texture(), "rig25d_sprite_uses_viewport_tex")
	_check(_player.get_rig25d_viewport().size == Vector2i(512, 512), "rig25d_viewport_512")
	_check(_player.get_rig25d_viewport().render_target_update_mode == SubViewport.UPDATE_ALWAYS, "rig25d_viewport_active")
	_check(not _player.get_cutout_sprite().visible, "legacy_cutout_hidden_in_rig25d")
	_check(_player._cutout_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "legacy_cutout_viewport_paused")
	_check(_player._cutout_shadow != null and _player._cutout_shadow.visible, "ground_shadow_visible_with_rig25d")
	_check(not _player._vesper3d_showing() and not _player._vesper3d_group.visible, "new_3d_hidden_in_rig25d")
	_check(_player.get_rig25d_sprite().billboard == BaseMaterial3D.BILLBOARD_ENABLED and _player.get_rig25d_sprite().shaded == false, "rig25d_sprite_billboard_unshaded")
	_check(absf(_player.get_rig25d_sprite().offset.y - (492.0 - 256.0)) < 0.01, "rig25d_sprite_offset_feet_492")

	# 3) Player aim -> direction bins
	var aims := [[-72.0, 0], [-50.0, 1], [-30.0, 1], [-10.0, 2], [0.0, 2], [10.0, 2], [30.0, 3], [50.0, 3], [72.0, 4]]
	for c in aims:
		var rad: float = deg_to_rad(c[0])
		_player.aim_dir = _player.clamp_aim_direction(Vector2(sin(rad), -cos(rad)))
		_player._update_cutout_visual()
		_check(_rig.get_active_index() == c[1] and _rig.get_visible_view_ids() == [RigbyScript.VIEW_IDS[c[1]]], "player_aim_%d" % int(c[0]), "idx=%d vis=%s" % [_rig.get_active_index(), str(_rig.get_visible_view_ids())])
	# aim 0 back
	_player.aim_dir = Vector2(0.0, -1.0)
	_player._update_cutout_visual()
	_check(_rig.get_active_index() == 2, "player_aim_back_to_0")

	# 4) top-level motion -> motion state
	_rig.set_motion(true, 0.6)
	await _frames(2)
	_check(_rig.get_active_anim() == "run" and _rig.base_anim == "run", "rig25d_run_anim")
	_rig.set_motion(false, 0.0)
	await _frames(2)
	_check(_rig.get_active_anim() == "idle" and _rig.base_anim == "idle", "rig25d_idle_anim")

	# 5) nova (cast) and damage (hit) hooks
	var cast_ok: bool = _player.cast_nova()
	await _frames(2)
	_check(cast_ok and _rig.get_active_anim() == "cast", "cast_nova_triggers_rig25d_cast", _rig.get_active_anim())
	await create_timer(0.9).timeout
	_check(_rig.get_active_anim() == "idle", "rig25d_cast_finishes", _rig.get_active_anim())
	var dealt: float = _player.apply_damage(1.0)
	await _frames(2)
	_check(dealt > 0.0 and _rig.get_active_anim() == "hit", "apply_damage_triggers_rig25d_hit", _rig.get_active_anim())
	await create_timer(0.6).timeout
	_check(_rig.get_active_anim() == "idle", "rig25d_hit_finishes", _rig.get_active_anim())

	# 6) F6 toggles 3D <-> 2.5D
	_check(_player.toggle_cutout_mode() == false, "f6_off_returns_3d")
	await _frames(2)
	_check(not _player.cutout_2d_enabled and not _player.get_rig25d_sprite().visible, "rig25d_hidden_after_f6_off")
	_check(_player.get_rig25d_viewport().render_target_update_mode == SubViewport.UPDATE_DISABLED, "rig25d_viewport_paused_in_3d")
	_check(_player._vesper3d_showing(), "new_3d_visible_after_f6_off")
	_check(not _player._cutout_shadow.visible, "shadow_hidden_in_3d")
	_check(_player.toggle_cutout_mode() == true, "f6_on_returns_rig25d")
	await _frames(2)
	_check(_player.get_rig25d_sprite().visible and _player.get_cutout_sprite().visible == false, "rig25d_restored_after_f6_on")
	_check(_player.get_rig25d_viewport().render_target_update_mode == SubViewport.UPDATE_ALWAYS, "rig25d_viewport_active_again")
	_check(_rig.get_active_index() == 2, "rig25d_reset_on_f6", str(_rig.get_active_index()))

	# 7) other wardens hide 2.5D rig; wanderer restores it (F6 choice persists)
	_fresh("rapidist")
	await _frames(2)
	_check(not _player.get_rig25d_sprite().visible, "rig25d_hidden_for_rapidist")
	_check(_player._vesper3d_showing() == false and _player._vesper_group.position.y < -900.0, "legacy_3d_for_rapidist")
	_fresh("piercer")
	await _frames(2)
	_check(not _player.get_rig25d_sprite().visible, "rig25d_hidden_for_piercer")
	_fresh("wanderer")
	await _frames(2)
	_check(_player.cutout_2d_enabled and _player.get_rig25d_sprite().visible and _player._vesper3d_showing() == false, "wanderer_restores_rig25d_and_hides_3d")

	# 8) disabling rig25d falls back to 3D, and legacy F6 cutout still works
	_check(_player.set_rig25d_enabled(false) == false, "set_rig25d_enabled_false_returns_false")
	await _frames(2)
	_check(_player.cutout_2d_enabled == false and _player.get_rig25d_sprite().visible == false, "rig25d_off_back_to_3d")
	_check(_player._vesper3d_showing(), "new_3d_after_rig25d_disabled")
	_check(_player.toggle_cutout_mode() == true, "legacy_f6_on_still_works")
	await _frames(2)
	_check(_player.get_cutout_sprite().visible and not _player.get_rig25d_sprite().visible, "legacy_cutout_visible_rig25d_hidden")
	_check(_player.toggle_cutout_mode() == false, "legacy_f6_off")
	await _frames(2)

	_combat.get_tree().paused = false
	_hud._release_all_joysticks()
	_combat.queue_free()
	await _frames(2)
	print("PLAYER_RIG25D_TEST_DONE pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
