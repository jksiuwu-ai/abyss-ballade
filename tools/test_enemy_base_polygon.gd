extends SceneTree
## Gate test for per-kind convex polygon enemy bases (visual + ball bounce + aim preview):
## - HitShape: new convex shapes (trapezoid/kite/pentagon/heptagon/nonagon/decagon) bbox, CCW,
##   convexity, circle contact + swept-circle contact on every edge
## - Data: every enemy kind has a unique base shape/size fitting inside its footprint
## - Runtime: BasePolygon meshes match base_polygon_local, flash/windup/accent/pool/death state
## - Physics: real balls bounce off every edge normal of every kind (single hit, no stick),
##   high-speed ball does not tunnel, old footprint corner no longer bounces
## - Aim preview: dotted line reflects off enemy base facets and ignores dead enemies
## Usage: godot --headless --path . --script res://tools/test_enemy_base_polygon.gd

const Data = preload("res://scripts/combat/combat_data.gd")
const HitShape = preload("res://scripts/combat/hit_shape.gd")
const EnemyDefinition = preload("res://scripts/combat/enemy_definition.gd")

const POLY_SHAPES := {
	"rect": 4, "triangle": 3, "diamond": 4, "trapezoid": 4, "kite": 4,
	"pentagon": 5, "hexagon": 6, "heptagon": 7, "octagon": 8, "nonagon": 9, "decagon": 10,
}
const KINDS := [
	"mireling", "skitter", "brute", "thorncast", "gloamjelly", "motejelly",
	"sporevent", "sporeling", "gravemaw", "bog_tyrant", "thorn_oracle",
]
const EXPECT_SHAPE := {
	"mireling": "pentagon", "skitter": "triangle", "brute": "octagon", "thorncast": "diamond",
	"gloamjelly": "heptagon", "motejelly": "trapezoid", "sporevent": "nonagon",
	"sporeling": "hexagon", "gravemaw": "decagon", "bog_tyrant": "rect", "thorn_oracle": "kite",
}

var _scene
var _combat
var _bm
var _sm
var _pass: int = 0
var _fail: int = 0
var _events: Array = []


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


func _event_recorder(id: String, payload: Dictionary) -> void:
	_events.append({"id": id, "payload": payload})


func _named(id: String) -> Array:
	var out: Array = []
	for ev in _events:
		if str(ev.id) == id:
			out.append(ev)
	return out


func _def(kind: String) -> EnemyDefinition:
	if kind == "bog_tyrant" or kind == "thorn_oracle":
		return EnemyDefinition.from_dict(Data.miniboss_def(kind))
	return Data.enemy(kind)


func _spawn_opts(kind: String) -> Dictionary:
	var o: Dictionary = {"with_fx": false}
	if kind == "bog_tyrant" or kind == "thorn_oracle":
		o["custom_def"] = Data.miniboss_def(kind)
		o["stage_boss"] = true
	return o


func _spawn_static(kind: String, x: float, z: float, extra_opts: Dictionary = {}) -> Node3D:
	var o: Dictionary = _spawn_opts(kind)
	for k in extra_opts.keys():
		o[k] = extra_opts[k]
	var e = _combat._spawn_enemy(kind, x, z, o)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e._spawn_pulse = 0.0
		e.hit_flash_left = 0.0
		e.windup_left = 0.0
		e._update_visual(0.0, 0.0, 1.0, false)
	return e


func _clear_field() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null
	if _bm != null:
		_bm.enabled = false
		_bm.clear_active()
	if _sm != null:
		_sm.purge_obstacles(false)


func _launch(origin: Vector2, dir: Vector2) -> Dictionary:
	var rt: Dictionary = _bm._spawn_ball("temp", Data.ball("small"), null, {"state": "ready"}, 0, dir, origin)
	var b = rt.get("node", null)
	if b != null:
		b.set_physics_process(false)
	return rt


func _is_convex_ccw(poly: PackedVector2Array) -> bool:
	var n: int = poly.size()
	for i in n:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		var c: Vector2 = poly[(i + 2) % n]
		var cross: float = (b - a).cross(c - b)
		if cross <= 0.00001:
			return false
	return true


func _unique_normals(poly: PackedVector2Array) -> int:
	var seen := {}
	for n in HitShape.edge_normals(poly):
		seen[Vector2(snappedf(n.x, 0.001), snappedf(n.y, 0.001))] = true
	return seen.size()


