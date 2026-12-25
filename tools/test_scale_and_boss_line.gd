extends SceneTree
## Gate test for:
## - Enemy movement speed -50% (global ENEMY_SPEED_SCALE; includes final-boss push movement)
## - All 3D scene polygons +50% vs previous baseline (scroll arena and fixed arena ArrayMesh tris)
## - All procedural pixel-art textures +50% linear resolution (pixel count x2.25) + 3D render scale 1.5
## - Final-boss glowing pressure line removed (invisible marker only, zero render nodes)
## Usage: godot --headless --path . --script res://tools/test_scale_and_boss_line.gd

const Data = preload("res://scripts/combat/combat_data.gd")
const EnemyDefinition = preload("res://scripts/combat/enemy_definition.gd")
const EnemyScript = preload("res://scripts/combat/enemy.gd")
const PixelArt = preload("res://scripts/combat/pixel_art.gd")

# Previous (pre-+50%) ArrayMesh triangle baselines measured by tools/_tri_audit at commit 9dc064d.
const BASELINE_SCROLL_VISIBLE_TRIS := 87142
const BASELINE_FIXED_TRIS := 6504
# Procedural pixel textures still generated in code (UI / gameplay readability sprites).
# VFX ids (glow_soft / spark / crack / flame / smoke / flare / star / magic) now resolve to the
# CC0 Kenney Particle Pack sprites (res://assets/cc0/vfx/kenney/) - verified below.
const EXPECT_TEX_SIZES := {
	"floor": Vector2i(48, 48), "floor_center": Vector2i(48, 48), "rock": Vector2i(48, 48),
	"stone": Vector2i(24, 24), "speckle": Vector2i(24, 24), "speckle_dark": Vector2i(24, 24),
	"ring": Vector2i(96, 96), "shadow": Vector2i(48, 48), "orb_amber": Vector2i(24, 24),
	"banner": Vector2i(24, 36),
}
const CC0_VFX_ALIASES := ["glow_soft", "spark", "flame", "crack"]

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
		print("PASS ", label, (" | " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("FAIL ", label, (" | " + detail) if detail != "" else "")


func _near(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) <= eps


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _mesh_tris(mesh: Mesh) -> int:
	if mesh is ArrayMesh:
		var am := mesh as ArrayMesh
		var total := 0
		for s in am.get_surface_count():
			var arr := am.surface_get_arrays(s)
			if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				total += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		return total
	return 0


func _count_tree(n: Node) -> Dictionary:
	var tris := 0
	var meshes := 0
	var stack: Array = [n]
	while not stack.is_empty():
		var cur = stack.pop_back()
		if cur is MeshInstance3D:
			meshes += 1
			tris += _mesh_tris((cur as MeshInstance3D).mesh)
		for c in cur.get_children():
			stack.append(c)
	return {"tris": tris, "meshes": meshes}


func _test_speed() -> void:
	_check(_near(float(EnemyScript.ENEMY_SPEED_SCALE), 0.40, 0.0001), "enemy_speed_scale_is_0_40", str(EnemyScript.ENEMY_SPEED_SCALE))
	var kinds := ["mireling", "skitter", "brute", "thorncast", "gloamjelly", "motejelly", "sporevent", "sporeling", "gravemaw", "bog_tyrant", "thorn_oracle"]
	var all_ok := true
	var detail := ""
	for k in kinds:
		var kind: String = str(k)
		var opts: Dictionary = {"with_fx": false}
		if kind == "bog_tyrant" or kind == "thorn_oracle":
			opts["custom_def"] = Data.miniboss_def(kind)
			opts["stage_boss"] = true
		var e = _combat._spawn_enemy(kind, 0.0, -5.0, opts)
		var d: EnemyDefinition = e.definition
		var expect: float = float(d.speed) * 0.40
		if not _near(float(e.speed), expect, 0.002):
			all_ok = false
			detail += "%s %.3f!=%.3f; " % [kind, float(e.speed), expect]
		_combat.enemies.erase(e)
		e.queue_free()
	_check(all_ok, "all_enemy_kinds_speed_is_40pct_of_definition", detail)
	# Speed multipliers stack on top of the 0.40 global scale; raw definition data is untouched.
	var e2 = _combat._spawn_enemy("mireling", 0.0, -5.0, {"with_fx": false, "speed_mult": 1.5})
	_check(_near(float(e2.speed), 1.12 * 1.5 * 0.40, 0.002), "speed_multiplier_stacks_after_global_scale", str(e2.speed))
	_check(_near(float(Data.enemy("mireling").speed), 1.12, 0.001), "raw_definition_speed_data_unchanged", str(Data.enemy("mireling").speed))
	_combat.enemies.erase(e2)
	e2.queue_free()
	# Player / projectile and raw boss tuning remain untouched; runtime boss movement is scaled.
	_check(_near(float(_combat.player.max_hp), 100.0, 0.01) and _near(float(_combat.player.catch_radius), 1.32, 0.001), "player_gameplay_untouched")
	_check(_near(float(Data.RUN_TUNING.get("boss_push_speed", 0.0)), 0.44, 0.001) and _near(float(Data.RUN_TUNING.get("boss_track_speed", 0.0)), 0.32, 0.001), "boss_pressure_front_speed_unchanged")
	_check(_near(float(Data.ball("small").size), 0.33, 0.001) and _near(float(Data.BASE_BALL_SPEED), 11.2, 0.001), "projectile_definition_and_speed_unchanged")


func _test_polygons() -> void:
	var arena = _combat.arena
	_combat.set_layout_mode("scroll")
	# Fixed arena (hidden under scroll layout) measured from its own root.
	var fixed_stats: Dictionary = _count_tree(arena._fixed_root)
	var fixed_ratio: float = float(fixed_stats.tris) / float(BASELINE_FIXED_TRIS)
	_check(float(fixed_stats.tris) >= int(BASELINE_FIXED_TRIS * 3 / 2), "fixed_arena_polygons_at_least_plus_50pct", "tris=%d baseline=%d ratio=%.2f" % [int(fixed_stats.tris), BASELINE_FIXED_TRIS, fixed_ratio])
	var all_stats: Dictionary = _count_tree(_combat.get_node("Arena"))
	var scroll_visible: int = int(all_stats.tris) - int(fixed_stats.tris)
	var scroll_ratio: float = float(scroll_visible) / float(BASELINE_SCROLL_VISIBLE_TRIS)
	_check(scroll_visible >= int(BASELINE_SCROLL_VISIBLE_TRIS * 3 / 2), "scroll_arena_polygons_at_least_plus_50pct", "tris=%d baseline=%d ratio=%.2f" % [scroll_visible, BASELINE_SCROLL_VISIBLE_TRIS, scroll_ratio])
	_check(arena._scroll_tiles.size() == 7 and arena._scroll_left_pivots.size() == 7 and arena._scroll_right_pivots.size() == 7 and arena._scroll_far_tiles.size() == 7 and arena._scroll_bg_tiles.size() == 7, "tile_pool_counts_unchanged")
	# Geometry stays batched: same MeshInstance count as before detail boost (1245 in scroll scene).
	_check(int(all_stats.meshes) <= 1300, "scene_mesh_instance_count_not_inflated", str(int(all_stats.meshes)))
	var gate_stats: Dictionary = _count_tree(arena._scroll_gate_root)
	_check(int(gate_stats.tris) >= int(1540 * 3 / 2), "gate_seal_polygons_at_least_plus_50pct", str(int(gate_stats.tris)))


func _test_pixels() -> void:
	var ok := true
	var detail := ""
	for nm in EXPECT_TEX_SIZES.keys():
		var t: Texture2D = PixelArt.tex(str(nm))
		var exp: Vector2i = EXPECT_TEX_SIZES[nm]
		if t == null or t.get_width() != exp.x or t.get_height() != exp.y:
			ok = false
			detail += "%s=%dx%d(want %dx%d); " % [str(nm), (t.get_width() if t != null else 0), (t.get_height() if t != null else 0), exp.x, exp.y]
	_check(ok, "procedural_textures_resolution_x1_5_linear", detail)
	# CC0-first: VFX aliases resolve to the 512px CC0 Kenney sprites (real assets, not procedural).
	var vfx_ok := true
	var vfx_detail := ""
	for nm2 in CC0_VFX_ALIASES:
		var tv: Texture2D = PixelArt.tex(str(nm2))
		if tv == null or not tv.resource_path.begins_with("res://assets/cc0/vfx/kenney/") or tv.get_width() != 512 or tv.get_height() != 512:
			vfx_ok = false
			vfx_detail += "%s=%s(%dx%d); " % [str(nm2), (tv.resource_path if tv != null else "null"), (tv.get_width() if tv != null else 0), (tv.get_height() if tv != null else 0)]
	_check(vfx_ok, "vfx_textures_use_cc0_kenney_pack_512", vfx_detail)
	_check(PixelArt.tex("__placeholder_probe__").get_width() == 12 and PixelArt.tex("__placeholder_probe__").get_height() == 12, "placeholder_texture_12x12")
	var scale_setting: float = float(ProjectSettings.get_setting("rendering/scaling_3d/scale"))
	_check(_near(scale_setting, 1.5, 0.0001) and _near(float(root.scaling_3d_scale), 1.5, 0.0001), "3d_render_scaling_1_5_linear_pixels_x2_25", "setting=%.2f root=%.2f" % [scale_setting, float(root.scaling_3d_scale)])
	_check(int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 1280 and int(ProjectSettings.get_setting("display/window/size/viewport_height")) == 720, "canvas_resolution_unchanged_1280x720")


func _test_boss_pressure_line_removed() -> void:
	var pl = _combat._pressure_line
	_check(pl != null and pl.name == "PressureFront", "pressure_front_marker_exists")
	_check(pl != null and pl.find_children("*", "MeshInstance3D", true, false).is_empty(), "pressure_front_has_no_glowing_mesh_children")
	_check(_combat.find_child("PressureCore", true, false) == null and _combat.find_child("PressureGlow", true, false) == null, "no_pressure_core_or_glow_nodes_anywhere")
	_check(_combat.get("_pressure_core_mat") == null and _combat.get("_pressure_glow_mat") == null, "no_pressure_line_materials_allocated")
	# Calling the public API (StageDirector) still tracks state invisibly, without spawning any render node.
	_combat.set_pressure_line(true, -4.5, 0.6, 6.6)
	_check(pl.visible and _near(float(pl.position.z), -4.5, 0.001) and pl.find_children("*", "MeshInstance3D", true, false).is_empty(), "pressure_line_api_keeps_invisible_state_only")
	_combat.set_pressure_line(false, 0.0, 0.0, 6.6)
	_check(not pl.visible and pl.get_child_count() == 0, "pressure_line_hides_without_children")
	# Invisible marker must not contribute visible geometry to the effects root.
	var effects = _combat.get_node("Effects")
	var before: int = _count_tree(effects).meshes
	_combat.set_pressure_line(true, -4.5, 0.6, 6.6)
	var after: int = _count_tree(effects).meshes
	_combat.set_pressure_line(false, 0.0, 0.0, 6.6)
	_check(before == after, "pressure_front_adds_zero_meshes_to_effects", "%d -> %d" % [before, after])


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
	_test_speed()
	_test_polygons()
	_test_pixels()
	_test_boss_pressure_line_removed()
	_combat.queue_free()
	await _frames(2)
	print("SCALE_BOSS_LINE_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
