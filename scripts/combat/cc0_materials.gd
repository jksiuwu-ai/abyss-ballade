class_name CC0Materials
extends RefCounted
## CC0-first asset helper (see docs/reference/art_asset_policy.md + AGENTS.md).
## Loads the ambientCG PBR texture sets in res://assets/cc0/textures/<set>/
## (albedo / normal / roughness / ao / metalness) and the Kenney particle sprites in
## res://assets/cc0/vfx/kenney/, and builds cached realistic materials for the arena.
## All external files are tracked by tools/cc0/manifest.json + assets/cc0/credits.json.

const TEX_ROOT := "res://assets/cc0/textures/"
const VFX_ROOT := "res://assets/cc0/vfx/kenney/"
const FloorShader := preload("res://shaders/pbr_floor.gdshader")
const InlayShader := preload("res://shaders/pbr_inlay.gdshader")
const BannerShader := preload("res://shaders/pbr_banner.gdshader")

## Per-theme paving texture sets, same order as ArenaKit.FLOOR_THEMES (7 themes).
const FLOOR_SETS: Array[String] = [
	"paving_138", "bricks_112a", "tiles_141", "paving_146", "paving_070", "paving_150", "paving_153",
]
const RUNNER_SET := "tiles_140"
const APRON_SET := "paving_070"
const TERRACE_SET := "paving_138"

## CC0 Kenney particle sprites mapped onto the legacy PixelArt texture ids used by VFX.
## (Telegraph rings / soft shadows / orb sprites stay procedural for crisp gameplay readability.)
const VFX_ALIASES := {
	"glow_soft": "circle_05.png",
	"spark": "star_05.png",
	"flame": "flame_06.png",
	"crack": "scorch_02.png",
	"smoke": "smoke_04.png",
	"flare": "flare_01.png",
	"star": "star_06.png",
	"magic": "magic_05.png",
}

static var _tex_cache: Dictionary = {}
static var _vfx_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _white_tex: ImageTexture = null


static func has_cc0_textures() -> bool:
	return ResourceLoader.exists(TEX_ROOT + FLOOR_SETS[0] + "/albedo.jpg")


static func tex(set_id: String, map: String) -> Texture2D:
	var key := set_id + "/" + map
	if _tex_cache.has(key):
		return _tex_cache[key]
	var path := TEX_ROOT + key + ".jpg"
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[key] = t
	return t


static func vfx(file_name: String) -> Texture2D:
	if _vfx_cache.has(file_name):
		return _vfx_cache[file_name]
	var path := VFX_ROOT + file_name
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_vfx_cache[file_name] = t
	return t


static func vfx_for_alias(alias: String) -> Texture2D:
	if VFX_ALIASES.has(alias):
		return vfx(str(VFX_ALIASES[alias]))
	return null


static func white_tex() -> ImageTexture:
	if _white_tex == null:
		var img := Image.create(2, 2, false, Image.FORMAT_RGB8)
		img.fill(Color(1, 1, 1))
		_white_tex = ImageTexture.create_from_image(img)
	return _white_tex


## Luminance-normalised hue multiplier so theme tints shift hue without crushing texture value.
static func hue_tint(c: Color) -> Color:
	var lum: float = c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	lum = maxf(lum, 0.06)
	return Color(clampf(c.r, 0.0, 1.0) / lum, clampf(c.g, 0.0, 1.0) / lum, clampf(c.b, 0.0, 1.0) / lum, 1.0)


