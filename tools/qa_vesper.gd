extends SceneTree
## Rendered QA: VESPER (first character, internal id "wanderer") procedural 3D model,
## aim-direction facing and web joystick layout.
## Usage: godot --path . --script res://tools/qa_vesper.gd -- <output_dir>

const Data = preload("res://scripts/combat/combat_data.gd")
const Hud = preload("res://scripts/combat/hud.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_vesper_qa"
var _scene
var _combat
var _hud
var _player
var _close_cam: Camera3D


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
	print("CAPTURE ", path, " err=", err, " size=", img.get_width(), "x", img.get_height())


func _spawn_static(kind: String, x: float, z: float, hp: float = 100000.0):
	var e = _combat._spawn_enemy(kind, x, z)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e.max_hp = hp
		e.hp = hp * 0.72
	return e


func _aim_and_face(dir: Vector2) -> void:
	var d: Vector2 = _player.clamp_aim_direction(dir)
	_player.aim_dir = d
	_player.aim_preview_points = _combat.ball_pool.build_aim_preview(_player.get_aim_origin(), d, float(Data.AIM_PREVIEW_RADIUS), int(Data.AIM_PREVIEW_BOUNCES))
	for i in 24:
		_player._update_facing(0.05)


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


func _look_close(from: Vector3, target: Vector3) -> void:
	_close_cam.look_at_from_position(from, target, Vector3.UP)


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

	# 1) Character select overlay (VESPER card / purple accent)
	_combat.enter_character_select()
	await create_timer(0.3).timeout
	await _snap("01_character_select_vesper")

	# 2) Live gameplay, desktop HUD, aim forward
	_combat.start_run("wanderer")
	_combat.events.allow_random_crits = false
	_combat.wave_active = false
	_combat.spawn_queue.clear()
	_combat.intermission = 0.0
	_combat.pending_next = -1
	for e in _combat.enemies.duplicate():
		e.queue_free()
	_combat.enemies.clear()
	_hud._banner = {}
	_combat.ball_pool.enabled = false
	_player.set_process(false)
	_player.position = Vector3(0.0, 0.0, 3.3)
	_combat.camera.position = _combat._base_cam_pos
	_loadout()
	_spawn_static("brute", -1.5, 0.4)
	_spawn_static("skitter", 1.6, 0.2)
	_spawn_static("thorncast", 0.2, -2.2)
	await create_timer(0.35).timeout
	_aim_and_face(Vector2(0.0, -1.0))
	await create_timer(0.2).timeout
	await _snap("02_gameplay_idle_aim_forward")

	_aim_and_face(Vector2(1.0, -0.25))
	await create_timer(0.2).timeout
	await _snap("03_gameplay_aim_right")

	_aim_and_face(Vector2(-1.0, -0.25))
	await create_timer(0.2).timeout
	await _snap("04_gameplay_aim_left")

	# Player mid-lane with diagonal aim (full battlefield position)
	_player.position = Vector3(-1.7, 0.0, -3.6)
	_aim_and_face(Vector2(0.7, -0.7))
	await create_timer(0.2).timeout
	await _snap("05_gameplay_mid_aim_diagonal")

	# 6) Web dual sticks: hold aim right while moving left stick
	_player.position = Vector3(0.0, 0.0, 3.3)
	_hud._joystick_enabled = true
	_hud._begin_joystick(0, Hud.JOY_CENTER + Vector2(-26.0, -18.0))
	_hud._begin_aim_joystick(1, Hud.AIM_JOY_CENTER + Vector2(34.0, -8.0))
	_player.set_process(true)
	_combat.ball_pool.enabled = false
	await create_timer(0.4).timeout
	await _snap("06_web_dual_sticks_aim_right")
	_hud._release_all_joysticks()
	_player.set_process(false)
	_hud._joystick_enabled = false

	# Close-up model inspection shots (HUD hidden, temporary camera, enemies cleared)
	_hud._joystick_enabled = false
	_hud.visible = false
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.projectiles.clear()
	_combat.drop_manager.clear()
	_player.position = Vector3(0.0, 0.0, 3.3)
	_aim_and_face(Vector2(0.0, -1.0))
	await process_frame
	await process_frame
	_close_cam = Camera3D.new()
	_close_cam.fov = 34.0
	_close_cam.near = 0.1
	_close_cam.far = 80.0
	_scene.add_child(_close_cam)
	_close_cam.current = true
	# rear 3/4 (right side, where the staff is)
	_look_close(Vector3(3.0, 4.0, 9.9), Vector3(0.05, 1.85, 3.3))
	await create_timer(0.3).timeout
	await _snap("07_closeup_rear_3q")
	# straight rear
	_look_close(Vector3(0.0, 3.5, 10.6), Vector3(0.0, 1.85, 3.3))
	await create_timer(0.2).timeout
	await _snap("08_closeup_rear")
	# front 3/4
	_look_close(Vector3(2.7, 3.6, -3.3), Vector3(0.0, 1.8, 3.3))
	await create_timer(0.2).timeout
	await _snap("09_closeup_front_3q")
	# right side aim (facing +X)
	_aim_and_face(Vector2(1.0, -0.001))
	_look_close(Vector3(2.4, 3.6, 9.7), Vector3(0.0, 1.8, 3.3))
	await create_timer(0.2).timeout
	await _snap("10_closeup_aim_right")
	# left side aim (facing -X)
	_aim_and_face(Vector2(-1.0, -0.001))
	_look_close(Vector3(-2.4, 3.6, 9.7), Vector3(0.0, 1.8, 3.3))
	await create_timer(0.2).timeout
	await _snap("11_closeup_aim_left")
	# Nova pose
	_aim_and_face(Vector2(0.0, -1.0))
	_player._nova_anim = 0.36
	_player._process(0.02)
	_look_close(Vector3(2.8, 4.0, 10.0), Vector3(0.0, 1.9, 3.3))
	await create_timer(0.08).timeout
	await _snap("12_closeup_nova")
	# Legacy warden model (Rapidist) still intact with restored teal/amber palette
	_combat.start_run("rapidist")
	_combat.wave_active = false
	_combat.spawn_queue.clear()
	_combat.pending_next = -1
	_combat.intermission = 0.0
	_combat.ball_pool.enabled = false
	_player.set_process(false)
	_player.position = Vector3(0.0, 0.0, 3.3)
	_player.aim_dir = Vector2(0.0, -1.0)
	for i in 30:
		_player._update_facing(0.05)
	_look_close(Vector3(3.0, 4.0, 9.9), Vector3(0.05, 1.85, 3.3))
	await create_timer(0.25).timeout
	await _snap("13_rapidist_legacy_rear_3q")

	_close_cam.current = false
	_close_cam.queue_free()
	_combat.camera.current = true
	_hud.visible = true
	print("QA_VESPER_DONE")
	quit(0)
