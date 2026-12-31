extends Node
## Drives the global 3D atmosphere across a run: bright multi-colour dawn -> golden light ->
## rose dusk -> blue hour -> starry abyssal night, with matching VFX (sky shader, fog, glow,
## arena lamps/emissives, fireflies/embers, HUD depth vignette). Purely presentational:
## never touches gameplay values, camera framing or HUD layout.

const SKY_SHADER = preload("res://shaders/run_sky.gdshader")
const DARKEN_DURATION := 480.0

# Keyframes over depth 0..1. Every stop lists the full palette so blending is a plain lerp.
const STOPS := [
	{
		"t": 0.0, "sun_energy": 1.42, "sun_col": Color(1.0, 0.93, 0.82), "sun_x": -52.0, "sun_y": -36.0,
		"amb_energy": 0.72, "amb_col": Color(0.72, 0.70, 0.92),
		"zenith": Color(0.25, 0.44, 0.85), "horizon": Color(1.0, 0.78, 0.55), "ground": Color(0.16, 0.14, 0.27),
		"sun_sky": Color(1.0, 0.94, 0.80), "cloud": Color(1.0, 0.91, 0.82), "cloud_amount": 0.40,
		"star": 0.0, "nebula": 0.03, "aurora": 0.0,
		"nebula_a": Color(0.52, 0.40, 0.86), "nebula_b": Color(0.34, 0.66, 0.90),
		"fog_col": Color(0.90, 0.76, 0.67), "fog_density": 0.0022,
		"glow_intensity": 0.32, "glow_strength": 0.88, "glow_bloom": 0.03, "glow_threshold": 1.18,
		"exposure": 1.0, "brightness": 1.0, "contrast": 1.08, "saturation": 1.15, "sky_brightness": 1.12,
	},
	{
		"t": 0.22, "sun_energy": 1.2, "sun_col": Color(1.0, 0.85, 0.60), "sun_x": -49.0, "sun_y": -14.0,
		"amb_energy": 0.58, "amb_col": Color(0.79, 0.68, 0.85),
		"zenith": Color(0.29, 0.47, 0.83), "horizon": Color(1.0, 0.71, 0.43), "ground": Color(0.17, 0.14, 0.27),
		"sun_sky": Color(1.0, 0.94, 0.82), "cloud": Color(1.0, 0.84, 0.73), "cloud_amount": 0.46,
		"star": 0.02, "nebula": 0.08, "aurora": 0.03,
		"nebula_a": Color(0.56, 0.36, 0.86), "nebula_b": Color(0.30, 0.68, 0.90),
		"fog_col": Color(0.84, 0.65, 0.56), "fog_density": 0.0031,
		"glow_intensity": 0.42, "glow_strength": 0.92, "glow_bloom": 0.045, "glow_threshold": 1.10,
		"exposure": 0.99, "brightness": 0.98, "contrast": 1.09, "saturation": 1.14, "sky_brightness": 1.04,
	},
	{
		"t": 0.45, "sun_energy": 0.90, "sun_col": Color(1.0, 0.58, 0.41), "sun_x": -45.0, "sun_y": 8.0,
		"amb_energy": 0.42, "amb_col": Color(0.61, 0.50, 0.75),
		"zenith": Color(0.23, 0.23, 0.53), "horizon": Color(1.0, 0.56, 0.44), "ground": Color(0.14, 0.11, 0.24),
		"sun_sky": Color(1.0, 0.82, 0.63), "cloud": Color(1.0, 0.61, 0.53), "cloud_amount": 0.42,
		"star": 0.12, "nebula": 0.25, "aurora": 0.12,
		"nebula_a": Color(0.62, 0.34, 0.86), "nebula_b": Color(0.86, 0.32, 0.62),
		"fog_col": Color(0.63, 0.43, 0.58), "fog_density": 0.0042,
		"glow_intensity": 0.55, "glow_strength": 0.98, "glow_bloom": 0.06, "glow_threshold": 1.02,
		"exposure": 0.96, "brightness": 0.95, "contrast": 1.11, "saturation": 1.10, "sky_brightness": 0.86,
	},
	{
		"t": 0.68, "sun_energy": 0.62, "sun_col": Color(0.60, 0.66, 1.0), "sun_x": -40.0, "sun_y": 22.0,
		"amb_energy": 0.30, "amb_col": Color(0.44, 0.41, 0.72),
		"zenith": Color(0.14, 0.14, 0.37), "horizon": Color(0.69, 0.42, 0.60), "ground": Color(0.10, 0.09, 0.20),
		"sun_sky": Color(0.84, 0.78, 1.0), "cloud": Color(0.60, 0.49, 0.75), "cloud_amount": 0.34,
		"star": 0.42, "nebula": 0.48, "aurora": 0.30,
		"nebula_a": Color(0.52, 0.34, 0.90), "nebula_b": Color(0.24, 0.62, 0.88),
		"fog_col": Color(0.35, 0.29, 0.53), "fog_density": 0.0058,
		"glow_intensity": 0.68, "glow_strength": 1.04, "glow_bloom": 0.075, "glow_threshold": 0.97,
		"exposure": 0.93, "brightness": 0.92, "contrast": 1.13, "saturation": 1.06, "sky_brightness": 0.66,
	},
	{
		"t": 0.86, "sun_energy": 0.45, "sun_col": Color(0.58, 0.66, 1.0), "sun_x": -36.0, "sun_y": 30.0,
		"amb_energy": 0.24, "amb_col": Color(0.29, 0.29, 0.58),
		"zenith": Color(0.07, 0.07, 0.21), "horizon": Color(0.42, 0.25, 0.53), "ground": Color(0.07, 0.06, 0.16),
		"sun_sky": Color(0.76, 0.75, 1.0), "cloud": Color(0.42, 0.35, 0.63), "cloud_amount": 0.28,
		"star": 0.72, "nebula": 0.72, "aurora": 0.55,
		"nebula_a": Color(0.42, 0.30, 0.92), "nebula_b": Color(0.18, 0.66, 0.86),
		"fog_col": Color(0.20, 0.17, 0.40), "fog_density": 0.0074,
		"glow_intensity": 0.82, "glow_strength": 1.10, "glow_bloom": 0.085, "glow_threshold": 0.92,
		"exposure": 0.91, "brightness": 0.89, "contrast": 1.15, "saturation": 1.04, "sky_brightness": 0.52,
	},
	{
		"t": 1.0, "sun_energy": 0.40, "sun_col": Color(0.56, 0.65, 1.0), "sun_x": -34.0, "sun_y": 36.0,
		"amb_energy": 0.24, "amb_col": Color(0.25, 0.25, 0.56),
		"zenith": Color(0.03, 0.04, 0.13), "horizon": Color(0.23, 0.16, 0.40), "ground": Color(0.05, 0.05, 0.13),
		"sun_sky": Color(0.82, 0.83, 1.0), "cloud": Color(0.23, 0.20, 0.43), "cloud_amount": 0.22,
		"star": 1.0, "nebula": 0.95, "aurora": 0.80,
		"nebula_a": Color(0.36, 0.28, 0.95), "nebula_b": Color(0.14, 0.72, 0.84),
		"fog_col": Color(0.11, 0.10, 0.27), "fog_density": 0.0088,
		"glow_intensity": 0.95, "glow_strength": 1.15, "glow_bloom": 0.095, "glow_threshold": 0.88,
		"exposure": 0.90, "brightness": 0.88, "contrast": 1.16, "saturation": 1.02, "sky_brightness": 0.44,
	},
]