func _test_shape_geometry() -> void:
	var labels := {}
	var normal_signatures := {}
	var total_edges: int = 0
	var geom_ok: bool = true
	var geom_detail: String = ""
	var contact_ok: bool = true
	var contact_detail: String = ""
	var sweep_ok: bool = true
	var sweep_detail: String = ""
	var convex_ok: bool = true
	for shape in POLY_SHAPES.keys():
		var sh: String = str(shape)
		var expect_v: int = int(POLY_SHAPES[sh])
		var size := Vector2(2.0, 1.2)
		var poly: PackedVector2Array = HitShape.local_polygon(sh, size)
		labels[HitShape.shape_label(sh)] = true
		if poly.size() != expect_v:
			geom_ok = false
			geom_detail += "%s verts=%d; " % [sh, poly.size()]
			continue
		if not _is_convex_ccw(poly):
			convex_ok = false
		if HitShape.signed_area(poly) <= 0.0:
			geom_ok = false
			geom_detail += "%s area=%.3f; " % [sh, HitShape.signed_area(poly)]
		var ext: Vector2 = HitShape.polygon_extents(poly)
		if not (_near(ext.x, 1.0, 0.002) and _near(ext.y, 0.6, 0.004)):
			geom_ok = false
			geom_detail += "%s ext=(%.3f,%.3f); " % [sh, ext.x, ext.y]
		var uniq: int = _unique_normals(poly)
		if uniq != expect_v:
			geom_ok = false
			geom_detail += "%s uniq_n=%d; " % [sh, uniq]
		var minx := 1e9; var maxx := -1e9; var minz := 1e9; var maxz := -1e9
		for p in poly:
			minx = minf(minx, p.x); maxx = maxf(maxx, p.x); minz = minf(minz, p.y); maxz = maxf(maxz, p.y)
		if not (_near(minx + maxx, 0.0, 0.002) and _near(minz + maxz, 0.0, 0.002)):
			geom_ok = false
			geom_detail += "%s not_centred; " % sh
		var normals: PackedVector2Array = HitShape.edge_normals(poly)
		var sig: String = ""
		for nv in normals:
			sig += "%d,%d;" % [int(round(nv.x * 100.0)), int(round(nv.y * 100.0))]
		normal_signatures[sig] = true
		total_edges += expect_v
		# Edge contact, separation, swept contact per edge.
		var r: float = 0.34
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var m: Vector2 = (a + b) * 0.5
			var n: Vector2 = normals[i]
			var hit: Dictionary = HitShape.circle_vs_polygon(m + n * (r - 0.12), r, poly)
			var miss: Dictionary = HitShape.circle_vs_polygon(m + n * (r + 0.10), r, poly)
			if hit.is_empty() or Vector2(hit.get("normal", Vector2.ZERO)).dot(n) < 0.995 or not _near(float(hit.get("penetration", 0.0)), 0.12, 0.012) or not miss.is_empty():
				contact_ok = false
				contact_detail += "%s edge%d hit=%s miss=%s; " % [sh, i, str(hit), str(miss)]
			var sw: Dictionary = HitShape.sweep_circle_vs_polygon(m + n * (r + 1.0), -n, r, poly)
			var sw_miss: Dictionary = HitShape.sweep_circle_vs_polygon(m + n * (r + 1.0) + (b - a).normalized() * 10.0, -n, r, poly)
			var sw0: Dictionary = HitShape.sweep_circle_vs_polygon(m + n * 0.1, -n, r, poly)
			if sw.is_empty() or not _near(float(sw.get("t", -1.0)), 1.0, 0.012) or Vector2(sw.get("normal", Vector2.ZERO)).dot(n) < 0.99 or not sw_miss.is_empty() or sw0.is_empty() or float(sw0.get("t", 99.0)) != 0.0:
				sweep_ok = false
				sweep_detail += "%s edge%d sw=%s miss=%s sw0=%s; " % [sh, i, str(sw), str(sw_miss), str(sw0)]
	_check(geom_ok, "polygon_shapes_bbox_centred_ccw_expected_vertices", geom_detail)
	_check(convex_ok, "all_polygon_shapes_strictly_convex")
	_check(contact_ok, "circle_vs_polygon_contact_and_separation_on_every_edge", contact_detail)
	_check(sweep_ok, "sweep_circle_vs_polygon_entry_normal_on_every_edge", sweep_detail)
	_check(labels.size() == POLY_SHAPES.size() and normal_signatures.size() == POLY_SHAPES.size(), "distinct_shape_labels_and_edge_normal_sets", "labels=%d sigs=%d" % [labels.size(), normal_signatures.size()])
	_check(total_edges == 64, "total_edge_count_all_shapes", str(total_edges))
	_check(HitShape.local_polygon("circle", Vector2(1, 1)).is_empty() and HitShape.normalize_kind("shield") == "pentagon" and HitShape.normalize_kind("dart") == "kite", "aliases_and_circle_empty")
	var flipped := HitShape.ensure_ccw(PackedVector2Array([Vector2(0, 0), Vector2(0, 1), Vector2(1, 0)]))
	_check(HitShape.signed_area(flipped) > 0.0, "ensure_ccw_repairs_clockwise_input")


