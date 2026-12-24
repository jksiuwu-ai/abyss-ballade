extends Control
## Pixel-art HUD rendered entirely with immediate draw calls and the original 5x7 pixel font.
## Attached to CombatScene/HUD/HudView. Also owns pause / restart key handling.

const PF = preload("res://scripts/combat/pixel_font.gd")
const Data = preload("res://scripts/combat/combat_data.gd")

const W := 1280.0
const H := 720.0

const C_PANEL := Color("#0d1026")
const C_PANEL_HI := Color("#141938")
const C_BORDER := Color("#3b4675")
const C_BORDER_HI := Color("#5b6aa3")
const C_INK := Color("#05060f")
const C_TEXT := Color("#f4f1e8")
const C_MUTED := Color("#8d97c7")
const C_DIM := Color("#5a648f")
const C_TEAL := Color("#5cf5e6")
const C_TEAL_D := Color("#1b8d98")
const C_GOLD := Color("#ffc857")
const C_GOLD_HI := Color("#ffe9a8")
const C_ORANGE := Color("#ff9a3d")
const C_RED := Color("#ff526d")
const C_LIME := Color("#dfff5a")
const C_PURPLE := Color("#b98cff")
const C_PINK := Color("#ff6bae")
const C_BAR_BG := Color("#171b38")

const KEY_GOLD := Color("#ffd06a")
const KEY_TEXT := Color("#c5cdf2")

# Web-only virtual joysticks: left = movement, right = aim / fire direction.
const JOY_CENTER := Vector2(104.0, 560.0)
const AIM_JOY_CENTER := Vector2(1176.0, 560.0)
const JOY_OUTER_R := 62.0
const JOY_INNER_R := 55.0
const JOY_TRAVEL := 38.0
const JOY_KNOB_R := 24.0
const JOY_HIT_R := 82.0
const JOY_DEADZONE := 0.14

var combat
var camera: Camera3D
var _vignette_mat: ShaderMaterial

var _joystick_enabled: bool = false
var _joy_active: bool = false
var _joy_pointer: int = -1  # -2 = mouse drag, >= 0 = touch index
var _joy_offset: Vector2 = Vector2.ZERO
var _joy_vec: Vector2 = Vector2.ZERO

# Web right virtual joystick (aim / fire direction).
var _aim_joy_active: bool = false
var _aim_joy_pointer: int = -1
var _aim_joy_offset: Vector2 = Vector2.ZERO
var _aim_joy_vec: Vector2 = Vector2.ZERO
var _aim_touch_mode: bool = false
var _aim_last_dir: Vector2 = Vector2.ZERO

var _floats: Array[Dictionary] = []
var _banner: Dictionary = {}
var _hit_flash: float = 0.0
var _t: float = 0.0
var _overlay_t: float = 0.0
var _last_state: String = "playing"
var _low_hp_smooth: float = 0.0
var _banish_mode: bool = false
var _level_flash: float = 0.0
var _reactor_flash: float = 0.0
var _reactor_message: String = ""
var _reactor_message_t: float = 0.0
# Phase 5: workshop modal, pickup feedback pulses
var _workshop_open: bool = false
var _workshop_message: String = ""
var _workshop_message_t: float = 0.0
var _workshop_flash: float = 0.0
var _gold_flash: float = 0.0
var _mat_flash: float = 0.0
var _heal_flash: float = 0.0


func _ready() -> void:
	set_process(true)
	set_process_unhandled_input(true)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The on-screen stick is for the browser build (touch + mouse drag); desktop builds keep A/D.
	_joystick_enabled = OS.has_feature("web")
	var v := get_node_or_null("../Vignette")
	if v != null and v is ColorRect:
		var mat = v.material
		if mat is ShaderMaterial:
			_vignette_mat = mat


func bind(combat_ref, camera_ref: Camera3D) -> void:
	combat = combat_ref
	camera = camera_ref
	_last_state = str(combat.state) if combat != null else "playing"
	_overlay_t = 0.0
	_floats.clear()
	_release_joystick()
	_release_aim_joystick()
	_aim_touch_mode = false
	_aim_last_dir = Vector2.ZERO


# Right-stick aim direction for the web build. Returns a non-zero vector while
# dragging; on touch devices it also holds the last aimed direction after release
# so emulated mouse coordinates don't snap the aim backwards.
func get_aim_vector() -> Vector2:
	if not _joystick_enabled:
		return Vector2.ZERO
	if combat == null or str(combat.state) != "playing" or get_tree().paused:
		return Vector2.ZERO
	if _aim_joy_active and _aim_joy_vec.length() > 0.05:
		return _aim_joy_vec
	if _aim_touch_mode and _aim_last_dir.length() > 0.05:
		return _aim_last_dir
	return Vector2.ZERO


func is_aim_joystick_active() -> bool:
	return _joystick_enabled and _aim_joy_active and _aim_joy_vec.length() > 0.05 and combat != null and str(combat.state) == "playing" and not get_tree().paused


func _release_all_joysticks() -> void:
	_release_joystick()
	_release_aim_joystick()


# 2D movement requested by the web joystick (x = lane, y = depth). Read by Player each frame.
func get_move_vector() -> Vector2:
	if not _joystick_enabled or not _joy_active:
		return Vector2.ZERO
	if combat == null or str(combat.state) != "playing" or get_tree().paused:
		return Vector2.ZERO
	return _joy_vec


func get_joystick_vector() -> Vector2:
	return get_move_vector()


# Kept for compatibility with older tools/tests: horizontal component.
func get_move_axis() -> float:
	return get_move_vector().x


# ---------------------------------------------------------------------------
# Public hooks used by CombatScene
# ---------------------------------------------------------------------------
func add_float_text(world_pos: Vector3, text: String, color: Color, scale: int = 2, duration: float = 0.7) -> void:
	_floats.append({"pos": world_pos, "text": text, "color": color, "scale": scale, "t": 0.0, "dur": duration, "phase": randf() * 6.0})
	if _floats.size() > 48:
		_floats.pop_front()


func show_banner(kicker: String, title: String, subtitle: String, color: Color, duration: float = 2.1, delay: float = 0.0) -> void:
	_banner = {"kicker": kicker, "title": title, "subtitle": subtitle, "color": color, "t": 0.0, "dur": duration, "delay": delay}


func on_player_hurt() -> void:
	_hit_flash = 1.0


func on_game_over() -> void:
	_last_state = "playing"
	_overlay_t = 0.0


func on_victory() -> void:
	_last_state = "playing"
	_overlay_t = 0.0


func reset_for_run() -> void:
	_floats.clear()
	_banner = {}
	_hit_flash = 0.0
	_level_flash = 0.0
	_overlay_t = 0.0
	_banish_mode = false
	_reactor_flash = 0.0
	_reactor_message = ""
	_reactor_message_t = 0.0
	_workshop_open = false
	_workshop_message = ""
	_workshop_message_t = 0.0
	_workshop_flash = 0.0
	_gold_flash = 0.0
	_mat_flash = 0.0
	_heal_flash = 0.0
	_last_state = str(combat.state) if combat != null else "playing"
	_low_hp_smooth = 0.0
	_release_all_joysticks()
	_aim_touch_mode = false
	_aim_last_dir = Vector2.ZERO


func on_reactor_opened() -> void:
	_reactor_flash = 0.0
	_reactor_message = ""
	_reactor_message_t = 0.0
	_release_all_joysticks()


func on_reactor_action(_action: String, text: String) -> void:
	_reactor_message = text
	_reactor_message_t = 2.4
	_reactor_flash = 1.0


func on_reactor_closed() -> void:
	_reactor_message = ""
	_reactor_message_t = 0.0


func on_draft_opened() -> void:
	_banish_mode = false
	_release_all_joysticks()


func on_draft_closed() -> void:
	_banish_mode = false


func on_level_up() -> void:
	_level_flash = 1.0


## Phase 5 pickup feedback: pulses the matching HUD readout when drops are collected.
func on_pickup_feedback(kind: String, _amount: int = 0) -> void:
	match kind:
		"gold":
			_gold_flash = 1.0
		"material":
			_mat_flash = 1.0
		"heal":
			_heal_flash = 1.0


# ---------------------------------------------------------------------------
# Overlay geometry (also used for mouse hit-testing)
# ---------------------------------------------------------------------------
func _char_card_rect(i: int) -> Rect2:
	return Rect2(56.0 + float(i) * 400.0, 136.0, 368.0, 444.0)


func _draft_card_rect(i: int) -> Rect2:
	return Rect2(82.0 + float(i) * 380.0, 158.0, 356.0, 356.0)


func _reroll_rect() -> Rect2:
	return Rect2(308.0, 552.0, 200.0, 42.0)


func _banish_rect() -> Rect2:
	return Rect2(540.0, 552.0, 200.0, 42.0)


func _skip_rect() -> Rect2:
	return Rect2(772.0, 552.0, 200.0, 42.0)


# Phase 4 Fusion Reactor overlay geometry
func _reactor_slot_rect(i: int) -> Rect2:
	var col: int = i % 2
	var row: int = int(i / 2)
	return Rect2(62.0 + float(col) * 200.0, 140.0 + float(row) * 190.0, 184.0, 176.0)


func _reactor_recipe_rect(i: int) -> Rect2:
	return Rect2(498.0, 138.0 + float(i) * 72.0, 724.0, 64.0)


func _reactor_evolve_rect() -> Rect2:
	return Rect2(316.0, 612.0, 200.0, 42.0)


func _reactor_fission_rect() -> Rect2:
	return Rect2(540.0, 612.0, 200.0, 42.0)


func _reactor_close_rect() -> Rect2:
	return Rect2(764.0, 612.0, 200.0, 42.0)


# Phase 5 Workshop overlay + select-screen / settlement geometry
func _workshop_button_rect() -> Rect2:
	# Whole panel in the bottom-right of the character select screen is clickable.
	return Rect2(832.0, 596.0, 392.0, 104.0)


func _workshop_card_rect(i: int) -> Rect2:
	var col_i: int = i % 3
	var row_i: int = int(i / 3)
	return Rect2(49.0 + float(col_i) * 402.0, 112.0 + float(row_i) * 226.0, 380.0, 214.0)


func _workshop_buy_rect(i: int) -> Rect2:
	var r: Rect2 = _workshop_card_rect(i)
	return Rect2(r.position.x + 14.0, r.position.y + r.size.y - 44.0, r.size.x - 28.0, 36.0)


func _workshop_close_rect() -> Rect2:
	return Rect2(540.0, 660.0, 200.0, 40.0)


func _settlement_rect() -> Rect2:
	return Rect2(170.0, 78.0, 940.0, 572.0)


func _wrap_text(text: String, max_chars: int) -> Array:
	var lines: Array = []
	var words: PackedStringArray = text.split(" ", false)
	var cur: String = ""
	for w in words:
		var word: String = str(w)
		if cur == "":
			cur = word
		elif cur.length() + 1 + word.length() <= max_chars:
			cur += " " + word
		else:
			lines.append(cur)
			cur = word
	if cur != "":
		lines.append(cur)
	return lines


func _draw_paragraph(text: String, start: Vector2, max_chars: int, scale: int, color: Color, align: int = 0, line_gap: int = 4) -> float:
	var lines: Array = _wrap_text(text, max_chars)
	var line_h: float = float(PF.GLYPH_H * scale + line_gap)
	var y: float = start.y
	for ln in lines:
		_text(str(ln), Vector2(start.x, y), scale, color, align, Color(0, 0, 0, 0.55))
		y += line_h
	return y


# ---------------------------------------------------------------------------
# Phase 2 overlay input: character select + level-up draft
# ---------------------------------------------------------------------------
func _key_from_event(event: InputEvent) -> int:
	if event is InputEventKey:
		var k: int = event.keycode
		if k == 0:
			k = event.physical_keycode
		return k
	return 0


