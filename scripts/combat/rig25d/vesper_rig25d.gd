class_name VesperRig25D
extends Node2D
## VESPER 2.5D direction rig (native Godot 2D, no Spine/plugins).
##
## 5 restyled direction frames (-72 / -48 / 0 / +48 / +72 deg) rendered inside a
## 512x512 transparent SubViewport.  Only ONE view is visible at a time.
## - Direction state machine: bin boundaries -60/-24/+24/+60 with 3 deg hysteresis.
## - Residual aim angle inside the active bin applies a subtle whole-body lean
##   (clamped to +-12 deg, visual factor 0.55) around the feet pivot -> covers the
##   midpoint residual between 0 and +-48.
## - Procedural 2.5D animation: idle breathing + orb pulse, run bounce/sway,
##   cast (orb flash + hop), hit (white silhouette flash + shake).
## - Staff orb glow is an additive radial sprite placed at the per-view orb anchor
##   from rig25d_manifest.json.
##
## API mirrors DemonGirlCutoutRig where practical (rig_ready, set_aim_deg, set_motion,
## play_cast, play_hit, force_animation, reset_state, get_* getters) so Player / QA can
## drive it the same way.

signal view_changed(index: int, view_id: String)

const MANIFEST_PATH := "res://assets/characters/demon_girl/rig25d/rig25d_manifest.json"
const VIEW_IDS := ["aim_m72", "aim_m48", "aim_0", "aim_p48", "aim_p72"]
const KEY_ANGLES := [-72.0, -48.0, 0.0, 48.0, 72.0]
const BIN_BOUNDARIES := [-60.0, -24.0, 24.0, 60.0]
const HYSTERESIS_DEG := 3.0
const LEAN_MAX_DEG := 12.0
const OVERRIDE_ANIMS := ["cast", "hit"]
const CAST_LENGTH := 0.55
const HIT_LENGTH := 0.32
const FLASH_MAX := 0.82
const TARGET_CONTENT_HEIGHT_PX := 448.0
const TARGET_FEET_Y := 492.0
const TARGET_CENTER_X := 256.0

var rig_ready: bool = false
var views: Array = []
var aim_deg: float = 0.0
var active_index: int = 2
var base_anim: String = "idle"
var override_anim: String = ""
var override_remaining: float = 0.0
var run_ratio: float = 0.0
var manifest: Dictionary = {}