## Realistic CC0 PBR StandardMaterial3D.
## opts: roughness (multiplier, default 1.0), normal_scale, metallic, use_metal_tex,
##       vertex_color, triplanar, uv_scale (float for triplanar or Vector3), uv_offset,
##       double_sided, emission, energy, ao_light_affect, texture_filter.
static func pbr(set_id: String, tint: Color, opts: Dictionary = {}) -> StandardMaterial3D:
	var key := "pbr|" + set_id + "|" + tint.to_html(false) + "|" + var_to_str(opts)
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = tex(set_id, "albedo")
	var nrm: Texture2D = tex(set_id, "normal")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = float(opts.get("normal_scale", 1.0))
	var rgh: Texture2D = tex(set_id, "roughness")
	if rgh != null:
		m.roughness_texture = rgh
		m.roughness = float(opts.get("roughness", 1.0))
	else:
		m.roughness = float(opts.get("roughness", 0.85))
	var ao: Texture2D = tex(set_id, "ao")
	if ao != null and bool(opts.get("ao", true)):
		m.ao_enabled = true
		m.ao_texture = ao
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.ao_light_affect = float(opts.get("ao_light_affect", 0.4))
	m.metallic = float(opts.get("metallic", 0.0))
	if bool(opts.get("use_metal_tex", false)):
		var met: Texture2D = tex(set_id, "metalness")
		if met != null:
			m.metallic_texture = met
			m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			m.metallic = maxf(m.metallic, 0.01)
	m.metallic_specular = float(opts.get("specular", 0.5))
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.vertex_color_use_as_albedo = bool(opts.get("vertex_color", false))
	if bool(opts.get("triplanar", false)):
		m.uv1_triplanar = true
		m.uv1_world_triplanar = bool(opts.get("world_triplanar", false))
		m.uv1_triplanar_sharpness = float(opts.get("triplanar_sharpness", 2.5))
		var s: float = float(opts.get("uv_scale", 0.3)) if not (opts.get("uv_scale", 0.3) is Vector3) else 0.3
		var sc: Vector3 = Vector3(s, s, s) if not (opts.get("uv_scale", 0.3) is Vector3) else (opts.get("uv_scale") as Vector3)
		m.uv1_scale = sc
	else:
		if opts.has("uv_scale"):
			var uvs = opts["uv_scale"]
			if uvs is Vector3:
				m.uv1_scale = uvs
			else:
				var f: float = float(uvs)
				m.uv1_scale = Vector3(f, f, f)
		elif opts.has("uv"):
			m.uv1_scale = opts["uv"]
	if opts.has("uv_offset"):
		m.uv1_offset = opts["uv_offset"]
	if bool(opts.get("double_sided", false)):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if bool(opts.get("alpha", false)):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if opts.has("emission"):
		m.emission_enabled = true
		m.emission = opts["emission"]
		m.emission_energy_multiplier = float(opts.get("energy", 1.0))
	if bool(opts.get("unshaded", false)):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_cache[key] = m
	return m


