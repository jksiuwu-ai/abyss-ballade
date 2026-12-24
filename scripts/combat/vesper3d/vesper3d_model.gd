extends Node3D
## VESPER 3D (true skinned 3D demon girl) runtime driver.
##
## Loads the original Blender-built GLB (HD for desktop / Web LOD for web),
## swaps the imported materials for the project's cel + outline shaders, and drives the
## idle / run / cast / hit clips with the combat state supplied by Player.
## The model is entirely original procedural work (tools/blender/vesper3d/*).

const HD_PATH := "res://assets/characters/demon_girl/vesper3d/vesper3d_hd.glb"
const WEB_PATH := "res://assets/characters/demon_girl/vesper3d/vesper3d_web.glb"
const CEL_SHADER := preload("res://shaders/vesper3d_cel.gdshader")
const OUTLINE_SHADER := preload("res://shaders/vesper3d_outline.gdshader")

const CLIP_NAMES: Array[String] = ["idle", "run", "cast", "hit"]
const CAST_TIME := 0.86
const HIT_TIME := 0.46
const BASE_BLEND := 0.14
const WEB_TRI_TARGET_HINT := 26000

# Per-material cel parameters. Colours here are linear-ish multipliers / additive tints.
const MAT_PARAMS := {
	"M_Skin": {"shadow": Color(0.84, 0.73, 0.79), "rim": Color(0.60, 0.45, 0.85), "rim_s": 0.06, "spec": 0.0, "shin": 18.0, "emis": 0.0, "bias": 0.0, "pulse": 0.0, "bright": 0.80, "outline": true},
	"M_Hair": {"shadow": Color(0.68, 0.64, 0.92), "rim": Color(0.50, 0.38, 1.0), "rim_s": 0.38, "spec": 0.16, "shin": 58.0, "emis": 0.0, "bias": 0.05, "pulse": 0.0, "bright": 1.06, "hair": 0.30, "outline": true},
	"M_Horn": {"shadow": Color(0.62, 0.55, 0.92), "rim": Color(0.66, 0.46, 1.0), "rim_s": 0.55, "spec": 0.40, "shin": 30.0, "emis": 0.08, "bias": 0.06, "pulse": 0.0, "bright": 1.08, "outline": true},
	"M_Dress": {"shadow": Color(0.68, 0.64, 0.92), "rim": Color(0.54, 0.42, 0.96), "rim_s": 0.30, "spec": 0.06, "shin": 14.0, "emis": 0.0, "bias": 0.05, "pulse": 0.0, "bright": 1.10, "outline": true},
	"M_Ribbon": {"shadow": Color(0.66, 0.62, 0.88), "rim": Color(0.56, 0.44, 0.94), "rim_s": 0.36, "spec": 0.36, "shin": 28.0, "emis": 0.0, "bias": 0.05, "pulse": 0.0, "bright": 1.10, "outline": true},
	"M_Leather": {"shadow": Color(0.60, 0.58, 0.84), "rim": Color(0.56, 0.44, 0.90), "rim_s": 0.32, "spec": 0.46, "shin": 32.0, "emis": 0.0, "bias": 0.05, "pulse": 0.0, "bright": 1.08, "outline": true},
	"M_Metal": {"shadow": Color(0.58, 0.55, 0.82), "rim": Color(0.72, 0.60, 1.0), "rim_s": 0.45, "spec": 0.75, "shin": 46.0, "emis": 0.10, "bias": 0.05, "pulse": 0.0, "bright": 1.10, "outline": true},
	"M_Wing": {"shadow": Color(0.62, 0.55, 0.86), "rim": Color(1.0, 0.36, 0.55), "rim_s": 0.40, "spec": 0.05, "shin": 16.0, "emis": 0.0, "bias": 0.05, "pulse": 0.0, "bright": 1.04, "outline": true},
	"M_Eye": {"shadow": Color(0.94, 0.92, 1.0), "rim": Color(0.0, 0.0, 0.0), "rim_s": 0.0, "spec": 0.0, "shin": 16.0, "emis": 0.05, "bias": 0.22, "pulse": 0.0, "bright": 0.92, "outline": false},
	"M_Orb": {"shadow": Color(1.0, 1.0, 1.0), "rim": Color(1.0, 0.40, 1.0), "rim_s": 0.0, "spec": 0.0, "shin": 16.0, "emis": 1.05, "bias": 0.5, "pulse": 0.16, "bright": 1.0, "outline": false},
	"M_Gem": {"shadow": Color(0.96, 0.82, 0.96), "rim": Color(1.0, 0.50, 0.9), "rim_s": 0.0, "spec": 0.25, "shin": 30.0, "emis": 0.86, "bias": 0.3, "pulse": 0.08, "bright": 1.0, "outline": false},
}

