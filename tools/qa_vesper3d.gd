extends SceneTree
## Rendered QA for the new true-3D VESPER (default) vs 2D v2 cutout (F6).
## Captures: in-combat gameplay (aim cone, run, cast, hit), studio close-ups, Web LOD,
## F6 A/B, and measures frame time for 3D HD / 3D Web / 2D v2.
## Usage: godot --path . --resolution 1280x720 --script res://tools/qa_vesper3d.gd -- <output_dir>

const Data = preload("res://scripts/combat/combat_data.gd")
const Model = preload("res://scripts/combat/vesper3d/vesper3d_model.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_vesper3d_qa"
var _scene
var _combat
var _hud
var _player
var _rig3d
var _close_cam: Camera3D
var _backdrop: MeshInstance3D
var _backdrop_mat: StandardMaterial3D
var _web_group: Node3D
var _web_model
var _captured: Array[String] = []
var _perf: Dictionary = {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run()


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path := _out_dir.path_join(tag + ".png")
	var err := img.save_png(path)
	if err == OK:
		_captured.append(path)
	print("CAPTURE ", path, " err=", err)


func _spawn_static(kind: String, x: float, z: float, hp: float = 100000.0):
	var e = _combat._spawn_enemy(kind, x, z)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e.max_hp = hp
		e.hp = hp * 0.72
	return e


func _clear_enemies() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.projectiles.clear()
	_combat.boss_enemy = null


func _loadout() -> void:
	var pool = _combat.ball_pool
	var sl_ids := ["serrated", "frost", "venom", "bomb"]
	for i in 4:
		var slot: Dictionary = pool.special_slots[i]
		slot["instance"] = BallInstance.new(_combat.next_uid(), Data.ball(sl_ids[i]), 2)
		slot["state"] = "ready"
		slot["ready_since"] = float(pool.clock)
		pool.clock += 0.001
	var um = _combat.upgrade_manager
	var pids := ["rapid_trigger", "magnet_core", "ricochet_rune", "plating"]
	for i in 4:
		um.passive_slots[i] = PassiveInstance.new(_combat.next_uid(), Data.passive(pids[i]), 1 + (i % 3))
	um.level = 4
	um.xp_to_next = Data.xp_to_next(4)
	um.xp = 47.0
	um.gold = 35
	_combat.score = 3180
	_combat.kills = 41
	_combat.elapsed = 95.0
	_combat.materials = {"ember_shard": 2, "frost_shard": 2, "void_ash": 1}
	_combat.refresh_stats(false)


func _dir_for_deg(deg: float) -> Vector2:
	var r: float = deg_to_rad(deg)
	return Vector2(sin(r), -cos(r))


func _prepare_aim(dir: Vector2, instant: bool = true) -> void:
	_player.aim_dir = _player.clamp_aim_direction(dir)
	for i in 24:
		_player._update_facing(0.05)
	_player.moving_amount = 0.0
	_player.auto_run_ratio = 0.0
	_player.move_input = Vector2.ZERO
	_player._update_cutout_visual()
	_player._update_vesper3d_visual()
	if instant:
		_player._facing_yaw = _player._facing_target_yaw
		_player._facing_root.rotation = Vector3(0.0, _player._facing_yaw, 0.0)


func _look(from_offset: Vector3, target_offset: Vector3, fov: float = 27.0) -> void:
	var p: Vector3 = _player.global_position
	var from: Vector3 = p + from_offset
	var target: Vector3 = p + target_offset
	_close_cam.fov = fov
	_close_cam.look_at_from_position(from, target, Vector3.UP)
	if _backdrop != null:
		var dir: Vector3 = (target - from).normalized()
		_backdrop.position = target + dir * 13.0
		_backdrop.look_at(_backdrop.position - dir, Vector3.UP)


func _look_staff(fov: float = 22.0) -> void:
	var orb: Vector3 = _rig3d.get_orb_world_position()
	var from: Vector3 = orb + Vector3(0.25, 0.15, -2.3)
	_close_cam.fov = fov
	_close_cam.look_at_from_position(from, orb, Vector3.UP)
	if _backdrop != null:
		var dir: Vector3 = (orb - from).normalized()
		_backdrop.position = orb + dir * 8.0
		_backdrop.look_at(_backdrop.position - dir, Vector3.UP)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _measure_frames(n: int) -> float:
	var t0: int = Time.get_ticks_usec()
	for i in n:
		await process_frame
	return float(Time.get_ticks_usec() - t0) / 1000000.0


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_hud = _combat.hud
	_player = _combat.player
	_rig3d = _player.get_vesper3d_model()
	print("QA_V3D ready=", _rig3d != null and _rig3d.model_ready, " path=", _rig3d.model_path if _rig3d != null else "-", " tris=", _rig3d.tri_count if _rig3d != null else 0)
	if _rig3d == null or not _rig3d.model_ready:
		print("QA_V3D_ABORT model not ready: ", _rig3d.load_error if _rig3d != null else "null")
		quit(1)
		return

	_combat.start_run("wanderer")
	_combat.events.allow_random_crits = false
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	_hud._joystick_enabled = false
	_hud._banner = {}
	_clear_enemies()
	_combat.ball_pool.enabled = false
	_player.set_process(false)
	_player.position = Vector3(0.0, 0.0, 3.3)
	_combat.camera.position = _combat._base_cam_pos
	_loadout()
	_spawn_static("brute", -2.4, 0.9)
	_spawn_static("skitter", 2.2, 0.6)
	_spawn_static("thorncast", 1.2, -2.0)
	await create_timer(0.4).timeout

	# ---------------- 1. gameplay camera: aim cone + actions ----------------
	_prepare_aim(Vector2(0.0, -1.0))
	await create_timer(0.3).timeout
	await _snap("01_gameplay_3d_aim_up_idle")

	_prepare_aim(_dir_for_deg(-40.0))
	await create_timer(0.25).timeout
	await _snap("02_gameplay_3d_aim_left40")

	_prepare_aim(_dir_for_deg(40.0))
	await create_timer(0.25).timeout
	await _snap("03_gameplay_3d_aim_right40")

	_prepare_aim(Vector2(-1.0, -0.001))
	await create_timer(0.25).timeout
	await _snap("04_gameplay_3d_aim_left_max")

	_prepare_aim(Vector2(1.0, -0.001))
	await create_timer(0.25).timeout
	await _snap("05_gameplay_3d_aim_right_max")

	_prepare_aim(Vector2(0.0, -1.0))
	await create_timer(0.2).timeout
	_rig3d.set_motion(true, 0.65)
	await create_timer(0.17).timeout
	await _snap("06_gameplay_3d_run_a")
	await create_timer(0.17).timeout
	await _snap("07_gameplay_3d_run_b")
	_rig3d.set_motion(false, 0.0)
	await create_timer(0.3).timeout

	_rig3d.play_cast()
	await create_timer(0.36).timeout
	await _snap("08_gameplay_3d_cast")
	await create_timer(0.85).timeout
	_rig3d.play_hit()
	await create_timer(0.08).timeout
	await _snap("09_gameplay_3d_hit")
	await create_timer(0.7).timeout

	# ---------------- 2. F6 A/B in gameplay camera with HUD ----------------
	_prepare_aim(Vector2(0.0, -1.0))
	_rig3d.set_motion(false, 0.0)
	await create_timer(0.3).timeout
	await _snap("10_gameplay_3d_default")
	_combat.handle_debug_action("cutout_toggle")
	await create_timer(0.35).timeout
	await _snap("11_gameplay_2d_v2_after_f6")
	_combat.handle_debug_action("cutout_toggle")
	await create_timer(0.35).timeout
	await _snap("12_gameplay_3d_restored")

	# ---------------- 3. studio close-ups of the 3D model ----------------
	_hud.visible = false
	_clear_enemies()
	_player.position = Vector3(0.0, 0.0, 3.3)
	_prepare_aim(Vector2(0.0, -1.0))
	_close_cam = Camera3D.new()
	_close_cam.name = "QA_CloseCam"
	_close_cam.near = 0.1
	_close_cam.far = 90.0
	_scene.add_child(_close_cam)
	_close_cam.current = true
	_backdrop_mat = StandardMaterial3D.new()
	_backdrop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_backdrop_mat.albedo_color = Color(0.40, 0.37, 0.52)
	_backdrop_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_backdrop_mat.disable_receive_shadows = true
	_backdrop = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(34.0, 22.0)
	_backdrop.mesh = qm
	_backdrop.material_override = _backdrop_mat
	_backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scene.add_child(_backdrop)
	await create_timer(0.3).timeout

	_look(Vector3(0.0, 2.15, -8.9), Vector3(0.0, 2.15, 0.0), 27.0)
	await create_timer(0.25).timeout
	await _snap("20_closeup_3d_front")

	_look(Vector3(-4.85, 2.35, -7.4), Vector3(0.0, 2.15, 0.0), 27.0)
	await create_timer(0.2).timeout
	await _snap("21_closeup_3d_front_three_quarter")

	_look(Vector3(0.0, 3.1, -3.6), Vector3(0.0, 3.1, 0.0), 25.0)
	await create_timer(0.2).timeout
	await _snap("22_closeup_3d_face")

	_look(Vector3(0.9, 2.2, 8.85), Vector3(0.0, 2.15, 0.0), 27.0)
	await create_timer(0.2).timeout
	await _snap("23_closeup_3d_back")

	_look(Vector3(-4.9, 2.45, 7.4), Vector3(0.0, 2.15, 0.0), 27.0)
	await create_timer(0.2).timeout
	await _snap("24_closeup_3d_back_three_quarter")

	_look(Vector3(0.0, 1.45, -5.2), Vector3(0.0, 1.45, 0.0), 27.0)
	await create_timer(0.2).timeout
	await _snap("25_closeup_3d_lower_front")

	_look(Vector3(0.0, 1.45, 5.2), Vector3(0.0, 1.45, 0.0), 27.0)
	await create_timer(0.2).timeout
	await _snap("26_closeup_3d_lower_back")

	_look(Vector3(2.55, 3.45, -1.75), Vector3(1.1, 3.3, 0.15), 24.0)
	await create_timer(0.2).timeout
	await _snap("27_closeup_3d_staff_head")

	# run cycle (side view)
	_look(Vector3(-5.25, 1.9, 0.45), Vector3(0.0, 2.08, 0.0), 45.0)
	_rig3d.set_motion(true, 0.55)
	await create_timer(0.10).timeout
	for i in 4:
		await _snap("30_closeup_3d_run_%d" % i)
		await create_timer(0.168).timeout
	_rig3d.set_motion(false, 0.0)
	await create_timer(0.5).timeout

	# cast + hit (back 3/4, the common gameplay view)
	_look(Vector3(3.9, 2.65, 7.45), Vector3(0.0, 2.15, 0.0), 27.0)
	await create_timer(0.25).timeout
	_rig3d.play_cast()
	await create_timer(0.20).timeout
	await _snap("31_closeup_3d_cast_windup")
	await create_timer(0.17).timeout
	await _snap("32_closeup_3d_cast_release")
	await create_timer(0.85).timeout
	_rig3d.play_hit()
	await create_timer(0.07).timeout
	await _snap("33_closeup_3d_hit_peak")
	await create_timer(0.75).timeout

	# ---------------- 4. Web LOD model close-ups + gameplay ----------------
	_web_group = Node3D.new()
	_web_group.name = "QA_WebLODGroup"
	_web_group.scale = Vector3.ONE * _player.VESPER3D_SCALE
	_player.get_vesper3d_group().get_parent().add_child(_web_group)
	_web_model = Model.new()
	_web_model.name = "QA_WebLOD"
	_web_model.force_lod = "web"
	_web_group.add_child(_web_model)
	await _frames(3)
	print("QA_WEB ready=", _web_model.model_ready, " tris=", _web_model.tri_count, " path=", _web_model.model_path)
	if _web_model.model_ready:
		_player.get_vesper3d_group().visible = false
		_rig3d.set_active(false)
		_web_model.set_active(true)
		_look(Vector3(0.0, 2.15, -8.9), Vector3(0.0, 2.15, 0.0), 27.0)
		await create_timer(0.35).timeout
		await _snap("40_weblod_front")
		_look(Vector3(0.9, 2.2, 8.85), Vector3(0.0, 2.15, 0.0), 27.0)
		await create_timer(0.2).timeout
		await _snap("41_weblod_back")
		_look(Vector3(-4.9, 2.45, 7.4), Vector3(0.0, 2.15, 0.0), 27.0)
		_web_model.set_motion(true, 0.6)
		await create_timer(0.2).timeout
		await _snap("42_weblod_run")
		_web_model.set_motion(false, 0.0)
		_close_cam.current = false
		_combat.camera.current = true
		_hud.visible = true
		_hud._banner = {}
		_web_model.set_motion(false, 0.0)
		await create_timer(0.35).timeout
		await _snap("43_gameplay_weblod")
		# restore HD
		_web_model.set_active(false)
		_web_group.visible = false
		_player.get_vesper3d_group().visible = true
		_rig3d.set_active(true)

	# ---------------- 5. F6 close-up A/B (3D front vs 2D v2 front) ----------------
	_hud.visible = false
	_close_cam.current = true
	await create_timer(0.2).timeout
	_look(Vector3(0.0, 2.15, -8.9), Vector3(0.0, 2.15, 0.0), 27.0)
	await create_timer(0.25).timeout
	await _snap("50_ab_closeup_3d_front")
	_combat.handle_debug_action("cutout_toggle")
	await create_timer(0.5).timeout
	await _snap("51_ab_closeup_2d_v2_front")
	_combat.handle_debug_action("cutout_toggle")
	await create_timer(0.35).timeout
	await _snap("52_ab_closeup_3d_restored")
	_close_cam.current = false
	_combat.camera.current = true
	_hud.visible = true

	# ---------------- 6. Performance: 3D HD vs 3D Web vs 2D v2 (gameplay camera) ----------------
	_player.position = Vector3(0.0, 0.0, 3.3)
	_prepare_aim(Vector2(0.0, -1.0))
	_spawn_static("brute", -2.4, 0.9)
	_spawn_static("skitter", 2.2, 0.6)
	_rig3d.set_motion(false, 0.0)
	if _web_model != null and _web_model.model_ready:
		_web_model.set_motion(false, 0.0)
	await _frames(12)
	var n_frames: int = 180
	var t_hd: float = await _measure_frames(n_frames)
	# web LOD visible on the same Player pivot
	if _web_model != null and _web_model.model_ready:
		_rig3d.set_active(false)
		_player.get_vesper3d_group().visible = false
		_web_group.visible = true
		_web_model.set_active(true)
		await _frames(8)
		var t_web: float = await _measure_frames(n_frames)
		_web_model.set_active(false)
		_web_group.visible = false
		_rig3d.set_active(true)
		_player.get_vesper3d_group().visible = true
		_perf["avg_ms_3d_web"] = snappedf(t_web / n_frames * 1000.0, 0.01)
		_perf["fps_3d_web"] = snappedf(n_frames / maxf(t_web, 0.0001), 0.1)
		_perf["frames_3d_web"] = n_frames
	await _frames(8)
	_combat.handle_debug_action("cutout_toggle")   # -> 2D v2
	await _frames(12)
	var t_2d: float = await _measure_frames(n_frames)
	_combat.handle_debug_action("cutout_toggle")   # -> 3D HD
	await _frames(6)
	_perf["avg_ms_3d_hd"] = snappedf(t_hd / n_frames * 1000.0, 0.01)
	_perf["fps_3d_hd"] = snappedf(n_frames / maxf(t_hd, 0.0001), 0.1)
	_perf["frames_3d_hd"] = n_frames
	_perf["avg_ms_2d_v2"] = snappedf(t_2d / n_frames * 1000.0, 0.01)
	_perf["fps_2d_v2"] = snappedf(n_frames / maxf(t_2d, 0.0001), 0.1)
	_perf["frames_2d_v2"] = n_frames
	print("PERF ", JSON.stringify(_perf))

	# ---------------- 7. meta ----------------
	var meta := {
		"schema": "abyss_ballade.vesper3d.qa.v1",
		"captured": _captured,
		"perf": _perf,
		"output_dir": _out_dir,
		"rig_report": {
			"hd_tris": _rig3d.tri_count, "hd_verts": _rig3d.vertex_count, "bones": _rig3d.get_bone_count(),
			"clips": _rig3d.get_clip_names(), "materials": _rig3d.material_names, "path": _rig3d.model_path,
		},
		"web_report": ({"tris": _web_model.tri_count, "verts": _web_model.vertex_count, "path": _web_model.model_path} if _web_model != null else {}),
	}
	var f := FileAccess.open(_out_dir.path_join("qa_meta.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(meta, "  "))
		f.close()

	_combat.get_tree().paused = false
	_hud._release_all_joysticks()
	_combat.queue_free()
	await _frames(2)
	print("VESPER3D_QA_DONE captured=%d" % _captured.size())
	quit(0)