func _handle_character_select_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = _key_from_event(event)
		if key == KEY_T:
			if open_workshop():
				accept_event()
				return true
		var idx: int = -1
		if key == KEY_1 or key == KEY_KP_1:
			idx = 0
		elif key == KEY_2 or key == KEY_KP_2:
			idx = 1
		elif key == KEY_3 or key == KEY_KP_3:
			idx = 2
		var ids: Array = Data.character_ids()
		if idx >= 0 and idx < ids.size():
			combat.start_run(str(ids[idx]))
			accept_event()
			return true
	elif (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed and (not (event is InputEventMouseButton) or event.button_index == MOUSE_BUTTON_LEFT):
		var press_pos: Vector2 = event.position
		if _workshop_button_rect().has_point(press_pos):
			if open_workshop():
				accept_event()
				return true
		var ids2: Array = Data.character_ids()
		for i in ids2.size():
			if _char_card_rect(i).has_point(press_pos):
				combat.start_run(str(ids2[i]))
				accept_event()
				return true
	return false


# ---------------------------------------------------------------------------
# Phase 5: Forge Workshop (permanent meta upgrades) + F1-F5 debug routing
# ---------------------------------------------------------------------------
func workshop_open() -> bool:
	return _workshop_open


func open_workshop() -> bool:
	if combat == null or combat.profile_manager == null:
		return false
	var st: String = str(combat.state)
	if st != "select" and st != "victory" and st != "game_over":
		return false
	_workshop_open = true
	_workshop_message = ""
	_workshop_message_t = 0.0
	_workshop_flash = 0.0
	_banish_mode = false
	combat._sfx("select", 1.08)
	return true


func close_workshop() -> void:
	if not _workshop_open:
		return
	_workshop_open = false
	_workshop_message = ""
	_workshop_message_t = 0.0
	if combat != null:
		combat._sfx("select", 0.84)


func _workshop_buy(id: String) -> bool:
	if combat == null or combat.profile_manager == null:
		return false
	var pm = combat.profile_manager
	var d: Dictionary = Data.meta_upgrade(id)
	if d.is_empty():
		return false
	var nm: String = str(d.display_name)
	if pm.meta_level(id) >= Data.meta_max_level(id):
		_workshop_message = "%s IS ALREADY AT MAX LEVEL" % nm
		_workshop_message_t = 1.9
		combat._sfx("deny", 1.0)
		return false
	if not pm.buy_meta(id):
		_workshop_message = "NOT ENOUGH SHARDS FOR %s" % nm
		_workshop_message_t = 1.9
		combat._sfx("deny", 1.0)
		return false
	_workshop_message = "%s FORGED TO LV %d  //  SAVED TO PROFILE" % [nm, pm.meta_level(id)]
	_workshop_message_t = 2.6
	_workshop_flash = 1.0
	combat._sfx("buy", 1.0)
	if combat.events != null:
		combat.events.trigger("on_meta_purchased", {"id": id, "level": pm.meta_level(id)})
	return true


func _handle_workshop_input(event: InputEvent) -> bool:
	if combat == null or combat.profile_manager == null:
		return false
	var pm = combat.profile_manager
	var ids: Array = Data.meta_upgrade_ids()
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = _key_from_event(event)
		if key == KEY_T or key == KEY_ESCAPE:
			close_workshop()
			accept_event()
			return true
		var num_keys: Array = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]
		for i in mini(ids.size(), num_keys.size()):
			if key == int(num_keys[i]):
				_workshop_buy(str(ids[i]))
				accept_event()
				return true
		if key == KEY_KP_1 or key == KEY_KP_2 or key == KEY_KP_3 or key == KEY_KP_4 or key == KEY_KP_5 or key == KEY_KP_6:
			var kidx: int = key - KEY_KP_1
			if kidx >= 0 and kidx < ids.size():
				_workshop_buy(str(ids[kidx]))
				accept_event()
				return true
	elif (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed and (not (event is InputEventMouseButton) or event.button_index == MOUSE_BUTTON_LEFT):
		var pos: Vector2 = event.position
		if _workshop_close_rect().has_point(pos):
			close_workshop()
			accept_event()
			return true
		for i in ids.size():
			if _workshop_buy_rect(i).has_point(pos) or _workshop_card_rect(i).has_point(pos):
				_workshop_buy(str(ids[i]))
				accept_event()
				return true
	return false


func _debug_action_for_key(key: int) -> String:
	match key:
		KEY_F1:
			return "debug_level_up"
		KEY_F2:
			return "debug_reactor"
		KEY_F3:
			return "debug_checkpoint"
		KEY_F4:
			return "debug_invincible"
		KEY_F5:
			return "debug_miniboss"
	return ""


func _draft_action_choose_or_banish(index: int) -> void:
	if combat == null or combat.upgrade_manager == null:
		return
	var um = combat.upgrade_manager
	if not um.draft_active:
		return
	if _banish_mode:
		if um.banish_card(index):
			_banish_mode = false
		else:
			combat._sfx("deny", 1.0)
	else:
		_banish_mode = false
		if not um.choose(index):
			combat._sfx("deny", 1.0)


func _draft_action_reroll() -> void:
	if combat == null or combat.upgrade_manager == null:
		return
	_banish_mode = false
	if not combat.upgrade_manager.reroll_draft():
		combat._sfx("deny", 1.0)


func _draft_action_toggle_banish() -> void:
	if combat == null or combat.upgrade_manager == null:
		return
	if not combat.upgrade_manager.can_banish():
		_banish_mode = false
		combat._sfx("deny", 1.0)
		return
	_banish_mode = not _banish_mode
	combat._sfx("select", 1.1 if _banish_mode else 0.8)


func _draft_action_skip() -> void:
	if combat == null or combat.upgrade_manager == null:
		return
	_banish_mode = false
	if not combat.upgrade_manager.skip_draft():
		combat._sfx("deny", 1.0)


func _handle_draft_input(event: InputEvent) -> bool:
	if combat == null or combat.upgrade_manager == null:
		return false
	var um = combat.upgrade_manager
	var count: int = um.draft_options.size()
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = _key_from_event(event)
		if key == KEY_1 or key == KEY_KP_1:
			if count > 0:
				_draft_action_choose_or_banish(0)
			accept_event()
			return true
		elif key == KEY_2 or key == KEY_KP_2:
			if count > 1:
				_draft_action_choose_or_banish(1)
			accept_event()
			return true
		elif key == KEY_3 or key == KEY_KP_3:
			if count > 2:
				_draft_action_choose_or_banish(2)
			accept_event()
			return true
		elif key == KEY_R:
			_draft_action_reroll()
			accept_event()
			return true
		elif key == KEY_B:
			_draft_action_toggle_banish()
			accept_event()
			return true
		elif key == KEY_S:
			_draft_action_skip()
			accept_event()
			return true
		elif key == KEY_ESCAPE and _banish_mode:
			_banish_mode = false
			accept_event()
			return true
	elif (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed and (not (event is InputEventMouseButton) or event.button_index == MOUSE_BUTTON_LEFT):
		var pos: Vector2 = event.position
		if _reroll_rect().has_point(pos):
			_draft_action_reroll()
			accept_event()
			return true
		if _banish_rect().has_point(pos):
			_draft_action_toggle_banish()
			accept_event()
			return true
		if _skip_rect().has_point(pos):
			_draft_action_skip()
			accept_event()
			return true
		for i in count:
			if _draft_card_rect(i).has_point(pos):
				_draft_action_choose_or_banish(i)
				accept_event()
				return true
	return false


# ---------------------------------------------------------------------------
# Input: pause + restart (HUD CanvasLayer runs with PROCESS_MODE_ALWAYS)
# ---------------------------------------------------------------------------
func _reactor_try_fuse(index: int) -> bool:
	if combat == null or combat.fusion_manager == null:
		return false
	var fm = combat.fusion_manager
	var ok: bool = bool(fm.fuse(index))
	if not ok:
		combat._sfx("deny", 1.0)
	return ok


func _reactor_try_evolve() -> bool:
	if combat == null or combat.fusion_manager == null:
		return false
	var fm = combat.fusion_manager
	var ok: bool = bool(fm.evolve_slot_preferred(int(fm.selected_slot)))
	if not ok:
		combat._sfx("deny", 1.0)
	return ok


func _reactor_try_fission() -> bool:
	if combat == null or combat.fusion_manager == null:
		return false
	var fm = combat.fusion_manager
	var ok: bool = bool(fm.fission_slot_preferred(int(fm.selected_slot)))
	if not ok:
		combat._sfx("deny", 1.0)
	return ok


func _handle_reactor_input(event: InputEvent) -> bool:
	if combat == null or combat.fusion_manager == null:
		return false
	var fm = combat.fusion_manager
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = _key_from_event(event)
		if key == KEY_G or key == KEY_ESCAPE:
			fm.close_reactor()
			accept_event()
			return true
		var num_keys: Array = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]
		for i in mini(num_keys.size(), Data.fusion_recipe_count()):
			if key == int(num_keys[i]):
				_reactor_try_fuse(i)
				accept_event()
				return true
		if key == KEY_E:
			_reactor_try_evolve()
			accept_event()
			return true
		if key == KEY_X:
			_reactor_try_fission()
			accept_event()
			return true
	elif (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed and (not (event is InputEventMouseButton) or event.button_index == MOUSE_BUTTON_LEFT):
		var pos: Vector2 = event.position
		if _reactor_close_rect().has_point(pos):
			fm.close_reactor()
			accept_event()
			return true
		if _reactor_evolve_rect().has_point(pos):
			_reactor_try_evolve()
			accept_event()
			return true
		if _reactor_fission_rect().has_point(pos):
			_reactor_try_fission()
			accept_event()
			return true
		for i in Data.fusion_recipe_count():
			if _reactor_recipe_rect(i).has_point(pos):
				_reactor_try_fuse(i)
				accept_event()
				return true
		for i in fm.slot_count():
			if _reactor_slot_rect(i).has_point(pos):
				fm.selected_slot = i
				combat._sfx("select", 1.05)
				accept_event()
				return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if combat == null:
		return
	# Workshop is modal over character select or the end-of-run settlement.
	if _workshop_open:
		var wst: String = str(combat.state)
		if wst == "select" or wst == "victory" or wst == "game_over":
			_handle_workshop_input(event)
			return
		_workshop_open = false
	# Character select owns all input while active (pause / restart ignored).
	if str(combat.state) == "select":
		_handle_character_select_input(event)
		return
	# Fusion Reactor modal owns all input while open.
	if combat.fusion_manager != null and bool(combat.fusion_manager.reactor_open):
		_handle_reactor_input(event)
		return
	# Level-up draft owns all input while active.
	if combat.upgrade_manager != null and bool(combat.upgrade_manager.draft_active):
		_handle_draft_input(event)
		return
	if _joystick_enabled and _handle_joystick_pointer(event):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.keycode
		if key == 0:
			key = event.physical_keycode
		# F1-F5 debug actions (only mid-run, unpaused, and outside other modals).
		var dbg_action: String = _debug_action_for_key(key)
		if dbg_action != "" and str(combat.state) == "playing" and not get_tree().paused:
			if bool(combat.handle_debug_action(dbg_action)):
				accept_event()
				return
		# [T] workshop from the settlement screen.
		if key == KEY_T and (str(combat.state) == "victory" or str(combat.state) == "game_over"):
			if open_workshop():
				accept_event()
				return
		if key == KEY_G and not get_tree().paused and str(combat.state) == "playing":
			if combat.fusion_manager != null and combat.fusion_manager.open_reactor():
				accept_event()
				return
		if key == KEY_P or key == KEY_ESCAPE:
			if str(combat.state) == "playing":
				get_tree().paused = not get_tree().paused
				_hit_flash = 0.0
				accept_event()
		elif key == KEY_R:
			if get_tree().paused or str(combat.state) != "playing":
				get_tree().paused = false
				combat.restart_run()
				accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_all_joysticks()


# ---------------------------------------------------------------------------
# Web virtual joystick input (touch + mouse drag, multi-touch safe)
# ---------------------------------------------------------------------------
func _is_on_joystick(pos: Vector2) -> bool:
	return pos.distance_to(JOY_CENTER) <= JOY_HIT_R


func _begin_joystick(pointer_id: int, pos: Vector2) -> void:
	_joy_active = true
	_joy_pointer = pointer_id
	_drag_joystick(pos)


func _drag_joystick(pos: Vector2) -> void:
	var d: Vector2 = pos - JOY_CENTER
	var l: float = d.length()
	if l > JOY_TRAVEL:
		d = d * (JOY_TRAVEL / l)
	_joy_offset = d
	var n: float = d.length() / JOY_TRAVEL
	if n < JOY_DEADZONE:
		_joy_vec = Vector2.ZERO
	else:
		_joy_vec = d / JOY_TRAVEL * clampf((n - JOY_DEADZONE) / (n * (1.0 - JOY_DEADZONE)), 0.0, 1.0)
		if _joy_vec.length() > 1.0:
			_joy_vec = _joy_vec.normalized()


func _release_joystick() -> void:
	_joy_active = false
	_joy_pointer = -1
	_joy_offset = Vector2.ZERO
	_joy_vec = Vector2.ZERO


func _is_on_aim_joystick(pos: Vector2) -> bool:
	return pos.distance_to(AIM_JOY_CENTER) <= JOY_HIT_R


func _begin_aim_joystick(pointer_id: int, pos: Vector2) -> void:
	_aim_joy_active = true
	_aim_joy_pointer = pointer_id
	# Touch aims stay locked after release (no mouse cursor on phones); mouse drags
	# fall back to normal cursor aim once released.
	_aim_touch_mode = pointer_id >= 0
	_drag_aim_joystick(pos)


func _drag_aim_joystick(pos: Vector2) -> void:
	var d: Vector2 = pos - AIM_JOY_CENTER
	var l: float = d.length()
	if l > JOY_TRAVEL:
		d = d * (JOY_TRAVEL / l)
	_aim_joy_offset = d
	var n: float = d.length() / JOY_TRAVEL
	if n < JOY_DEADZONE:
		_aim_joy_vec = Vector2.ZERO
	else:
		_aim_joy_vec = d / JOY_TRAVEL * clampf((n - JOY_DEADZONE) / (n * (1.0 - JOY_DEADZONE)), 0.0, 1.0)
		if _aim_joy_vec.length() > 0.08:
			_aim_last_dir = _aim_joy_vec.normalized()


func _release_aim_joystick() -> void:
	_aim_joy_active = false
	_aim_joy_pointer = -1
	_aim_joy_offset = Vector2.ZERO
	_aim_joy_vec = Vector2.ZERO


func _handle_joystick_pointer(event: InputEvent) -> bool:
	if str(combat.state) != "playing" or get_tree().paused:
		if _joy_active or _aim_joy_active:
			_release_all_joysticks()
		return false
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if not _joy_active and _is_on_joystick(st.position):
				_begin_joystick(st.index, st.position)
				get_viewport().set_input_as_handled()
				return true
			if not _aim_joy_active and _is_on_aim_joystick(st.position):
				_begin_aim_joystick(st.index, st.position)
				get_viewport().set_input_as_handled()
				return true
		elif _joy_active and _joy_pointer == st.index:
			_release_joystick()
			get_viewport().set_input_as_handled()
			return true
		elif _aim_joy_active and _aim_joy_pointer == st.index:
			_release_aim_joystick()
			get_viewport().set_input_as_handled()
			return true
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _joy_active and _joy_pointer == sd.index:
			_drag_joystick(sd.position)
			get_viewport().set_input_as_handled()
			return true
		if _aim_joy_active and _aim_joy_pointer == sd.index:
			_drag_aim_joystick(sd.position)
			get_viewport().set_input_as_handled()
			return true
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not _joy_active and not _aim_joy_active:
					if _is_on_joystick(mb.position):
						_begin_joystick(-2, mb.position)
						get_viewport().set_input_as_handled()
						return true
					if _is_on_aim_joystick(mb.position):
						_begin_aim_joystick(-2, mb.position)
						get_viewport().set_input_as_handled()
						return true
			elif _joy_active and _joy_pointer == -2:
				_release_joystick()
				get_viewport().set_input_as_handled()
				return true
			elif _aim_joy_active and _aim_joy_pointer == -2:
				_release_aim_joystick()
				get_viewport().set_input_as_handled()
				return true
	elif event is InputEventMouseMotion:
		if _joy_active and _joy_pointer == -2:
			_drag_joystick((event as InputEventMouseMotion).position)
			get_viewport().set_input_as_handled()
			return true
		if _aim_joy_active and _aim_joy_pointer == -2:
			_drag_aim_joystick((event as InputEventMouseMotion).position)
			get_viewport().set_input_as_handled()
			return true
	return false


func _process(delta: float) -> void:
	_t += delta
	if combat == null:
		return
	var paused: bool = get_tree().paused
	if (_joy_active or _aim_joy_active) and (paused or str(combat.state) != "playing"):
		_release_all_joysticks()
	if not paused:
		# floats
		for i in range(_floats.size() - 1, -1, -1):
			_floats[i].t = float(_floats[i].t) + delta
			if float(_floats[i].t) >= float(_floats[i].dur):
				_floats.remove_at(i)
		# banner
		if not _banner.is_empty():
			if float(_banner.delay) > 0.0:
				_banner.delay = float(_banner.delay) - delta
			else:
				_banner.t = float(_banner.t) + delta
				if float(_banner.t) >= float(_banner.dur):
					_banner = {}
		_hit_flash = max(0.0, _hit_flash - delta * 2.6)
		# state transition for the end-of-run overlay
		var st: String = str(combat.state)
		if st != _last_state:
			_last_state = st
			_overlay_t = 0.0
		if st != "playing":
			_overlay_t += delta
	# smooth low-health warning level
	var target_low: float = 0.0
	if combat.player != null and str(combat.state) == "playing" and bool(combat.player.alive):
		var ratio: float = float(combat.player.hp) / float(combat.player.max_hp)
		if ratio < 0.36:
			target_low = clampf((0.36 - ratio) / 0.36, 0.0, 1.0)
	_low_hp_smooth = lerpf(_low_hp_smooth, target_low, 1.0 - exp(-6.0 * delta))
	_level_flash = maxf(0.0, _level_flash - delta * 1.8)
	_reactor_flash = maxf(0.0, _reactor_flash - delta * 1.7)
	if _reactor_message_t > 0.0:
		_reactor_message_t = maxf(0.0, _reactor_message_t - delta)
		if _reactor_message_t <= 0.0:
			_reactor_message = ""
	# Phase 5: pickup pulses, workshop feedback
	_gold_flash = maxf(0.0, _gold_flash - delta * 2.4)
	_mat_flash = maxf(0.0, _mat_flash - delta * 2.4)
	_heal_flash = maxf(0.0, _heal_flash - delta * 2.2)
	_workshop_flash = maxf(0.0, _workshop_flash - delta * 1.8)
	if _workshop_message_t > 0.0:
		_workshop_message_t = maxf(0.0, _workshop_message_t - delta)
		if _workshop_message_t <= 0.0:
			_workshop_message = ""
	if _vignette_mat != null:
		_vignette_mat.set_shader_parameter("hit_flash", _hit_flash)
		_vignette_mat.set_shader_parameter("low_hp", _low_hp_smooth)
		_vignette_mat.set_shader_parameter("pulse", 0.5 + 0.5 * sin(_t * 5.5))
	queue_redraw()


# ---------------------------------------------------------------------------
# Draw helpers
# ---------------------------------------------------------------------------
func _fade(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * clampf(a, 0.0, 1.0))


func _cut_points(r: Rect2, cut: float) -> PackedVector2Array:
	var x0: float = r.position.x
	var y0: float = r.position.y
	var x1: float = r.position.x + r.size.x
	var y1: float = r.position.y + r.size.y
	return PackedVector2Array([
		Vector2(x0 + cut, y0), Vector2(x1 - cut, y0), Vector2(x1, y0 + cut), Vector2(x1, y1 - cut),
		Vector2(x1 - cut, y1), Vector2(x0 + cut, y1), Vector2(x0, y1 - cut), Vector2(x0, y0 + cut),
	])


func _cut_rect(r: Rect2, cut: float, color: Color) -> void:
	if color.a <= 0.001:
		return
	draw_colored_polygon(_cut_points(r, cut), color)


func _panel(r: Rect2, border: Color = C_BORDER, fill: Color = C_PANEL, cut: float = 5.0, accent: Color = Color(0, 0, 0, 0), alpha: float = 1.0) -> void:
	_cut_rect(Rect2(r.position.x + 3.0, r.position.y + 4.0, r.size.x, r.size.y), cut, Color(0, 0, 0, 0.38 * alpha))
	_cut_rect(r, cut, _fade(border, alpha))
	_cut_rect(r.grow(-2.0), maxf(cut - 1.0, 1.0), _fade(fill, 0.94 * alpha))
	# subtle top bevel line
	draw_rect(Rect2(r.position.x + cut + 2.0, r.position.y + 2.0, r.size.x - cut * 2.0 - 4.0, 1.0), _fade(Color(1, 1, 1, 0.09), alpha))
	# little corner rivets in the border colour
	draw_rect(Rect2(r.position.x + 2.0, r.position.y + cut + 1.0, 2.0, 3.0), _fade(C_BORDER_HI, alpha))
	draw_rect(Rect2(r.position.x + r.size.x - 4.0, r.position.y + r.size.y - cut - 4.0, 2.0, 3.0), _fade(C_BORDER_HI, alpha))
	if accent.a > 0.0:
		draw_rect(Rect2(r.position.x + 2.0, r.position.y + cut + 2.0, 3.0, r.size.y - cut * 2.0 - 4.0), _fade(accent, alpha))


func _bar(r: Rect2, ratio: float, color: Color, segments: int = 0, alpha: float = 1.0, bg: Color = C_BAR_BG, border: Color = C_INK) -> void:
	var rr: float = clampf(ratio, 0.0, 1.0)
	draw_rect(r, _fade(border, alpha))
	var inner := r.grow(-1.0)
	draw_rect(inner, _fade(bg, alpha))
	var w: float = floor(inner.size.x * rr)
	if w > 0.0:
		var fill_r := Rect2(inner.position.x, inner.position.y, w, inner.size.y)
		draw_rect(fill_r, _fade(color, alpha))
		draw_rect(Rect2(fill_r.position.x, fill_r.position.y, w, 1.0), _fade(color.lightened(0.35), alpha))
		draw_rect(Rect2(fill_r.position.x, fill_r.position.y + fill_r.size.y - 1.0, w, 1.0), _fade(color.darkened(0.3), alpha))
	if segments > 1:
		for i in range(1, segments):
			var sx: float = inner.position.x + round(inner.size.x * float(i) / float(segments))
			draw_rect(Rect2(sx, inner.position.y, 1.0, inner.size.y), _fade(C_INK, alpha * 0.6))


func _text(text: String, pos: Vector2, scale: int, color: Color, align: int = 0, shadow: Color = Color(0, 0, 0, 0.55), outline: bool = false) -> void:
	PF.draw_text(self, text, pos, scale, color, align, shadow, outline)


func _draw_bitmap(rows: Array, pos: Vector2, px: float, colors: Dictionary, alpha: float = 1.0) -> void:
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var ch: String = row[x]
			if colors.has(ch):
				var c: Color = colors[ch]
				draw_rect(Rect2(pos.x + x * px, pos.y + y * px, px, px), _fade(c, alpha))


func _draw_sigil(pos: Vector2, px: float, alpha: float = 1.0) -> void:
	var rows := [
		"....o....",
		"...ogo...",
		"..ogggo..",
		".oggwggo.",
		"oggwwwggo",
		".oggwggo.",
		"..ogggo..",
		"...ogo...",
		"....o....",
	]
	var colors := {
		"o": Color("#e2a53c"), "g": Color("#23acb5"), "w": Color("#e9fffb"),
	}
	# dark backing plate + drop shadow for readability
	draw_rect(Rect2(pos.x + 2, pos.y + 3, px * 9, px * 9), Color(0, 0, 0, 0.35 * alpha))
	_draw_bitmap(rows, pos, px, colors, alpha)
	# tiny bright cap
	draw_rect(Rect2(pos.x + 4 * px, pos.y, px, px), _fade(C_GOLD_HI, alpha))


func _orb_palette(color: Color, dim: bool = false) -> Dictionary:
	var d: Color = color.darkened(0.55)
	var b: Color = color
	var l: Color = color.lightened(0.28)
	var w: Color = color.lightened(0.82).lerp(Color.WHITE, 0.35)
	if dim:
		var dull := Color(0.2, 0.22, 0.4)
		d = d.lerp(dull, 0.45)
		b = b.lerp(dull, 0.55)
		l = l.lerp(dull, 0.6)
		w = w.lerp(dull, 0.65)
	return {"d": d, "b": b, "l": l, "w": w}


func _draw_orb_icon(pos: Vector2, px: float, color: Color, dim: bool = false, alpha: float = 1.0) -> void:
	var rows := [
		"...ddd...",
		"..dllld..",
		".dlwwlld.",
		".dlwllld.",
		"dlllllbbd",
		"dlllllbbd",
		".dlllbbd.",
		"..dbbbd..",
		"...ddd...",
	]
	_draw_bitmap(rows, pos, px, _orb_palette(color, dim), alpha)


func _draw_small_diamond(center: Vector2, size: float, color: Color) -> void:
	var pts := PackedVector2Array([
		Vector2(center.x, center.y - size), Vector2(center.x + size, center.y),
		Vector2(center.x, center.y + size), Vector2(center.x - size, center.y),
	])
	draw_colored_polygon(pts, color)


func _fmt_time(sec: float) -> String:
	var s: int = int(sec)
	return "%02d:%02d" % [s / 60, s % 60]


# ---------------------------------------------------------------------------
# Web joystick paint: chunky 4px pixel discs, original rune-stick styling
# ---------------------------------------------------------------------------
func _pixel_disc(center: Vector2, radius: float, color: Color, step: float = 4.0) -> void:
	if color.a <= 0.001 or radius <= 0.0:
		return
	var n: int = int(floor(radius / step))
	var r2: float = radius * radius
	for iy in range(-n, n + 1):
		var py: float = float(iy) * step
		var rem: float = r2 - py * py
		if rem <= 0.0:
			continue
		var hw: float = floorf(sqrt(rem) / step) * step
		if hw <= 0.0:
			continue
		draw_rect(Rect2(center.x - hw, center.y + py - step * 0.5, hw * 2.0, step), color)


func _draw_chevron(center: Vector2, dir: float, color: Color) -> void:
	if color.a <= 0.001:
		return
	for i in 3:
		var h: float = 20.0 - float(i) * 8.0
		var dx: float = (float(i) * 4.0) if dir > 0.0 else (-4.0 - float(i) * 4.0)
		draw_rect(Rect2(center.x + dx, center.y - h * 0.5, 4.0, h), color)


func _draw_joystick() -> void:
	if not _joystick_enabled or combat == null:
		return
	var playing: bool = str(combat.state) == "playing" and not get_tree().paused
	var a: float = 1.0 if playing else 0.45
	var c: Vector2 = JOY_CENTER

	# left / right directional chevrons just outside the base ring
	var idle_pulse: float = 0.5 + 0.5 * sin(_t * 3.4)
	var hint_boost: float = 1.0 if _joy_active else 0.5 + 0.3 * idle_pulse
	var moving_left: bool = _joy_active and _joy_vec.x < -0.05
	var moving_right: bool = _joy_active and _joy_vec.x > 0.05
	var moving_up: bool = _joy_active and _joy_vec.y < -0.05
	var moving_down: bool = _joy_active and _joy_vec.y > 0.05
	var lcol: Color = C_TEAL.lightened(0.3) if moving_left else _fade(C_GOLD, hint_boost * a)
	var rcol: Color = C_TEAL.lightened(0.3) if moving_right else _fade(C_GOLD, hint_boost * a)
	_draw_chevron(c + Vector2(-68.0, 0.0), -1.0, lcol)
	_draw_chevron(c + Vector2(68.0, 0.0), 1.0, rcol)
	# compact up/down arrows inside the ring (the Warden now roams the lower zone in 2D)
	var ucol: Color = C_TEAL.lightened(0.3) if moving_up else _fade(C_BORDER_HI, 0.95 * a)
	var dcol: Color = C_TEAL.lightened(0.3) if moving_down else _fade(C_BORDER_HI, 0.95 * a)
	draw_rect(Rect2(c.x - 2.0, c.y - 43.0, 4.0, 4.0), ucol)
	draw_rect(Rect2(c.x - 6.0, c.y - 39.0, 12.0, 3.0), ucol)
	draw_rect(Rect2(c.x - 2.0, c.y + 39.0, 4.0, 4.0), dcol)
	draw_rect(Rect2(c.x - 6.0, c.y + 36.0, 12.0, 3.0), dcol)

	# shadow + pixelated rune base
	_pixel_disc(c + Vector2(3.0, 4.0), JOY_OUTER_R, Color(0.0, 0.0, 0.0, 0.38 * a))
	_pixel_disc(c, JOY_OUTER_R, _fade(C_GOLD if _joy_active else C_BORDER_HI, a))
	_pixel_disc(c, JOY_INNER_R, _fade(Color("#0b0f25"), 0.94 * a))
	_pixel_disc(c, JOY_INNER_R - 8.0, _fade(Color("#111834"), 0.88 * a))
	# cardinal guide ticks (2D analog movement)
	var ticks: Array[Vector2] = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]
	for dir in ticks:
		var lit: bool = (dir.x < 0.0 and moving_left) or (dir.x > 0.0 and moving_right) or (dir.y < 0.0 and moving_up) or (dir.y > 0.0 and moving_down)
		var tc: Color = _fade(C_TEAL, 0.85 * a) if lit else _fade(C_BORDER_HI, 0.6 * a)
		draw_rect(Rect2(c.x + dir.x * 44.0 - 2.0, c.y + dir.y * 44.0 - 2.0, 4.0, 4.0), tc)

	# snap the knob to a 2px grid so its pixel discs stay crisp while dragging
	var kc: Vector2 = c + Vector2(round(_joy_offset.x * 0.5) * 2.0, round(_joy_offset.y * 0.5) * 2.0)
	_pixel_disc(kc + Vector2(2.0, 3.0), JOY_KNOB_R, Color(0.0, 0.0, 0.0, 0.42 * a))
	_pixel_disc(kc, JOY_KNOB_R, _fade(C_GOLD if _joy_active else C_BORDER_HI, a))
	_pixel_disc(kc, JOY_KNOB_R - 4.0, _fade(Color("#1b8d98") if _joy_active else Color("#1d3358"), a))
	_pixel_disc(kc, JOY_KNOB_R - 9.0, _fade(Color("#27aab0") if _joy_active else Color("#22436b"), a))
	# chunky top-left highlight pixels
	draw_rect(Rect2(kc.x - 13.0, kc.y - 15.0, 12.0, 4.0), _fade(C_TEAL.lightened(0.35), 0.55 * a))
	draw_rect(Rect2(kc.x - 15.0, kc.y - 11.0, 4.0, 8.0), _fade(C_TEAL.lightened(0.35), 0.45 * a))
	# diamond sigil on the knob
	_draw_small_diamond(kc, 8.0, _fade(C_GOLD_HI if _joy_active else C_TEAL, a))
	_draw_small_diamond(kc, 3.0, _fade(Color("#5a3b12") if _joy_active else C_INK, a * 0.9))

	# caption
	_text("MOVE", Vector2(c.x, 625.0), 1, _fade(C_GOLD_HI if _joy_active else C_MUTED, (1.0 if _joy_active else 0.85) * a), 1, Color(0.0, 0.0, 0.0, 0.6 * a))


func _draw_aim_joystick() -> void:
	if not _joystick_enabled or combat == null:
		return
	var playing: bool = str(combat.state) == "playing" and not get_tree().paused
	var a: float = 1.0 if playing else 0.45
	var c: Vector2 = AIM_JOY_CENTER
	var active_here: bool = _aim_joy_active and _aim_joy_vec.length() > 0.05
	var idle_pulse: float = 0.5 + 0.5 * sin(_t * 3.1 + 1.2)
	var hint_boost: float = 1.0 if active_here else 0.5 + 0.3 * idle_pulse
	var aiming_left: bool = active_here and _aim_joy_vec.x < -0.05
	var aiming_right: bool = active_here and _aim_joy_vec.x > 0.05
	var aiming_up: bool = active_here and _aim_joy_vec.y < -0.05
	var aiming_down: bool = active_here and _aim_joy_vec.y > 0.05
	var lcol: Color = C_ORANGE.lightened(0.3) if aiming_left else _fade(C_GOLD, hint_boost * a)
	var rcol: Color = C_ORANGE.lightened(0.3) if aiming_right else _fade(C_GOLD, hint_boost * a)
	_draw_chevron(c + Vector2(-68.0, 0.0), -1.0, lcol)
	_draw_chevron(c + Vector2(68.0, 0.0), 1.0, rcol)
	var ucol: Color = C_ORANGE.lightened(0.3) if aiming_up else _fade(C_BORDER_HI, 0.95 * a)
	var dcol: Color = C_ORANGE.lightened(0.3) if aiming_down else _fade(C_BORDER_HI, 0.95 * a)
	draw_rect(Rect2(c.x - 2.0, c.y - 43.0, 4.0, 4.0), ucol)
	draw_rect(Rect2(c.x - 6.0, c.y - 39.0, 12.0, 3.0), ucol)
	draw_rect(Rect2(c.x - 2.0, c.y + 39.0, 4.0, 4.0), dcol)
	draw_rect(Rect2(c.x - 6.0, c.y + 36.0, 12.0, 3.0), dcol)

	# shadow + pixelated rune base (warm rim distinguishes aim from movement)
	_pixel_disc(c + Vector2(3.0, 4.0), JOY_OUTER_R, Color(0.0, 0.0, 0.0, 0.38 * a))
	_pixel_disc(c, JOY_OUTER_R, _fade(C_GOLD_HI if active_here else C_BORDER_HI, a))
	_pixel_disc(c, JOY_INNER_R, _fade(Color("#140f24"), 0.94 * a))
	_pixel_disc(c, JOY_INNER_R - 8.0, _fade(Color("#1a1533"), 0.88 * a))
	# cardinal guide ticks (4-way aim)
	var ticks: Array[Vector2] = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]
	for dir in ticks:
		var lit: bool = (dir.x < 0.0 and aiming_left) or (dir.x > 0.0 and aiming_right) or (dir.y < 0.0 and aiming_up) or (dir.y > 0.0 and aiming_down)
		var tc: Color = _fade(C_ORANGE.lightened(0.2), 0.9 * a) if lit else _fade(C_BORDER_HI, 0.6 * a)
		draw_rect(Rect2(c.x + dir.x * 44.0 - 2.0, c.y + dir.y * 44.0 - 2.0, 4.0, 4.0), tc)
	# tiny reticule marks at center
	draw_rect(Rect2(c.x - 10.0, c.y - 1.0, 20.0, 2.0), _fade(C_ORANGE.darkened(0.25), 0.7 * a))
	draw_rect(Rect2(c.x - 1.0, c.y - 10.0, 2.0, 20.0), _fade(C_ORANGE.darkened(0.25), 0.7 * a))
	draw_rect(Rect2(c.x - 3.0, c.y - 3.0, 6.0, 6.0), _fade(C_GOLD_HI if active_here else C_ORANGE, (0.95 if active_here else 0.7) * a))

	# knob
	var kc: Vector2 = c + Vector2(round(_aim_joy_offset.x * 0.5) * 2.0, round(_aim_joy_offset.y * 0.5) * 2.0)
	_pixel_disc(kc + Vector2(2.0, 3.0), JOY_KNOB_R, Color(0.0, 0.0, 0.0, 0.42 * a))
	_pixel_disc(kc, JOY_KNOB_R, _fade(C_GOLD_HI if active_here else C_BORDER_HI, a))
	_pixel_disc(kc, JOY_KNOB_R - 4.0, _fade(Color("#a64b22") if active_here else Color("#3a2438"), a))
	_pixel_disc(kc, JOY_KNOB_R - 9.0, _fade(Color("#ff9a3d") if active_here else Color("#4a3048"), a))
	draw_rect(Rect2(kc.x - 13.0, kc.y - 15.0, 12.0, 4.0), _fade(Color("#ffd9a8"), 0.55 * a))
	draw_rect(Rect2(kc.x - 15.0, kc.y - 11.0, 4.0, 8.0), _fade(Color("#ffd9a8"), 0.45 * a))
	_draw_small_diamond(kc, 8.0, _fade(C_GOLD_HI if active_here else C_TEAL, a))
	_draw_small_diamond(kc, 3.0, _fade(Color("#4f250f") if active_here else C_INK, a * 0.9))

	# caption
	_text("AIM / FIRE", Vector2(c.x, 625.0), 1, _fade(C_GOLD_HI if active_here else C_ORANGE.lightened(0.15), (1.0 if active_here else 0.9) * a), 1, Color(0.0, 0.0, 0.0, 0.6 * a))


