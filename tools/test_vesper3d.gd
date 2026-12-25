extends SceneTree
## Headless gate test for the new true-3D VESPER (Blender-built GLB model + cel shader + Player integration).
## Covers: asset stats, GLB runtime structure (skinned meshes, skeleton, clips, materials, vertex colours),
## Player F6 toggle (new 3D <-> 2D v2), idle/run/cast/hit state machine, bone motion, death/reset,
## Web LOD variant and gameplay value preservation.

const Model = preload("res://scripts/combat/vesper3d/vesper3d_model.gd")
const Data = preload("res://scripts/combat/combat_data.gd")
const CombatInput = preload("res://scripts/combat/combat_input.gd")
const HD_PATH := "res://assets/characters/demon_girl/vesper3d/vesper3d_hd.glb"
const WEB_PATH := "res://assets/characters/demon_girl/vesper3d/vesper3d_web.glb"
const STATS_PATH := "res://assets/characters/demon_girl/vesper3d/build_stats.json"

var _scene
var _combat
var _hud
var _player
var _rig3d
var _stats: Dictionary = {}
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


func _wait(t: float) -> void:
	await create_timer(t).timeout


func _clear_enemies() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.projectiles.clear()
	_combat.boss_enemy = null


func _fresh(id: String) -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "fire", "nova", "toggle_autofire"]:
		Input.action_release(a)
	_hud._joystick_enabled = false
	_hud._release_all_joysticks()
	_hud._aim_touch_mode = false
	_hud._aim_last_dir = Vector2.ZERO
	_combat.start_run(id)
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	_clear_enemies()
	_combat.projectiles.clear()
	_combat.drop_manager.clear()
	_combat.ball_pool.enabled = false
	_player.set_process(false)
	_rig3d = _player.get_vesper3d_model()


