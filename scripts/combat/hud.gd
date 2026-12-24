extends Control
## Dark-gold RPG HUD. All layout rects, hit tests and input handling are unchanged
## from the original HUD; visuals are rendered by the shared UiSkin painters and the
## Noto typography facade (legacy helper names are kept as thin adapters).

const PF = preload("res://scripts/combat/pixel_font.gd")
const Data = preload("res://scripts/combat/combat_data.gd")
const Tokens = preload("res://scripts/ui/ui_tokens.gd")
const UiSkin = preload("res://scripts/ui/ui_skin.gd")

const W := 1280.0
const H := 720.0

# Palette aliases mirror assets/ui/theme/dark_gold_theme.tres via ui_tokens.gd.
const C_PANEL := Tokens.PANEL_BG
const C_PANEL_HI := Tokens.PANEL_TOP
const C_BORDER := Tokens.GOLD_BORDER
const C_BORDER_HI := Tokens.GOLD_HI
const C_INK := Tokens.BG_DEEP
const C_TEXT := Tokens.TEXT
const C_MUTED := Tokens.TEXT_MUTED
const C_DIM := Tokens.TEXT_DIM
const C_TEAL := Tokens.COOL
const C_TEAL_D := Tokens.COOL_DEEP
const C_GOLD := Tokens.GOLD_BORDER
const C_GOLD_HI := Tokens.GOLD_HI
const C_ORANGE := Tokens.ORANGE
const C_RED := Tokens.DANGER
const C_LIME := Tokens.SUCCESS
const C_PURPLE := Tokens.MAGIC
const C_PINK := Tokens.MAGENTA
const C_BAR_BG := Tokens.BAR_BG
const LOW_HP_WARN_RATIO := 0.30

# Optional QA-only text bounds recorder; it never changes drawing or layout.
var _ui_text_audit: bool = false
var _ui_text_log: Array = []

# Web-only virtual joysticks: left = movement, right = aim / fire direction.
const JOY_CENTER := Vector2(104.0, 560.0)
const AIM_JOY_CENTER := Vector2(1176.0, 560.0)
const JOY_OUTER_R := 62.0
const JOY_INNER_R := 55.0
const JOY_TRAVEL := 38.0
const JOY_KNOB_R := 24.0
const JOY_HIT_R := 82.0
const JOY_DEADZONE := 0.14
## Draft safety: ignore card clicks/keys briefly after a draft opens, and require a release
## if the fire mouse button was already held. Prevents accidental card auto-selection.
const DRAFT_INPUT_GUARD_MS := 300
const DRAFT_TOUCH_MOUSE_DEDUPE_MS := 80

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
# Web cursor-aim gating: while/after on-screen sticks or touch controls are in use the
# emulated mouse position (often parked on the bottom-left MOVE stick) must not steer aim.
var _joy_touch_mode: bool = false
var _cursor_aim_blocked: bool = false

var _floats: Array[Dictionary] = []
var _wrap_cache: Dictionary = {}
var _banner: Dictionary = {}
var _hit_flash: float = 0.0
var _t: float = 0.0
var _overlay_t: float = 0.0
var _last_state: String = "playing"
var _low_hp_smooth: float = 0.0
var _draft_open_msec: int = -100000
var _draft_wait_release: bool = false
var _draft_last_touch_msec: int = -100000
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
var _speed_flash: float = 0.0
var _speed_flash_mult: int = 1
var _scroll_debug_overlay: bool = false


func _ready() -> void:
	set_process(true)
	set_process_unhandled_input(true)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# UI icons use linear filtering; world/character textures are untouched.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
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
	_joy_touch_mode = false
	_cursor_aim_blocked = false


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


## True when the mouse cursor may be projected into world aim. On Web this stays false
## while/after the MOVE/AIM sticks or touch controls are in use, so starting to move with
## the left stick never drags aim toward the bottom-left stick (emulated mouse position).
func is_cursor_aim_allowed() -> bool:
	if not _joystick_enabled:
		return true
	return not (_cursor_aim_blocked or _aim_touch_mode or _joy_touch_mode)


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
func add_float_text(world_pos: Vector3, text: String, color: Color, scale: int = 2, duration: float = 0.7, kind: String = "") -> void:
	_floats.append({"pos": world_pos, "text": text, "color": color, "scale": scale, "t": 0.0, "dur": duration, "phase": randf() * 6.0, "kind": kind})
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
	_speed_flash = 0.0
	_speed_flash_mult = 1
	_scroll_debug_overlay = false
	_last_state = str(combat.state) if combat != null else "playing"
	_low_hp_smooth = 0.0
	_draft_wait_release = false
	_draft_open_msec = -100000
	_release_all_joysticks()
	_aim_touch_mode = false
	_aim_last_dir = Vector2.ZERO
	_joy_touch_mode = false
	_cursor_aim_blocked = false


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
	_draft_open_msec = Time.get_ticks_msec()
	_draft_wait_release = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_draft_last_touch_msec = -100000


func _draft_arm_now_for_test() -> void:
	_draft_open_msec = Time.get_ticks_msec() - DRAFT_INPUT_GUARD_MS - 1
	_draft_wait_release = false
	_draft_last_touch_msec = -100000


func on_draft_closed() -> void:
	_banish_mode = false
	_draft_wait_release = false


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


## Width-aware wrap for Traditional Chinese / mixed text. ASCII words stay whole, CJK
## characters may break anywhere and common closing punctuation never starts a line.
func _wrap_px(text: String, max_width: float, scale: int = 1) -> Array:
	var key: String = "%d|%d|%s" % [int(round(max_width)), scale, text]
	if _wrap_cache.has(key):
		return _wrap_cache[key]
	var lines: Array = []
	if text == "":
		_wrap_cache[key] = lines
		return lines
	if _wrap_cache.size() > 384:
		_wrap_cache.clear()
	var no_start: String = "，。、；：！？）］｝」』〉》…—·,.!?;:)]}"
	var limit: int = int(round(max_width))
	var cur: String = ""
	var i: int = 0
	var n: int = text.length()
	while i < n:
		var ch: String = text[i]
		if ch == "\n":
			lines.append(cur)
			cur = ""
			i += 1
			continue
		if ch == " " and cur == "":
			i += 1
			continue
		var tok: String = ch
		if ch.unicode_at(0) < 128 and ch != " ":
			var j: int = i + 1
			while j < n and text.unicode_at(j) < 128 and text[j] != " ":
				j += 1
			tok = text.substr(i, j - i)
		if cur == "":
			cur = tok
		else:
			var cand: String = cur + tok
			if PF.text_width(cand, scale) <= limit or no_start.contains(ch):
				cur = cand
			else:
				lines.append(cur.rstrip(" "))
				cur = tok.lstrip(" ")
		i += tok.length()
	if cur != "":
		lines.append(cur)
	_wrap_cache[key] = lines
	return lines


func _draw_paragraph(text: String, start: Vector2, max_width: float, scale: int, color: Color, align: int = 0, line_gap: int = 2) -> float:
	var lines: Array = _wrap_px(text, max_width, scale)
	var line_h: float = float(PF.line_height(scale) + line_gap)
	var y: float = start.y
	for ln in lines:
		_text(str(ln), Vector2(start.x, y), scale, color, align, Color(0.02, 0.02, 0.06, 0.55))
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
				if _joystick_enabled:
					# Don't project the stale card-tap/mouse position into world aim on frame 1:
					# touch runs stay in touch aim mode; mouse runs resume on first real mouse move.
					_cursor_aim_blocked = true
					if event is InputEventScreenTouch:
						_joy_touch_mode = true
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
		_workshop_message = "%s 已達最高等級" % nm
		_workshop_message_t = 1.9
		combat._sfx("deny", 1.0)
		return false
	if not pm.buy_meta(id):
		_workshop_message = "碎片不足，無法鍛造 %s" % nm
		_workshop_message_t = 1.9
		combat._sfx("deny", 1.0)
		return false
	_workshop_message = "%s 已鍛造至等級 %d ／ 已儲存至檔案" % [nm, pm.meta_level(id)]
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
			return "debug_boss"
		KEY_F6:
			return "cutout_toggle"
		KEY_F7:
			return "layout_toggle"
		KEY_F8:
			return "scroll_debug_x2"
		KEY_F9:
			return "scroll_debug_overlay"
	return ""


## F9 scroll/debug overlay state (default OFF).
func toggle_scroll_debug_overlay() -> bool:
	_scroll_debug_overlay = not _scroll_debug_overlay
	return _scroll_debug_overlay


func is_scroll_debug_overlay_visible() -> bool:
	return _scroll_debug_overlay


## Top-left free corner (left panel starts y=116, banner starts y=154, speed cluster x>=1146).
func _scroll_debug_overlay_rect() -> Rect2:
	return Rect2(8.0, 6.0, 304.0, 64.0)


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
	var now_msec: int = Time.get_ticks_msec()
	var in_guard: bool = (now_msec - _draft_open_msec) < DRAFT_INPUT_GUARD_MS
	if event is InputEventKey and event.pressed and not event.echo:
		if in_guard:
			# Swallow stray movement/fire keys while the card overlay is still arming.
			accept_event()
			return true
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
		return false
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT:
			return false
		if not event.pressed:
			# Releasing the fire click (re)arms pointer selection without choosing anything.
			_draft_wait_release = false
			accept_event()
			return true
		if in_guard or _draft_wait_release or (now_msec - _draft_last_touch_msec) <= DRAFT_TOUCH_MOUSE_DEDUPE_MS:
			accept_event()
			return true
	elif event is InputEventScreenTouch:
		if not event.pressed:
			_draft_wait_release = false
			accept_event()
			return true
		if in_guard:
			accept_event()
			return true
		_draft_last_touch_msec = now_msec
	else:
		return false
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
	# Top-right 2X / 3X speed buttons (gameplay, unpaused, no modal open).
	if _handle_speed_input(event):
		return
	if _joystick_enabled and _handle_joystick_pointer(event):
		return
	if _joystick_enabled:
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			# Any touch input takes over from the mouse cursor; emulated mouse motion from a
			# phone browser must never re-enable cursor aim during this run.
			_joy_touch_mode = true
			_cursor_aim_blocked = true
		elif event is InputEventMouseMotion and not _joy_touch_mode and not _aim_touch_mode and not _joy_active and not _aim_joy_active:
			# Real desktop mouse movement resumes cursor aim after a mouse-dragged stick.
			_cursor_aim_blocked = false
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
		_draft_wait_release = false


# ---------------------------------------------------------------------------
# Web virtual joystick input (touch + mouse drag, multi-touch safe)
# ---------------------------------------------------------------------------
func _is_on_joystick(pos: Vector2) -> bool:
	return pos.distance_to(JOY_CENTER) <= JOY_HIT_R


func _begin_joystick(pointer_id: int, pos: Vector2) -> void:
	_joy_active = true
	_joy_pointer = pointer_id
	if pointer_id >= 0:
		_joy_touch_mode = true
	else:
		_joy_touch_mode = false
	_cursor_aim_blocked = true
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
	if pointer_id >= 0:
		_joy_touch_mode = true
		_cursor_aim_blocked = true
	else:
		_joy_touch_mode = false
		_cursor_aim_blocked = false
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


## True while the top-right 2X/3X buttons accept clicks/touches (in-run only, no modal/pause).
func _speed_controls_available() -> bool:
	if combat == null or str(combat.state) != "playing" or get_tree().paused:
		return false
	if combat.fusion_manager != null and bool(combat.fusion_manager.reactor_open):
		return false
	if combat.upgrade_manager != null and bool(combat.upgrade_manager.draft_active):
		return false
	if _workshop_open:
		return false
	return true


## Top-right speed toggle rectangles: 2X [1146..1202], 3X [1208..1264], y 26..60.
func _speed_button_rect(mult: int) -> Rect2:
	var slot: int = 0 if mult <= 2 else 1
	var x0: float = W - 16.0 - 56.0 * 2.0 - 6.0
	return Rect2(x0 + float(slot) * 62.0, 26.0, 56.0, 34.0)


## Whole top-right speed control footprint (caption + both buttons), for layout tests.
func _speed_controls_rect() -> Rect2:
	var first: Rect2 = _speed_button_rect(2)
	var last: Rect2 = _speed_button_rect(3)
	return Rect2(first.position.x, 8.0, last.end.x - first.position.x, last.end.y - 8.0)


func _speed_caption_text() -> String:
	var speed: int = int(combat.get_game_speed()) if combat != null and combat.has_method("get_game_speed") else 1
	return "速度 %dX" % speed