class View25D extends Node2D:
	const LEAN_MAX := 12.0
	const LEAN_VISUAL_FACTOR := 0.55
	const VIEW_CENTER := Vector2(256.0, 492.0)
	const GLOW_TEX_SIZE := 256
	const FLASH_MAX := 0.82

	var view_id: String = ""
	var key_angle_deg: float = 0.0
	var texture: Texture2D
	var pivot: Node2D
	var body: Sprite2D
	var flash_sprite: Sprite2D
	var flash_mat: ShaderMaterial
	var orb_glow: Sprite2D
	var orb_local: Vector2 = Vector2.ZERO
	var orb_radius_px: float = 60.0
	var frame_scale: float = 0.26
	var base_orb_scale: float = 1.0
	var residual_deg: float = 0.0
	var target_lean_deg: float = 0.0
	var smooth_residual: float = 0.0
	var anim: String = "idle"
	var anim_time: float = 0.0
	var run_speed: float = 1.0
	var flash: float = 0.0
	var orb_boost: float = 0.0
	var cast_t: float = -1.0
	var hit_t: float = -1.0
	var built: bool = false

	static var _glow_texture: GradientTexture2D
	static var _flash_shader: Shader

	static func _get_glow_texture() -> GradientTexture2D:
		if _glow_texture == null:
			var g := Gradient.new()
			g.set_color(0, Color(1, 1, 1, 1))
			g.set_color(1, Color(1, 1, 1, 0))
			g.add_point(0.35, Color(1, 1, 1, 0.55))
			var t := GradientTexture2D.new()
			t.gradient = g
			t.width = GLOW_TEX_SIZE
			t.height = GLOW_TEX_SIZE
			t.fill = GradientTexture2D.FILL_RADIAL
			t.fill_from = Vector2(0.5, 0.5)
			t.fill_to = Vector2(1.0, 0.5)
			_glow_texture = t
		return _glow_texture

	static func _get_flash_shader() -> Shader:
		if _flash_shader == null:
			var sh := Shader.new()
			sh.code = "shader_type canvas_item;\nuniform float flash = 0.0;\nvoid fragment(){\n\tfloat a = texture(TEXTURE, UV).a;\n\tCOLOR = vec4(1.0, 1.0, 1.0, a * clamp(flash, 0.0, 1.0));\n}\n"
			_flash_shader = sh
		return _flash_shader

	func setup(meta: Dictionary) -> void:
		view_id = str(meta.get("view_id", ""))
		key_angle_deg = float(meta.get("key_angle_deg", 0.0))
		var tex_path: String = str(meta.get("texture", ""))
		texture = load(tex_path) as Texture2D
		if texture == null:
			push_error("VesperRig25D.View25D: missing texture %s" % tex_path)
			return
		var content_h: float = float(meta.get("body_height_px", 1700.0))
		var feet_cx: float = float(meta.get("feet_center_x_px", 1024.0))
		var sole_y: float = float(meta.get("sole_y_px", 1900.0))
		var orb_arr = meta.get("orb_center_px", [1500.0, 950.0])
		orb_radius_px = float(meta.get("orb_radius_px", 60.0))
		frame_scale = 448.0 / maxf(content_h, 1.0)

		pivot = Node2D.new()
		pivot.name = "ViewPivot"
		pivot.position = VIEW_CENTER
		add_child(pivot)

		body = Sprite2D.new()
		body.name = "FrameSprite"
		body.texture = texture
		body.centered = false
		body.scale = Vector2(frame_scale, frame_scale)
		body.position = Vector2(-feet_cx * frame_scale, -sole_y * frame_scale)
		body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pivot.add_child(body)

		flash_sprite = Sprite2D.new()
		flash_sprite.name = "FlashOverlay"
		flash_sprite.texture = texture
		flash_sprite.centered = false
		flash_sprite.scale = body.scale
		flash_sprite.position = body.position
		flash_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		flash_sprite.visible = false
		flash_mat = ShaderMaterial.new()
		flash_mat.shader = _get_flash_shader()
		flash_mat.set_shader_parameter("flash", 0.0)
		flash_sprite.material = flash_mat
		pivot.add_child(flash_sprite)

		orb_local = Vector2((float(orb_arr[0]) - feet_cx) * frame_scale, (float(orb_arr[1]) - sole_y) * frame_scale)
		orb_glow = Sprite2D.new()
		orb_glow.name = "OrbGlow"
		orb_glow.texture = _get_glow_texture()
		orb_glow.position = orb_local
		var gm := CanvasItemMaterial.new()
		gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		orb_glow.material = gm
		base_orb_scale = orb_radius_px * frame_scale * 2.7 / (GLOW_TEX_SIZE * 0.5)
		orb_glow.scale = Vector2(base_orb_scale, base_orb_scale)
		orb_glow.modulate = Color(1.0, 0.56, 0.95, 0.52)
		pivot.add_child(orb_glow)

		built = true

	func set_aim_residual(deg: float) -> void:
		residual_deg = clampf(deg, -24.0, 24.0)
		target_lean_deg = clampf(deg, -LEAN_MAX, LEAN_MAX)

	func play_anim(anim_name: String, restart: bool) -> void:
		anim = anim_name
		if restart:
			anim_time = 0.0
			if anim_name == "cast":
				cast_t = 0.0
			elif anim_name == "hit":
				hit_t = 0.0
				flash = FLASH_MAX
			else:
				cast_t = -1.0
				hit_t = -1.0
				flash = 0.0

	func advance(delta: float, speed: float) -> void:
		if not built:
			return
		run_speed = speed
		var d: float = delta * speed
		anim_time += d
		smooth_residual = lerpf(smooth_residual, target_lean_deg, clampf(delta * 12.0, 0.0, 1.0))

		# timers
		if cast_t >= 0.0:
			cast_t += delta
			if cast_t >= 0.55:
				cast_t = -1.0
		orb_boost = 0.0
		if cast_t >= 0.0:
			orb_boost = sin(clampf(cast_t / 0.55, 0.0, 1.0) * PI)
		if hit_t >= 0.0:
			hit_t += delta
			if hit_t >= 0.32:
				hit_t = -1.0
				flash = 0.0
			else:
				flash = FLASH_MAX * (1.0 - hit_t / 0.32)
		else:
			flash = maxf(0.0, flash - delta * 6.0)

		# base motion
		var bob: float = 0.0
		var sway_x: float = 0.0
		var tilt_deg: float = 0.0
		if anim == "run":
			var ph: float = anim_time * 11.0
			bob = absf(sin(ph)) * 5.5
			sway_x = sin(ph) * 1.5
			tilt_deg = sin(ph) * 0.6
		else:
			var ph2: float = anim_time * 2.3
			bob = (sin(ph2) * 0.5 + 0.5) * 2.2
			tilt_deg = sin(ph2 * 0.5) * 0.35
		# cast hop
		var hop: float = orb_boost * 6.0
		var cast_tilt: float = -orb_boost * 2.0
		# hit shake
		var shake_x: float = 0.0
		var hit_tilt: float = 0.0
		if hit_t >= 0.0:
			shake_x = sin(hit_t * 85.0) * 6.0 * flash
			hit_tilt = sin(hit_t * 60.0) * 3.0 * flash

		pivot.position = VIEW_CENTER + Vector2(sway_x + shake_x, -(bob + hop))
		pivot.rotation_degrees = smooth_residual * LEAN_VISUAL_FACTOR + tilt_deg + cast_tilt + hit_tilt

		# orb glow pulse
		var pulse: float = 1.0 + 0.12 * sin(anim_time * 3.2 + (0.8 if anim == "run" else 0.0))
		var gs: float = base_orb_scale * pulse * (1.0 + orb_boost * 1.15)
		orb_glow.scale = Vector2(gs, gs)
		orb_glow.modulate = Color(1.0, 0.56, 0.95, clampf(0.50 + 0.14 * sin(anim_time * 3.2) + orb_boost * 0.5, 0.0, 1.0))

		# hit flash overlay
		flash_sprite.visible = flash > 0.002
		if flash_sprite.visible:
			flash_mat.set_shader_parameter("flash", flash)

	func get_lean_visual_deg() -> float:
		return smooth_residual * LEAN_VISUAL_FACTOR