var model_ready: bool = false
var use_web_lod: bool = false
var force_lod: String = ""   # "web" / "hd" override for tests & perf comparisons
var model_path: String = ""
var load_error: String = ""
var tri_count: int = 0
var vertex_count: int = 0
var surface_count: int = 0
var material_names: Array[String] = []

var _model_root: Node3D
var _skeleton: Skeleton3D
var _anim: AnimationPlayer
var _mats: Dictionary = {}
var _outline_mat: ShaderMaterial
var _orb_light: OmniLight3D
var _orb_glow: MeshInstance3D
var _orb_bone_idx: int = -1

var _base_anim: String = "idle"
var _override_anim: String = ""
var _override_left: float = 0.0
var _moving: bool = false
var _speed_ratio: float = 0.0
var _active: bool = true
var _time: float = 0.0


func _ready() -> void:
	use_web_lod = OS.has_feature("web") or force_lod == "web"
	if force_lod == "hd":
		use_web_lod = false
	_load_model()


func _load_model() -> void:
	model_path = WEB_PATH if use_web_lod else HD_PATH
	var packed: PackedScene = null
	if ResourceLoader.exists(model_path):
		packed = load(model_path) as PackedScene
	if packed == null:
		load_error = "missing_glb:" + model_path
		push_warning("Vesper3DModel: GLB not available -> " + model_path)
		return
	_model_root = packed.instantiate() as Node3D
	if _model_root == null:
		load_error = "instantiate_failed"
		return
	_model_root.name = "VesperGLB"
	add_child(_model_root)

	_outline_mat = ShaderMaterial.new()
	_outline_mat.shader = OUTLINE_SHADER
	_outline_mat.set_shader_parameter("outline_color", Color(0.085, 0.052, 0.135, 1.0))
	_outline_mat.set_shader_parameter("outline_width", 0.0065)

	var skel_nodes := _model_root.find_children("*", "Skeleton3D", true, false)
	if skel_nodes.size() > 0:
		_skeleton = skel_nodes[0] as Skeleton3D
		_orb_bone_idx = _skeleton.find_bone("orb")
	var anim_nodes := _model_root.find_children("*", "AnimationPlayer", true, false)
	if anim_nodes.size() > 0:
		_anim = anim_nodes[0] as AnimationPlayer

	for n in _model_root.find_children("*", "MeshInstance3D", true, false):
		_apply_cel(n as MeshInstance3D)

	_setup_animations()
	_build_orb_fx()
	model_ready = _skeleton != null and _anim != null
	if not model_ready:
		load_error = "missing_skeleton_or_anim"
		return
	_anim.play("idle")
	_update_orb(0.0)


func _get_material(key: String) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key]
	var p: Dictionary = MAT_PARAMS.get(key, MAT_PARAMS["M_Dress"])
	var m := ShaderMaterial.new()
	m.shader = CEL_SHADER
	m.set_shader_parameter("shadow_tint", p["shadow"])
	m.set_shader_parameter("rim_tint", p["rim"])
	m.set_shader_parameter("rim_strength", float(p["rim_s"]))
	m.set_shader_parameter("spec_strength", float(p["spec"]))
	m.set_shader_parameter("spec_shininess", float(p["shin"]))
	m.set_shader_parameter("emission_strength", float(p["emis"]))
	m.set_shader_parameter("emissive_pulse", float(p["pulse"]))
	m.set_shader_parameter("shade_bias", float(p["bias"]))
	m.set_shader_parameter("brightness", float(p.get("bright", 1.0)))
	m.set_shader_parameter("hair_sheen", float(p.get("hair", 0.0)))
	if bool(p.get("outline", false)) and _outline_mat != null:
		m.next_pass = _outline_mat
	_mats[key] = m
	material_names.append(key)
	return m