func _test_data() -> void:
	var shapes := {}
	var shape_ok: bool = true
	var fit_ok: bool = true
	var detail: String = ""
	var fit_detail: String = ""
	for k in KINDS:
		var kind: String = str(k)
		var d: EnemyDefinition = _def(kind)
		if d.base_shape != str(EXPECT_SHAPE[kind]) or d.base_shape == "circle" or not HitShape.SUPPORTED_KINDS.has(d.base_shape) or d.base_size.x <= 0.1 or d.base_size.y <= 0.1:
			shape_ok = false
			detail += "%s=%s/%s; " % [kind, d.base_shape, str(d.base_size)]
		shapes[d.base_shape] = true
		var fp: Vector2 = d.footprint_world()
		if d.base_size.x > fp.x - 0.04 or d.base_size.y > fp.y - 0.04 or d.base_size.x < fp.x * 0.44 or d.base_size.y < fp.y * 0.44:
			fit_ok = false
			fit_detail += "%s base=%s fp=%s; " % [kind, str(d.base_size), str(fp)]
	_check(shape_ok, "every_kind_has_expected_polygon_base_shape", detail)
	_check(shapes.size() == KINDS.size(), "all_eleven_kinds_use_distinct_base_shapes", str(shapes.size()))
	_check(fit_ok, "base_sizes_fit_inside_footprint_and_remain_substantial", fit_detail)


func _stone_base_matches_polygon(base_node: Node3D, poly: PackedVector2Array) -> bool:
	var plate: MeshInstance3D = base_node.get_node_or_null("StonePlate")
	if base_node.get_child_count() != 1 or plate == null or not plate.mesh is ArrayMesh:
		return false
	if plate.mesh.get_surface_count() != 2:
		return false
	for i in plate.mesh.get_surface_count():
		var mat := plate.get_active_material(i) as StandardMaterial3D
		if mat == null or mat.albedo_texture != CC0Materials.tex("rock_051", "albedo"):
			return false
		if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or mat.emission_enabled:
			return false
	var vertices: PackedVector3Array = plate.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
	for i in poly.size():
		var a := Vector3(poly[i].x, 0.065, poly[i].y)
		var next := poly[(i + 1) % poly.size()]
		var b := Vector3(next.x, 0.065, next.y)
		var found := false
		for j in range(0, vertices.size(), 3):
			var triangle := vertices.slice(j, j + 3)
			if triangle.has(a) and triangle.has(b):
				found = true
				break
		if not found:
			return false
	return true


