class_name VesperRigby25D
extends Node2D
## VESPER 2.5D direction rig powered by Rigby2D (RigbySkeleton2D GDExtension runtime).
##
## 5 direction views loaded from assets/characters/demon_girl/rigby25d/<view>/<view>.skel
## (skeleton: 9 bones root/torso/head/hair/wing_l/wing_r/leg_l/leg_r/staff; clips:
## idle, run, cast, hit authored with the Rigby2D CLI Python scripting API).
##
## - One visible view at a time (no ghosting).
## - Direction state machine: bin boundaries -60/-24/+24/+60, 3 deg hysteresis.
## - Residual aim angle inside the active bin applies a subtle lean of the whole view node
##   around the feet centre (clamped +-12 deg, visual factor 0.55).
## - Procedural orb glow (additive radial sprite anchored at the per-view orb anchor from the
##   manifest) boosts during cast.  Hit feedback: view tint pulse (light warm-modulate flash).
## - API mirrors VesperRig25D / DemonGirlCutoutRig so Player / QA can drive either.

signal view_changed(index: int, view_id: String)

const MANIFEST_PATH := "res://assets/characters/demon_girl/rigby25d/rigby25d_manifest.json"
const VIEW_IDS := ["aim_m72", "aim_m48", "aim_0", "aim_p48", "aim_p72"]
const KEY_ANGLES := [-72.0, -48.0, 0.0, 48.0, 72.0]
const BIN_BOUNDARIES := [-60.0, -24.0, 24.0, 60.0]
const HYSTERESIS_DEG := 3.0
const LEAN_MAX_DEG := 12.0
const OVERRIDE_ANIMS := ["cast", "hit"]
const CAST_LENGTH := 0.6
const HIT_LENGTH := 0.35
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
var elapsed: float = 0.0
var _glow_tex: GradientTexture2D


class ViewRigby extends Node2D:
	const LEAN_MAX := 12.0
	const LEAN_VISUAL_FACTOR := 0.55
	const GLOW_TEX_SIZE := 256
	const TARGET_H := 448.0

	var view_id: String = ""
	var key_angle_deg: float = 0.0
	var rig: Node
	var orb_glow: Sprite2D
	var orb_local: Vector2 = Vector2.ZERO
	var base_orb_scale: float = 1.0
	var frame_scale: float = 0.5
	var residual_deg: float = 0.0
	var target_lean_deg: float = 0.0
	var smooth_residual: float = 0.0
	var anim_time: float = 0.0
	var flash: float = 0.0
	var orb_boost: float = 0.0
	var built: bool = false

	func setup(meta: Dictionary, glow_tex: GradientTexture2D) -> void:
		view_id = str(meta.get("view_id", ""))
		key_angle_deg = float(meta.get("key_angle_deg", 0.0))
		var skel_path: String = str(meta.get("skeleton_file", ""))
		var atlas_path: String = str(meta.get("atlas_file", ""))
		var inst = ClassDB.instantiate("RigbySkeleton2D")
		if inst == null:
			push_error("VesperRigby25D: RigbySkeleton2D class not available (addons/rigby2d missing?)")
			return
		rig = inst
		rig.name = "Skeleton"
		rig.set("skeleton_file", skel_path)
		rig.set("atlas_file", atlas_path)
		rig.set("playing", true)
		add_child(rig)
		var err: String = str(rig.call("get_load_error"))
		if err != "":
			push_error("VesperRigby25D: failed to load %s: %s" % [skel_path, err])
			return
		var body_h: float = float(meta.get("body_height_px", 900.0))
		var feet_cx: float = float(meta.get("feet_center_x_px", 512.0))
		var sole_y: float = float(meta.get("sole_y_px", 1024.0))
		var orb_arr = meta.get("orb_center_px", [700.0, 480.0])
		var orb_r: float = float(meta.get("orb_radius_px", 34.0))
		frame_scale = TARGET_H / maxf(body_h, 1.0)
		rig.scale = Vector2(frame_scale, frame_scale)
		# View origin = feet centre on the ground.  Rigby rig space: root at canvas (512,1024),
		# y down in Godot: canvas point (x,y) -> rig local (x-512, y-1024).
		rig.position = Vector2(-(feet_cx - 512.0) * frame_scale, (1024.0 - sole_y) * frame_scale)
		orb_local = rig.position + Vector2((float(orb_arr[0]) - 512.0) * frame_scale, (float(orb_arr[1]) - 1024.0) * frame_scale)
		orb_glow = Sprite2D.new()
		orb_glow.name = "OrbGlow"
		orb_glow.texture = glow_tex
		orb_glow.position = orb_local
		var gm := CanvasItemMaterial.new()
		gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		orb_glow.material = gm
		base_orb_scale = orb_r * frame_scale * 2.7 / (GLOW_TEX_SIZE * 0.5)
		orb_glow.scale = Vector2(base_orb_scale, base_orb_scale)
		orb_glow.modulate = Color(1.0, 0.56, 0.95, 0.5)
		add_child(orb_glow)
		built = true

	func play_anim(anim_name: String, loop: bool, mix: float) -> void:
		if built:
			rig.call("play", anim_name, loop, mix)

	func set_speed(s: float) -> void:
		if built:
			rig.set("speed", s)

	func set_aim_residual(deg: float) -> void:
		residual_deg = clampf(deg, -24.0, 24.0)
		target_lean_deg = clampf(deg, -LEAN_MAX, LEAN_MAX)

	func advance_visual(delta: float, speed: float) -> void:
		if not built:
			return
		var d: float = delta * speed
		anim_time += d
		smooth_residual = lerpf(smooth_residual, target_lean_deg, clampf(delta * 12.0, 0.0, 1.0))
		rotation_degrees = smooth_residual * LEAN_VISUAL_FACTOR
		var pulse: float = 1.0 + 0.12 * sin(anim_time * 3.2)
		var gs: float = base_orb_scale * pulse * (1.0 + orb_boost * 1.15)
		orb_glow.scale = Vector2(gs, gs)
		orb_glow.modulate = Color(1.0, 0.56, 0.95, clampf(0.48 + 0.14 * sin(anim_time * 3.2) + orb_boost * 0.5, 0.0, 1.0))
		if flash > 0.0:
			rig.set("modulate", Color(1.0, 1.0 - 0.32 * flash, 1.0 - 0.22 * flash))
		elif flash <= 0.0 and rig.modulate != Color(1, 1, 1, 1):
			rig.set("modulate", Color(1, 1, 1, 1))