func _handle_speed_input(event: InputEvent) -> bool:
	if not _speed_controls_available():
		return false
	var pos := Vector2(-1.0, -1.0)
	var pressed: bool = false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			pos = mb.position
			pressed = true
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			pos = st.position
			pressed = true
	if not pressed:
		return false
	for mult in [2, 3]:
		if _speed_button_rect(int(mult)).has_point(pos):
			_press_speed_button(int(mult))
			accept_event()
			return true
	return false


func _press_speed_button(mult: int) -> void:
	if combat == null:
		return
	var applied: int = 1
	if combat.has_method("toggle_game_speed"):
		applied = int(combat.toggle_game_speed(mult))
	elif combat.has_method("set_game_speed"):
		var current: int = int(combat.get_game_speed()) if combat.has_method("get_game_speed") else 1
		applied = int(combat.set_game_speed(1 if current == mult else mult))
	_speed_flash = 1.0
	_speed_flash_mult = applied
	if combat.has_method("_sfx"):
		combat._sfx("select", 0.95 + 0.12 * float(applied))


func _draw_speed_controls() -> void:
	if not _speed_controls_available() or combat == null or not combat.has_method("get_game_speed"):
		return
	var speed: int = int(combat.get_game_speed())
	var bounds: Rect2 = _speed_controls_rect()
	var cx: float = bounds.position.x + bounds.size.x * 0.5
	var cap: String = _speed_caption_text()
	var cap_col: Color = C_MUTED
	if speed == 2:
		cap_col = C_TEAL.lightened(0.18)
	elif speed == 3:
		cap_col = C_ORANGE.lightened(0.15)
	if _speed_flash > 0.0:
		cap_col = cap_col.lerp(C_TEXT, _speed_flash * 0.6)
	_text(cap, Vector2(cx, 9.0), 1, cap_col, 1, Color(0.02, 0.02, 0.06, 0.82))
	var cap_w: float = float(PF.text_width(cap, 1))
	_draw_small_diamond(Vector2(cx - cap_w * 0.5 - 8.0, 12.5), 2.4, _fade(cap_col, 0.85))
	_draw_small_diamond(Vector2(cx + cap_w * 0.5 + 8.0, 12.5), 2.4, _fade(cap_col, 0.85))
	var mouse: Vector2 = get_local_mouse_position()
	for mult in [2, 3]:
		var m: int = int(mult)
		var r: Rect2 = _speed_button_rect(m)
		var active: bool = speed == m
		var hover: bool = r.has_point(mouse) and _speed_controls_available()
		var accent: Color = C_TEAL if m == 2 else C_ORANGE
		var flash: float = _speed_flash if _speed_flash_mult == m else 0.0
		var pressed: bool = hover and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		var state: String = "normal"
		if active:
			state = "selected"
		elif pressed:
			state = "pressed"
		elif hover or flash > 0.0:
			state = "hover"
		UiSkin.draw_gold_button(self, r, state, 1.0)
		var pip := Vector2(r.position.x + 11.0, r.position.y + r.size.y * 0.5)
		_draw_small_diamond(pip, 3.2 + 0.4 * flash, Color("#2A1B08") if active else accent.lightened(0.28))
		var txt_col: Color = Color("#241909") if active else (C_GOLD_HI if (hover or flash > 0.0) else C_TEXT)
		_text("%dX" % m, Vector2(r.position.x + 32.0, r.position.y + 10.0), 2, txt_col, 1, Color(0.02, 0.02, 0.06, 0.88), false)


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
	# smooth low-health warning level: starts below 35% HP and reaches full strength at 25%.
	var target_low: float = 0.0
	if combat.player != null and str(combat.state) == "playing" and bool(combat.player.alive):
		var hp_ratio: float = float(combat.player.hp) / maxf(1.0, float(combat.player.max_hp))
		if hp_ratio < 0.35:
			target_low = clampf((0.35 - hp_ratio) / 0.10, 0.0, 1.0)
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
	_speed_flash = maxf(0.0, _speed_flash - delta * 3.2)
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


func _cut_rect(r: Rect2, cut: float, color: Color) -> void:
	# Shared rounded anti-aliased fill. `cut` becomes a soft corner radius kept inside r.
	if color.a <= 0.001 or r.size.x <= 0.01 or r.size.y <= 0.01:
		return
	UiSkin.draw_round(self, r, color, clampf(cut + 1.0, 2.0, 9.0))


func _panel(r: Rect2, border: Color = C_BORDER, fill: Color = C_PANEL, cut: float = 5.0, accent: Color = Color(0, 0, 0, 0), alpha: float = 1.0) -> void:
	# Rounded navy/purple gradient, 1px gold border, inner glow, contained corner stars.
	UiSkin.draw_panel(self, r, border, accent, alpha, "", clampf(cut + 2.0, 5.0, 10.0))


func _bar(r: Rect2, ratio: float, color: Color, segments: int = 0, alpha: float = 1.0, bg: Color = C_BAR_BG, _border: Color = C_INK) -> void:
	var edge := Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.72)
	UiSkin.draw_bar(self, r, ratio, color, bg, edge, false, segments, alpha)


## Vertical gauge filled from the bottom up (used by the left combat vital column).
func _vbar(r: Rect2, ratio: float, color: Color, segments: int = 0, alpha: float = 1.0, bg: Color = C_BAR_BG, _border: Color = C_INK) -> void:
	var edge := Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.72)
	UiSkin.draw_bar(self, r, ratio, color, bg, edge, true, segments, alpha)


func ui_text_audit_begin() -> void:
	_ui_text_log.clear()
	_ui_text_audit = true


func ui_text_audit_end() -> Array:
	_ui_text_audit = false
	return _ui_text_log.duplicate(true)


func _text(text: String, pos: Vector2, scale: int, color: Color, align: int = 0, shadow: Color = Color(0, 0, 0, 0.55), outline: bool = false) -> void:
	PF.draw_text(self, text, pos, scale, color, align, shadow, outline)
	if _ui_text_audit:
		var tw: float = float(PF.text_width(text, scale))
		var th: float = float(PF.line_height(scale))
		var tx0: float = pos.x - (tw * 0.5 if align == 1 else (tw if align == 2 else 0.0))
		_ui_text_log.append({
			"text": text, "scale": scale, "align": align,
			"rect": [tx0, pos.y - 2.0, tw, th + 4.0],
			"out_of_screen": tx0 < 0.0 or tx0 + tw > W or pos.y < 0.0 or pos.y + th > H + 2.0,
		})


func _draw_sigil(pos: Vector2, px: float, alpha: float = 1.0) -> void:
	# Original vector star emblem inside the same 9*px slot as the legacy sigil.
	var box := Rect2(pos.x, pos.y, px * 9.0, px * 9.0)
	var glow := Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.16 * alpha)
	UiSkin.draw_round(self, box.grow(2.0), Color(0, 0, 0, 0.20 * alpha), box.size.x * 0.5, Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.55 * alpha), 1.0, true)
	UiSkin.draw_round(self, box.grow(0.0), glow, box.size.x * 0.5, Color(C_GOLD_HI.r, C_GOLD_HI.g, C_GOLD_HI.b, 0.38 * alpha), 1.0, true)
	UiSkin.draw_icon(self, "star_emblem", box, Color(C_GOLD_HI.r, C_GOLD_HI.g, C_GOLD_HI.b, minf(1.0, alpha)))


func _draw_orb_icon(pos: Vector2, px: float, color: Color, dim: bool = false, alpha: float = 1.0) -> void:
	# Original vector orb inside the same 9*px icon slot, tinted by the ball colour.
	var box := Rect2(pos.x, pos.y, px * 9.0, px * 9.0)
	var tint: Color = Color(0.52, 0.49, 0.60, 0.72) if dim else color.lightened(0.25)
	tint.a = minf(1.0, alpha)
	UiSkin.draw_icon(self, "orb_ball", box, tint)


func _draw_small_diamond(center: Vector2, size: float, color: Color) -> void:
	if color.a <= 0.001 or size <= 0.0:
		return
	var pts := PackedVector2Array([
		Vector2(center.x, center.y - size), Vector2(center.x + size, center.y),
		Vector2(center.x, center.y + size), Vector2(center.x - size, center.y),
	])
	draw_colored_polygon(pts, color)
	# Anti-aliased edge to keep the vector ornament crisp at tiny sizes.
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), color, 0.75, true)


func _fmt_time(sec: float) -> String:
	var s: int = int(sec)
	return "%02d:%02d" % [s / 60, s % 60]


func _draw_currency_icon(center: Vector2, size: float, color: Color, alpha: float = 1.0) -> void:
	# Original gem icon fitted to the legacy diamond marker's optical box; centre unchanged.
	var side: float = size * 2.5
	var box := Rect2(center.x - side * 0.5, center.y - side * 0.5, side, side)
	UiSkin.draw_icon(self, "currency", box, Color(color.r, color.g, color.b, minf(1.0, color.a) * alpha))


# ---------------------------------------------------------------------------
# Smooth vector joystick base (same centre, radii and hit zones as before)
# ---------------------------------------------------------------------------
func _ui_disc(center: Vector2, radius: float, color: Color, _step: float = 4.0) -> void:
	if color.a <= 0.001 or radius <= 0.0:
		return
	UiSkin.draw_round(self, Rect2(center.x - radius, center.y - radius, radius * 2.0, radius * 2.0), color, radius, Color(0, 0, 0, 0), 0.0, true)


func _draw_chevron(center: Vector2, dir: float, color: Color) -> void:
	if color.a <= 0.001:
		return
	var icon_name: String = "arrow_right" if dir > 0.0 else "arrow_left"
	var box := Rect2(center.x - 14.0, center.y - 14.0, 28.0, 28.0)
	UiSkin.draw_icon(self, icon_name, box, color)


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
	UiSkin.draw_icon(self, "arrow_up", Rect2(c.x - 9.0, c.y - 50.0, 18.0, 18.0), ucol)
	UiSkin.draw_icon(self, "arrow_down", Rect2(c.x - 9.0, c.y + 32.0, 18.0, 18.0), dcol)

	# shadow + circular rune base
	_ui_disc(c + Vector2(3.0, 4.0), JOY_OUTER_R, Color(0.0, 0.0, 0.0, 0.38 * a))
	_ui_disc(c, JOY_OUTER_R, _fade(C_GOLD if _joy_active else C_BORDER_HI, a))
	_ui_disc(c, JOY_INNER_R, _fade(Color("#0b0f25"), 0.94 * a))
	_ui_disc(c, JOY_INNER_R - 8.0, _fade(Color("#111834"), 0.88 * a))
	# cardinal guide ticks (2D analog movement)
	var ticks: Array[Vector2] = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]
	for dir in ticks:
		var lit: bool = (dir.x < 0.0 and moving_left) or (dir.x > 0.0 and moving_right) or (dir.y < 0.0 and moving_up) or (dir.y > 0.0 and moving_down)
		var tc: Color = _fade(C_TEAL, 0.85 * a) if lit else _fade(C_BORDER_HI, 0.6 * a)
		_ui_disc(Vector2(c.x + dir.x * 44.0, c.y + dir.y * 44.0), 2.6, tc)

	# snap the knob to a 2px grid so the circular rings stay visually stable while dragging
	var kc: Vector2 = c + Vector2(round(_joy_offset.x * 0.5) * 2.0, round(_joy_offset.y * 0.5) * 2.0)
	_ui_disc(kc + Vector2(2.0, 3.0), JOY_KNOB_R, Color(0.0, 0.0, 0.0, 0.42 * a))
	_ui_disc(kc, JOY_KNOB_R, _fade(C_GOLD if _joy_active else C_BORDER_HI, a))
	_ui_disc(kc, JOY_KNOB_R - 4.0, _fade(Color("#1b8d98") if _joy_active else Color("#1d3358"), a))
	_ui_disc(kc, JOY_KNOB_R - 9.0, _fade(Color("#27aab0") if _joy_active else Color("#22436b"), a))
	# soft inner rim highlight
	draw_arc(kc, JOY_KNOB_R - 7.0, PI * 1.08, PI * 1.56, 18, _fade(C_GOLD_HI, 0.62 * a), 2.4, true)
	# diamond sigil on the knob
	_draw_small_diamond(kc, 8.0, _fade(C_GOLD_HI if _joy_active else C_TEAL, a))
	_draw_small_diamond(kc, 3.0, _fade(Color("#5a3b12") if _joy_active else C_INK, a * 0.9))

	# caption
	_text("移動", Vector2(c.x, 625.0), 1, _fade(C_GOLD_HI if _joy_active else C_MUTED, (1.0 if _joy_active else 0.85) * a), 1, Color(0.0, 0.0, 0.0, 0.6 * a))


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
	UiSkin.draw_icon(self, "arrow_up", Rect2(c.x - 9.0, c.y - 50.0, 18.0, 18.0), ucol)
	UiSkin.draw_icon(self, "arrow_down", Rect2(c.x - 9.0, c.y + 32.0, 18.0, 18.0), dcol)

	# shadow + circular rune base (warm rim distinguishes aim from movement)
	_ui_disc(c + Vector2(3.0, 4.0), JOY_OUTER_R, Color(0.0, 0.0, 0.0, 0.38 * a))
	_ui_disc(c, JOY_OUTER_R, _fade(C_GOLD_HI if active_here else C_BORDER_HI, a))
	_ui_disc(c, JOY_INNER_R, _fade(Color("#140f24"), 0.94 * a))
	_ui_disc(c, JOY_INNER_R - 8.0, _fade(Color("#1a1533"), 0.88 * a))
	# cardinal guide ticks (4-way aim)
	var ticks: Array[Vector2] = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]
	for dir in ticks:
		var lit: bool = (dir.x < 0.0 and aiming_left) or (dir.x > 0.0 and aiming_right) or (dir.y < 0.0 and aiming_up) or (dir.y > 0.0 and aiming_down)
		var tc: Color = _fade(C_ORANGE.lightened(0.2), 0.9 * a) if lit else _fade(C_BORDER_HI, 0.6 * a)
		_ui_disc(Vector2(c.x + dir.x * 44.0, c.y + dir.y * 44.0), 2.6, tc)
	# tiny reticule marks at center
	draw_line(Vector2(c.x - 10.0, c.y), Vector2(c.x + 10.0, c.y), _fade(C_ORANGE.darkened(0.2), 0.7 * a), 1.5, true)
	draw_line(Vector2(c.x, c.y - 10.0), Vector2(c.x, c.y + 10.0), _fade(C_ORANGE.darkened(0.2), 0.7 * a), 1.5, true)
	_ui_disc(Vector2(c.x, c.y), 3.4, _fade(C_GOLD_HI if active_here else C_ORANGE, (0.95 if active_here else 0.7) * a))

	# knob
	var kc: Vector2 = c + Vector2(round(_aim_joy_offset.x * 0.5) * 2.0, round(_aim_joy_offset.y * 0.5) * 2.0)
	_ui_disc(kc + Vector2(2.0, 3.0), JOY_KNOB_R, Color(0.0, 0.0, 0.0, 0.42 * a))
	_ui_disc(kc, JOY_KNOB_R, _fade(C_GOLD_HI if active_here else C_BORDER_HI, a))
	_ui_disc(kc, JOY_KNOB_R - 4.0, _fade(Color("#a64b22") if active_here else Color("#3a2438"), a))
	_ui_disc(kc, JOY_KNOB_R - 9.0, _fade(Color("#ff9a3d") if active_here else Color("#4a3048"), a))
	draw_arc(kc, JOY_KNOB_R - 7.0, PI * 1.08, PI * 1.56, 18, _fade(C_GOLD_HI, 0.62 * a), 2.4, true)
	_draw_small_diamond(kc, 8.0, _fade(C_GOLD_HI if active_here else C_TEAL, a))
	_draw_small_diamond(kc, 3.0, _fade(Color("#4f250f") if active_here else C_INK, a * 0.9))

	# caption
	_text("瞄準 / 射擊", Vector2(c.x, 625.0), 1, _fade(C_GOLD_HI if active_here else C_ORANGE.lightened(0.15), (1.0 if active_here else 0.9) * a), 1, Color(0.0, 0.0, 0.0, 0.6 * a))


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
	_draw_elite_overlays()
	_draw_floats()
	_draw_side_hud()
	_draw_speed_controls()
	_draw_low_hp_warning()
	if _scroll_debug_overlay:
		_draw_scroll_debug_overlay()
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


