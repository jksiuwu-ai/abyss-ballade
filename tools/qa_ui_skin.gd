extends SceneTree
## QA capture for the reskinned HUD states that existing UI scripts do not cover:
## clean HUD, low-HP warning, selected speed button, debug overlay, forced web sticks,
## boss readout, plus a text-bounds audit.
## Usage: godot --path . --fixed-fps 30 --resolution 1280x720 --script res://tools/qa_ui_skin.gd -- --out=<dir>

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/ui_skin_states"
var _scene
var _combat
var _hud
var _player
var _sd
var _audit: Dictionary = {}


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
	img.save_png(_out_dir.path_join(tag + ".png"))
	var log: Array = _hud.ui_text_audit_end()
	var flagged: Array = []
	for e in log:
		if bool(e.get("out_of_screen", false)):
			flagged.append(e)
	_audit[tag] = {"text_count": log.size(), "out_of_screen": flagged}
	print("UI_SKIN_SNAP ", tag, " texts=", log.size(), " out=", flagged.size())


func _clear_enemies() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(2)
	_combat = _scene
	_hud = _combat.hud
	_player = _combat.player
	_sd = _combat.stage_director
	if _combat.ball_pool != null:
		_combat.ball_pool.enabled = false
	_combat.start_run("wanderer")
	if _sd != null:
		_sd.set_director_paused(true)
	_clear_enemies()
	_hud._banner = {}
	_hud.ui_text_audit_begin()
	await _frames(4)
	await _snap("01_hud_clean")

	# Low HP warning + red HP fill.
	_player.hp = float(_player.max_hp) * 0.20
	_player.invuln = 0.0
	_hud.ui_text_audit_begin()
	await _frames(4)
	await _snap("02_hud_low_hp")

	# Selected 2X speed button uses gold-filled selected state.
	_player.hp = float(_player.max_hp)
	_combat.set_game_speed(2)
	_hud.ui_text_audit_begin()
	await _frames(3)
	await _snap("03_hud_speed2_selected")
	_combat.set_game_speed(1)

	# F9 debug overlay.
	_hud.toggle_scroll_debug_overlay()
	_hud.ui_text_audit_begin()
	await _frames(3)
	await _snap("04_hud_debug_overlay")
	_hud.toggle_scroll_debug_overlay()

	# Forced Web joystick storefront (desktop build hides them normally).
	_hud._joystick_enabled = true
	_hud._joy_active = true
	_hud._joy_offset = Vector2(22, -12)
	_hud._joy_vec = Vector2(0.62, -0.32)
	_hud._aim_joy_active = true
	_hud._aim_joy_offset = Vector2(-18, 14)
	_hud._aim_joy_vec = Vector2(-0.45, 0.38)
	_hud.ui_text_audit_begin()
	await _frames(3)
	await _snap("05_hud_web_joysticks")
	_hud._release_all_joysticks()
	_hud._joystick_enabled = false

	# Boss readout in segment 3's widened arena.
	_sd.debug_force_segment(2, true)
	_sd.debug_summon_boss()
	_sd.set_director_paused(true)
	_hud._banner = {}
	_hud.ui_text_audit_begin()
	await _frames(4)
	await _snap("06_hud_final_boss")

	var f := FileAccess.open(_out_dir.path_join("text_audit.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_audit, "  ", true) + "\n")
		f.close()
	print("UI_SKIN_QA_DONE out=", _out_dir)
	_combat.queue_free()
	await _frames(1)
	quit(0)