# ---------------------------------------------------------------------------
# Main paint pass
# ---------------------------------------------------------------------------
func _draw() -> void:
	if combat == null or camera == null:
		return
	if str(combat.state) == "select":
		_draw_character_select()
		if _workshop_open:
			_draw_workshop_overlay()
		return
	_draw_aim_preview()
	_draw_enemy_bars()
	_draw_floats()
	_draw_top_hud()
	_draw_bottom_hud()
	_draw_passive_panel()
	_draw_joystick()
	_draw_aim_joystick()
	_draw_banner()

	var reactor_open: bool = combat.fusion_manager != null and bool(combat.fusion_manager.reactor_open)
	var draft_open: bool = combat.upgrade_manager != null and bool(combat.upgrade_manager.draft_active)
	if reactor_open:
		_draw_reactor_overlay()
	elif draft_open:
		_draw_draft_overlay()
	elif get_tree().paused:
		_draw_pause_overlay()
	elif str(combat.state) != "playing":
		_draw_end_overlay()
	# Workshop opened from the settlement screen sits on top of the settlement.
	if _workshop_open and str(combat.state) != "select":
		_draw_workshop_overlay()


## Dashed aim preview: first segment + one wall/top bounce segment, driven by BallPool.
func _draw_aim_preview() -> void:
	if combat == null or camera == null:
		return
	if str(combat.state) != "playing" or combat.player == null or not bool(combat.player.alive):
		return
	var pts: PackedVector2Array = combat.player.get_aim_preview_points()
	if pts.size() < 2:
		return
	var screen_pts: Array[Vector2] = []
	for p in pts:
		screen_pts.append(camera.unproject_position(Vector3(p.x, 0.07, p.y)))
	for i in range(screen_pts.size() - 1):
		var a: Vector2 = screen_pts[i]
		var b: Vector2 = screen_pts[i + 1]
		var length: float = a.distance_to(b)
		if length < 3.0:
			continue
		var col: Color = C_GOLD if i == 0 else C_TEAL
		var alpha: float = 0.95 if i == 0 else 0.72
		var dir: Vector2 = (b - a) / length
		var t: float = 0.0
		var dash: float = 11.0
		var gap: float = 8.0
		while t < length:
			var t2: float = minf(length, t + dash)
			draw_line(a + dir * t, a + dir * t2, Color(col.r, col.g, col.b, alpha), 2.0)
			t += dash + gap
		draw_rect(Rect2(round(b.x) - 2.0, round(b.y) - 2.0, 4.0, 4.0), Color(col.r, col.g, col.b, alpha))
	# bounce point rune diamond
	for i in range(1, screen_pts.size() - 1):
		var c: Vector2 = screen_pts[i]
		draw_rect(Rect2(round(c.x) - 5.0, round(c.y) - 5.0, 10.0, 10.0), Color(0.03, 0.03, 0.08, 0.75))
		_draw_small_diamond(c, 4.5, C_GOLD_HI)
		_draw_small_diamond(c, 1.8, C_INK)