## Dashed aim preview: only the first (gold) aim segment is drawn. Reflected bounce
## segments are intentionally hidden; the first wall/top bounce marker is still shown.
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
	for i in range(mini(1, screen_pts.size() - 1)):
		var a: Vector2 = screen_pts[i]
		var b: Vector2 = screen_pts[i + 1]
		var length: float = a.distance_to(b)
		if length < 3.0:
			continue
		var col: Color = C_GOLD
		var alpha: float = 0.95
		var dir: Vector2 = (b - a) / length
		var t: float = 0.0
		var dash: float = 11.0
		var gap: float = 8.0
		while t < length:
			var t2: float = minf(length, t + dash)
			draw_line(a + dir * t, a + dir * t2, Color(col.r, col.g, col.b, alpha), 2.0)
			t += dash + gap
		_ui_disc(b, 2.2, Color(col.r, col.g, col.b, alpha))
	# bounce point rune diamond
	for i in range(1, screen_pts.size() - 1):
		var c: Vector2 = screen_pts[i]
		_ui_disc(c, 6.0, Color(0.03, 0.03, 0.08, 0.6))
		_draw_small_diamond(c, 4.5, C_GOLD_HI)
		_draw_small_diamond(c, 1.8, C_INK)


func _draw_enemy_bars() -> void:
	# Enemy health bars above monsters were removed (function name kept for tooling
	# compatibility). Only the attack-windup "!" telegraph stays above non-boss foes.
	for e in combat.enemies:
		if e == null or not is_instance_valid(e) or e.is_dead or e.is_boss:
			continue
		if float(e.windup_left) <= 0.0:
			continue
		var top_y: float = float(e.visual_top_y) if float(e.visual_top_y) > 0.1 else float(e.bar_height)
		var wp := Vector3(float(e.position.x), top_y + 0.30, float(e.position.z))
		if camera.is_position_behind(wp):
			continue
		var sp: Vector2 = camera.unproject_position(wp)
		var pulse: float = 0.6 + 0.4 * sin(_t * 26.0)
		_text("!", Vector2(sp.x, round(sp.y - 9.0) - 17.0), 2, Color(1.0, 0.42 + 0.25 * pulse, 0.35, 1.0), 1, Color(0.1, 0.01, 0.02, 0.9))


## Elite monsters: gold glowing base rim (matching their footprint) + a small crown above
## the head. Drawn as a world-anchored overlay so no UI layout / HUD rects change.
func _draw_elite_overlays() -> void:
	if camera == null or combat == null:
		return
	var gold := Color("#FFD166")
	var pulse: float = 0.78 + 0.22 * sin(_t * 5.4)
	for e in combat.enemies:
		if e == null or not is_instance_valid(e) or bool(e.is_dead) or not bool(e.is_elite):
			continue
		var hx: float = float(e.hit_half_extents.x)
		var hz: float = float(e.hit_half_extents.y)
		var ex: float = float(e.position.x)
		var ez: float = float(e.position.z)
		var corners: Array = [
			Vector3(ex - hx, 0.065, ez - hz), Vector3(ex + hx, 0.065, ez - hz),
			Vector3(ex + hx, 0.065, ez + hz), Vector3(ex - hx, 0.065, ez + hz),
		]
		var pts := PackedVector2Array()
		var hidden: bool = false
		for c in corners:
			if camera.is_position_behind(c):
				hidden = true
				break
			pts.append(camera.unproject_position(c))
		if not hidden and pts.size() == 4:
			pts.append(pts[0])
			draw_polyline(pts, Color(0.07, 0.04, 0.02, 0.92), 8.5, true)
			draw_polyline(pts, Color(gold.r, gold.g, gold.b, 0.95 * pulse), 4.2, true)
			draw_polyline(pts, Color(1.0, 0.96, 0.72, 0.85), 1.5, true)
		var top_y: float = float(e.visual_top_y) if float(e.visual_top_y) > 0.1 else float(e.bar_height)
		var head := Vector3(ex, top_y + 0.36, ez)
		if camera.is_position_behind(head):
			continue
		var sp: Vector2 = camera.unproject_position(head)
		var s: float = clampf(hx * 11.0, 8.0, 22.0)
		var cy: float = sp.y - 8.0
		var crown := PackedVector2Array([
			Vector2(sp.x - s, cy + s * 0.42), Vector2(sp.x - s * 0.82, cy - s * 0.42),
			Vector2(sp.x - s * 0.30, cy + s * 0.02), Vector2(sp.x, cy - s * 0.72),
			Vector2(sp.x + s * 0.30, cy + s * 0.02), Vector2(sp.x + s * 0.82, cy - s * 0.42),
			Vector2(sp.x + s, cy + s * 0.42),
		])
		var outline := PackedVector2Array()
		for cp in crown:
			outline.append(cp + Vector2(0.0, s * 0.12))
		draw_colored_polygon(outline, Color(0.06, 0.03, 0.02, 0.9))
		draw_colored_polygon(crown, Color(gold.r, gold.g, gold.b, 1.0))
		var c2 := crown.duplicate()
		c2.append(crown[0])
		draw_polyline(c2, Color(0.08, 0.04, 0.02, 0.95), 3.0, true)
		draw_circle(Vector2(sp.x, cy + s * 0.20), maxf(2.0, s * 0.14), Color(1.0, 0.55, 0.82, 0.95))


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
		match str(f.get("kind", "")):
			"normal":
				col = _fade(Tokens.TEXT, alpha)
			"crit":
				col = _fade(Tokens.GOLD_HI, alpha)
			"magic":
				col = _fade(Tokens.MAGIC.lightened(0.28), alpha)
		var y: float = round(sp.y - 18.0 - 42.0 * (1.0 - pow(1.0 - e, 2.2)))
		_text(str(f.text), Vector2(round(sp.x), y), sc, col, 1, Color(0.01, 0.015, 0.05, 0.85 * alpha), false)


# ---------------------------------------------------------------------------
# Combat side HUD: vertical player vitals (left) + vertical combat progress (right)
# ---------------------------------------------------------------------------
func _player_vital_panel_rect() -> Rect2:
	return Rect2(16.0, 116.0, 82.0, 350.0)


func _combat_progress_panel_rect() -> Rect2:
	return Rect2(1182.0, 116.0, 82.0, 350.0)


func _player_hp_bar_rect() -> Rect2:
	return Rect2(35.0, 146.0, 30.0, 224.0)


func _player_xp_bar_rect() -> Rect2:
	return Rect2(71.0, 146.0, 8.0, 224.0)


func _segment_rail_rect() -> Rect2:
	return Rect2(1194.0, 188.0, 58.0, 16.0)


func _segment_progress_rect() -> Rect2:
	return Rect2(1194.0, 216.0, 58.0, 8.0)


func _segment_cell_rect(i: int) -> Rect2:
	var rr: Rect2 = _segment_rail_rect()
	var gap: float = 2.0
	var cw: float = (rr.size.x - gap * 2.0) / 3.0
	return Rect2(rr.position.x + float(i) * (cw + gap), rr.position.y + 2.0, cw, rr.size.y - 4.0)


func _segment_marker_pos(i: int) -> Vector2:
	var c: Rect2 = _segment_cell_rect(clampi(i, 0, 2))
	return Vector2(c.position.x + c.size.x - 1.0, c.position.y + c.size.y * 0.5)


func _segment_marker_label(i: int) -> String:
	return "終" if i == 2 else "%d" % (i + 1)


func _boss_bar_rect() -> Rect2:
	return Rect2(1194.0, 398.0, 58.0, 14.0)


func _stage_status_label(sd) -> String:
	if sd == null:
		return "待命"
	match str(sd.state):
		"segment":
			return "狩獵中"
		"boss_warning":
			return "首領警報"
		"miniboss":
			return "小首領"
		"expanding":
			return "喘息中"
		"final_boss":
			return "重壓中！" if bool(sd.pressure_started) else "最終首領"
		"victory":
			return "已通關"
		"defeat":
			return "已敗北"
	return "待命"


func _draw_side_hud() -> void:
	_draw_player_vital_hud()
	_draw_combat_progress_hud()


## Low-HP warning helpers (also used by QA/tests). The badge overlays the HUD without
## changing any official layout rects, and stays clear of the banner / debug / speed clusters.
func is_low_hp_warning_active() -> bool:
	if combat == null or combat.player == null or str(combat.state) != "playing":
		return false
	var p = combat.player
	return bool(p.alive) and float(p.max_hp) > 0.0 and (float(p.hp) / float(p.max_hp)) <= LOW_HP_WARN_RATIO + 0.0001


func _low_hp_warning_rect() -> Rect2:
	return Rect2(520.0, 62.0, 240.0, 36.0)


