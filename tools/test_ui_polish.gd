extends SceneTree
## Visual-system regression gate: red health bars, true font-metric centering, and
## equal-sized / aligned button + card geometry across UI screens.

const Hud = preload("res://scripts/combat/hud.gd")
const PF = preload("res://scripts/combat/pixel_font.gd")

var _scene
var _combat
var _hud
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
		print("FAIL ", label, " | ", detail)


func _near(a: float, b: float, eps: float = 0.75) -> bool:
	return absf(a - b) <= eps


func _is_red(c: Color) -> bool:
	return c.r >= 0.85 and c.r > c.g * 1.35 and c.r > c.b * 1.25 and c.a > 0.9


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	Engine.time_scale = 1.0
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_hud = _combat.hud
	_combat.set_process(false)
	_combat.player.set_process(false)
	_combat.stage_director.set_director_paused(true)

	# ---- red health bars (player + boss), all HP states including low HP/heal flash.
	var hp_all_red: bool = true
	var hp_detail: String = ""
	for ratio in [1.0, 0.75, 0.6, 0.45, 0.35, 0.2, 0.05, 0.0]:
		for heal in [0.0, 0.5, 1.0]:
			var c: Color = _hud._player_hp_fill_color(float(ratio), float(heal))
			if not _is_red(c):
				hp_all_red = false
				hp_detail += "r=%.2f heal=%.1f -> %s; " % [float(ratio), float(heal), str(c)]
	_check(hp_all_red, "player_hp_fill_always_red_family", hp_detail)
	var boss_c: Color = _hud._boss_hp_fill_color()
	_check(_is_red(boss_c), "boss_hp_fill_red", str(boss_c))
	_check(Hud.C_HP_RED.r > Hud.C_HP_RED.g and Hud.C_HP_RED.r > Hud.C_HP_RED.b and _is_red(Hud.C_HP_HI), "red_hp_tokens_defined")

	# ---- true-metric text box centering (real ascent/descent, not legacy cell anchor).
	_check(PF.text_box_size("WW", 2, "label").x > PF.text_box_size("ii", 2, "label").x and PF.text_box_size("字", 2, "label").y > 10.0, "font_box_size_uses_real_metrics")
	_hud.ui_text_audit_begin()
	_hud._text_box(Rect2(100.0, 100.0, 200.0, 44.0), "置中測試", 2, Color.WHITE, 1, "label")
	_hud._text_box(Rect2(100.0, 200.0, 200.0, 40.0), "左對齊", 1, Color.WHITE, 0, "label")
	_hud._text_box(Rect2(100.0, 300.0, 200.0, 40.0), "右對齊", 1, Color.WHITE, 2, "label")
	var audit: Array = _hud.ui_text_audit_end()
	var center_ok: bool = false
	var left_ok: bool = false
	var right_ok: bool = false
	var all_in: bool = true
	for entry in audit:
		var rr: Array = entry.get("rect", [])
		if rr.size() != 4:
			continue
		var cx: float = float(rr[0]) + float(rr[2]) * 0.5
		var cy: float = float(rr[1]) + float(rr[3]) * 0.5
		var txt: String = str(entry.get("text", ""))
		if not bool(entry.get("out_of_screen", true)):
			all_in = all_in and true
		else:
			all_in = false
		if txt == "置中測試":
			center_ok = _near(cx, 200.0) and _near(cy, 122.0)
		elif txt == "左對齊":
			left_ok = _near(float(rr[0]), 100.0) and _near(cy, 220.0)
		elif txt == "右對齊":
			right_ok = _near(float(rr[0]) + float(rr[2]), 300.0) and _near(cy, 320.0)
	_check(center_ok, "text_box_true_horizontal_vertical_center", str(audit))
	_check(left_ok and right_ok, "text_box_left_and_right_alignment_with_vertical_center")
	_check(all_in, "text_box_audit_inside_screen")

	# ---- equal-size buttons and symmetric centring.
	var pr: Rect2 = _hud._pause_resume_rect()
	var prs: Rect2 = _hud._pause_restart_rect()
	_check(_near(pr.size.x, prs.size.x, 0.01) and _near(pr.size.y, prs.size.y, 0.01) and _near(pr.get_center().x, 640.0, 0.01) and _near(prs.get_center().x, 640.0, 0.01), "pause_buttons_equal_and_centred", "resume=%s restart=%s" % [str(pr), str(prs)])
	var er: Rect2 = _hud._end_restart_rect()
	var ew: Rect2 = _hud._end_workshop_rect()
	_check(_near(er.size.x, ew.size.x, 0.01) and _near(er.size.y, ew.size.y, 0.01) and er.size.x >= 380.0 and er.size.y >= 44.0 and not er.intersects(ew), "settlement_footer_buttons_equal_size", "restart=%s workshop=%s" % [str(er), str(ew)])
	_check(_near((er.position.x + ew.end.x) * 0.5, 640.0, 0.01) and _near((er.end.x + ew.position.x) * 0.5, 640.0, 0.01), "settlement_buttons_symmetric_about_center", "gap_center=%.1f" % ((er.end.x + ew.position.x) * 0.5))
	var sr: Rect2 = _hud._skip_rect()
	var rr: Rect2 = _hud._reroll_rect()
	_check(_near(sr.size.x, rr.size.x, 0.01) and _near(sr.size.y, rr.size.y, 0.01) and _near((sr.end.x + rr.position.x) * 0.5, 390.0, 0.01), "draft_big_buttons_equal_and_centred_in_left_panel")
	var re: Rect2 = _hud._reactor_evolve_rect()
	var rf: Rect2 = _hud._reactor_fission_rect()
	var rc: Rect2 = _hud._reactor_close_rect()
	_check(_near(re.size.x, rf.size.x, 0.01) and _near(re.size.x, rc.size.x, 0.01) and _near(re.size.y, rc.size.y, 0.01) and _near(re.get_center().y, rf.get_center().y, 0.01) and _near(re.get_center().y, rc.get_center().y, 0.01), "reactor_buttons_equal_size_and_row")
	_check(_near((re.position.x + rc.end.x) * 0.5, 640.0, 0.01) and not re.intersects(rf) and not rf.intersects(rc), "reactor_button_row_symmetric")
	var char_sizes_ok: bool = true
	for i in 3:
		var cr: Rect2 = _hud._char_card_rect(i)
		char_sizes_ok = char_sizes_ok and _near(cr.size.x, 368.0, 0.01) and _near(cr.size.y, 444.0, 0.01)
	_check(char_sizes_ok, "character_cards_equal_size")
	var ws_ok: bool = true
	for i in 6:
		var wr: Rect2 = _hud._workshop_card_rect(i)
		var wb: Rect2 = _hud._workshop_buy_rect(i)
		ws_ok = ws_ok and _near(wr.size.x, 380.0, 0.01) and _near(wr.size.y, 214.0, 0.01) and _near(wb.size.x, 352.0, 0.01) and _near(wb.size.y, 36.0, 0.01)
	_check(ws_ok, "workshop_cards_and_buy_buttons_equal_size")
	var sp2: Rect2 = _hud._speed_button_rect(2)
	var sp3: Rect2 = _hud._speed_button_rect(3)
	_check(_near(sp2.size.x, sp3.size.x, 0.01) and _near(sp2.size.y, sp3.size.y, 0.01) and _near(sp2.position.y, sp3.position.y, 0.01), "speed_buttons_equal_size_and_baseline")

	print("UI_POLISH_TEST_RESULT pass=%d fail=%d" % [_pass, _fail])
	_combat.queue_free()
	await _frames(1)
	quit(1 if _fail > 0 else 0)
