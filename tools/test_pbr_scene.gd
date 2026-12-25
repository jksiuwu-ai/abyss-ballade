extends SceneTree
## Gate test for the realistic PBR environment rework (CC0-first):
## - all floor surfaces use shaders/pbr_floor.gdshader sampling CC0 ambientCG texture sets,
##   centre runner / apron / terrace tops / fixed arena covered with the right floor_mode
## - FloorInlays / FixedFloorInlays use shaders/pbr_inlay.gdshader (CC0 metal maps)
## - 7 distinct CC0 paving sets + palettes across scroll tiles; night_mix follows set_time_of_day
## - scene props (rock, stone, cliff, wood, metal, gold trim, banners, crystals, flame) use CC0 PBR
##   / CC0 VFX textures - no legacy pixel scene textures remain
## - node names / floor plane sizes / FloorInlays geometry preserved
## Usage: godot --headless --path . --script res://tools/test_pbr_scene.gd

const ArenaKit = preload("res://scripts/combat/arena_kit.gd")
const PbrFloorShader = preload("res://shaders/pbr_floor.gdshader")
const PbrInlayShader = preload("res://shaders/pbr_inlay.gdshader")
const PbrBannerShader = preload("res://shaders/pbr_banner.gdshader")

var _scene
var _combat
var _arena
var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	_run()


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("PASS ", label, ((" | " + detail) if detail != "" else ""))
	else:
		_fail += 1
		print("FAIL ", label, ((" | " + detail) if detail != "" else ""))


func _near(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) <= eps


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _mat(mi) -> Material:
	if mi == null:
		return null
	var m: Material = mi.material_override
	if m == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		m = mi.mesh.surface_get_material(0)
	return m


func _shader_path(mi) -> String:
	var m: Material = _mat(mi)
	if m is ShaderMaterial and m.shader != null:
		return str(m.shader.resource_path)
	return ("STANDARD:" + str(m)) if m != null else ""


func _tex_path(t) -> String:
	return str(t.resource_path) if t != null else ""