func _test_enemy_visuals() -> void:
	var all_ok: bool = true
	var detail: String = ""
	for k in KINDS:
		var kind: String = str(k)
		_clear_field()
		var e = _spawn_static(kind, 0.0, -5.0)
		var d: EnemyDefinition = _def(kind)
		if e == null:
			all_ok = false
			detail += "%s no_spawn; " % kind
			continue
		var poly: PackedVector2Array = e.base_polygon_local
		var expect_v: int = int(POLY_SHAPES[d.base_shape])
		var ext: Vector2 = HitShape.polygon_extents(poly)
		var ok: bool = poly.size() == expect_v and _is_convex_ccw(poly) and e.base_shape_kind == d.base_shape
		ok = ok and _near(ext.x, d.base_size.x * 0.5, 0.003) and _near(ext.y, d.base_size.y * 0.5, 0.003)
		ok = ok and ext.x <= float(e.hit_half_extents.x) - 0.019 and ext.y <= float(e.hit_half_extents.y) - 0.019
		ok = ok and _near(float(e.hit_half_extents.x), float(d.footprint_tiles.x) * d.visual_scale * Data.TILE_WIDTH * 0.5, 0.002)
		var base_node = e.get_node_or_null("BasePolygon")
		ok = ok and base_node != null and base_node.get_parent() == e
		ok = ok and e._base_visual != null and bool(e._base_visual.built)
		ok = ok and e._base_visual.polygon == poly
		if base_node != null and kind == "brute":
			ok = ok and _stone_base_matches_polygon(base_node, poly)
			base_node.update_visual(0.3, 1.0, 1.0, 0.4)
			ok = ok and base_node.scale == Vector3.ONE
			base_node.reset_state()
		elif base_node != null:
			var needed: Array = ["BaseFill", "BaseInset", "BaseInsetRing", "BaseOutline", "BaseRim", "BasePips"]
			for nm in needed:
				var nd: MeshInstance3D = base_node.get_node_or_null(nm)
				ok = ok and nd != null and nd.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ok = ok and base_node.get_child_count() == 6
			ok = ok and e._base_visual.count_base_meshes() == 6
			var pips_mi: MeshInstance3D = base_node.get_node_or_null("BasePips")
			if pips_mi != null and pips_mi.mesh is ArrayMesh:
				ok = ok and pips_mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() == expect_v * 6
			# BaseFill mesh vertices must be polygon vertices on the base Y plane.
			var fill_mi: MeshInstance3D = base_node.get_node_or_null("BaseFill")
			if fill_mi != null and fill_mi.mesh is ArrayMesh:
				var arr: Array = fill_mi.mesh.surface_get_arrays(0)
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				ok = ok and verts.size() == (expect_v - 2) * 3
				var vset := {}
				for p in poly:
					vset[Vector2(snappedf(p.x, 0.001), snappedf(p.y, 0.001))] = true
				for v in verts:
					if not vset.has(Vector2(snappedf(v.x, 0.001), snappedf(v.z, 0.001))) or not _near(v.y, 0.041, 0.0005):
						ok = false
			var outline_mi: MeshInstance3D = base_node.get_node_or_null("BaseOutline")
			if outline_mi != null and outline_mi.mesh is ArrayMesh:
				ok = ok and outline_mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() == expect_v * 6
		if not ok:
			all_ok = false
			detail += "%s poly_v=%d ext=%s base=%s; " % [kind, poly.size(), str(ext), str(e._base_visual.polygon.size()) if e._base_visual != null else "null"]
	_check(all_ok, "runtime_base_polygon_meshes_match_collision_polygon_vertices", detail)

	# Base state animation: windup/flash/accent/flash clear.
	_clear_field()
	var m = _spawn_static("mireling", 0.0, -5.0)
	var bv = m._base_visual
	var rim: StandardMaterial3D = bv._rim_mat
	var fill: StandardMaterial3D = bv._fill_mat
	bv.reset_state()
	var rim0: Color = rim.albedo_color
	var fill_a0: float = fill.albedo_color.a
	bv.update_visual(0.3, 0.0, 0.0, 1.0)
	var rim_idle: Color = rim.albedo_color
	bv.update_visual(0.3, 1.0, 0.0, 1.0)
	var rim_wind: Color = rim.albedo_color
	_check(rim_wind.a > rim_idle.a + 0.05 and rim_wind.r >= rim_idle.r, "base_rim_brightens_during_windup", "idle=%s wind=%s" % [str(rim_idle), str(rim_wind)])
	bv.set_flash(1.0)
	var rim_flash: Color = rim.albedo_color
	var fill_a_flash: float = fill.albedo_color.a
	var flash_ok: bool = rim_flash.g >= rim_wind.g - 0.001 and rim_flash.b > rim_wind.b + 0.05 and rim_flash.r >= 0.99 and fill_a_flash > fill_a0 + 0.10
	_check(flash_ok, "base_flash_whitens_rim_and_fill", "rim=%s fillA=%.2f->%.2f" % [str(rim_flash), fill_a0, fill_a_flash])
	bv.set_flash(0.0)
	bv.update_visual(0.3, 0.0, 0.0, 1.0)
	_check(not rim.albedo_color.is_equal_approx(rim_flash) and fill.albedo_color.a < fill_a_flash, "base_flash_clears")
	bv.set_accent(Color("#ff22aa"))
	_check(bv.accent_color.is_equal_approx(Color("#ff22aa")) and rim.albedo_color.b > rim.albedo_color.g, "base_accent_updates_rim_color", str(rim.albedo_color))

	# Enemy-level flash hooks update the base too.
	m._apply_boss_phase_visual({"core_color": Color("#22ffaa")})
	_check(bv.accent_color.is_equal_approx(Color("#22ffaa")), "boss_phase_accent_propagates_to_base")
	m._apply_boss_phase_visual({"core_color": Color("#ff22aa")})
	m._clear_flash()
	m.hit_flash_left = 0.06
	m._update_visual(0.0, 0.0, 1.0, false)
	_check(fill.albedo_color.a > fill_a0 + 0.10, "enemy_update_visual_drives_base_flash_from_hit_timer")
	m._clear_flash()
	_check(m._base_visual._flash <= 0.001, "enemy_clear_flash_resets_base_flash")

	# Spawn pop scales base horizontally, reset restores.
	bv.update_visual(0.0, 0.0, 0.0, 0.0)
	var pop_small: float = m._base_visual.scale.x
	bv.update_visual(0.0, 0.0, 0.0, 1.0)
	_check(pop_small < 0.90 and _near(m._base_visual.scale.x, 1.0, 0.001) and _near(m._base_visual.scale.y, 1.0, 0.001), "base_spawn_pop_scales_horizontally_only", "small=%.2f full=%.2f" % [pop_small, m._base_visual.scale.x])

	# Pool lifecycle.
	m.prepare_for_pool()
	_check(m._base_visual._flash <= 0.001 and _near(m._base_visual.scale.x, 1.0, 0.001), "pool_prepare_resets_base_visual")
	m.reactivate("mireling", _combat)
	var m2 = m
	m2.set_process(false)
	var base_after = m2.get_node_or_null("BasePolygon")
	var poly_same: bool = base_after != null and base_after.visible and m2._base_visual.polygon == m2.base_polygon_local
	_check(poly_same, "pool_reactivate_restores_visible_base_matching_polygon")

	# Death hides base immediately.
	m2._die()
	_check(not m2._base_visual.visible, "death_hides_base_immediately")
	_clear_field()