func _draw_enemy_bars() -> void:
	var placed: Array[Rect2] = []
	for e in combat.enemies:
		if e == null or not is_instance_valid(e) or e.is_dead or e.is_boss:
			continue
		var wp := Vector3(float(e.position.x), float(e.bar_height) + 0.28, float(e.position.z))
		if camera.is_position_behind(wp):
			continue
		var sp: Vector2 = camera.unproject_position(wp)
		var bw: float = clampf(float(e.radius) * 46.0, 22.0, 54.0)
		var x: float = round(sp.x - bw * 0.5)
		var y: float = round(sp.y - 9.0)
		# de-clutter: nudge bars upward when several enemies bunch together
		var cell := Rect2(x - 2.0, y - 2.0, bw + 4.0, 9.0)
		var tries: int = 0
		while tries < 4:
			var hit: bool = false
			for r in placed:
				if cell.intersects(r):
					hit = true
					break
			if not hit:
				break
			y -= 9.0
			cell.position.y = y - 2.0
			tries += 1
		placed.append(cell)
		# backing shadow
		draw_rect(Rect2(x - 2.0, y - 2.0, bw + 4.0, 9.0), Color(0.02, 0.02, 0.07, 0.75))
		draw_rect(Rect2(x - 1.0, y - 1.0, bw + 2.0, 7.0), Color("#11142c"))
		var ratio: float = clampf(float(e.hp) / float(e.max_hp), 0.0, 1.0)
		var frozen_now: bool = bool(e.is_frozen())
		var col: Color = Color("#9beeff") if frozen_now else (C_TEAL if bool(e.is_slowed()) else e.bar_color)
		var fw: float = floor((bw) * ratio)
		if fw > 0.0:
			draw_rect(Rect2(x, y, fw, 5.0), col)
			draw_rect(Rect2(x, y, fw, 1.0), col.lightened(0.35))
			draw_rect(Rect2(x, y + 4.0, fw, 1.0), col.darkened(0.3))
		# 25% notches
		for i in range(1, 4):
			draw_rect(Rect2(x + floor(bw * float(i) / 4.0), y, 1.0, 5.0), Color(0.02, 0.02, 0.07, 0.55))
		if frozen_now:
			# icy frame around a frozen foe's health bar
			draw_rect(Rect2(x - 2.0, y - 2.0, bw + 4.0, 2.0), Color("#bdf5ff"))
			draw_rect(Rect2(x - 2.0, y + 5.0, bw + 4.0, 2.0), Color("#8fefff"))
			draw_rect(Rect2(x - 2.0, y - 2.0, 2.0, 9.0), Color("#8fefff"))
			draw_rect(Rect2(x + bw, y - 2.0, 2.0, 9.0), Color("#8fefff"))
		elif bool(e.is_slowed()):
			# frosty tick at the right of the bar
			draw_rect(Rect2(x + bw + 3.0, y + 1.0, 3.0, 3.0), Color("#8fefff"))
		# status pips: bleed (red), burn (orange), venom (violet)
		var pip_x: float = x + bw + 8.0
		for st in e.status_list():
			var sid: String = str(st.get("id", ""))
			if sid == "bleed":
				draw_rect(Rect2(pip_x, y + 1.0, 4.0, 4.0), Color("#ff6b7a"))
			elif sid == "burn":
				draw_rect(Rect2(pip_x, y + 1.0, 4.0, 4.0), Color("#ff9a3d"))
			elif sid == "venom":
				draw_rect(Rect2(pip_x, y + 1.0, 4.0, 4.0), Color("#b95cff"))
			else:
				continue
			pip_x += 6.0
		if float(e.windup_left) > 0.0:
			# warning chevron above an enemy winding up an attack
			var pulse: float = 0.6 + 0.4 * sin(_t * 26.0)
			_text("!", Vector2(sp.x, y - 17.0), 2, Color(1.0, 0.42 + 0.25 * pulse, 0.35, 1.0), 1, Color(0.1, 0.01, 0.02, 0.9))


func _draw_floats() -> void:
	for f in _floats:
		var wp: Vector3 = f.pos
		if camera.is_position_behind(wp):
			continue
		var sp: Vector2 = camera.unproject_position(wp)
		var t: float = float(f.t)
		var dur: float = float(f.dur)
		var e: float = clampf(t / dur, 0.0, 1.0)
		var alpha: float = 1.0
		if e > 0.62:
			alpha = clampf((1.0 - e) / 0.38, 0.0, 1.0)
		var sc: int = int(f.scale)
		if e < 0.16 and sc < 3:
			sc += 1
		var col: Color = _fade(f.color, alpha)
		var y: float = round(sp.y - 18.0 - 42.0 * (1.0 - pow(1.0 - e, 2.2)))
		_text(str(f.text), Vector2(round(sp.x), y), sc, col, 1, Color(0.02, 0.02, 0.07, 0.85 * alpha), false)


func _draw_top_hud() -> void:
	# ---- top-left: warden identity + health + XP / level ----
	var p = combat.player
	var um = combat.upgrade_manager
	var hp: float = float(p.hp)
	var max_hp: float = float(p.max_hp)
	_panel(Rect2(24, 16, 312, 86), C_BORDER, C_PANEL, 5.0, C_TEAL)
	_draw_sigil(Vector2(36, 26), 4.0)
	_text("ABYSS BALLADE", Vector2(86, 21), 2, C_GOLD_HI, 0, Color(0.02, 0.02, 0.06, 0.7))
	var ch = combat.character
	var char_name: String = str(ch.display_name) if ch != null else "NO WARDEN"
	var char_col: Color = ch.color if ch != null else C_MUTED
	var af_txt: String = "AUTOFIRE ON" if bool(p.autofire_enabled) else "AUTOFIRE OFF"
	if ch != null and bool(ch.autofire_only):
		af_txt = "AUTOFIRE LOCKED"
	_text("%s  //  %s" % [char_name, af_txt], Vector2(86, 36), 1, char_col.lightened(0.22) if bool(p.autofire_enabled) else C_MUTED)
	var ratio: float = clampf(hp / max_hp, 0.0, 1.0)
	var hp_col: Color = C_TEAL
	if ratio <= 0.35:
		hp_col = C_RED.lerp(C_ORANGE, 0.5 + 0.5 * sin(_t * 8.0))
	elif ratio <= 0.6:
		hp_col = C_GOLD
	# health bar + small pixel heart marker
	_bar(Rect2(86, 48, 150, 13), ratio, hp_col, 0, 1.0)
	draw_rect(Rect2(72, 50, 8, 8), C_INK)
	draw_rect(Rect2(74, 51, 4, 6), _fade(C_RED, 1.0))
	draw_rect(Rect2(73, 52, 6, 2), _fade(C_RED, 1.0))
	var hp_num_col: Color = (C_TEXT if ratio > 0.35 else Color("#ffd7dc")).lerp(C_LIME, clampf(_heal_flash, 0.0, 1.0) * 0.85)
	_text("%d/%d" % [int(ceil(hp)), int(max_hp)], Vector2(244, 47), 2, hp_num_col, 0, Color(0.02, 0.02, 0.06, 0.7))
	if _heal_flash > 0.0:
		draw_rect(Rect2(86, 61, 150, 2), _fade(C_LIME.lightened(0.2), 0.85 * _heal_flash))
	# XP bar + level readout
	var lv: int = int(um.level) if um != null else 1
	var xp_r: float = um.xp_ratio() if um != null else 0.0
	var xp_col: Color = C_PURPLE.lerp(C_GOLD_HI, 0.45 + 0.25 * sin(_t * 5.0))
	_text("LV %02d" % lv, Vector2(36, 68), 1, C_GOLD_HI if _level_flash > 0.0 else C_TEAL.lightened(0.25), 0, Color(0.02, 0.02, 0.06, 0.7))
	_bar(Rect2(86, 68, 236, 9), xp_r, xp_col, 0, 1.0, C_BAR_BG, C_INK)

	# ---- top-centre: slim wave pill (leaves the Rift Eye below it visible) ----
	var wave_col: Color = combat.wave_color
	_panel(Rect2(472, 10, 336, 38), C_BORDER, Color("#0c0f24"), 4.0, wave_col)
	var head: String = "WAVE %02d / %02d" % [int(combat.wave_index) + 1, int(combat.wave_count)]
	_text(head, Vector2(640, 13), 2, wave_col.lightened(0.25), 1, Color(0.02, 0.02, 0.06, 0.7))
	var sub: String
	if float(combat.intermission) > 0.0 and int(combat.pending_next) >= 0:
		sub = "NEXT WAVE IN %.1f" % float(combat.intermission)
	elif str(combat.wave_title) != "":
		sub = "%s  //  FOES %02d" % [str(combat.wave_title), int(combat.enemies_remaining())]
	else:
		sub = "THE LANE AWAITS"
	_text(sub, Vector2(640, 32), 1, C_TEXT.darkened(0.08), 1, Color(0, 0, 0, 0.6))

	# decorative diamonds on wave panel edges
	_draw_small_diamond(Vector2(488, 28), 3.0, _fade(wave_col, 0.9))
	_draw_small_diamond(Vector2(792, 28), 3.0, _fade(wave_col, 0.9))

	# boss health bar (data-driven name + 3-phase pips + phase colour)
	if combat.boss_enemy != null and is_instance_valid(combat.boss_enemy):
		var boss = combat.boss_enemy
		var bdef = boss.definition
		var bname: String = str(bdef.display_name) if bdef != null else "GRAVEMAW"
		var btitle: String = str(bdef.boss_title) if bdef != null else ""
		var phase_n: int = int(boss.boss_phase) if boss.get("boss_phase") != null else 1
		var max_p: int = maxi(1, int(boss.boss_phase_count) if boss.get("boss_phase_count") != null else 1)
		var pcol: Color = boss.get_phase_color() if boss.has_method("get_phase_color") else Color("#ff5ce0")
		var numerals: Array = ["I", "II", "III", "IV"]
		var roman: String = str(numerals[clampi(phase_n - 1, 0, numerals.size() - 1)])
		draw_rect(Rect2(424, 51, 432, 29), Color(0.02, 0.015, 0.06, 0.88))
		draw_rect(Rect2(425, 52, 430, 1), _fade(pcol, 0.55))
		var b_label: String = ("%s  //  %s  //  PHASE %s" % [bname, btitle, roman]) if btitle != "" else ("%s  //  PHASE %s" % [bname, roman])
		_text(b_label, Vector2(640, 55), 1, pcol.lightened(0.3), 1, Color(0.04, 0.01, 0.08, 0.95))
		for pi in max_p:
			var pip_x: float = 838.0 + float(pi) * 8.0
			var lit: bool = (pi + 1) <= phase_n
			draw_rect(Rect2(pip_x, 56, 5, 5), pcol if lit else Color(0.18, 0.18, 0.32, 0.9))
			if lit:
				draw_rect(Rect2(pip_x, 56, 5, 1), pcol.lightened(0.45))
		_bar(Rect2(440, 65, 400, 11), float(boss.hp) / float(boss.max_hp), pcol, 8, 1.0, Color("#1c0d24"), Color("#0a0414"))

	# ---- top-right: score + best + gold + materials ----
	_panel(Rect2(944, 16, 312, 86), C_BORDER, C_PANEL, 5.0, C_GOLD)
	_text("SCORE", Vector2(960, 22), 1, C_MUTED)
	_text("%06d" % int(combat.score), Vector2(960, 34), 3, C_GOLD_HI, 0, Color(0.02, 0.02, 0.06, 0.75))
	draw_rect(Rect2(1092, 23, 1, 48), _fade(C_BORDER, 0.8))
	_text("BEST", Vector2(1104, 22), 1, C_MUTED)
	var best_now: int = maxi(int(combat.best_score), int(combat.score))
	_text("%06d" % best_now, Vector2(1104, 34), 2, C_TEAL.lightened(0.15), 0, Color(0.02, 0.02, 0.06, 0.7))
	_text("WAVE %02d" % int(combat.best_wave), Vector2(1104, 52), 1, C_DIM)
	# gold row (pulses when a coin is collected)
	var gold_amt: int = int(um.gold) if um != null else 0
	var gf: float = clampf(_gold_flash, 0.0, 1.0)
	if gf > 0.0:
		_cut_rect(Rect2(955, 72, 204, 22), 3.0, _fade(C_GOLD, 0.38 * gf))
	_draw_small_diamond(Vector2(966, 79), 5.0 + gf * 1.6, C_GOLD.lerp(Color("#ffffff"), gf * 0.6))
	_draw_small_diamond(Vector2(966, 79), 2.2, C_GOLD_HI.lerp(Color("#ffffff"), gf))
	_text("GOLD %04d" % gold_amt, Vector2(978, 74), 2, C_GOLD_HI.lerp(Color("#ffffff"), gf * 0.9), 0, Color(0.02, 0.02, 0.06, 0.75))
	var gold_tag: String = "$$$" if gf > 0.02 else ""
	if gold_tag != "":
		_text(gold_tag, Vector2(1146, 78), 1, _fade(C_GOLD_HI, gf), 2)
	# material counts row (pulses when a shard is collected)
	var mats: Dictionary = combat.materials if combat.materials != null else {}
	var m_e: int = int(mats.get("ember_shard", 0))
	var m_f: int = int(mats.get("frost_shard", 0))
	var m_v: int = int(mats.get("void_ash", 0))
	var mf: float = clampf(_mat_flash, 0.0, 1.0)
	if mf > 0.0:
		_cut_rect(Rect2(955, 86, 290, 13), 2.0, _fade(C_PURPLE, 0.26 * mf))
	_text("MATS  EMBER %d  FROST %d  VOID %d" % [m_e, m_f, m_v], Vector2(960, 91), 1, C_MUTED.lerp(C_TEXT.lerp(C_PURPLE.lightened(0.3), mf * 0.8), mf), 0, Color(0, 0, 0, 0.5))
	_draw_small_diamond(Vector2(1256 - 18, 25), 3.5, C_GOLD)


