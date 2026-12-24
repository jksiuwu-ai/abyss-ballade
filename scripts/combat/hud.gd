extends Control
## Pixel-art HUD rendered entirely with immediate draw calls and the original 5x7 pixel font.
## Attached to CombatScene/HUD/HudView. Also owns pause / restart key handling.

const PF = preload("res://scripts/combat/pixel_font.gd")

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

# Web-only virtual joystick, sitting at the lower-left just above the Nova Ward card.
const JOY_CENTER := Vector2(104.0, 560.0)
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

var _floats: Array[Dictionary] = []
var _banner: Dictionary = {}
var _hit_flash: float = 0.0
var _t: float = 0.0
var _overlay_t: float = 0.0
var _last_state: String = "playing"
var _low_hp_smooth: float = 0.0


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


# ---------------------------------------------------------------------------
# Input: pause + restart (HUD CanvasLayer runs with PROCESS_MODE_ALWAYS)
# ---------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if combat == null:
		return
	if _joystick_enabled and _handle_joystick_pointer(event):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.keycode
		if key == 0:
			key = event.physical_keycode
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
		_release_joystick()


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


func _handle_joystick_pointer(event: InputEvent) -> bool:
	if str(combat.state) != "playing" or get_tree().paused:
		if _joy_active:
			_release_joystick()
		return false
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if not _joy_active and _is_on_joystick(st.position):
				_begin_joystick(st.index, st.position)
				get_viewport().set_input_as_handled()
				return true
		elif _joy_active and _joy_pointer == st.index:
			_release_joystick()
			get_viewport().set_input_as_handled()
			return true
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _joy_active and _joy_pointer == sd.index:
			_drag_joystick(sd.position)
			get_viewport().set_input_as_handled()
			return true
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if not _joy_active and _is_on_joystick(mb.position):
					_begin_joystick(-2, mb.position)
					get_viewport().set_input_as_handled()
					return true
			elif _joy_active and _joy_pointer == -2:
				_release_joystick()
				get_viewport().set_input_as_handled()
				return true
	elif event is InputEventMouseMotion:
		if _joy_active and _joy_pointer == -2:
			_drag_joystick((event as InputEventMouseMotion).position)
			get_viewport().set_input_as_handled()
			return true
	return false


func _process(delta: float) -> void:
	_t += delta
	if combat == null:
		return
	var paused: bool = get_tree().paused
	if _joy_active and (paused or str(combat.state) != "playing"):
		_release_joystick()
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