func _draw_low_hp_warning() -> void:
	if not is_low_hp_warning_active():
		return
	var p = combat.player
	var ratio: float = clampf(float(p.hp) / maxf(1.0, float(p.max_hp)), 0.0, 1.0)
	var pulse: float = 0.5 + 0.5 * sin(_t * 9.0)
	var urgency: float = clampf((LOW_HP_WARN_RATIO - ratio) / maxf(0.01, LOW_HP_WARN_RATIO), 0.0, 1.0)
	# 1) Pulsing red frame around the player vital panel.
	var pr: Rect2 = _player_vital_panel_rect()
	UiSkin.draw_round(self, pr.grow(2.0 + pulse * 1.5), Color(0, 0, 0, 0), 10.0, _fade(C_RED, 0.35 + 0.40 * pulse), 2.0)
	UiSkin.draw_round(self, pr.grow(4.0 + pulse * 2.0), Color(0, 0, 0, 0), 12.0, _fade(C_RED, 0.12 + 0.20 * pulse + 0.10 * urgency), 1.5)
	# 2) Top-center warning badge.
	var r: Rect2 = _low_hp_warning_rect()
	_panel(r.grow(1.0 + pulse * 1.5), _fade(C_RED, 0.72 + 0.26 * pulse), Color(0.16, 0.025, 0.065, 0.92), 6.0, C_RED, 0.96)
	var txt_col := Color(1.0, 0.78 + 0.20 * pulse, 0.80 + 0.18 * pulse, 1.0)
	_text("!! 血量過低 !!", Vector2(r.position.x + r.size.x * 0.5, r.position.y + 9.0), 2, txt_col, 1, Color(0.12, 0.0, 0.03, 0.95))
	# 3) Flashing side blocks beside the badge.
	var side_a: float = 0.45 + 0.55 * pulse
	_cut_rect(Rect2(r.position.x - 12.0 - 3.0 * pulse, r.position.y + 12.0, 5.0, 12.0), 2.0, _fade(C_RED, side_a))
	_cut_rect(Rect2(r.end.x + 7.0 + 3.0 * pulse, r.position.y + 12.0, 5.0, 12.0), 2.0, _fade(C_RED, side_a))


## Left vertical column: warden name, vertical HP gauge, thin XP gauge, level, HP numbers
## and autofire status. Replaces the old top-left panel; bottom row / top-right panels are gone.
func _draw_player_vital_hud() -> void:
	var p = combat.player
	if p == null:
		return
	var r: Rect2 = _player_vital_panel_rect()
	var cx: float = r.position.x + r.size.x * 0.5
	var top: float = r.position.y
	var ch = combat.character
	var char_name: String = str(ch.display_name) if ch != null else "守夜者"
	var char_col: Color = ch.color if ch != null else C_TEAL
	_panel(r, C_BORDER, C_PANEL, 5.0, char_col)
	_text(char_name, Vector2(cx, top + 8.0), 1, char_col.lightened(0.34), 1, Color(0.02, 0.02, 0.06, 0.75))
	draw_rect(Rect2(r.position.x + 10.0, top + 21.0, r.size.x - 20.0, 1.0), _fade(C_BORDER, 0.85))

	var hp: float = float(p.hp)
	var max_hp: float = float(p.max_hp)
	var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	var hp_col: Color = C_LIME
	if ratio <= 0.35:
		hp_col = C_RED.lerp(C_ORANGE, 0.5 + 0.5 * sin(_t * 8.0))
	elif ratio <= 0.6:
		hp_col = C_GOLD
	if _heal_flash > 0.0:
		hp_col = hp_col.lerp(C_LIME, clampf(_heal_flash, 0.0, 1.0) * 0.65)
	var hp_r: Rect2 = _player_hp_bar_rect()
	if ratio <= 0.35 and bool(p.alive):
		var la: float = 0.35 + 0.3 * (0.5 + 0.5 * sin(_t * 8.0))
		UiSkin.draw_round(self, hp_r.grow(3.0), Color(0, 0, 0, 0), 6.0, _fade(C_RED, la * 0.55), 2.0)
	if _heal_flash > 0.0:
		UiSkin.draw_round(self, hp_r.grow(4.0), Color(0, 0, 0, 0), 7.0, _fade(C_LIME, 0.50 * clampf(_heal_flash, 0.0, 1.0)), 2.0)
	_vbar(hp_r, ratio, hp_col, 4, 1.0)

	var um = combat.upgrade_manager
	var lv: int = int(um.level) if um != null else 1
	var xp_r: float = um.xp_ratio() if um != null else 0.0
	var xp_col: Color = C_PURPLE.lerp(C_GOLD_HI, 0.45 + 0.25 * sin(_t * 5.0))
	_vbar(_player_xp_bar_rect(), xp_r, xp_col, 4, 1.0)
	_text("等級 %02d" % lv, Vector2(cx, top + 260.0), 1, C_GOLD_HI if _level_flash > 0.0 else C_TEAL.lightened(0.25), 1, Color(0.02, 0.02, 0.06, 0.7))
	draw_rect(Rect2(r.position.x + 10.0, top + 276.0, r.size.x - 20.0, 1.0), _fade(C_BORDER, 0.85))

	var hp_num_col: Color = (C_TEXT if ratio > 0.35 else Color("#ffd7dc")).lerp(C_LIME, clampf(_heal_flash, 0.0, 1.0) * 0.85)
	_text(str(int(ceil(hp))), Vector2(cx, top + 284.0), 2, hp_num_col, 1, Color(0.02, 0.02, 0.06, 0.7))
	_text("/ %d" % int(max_hp), Vector2(cx, top + 302.0), 1, C_MUTED, 1, Color(0.02, 0.02, 0.06, 0.6))
	draw_rect(Rect2(r.position.x + 10.0, top + 318.0, r.size.x - 20.0, 1.0), _fade(C_BORDER, 0.85))

	var af_txt: String = "自動射擊 開" if bool(p.autofire_enabled) else "自動射擊 關"
	var af_col: Color = C_TEAL.lightened(0.22) if bool(p.autofire_enabled) else C_GOLD
	if ch != null and bool(ch.autofire_only):
		af_txt = "自動鎖定中"
		af_col = C_GOLD_HI
	_text(af_txt, Vector2(cx, top + 328.0), 1, af_col, 1, Color(0.02, 0.02, 0.06, 0.65))


## Right vertical column: 3-segment run rail (M1 / M2 / F boss markers), live segment
## progress, continuous-spawn status + foes, boss phase/HP readout and elapsed time.
func _draw_combat_progress_hud() -> void:
	if combat == null:
		return
	var r: Rect2 = _combat_progress_panel_rect()
	var cx: float = r.position.x + r.size.x * 0.5
	var top: float = r.position.y
	var sd = combat.stage_director
	var total: int = sd.segment_count() if sd != null else Data.stage_count()
	var cur: int = clampi(int(sd.segment_index) if sd != null else 0, 0, maxi(0, total - 1))
	var cur_def: StageDefinition = Data.run_segment(cur)
	var col: Color = cur_def.color if cur_def != null else C_GOLD
	_panel(r, C_BORDER, C_PANEL, 5.0, col)
	_text("區段", Vector2(cx, top + 8.0), 1, col.lightened(0.25), 1, Color(0.02, 0.02, 0.06, 0.75))
	_draw_small_diamond(Vector2(r.position.x + 14.0, top + 11.5), 2.5, _fade(col, 0.85))
	_draw_small_diamond(Vector2(r.position.x + r.size.x - 14.0, top + 11.5), 2.5, _fade(col, 0.85))
	draw_rect(Rect2(r.position.x + 10.0, top + 21.0, r.size.x - 20.0, 1.0), _fade(C_BORDER, 0.85))

	# big segment counter + wrapped segment title
	_text("%d/%d" % [cur + 1, total], Vector2(cx, top + 26.0), 2, col.lightened(0.22), 1, Color(0.02, 0.02, 0.06, 0.75))
	var title_lines: Array = _wrap_px(str(cur_def.title), 74.0, 1)
	for li in mini(2, title_lines.size()):
		_text(str(title_lines[li]), Vector2(cx, top + 46.0 + float(li) * 14.0), 1, _fade(col.lightened(0.32), 0.95), 1, Color(0.02, 0.02, 0.06, 0.6))

	# 3-segment run rail: partial fill per segment cell; boss markers at each segment end.
	var rail: Rect2 = _segment_rail_rect()
	for i in total:
		var cell: Rect2 = _segment_cell_rect(i)
		var sdef: StageDefinition = Data.run_segment(i)
		var scol: Color = sdef.color if sdef != null else col
		var done: bool = i < cur
		var is_cur: bool = i == cur
		var seg_ratio: float = 1.0 if done else (clampf(float(sd.progress), 0.0, 1.0) if is_cur and sd != null else 0.0)
		UiSkin.draw_bar(self, cell, seg_ratio, scol if not done else scol.darkened(0.18), Color("#11152c"), Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.58), false, 0, 1.0)
		if is_cur:
			var pulse: float = 0.5 + 0.5 * sin(_t * 4.8)
			UiSkin.draw_round(self, cell.grow(-1.0), Color(0, 0, 0, 0), 2.0, _fade(scol.lightened(0.3), 0.50 + 0.35 * pulse), 1.0)
		_text("%d" % (i + 1), Vector2(cell.position.x + 3.0, cell.position.y + 2.5), 1, C_INK if seg_ratio > 0.65 else C_DIM, 0, Color(0, 0, 0, 0.25))
		# Boss icons: M1 at end of segment 1, M2 at end of segment 2, F at end of segment 3.
		var mp: Vector2 = _segment_marker_pos(i)
		var finished_marker: bool = i < cur
		var marker_col: Color = scol.lightened(0.32) if finished_marker else (Color("#ff6b81") if i == total - 1 else C_GOLD_HI)
		if is_cur and sd != null and bool(sd.is_boss_state()):
			marker_col = marker_col.lerp(C_TEXT, 0.35 + 0.35 * sin(_t * 9.0))
		_draw_small_diamond(mp, 4.6, marker_col)
		_draw_small_diamond(mp, 1.8, C_INK)
		var lbl: String = _segment_marker_label(i)
		var lw: float = float(PF.text_width(lbl, 1))
		_text(lbl, Vector2(round(mp.x - lw * 0.5), rail.end.y + 1.0), 1, marker_col if not finished_marker else _fade(scol.lightened(0.3), 0.85), 0, Color(0.02, 0.02, 0.06, 0.65))

	# current segment progress bar
	var seg_prog: float = clampf(float(sd.progress), 0.0, 1.0) if sd != null else 0.0
	_bar(_segment_progress_rect(), seg_prog, col, 4, 1.0, C_BAR_BG)
	_text("%d%%" % int(floor(seg_prog * 100.0 + 0.0001)), Vector2(cx, top + 112.0), 1, col.lightened(0.3), 1, Color(0.02, 0.02, 0.06, 0.65))
	draw_rect(Rect2(r.position.x + 10.0, top + 127.0, r.size.x - 20.0, 1.0), _fade(C_BORDER, 0.85))

	# state / foes summary
	var status_txt: String = _stage_status_label(sd)
	var status_col: Color = col.lightened(0.25)
	if sd != null:
		if str(sd.state) == "boss_warning":
			status_col = Color("#ffc857")
		elif str(sd.state) == "final_boss":
			status_col = Color("#ff6b81") if bool(sd.pressure_started) else Color("#ff9a3d")
		elif str(sd.state) == "expanding":
			status_col = C_GOLD_HI
	_text(status_txt, Vector2(cx, top + 134.0), 1, status_col, 1, Color(0.02, 0.02, 0.06, 0.7))
	_text("敵人", Vector2(cx, top + 148.5), 1, C_MUTED, 1, Color(0.02, 0.02, 0.06, 0.6))
	_text("%02d" % int(combat.enemies_remaining()), Vector2(cx, top + 162.0), 2, C_TEXT, 1, Color(0.02, 0.02, 0.06, 0.75))
	var cap_n: int = int(sd.get_live_alive_cap()) if sd != null else 0
	_text("上限 %02d" % cap_n, Vector2(cx, top + 180.0), 1, C_DIM, 1, Color(0.02, 0.02, 0.06, 0.6))

	# contextual info block (subtitle in normal hunt; countdowns / pressure readout otherwise)
	var info_y: float = top + 198.0
	if sd != null and str(sd.state) == "expanding":
		_text("下區倒數", Vector2(cx, info_y), 1, C_MUTED, 1, Color(0.02, 0.02, 0.06, 0.6))
		_text("%.1f秒" % float(sd.get_transition_time_left()), Vector2(cx, info_y + 15.0), 2, C_GOLD_HI, 1, Color(0.02, 0.02, 0.06, 0.75))
	elif sd != null and str(sd.state) == "boss_warning":
		_text("首領來襲", Vector2(cx, info_y), 1, C_MUTED, 1, Color(0.02, 0.02, 0.06, 0.6))
		_text("%.1f秒" % float(sd.get_warning_time_left()), Vector2(cx, info_y + 15.0), 2, C_GOLD_HI, 1, Color(0.02, 0.02, 0.06, 0.75))
	elif sd != null and str(sd.state) == "final_boss":
		if bool(sd.pressure_started):
			var pa: float = 0.65 + 0.35 * sin(_t * 9.0)
			_text("壓迫中", Vector2(cx, info_y), 1, _fade(C_RED.lightened(0.18), pa), 1, Color(0.05, 0.0, 0.02, 0.8))
			var dps_n: int = int(round(float(sd.definition.boss_pressure_tick_damage) / maxf(0.1, float(sd.definition.boss_pressure_tick_interval))))
			_text("每秒 %d" % dps_n, Vector2(cx, info_y + 15.0), 2, _fade(C_GOLD_HI if int(_t * 4.0) % 2 == 0 else C_RED.lightened(0.25), pa), 1, Color(0.02, 0.02, 0.06, 0.7))
		else:
			_text("首領推進", Vector2(cx, info_y), 1, C_MUTED, 1, Color(0.02, 0.02, 0.06, 0.6))
			_text("%d%%" % int(round(float(sd.get_boss_push_ratio()) * 100.0)), Vector2(cx, info_y + 15.0), 2, C_GOLD_HI, 1, Color(0.02, 0.02, 0.06, 0.75))
	elif combat.has_method("is_scroll_mode") and bool(combat.is_scroll_mode()) and sd != null and str(sd.state) == "segment":
		# Scrolling mode: distance progress values in the existing info slot (same rects).
		var sm = combat.get_scroll_manager()
		var seg_d: float = float(sm.segment_distance) if sm != null else 0.0
		var seg_len: float = float(sm.stage_length) if sm != null else 210.0
		var remain_d: float = maxf(0.0, seg_len - seg_d)
		_text("行進 %03dm" % int(floor(seg_d)), Vector2(cx, info_y), 1, C_MUTED, 1, Color(0.02, 0.02, 0.06, 0.6))
		_text("剩餘 %03dm" % int(ceil(remain_d)), Vector2(cx, info_y + 15.0), 1, col.lightened(0.15), 1, Color(0.02, 0.02, 0.06, 0.65))
	else:
		var sub_lines: Array = _wrap_px(str(cur_def.subtitle), 74.0, 1)
		for sli in mini(2, sub_lines.size()):
			_text(str(sub_lines[sli]), Vector2(cx, info_y + float(sli) * 14.0), 1, _fade(col.lightened(0.15), 0.9), 1, Color(0.02, 0.02, 0.06, 0.6))

	var boss_present: bool = combat.boss_enemy != null and is_instance_valid(combat.boss_enemy) and not bool(combat.boss_enemy.is_dead)
	# boss readout: name, phase pips, segmented HP bar, percentage
	if boss_present:
		var boss = combat.boss_enemy
		var bd = boss.definition
		var bname: String = str(bd.display_name) if bd != null else "首領"
		var phase_n: int = int(boss.boss_phase) if boss.get("boss_phase") != null else 1
		var max_p: int = maxi(1, int(boss.boss_phase_count) if boss.get("boss_phase_count") != null else 1)
		var pcol: Color = boss.get_phase_color() if boss.has_method("get_phase_color") else Color("#ff5ce0")
		draw_rect(Rect2(r.position.x + 10.0, top + 248.0, r.size.x - 20.0, 1.0), _fade(C_BORDER, 0.85))
		_text(bname, Vector2(cx, top + 256.0), 1, pcol.lightened(0.28), 1, Color(0.02, 0.02, 0.06, 0.75))
		var pip_w: float = 12.0
		var pip_gap: float = 4.0
		var pips_w: float = float(max_p) * pip_w + float(max_p - 1) * pip_gap
		var px0: float = roundf(cx - pips_w * 0.5)
		for pi in max_p:
			var lit: bool = (pi + 1) <= phase_n
			var pr := Rect2(px0 + float(pi) * (pip_w + pip_gap), top + 270.0, pip_w, 5.0)
			UiSkin.draw_bar(self, pr, 1.0 if lit else 0.0, pcol, Color("#171228"), Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.55), false, 0, 1.0)
		var hp_ratio: float = clampf(float(boss.hp) / maxf(float(boss.max_hp), 1.0), 0.0, 1.0)
		_bar(_boss_bar_rect(), hp_ratio, pcol, 8, 1.0, Color("#1c0d24"), Color("#0a0414"))
		_text("%d%%" % int(ceil(hp_ratio * 100.0)), Vector2(cx, top + 302.0), 1, pcol.lightened(0.3), 1, Color(0.02, 0.02, 0.06, 0.65))
	elif sd != null and bool(sd.is_boss_state()):
		# Defensive fallback: boss state while transient enemy reference is not ready yet.
		_text("首領", Vector2(cx, top + 256.0), 1, C_RED.lightened(0.2), 1, Color(0.02, 0.02, 0.06, 0.75))

	# elapsed time footer
	_text("時間 %s" % _fmt_time(float(combat.elapsed)), Vector2(cx, top + 328.0), 1, C_DIM, 1, Color(0.02, 0.02, 0.06, 0.6))