func _draw_bottom_hud() -> void:
	# ---- bottom-left: Nova Ward ----
	var p = combat.player
	var nova_cd: float = float(p.nova_cd)
	var nova_max: float = float(p.nova_cd_max)
	var ready_nova: bool = nova_cd <= 0.0 and str(combat.state) == "playing" and bool(p.alive)
	_panel(Rect2(24, 640, 232, 68), C_BORDER, C_PANEL, 5.0, C_TEAL if ready_nova else C_BORDER_HI)
	var icon_col: Color = C_TEAL if ready_nova else C_DIM
	_draw_orb_icon(Vector2(38, 656), 3.0, icon_col, not ready_nova)
	# four little ray pixels around the icon when ready
	if ready_nova:
		var ra: float = 0.65 + 0.35 * sin(_t * 4.5)
		draw_rect(Rect2(50, 648, 2, 4), _fade(C_GOLD, ra))
		draw_rect(Rect2(50, 692, 2, 4), _fade(C_GOLD, ra))
		draw_rect(Rect2(31, 668, 4, 2), _fade(C_GOLD, ra))
		draw_rect(Rect2(68, 668, 4, 2), _fade(C_GOLD, ra))
	_text("NOVA WARD", Vector2(82, 650), 2, C_TEAL.lightened(0.2) if ready_nova else C_TEXT.darkened(0.2), 0, Color(0.02, 0.02, 0.06, 0.7))
	_text("[SPACE]", Vector2(82, 667), 1, C_MUTED)
	if ready_nova:
		var pulse: float = 0.75 + 0.25 * sin(_t * 6.0)
		_text("READY", Vector2(242, 667), 1, _fade(C_GOLD, pulse), 2)
	elif str(combat.state) != "playing":
		_text("SILENT", Vector2(242, 667), 1, C_DIM, 2)
	else:
		_text("%.1fS" % maxf(nova_cd, 0.0), Vector2(242, 667), 1, C_MUTED, 2)
	var nratio: float = 1.0 if ready_nova else (0.0 if str(combat.state) != "playing" else clampf(1.0 - nova_cd / nova_max, 0.0, 1.0))
	_bar(Rect2(82, 684, 160, 11), nratio, C_TEAL if ready_nova else C_TEAL_D.lerp(C_TEAL, 0.35), 8, 1.0)

	# ---- bottom-centre: special-slot rack ----
	_panel(Rect2(268, 640, 744, 68), C_BORDER, C_PANEL, 5.0)
	var playing_now: bool = str(combat.state) == "playing"
	var slots: Array = combat.ball_pool.get_hud_slots()
	for i in slots.size():
		var s: Dictionary = slots[i]
		var cx: float = 276.0 + i * 182.0
		var cy: float = 648.0
		var col: Color = s.color
		var active: bool = bool(s.active) and playing_now
		var empty: bool = bool(s.empty)
		var flash: float = float(s.flash) if playing_now else 0.0
		var dim: bool = (not playing_now) or empty or (not active and flash <= 0.0 and str(s.state) != "ready")
		if active:
			_cut_rect(Rect2(cx - 2, cy - 2, 178, 54), 3.0, _fade(col.darkened(0.75), 0.55))
			draw_rect(Rect2(cx + 4, cy - 2, 164, 1), _fade(col, 0.7))
		elif flash > 0.0:
			_cut_rect(Rect2(cx - 2, cy - 2, 178, 54), 3.0, _fade(C_GOLD.darkened(0.65), 0.55 * clampf(flash / 0.25, 0.0, 1.0)))
			draw_rect(Rect2(cx + 4, cy - 2, 164, 1), _fade(C_GOLD, clampf(flash / 0.25, 0.0, 1.0)))
		if i > 0:
			draw_rect(Rect2(cx - 8, cy + 4, 1, 42), _fade(C_BORDER, 0.5))
		var bob: float = 1.5 * sin(_t * 4.0 + i * 1.3) if active else 0.0
		_draw_orb_icon(Vector2(cx + 10, round(cy + 11 + bob)), 3.0, col, dim)
		var rack_name_col: Color = col.lightened(0.28) if not dim else C_MUTED
		if bool(s.get("evolved", false)) and not dim:
			rack_name_col = C_GOLD_HI
		elif bool(s.get("fusion", false)) and not dim:
			rack_name_col = col.lightened(0.42)
		_text(str(s.name), Vector2(cx + 48, cy + 10), 2, rack_name_col, 0, Color(0.02, 0.02, 0.06, 0.7))
		var state_txt: String = "SILENT" if not playing_now else str(s.label)
		var state_col: Color = C_DIM if not playing_now else (col.lightened(0.25) if active else (C_GOLD_HI if flash > 0.0 else (C_TEAL if str(s.state) == "ready" else C_MUTED)))
		_text(state_txt, Vector2(cx + 48, cy + 28), 1, state_col, 0, Color(0, 0, 0, 0.45))
		if not empty:
			var lvl_n: int = int(s.level)
			var is_evolved_orb: bool = bool(s.get("evolved", false))
			var is_fusion_orb: bool = bool(s.get("fusion", false))
			var lv_col: Color = C_GOLD_HI if is_evolved_orb else (C_PURPLE.lightened(0.25) if is_fusion_orb else (C_TEAL.lightened(0.2) if lvl_n >= 2 else C_MUTED))
			var badge_txt: String = "APEX" if is_evolved_orb else "L%d" % lvl_n
			_text(badge_txt, Vector2(cx + 162, cy + 28), 1, lv_col if playing_now else C_DIM, 2, Color(0, 0, 0, 0.5))
			if is_evolved_orb or is_fusion_orb:
				var orb_tint: Color = C_GOLD_HI if is_evolved_orb else C_PURPLE.lightened(0.25)
				draw_rect(Rect2(cx + 8, cy + 46, 160, 1), _fade(orb_tint, 0.65 if playing_now else 0.3))
		var br: float = 0.0 if (not playing_now or empty) else float(s.ratio)
		var bar_col: Color = C_GOLD if flash > 0.0 else (col if active or str(s.state) == "ready" else col.darkened(0.2))
		if empty:
			bar_col = C_DIM.darkened(0.4)
		_bar(Rect2(cx + 10, cy + 45, 156, 9), br, bar_col, 4, 1.0)
		var led: Color = C_DIM if (empty or not playing_now) else (C_LIME if active else (C_GOLD if flash > 0.0 or str(s.state) == "ready" else C_TEAL_D))
		draw_rect(Rect2(cx + 168, cy + 12, 3, 3), led)

	# small-ball pool status header just above the rack
	var sm: Dictionary = combat.ball_pool.get_hud_small()
	var small_col: Color = sm.color
	var pip_total: int = int(sm.total)
	var pips_w: float = float(pip_total) * 12.0
	var small_label_w: float = PF.text_width("SMALLS", 1)
	var total_w: float = small_label_w + 8.0 + pips_w - 4.0
	var sx0: float = round(640.0 - total_w * 0.5)
	_text("SMALLS", Vector2(sx0, 629), 1, C_MUTED, 0, Color(0.02, 0.02, 0.06, 0.7))
	for i in pip_total:
		var st: String = str(sm.states[i])
		var pcol: Color = C_DIM
		if playing_now:
			pcol = small_col if st == "ready" else (C_TEAL if st == "in_flight" else C_ORANGE)
		draw_rect(Rect2(sx0 + small_label_w + 8.0 + i * 12.0, 630, 8, 6), pcol)
		draw_rect(Rect2(sx0 + small_label_w + 8.0 + i * 12.0, 630, 8, 1), pcol.lightened(0.35))

	# ---- bottom-right: controls (6 compact rows; autofire is dynamic) ----
	var ctrl_rect: Rect2 = _controls_panel_rect()
	_panel(ctrl_rect, C_BORDER, C_PANEL, 5.0)
	var ry: float = ctrl_rect.position.y + 6.0
	if _joystick_enabled:
		_control_row(1038, ry, "L-STICK", "MOVE (2D)")
		_control_row(1038, ry + 14.0, "R-STICK", "AIM / FIRE")
	else:
		_control_row(1038, ry, "WASD", "MOVE (2D)")
		_control_row(1038, ry + 14.0, "MOUSE", "AIM (R-STICK)")
	var af_on: bool = bool(p.autofire_enabled)
	_control_row(1038, ry + 28.0, "F", "AUTOFIRE ON" if af_on else "AUTOFIRE OFF", C_TEAL.lightened(0.2) if af_on else C_GOLD)
	var fm = combat.fusion_manager
	var reactor_ready: bool = fm != null and bool(fm.has_any_action())
	_control_row(1038, ry + 42.0, "G", "REACTOR READY" if reactor_ready else "FUSION REACTOR", C_GOLD if reactor_ready else KEY_TEXT)
	_control_row(1038, ry + 56.0, "SPACE", "NOVA WARD")
	_control_row(1038, ry + 70.0, "P / R", "PAUSE / RESTART")


## Web layout moves the right-side panels up so the bottom-right aim stick has room.
func _controls_panel_rect() -> Rect2:
	return Rect2(1024.0, 110.0 if _joystick_enabled else 616.0, 232.0, 92.0)


func _passive_panel_rect() -> Rect2:
	return Rect2(1024.0, 300.0 if _joystick_enabled else 456.0, 232.0, 156.0)


func _draw_passive_panel() -> void:
	var pr: Rect2 = _passive_panel_rect()
	_panel(pr, C_BORDER, C_PANEL, 5.0, C_PURPLE)
	var top: float = pr.position.y
	_text("RELICS", Vector2(1038, top + 7.0), 1, C_MUTED)
	_text("PASSIVES", Vector2(1242, top + 7.0), 1, C_DIM, 2)
	var um = combat.upgrade_manager
	var slots: Array = um.passive_slots if um != null else []
	for i in Data.PASSIVE_SLOT_COUNT:
		var y: float = top + 22.0 + float(i) * 30.0
		_cut_rect(Rect2(1032, y, 216, 25), 2.0, Color(0.03, 0.04, 0.10, 0.72))
		var inst = slots[i] if i < slots.size() else null
		if inst == null or inst.definition == null:
			_text("%d  EMPTY RELIC" % (i + 1), Vector2(1042, y + 8), 1, C_DIM)
			continue
		var def = inst.definition
		var col: Color = def.color
		_draw_small_diamond(Vector2(1044, y + 11), 5.0, col)
		_draw_small_diamond(Vector2(1044, y + 11), 2.0, C_INK)
		_text(str(def.display_name), Vector2(1056, y + 7), 1, col.lightened(0.25), 0, Color(0, 0, 0, 0.5))
		_text("LV%d" % int(inst.level), Vector2(1240, y + 7), 1, C_GOLD_HI if int(inst.level) >= int(def.max_level) else C_TEAL.lightened(0.15), 2, Color(0, 0, 0, 0.5))
		for p in int(def.max_level):
			var pc: Color = col if p < int(inst.level) else Color(0.15, 0.18, 0.32, 0.9)
			draw_rect(Rect2(1056 + p * 10, y + 18, 7, 3), pc)


func _control_row(x: float, y: float, key: String, action: String, action_color: Color = KEY_TEXT) -> void:
	_text(key, Vector2(x, y), 1, KEY_GOLD, 0, Color(0, 0, 0, 0.5))
	var kw: float = PF.text_width(key, 1)
	_text(action, Vector2(x + maxf(kw + 12.0, 60.0), y), 1, action_color, 0, Color(0, 0, 0, 0.5))

func _draw_banner() -> void:
	if _banner.is_empty() or float(_banner.delay) > 0.0:
		return
	var t: float = float(_banner.t)
	var dur: float = float(_banner.dur)
	var col: Color = _banner.color
	var a: float = 1.0
	if t < 0.18:
		a = clampf(t / 0.18, 0.0, 1.0)
	elif t > dur - 0.35:
		a = clampf((dur - t) / 0.35, 0.0, 1.0)
	if a <= 0.0:
		return
	# dark pixel band with a dithered edge
	var y0: float = 154.0
	var y1: float = 252.0
	draw_rect(Rect2(0, y0, W, y1 - y0), Color(0.022, 0.020, 0.065, 0.70 * a))
	for yy in range(int(y0), int(y1), 4):
		draw_rect(Rect2(0, yy, 14, 2), Color(0.022, 0.020, 0.065, 0.40 * a))
		draw_rect(Rect2(W - 14, yy + 2, 14, 2), Color(0.022, 0.020, 0.065, 0.40 * a))
	# accent lines drawing outward
	var line_w: float = clampf(t / 0.28, 0.0, 1.0) * 300.0
	if line_w > 0.0:
		draw_rect(Rect2(640 - line_w, y0 - 1, line_w * 2.0, 2), _fade(col, a))
		draw_rect(Rect2(640 - line_w * 0.72, y1 - 1, line_w * 1.44, 2), _fade(col, a * 0.85))
	# kicker with side diamonds
	var kick: String = str(_banner.kicker)
	_text(kick, Vector2(640, y0 + 10), 2, _fade(col.lightened(0.25), a), 1, Color(0.02, 0.02, 0.07, 0.8 * a), true)
	var kw: float = PF.text_width(kick, 2)
	_draw_small_diamond(Vector2(640 - kw * 0.5 - 16, y0 + 17), 4.0, _fade(col, a))
	_draw_small_diamond(Vector2(640 + kw * 0.5 + 16, y0 + 17), 4.0, _fade(col, a))
	# main title
	var title_s: String = str(_banner.title)
	_text(title_s, Vector2(640, y0 + 30), 4, _fade(Color("#fff6df"), a), 1, Color(0.02, 0.02, 0.07, 0.9 * a), true)
	# subtitle
	var sub: String = str(_banner.subtitle)
	if sub != "":
		_text(sub, Vector2(640, y0 + 72), 2, _fade(col.lightened(0.15), a * 0.95), 1, Color(0.02, 0.02, 0.07, 0.75 * a))


# ---------------------------------------------------------------------------
# Phase 2 overlays: character select + level-up draft
# ---------------------------------------------------------------------------
func _draw_character_select() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.018, 0.015, 0.05, 0.90))
	draw_rect(Rect2(0, 0, W, 5), C_TEAL_D)
	draw_rect(Rect2(0, H - 5, W, 5), C_GOLD.darkened(0.35))
	# header
	_draw_sigil(Vector2(438, 18), 4.0)
	_draw_sigil(Vector2(806, 18), 4.0)
	_text("ABYSS BALLADE", Vector2(640, 20), 4, C_GOLD_HI, 1, Color(0.02, 0.02, 0.06, 0.9), true)
	_text("CHOOSE YOUR WARDEN", Vector2(640, 56), 2, C_TEAL.lightened(0.22), 1, Color(0.02, 0.02, 0.06, 0.85))
	_text("THREE ORIGINAL WARDENS. THREE WAYS TO HOLD THE SUNKEN LANE.", Vector2(640, 84), 1, C_MUTED, 1, Color(0, 0, 0, 0.6))

	var ids: Array = Data.character_ids()
	var mouse: Vector2 = get_local_mouse_position()
	for i in ids.size():
		var ch: CharacterDefinition = Data.character(str(ids[i]))
		if ch == null:
			continue
		var r: Rect2 = _char_card_rect(i)
		var hover: bool = r.has_point(mouse)
		var col: Color = ch.color
		if hover:
			_cut_rect(Rect2(r.position.x - 4, r.position.y - 4, r.size.x + 8, r.size.y + 8), 8.0, _fade(col, 0.30 + 0.14 * sin(_t * 5.0)))
		_panel(r, col if hover else C_BORDER_HI, Color("#0f1330"), 7.0, col)
		draw_rect(Rect2(r.position.x + 8, r.position.y + 4, r.size.x - 16, 4), col)
		var x: float = r.position.x + 20.0
		var y: float = r.position.y
		_text("%02d" % (i + 1), Vector2(r.position.x + r.size.x - 20, y + 16), 2, col.lightened(0.3), 2, Color(0, 0, 0, 0.6))
		_text(str(ch.display_name), Vector2(x, y + 26), 3, col.lightened(0.32), 0, Color(0.01, 0.01, 0.04, 0.88), true)
		_text(str(ch.tagline), Vector2(x, y + 56), 1, C_GOLD_HI)
		draw_rect(Rect2(x, y + 68, r.size.x - 40, 1), _fade(C_BORDER, 0.85))
		# starting orb
		_text("STARTING ORB", Vector2(x, y + 78), 1, C_MUTED)
		var bdef: BallDefinition = Data.ball(str(ch.starting_ball_id))
		_draw_orb_icon(Vector2(x + 2, y + 92), 2.6, bdef.color)
		_text(str(bdef.display_name), Vector2(x + 36, y + 94), 2, bdef.color.lightened(0.25), 0, Color(0, 0, 0, 0.65))
		_text(str(bdef.description), Vector2(x + 36, y + 112), 1, C_TEXT.darkened(0.08))
		# six attributes
		_text("ATTRIBUTES", Vector2(x, y + 134), 1, C_MUTED)
		_text("EVEN = 5", Vector2(x + r.size.x - 40, y + 134), 1, C_DIM, 2)
		var attrs: Array = [
			["ENDURANCE", ch.endurance], ["STRENGTH", ch.strength], ["LEADERSHIP", ch.leadership],
			["SPEED", ch.speed], ["DEXTERITY", ch.dexterity], ["INTELLIGENCE", ch.intelligence],
		]
		for a_i in attrs.size():
			var ry: float = y + 148.0 + float(a_i) * 22.0
			var av: int = int(attrs[a_i][1])
			var a_col: Color = col.lightened(0.28) if av > 5 else (C_ORANGE if av < 5 else C_MUTED)
			_text(str(attrs[a_i][0]), Vector2(x, ry), 1, C_TEXT if av != 5 else C_MUTED)
			_text(str(av), Vector2(x + 188, ry), 1, a_col, 2, Color(0, 0, 0, 0.5))
			var bar_r := Rect2(x + 202, ry + 1, 118, 7)
			draw_rect(bar_r, C_INK)
			draw_rect(bar_r.grow(-1), Color("#171b38"))
			var fill_w: float = floor(float(bar_r.size.x - 2) * clampf(float(av) / 8.0, 0.0, 1.0))
			if fill_w > 0.0:
				draw_rect(Rect2(bar_r.position.x + 1, bar_r.position.y + 1, fill_w, bar_r.size.y - 2), col if av >= 5 else col.darkened(0.25))
				draw_rect(Rect2(bar_r.position.x + 1, bar_r.position.y + 1, fill_w, 1), col.lightened(0.4))
		draw_rect(Rect2(x, y + 290, r.size.x - 40, 1), _fade(C_BORDER, 0.85))
		# rules
		_text("WARDEN RULES", Vector2(x, y + 300), 1, C_MUTED)
		_draw_paragraph(str(ch.rules_text), Vector2(x, y + 314), 48, 1, C_TEXT.darkened(0.05), 0, 2)
		# footer prompt
		var foot_y: float = y + r.size.y - 27.0
		_cut_rect(Rect2(x - 4, foot_y - 6, r.size.x - 32, 23), 3.0, _fade(col.darkened(0.65), 0.78 if hover else 0.48))
		_text("[%d]  BEGIN RUN" % (i + 1), Vector2(r.position.x + r.size.x * 0.5, foot_y), 2, col.lightened(0.35) if hover else C_TEXT, 1, Color(0, 0, 0, 0.72))
	_text("CLICK A CARD OR PRESS [1] [2] [3] TO BEGIN   //   EACH WARDEN STARTS WITH ONE SPECIAL ORB", Vector2(640, 585), 1, C_MUTED, 1, Color(0, 0, 0, 0.65))
	_draw_select_profile_strip()