## Realistic PBR floor material (see shaders/pbr_floor.gdshader). pal = ArenaKit.floor_theme_for(i).
static func floor_material(theme_index: int, mode: int, pal: Dictionary, night: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FloorShader
	var set_id: String = FLOOR_SETS[posmod(theme_index, FLOOR_SETS.size())]
	var tint_col := Color(1, 1, 1)
	var p := {
		"uv_freq": 2.0 / 9.2, "tint_strength": 0.42, "brightness": 0.62, "saturation": 0.80,
		"contrast": 1.03, "rough_mul": 0.95, "rough_add": 0.0, "rough_min": 0.12, "normal_strength": 1.1,
		"specular_amount": 0.45, "metallic_amount": 0.0, "ao_strength": 0.85, "night_gloss_add": 0.04,
	}
	match mode:
		1:
			# Polished dark stone centre runner, theme hue.
			set_id = RUNNER_SET
			tint_col = hue_tint(pal.get("runner_base", Color(0.4, 0.3, 0.5)))
			p["uv_freq"] = 2.0 / 9.2
			p["tint_strength"] = 0.55
			p["brightness"] = 0.54
			p["saturation"] = 0.90
			p["contrast"] = 1.06
			p["rough_mul"] = 0.40
			p["rough_add"] = 0.02
			p["rough_min"] = 0.07
			p["normal_strength"] = 0.8
			p["specular_amount"] = 0.62
			p["metallic_amount"] = 0.10
			p["night_gloss_add"] = 0.05
		2:
			# Apron: cool small cobbles, theme shadow hue.
			set_id = APRON_SET
			tint_col = hue_tint(pal.get("shadow", Color(0.5, 0.5, 0.6)))
			p["uv_freq"] = 4.0 / 9.2
			p["tint_strength"] = 0.36
			p["brightness"] = 0.50
			p["saturation"] = 0.72
			p["rough_mul"] = 1.02
			p["normal_strength"] = 1.2
		4:
			# Terrace tops: mossy slabs, theme moss hue.
			set_id = TERRACE_SET
			tint_col = hue_tint(pal.get("moss", Color(0.4, 0.7, 0.4)))
			p["uv_freq"] = 2.0 / 9.2
			p["tint_strength"] = 0.40
			p["brightness"] = 0.56
			p["saturation"] = 0.80
			p["rough_mul"] = 1.0
			p["normal_strength"] = 1.15
		5:
			set_id = APRON_SET
		_:
			# Lane: themed paving set, theme base hue.
			tint_col = hue_tint(pal.get("base", Color(0.7, 0.7, 0.7)))
			p["tint_strength"] = 0.42
			p["brightness"] = 0.62
			p["saturation"] = 0.78
	m.set_shader_parameter("floor_mode", float(mode))
	m.set_shader_parameter("night_mix", clampf(night, 0.0, 1.0))
	m.set_shader_parameter("uv_freq", float(p["uv_freq"]))
	m.set_shader_parameter("uv_offset", Vector2.ZERO)
	m.set_shader_parameter("tint", Vector3(tint_col.r, tint_col.g, tint_col.b))
	m.set_shader_parameter("tint_strength", float(p["tint_strength"]))
	m.set_shader_parameter("brightness", float(p["brightness"]))
	m.set_shader_parameter("saturation", float(p["saturation"]))
	m.set_shader_parameter("contrast", float(p["contrast"]))
	m.set_shader_parameter("rough_mul", float(p["rough_mul"]))
	m.set_shader_parameter("rough_add", float(p["rough_add"]))
	m.set_shader_parameter("rough_min", float(p["rough_min"]))
	m.set_shader_parameter("normal_strength", float(p["normal_strength"]))
	m.set_shader_parameter("specular_amount", float(p["specular_amount"]))
	m.set_shader_parameter("metallic_amount", float(p["metallic_amount"]))
	m.set_shader_parameter("ao_strength", float(p["ao_strength"]))
	m.set_shader_parameter("night_gloss_add", float(p["night_gloss_add"]))
	var alb: Texture2D = tex(set_id, "albedo")
	var nrm: Texture2D = tex(set_id, "normal")
	var rgh: Texture2D = tex(set_id, "roughness")
	var ao: Texture2D = tex(set_id, "ao")
	m.set_shader_parameter("albedo_tex", alb if alb != null else white_tex())
	m.set_shader_parameter("normal_tex", nrm if nrm != null else white_tex())
	m.set_shader_parameter("rough_tex", rgh if rgh != null else white_tex())
	m.set_shader_parameter("ao_tex", ao if ao != null else white_tex())
	m.set_meta("cc0_set", set_id)
	return m


## Realistic PBR inlay material for FloorInlays / FixedFloorInlays (vertex-coloured brass/enamel).
static func inlay_material(night: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = InlayShader
	m.set_shader_parameter("night_mix", clampf(night, 0.0, 1.0))
	m.set_shader_parameter("metallic_amount", 0.82)
	m.set_shader_parameter("rough_min", 0.14)
	m.set_shader_parameter("uv_scale", 1.6)
	m.set_shader_parameter("emission_strength", 0.035)
	var alb: Texture2D = tex("metal_048a", "albedo")
	var rgh: Texture2D = tex("metal_048a", "roughness")
	m.set_shader_parameter("albedo_tex", alb if alb != null else white_tex())
	m.set_shader_parameter("rough_tex", rgh if rgh != null else white_tex())
	return m


## Realistic cloth banner material (CC0 fabric + swallow-tail cutout + gold trim + diamond sigil).
static func banner_material(cloth: Color, trim: Color, emission: float = 0.2, night: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = BannerShader
	m.set_shader_parameter("cloth_color", cloth)
	m.set_shader_parameter("trim_color", trim)
	m.set_shader_parameter("dark_color", cloth.darkened(0.72))
	m.set_shader_parameter("emission_strength", emission)
	m.set_shader_parameter("night_mix", clampf(night, 0.0, 1.0))
	var alb: Texture2D = tex("fabric_061", "albedo")
	var nrm: Texture2D = tex("fabric_061", "normal")
	m.set_shader_parameter("albedo_tex", alb if alb != null else white_tex())
	m.set_shader_parameter("normal_tex", nrm if nrm != null else white_tex())
	return m
