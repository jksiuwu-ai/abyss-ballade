extends SceneTree
## QA helper: jumps straight to notable states (final boss, Nova Ward, game over, R restart)
## and saves screenshots + checks results. Not part of the shipped gameplay.

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_states"
var _scene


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
	print("SNAP ", tag, " err=", err)


func _key(keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var up := InputEventKey.new()
	up.keycode = keycode
	up.physical_keycode = keycode
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame


func _run() -> void:
	var cfg_path := "user://abyss_ballade.cfg"
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	_scene = load("res://scenes/combat/combat_scene.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	var combat = _scene
	# jump straight to the final boss encounter through the StageDirector debug hook
	combat.start_run("wanderer")
	await process_frame
	combat.stage_director.debug_force_segment(2, true)
	combat.stage_director.debug_summon_boss()
	combat.stage_director.set_director_paused(true)
	for e in combat.enemies.duplicate():
		if e == combat.boss_enemy:
			continue
		e.queue_free()
		combat.enemies.erase(e)
	await create_timer(2.7).timeout
	await _snap("final_boss")
	# wait for the eye to appear, then fire Nova Ward
	combat.player.position.x = 0.0
	combat.player.nova_cd = 0.0
	combat.player.cast_nova()
	await create_timer(0.26).timeout
	await _snap("nova_cast")
	# force a legitimately-handled game over hit
	combat.player.invuln = 0.0
	combat.damage_player(999.0, null)
	await create_timer(1.6).timeout
	await _snap("game_over_overlay")
	print("STATE_BEFORE_RESTART state=", combat.state, " paused=", paused, " hp=", combat.player.hp)
	# R should reload the run even after game over
	await _key(KEY_R)
	await create_timer(0.9).timeout
	var new_scene = current_scene
	var ok: bool = new_scene != null and new_scene != combat and str(new_scene.state) == "playing" and new_scene.stage_director != null and int(new_scene.stage_director.segment_index) == 0
	print("RESTART_TEST ok=", ok, " state=", str(new_scene.state) if new_scene != null else "null", " segment=", (int(new_scene.stage_director.segment_index) + 1) if new_scene != null and new_scene.stage_director != null else -1, " hp=", int(new_scene.player.hp) if new_scene != null else -1)
	await _snap("after_restart")
	# P to pause, then R to restart straight from the pause overlay
	await _key(KEY_P)
	var pause_now: bool = paused
	await _key(KEY_R)
	await create_timer(0.7).timeout
	var third_scene = current_scene
	var ok2: bool = pause_now and not paused and third_scene != null and third_scene != new_scene and str(third_scene.state) == "playing" and third_scene.stage_director != null and int(third_scene.stage_director.segment_index) == 0
	print("PAUSE_RESTART_TEST paused=", pause_now, " ok=", ok2, " paused_after=", paused, " state=", str(third_scene.state) if third_scene != null else "null")
	# leave the test machine with no saved records
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	quit()
