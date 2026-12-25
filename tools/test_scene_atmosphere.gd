extends SceneTree
## Gate test for the 3D scene rework + progressive run atmosphere:
## - ArenaKit themes (7 distinct multi-colour themes) + new geometry helpers produce valid meshes
## - Scroll / fixed arenas keep all layout invariants while gaining inlays, facades, balustrades,
##   extra landmark families, themed props and VFX layers (7 tiles / pivots / wraps unchanged)
## - Lane corridor stays clear of tall kit geometry; theme palette diversity is real
## - RunAtmosphere: bright dawn start -> deeper multi-hue night over combat time; sky shader,
##   fog, glow, exposure, sun/ambient energy, arena lamps/emissives/particles and HUD vignette
##   all follow the depth value; reset / hold states / boss bonus behave
## Usage: godot --headless --path . --script res://tools/test_scene_atmosphere.gd

const Data = preload("res://scripts/combat/combat_data.gd")
const ArenaKit = preload("res://scripts/combat/arena_kit.gd")

var _scene
var _combat
var _arena
var _sd
var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	_run()


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("PASS ", label, (" | " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("FAIL ", label, (" | " + detail) if detail != "" else "")


func _near(a: float, b: float, eps: float = 0.01) -> bool:
	return absf(a - b) <= eps


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _mesh_vertices(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mi == null or not (mi.mesh is ArrayMesh):
		return out
	var arr: Array = mi.mesh.surface_get_arrays(0)
	if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] is PackedVector3Array:
		out = arr[Mesh.ARRAY_VERTEX]
	return out


func _test_kit() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaKit.chamfered_box(st, Vector3.ZERO, Vector3(1, 1, 1), Vector3(0, 20, 0), Color(0.8, 0.5, 0.3), 0.1)
	var m1: ArrayMesh = st.commit()
	var v1: PackedVector3Array = m1.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check(v1.size() == 44 * 3, "kit_chamfered_box_44_triangles", str(v1.size()))
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaKit.prism(st, Vector3.ZERO, 0.5, 0.3, 1.2, 10, Vector3(0, 15, 0), Color(0.6, 0.4, 0.5), Color(0.9, 0.8, 0.7), true)
	var m2: ArrayMesh = st.commit()
	var v2: PackedVector3Array = m2.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check(v2.size() == (10 * 6 + 10 * 3 + 10 * 3), "kit_prism_10_sided_vertices", str(v2.size()))
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaKit.crystal_cluster(st, Vector3.ZERO, 1.0, Color(0.3, 0.9, 0.9), Color(0.9, 1.0, 1.0), 5, 5)
	var v3: PackedVector3Array = st.commit().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check(v3.size() >= 5 * 6 * 3, "kit_crystal_cluster_multi_facet", str(v3.size()))
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var th: Dictionary = ArenaKit.theme_for(0)
	ArenaKit.hero_sun_altar(st, 1.0, 0.0, 1.3, th, 0)
	ArenaKit.hero_grand_arch(st, -1.0, 0.0, 1.3, th, 0)
	ArenaKit.hero_guardian_statue(st, 1.0, 0.0, 1.3, th, 0)
	ArenaKit.hero_crystal_organ(st, -1.0, 0.0, 1.3, th, 0)
	ArenaKit.hero_forge_shrine(st, 1.0, 0.0, 1.3, th, 0)
	ArenaKit.hero_fungal_grove(st, -1.0, 0.0, 1.3, th, 0)
	var v4: PackedVector3Array = st.commit().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_check(v4.size() > 6000, "kit_new_hero_families_dense_geometry", str(v4.size()))
	# Mesh sanity: no NaN and all finite.
	var nan_ok: bool = true
	for vec in v4:
		if not (is_finite(vec.x) and is_finite(vec.y) and is_finite(vec.z)):
			nan_ok = false
			break
	_check(nan_ok, "kit_geometry_finite")
	var themes := ArenaKit.THEMES
	var banners := {}
	var crystals := {}
	for t in themes:
		banners[(t.banner as Color).to_html()] = true
		crystals[(t.crystal as Color).to_html()] = true
	_check(themes.size() == 7 and banners.size() == 7 and crystals.size() == 7, "seven_distinct_multi_colour_themes", "%d/%d/%d" % [themes.size(), banners.size(), crystals.size()])


func _test_arena_richness() -> void:
	var tiles: Array = _arena._scroll_tiles
	_check(tiles.size() == 7 and _arena._scroll_left_pivots.size() == 7 and _arena._scroll_right_pivots.size() == 7, "scroll_tile_and_pivot_counts_preserved")
	_check(_arena._scroll_far_left_pivots.size() == 7 and _arena._scroll_far_right_pivots.size() == 7 and _arena._scroll_bg_tiles.size() == 7, "far_and_bg_counts_preserved")
	var ok: bool = true
	var detail: String = ""
	var side_verts: int = 0
	var mesh_count: int = 0
	var hero_lights: int = 0
	var lane_clear: bool = true
	var lane_detail: String = ""
	var inlay_ok: bool = true
	for t in tiles:
		if t.find_child("FloorInlays", true, false) == null or t.find_child("FloorWingL", true, false) == null or t.find_child("FloorWingR", true, false) == null:
			ok = false
			detail += "%s missing_inlay_or_wing; " % t.name
		for nm in ["ScrollSide_L", "ScrollSide_R"]:
			var side_node = t.get_node_or_null(nm)
			if side_node == null or side_node.get_node_or_null("CliffFacade") == null or side_node.get_node_or_null("CurbBalustrade") == null or side_node.get_node_or_null("SideBatch_L") == null and side_node.get_node_or_null("SideBatch_R") == null:
				ok = false
				detail += "%s/%s missing_facade_batch_curb; " % [t.name, nm]
		if t.find_child("RunnerTrim", true, false) != null or t.find_child("DirChevronL", true, false) != null or t.find_child("FogCurtain", true, false) != null:
			ok = false
			detail += "%s leftover_forbidden_node; " % t.name
		# Inlay bounds (lane-clear) and kit side batch bounds.
		var inlay: MeshInstance3D = t.find_child("FloorInlays", true, false)
		if inlay != null:
			for v in _mesh_vertices(inlay):
				if absf(v.x) > 6.5 or v.y > 0.085 or absf(v.z) > 4.7:
					inlay_ok = false
					break
		for nm2 in ["ScrollSide_L/SideBatch_L", "ScrollSide_R/SideBatch_R", "ScrollSide_L/CliffFacade", "ScrollSide_R/CliffFacade"]:
			var mi: MeshInstance3D = t.get_node_or_null(nm2)
			if mi != null:
				var verts: PackedVector3Array = _mesh_vertices(mi)
				side_verts += verts.size()
				for v2 in verts:
					if absf(v2.x) < 7.1 and str(mi.name).begins_with("SideBatch"):
						lane_clear = false
						lane_detail += "%s/%s x=%.2f y=%.2f z=%.2f; " % [str(t.name), str(mi.name), v2.x, v2.y, v2.z]
						break
					if v2.y > 7.0:
						lane_clear = false
						lane_detail += "%s/%s HIGH y=%.2f x=%.2f; " % [str(t.name), str(mi.name), v2.y, v2.x]
						break
		for n in t.find_children("*", "MeshInstance3D", true, false):
			mesh_count += 1
		hero_lights += t.find_children("HeroGlowLight", "", true, false).size()
	var wall_root = _arena._scroll_root.get_node_or_null("ScrollEnergyWall")
	_check(ok and wall_root != null and wall_root.get_child_count() == 0, "scroll_tiles_have_new_kit_nodes_and_forbidden_nodes_absent", detail)
	_check(_arena._theme_banner_mats.size() == 7 and _arena._theme_crystal_mats.size() == 7, "per_theme_banner_and_crystal_materials", "%d/%d" % [_arena._theme_banner_mats.size(), _arena._theme_crystal_mats.size()])
	_check(side_verts > 40000, "side_batches_dense_geometry", str(side_verts))
	_check(hero_lights >= 4, "new_hero_landmark_families_placed", str(hero_lights))
	_check(inlay_ok, "floor_inlays_stay_flat_inside_lane")
	_check(lane_clear, "side_batches_stay_outside_lane_and_below_height_limit", lane_detail)
	_check(mesh_count > 250, "scroll_meshes_present", str(mesh_count))
	# Fixed arena extras.
	var fixed_root = _arena._fixed_root
	_check(fixed_root != null and fixed_root.find_child("FixedFloorInlays", true, false) != null and fixed_root.find_child("FixedCurbBalustrade", true, false) != null and fixed_root.find_child("FixedPropKit", true, false) != null, "fixed_arena_kit_details_present")
	var atmo_kinds := {}
	for ap in _arena._atmo_particles:
		atmo_kinds[str(ap.get("kind", ""))] = true
	_check(atmo_kinds.has("fireflies") and atmo_kinds.has("petals"), "atmosphere_vfx_particle_layers_exist", str(atmo_kinds))
	_check(_arena._dynamic_lights.size() >= 6, "dynamic_scroll_lights_registered", str(_arena._dynamic_lights.size()))
	# Gate seal kit detail exists (root is hidden until locked).
	var seal = _arena._scroll_gate_root
	_check(seal != null and seal.find_child("GateSealKit", true, false) != null, "boss_gate_seal_has_kit_geometry")


func _test_atmosphere() -> void:
	var atmo = _combat.atmosphere
	var env: Environment = _combat.get_node("WorldEnvironment").environment
	var sun: DirectionalLight3D = _combat.get_node("DirectionalLight3D")
	_check(atmo != null and env != null and sun != null, "atmosphere_controller_present")
	atmo.reset_run()
	atmo.clear_debug()
	_check(_near(atmo.get_darkness(), 0.0, 0.01), "run_starts_at_bright_dawn")
	_check(env.background_mode == Environment.BG_SKY and env.sky != null and env.sky.sky_material is ShaderMaterial, "environment_uses_procedural_sky_shader")
	var start_sun: float = float(sun.light_energy)
	var start_amb: float = float(env.ambient_light_energy)
	var start_fog: float = float(env.fog_density)
	var start_glow: float = float(env.glow_intensity)
	_check(start_sun > 1.25 and start_amb > 0.6 and start_fog < 0.0045, "dawn_is_bright_and_fog_within_telephoto_budget", "sun=%.2f amb=%.2f fog=%.4f" % [start_sun, start_amb, start_fog])
	var sky_mat: ShaderMaterial = env.sky.sky_material
	_check(sky_mat.get_shader_parameter("star_amount") != null and float(sky_mat.get_shader_parameter("star_amount")) < 0.05, "dawn_sky_no_stars")
	_check(sun.directional_shadow_max_distance >= 125.0, "sun_shadow_distance_kept")
	# Timeline samples.
	var secs := [0.0, 100.0, 220.0, 320.0, 430.0, 540.0]
	var suns: Array[float] = []
	var ambs: Array[float] = []
	var fogs: Array[float] = []
	var glows: Array[float] = []
	var stars: Array[float] = []
	var exps: Array[float] = []
	var sat: Array[float] = []
	var sun_rot_y: Array[float] = []
	for sec in secs:
		atmo.debug_apply_time(sec)
		suns.append(float(sun.light_energy))
		ambs.append(float(env.ambient_light_energy))
		fogs.append(float(env.fog_density))
		glows.append(float(env.glow_intensity))
		stars.append(float(sky_mat.get_shader_parameter("star_amount")))
		exps.append(float(env.tonemap_exposure))
		sat.append(float(env.adjustment_saturation))
		sun_rot_y.append(float(sun.rotation_degrees.y))
	var mono_down: bool = true
	var mono_up: bool = true
	for i in range(1, secs.size()):
		if suns[i] > suns[i - 1] + 0.0001 or ambs[i] > ambs[i - 1] + 0.0001 or exps[i] > exps[i - 1] + 0.0001:
			mono_down = false
		if fogs[i] < fogs[i - 1] - 0.00001 or glows[i] < glows[i - 1] - 0.00001 or stars[i] < stars[i - 1] - 0.0001:
			mono_up = false
	_check(mono_down, "sun_ambient_exposure_monotonically_deepen", "%s / %s" % [str(suns), str(ambs)])
	_check(mono_up, "fog_glow_stars_monotonically_rise", "fog %s stars %s" % [str(fogs), str(stars)])
	_check(suns[secs.size() - 1] < start_sun * 0.45 and fogs[secs.size() - 1] > start_fog * 3.0 and stars[secs.size() - 1] > 0.9, "end_state_is_deep_night_vfx", "sun %.2f->%.2f fog %.4f->%.4f star=%.2f" % [start_sun, suns[secs.size() - 1], start_fog, fogs[secs.size() - 1], stars[secs.size() - 1]])
	_check(suns[secs.size() - 1] >= 0.38 and ambs[secs.size() - 1] >= 0.22 and exps[secs.size() - 1] >= 0.89, "night_readability_floor_kept", "sun=%.2f amb=%.2f exp=%.2f" % [suns[secs.size() - 1], ambs[secs.size() - 1], exps[secs.size() - 1]])
	_check(sat[0] > sat[secs.size() - 1] and sun_rot_y[secs.size() - 1] > sun_rot_y[0] + 40.0, "colour_grade_and_sun_sweep_shift_over_time", "sat %.2f->%.2f sunY %.0f->%.0f" % [sat[0], sat[secs.size() - 1], sun_rot_y[0], sun_rot_y[secs.size() - 1]])
	# Sky shader / vignette uniforms follow darkness.
	atmo.debug_apply_time(540.0)
	var vig_mat = _combat.get_node("HUD/Vignette").material
	_check(float(vig_mat.get_shader_parameter("depth")) > 0.5, "hud_vignette_depth_uniform_follows_atmosphere", str(vig_mat.get_shader_parameter("depth")))
	_check(float(sky_mat.get_shader_parameter("depth")) > 0.9 and float(sky_mat.get_shader_parameter("nebula_amount")) > 0.8, "sky_shader_depth_and_nebula_follow_atmosphere")
	# Arena base lighting / particle / emissive response.
	_arena.set_time_of_day(0.0)
	_arena._process(0.016)
	var day_light: float = float(_arena._dynamic_lights[0].light.light_energy)
	var day_ff_col: Color = Color(1, 1, 1, 1)
	var day_petal_col: Color = Color(1, 1, 1, 1)
	for ap in _arena._atmo_particles:
		if str(ap.kind) == "fireflies":
			day_ff_col = (ap.node as CPUParticles3D).color
		elif str(ap.kind) == "petals":
			day_petal_col = (ap.node as CPUParticles3D).color
	_arena.set_time_of_day(1.0)
	_arena._process(0.016)
	var night_light: float = float(_arena._dynamic_lights[0].light.light_energy)
	var night_ff_col: Color = Color(0, 0, 0, 0)
	var night_petal_col: Color = Color(0, 0, 0, 0)
	for ap in _arena._atmo_particles:
		if str(ap.kind) == "fireflies":
			night_ff_col = (ap.node as CPUParticles3D).color
		elif str(ap.kind) == "petals":
			night_petal_col = (ap.node as CPUParticles3D).color
	_check(night_light > day_light + 0.15, "arena_lamps_boost_at_night", "%.2f -> %.2f" % [day_light, night_light])
	_check(not day_ff_col.is_equal_approx(night_ff_col) and night_ff_col.b > day_ff_col.b + 0.2, "fireflies_shift_to_night_palette", "%s -> %s" % [str(day_ff_col), str(night_ff_col)])
	_check(not day_petal_col.is_equal_approx(night_petal_col), "petals_shift_palette_over_time")
	# Boss bonus + hold / reset behaviour.
	atmo.clear_debug()
	atmo.debug_time = 100.0
	atmo.update_atmosphere(0.016)
	var base_dark: float = atmo.target_darkness
	_sd.segment_index = 2
	var old_state: String = str(_sd.state)
	_sd.state = "boss_warning"
	atmo.debug_time = 100.0
	atmo.update_atmosphere(0.016)
	var boss_dark: float = atmo.target_darkness
	_check(boss_dark > base_dark + 0.05, "boss_warning_and_late_segment_deepen_atmosphere", "%.3f -> %.3f" % [base_dark, boss_dark])
	_sd.state = old_state
	_sd.segment_index = 0
	atmo.debug_apply_time(300.0)
	atmo.clear_debug()
	var hold_before: float = atmo.get_darkness()
	_combat.state = "victory"
	for i in 20:
		atmo.update_atmosphere(0.25)
	_check(absf(atmo.get_darkness() - hold_before) < 0.01, "victory_holds_final_depth_without_snapping")
	_combat.state = "playing"
	atmo.reset_run()
	_check(_near(atmo.get_darkness(), 0.0, 0.01) and _near(float(sun.light_energy), start_sun, 0.01) and _near(float(env.fog_density), start_fog, 0.001), "reset_run_restores_bright_dawn")
	# Character select resets to dawn.
	atmo.debug_apply_time(500.0)
	_combat.enter_character_select()
	_check(_near(atmo.get_darkness(), 0.0, 0.01), "character_select_returns_to_bright_dawn")
	paused = false
	_combat.start_run("wanderer")
	_check(_near(atmo.get_darkness(), 0.0, 0.01), "start_run_begins_at_dawn")


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(4)
	_combat = _scene
	_arena = _combat.arena
	_sd = _combat.stage_director
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.stage_director.set_director_paused(true)
	await _frames(3)
	_test_kit()
	_test_arena_richness()
	_test_atmosphere()
	_combat.queue_free()
	await _frames(2)
	print("SCENE_ATMOSPHERE_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