func _ready() -> void:
	_build()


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


func _build() -> void:
	if rig_ready:
		return
	if not ClassDB.class_exists("RigbySkeleton2D"):
		push_error("VesperRigby25D: RigbySkeleton2D not registered (install addons/rigby2d)")
		return
	if FileAccess.file_exists(MANIFEST_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
		if parsed is Dictionary:
			manifest = parsed
	if manifest.is_empty():
		push_error("VesperRigby25D: missing manifest %s" % MANIFEST_PATH)
		return
	_glow_tex = _make_glow_texture()
	var views_meta: Dictionary = manifest.get("views", {})
	for vid in VIEW_IDS:
		var meta: Dictionary = views_meta.get(vid, {})
		if meta.is_empty():
			push_error("VesperRigby25D: missing view metadata for %s" % vid)
			return
		var v = ViewRigby.new()
		v.name = "View_%s" % vid
		v.position = Vector2(TARGET_CENTER_X, TARGET_FEET_Y)
		add_child(v)
		v.setup(meta, _glow_tex)
		if not v.built:
			return
		v.visible = false
		v.modulate = Color(1, 1, 1, 0)
		views.append(v)
	rig_ready = views.size() == VIEW_IDS.size()
	if not rig_ready:
		return
	active_index = 2
	aim_deg = 0.0
	_apply_active_view()
	_play_all("idle", true, 0.0)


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


func _play_all(anim_name: String, loop: bool, mix: float) -> void:
	for v in views:
		if v.built:
			v.play_anim(anim_name, loop, mix)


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
	if override_anim != "":
		override_remaining = maxf(0.0, override_remaining - delta)
		if override_anim == "cast":
			views[active_index].orb_boost = sin(clampf(1.0 - override_remaining / CAST_LENGTH, 0.0, 1.0) * PI)
		if override_anim == "hit":
			views[active_index].flash = clampf(override_remaining / HIT_LENGTH, 0.0, 1.0) * 0.82
		if override_remaining <= 0.0:
			override_anim = ""
			views[active_index].orb_boost = 0.0
			views[active_index].flash = 0.0
			_play_all(base_anim, true, 0.15)
	var speed: float = 1.0 + 0.35 * clampf(run_ratio, 0.0, 1.5)
	for i in views.size():
		views[i].advance_visual(delta, speed)
		if i != active_index:
			views[i].orb_boost = 0.0
			views[i].flash = 0.0
	for v in views:
		v.set_speed(speed)


## Called every frame by Player: switches between idle and run unless cast/hit override is active.
func set_motion(moving: bool, auto_run_ratio: float = 0.0) -> void:
	run_ratio = auto_run_ratio
	var want: String = "run" if moving else "idle"
	if want != base_anim:
		base_anim = want
		if override_anim == "":
			_play_all(base_anim, true, 0.15)


func play_cast() -> void:
	_trigger_override("cast")


func play_hit() -> void:
	_trigger_override("hit")


func _trigger_override(anim_name: String) -> void:
	override_anim = anim_name
	override_remaining = CAST_LENGTH if anim_name == "cast" else HIT_LENGTH
	if anim_name == "hit":
		views[active_index].flash = 0.82
	_play_all(anim_name, false, 0.06)


## Manual trigger used by QA/tests to hold a specific animation state for a screenshot.
func force_animation(anim_name: String, restart: bool = true) -> void:
	if not rig_ready:
		return
	if anim_name == "idle" or anim_name == "run":
		override_anim = ""
		override_remaining = 0.0
		base_anim = anim_name
		views[active_index].orb_boost = 0.0
		views[active_index].flash = 0.0
		_play_all(anim_name, true, 0.05)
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
	for v in views:
		v.orb_boost = 0.0
		v.flash = 0.0
		v.set_aim_residual(0.0)
	_apply_active_view()
	_play_all("idle", true, 0.05)


func get_aim_deg() -> float:
	return aim_deg


func get_active_index() -> int:
	return active_index


func get_active_view_id() -> String:
	return VIEW_IDS[active_index]


func get_active_view_node():
	return views[active_index] if active_index >= 0 and active_index < views.size() else null


func get_active_rig():
	var v = get_active_view_node()
	return v.rig if v != null else null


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
	return v.orb_local