func _test_runtime_bounces() -> void:
	var dt: float = 1.0 / 60.0
	var all_ok: bool = true
	var detail: String = ""
	var total_edges: int = 0
	for k in KINDS:
		var kind: String = str(k)
		_clear_field()
		var e = _spawn_static(kind, 0.0, -5.0, {"hp": 100000.0})
		var center := Vector2(0.0, -5.0)
		var poly: PackedVector2Array = e.base_polygon_local
		var normals: PackedVector2Array = HitShape.edge_normals(poly)
		for i in poly.size():
			total_edges += 1
			_events.clear()
			_bm.clear_active()
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var mid: Vector2 = (a + b) * 0.5
			var n: Vector2 = normals[i]
			var rt: Dictionary = _launch(center + mid + n * (0.342 + 0.85), -n)
			var bnode = rt.get("node", null)
			if bnode == null:
				all_ok = false
				detail += "%s e%d no_ball; " % [kind, i]
				continue
			var hp0: float = float(e.hp)
			var bounced: bool = false
			for step in 90:
				bnode._physics_process(dt)
				if bnode.vel.dot(n) > 0.5:
					bounced = true
					break
			var evs: Array = _named("on_ball_hit_enemy")
			var en_n: Vector2 = evs[0].payload.get("normal", Vector2.ZERO) if evs.size() > 0 else Vector2.ZERO
			var ok: bool = bounced and evs.size() == 1 and en_n.dot(-n) > 0.98 and float(e.hp) < hp0 and bnode.vel.normalized().dot(n) > 0.98
			# No double hit / sticking after the bounce (stays short of the lane walls).
			for step2 in 8:
				if not bool(bnode.finished):
					bnode._physics_process(dt)
			if _named("on_ball_hit_enemy").size() != 1 or bnode.vel.dot(n) <= 0.5:
				ok = false
			if not ok:
				all_ok = false
				detail += "%s e%d n=(%.2f,%.2f) bounced=%s hits=%d ev_n=(%.2f,%.2f) v=(%.2f,%.2f) hp=%.1f; " % [kind, i, n.x, n.y, str(bounced), _named("on_ball_hit_enemy").size(), en_n.x, en_n.y, bnode.vel.x, bnode.vel.y, float(e.hp)]
			_bm._free_runtime_node(rt)
			_bm.clear_active()
	_check(all_ok, "ball_bounces_off_every_polygon_base_edge_of_all_kinds_single_hit_no_stick", detail)
	_check(total_edges == 64, "runtime_edge_bounce_count_covers_all_64_edges", str(total_edges))

	# Fast ball (36 u/s) at triangle apex must not tunnel through the base.
	_clear_field()
	_events.clear()
	_bm.clear_active()
	var sk = _spawn_static("skitter", 0.0, -5.0, {"hp": 100000.0})
	var apex_rel: Vector2 = Vector2.ZERO
	for p in sk.base_polygon_local:
		if p.y > apex_rel.y:
			apex_rel = p
	var rt_fast: Dictionary = _launch(Vector2(0.0, apex_rel.y - 5.0 + 2.6), Vector2(0, -1))
	var bf = rt_fast.get("node", null)
	bf.vel = Vector2(0.0, -36.0)
	bf._launch_speed = 36.0
	var hp_sk0: float = float(sk.hp)
	for step in 10:
		if not bool(bf.finished):
			bf._physics_process(1.0 / 30.0)
	_check(_named("on_ball_hit_enemy").size() == 1 and float(bf.vel.y) > 1.0 and float(sk.hp) < hp_sk0, "fast_ball_substep_no_tunnel_through_triangle_apex", "hits=%d vel=(%.2f,%.2f)" % [_named("on_ball_hit_enemy").size(), float(bf.vel.x), float(bf.vel.y)])
	_bm._free_runtime_node(rt_fast)
	_bm.clear_active()

	# Old footprint corner no longer collides with the pentagon base.
	_clear_field()
	var m = _spawn_static("mireling", 0.0, -5.0, {"hp": 100000.0})
	var corner_rel := Vector2(0.90, 0.90)
	var rect_hit: Dictionary = HitShape.circle_vs_rect(corner_rel, 0.342, m.hit_half_extents)
	var poly_hit: Dictionary = HitShape.circle_vs_polygon(corner_rel, 0.342, m.base_polygon_local)
	_check(not rect_hit.is_empty() and poly_hit.is_empty(), "pentagon_base_frees_footprint_corner_for_passes", "rect=%s poly=%s" % [str(rect_hit), str(poly_hit)])


