extends SceneTree
## Read-only layout snapshot for UI skin verification.
## Usage: godot --headless --path . --script res://tools/ui_layout_snapshot.gd -- --out=<path.json>
## Records the few real Control nodes plus every opaque HUD layout rect/hit-test box
## exposed by hud.gd helpers. Visual restyling must keep this output identical.

const GameHud = preload("res://scripts/combat/hud.gd")

var _out_path: String = "res://docs/ui_layout_before.json"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_path = a.substr(6)
	_run()


func _rect(r: Rect2) -> Array:
	return [r.position.x, r.position.y, r.size.x, r.size.y]


func _v2(v: Vector2) -> Array:
	return [v.x, v.y]


func _nodes(node: Node, base_path: String, out: Array) -> void:
	if node is Control:
		var c := node as Control
		var path: String = base_path + "/" + str(node.name) if base_path != "" else str(node.name)
		out.append({
			"path": path,
			"type": c.get_class(),
			"global_position": _v2(c.global_position),
			"size": _v2(c.size),
			"anchors": [c.anchor_left, c.anchor_top, c.anchor_right, c.anchor_bottom],
			"offsets": [c.offset_left, c.offset_top, c.offset_right, c.offset_bottom],
			"pivot": _v2(c.pivot_offset),
			"rotation": c.rotation,
			"scale": _v2(c.scale),
			"z_index": c.z_index,
			"visible": c.visible,
			"mouse_filter": c.mouse_filter,
			"expand_mode": -1,
			"stretch_mode": -1,
		})
	for ch in node.get_children():
		_nodes(ch, base_path + "/" + str(node.name) if base_path != "" else str(node.name), out)


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	var scene = packed.instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	await process_frame
	var combat = scene
	var hud = combat.hud
	var data := {}
	data["window"] = [1280.0, 720.0]
	data["layout_at_start"] = str(combat.layout_mode)
	var cnodes: Array = []
	_nodes(combat.get_node("HUD"), "", cnodes)
	data["controls"] = cnodes
	data["constants"] = {
		"joy_center": _v2(GameHud.JOY_CENTER),
		"aim_joy_center": _v2(GameHud.AIM_JOY_CENTER),
		"joy_hit_r": GameHud.JOY_HIT_R,
		"joy_outer_r": GameHud.JOY_OUTER_R,
		"draft_guard_ms": GameHud.DRAFT_INPUT_GUARD_MS,
		"draft_touch_dedupe_ms": GameHud.DRAFT_TOUCH_MOUSE_DEDUPE_MS,
	}
	var rects := {}
	# Static format rects available before a run starts.
	rects["char_card_0"] = _rect(hud._char_card_rect(0))
	rects["char_card_1"] = _rect(hud._char_card_rect(1))
	rects["char_card_2"] = _rect(hud._char_card_rect(2))
	rects["draft_card_0"] = _rect(hud._draft_card_rect(0))
	rects["draft_card_1"] = _rect(hud._draft_card_rect(1))
	rects["draft_card_2"] = _rect(hud._draft_card_rect(2))
	rects["reroll"] = _rect(hud._reroll_rect())
	rects["banish"] = _rect(hud._banish_rect())
	rects["skip"] = _rect(hud._skip_rect())
	for i in 6:
		rects["reactor_slot_%d" % i] = _rect(hud._reactor_slot_rect(i))
		rects["reactor_recipe_%d" % i] = _rect(hud._reactor_recipe_rect(i))
	rects["reactor_evolve"] = _rect(hud._reactor_evolve_rect())
	rects["reactor_fission"] = _rect(hud._reactor_fission_rect())
	rects["reactor_close"] = _rect(hud._reactor_close_rect())
	rects["workshop_button"] = _rect(hud._workshop_button_rect())
	for i in 6:
		rects["workshop_card_%d" % i] = _rect(hud._workshop_card_rect(i))
		rects["workshop_buy_%d" % i] = _rect(hud._workshop_buy_rect(i))
	rects["workshop_close"] = _rect(hud._workshop_close_rect())
	rects["settlement"] = _rect(hud._settlement_rect())
	rects["speed_controls"] = _rect(hud._speed_controls_rect())
	rects["speed_button_2x"] = _rect(hud._speed_button_rect(2))
	rects["speed_button_3x"] = _rect(hud._speed_button_rect(3))
	rects["player_vital_panel"] = _rect(hud._player_vital_panel_rect())
	rects["combat_progress_panel"] = _rect(hud._combat_progress_panel_rect())
	rects["player_hp_bar"] = _rect(hud._player_hp_bar_rect())
	rects["player_xp_bar"] = _rect(hud._player_xp_bar_rect())
	rects["segment_rail"] = _rect(hud._segment_rail_rect())
	rects["segment_progress"] = _rect(hud._segment_progress_rect())
	for i in 3:
		rects["segment_cell_%d" % i] = _rect(hud._segment_cell_rect(i))
		rects["segment_marker_%d" % i] = _v2(hud._segment_marker_pos(i))
	rects["boss_bar"] = _rect(hud._boss_bar_rect())
	rects["low_hp_warning"] = _rect(hud._low_hp_warning_rect())
	rects["scroll_debug_overlay"] = _rect(hud._scroll_debug_overlay_rect())
	data["rects"] = rects
	data["labels"] = {
		"segment_marker_0": hud._segment_marker_label(0),
		"segment_marker_1": hud._segment_marker_label(1),
		"segment_marker_2": hud._segment_marker_label(2),
	}
	var f := FileAccess.open(_out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "  ", true) + "\n")
		f.close()
	print("UI_LAYOUT_SNAPSHOT ", _out_path, " controls=", cnodes.size(), " rects=", rects.size())
	combat.queue_free()
	await process_frame
	quit(0)
