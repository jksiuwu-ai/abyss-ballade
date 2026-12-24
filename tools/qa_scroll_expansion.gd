extends SceneTree
## Windowed QA for scroll-mode in-world widening: fixed camera / fixed character size,
## side groups sliding outward, floor revealed in 0.5s steps through the pre-boss warning.
##   godot --path . --resolution 1280x720 --fixed-fps 30 --script res://tools/qa_scroll_expansion.gd -- --out=<dir>

const Data = preload("res://scripts/combat/combat_data.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/scroll_expansion"
var _scene
var _combat
var _player
var _sd
var _sm
var _arena
var _cam0: Vector3
var _rot0: Vector3
var _fov0: float = 30.0
var _top0: float = 0.0
var _bot0: float = 0.0
var _cam_fixed: bool = true
var _ground_fixed: bool = true
var _t_sim: float = 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("EXPANSION_SNAP_FAIL ", tag)
		return
	var path: String = _out_dir.path_join(tag + ".png")
	var err: int = img.save_png(path)
	var cam: Camera3D = _combat.camera
	var cam_now: bool = cam.position.is_equal_approx(_cam0) and cam.rotation.is_equal_approx(_rot0) and absf(cam.fov - _fov0) < 0.001
	var g_now: bool = absf(float(_combat.get_screen_top_ground_z()) - _top0) < 0.002 and absf(float(_combat.get_screen_bottom_ground_z()) - _bot0) < 0.002
	if not cam_now:
		_cam_fixed = false
	if not g_now:
		_ground_fixed = false
	var pivot_r: float = float(_arena._scroll_right_pivots[0].position.x) if _arena._scroll_right_pivots.size() > 0 else 0.0
	var cam_state: String = "FIXED" if cam_now else "MOVED"
	var g_state: String = "FIXED" if g_now else "MOVED"
	print("EXPANSION_SNAP ", tag, " err=", err, " t=", "%.2f" % _t_sim, " state=", str(_sd.state), " mult=", "%.3f" % float(_sd.arena_multiplier), " lane=", "%.3f" % float(_combat.lane_half_width), " pivotR=", "%.3f" % pivot_r, " cam=", cam_state, " fov=", "%.2f" % cam.fov, " ground=", g_state, " top=", "%.3f" % float(_combat.get_screen_top_ground_z()), " bottom=", "%.3f" % float(_combat.get_screen_bottom_ground_z()), " pos=", str(cam.position))


func _clear_field() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null
	_combat.ball_pool.enabled = false
	_combat.ball_pool.clear_active()
	_combat.drop_manager.clear()
	_sm.purge_obstacles(false)
	_sd._clear_formation_queue()


func _spawn_static(kind: String, x: float, z: float) -> void:
	var e = _combat._spawn_enemy(kind, x, z, {"with_fx": false})
	if e != null:
		e.set_process(false)


func _advance(seconds: float) -> void:
	var dt: float = 1.0 / 60.0
	var n: int = int(round(seconds / dt))
	for i in n:
		_combat._update_camera(dt)
		_sm.tick(dt)
		_sd.update(dt)
		_arena._update_scroll_visuals(dt)
		_t_sim += dt


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_player = _combat.player
	_sd = _combat.stage_director
	_sm = _combat.scroll_manager
	_arena = _combat.arena
	_combat.events.allow_random_crits = false
	_combat.set_layout_mode("scroll")
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.debug_invincible = true
	_player.debug_invincible = true
	# Drive expansion deterministically: only camera/scroll/director are stepped manually.
	_combat.set_process(false)
	_player.set_process(false)
	_sd.set_director_paused(false)
	_sd.director_paused = false
	_clear_field()
	_player.position = Vector3(0.0, 0.0, 4.2)
	_spawn_static("brute", -1.8, -7.0)
	_spawn_static("mireling", 1.6, 0.4)
	_spawn_static("skitter", 3.2, -11.5)
	_sd._scroll_spawn_dist_timer = 9999.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 0.0
	var cam: Camera3D = _combat.camera
	_cam0 = cam.position
	_rot0 = cam.rotation
	_fov0 = cam.fov
	_top0 = float(_combat.get_screen_top_ground_z())
	_bot0 = float(_combat.get_screen_bottom_ground_z())
	var hud = _combat.hud
	if hud != null:
		hud.visible = false
	await _frames(2)
	await _snap("00_base_clean")

	# Trigger the stage-1 pre-boss warning: widening starts while scrolling continues.
	_sd.debug_jump_to_checkpoint()
	_t_sim = 0.0
	await _frames(2)
	await _snap("01_expand_t0_0")
	_advance(0.5)
	await _frames(2)
	await _snap("02_expand_t0_5")
	_advance(0.5)
	await _frames(2)
	await _snap("03_expand_t1_0")
	_advance(0.5)
	await _frames(2)
	await _snap("04_expand_t1_5")
	_advance(0.55)
	await _frames(2)
	await _snap("05_expand_t2_05_complete")

	# Let the completion ring pulse fade before clean stage 2/3 comparisons.
	await _frames(32)
	# Stage 2 and stage 3 full-width clean views (same fixed camera, wider lane).
	_sd.debug_force_segment(1, true)
	await _frames(3)
	await _snap("06_stage2_widened_clean")
	_sd.debug_force_segment(2, true)
	await _frames(3)
	await _snap("07_stage3_widened_clean")
	if hud != null:
		hud.visible = true
	await _frames(3)
	await _snap("08_stage3_widened_hud")

	print("EXPANSION_QA_RESULT cam_fixed=", _cam_fixed, " ground_fixed=", _ground_fixed, " base_cam=", str(_cam0), " base_ground_top=", "%.4f" % _top0, " base_ground_bottom=", "%.4f" % _bot0, " out=", _out_dir)
	quit(0)
