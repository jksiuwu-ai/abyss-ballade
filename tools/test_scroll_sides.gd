extends SceneTree
## Scroll-mode side scenery acceptance test: pooled layout intact, decorative meshes stay
## outside the playable lane, far parallax layer wraps, no fake collision is introduced.

var _pass: int = 0
var _fail: int = 0
var _scene
var _combat
var _arena


func _initialize() -> void:
	_run()


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("PASS ", label, (" | " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("FAIL ", label, (" | " + detail) if detail != "" else "")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _node_min_abs_x(node: Node3D) -> float:
	var worst: float = 999.0
	var stack: Array = [node]
	while not stack.is_empty():
		var cur = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var aabb: AABB = mi.get_aabb()
			var xf: Transform3D = _arena._scroll_root.global_transform.affine_inverse() * mi.global_transform
			for i in 8:
				var corner: Vector3 = aabb.position + Vector3(aabb.size.x * float(i & 1), aabb.size.y * float((i >> 1) & 1), aabb.size.z * float((i >> 2) & 1))
				var p: Vector3 = xf * corner
				worst = minf(worst, absf(p.x))
		for ch in cur.get_children():
			stack.append(ch)
	return worst


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(2)
	_combat = _scene
	_arena = _combat.arena
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	await _frames(3)

	_check(_arena.is_scroll_layout() and _arena._scroll_tiles.size() == 7, "scroll_mode_uses_7_tile_pool")
	_check(_arena._scroll_bg_tiles.size() == 7, "existing_near_parallax_layer_kept_7")
	_check(_arena._scroll_far_tiles.size() == 7, "new_far_parallax_layer_has_7_tiles")
	_check(_arena.SCROLL_SIDE_VARIANTS == 7, "seven_side_scenery_variants")
	_check(_arena.SCROLL_APRON_X1 == _arena.SCROLL_INNER_SHELF_X0 and _arena.SCROLL_INNER_SHELF_X1 == _arena.SCROLL_OUTER_SHELF_X0 and _arena.SCROLL_INNER_SHELF_TOP > 1.0 and _arena.SCROLL_OUTER_SHELF_TOP > _arena.SCROLL_INNER_SHELF_TOP, "clean_support_bands_apron_inner_outer_shelf")

	_check(_arena._scroll_left_pivots.size() == 7 and _arena._scroll_right_pivots.size() == 7, "each_tile_has_left_and_right_side_pivots")
	var lane_rune_clear: bool = true
	for tile in _arena._scroll_tiles:
		for batch_path in ["ScrollSide_L/SideBatch_L", "ScrollSide_R/SideBatch_R"]:
			var b = tile.get_node_or_null(batch_path)
			if b != null and b is MeshInstance3D:
				var bb: AABB = b.get_aabb()
				# Merged batch AABB must stay beyond the apron/cliff boundary, not in the lane.
				if bb.position.x > -7.0 and bb.position.x < 0.0:
					lane_rune_clear = false
	_check(lane_rune_clear, "merged_batches_never_cross_toward_center_lane")

	var batch_ok: bool = true
	var batch_count: int = 0
	var batch_names: Dictionary = {}
	for tile in _arena._scroll_tiles:
		for batch_path in ["ScrollSide_L/SideBatch_L", "ScrollSide_R/SideBatch_R"]:
			var b = tile.get_node_or_null(batch_path)
			if b == null or not (b is MeshInstance3D) or b.mesh == null or b.mesh.get_surface_count() == 0:
				batch_ok = false
			else:
				batch_count += 1
				batch_names[str(b.name)] = true
	_check(batch_ok and batch_count == 14, "one_merged_static_batch_per_flank_per_tile", "count=%d" % batch_count)

	# Decorative side nodes must stay outside the playable lane. Some old apron props
	# (banner arms/cloths) overhang the curb above head height, so they only need to stay
	# beyond the ?6.6 playable half-width; merged batches + far scenery clear the cliff foot.
	var prefixes: Array = ["SideBatch_", "SideCrystal", "Banner", "Lantern", "FarSilhouettes", "FarBeacon"]
	var min_x: float = 999.0
	var min_node: String = ""
	var min_cliff_x: float = 999.0
	var min_cliff_node: String = ""
	var checked: int = 0
	for tile in _arena._scroll_tiles:
		for ch in tile.find_children("*", "", true, false):
			var nm: String = str(ch.name)
			var is_decor: bool = false
			for px in prefixes:
				if nm.begins_with(str(px)):
					is_decor = true
					break
			if not is_decor:
				continue
			if ch is Node3D:
				var mx: float = _node_min_abs_x(ch as Node3D)
				checked += 1
				if mx < min_x:
					min_x = mx
					min_node = nm
				if nm.begins_with("SideBatch_") and mx < min_cliff_x:
					min_cliff_x = mx
					min_cliff_node = nm
	for far in _arena._scroll_far_tiles:
		var fx: float = _node_min_abs_x(far)
		checked += 1
		if fx < min_x:
			min_x = fx
			min_node = str(far.name)
		if fx < min_cliff_x:
			min_cliff_x = fx
			min_cliff_node = str(far.name)
	_check(checked > 20 and min_x >= 6.6, "all_side_scenery_outside_playable_lane", "checked=%d min_abs_x=%.3f node=%s" % [checked, min_x, min_node])
	_check(checked > 20 and min_cliff_x >= 7.15, "merged_side_batches_and_far_layer_beyond_inner_cliff_foot", "min_abs_x=%.3f node=%s" % [min_cliff_x, min_cliff_node])

	var collisions: Array = _arena._scroll_root.find_children("*", "CollisionObject3D", true, false)
	_check(collisions.is_empty(), "side_scenery_adds_no_physics_collision")
	_check(_arena._scroll_root.find_child("FogCurtain", true, false) == null, "no_fog_curtain_added")
	var wall_root = _arena._scroll_root.get_node_or_null("ScrollEnergyWall")
	_check(wall_root != null and wall_root.get_child_count() == 0, "top_boundary_marker_still_has_no_visuals")

	# Verify far layer wraps continuously over 60 seconds of forward scroll.
	var prev_far: Array = []
	for far in _arena._scroll_far_tiles:
		prev_far.append(float(far.position.z))
	var far_ok: bool = true
	var far_span_ok: bool = true
	for step in 3600:
		_arena.advance_scroll(0.11, 0.0)
		if step % 60 == 0:
			for far in _arena._scroll_far_tiles:
				var fz: float = float(far.position.z)
				if fz > 12.001 or fz < 12.0 - _arena.SCROLL_POOL_SPAN - 0.001:
					far_span_ok = false
	_check(far_span_ok and _arena._scroll_far_tiles.size() == 7, "far_layer_stays_inside_64_4u_wrap_ring")

	# Animated pieces exist and are registered for motion.
	var lantern_nodes: Array = []
	var banner_nodes: Array = []
	for sp in _arena._spin_nodes:
		if str(sp.get("type", "")) == "lantern":
			lantern_nodes.append(sp)
		elif str(sp.get("type", "")) == "banner":
			banner_nodes.append(sp)
	_check(lantern_nodes.size() >= 2 and banner_nodes.size() >= 10, "lanterns_and_banners_registered_for_sway", "lanterns=%d banners=%d" % [lantern_nodes.size(), banner_nodes.size()])
	_check(_arena._scroll_dust_nodes.size() == 4, "four_side_only_mote_emitters_built")

	print("SCROLL_SIDES_RESULT pass=%d fail=%d" % [_pass, _fail])
	_combat.queue_free()
	await _frames(1)
	quit(1 if _fail > 0 else 0)