## Optional scroll debug readout (F9, default OFF) in the free top-left corner.
func _draw_scroll_debug_overlay() -> void:
	if combat == null:
		return
	var r: Rect2 = _scroll_debug_overlay_rect()
	_panel(r, C_TEAL.darkened(0.25), C_PANEL, 5.0, C_TEAL, 0.92)
	var sm = combat.get_scroll_manager() if combat.has_method("get_scroll_manager") else null
	var scroll_mode: bool = combat.has_method("is_scroll_mode") and bool(combat.is_scroll_mode())
	var mode_txt: String = "捲動" if scroll_mode else "固定"
	var cur_spd: float = float(sm.current_speed) if sm != null else 0.0
	var base_spd: float = float(sm.scroll_speed) if sm != null else 0.0
	var mult_n: int = int(round(float(sm.debug_multiplier))) if sm != null else 1
	var total_d: float = float(sm.distance_travelled) if sm != null else 0.0
	var seg_d: float = float(sm.segment_distance) if sm != null else 0.0
	var seg_len: float = float(sm.stage_length) if sm != null else 0.0
	var x: float = r.position.x + 9.0
	_text("除錯 [F7] 模式:%s  [F8] 捲速×%d  [F9] 關閉" % [mode_txt, mult_n if scroll_mode else 1], Vector2(x, r.position.y + 5.0), 1, C_TEAL.lightened(0.25), 0, Color(0.02, 0.02, 0.06, 0.8))
	_text("速度 %.2f/%.2f u/s  FPS %d" % [cur_spd, base_spd * float(mult_n if scroll_mode else 1), Engine.get_frames_per_second()], Vector2(x, r.position.y + 17.0), 1, C_TEXT, 0, Color(0.02, 0.02, 0.06, 0.8))
	_text("總距離 %.1fm  區段 %.1f/%.0fm" % [total_d, seg_d, seg_len], Vector2(x, r.position.y + 29.0), 1, C_GOLD_HI, 0, Color(0.02, 0.02, 0.06, 0.8))
	var drops: int = int(combat.drop_manager.pickup_count()) + int(combat.drop_manager.gem_count()) if combat.drop_manager != null else 0
	var obs_n: int = int(sm.obstacle_count()) if sm != null else 0
	_text("敵人 %02d  球 %02d  掉落 %02d  障礙 %d" % [combat.get_living_enemy_count(), combat.ball_pool.total_active_count(), drops, obs_n], Vector2(x, r.position.y + 41.0), 1, C_MUTED.lightened(0.2), 0, Color(0.02, 0.02, 0.06, 0.8))
	if sm != null:
		_text("逃脫 %d  重生池 %d" % [int(sm.enemies_escaped), int(sm.pooled_escape_reuses)], Vector2(x, r.position.y + 52.0), 1, C_DIM.lightened(0.15), 0, Color(0.02, 0.02, 0.06, 0.8))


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
	# Rounded navy/gold announcement band kept between the two vertical side HUD columns.
	var y0: float = 154.0
	var y1: float = 252.0
	var bx0: float = 104.0
	var bx1: float = W - 104.0
	UiSkin.draw_panel(self, Rect2(bx0, y0, bx1 - bx0, y1 - y0), Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.78), col, 0.78 * a, "normal", 10.0)
	# Accent lines fade in by colour/opacity only; no width or position animation.
	var line_a: float = clampf(t / 0.28, 0.0, 1.0) * a
	if line_a > 0.0:
		UiSkin.draw_round(self, Rect2(340.0, y0 - 1.0, 600.0, 2.0), Color(col.r, col.g, col.b, line_a), 1.0)
		UiSkin.draw_round(self, Rect2(424.0, y1 - 1.0, 432.0, 2.0), Color(col.r, col.g, col.b, 0.85 * line_a), 1.0)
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
	UiSkin.draw_backdrop(self, Vector2(W, H), 0.94)
	UiSkin.draw_round(self, Rect2(0, 0, W, 5), C_GOLD, 0.0)
	UiSkin.draw_round(self, Rect2(0, H - 5, W, 5), C_GOLD.darkened(0.15), 0.0)
	# header
	_draw_sigil(Vector2(438, 18), 4.0)
	_draw_sigil(Vector2(806, 18), 4.0)
	_text("ABYSS BALLADE", Vector2(640, 20), 4, C_GOLD_HI, 1, Color(0.02, 0.02, 0.06, 0.9), true)
	_text("選擇你的守夜者", Vector2(640, 56), 2, C_TEAL.lightened(0.22), 1, Color(0.02, 0.02, 0.06, 0.85))
	_text("三位原創守夜者，三種方式守住沉沒的通道。", Vector2(640, 84), 1, C_MUTED, 1, Color(0, 0, 0, 0.6))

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
		_cut_rect(Rect2(r.position.x + 12, r.position.y + 5, r.size.x - 24, 2), 1.0, col)
		var x: float = r.position.x + 20.0
		var y: float = r.position.y
		_text("%02d" % (i + 1), Vector2(r.position.x + r.size.x - 20, y + 16), 2, col.lightened(0.3), 2, Color(0, 0, 0, 0.6))
		_text(str(ch.display_name), Vector2(x, y + 26), 3, col.lightened(0.32), 0, Color(0.01, 0.01, 0.04, 0.88), true)
		_text(str(ch.tagline), Vector2(x, y + 56), 1, C_GOLD_HI)
		draw_rect(Rect2(x, y + 68, r.size.x - 40, 1), _fade(C_BORDER, 0.85))
		# starting orb
		_text("起始球", Vector2(x, y + 78), 1, C_MUTED)
		var bdef: BallDefinition = Data.ball(str(ch.starting_ball_id))
		_draw_orb_icon(Vector2(x + 2, y + 92), 2.6, bdef.color)
		_text(str(bdef.display_name), Vector2(x + 36, y + 94), 2, bdef.color.lightened(0.25), 0, Color(0, 0, 0, 0.65))
		_text(str(bdef.description), Vector2(x + 36, y + 112), 1, C_TEXT.darkened(0.08))
		# six attributes
		_text("屬性", Vector2(x, y + 134), 1, C_MUTED)
		_text("平均 = 5", Vector2(x + r.size.x - 40, y + 134), 1, C_DIM, 2)
		var attrs: Array = [
			["耐力", ch.endurance], ["力量", ch.strength], ["領導力", ch.leadership],
			["速度", ch.speed], ["敏捷", ch.dexterity], ["智慧", ch.intelligence],
		]
		for a_i in attrs.size():
			var ry: float = y + 148.0 + float(a_i) * 22.0
			var av: int = int(attrs[a_i][1])
			var a_col: Color = col.lightened(0.28) if av > 5 else (C_ORANGE if av < 5 else C_MUTED)
			_text(str(attrs[a_i][0]), Vector2(x, ry), 1, C_TEXT if av != 5 else C_MUTED)
			_text(str(av), Vector2(x + 188, ry), 1, a_col, 2, Color(0, 0, 0, 0.5))
			var bar_r := Rect2(x + 202, ry + 1, 118, 7)
			_bar(bar_r, clampf(float(av) / 8.0, 0.0, 1.0), col if av >= 5 else col.darkened(0.25), 0, 1.0)
		draw_rect(Rect2(x, y + 290, r.size.x - 40, 1), _fade(C_BORDER, 0.85))
		# rules
		_text("守夜者規則", Vector2(x, y + 300), 1, C_MUTED)
		_draw_paragraph(str(ch.rules_text), Vector2(x, y + 314), 324.0, 1, C_TEXT.darkened(0.05), 0, 2)
		# footer prompt
		var foot_y: float = y + r.size.y - 27.0
		UiSkin.draw_gold_button(self, Rect2(x - 4, foot_y - 6, r.size.x - 32, 23), "hover" if hover else "normal", 1.0)
		_text("[%d]  開始遊戲" % (i + 1), Vector2(r.position.x + r.size.x * 0.5, foot_y - 2.0), 2, col.lightened(0.35) if hover else C_TEXT, 1, Color(0, 0, 0, 0.72))
	_text("點擊卡片或按 [1] [2] [3] 開始遊戲 ／ 每位守夜者開局皆配備一顆特殊球", Vector2(640, 582), 1, C_MUTED, 1, Color(0, 0, 0, 0.65))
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
	var stored: String = "已儲存至 " + str(pm.storage_path).to_upper() if bool(pm.disk_enabled) else "記憶體暫存檔案（--script 沙盒）"
	_text("守夜者檔案", Vector2(x, y + 9), 1, C_TEAL.lightened(0.2))
	_text(stored, Vector2(800, y + 9), 1, C_DIM, 2)
	_text("最高分 %06d" % int(pm.best_score()), Vector2(x, y + 23), 2, C_GOLD_HI, 0, Color(0.02, 0.02, 0.06, 0.7))
	_text("區段 %02d" % int(pm.best_stage()), Vector2(x + 190, y + 23), 2, C_TEAL.lightened(0.2), 0, Color(0.02, 0.02, 0.06, 0.7))
	var lt: Dictionary = pm.lifetime()
	_text("局數 %d   勝場 %d   擊倒 %d   融合 %d   進化 %d" % [
		int(lt.get("runs", 0)), int(lt.get("victories", 0)), int(lt.get("kills", 0)),
		int(lt.get("fusions", 0)), int(lt.get("evolutions", 0)),
	], Vector2(x + 350, y + 28), 1, C_MUTED)
	# banked currencies row
	var cx: float = x
	var cy: float = y + 50.0
	for cid in Data.CURRENCY_IDS:
		var col: Color = Data.currency_color(str(cid))
		_draw_currency_icon(Vector2(cx + 6, cy + 5), 5.5, col)
		_text(Data.currency_name(str(cid)) + " " + str(pm.currency(str(cid))), Vector2(cx + 18, cy), 2, col.lightened(0.28), 0, Color(0, 0, 0, 0.6))
		cx += 178.0
	_text("累計金幣 %d   強化等級 %d" % [int(lt.get("gold_collected", 0)), int(pm.total_meta_levels())], Vector2(x, y + 77), 1, C_MUTED)
	_text("碎片於結算時入帳 ／ 未花費金幣轉化為乙太", Vector2(800, y + 90), 1, C_DIM, 2)
	# --- workshop button (right) ---
	var r: Rect2 = _workshop_button_rect()
	var hover: bool = r.has_point(mouse)
	if hover:
		_cut_rect(Rect2(r.position.x - 3, r.position.y - 3, r.size.x + 6, r.size.y + 6), 6.0, _fade(C_GOLD, 0.32 + 0.12 * sin(_t * 5.0)))
	_panel(r, C_GOLD_HI if hover else C_GOLD, Color("#141633") if hover else C_PANEL, 5.0, C_GOLD)
	_draw_small_diamond(Vector2(r.position.x + 22, r.position.y + 22), 8.0, C_GOLD)
	_draw_small_diamond(Vector2(r.position.x + 22, r.position.y + 22), 3.4, C_PANEL)
	_text("鍛造工坊", Vector2(r.position.x + 40, r.position.y + 10), 2, C_GOLD_HI if hover else C_GOLD, 0, Color(0.02, 0.02, 0.06, 0.8))
	_text("[T] 開啟 ／ 永久守夜者強化", Vector2(r.position.x + 40, r.position.y + 33), 1, C_TEXT if hover else C_MUTED)
	_text("花費 餘燼、寒霜、虛空、乙太", Vector2(r.position.x + 40, r.position.y + 53), 1, C_TEAL.lightened(0.15))
	var next_hint: Dictionary = pm.next_meta_hint()
	if not next_hint.is_empty() and str(next_hint.get("name", "")) != "":
		var hint_col: Color = C_LIME if bool(next_hint.get("affordable", false)) else C_DIM
		var hint_txt: String = "%s 等級 %d" % [str(next_hint.name), int(next_hint.next_level)]
		if bool(next_hint.get("affordable", false)):
			hint_txt += "  可立即鍛造！"
		_text("下一個：" + hint_txt, Vector2(r.position.x + 40, r.position.y + 74), 1, hint_col)
	else:
		_text("所有鍛造強化皆已滿級", Vector2(r.position.x + 40, r.position.y + 74), 1, C_GOLD_HI)