## Phase 5: profile summary + Forge Workshop button in the bottom strip of character select.
func _draw_select_profile_strip() -> void:
	var pm = combat.profile_manager if combat != null else null
	if pm == null:
		return
	var mouse: Vector2 = get_local_mouse_position()
	# --- profile strip (left) ---
	_panel(Rect2(56, 596, 760, 104), C_BORDER, C_PANEL, 5.0, C_TEAL)
	var x: float = 72.0
	var y: float = 596.0
	var stored: String = "SAVED TO " + str(pm.storage_path).to_upper() if bool(pm.disk_enabled) else "IN-MEMORY PROFILE (--script SANDBOX)"
	_text("WARDEN PROFILE", Vector2(x, y + 9), 1, C_TEAL.lightened(0.2))
	_text(stored, Vector2(800, y + 9), 1, C_DIM, 2)
	_text("BEST %06d" % int(pm.best_score()), Vector2(x, y + 23), 2, C_GOLD_HI, 0, Color(0.02, 0.02, 0.06, 0.7))
	_text("WAVE %02d" % int(pm.best_wave()), Vector2(x + 190, y + 23), 2, C_TEAL.lightened(0.2), 0, Color(0.02, 0.02, 0.06, 0.7))
	var lt: Dictionary = pm.lifetime()
	_text("RUNS %d   VICTORIES %d   FOES %d   FUSIONS %d   EVOS %d" % [
		int(lt.get("runs", 0)), int(lt.get("victories", 0)), int(lt.get("kills", 0)),
		int(lt.get("fusions", 0)), int(lt.get("evolutions", 0)),
	], Vector2(x + 350, y + 28), 1, C_MUTED)
	# banked currencies row
	var cx: float = x
	var cy: float = y + 50.0
	for cid in Data.CURRENCY_IDS:
		var col: Color = Data.currency_color(str(cid))
		_draw_small_diamond(Vector2(cx + 6, cy + 5), 5.5, col)
		_draw_small_diamond(Vector2(cx + 6, cy + 5), 2.2, C_INK)
		_text("%s %d" % [Data.currency_name(str(cid)), int(pm.currency(str(cid)))], Vector2(cx + 18, cy), 2, col.lightened(0.28), 0, Color(0, 0, 0, 0.6))
		cx += 178.0
	_text("LIFETIME GOLD %d   META LEVELS %d" % [int(lt.get("gold_collected", 0)), int(pm.total_meta_levels())], Vector2(x, y + 78), 1, C_MUTED)
	_text("SHARDS BANK ON RUN SETTLEMENT  //  UNSPENT GOLD BECOMES AETHER", Vector2(800, y + 92), 1, C_DIM, 2)
	# --- workshop button (right) ---
	var r: Rect2 = _workshop_button_rect()
	var hover: bool = r.has_point(mouse)
	if hover:
		_cut_rect(Rect2(r.position.x - 3, r.position.y - 3, r.size.x + 6, r.size.y + 6), 6.0, _fade(C_GOLD, 0.32 + 0.12 * sin(_t * 5.0)))
	_panel(r, C_GOLD_HI if hover else C_GOLD, Color("#141633") if hover else C_PANEL, 5.0, C_GOLD)
	_draw_small_diamond(Vector2(r.position.x + 22, r.position.y + 22), 8.0, C_GOLD)
	_draw_small_diamond(Vector2(r.position.x + 22, r.position.y + 22), 3.4, C_PANEL)
	_text("FORGE WORKSHOP", Vector2(r.position.x + 40, r.position.y + 10), 2, C_GOLD_HI if hover else C_GOLD, 0, Color(0.02, 0.02, 0.06, 0.8))
	_text("[T] OPEN  //  PERMANENT WARDEN UPGRADES", Vector2(r.position.x + 40, r.position.y + 32), 1, C_TEXT if hover else C_MUTED)
	_text("SPEND EMBER  FROST  VOID  AETHER", Vector2(r.position.x + 40, r.position.y + 52), 1, C_TEAL.lightened(0.15))
	var next_hint: Dictionary = pm.next_meta_hint()
	if not next_hint.is_empty() and str(next_hint.get("name", "")) != "":
		var hint_col: Color = C_LIME if bool(next_hint.get("affordable", false)) else C_DIM
		var hint_txt: String = "%s LV %d" % [str(next_hint.name), int(next_hint.next_level)]
		if bool(next_hint.get("affordable", false)):
			hint_txt += "  READY TO FORGE!"
		_text("NEXT: " + hint_txt, Vector2(r.position.x + 40, r.position.y + 74), 1, hint_col)
	else:
		_text("ALL FORGE UPGRADES MAXED", Vector2(r.position.x + 40, r.position.y + 74), 1, C_GOLD_HI)


func _reroll_subtitle(um) -> String:
	if int(um.rerolls_free_left) > 0:
		return "FREE x%d" % int(um.rerolls_free_left)
	return "GOLD %d" % int(um.reroll_cost())


func _draw_draft_card(index: int, card: Dictionary) -> void:
	var r: Rect2 = _draft_card_rect(index)
	var col: Color = card.get("color", C_PURPLE)
	var hover: bool = r.has_point(get_local_mouse_position())
	var border: Color = (C_RED.lightened(0.15) if _banish_mode else col) if hover else C_BORDER_HI
	if hover:
		_cut_rect(Rect2(r.position.x - 4, r.position.y - 4, r.size.x + 8, r.size.y + 8), 8.0, _fade(C_RED if _banish_mode else col, 0.34 + 0.12 * sin(_t * 6.0)))
	_panel(r, border, Color("#10142f"), 7.0, col)
	draw_rect(Rect2(r.position.x + 8, r.position.y + 4, r.size.x - 16, 4), C_RED if _banish_mode else col)
	var x: float = r.position.x + 20.0
	var y: float = r.position.y
	# category chip + index
	var tag: String = str(card.tag)
	_cut_rect(Rect2(x, y + 17, float(PF.text_width(tag, 1)) + 14, 15), 2.0, _fade(col.darkened(0.55), 0.95))
	_text(tag, Vector2(x + 7, y + 21), 1, col.lightened(0.38))
	_text("[%d]" % (index + 1), Vector2(r.position.x + r.size.x - 18, y + 14), 2, col.lightened(0.3), 2, Color(0, 0, 0, 0.65))
	# name + tagline
	var nm: String = str(card.name)
	var name_scale: int = 3
	if PF.text_width(nm, 3) > int(r.size.x - 40):
		name_scale = 2
	_text(nm, Vector2(x, y + 42), name_scale, col.lightened(0.34), 0, Color(0.01, 0.01, 0.04, 0.88), true)
	_text(str(card.tagline), Vector2(x, y + 70), 1, C_GOLD_HI)
	draw_rect(Rect2(x, y + 84, r.size.x - 40, 1), _fade(C_BORDER, 0.85))
	# orb / relic emblem + level arrow label
	if str(card.kind) == "special":
		_draw_orb_icon(Vector2(x, y + 96), 3.0, col)
	else:
		_draw_small_diamond(Vector2(x + 14, y + 110), 13.0, col.darkened(0.2))
		_draw_small_diamond(Vector2(x + 14, y + 110), 9.0, Color("#10142f"))
		_draw_small_diamond(Vector2(x + 14, y + 110), 5.0, col.lightened(0.32))
	_text(str(card.level_label), Vector2(x + 44, y + 102), 2, C_TEAL.lightened(0.22), 0, Color(0, 0, 0, 0.65))
	_text("SPECIAL ORB" if str(card.kind) == "special" else "PASSIVE RELIC", Vector2(x + 44, y + 121), 1, C_DIM)
	draw_rect(Rect2(x, y + 142, r.size.x - 40, 1), _fade(C_BORDER, 0.65))
	# Explicit numeric next-level effect text
	_text("EFFECT AT TARGET LEVEL", Vector2(x, y + 152), 1, C_MUTED)
	var lines: Array = _wrap_text(str(card.text), 25)
	var py: float = y + 169.0
	for ln in lines:
		_text(str(ln), Vector2(x, py), 2, C_TEXT.darkened(0.04), 0, Color(0, 0, 0, 0.55))
		py += 18.0
	# footer
	var foot_txt: String = "CLICK OR [%d] TO BANISH" % (index + 1) if _banish_mode else "CLICK OR [%d] TO CHOOSE" % (index + 1)
	_text(foot_txt, Vector2(r.position.x + r.size.x * 0.5, y + r.size.y - 24), 1, C_RED.lightened(0.22) if _banish_mode else col.lightened(0.28), 1, Color(0, 0, 0, 0.6))


func _draft_button(r: Rect2, title: String, sub: String, enabled: bool, hover: bool, col: Color) -> void:
	if hover and enabled:
		_cut_rect(Rect2(r.position.x - 3, r.position.y - 3, r.size.x + 6, r.size.y + 6), 5.0, _fade(col, 0.35))
	var border: Color = col if enabled else C_BORDER
	var fill: Color = Color("#141a3a") if enabled else Color("#0c0f22")
	_panel(r, border, fill, 4.0, col if enabled else C_DIM)
	var tcol: Color = (col.lightened(0.35) if hover else C_TEXT) if enabled else C_DIM
	_text(title, Vector2(r.position.x + r.size.x * 0.5, r.position.y + 6), 2, tcol, 1, Color(0, 0, 0, 0.65))
	_text(sub, Vector2(r.position.x + r.size.x * 0.5, r.position.y + 25), 1, (col.lightened(0.22) if enabled else C_DIM), 1, Color(0, 0, 0, 0.6))


func _draw_draft_buttons(um) -> void:
	var mouse: Vector2 = get_local_mouse_position()
	# Reroll
	var can_r: bool = bool(um.can_reroll())
	var rr: Rect2 = _reroll_rect()
	_draft_button(rr, "REROLL [R]", _reroll_subtitle(um), can_r, rr.has_point(mouse), C_TEAL)
	# Banish
	var can_b: bool = bool(um.can_banish())
	var br: Rect2 = _banish_rect()
	var b_sub: String = "MODE ON - PICK CARD" if _banish_mode else "%d LEFT" % int(um.banishes_left)
	_draft_button(br, "BANISH [B]", b_sub, can_b, br.has_point(mouse) or (_banish_mode and can_b), C_RED if _banish_mode else C_ORANGE)
	# Skip
	var sr: Rect2 = _skip_rect()
	_draft_button(sr, "SKIP [S]", "+%d GOLD  +%d%% HP" % [int(Data.SKIP_GOLD), int(round(float(Data.SKIP_HEAL_PERCENT) * 100.0))], true, sr.has_point(mouse), C_GOLD)
	_text("REROLL: 2 FREE PER RUN, THEN GOLD 15 / 30 / 45    BANISH: 2 PER RUN, BANISHED ITEM NEVER RETURNS", Vector2(640, 605), 1, C_DIM, 1, Color(0, 0, 0, 0.6))


func _draw_draft_overlay() -> void:
	var um = combat.upgrade_manager
	if um == null:
		return
	draw_rect(Rect2(0, 0, W, H), Color(0.015, 0.015, 0.055, 0.82))
	draw_rect(Rect2(0, 40, W, 98), Color(0.03, 0.035, 0.10, 0.88))
	draw_rect(Rect2(0, 40, W, 2), _fade(C_GOLD, 0.78))
	draw_rect(Rect2(0, 137, W, 1), _fade(C_BORDER, 0.85))
	_text("LEVEL UP  //  LV %02d" % int(um.level), Vector2(640, 50), 2, C_TEAL.lightened(0.25), 1, Color(0, 0, 0, 0.7))
	_text("CHOOSE ONE", Vector2(640, 70), 4, C_GOLD_HI, 1, Color(0.02, 0.02, 0.06, 0.9), true)
	var sub: String = "PICK A CARD TO ADD OR UPGRADE YOUR ORBS AND RELICS"
	if _banish_mode:
		sub = "BANISH MODE - PICK A CARD TO REMOVE IT FOR THE REST OF THIS RUN  [B] CANCEL"
	_text(sub, Vector2(640, 110), 1, C_RED.lightened(0.25) if _banish_mode else C_MUTED, 1, Color(0, 0, 0, 0.65))
	for i in um.draft_options.size():
		_draw_draft_card(i, um.draft_options[i])
	_draw_draft_buttons(um)


# ---------------------------------------------------------------------------
# Phase 4 Fusion Reactor overlay
# ---------------------------------------------------------------------------
func _draw_reactor_overlay() -> void:
	var fm = combat.fusion_manager
	if fm == null:
		return
	draw_rect(Rect2(0, 0, W, H), Color(0.012, 0.014, 0.052, 0.88))
	draw_rect(Rect2(0, 0, W, 104), Color(0.03, 0.03, 0.09, 0.92))
	draw_rect(Rect2(0, 102, W, 2), _fade(C_PURPLE, 0.8))
	_text("FUSION REACTOR", Vector2(640, 16), 4, C_GOLD_HI, 1, Color(0.02, 0.02, 0.06, 0.9), true)
	_text("FUSE TWO Lv3 ORBS  //  EVOLVE A Lv3 FUSION ORB TO APEX  //  FISSION RETURNS BOTH Lv3 PARTS", Vector2(640, 50), 1, C_TEAL.lightened(0.15), 1, Color(0, 0, 0, 0.65))
	_text("FUSIONS %02d   FISSIONS %02d   EVOLUTIONS %02d" % [int(fm.fusions_done), int(fm.fissions_done), int(fm.evolutions_done)], Vector2(54, 88), 1, C_MUTED, 0, Color(0, 0, 0, 0.6))
	if _reactor_message != "" and _reactor_message_t > 0.0:
		var ma: float = clampf(_reactor_message_t / 0.5, 0.0, 1.0)
		_text(_reactor_message, Vector2(1226, 86), 2, _fade(C_GOLD_HI, ma), 2, Color(0, 0, 0, 0.65))
	else:
		_text("APEX BONUS: DMG x1.30  SPEED x1.08  RELOAD x0.85  EFFECTS +25%", Vector2(1226, 88), 1, C_DIM, 2, Color(0, 0, 0, 0.6))
	var flash_border: Color = C_BORDER_HI if _reactor_flash > 0.0 else C_BORDER
	_panel(Rect2(46, 108, 420, 492), flash_border, Color("#0d122b"), 6.0, C_PURPLE, 1.0)
	_text("FORGE SLOTS", Vector2(62, 118), 1, C_MUTED)
	_text("CLICK A SLOT TO SELECT", Vector2(450, 118), 1, C_DIM, 2)
	_draw_reactor_slots(fm)
	_panel(Rect2(486, 108, 748, 468), flash_border, Color("#0d122b"), 6.0, C_GOLD, 1.0)
	_text("FUSION RECIPES  //  6 RECIPES", Vector2(500, 116), 1, C_MUTED)
	_draw_reactor_recipes(fm)
	var mouse: Vector2 = get_local_mouse_position()
	var can_evo: bool = int(fm.first_evolvable()) >= 0
	var can_fis: bool = int(fm.first_fissionable()) >= 0
	_draft_button(_reactor_evolve_rect(), "EVOLVE [E]", "READY" if can_evo else "NEEDS Lv3 FUSION", can_evo, _reactor_evolve_rect().has_point(mouse), C_TEAL)
	_draft_button(_reactor_fission_rect(), "FISSION [X]", "READY" if can_fis else "NO FUSION TARGET", can_fis, _reactor_fission_rect().has_point(mouse), C_ORANGE)
	_draft_button(_reactor_close_rect(), "CLOSE [G]", "BACK TO THE LANE", true, _reactor_close_rect().has_point(mouse), C_GOLD)
	_text("1-6 FUSE RECIPE   CLICK SLOT TO SELECT   E EVOLVE   X FISSION   G / ESC CLOSE", Vector2(640, 670), 1, C_DIM, 1, Color(0, 0, 0, 0.6))