func _is_cc0_tex(t) -> bool:
	return t != null and str(t.resource_path).begins_with("res://assets/cc0/")


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(4)
	_combat = _scene
	_arena = _combat.arena
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.stage_director.set_director_paused(true)
	await _frames(3)

	# Shaders are real PBR: sample CC0 textures, no cel "light_mask" hack from the anime floor.
	var fc: String = str(PbrFloorShader.code)
	var ic: String = str(PbrInlayShader.code)
	var bc: String = str(PbrBannerShader.code)
	_check(fc.contains("sampler2D") and fc.contains("albedo_tex") and fc.contains("normal_tex") and fc.contains("rough_tex") and fc.contains("ao_tex"), "pbr_floor_shader_samples_albedo_normal_roughness_ao")
	_check(ic.contains("sampler2D") and bc.contains("sampler2D"), "pbr_inlay_and_banner_shaders_sample_textures")
	_check(not fc.contains("light_mask") and fc.contains("diffuse_burley"), "pbr_floor_is_lit_pbr_not_cel_procedural")

	# All scroll floor surfaces.
	var tiles: Array = _arena._scroll_tiles
	var bad: Array = []
	var floor_count: int = 0
	var inlay_count: int = 0
	var terrace_count: int = 0
	var modes_ok := true
	var cc0_ok := true
	var mode_detail := ""
	var cc0_detail := ""
	var tex_sets := {}
	for t in tiles:
		for nm in ["LaneFloor", "CenterRunner", "FloorWingL", "FloorWingR", "FloorInlays"]:
			var mi = t.get_node_or_null(nm)
			if mi == null:
				bad.append("%s/%s missing" % [str(t.name), nm])
				continue
			var sp: String = _shader_path(mi)
			if nm == "FloorInlays":
				inlay_count += 1
				if not sp.ends_with("pbr_inlay.gdshader"):
					bad.append("%s/%s=%s" % [str(t.name), nm, sp])
				else:
					var im: ShaderMaterial = _mat(mi)
					if not _is_cc0_tex(im.get_shader_parameter("albedo_tex")):
						cc0_ok = false
						cc0_detail += "%s/inlay; " % str(t.name)
				continue
			floor_count += 1
			if not sp.ends_with("pbr_floor.gdshader"):
				bad.append("%s/%s=%s" % [str(t.name), nm, sp])
				continue
			var sm: ShaderMaterial = _mat(mi)
			var want: float = 1.0 if nm == "CenterRunner" else 0.0
			var md: float = float(sm.get_shader_parameter("floor_mode"))
			if not _near(md, want, 0.01):
				modes_ok = false
				mode_detail += "%s/%s mode=%.1f; " % [str(t.name), nm, md]
			var ao_t = sm.get_shader_parameter("ao_tex")
			var ao_ok: bool = _is_cc0_tex(ao_t) or ao_t == CC0Materials.white_tex()
			if not (_is_cc0_tex(sm.get_shader_parameter("albedo_tex")) and _is_cc0_tex(sm.get_shader_parameter("normal_tex")) and _is_cc0_tex(sm.get_shader_parameter("rough_tex")) and ao_ok):
				cc0_ok = false
				cc0_detail += "%s/%s textures; " % [str(t.name), nm]
			if nm == "LaneFloor":
				tex_sets[_tex_path(sm.get_shader_parameter("albedo_tex"))] = true
		for side_nm in ["ScrollSide_L", "ScrollSide_R"]:
			var host = t.get_node_or_null(side_nm)
			var ap = host.get_node_or_null("ApronFloor") if host != null else null
			if ap == null:
				bad.append("%s/%s/ApronFloor missing" % [str(t.name), side_nm])
			else:
				floor_count += 1
				var asp: String = _shader_path(ap)
				if not asp.ends_with("pbr_floor.gdshader"):
					bad.append("%s/%s/ApronFloor=%s" % [str(t.name), side_nm, asp])
				elif not _near(float((_mat(ap) as ShaderMaterial).get_shader_parameter("floor_mode")), 2.0, 0.01):
					modes_ok = false
					mode_detail += "%s/%s/ApronFloor mode; " % [str(t.name), side_nm]
			var tt = host.get_node_or_null("TerraceTops") if host != null else null
			if tt == null or not (tt is MeshInstance3D):
				bad.append("%s/%s/TerraceTops missing" % [str(t.name), side_nm])
				continue
			terrace_count += 1
			var tsp: String = _shader_path(tt)
			if not tsp.ends_with("pbr_floor.gdshader"):
				bad.append("%s/%s/TerraceTops=%s" % [str(t.name), side_nm, tsp])
			elif not _near(float((_mat(tt) as ShaderMaterial).get_shader_parameter("floor_mode")), 4.0, 0.01):
				modes_ok = false
				mode_detail += "%s/%s/TerraceTops mode; " % [str(t.name), side_nm]
	_check(bad.is_empty(), "all_scroll_floor_surfaces_use_pbr_shaders", str(bad))
	_check(floor_count == 42 and inlay_count == 7 and terrace_count == 14, "scroll_floor_node_counts_lane_runner_wings_apron_inlays_terrace", "%d/%d/%d" % [floor_count, inlay_count, terrace_count])
	_check(modes_ok, "floor_shader_modes_lane_runner_apron_terrace_correct", mode_detail)
	_check(cc0_ok, "floor_and_inlay_materials_use_cc0_textures", cc0_detail)

	# Inlays relief geometry preserved.
	var inlay_geo_ok := true
	for t in tiles:
		var mi: MeshInstance3D = t.get_node_or_null("FloorInlays")
		if mi == null or not (mi.mesh is ArrayMesh) or mi.mesh.surface_get_array_len(0) <= 0:
			inlay_geo_ok = false
	_check(inlay_geo_ok, "floor_inlay_relief_geometry_preserved")

	# Geometry invariants.
	var lane_mesh: PlaneMesh = tiles[0].get_node("LaneFloor").mesh
	var runner_mesh: PlaneMesh = tiles[0].get_node("CenterRunner").mesh
	_check(_near(lane_mesh.size.x, 13.6, 0.001) and _near(lane_mesh.size.y, 9.2, 0.001), "scroll_lane_floor_plane_size_unchanged", str(lane_mesh.size))
	_check(_near(runner_mesh.size.x, 3.16, 0.001) and _near(runner_mesh.size.y, 9.2, 0.001), "scroll_runner_plane_size_unchanged", str(runner_mesh.size))
	_check(tiles[0].get_node("FloorWingL").position.y < 0.0 and tiles[0].get_node("FloorWingR").position.y < 0.0, "floor_wings_positions_preserved")

	# 7 themes -> 7 distinct CC0 paving sets + 7 palettes.
	_check(_arena._theme_floor_mats.size() == 7 and _arena._theme_runner_mats.size() == 7 and _arena._theme_apron_mats.size() == 7 and _arena._theme_terrace_mats.size() == 7, "seven_theme_floor_material_sets")
	_check(tex_sets.size() == 7, "seven_distinct_cc0_paving_sets_across_themes", str(tex_sets.size()))
	var expected_sets := {}
	for s in ["paving_138", "bricks_112a", "tiles_141", "paving_146", "paving_070", "paving_150", "paving_153"]:
		expected_sets[s] = true
	var sets_ok := true
	var sets_detail := ""
	for fm in _arena._theme_floor_mats:
		var p: String = _tex_path((fm as ShaderMaterial).get_shader_parameter("albedo_tex"))
		var ok_p := false
		for s2 in expected_sets.keys():
			if p.contains("/" + str(s2) + "/"):
				ok_p = true
		if not ok_p:
			sets_ok = false
			sets_detail += p + "; "
	_check(sets_ok, "theme_paving_sets_match_cc0_manifest_sets", sets_detail)
	var runner_sets := {}
	var apron_sets := {}
	for rm in _arena._theme_runner_mats:
		runner_sets[_tex_path((rm as ShaderMaterial).get_shader_parameter("albedo_tex"))] = true
	for am in _arena._theme_apron_mats:
		apron_sets[_tex_path((am as ShaderMaterial).get_shader_parameter("albedo_tex"))] = true
	_check(runner_sets.size() == 1 and str(runner_sets.keys()[0]).contains("/tiles_140/") and apron_sets.size() == 1 and str(apron_sets.keys()[0]).contains("/paving_070/"), "runner_uses_tiles_140_and_apron_uses_paving_070")
	# Palettes differ between themes (themed tints still applied via shader "tint" uniform).
	var tints := {}
	for fm2 in _arena._theme_floor_mats:
		tints[str((fm2 as ShaderMaterial).get_shader_parameter("tint"))] = true
	_check(tints.size() == 7, "seven_distinct_theme_floor_tints", str(tints.size()))
	var pal_ok := true
	for fi in ArenaKit.FLOOR_THEMES.size():
		var fp: Dictionary = ArenaKit.FLOOR_THEMES[fi]
		if (fp.base as Color).is_equal_approx(fp.shadow) or (fp.light as Color).is_equal_approx(fp.seam) or (fp.inlay as Color).is_equal_approx(fp.runner_base):
			pal_ok = false
	_check(pal_ok and ArenaKit.FLOOR_THEMES.size() == 7, "floor_palette_tokens_have_contrast")
	# 7 tiles actually use 7 different lane materials.
	var used_lane := {}
	for t in tiles:
		var lm: ShaderMaterial = _mat(t.get_node("LaneFloor"))
		used_lane[str(lm.get_shader_parameter("tint")) + _tex_path(lm.get_shader_parameter("albedo_tex"))] = true
	_check(used_lane.size() == 7, "all_seven_paving_themes_used_across_scroll_tiles", str(used_lane.size()))

	# Fixed arena floor surfaces.
	var fixed_root = _arena._fixed_root
	var fixed_bad: Array = []
	var fixed_floor_count: int = 0
	for nm2 in ["LaneFloor", "CenterRunner", "ApronL", "ApronR", "UnderPlane", "FixedFloorInlays"]:
		var mi2 = fixed_root.find_child(nm2, true, false) if fixed_root != null else null
		if mi2 == null or not (mi2 is MeshInstance3D):
			fixed_bad.append("%s missing" % nm2)
			continue
		var sp2: String = _shader_path(mi2)
		var exp_sh: String = "pbr_inlay.gdshader" if nm2 == "FixedFloorInlays" else "pbr_floor.gdshader"
		if not sp2.ends_with(exp_sh):
			fixed_bad.append("%s=%s" % [nm2, sp2])
		fixed_floor_count += 1
	_check(fixed_bad.is_empty() and fixed_floor_count == 6, "fixed_arena_floors_use_pbr_shaders", str(fixed_bad))
	var f_lane_mesh: PlaneMesh = fixed_root.find_child("LaneFloor", true, false).mesh
	_check(_near(f_lane_mesh.size.x, 13.6, 0.001) and _near(f_lane_mesh.size.y, 32.0, 0.001), "fixed_lane_floor_plane_size_unchanged", str(f_lane_mesh.size))
	_check(_arena._floor_mat is ShaderMaterial and _arena._fixed_floor_trim_mat is ShaderMaterial and _arena._scroll_floor_mat is ShaderMaterial and _arena._scroll_floor_trim_mat is ShaderMaterial and _arena._scroll_wing_mat is ShaderMaterial, "floor_material_refs_are_shader_materials")

	# night_mix propagation.
	_arena.set_time_of_day(0.65)
	var nm_ok := true
	for fm3 in _arena._pbr_floor_mats:
		if not _near(float((fm3 as ShaderMaterial).get_shader_parameter("night_mix")), 0.65, 0.001):
			nm_ok = false
	for im3 in _arena._pbr_inlay_mats:
		if not _near(float((im3 as ShaderMaterial).get_shader_parameter("night_mix")), 0.65, 0.001):
			nm_ok = false
	for bm3 in _arena._pbr_banner_mats:
		if not _near(float((bm3 as ShaderMaterial).get_shader_parameter("night_mix")), 0.65, 0.001):
			nm_ok = false
	_check(nm_ok and _arena._pbr_floor_mats.size() >= 4 + 28 and _arena._pbr_inlay_mats.size() >= 2 and _arena._pbr_banner_mats.size() == 7, "night_mix_propagates_to_all_pbr_floor_inlay_banner_materials", "floors=%d inlays=%d banners=%d" % [_arena._pbr_floor_mats.size(), _arena._pbr_inlay_mats.size(), _arena._pbr_banner_mats.size()])

	# Scene prop materials are CC0 PBR / CC0 VFX (no legacy pixel scene textures).
	var pbr_mats := {
		"rock": _arena._rock_mat, "lump": _arena._lump_mat, "stone": _arena._stone_mat, "stone_dark": _arena._stone_dark_mat,
		"iron": _arena._iron_mat, "wood": _arena._wood_mat, "trim_gold": _arena._trim_gold_mat,
		"rune_teal": _arena._rune_teal_mat, "rune_gold": _arena._rune_gold_mat,
		"crystal_teal": _arena._crystal_teal_mat, "crystal_violet": _arena._crystal_violet_mat,
		"scroll_cliff": _arena._scroll_cliff_mat, "scroll_cliff_far": _arena._scroll_cliff_far_mat,
	}
	var mat_bad: Array = []
	for k in pbr_mats.keys():
		var m: StandardMaterial3D = pbr_mats[k]
		if m == null or not _is_cc0_tex(m.albedo_texture):
			mat_bad.append("%s albedo=%s" % [str(k), _tex_path(m.albedo_texture if m != null else null)])
			continue
		if k not in ["rune_teal", "crystal_teal", "crystal_violet", "rune_gold"]:
			if not m.normal_enabled or not _is_cc0_tex(m.normal_texture):
				mat_bad.append("%s missing cc0 normal map" % str(k))
		if m.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST or m.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS:
			mat_bad.append("%s uses nearest filter" % str(k))
	_check(mat_bad.is_empty(), "scene_prop_materials_use_cc0_pbr_textures", str(mat_bad))
	_check(_arena._rock_mat.vertex_color_use_as_albedo and _arena._rock_mat.uv1_triplanar and _arena._stone_mat.uv1_triplanar and _arena._trim_gold_mat.metallic >= 0.99, "rock_vertex_tint_triplanar_and_metal_pbr_flags")

	# Banners: CC0 fabric shader with theme cloth colours.
	var ban_ok: bool = _arena._theme_banner_mats.size() == 7 and _arena._theme_crystal_mats.size() == 7
	for bmat in _arena._theme_banner_mats:
		var smb: ShaderMaterial = bmat
		if not (smb is ShaderMaterial) or not str(smb.shader.resource_path).ends_with("pbr_banner.gdshader") or not _is_cc0_tex(smb.get_shader_parameter("albedo_tex")):
			ban_ok = false
	var crystal_cc0 := true
	for cmat in _arena._theme_crystal_mats:
		if not _is_cc0_tex((cmat as StandardMaterial3D).albedo_texture):
			crystal_cc0 = false
	_check(ban_ok and crystal_cc0, "theme_banners_and_crystals_use_cc0_fabric_and_ice_textures")

	# VFX / flames use CC0 Kenney sprites.
	var fl_ok: bool = _arena._flame_mat != null and _is_cc0_tex(_arena._flame_mat.albedo_texture) and _arena._flame_mat.albedo_texture.resource_path.contains("kenney") and _arena._flame_mat.disable_fog and _arena._flame_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
	var sp_ok: bool = _arena._spawn_ring_mat != null and _arena._spawn_ring_mat.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
	_check(fl_ok, "brazier_flame_uses_cc0_kenney_sprite_additive_nofog")
	_check(sp_ok, "ring_markers_stay_procedural_additive_readable")

	_combat.queue_free()
	await _frames(2)
	print("PBR_SCENE_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