func _reroll_subtitle(um) -> String:
	if int(um.rerolls_free_left) > 0:
		return "免費 x%d" % int(um.rerolls_free_left)
	return "金幣 %d" % int(um.reroll_cost())


func _draw_draft_card(index: int, card: Dictionary) -> void:
	var r: Rect2 = _draft_card_rect(index)
	var col: Color = card.get("color", C_PURPLE)
	var hover: bool = r.has_point(get_local_mouse_position())
	var border: Color = (C_RED.lightened(0.15) if _banish_mode else col) if hover else C_BORDER_HI
	if hover:
		_cut_rect(Rect2(r.position.x - 4, r.position.y - 4, r.size.x + 8, r.size.y + 8), 8.0, _fade(C_RED if _banish_mode else col, 0.34 + 0.12 * sin(_t * 6.0)))
	_panel(r, border, Color("#10142f"), 7.0, col)
	_cut_rect(Rect2(r.position.x + 12, r.position.y + 5, r.size.x - 24, 2), 1.0, C_RED if _banish_mode else col)
	var x: float = r.position.x + 20.0
	var y: float = r.position.y
	# category chip + index
	var tag: String = str(card.tag)
	_cut_rect(Rect2(x, y + 15, float(PF.text_width(tag, 1)) + 14, 18), 2.0, _fade(col.darkened(0.55), 0.95))
	_text(tag, Vector2(x + 7, y + 19), 1, col.lightened(0.38))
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
	_text(str(card.level_label), Vector2(x + 44, y + 100), 2, C_TEAL.lightened(0.22), 0, Color(0, 0, 0, 0.65))
	_text("特殊球" if str(card.kind) == "special" else "被動遺物", Vector2(x + 44, y + 121), 1, C_DIM)
	draw_rect(Rect2(x, y + 142, r.size.x - 40, 1), _fade(C_BORDER, 0.65))
	# Explicit numeric next-level effect text
	_text("目標等級效果", Vector2(x, y + 152), 1, C_MUTED)
	var lines: Array = _wrap_px(str(card.text), 316.0, 2)
	var py: float = y + 169.0
	for ln in lines:
		_text(str(ln), Vector2(x, py), 2, C_TEXT.darkened(0.04), 0, Color(0, 0, 0, 0.55))
		py += float(PF.line_height(2))
	# footer
	var foot_txt: String = "點擊或按 [%d] 移除" % (index + 1) if _banish_mode else "點擊或按 [%d] 選擇" % (index + 1)
	_text(foot_txt, Vector2(r.position.x + r.size.x * 0.5, y + r.size.y - 24), 1, C_RED.lightened(0.22) if _banish_mode else col.lightened(0.28), 1, Color(0, 0, 0, 0.6))


func _draft_button(r: Rect2, title: String, sub: String, enabled: bool, hover: bool, col: Color) -> void:
	# State appearance only: no grow, shift or scale; the hit rect is untouched.
	var pressed: bool = enabled and hover and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var state: String = "normal"
	if not enabled:
		state = "disabled"
	elif pressed:
		state = "pressed"
	elif hover:
		state = "hover"
	UiSkin.draw_gold_button(self, r, state, 1.0)
	var tcol: Color = C_TEXT
	var scol: Color = col.lightened(0.25)
	if state == "disabled":
		tcol = Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.75)
		scol = Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.68)
	elif state == "pressed":
		tcol = C_GOLD_HI
		scol = C_GOLD_HI.darkened(0.08)
	elif state == "hover":
		tcol = C_GOLD_HI
	var compact: bool = r.size.y < 40.0
	var title_y: float = r.position.y + (3.0 if compact else 5.0)
	var sub_y: float = r.position.y + (21.0 if compact else 24.0)
	_text(title, Vector2(r.position.x + r.size.x * 0.5, title_y), 2, tcol, 1, Color(0, 0, 0, 0.65))
	_text(sub, Vector2(r.position.x + r.size.x * 0.5, sub_y), 1, scol, 1, Color(0, 0, 0, 0.55))


func _draw_draft_buttons(um) -> void:
	var mouse: Vector2 = get_local_mouse_position()
	# Reroll
	var can_r: bool = bool(um.can_reroll())
	var rr: Rect2 = _reroll_rect()
	_draft_button(rr, "重抽 [R]", _reroll_subtitle(um), can_r, rr.has_point(mouse), C_TEAL)
	# Banish
	var can_b: bool = bool(um.can_banish())
	var br: Rect2 = _banish_rect()
	var b_sub: String = "模式開啟：選卡" if _banish_mode else "剩餘 %d 次" % int(um.banishes_left)
	_draft_button(br, "移除 [B]", b_sub, can_b, br.has_point(mouse) or (_banish_mode and can_b), C_RED if _banish_mode else C_ORANGE)
	# Skip
	var sr: Rect2 = _skip_rect()
	_draft_button(sr, "跳過 [S]", "+%d 金幣  +%d%% 生命" % [int(Data.SKIP_GOLD), int(round(float(Data.SKIP_HEAL_PERCENT) * 100.0))], true, sr.has_point(mouse), C_GOLD)
	_text("重抽：每局前 2 次免費，之後花費金幣 15 / 30 / 45　　移除：每局 2 次，被移除的項目永不再出現", Vector2(640, 604), 1, C_DIM, 1, Color(0, 0, 0, 0.6))


func _draw_draft_overlay() -> void:
	var um = combat.upgrade_manager
	if um == null:
		return
	UiSkin.draw_backdrop(self, Vector2(W, H), 0.90)
	UiSkin.draw_header_band(self, Rect2(0, 40, W, 98), 0.96, C_PURPLE)
	draw_rect(Rect2(0, 40, W, 2), _fade(C_GOLD, 0.78))
	draw_rect(Rect2(0, 137, W, 1), _fade(C_BORDER, 0.85))
	_text("升級 // 等級 %02d" % int(um.level), Vector2(640, 50), 2, C_TEAL.lightened(0.25), 1, Color(0, 0, 0, 0.7))
	_text("選擇一項", Vector2(640, 70), 4, C_GOLD_HI, 1, Color(0.02, 0.02, 0.06, 0.9), true)
	var sub: String = "選擇一張卡牌，新增或強化你的球與遺物"
	if _banish_mode:
		sub = "移除模式：選擇一張卡牌，本局剩餘時間內不再出現　[B] 取消"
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
	UiSkin.draw_backdrop(self, Vector2(W, H), 0.92)
	UiSkin.draw_header_band(self, Rect2(0, 0, W, 104), 0.97, C_PURPLE)
	draw_rect(Rect2(0, 102, W, 2), _fade(C_PURPLE, 0.8))
	_text("融合反應爐", Vector2(640, 16), 4, C_GOLD_HI, 1, Color(0.02, 0.02, 0.06, 0.9), true)
	_text("融合兩顆 Lv3 球 ／ 將 Lv3 融合球進化至巔峰 ／ 分裂返還兩顆 Lv3 材料球", Vector2(640, 50), 1, C_TEAL.lightened(0.15), 1, Color(0, 0, 0, 0.65))
	_text("融合 %02d　分裂 %02d　進化 %02d" % [int(fm.fusions_done), int(fm.fissions_done), int(fm.evolutions_done)], Vector2(54, 87), 1, C_MUTED, 0, Color(0, 0, 0, 0.6))
	if _reactor_message != "" and _reactor_message_t > 0.0:
		var ma: float = clampf(_reactor_message_t / 0.5, 0.0, 1.0)
		_text(_reactor_message, Vector2(1226, 82), 2, _fade(C_GOLD_HI, ma), 2, Color(0, 0, 0, 0.65))
	else:
		_text("巔峰加成：傷害 x1.30　球速 x1.08　裝填 x0.85　效果 +25%", Vector2(1226, 87), 1, C_DIM, 2, Color(0, 0, 0, 0.6))
	var flash_border: Color = C_BORDER_HI if _reactor_flash > 0.0 else C_BORDER
	_panel(Rect2(46, 108, 420, 492), flash_border, Color("#0d122b"), 6.0, C_PURPLE, 1.0)
	_text("鍛造球槽", Vector2(62, 118), 1, C_MUTED)
	_text("點擊球槽以選取", Vector2(450, 118), 1, C_DIM, 2)
	_draw_reactor_slots(fm)
	_panel(Rect2(486, 108, 748, 468), flash_border, Color("#0d122b"), 6.0, C_GOLD, 1.0)
	_text("融合配方 ／ 共 6 種", Vector2(500, 116), 1, C_MUTED)
	_draw_reactor_recipes(fm)
	var mouse: Vector2 = get_local_mouse_position()
	var can_evo: bool = int(fm.first_evolvable()) >= 0
	var can_fis: bool = int(fm.first_fissionable()) >= 0
	_draft_button(_reactor_evolve_rect(), "進化 [E]", "就緒" if can_evo else "需要 Lv3 融合球", can_evo, _reactor_evolve_rect().has_point(mouse), C_TEAL)
	_draft_button(_reactor_fission_rect(), "分裂 [X]", "就緒" if can_fis else "沒有可分裂的融合球", can_fis, _reactor_fission_rect().has_point(mouse), C_ORANGE)
	_draft_button(_reactor_close_rect(), "關閉 [G]", "返回通道", true, _reactor_close_rect().has_point(mouse), C_GOLD)
	_text("1-6 融合配方　點擊球槽選取　E 進化　X 分裂　G / ESC 關閉", Vector2(640, 670), 1, C_DIM, 1, Color(0, 0, 0, 0.6))