func _draw_reactor_slots(fm) -> void:
	var mouse: Vector2 = get_local_mouse_position()
	for i in fm.slot_count():
		var r: Rect2 = _reactor_slot_rect(i)
		var info: Dictionary = fm.slot_summary(i)
		var selected: bool = int(fm.selected_slot) == i
		var hover: bool = r.has_point(mouse)
		var empty: bool = bool(info.get("empty", true))
		var inst = info.get("instance", null)
		var col: Color = C_DIM
		var border: Color = C_BORDER
		if not empty and inst != null and inst.definition != null:
			col = inst.definition.color
			if inst.evolved:
				col = Color("#ffd166")
			border = C_GOLD_HI if (selected or hover) else (C_PURPLE.lightened(0.25) if inst.is_fusion() else C_BORDER_HI)
		elif hover or selected:
			border = C_BORDER_HI
		_panel(r, border, Color("#10142f"), 5.0, col if not empty else C_BORDER)
		_text("SLOT %d" % (i + 1), Vector2(r.position.x + 10, r.position.y + 8), 1, C_GOLD_HI if selected else C_MUTED)
		if selected:
			_text("SELECTED", Vector2(r.position.x + r.size.x - 10, r.position.y + 8), 1, C_GOLD_HI, 2)
		if empty:
			_text("EMPTY", Vector2(r.position.x + r.size.x * 0.5, r.position.y + 74), 2, C_DIM, 1)
			_text("NO ORB INSTALLED", Vector2(r.position.x + r.size.x * 0.5, r.position.y + 98), 1, C_DIM, 1)
			continue
		var def = inst.definition
		var ox: float = r.position.x + 14.0
		var oy: float = r.position.y + 22.0
		_draw_orb_icon(Vector2(ox, oy), 3.2, def.color, false)
		_text("FUSION ORB" if def.is_fusion else "BASE ORB", Vector2(ox + 38, oy + 2), 1, C_PURPLE.lightened(0.3) if def.is_fusion else C_MUTED)
		var evolved_now: bool = bool(info.get("evolved", false))
		var lvl_txt: String = "APEX" if evolved_now else "LV %d" % int(info.get("level", 1))
		_text(lvl_txt, Vector2(ox + 38, oy + 15), 2, C_GOLD_HI if evolved_now else C_TEAL.lightened(0.2), 0, Color(0, 0, 0, 0.6))
		var state_txt: String = str(info.get("state", "ready")).to_upper()
		_text(state_txt, Vector2(ox + 38, oy + 34), 1, C_TEAL if state_txt == "READY" else C_ORANGE)
		_text(str(info.get("name", def.display_name)), Vector2(r.position.x + 12, r.position.y + 82), 2, col.lightened(0.25), 0, Color(0, 0, 0, 0.65), true)
		if def.is_fusion:
			if bool(info.get("can_evolve", false)):
				_text("[E] EVOLVE TO APEX", Vector2(r.position.x + 12, r.position.y + 142), 1, C_TEAL)
			elif evolved_now:
				_text("APEX FORM", Vector2(r.position.x + 12, r.position.y + 142), 1, C_GOLD_HI)
			else:
				_text(str(info.get("evolve_reason", "")), Vector2(r.position.x + 12, r.position.y + 142), 1, C_DIM)
			if bool(info.get("can_fission", false)):
				_text("[X] FISSION", Vector2(r.position.x + 12, r.position.y + 157), 1, C_ORANGE)
			else:
				_text(str(info.get("fission_reason", "")), Vector2(r.position.x + 12, r.position.y + 157), 1, C_DIM)
		else:
			if int(info.get("level", 1)) >= int(Data.FUSION_LEVEL):
				_text("Lv3 READY TO FUSE", Vector2(r.position.x + 12, r.position.y + 142), 1, C_GOLD)
			else:
				_text("REACH Lv3 TO FUSE", Vector2(r.position.x + 12, r.position.y + 142), 1, C_DIM)


func _draw_reactor_recipes(fm) -> void:
	var mouse: Vector2 = get_local_mouse_position()
	for i in Data.fusion_recipe_count():
		var st: Dictionary = fm.recipe_status(i)
		if st.is_empty():
			continue
		var r: Rect2 = _reactor_recipe_rect(i)
		var eligible: bool = bool(st.eligible)
		var hover: bool = r.has_point(mouse)
		var res_def: BallDefinition = Data.ball(str(st.result))
		var pcol: Color = res_def.color
		var border: Color = C_GOLD_HI if (eligible and hover) else (C_GOLD if eligible else (C_BORDER_HI if hover else C_BORDER))
		_panel(r, border, Color("#111631") if eligible else Color("#0c1024"), 4.0, pcol if eligible else C_DIM, 1.0)
		var x: float = r.position.x
		var y: float = r.position.y
		_text("[%d]" % (i + 1), Vector2(x + 8, y + 7), 1, C_GOLD_HI if eligible else C_MUTED)
		var da: BallDefinition = Data.ball(str(st.inputs[0]))
		var db: BallDefinition = Data.ball(str(st.inputs[1]))
		_draw_orb_icon(Vector2(x + 34, y + 16), 2.0, da.color, not eligible)
		_text(str(da.display_name), Vector2(x + 58, y + 10), 1, C_TEXT if eligible else C_MUTED)
		var la: int = int(st.input_levels[0])
		var sa: String = str(st.input_states[0])
		var la_txt: String = "IN FLIGHT" if sa == "in_flight" else ("MISSING" if la == 0 else "Lv%d" % la)
		var la_col: Color = C_TEAL if (la >= int(Data.FUSION_LEVEL) and sa != "in_flight") else (C_ORANGE if la > 0 else C_DIM)
		_text(la_txt, Vector2(x + 58, y + 22), 1, la_col)
		_text("+", Vector2(x + 150, y + 24), 1, C_GOLD)
		_draw_orb_icon(Vector2(x + 172, y + 16), 2.0, db.color, not eligible)
		_text(str(db.display_name), Vector2(x + 196, y + 10), 1, C_TEXT if eligible else C_MUTED)
		var lb: int = int(st.input_levels[1])
		var sb: String = str(st.input_states[1])
		var lb_txt: String = "IN FLIGHT" if sb == "in_flight" else ("MISSING" if lb == 0 else "Lv%d" % lb)
		var lb_col: Color = C_TEAL if (lb >= int(Data.FUSION_LEVEL) and sb != "in_flight") else (C_ORANGE if lb > 0 else C_DIM)
		_text(lb_txt, Vector2(x + 196, y + 22), 1, lb_col)
		_text(">", Vector2(x + 292, y + 24), 1, C_DIM)
		_draw_orb_icon(Vector2(x + 314, y + 12), 2.4, pcol, not eligible)
		_text(res_def.display_name, Vector2(x + 342, y + 10), 2, pcol.lightened(0.28) if eligible else C_MUTED, 0, Color(0, 0, 0, 0.65))
		_text(str(st.summary), Vector2(x + 342, y + 32), 1, C_DIM)
		var ax: float = x + r.size.x - 190.0
		if eligible:
			var br := Rect2(ax, y + 13, 176, 38)
			var bh: bool = br.has_point(mouse)
			_panel(br, C_GOLD_HI if bh else C_GOLD, Color("#1a1c3e") if bh else Color("#141a3a"), 4.0, C_GOLD, 1.0)
			_text("[%d] FUSE" % (i + 1), Vector2(br.position.x + br.size.x * 0.5, br.position.y + 11), 2, C_GOLD_HI if bh else C_TEXT, 1, Color(0, 0, 0, 0.7))
		else:
			_text("LOCKED", Vector2(ax + 176, y + 10), 1, C_DIM, 2)
			_draw_paragraph(str(st.reason), Vector2(ax, y + 24), 26, 1, C_ORANGE.darkened(0.1), 0, 1)


func _draw_pause_overlay() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.02, 0.07, 0.66))
	var r := Rect2(400, 236, 480, 248)
	_panel(r, C_BORDER_HI, C_PANEL, 8.0, C_GOLD, 1.0)
	_text("PAUSED", Vector2(640, 258), 5, C_GOLD_HI, 1, Color(0.0, 0.0, 0.03, 0.9), true)
	_text("THE LANE HOLDS ITS BREATH", Vector2(640, 310), 1, C_MUTED, 1)
	draw_rect(Rect2(460, 328, 360, 1), C_BORDER)
	_text("[P]  RESUME RUN", Vector2(640, 350), 2, C_TEAL.lightened(0.2), 1, Color(0, 0, 0, 0.7))
	_text("[R]  RESTART RUN", Vector2(640, 378), 2, C_GOLD_HI, 1, Color(0, 0, 0, 0.7))
	draw_rect(Rect2(460, 406, 360, 1), C_BORDER)
	_text("WASD MOVE  MOUSE AIM  F AUTOFIRE  SPACE NOVA", Vector2(640, 430), 1, C_MUTED, 1)
	draw_rect(Rect2(560, 456, 160, 2), _fade(C_GOLD, 0.6 + 0.4 * sin(_t * 4.0)))


