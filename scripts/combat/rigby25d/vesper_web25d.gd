class_name VesperWeb25D
extends Node2D
## Web flipbook 2.5D rig for VESPER: plays the Rigby2D-baked frame atlases
## (assets/characters/demon_girl/rigby25d/web/sheet_*.png + web_frames.json).
## Same API / 5-direction state machine / lean / orb glow as VesperRigby25D so the Web export
## can swap the RigbySkeleton2D GDExtension player for this pure-GDScript flipbook player.
##
## Baked clips (per view): idle 10f @5fps loop, run 10f @16.7fps loop, cast 10f one-shot, hit 6f one-shot.

signal view_changed(index: int, view_id: String)

const WEB_MANIFEST_PATH := "res://assets/characters/demon_girl/rigby25d/web/web25d_manifest.json"
const WEB_FRAMES_PATH := "res://assets/characters/demon_girl/rigby25d/web/web_frames.json"
const VIEW_IDS := ["aim_m72", "aim_m48", "aim_0", "aim_p48", "aim_p72"]
const KEY_ANGLES := [-72.0, -48.0, 0.0, 48.0, 72.0]
const BIN_BOUNDARIES := [-60.0, -24.0, 24.0, 60.0]
const HYSTERESIS_DEG := 3.0
const LEAN_MAX_DEG := 12.0
const LEAN_VISUAL_FACTOR := 0.55
const OVERRIDE_ANIMS := ["cast", "hit"]
const TARGET_CONTENT_HEIGHT_PX := 448.0
const TARGET_FEET_Y := 492.0
const TARGET_CENTER_X := 256.0
const TILE_PX := 256.0
const FRAME_CANVAS_PX := 512.0
const FRAME_FEET_X := 256.0
const FRAME_FEET_Y := 492.0

var rig_ready: bool = false
var views: Array = []
var aim_deg: float = 0.0
var active_index: int = 2
var base_anim: String = "idle"
var override_anim: String = ""
var override_remaining: float = 0.0
var run_ratio: float = 0.0
var manifest: Dictionary = {}
var frames_db: Dictionary = {}
var clip_meta: Dictionary = {}
var sheets: Array = []
var anim_t: float = 0.0
var elapsed: float = 0.0
var _glow_tex: GradientTexture2D