var darkness: float = 0.0
var target_darkness: float = 0.0
var time_progress: float = 0.0
var debug_override: float = -1.0
var debug_time: float = -1.0
var _combat = null
var _arena = null
var _env: Environment = null
var _sun: DirectionalLight3D = null
var _sky_mat: ShaderMaterial = null
var _vignette_mat: ShaderMaterial = null
var _base_sun_shadow: float = 0.0
var _drift: float = 0.0
var _applied: bool = false


func setup(combat_ref, arena_ref, camera_ref = null, hud_ref = null) -> void:
	_combat = combat_ref
	_arena = arena_ref
	if _combat == null:
		return
	_env = _combat.get_node_or_null("WorldEnvironment").environment if _combat.get_node_or_null("WorldEnvironment") != null else null
	_sun = _combat.get_node_or_null("DirectionalLight3D")
	if _sun != null:
		_base_sun_shadow = float(_sun.directional_shadow_max_distance)
	if _env != null:
		_sky_mat = ShaderMaterial.new()
		_sky_mat.shader = SKY_SHADER
		var sky := Sky.new()
		sky.sky_material = _sky_mat
		sky.radiance_size = Sky.RADIANCE_SIZE_64
		_env.background_mode = Environment.BG_SKY
		_env.sky = sky
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		_env.fog_enabled = not OS.has_feature("web")
		_env.glow_enabled = not OS.has_feature("web")
	if hud_ref != null:
		var vig = hud_ref.get_node_or_null("Vignette")
		if vig == null and hud_ref.get_parent() != null:
			vig = hud_ref.get_parent().get_node_or_null("Vignette")
		if vig != null and vig.material is ShaderMaterial:
			_vignette_mat = vig.material
	apply_darkness(0.0)


