extends SceneTree
## Regression gate: UI key hints removed from HUD copy; pause / settlement prompts are
## clickable pointer+touch actions instead of keyboard-only text.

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


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _mouse_click(pos: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	return ev


func _touch(pos: Vector2) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = pos
	return ev


func _key(kcode: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = kcode
	ev.physical_keycode = kcode
	ev.pressed = true
	return ev


func _run() -> void:
	Engine.time_scale = 1.0
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_hud = _combat.hud
	_combat.set_layout_mode("scroll")
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.set_process(false)
	_combat.player.set_process(false)
	_combat.stage_director.set_director_paused(true)
	await process_frame

	# ---- static UI copy audit: legacy keyboard-description strings removed.
	var src: String = FileAccess.get_file_as_string("res://scripts/combat/hud.gd")
	var bad_ui: Array = [
		"WASD 移動", "空白鍵 新星", "[P]  繼續遊戲", "[R]  重新開始",
		"[R]  再次踏上通道", "[R]  重新點亮提燈", "[T]  鍛造工坊", "[T] 開啟",
		"按 [T] 開啟", "[1]-[6] 或點擊", "關閉 [T]", "進化 [E]", "分裂 [X]",
		"關閉 [G]", "跳過 [S]", "重抽 [R]", "移除 [B]", "取消移除 [B]",
		"[B] / [Esc]", "按 [1] [2] [3]", "點擊卡片或按", "除錯 [F7]",
		"[E] 進化至巔峰", "[X] 分裂", "或按 [1]", "[%d]  開始遊戲",
		"點擊或按 [%d] 選擇", "點擊卡牌或按 [1]", "購買 [",
	]
	var found_bad: Array = []
	for s in bad_ui:
		if src.contains(str(s)):
			found_bad.append(str(s))
	_check(found_bad.is_empty(), "hud_keyboard_hint_strings_removed", "remaining=%s" % str(found_bad))
	_check(src.contains("繼續遊戲") and src.contains("重新開始") and src.contains("再次踏上通道") and src.contains("重新點亮提燈") and src.contains("鍛造工坊"), "pointer_button_labels_present")

	# ---- geometry: pause buttons inside pause panel; settlement buttons inside screen.
	var pause_panel := Rect2(400.0, 236.0, 480.0, 248.0)
	var pr: Rect2 = _hud._pause_resume_rect()
	var prs: Rect2 = _hud._pause_restart_rect()
	_check(pause_panel.encloses(pr) and pause_panel.encloses(prs) and not pr.intersects(prs), "pause_buttons_inside_panel_and_disjoint", "resume=%s restart=%s" % [str(pr), str(prs)])
	var screen := Rect2(0.0, 0.0, 1280.0, 720.0)
	var er: Rect2 = _hud._end_restart_rect()
	var ew: Rect2 = _hud._end_workshop_rect()
	_check(screen.encloses(er) and screen.encloses(ew) and not er.intersects(ew), "settlement_buttons_inside_screen_and_disjoint", "restart=%s workshop=%s" % [str(er), str(ew)])
	_check(er.position.y >= 650.0 and ew.position.y >= 650.0, "settlement_buttons_below_results_panel")
	_check(_hud.has_method("_handle_pause_overlay_input") and _hud.has_method("_handle_end_overlay_input") and _hud.has_method("_is_ui_click_event"), "pointer_action_handlers_exist")

	# ---- pause overlay: P pauses; mouse/touch resume button unpauses; clicks outside ignored.
	_hud._unhandled_input(_key(KEY_P))
	_check(paused, "p_key_still_pauses")
	_hud._unhandled_input(_mouse_click(Vector2(20.0, 20.0)))
	_check(paused, "click_outside_pause_buttons_keeps_paused")
	_hud._unhandled_input(_mouse_click(pr.get_center()))
	_check(not paused, "mouse_resume_button_unpauses")
	_hud._unhandled_input(_key(KEY_P))
	_check(paused, "p_key_pauses_again")
	_hud._unhandled_input(_touch(pr.get_center()))
	_check(not paused, "touch_resume_button_unpauses")
	# Resume-panel click is ignored while playing/unpaused.
	_check(not bool(_hud._handle_pause_overlay_input(_mouse_click(pr.get_center()))), "pause_resume_click_ignored_when_not_paused")

	# ---- settlement overlay: workshop footer button opens workshop via mouse/touch.
	_combat.stage_director.set_director_paused(true)
	_combat.state = "victory"
	_hud._overlay_t = 2.0
	var handled_w: bool = bool(_hud._handle_end_overlay_input(_mouse_click(ew.get_center())))
	_check(handled_w and _hud.workshop_open(), "settlement_workshop_button_click_opens_workshop")
	if _hud.workshop_open():
		_hud.close_workshop()
	_combat.state = "victory"
	_hud._overlay_t = 2.0
	var handled_wt: bool = bool(_hud._handle_end_overlay_input(_touch(ew.get_center())))
	_check(handled_wt and _hud.workshop_open(), "settlement_workshop_button_touch_opens_workshop")
	if _hud.workshop_open():
		_hud.close_workshop()
	_combat.state = "playing"
	_hud._overlay_t = 0.0
	_combat.state = "select"
	_hud._overlay_t = 2.0
	_check(not bool(_hud._handle_end_overlay_input(_mouse_click(ew.get_center()))), "end_buttons_ignored_outside_settlement")
	_combat.state = "playing"

	print("UI_POINTER_CONTROLS_RESULT pass=%d fail=%d" % [_pass, _fail])
	_combat.queue_free()
	await process_frame
	quit(1 if _fail > 0 else 0)