func _slot_state_label(state_id: String) -> String:
	match state_id:
		"ready":
			return "就緒"
		"in_flight":
			return "飛行中"
		"reloading":
			return "裝填中"
		"cooldown":
			return "冷卻中"
		"empty":
			return "空置"
	return state_id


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
		_text("球槽 %d" % (i + 1), Vector2(r.position.x + 10, r.position.y + 8), 1, C_GOLD_HI if selected else C_MUTED)
		if selected:
			_text("已選取", Vector2(r.position.x + r.size.x - 10, r.position.y + 8), 1, C_GOLD_HI, 2)
		if empty:
			_text("空置", Vector2(r.position.x + r.size.x * 0.5, r.position.y + 74), 2, C_DIM, 1)
			_text("尚未裝備球", Vector2(r.position.x + r.size.x * 0.5, r.position.y + 98), 1, C_DIM, 1)
			continue
		var def = inst.definition
		var ox: float = r.position.x + 14.0
		var oy: float = r.position.y + 22.0
		_draw_orb_icon(Vector2(ox, oy), 3.2, def.color, false)
		_text("融合球" if def.is_fusion else "基礎球", Vector2(ox + 38, oy + 2), 1, C_PURPLE.lightened(0.3) if def.is_fusion else C_MUTED)
		var evolved_now: bool = bool(info.get("evolved", false))
		var lvl_txt: String = "巔峰" if evolved_now else "等級 %d" % int(info.get("level", 1))
		_text(lvl_txt, Vector2(ox + 38, oy + 15), 2, C_GOLD_HI if evolved_now else C_TEAL.lightened(0.2), 0, Color(0, 0, 0, 0.6))
		var state_id: String = str(info.get("state", "ready"))
		var state_txt: String = _slot_state_label(state_id)
		_text(state_txt, Vector2(ox + 38, oy + 34), 1, C_TEAL if state_id == "ready" else C_ORANGE)
		_text(str(info.get("name", def.display_name)), Vector2(r.position.x + 12, r.position.y + 82), 2, col.lightened(0.25), 0, Color(0, 0, 0, 0.65), true)
		if def.is_fusion:
			if bool(info.get("can_evolve", false)):
				_text("[E] 進化至巔峰", Vector2(r.position.x + 12, r.position.y + 142), 1, C_TEAL)
			elif evolved_now:
				_text("巔峰形態", Vector2(r.position.x + 12, r.position.y + 142), 1, C_GOLD_HI)
			else:
				_text(str(info.get("evolve_reason", "")), Vector2(r.position.x + 12, r.position.y + 142), 1, C_DIM)
			if bool(info.get("can_fission", false)):
				_text("[X] 分裂", Vector2(r.position.x + 12, r.position.y + 157), 1, C_ORANGE)
			else:
				_text(str(info.get("fission_reason", "")), Vector2(r.position.x + 12, r.position.y + 157), 1, C_DIM)
		else:
			if int(info.get("level", 1)) >= int(Data.FUSION_LEVEL):
				_text("Lv3 可進行融合", Vector2(r.position.x + 12, r.position.y + 142), 1, C_GOLD)
			else:
				_text("升至 Lv3 即可融合", Vector2(r.position.x + 12, r.position.y + 142), 1, C_DIM)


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
		var la_txt: String = "飛行中" if sa == "in_flight" else ("缺少" if la == 0 else "Lv%d" % la)
		var la_col: Color = C_TEAL if (la >= int(Data.FUSION_LEVEL) and sa != "in_flight") else (C_ORANGE if la > 0 else C_DIM)
		_text(la_txt, Vector2(x + 58, y + 22), 1, la_col)
		_text("+", Vector2(x + 150, y + 24), 1, C_GOLD)
		_draw_orb_icon(Vector2(x + 172, y + 16), 2.0, db.color, not eligible)
		_text(str(db.display_name), Vector2(x + 196, y + 10), 1, C_TEXT if eligible else C_MUTED)
		var lb: int = int(st.input_levels[1])
		var sb: String = str(st.input_states[1])
		var lb_txt: String = "飛行中" if sb == "in_flight" else ("缺少" if lb == 0 else "Lv%d" % lb)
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
			_text("[%d] 融合" % (i + 1), Vector2(br.position.x + br.size.x * 0.5, br.position.y + 10), 2, C_GOLD_HI if bh else C_TEXT, 1, Color(0, 0, 0, 0.7))
		else:
			_text("未解鎖", Vector2(ax + 176, y + 10), 1, C_DIM, 2)
			_draw_paragraph(str(st.reason), Vector2(ax, y + 24), 186.0, 1, C_ORANGE.darkened(0.1), 0, 2)


func _draw_pause_overlay() -> void:
	UiSkin.draw_backdrop(self, Vector2(W, H), 0.72)
	var r := Rect2(400, 236, 480, 248)
	_panel(r, C_BORDER_HI, C_PANEL, 8.0, C_GOLD, 1.0)
	_text("暫停", Vector2(640, 256), 5, C_GOLD_HI, 1, Color(0.0, 0.0, 0.03, 0.9), true)
	_text("通道屏息以待", Vector2(640, 312), 1, C_MUTED, 1)
	draw_rect(Rect2(460, 328, 360, 1), C_BORDER)
	_text("[P]  繼續遊戲", Vector2(640, 350), 2, C_TEAL.lightened(0.2), 1, Color(0, 0, 0, 0.7))
	_text("[R]  重新開始", Vector2(640, 380), 2, C_GOLD_HI, 1, Color(0, 0, 0, 0.7))
	draw_rect(Rect2(460, 408, 360, 1), C_BORDER)
	_text("WASD 移動　滑鼠 瞄準　F 自動射擊　空白鍵 新星", Vector2(640, 430), 1, C_MUTED, 1)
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
	UiSkin.draw_backdrop(self, Vector2(W, H), 0.90 * ov)
	UiSkin.draw_round(self, Rect2(0, r.end.y - 2.0, W, H - r.end.y + 2.0), Color(0.012, 0.015, 0.045, 0.82 * ov), 0.0)
	_panel(r, C_BORDER_HI, C_PANEL, 8.0, accent, ov)
	# ---- header ----
	var kicker: String = "勝利 // 本局結算" if victory else "戰敗 // 本局結算"
	_text(kicker, Vector2(640, 88), 2, _fade(accent.lightened(0.25), ov), 1, Color(0, 0, 0, 0.8 * ov), true)
	var title_txt: String = "深淵已封印" if victory else "提燈即將熄滅"
	_text(title_txt, Vector2(640, 112), 4, _fade(Color("#fff5db"), ov), 1, Color(0.0, 0.0, 0.03, 0.9 * ov), true)
	var sub_txt: String = "GRAVEMAW 已倒下，裂隙即將閉合" if victory else "球珠在深淵中黯淡無光"
	_text(sub_txt, Vector2(640, 146), 1, _fade(C_MUTED, ov), 1, Color(0, 0, 0, 0.6 * ov))
	var lw: float = clampf((_overlay_t - 0.35) / 0.4, 0.0, 1.0) * 300.0
	if lw > 0.0:
		draw_rect(Rect2(640 - lw, 162, lw * 2.0, 2), _fade(accent, ov))
		_draw_small_diamond(Vector2(640, 163), 5.0, _fade(accent, ov))

	# ---- left: run results ----
	var score_now: int = int(stl.get("score", combat.score))
	var best_now: int = maxi(int(stl.get("best_score", combat.best_score)), maxi(int(combat.best_score), score_now))
	var new_best: bool = bool(stl.get("new_best_score", false))
	var seg_count: int = int(stl.get("segment_count", Data.stage_count()))
	var seg_reached: int = int(stl.get("segment_reached", stl.get("wave_reached", seg_count if victory else clampi(int(combat.stage_director.segment_index) + 1, 1, seg_count) if combat.stage_director != null else 1)))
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
	_text("最終得分", Vector2(lx, 177), 1, _fade(C_MUTED, ov))
	_text("%06d" % score_now, Vector2(lx, 192), 5, _fade(C_GOLD_HI, ov), 0, Color(0.0, 0.0, 0.03, 0.85 * ov))
	if new_best:
		var nb_a: float = 0.65 + 0.35 * sin(_t * 6.0)
		_text("新紀錄！", Vector2(lx + 214, 194), 2, _fade(C_LIME.lightened(0.15), ov * nb_a), 0, Color(0, 0, 0, 0.75), true)
		_text("已存入檔案", Vector2(lx + 214, 217), 1, _fade(C_TEAL.lightened(0.15), ov))
	_text("最高分 %06d" % best_now, Vector2(lx, 240), 2, _fade(C_TEAL.lightened(0.2), ov), 0, Color(0, 0, 0, 0.65 * ov))
	draw_rect(Rect2(lx, 262, 404, 1), _fade(C_BORDER, ov))

	var c1: float = lx
	var c2: float = lx + 206.0
	var rows: Array = [
		["到達區段", "%02d / %02d" % [seg_reached, seg_count], "擊倒敵人", "%d" % kills_now],
		["用時", _fmt_time(time_now), "等級", "等級 %02d" % level_now],
		["接球次數", "%d" % catches_now, "漏接球數", "%d" % misses_now],
		["本局金幣", "%d" % gold_now, "拾取治療", "%d (+%d 生命)" % [heals_now, int(round(healed_now))]],
		["融合次數", "%d" % fusions_now, "進化次數", "%d" % evos_now],
	]
	for ri in rows.size():
		var ry: float = 274.0 + float(ri) * 38.0
		var row: Array = rows[ri]
		_text(str(row[0]), Vector2(c1, ry), 1, _fade(C_MUTED, ov))
		_text(str(row[1]), Vector2(c1, ry + 14), 2, _fade(C_TEXT, ov), 0, Color(0, 0, 0, 0.67 * ov))
		_text(str(row[2]), Vector2(c2, ry), 1, _fade(C_MUTED, ov))
		_text(str(row[3]), Vector2(c2, ry + 14), 2, _fade(C_TEXT, ov), 0, Color(0, 0, 0, 0.67 * ov))

	# materials gathered during the run (colour chips)
	_text("本局收集材料", Vector2(lx, 467), 1, _fade(C_MUTED, ov))
	var mats: Dictionary = stl.get("materials", combat.materials if combat.materials != null else {})
	for mi in Data.MATERIAL_IDS.size():
		var mid: String = str(Data.MATERIAL_IDS[mi])
		var mcol: Color = Data.material_color(mid)
		var chip := Rect2(lx + float(mi) * 138.0, 480.0, 128.0, 30.0)
		_cut_rect(chip, 3.0, Color(0.06, 0.07, 0.16, 0.9 * ov))
		draw_rect(Rect2(chip.position.x + 6, chip.position.y + 2, chip.size.x - 12, 1), _fade(mcol, 0.6 * ov))
		_draw_currency_icon(Vector2(chip.position.x + 15, chip.position.y + 15), 5.5, mcol, ov)
		_text(Data.currency_name(mid), Vector2(chip.position.x + 27, chip.position.y + 7), 1, _fade(mcol.lightened(0.25), ov))
		_text("x%d" % int(mats.get(mid, 0)), Vector2(chip.position.x + chip.size.x - 10, chip.position.y + 6), 2, _fade(C_TEXT, ov), 2, Color(0, 0, 0, 0.65 * ov))

	# ---- right: permanent rewards panel ----
	var pr := Rect2(628, 176, 458, 350)
	_panel(pr, _fade(C_GOLD, 0.8 * ov), Color("#0c1024"), 5.0, C_GOLD)
	_text("永久獎勵", Vector2(644, 185), 2, _fade(C_GOLD_HI, ov), 0, Color(0, 0, 0, 0.7 * ov))
	var bank_note: String = "已存入檔案"
	if pm != null and not bool(pm.disk_enabled):
		bank_note = "記憶體暫存檔案"
	_text(bank_note, Vector2(1072, 190), 1, _fade(C_TEAL.lightened(0.15), ov), 2)
	var gains: Dictionary = stl.get("gains", Data.empty_currencies())
	var bank: Dictionary = stl.get("currencies", pm.currencies() if pm != null else Data.empty_currencies())
	for gi in Data.CURRENCY_IDS.size():
		var gid: String = str(Data.CURRENCY_IDS[gi])
		var gcol: Color = Data.currency_color(gid)
		var gy: float = 214.0 + float(gi) * 24.0
		var gain_n: int = int(gains.get(gid, 0))
		_draw_currency_icon(Vector2(654, gy + 6), 5.0, gcol, ov)
		_text(Data.currency_name(gid), Vector2(668, gy), 1, _fade(gcol.lightened(0.25), ov))
		_text("+%d" % gain_n, Vector2(758, gy - 4), 2, _fade(C_GOLD_HI if gain_n > 0 else C_DIM, ov), 0, Color(0, 0, 0, 0.67 * ov))
		var note: String = "剩餘金幣" if gid == "aether" else ("結餘 %d" % int(bank.get(gid, 0)))
		_text(note, Vector2(1072, gy + 2), 1, _fade(C_DIM, ov), 2)
	draw_rect(Rect2(644, 314, 426, 1), _fade(C_BORDER, 0.8 * ov))
	_text("未花費金幣 %d -> 乙太 +%d（%d 金幣 = 1 乙太）" % [int(stl.get("gold_unspent", 0)), int(gains.get("aether", 0)), int(Data.AETHER_GOLD_COST)], Vector2(644, 322), 1, _fade(C_MUTED, ov))
	_text("本局總計　融合 %d　分裂 %d　進化 %d" % [fusions_now, fissions_now, evos_now], Vector2(644, 339), 1, _fade(C_TEXT.darkened(0.08), ov))
	if pm != null:
		var lt: Dictionary = pm.lifetime()
		_text("累計　局數 %d　勝場 %d　強化等級 %d" % [int(lt.get("runs", 0)), int(lt.get("victories", 0)), int(pm.total_meta_levels())], Vector2(644, 356), 1, _fade(C_TEAL.lightened(0.12), ov))
		draw_rect(Rect2(644, 370, 426, 1), _fade(C_BORDER, 0.8 * ov))
		_text("下一個鍛造目標", Vector2(644, 378), 1, _fade(C_MUTED, ov))
		var hint: Dictionary = stl.get("meta_hint", pm.next_meta_hint())
		var hid: String = str(hint.get("id", ""))
		if hid != "":
			var hdef: Dictionary = Data.meta_upgrade(hid)
			var hcol: Color = hdef.get("color", C_GOLD)
			_text("%s　等級 %d" % [str(hint.get("name", hid)), int(hint.get("next_level", 1))], Vector2(644, 393), 2, _fade(hcol.lightened(0.28), ov), 0, Color(0, 0, 0, 0.7 * ov))
			# cost line: show which shards are still missing in red
			var cost: Dictionary = hint.get("cost", {})
			var cost_parts: Array = []
			for cid in Data.CURRENCY_IDS:
				if cost.has(cid):
					var need_n: int = int(cost[cid])
					var have_n: int = int(bank.get(cid, 0))
					cost_parts.append("%s %d（持有 %d）" % [Data.currency_name(str(cid)), need_n, have_n])
			_text("花費　" + "　".join(cost_parts), Vector2(644, 415), 1, _fade(C_MUTED, ov))
			if bool(hint.get("affordable", false)):
				var ready_a: float = 0.7 + 0.3 * sin(_t * 6.0)
				_text("可以鍛造了！按 [T] 開啟工坊", Vector2(644, 434), 1, _fade(C_LIME.lightened(0.15), ov * ready_a))
			else:
				_text("繼續深入吧！碎片會在每次結算時入帳", Vector2(644, 434), 1, _fade(C_ORANGE.lightened(0.1), ov))
		else:
			_text("所有鍛造強化皆已滿級", Vector2(644, 398), 2, _fade(C_GOLD_HI, ov))
		_text("最高分 %06d　最佳區段 %02d" % [int(pm.best_score()), int(pm.best_stage())], Vector2(644, 507), 1, _fade(C_DIM, ov))
	else:
		_text("無法讀取檔案", Vector2(644, 380), 1, _fade(C_DIM, ov))

	# ---- footer prompts ----
	if ov > 0.85:
		var pa: float = 0.65 + 0.35 * sin(_t * 5.0)
		var prompt: String = "[R]  再次踏上通道" if victory else "[R]  重新點亮提燈"
		_text(prompt, Vector2(498, 662), 2, _fade(accent.lightened(0.3), pa), 1, Color(0.0, 0.0, 0.03, 0.9), true)
		var flavor: String = "通道銘記每一次傳承" if victory else "每次傳承都會重燃提燈"
		_text(flavor, Vector2(498, 686), 1, _fade(C_MUTED, pa * 0.8), 1)
		_text("[T]  鍛造工坊", Vector2(896, 662), 2, _fade(C_GOLD_HI, pa), 1, Color(0.0, 0.0, 0.03, 0.9), true)
		_text("花費入帳碎片購買永久強化", Vector2(896, 686), 1, _fade(C_MUTED, pa * 0.8), 1)


