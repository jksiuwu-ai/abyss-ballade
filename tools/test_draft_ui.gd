extends SceneTree
## Headless layout + interaction gate for the redesigned level-up draft overlay:
## two asymmetric panels, three emblem cards, roster strip, split big buttons,
## banish header chip, focus reset and click hit boxes.

const Data = preload("res://scripts/combat/combat_data.gd")

var _scene
var _combat
var _hud
var _um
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


func _click(pos: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	return ev


func _release() -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	return ev


func _open_fresh_draft() -> void:
	_um.add_xp(_um.xp_to_next)
	_hud._draft_arm_now_for_test()


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_hud = _combat.hud
	_um = _combat.upgrade_manager
	_combat.set_process(false)
	_combat.player.set_process(false)
	_combat.set_layout_mode("scroll")
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.set_process(false)
	_combat.player.set_process(false)
	_combat.stage_director.set_director_paused(true)
	await process_frame

	var screen := Rect2(0.0, 0.0, 1280.0, 720.0)
	var lp: Rect2 = _hud._draft_left_panel_rect()
	var rp: Rect2 = _hud._draft_right_panel_rect()
	_check(lp == Rect2(28.0, 24.0, 724.0, 668.0) and rp == Rect2(764.0, 24.0, 488.0, 668.0), "draft_two_asymmetric_panels_geometry", "left=%s right=%s" % [str(lp), str(rp)])
	_check(screen.encloses(lp) and screen.encloses(rp) and not lp.intersects(rp), "draft_panels_inside_screen_and_separated", "gap=%.1f" % (rp.position.x - lp.end.x))
	_check(_near(lp.position.y, rp.position.y, 0.01) and _near(lp.size.y, rp.size.y, 0.01) and lp.size.x >= 700.0 and rp.size.x >= 470.0 and lp.size.x > rp.size.x, "draft_left_wider_than_detail_panel")

	var cards_inside: bool = true
	var cards_disjoint: bool = true
	var cards_big: bool = true
	for i in 3:
		var c: Rect2 = _hud._draft_card_rect(i)
		if not lp.grow(-20.0).encloses(c):
			cards_inside = false
		if c.size.x < 200.0 or c.size.y < 280.0:
			cards_big = false
		for j in range(i + 1, 3):
			if c.intersects(_hud._draft_card_rect(j)):
				cards_disjoint = false
	_check(cards_inside, "draft_cards_inside_left_panel")
	_check(cards_disjoint, "draft_cards_no_overlap")
	_check(cards_big, "draft_cards_large_emblem_targets", "card0=%s" % str(_hud._draft_card_rect(0)))
	var c0: Rect2 = _hud._draft_card_rect(0)
	var c2: Rect2 = _hud._draft_card_rect(2)
	_check(_near(c0.position.x, lp.position.x + 24.0, 0.01) and _near(c2.end.x, lp.end.x - 24.0, 0.01) and _near(float(_hud._draft_card_rect(1).get_center().x), lp.position.x + lp.size.x * 0.5, 0.01), "draft_cards_span_left_inner_width_evenly")

	var skip_r: Rect2 = _hud._skip_rect()
	var reroll_r: Rect2 = _hud._reroll_rect()
	var banish_r: Rect2 = _hud._banish_rect()
	_check(_near(skip_r.position.x, c0.position.x, 0.01) and _near(reroll_r.end.x, c2.end.x, 0.01) and _near(skip_r.size.y, 60.0, 0.01) and _near(reroll_r.size.y, 60.0, 0.01) and skip_r.size.x >= 300.0 and reroll_r.size.x >= 300.0, "draft_two_large_split_buttons", "skip=%s reroll=%s" % [str(skip_r), str(reroll_r)])
	_check(not skip_r.intersects(reroll_r) and skip_r.position.y >= c0.end.y + 10.0 and reroll_r.position.y >= c2.end.y + 10.0, "draft_big_buttons_below_cards_without_overlap")
	_check(lp.grow(-20.0).encloses(skip_r) and lp.grow(-20.0).encloses(reroll_r), "draft_big_buttons_inside_left_panel")
	_check(banish_r.position.y < rp.position.y + 80.0 and banish_r.end.x <= lp.end.x - 24.0 and banish_r.size.x >= 140.0 and banish_r.size.y >= 32.0, "draft_banish_chip_in_header", str(banish_r))
	_check(not banish_r.intersects(c0) and not banish_r.intersects(c2) and not banish_r.intersects(skip_r) and not banish_r.intersects(reroll_r), "draft_banish_chip_clear_of_cards_and_buttons")
	var all_inside: bool = true
	for i in 3:
		if banish_r.intersects(_hud._draft_card_rect(i)):
			all_inside = false
	_check(all_inside, "draft_banish_chip_clear_of_all_cards")

	_check(_hud._draft_portrait_tex() != null, "draft_vesper_portrait_texture_loads")
	_check(_hud.has_method("_draw_draft_roster") and _hud.has_method("_draw_draft_detail") and _hud.has_method("_draw_draft_medallion") and _hud.has_method("_draft_ornate_frame"), "draft_new_draw_helpers_exist")

	# Focus lifecycle: resets on open / close and after reroll (which reopens the draft).
	_hud._draft_focus_index = 2
	_hud.on_draft_opened()
	_check(int(_hud._draft_focus_index) == 0, "draft_focus_resets_on_open")
	_hud._draft_focus_index = 2
	_hud.on_draft_closed()
	_check(int(_hud._draft_focus_index) == 0, "draft_focus_resets_on_close")

	# Fresh draft: direct actions via the new hit rects.
	_open_fresh_draft()
	await process_frame
	_check(bool(_um.draft_active) and _um.draft_options.size() == 3, "draft_opens_with_three_options")
	_check(_hud._draft_reroll_sub(_um).contains("免費") and _hud._draft_reroll_sub(_um).contains("金幣"), "draft_reroll_sub_free_text", _hud._draft_reroll_sub(_um))

	# Banish chip toggles mode without spending a banish.
	var banishes0: int = int(_um.banishes_left)
	_hud._handle_draft_input(_click(banish_r.get_center()))
	_check(bool(_hud._banish_mode) and int(_um.banishes_left) == banishes0, "draft_chip_click_enters_banish_mode")
	_hud._handle_draft_input(_click(banish_r.get_center()))
	_check(not bool(_hud._banish_mode) and int(_um.banishes_left) == banishes0, "draft_chip_click_leaves_banish_mode_without_spend")

	# Reroll button center consumes a free reroll and resets focus to card 1.
	_hud._draft_focus_index = 2
	var free0: int = int(_um.rerolls_free_left)
	_hud._handle_draft_input(_release())
	_hud._handle_draft_input(_click(reroll_r.get_center()))
	_check(int(_um.rerolls_free_left) == free0 - 1 and bool(_um.draft_active) and int(_hud._draft_focus_index) == 0, "draft_reroll_rect_click_rerolls_and_resets_focus", "free=%d" % int(_um.rerolls_free_left))

	# Skip button center closes the draft and applies the skip reward.
	_hud._draft_arm_now_for_test()
	var skips0: int = int(_um.skip_count)
	var gold0: int = int(_um.gold)
	_hud._handle_draft_input(_click(skip_r.get_center()))
	await process_frame
	_check(not bool(_um.draft_active) and int(_um.skip_count) == skips0 + 1 and int(_um.gold) == gold0 + int(Data.SKIP_GOLD), "draft_skip_rect_click_skips", "skips=%d gold=%d" % [int(_um.skip_count), int(_um.gold)])

	# Paid/insufficient reroll subtitle states.
	_um.rerolls_free_left = 0
	_um.rerolls_paid = 1
	_um.gold = 30
	_check(_hud._draft_reroll_sub(_um).contains("30"), "draft_reroll_sub_paid_cost_30", _hud._draft_reroll_sub(_um))
	_um.gold = 0
	_check(_hud._draft_reroll_sub(_um).contains("不足"), "draft_reroll_sub_insufficient_gold", _hud._draft_reroll_sub(_um))

	# Card center click still picks the first option.
	_um.rerolls_free_left = 2
	_um.rerolls_paid = 0
	_um.gold = 0
	_open_fresh_draft()
	await process_frame
	var picks0: int = int(_um.picked_count)
	_hud._handle_draft_input(_click(c0.get_center()))
	await process_frame
	_check(int(_um.picked_count) == picks0 + 1 and not bool(_um.draft_active), "draft_card0_center_click_picks_option")

	print("DRAFT_UI_TEST_RESULT pass=%d fail=%d" % [_pass, _fail])
	_combat.queue_free()
	await process_frame
	quit(1 if _fail > 0 else 0)