func _apply_cel(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null:
		return
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.extra_cull_margin = 1.5
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var faces := mi.mesh.get_faces()
	tri_count += faces.size() / 3
	for i in mi.mesh.get_surface_count():
		var orig: Material = mi.mesh.surface_get_material(i)
		var key: String = "M_Dress"
		if orig != null and orig.resource_name != "":
			var rn := String(orig.resource_name)
			if MAT_PARAMS.has(rn):
				key = rn
		var arr := mi.mesh.surface_get_arrays(i)
		if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null:
			vertex_count += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		mi.set_surface_override_material(i, _get_material(key))
		surface_count += 1
	mi.visible = true


func _setup_animations() -> void:
	if _anim == null:
		return
	for nm in CLIP_NAMES:
		if _anim.has_animation(nm):
			var a: Animation = _anim.get_animation(nm)
			if nm == "idle" or nm == "run":
				a.loop_mode = Animation.LOOP_LINEAR
			else:
				a.loop_mode = Animation.LOOP_NONE
	for nm in _anim.get_animation_list():
		if not (String(nm) in CLIP_NAMES):
			var a2: Animation = _anim.get_animation(nm)
			if a2 != null:
				a2.loop_mode = Animation.LOOP_NONE
	_anim.playback_default_blend_time = BASE_BLEND
	_anim.speed_scale = 1.0


func _build_orb_fx() -> void:
	_orb_light = OmniLight3D.new()
	_orb_light.name = "Vesper3DOrbLight"
	_orb_light.light_color = Color(1.0, 0.48, 1.0)
	_orb_light.light_energy = 0.92
	_orb_light.omni_range = 3.2
	_orb_light.omni_attenuation = 1.3
	_orb_light.shadow_enabled = false
	_orb_light.light_specular = 0.0
	add_child(_orb_light)

	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.86, 1.0, 1.0))
	grad.set_color(1, Color(1.0, 0.30, 0.95, 0.0))
	grad.add_point(0.32, Color(1.0, 0.55, 1.0, 0.62))
	grad.add_point(0.62, Color(0.95, 0.36, 1.0, 0.20))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	gm.billboard_keep_scale = true
	gm.albedo_texture = tex
	gm.albedo_color = Color(1.0, 0.45, 1.0, 0.50)
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.disable_receive_shadows = true
	gm.no_depth_test = false
	var quad := QuadMesh.new()
	quad.size = Vector2(0.96, 0.96)
	_orb_glow = MeshInstance3D.new()
	_orb_glow.name = "Vesper3DOrbGlow"
	_orb_glow.mesh = quad
	_orb_glow.material_override = gm
	_orb_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb_glow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_orb_glow)


func _orb_world_pos() -> Vector3:
	if _skeleton != null and _orb_bone_idx >= 0:
		var pose: Transform3D = _skeleton.get_bone_global_pose(_orb_bone_idx)
		return _skeleton.global_transform * pose.origin
	return global_position + Vector3(0.0, 2.75, 0.0)


func _update_orb(_delta: float) -> void:
	if _orb_light == null:
		return
	var p := _orb_world_pos()
	_orb_light.global_position = p
	_orb_glow.global_position = p
	var boost := 1.0
	if _override_anim == "cast":
		var k: float = clampf(1.0 - _override_left / CAST_TIME, 0.0, 1.0)
		boost = 1.0 + 0.85 * sin(k * PI)
	elif _override_anim == "hit":
		boost = 0.62
	var pulse: float = 1.0 + 0.10 * sin(_time * 3.8)
	_orb_light.light_energy = 0.90 * boost * pulse
	_orb_glow.scale = Vector3.ONE * (boost * pulse)