# ---------------------------------------------------------------------------
# Phase 5: Forge Workshop overlay (permanent meta upgrades)
# ---------------------------------------------------------------------------
func _draw_workshop_overlay() -> void:
	var pm = combat.profile_manager if combat != null else null
	if pm == null:
		return
	UiSkin.draw_backdrop(self, Vector2(W, H), 0.985)
	# header band + currency bank
	UiSkin.draw_header_band(self, Rect2(0, 0, W, 96), 0.98, C_PURPLE)
	draw_rect(Rect2(0, 94, W, 2), _fade(C_GOLD, 0.85))
	_draw_sigil(Vector2(330, 28), 4.0)
	_draw_sigil(Vector2(950, 28), 4.0)
	_text("鍛造工坊", Vector2(640, 10), 4, C_GOLD_HI, 1, Color(0.02, 0.02, 0.06, 0.9), true)
	_text("永久守夜者強化 ／ 花費入帳碎片 ／ 每次購買立即儲存", Vector2(640, 48), 1, C_MUTED, 1, Color(0, 0, 0, 0.6))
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
	_text("生涯紀錄", Vector2(64, 579), 1, C_TEAL.lightened(0.15))
	_text("局數 %d　勝場 %d　擊倒 %d　金幣 %d　融合 %d　分裂 %d　進化 %d" % [
		int(lt.get("runs", 0)), int(lt.get("victories", 0)), int(lt.get("kills", 0)), int(lt.get("gold_collected", 0)),
		int(lt.get("fusions", 0)), int(lt.get("fissions", 0)), int(lt.get("evolutions", 0)),
	], Vector2(64, 595), 1, C_TEXT)
	_text("最高分 %06d　最佳區段 %02d　強化等級 %d / %d　%s" % [
		int(pm.best_score()), int(pm.best_stage()), int(pm.total_meta_levels()), max_total,
		("已儲存至 " + str(pm.storage_path).to_upper()) if bool(pm.disk_enabled) else "記憶體暫存檔案",
	], Vector2(64, 609), 1, C_MUTED)
	# feedback message / default hint
	if _workshop_message != "" and _workshop_message_t > 0.0:
		var ma: float = clampf(_workshop_message_t / 0.5, 0.0, 1.0)
		_text(_workshop_message, Vector2(640, 640), 2, _fade(C_GOLD_HI.lerp(C_LIME, _workshop_flash), ma), 1, Color(0, 0, 0, 0.7), true)
	else:
		_text("[1]-[6] 或點擊卡片購買 ／ 強化解鎖後套用於未來的每一局", Vector2(640, 640), 1, C_MUTED, 1, Color(0, 0, 0, 0.6))
	_draft_button(_workshop_close_rect(), "關閉 [T]", "返回", true, _workshop_close_rect().has_point(mouse), C_GOLD)
	_text("結算時每 5 枚未花費金幣化為 1 枚乙太 ／ 碎片於勝利或戰敗時入帳", Vector2(640, 704), 1, C_DIM, 1, Color(0, 0, 0, 0.6))


func _workshop_currency_chip(pos: Vector2, size: Vector2, cid: String, amount: int) -> void:
	var col: Color = Data.currency_color(cid)
	UiSkin.draw_round(self, Rect2(pos.x, pos.y, size.x, size.y), Color(0.027, 0.037, 0.09, 0.94), minf(size.y * 0.5, 14.0), Color(C_BORDER.r, C_BORDER.g, C_BORDER.b, 0.62), 1.0)
	_cut_rect(Rect2(pos.x + 12, pos.y + 2, size.x - 24, 1), 0.5, _fade(col, 0.5))
	_draw_currency_icon(Vector2(pos.x + 16, pos.y + size.y * 0.5), 6.0, col)
	_text(Data.currency_name(cid), Vector2(pos.x + 28, pos.y + (size.y - 7.0) * 0.5), 1, col.lightened(0.25))
	_text(str(amount), Vector2(pos.x + size.x - 10, pos.y + (size.y - 14.0) * 0.5), 2, C_GOLD_HI, 2, Color(0, 0, 0, 0.65))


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
	_cut_rect(Rect2(r.position.x + 12, r.position.y + 5, r.size.x - 24, 2), 1.0, col if not maxed else C_GOLD)
	var x: float = r.position.x + 16.0
	var y: float = r.position.y
	_text(str(d.display_name), Vector2(x, y + 12), 2, col.lightened(0.3), 0, Color(0.01, 0.01, 0.04, 0.85), true)
	_text("[%d]" % (i + 1), Vector2(r.position.x + r.size.x - 16, y + 13), 1, C_GOLD_HI, 2, Color(0, 0, 0, 0.7))
	_text(str(d.tagline), Vector2(x, y + 34), 1, C_GOLD_HI)
	# level pips
	for p in max_lvl:
		var px: float = x + float(p) * 31.0
		var on: bool = p < lvl
		_cut_rect(Rect2(px, y + 46, 26, 6), 3.0, col if on else Color(0.08, 0.10, 0.20, 0.95))
		if on:
			_cut_rect(Rect2(px + 4, y + 47, 18, 1), 0.5, col.lightened(0.45))
	_text("等級 %d / %d" % [lvl, max_lvl], Vector2(r.position.x + r.size.x - 16, y + 44), 1, C_GOLD_HI if maxed else C_MUTED, 2)
	# current effect
	_text("目前加成", Vector2(x, y + 63), 1, C_MUTED)
	var cur_txt: String = "尚未鍛造"
	var cur_col: Color = C_DIM
	if lvl > 0:
		cur_txt = str(d.level_texts[lvl - 1])
		cur_col = C_TEXT
	_text(cur_txt, Vector2(x, y + 78), 1, cur_col, 0, Color(0, 0, 0, 0.5))
	# next level effect + cost
	if not maxed:
		_text("下一級 等級 %d" % (lvl + 1), Vector2(x, y + 100), 1, C_TEAL.lightened(0.15))
		var lines: Array = _wrap_px(str(d.level_texts[lvl]), 348.0, 1)
		var ny: float = y + 114.0
		for li in mini(lines.size(), 2):
			_text(str(lines[li]), Vector2(x, ny), 1, C_TEXT.darkened(0.05))
			ny += 14.0
		var cx: float = x
		_text("花費", Vector2(cx, y + 145), 1, C_MUTED)
		cx += 40.0
		for cid in Data.CURRENCY_IDS:
			if not cost.has(cid):
				continue
			var cnum: int = int(cost[cid])
			var ccol: Color = Data.currency_color(str(cid))
			var have: int = int(pm.currency(str(cid)))
			var ok_c: bool = have >= cnum
			_draw_currency_icon(Vector2(cx + 4, y + 149), 4.4, ccol if ok_c else ccol.darkened(0.45))
			var ctxt: String = "%d" % cnum
			_text(ctxt, Vector2(cx + 12, y + 146), 1, ccol.lightened(0.25) if ok_c else C_RED.lightened(0.1))
			cx += 18.0 + float(PF.text_width(ctxt, 1)) + 10.0
	else:
		_text("已達最高等級", Vector2(x, y + 108), 2, C_GOLD_HI)
		_text("此項祝福已圓滿", Vector2(x, y + 131), 1, C_MUTED)
	# buy button
	var br: Rect2 = _workshop_buy_rect(i)
	var title: String = "已滿級" if maxed else ("購買 [%d]" % (i + 1))
	var sub: String = "已圓滿" if maxed else ("%s 等級 %d" % [str(d.display_name), lvl + 1] if afford else "碎片不足")
	_draft_button(br, title, sub, afford, buy_hover, col)