class ViewWeb extends Node2D:
	const LEAN_VISUAL_FACTOR := 0.55
	const GLOW_TEX_SIZE := 256
	const TARGET_H := 448.0
	const FEET_X := 256.0
	const FEET_Y := 492.0
	const FRAME_SCALE := 2.0

	var view_id: String = ""
	var sprite: Sprite2D
	var orb_glow: Sprite2D
	var orb_local: Vector2 = Vector2.ZERO
	var base_orb_scale: float = 1.0
	var residual_deg: float = 0.0
	var target_lean_deg: float = 0.0
	var smooth_residual: float = 0.0
	var anim_time: float = 0.0
	var flash: float = 0.0
	var orb_boost: float = 0.0
	var built: bool = false

	func setup(meta: Dictionary, glow_tex: GradientTexture2D, first_sheet: Texture2D, first_rect: Rect2) -> void:
		view_id = str(meta.get("view_id", ""))
		sprite = Sprite2D.new()
		sprite.name = "FrameSprite"
		sprite.centered = false
		sprite.region_enabled = true
		sprite.texture = first_sheet
		sprite.region_rect = first_rect
		sprite.scale = Vector2(FRAME_SCALE, FRAME_SCALE)
		sprite.position = Vector2(-FEET_X, -FEET_Y)
		add_child(sprite)
		var body_h: float = float(meta.get("body_height_px", 900.0))
		var feet_cx: float = float(meta.get("feet_center_x_px", 512.0))
		var sole_y: float = float(meta.get("sole_y_px", 1024.0))
		var orb_arr = meta.get("orb_center_px", [700.0, 480.0])
		var orb_r: float = float(meta.get("orb_radius_px", 34.0))
		var sc: float = TARGET_H / maxf(body_h, 1.0)
		# orb position relative to the feet-centre origin in 512-frame pixels (1024 rig space * sc)
		orb_local = Vector2((float(orb_arr[0]) - feet_cx) * sc, (float(orb_arr[1]) - sole_y) * sc)
		orb_glow = Sprite2D.new()
		orb_glow.name = "OrbGlow"
		orb_glow.texture = glow_tex
		orb_glow.position = orb_local
		var gm := CanvasItemMaterial.new()
		gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		orb_glow.material = gm
		base_orb_scale = orb_r * sc * 2.7 / (GLOW_TEX_SIZE * 0.5)
		orb_glow.scale = Vector2(base_orb_scale, base_orb_scale)
		orb_glow.modulate = Color(1.0, 0.56, 0.95, 0.5)
		add_child(orb_glow)
		built = true

	func set_frame(sheet_tex: Texture2D, rect: Rect2) -> void:
		if built:
			sprite.texture = sheet_tex
			sprite.region_rect = rect

	func set_aim_residual(deg: float) -> void:
		residual_deg = clampf(deg, -24.0, 24.0)
		target_lean_deg = clampf(deg, -12.0, 12.0)

	func advance_visual(delta: float) -> void:
		if not built:
			return
		anim_time += delta
		smooth_residual = lerpf(smooth_residual, target_lean_deg, clampf(delta * 12.0, 0.0, 1.0))
		rotation_degrees = smooth_residual * LEAN_VISUAL_FACTOR
		var pulse: float = 1.0 + 0.12 * sin(anim_time * 3.2)
		var gs: float = base_orb_scale * pulse * (1.0 + orb_boost * 1.15)
		orb_glow.scale = Vector2(gs, gs)
		orb_glow.modulate = Color(1.0, 0.56, 0.95, clampf(0.48 + 0.14 * sin(anim_time * 3.2) + orb_boost * 0.5, 0.0, 1.0))
		if flash > 0.0:
			modulate = Color(1.0, 1.0 - 0.32 * flash, 1.0 - 0.22 * flash, modulate.a)
		else:
			modulate = Color(1, 1, 1, modulate.a)


func _make_glow_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 256
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


func _ready() -> void:
	_build()


func _build() -> void:
	if rig_ready:
		return
	if not FileAccess.file_exists(WEB_MANIFEST_PATH) or not FileAccess.file_exists(WEB_FRAMES_PATH):
		push_error("VesperWeb25D: missing web manifest/frames json")
		return
	manifest = JSON.parse_string(FileAccess.get_file_as_string(WEB_MANIFEST_PATH))
	frames_db = JSON.parse_string(FileAccess.get_file_as_string(WEB_FRAMES_PATH))
	clip_meta = frames_db.get("clips", {})
	for sp in frames_db.get("sheets", []):
		var tex: Texture2D = load(str(sp)) as Texture2D
		if tex == null:
			push_error("VesperWeb25D: missing sheet %s" % sp)
			return
		sheets.append(tex)
	_glow_tex = _make_glow_texture()
	var views_meta: Dictionary = manifest.get("views", {})
	var views_frames: Dictionary = frames_db.get("views", {})
	for vid in VIEW_IDS:
		var meta: Dictionary = views_meta.get(vid, {})
		if meta.is_empty():
			push_error("VesperWeb25D: missing view meta for %s" % vid)
			return
		var v = ViewWeb.new()
		v.name = "View_%s" % vid
		v.position = Vector2(TARGET_CENTER_X, TARGET_FEET_Y)
		add_child(v)
		var fr = _first_frame(vid)
		v.setup(meta, _glow_tex, sheets[int(fr[0])], Rect2(fr[1], fr[2], TILE_PX, TILE_PX))
		v.visible = false
		v.modulate = Color(1, 1, 1, 0)
		views.append(v)
	rig_ready = views.size() == VIEW_IDS.size()
	if not rig_ready:
		return
	active_index = 2
	aim_deg = 0.0
	_apply_active_view()
	anim_t = 0.0
	_apply_frame()


func _first_frame(vid: String) -> Array:
	var fr = frames_db["views"][vid]["clips"]["idle"][0]
	return fr


