extends SceneTree
## Rendered A/B capture helper for the scrolling-layout work.
## Usage (windowed, not --headless):
##   godot --path . --fixed-fps 30 --script res://tools/qa_scroll_ab.gd -- --out=<dir> --layout=fixed --seconds=12 [--frames-dir=<dir>] [--f9]
## Writes ui_rects.json, stills at 1/3/6/9/11s and optional consecutive frames for ffmpeg.

const Data = preload("res://scripts/combat/combat_data.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/scroll_ab/baseline/fixed"
var _frames_dir: String = ""
var _layout: String = "fixed"
var _seconds: float = 12.0
var _fps: int = 30
var _want_f9: bool = false
var _want_invincible: bool = false
var _scene
var _combat
var _shot_times: Array = [1.0, 3.0, 6.0, 9.0, 11.0, 13.0, 15.0, 18.0, 21.0, 24.0, 27.0, 30.0]
var _shot_idx: int = 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_dir = a.substr(6)
		elif a.begins_with("--frames-dir="):
			_frames_dir = a.substr(13)
		elif a.begins_with("--layout="):
			_layout = a.substr(9).to_lower()
		elif a.begins_with("--seconds="):
			_seconds = maxf(1.0, float(a.substr(10)))
		elif a.begins_with("--fps="):
			_fps = maxi(1, int(a.substr(6)))
		elif a == "--f9":
			_want_f9 = true
		elif a == "--invincible":
			_want_invincible = true
	DirAccess.make_dir_recursive_absolute(_out_dir)
	if _frames_dir != "":
		DirAccess.make_dir_recursive_absolute(_frames_dir)
	_run()


func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("QA_SCROLL_AB snap_failed ", path)
		return
	var err: int = img.save_png(path)
	if err != OK:
		print("QA_SCROLL_AB save_failed ", path, " err=", err)


func _rect_dict(r: Rect2) -> Array:
	return [r.position.x, r.position.y, r.size.x, r.size.y]


func _dump_ui() -> void:
	var hud = _combat.hud
	var out: Dictionary = {
		"layout_at_start": _combat.get_layout_mode() if _combat.has_method("get_layout_mode") else "fixed",
		"player_vital_panel": _rect_dict(hud._player_vital_panel_rect()),
		"combat_progress_panel": _rect_dict(hud._combat_progress_panel_rect()),
		"player_hp_bar": _rect_dict(hud._player_hp_bar_rect()),
		"player_xp_bar": _rect_dict(hud._player_xp_bar_rect()),
		"segment_rail": _rect_dict(hud._segment_rail_rect()),
		"segment_progress": _rect_dict(hud._segment_progress_rect()),
		"segment_cells": [_rect_dict(hud._segment_cell_rect(0)), _rect_dict(hud._segment_cell_rect(1)), _rect_dict(hud._segment_cell_rect(2))],
		"segment_markers": [hud._segment_marker_pos(0).x, hud._segment_marker_pos(0).y, hud._segment_marker_pos(1).x, hud._segment_marker_pos(1).y, hud._segment_marker_pos(2).x, hud._segment_marker_pos(2).y],
		"segment_marker_labels": [hud._segment_marker_label(0), hud._segment_marker_label(1), hud._segment_marker_label(2)],
		"boss_bar": _rect_dict(hud._boss_bar_rect()),
		"speed_button_2x": _rect_dict(hud._speed_button_2x()) if hud.has_method("_speed_button_2x") else [1146.0, 26.0, 56.0, 34.0],
		"speed_button_3x": _rect_dict(hud._speed_button_3x()) if hud.has_method("_speed_button_3x") else [1208.0, 26.0, 56.0, 34.0],
		"speed_controls": _rect_dict(hud._speed_controls_rect()),
		"banner_band": [104.0, 154.0, 1072.0, 98.0],
		"joy_center": [hud.JOY_CENTER.x, hud.JOY_CENTER.y],
		"aim_joy_center": [hud.AIM_JOY_CENTER.x, hud.AIM_JOY_CENTER.y],
		"joy_hit_r": hud.JOY_HIT_R,
		"char_card_0": _rect_dict(hud._char_card_rect(0)),
		"draft_card_0": _rect_dict(hud._draft_card_rect(0)),
		"reactor_slot_0": _rect_dict(hud._reactor_slot_rect(0)),
		"settlement": _rect_dict(hud._settlement_rect()),
		"workshop_button": _rect_dict(hud._workshop_button_rect()),
		"workshop_card_0": _rect_dict(hud._workshop_card_rect(0)),
		"workshop_close": _rect_dict(hud._workshop_close_rect()),
		"speed_caption": hud._speed_caption_text() if hud.has_method("_speed_caption_text") else "",
		"stage_status_label": hud._stage_status_label(_combat.stage_director),
		"window": [1280.0, 720.0],
	}
	var f := FileAccess.open(_out_dir.path_join("ui_rects.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "  "))
		f.close()
	print("QA_SCROLL_AB ui_rects_written ", _out_dir.path_join("ui_rects.json"))


func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var up := InputEventKey.new()
	up.keycode = code
	up.physical_keycode = code
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	if _combat.has_method("set_layout_mode"):
		_combat.set_layout_mode(_layout)
	_combat.start_run("wanderer")
	if _combat.has_method("set_layout_mode"):
		_combat.set_layout_mode(_layout)
	_combat.events.allow_random_crits = false
	if _want_invincible and _combat.player != null:
		_combat.debug_invincible = true
		_combat.player.debug_invincible = true
	await process_frame
	_dump_ui()
	if _want_f9:
		await _key(KEY_F9)
		await process_frame
	var total_frames: int = int(ceil(_seconds * float(_fps)))
	var dt: float = 1.0 / float(_fps)
	for fi in total_frames:
		await process_frame
		# QA capture helper: auto-resolve level-up drafts so unattended clips keep playing.
		if paused and _combat.upgrade_manager != null and bool(_combat.upgrade_manager.draft_active):
			var dguard: int = 0
			while bool(_combat.upgrade_manager.draft_active) and dguard < 12:
				dguard += 1
				_combat.upgrade_manager.choose(0)
			paused = false
		var t: float = float(fi + 1) * dt
		if _frames_dir != "":
			await _snap(_frames_dir.path_join("frame_%05d.png" % fi))
		else:
			await process_frame
		if _shot_idx < _shot_times.size() and t >= float(_shot_times[_shot_idx]):
			await _snap(_out_dir.path_join("shot_%02d_t%04.1f.png" % [_shot_idx + 1, t]))
			print("QA_SCROLL_AB still t=%.2f mode=%s seg=%d state=%s foes=%d balls=%d" % [t, _layout, int(_combat.stage_director.segment_index) + 1, str(_combat.stage_director.state), _combat.get_living_enemy_count(), _combat.ball_pool.total_active_count()])
			_shot_idx += 1
	await _snap(_out_dir.path_join("last_frame.png"))
	_dump_ui()
	print("QA_SCROLL_AB_DONE layout=%s frames=%d out=%s" % [_layout, total_frames, _out_dir])
	quit(0)