func _test_aim_preview() -> void:
	_clear_field()
	var brute = _spawn_static("brute", 0.0, -5.0)
	var poly: PackedVector2Array = brute.base_polygon_local
	var normals: PackedVector2Array = HitShape.edge_normals(poly)
	var center := Vector2(0.0, -5.0)
	var radius: float = float(Data.AIM_PREVIEW_RADIUS)
	# Front flat edge: straight-on preview hits base at centre + front face + radius, then flips +Z.
	var front_i: int = 0
	for i in normals.size():
		if normals[i].dot(Vector2(0.0, 1.0)) > 0.98:
			front_i = i
	var fa: Vector2 = poly[front_i]
	var fb: Vector2 = poly[(front_i + 1) % poly.size()]
	var fm: Vector2 = (fa + fb) * 0.5
	var origin := Vector2(0.0, -1.0)
	var prev: PackedVector2Array = _bm.build_aim_preview(origin, Vector2(0.0, -1.0), radius, 2)
	var exp_hit: Vector2 = center + fm + Vector2(0.0, radius)
	var first_seg_ok: bool = prev.size() >= 2 and prev[1].distance_to(exp_hit) < 0.02
	var second_dir := ((prev[2] - prev[1]).normalized() if prev.size() >= 3 else Vector2.ZERO)
	_check(first_seg_ok and second_dir.y > 0.98, "aim_preview_hits_base_front_edge_and_reflects_straight_back", "pts=%d p1=%s exp=%s d2=%s" % [prev.size(), str(prev[1]) if prev.size() > 1 else "none", str(exp_hit), str(second_dir)])

	# Angled facet: pick a diagonal edge normal and aim exactly at its midpoint.
	var ang_i: int = -1
	var best_score: float = 0.0
	for i in normals.size():
		var nn: Vector2 = normals[i]
		if absf(nn.x) > 0.25 and absf(nn.y) > 0.25:
			var sc: float = nn.dot(Vector2(0.65, 0.65))
			if sc > best_score:
				best_score = sc
				ang_i = i
	var ang_n: Vector2 = normals[ang_i]
	var aa: Vector2 = poly[ang_i]
	var ab: Vector2 = poly[(ang_i + 1) % poly.size()]
	var am: Vector2 = (aa + ab) * 0.5
	var ang_origin: Vector2 = center + am + ang_n * (radius + 1.2)
	var prev_ang: PackedVector2Array = _bm.build_aim_preview(ang_origin, -ang_n, radius, 2)
	var exp_ang_hit: Vector2 = center + am + ang_n * radius
	var ang_hit_ok: bool = prev_ang.size() >= 2 and prev_ang[1].distance_to(exp_ang_hit) < 0.03
	var ang_dir2 := ((prev_ang[2] - prev_ang[1]).normalized() if prev_ang.size() >= 3 else Vector2.ZERO)
	_check(ang_hit_ok and ang_dir2.dot(ang_n) > 0.97, "aim_preview_reflects_off_diagonal_base_facet", "n=%s p1=%s exp=%s d2=%s" % [str(ang_n), str(prev_ang[1]) if prev_ang.size() > 1 else "none", str(exp_ang_hit), str(ang_dir2)])
	_check(ang_dir2.dot(-ang_n) < -0.5, "aim_preview_facet_reflection_is_not_straight_ahead", "%f" % ang_dir2.dot(-ang_n))

	# Dead enemies are ignored by the aim preview.
	brute.is_dead = true
	var prev_dead: PackedVector2Array = _bm.build_aim_preview(ang_origin, -ang_n, radius, 2)
	var passed_through: bool = prev_dead.size() >= 2 and prev_dead[1].distance_to(exp_ang_hit) > 0.2
	# It should run to a wall now instead of stopping at the base facet.
	var hit_wall: bool = prev_dead.size() >= 2 and (absf(absf(prev_dead[1].x) - _bm.get_wall_limit(radius)) < 0.05 or absf(prev_dead[1].y - _bm.get_top_limit(radius)) < 0.05 or prev_dead[1].y > 0.0)
	_check(prev_dead.size() >= 2 and passed_through and hit_wall, "aim_preview_ignores_dead_enemy_base", "pts=%d p1=%s" % [prev_dead.size(), str(prev_dead[1]) if prev_dead.size() > 1 else "none"])
	brute.is_dead = false

	# No enemies: wall-only bounce still works.
	_clear_field()
	var wall_prev: PackedVector2Array = _bm.build_aim_preview(Vector2(0.0, 0.0), Vector2(1.0, -0.2).normalized(), radius, 2)
	var xlim: float = _bm.get_wall_limit(radius)
	_check(wall_prev.size() >= 2 and _near(wall_prev[1].x, xlim, 0.03) and wall_prev[1].y < 0.0, "aim_preview_wall_bounce_unchanged_without_enemies", "pts=%d p1=%s xlim=%.2f" % [wall_prev.size(), str(wall_prev[1]) if wall_prev.size() > 1 else "none", xlim])


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_bm = _combat.ball_pool
	_sm = _combat.scroll_manager
	_combat.events.triggered.connect(_event_recorder)
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.events.allow_random_crits = false
	if _combat.stage_director != null:
		_combat.stage_director.set_director_paused(true)
	_sm.tick(0.5)
	_sm.segment_distance = 0.0
	_bm.enabled = false
	await _frames(2)

	_test_shape_geometry()
	_test_data()
	_test_enemy_visuals()
	_test_runtime_bounces()
	_test_aim_preview()

	_clear_field()
	_combat.get_tree().paused = false
	_combat.queue_free()
	await _frames(2)
	print("ENEMY_BASE_POLYGON_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