# ---------------------------------------------------------------------------
# Main paint pass
# ---------------------------------------------------------------------------
func _draw() -> void:
	if combat == null or camera == null:
		return
	_draw_aim_preview()
	_draw_enemy_bars()
	_draw_floats()
	_draw_top_hud()
	_draw_bottom_hud()
	_draw_joystick()
	_draw_banner()

	if get_tree().paused:
		_draw_pause_overlay()
	elif str(combat.state) != "playing":
		_draw_end_overlay()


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
		var bw: float = 30.0
		if e.kind == "brute":
			bw = 42.0
		elif e.kind == "skitter":
			bw = 24.0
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
		var col: Color = C_TEAL if bool(e.is_slowed()) else e.bar_color
		var fw: float = floor((bw) * ratio)
		if fw > 0.0:
			draw_rect(Rect2(x, y, fw, 5.0), col)
			draw_rect(Rect2(x, y, fw, 1.0), col.lightened(0.35))
			draw_rect(Rect2(x, y + 4.0, fw, 1.0), col.darkened(0.3))
		# 25% notches
		for i in range(1, 4):
			draw_rect(Rect2(x + floor(bw * float(i) / 4.0), y, 1.0, 5.0), Color(0.02, 0.02, 0.07, 0.55))
		if bool(e.is_slowed()):
			# frosty tick at the right of the bar
			draw_rect(Rect2(x + bw + 3.0, y + 1.0, 3.0, 3.0), Color("#8fefff"))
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
	# ---- top-left: identity + health ----
	var p = combat.player
	var hp: float = float(p.hp)
	var max_hp: float = float(p.max_hp)
	_panel(Rect2(24, 16, 312, 64), C_BORDER, C_PANEL, 5.0, C_TEAL)
	_draw_sigil(Vector2(36, 28), 4.0)
	_text("ABYSS BALLADE", Vector2(86, 22), 2, C_GOLD_HI, 0, Color(0.02, 0.02, 0.06, 0.7))
	_text("SUNKEN LANE  //  AUTOFIRE %s" % ("ON" if bool(p.autofire_enabled) else "OFF"), Vector2(86, 38), 1, C_TEAL.lightened(0.15) if bool(p.autofire_enabled) else C_MUTED)
	var ratio: float = clampf(hp / max_hp, 0.0, 1.0)
	var hp_col: Color = C_TEAL
	if ratio <= 0.35:
		hp_col = C_RED.lerp(C_ORANGE, 0.5 + 0.5 * sin(_t * 8.0))
	elif ratio <= 0.6:
		hp_col = C_GOLD
	# slow damage "ghost" bar behind the current health
	_bar(Rect2(86, 51, 152, 13), ratio, hp_col, 0, 1.0)
	# small pixel cross/heart marker left of the bar
	draw_rect(Rect2(72, 53, 8, 8), C_INK)
	draw_rect(Rect2(74, 54, 4, 6), _fade(C_RED, 1.0))
	draw_rect(Rect2(73, 55, 6, 2), _fade(C_RED, 1.0))
	_text("%d/%d" % [int(ceil(hp)), int(max_hp)], Vector2(246, 51), 2, C_TEXT if ratio > 0.35 else Color("#ffd7dc"), 0, Color(0.02, 0.02, 0.06, 0.7))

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

	# boss health bar (only during wave 6)
	if combat.boss_enemy != null and is_instance_valid(combat.boss_enemy):
		var boss = combat.boss_enemy
		draw_rect(Rect2(528, 51, 224, 11), Color(0.035, 0.02, 0.085, 0.82))
		_text("GRAVEMAW  //  THE GATE EYE", Vector2(640, 53), 1, Color("#ffb0f1"), 1, Color(0.04, 0.01, 0.08, 0.92))
		draw_rect(Rect2(446, 64, 388, 15), Color(0.02, 0.015, 0.06, 0.9))
		_bar(Rect2(448, 66, 384, 11), float(boss.hp) / float(boss.max_hp), Color("#ff5ce0"), 8, 1.0, Color("#25102f"), Color("#0a0414"))

	# ---- top-right: score + best ----
	_panel(Rect2(944, 16, 312, 64), C_BORDER, C_PANEL, 5.0, C_GOLD)
	_text("SCORE", Vector2(960, 24), 1, C_MUTED)
	_text("%06d" % int(combat.score), Vector2(960, 38), 3, C_GOLD_HI, 0, Color(0.02, 0.02, 0.06, 0.75))
	draw_rect(Rect2(1098, 27, 1, 40), _fade(C_BORDER, 0.8))
	_text("BEST", Vector2(1112, 24), 1, C_MUTED)
	var best_now: int = maxi(int(combat.best_score), int(combat.score))
	_text("%06d" % best_now, Vector2(1112, 39), 2, C_TEAL.lightened(0.15), 0, Color(0.02, 0.02, 0.06, 0.7))
	_text("WAVE %02d" % int(combat.best_wave), Vector2(1112, 56), 1, C_DIM)
	_draw_small_diamond(Vector2(1256 - 20, 24), 3.0, C_GOLD)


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
		_text(str(s.name), Vector2(cx + 48, cy + 10), 2, col.lightened(0.28) if not dim else C_MUTED, 0, Color(0.02, 0.02, 0.06, 0.7))
		var state_txt: String = "SILENT" if not playing_now else str(s.label)
		var state_col: Color = C_DIM if not playing_now else (col.lightened(0.25) if active else (C_GOLD_HI if flash > 0.0 else (C_TEAL if str(s.state) == "ready" else C_MUTED)))
		_text(state_txt, Vector2(cx + 48, cy + 28), 1, state_col, 0, Color(0, 0, 0, 0.45))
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

	# ---- bottom-right: controls (5 compact rows; autofire is dynamic) ----
	_panel(Rect2(1024, 624, 232, 84), C_BORDER, C_PANEL, 5.0)
	if _joystick_enabled:
		_control_row(1038, 630, "STICK", "MOVE (2D)")
	else:
		_control_row(1038, 630, "WASD", "MOVE (2D)")
	_control_row(1038, 645, "MOUSE", "AIM (R-STICK)")
	var af_on: bool = bool(p.autofire_enabled)
	_control_row(1038, 660, "F", "AUTOFIRE ON" if af_on else "AUTOFIRE OFF", C_TEAL.lightened(0.2) if af_on else C_GOLD)
	_control_row(1038, 675, "SPACE", "NOVA WARD")
	_control_row(1038, 690, "P / R", "PAUSE / RESTART")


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