func _ready() -> void:
	_build()


func _build() -> void:
	if rig_ready:
		return
	if FileAccess.file_exists(MANIFEST_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
		if parsed is Dictionary:
			manifest = parsed
	if manifest.is_empty():
		push_error("VesperRig25D: missing manifest %s" % MANIFEST_PATH)
		return
	var views_meta: Dictionary = manifest.get("views", {})
	for vid in VIEW_IDS:
		var meta: Dictionary = views_meta.get(vid, {})
		if meta.is_empty():
			push_error("VesperRig25D: missing view metadata for %s" % vid)
			return
		var v := View25D.new()
		v.name = "View_%s" % vid
		add_child(v)
		v.setup(meta)
		v.visible = false
		v.modulate = Color(1, 1, 1, 0)
		if not v.built:
			return
		views.append(v)
	rig_ready = views.size() == VIEW_IDS.size()
	if not rig_ready:
		return
	active_index = 2
	aim_deg = 0.0
	_apply_active_view()
	_play_all("idle", true)


func _nearest_bin(deg: float) -> int:
	if deg < BIN_BOUNDARIES[0]:
		return 0
	if deg < BIN_BOUNDARIES[1]:
		return 1
	if deg < BIN_BOUNDARIES[2]:
		return 2
	if deg < BIN_BOUNDARIES[3]:
		return 3
	return 4


## Aim angle in degrees (0 = straight back / forward, negative = screen-left, positive = screen-right).
func set_aim_deg(deg: float) -> void:
	aim_deg = deg
	if not rig_ready:
		return
	var prev: int = active_index
	var target: int = _nearest_bin(deg)
	while target > active_index:
		var b: float = BIN_BOUNDARIES[active_index]
		if deg >= b + HYSTERESIS_DEG:
			active_index += 1
		else:
			break
	while target < active_index:
		var b2: float = BIN_BOUNDARIES[active_index - 1]
		if deg <= b2 - HYSTERESIS_DEG:
			active_index -= 1
		else:
			break
	if active_index != prev:
		_apply_active_view()
		view_changed.emit(active_index, VIEW_IDS[active_index])
	var offset: float = deg - KEY_ANGLES[active_index]
	for i in views.size():
		if i == active_index:
			views[i].set_aim_residual(offset)
		else:
			views[i].set_aim_residual(0.0)


func _apply_active_view() -> void:
	for i in views.size():
		var v = views[i]
		if i == active_index:
			v.visible = true
			v.modulate = Color(1, 1, 1, 1)
		else:
			v.visible = false
			v.modulate = Color(1, 1, 1, 0)
			v.set_aim_residual(0.0)


func _process(delta: float) -> void:
	if not rig_ready:
		return
	if override_anim != "":
		override_remaining = maxf(0.0, override_remaining - delta)
		if override_remaining <= 0.0:
			override_anim = ""
			_play_all(base_anim, true)
	var speed: float = 1.0 + 0.35 * clampf(run_ratio, 0.0, 1.5)
	for v in views:
		v.advance(delta, speed)


func _play_all(anim_name: String, restart: bool) -> void:
	for v in views:
		if v.built:
			v.play_anim(anim_name, restart)


## Called every frame: switches between idle and run unless cast/hit override is active.
func set_motion(moving: bool, auto_run_ratio: float = 0.0) -> void:
	run_ratio = auto_run_ratio
	var want: String = "run" if moving else "idle"
	if want != base_anim:
		base_anim = want
		if override_anim == "":
			_play_all(base_anim, true)


func play_cast() -> void:
	_trigger_override("cast")


func play_hit() -> void:
	_trigger_override("hit")


func _trigger_override(anim_name: String) -> void:
	override_anim = anim_name
	var length: float = 0.5
	if anim_name == "cast":
		length = CAST_LENGTH
	elif anim_name == "hit":
		length = HIT_LENGTH
	override_remaining = maxf(0.1, length)
	_play_all(anim_name, true)


## Manual trigger used by QA/tests to hold a specific animation state for a screenshot.
func force_animation(anim_name: String, restart: bool = true) -> void:
	if not rig_ready:
		return
	if anim_name == "idle" or anim_name == "run":
		override_anim = ""
		override_remaining = 0.0
		base_anim = anim_name
		_play_all(anim_name, restart)
	elif OVERRIDE_ANIMS.has(anim_name):
		_trigger_override(anim_name)


func reset_state() -> void:
	if not rig_ready:
		return
	override_anim = ""
	override_remaining = 0.0
	base_anim = "idle"
	aim_deg = 0.0
	active_index = 2
	run_ratio = 0.0
	_apply_active_view()
	_play_all("idle", true)


func get_aim_deg() -> float:
	return aim_deg


func get_active_index() -> int:
	return active_index


func get_active_view_id() -> String:
	return VIEW_IDS[active_index]


func get_active_view_node():
	return views[active_index] if active_index >= 0 and active_index < views.size() else null


func get_visible_view_ids() -> Array[String]:
	var out: Array[String] = []
	for i in views.size():
		if views[i].visible and views[i].modulate.a > 0.99:
			out.append(VIEW_IDS[i])
	return out


func get_current_weights() -> PackedFloat32Array:
	var w := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	if active_index >= 0 and active_index < 5:
		w[active_index] = 1.0
	return w


func get_animation_names() -> Array[String]:
	var out: Array[String] = []
	for nm in manifest.get("anim_names", ["idle", "run", "cast", "hit"]):
		out.append(str(nm))
	return out


func get_view_count() -> int:
	return views.size()


func get_active_anim() -> String:
	return override_anim if override_anim != "" else base_anim


func get_active_orb_local_position() -> Vector2:
	var v = get_active_view_node()
	if v == null or not v.built:
		return Vector2.ZERO
	return v.pivot.position + v.orb_local
