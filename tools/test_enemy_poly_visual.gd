extends SceneTree
## Gate test for the pure-Polygon2D enemy visual (EnemyPolyVisual wired into enemy.gd):
## - no external sprites: Sprite3D shows a ViewportTexture; ModelPivot/MonsterSprite invariants kept
## - layered named parts exist (ShadowBase, Cloak, TailL/R, LegL/R, Torso, ArmL/R, ShoulderL/R, Head, Eyes, Weapon, Grip)
## - many custom multi-vertex polygons (>= 30 with >= 8 verts, max verts >= 16), outline polygons present
## - custom shaders: enemy_poly (flash/top light) + enemy_poly_glow (intensity)
## - procedural animation changes cloak / weapon / breathing / eyes blink; windup raises weapon; hit flash
## - palettes differ per kind; boss viewport 768; pool/reactivate toggles viewport; boss phase accent
## Usage: godot --headless --path . --script res://tools/test_enemy_poly_visual.gd

const Data = preload("res://scripts/combat/combat_data.gd")

var _scene
var _combat
var _hud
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


func _spawn(kind: String, opts: Dictionary = {}) -> Node:
	var e = _combat._spawn_enemy(kind, 0.0, -6.0, opts)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e._spawn_pulse = 0.0
	return e


func _all_polys(root: Node) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n = stack.pop_back()
		if n is Polygon2D:
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_hud = _combat.hud
	_combat.start_run("wanderer")
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	await _frames(2)

	# 1) spawn default mireling & inspect visual structure
	var e = _spawn("mireling")
	_check(e != null, "spawn_mireling")
	var spr = e.get_node_or_null("ModelPivot/MonsterSprite")
	_check(spr != null and spr is Sprite3D, "monster_sprite_is_sprite3d")
	_check(spr.texture is ViewportTexture, "monster_sprite_uses_viewport_texture")
	_check(spr.billboard == BaseMaterial3D.BILLBOARD_ENABLED and not spr.shaded and spr.double_sided and spr.visible, "sprite_billboard_unshaded_double_sided")
	_check(e.get_node_or_null("ModelPivot/ShapeBody") == null and e.get_node_or_null("HitOutline") == null, "no_legacy_prism_nodes")
	var vp = e.get_node_or_null("PolyViewport")
	_check(vp != null and vp is SubViewport and vp.size == Vector2i(512, 512), "poly_viewport_512")
	_check(vp.transparent_bg and vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "poly_viewport_transparent_always")
	var vis = e.get_node_or_null("PolyViewport/PolyVisual")
	_check(vis != null and vis.has_method("count_polygons"), "poly_visual_node_present")
	var base_node = e.get_node_or_null("BasePolygon")
	_check(base_node != null and base_node.get_parent() == e and e._base_visual != null and e._base_visual.polygon == e.base_polygon_local and e.base_polygon_local.size() == 5, "base_polygon_ground_visual_matches_collision")
	# footprint invariants preserved
	var d = Data.enemy("mireling")
	var fw_exp: float = float(d.footprint_tiles.x) * d.visual_scale * Data.TILE_WIDTH
	_check(_near(float(e._tex_world_w) * 0.85, fw_exp, 0.002), "footprint_world_width_unchanged")
	_check(_near(float(e.hit_half_extents.x), fw_exp * 0.5, 0.002), "hit_half_extents_unchanged")
	_check(_near(float(e.visual_top_y), float(e._tex_world_h) * 0.97, 0.002), "visual_top_y_ratio")
	_check(_near(float(spr.position.y), float(e._tex_world_h) * 0.5 - 0.03 * float(e._tex_world_h), 0.002), "sprite_base_aligned")

	# 2) layered parts & polygon quality
	var part_names := ["Cloak", "ShadowBase", "TailL", "TailR", "LegL", "LegR", "Torso", "ArmL", "ArmR", "ShoulderL", "ShoulderR", "Head", "Eyes", "Weapon", "Grip"]
	for nm in part_names:
		var nd = vis.find_child(nm, true, false)
		_check(nd != null and nd is Node2D, "part_exists_%s" % nm)
	var polys: Array = _all_polys(vis)
	_check(polys.size() >= 100, "many_polygon_layers", str(polys.size()))
	var rich := 0
	var max_v := 0
	var outl := 0
	var rect_like := 0
	for p in polys:
		var v: int = p.polygon.size()
		max_v = maxi(max_v, v)
		if v >= 8:
			rich += 1
		if v == 4:
			# count axis-aligned rectangle polygons (should be none)
			var bb := true
			for i in v:
				var a: Vector2 = p.polygon[i]
				var b: Vector2 = p.polygon[(i + 1) % v]
				if absf(a.x - b.x) > 0.01 and absf(a.y - b.y) > 0.01:
					bb = false
					break
			if bb:
				rect_like += 1
		if str(p.name).ends_with("_Out") or str(p.name) == "Outline":
			outl += 1
	_check(rich >= 30, "rich_multi_vertex_polygons_ge_30", str(rich))
	_check(max_v >= 16, "max_polygon_vertices_ge_16", str(max_v))
	_check(rect_like == 0, "no_axis_aligned_rectangle_polys", str(rect_like))
	_check(outl >= 25, "outline_polygons_present", str(outl))
	# key parts own enough polygons: cloak(>=5), torso(>=8), head(>=8), eyes(>=6), weapon(>=5)
	var part_counts := {"Cloak": 0, "Torso": 0, "Head": 0, "Eyes": 0, "Weapon": 0}
	for p in polys:
		var cur: Node = p
		while cur != null and cur != vis:
			if part_counts.has(str(cur.name)):
				part_counts[str(cur.name)] += 1
				break
			cur = cur.get_parent()
	_check(part_counts["Cloak"] >= 5 and part_counts["Torso"] >= 8 and part_counts["Head"] >= 8 and part_counts["Eyes"] >= 6 and part_counts["Weapon"] >= 5, "key_part_polygon_budgets", str(part_counts))

	# 3) shaders
	var fill_mat: ShaderMaterial = null
	var glow_mat: ShaderMaterial = null
	for p in polys:
		var m = p.material
		if m is ShaderMaterial:
			var sp := str(m.shader.resource_path)
			if sp.ends_with("enemy_poly.gdshader"):
				fill_mat = m
			elif sp.ends_with("enemy_poly_glow.gdshader"):
				glow_mat = m
	_check(fill_mat != null, "fill_shader_enemy_poly")
	_check(glow_mat != null, "glow_shader_enemy_poly_glow")
	if fill_mat != null:
		var has_flash: bool = fill_mat.get_shader_parameter("flash") != null
		var has_top: bool = fill_mat.get_shader_parameter("top_strength") != null
		var has_light_y: bool = fill_mat.get_shader_parameter("light_top_y") != null
		_check(has_flash and has_top and has_light_y, "shader_has_flash_toplight_params")
	if glow_mat != null:
		_check(glow_mat.get_shader_parameter("intensity") != null, "glow_shader_intensity_param")

	# 4) procedural animation
	var cloak = vis.find_child("Cloak", true, false)
	var torso = vis.find_child("Torso", true, false)
	var head = vis.find_child("Head", true, false)
	var eyes = vis.find_child("Eyes", true, false)
	var weapon = vis.find_child("Weapon", true, false)
	var tail_l = vis.find_child("TailL", true, false)
	vis.reset_state()
	vis.update_anim(0.30, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
	var c0: float = cloak.rotation_degrees
	var w0: float = weapon.rotation_degrees
	var t0y: float = torso.scale.y
	var tl0: float = tail_l.rotation_degrees
	var e0y: float = eyes.scale.y
	vis.update_anim(1.60, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
	_check(absf(cloak.rotation_degrees - c0) > 1.0, "cloak_sways", "%.2f -> %.2f" % [c0, cloak.rotation_degrees])
	_check(absf(tail_l.rotation_degrees - tl0) > 1.0, "cloak_tail_sways", "%.2f -> %.2f" % [tl0, tail_l.rotation_degrees])
	vis.update_anim(1.80, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
	_check(absf(torso.scale.y - t0y) > 0.02, "breathing_changes_torso_scale", "%.4f -> %.4f" % [t0y, torso.scale.y])
	vis.update_anim(0.95, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
	_check(absf(weapon.rotation_degrees - w0) > 0.5, "weapon_idle_sways", "%.2f -> %.2f" % [w0, weapon.rotation_degrees])
	# blink: cyc = fmod(t + 1.1, 3.7); at t=2.45 cyc=3.55 -> eyes squashed
	vis.update_anim(2.45, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
	_check(eyes.scale.y < 0.5, "eyes_blink", "%.2f (from %.2f)" % [eyes.scale.y, e0y])
	vis.update_anim(0.42, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
	_check(eyes.scale.y > 0.9, "eyes_open_again", str(eyes.scale.y))
	# moving animation faster/different
	vis.update_anim(0.55, 1.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
	var w_move: float = weapon.rotation_degrees
	vis.update_anim(0.95, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
	_check(absf(weapon.rotation_degrees - w_move) > 1.0, "moving_vs_idle_weapon_diff")
	# windup raises weapon (more negative rotation)
	vis.reset_state()
	vis.update_anim(0.42, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
	var w_idle: float = weapon.rotation_degrees
	vis.update_anim(0.42, 0.0, 1.0, 0.85, 0.0, 0.0, 1.0, false)
	_check(weapon.rotation_degrees < w_idle - 6.0, "windup_raises_weapon", "%.2f vs %.2f" % [w_idle, weapon.rotation_degrees])

	# 5) hit flash through enemy.gd hooks
	_check(float(fill_mat.get_shader_parameter("flash")) <= 0.01, "flash_idle_zero")
	e.take_damage(1.0)
	_check(e.hit_flash_left > 0.0, "take_damage_starts_flash")
	await _frames(1)
	# drive _update_visual manually with full flash timer
	e.hit_flash_left = 0.06
	e._update_visual(0.0, 0.0, 1.0, false)
	var fl: float = float(fill_mat.get_shader_parameter("flash"))
	_check(fl > 0.7, "hit_flash_shader_param_high", str(fl))
	e._clear_flash()
	_check(float(fill_mat.get_shader_parameter("flash")) <= 0.01, "clear_flash_resets_shader")

	# 6) palette variations & boss viewport
	var e_sk = _spawn("skitter")
	var vis_sk = e_sk.get_node("PolyViewport/PolyVisual")
	_check(vis_sk.palette["metal_mid"] != vis.palette["metal_mid"] and vis_sk.palette["cloth_dark"] != vis.palette["cloth_dark"], "palette_differs_per_kind")
	var gm = _spawn("gravemaw")
	var vp_gm = gm.get_node("PolyViewport")
	_check(vp_gm.size == Vector2i(768, 768), "boss_viewport_768", str(vp_gm.size))
	var vis_gm = gm.get_node("PolyViewport/PolyVisual")
	_check(vis_gm.palette["metal_mid"] != vis.palette["metal_mid"], "boss_palette_distinct")
	# boss phase accent override
	gm._apply_boss_phase_visual({"core_color": Color("#ff22aa")})
	_check(vis_gm._accent.is_equal_approx(Color("#ff22aa")), "boss_phase_accent_updates_glow", str(vis_gm._accent))

	# 7) pool / reactivate viewport update
	e.prepare_for_pool()
	_check(vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "pool_disables_viewport_update")
	e.reactivate("mireling", _combat)
	_check(vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS and e.get_node_or_null("PolyViewport/PolyVisual") != null, "reactivate_reenables_viewport_and_visual")

	# 8) all kinds instantiate
	for k in ["mireling", "skitter", "brute", "thorncast", "gloamjelly", "motejelly", "sporevent", "sporeling", "gravemaw"]:
		var ek = _spawn(str(k))
		var ok := ek != null and ek.get_node_or_null("PolyViewport/PolyVisual") != null and ek.get_node_or_null("ModelPivot/MonsterSprite") != null
		_check(ok, "kind_instantiate_%s" % str(k))

	_combat.get_tree().paused = false
	_hud._release_all_joysticks()
	_combat.queue_free()
	await _frames(2)
	print("ENEMY_POLY_TEST_DONE pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