## Phase 5: formal end-of-run settlement (victory / game over) with run tally,
## permanent reward banking and a Workshop shortcut. [R] still restarts.
func _draw_end_overlay() -> void:
	var st: String = str(combat.state)
	var ov: float = clampf((_overlay_t - 0.2) / 0.6, 0.0, 1.0)
	if ov <= 0.0:
		return
	var victory: bool = st == "victory"
	var accent: Color = C_GOLD if victory else C_RED
	var pm = combat.profile_manager
	var stl: Dictionary = combat.last_settlement if combat.last_settlement != null else {}
	var stl_ok: bool = not stl.is_empty()
	var r: Rect2 = _settlement_rect()
	# dim + panel + darker footer band so the live HUD behind never bleeds into the prompts
	draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.015, 0.055, 0.86 * ov))
	draw_rect(Rect2(0, r.end.y - 2.0, W, H - r.end.y + 2.0), Color(0.012, 0.012, 0.045, 0.90 * ov))
	_panel(r, C_BORDER_HI, C_PANEL, 8.0, accent, ov)
	# ---- header ----
	var kicker: String = "VICTORY  //  RUN SETTLED" if victory else "DEFEAT  //  RUN SETTLED"
	_text(kicker, Vector2(640, 90), 2, _fade(accent.lightened(0.25), ov), 1, Color(0, 0, 0, 0.8 * ov), true)
	var title_txt: String = "THE DEEP IS SEALED" if victory else "THE LANTERN GUTTERS"
	_text(title_txt, Vector2(640, 108), 4, _fade(Color("#fff5db"), ov), 1, Color(0.0, 0.0, 0.03, 0.9 * ov), true)
	var sub_txt: String = "GRAVEMAW HAS FALLEN - THE RIFT CLOSES" if victory else "THE ORBS GROW DARK IN THE DEEP"
	_text(sub_txt, Vector2(640, 146), 1, _fade(C_MUTED, ov), 1, Color(0, 0, 0, 0.6 * ov))
	var lw: float = clampf((_overlay_t - 0.35) / 0.4, 0.0, 1.0) * 300.0
	if lw > 0.0:
		draw_rect(Rect2(640 - lw, 162, lw * 2.0, 2), _fade(accent, ov))
		_draw_small_diamond(Vector2(640, 163), 5.0, _fade(accent, ov))

	# ---- left: run results ----
	var score_now: int = int(stl.get("score", combat.score))
	var best_now: int = maxi(int(stl.get("best_score", combat.best_score)), maxi(int(combat.best_score), score_now))
	var new_best: bool = bool(stl.get("new_best_score", false))
	var wave_reached: int = int(stl.get("wave_reached", combat.wave_count if victory else mini(int(combat.wave_index) + 1, int(combat.wave_count))))
	var kills_now: int = int(stl.get("kills", combat.kills))
	var time_now: float = float(stl.get("time", combat.elapsed))
	var level_now: int = int(stl.get("level", combat.upgrade_manager.level if combat.upgrade_manager != null else 1))
	var catches_now: int = int(stl.get("catches", combat.catches))
	var misses_now: int = int(stl.get("misses", combat.misses))
	var gold_now: int = int(stl.get("gold_collected", combat.drop_manager.total_gold_collected if combat.drop_manager != null else 0))
	var heals_now: int = int(stl.get("heals_collected", combat.drop_manager.total_heals_collected if combat.drop_manager != null else 0))
	var healed_now: float = float(combat.drop_manager.total_healed) if combat.drop_manager != null else 0.0
	var fusions_now: int = int(stl.get("fusions", 0))
	var fissions_now: int = int(stl.get("fissions", 0))
	var evos_now: int = int(stl.get("evolutions", 0))
	var lx: float = 194.0
	_text("FINAL SCORE", Vector2(lx, 178), 1, _fade(C_MUTED, ov))
	_text("%06d" % score_now, Vector2(lx, 192), 5, _fade(C_GOLD_HI, ov), 0, Color(0.0, 0.0, 0.03, 0.85 * ov))
	if new_best:
		var nb_a: float = 0.65 + 0.35 * sin(_t * 6.0)
		_text("NEW BEST!", Vector2(lx + 214, 198), 2, _fade(C_LIME.lightened(0.15), ov * nb_a), 0, Color(0, 0, 0, 0.75), true)
		_text("BANKED TO PROFILE", Vector2(lx + 214, 216), 1, _fade(C_TEAL.lightened(0.15), ov))
	_text("BEST SCORE %06d" % best_now, Vector2(lx, 238), 2, _fade(C_TEAL.lightened(0.2), ov), 0, Color(0, 0, 0, 0.65 * ov))
	draw_rect(Rect2(lx, 260, 404, 1), _fade(C_BORDER, ov))

	var c1: float = lx
	var c2: float = lx + 206.0
	var rows: Array = [
		["WAVE REACHED", "%02d / %02d" % [wave_reached, int(combat.wave_count)], "FOES FELLED", "%d" % kills_now],
		["TIME", _fmt_time(time_now), "LEVEL", "LV %02d" % level_now],
		["ORB CATCHES", "%d" % catches_now, "MISSED ORBS", "%d" % misses_now],
		["RUN GOLD COLLECTED", "%d" % gold_now, "HEALS PICKED", "%d (+%d HP)" % [heals_now, int(round(healed_now))]],
		["FUSIONS", "%d" % fusions_now, "EVOLUTIONS", "%d" % evos_now],
	]
	for ri in rows.size():
		var ry: float = 272.0 + float(ri) * 38.0
		var row: Array = rows[ri]
		_text(str(row[0]), Vector2(c1, ry), 1, _fade(C_MUTED, ov))
		_text(str(row[1]), Vector2(c1, ry + 12), 2, _fade(C_TEXT, ov), 0, Color(0, 0, 0, 0.67 * ov))
		_text(str(row[2]), Vector2(c2, ry), 1, _fade(C_MUTED, ov))
		_text(str(row[3]), Vector2(c2, ry + 12), 2, _fade(C_TEXT, ov), 0, Color(0, 0, 0, 0.67 * ov))

	# materials gathered during the run (colour chips)
	_text("MATERIALS GATHERED THIS RUN", Vector2(lx, 466), 1, _fade(C_MUTED, ov))
	var mats: Dictionary = stl.get("materials", combat.materials if combat.materials != null else {})
	for mi in Data.MATERIAL_IDS.size():
		var mid: String = str(Data.MATERIAL_IDS[mi])
		var mcol: Color = Data.material_color(mid)
		var chip := Rect2(lx + float(mi) * 138.0, 480.0, 128.0, 30.0)
		_cut_rect(chip, 3.0, Color(0.06, 0.07, 0.16, 0.9 * ov))
		draw_rect(Rect2(chip.position.x + 6, chip.position.y + 2, chip.size.x - 12, 1), _fade(mcol, 0.6 * ov))
		_draw_small_diamond(Vector2(chip.position.x + 15, chip.position.y + 15), 5.5, _fade(mcol, ov))
		_text(Data.currency_name(mid), Vector2(chip.position.x + 27, chip.position.y + 7), 1, _fade(mcol.lightened(0.25), ov))
		_text("x%d" % int(mats.get(mid, 0)), Vector2(chip.position.x + chip.size.x - 10, chip.position.y + 6), 2, _fade(C_TEXT, ov), 2, Color(0, 0, 0, 0.65 * ov))

	# ---- right: permanent rewards panel ----
	var pr := Rect2(628, 176, 458, 350)
	_panel(pr, _fade(C_GOLD, 0.8 * ov), Color("#0c1024"), 5.0, C_GOLD)
	_text("PERMANENT REWARDS", Vector2(644, 186), 2, _fade(C_GOLD_HI, ov), 0, Color(0, 0, 0, 0.7 * ov))
	var bank_note: String = "BANKED TO PROFILE"
	if pm != null and not bool(pm.disk_enabled):
		bank_note = "IN-MEMORY PROFILE"
	_text(bank_note, Vector2(1072, 190), 1, _fade(C_TEAL.lightened(0.15), ov), 2)
	var gains: Dictionary = stl.get("gains", Data.empty_currencies())
	var bank: Dictionary = stl.get("currencies", pm.currencies() if pm != null else Data.empty_currencies())
	for gi in Data.CURRENCY_IDS.size():
		var gid: String = str(Data.CURRENCY_IDS[gi])
		var gcol: Color = Data.currency_color(gid)
		var gy: float = 214.0 + float(gi) * 24.0
		var gain_n: int = int(gains.get(gid, 0))
		_draw_small_diamond(Vector2(654, gy + 6), 5.0, _fade(gcol, ov))
		_draw_small_diamond(Vector2(654, gy + 6), 2.0, _fade(C_INK, ov))
		_text(Data.currency_name(gid), Vector2(668, gy), 1, _fade(gcol.lightened(0.25), ov))
		_text("+%d" % gain_n, Vector2(758, gy - 4), 2, _fade(C_GOLD_HI if gain_n > 0 else C_DIM, ov), 0, Color(0, 0, 0, 0.67 * ov))
		var note: String = "LEFT OVER GOLD" if gid == "aether" else ("BANK %d" % int(bank.get(gid, 0)))
		_text(note, Vector2(1072, gy + 2), 1, _fade(C_DIM, ov), 2)
	draw_rect(Rect2(644, 314, 426, 1), _fade(C_BORDER, 0.8 * ov))
	_text("UNSPENT GOLD %d  ->  AETHER +%d   (%d GOLD = 1 AETHER)" % [int(stl.get("gold_unspent", 0)), int(gains.get("aether", 0)), int(Data.AETHER_GOLD_COST)], Vector2(644, 322), 1, _fade(C_MUTED, ov))
	_text("RUN TOTALS  FUSIONS %d   FISSIONS %d   EVOLUTIONS %d" % [fusions_now, fissions_now, evos_now], Vector2(644, 338), 1, _fade(C_TEXT.darkened(0.08), ov))
	if pm != null:
		var lt: Dictionary = pm.lifetime()
		_text("LIFETIME  RUNS %d   VICTORIES %d   META LV %d" % [int(lt.get("runs", 0)), int(lt.get("victories", 0)), int(pm.total_meta_levels())], Vector2(644, 354), 1, _fade(C_TEAL.lightened(0.12), ov))
		draw_rect(Rect2(644, 368, 426, 1), _fade(C_BORDER, 0.8 * ov))
		_text("NEXT FORGE TARGET", Vector2(644, 376), 1, _fade(C_MUTED, ov))
		var hint: Dictionary = stl.get("meta_hint", pm.next_meta_hint())
		var hid: String = str(hint.get("id", ""))
		if hid != "":
			var hdef: Dictionary = Data.meta_upgrade(hid)
			var hcol: Color = hdef.get("color", C_GOLD)
			_text("%s  LV %d" % [str(hint.get("name", hid)), int(hint.get("next_level", 1))], Vector2(644, 390), 2, _fade(hcol.lightened(0.28), ov), 0, Color(0, 0, 0, 0.7 * ov))
			# cost line: show which shards are still missing in red
			var cost: Dictionary = hint.get("cost", {})
			var cost_parts: Array = []
			for cid in Data.CURRENCY_IDS:
				if cost.has(cid):
					var need_n: int = int(cost[cid])
					var have_n: int = int(bank.get(cid, 0))
					cost_parts.append("%s %d (HAVE %d)" % [Data.currency_name(str(cid)), need_n, have_n])
			_text("COST  " + "   ".join(cost_parts), Vector2(644, 410), 1, _fade(C_MUTED, ov))
			if bool(hint.get("affordable", false)):
				var ready_a: float = 0.7 + 0.3 * sin(_t * 6.0)
				_text("READY TO FORGE - PRESS [T] TO OPEN THE WORKSHOP", Vector2(644, 426), 1, _fade(C_LIME.lightened(0.15), ov * ready_a))
			else:
				_text("KEEP DELVING - SHARDS BANK AT EVERY SETTLEMENT", Vector2(644, 426), 1, _fade(C_ORANGE.lightened(0.1), ov))
		else:
			_text("EVERY FORGE UPGRADE IS MAXED", Vector2(644, 396), 2, _fade(C_GOLD_HI, ov))
		_text("BEST SCORE %06d   BEST WAVE %02d" % [int(pm.best_score()), int(pm.best_wave())], Vector2(644, 506), 1, _fade(C_DIM, ov))
	else:
		_text("PROFILE UNAVAILABLE", Vector2(644, 380), 1, _fade(C_DIM, ov))

	# ---- footer prompts ----
	if ov > 0.85:
		var pa: float = 0.65 + 0.35 * sin(_t * 5.0)
		var prompt: String = "[R]  WALK THE LANE AGAIN" if victory else "[R]  RELIGHT THE LANTERN"
		_text(prompt, Vector2(498, 662), 2, _fade(accent.lightened(0.3), pa), 1, Color(0.0, 0.0, 0.03, 0.9), true)
		var flavor: String = "THE LANE REMEMBERS EVERY RELAY" if victory else "EVERY RELAY BRINGS THE LANTERN BACK"
		_text(flavor, Vector2(498, 686), 1, _fade(C_MUTED, pa * 0.8), 1)
		_text("[T]  FORGE WORKSHOP", Vector2(896, 662), 2, _fade(C_GOLD_HI, pa), 1, Color(0.0, 0.0, 0.03, 0.9), true)
		_text("SPEND BANKED SHARDS ON PERMANENT UPGRADES", Vector2(896, 686), 1, _fade(C_MUTED, pa * 0.8), 1)


# ---------------------------------------------------------------------------
# Phase 5: Forge Workshop overlay (permanent meta upgrades)
# ---------------------------------------------------------------------------
func _draw_workshop_overlay() -> void:
	var pm = combat.profile_manager if combat != null else null
	if pm == null:
		return
	draw_rect(Rect2(0, 0, W, H), Color(0.012, 0.012, 0.05, 0.992))
	# header band + currency bank
	draw_rect(Rect2(0, 0, W, 96), Color(0.03, 0.03, 0.09, 0.98))
	draw_rect(Rect2(0, 94, W, 2), _fade(C_GOLD, 0.85))
	_draw_sigil(Vector2(330, 28), 4.0)
	_draw_sigil(Vector2(950, 28), 4.0)
	_text("THE FORGE WORKSHOP", Vector2(640, 10), 4, C_GOLD_HI, 1, Color(0.02, 0.02, 0.06, 0.9), true)
	_text("PERMANENT WARDEN UPGRADES  //  SPEND BANKED SHARDS  //  EVERY PURCHASE SAVES IMMEDIATELY", Vector2(640, 48), 1, C_MUTED, 1, Color(0, 0, 0, 0.6))
	for ci in Data.CURRENCY_IDS.size():
		var cid: String = str(Data.CURRENCY_IDS[ci])
		_workshop_currency_chip(Vector2(268.0 + float(ci) * 188.0, 64.0), Vector2(180.0, 26.0), cid, int(pm.currency(cid)))
	var mouse: Vector2 = get_local_mouse_position()
	for i in Data.meta_count():
		_draw_workshop_card(i, pm, mouse)
	# lifetime strip
	_panel(Rect2(49, 570, 1184, 58), C_BORDER, Color("#0c1024"), 5.0, C_TEAL)
	var lt: Dictionary = pm.lifetime()
	var max_total: int = 0
	for mid in Data.META_UPGRADE_IDS:
		max_total += Data.meta_max_level(str(mid))
	_text("LIFETIME RECORD", Vector2(64, 579), 1, C_TEAL.lightened(0.15))
	_text("RUNS %d   VICTORIES %d   FOES %d   GOLD %d   FUSIONS %d   FISSIONS %d   EVOLUTIONS %d" % [
		int(lt.get("runs", 0)), int(lt.get("victories", 0)), int(lt.get("kills", 0)), int(lt.get("gold_collected", 0)),
		int(lt.get("fusions", 0)), int(lt.get("fissions", 0)), int(lt.get("evolutions", 0)),
	], Vector2(64, 595), 1, C_TEXT)
	_text("BEST %06d   BEST WAVE %02d   META LEVELS %d / %d   %s" % [
		int(pm.best_score()), int(pm.best_wave()), int(pm.total_meta_levels()), max_total,
		("SAVED TO " + str(pm.storage_path).to_upper()) if bool(pm.disk_enabled) else "IN-MEMORY PROFILE",
	], Vector2(64, 609), 1, C_MUTED)
	# feedback message / default hint
	if _workshop_message != "" and _workshop_message_t > 0.0:
		var ma: float = clampf(_workshop_message_t / 0.5, 0.0, 1.0)
		_text(_workshop_message, Vector2(640, 640), 2, _fade(C_GOLD_HI.lerp(C_LIME, _workshop_flash), ma), 1, Color(0, 0, 0, 0.7), true)
	else:
		_text("[1]-[6] OR CLICK A CARD TO BUY  //  UPGRADES APPLY TO EVERY FUTURE RUN", Vector2(640, 640), 1, C_MUTED, 1, Color(0, 0, 0, 0.6))
	_draft_button(_workshop_close_rect(), "CLOSE [T]", "RETURN", true, _workshop_close_rect().has_point(mouse), C_GOLD)
	_text("AETHER = 5 UNSPENT RUN GOLD AT SETTLEMENT   //   SHARDS BANK ON VICTORY OR GAME OVER", Vector2(640, 706), 1, C_DIM, 1, Color(0, 0, 0, 0.6))


func _workshop_currency_chip(pos: Vector2, size: Vector2, cid: String, amount: int) -> void:
	var col: Color = Data.currency_color(cid)
	_cut_rect(Rect2(pos.x, pos.y, size.x, size.y), 3.0, Color(0.055, 0.065, 0.15, 0.92))
	draw_rect(Rect2(pos.x + 8, pos.y + 2, size.x - 16, 1), _fade(col, 0.55))
	_draw_small_diamond(Vector2(pos.x + 16, pos.y + size.y * 0.5), 6.0, col)
	_draw_small_diamond(Vector2(pos.x + 16, pos.y + size.y * 0.5), 2.6, C_INK)
	_text(Data.currency_name(cid), Vector2(pos.x + 28, pos.y + (size.y - 7.0) * 0.5), 1, col.lightened(0.25))
	_text(str(amount), Vector2(pos.x + size.x - 10, pos.y + (size.y - 14.0) * 0.5), 2, C_TEXT, 2, Color(0, 0, 0, 0.65))


func _draw_workshop_card(i: int, pm, mouse: Vector2) -> void:
	var id: String = str(Data.META_UPGRADE_IDS[i])
	var d: Dictionary = Data.meta_upgrade(id)
	if d.is_empty():
		return
	var r: Rect2 = _workshop_card_rect(i)
	var col: Color = d.color
	var lvl: int = int(pm.meta_level(id))
	var max_lvl: int = Data.meta_max_level(id)
	var maxed: bool = lvl >= max_lvl
	var cost: Dictionary = pm.next_meta_cost(id)
	var afford: bool = (not maxed) and Data.can_afford(cost, pm.currencies())
	var hover: bool = r.has_point(mouse)
	var buy_hover: bool = (not maxed) and _workshop_buy_rect(i).has_point(mouse)
	if afford or (hover and not maxed):
		_cut_rect(Rect2(r.position.x - 3, r.position.y - 3, r.size.x + 6, r.size.y + 6), 7.0, _fade(col, (0.34 if afford else 0.16) + 0.08 * sin(_t * 5.0 + float(i))))
	var border: Color = col.lightened(0.2) if afford else (C_BORDER_HI if hover else C_BORDER)
	_panel(r, border, Color("#10142f"), 6.0, col)
	draw_rect(Rect2(r.position.x + 8, r.position.y + 4, r.size.x - 16, 4), col if not maxed else C_GOLD)
	var x: float = r.position.x + 16.0
	var y: float = r.position.y
	_text(str(d.display_name), Vector2(x, y + 12), 2, col.lightened(0.3), 0, Color(0.01, 0.01, 0.04, 0.85), true)
	_text("[%d]" % (i + 1), Vector2(r.position.x + r.size.x - 16, y + 12), 1, C_GOLD_HI, 2, Color(0, 0, 0, 0.7))
	_text(str(d.tagline), Vector2(x, y + 32), 1, C_GOLD_HI)
	# level pips
	for p in max_lvl:
		var px: float = x + float(p) * 31.0
		var on: bool = p < lvl
		draw_rect(Rect2(px, y + 46, 26, 6), col if on else Color(0.14, 0.17, 0.31, 0.95))
		if on:
			draw_rect(Rect2(px, y + 46, 26, 1), col.lightened(0.45))
	_text("LV %d / %d" % [lvl, max_lvl], Vector2(r.position.x + r.size.x - 16, y + 44), 1, C_GOLD_HI if maxed else C_MUTED, 2)
	# current effect
	_text("CURRENT BONUS", Vector2(x, y + 62), 1, C_MUTED)
	var cur_txt: String = "NOT YET FORGED"
	var cur_col: Color = C_DIM
	if lvl > 0:
		cur_txt = str(d.level_texts[lvl - 1])
		cur_col = C_TEXT
	_text(cur_txt, Vector2(x, y + 76), 1, cur_col, 0, Color(0, 0, 0, 0.5))
	# next level effect + cost
	if not maxed:
		_text("NEXT  LV %d" % (lvl + 1), Vector2(x, y + 98), 1, C_TEAL.lightened(0.15))
		var lines: Array = _wrap_text(str(d.level_texts[lvl]), 43)
		var ny: float = y + 112.0
		for li in mini(lines.size(), 2):
			_text(str(lines[li]), Vector2(x, ny), 1, C_TEXT.darkened(0.05))
			ny += 11.0
		var cx: float = x
		_text("COST", Vector2(cx, y + 144), 1, C_MUTED)
		cx += 40.0
		for cid in Data.CURRENCY_IDS:
			if not cost.has(cid):
				continue
			var cnum: int = int(cost[cid])
			var ccol: Color = Data.currency_color(str(cid))
			var have: int = int(pm.currency(str(cid)))
			var ok_c: bool = have >= cnum
			_draw_small_diamond(Vector2(cx + 4, y + 147), 4.4, ccol if ok_c else ccol.darkened(0.45))
			var ctxt: String = "%d" % cnum
			_text(ctxt, Vector2(cx + 12, y + 144), 1, ccol.lightened(0.25) if ok_c else C_RED.lightened(0.1))
			cx += 18.0 + float(PF.text_width(ctxt, 1)) + 10.0
	else:
		_text("MAX LEVEL REACHED", Vector2(x, y + 108), 2, C_GOLD_HI)
		_text("THIS BLESSING IS COMPLETE", Vector2(x, y + 130), 1, C_MUTED)
	# buy button
	var br: Rect2 = _workshop_buy_rect(i)
	var title: String = "MAXED" if maxed else ("BUY [%d]" % (i + 1))
	var sub: String = "COMPLETE" if maxed else ("%s LV %d" % [str(d.display_name), lvl + 1] if afford else "NEED MORE SHARDS")
	_draft_button(br, title, sub, afford, buy_hover, col)