func _play_anim(nm: String, blend: float = BASE_BLEND) -> void:
	if _anim == null or not _anim.has_animation(nm):
		return
	if _anim.current_animation == nm and _anim.is_playing():
		return
	_anim.play(nm, blend)


func _process(delta: float) -> void:
	if not model_ready:
		return
	_time += delta
	if _override_anim != "":
		_override_left -= delta
		if _override_left <= 0.0:
			_override_anim = ""
			_override_left = 0.0
			_anim.speed_scale = 1.0
			_play_anim(_base_anim, 0.18)
	_update_orb(delta)


func set_active(on: bool) -> void:
	_active = on
	visible = on
	set_process(on)
	if on and model_ready:
		if _anim != null and not _anim.is_playing():
			_play_anim("idle", 0.0)
		if _orb_glow != null:
			_orb_glow.visible = true
		if _orb_light != null:
			_orb_light.visible = true
	else:
		if _orb_glow != null:
			_orb_glow.visible = false
		if _orb_light != null:
			_orb_light.visible = false


func is_active() -> bool:
	return _active


func set_motion(moving: bool, speed_ratio: float = 0.0) -> void:
	_moving = moving
	_speed_ratio = speed_ratio
	if not model_ready:
		return
	var want: String = "run" if moving else "idle"
	if want != _base_anim:
		_base_anim = want
		if _override_anim == "":
			_play_anim(_base_anim, BASE_BLEND)
	if _override_anim == "":
		if _base_anim == "run":
			_anim.speed_scale = clampf(0.86 + 0.34 * speed_ratio, 0.86, 1.34)
		else:
			_anim.speed_scale = 1.0


func play_cast() -> void:
	if not model_ready:
		return
	_override_anim = "cast"
	_override_left = CAST_TIME
	_anim.speed_scale = 1.0
	_play_anim("cast", 0.07)


func play_hit() -> void:
	if not model_ready:
		return
	_override_anim = "hit"
	_override_left = HIT_TIME
	_anim.speed_scale = 1.0
	_play_anim("hit", 0.045)


func reset_state() -> void:
	_override_anim = ""
	_override_left = 0.0
	_base_anim = "idle"
	_moving = false
	_speed_ratio = 0.0
	if _anim != null and model_ready:
		_anim.speed_scale = 1.0
		_anim.play("idle", 0.0)
		_anim.seek(0.0, true)


# ---- diagnostics used by tests / QA ----
func get_clip_names() -> Array:
	return _anim.get_animation_list() if _anim != null else []


func get_active_anim() -> String:
	return _anim.current_animation if _anim != null else ""


func get_base_anim() -> String:
	return _base_anim


func get_override_anim() -> String:
	return _override_anim


func get_skeleton() -> Skeleton3D:
	return _skeleton


func get_animation_player() -> AnimationPlayer:
	return _anim


func get_bone_count() -> int:
	return _skeleton.get_bone_count() if _skeleton != null else 0


func get_bone_names() -> PackedStringArray:
	var out := PackedStringArray()
	if _skeleton != null:
		for i in _skeleton.get_bone_count():
			out.append(_skeleton.get_bone_name(i))
	return out


func get_orb_world_position() -> Vector3:
	return _orb_world_pos()


func get_orb_light() -> OmniLight3D:
	return _orb_light


func get_materials() -> Dictionary:
	return _mats


func get_mesh_instance_names() -> Array[String]:
	var out: Array[String] = []
	if _model_root != null:
		for n in _model_root.find_children("*", "MeshInstance3D", true, false):
			out.append(String(n.name))
	return out


func get_animation_length(nm: String) -> float:
	if _anim != null and _anim.has_animation(nm):
		return _anim.get_animation(nm).length
	return 0.0


func get_model_scale() -> Vector3:
	return _model_root.scale if _model_root != null else Vector3.ONE


func apply_model_scale(s: float) -> void:
	if _model_root != null:
		_model_root.scale = Vector3.ONE * s