func reset_run() -> void:
	debug_override = -1.0
	debug_time = -1.0
	darkness = 0.0
	target_darkness = 0.0
	time_progress = 0.0
	apply_darkness(0.0)


func set_debug_darkness(value: float) -> void:
	debug_override = clampf(value, 0.0, 1.0)
	darkness = debug_override
	target_darkness = debug_override
	apply_darkness(darkness)


func clear_debug() -> void:
	debug_override = -1.0
	debug_time = -1.0


func get_darkness() -> float:
	return darkness


func _compute_time_progress() -> float:
	var t: float = float(_combat.elapsed) if _combat != null else 0.0
	if debug_time >= 0.0:
		t = debug_time
	return clampf((t - 3.0) / DARKEN_DURATION, 0.0, 1.0)


func _compute_bonus() -> float:
	if _combat == null or _combat.stage_director == null:
		return 0.0
	var sd = _combat.stage_director
	var bonus: float = 0.035 * float(maxi(0, int(sd.segment_index)))
	if str(sd.state) == "boss_warning":
		bonus += 0.05
	if str(sd.state) == "final_boss":
		bonus += 0.05 + 0.05 * clampf(float(sd.pressure_ratio) if sd.get("pressure_ratio") != null else 0.0, 0.0, 1.0)
	return bonus


func debug_apply_time(seconds: float) -> void:
	debug_time = seconds
	debug_override = -1.0
	time_progress = _compute_time_progress()
	var eased: float = time_progress * time_progress * (3.0 - 2.0 * time_progress)
	target_darkness = clampf(eased + _compute_bonus(), 0.0, 1.0)
	darkness = target_darkness
	apply_darkness(darkness)


func update_atmosphere(delta: float) -> void:
	if _combat == null:
		return
	_drift += delta * 0.6
	var st: String = str(_combat.state) if _combat.get("state") != null else "playing"
	if debug_override >= 0.0:
		darkness = debug_override
		target_darkness = debug_override
		time_progress = debug_override
		apply_darkness(darkness)
		return
	if st == "select":
		target_darkness = 0.0
		time_progress = 0.0
	elif st == "playing":
		time_progress = _compute_time_progress()
		var eased: float = time_progress * time_progress * (3.0 - 2.0 * time_progress)
		target_darkness = clampf(eased + _compute_bonus(), 0.0, 1.0)
	# victory / game_over hold the current depth (no snap).
	var k: float = 1.0 - exp(-1.7 * maxf(0.0, delta))
	darkness = lerpf(darkness, target_darkness, k)
	if absf(darkness - target_darkness) < 0.0004:
		darkness = target_darkness
	apply_darkness(darkness)


func _sample_float(t: float, key: String) -> float:
	var n: int = STOPS.size()
	if t <= float(STOPS[0].t):
		return float(STOPS[0][key])
	for i in range(n - 1):
		var a: Dictionary = STOPS[i]
		var b: Dictionary = STOPS[i + 1]
		if t <= float(b.t):
			var u: float = clampf((t - float(a.t)) / maxf(0.0001, float(b.t) - float(a.t)), 0.0, 1.0)
			u = u * u * (3.0 - 2.0 * u)
			return lerpf(float(a[key]), float(b[key]), u)
	return float(STOPS[n - 1][key])


