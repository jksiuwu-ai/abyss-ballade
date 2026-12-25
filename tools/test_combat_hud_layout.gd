extends SceneTree
## Combat HUD layout gate test: new two-column side HUD (left player vitals, right
## combat progress), removal of legacy bottom-row / top-right panels, preserved
## overlays, pickup feedback hooks and fixed layout regardless of stick mode.

const Data = preload("res://scripts/combat/combat_data.gd")
const Hud = preload("res://scripts/combat/hud.gd")

const W := 1280.0
const H := 720.0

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


func _near(a: float, b: float, eps: float = 0.01) -> bool:
	return absf(a - b) <= eps


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _clear_enemies() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null


func _silence_director() -> void:
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	_clear_enemies()


func _screen() -> Rect2:
	return Rect2(0.0, 0.0, W, H)


func _stick_hit_rect(center: Vector2) -> Rect2:
	return Rect2(center - Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R), Vector2(Hud.JOY_HIT_R, Hud.JOY_HIT_R) * 2.0)


func _stick_ring_rect(center: Vector2) -> Rect2:
	# Outer rune base + knob travel, sized from the HUD stick constants.
	var r: float = Hud.JOY_OUTER_R + 8.0
	return Rect2(center - Vector2(r, r), Vector2(r, r) * 2.0)


