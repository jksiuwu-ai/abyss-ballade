extends SceneTree
## Rendered QA: full-battlefield movement bounds (player can stand near the top gate
## and all the way across the lane, including expanded arena width).

const Data = preload("res://scripts/combat/combat_data.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_full_arena"
var _scene
var _combat
var _player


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
	print("CAPTURE ", path, " err=", err)


func _spawn(kind: String, x: float, z: float):
	var e = _combat._spawn_enemy(kind, x, z)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
	return e


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_player = _combat.player
	_combat.start_run("wanderer")
	_combat.events.allow_random_crits = false
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	for e in _combat.enemies.duplicate():
		e.queue_free()
	_combat.enemies.clear()
	_combat.hud._banner = {}
	_combat.ball_pool.enabled = false
	_player.set_process(false)
	_spawn("mireling", -2.0, -6.2)
	_spawn("skitter", 1.8, -4.9)
	_spawn("brute", 0.4, -2.4)
	_spawn("thorncast", -1.6, 0.6)
	await create_timer(0.35).timeout

	# Top of the whole battlefield, just in front of the rift gate.
	_player.position = Vector3(0.0, 0.0, float(Data.PLAYER_ZONE_MIN_Z) + 0.25)
	_player.aim_dir = Vector2(0.0, -1.0)
	_player._update_aim(0.016)
	await create_timer(0.2).timeout
	await _snap("01_player_at_top_gate")

	# Wide left boundary halfway up the lane.
	_player.position = Vector3(-(float(Data.BASE_LANE_HALF_WIDTH) - float(Data.PLAYER_WALL_MARGIN)), 0.0, -7.0)
	_player.aim_dir = Vector2(1.0, -0.4).normalized()
	_player._update_aim(0.016)
	await create_timer(0.2).timeout
	await _snap("02_player_left_edge_mid_lane")

	# Bottom right corner near bottom HUD / miss line.
	_player.position = Vector3(float(Data.BASE_LANE_HALF_WIDTH) - float(Data.PLAYER_WALL_MARGIN), 0.0, float(Data.PLAYER_ZONE_MAX_Z) - 0.15)
	_player.aim_dir = Vector2(-0.7, -0.7).normalized()
	_player._update_aim(0.016)
	await create_timer(0.2).timeout
	await _snap("03_player_bottom_right_corner")
	print("QA_FULL_ARENA_DONE")
	quit(0)