func _draw_end_overlay() -> void:
	var st: String = str(combat.state)
	var ov: float = clampf((_overlay_t - 0.2) / 0.6, 0.0, 1.0)
	if ov <= 0.0:
		return
	var victory: bool = st == "victory"
	var accent: Color = C_GOLD if victory else C_RED
	draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.015, 0.055, 0.72 * ov))
	var r := Rect2(330, 190, 620, 356)
	_panel(r, C_BORDER_HI, C_PANEL, 8.0, accent, ov)
	var top_y: float = 212.0
	_text("VICTORY" if victory else "GAME OVER", Vector2(640, top_y), 2, _fade(accent.lightened(0.25), ov), 1, Color(0, 0, 0, 0.8 * ov), true)
	var title_txt: String = "THE DEEP IS SEALED" if victory else "THE LANTERN GUTTERS"
	_text(title_txt, Vector2(640, top_y + 28), 4, _fade(Color("#fff5db"), ov), 1, Color(0.0, 0.0, 0.03, 0.9 * ov), true)
	var sub_txt: String = "GRAVEMAW HAS FALLEN - THE RIFT CLOSES" if victory else "THE ORBS GROW DARK IN THE DEEP"
	_text(sub_txt, Vector2(640, top_y + 76), 1, _fade(C_MUTED, ov), 1, Color(0, 0, 0, 0.6 * ov))
	var lw: float = clampf((_overlay_t - 0.35) / 0.4, 0.0, 1.0) * 250.0
	if lw > 0.0:
		draw_rect(Rect2(640 - lw, 306, lw * 2.0, 2), _fade(accent, ov))
		_draw_small_diamond(Vector2(640, 307), 5.0, _fade(accent, ov))

	# stats grid
	var sy: float = 330.0
	_text("FINAL SCORE", Vector2(436, sy), 1, _fade(C_MUTED, ov))
	_text("%06d" % int(combat.score), Vector2(436, sy + 14), 3, _fade(C_GOLD_HI, ov), 0, Color(0.0, 0.0, 0.03, 0.8 * ov))
	_text("BEST SCORE", Vector2(844, sy), 1, _fade(C_MUTED, ov), 2)
	_text("%06d" % maxi(int(combat.best_score), int(combat.score)), Vector2(844, sy + 16), 2, _fade(C_TEAL.lightened(0.2), ov), 2, Color(0.0, 0.0, 0.03, 0.8 * ov))

	var wave_reached: int = int(combat.wave_count) if victory else mini(int(combat.wave_index) + 1, int(combat.wave_count))
	var col1x: float = 398.0
	var col2x: float = 640.0
	var col3x: float = 882.0
	var gy: float = 398.0
	_text("WAVE REACHED", Vector2(col1x, gy), 1, _fade(C_MUTED, ov), 1)
	_text("%02d / %02d" % [wave_reached, int(combat.wave_count)], Vector2(col1x, gy + 14), 2, _fade(C_TEXT, ov), 1, Color(0, 0, 0, 0.7 * ov))
	_text("FOES FELLED", Vector2(col2x, gy), 1, _fade(C_MUTED, ov), 1)
	_text("%02d" % int(combat.kills), Vector2(col2x, gy + 14), 2, _fade(C_TEXT, ov), 1, Color(0, 0, 0, 0.7 * ov))
	_text("TIME", Vector2(col3x, gy), 1, _fade(C_MUTED, ov), 1)
	_text(_fmt_time(float(combat.elapsed)), Vector2(col3x, gy + 14), 2, _fade(C_TEXT, ov), 1, Color(0, 0, 0, 0.7 * ov))
	var gy2: float = 446.0
	_text("ORB CATCHES  %02d" % int(combat.catches), Vector2(col1x, gy2), 1, _fade(C_TEAL, ov), 1)
	_text("MISSED ORBS  %02d" % int(combat.misses), Vector2(col2x, gy2), 1, _fade(C_MUTED, ov), 1)
	_text("BEST WAVE  %02d" % int(combat.best_wave), Vector2(col3x, gy2), 1, _fade(C_GOLD, ov), 1)

	# prompt, pulsing after the panel has faded in
	if ov > 0.85:
		var pa: float = 0.65 + 0.35 * sin(_t * 5.0)
		draw_rect(Rect2(430, 480, 420, 1), _fade(C_BORDER, ov))
		var prompt: String = "[R]  RELIGHT THE LANTERN" if not victory else "[R]  WALK THE LANE AGAIN"
		_text(prompt, Vector2(640, 498), 2, _fade(accent.lightened(0.3), pa), 1, Color(0.0, 0.0, 0.03, 0.9), true)
		var flavor: String = "THE LANE REMEMBERS EVERY RELAY" if victory else "EVERY RELAY BRINGS THE LANTERN BACK"
		_text(flavor, Vector2(640, 520), 1, _fade(C_MUTED, pa * 0.8), 1)