func _sample_color(t: float, key: String) -> Color:
	var n: int = STOPS.size()
	if t <= float(STOPS[0].t):
		return STOPS[0][key]
	for i in range(n - 1):
		var a: Dictionary = STOPS[i]
		var b: Dictionary = STOPS[i + 1]
		if t <= float(b.t):
			var u: float = clampf((t - float(a.t)) / maxf(0.0001, float(b.t) - float(a.t)), 0.0, 1.0)
			u = u * u * (3.0 - 2.0 * u)
			return (a[key] as Color).lerp(b[key] as Color, u)
	return STOPS[n - 1][key]


func apply_darkness(d: float) -> void:
	d = clampf(d, 0.0, 1.0)
	darkness = d
	_applied = true
	if _arena != null and is_instance_valid(_arena) and _arena.has_method("set_time_of_day"):
		_arena.set_time_of_day(d)
	if _env != null:
		_env.ambient_light_color = _sample_color(d, "amb_col")
		_env.ambient_light_energy = _sample_float(d, "amb_energy")
		_env.fog_light_color = _sample_color(d, "fog_col")
		_env.fog_density = _sample_float(d, "fog_density")
		_env.fog_light_energy = lerpf(1.0, 0.9, d)
		_env.fog_sky_affect = lerpf(0.05, 0.35, d)
		_env.fog_aerial_perspective = 0.0
		_env.glow_enabled = not OS.has_feature("web")
		_env.glow_intensity = _sample_float(d, "glow_intensity")
		_env.glow_strength = _sample_float(d, "glow_strength")
		_env.glow_bloom = _sample_float(d, "glow_bloom")
		_env.glow_hdr_threshold = _sample_float(d, "glow_threshold")
		_env.tonemap_exposure = _sample_float(d, "exposure")
		_env.tonemap_white = lerpf(1.12, 0.95, d)
		_env.adjustment_enabled = true
		_env.adjustment_brightness = _sample_float(d, "brightness")
		_env.adjustment_contrast = _sample_float(d, "contrast")
		_env.adjustment_saturation = _sample_float(d, "saturation")
	if _sun != null:
		_sun.light_color = _sample_color(d, "sun_col")
		_sun.light_energy = _sample_float(d, "sun_energy")
		_sun.rotation_degrees = Vector3(_sample_float(d, "sun_x"), _sample_float(d, "sun_y"), 0.0)
		_sun.shadow_enabled = not OS.has_feature("web")
		_sun.directional_shadow_max_distance = maxf(_base_sun_shadow, 130.0)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("depth", d)
		_sky_mat.set_shader_parameter("drift", _drift)
		_sky_mat.set_shader_parameter("zenith_color", _sample_color(d, "zenith"))
		_sky_mat.set_shader_parameter("horizon_color", _sample_color(d, "horizon"))
		_sky_mat.set_shader_parameter("ground_color", _sample_color(d, "ground"))
		_sky_mat.set_shader_parameter("sun_color", _sample_color(d, "sun_sky"))
		_sky_mat.set_shader_parameter("cloud_color", _sample_color(d, "cloud"))
		_sky_mat.set_shader_parameter("cloud_amount", _sample_float(d, "cloud_amount"))
		var n_a: Color = _sample_color(d, "nebula_a")
		var n_b: Color = _sample_color(d, "nebula_b")
		_sky_mat.set_shader_parameter("nebula_a", n_a)
		_sky_mat.set_shader_parameter("nebula_b", n_b)
		_sky_mat.set_shader_parameter("star_amount", _sample_float(d, "star"))
		_sky_mat.set_shader_parameter("nebula_amount", _sample_float(d, "nebula"))
		_sky_mat.set_shader_parameter("aurora_amount", _sample_float(d, "aurora"))
		_sky_mat.set_shader_parameter("sky_brightness", _sample_float(d, "sky_brightness"))
		if _sun != null:
			var sd3: Vector3 = (_sun.global_transform.basis.z).normalized()
			_sky_mat.set_shader_parameter("sun_dir", sd3)
	if _vignette_mat != null:
		_vignette_mat.set_shader_parameter("depth", d)