func _run() -> void:
	_test_assets()
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_hud = _combat.hud
	_player = _combat.player
	_fresh("wanderer")
	# Legacy gate: force the old 3D-default / legacy-cutout semantics (final default is now 2.5D Rigby2D).
	_player.set_rig25d_enabled(false)
	await _frames(2)
	_test_runtime_structure()
	_test_shaders_and_materials()
	await _test_state_machine_and_bones()
	await _test_player_hooks_and_f6()
	await _test_web_lod_variant()
	_test_gameplay_values_preserved()

	_combat.get_tree().paused = false
	_hud._release_all_joysticks()
	_combat.queue_free()
	await _frames(2)
	print("VESPER3D_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


# ===========================================================================
# 1. Build stats + GLB files
# ===========================================================================
func _test_assets() -> void:
	_check(FileAccess.file_exists(HD_PATH), "hd_glb_exists")
	_check(FileAccess.file_exists(WEB_PATH), "web_glb_exists")
	_check(FileAccess.file_exists(HD_PATH + ".import"), "hd_glb_imported")
	_check(FileAccess.file_exists(WEB_PATH + ".import"), "web_glb_imported")
	_check(ResourceLoader.exists(STATS_PATH), "build_stats_exists")
	if ResourceLoader.exists(STATS_PATH):
		var f := FileAccess.open(STATS_PATH, FileAccess.READ)
		if f != null:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_stats = parsed
	_check(_stats.has("hd") and _stats.has("web"), "build_stats_have_hd_and_web")
	if _stats.has("hd") and _stats.has("web"):
		var hd: Dictionary = _stats["hd"]
		var web: Dictionary = _stats["web"]
		_check(int(hd["tris"]) >= 60000 and int(hd["tris"]) <= 95000, "hd_tri_budget_60k_95k", str(hd["tris"]))
		_check(int(web["tris"]) >= 15000 and int(web["tris"]) <= 28000, "web_tri_budget_15k_28k", str(web["tris"]))
		_check(float(web["tris"]) < float(hd["tris"]) * 0.4, "web_lod_is_lighter", "%.1f%% of hd" % (100.0 * float(web["tris"]) / float(hd["tris"])))
		_check(int(hd["bones"]) == 43 and int(web["bones"]) == 43, "both_lods_43_bones", "%s / %s" % [str(hd["bones"]), str(web["bones"])])
		_check(int(hd["glb_bytes"]) > 1500000, "hd_glb_has_substance", str(hd["glb_bytes"]))
		_check(int(web["glb_bytes"]) < int(hd["glb_bytes"]), "web_glb_smaller", "%s < %s" % [str(web["glb_bytes"]), str(hd["glb_bytes"])])
		for qk in ["hd", "web"]:
			var st: Dictionary = _stats[qk]
			var anims: Dictionary = st.get("animations", {})
			for an in ["idle", "run", "cast", "hit"]:
				_check(anims.has(an), "%s_has_animation_%s" % [qk, an], str(anims))
			var objs: Dictionary = st.get("objects", {})
			for on in ["Head", "Hair", "Horns", "Body", "Dress", "Sleeves", "Legs", "Boots", "Wings", "Staff"]:
				_check(objs.has(on), "%s_has_part_%s" % [qk, on])
			var mats: Array = st.get("materials", [])
			_check(mats.size() == 11, "%s_11_materials" % qk, str(mats.size()))
	var hd_scene: PackedScene = load(HD_PATH) as PackedScene
	var web_scene: PackedScene = load(WEB_PATH) as PackedScene
	_check(hd_scene != null, "hd_glb_loads_as_packed_scene")
	_check(web_scene != null, "web_glb_loads_as_packed_scene")


# ===========================================================================
# 2. Runtime structure (default model in the real Player)
# ===========================================================================
func _test_runtime_structure() -> void:
	_check(_rig3d != null, "player_has_vesper3d_model")
	if _rig3d == null:
		return
	_check(bool(_rig3d.model_ready), "vesper3d_model_ready", _rig3d.load_error)
	_check(not bool(_rig3d.use_web_lod), "desktop_uses_hd_lod")
	_check(_rig3d.model_path == HD_PATH, "model_path_is_hd_glb", _rig3d.model_path)
	var hd_tris: int = int(_stats.get("hd", {}).get("tris", 80262))
	_check(int(_rig3d.tri_count) == hd_tris, "runtime_tris_match_build_stats", "%d vs %d" % [_rig3d.tri_count, hd_tris])
	_check(int(_rig3d.vertex_count) > 30000, "runtime_vertex_count", str(_rig3d.vertex_count))
	_check(int(_rig3d.surface_count) == 17, "runtime_surface_count_17", str(_rig3d.surface_count))
	# hierarchy: Player._pivot -> _vesper3d_group -> Vesper3D -> GLB root
	var grp: Node3D = _player.get_vesper3d_group()
	_check(grp != null and grp.get_parent() == _player._pivot, "vesper3d_group_under_player_pivot")
	_check(grp.visible and _rig3d.visible and _rig3d.is_active(), "vesper3d_visible_and_active_default")
	_check(_near(grp.scale.x, 1.032, 0.0001) and _near(grp.scale.z, 1.032, 0.0001), "vesper3d_group_scale_matches_cutout_height", str(grp.scale))
	# skeleton / bones / skin
	var sk: Skeleton3D = _rig3d.get_skeleton()
	_check(sk != null, "skeleton3d_present")
	_check(int(_rig3d.get_bone_count()) == 43, "skeleton_43_bones", str(_rig3d.get_bone_count()))
	var bn: PackedStringArray = _rig3d.get_bone_names()
	for b in ["root", "hips", "spine", "chest", "neck", "head",
			"upper_arm_L", "upper_arm_R", "forearm_L", "forearm_R", "hand_L", "hand_R",
			"thigh_L", "thigh_R", "shin_L", "shin_R", "foot_L", "foot_R", "toe_L", "toe_R",
			"hair_back_C", "hair_back_L", "hair_back_R", "hair_side_L", "hair_side_R", "hair_bang_L", "hair_bang_R",
			"wing_L", "wing_L_tip", "wing_R", "wing_R_tip",
			"skirt_f_L", "skirt_f_R", "skirt_s_L", "skirt_s_R", "skirt_b_L", "skirt_b_R", "drape_L", "drape_R",
			"ribbon_front", "ribbon_back", "staff", "orb"]:
		_check(bn.has(b), "bone_" + b)
	# hierarchy spot checks
	var orb_i: int = sk.find_bone("orb")
	var staff_i: int = sk.find_bone("staff")
	var handr_i: int = sk.find_bone("hand_R")
	_check(orb_i >= 0 and sk.get_bone_parent(orb_i) == staff_i, "orb_bone_child_of_staff")
	_check(staff_i >= 0 and sk.get_bone_parent(staff_i) == handr_i, "staff_bone_child_of_hand_R")
	_check(sk.get_bone_parent(sk.find_bone("hair_back_C")) == sk.find_bone("head"), "hair_back_C_child_of_head")
	_check(sk.get_bone_parent(sk.find_bone("wing_R")) == sk.find_bone("chest"), "wing_R_child_of_chest")
	_check(sk.get_bone_parent(sk.find_bone("thigh_L")) == sk.find_bone("hips"), "thigh_L_child_of_hips")
	# 10 skinned mesh instances, vertex colours present
	var meshes: Array = []
	for n in _rig3d.find_children("*", "MeshInstance3D", true, false):
		if n != _rig3d.get_orb_light() and n.name != "Vesper3DOrbGlow":
			meshes.append(n)
	_check(meshes.size() == 10, "ten_part_meshes", str(meshes.size()))
	var names: Array = _rig3d.get_mesh_instance_names()
	for nm in ["Head", "Hair", "Horns", "Body", "Dress", "Sleeves", "Legs", "Boots", "Wings", "Staff"]:
		_check(names.has(nm), "mesh_part_" + nm, str(names))
	var skinned: int = 0
	var colored: int = 0
	var total_surf: int = 0
	for m in meshes:
		var mi: MeshInstance3D = m
		if mi.skin != null and mi.skeleton != NodePath(""):
			skinned += 1
		if mi.mesh != null:
			for si in mi.mesh.get_surface_count():
				total_surf += 1
				var arr: Array = mi.mesh.surface_get_arrays(si)
				if arr.size() > Mesh.ARRAY_COLOR and arr[Mesh.ARRAY_COLOR] != null and (arr[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0:
					colored += 1
	_check(skinned == 10, "all_part_meshes_skinned", "%d/10" % skinned)
	_check(total_surf == 17 and colored == 17, "all_surfaces_have_vertex_colours", "%d/%d" % [colored, total_surf])
	# animation clips
	var clips: Array = _rig3d.get_clip_names()
	for cn in ["idle", "run", "cast", "hit"]:
		_check(clips.has(cn), "clip_" + cn, str(clips))
	_check(_near(float(_rig3d.get_animation_length("idle")), 2.4, 0.02), "idle_length_2.4s", str(_rig3d.get_animation_length("idle")))
	_check(_near(float(_rig3d.get_animation_length("run")), 0.667, 0.03), "run_length_0.667s", str(_rig3d.get_animation_length("run")))
	_check(_near(float(_rig3d.get_animation_length("cast")), 0.9, 0.02), "cast_length_0.9s", str(_rig3d.get_animation_length("cast")))
	_check(_near(float(_rig3d.get_animation_length("hit")), 0.5, 0.02), "hit_length_0.5s", str(_rig3d.get_animation_length("hit")))
	var ap: AnimationPlayer = _rig3d.get_animation_player()
	_check(ap != null and ap.get_animation("idle").loop_mode == Animation.LOOP_LINEAR, "idle_clip_loops")
	_check(ap != null and ap.get_animation("run").loop_mode == Animation.LOOP_LINEAR, "run_clip_loops")
	_check(ap != null and ap.get_animation("cast").loop_mode == Animation.LOOP_NONE and ap.get_animation("hit").loop_mode == Animation.LOOP_NONE, "cast_hit_one_shot")
	# orb fx
	var ol: OmniLight3D = _rig3d.get_orb_light()
	_check(ol != null and ol.visible and ol.light_energy > 0.2, "orb_light_visible", str(ol.light_energy) if ol != null else "-")
	_check(ol != null and ol.light_color.r > 0.8 and ol.light_color.b > 0.8 and ol.light_color.g < 0.7, "orb_light_is_magenta", str(ol.light_color) if ol != null else "-")
	var orb_pos: Vector3 = _rig3d.get_orb_world_position()
	_check(ol != null and ol.global_position.distance_to(orb_pos) < 0.05, "orb_light_tracks_orb_bone", str(ol.global_position) if ol != null else "-")
	# legacy procedural 3D kept as fallback, parked
	_check(_player._vesper_group != null and _player._vesper_group.get_node_or_null("VesperMesh") != null or _player._vesper_group.get_child_count() > 5, "legacy_procedural_3d_still_in_tree")
	_check(_near(_player._vesper_group.position.y, -1000.0, 0.01), "legacy_3d_parked_when_new_3d_shows", str(_player._vesper_group.position.y))
	var legacy_meshes: int = 0
	for n in _player._vesper_group.find_children("*", "MeshInstance3D", true, false):
		legacy_meshes += 1
	_check(legacy_meshes > 40, "legacy_procedural_3d_meshes_intact", str(legacy_meshes))


# ===========================================================================
# 3. Cel + outline materials
# ===========================================================================
func _test_shaders_and_materials() -> void:
	var mats: Dictionary = _rig3d.get_materials()
	_check(mats.size() == 11, "eleven_runtime_cel_materials", str(mats.keys()))
	for key in ["M_Skin", "M_Hair", "M_Horn", "M_Dress", "M_Ribbon", "M_Leather", "M_Metal", "M_Wing", "M_Eye", "M_Orb", "M_Gem"]:
		_check(mats.has(key), "cel_material_" + key)
		if mats.has(key):
			var m: ShaderMaterial = mats[key]
			_check(m.shader != null and m.shader.resource_path.ends_with("vesper3d_cel.gdshader"), "cel_shader_on_" + key)
			if key in ["M_Skin", "M_Hair", "M_Horn", "M_Dress", "M_Ribbon", "M_Leather", "M_Metal", "M_Wing"]:
				_check(m.next_pass != null and m.next_pass is ShaderMaterial and (m.next_pass as ShaderMaterial).shader.resource_path.ends_with("vesper3d_outline.gdshader"), "outline_next_pass_on_" + key)
			else:
				_check(m.next_pass == null, "no_outline_on_" + key)
	_check(_near(float((mats["M_Orb"] as ShaderMaterial).get_shader_parameter("emission_strength")), 1.05, 0.35), "orb_material_emissive", str((mats["M_Orb"] as ShaderMaterial).get_shader_parameter("emission_strength")))
	_check(float((mats["M_Gem"] as ShaderMaterial).get_shader_parameter("emission_strength")) > 0.5, "gem_material_emissive")
	_check(float((mats["M_Skin"] as ShaderMaterial).get_shader_parameter("emission_strength")) < 0.01, "skin_not_emissive")
	# every mesh surface uses a runtime ShaderMaterial override
	var overridden: int = 0
	var total: int = 0
	for n in _rig3d.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.name == "Vesper3DOrbGlow" or mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			total += 1
			var om: Material = mi.get_surface_override_material(si)
			if om is ShaderMaterial:
				overridden += 1
	_check(overridden == total and total == 17, "all_17_surfaces_use_cel_override", "%d/%d" % [overridden, total])
	# material name mapping check: Staff carries M_Orb + M_Gem + M_Leather
	var staff_node: MeshInstance3D = null
	for n in _rig3d.find_children("*", "MeshInstance3D", true, false):
		if n.name == "Staff":
			staff_node = n
	_check(staff_node != null, "staff_mesh_node_found")
	if staff_node != null:
		var seen: Array = []
		for si in staff_node.mesh.get_surface_count():
			var om2: Material = staff_node.get_surface_override_material(si)
			seen.append((om2 as ShaderMaterial).shader.resource_path.get_file())
		_check(staff_node.mesh.get_surface_count() == 3, "staff_has_3_surfaces", str(staff_node.mesh.get_surface_count()))
		var orb_ok: bool = false
		var gem_ok: bool = false
		for si in staff_node.mesh.get_surface_count():
			var orig: Material = staff_node.mesh.surface_get_material(si)
			if orig != null and orig.resource_name == "M_Orb":
				orb_ok = (staff_node.get_surface_override_material(si) as ShaderMaterial).get_shader_parameter("emission_strength") != null
			if orig != null and orig.resource_name == "M_Gem":
				gem_ok = true
		_check(orb_ok and gem_ok, "staff_orb_and_gem_surfaces_identified")


# ===========================================================================
# 4. State machine & real bone motion
# ===========================================================================
func _bone_quat(sk: Skeleton3D, bone: String) -> Quaternion:
	return sk.get_bone_pose_rotation(sk.find_bone(bone))


func _test_state_machine_and_bones() -> void:
	var sk: Skeleton3D = _rig3d.get_skeleton()
	# idle by default
	_rig3d.reset_state()
	_check(_rig3d.get_active_anim() == "idle", "default_anim_idle", _rig3d.get_active_anim())
	# idle advances and animates bones (wings, hair) differently over time
	await _wait(0.45)
	var q_hair_a: Quaternion = _bone_quat(sk, "hair_back_C")
	await _wait(0.6)
	var q_hair_b: Quaternion = _bone_quat(sk, "hair_back_C")
	_check(q_hair_a.angle_to(q_hair_b) > 0.004, "idle_animates_hair_bone", "%.4f rad" % q_hair_a.angle_to(q_hair_b))
	# run: set_motion(true) switches clip + speed scaling; legs swing visibly
	_rig3d.set_motion(true, 0.6)
	_check(_rig3d.get_base_anim() == "run" and _rig3d.get_active_anim() == "run", "set_motion_true_plays_run", _rig3d.get_active_anim())
	var ap: AnimationPlayer = _rig3d.get_animation_player()
	_check(ap.speed_scale > 0.86 and ap.speed_scale <= 1.34, "run_speed_scale_tracks_speed_ratio", str(ap.speed_scale))
	# sample poses across the run cycle and measure thigh_L swing amplitude
	var min_tl: float = 99.0
	var max_tl: float = -99.0
	var max_diff_rl: float = 0.0
	var orb_scales: Array[float] = []
	for i in 16:
		await _wait(0.045)
		var ql: Quaternion = _bone_quat(sk, "thigh_L")
		var qr: Quaternion = _bone_quat(sk, "thigh_R")
		var e_l: float = ql.get_euler().x
		var e_r: float = qr.get_euler().x
		min_tl = minf(min_tl, e_l)
		max_tl = maxf(max_tl, e_l)
		max_diff_rl = maxf(max_diff_rl, absf(e_l - e_r))
		var orb_i: int = sk.find_bone("orb")
		orb_scales.append(sk.get_bone_pose_scale(orb_i).x)
	_check(max_tl - min_tl > 0.35, "run_thigh_L_swings_across_cycle", "range %.3f rad" % (max_tl - min_tl))
	_check(max_diff_rl > 0.35, "run_legs_alternate_out_of_phase", "max |L-R| %.3f rad" % max_diff_rl)
	var smin: float = 99.0
	var smax: float = -99.0
	for sc in orb_scales:
		smin = minf(smin, sc)
		smax = maxf(smax, sc)
	_check(smax - smin > 0.04, "run_pulses_orb_bone_scale", "range %.3f" % (smax - smin))
	_rig3d.set_motion(false, 0.0)
	_check(_rig3d.get_base_anim() == "idle" and _rig3d.get_active_anim() == "idle", "set_motion_false_back_to_idle", _rig3d.get_active_anim())
	_check(_near(ap.speed_scale, 1.0, 0.001), "idle_speed_scale_reset", str(ap.speed_scale))
	# cast one-shot override returns to base idle
	await _wait(0.15)
	_rig3d.play_cast()
	_check(_rig3d.get_override_anim() == "cast" and _rig3d.get_active_anim() == "cast", "play_cast_override_starts", _rig3d.get_active_anim())
	await _wait(0.4)
	_check(_rig3d.get_override_anim() == "cast", "cast_still_playing_midway")
	var orb_light: OmniLight3D = _rig3d.get_orb_light()
	_check(orb_light.light_energy > 1.0, "cast_boosts_orb_light", str(orb_light.light_energy))
	await _wait(0.65)
	_check(_rig3d.get_override_anim() == "" and _rig3d.get_active_anim() == "idle", "cast_override_returns_to_idle", _rig3d.get_active_anim())
	# cast interrupting run returns to run
	_rig3d.set_motion(true, 0.5)
	_rig3d.play_cast()
	await _wait(1.0)
	_check(_rig3d.get_override_anim() == "" and _rig3d.get_active_anim() == "run", "cast_override_returns_to_run_when_moving", _rig3d.get_active_anim())
	_rig3d.set_motion(false, 0.0)
	await _wait(0.2)
	# hit one-shot override
	_rig3d.play_hit()
	_check(_rig3d.get_override_anim() == "hit" and _rig3d.get_active_anim() == "hit", "play_hit_override_starts", _rig3d.get_active_anim())
	await _wait(0.24)
	_check(orb_light.light_energy < 0.72, "hit_dims_orb_light", str(orb_light.light_energy))
	await _wait(0.45)
	_check(_rig3d.get_override_anim() == "" and _rig3d.get_active_anim() == "idle", "hit_override_returns_to_idle", _rig3d.get_active_anim())
	# reset
	_rig3d.set_motion(true, 1.0)
	_rig3d.play_hit()
	_rig3d.reset_state()
	_check(_rig3d.get_override_anim() == "" and _rig3d.get_base_anim() == "idle" and _rig3d.get_active_anim() == "idle", "reset_state_clears_overrides")
	_check(ap.speed_scale == 1.0, "reset_state_restores_speed_scale")


# ===========================================================================
# 5. Player hooks: movement -> run, cast/hit hooks, death/reset, F6
# ===========================================================================
func _test_player_hooks_and_f6() -> void:
	_fresh("wanderer")
	_check(_rig3d.get_active_anim() == "idle", "fresh_run_idle")
	# movement drives run/idle, aim does not
	_player.aim_dir = _player.clamp_aim_direction(Vector2(0.0, -1.0))
	_player.moving_amount = 1.0
	_player.auto_run_ratio = 0.0
	_player._update_vesper3d_visual()
	_check(_rig3d.get_active_anim() == "run" and _rig3d.get_base_anim() == "run", "player_moving_triggers_run", _rig3d.get_active_anim())
	_player.moving_amount = 0.0
	_player._update_vesper3d_visual()
	_check(_rig3d.get_active_anim() == "idle" and _rig3d.get_base_anim() == "idle", "player_stopped_returns_idle", _rig3d.get_active_anim())
	# aiming around does not switch locomotion
	for d in [Vector2(-1.0, -0.3), Vector2(0, -1), Vector2(1.0, -0.3)]:
		_player.aim_dir = _player.clamp_aim_direction(d.normalized())
		_player._update_facing(0.1)
		await _frames(2)
		_check(_rig3d.get_active_anim() == "idle", "aiming_does_not_trigger_run", str(d))
	# cast hook
	_player.aim_dir = Vector2(0.0, -1.0)
	_player.nova_cd = 0.0
	var cast_ok: bool = _player.cast_nova()
	_check(cast_ok and _rig3d.get_override_anim() == "cast" and _rig3d.get_active_anim() == "cast", "cast_nova_triggers_3d_cast", _rig3d.get_override_anim())
	await _wait(1.0)
	_check(_rig3d.get_override_anim() == "" and _rig3d.get_active_anim() == "idle", "cast_hook_returns_to_idle")
	# hit hook
	_player.invuln = 0.0
	_player.hp = _player.max_hp
	var applied: float = _player.apply_damage(1.0)
	_check(applied > 0.0 and _rig3d.get_override_anim() == "hit" and _rig3d.get_active_anim() == "hit", "damage_triggers_3d_hit", _rig3d.get_override_anim())
	await _wait(0.62)
	_check(_rig3d.get_override_anim() == "" and _rig3d.get_active_anim() == "idle", "hit_hook_returns_to_idle")
	# death hides the model + orb light; fresh run restores
	_player.play_death()
	_check(not _player.alive and not _rig3d.visible and not _rig3d.is_active(), "death_hides_vesper3d")
	_check(_rig3d.get_orb_light() != null and not _rig3d.get_orb_light().visible, "death_hides_orb_light")
	_fresh("wanderer")
	_check(_player.alive and _rig3d.visible and _rig3d.is_active(), "restart_restores_vesper3d")
	_check(_rig3d.get_orb_light() != null and _rig3d.get_orb_light().visible, "restart_restores_orb_light")
	_check(_rig3d.get_active_anim() == "idle" and _rig3d.get_override_anim() == "", "restart_resets_anim")
	# F6: new 3D <-> 2D v2
	_check(not _player.cutout_2d_enabled, "f6_default_is_3d")
	_combat.handle_debug_action("cutout_toggle")
	_check(_player.cutout_2d_enabled and _player.get_cutout_sprite().visible, "f6_toggles_to_2d_v2")
	_check(not _rig3d.visible and not _rig3d.is_active(), "f6_hides_vesper3d")
	_check(not _rig3d.get_orb_light().visible, "f6_hides_3d_orb_light")
	_check(_near(_player._vesper_group.position.y, -1000.0, 0.01), "f6_keeps_legacy_3d_parked")
	_combat.handle_debug_action("cutout_toggle")
	_check(not _player.cutout_2d_enabled and _rig3d.visible and _rig3d.is_active(), "f6_toggles_back_to_3d")
	_check(not _player.get_cutout_sprite().visible, "f6_hides_2d_sprite")
	_check(_rig3d.get_active_anim() == "idle", "f6_restores_3d_idle")
	# other characters hide the 3D model; switching back restores it
	_fresh("rapidist")
	_check(_player.get_model_id() == "orbwarden" and not _rig3d.visible and not _rig3d.is_active(), "rapidist_hides_vesper3d")
	_check(_player._legacy_group.visible and _player._legacy_group.get_child_count() > 5, "rapidist_uses_legacy_orbwarden")
	_fresh("piercer")
	_check(not _rig3d.visible and _player._legacy_group.visible, "piercer_hides_vesper3d")
	_fresh("wanderer")
	_check(_rig3d.visible and _rig3d.is_active() and not _player.cutout_2d_enabled, "wanderer_restores_vesper3d")
	_check(_player.get_cutout_rig() != null and bool(_player.get_cutout_rig().rig_ready), "cutout_v2_rig_still_available")


# ===========================================================================
# 6. Web LOD variant
# ===========================================================================
func _test_web_lod_variant() -> void:
	var m = Model.new()
	m.force_lod = "web"
	m.position = Vector3(40.0, 0.0, 0.0)
	root.add_child(m)
	await _frames(4)
	_check(bool(m.model_ready), "web_lod_model_ready", m.load_error)
	_check(bool(m.use_web_lod) and m.model_path == WEB_PATH, "web_lod_uses_web_glb", m.model_path)
	var web_tris: int = int(_stats.get("web", {}).get("tris", 23454))
	_check(int(m.tri_count) == web_tris, "web_lod_tris_match_stats", "%d vs %d" % [m.tri_count, web_tris])
	_check(int(m.tri_count) < int(_rig3d.tri_count) * 0.4, "web_lod_much_lighter_than_hd", "%d vs %d" % [m.tri_count, _rig3d.tri_count])
	_check(int(m.get_bone_count()) == 43, "web_lod_same_43_bone_skeleton", str(m.get_bone_count()))
	for cn in ["idle", "run", "cast", "hit"]:
		_check(m.get_clip_names().has(cn), "web_lod_has_clip_" + cn)
	_check(int(m.get_materials().size()) == 11, "web_lod_has_cel_materials")
	_check(m.get_orb_light() != null, "web_lod_has_orb_fx")
	m.set_motion(true, 0.5)
	_check(m.get_active_anim() == "run", "web_lod_switches_to_run")
	m.play_cast()
	_check(m.get_override_anim() == "cast", "web_lod_cast_override")
	m.queue_free()
	await _frames(3)


# ===========================================================================
# 7. Gameplay values / debug wiring untouched
# ===========================================================================
func _test_gameplay_values_preserved() -> void:
	_fresh("wanderer")
	_check(_near(_player.max_hp, 100.0, 0.01), "vesper_max_hp_100", str(_player.max_hp))
	_check(_near(_player.catch_radius, 1.32, 0.001), "vesper_catch_radius_1_32", str(_player.catch_radius))
	_check(_near(_player.NOVA_COOLDOWN, 7.0, 0.001) and _near(_player.NOVA_DAMAGE, 26.0, 0.001) and _near(_player.NOVA_RADIUS, 4.8, 0.001), "nova_stats_unchanged")
	var clamp_d: Vector2 = _player.clamp_aim_direction(Vector2(-10.0, -1.0))
	var ang: float = rad_to_deg(atan2(clamp_d.x, -clamp_d.y))
	_check(absf(ang) <= float(Data.AIM_MAX_ANGLE_DEG) + 0.01 and _near(absf(ang), float(Data.AIM_MAX_ANGLE_DEG), 0.05), "aim_clamp_still_72deg", str(ang))
	_check(_hud._debug_action_for_key(KEY_F1) == "debug_level_up" and _hud._debug_action_for_key(KEY_F5) == "debug_boss" and _hud._debug_action_for_key(KEY_F6) == "cutout_toggle", "debug_keys_f1_f5_f6")
	_check(_hud._debug_action_for_key(KEY_F7) == "layout_toggle" and _hud._debug_action_for_key(KEY_F9) == "scroll_debug_overlay", "debug_keys_f7_f9")
	_check(CombatInput.ACTIONS.has("debug_cutout_2d") and CombatInput.ACTIONS["debug_cutout_2d"].has(KEY_F6), "combat_input_f6_action_kept")
	_check(_player.get_model_id() == "vesper", "wanderer_still_vesper_model")