func _apply_frame() -> void:
	if views.is_empty():
		return
	var anim: String = get_active_anim()
	var clip: Dictionary = clip_meta.get(anim, {})
	var frames: Array = frames_db["views"][VIEW_IDS[active_index]]["clips"].get(anim, [])
	if frames.is_empty():
		return
	var fps: float = float(clip.get("fps", 10.0))
	var loop: bool = bool(clip.get("loop", true))
	var idx: int = int(anim_t * fps)
	if loop:
		idx = idx % frames.size()
	else:
		idx = clampi(idx, 0, frames.size() - 1)
	var fr = frames[idx]
	views[active_index].set_frame(sheets[int(fr[0])], Rect2(float(fr[1]), float(fr[2]), TILE_PX, TILE_PX))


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
		_apply_frame()
		view_changed.emit(active_index, VIEW_IDS[active_index])
	var offset: float = deg - KEY_ANGLES[active_index]
	for i in views.size():
		if i == active_index:
			views[i].set_aim_residual(offset)
		else:
			views[i].set_aim_residual(0.0)


func _process(delta: float) -> void:
	if not rig_ready:
		return
	elapsed += delta
	var speed: float = 1.0 + 0.35 * clampf(run_ratio, 0.0, 1.5)
	anim_t += delta * speed
	if override_anim != "":
		override_remaining = maxf(0.0, override_remaining - delta)
		if override_anim == "cast":
			views[active_index].orb_boost = sin(clampf(1.0 - override_remaining / 0.6, 0.0, 1.0) * PI)
		if override_anim == "hit":
			views[active_index].flash = clampf(override_remaining / 0.35, 0.0, 1.0) * 0.82
		if override_remaining <= 0.0:
			override_anim = ""
			views[active_index].orb_boost = 0.0
			views[active_index].flash = 0.0
			anim_t = 0.0
			_apply_frame()
	_apply_frame()
	for i in views.size():
		views[i].advance_visual(delta)
		if i != active_index:
			views[i].orb_boost = 0.0
			views[i].flash = 0.0


func set_motion(moving: bool, auto_run_ratio: float = 0.0) -> void:
	run_ratio = auto_run_ratio
	var want: String = "run" if moving else "idle"
	if want != base_anim:
		base_anim = want
		if override_anim == "":
			anim_t = 0.0
			_apply_frame()


func play_cast() -> void:
	_trigger_override("cast")


func play_hit() -> void:
	_trigger_override("hit")


func _trigger_override(anim_name: String) -> void:
	override_anim = anim_name
	override_remaining = 0.6 if anim_name == "cast" else 0.35
	anim_t = 0.0
	if anim_name == "hit":
		views[active_index].flash = 0.82
	_apply_frame()


func force_animation(anim_name: String, _restart: bool = true) -> void:
	if not rig_ready:
		return
	if anim_name == "idle" or anim_name == "run":
		override_anim = ""
		override_remaining = 0.0
		base_anim = anim_name
		views[active_index].orb_boost = 0.0
		views[active_index].flash = 0.0
		anim_t = 0.0
		_apply_frame()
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
	anim_t = 0.0
	for v in views:
		v.orb_boost = 0.0
		v.flash = 0.0
		v.set_aim_residual(0.0)
	_apply_active_view()
	_apply_frame()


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
	for nm in ["idle", "run", "cast", "hit"]:
		out.append(nm)
	return out


func get_view_count() -> int:
	return views.size()


func get_active_anim() -> String:
	return override_anim if override_anim != "" else base_anim


func get_active_orb_local_position() -> Vector2:
	var v = get_active_view_node()
	if v == null or not v.built:
		return Vector2.ZERO
	return v.orb_local


func get_active_frame_index() -> int:
	var anim: String = get_active_anim()
	var clip: Dictionary = clip_meta.get(anim, {})
	var frames: Array = frames_db["views"][VIEW_IDS[active_index]]["clips"].get(anim, [])
	if frames.is_empty():
		return -1
	var idx: int = int(anim_t * float(clip.get("fps", 10.0)))
	if bool(clip.get("loop", true)):
		idx = idx % frames.size()
	else:
		idx = clampi(idx, 0, frames.size() - 1)
	return idx
