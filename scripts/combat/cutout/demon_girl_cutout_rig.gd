class_name DemonGirlCutoutRig
extends Node2D
## v2 2D cutout rig controller rendered inside a 512x512 transparent SubViewport.
## Five direction views keyed at -72, -40, 0, +40, +72 degrees. Only ONE view is visible
## at any time (no transparent double-view crossfade / ghosting). Direction changes use
## midpoint thresholds with hysteresis. Continuous aim residual only applies a subtle
## upper-body lean inside the active bin.

const ViewRig = preload("res://scripts/combat/cutout/demon_girl_view_rig.gd")

const VIEW_IDS := ["aim_-72", "aim_-40", "aim_0", "aim_+40", "aim_+72"]
const KEY_ANGLES := [-72.0, -40.0, 0.0, 40.0, 72.0]
const BIN_BOUNDARIES := [-56.0, -20.0, 20.0, 56.0]
const HYSTERESIS_DEG := 3.0
const MANIFEST_PATH := "res://assets/characters/demon_girl/parts/views/manifest.json"
const OVERRIDE_ANIMS := ["cast", "hit"]

var views: Array = []
var aim_deg: float = 0.0
var active_index: int = 2
var base_anim: String = "idle"
var override_anim: String = ""
var override_remaining: float = 0.0
var rig_ready: bool = false


func _ready() -> void:
	_build()


func _build() -> void:
	if rig_ready:
		return
	var manifest: Dictionary = {}
	if FileAccess.file_exists(MANIFEST_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
		if parsed is Dictionary:
			manifest = parsed
	var views_meta: Dictionary = manifest.get("views", {})
	for vid in VIEW_IDS:
		var meta: Dictionary = views_meta.get(vid, {})
		if meta.is_empty():
			push_error("DemonGirlCutoutRig: missing view metadata for %s" % vid)
			return
		var v = ViewRig.new()
		v.name = "View_%s" % vid
		add_child(v)
		v.setup(meta)
		v.visible = false
		v.modulate = Color(1, 1, 1, 0)
		views.append(v)
	rig_ready = views.size() == VIEW_IDS.size() and views[0].built
	if not rig_ready:
		return
	active_index = 2
	aim_deg = 0.0
	_apply_active_view()
	_play_all(base_anim, true)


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


## Aim angle in degrees (0 = forward, negative = screen-left, positive = screen-right).
func set_aim_deg(deg: float) -> void:
	aim_deg = deg
	if not rig_ready:
		return
	var prev: int = active_index
	var target: int = _nearest_bin(deg)
	# Hysteresis: crossing into a neighbouring bin needs boundary + HYSTERESIS_DEG;
	# stepping back needs boundary - HYSTERESIS_DEG. Larger jumps step bin by bin.
	while target > active_index:
		var b: float = BIN_BOUNDARIES[active_index]
		if deg >= b + HYSTERESIS_DEG:
			active_index += 1
		else:
			break
	while target < active_index:
		var b: float = BIN_BOUNDARIES[active_index - 1]
		if deg <= b - HYSTERESIS_DEG:
			active_index -= 1
		else:
			break
	if active_index != prev:
		_apply_active_view()
	# Subtle continuous upper-body lean inside the active bin (no whole-rig rotation).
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


func _play_all(anim_name: String, restart: bool) -> void:
	for v in views:
		v.play_anim(anim_name, restart)


## Called every frame by Player: switches between idle and run loop unless cast/hit override is active.
func set_motion(moving: bool, auto_run_ratio: float = 0.0) -> void:
	var want: String = "run" if moving else "idle"
	if want != base_anim:
		base_anim = want
		if override_anim == "":
			_play_all(base_anim, true)
	var speed: float = 1.0 + 0.35 * clampf(auto_run_ratio, 0.0, 1.5)
	for v in views:
		v.set_anim_speed(speed)


func play_cast() -> void:
	_trigger_override("cast")


func play_hit() -> void:
	_trigger_override("hit")


func _trigger_override(anim_name: String) -> void:
	override_anim = anim_name
	var length: float = 0.5
	if views.size() > 0:
		length = views[0].get_anim_length(anim_name)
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
	_apply_active_view()
	_play_all("idle", true)


func get_aim_deg() -> float:
	return aim_deg


func get_active_index() -> int:
	return active_index


func get_active_view_id() -> String:
	return VIEW_IDS[active_index]


func get_visible_view_ids() -> Array[String]:
	var out: Array[String] = []
	for i in views.size():
		if views[i].visible and views[i].modulate.a > 0.99:
			out.append(VIEW_IDS[i])
	return out


func get_current_weights() -> PackedFloat32Array:
	# One-hot active view (kept for diagnostics; there is no blended multi-view weight anymore).
	var w := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	if active_index >= 0 and active_index < 5:
		w[active_index] = 1.0
	return w


func get_bone_names() -> Array[String]:
	var out: Array[String] = []
	if views.size() > 0:
		for k in views[0].bones.keys():
			out.append(str(k))
	return out


func get_animation_names() -> Array[String]:
	var out: Array[String] = []
	if views.size() > 0 and views[0].anim_player != null:
		for nm in views[0].anim_player.get_animation_list():
			out.append(str(nm))
	return out


func get_view_count() -> int:
	return views.size()


func get_active_anim() -> String:
	return override_anim if override_anim != "" else base_anim