func _stick_caption_rect(center: Vector2) -> Rect2:
	# "MOVE" / "AIM / FIRE" captions are drawn centered at (center.x, 625) at scale 1.
	return Rect2(center.x - 48.0, 620.0, 96.0, 14.0)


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
	_combat.start_run("wanderer")
	_silence_director()
	_player.set_process(false)

	_test_side_hud_geometry()
	_test_stick_clearance()
	_test_removed_and_compat_methods()
	_test_overlays_intact()
	_test_pickup_and_feedback_compat()
	_test_static_state_and_mode_independence()

	_combat.get_tree().paused = false
	_hud._release_all_joysticks()
	_combat.queue_free()
	await _frames(2)
	print("COMBAT_HUD_LAYOUT_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ===========================================================================
# 1. New side HUD geometry and helpers
# ===========================================================================
func _test_side_hud_geometry() -> void:
	var lp: Rect2 = _hud._player_vital_panel_rect()
	var rp: Rect2 = _hud._combat_progress_panel_rect()
	var hp_r: Rect2 = _hud._player_hp_bar_rect()
	var xp_r: Rect2 = _hud._player_xp_bar_rect()
	var boss_r: Rect2 = _hud._boss_bar_rect()

	_check(lp == Rect2(16.0, 116.0, 82.0, 350.0), "left_vital_panel_exact_rect", str(lp))
	_check(rp == Rect2(1182.0, 116.0, 82.0, 350.0), "right_progress_panel_exact_rect", str(rp))
	_check(lp.size.y > lp.size.x and rp.size.y > rp.size.x, "side_hud_columns_vertical", "left=%s right=%s" % [str(lp.size), str(rp.size)])
	_check(_near(lp.position.x, W - rp.end.x) and _near(lp.position.y, rp.position.y) and _near(lp.size.y, rp.size.y) and _near(lp.size.x, rp.size.x), "side_hud_columns_symmetric_at_edges", "leftMargin=%.0f rightMargin=%.0f top=%.0f" % [lp.position.x, W - rp.end.x, lp.position.y])
	_check(_screen().encloses(lp) and _screen().encloses(rp), "side_hud_columns_inside_screen")
	_check(not lp.intersects(rp) and lp.end.x < rp.position.x, "side_hud_columns_disjoint", "gap=%.0f" % (rp.position.x - lp.end.x))

	_check(hp_r == Rect2(35.0, 146.0, 30.0, 224.0), "hp_bar_exact_rect", str(hp_r))
	_check(xp_r == Rect2(71.0, 146.0, 8.0, 224.0), "xp_bar_exact_rect", str(xp_r))
	_check(hp_r.size.y > hp_r.size.x and xp_r.size.y > xp_r.size.x, "hp_xp_bars_vertical", "hp=%s xp=%s" % [str(hp_r.size), str(xp_r.size)])
	_check(lp.encloses(hp_r) and lp.encloses(xp_r), "hp_xp_bars_inside_left_panel")
	_check(not hp_r.intersects(xp_r) and hp_r.end.x <= xp_r.position.x, "hp_xp_bars_mutually_disjoint", "gap=%.0f" % (xp_r.position.x - hp_r.end.x))

	_check(boss_r == Rect2(1194.0, 398.0, 58.0, 14.0), "boss_bar_exact_rect", str(boss_r))
	_check(rp.encloses(boss_r), "boss_bar_inside_right_panel")

	var rail_r: Rect2 = _hud._segment_rail_rect()
	var prog_r: Rect2 = _hud._segment_progress_rect()
	_check(rail_r == Rect2(1194.0, 188.0, 58.0, 16.0) and prog_r == Rect2(1194.0, 216.0, 58.0, 8.0), "segment_rail_and_progress_exact_rects", "rail=%s prog=%s" % [str(rail_r), str(prog_r)])
	var cells_ok: bool = true
	var cells_inside: bool = true
	var cells_disjoint: bool = true
	var markers_ok: bool = true
	var labels_ok: bool = _hud._segment_marker_label(0) == "1" and _hud._segment_marker_label(1) == "2" and _hud._segment_marker_label(2) == "終"
	var prev_cell: Rect2 = Rect2()
	for i in 3:
		var cell: Rect2 = _hud._segment_cell_rect(i)
		var expected := Rect2(1194.0 + float(i) * 20.0, 190.0, 18.0, 12.0)
		if cell != expected:
			cells_ok = false
		if not rp.encloses(cell):
			cells_inside = false
		if i > 0 and (not (cell.position.x > prev_cell.position.x and cell.position.x >= prev_cell.end.x) or prev_cell.intersects(cell)):
			cells_disjoint = false
		if cell.intersects(boss_r) or rail_r.intersects(boss_r) or prog_r.intersects(boss_r):
			cells_disjoint = false
		var mp: Vector2 = _hud._segment_marker_pos(i)
		if not rp.has_point(mp) or not _near(mp.x, cell.end.x - 1.0, 0.01) or not _near(mp.y, cell.position.y + cell.size.y * 0.5, 0.01):
			markers_ok = false
		prev_cell = cell
	_check(cells_ok, "three_segment_cells_exact_rects")
	_check(cells_inside, "three_segment_cells_inside_right_panel")
	_check(cells_disjoint and prog_r.end.y <= _hud._boss_bar_rect().position.y and not rail_r.intersects(prog_r), "segment_rail_cells_progress_disjoint_from_boss_bar")
	_check(markers_ok and labels_ok, "boss_markers_m1_m2_f_on_segment_rail_ends")
	_check(_hud.has_method("_vbar") and _hud.has_method("_stage_status_label"), "vertical_bar_and_stage_status_helpers_exist")
	_check(_hud.has_method("_draw_side_hud") and _hud.has_method("_draw_player_vital_hud") and _hud.has_method("_draw_combat_progress_hud"), "side_hud_draw_funcs_exist")


# ===========================================================================
# 2. Columns clear of both Web stick hit zones, rings and captions
# ===========================================================================
func _test_stick_clearance() -> void:
	var lp: Rect2 = _hud._player_vital_panel_rect()
	var rp: Rect2 = _hud._combat_progress_panel_rect()
	var left_hit: Rect2 = _stick_hit_rect(Hud.JOY_CENTER)
	var right_hit: Rect2 = _stick_hit_rect(Hud.AIM_JOY_CENTER)
	var left_ring: Rect2 = _stick_ring_rect(Hud.JOY_CENTER)
	var right_ring: Rect2 = _stick_ring_rect(Hud.AIM_JOY_CENTER)
	var left_cap: Rect2 = _stick_caption_rect(Hud.JOY_CENTER)
	var right_cap: Rect2 = _stick_caption_rect(Hud.AIM_JOY_CENTER)

	_check(_screen().encloses(left_hit) and _screen().encloses(right_hit), "stick_hit_zones_inside_screen", "left=%s right=%s" % [str(left_hit), str(right_hit)])
	_check(not lp.intersects(left_hit) and not lp.intersects(right_hit) and not rp.intersects(left_hit) and not rp.intersects(right_hit), "side_hud_columns_clear_of_stick_hit_zones", "panelBottom=%.0f stickTop=%.0f" % [lp.end.y, left_hit.position.y])
	_check(not lp.intersects(left_ring) and not lp.intersects(right_ring) and not rp.intersects(left_ring) and not rp.intersects(right_ring), "side_hud_columns_clear_of_stick_rings", "ringBottom=%.0f" % left_ring.end.y)
	_check(not lp.intersects(left_cap) and not lp.intersects(right_cap) and not rp.intersects(left_cap) and not rp.intersects(right_cap), "side_hud_columns_clear_of_stick_captions", "captionTop=%.0f" % left_cap.position.y)
	_check(lp.end.y < left_hit.position.y and rp.end.y < right_hit.position.y and lp.end.y < left_cap.position.y and rp.end.y < right_cap.position.y, "side_hud_columns_end_above_sticks", "gapToHit=%.0f gapToCaption=%.0f" % [left_hit.position.y - lp.end.y, left_cap.position.y - lp.end.y])
	_check(Hud.JOY_CENTER == Vector2(104.0, 560.0) and Hud.AIM_JOY_CENTER == Vector2(1176.0, 560.0) and _near(Hud.JOY_HIT_R, 82.0), "web_stick_constants_unchanged")


# ===========================================================================
# 3. Removed legacy HUD helpers and preserved combat draw functions
# ===========================================================================
func _test_removed_and_compat_methods() -> void:
	_check(not _hud.has_method("_draw_top_hud") and not _hud.has_method("_draw_passive_panel") and not _hud.has_method("_passive_panel_rect"), "legacy_top_right_hud_removed")
	_check(not _hud.has_method("_draw_bottom_hud") and not _hud.has_method("_control_row") and not _hud.has_method("_controls_panel_rect"), "legacy_bottom_row_hud_removed")
	var must_exist: Array = [
		"_draw_side_hud", "_draw_player_vital_hud", "_draw_combat_progress_hud", "_vbar",
		"_draw_banner", "_draw_joystick", "_draw_aim_joystick", "_draw_aim_preview",
		"_draw_enemy_bars", "_draw_floats", "_draw",
	]
	var missing: Array = []
	for m in must_exist:
		if not _hud.has_method(str(m)):
			missing.append(str(m))
	_check(missing.is_empty(), "combat_draw_funcs_exist", "missing=%s" % str(missing))
	var rect_helpers: Array = [
		"_player_vital_panel_rect", "_combat_progress_panel_rect", "_player_hp_bar_rect",
		"_player_xp_bar_rect", "_segment_rail_rect", "_segment_progress_rect", "_segment_cell_rect",
		"_segment_marker_pos", "_segment_marker_label", "_boss_bar_rect", "_stage_status_label",
	]
	var missing_r: Array = []
	for m in rect_helpers:
		if not _hud.has_method(str(m)):
			missing_r.append(str(m))
	_check(missing_r.is_empty(), "side_hud_rect_helpers_exist", "missing=%s" % str(missing_r))


# ===========================================================================
# 4. Overlays still exist and keep their original geometry
# ===========================================================================
func _test_overlays_intact() -> void:
	var cc: Rect2 = _hud._char_card_rect(0)
	var dc: Rect2 = _hud._draft_card_rect(0)
	var rs: Rect2 = _hud._reactor_slot_rect(0)
	var st: Rect2 = _hud._settlement_rect()
	var wb: Rect2 = _hud._workshop_button_rect()
	var wc: Rect2 = _hud._workshop_card_rect(0)
	var wcl: Rect2 = _hud._workshop_close_rect()
	_check(cc == Rect2(56.0, 136.0, 368.0, 444.0) and dc == Rect2(52.0, 242.0, 216.0, 296.0) and rs == Rect2(62.0, 140.0, 184.0, 176.0), "select_draft_reactor_rects_unchanged", "char=%s draft=%s reactor=%s" % [str(cc), str(dc), str(rs)])
	_check(st == Rect2(170.0, 78.0, 940.0, 572.0) and wb == Rect2(832.0, 596.0, 392.0, 104.0) and wc == Rect2(49.0, 112.0, 380.0, 214.0) and wcl == Rect2(540.0, 660.0, 200.0, 40.0), "settlement_workshop_rects_unchanged", "settle=%s wsBtn=%s wsCard=%s wsClose=%s" % [str(st), str(wb), str(wc), str(wcl)])
	_check(_screen().encloses(cc) and _screen().encloses(dc) and _screen().encloses(rs) and _screen().encloses(st) and _screen().encloses(wb) and _screen().encloses(wc) and _screen().encloses(wcl), "overlay_rects_inside_screen")
	var draw_funcs: Array = [
		"_draw_character_select", "_draw_draft_overlay", "_draw_reactor_overlay",
		"_draw_pause_overlay", "_draw_end_overlay", "_draw_workshop_overlay",
	]
	var missing: Array = []
	for m in draw_funcs:
		if not _hud.has_method(str(m)):
			missing.append(str(m))
	_check(missing.is_empty(), "overlay_draw_funcs_exist", "missing=%s" % str(missing))


# ===========================================================================
# 5. Pickup / feedback compatibility hooks still present and functional
# ===========================================================================
func _test_pickup_and_feedback_compat() -> void:
	var fields: Array = ["_gold_flash", "_mat_flash", "_heal_flash", "_level_flash"]
	var missing_f: Array = []
	for f in fields:
		if _hud.get(str(f)) == null:
			missing_f.append(str(f))
	_check(missing_f.is_empty(), "pickup_feedback_fields_exist", "missing=%s" % str(missing_f))
	var methods: Array = ["on_pickup_feedback", "add_float_text", "show_banner", "reset_for_run"]
	var missing_m: Array = []
	for m in methods:
		if not _hud.has_method(str(m)):
			missing_m.append(str(m))
	_check(missing_m.is_empty(), "pickup_feedback_methods_exist", "missing=%s" % str(missing_m))

	_hud.reset_for_run()
	_hud.on_pickup_feedback("gold")
	_check(_hud._gold_flash > 0.9 and _hud._mat_flash == 0.0 and _hud._heal_flash == 0.0, "pickup_feedback_gold_sets_flash")
	_hud.on_pickup_feedback("material")
	_check(_hud._mat_flash > 0.9, "pickup_feedback_material_sets_flash")
	_hud.on_pickup_feedback("heal")
	_check(_hud._heal_flash > 0.9, "pickup_feedback_heal_sets_flash")
	_hud.on_level_up()
	_check(_hud._level_flash > 0.9, "level_up_sets_flash")
	_hud.add_float_text(Vector3.ZERO, "TEST", Color.WHITE)
	_hud.show_banner("KICKER", "TITLE", "SUB", Color.WHITE)
	_check(_hud._floats.size() == 1 and not _hud._banner.is_empty(), "float_and_banner_hooks_work")
	_hud.reset_for_run()
	_check(_hud._floats.is_empty() and _hud._banner.is_empty() and _hud._gold_flash == 0.0 and _hud._mat_flash == 0.0 and _hud._heal_flash == 0.0 and _hud._level_flash == 0.0, "reset_for_run_clears_feedback_and_flashes")


# ===========================================================================
# 6. Static state logic and fixed layout across desktop / web stick modes
# ===========================================================================
func _test_static_state_and_mode_independence() -> void:
	_check(int(Data.stage_count()) == 3 and _combat.stage_director != null and int(_combat.stage_director.segment_count()) == 3, "three_segments_configured", "stage_count=%d" % int(Data.stage_count()))
	_check(_near(Hud.W, W) and _near(Hud.H, H), "hud_canvas_matches_1280x720", "%s x %s" % [str(Hud.W), str(Hud.H)])
	var prev_mode: bool = _hud._joystick_enabled
	var snapshots_ok: bool = true
	var symmetric_ok: bool = true
	var snapshot_detail: String = ""
	for web in [false, true]:
		_hud._joystick_enabled = web
		var lp: Rect2 = _hud._player_vital_panel_rect()
		var rp: Rect2 = _hud._combat_progress_panel_rect()
		var fixed_ok: bool = (
			lp == Rect2(16.0, 116.0, 82.0, 350.0)
			and rp == Rect2(1182.0, 116.0, 82.0, 350.0)
			and _hud._player_hp_bar_rect() == Rect2(35.0, 146.0, 30.0, 224.0)
			and _hud._player_xp_bar_rect() == Rect2(71.0, 146.0, 8.0, 224.0)
			and _hud._boss_bar_rect() == Rect2(1194.0, 398.0, 58.0, 14.0)
			and _hud._segment_cell_rect(2) == Rect2(1234.0, 190.0, 18.0, 12.0)
			and _hud._segment_rail_rect() == Rect2(1194.0, 188.0, 58.0, 16.0)
		)
		if not fixed_ok:
			snapshots_ok = false
			snapshot_detail = "joystick_enabled=%s left=%s right=%s" % [str(web), str(lp), str(rp)]
		if not (_near(lp.position.x, W - rp.end.x) and _near(lp.position.y, rp.position.y) and _near(lp.size.y, rp.size.y)):
			symmetric_ok = false
	_hud._joystick_enabled = prev_mode
	_check(snapshots_ok, "layout_rects_fixed_across_desktop_and_web_modes", snapshot_detail)
	_check(symmetric_ok, "layout_symmetric_across_desktop_and_web_modes")
