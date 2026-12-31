extends Node3D
## Builds the whole original 3D arena at runtime: pixel-textured floor, jagged low-poly
## cliffs on both sides, a rune seal, braziers, ruins, banners, crystals and a rift gate.
## All geometry is generated from primitives / SurfaceTool meshes. No external assets.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const ArenaKit = preload("res://scripts/combat/arena_kit.gd")
# CC0-first realistic PBR materials: CC0Materials (global class_name) loads the ambientCG
# texture sets + Kenney particle sprites tracked in tools/cc0/manifest.json.

const LANE_HALF := 6.6
const FLOOR_WIDTH := 13.6
const LANE_LENGTH := 32.0
## World units spanned by one 4x4-stone floor texture repeat (~1.15u flagstones: ~11.5 across the lane).
const TILE_PERIOD := 4.6
## Scrolling-mode corridor pool: 7 tiles of 9.2u (= 2 floor texture periods) span 64.4u.
const SCROLL_TILE_LEN := 9.2
const SCROLL_TILE_COUNT := 7
const SCROLL_POOL_SPAN := 64.4
## Rigid wrap thresholds for the 7-tile pool (edges of each tile are z +/- 4.6).
## The corridor is covered continuously in [-41.0, +14.2], enough for both the
## far screen top and the near screen bottom/exit line at max zoom + pressure.
const SCROLL_WRAP_FWD_EDGE := 14.2
const SCROLL_WRAP_BACK_EDGE := -50.2
## Initial runtime value of ScrollManager.top_boundary_z before the camera-driven sync.
const SCROLL_TOP_BOUNDARY_Z_DEFAULT := -22.9
const SCROLL_TILE_START_EDGES := [-50.2, -41.0, -31.8, -22.6, -13.4, -4.2, 5.0]

var _rng := RandomNumberGenerator.new()
var _t: float = 0.0

# Scrolling layout (lazy-built while FixedArena keeps the original diorama intact).
var _layout_scroll: bool = false
var _fixed_root: Node3D = null
var _scroll_root: Node3D = null
var _scroll_tiles: Array[Node3D] = []
var _scroll_bg_tiles: Array[Node3D] = []
var _scroll_far_tiles: Array[Node3D] = []
var _scroll_dust_nodes: Array[CPUParticles3D] = []
var _scroll_left_pivots: Array[Node3D] = []
var _scroll_right_pivots: Array[Node3D] = []
var _scroll_far_left_pivots: Array[Node3D] = []
var _scroll_far_right_pivots: Array[Node3D] = []
var _scroll_lane_half: float = 6.6
var _scroll_wing_mat: Material = null
var _scroll_wing_mesh_l: ArrayMesh = null
var _scroll_wing_mesh_r: ArrayMesh = null
var _scroll_energy_mat: StandardMaterial3D = null
var _scroll_energy_glow_mat: StandardMaterial3D = null
var _scroll_energy_flash: float = 0.0
var _scroll_energy_wall_root: Node3D = null
var _scroll_gate_root: Node3D = null
var _scroll_gate_glow_mat: StandardMaterial3D = null
var _scroll_gate_alpha: float = 0.0
var _scroll_gate_target: float = 0.0
var _scroll_gate_reversing: bool = false
var _scroll_t: float = 0.0
var _scroll_wrap_forward: int = 0
var _scroll_wrap_backward: int = 0
var _scroll_flame_mat: StandardMaterial3D = null
var _scroll_embers_mat: StandardMaterial3D = null
var _scroll_floor_mat: Material = null
var _scroll_runner_mat: Material = null
var _scroll_cliff_mat: StandardMaterial3D = null
var _scroll_cliff_far_mat: StandardMaterial3D = null
var _scroll_apron_mat: Material = null
var _scroll_banner_warm_mat: Material = null
var _scroll_banner_violet_mat: Material = null
var _scroll_lantern_mat: StandardMaterial3D = null
var _scroll_crystal_rose_mat: StandardMaterial3D = null
var _scroll_glow_warm_mat: StandardMaterial3D = null
var _scroll_glow_teal_mat: StandardMaterial3D = null
var _scroll_glow_violet_mat: StandardMaterial3D = null
var _scroll_glow_magenta_mat: StandardMaterial3D = null
var _scroll_glow_gold_mat: StandardMaterial3D = null
var _scroll_built: bool = false

## Scrolling-mode side scenery: 7 deterministic compositions covering every pooled tile.
const SCROLL_SIDE_VARIANTS := 7
## Physical lane widening: side groups slide outward and reveal extra floor; nothing is scaled.
const SCROLL_BASE_LANE_HALF := 6.6
const SCROLL_FLOOR_WING_X0 := 6.8
const SCROLL_FLOOR_WING_WIDTH := 2.95
const SCROLL_MAX_WIDEN := 4.0 ## >= Stage 3 widening delta (11 tiles: 6.6 * 4/7 = 3.771u)
const SCROLL_FAR_SHIFT_FRACTION := 0.55
## Clear horizontal/vertical bands keep apron clutter, monuments and cliffs from overlapping.
const SCROLL_APRON_X0 := 6.80
const SCROLL_APRON_X1 := 7.80
const SCROLL_INNER_SHELF_X0 := 7.80
const SCROLL_INNER_SHELF_X1 := 12.10
const SCROLL_INNER_SHELF_TOP := 1.30
const SCROLL_OUTER_SHELF_X0 := 12.10
const SCROLL_OUTER_SHELF_X1 := 16.80
const SCROLL_OUTER_SHELF_TOP := 2.20
const SCROLL_HERO_BAY_HALF := 2.10

var _floor_mat: Material
var _floor_center_mat: Material
var _apron_mat: Material
var _under_mat: Material
var _rock_mat: StandardMaterial3D
var _lump_mat: StandardMaterial3D
var _stone_mat: StandardMaterial3D
var _stone_dark_mat: StandardMaterial3D
var _iron_mat: StandardMaterial3D
var _wood_mat: StandardMaterial3D
var _trim_gold_mat: StandardMaterial3D
var _rune_teal_mat: StandardMaterial3D
var _rune_gold_mat: StandardMaterial3D
var _crystal_teal_mat: StandardMaterial3D
var _crystal_violet_mat: StandardMaterial3D
var _flame_mat: StandardMaterial3D
var _banner_mat: Material

var _pulse_mats: Array[Dictionary] = []
var _flames: Array[Dictionary] = []
var _flicker_lights: Array[Dictionary] = []
var _spin_nodes: Array[Dictionary] = []

var _spawn_ring_mat: StandardMaterial3D
var _portal_crystal: Node3D
var _portal_orbit: Node3D
var _portal_eye: Node3D
var _portal_eye_base_y: float = 2.05
var _portal_glow_mat: StandardMaterial3D
var _gate_light_base: float = 2.2
var _gate_light: OmniLight3D

var _inner_tops: Array[Dictionary] = []
var _mid_tops: Array[Dictionary] = []

# Time-of-day / atmosphere state (driven by RunAtmosphere in CombatScene).
var _time_of_day: float = 0.0
var _scroll_floor_trim_mat: Material = null
var _fixed_floor_trim_mat: Material = null
var _theme_banner_mats: Array = []
var _theme_crystal_mats: Array = []
var _dynamic_lights: Array[Dictionary] = []
var _atmo_particles: Array[Dictionary] = []
# Anime floor materials: 7 scroll themes x (lane, runner, apron, terrace) + fixed set.
var _theme_floor_mats: Array = []
var _theme_runner_mats: Array = []
var _theme_apron_mats: Array = []
var _theme_terrace_mats: Array = []
var _pbr_floor_mats: Array = []
var _pbr_inlay_mats: Array = []
var _pbr_banner_mats: Array = []


func _ready() -> void:
	_rng.seed = 90210
	_setup_materials()
	_build_floor()
	_build_cliffs()
	_build_gate()
	_build_braziers()
	_build_ruins()
	_build_banners()
	_build_spawn_sigil()
	_build_atmosphere()
	_build_fixed_rich_details()
	_group_fixed_arena()
	_apply_time_of_day()


func _group_fixed_arena() -> void:
	if _fixed_root != null and is_instance_valid(_fixed_root):
		return
	_fixed_root = Node3D.new()
	_fixed_root.name = "FixedArena"
	add_child(_fixed_root)
	for c in get_children():
		if c == _fixed_root:
			continue
		remove_child(c)
		_fixed_root.add_child(c)


func _make_pbr_floor_mat(theme_index: int, mode: int) -> ShaderMaterial:
	var pal: Dictionary = ArenaKit.floor_theme_for(theme_index)
	var m: ShaderMaterial = CC0Materials.floor_material(theme_index, mode, pal, _time_of_day)
	_pbr_floor_mats.append(m)
	return m


func _make_pbr_inlay_mat() -> ShaderMaterial:
	var m: ShaderMaterial = CC0Materials.inlay_material(_time_of_day)
	_pbr_inlay_mats.append(m)
	return m


func _add_scroll_terrace_tops(host: Node3D, side: float, variant: int) -> void:
	# Realistic stone terrace surfaces over the inner/outer cliff shelf tops.
	if _theme_terrace_mats.is_empty():
		return
	var mat: Material = _theme_terrace_mats[variant % _theme_terrace_mats.size()]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_l: float = SCROLL_TILE_LEN * 0.5
	var rects: Array = [
		[SCROLL_INNER_SHELF_X0, SCROLL_INNER_SHELF_X1, SCROLL_INNER_SHELF_TOP + 0.004],
		[SCROLL_OUTER_SHELF_X0, SCROLL_OUTER_SHELF_X1, SCROLL_OUTER_SHELF_TOP + 0.004],
	]
	for rec in rects:
		var x0: float = float(rec[0])
		var x1: float = float(rec[1])
		var yy: float = float(rec[2])
		var xa: float = minf(side * x0, side * x1)
		var xb: float = maxf(side * x0, side * x1)
		var a0 := Vector3(xa, yy, -half_l)
		var a1 := Vector3(xb, yy, -half_l)
		var a2 := Vector3(xb, yy, half_l)
		var a3 := Vector3(xa, yy, half_l)
		for v in [a0, a1, a2, a0, a2, a3]:
			st.set_normal(Vector3(0.0, 1.0, 0.0))
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(v)
	_tile_mi(host, st.commit(), mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "TerraceTops", false)


func _setup_materials() -> void:
	_floor_mat = _make_pbr_floor_mat(5, 0)
	_floor_center_mat = _make_pbr_floor_mat(5, 1)
	_apron_mat = _make_pbr_floor_mat(5, 2)
	_under_mat = _make_pbr_floor_mat(5, 5)
	# Realistic CC0 PBR materials (ambientCG sets); vertex colours tint per theme where present.
	_rock_mat = CC0Materials.pbr("rock_060", Color(1.42, 1.38, 1.50), {"vertex_color": true, "triplanar": true, "uv_scale": 0.24, "roughness": 1.0, "normal_scale": 1.25, "double_sided": true})
	_lump_mat = CC0Materials.pbr("rock_030", Color(0.95, 0.76, 0.88), {"triplanar": true, "uv_scale": 0.32, "roughness": 1.0, "normal_scale": 1.2})
	_stone_mat = CC0Materials.pbr("bricks_108a", Color(1.18, 1.12, 1.12), {"triplanar": true, "uv_scale": 0.30, "roughness": 0.95})
	_stone_dark_mat = CC0Materials.pbr("bricks_108a", Color(0.72, 0.66, 0.80), {"triplanar": true, "uv_scale": 0.32, "roughness": 0.95})
	_iron_mat = CC0Materials.pbr("metal_055a", Color(0.56, 0.50, 0.64), {"triplanar": true, "uv_scale": 0.55, "roughness": 0.85, "metallic": 1.0, "use_metal_tex": true})
	_wood_mat = CC0Materials.pbr("wood_096", Color(0.72, 0.55, 0.44), {"triplanar": true, "uv_scale": 0.36, "roughness": 0.9})
	_trim_gold_mat = CC0Materials.pbr("metal_048a", Color(1.08, 0.90, 0.60), {"triplanar": true, "uv_scale": 0.5, "roughness": 0.7, "metallic": 1.0, "use_metal_tex": true})
	_rune_teal_mat = CC0Materials.pbr("ice_003", Color(0.62, 1.05, 1.0), {"triplanar": true, "uv_scale": 0.9, "roughness": 0.5, "emission": Color("#39d9cc"), "energy": 1.35})
	_rune_gold_mat = CC0Materials.pbr("metal_048a", Color(1.1, 0.94, 0.64), {"triplanar": true, "uv_scale": 0.8, "roughness": 0.5, "metallic": 1.0, "emission": Color("#f2a33a"), "energy": 1.2})
	_crystal_teal_mat = CC0Materials.pbr("ice_003", Color(0.55, 0.98, 0.94), {"triplanar": true, "uv_scale": 0.7, "roughness": 0.35, "emission": Color("#2fc9c4"), "energy": 1.15})
	_crystal_violet_mat = CC0Materials.pbr("ice_003", Color(0.82, 0.62, 1.0), {"triplanar": true, "uv_scale": 0.7, "roughness": 0.35, "emission": Color("#9c4cf0"), "energy": 1.35})
	_flame_mat = PixelArt.material(Color(1.0, 0.62, 0.28, 1.0), {"tex": "flame", "additive": true, "double_sided": true, "billboard": true, "mipmaps": true, "priority": 2})
	_banner_mat = CC0Materials.banner_material(Color(0.20, 0.60, 0.62), Color(0.92, 0.72, 0.34), 0.22, _time_of_day)
	_register_pulse(_rune_teal_mat, 1.35, 0.5, 2.3, 0.0)
	_register_pulse(_rune_gold_mat, 1.2, 0.35, 3.1, 1.2)
	_register_pulse(_crystal_teal_mat, 1.15, 0.32, 2.0, 0.6)
	_register_pulse(_crystal_violet_mat, 1.35, 0.4, 2.6, 2.0)
	_fixed_floor_trim_mat = _make_pbr_inlay_mat()


func _register_pulse(mat: StandardMaterial3D, base: float, amp: float, speed: float, phase: float) -> void:
	_pulse_mats.append({"mat": mat, "base": base, "amp": amp, "speed": speed, "phase": phase})


func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, node_name: String = "", shadow: bool = true) -> MeshInstance3D:
	var mi := PixelArt.add_mesh(self, mesh, mat, pos, rot, scl, node_name)
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ---------------------------------------------------------------------------
# Floor + boundaries
# ---------------------------------------------------------------------------
func _build_floor() -> void:
	# deep under-plane fills any cracks under the cliffs
	_add_mesh(PixelArt.quad_plane(64.0, 48.0), _under_mat, Vector3(0, -0.42, -3.5), Vector3.ZERO, Vector3.ONE, "UnderPlane", false)
	# outer aprons left/right of the lane
	_add_mesh(PixelArt.quad_plane(11.0, 32.0), _apron_mat, Vector3(-12.1, -0.06, -3.5), Vector3.ZERO, Vector3.ONE, "ApronL", false)
	_add_mesh(PixelArt.quad_plane(11.0, 32.0), _apron_mat, Vector3(12.1, -0.06, -3.5), Vector3.ZERO, Vector3.ONE, "ApronR", false)
	# main 13.6-unit battle lane (curbs sit at +/-6.68)
	_add_mesh(PixelArt.quad_plane(FLOOR_WIDTH, 32.0), _floor_mat, Vector3(0, 0.0, -3.5), Vector3.ZERO, Vector3.ONE, "LaneFloor", false)
	_add_mesh(PixelArt.quad_plane(3.16, 32.0), _floor_center_mat, Vector3(0, 0.015, -3.5), Vector3.ZERO, Vector3.ONE, "CenterRunner", false)
	# low curb separating lane from cliffs (chamfered blocks keep the +50% polygon budget)
	var curb_block_st := SurfaceTool.new()
	curb_block_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaKit.chamfered_box(curb_block_st, Vector3.ZERO, Vector3(0.34, 0.2, 0.42), Vector3.ZERO, Color(0.60, 0.53, 0.51), 0.035, Color(0.72, 0.66, 0.63), false)
	var curb_block_mesh: ArrayMesh = curb_block_st.commit()
	for side in [-1.0, 1.0]:
		_add_mesh(PixelArt.box(Vector3(0.24, 0.13, 32.0)), _stone_dark_mat, Vector3(side * 6.68, 0.065, -3.5), Vector3.ZERO, Vector3.ONE, "Curb", false)
		# outer low curb pillars/blocks every 4 units
		for i in 8:
			var z: float = 9.5 - i * 4.0
			_add_mesh(curb_block_mesh, _rock_mat, Vector3(side * 6.68, 0.1, z), Vector3.ZERO, Vector3.ONE, "CurbBlock", false)


# (_build_lane_trim removed: glowing RuneTick / RuneTickNub markers along the curbs were removed)


# ---------------------------------------------------------------------------
# Jagged low-poly cliffs generated from SurfaceTool columns
# ---------------------------------------------------------------------------
func _build_cliffs() -> void:
	# Inner cliff line: its lane-facing base sits just outside x = 7.05.
	for side in [-1.0, 1.0]:
		_cliff_row(side, 0, -19.8, 12.4, 1.6, 1.3, 1.75, 0.48, 0.68, 2.5, 3.75, 7.05, 0.28, 0.0, 6, 7,
			Color(0.26, 0.26, 0.45), Color(0.47, 0.48, 0.75), Color(0.32, 0.56, 0.53), _inner_tops)
		_cliff_row(side, 1, -20.2, 12.8, 1.9, 1.7, 2.25, 0.45, 0.65, 4.1, 5.5, 7.5, 1.5, 0.0, 6, 8,
			Color(0.19, 0.19, 0.36), Color(0.36, 0.36, 0.62), Color(0.25, 0.45, 0.47), _mid_tops)
		_cliff_row(side, 2, -21.0, 13.2, 2.25, 2.25, 2.9, 0.45, 0.65, 5.8, 7.3, 10.3, 1.8, 0.0, 6, 8,
			Color(0.12, 0.12, 0.25), Color(0.24, 0.25, 0.47), Color(0.18, 0.31, 0.40), [])

	# rocky rubble hugging the cliff feet
	for side in [-1.0, 1.0]:
		for i in 16:
			var z: float = _rng.randf_range(-17.5, 11.2)
			var r: float = _rng.randf_range(0.24, 0.46)
			var x: float = side * (7.08 + r + _rng.randf_range(0.0, 0.35))
			var lump_mat := _lump_mat
			_add_mesh(PixelArt.sphere(1.0, 5, 3), lump_mat, Vector3(x, r * 0.45, z), Vector3(_rng.randf_range(-20, 20), _rng.randf_range(0, 360), _rng.randf_range(-20, 20)), Vector3(r * 1.2, r * 0.8, r * 1.35), "RubbleRock")

	# teal crystal clusters on inner cliff tops, violet ones near the gate
	var placed_lights: int = 0
	for i in range(1, _inner_tops.size(), 3):
		var top: Dictionary = _inner_tops[i]
		if top.pos.z < -12.6 or top.pos.z > 10.5:
			continue
		var near_gate: bool = top.pos.z < -10.5
		var mat: StandardMaterial3D = _crystal_violet_mat if near_gate else _crystal_teal_mat
		var with_light: bool = placed_lights < 3 and not OS.has_feature("web") and (i % 3 == 0 or near_gate)
		_add_crystal_cluster(top.pos + Vector3(0, 0.02, 0), mat, _rng.randf_range(0.55, 0.82), with_light, near_gate, 0.8)
		if with_light:
			placed_lights += 1

	# a few dark crystal shards on the mid ridge for depth
	for i in range(2, _mid_tops.size(), 7):
		var top2: Dictionary = _mid_tops[i]
		if absf(top2.pos.z) > 14.0:
			continue
		_add_crystal_cluster(top2.pos, _crystal_teal_mat, _rng.randf_range(0.75, 1.05), false, false, 0.35)


func _cliff_row(
	side: float, layer: int, z_start: float, z_end: float, step: float,
	r_min: float, r_max: float, top_min: float, top_max: float, h_min: float, h_max: float,
	x_gap: float, x_jitter: float, x_extra: float, seg_min: int, seg_max: int,
	col_bottom: Color, col_top: Color, col_cap: Color, tops_out: Array[Dictionary]
) -> void:
	var z: float = z_start + _rng.randf_range(-0.4, 0.4)
	while z <= z_end:
		var base_r: float = _rng.randf_range(r_min, r_max)
		var top_r: float = base_r * _rng.randf_range(top_min, top_max)
		var height: float = _rng.randf_range(h_min, h_max)
		var center_x: float = side * (x_gap + base_r + _rng.randf_range(0.0, x_jitter) + x_extra + (base_r if layer == 2 else 0.0) * 0.0)
		if layer == 1:
			center_x = side * (x_gap + base_r + _rng.randf_range(0.55, 1.25) + x_jitter * 0.0)
		elif layer == 2:
			center_x = side * (x_gap + base_r + _rng.randf_range(0.9, 1.9))
		var segs: int = _rng.randi_range(seg_min, seg_max)
		var shade: float = _rng.randf_range(0.86, 1.06)
		# slightly darker/desaturated far layer helps separate the planes
		if layer == 2:
			shade *= 0.86
		elif layer == 1:
			shade *= 0.94
		var cb: Color = col_bottom * shade
		var ct: Color = col_top * shade
		var cc: Color = col_cap * shade
		var col_data: Dictionary = _make_rock_column(base_r, top_r, height, segs, cb, ct, cc)
		var mesh: ArrayMesh = col_data.mesh
		var pos := Vector3(center_x, 0.0, z + _rng.randf_range(-0.35, 0.35))
		var mi := _add_mesh(mesh, _rock_mat, pos, Vector3(0, 0, 0), Vector3.ONE, "Cliff_L%d" % layer)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if layer < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tops_out.append({"pos": pos + col_data.top, "side": side, "layer": layer, "height": height})
		z += _rng.randf_range(step * 0.82, step * 1.2)


func _make_rock_column(base_r: float, top_r: float, height: float, segs: int, col_bottom: Color, col_top: Color, col_cap: Color) -> Dictionary:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_y: float = -0.36
	var a_off: float = _rng.randf() * TAU
	var top_shift := Vector3(_rng.randf_range(-0.32, 0.32), 0.0, _rng.randf_range(-0.32, 0.32))
	var br: Array[float] = []
	var tr: Array[float] = []
	var th: Array[float] = []
	for i in segs:
		br.append(base_r * _rng.randf_range(0.86, 1.14))
		tr.append(top_r * _rng.randf_range(0.82, 1.18))
		th.append(height + _rng.randf_range(-0.22, 0.22))
	var bp: Array[Vector3] = []
	var tp: Array[Vector3] = []
	for i in segs:
		var a: float = a_off + TAU * float(i) / float(segs)
		bp.append(Vector3(cos(a) * br[i], base_y, sin(a) * br[i]))
		tp.append(Vector3(cos(a) * tr[i] + top_shift.x, th[i], sin(a) * tr[i] + top_shift.z))
	var slope: float = clamp((base_r - top_r) / height * 0.9, 0.0, 0.6)
	for i in segs:
		var j: int = (i + 1) % segs
		var mid_a: float = a_off + TAU * (float(i) + 0.5) / float(segs)
		var n: Vector3 = Vector3(cos(mid_a), slope, sin(mid_a)).normalized()
		var c_b: Color = col_bottom
		var c_t: Color = col_top
		var u0: float = float(i) / float(segs) * 2.4
		var u1: float = float(i + 1) / float(segs) * 2.4
		var v0: float = 0.0
		var v1: float = (height / 1.5)
		_st_v(st, bp[i], n, c_b, Vector2(u0, v0))
		_st_v(st, bp[j], n, c_b, Vector2(u1, v0))
		_st_v(st, tp[j], n, c_t, Vector2(u1, v1))
		_st_v(st, bp[i], n, c_b, Vector2(u0, v0))
		_st_v(st, tp[j], n, c_t, Vector2(u1, v1))
		_st_v(st, tp[i], n, c_t, Vector2(u0, v1))
	# mossy, slightly peaked top cap
	var cap_center := Vector3(top_shift.x, height + 0.16, top_shift.z)
	var n_up := Vector3.UP
	for i in segs:
		var j: int = (i + 1) % segs
		var a0: float = a_off + TAU * float(i) / float(segs)
		var a1: float = a_off + TAU * float(i + 1) / float(segs)
		var uv0 := Vector2(cos(a0) * 0.5 + 0.5, sin(a0) * 0.5 + 0.5) * 2.0
		var uv1 := Vector2(cos(a1) * 0.5 + 0.5, sin(a1) * 0.5 + 0.5) * 2.0
		var cap_c: Color = col_cap if (i % 2 == 0) else col_cap.darkened(0.08)
		_st_v(st, tp[i], n_up, cap_c, uv0)
		_st_v(st, tp[j], n_up, cap_c, uv1)
		_st_v(st, cap_center, n_up, cap_c.lightened(0.06), Vector2(1, 1))
	var mesh: ArrayMesh = st.commit()
	return {"mesh": mesh, "top": cap_center + Vector3(0, 0.02, 0)}


func _st_v(st: SurfaceTool, v: Vector3, n: Vector3, c: Color, uv: Vector2) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.set_uv(uv)
	st.add_vertex(v)


func _add_crystal_cluster(origin: Vector3, mat: StandardMaterial3D, scl: float, with_light: bool, violet: bool = false, glow_alpha: float = 1.0) -> void:
	var root := Node3D.new()
	root.name = "CrystalCluster"
	root.position = origin
	add_child(root)
	var count: int = _rng.randi_range(2, 3)
	var rng_local := RandomNumberGenerator.new()
	rng_local.seed = int(abs(origin.x * 1000.0) + abs(origin.z * 770.0) + 31.0)
	for i in count:
		var h: float = rng_local.randf_range(0.5, 1.0) * scl
		var rad: float = rng_local.randf_range(0.11, 0.18) * scl
		var mesh := PixelArt.cylinder(0.025 * scl, rad, h, 5)
		var ang: float = TAU * float(i) / float(count) + rng_local.randf_range(0.0, 1.0)
		var off := Vector3(cos(ang) * 0.18 * scl, h * 0.5, sin(ang) * 0.18 * scl)
		var mi := PixelArt.add_mesh(root, mesh, mat, off, Vector3(rng_local.randf_range(-24, 24), rng_local.randf_range(0, 360), rng_local.randf_range(-28, 28)), Vector3.ONE)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# glow halo
	var halo_col: Color = Color(0.70, 0.42, 0.96, 0.28) if violet else Color(0.30, 0.86, 0.82, 0.26)
	halo_col.a *= glow_alpha
	var gm := PixelArt.glow_material("glow_soft", halo_col, {"vertex_color": false, "billboard": true, "priority": 1})
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.7 * scl, 1.7 * scl)
	qm.material = gm
	q.mesh = qm
	q.position = Vector3(0, 0.5 * scl, 0)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(q)
	if with_light:
		var l := OmniLight3D.new()
		l.light_color = Color("#9c55ee") if violet else Color("#39d6cf")
		l.light_energy = 0.95 if not violet else 1.15
		l.omni_range = 4.8
		l.omni_attenuation = 1.7
		l.shadow_enabled = false
		l.position = Vector3(0, 0.8 * scl + 0.3, 0.4)
		root.add_child(l)
		_flicker_lights.append({"light": l, "base": l.light_energy, "amp": 0.16, "speed": 2.2, "phase": rng_local.randf() * TAU})


# ---------------------------------------------------------------------------
# Rift gate / spawn seal at the top of the lane
# ---------------------------------------------------------------------------
func _build_gate() -> void:
	var z_gate: float = -14.95
	# threshold dais
	_add_mesh(PixelArt.box(Vector3(12.8, 0.14, 1.35)), _stone_dark_mat, Vector3(0, 0.07, z_gate), Vector3.ZERO, Vector3.ONE, "GateDais")
	_add_mesh(PixelArt.box(Vector3(11.2, 0.08, 0.95)), _stone_mat, Vector3(0, 0.17, z_gate), Vector3.ZERO, Vector3.ONE, "GateStep")
	for side in [-1.0, 1.0]:
		var px: float = side * 6.1
		# layered pylon blocks (kept low so the spawn gate sits clear of the top HUD pill)
		_add_mesh(PixelArt.box(Vector3(1.15, 0.42, 1.15)), _stone_dark_mat, Vector3(px, 0.40, z_gate), Vector3.ZERO, Vector3.ONE, "PylonBase")
		_add_mesh(PixelArt.box(Vector3(0.88, 1.22, 0.88)), _stone_mat, Vector3(px, 1.23, z_gate), Vector3.ZERO, Vector3.ONE, "PylonShaft")
		_add_mesh(PixelArt.box(Vector3(0.98, 0.1, 0.98)), _trim_gold_mat, Vector3(px, 0.74, z_gate), Vector3.ZERO, Vector3.ONE, "PylonTrim")
		_add_mesh(PixelArt.box(Vector3(1.05, 0.18, 1.05)), _stone_dark_mat, Vector3(px, 1.92, z_gate), Vector3.ZERO, Vector3.ONE, "PylonCollar")
		_add_mesh(PixelArt.box(Vector3(0.92, 0.2, 0.92)), _stone_mat, Vector3(px, 2.11, z_gate), Vector3.ZERO, Vector3.ONE, "PylonCap")
		# emissive glyph strip on the camera-facing face
		_add_mesh(PixelArt.box(Vector3(0.11, 0.95, 0.06)), _rune_teal_mat, Vector3(px - side * 0.16, 1.34, z_gate + 0.45), Vector3.ZERO, Vector3.ONE, "PylonGlyph", false)
		_add_mesh(PixelArt.box(Vector3(0.34, 0.085, 0.06)), _crystal_violet_mat, Vector3(px, 1.62, z_gate + 0.455), Vector3.ZERO, Vector3.ONE, "PylonGlyph", false)
		_add_mesh(PixelArt.box(Vector3(0.34, 0.085, 0.06)), _crystal_violet_mat, Vector3(px, 1.22, z_gate + 0.455), Vector3.ZERO, Vector3.ONE, "PylonGlyph", false)
		# short violet votive shards crowning each pylon
		for k in 3:
			var ch: float = 0.36 - k * 0.07
			var offx: float = (k - 1) * 0.2
			_add_mesh(PixelArt.cylinder(0.025, 0.12, ch, 5), _crystal_violet_mat, Vector3(px + offx, 2.22 + ch * 0.45, z_gate), Vector3(0, 0, (k - 1) * 20.0), Vector3.ONE, "PylonCrystal", false)
		# glow billboard
		var gm := PixelArt.glow_material("glow_soft", Color(0.64, 0.36, 0.96, 0.34), {"vertex_color": false, "billboard": true, "priority": 1})
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.8, 1.8)
		qm.material = gm
		q.mesh = qm
		q.position = Vector3(px, 2.3, z_gate + 0.2)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		if not OS.has_feature("web"):
			var pl := OmniLight3D.new()
			pl.light_color = Color("#9a4fe8")
			pl.light_energy = 1.7
			pl.omni_range = 5.2
			pl.omni_attenuation = 1.6
			pl.shadow_enabled = false
			pl.position = Vector3(px * 0.84, 2.1, z_gate + 0.85)
			add_child(pl)
			_flicker_lights.append({"light": pl, "base": 1.7, "amp": 0.24, "speed": 2.4, "phase": 0.5 + side})

	# floating Rift Eye between the pylons, just in front of the gate mouth
	_portal_eye = Node3D.new()
	_portal_eye.name = "RiftEye"
	_portal_eye_base_y = 1.58
	_portal_eye.position = Vector3(0, _portal_eye_base_y, z_gate + 0.55)
	add_child(_portal_eye)

	# outer dark cradle ring
	var cradle_mat := CC0Materials.pbr("metal_055a", Color(0.42, 0.34, 0.68), {"triplanar": true, "uv_scale": 0.8, "roughness": 0.7, "metallic": 1.0, "emission": Color("#5b3dbb"), "energy": 0.35})
	PixelArt.add_mesh(_portal_eye, PixelArt.torus(0.54, 0.72, 14, 5), cradle_mat, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE)
	# rotating faceted crystal core
	_portal_crystal = Node3D.new()
	_portal_crystal.name = "Crystal"
	_portal_eye.add_child(_portal_crystal)
	PixelArt.add_mesh(_portal_crystal, PixelArt.cone(0.38, 0.62, 6), _crystal_violet_mat, Vector3(0, 0.3, 0), Vector3.ZERO, Vector3.ONE)
	PixelArt.add_mesh(_portal_crystal, PixelArt.cone(0.38, 0.48, 6), _crystal_violet_mat, Vector3(0, -0.24, 0), Vector3(180, 0, 0), Vector3.ONE)
	PixelArt.add_mesh(_portal_crystal, PixelArt.sphere(0.17, 6, 3), CC0Materials.pbr("ice_003", Color(1.0, 0.86, 1.0), {"triplanar": true, "uv_scale": 1.0, "roughness": 0.35, "emission": Color("#ff9df2"), "energy": 2.2}), Vector3.ZERO, Vector3.ZERO, Vector3.ONE)
	# orbiting shards
	_portal_orbit = Node3D.new()
	_portal_orbit.name = "Orbit"
	_portal_eye.add_child(_portal_orbit)
	for k in 3:
		var ang: float = TAU * float(k) / 3.0
		PixelArt.add_mesh(_portal_orbit, PixelArt.cone(0.085, 0.28, 4), _crystal_teal_mat, Vector3(cos(ang) * 0.95, sin(ang) * 0.95, 0.05), Vector3(0, 0, rad_to_deg(ang) + 90.0), Vector3.ONE)
	# glow halo + point light
	_portal_glow_mat = PixelArt.glow_material("glow_soft", Color(0.74, 0.38, 0.98, 0.36), {"vertex_color": false, "billboard": true, "priority": 2})
	var halo := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(3.1, 3.1)
	hq.material = _portal_glow_mat
	halo.mesh = hq
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_portal_eye.add_child(halo)
	_gate_light = OmniLight3D.new()
	_gate_light.light_color = Color("#bb68ff")
	_gate_light.light_energy = _gate_light_base
	_gate_light.omni_range = 7.6
	_gate_light.omni_attenuation = 1.55
	_gate_light.shadow_enabled = false
	_gate_light.position = Vector3(0, 1.9, z_gate + 1.4)
	add_child(_gate_light)
	_flicker_lights.append({"light": _gate_light, "base": _gate_light_base, "amp": 0.4, "speed": 2.0, "phase": 0.3})

	# jagged crystal shards flanking the threshold dais
	for side in [-1.0, 1.0]:
		for k in 2:
			var zz: float = z_gate + 0.3 + k * 0.2
			var hh: float = 0.78 - k * 0.24
			_add_mesh(PixelArt.cylinder(0.025, 0.15, hh, 5), _crystal_violet_mat, Vector3(side * (5.72 - k * 0.2), 0.26 + hh * 0.5, zz), Vector3(0, 0, side * (-8.0 - k * 10.0)), Vector3.ONE, "GateShard", false)

func _build_spawn_sigil() -> void:
	# faint violet rune ring in front of the gate marks the spawn line (z = -13.5)
	_spawn_ring_mat = PixelArt.glow_material("ring", Color(0.72, 0.42, 1.0, 0.38), {"vertex_color": false, "priority": 1})
	var rs: float = 5.8 * 1.15
	var mi := _add_mesh(PixelArt.quad_plane(2.0, 2.0), _spawn_ring_mat, Vector3(0, 0.032, -13.5), Vector3.ZERO, Vector3(rs, rs, rs), "SpawnSigil", false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# inner dashed glyph ring
	var inner_mat := PixelArt.glow_material("ring", Color(0.46, 0.95, 0.9, 0.24), {"vertex_color": false, "priority": 1})
	var mi2 := _add_mesh(PixelArt.quad_plane(2.0, 2.0), inner_mat, Vector3(0, 0.034, -13.5), Vector3(0, 35, 0), Vector3(rs * 0.55, rs * 0.55, rs * 0.55), "SpawnSigilInner", false)
	mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# small facing chevrons along the spawn line
	for side in [-1.0, 1.0]:
		for k in 2:
			var x: float = side * (1.7 + k * 1.4)
			_add_mesh(PixelArt.box(Vector3(0.42, 0.022, 0.08)), _crystal_violet_mat, Vector3(x, 0.04, -13.15 + k * 0.2), Vector3(0, 0, 0), Vector3.ONE, "SpawnMark", false)


# ---------------------------------------------------------------------------
# Braziers, ruins, banners
# ---------------------------------------------------------------------------
func _build_braziers() -> void:
	var spots := [
		Vector3(-7.18, 0, 2.5), Vector3(7.18, 0, -0.7), Vector3(-7.18, 0, -3.9),
		Vector3(7.18, 0, -7.1), Vector3(-7.18, 0, -10.3), Vector3(7.18, 0, -12.4),
	]
	for i in spots.size():
		_build_brazier(spots[i], i)


func _build_brazier(pos: Vector3, index: int) -> void:
	var root := Node3D.new()
	root.name = "Brazier%d" % index
	root.position = pos
	add_child(root)
	# pedestal + iron bowl
	PixelArt.add_mesh(root, PixelArt.cylinder(0.42, 0.48, 0.14, 6), _stone_dark_mat, Vector3(0, 0.07, 0))
	PixelArt.add_mesh(root, PixelArt.cylinder(0.26, 0.36, 0.72, 6), _stone_mat, Vector3(0, 0.5, 0))
	PixelArt.add_mesh(root, PixelArt.cylinder(0.31, 0.31, 0.09, 6), _trim_gold_mat, Vector3(0, 0.86, 0))
	PixelArt.add_mesh(root, PixelArt.cylinder(0.5, 0.26, 0.3, 7), _iron_mat, Vector3(0, 1.02, 0))
	PixelArt.add_mesh(root, PixelArt.cylinder(0.43, 0.47, 0.1, 7), _trim_gold_mat, Vector3(0, 1.16, 0))
	var embers := CC0Materials.pbr("rock_030", Color(1.3, 0.6, 0.24), {"triplanar": true, "uv_scale": 0.8, "roughness": 0.8, "emission": Color("#ff7a24"), "energy": 2.3})
	PixelArt.add_mesh(root, PixelArt.cylinder(0.36, 0.4, 0.08, 7), embers, Vector3(0, 1.2, 0), Vector3.ZERO, Vector3.ONE)
	# iron claws around the bowl
	for k in 4:
		var a: float = TAU * float(k) / 4.0 + PI * 0.25
		PixelArt.add_mesh(root, PixelArt.cone(0.09, 0.42, 4), _iron_mat, Vector3(cos(a) * 0.43, 1.3, sin(a) * 0.43), Vector3(0, 0, 0))
	# flame billboards (three layered quads per brazier)
	var flame_set := [
		{"off": Vector3(0.0, 1.82, 0.0), "scl": Vector2(1.05, 1.25), "phase": 0.0},
		{"off": Vector3(-0.2, 1.62, -0.05), "scl": Vector2(0.62, 0.8), "phase": 1.9},
		{"off": Vector3(0.22, 1.6, 0.06), "scl": Vector2(0.55, 0.72), "phase": 3.7},
	]
	for f in flame_set:
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		qm.material = _flame_mat
		var fmi := MeshInstance3D.new()
		fmi.name = "Flame"
		fmi.mesh = qm
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var base_pos: Vector3 = pos + f.off
		fmi.position = base_pos
		fmi.scale = Vector3(f.scl.x, f.scl.y, 1.0)
		add_child(fmi)
		_flames.append({"node": fmi, "base_pos": base_pos, "base_scale": f.scl, "phase": float(f.phase) + index * 0.8})
	# warm flickering light
	var l := OmniLight3D.new()
	l.name = "BrazierLight"
	l.light_color = Color("#ff9a3d")
	l.light_energy = 2.05
	l.omni_range = 6.6
	l.omni_attenuation = 1.65
	l.shadow_enabled = false
	l.position = Vector3(0, 2.05, 0)
	root.add_child(l)
	_flicker_lights.append({"light": l, "base": 2.05, "amp": 0.34, "speed": 7.5, "phase": index * 1.7})


func _build_ruins() -> void:
	var pillars := [
		{"pos": Vector3(7.2, 0, 1.15), "h": 1.75, "tilt": 5.0},
		{"pos": Vector3(-7.22, 0, -1.9), "h": 2.05, "tilt": -4.0},
		{"pos": Vector3(7.22, 0, -5.25), "h": 1.45, "tilt": 7.0},
		{"pos": Vector3(-7.22, 0, -8.55), "h": 1.95, "tilt": -6.0},
	]
	for p in pillars:
		var root := Node3D.new()
		root.name = "BrokenPillar"
		root.position = p.pos
		add_child(root)
		var h: float = p.h
		# base plinth
		PixelArt.add_mesh(root, PixelArt.box(Vector3(1.0, 0.22, 1.0)), _stone_dark_mat, Vector3(0, 0.11, 0))
		PixelArt.add_mesh(root, PixelArt.box(Vector3(0.82, 0.14, 0.82)), _stone_mat, Vector3(0, 0.29, 0))
		# fluted hexagonal shaft in two chunks
		PixelArt.add_mesh(root, PixelArt.cylinder(0.34, 0.4, h, 6), _stone_mat, Vector3(0, 0.36 + h * 0.5, 0))
		PixelArt.add_mesh(root, PixelArt.cylinder(0.38, 0.38, 0.12, 6), _stone_dark_mat, Vector3(0, 0.75, 0))
		# lopsided broken cap
		var cap := PixelArt.add_mesh(root, PixelArt.cylinder(0.3, 0.36, 0.34, 6), _stone_dark_mat, Vector3(0.04, 0.36 + h + 0.1, 0.02), Vector3(0, 20, float(p.tilt) * 2.0))
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# moss tuft / tiny teal crystal growing from the fracture
		PixelArt.add_mesh(root, PixelArt.sphere(0.25, 5, 2), CC0Materials.pbr("paving_138", Color(0.55, 0.7, 0.55), {"triplanar": true, "uv_scale": 0.6, "roughness": 1.0}), Vector3(-0.18, 0.36 + h + 0.08, 0.16), Vector3.ZERO, Vector3(1.0, 0.45, 1.0))
		PixelArt.add_mesh(root, PixelArt.cylinder(0.02, 0.09, 0.38, 5), _crystal_teal_mat, Vector3(0.12, 0.36 + h + 0.28, 0.06), Vector3(0, 0, -14))
	# fallen column chunks on the outer apron
	for side in [-1.0, 1.0]:
		for k in 2:
			var z: float = 4.6 - k * 9.2 + (0.0 if side < 0.0 else -1.5)
			var x: float = side * _rng.randf_range(9.0, 9.7)
			_add_mesh(PixelArt.cylinder(0.3, 0.34, 1.25, 6), _stone_mat, Vector3(x, 0.28, z), Vector3(84, 25 + k * 50, 0), Vector3.ONE, "FallenColumn")


func _build_banners() -> void:
	var banners := [
		{"pos": Vector3(-7.65, 0, -3.45), "side": -1.0},
		{"pos": Vector3(7.65, 0, -8.55), "side": 1.0},
	]
	for b in banners:
		var root := Node3D.new()
		root.name = "BannerPole"
		root.position = b.pos
		add_child(root)
		var side: float = b.side
		# pole
		PixelArt.add_mesh(root, PixelArt.cylinder(0.075, 0.11, 4.5, 6), _wood_mat, Vector3(0, 2.25, 0))
		PixelArt.add_mesh(root, PixelArt.sphere(0.14, 6, 3), _trim_gold_mat, Vector3(0, 4.58, 0))
		PixelArt.add_mesh(root, PixelArt.cylinder(0.16, 0.2, 0.24, 6), _stone_dark_mat, Vector3(0, 0.12, 0))
		# crossbar pointing into the lane
		PixelArt.add_mesh(root, PixelArt.box(Vector3(1.0, 0.08, 0.08)), _wood_mat, Vector3(-side * 0.48, 4.28, 0.0))
		PixelArt.add_mesh(root, PixelArt.sphere(0.11, 5, 2), _trim_gold_mat, Vector3(-side * 0.98, 4.28, 0.0))
		# banner cloth
		var cloth := QuadMesh.new()
		cloth.size = Vector2(0.72, 1.08)
		cloth.material = _banner_mat
		var c := MeshInstance3D.new()
		c.name = "BannerCloth"
		c.mesh = cloth
		c.position = Vector3(-side * 0.5, 3.69, 0.06)
		c.rotation_degrees = Vector3(0, 0, 3.5 * side)
		root.add_child(c)
		# sway pivot stored for _process? keep static, cloth sways subtly via rotation
		_spin_nodes.append({"node": c, "base": c.rotation_degrees, "type": "banner", "phase": 0.8 if side < 0.0 else 2.9})


# ---------------------------------------------------------------------------
# Ambient dust + drifting embers
# ---------------------------------------------------------------------------
func _build_atmosphere() -> void:
	# slow blue dust motes over the whole diorama
	var dust := CPUParticles3D.new()
	dust.name = "DustMotes"
	dust.amount = 21 if OS.has_feature("web") else 52
	dust.lifetime = 10.0
	dust.preprocess = 10.0
	dust.randomness = 0.8
	dust.local_coords = true
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(13.6, 2.6, 15.5)
	dust.position = Vector3(0, 2.4, -3.5)
	dust.direction = Vector3(0, 1, 0)
	dust.spread = 35.0
	dust.initial_velocity_min = 0.04
	dust.initial_velocity_max = 0.2
	dust.gravity = Vector3(0, 0.025, 0)
	dust.scale_amount_min = 0.08
	dust.scale_amount_max = 0.18
	dust.color = Color(0.62, 0.82, 1.0, 0.42)
	dust.color_ramp = _soft_ramp()
	dust.mesh = PixelArt.particle_mesh(0.3, "glow_soft", true)
	add_child(dust)

	# warm embers drifting up from the lane edge braziers
	var embers := CPUParticles3D.new()
	embers.name = "Embers"
	embers.amount = 10 if OS.has_feature("web") else 24
	embers.lifetime = 3.4
	embers.preprocess = 3.4
	embers.randomness = 0.9
	embers.local_coords = true
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(7.6, 0.4, 13.0)
	embers.position = Vector3(0, 1.6, -4.0)
	embers.direction = Vector3(0, 1, 0)
	embers.spread = 28.0
	embers.initial_velocity_min = 0.35
	embers.initial_velocity_max = 1.0
	embers.gravity = Vector3(0, 0.35, 0)
	embers.scale_amount_min = 0.1
	embers.scale_amount_max = 0.22
	embers.color = Color(1.0, 0.66, 0.3, 0.9)
	embers.color_ramp = _soft_ramp()
	embers.mesh = PixelArt.particle_mesh(0.32, "spark", true)
	add_child(embers)


func _soft_ramp() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.82, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.0)
	])
	return g


func _process(delta: float) -> void:
	_t += delta
	var lamp_gain: float = 0.82 + 0.36 * _time_of_day
	var emis_gain: float = 0.88 + 0.34 * _time_of_day
	for entry in _pulse_mats:
		var mat: StandardMaterial3D = entry.mat
		mat.emission_energy_multiplier = (float(entry.base) + float(entry.amp) * sin(_t * float(entry.speed) + float(entry.phase))) * emis_gain
	for fl in _flames:
		var node: MeshInstance3D = fl.node
		var ph: float = fl.phase
		var bs: Vector2 = fl.base_scale
		var flick: float = 0.86 + 0.13 * sin(_t * 11.0 + ph) + 0.07 * sin(_t * 17.3 + ph * 1.9)
		node.scale = Vector3(bs.x * (0.94 + 0.1 * sin(_t * 9.1 + ph)), bs.y * flick, 1.0)
		node.position.y = fl.base_pos.y + 0.05 + 0.045 * sin(_t * 8.3 + ph * 2.1)
	for fl2 in _flicker_lights:
		var l: OmniLight3D = fl2.light
		if l == null or not is_instance_valid(l):
			continue
		l.light_energy = (float(fl2.base) + float(fl2.amp) * (0.6 * sin(_t * float(fl2.speed) + float(fl2.phase)) + 0.4 * sin(_t * float(fl2.speed) * 2.3 + float(fl2.phase) * 1.7))) * lamp_gain
	for dyn in _dynamic_lights:
		var dl: OmniLight3D = dyn.light
		if dl == null or not is_instance_valid(dl):
			continue
		dl.light_energy = float(dyn.base) * (1.0 + float(dyn.gain) * (_time_of_day - 0.25))
	if _portal_crystal != null:
		_portal_crystal.rotation.y = _t * 0.9
		_portal_eye.position.y = _portal_eye_base_y + sin(_t * 1.7) * 0.12
	if _portal_orbit != null:
		_portal_orbit.rotation.z = _t * 0.75
	if _portal_glow_mat != null:
		_portal_glow_mat.albedo_color = Color(0.82, 0.42, 1.0, 0.46 + 0.12 * sin(_t * 2.6))
	if _spawn_ring_mat != null:
		_spawn_ring_mat.albedo_color = Color(0.72, 0.42, 1.0, 0.28 + 0.12 * sin(_t * 2.2))
	for sp in _spin_nodes:
		var n: Node3D = sp.node
		if n == null or not is_instance_valid(n):
			continue
		var sp_type: String = str(sp.get("type", ""))
		if sp_type == "banner":
			var b: Vector3 = sp.base
			n.rotation_degrees = Vector3(b.x + sin(_t * 1.8 + float(sp.phase)) * 2.5, b.y + sin(_t * 1.1 + float(sp.phase)) * 5.0, b.z + sin(_t * 2.3 + float(sp.phase)) * 3.0)
		elif sp_type == "lantern":
			n.rotation_degrees = Vector3(sin(_t * 1.45 + float(sp.phase)) * 5.5, 0.0, sin(_t * 1.85 + float(sp.phase) * 1.4) * 3.8)
	_update_scroll_visuals(delta)


# ---------------------------------------------------------------------------
# Scrolling layout: pooled repeating corridor (6 x 9.2u tiles) + energy wall + gate seal
# ---------------------------------------------------------------------------
func _setup_scroll_materials() -> void:
	if _scroll_floor_mat != null:
		return
	_theme_floor_mats = []
	_theme_runner_mats = []
	_theme_apron_mats = []
	_theme_terrace_mats = []
	for ti in 7:
		_theme_floor_mats.append(_make_pbr_floor_mat(ti, 0))
		_theme_runner_mats.append(_make_pbr_floor_mat(ti, 1))
		_theme_apron_mats.append(_make_pbr_floor_mat(ti, 2))
		_theme_terrace_mats.append(_make_pbr_floor_mat(ti, 4))
	_scroll_floor_mat = _theme_floor_mats[0]
	_scroll_runner_mat = _theme_runner_mats[0]
	_scroll_apron_mat = _theme_apron_mats[0]
	_scroll_wing_mat = _theme_floor_mats[0]
	_scroll_floor_trim_mat = _make_pbr_inlay_mat()
	_scroll_cliff_mat = CC0Materials.pbr("rock_060", Color(1.0, 0.84, 0.88), {"triplanar": true, "uv_scale": 0.26, "roughness": 1.0, "normal_scale": 1.2})
	_scroll_cliff_far_mat = CC0Materials.pbr("rock_058", Color(0.62, 0.52, 0.72), {"triplanar": true, "uv_scale": 0.22, "roughness": 1.0, "normal_scale": 1.0})
	_theme_banner_mats = []
	_theme_crystal_mats = []
	_pbr_banner_mats = []
	for th in ArenaKit.THEMES:
		var bc: Color = th.banner
		var bh: Color = th.banner_hi
		var bm: ShaderMaterial = CC0Materials.banner_material(bc.lightened(0.05), (th.trim as Color).lerp(bh, 0.4), 0.2, _time_of_day)
		_theme_banner_mats.append(bm)
		_pbr_banner_mats.append(bm)
		var cc: Color = th.crystal
		_theme_crystal_mats.append(CC0Materials.pbr("ice_003", cc.lightened(0.12), {"triplanar": true, "uv_scale": 0.7, "roughness": 0.35, "emission": cc, "energy": 1.2}))
	_scroll_banner_warm_mat = CC0Materials.banner_material(Color(0.94, 0.72, 0.48), Color(0.95, 0.82, 0.55), 0.22, _time_of_day)
	_scroll_banner_violet_mat = CC0Materials.banner_material(Color(0.72, 0.55, 0.95), Color(0.9, 0.78, 0.5), 0.24, _time_of_day)
	_scroll_flame_mat = PixelArt.material(Color(1.0, 0.62, 0.28, 1.0), {"tex": "flame", "additive": true, "double_sided": true, "billboard": true, "mipmaps": true, "priority": 2})
	_scroll_embers_mat = CC0Materials.pbr("rock_030", Color(1.3, 0.6, 0.24), {"triplanar": true, "uv_scale": 0.8, "roughness": 0.8, "emission": Color("#ff7a24"), "energy": 2.3})
	_scroll_energy_mat = CC0Materials.pbr("ice_003", Color(0.39, 0.95, 0.9, 0.36), {"triplanar": true, "uv_scale": 0.8, "roughness": 0.4, "unshaded": true, "alpha": true, "double_sided": true, "emission": Color("#39d9cc"), "energy": 1.5})
	_scroll_energy_glow_mat = PixelArt.glow_material("glow_soft", Color(0.32, 0.95, 0.92, 0.12), {"vertex_color": false, "billboard": false, "priority": 2, "mipmaps": false})
	_scroll_gate_glow_mat = CC0Materials.pbr("ice_003", Color(0.72, 0.55, 1.0), {"triplanar": true, "uv_scale": 0.9, "roughness": 0.4, "emission": Color("#8a4cf0"), "energy": 1.4, "unshaded": true, "alpha": true, "double_sided": true})
	_scroll_lantern_mat = CC0Materials.pbr("ice_003", Color(1.0, 0.82, 0.54), {"triplanar": true, "uv_scale": 0.9, "roughness": 0.35, "emission": Color("#ff9a3d"), "energy": 3.4})
	_scroll_crystal_rose_mat = CC0Materials.pbr("ice_003", Color(1.0, 0.48, 0.85), {"triplanar": true, "uv_scale": 0.7, "roughness": 0.35, "emission": Color("#ff4fd8"), "energy": 1.3})
	_scroll_glow_warm_mat = PixelArt.glow_material("glow_soft", Color(1.0, 0.55, 0.22, 0.60), {"vertex_color": false, "billboard": true, "priority": 1})
	_scroll_glow_teal_mat = PixelArt.glow_material("glow_soft", Color(0.24, 0.86, 0.84, 0.42), {"vertex_color": false, "billboard": true, "priority": 1})
	_scroll_glow_violet_mat = PixelArt.glow_material("glow_soft", Color(0.68, 0.36, 1.0, 0.56), {"vertex_color": false, "billboard": true, "priority": 1})
	_scroll_glow_magenta_mat = PixelArt.glow_material("glow_soft", Color(1.0, 0.31, 0.84, 0.54), {"vertex_color": false, "billboard": true, "priority": 1})
	_scroll_glow_gold_mat = PixelArt.glow_material("glow_soft", Color(1.0, 0.78, 0.36, 0.56), {"vertex_color": false, "billboard": true, "priority": 1})
	_register_pulse(_scroll_lantern_mat, 3.4, 0.5, 2.1, 0.4)
	_register_pulse(_scroll_crystal_rose_mat, 1.3, 0.35, 2.4, 1.1)


## Called by CombatScene whenever the layout mode changes. FixedArena is untouched.
func set_scroll_layout(enabled: bool) -> void:
	if enabled:
		_ensure_scroll_arena()
	_layout_scroll = enabled
	if _fixed_root != null:
		_fixed_root.visible = not enabled
	if _scroll_root != null:
		_scroll_root.visible = enabled
	if _layout_scroll:
		set_scroll_gate_locked(false, false)


func is_scroll_layout() -> bool:
	return _layout_scroll


func _ensure_scroll_arena() -> void:
	if _scroll_built:
		return
	_scroll_built = true
	_setup_scroll_materials()
	_ensure_scroll_wing_meshes()
	_scroll_root = Node3D.new()
	_scroll_root.name = "ScrollArena"
	add_child(_scroll_root)
	_scroll_left_pivots.clear()
	_scroll_right_pivots.clear()
	_scroll_far_left_pivots.clear()
	_scroll_far_right_pivots.clear()
	# Seven pooled moving corridor tiles, seven deterministic side compositions cycling.
	for i in SCROLL_TILE_COUNT:
		var variant: int = i % SCROLL_SIDE_VARIANTS
		var tile := _build_scroll_tile(variant, i)
		var edge: float = float(SCROLL_TILE_START_EDGES[i])
		tile.position = Vector3(0.0, 0.0, edge + SCROLL_TILE_LEN * 0.5)
		_scroll_root.add_child(tile)
		_scroll_tiles.append(tile)
	_build_scroll_background()
	_build_scroll_far_layer()
	_build_scroll_atmosphere()
	_build_scroll_energy_wall()
	_build_scroll_gate_seal()
	set_scroll_lane_half_width(_scroll_lane_half)
	_apply_time_of_day()


## Width-anchored floor strips revealed as the side groups slide outward. UVs use world
## coordinates so the paving pattern continues seamlessly from the fixed lane floor.
func _scroll_floor_wing_mesh(side: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_l: float = SCROLL_TILE_LEN * 0.5
	var x0: float = SCROLL_FLOOR_WING_X0
	var x1: float = SCROLL_FLOOR_WING_X0 + SCROLL_FLOOR_WING_WIDTH
	var xs0: float = side * x0
	var xs1: float = side * x1
	# Keep consistent winding for +Y-facing quads regardless of mirrored side.
	var a0 := Vector3(minf(xs0, xs1), 0.0, -half_l)
	var a1 := Vector3(maxf(xs0, xs1), 0.0, -half_l)
	var a2 := Vector3(maxf(xs0, xs1), 0.0, half_l)
	var a3 := Vector3(minf(xs0, xs1), 0.0, half_l)
	var verts: Array[Vector3] = [a0, a1, a2, a0, a2, a3]
	for v in verts:
		st.set_normal(Vector3(0.0, 1.0, 0.0))
		st.set_uv(Vector2(v.x / TILE_PERIOD, (v.z + half_l) / TILE_PERIOD))
		st.add_vertex(v)
	return st.commit()


func _ensure_scroll_wing_meshes() -> void:
	if _scroll_wing_mesh_l != null and _scroll_wing_mesh_r != null:
		return
	_scroll_wing_mesh_l = _scroll_floor_wing_mesh(-1.0)
	_scroll_wing_mesh_r = _scroll_floor_wing_mesh(1.0)


## Moves the two side groups outward/inward without scaling any geometry. The fixed floor
## wings become visible in the gap, giving an in-world widening instead of a camera pullback.
func set_scroll_lane_half_width(half_w: float) -> void:
	_scroll_lane_half = clampf(half_w, SCROLL_BASE_LANE_HALF, SCROLL_BASE_LANE_HALF + SCROLL_MAX_WIDEN)
	var delta: float = _scroll_lane_half - SCROLL_BASE_LANE_HALF
	for n in _scroll_left_pivots:
		if n != null and is_instance_valid(n):
			n.position.x = -delta
	for n in _scroll_right_pivots:
		if n != null and is_instance_valid(n):
			n.position.x = delta
	# Distant layer follows at ~55% of the slide so depth stays layered and the outer
	# cliffs never swallow the far citadel silhouettes.
	var far_delta: float = delta * SCROLL_FAR_SHIFT_FRACTION
	for n in _scroll_far_left_pivots:
		if n != null and is_instance_valid(n):
			n.position.x = -far_delta
	for n in _scroll_far_right_pivots:
		if n != null and is_instance_valid(n):
			n.position.x = far_delta


func get_scroll_lane_half_width() -> float:
	return _scroll_lane_half


func _tile_mi(parent: Node, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, node_name: String = "", shadow: bool = false) -> MeshInstance3D:
	var mi := PixelArt.add_mesh(parent, mesh, mat, pos, rot, scl, node_name)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _scroll_hero_z(variant: int) -> float:
	return -0.35 + float(variant % 3) * 0.30


func _build_scroll_tile(variant: int, _index: int) -> Node3D:
	var tile := Node3D.new()
	tile.name = "ScrollTile_%d" % _index
	var rng := RandomNumberGenerator.new()
	rng.seed = 7710 + variant * 977
	var half_l: float = SCROLL_TILE_LEN * 0.5
	var hz: float = _scroll_hero_z(variant)
	var theme: Dictionary = ArenaKit.theme_for(variant)
	var floor_idx: int = variant % maxi(1, _theme_floor_mats.size())
	var lane_floor_mat: Material = _theme_floor_mats[floor_idx] if not _theme_floor_mats.is_empty() else _scroll_floor_mat
	var runner_mat: Material = _theme_runner_mats[floor_idx] if not _theme_runner_mats.is_empty() else _scroll_runner_mat
	var apron_mat: Material = _theme_apron_mats[floor_idx] if not _theme_apron_mats.is_empty() else _scroll_apron_mat
	# Anime-painted lane floor + centre runner (seamless 9.2u repeating pattern in shader).
	_tile_mi(tile, PixelArt.quad_plane(FLOOR_WIDTH, SCROLL_TILE_LEN), lane_floor_mat, Vector3(0, 0.0, 0), Vector3.ZERO, Vector3.ONE, "LaneFloor")
	_tile_mi(tile, PixelArt.quad_plane(3.16, SCROLL_TILE_LEN), runner_mat, Vector3(0, 0.015, 0), Vector3.ZERO, Vector3.ONE, "CenterRunner")
	# Low-relief coloured stone inlays / mosaics / rune seams (<=0.04 high, never block sight lines).
	var inlay_st := SurfaceTool.new()
	inlay_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaKit.floor_inlays(inlay_st, theme, variant, half_l)
	_tile_mi(tile, inlay_st.commit(), _scroll_floor_trim_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "FloorInlays", false)
	# Fixed extension floor strips (hidden under the shelves at base width, revealed as sides slide out).
	_ensure_scroll_wing_meshes()
	_tile_mi(tile, _scroll_wing_mesh_l, lane_floor_mat, Vector3(0.0, -0.0045, 0.0), Vector3.ZERO, Vector3.ONE, "FloorWingL")
	_tile_mi(tile, _scroll_wing_mesh_r, lane_floor_mat, Vector3(0.0, -0.0045, 0.0), Vector3.ZERO, Vector3.ONE, "FloorWingR")
	var left_root := Node3D.new()
	left_root.name = "ScrollSide_L"
	tile.add_child(left_root)
	_scroll_left_pivots.append(left_root)
	var right_root := Node3D.new()
	right_root.name = "ScrollSide_R"
	tile.add_child(right_root)
	_scroll_right_pivots.append(right_root)
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var host: Node3D = left_root if side < 0.0 else right_root
		_tile_mi(host, PixelArt.box(Vector3(0.24, 0.13, SCROLL_TILE_LEN + 0.06)), _stone_dark_mat, Vector3(side * 6.68, 0.065, 0), Vector3.ZERO, Vector3.ONE, "Curb", true)
		for bi in 4:
			var bz: float = -half_l + 1.15 + float(bi) * 2.3
			_tile_mi(host, PixelArt.box(Vector3(0.34, 0.2, 0.42)), _stone_mat, Vector3(side * 6.68, 0.1, bz), Vector3.ZERO, Vector3.ONE, "CurbBlock")
		# (removed: RuneTick / RuneTickNub glowing markers along the lane edge)
		# Low apron floor outside the curb (x 6.80..7.80): all ground-level clutter stands here.
		var apron_w: float = SCROLL_APRON_X1 - SCROLL_APRON_X0
		_tile_mi(host, PixelArt.quad_plane(apron_w, SCROLL_TILE_LEN), apron_mat, Vector3(side * (SCROLL_APRON_X0 + apron_w * 0.5), -0.0015, 0.0), Vector3.ZERO, Vector3.ONE, "ApronFloor")
		# Two clear solid tiers: inner plateau top y=1.30 (x 7.80..12.10), outer plateau top y=2.20 (x 12.10..16.80).
		var inner_w: float = SCROLL_INNER_SHELF_X1 - SCROLL_INNER_SHELF_X0
		var inner_h: float = SCROLL_INNER_SHELF_TOP + 0.70
		_tile_mi(host, PixelArt.box(Vector3(inner_w, inner_h, SCROLL_TILE_LEN + 0.24)), _scroll_cliff_mat, Vector3(side * (SCROLL_INNER_SHELF_X0 + inner_w * 0.5), (SCROLL_INNER_SHELF_TOP - 0.70) * 0.5, 0.0), Vector3.ZERO, Vector3.ONE, "CliffShelfInner", true)
		var outer_w: float = SCROLL_OUTER_SHELF_X1 - SCROLL_OUTER_SHELF_X0
		var outer_h: float = SCROLL_OUTER_SHELF_TOP + 0.60
		_tile_mi(host, PixelArt.box(Vector3(outer_w, outer_h, SCROLL_TILE_LEN + 0.24)), _scroll_cliff_far_mat, Vector3(side * (SCROLL_OUTER_SHELF_X0 + outer_w * 0.5), (SCROLL_OUTER_SHELF_TOP - 0.60) * 0.5, 0.0), Vector3.ZERO, Vector3.ONE, "CliffShelfFar", false)
		# Coloured faceted strata cladding over both lane-facing shelf walls.
		var facade_st := SurfaceTool.new()
		facade_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		ArenaKit.cliff_facade(facade_st, side, 7.82, 0.0, SCROLL_INNER_SHELF_TOP, half_l, theme, variant, variant * 31 + (3 if side > 0.0 else 7), 4, 8)
		ArenaKit.cliff_facade(facade_st, side, 12.12, SCROLL_INNER_SHELF_TOP, SCROLL_OUTER_SHELF_TOP, half_l, theme, variant + 2, variant * 37 + (11 if side > 0.0 else 17), 3, 8)
		_tile_mi(host, facade_st.commit(), _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "CliffFacade", false)
		_add_scroll_terrace_tops(host, side, variant)
		_scroll_curb_kit(host, side, variant, theme, rng)
		# Inner plateau rocks: exactly two columns, one in each z pocket outside the hero bay.
		for slot in 2:
			var base_r: float = rng.randf_range(0.76, 0.94)
			var zc: float = (hz - SCROLL_HERO_BAY_HALF - base_r - 0.24) if slot == 0 else (hz + SCROLL_HERO_BAY_HALF + base_r + 0.24)
			var cx_abs: float = 8.25 + base_r * 0.80 + rng.randf_range(0.0, 0.45)
			var height: float = rng.randf_range(1.45, 2.05)
			var shade: float = rng.randf_range(0.9, 1.06)
			var col_data: Dictionary = _make_rock_column(base_r, base_r * rng.randf_range(0.44, 0.60), height, 7, mix(theme.stone_dk, Color(0.24, 0.18, 0.26), 0.35) * shade, mix(theme.stone, theme.stone_hi, 0.5) * shade, mix(theme.moss, theme.moss_hi, 0.45) * shade)
			var ny: float = SCROLL_INNER_SHELF_TOP - 0.18
			_tile_mi(host, col_data.mesh, _rock_mat, Vector3(side * cx_abs, ny, zc), Vector3.ZERO, Vector3.ONE, "Cliff_L0", true)
			if (slot + variant + (0 if side < 0.0 else 1)) % 2 == 0:
				_add_tile_crystal(host, Vector3(side * cx_abs, ny, zc) + (col_data.top as Vector3), side, rng, rng.randf_range(0.58, 0.78), variant)
		# Outer plateau rocks: three evenly spaced columns (z spacing 3.15 > max diameter, no mutual overlap).
		for j in 3:
			var z1: float = -3.15 + float(j) * 3.15
			var r1: float = rng.randf_range(0.90, 1.14)
			var cx1: float = 12.25 + r1 + rng.randf_range(0.0, 0.65)
			var h1: float = rng.randf_range(2.1, 2.85)
			var sh1: float = rng.randf_range(0.84, 1.0)
			var cd1: Dictionary = _make_rock_column(r1, r1 * rng.randf_range(0.44, 0.60), h1, 8, mix(theme.stone_dk, theme.stone, 0.3) * sh1, mix(theme.stone, theme.stone_hi, 0.45) * sh1, mix(theme.moss, theme.stone_dk, 0.2) * sh1)
			var ny1: float = SCROLL_OUTER_SHELF_TOP - 0.18
			_tile_mi(host, cd1.mesh, _rock_mat, Vector3(side * cx1, ny1, z1), Vector3.ZERO, Vector3.ONE, "Cliff_L1", false)
			if j == 1 and (variant + (0 if side < 0.0 else 1)) % 3 == 0:
				_add_tile_crystal(host, Vector3(side * cx1, ny1, z1) + (cd1.top as Vector3), side, rng, rng.randf_range(0.62, 0.82), variant)
		# Distant ridge columns beyond the outer plateau.
		for j in 2:
			var z2: float = -2.35 + float(j) * 4.70
			var r2: float = rng.randf_range(1.30, 1.60)
			var cx2: float = 16.95 + r2 + rng.randf_range(0.0, 0.80)
			var h2: float = rng.randf_range(3.0, 3.9)
			var sh2: float = rng.randf_range(0.66, 0.82)
			var cd2: Dictionary = _make_rock_column(r2, r2 * rng.randf_range(0.4, 0.58), h2, 8, mix(theme.stone_dk, Color(0.14, 0.12, 0.22), 0.45) * sh2, mix(theme.stone, theme.stone_dk, 0.25) * sh2, mix(theme.moss, theme.stone_dk, 0.4) * sh2)
			_tile_mi(host, cd2.mesh, _rock_mat, Vector3(side * cx2, 1.32, z2), Vector3.ZERO, Vector3.ONE, "Cliff_L2", false)
		# One merged landmark + apron clutter batch per flank, plus sparse emissive accents.
		_add_scroll_side_scenery(host, side, variant, hz, rng)
	# Tall apron props (braziers / pillars / banners) are placed in their own reserved z slots.
	_scroll_tile_props(tile, variant, rng)
	return tile


func _scroll_curb_kit(host: Node3D, side: float, variant: int, theme: Dictionary, rng: RandomNumberGenerator) -> void:
	# Elevated balustrade posts + coloured rail caps along the curb, merged into one mesh.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone: Color = theme.stone
	var hi: Color = theme.stone_hi
	var dk: Color = theme.stone_dk
	var trim: Color = theme.trim
	var half_l: float = SCROLL_TILE_LEN * 0.5
	var xs: float = side * 6.69
	var post_z: Array[float] = [-half_l + 1.2, -half_l + 3.45, -half_l + 5.75, half_l - 1.2]
	for i in post_z.size():
		var z: float = post_z[i]
		ArenaKit.chamfered_box(st, Vector3(xs, 0.255, z), Vector3(0.34, 0.25, 0.38), Vector3(0, 6.0 * side, 0), mix(stone, dk, 0.35), 0.05, hi)
		ArenaKit.chamfered_box(st, Vector3(xs, 0.415, z), Vector3(0.42, 0.08, 0.46), Vector3.ZERO, trim if (i + variant) % 2 == 0 else hi, 0.03)
		if (i + variant) % 3 == 0:
			ArenaKit.crystal(st, Vector3(xs, 0.46, z), 0.44, 0.11, 6, Vector3(0, 25.0 * float(i), 0), theme.crystal, theme.crystal_hi)
		else:
			ArenaKit.prism(st, Vector3(xs, 0.45, z), 0.15, 0.05, 0.28, 6, Vector3.ZERO, mix(stone, hi, 0.4), theme.crystal_hi, false)
	# rail beams between posts (low, outside the lane)
	for i in range(post_z.size() - 1):
		var a := Vector3(xs, 0.23, post_z[i] + 0.20)
		var b := Vector3(xs, 0.23, post_z[i + 1] - 0.20)
		ArenaKit.beam(st, a, b, 0.10, 0.10, mix(dk, stone, 0.55), Vector3(0, 1, 0))
		ArenaKit.beam(st, a + Vector3(0, -0.075, 0), b + Vector3(0, -0.075, 0), 0.045, 0.055, trim if i % 2 == 0 else theme.moss_hi, Vector3(0, 1, 0))
	_tile_mi(host, st.commit(), _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "CurbBalustrade", false)


func _add_tile_crystal(tile: Node3D, top: Vector3, _side: float, rng: RandomNumberGenerator, scl: float, variant: int) -> void:
	var theme: Dictionary = ArenaKit.theme_for(variant)
	var mat: StandardMaterial3D = _theme_crystal_mats[variant % _theme_crystal_mats.size()]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaKit.crystal_cluster(st, top, scl * 0.72, theme.crystal, theme.crystal_hi, variant * 53 + int(absf(top.x) * 10.0) + 3, 4)
	_tile_mi(tile, st.commit(), mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "CliffCrystal", false)


func _add_scroll_brazier(tile: Node3D, pos: Vector3, seed_v: int, variant: int = 0) -> void:
	var root := Node3D.new()
	root.name = "ScrollBrazier"
	root.position = pos
	tile.add_child(root)
	var theme: Dictionary = ArenaKit.theme_for(variant + seed_v)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaKit.chamfered_box(st, Vector3(0, 0.11, 0), Vector3(1.02, 0.22, 1.02), Vector3.ZERO, theme.stone_dk, 0.06, theme.stone_hi)
	ArenaKit.prism(st, Vector3(0, 0.22, 0), 0.54, 0.44, 0.16, 10, Vector3.ZERO, theme.stone, theme.stone_hi, true)
	ArenaKit.prism(st, Vector3(0, 0.38, 0), 0.28, 0.42, 0.56, 10, Vector3.ZERO, mix(theme.stone, theme.stone_dk, 0.28), theme.stone_hi, true)
	ArenaKit.prism(st, Vector3(0, 0.94, 0), 0.50, 0.50, 0.09, 10, Vector3.ZERO, theme.trim, theme.stone_hi, false)
	ArenaKit.prism(st, Vector3(0, 1.03, 0), 0.56, 0.36, 0.24, 10, Vector3.ZERO, theme.metal, theme.trim, true)
	ArenaKit.prism(st, Vector3(0, 1.27, 0), 0.42, 0.46, 0.08, 10, Vector3.ZERO, theme.trim, theme.stone_hi, true)
	for k in 6:
		var a: float = TAU * float(k) / 6.0 + 0.2
		var p0 := Vector3(cos(a) * 0.46, 1.02, sin(a) * 0.46)
		var p1 := Vector3(cos(a) * 0.60, 1.40, sin(a) * 0.60)
		ArenaKit.beam(st, p0, p1, 0.075, 0.075, theme.trim if k % 2 == 0 else theme.metal, Vector3(0, 1, 0))
	_tile_mi(root, st.commit(), _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "BrazierKit", true)
	_tile_mi(root, PixelArt.cylinder(0.36, 0.40, 0.08, 10), _scroll_embers_mat, Vector3(0, 1.32, 0))
	var flame_set := [
		[Vector3(0.0, 1.92, 0.0), Vector2(1.05, 1.25)],
		[Vector3(-0.2, 1.72, -0.05), Vector2(0.62, 0.8)],
		[Vector3(0.22, 1.70, 0.06), Vector2(0.55, 0.72)],
		[Vector3(-0.05, 2.12, 0.02), Vector2(0.42, 0.62)],
	]
	for fi in flame_set.size():
		var fs: Array = flame_set[fi]
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		qm.material = _scroll_flame_mat
		var q := _tile_mi(root, qm, _scroll_flame_mat, fs[0], Vector3.ZERO, Vector3((fs[1] as Vector2).x, (fs[1] as Vector2).y, 1.0), "ScrollFlame")
		q.set_meta("flame_phase", float(seed_v) + float(fi) * 1.9)


func _add_scroll_pillar(tile: Node3D, pos: Vector3, h: float, tilt: float, variant: int = 0, rng: RandomNumberGenerator = null) -> void:
	var root := Node3D.new()
	root.name = "ScrollPillar"
	root.position = pos
	tile.add_child(root)
	var theme: Dictionary = ArenaKit.theme_for(variant + int(absf(pos.x) * 3.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var theme_idx: int = (variant + (0 if pos.x < 0.0 else 1)) % 7
	var th: Dictionary = ArenaKit.theme_for(theme_idx)
	ArenaKit.column(st, Vector3.ZERO, h, 0.34, th.stone, th.stone_hi, th.stone_dk, 10, (variant + int(absf(pos.x) * 7.0)) % 3 == 0, rng, Vector3(0, 0, tilt * 0.65))
	# carved rune band + perched crystal
	ArenaKit.prism(st, Vector3(0.0, 0.58 + h * 0.52, 0.0), 0.40, 0.40, 0.10, 10, Vector3.ZERO, th.trim, th.stone_hi, true)
	ArenaKit.crystal(st, Vector3(0.03, 1.10 + h, 0.02), 0.44, 0.10, 6, Vector3(0, 25.0 * tilt, -12.0), th.crystal, th.crystal_hi)
	_tile_mi(root, st.commit(), _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "PillarKit", true)
	_tile_mi(root, PixelArt.box(Vector3(0.10, 0.36, 0.045)), _rune_teal_mat if variant % 2 == 0 else _rune_gold_mat, Vector3(0.17, 0.62 + h * 0.5, 0.33), Vector3(0, 0, 8.0), Vector3.ONE, "PillarRune")


func _add_scroll_banner_post(tile: Node3D, pos: Vector3, side: float, rng: RandomNumberGenerator, variant: int = 0) -> void:
	var root := Node3D.new()
	root.name = "ScrollBanner"
	root.position = pos
	tile.add_child(root)
	var theme: Dictionary = ArenaKit.theme_for(variant + (0 if side < 0.0 else 2))
	var theme_idx: int = (variant + (0 if side < 0.0 else 2)) % 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaKit.chamfered_box(st, Vector3(0, 0.12, 0), Vector3(0.52, 0.24, 0.52), Vector3.ZERO, theme.stone_dk, 0.05, theme.stone_hi)
	ArenaKit.prism(st, Vector3(0, 0.24, 0), 0.20, 0.14, 0.20, 8, Vector3.ZERO, theme.stone, theme.stone_hi, true)
	ArenaKit.prism(st, Vector3(0, 0.42, 0), 0.075, 0.055, 3.55, 8, Vector3.ZERO, theme.wood, theme.wood_hi, true)
	ArenaKit.prism(st, Vector3(0, 3.97, 0), 0.10, 0.13, 0.14, 8, Vector3.ZERO, theme.trim, theme.stone_hi, true)
	ArenaKit.crystal(st, Vector3(0, 4.10, 0), 0.40, 0.11, 6, Vector3(0, 30.0, 0), theme.crystal, theme.crystal_hi)
	# arm + support scrollwork extending toward the lane; x stays inside the apron
	ArenaKit.beam(st, Vector3(0, 3.70, 0), Vector3(-side * 0.84, 3.70, 0), 0.075, 0.075, theme.wood_hi, Vector3(0, 1, 0))
	ArenaKit.beam(st, Vector3(0, 3.18, 0), Vector3(-side * 0.42, 3.68, 0), 0.055, 0.055, theme.trim, Vector3(0, 1, 0))
	ArenaKit.chamfered_box(st, Vector3(-side * 0.84, 3.70, 0), Vector3(0.12, 0.18, 0.12), Vector3.ZERO, theme.trim, 0.03)
	_tile_mi(root, st.commit(), _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "BannerPostKit", true)
	var pivot := Node3D.new()
	pivot.name = "SideBannerPivot"
	pivot.position = Vector3(-side * 0.42, 3.64, 0.04)
	root.add_child(pivot)
	var cmat: Material = _theme_banner_mats[theme_idx] if not _theme_banner_mats.is_empty() else _banner_mat
	var cloth := QuadMesh.new()
	cloth.size = Vector2(0.66, 1.05)
	cloth.material = cmat
	_tile_mi(pivot, cloth, cmat, Vector3(0, -0.55, 0.02), Vector3.ZERO, Vector3.ONE, "BannerCloth")
	var tab := QuadMesh.new()
	tab.size = Vector2(0.38, 0.66)
	tab.material = _banner_mat
	_tile_mi(pivot, tab, _banner_mat, Vector3(0, -0.42, 0.045), Vector3.ZERO, Vector3.ONE, "BannerTabard")
	_tile_mi(pivot, PixelArt.box(Vector3(0.055, 0.14, 0.05)), _trim_gold_mat, Vector3(-0.29, -1.13, 0.03), Vector3(0, 0, 12.0), Vector3.ONE, "BannerTasselL")
	_tile_mi(pivot, PixelArt.box(Vector3(0.055, 0.14, 0.05)), _trim_gold_mat, Vector3(0.29, -1.13, 0.03), Vector3(0, 0, -12.0), Vector3.ONE, "BannerTasselR")
	_spin_nodes.append({"node": pivot, "base": Vector3.ZERO, "type": "banner", "phase": rng.randf() * TAU})


func _scroll_tile_props(tile: Node3D, variant: int, rng: RandomNumberGenerator) -> void:
	# Reserved tall-prop slots at z = +/-3.55 on the apron; low walls/clutter live in the gaps (z -2.1..2.1).
	var left_kinds: Array = [
		["brazier", "pillar"], ["pillar", "banner"], ["brazier", "pillar"], ["banner", "brazier"],
		["pillar", "brazier"], ["brazier", "banner"], ["pillar", "banner"],
	]
	var right_kinds: Array = [
		["pillar", "banner"], ["brazier", "pillar"], ["banner", "brazier"], ["brazier", "pillar"],
		["brazier", "banner"], ["pillar", "brazier"], ["brazier", "pillar"],
	]
	for si in 2:
		var side: float = -1.0 if si == 0 else 1.0
		var host: Node3D = tile.get_node_or_null("ScrollSide_L") if si == 0 else tile.get_node_or_null("ScrollSide_R")
		if host == null:
			host = tile
		var kinds: Array = left_kinds[variant % left_kinds.size()] if si == 0 else right_kinds[variant % right_kinds.size()]
		for zi in 2:
			var zpos: float = -3.55 if zi == 0 else 3.55
			var kind: String = str(kinds[zi])
			if kind == "brazier":
				_add_scroll_brazier(host, Vector3(side * 7.24, 0.0, zpos), variant * 4 + si * 2 + zi, variant)
			elif kind == "pillar":
				_add_scroll_pillar(host, Vector3(side * 7.30, 0.0, zpos), rng.randf_range(1.45, 1.95), side * rng.randf_range(3.0, 5.5), variant, rng)
			else:
				_add_scroll_banner_post(host, Vector3(side * 7.52, 0.0, zpos), side, rng, variant)


# ---------------------------------------------------------------------------
# Merged low-poly mesh helpers (one static SurfaceTool batch per flank per tile)
# ---------------------------------------------------------------------------
func _sst_vertex(st: SurfaceTool, v: Vector3, n: Vector3, c: Color, uv: Vector2) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.set_uv(uv)
	st.add_vertex(v)


func _sst_oriented_box(st: SurfaceTool, center: Vector3, size: Vector3, basis: Basis, col: Color) -> void:
	var h: Vector3 = size * 0.5
	var corners: Array[Vector3] = [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	var faces: Array = [
		[0, 1, 2, 3, Vector3(0, 0, -1)], [4, 7, 6, 5, Vector3(0, 0, 1)],
		[0, 3, 7, 4, Vector3(-1, 0, 0)], [1, 5, 6, 2, Vector3(1, 0, 0)],
		[0, 4, 5, 1, Vector3(0, -1, 0)], [3, 2, 6, 7, Vector3(0, 1, 0)],
	]
	for f in faces:
		var idx: Array = f
		var wn: Vector3 = basis * (idx[4] as Vector3)
		var uvs: Array[Vector2] = [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]
		var vi: Array[int] = [int(idx[0]), int(idx[1]), int(idx[2]), int(idx[0]), int(idx[2]), int(idx[3])]
		var ui: Array[int] = [0, 1, 2, 0, 2, 3]
		for k in 6:
			var local: Vector3 = corners[vi[k]]
			_sst_vertex(st, center + basis * local, wn, col, uvs[ui[k]] * maxf(0.5, maxf(size.x, maxf(size.y, size.z)) * 0.5))


func _sst_box(st: SurfaceTool, center: Vector3, size: Vector3, rot_deg: Vector3, col: Color) -> void:
	var basis := Basis.from_euler(rot_deg * (PI / 180.0))
	_sst_oriented_box(st, center, size, basis, col)


func _sst_beam_axis(st: SurfaceTool, p0: Vector3, p1: Vector3, thick: float, depth: float, col: Color, ref_axis: Vector3) -> void:
	var d: Vector3 = p1 - p0
	var l: float = d.length()
	if l < 0.001:
		return
	var bx: Vector3 = d / l
	var bz: Vector3 = ref_axis - bx * bx.dot(ref_axis)
	if bz.length_squared() < 0.0001:
		bz = Vector3(1, 0, 0) - bx * bx.x
	bz = bz.normalized()
	var by: Vector3 = bz.cross(bx).normalized()
	var b := Basis()
	b.x = bx
	b.y = by
	b.z = bz
	_sst_oriented_box(st, (p0 + p1) * 0.5, Vector3(l + thick * 0.4, thick, depth), b, col)


func _sst_beam(st: SurfaceTool, p0: Vector3, p1: Vector3, thick: float, depth: float, col: Color) -> void:
	_sst_beam_axis(st, p0, p1, thick, depth, col, Vector3(0, 0, 1))


func _sst_prism(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, sides: int, rot_deg: Vector3, col: Color, cap_top: bool = true) -> void:
	var basis := Basis.from_euler(rot_deg * (PI / 180.0))
	var n: int = maxi(3, sides)
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i in n:
		var a: float = TAU * float(i) / float(n)
		bot.append(Vector3(cos(a) * r0, 0.0, sin(a) * r0))
		top.append(Vector3(cos(a) * r1, h, sin(a) * r1))
	for i in n:
		var j: int = (i + 1) % n
		var am: float = TAU * (float(i) + 0.5) / float(n)
		var nl := Vector3(cos(am), (r0 - r1) / maxf(h, 0.001), sin(am)).normalized()
		var wn: Vector3 = basis * nl
		var quad: Array[Vector3] = [bot[i], bot[j], top[j], top[i]]
		var qidx: Array[int] = [0, 1, 2, 0, 2, 3]
		var quv: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k in 6:
			_sst_vertex(st, base + basis * quad[qidx[k]], wn, col, quv[qidx[k]])
	if cap_top:
		var cn: Vector3 = basis * Vector3(0, 1, 0)
		var cpos: Vector3 = base + basis * Vector3(0, h, 0)
		for i in n:
			var j: int = (i + 1) % n
			var a0: float = TAU * float(i) / float(n)
			var a1: float = TAU * float(j) / float(n)
			_sst_vertex(st, cpos, cn, col.lightened(0.06), Vector2(0.5, 0.5))
			_sst_vertex(st, base + basis * top[i], cn, col, Vector2(cos(a0) * 0.5 + 0.5, sin(a0) * 0.5 + 0.5))
			_sst_vertex(st, base + basis * top[j], cn, col, Vector2(cos(a1) * 0.5 + 0.5, sin(a1) * 0.5 + 0.5))


func _sst_rib_arc(st: SurfaceTool, side: float, center_abs_x: float, rx: float, ry: float, y0: float, z: float, depth: float, thick: float, col: Color, a0: float, a1: float, segs: int, skip_from: int = -1, skip_to: int = -1) -> void:
	var pts: Array[Vector3] = []
	for i in segs + 1:
		var a: float = lerpf(a0, a1, float(i) / float(segs))
		pts.append(Vector3(side * (center_abs_x + cos(a) * rx), y0 + sin(a) * ry, z))
	for i in segs:
		if skip_from >= 0 and i >= skip_from and i <= skip_to:
			continue
		var shade: float = 0.92 + 0.08 * sin(float(i) * 1.7 + z)
		_sst_beam(st, pts[i], pts[i + 1], thick, depth, col * shade)


func _sst_z_arch(st: SurfaceTool, side: float, x_abs: float, z0: float, z1: float, y_base: float, rise: float, thick: float, depth: float, col: Color, skip_seg: int = -1, segs: int = 6) -> void:
	var pts: Array[Vector3] = []
	for i in segs + 1:
		var t: float = float(i) / float(segs)
		pts.append(Vector3(side * x_abs, y_base + sin(t * PI) * rise, lerpf(z0, z1, t)))
	for i in segs:
		if i == skip_seg:
			continue
		var shade: float = 0.92 + 0.08 * sin(float(i) * 1.9)
		_sst_beam_axis(st, pts[i], pts[i + 1], thick, depth, col * shade, Vector3(1, 0, 0))


# ---------------------------------------------------------------------------
# Hero landmarks: every base starts on the inner plateau (y=1.30) inside the
# reserved hero bay [hz-2.10, hz+2.10], x in [7.80, 12.10].
# ---------------------------------------------------------------------------
func _sst_colossus(st: SurfaceTool, side: float, variant: int, hz: float, stone: Color, stone_hi: Color, stone_dk: Color, gold: Color) -> void:
	var b: float = SCROLL_INNER_SHELF_TOP
	var zc: float = hz + (float(variant % 3) - 1.0) * 0.12
	_sst_box(st, Vector3(side * 10.05, b + 0.30, zc), Vector3(2.7, 0.60, 2.45), Vector3(0, 8, 0), stone_dk)
	_sst_box(st, Vector3(side * 10.0, b + 0.68, zc), Vector3(2.15, 0.18, 2.0), Vector3(0, 8, 0), stone)
	_sst_box(st, Vector3(side * 9.96, b + 1.70, zc), Vector3(1.55, 1.8, 1.15), Vector3(0, 12, -6.0 * side), stone.lerp(stone_hi, 0.3))
	_sst_box(st, Vector3(side * 9.78, b + 2.90, zc + 0.02), Vector3(2.25, 1.05, 1.2), Vector3(4, 16, -8.0 * side), stone_hi)
	_sst_box(st, Vector3(side * 9.38, b + 3.72, zc + 0.06), Vector3(0.95, 0.82, 0.9), Vector3(6, 20, -14.0 * side), stone_hi.lightened(0.08))
	_sst_box(st, Vector3(side * 9.28, b + 4.18, zc + 0.08), Vector3(1.08, 0.22, 0.72), Vector3(0, 20, -18.0 * side), stone_dk)
	_sst_box(st, Vector3(side * 8.94, b + 2.62, zc + 0.44), Vector3(0.64, 1.6, 0.62), Vector3(-10, 18, 12.0 * side), stone)
	_sst_box(st, Vector3(side * 8.68, b + 1.78, zc + 0.68), Vector3(0.56, 1.05, 0.56), Vector3(15, 18, 8.0 * side), stone.lerp(stone_hi, 0.35))
	_sst_box(st, Vector3(side * 10.92, b + 2.52, zc - 0.55), Vector3(1.2, 1.45, 1.0), Vector3(10, -16, 9.0 * side), stone_dk.lerp(stone, 0.45))
	_sst_box(st, Vector3(side * 9.7, b + 3.34, zc + 0.44), Vector3(1.5, 0.16, 0.18), Vector3(8, 16, -8.0 * side), gold)
	_sst_box(st, Vector3(side * 9.12, b + 3.78, zc + 0.48), Vector3(0.42, 0.12, 0.12), Vector3(0, 20, -14.0 * side), gold)
	_sst_box(st, Vector3(side * 8.72, b + 0.34, zc - 1.15), Vector3(0.95, 0.68, 0.78), Vector3(8, 30, -12), stone_dk.lerp(stone, 0.3))


func _sst_ribs(st: SurfaceTool, side: float, hz: float, bone: Color, dark: Color) -> void:
	var b: float = SCROLL_INNER_SHELF_TOP
	var y0: float = b + 0.08
	for ri in 4:
		var rz: float = hz + (-1.53 + float(ri) * 1.02)
		var rx: float = 2.00 + (0.05 if ri % 2 == 0 else 0.0)
		var ry: float = 2.95 + float(ri % 2) * 0.24
		var skip_from: int = 2 if ri == 1 else (0 if ri == 3 else -1)
		var skip_to: int = 3 if ri == 1 else (1 if ri == 3 else -1)
		_sst_rib_arc(st, side, 10.0, rx, ry, y0, rz, 0.34, 0.30, bone.darkened(0.07 * float(ri)), 0.04, PI - 0.08, 9, skip_from, skip_to)
		_sst_box(st, Vector3(side * (10.0 + rx), b + 0.22, rz), Vector3(0.42, 0.42, 0.42), Vector3(0, float(ri) * 17.0, 10), bone.darkened(0.12))
		_sst_box(st, Vector3(side * (10.0 - rx * 0.90), b + 0.34, rz), Vector3(0.36, 0.36, 0.36), Vector3(5, float(ri) * 23.0, -12), dark.lerp(bone, 0.4))
	_sst_box(st, Vector3(side * 10.0, b + 3.08, hz - 0.86), Vector3(0.40, 0.34, 1.72), Vector3(0, 0, side * 4.0), bone.darkened(0.16))
	_sst_box(st, Vector3(side * 10.0, b + 3.00, hz + 0.98), Vector3(0.36, 0.30, 1.55), Vector3(0, 0, side * 7.0), bone.darkened(0.24))
	for k in 3:
		var sh: float = 0.70 if k != 1 else 0.84
		_sst_prism(st, Vector3(side * (10.0 + float(k) * 0.12), b + 3.20, hz - 1.25 + float(k) * 1.10), 0.15, 0.02, sh, 4, Vector3(0, 0, -6.0 * side), bone.darkened(0.08), true)


func _sst_aqueduct(st: SurfaceTool, side: float, hz: float, stone: Color, stone_hi: Color, stone_dk: Color, moss: Color, gold: Color) -> void:
	var b: float = SCROLL_INNER_SHELF_TOP
	var x_abs: float = 10.0
	var z0: float = hz - 1.5
	var z1: float = hz + 1.5
	for pz in [z0, z1]:
		_sst_box(st, Vector3(side * x_abs, b + 0.22, float(pz)), Vector3(1.12, 0.44, 1.12), Vector3.ZERO, stone_dk)
		_sst_box(st, Vector3(side * x_abs, b + 0.54, float(pz)), Vector3(0.90, 0.22, 0.90), Vector3.ZERO, stone_dk.lightened(0.08))
		_sst_box(st, Vector3(side * x_abs, b + 1.42, float(pz)), Vector3(0.68, 1.78, 0.68), Vector3(0, 6.0 * side, 0), stone)
		_sst_box(st, Vector3(side * x_abs, b + 2.41, float(pz)), Vector3(0.98, 0.22, 0.98), Vector3.ZERO, stone_hi)
	_sst_z_arch(st, side, x_abs, z0, z1, b + 2.42, 0.74, 0.28, 0.48, stone.darkened(0.04), 3, 6)
	_sst_box(st, Vector3(side * x_abs, b + 3.24, hz - 0.82), Vector3(0.96, 0.28, 1.5), Vector3(0, 0, side * 2.0), stone_dk.lightened(0.14))
	_sst_box(st, Vector3(side * x_abs, b + 3.22, hz + 0.80), Vector3(0.96, 0.28, 1.48), Vector3(0, 0, -side * 3.0), stone_dk.lightened(0.10))
	_sst_box(st, Vector3(side * 9.24, b + 2.96, hz - 0.15), Vector3(1.55, 0.18, 0.18), Vector3(0, 0, side * 3.0), stone_dk.lightened(0.1))
	_sst_box(st, Vector3(side * 11.25, b + 0.17, hz + 1.35), Vector3(0.85, 0.34, 1.1), Vector3(12, 18.0 * side, -8.0 * side), stone_dk.lerp(stone, 0.4))
	_sst_box(st, Vector3(side * x_abs, b + 2.46, hz - 0.02), Vector3(0.52, 0.26, 0.34), Vector3.ZERO, gold)
	_sst_box(st, Vector3(side * (x_abs - 0.38), b + 1.35, z0), Vector3(0.12, 0.8, 0.5), Vector3.ZERO, moss.darkened(0.1))


func _sst_shrine(st: SurfaceTool, side: float, hz: float, stone: Color, stone_hi: Color, stone_dk: Color, moss: Color, gold: Color, iron: Color) -> void:
	var b: float = SCROLL_INNER_SHELF_TOP
	var zc: float = hz
	_sst_box(st, Vector3(side * 10.0, b + 0.22, zc), Vector3(3.0, 0.44, 2.9), Vector3.ZERO, stone_dk)
	_sst_box(st, Vector3(side * 9.9, b + 0.53, zc), Vector3(2.35, 0.18, 2.45), Vector3.ZERO, stone)
	for px_abs in [9.05, 10.95]:
		for pz in [zc - 1.05, zc + 1.05]:
			var broken: bool = float(px_abs) > 10.5 and float(pz) > zc
			var ph: float = 1.55 if broken else 2.55
			_sst_box(st, Vector3(side * float(px_abs), b + 0.79, float(pz)), Vector3(0.80, 0.34, 0.80), Vector3.ZERO, stone_dk)
			_sst_box(st, Vector3(side * float(px_abs), b + 0.96 + ph * 0.5, float(pz)), Vector3(0.58, ph, 0.58), Vector3(0, float(pz) * 4.0, 0), stone.lerp(stone_hi, 0.3))
			_sst_box(st, Vector3(side * float(px_abs), b + 0.96 + ph + 0.11, float(pz)), Vector3(0.82, 0.22, 0.82), Vector3(0, 0, side * 11.0 if broken else 0), stone_dk if broken else gold.darkened(0.1))
	_sst_box(st, Vector3(side * 10.0, b + 3.88, zc - 1.05), Vector3(2.65, 0.30, 0.46), Vector3.ZERO, stone_dk.lightened(0.1))
	_sst_box(st, Vector3(side * 9.5, b + 3.86, zc + 1.05), Vector3(1.45, 0.28, 0.44), Vector3(0, 0, -5.0 * side), stone_dk)
	_sst_box(st, Vector3(side * 9.05, b + 4.17, zc), Vector3(0.40, 0.26, 2.55), Vector3.ZERO, stone_hi.darkened(0.25))
	_sst_box(st, Vector3(side * 10.0, b + 0.84, zc), Vector3(1.10, 0.44, 0.86), Vector3(0, 10.0 * side, 0), stone)
	_sst_box(st, Vector3(side * 10.0, b + 1.12, zc), Vector3(0.92, 0.14, 0.70), Vector3(0, 10.0 * side, 0), gold.darkened(0.1))
	for k in 4:
		_sst_box(st, Vector3(side * 10.45, b + 3.60 - float(k) * 0.26, zc - 1.05), Vector3(0.10, 0.20, 0.10), Vector3(0, float(k % 2) * 90.0, 0), iron)
	_sst_box(st, Vector3(side * 10.45, b + 2.42, zc - 1.05), Vector3(0.42, 0.50, 0.42), Vector3(0, 45, 0), iron)
	_sst_prism(st, Vector3(side * 10.5, b + 0.62, zc + 0.70), 0.2, 0.25, 0.5, 6, Vector3.ZERO, stone_dk.lerp(moss, 0.25), true)


func _sst_geode_obelisk(st: SurfaceTool, side: float, hz: float, stone: Color, stone_hi: Color, stone_dk: Color, moss: Color, gold: Color) -> void:
	var b: float = SCROLL_INNER_SHELF_TOP
	for k in 6:
		if k == 4:
			continue
		var a: float = TAU * float(k) / 6.0
		_sst_box(st, Vector3(side * (10.0 + cos(a) * 1.25), b + 0.16, hz + sin(a) * 1.08), Vector3(0.7, 0.32, 0.62), Vector3(0, rad_to_deg(a) + 90.0, 0), stone_dk.lerp(stone, 0.45))
	_sst_prism(st, Vector3(side * 10.18, b + 0.32, hz), 0.58, 0.44, 1.35, 4, Vector3(0, 45, -4.0 * side), stone, true)
	_sst_prism(st, Vector3(side * 10.3, b + 1.67, hz), 0.42, 0.24, 2.45, 4, Vector3(0, 63, -7.0 * side), stone.lerp(stone_hi, 0.35), true)
	_sst_prism(st, Vector3(side * 10.62, b + 4.12, hz), 0.20, 0.03, 0.65, 4, Vector3(0, 63, -18.0 * side), stone_hi, true)
	_sst_box(st, Vector3(side * 10.34, b + 1.65, hz + 0.02), Vector3(0.78, 0.15, 0.78), Vector3(0, 45, -4.0 * side), gold)
	_sst_prism(st, Vector3(side * 10.62, b + 0.20, hz - 1.05), 0.44, 0.32, 0.9, 4, Vector3(0, 30, 6.0 * side), stone_dk.lerp(stone, 0.55), true)
	_sst_prism(st, Vector3(side * 10.78, b + 1.10, hz - 1.05), 0.30, 0.08, 1.35, 4, Vector3(0, 42, 16.0 * side), stone, true)
	_sst_prism(st, Vector3(side * 10.12, b + 0.18, hz - 0.25), 0.30, 0.06, 2.1, 5, Vector3(8, 20, 22.0 * side), moss.lerp(Color(0.35, 0.55, 0.85), 0.6), true)
	_sst_prism(st, Vector3(side * 10.32, b + 0.15, hz - 0.78), 0.25, 0.05, 1.55, 5, Vector3(-10, 55, 28.0 * side), stone_dk.lerp(stone_hi, 0.45), true)
	_sst_prism(st, Vector3(side * 10.62, b + 0.14, hz + 0.95), 0.28, 0.06, 1.8, 5, Vector3(14, 80, 14.0 * side), Color(0.36, 0.32, 0.64).lerp(stone_hi, 0.35), true)
	_sst_box(st, Vector3(side * 8.7, b + 0.18, hz - 1.45), Vector3(0.85, 0.4, 1.1), Vector3(4, 16, 6.0 * side), stone_dk.lerp(moss, 0.35))


func _sst_beast_skull(st: SurfaceTool, side: float, hz: float, bone: Color, bone_hi: Color, bone_dk: Color, stone_dk: Color, moss: Color, gold: Color) -> void:
	var b: float = SCROLL_INNER_SHELF_TOP
	var zc: float = hz
	_sst_box(st, Vector3(side * 10.05, b + 0.22, zc), Vector3(3.1, 0.44, 2.8), Vector3(0, 4.0 * side, 0), stone_dk)
	_sst_box(st, Vector3(side * 10.0, b + 0.50, zc), Vector3(2.6, 0.20, 2.35), Vector3.ZERO, stone_dk.lerp(moss, 0.2))
	_sst_box(st, Vector3(side * 10.08, b + 1.32, zc), Vector3(2.05, 1.28, 1.65), Vector3(2, 8.0 * side, -7.0 * side), bone)
	_sst_box(st, Vector3(side * 9.52, b + 1.02, zc + 0.18), Vector3(1.18, 0.62, 1.35), Vector3(0, 4.0 * side, 10.0 * side), bone_hi)
	_sst_box(st, Vector3(side * 9.8, b + 1.64, zc + 0.72), Vector3(1.9, 0.26, 0.40), Vector3(0, 0, -9.0 * side), bone_hi)
	_sst_box(st, Vector3(side * 10.85, b + 1.05, zc - 0.22), Vector3(0.78, 0.95, 1.1), Vector3(6, 12.0 * side, 8.0 * side), bone.darkened(0.08))
	_sst_box(st, Vector3(side * 9.62, b + 0.54, zc + 0.55), Vector3(1.25, 0.28, 1.2), Vector3(0, 0, 4.0 * side), bone_dk)
	for k in 4:
		_sst_prism(st, Vector3(side * (9.22 + float(k) * 0.22), b + 1.02, zc + 0.78), 0.085, 0.02, 0.36, 4, Vector3(180, 0, 8.0 * side), bone_hi, true)
	# Curved horns: inner horn toward lane, outer horn outward; both stay inside the shelf bay.
	_sst_beam(st, Vector3(side * 9.55, b + 1.95, zc + 0.05), Vector3(side * 9.20, b + 2.45, zc + 0.04), 0.42, 0.46, bone_dk)
	_sst_beam(st, Vector3(side * 9.20, b + 2.45, zc + 0.04), Vector3(side * 8.96, b + 3.05, zc + 0.08), 0.30, 0.34, bone)
	_sst_beam(st, Vector3(side * 8.96, b + 3.05, zc + 0.08), Vector3(side * 8.94, b + 3.52, zc + 0.14), 0.16, 0.20, bone_hi)
	_sst_beam(st, Vector3(side * 10.82, b + 1.88, zc + 0.05), Vector3(side * 11.30, b + 2.42, zc + 0.02), 0.42, 0.46, bone_dk)
	_sst_beam(st, Vector3(side * 11.30, b + 2.42, zc + 0.02), Vector3(side * 11.56, b + 3.02, zc + 0.06), 0.28, 0.32, bone)
	_sst_beam(st, Vector3(side * 11.56, b + 3.02, zc + 0.06), Vector3(side * 11.62, b + 3.42, zc + 0.12), 0.15, 0.18, bone_hi)
	_sst_box(st, Vector3(side * 9.72, b + 1.84, zc + 0.52), Vector3(0.50, 0.14, 0.16), Vector3(0, 0, -10.0 * side), gold)
	_sst_box(st, Vector3(side * 8.68, b + 0.24, zc - 1.1), Vector3(0.85, 0.48, 0.9), Vector3(6, 24.0 * side, -8.0 * side), stone_dk.lerp(moss, 0.35))


func _sst_bell_tower(st: SurfaceTool, side: float, hz: float, stone: Color, stone_hi: Color, stone_dk: Color, gold: Color, iron: Color) -> void:
	var b: float = SCROLL_INNER_SHELF_TOP
	var zc: float = hz
	_sst_box(st, Vector3(side * 10.0, b + 0.20, zc), Vector3(2.8, 0.40, 2.5), Vector3.ZERO, stone_dk)
	_sst_box(st, Vector3(side * 10.0, b + 0.46, zc), Vector3(2.2, 0.14, 1.9), Vector3.ZERO, stone)
	for px_abs in [9.0, 11.0]:
		var ph: float = 2.45 if float(px_abs) < 10.0 else 2.20
		_sst_box(st, Vector3(side * float(px_abs), b + 0.72, zc), Vector3(0.82, 0.38, 0.82), Vector3.ZERO, stone_dk)
		_sst_box(st, Vector3(side * float(px_abs), b + 0.91 + ph * 0.5, zc), Vector3(0.56, ph, 0.56), Vector3(0, 4.0 * side, 0), stone.lerp(stone_hi, 0.3))
		_sst_box(st, Vector3(side * float(px_abs), b + 0.91 + ph + 0.12, zc), Vector3(0.84, 0.24, 0.84), Vector3.ZERO, gold.darkened(0.1))
	# Top beam rests on the tall inner column; a timber corbel lifts the outer end to meet it.
	_sst_box(st, Vector3(side * 11.0, b + 3.44, zc), Vector3(0.62, 0.26, 0.72), Vector3.ZERO, stone_dk)
	_sst_box(st, Vector3(side * 10.0, b + 3.60, zc), Vector3(2.50, 0.28, 0.54), Vector3.ZERO, stone_dk.lightened(0.1))
	_sst_box(st, Vector3(side * 9.72, b + 3.88, zc), Vector3(1.75, 0.20, 1.25), Vector3(0, 0, -4.0 * side), stone_dk.lightened(0.14))
	_sst_box(st, Vector3(side * 10.95, b + 3.80, zc + 0.08), Vector3(0.88, 0.18, 1.0), Vector3(0, 0, 9.0 * side), stone_dk)
	# Hanging bronze bell + clapper.
	_sst_box(st, Vector3(side * 10.0, b + 3.40, zc + 0.36), Vector3(0.08, 0.22, 0.08), Vector3.ZERO, iron)
	_sst_prism(st, Vector3(side * 10.0, b + 2.76, zc + 0.36), 0.44, 0.20, 0.62, 7, Vector3(0, 15.0 * side, 0), gold.darkened(0.28), true)
	_sst_prism(st, Vector3(side * 10.0, b + 2.68, zc + 0.36), 0.10, 0.05, 0.16, 5, Vector3.ZERO, iron, true)
	# Inner banner bracket, outer broken chain and fallen block.
	_sst_box(st, Vector3(side * 8.78, b + 3.12, zc + 0.42), Vector3(0.95, 0.14, 0.14), Vector3.ZERO, stone_dk.lightened(0.1))
	_sst_box(st, Vector3(side * 11.36, b + 3.04, zc + 0.42), Vector3(1.05, 0.14, 0.14), Vector3.ZERO, stone_dk.lightened(0.1))
	for k in 3:
		_sst_box(st, Vector3(side * 10.62, b + 3.25 - float(k) * 0.22, zc - 0.35), Vector3(0.09, 0.18, 0.09), Vector3(0, float(k % 2) * 90.0, 0), iron)
	_sst_box(st, Vector3(side * 8.65, b + 0.22, zc - 0.95), Vector3(0.90, 0.44, 1.0), Vector3(8, 24.0 * side, -10.0 * side), stone_dk.lerp(stone, 0.35))


func _add_scroll_side_scenery(tile: Node3D, side: float, variant: int, hz: float, rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var theme: Dictionary = ArenaKit.theme_for(variant)
	var stone: Color = mix(theme.stone, theme.stone_hi, 0.22)
	var stone_hi: Color = theme.stone_hi
	var stone_dk: Color = theme.stone_dk
	var bone: Color = theme.bone
	var bone_hi: Color = theme.bone.lerp(Color(1.0, 0.98, 0.92), 0.45)
	var bone_dk: Color = mix(theme.stone_dk, theme.wood, 0.42)
	var wood: Color = theme.wood
	var wood_hi: Color = theme.wood_hi
	var iron: Color = theme.metal
	var moss: Color = theme.moss
	var moss_hi: Color = theme.moss_hi
	var gold: Color = theme.trim
	var b1: float = SCROLL_INNER_SHELF_TOP
	var b2: float = SCROLL_OUTER_SHELF_TOP
	# Plateau front lips + coloured rune inlays on the cliff faces (flush, non-overlapping).
	_sst_box(st, Vector3(side * 7.86, b1 - 0.08, 0.0), Vector3(0.16, 0.20, SCROLL_TILE_LEN - 0.10), Vector3.ZERO, stone_dk.lerp(moss, 0.4))
	_sst_box(st, Vector3(side * 12.16, b2 - 0.08, 0.0), Vector3(0.16, 0.20, SCROLL_TILE_LEN - 0.10), Vector3.ZERO, stone_dk.lerp(moss, 0.28))
	for r in 2:
		var zr: float = (-2.65 if r == 0 else 2.65) + float(variant % 3 - 1) * 0.15
		var rcol: Color = gold if (r + variant + (0 if side < 0.0 else 1)) % 2 == 0 else Color(0.32, 0.84, 0.82)
		_sst_box(st, Vector3(side * 7.795, 0.80, zr), Vector3(0.045, 0.36, 0.52), Vector3.ZERO, rcol)
	_sst_box(st, Vector3(side * 12.105, 1.68, 2.85 if variant % 2 == 0 else -2.85), Vector3(0.045, 0.30, 0.56), Vector3.ZERO, Color(0.86, 0.52, 0.96))
	# Apron retaining-wall segments at z = +/-1.45 (centre gap reserved for low clutter).
	for wi in 2:
		var zc: float = -1.45 if wi == 0 else 1.45
		var wl: float = rng.randf_range(0.92, 1.18)
		var wh: float = rng.randf_range(0.42, 0.68) + (0.10 if wi == 1 and variant % 2 == 0 else 0.0)
		_sst_box(st, Vector3(side * 7.56, wh * 0.5, zc), Vector3(0.28, wh, wl), Vector3(0, rng.randf_range(-2.5, 2.5), rng.randf_range(-3, 3)), stone.lerp(stone_dk, rng.randf_range(0.25, 0.55)))
		_sst_box(st, Vector3(side * 7.55, wh + 0.055, zc), Vector3(0.40, 0.11, wl * 0.94), Vector3(0, 0, rng.randf_range(-3, 3)), stone_hi.lerp(moss_hi, 0.35))
	# Pebble pairs at z = +/-2.48 (between walls and the tall props at +/-3.55).
	for pi in 2:
		var pz: float = -2.48 if pi == 0 else 2.48
		for q in 2:
			var rr: float = 0.17 + 0.06 * float(q)
			_sst_box(st, Vector3(side * (7.46 + float(q) * 0.18), rr * 0.55, pz + (float(q) - 0.5) * 0.28), Vector3(rr * 1.5, rr, rr * 1.7), Vector3(12, float(q) * 35.0, 18), stone_dk.lerp(moss, 0.25 if q == 0 else 0.45))
	# One low clutter piece at centre z=0 (between the two wall segments).
	var ctype: int = (variant + (0 if side < 0.0 else 1)) % 4
	if ctype == 0:
		_sst_prism(st, Vector3(side * 7.46, 0.0, 0.0), 0.18, 0.24, 0.55, 6, Vector3.ZERO, stone_dk.lerp(stone, 0.4), true)
		_sst_box(st, Vector3(side * 7.46, 0.585, 0.0), Vector3(0.42, 0.07, 0.42), Vector3.ZERO, gold.darkened(0.1))
	elif ctype == 1:
		_sst_box(st, Vector3(side * 7.46, 0.21, 0.0), Vector3(0.46, 0.42, 0.44), Vector3(0, 10.0 * side, 0), wood.lerp(stone, 0.15))
		_sst_box(st, Vector3(side * 7.46, 0.43, 0.0), Vector3(0.50, 0.045, 0.48), Vector3(0, 10.0 * side, 0), wood_hi)
		_sst_box(st, Vector3(side * 7.46, 0.58, 0.05), Vector3(0.34, 0.28, 0.32), Vector3(0, -14.0 * side, 0), wood.lerp(moss, 0.2))
	elif ctype == 2:
		_sst_prism(st, Vector3(side * 7.46, 0.0, 0.0), 0.26, 0.22, 0.28, 6, Vector3.ZERO, stone_dk.lerp(moss, 0.3), true)
		_sst_box(st, Vector3(side * 7.46, 0.29, 0.0), Vector3(0.44, 0.06, 0.44), Vector3.ZERO, gold.darkened(0.15))
		_sst_prism(st, Vector3(side * 7.46, 0.31, 0.0), 0.11, 0.02, 0.52, 4, Vector3(0, 45, 4.0 * side), Color(0.40, 0.82, 0.82), true)
	else:
		_sst_box(st, Vector3(side * 7.46, 0.18, 0.0), Vector3(0.42, 0.36, 0.5), Vector3(0, 20.0 * side, 8.0 * side), stone_hi.darkened(0.1))
		_sst_prism(st, Vector3(side * 7.50, 0.34, 0.06), 0.12, 0.03, 0.34, 5, Vector3(0, 0, 14.0 * side), moss_hi, true)
	# Ivy roots hanging over the cliff face at z = +/-2.88 (clear of walls, pebbles and tall props).
	for rr_i in 2:
		var rz0: float = -2.88 if rr_i == 0 else 2.88
		_sst_beam(st, Vector3(side * 7.86, b1 - 0.02, rz0), Vector3(side * 7.72, 0.52, rz0 + 0.12 * float(rr_i * 2 - 1)), 0.10, 0.12, moss.darkened(0.12))
	# Hero landmark: 12 families; right flank is shifted by 6 so both sides differ.
	var hero_type: int = (variant if side < 0.0 else (variant + 6) % 12) % 12
	match hero_type:
		0:
			_sst_colossus(st, side, variant, hz, stone, stone_hi, stone_dk, gold)
		1:
			_sst_ribs(st, side, hz, bone, stone_dk)
		2:
			_sst_aqueduct(st, side, hz, stone, stone_hi, stone_dk, moss, gold)
		3:
			_sst_shrine(st, side, hz, stone, stone_hi, stone_dk, moss, gold, iron)
		4:
			_sst_geode_obelisk(st, side, hz, stone, stone_hi, stone_dk, moss, gold)
		5:
			_sst_beast_skull(st, side, hz, bone, bone_hi, bone_dk, stone_dk, moss, gold)
		6:
			_sst_bell_tower(st, side, hz, stone, stone_hi, stone_dk, gold, iron)
		7:
			ArenaKit.hero_sun_altar(st, side, hz, b1, theme, variant)
		8:
			ArenaKit.hero_grand_arch(st, side, hz, b1, theme, variant)
		9:
			ArenaKit.hero_guardian_statue(st, side, hz, b1, theme, variant)
		10:
			ArenaKit.hero_crystal_organ(st, side, hz, b1, theme, variant)
		11:
			if (variant + (0 if side < 0.0 else 1)) % 2 == 0:
				ArenaKit.hero_forge_shrine(st, side, hz, b1, theme, variant)
			else:
				ArenaKit.hero_fungal_grove(st, side, hz, b1, theme, variant)
	# Extra coloured dedication plinth / rune tablets at the hero-bay edges.
	for k in 2:
		var zz: float = hz + (-1.08 if k == 0 else 1.08)
		ArenaKit.rune_stele(st, Vector3(side * 8.55, b1, zz), 0.26, 1.05 + 0.25 * float((variant + k) % 3), stone, stone_hi, theme.rune if (k + variant) % 2 == 0 else gold, gold, 18.0 * side)
	var mesh: ArrayMesh = st.commit()
	_tile_mi(tile, mesh, _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "SideBatch_L" if side < 0.0 else "SideBatch_R", false)
	_add_scroll_side_extras(tile, side, variant, hero_type, hz, rng)


func _add_scroll_glow(tile: Node3D, pos: Vector3, size: float, mat: StandardMaterial3D, node_name: String) -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.material = mat
	_tile_mi(tile, qm, mat, pos, Vector3.ZERO, Vector3.ONE, node_name)


func _add_scroll_crystal_cluster(tile: Node3D, origin: Vector3, scl: float, color_mode: int, rng: RandomNumberGenerator) -> void:
	var theme: Dictionary = ArenaKit.theme_for(color_mode)
	var mat: StandardMaterial3D = _theme_crystal_mats[color_mode % _theme_crystal_mats.size()]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaKit.crystal_cluster(st, origin, scl, theme.crystal, theme.crystal_hi, color_mode * 97 + int(absf(origin.x) * 13.0), 5)
	_tile_mi(tile, st.commit(), mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "SideCrystal", false)
	var glow_list: Array = [_scroll_glow_teal_mat, _scroll_glow_violet_mat, _scroll_glow_magenta_mat, _scroll_glow_gold_mat]
	var glow: StandardMaterial3D = glow_list[color_mode % glow_list.size()]
	var qm := QuadMesh.new()
	qm.size = Vector2(2.1 * scl, 2.1 * scl)
	qm.material = glow
	_tile_mi(tile, qm, glow, origin + Vector3(0, 0.55 * scl, 0), Vector3.ZERO, Vector3.ONE, "SideCrystalGlow")


func _add_scroll_banner(tile: Node3D, top_pos: Vector3, side: float, rng: RandomNumberGenerator, theme_variant: int = -1) -> void:
	var pivot := Node3D.new()
	pivot.name = "SideBannerPivot"
	pivot.position = top_pos
	tile.add_child(pivot)
	_tile_mi(pivot, PixelArt.box(Vector3(0.82, 0.06, 0.06)), _trim_gold_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "BannerRod")
	_tile_mi(pivot, PixelArt.sphere(0.075, 6, 2), _trim_gold_mat, Vector3(0.42, 0, 0), Vector3.ZERO, Vector3.ONE, "BannerFinial")
	var cloth := QuadMesh.new()
	cloth.size = Vector2(0.68, 1.10)
	var cmat: Material = _scroll_banner_violet_mat if side < 0.0 else _scroll_banner_warm_mat
	if theme_variant >= 0 and not _theme_banner_mats.is_empty():
		cmat = _theme_banner_mats[theme_variant % _theme_banner_mats.size()]
	cloth.material = cmat
	_tile_mi(pivot, cloth, cmat, Vector3(0, -0.58, 0.03), Vector3.ZERO, Vector3.ONE, "BannerCloth")
	# layered over-tabard + two tassels for a richer cloth silhouette
	var tab := QuadMesh.new()
	tab.size = Vector2(0.40, 0.72)
	var tmat: Material = _banner_mat
	tab.material = tmat
	_tile_mi(pivot, tab, tmat, Vector3(0, -0.48, 0.055), Vector3.ZERO, Vector3.ONE, "BannerTabard")
	_tile_mi(pivot, PixelArt.box(Vector3(0.06, 0.14, 0.05)), _trim_gold_mat, Vector3(-0.30, -1.18, 0.04), Vector3(0, 0, 12.0), Vector3.ONE, "BannerTasselL")
	_tile_mi(pivot, PixelArt.box(Vector3(0.06, 0.14, 0.05)), _trim_gold_mat, Vector3(0.30, -1.18, 0.04), Vector3(0, 0, -12.0), Vector3.ONE, "BannerTasselR")
	_spin_nodes.append({"node": pivot, "base": Vector3.ZERO, "type": "banner", "phase": rng.randf() * TAU})


func _add_scroll_lantern(tile: Node3D, top_pos: Vector3, chain_len: float, rng: RandomNumberGenerator, theme_variant: int = -1) -> void:
	var pivot := Node3D.new()
	pivot.name = "SideLanternPivot"
	pivot.position = top_pos
	tile.add_child(pivot)
	var links: int = 4
	var chain_span: float = chain_len * 0.56
	for i in links:
		var ly: float = -chain_span * (float(i) + 0.5) / float(links)
		_tile_mi(pivot, PixelArt.box(Vector3(0.11, 0.23, 0.11)), _iron_mat, Vector3(0, ly, 0), Vector3(0, float(i % 2) * 90.0, 0), Vector3.ONE, "LanternChain")
	var cy: float = -(chain_span + 0.31)
	_tile_mi(pivot, PixelArt.box(Vector3(0.48, 0.09, 0.48)), _trim_gold_mat, Vector3(0, cy + 0.31, 0), Vector3.ZERO, Vector3.ONE, "LanternCap")
	_tile_mi(pivot, PixelArt.box(Vector3(0.38, 0.07, 0.38)), _iron_mat, Vector3(0, cy - 0.31, 0), Vector3.ZERO, Vector3.ONE, "LanternBase")
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_tile_mi(pivot, PixelArt.box(Vector3(0.055, 0.62, 0.055)), _iron_mat, Vector3(float(sx) * 0.22, cy, float(sz) * 0.22), Vector3.ZERO, Vector3.ONE, "LanternPost")
	_tile_mi(pivot, PixelArt.sphere(0.19, 7, 3), _scroll_lantern_mat, Vector3(0, cy, 0), Vector3.ZERO, Vector3(1.0, 1.15, 1.0), "LanternCore")
	var qm := QuadMesh.new()
	qm.size = Vector2(1.25, 1.25)
	qm.material = _scroll_glow_warm_mat
	_tile_mi(pivot, qm, _scroll_glow_warm_mat, Vector3(0, cy, 0), Vector3.ZERO, Vector3.ONE, "LanternGlow")
	if not OS.has_feature("web"):
		var light := OmniLight3D.new()
		light.name = "LanternLight"
		light.light_color = Color("#ff9b4a")
		light.light_energy = 1.15
		light.omni_range = 4.6
		light.omni_attenuation = 1.8
		light.shadow_enabled = false
		light.position = Vector3(0, cy, 0.25)
		pivot.add_child(light)
		_register_dynamic_light(light, 1.15, 0.32)
	_spin_nodes.append({"node": pivot, "base": Vector3.ZERO, "type": "lantern", "phase": rng.randf() * TAU})


func _add_scroll_side_extras(tile: Node3D, side: float, variant: int, hero_type: int, hz: float, rng: RandomNumberGenerator) -> void:
	var b: float = SCROLL_INNER_SHELF_TOP
	# Low crystal beds at the bay edges (same spots for every hero, never inside the landmark).
	var edge_mode_a: int = (variant + (0 if side < 0.0 else 1)) % 3
	_add_scroll_crystal_cluster(tile, Vector3(side * 8.48, b + 0.10, hz - 0.92), 0.72, edge_mode_a, rng)
	if hero_type != 1 and hero_type != 4 and hero_type != 5:
		_add_scroll_crystal_cluster(tile, Vector3(side * 8.48, b + 0.10, hz + 0.92), 0.62, (edge_mode_a + 1) % 3, rng)
	match hero_type:
		0:
			var zc: float = hz + (float(variant % 3) - 1.0) * 0.12
			_tile_mi(tile, PixelArt.box(Vector3(0.21, 0.075, 0.10)), _rune_teal_mat, Vector3(side * 9.18, b + 3.78, zc + 0.54), Vector3(0, 0, -14.0 * side), Vector3.ONE, "ColossusEye")
			_tile_mi(tile, PixelArt.box(Vector3(0.21, 0.075, 0.10)), _rune_teal_mat, Vector3(side * 9.58, b + 3.78, zc + 0.54), Vector3(0, 0, -14.0 * side), Vector3.ONE, "ColossusEye")
			_tile_mi(tile, PixelArt.box(Vector3(0.38, 0.11, 0.1)), _rune_gold_mat, Vector3(side * 9.34, b + 3.02, zc + 0.64), Vector3(0, 0, -8.0 * side), Vector3.ONE, "ColossusCrest")
			_add_scroll_glow(tile, Vector3(side * 9.38, b + 3.82, zc + 0.66), 1.3, _scroll_glow_teal_mat, "ColossusEyeGlow")
			_add_scroll_glow(tile, Vector3(side * 9.34, b + 3.08, zc + 0.68), 0.7, _scroll_glow_gold_mat, "ColossusCrestGlow")
		1:
			_tile_mi(tile, PixelArt.box(Vector3(0.20, 0.18, 0.34)), _rune_teal_mat, Vector3(side * 10.0, b + 3.26, hz - 0.86), Vector3(10, 0, 0), Vector3.ONE, "SpineRune")
			_tile_mi(tile, PixelArt.box(Vector3(0.18, 0.16, 0.30)), _rune_gold_mat, Vector3(side * 10.0, b + 3.20, hz + 0.98), Vector3(10, 0, 0), Vector3.ONE, "SpineRune")
			_add_scroll_glow(tile, Vector3(side * 10.0, b + 3.36, hz - 0.86), 1.15, _scroll_glow_teal_mat, "SpineGlow")
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.5, b + 0.08, hz + 0.92), 0.8, 1, rng)
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.45, b + 0.08, hz - 1.02), 0.66, 0, rng)
		2:
			_tile_mi(tile, PixelArt.box(Vector3(0.36, 0.18, 0.62)), _rune_gold_mat, Vector3(side * 10.0, b + 3.40, hz - 0.02), Vector3(0, 0, 0), Vector3.ONE, "KeystoneRune")
			_add_scroll_glow(tile, Vector3(side * 10.0, b + 3.46, hz - 0.02), 0.9, _scroll_glow_gold_mat, "KeystoneGlow")
			_add_scroll_banner(tile, Vector3(side * 8.28, b + 2.86, hz - 0.15), side, rng)
		3:
			_add_scroll_lantern(tile, Vector3(side * 9.38, b + 3.72, hz - 1.05), 1.45, rng)
			_add_scroll_banner(tile, Vector3(side * 8.95, b + 4.02, hz - 0.55), side, rng)
			_add_scroll_banner(tile, Vector3(side * 8.95, b + 4.02, hz + 0.55), side, rng)
			_tile_mi(tile, PixelArt.box(Vector3(0.38, 0.10, 0.52)), _rune_gold_mat, Vector3(side * 10.0, b + 1.2, hz), Vector3(0, 10.0 * side, 0), Vector3.ONE, "AltarRune")
			_add_scroll_glow(tile, Vector3(side * 10.0, b + 1.28, hz), 0.85, _scroll_glow_gold_mat, "AltarGlow")
			_add_scroll_crystal_cluster(tile, Vector3(side * 10.55, b + 0.64, hz + 0.72), 0.64, 0, rng)
		4:
			var main_mode: int = 1 if side > 0.0 else 0
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.78, b + 0.10, hz + 0.52), 1.05, main_mode, rng)
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.52, b + 0.10, hz - 0.92), 0.8, 2 if side > 0.0 else 1, rng)
			_tile_mi(tile, PixelArt.box(Vector3(0.14, 0.84, 0.14)), _rune_gold_mat if main_mode == 0 else _rune_teal_mat, Vector3(side * 10.36, b + 2.18, hz + 0.26), Vector3(0, 0, -7.0 * side), Vector3.ONE, "ObeliskSeam")
			_add_scroll_glow(tile, Vector3(side * 10.4, b + 2.2, hz + 0.4), 1.0, _scroll_glow_gold_mat if main_mode == 0 else _scroll_glow_teal_mat, "ObeliskSeamGlow")
		5:
			var eye_mat: StandardMaterial3D = _rune_teal_mat if side < 0.0 else _scroll_crystal_rose_mat
			var eye_glow: StandardMaterial3D = _scroll_glow_teal_mat if side < 0.0 else _scroll_glow_magenta_mat
			for ex_abs in [9.42, 10.22]:
				_tile_mi(tile, PixelArt.box(Vector3(0.48, 0.34, 0.12)), _iron_mat, Vector3(side * float(ex_abs), b + 1.46, hz + 0.84), Vector3(0, 0, -8.0 * side), Vector3.ONE, "SkullSocket")
				_tile_mi(tile, PixelArt.box(Vector3(0.25, 0.15, 0.07)), eye_mat, Vector3(side * float(ex_abs), b + 1.46, hz + 0.91), Vector3(0, 0, -8.0 * side), Vector3.ONE, "SkullEye")
			_add_scroll_glow(tile, Vector3(side * 9.82, b + 1.5, hz + 0.98), 1.25, eye_glow, "SkullEyeGlow")
			_tile_mi(tile, PixelArt.box(Vector3(0.14, 0.14, 0.1)), _rune_gold_mat, Vector3(side * 9.8, b + 2.02, hz + 0.74), Vector3(0, 0, -10.0 * side), Vector3.ONE, "SkullBrowRune")
			_add_scroll_glow(tile, Vector3(side * 9.8, b + 2.05, hz + 0.82), 0.7, _scroll_glow_gold_mat, "SkullBrowGlow")
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.48, b + 0.10, hz + 0.95), 0.68, 1, rng)
		6:
			_tile_mi(tile, PixelArt.box(Vector3(0.46, 0.14, 0.12)), _rune_gold_mat, Vector3(side * 10.0, b + 3.60, hz + 0.31), Vector3.ZERO, Vector3.ONE, "TowerRune")
			_add_scroll_glow(tile, Vector3(side * 10.0, b + 2.95, hz + 0.72), 1.35, _scroll_glow_warm_mat, "BellGlow")
			_add_scroll_banner(tile, Vector3(side * 8.42, b + 3.02, hz + 0.42), side, rng)
			_add_scroll_banner(tile, Vector3(side * 11.68, b + 2.94, hz + 0.42), side, rng)
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.48, b + 0.10, hz - 0.95), 0.68, 2, rng)
			if not OS.has_feature("web"):
				var light := OmniLight3D.new()
				light.name = "BellGlowLight"
				light.light_color = Color("#ffb45c")
				light.light_energy = 1.1
				light.omni_range = 4.8
				light.omni_attenuation = 1.8
				light.shadow_enabled = false
				light.position = Vector3(side * 10.0, b + 2.95, hz + 0.5)
				tile.add_child(light)
				_register_dynamic_light(light, 1.1)
		_:
			# New landmark families (7..11): themed aura glow, crystal beds, banner and soft lantern light.
			var extra_theme: Dictionary = ArenaKit.theme_for(variant)
			var glows_extra: Array = [_scroll_glow_warm_mat, _scroll_glow_teal_mat, _scroll_glow_violet_mat, _scroll_glow_magenta_mat, _scroll_glow_gold_mat]
			var gmat: StandardMaterial3D = glows_extra[(variant + (0 if side < 0.0 else 2)) % glows_extra.size()]
			_add_scroll_glow(tile, Vector3(side * 10.0, b + 2.65, hz + 0.45), 2.6, gmat, "HeroAuraGlow")
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.48, b + 0.08, hz + 1.0), 0.74, (variant + 3) % 7, rng)
			_add_scroll_banner(tile, Vector3(side * 8.42, b + 3.05, hz - 0.78), side, rng, variant)
			_add_scroll_lantern(tile, Vector3(side * 9.3, b + 3.9, hz + 0.95), 1.25, rng, variant)
			if not OS.has_feature("web"):
				var l2 := OmniLight3D.new()
				l2.name = "HeroGlowLight"
				l2.light_color = (extra_theme.crystal_hi as Color).lerp(Color("#ffbe6a"), 0.35)
				l2.light_energy = 1.0
				l2.omni_range = 5.0
				l2.omni_attenuation = 1.8
				l2.shadow_enabled = false
				l2.position = Vector3(side * 10.0, b + 2.7, hz + 0.55)
				tile.add_child(l2)
				_register_dynamic_light(l2, 1.0)


func _build_scroll_far_layer() -> void:
	# Slow 0.22x parallax layer: giant distant citadel spires, arches and coloured beacons.
	var rng := RandomNumberGenerator.new()
	rng.seed = 88421
	var glows: Array = [_scroll_glow_violet_mat, _scroll_glow_teal_mat, _scroll_glow_gold_mat, _scroll_glow_magenta_mat]
	for i in SCROLL_TILE_COUNT:
		var far := Node3D.new()
		far.name = "ScrollFar_%d" % i
		var z0: float = -18.6 + float(i) * SCROLL_TILE_LEN
		far.position = Vector3(0, 0, z0)
		_scroll_root.add_child(far)
		for side_v in [-1.0, 1.0]:
			var side: float = float(side_v)
			var flank := Node3D.new()
			flank.name = "FarFlank_L" if side < 0.0 else "FarFlank_R"
			far.add_child(flank)
			if side < 0.0:
				_scroll_far_left_pivots.append(flank)
			else:
				_scroll_far_right_pivots.append(flank)
			var theme: Dictionary = ArenaKit.theme_for(i + (0 if side < 0.0 else 2))
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			ArenaKit.far_citadel(st, side, theme, i + (0 if side < 0.0 else 3), rng)
			var mesh: ArrayMesh = st.commit()
			_tile_mi(flank, mesh, _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "FarSilhouettes", false)
			var gmat: StandardMaterial3D = glows[(i + (0 if side < 0.0 else 1)) % glows.size()]
			var qm := QuadMesh.new()
			qm.size = Vector2(2.4, 2.4)
			qm.material = gmat
			_tile_mi(flank, qm, gmat, Vector3(side * (20.2 + float(i % 3) * 0.7), 9.2 + float(i % 3) * 1.3, float(i % 5 - 2) * 0.9), Vector3.ZERO, Vector3.ONE, "FarBeacon")
		_scroll_far_tiles.append(far)


func _build_scroll_atmosphere() -> void:
	# Four side-only emitters (two per flank) keep the center lane clear and add warm/cool colour drift.
	var specs: Array = [
		[-1.0, 11.3, 2.2, 16, Color(0.38, 0.92, 0.94, 0.52), 0.28, "glow_soft"],
		[-1.0, 10.4, 3.0, 9, Color(0.72, 0.48, 1.0, 0.44), 0.22, "glow_soft"],
		[1.0, 11.3, 2.1, 16, Color(1.0, 0.66, 0.34, 0.52), 0.28, "glow_soft"],
		[1.0, 10.4, 3.1, 9, Color(1.0, 0.42, 0.82, 0.40), 0.22, "glow_soft"],
	]
	for sp_i in specs.size():
		var sp: Array = specs[sp_i]
		var side: float = float(sp[0])
		var motes := CPUParticles3D.new()
		motes.name = ("ScrollSideMotes_L" if side < 0.0 else "ScrollSideMotes_R") + "%d" % (sp_i % 2)
		motes.amount = int(sp[3]) * 2 / 5 if OS.has_feature("web") else int(sp[3])
		motes.lifetime = 7.2 + float(sp_i % 2) * 0.8
		motes.preprocess = 7.5
		motes.randomness = 0.92
		motes.local_coords = true
		motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		motes.emission_box_extents = Vector3(3.1, 1.5, 13.6)
		motes.position = Vector3(side * float(sp[1]), float(sp[2]), -6.0)
		motes.direction = Vector3(0, 1, 0)
		motes.spread = 30.0
		motes.initial_velocity_min = 0.05
		motes.initial_velocity_max = 0.24
		motes.gravity = Vector3(0, 0.025, 0)
		motes.scale_amount_min = 0.08
		motes.scale_amount_max = float(sp[5])
		motes.color = sp[4]
		motes.set_meta("base_color", motes.color)
		motes.color_ramp = _soft_ramp()
		motes.mesh = PixelArt.particle_mesh(0.28, str(sp[6]), true)
		_scroll_root.add_child(motes)
		_scroll_dust_nodes.append(motes)
	# VFX layers that evolve with run depth: fireflies (day specks -> night beacons) and drifting petals.
	_make_particle_layer(_scroll_root, "ScrollFireflies", "fireflies", 44, 6.5, Vector3(11.6, 2.8, 14.0), Vector3(0, 2.4, -4.0), Vector3(0, 1, 0), 0.04, 0.24, Vector3(0, 0.025, 0), Vector2(0.07, 0.18), Color(0.98, 0.90, 0.45, 0.22), "glow_soft", 0.26, 0.8)
	_make_particle_layer(_scroll_root, "ScrollPetals", "petals", 38, 7.5, Vector3(11.0, 0.4, 14.0), Vector3(0, 5.0, -4.0), Vector3(0.1, -1, 0.15), 0.18, 0.46, Vector3(0.08, -0.05, 0.06), Vector2(0.09, 0.18), Color(1.0, 0.86, 0.62, 0.75), "spark", 0.24, 1.0, 50.0)


func _build_scroll_background() -> void:
	# Slower parallax ridges on both flanks (0.42x scroll), 7 dark rock clusters wrapping over 64.4u.
	var rng := RandomNumberGenerator.new()
	rng.seed = 55021
	for i in SCROLL_TILE_COUNT:
		var bg := Node3D.new()
		bg.name = "ScrollBg_%d" % i
		var z0: float = -16.7 + float(i) * SCROLL_TILE_LEN
		bg.position = Vector3(0, 0, z0)
		_scroll_root.add_child(bg)
		for side_v in [-1.0, 1.0]:
			var side: float = float(side_v)
			var bg_theme: Dictionary = ArenaKit.theme_for(i + (0 if side < 0.0 else 2))
			for k in 2:
				var base_r: float = rng.randf_range(1.9, 2.8)
				var top_r: float = base_r * rng.randf_range(0.4, 0.6)
				var height: float = rng.randf_range(5.0, 8.2)
				var bg_dark: Color = mix(bg_theme.stone_dk, Color(0.07, 0.07, 0.16), 0.42)
				var bg_hi: Color = mix(bg_theme.stone, bg_theme.stone_hi, 0.28)
				var bg_cap: Color = mix(bg_theme.moss, bg_theme.stone_dk, 0.35)
				var col_data: Dictionary = _make_rock_column(base_r, top_r, height, 8, bg_dark, bg_hi, bg_cap)
				var cx: float = side * (17.0 + float(k) * 3.0 + rng.randf_range(0.0, 1.2))
				_tile_mi(bg, col_data.mesh, _rock_mat, Vector3(cx, -0.4, rng.randf_range(-2.4, 2.4)), Vector3.ZERO, Vector3.ONE, "BgRidge")
		_scroll_bg_tiles.append(bg)


func _build_scroll_energy_wall() -> void:
	# Invisible top-boundary marker only: no wall, rail, veil or post geometry is drawn.
	# Balls, aim preview and projectile cleanup still use ScrollManager.top_boundary_z.
	var root := Node3D.new()
	root.name = "ScrollEnergyWall"
	root.position = Vector3(0, 0, SCROLL_TOP_BOUNDARY_Z_DEFAULT)
	_scroll_root.add_child(root)
	_scroll_energy_wall_root = root


func _build_scroll_gate_seal() -> void:
	var root := Node3D.new()
	root.name = "ScrollBossSeal"
	_scroll_root.add_child(root)
	_scroll_gate_root = root
	var z_gate: float = -14.95
	_tile_mi(root, PixelArt.box(Vector3(12.8, 0.14, 1.35)), _stone_dark_mat, Vector3(0, 0.07, z_gate), Vector3.ZERO, Vector3.ONE, "SealDais")
	for side in [-1.0, 1.0]:
		var px: float = side * 6.08
		_tile_mi(root, PixelArt.box(Vector3(1.05, 0.4, 1.05)), _stone_dark_mat, Vector3(px, 0.4, z_gate), Vector3.ZERO, Vector3.ONE, "SealPylonBase")
		_tile_mi(root, PixelArt.box(Vector3(0.84, 1.18, 0.84)), _stone_mat, Vector3(px, 1.2, z_gate), Vector3.ZERO, Vector3.ONE, "SealPylonShaft")
		_tile_mi(root, PixelArt.box(Vector3(0.9, 0.12, 0.9)), _trim_gold_mat, Vector3(px, 1.92, z_gate), Vector3.ZERO, Vector3.ONE, "SealPylonCap")
		_tile_mi(root, PixelArt.box(Vector3(0.11, 0.86, 0.06)), _scroll_energy_mat, Vector3(px - side * 0.15, 1.32, z_gate + 0.44), Vector3.ZERO, Vector3.ONE, "SealGlyph")
	# energy barrier curtains (near-invisible when unlocked; raised during expansion/respite lock)
	var seal_theme: Dictionary = ArenaKit.theme_for(2)
	var gst := SurfaceTool.new()
	gst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side_v in [-1.0, 1.0]:
		var sside: float = float(side_v)
		ArenaKit.column(gst, Vector3(sside * 5.55, 0.12, z_gate), 3.25, 0.38, seal_theme.stone, seal_theme.stone_hi, seal_theme.stone_dk, 10, false)
		ArenaKit.crystal(gst, Vector3(sside * 5.55, 4.36, z_gate), 0.62, 0.16, 6, Vector3(0, 20.0 * sside, 0), seal_theme.crystal, seal_theme.crystal_hi)
		ArenaKit.rune_stele(gst, Vector3(sside * 2.75, 0.14, z_gate - 0.42), 0.34, 2.0, seal_theme.stone, seal_theme.stone_hi, seal_theme.rune, seal_theme.trim, 12.0 * sside)
		# buttress fins behind the pylons
		ArenaKit.chamfered_box(gst, Vector3(sside * 6.35, 0.86, z_gate - 0.22), Vector3(0.36, 1.55, 0.62), Vector3(0, 0, -10.0 * sside), mix(seal_theme.stone_dk, seal_theme.stone, 0.4), 0.06, seal_theme.stone_hi)
	# spanning lintel + crown crystals + dais steps
	ArenaKit.beam(gst, Vector3(-5.45, 3.95, z_gate), Vector3(5.45, 3.95, z_gate), 0.30, 0.46, seal_theme.stone, Vector3(0, 0, 1))
	ArenaKit.beam(gst, Vector3(-5.30, 4.22, z_gate), Vector3(5.30, 4.22, z_gate), 0.10, 0.30, seal_theme.trim, Vector3(0, 0, 1))
	for cx in [-3.4, -1.7, 0.0, 1.7, 3.4]:
		ArenaKit.crystal(gst, Vector3(float(cx), 3.30 + (0.22 if float(cx) == 0.0 else 0.0), z_gate + 0.04), 0.74 if float(cx) == 0.0 else 0.46, 0.17 if float(cx) == 0.0 else 0.11, 6, Vector3(0, 24.0, 0), seal_theme.crystal, seal_theme.crystal_hi)
	for step_i in 3:
		ArenaKit.chamfered_box(gst, Vector3(0, 0.055 + float(step_i) * 0.05, z_gate + 0.78 + float(step_i) * 0.30), Vector3(12.2 - float(step_i) * 0.6, 0.11, 0.34), Vector3.ZERO, seal_theme.stone_dk if step_i % 2 == 0 else seal_theme.stone, 0.04, seal_theme.stone_hi)
	_tile_mi(root, gst.commit(), _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "GateSealKit", false)
	# energy barrier curtains (near-invisible when unlocked; raised during expansion/respite lock)
	var barrier := QuadMesh.new()
	barrier.size = Vector2(11.4, 2.1)
	barrier.material = _scroll_gate_glow_mat
	var bi := MeshInstance3D.new()
	bi.name = "SealBarrier"
	bi.mesh = barrier
	bi.position = Vector3(0, 1.1, z_gate + 0.55)
	bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(bi)
	for k in 3:
		var seam := MeshInstance3D.new()
		var qm := BoxMesh.new()
		qm.size = Vector3(11.6, 0.035, 0.045)
		seam.mesh = qm
		seam.material_override = _scroll_gate_glow_mat
		seam.position = Vector3(0, 0.28 + float(k) * 0.62, z_gate + 0.6)
		seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(seam)
	root.visible = false
	_set_gate_visual(0.0)


## Keeps the visible energy boundary at the dynamic far/top screen edge.
func set_scroll_top_boundary(z: float) -> void:
	if _scroll_energy_wall_root != null and is_instance_valid(_scroll_energy_wall_root):
		_scroll_energy_wall_root.position.z = z


## Called by ScrollManager every tick in scrolling mode; moves/recycles the tile pool.
func advance_scroll(dz: float, _speed: float = 0.0) -> void:
	if not _layout_scroll or _scroll_root == null:
		return
	if absf(dz) < 0.0000001:
		return
	var half_l: float = SCROLL_TILE_LEN * 0.5
	for tile in _scroll_tiles:
		if tile == null or not is_instance_valid(tile):
			continue
		tile.position.z = float(tile.position.z) + dz
		if float(tile.position.z) - half_l > SCROLL_WRAP_FWD_EDGE:
			tile.position.z = float(tile.position.z) - SCROLL_POOL_SPAN
			_scroll_wrap_forward += 1
		elif float(tile.position.z) + half_l < SCROLL_WRAP_BACK_EDGE:
			tile.position.z = float(tile.position.z) + SCROLL_POOL_SPAN
			_scroll_wrap_backward += 1
	for bg in _scroll_bg_tiles:
		if bg == null or not is_instance_valid(bg):
			continue
		bg.position.z = float(bg.position.z) + dz * 0.42
		if float(bg.position.z) > 12.0:
			bg.position.z = float(bg.position.z) - SCROLL_POOL_SPAN
		elif float(bg.position.z) < 12.0 - SCROLL_POOL_SPAN:
			bg.position.z = float(bg.position.z) + SCROLL_POOL_SPAN
	# Slowest 0.22x distant citadel layer; wraps independently on the same 64.4u ring.
	for far in _scroll_far_tiles:
		if far == null or not is_instance_valid(far):
			continue
		far.position.z = float(far.position.z) + dz * 0.22
		if float(far.position.z) > 12.0:
			far.position.z = float(far.position.z) - SCROLL_POOL_SPAN
		elif float(far.position.z) < 12.0 - SCROLL_POOL_SPAN:
			far.position.z = float(far.position.z) + SCROLL_POOL_SPAN


func set_scroll_gate_locked(locked: bool, reversing: bool = false) -> void:
	_scroll_gate_target = 1.0 if locked else 0.0
	_scroll_gate_reversing = reversing
	if _scroll_gate_root != null:
		_scroll_gate_root.visible = locked or _scroll_gate_alpha > 0.02


func pulse_top_wall() -> void:
	# Top bounce boundary is invisible now, so there is no wall visual to flash.
	pass


func get_scroll_tiles() -> Array[Node3D]:
	return _scroll_tiles


func _set_gate_visual(a: float) -> void:
	if _scroll_gate_glow_mat == null:
		return
	_scroll_gate_glow_mat.albedo_color = Color(0.76, 0.46, 1.0, 0.06 + a * 0.40)
	_scroll_gate_glow_mat.emission_energy_multiplier = 0.8 + a * 2.2


func mix(a: Color, b: Color, t: float) -> Color:
	return a.lerp(b, clampf(t, 0.0, 1.0))


func _update_scroll_visuals(delta: float) -> void:
	if _scroll_root == null or not _layout_scroll:
		return
	_scroll_t += delta
	_scroll_energy_flash = maxf(0.0, _scroll_energy_flash - delta * 2.6)
	if _scroll_energy_mat != null:
		var p: float = 0.5 + 0.5 * sin(_scroll_t * 2.6)
		_scroll_energy_mat.albedo_color = Color(0.39, 0.95, 0.9, 0.26 + 0.14 * p + 0.45 * _scroll_energy_flash)
		_scroll_energy_mat.emission_energy_multiplier = 1.35 + 0.35 * p + 1.6 * _scroll_energy_flash
	if _scroll_energy_glow_mat != null:
		_scroll_energy_glow_mat.albedo_color = Color(0.32, 0.95, 0.92, 0.055 + 0.035 * (0.5 + 0.5 * sin(_scroll_t * 2.0)) + 0.28 * _scroll_energy_flash)
	_scroll_gate_alpha = move_toward(_scroll_gate_alpha, _scroll_gate_target, delta * 2.8)
	if _scroll_gate_root != null:
		_scroll_gate_root.visible = _scroll_gate_target > 0.01 or _scroll_gate_alpha > 0.02
		var pulse: float = 0.72 + 0.28 * sin(_scroll_t * (14.0 if _scroll_gate_reversing else 5.2))
		_set_gate_visual(clampf(_scroll_gate_alpha * pulse + (0.35 if _scroll_gate_reversing else 0.0), 0.0, 1.0))


# ---------------------------------------------------------------------------
# Time-of-day hooks + extra VFX layers + fixed arena kit dressing
# ---------------------------------------------------------------------------
func _register_dynamic_light(light: OmniLight3D, base_energy: float, gain: float = 0.35) -> void:
	if light == null:
		return
	_dynamic_lights.append({"light": light, "base": base_energy, "gain": gain})


func set_time_of_day(d: float) -> void:
	_time_of_day = clampf(d, 0.0, 1.0)
	_apply_time_of_day()


func get_time_of_day() -> float:
	return _time_of_day


func _apply_time_of_day() -> void:
	var d: float = _time_of_day
	for fm in _pbr_floor_mats:
		if fm is ShaderMaterial and is_instance_valid(fm):
			fm.set_shader_parameter("night_mix", d)
	for im in _pbr_inlay_mats:
		if im is ShaderMaterial and is_instance_valid(im):
			im.set_shader_parameter("night_mix", d)
	for bm in _pbr_banner_mats:
		if bm is ShaderMaterial and is_instance_valid(bm):
			bm.set_shader_parameter("night_mix", d)
	# Fireflies: faint golden specks by day, bright cyan/violet beacons at night.
	# Petals: warm dawn confetti -> sparse pale ash/violet flakes late in the run.
	for entry in _atmo_particles:
		var n = entry.get("node", null)
		if n == null or not is_instance_valid(n):
			continue
		var kind: String = str(entry.get("kind", ""))
		if kind == "fireflies":
			var day_c := Color(0.98, 0.90, 0.45, 0.22)
			var dusk_c := Color(1.0, 0.72, 0.36, 0.78)
			var night_c := Color(0.58, 0.96, 1.0, 0.95)
			var c: Color = day_c.lerp(dusk_c, clampf(d / 0.45, 0.0, 1.0)) if d < 0.45 else dusk_c.lerp(night_c, clampf((d - 0.45) / 0.4, 0.0, 1.0))
			n.color = c
			n.speed_scale = 0.65 + 0.55 * d
		elif kind == "petals":
			var pday := Color(1.0, 0.86, 0.62, 0.75)
			var pdusk := Color(0.96, 0.62, 0.78, 0.60)
			var pnight := Color(0.62, 0.62, 0.98, 0.34)
			var pc: Color = pday.lerp(pdusk, clampf(d / 0.45, 0.0, 1.0)) if d < 0.45 else pdusk.lerp(pnight, clampf((d - 0.45) / 0.4, 0.0, 1.0))
			n.color = pc
			n.speed_scale = 1.0 - 0.35 * d
		elif kind == "motes":
			n.color = Color(1.0, 0.92, 0.72, 0.55).lerp(Color(0.62, 0.82, 1.0, 0.38), d)
	# Existing side motes warm up slightly then cool down.
	for dn in _scroll_dust_nodes:
		if dn == null or not is_instance_valid(dn):
			continue
		if not dn.has_meta("base_color"):
			dn.set_meta("base_color", dn.color)
		var base_c: Color = dn.get_meta("base_color")
		dn.color = base_c.lerp(Color(0.72, 0.82, 1.0, base_c.a), 0.35 * d)


func _make_particle_layer(parent: Node, nm: String, kind: String, amount: int, lifetime: float, box_ext: Vector3, pos: Vector3, dir: Vector3, vel_min: float, vel_max: float, grav: Vector3, s_scale: Vector2, base_col: Color, mesh_tex: String, mesh_size: float, speed_scale: float = 1.0, spread: float = 35.0) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = nm
	p.amount = int(amount * 0.4) if OS.has_feature("web") else amount
	p.lifetime = lifetime
	p.preprocess = lifetime
	p.randomness = 0.92
	p.local_coords = true
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box_ext
	p.position = pos
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = vel_min
	p.initial_velocity_max = vel_max
	p.gravity = grav
	p.scale_amount_min = s_scale.x
	p.scale_amount_max = s_scale.y
	p.speed_scale = speed_scale
	p.color = base_col
	p.color_ramp = _soft_ramp()
	p.mesh = PixelArt.particle_mesh(mesh_size, mesh_tex, true)
	parent.add_child(p)
	_atmo_particles.append({"node": p, "kind": kind})
	return p


func _build_fixed_rich_details() -> void:
	# Warm multi-colour fixed-arena theme (complements the scroll tile themes).
	var theme: Dictionary = ArenaKit.theme_for(5)
	theme = theme.duplicate()
	theme.trim = Color(1.0, 0.80, 0.36)
	theme.crystal = Color(0.36, 0.90, 0.92)
	theme.crystal_hi = Color(0.86, 1.0, 0.96)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaKit.floor_inlays(st, theme, 1, 15.3)
	_add_mesh(st.commit(), _fixed_floor_trim_mat, Vector3(0, 0.0, -3.5), Vector3.ZERO, Vector3.ONE, "FixedFloorInlays", false)
	# Curb balustrades along the fixed lane curbs.
	var bst := SurfaceTool.new()
	bst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var xs: float = side * 6.69
		var i: int = 0
		var z: float = -18.4
		while z <= 11.0:
			ArenaKit.chamfered_box(bst, Vector3(xs, 0.27, z), Vector3(0.34, 0.28, 0.38), Vector3(0, 6.0 * side, 0), mix(theme.stone, theme.stone_dk, 0.35), 0.05, theme.stone_hi)
			ArenaKit.chamfered_box(bst, Vector3(xs, 0.45, z), Vector3(0.42, 0.08, 0.46), Vector3.ZERO, theme.trim if i % 2 == 0 else theme.stone_hi, 0.03)
			if i % 3 == 0:
				ArenaKit.crystal(bst, Vector3(xs, 0.50, z), 0.42, 0.10, 6, Vector3(0, 22.0 * float(i), 0), theme.crystal, theme.crystal_hi)
			else:
				ArenaKit.prism(bst, Vector3(xs, 0.49, z), 0.15, 0.05, 0.28, 6, Vector3.ZERO, mix(theme.stone, theme.stone_hi, 0.4), theme.crystal_hi, false)
			if z + 4.0 <= 11.0:
				ArenaKit.beam(bst, Vector3(xs, 0.24, z + 0.22), Vector3(xs, 0.24, z + 3.78), 0.10, 0.10, mix(theme.stone_dk, theme.stone, 0.55), Vector3(0, 1, 0))
			z += 4.0
			i += 1
	_add_mesh(bst.commit(), _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "FixedCurbBalustrade", false)
	# Rich crystal beds + rune steles on the aprons around the fixed diorama.
	var dst := SurfaceTool.new()
	dst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var theme2: Dictionary = ArenaKit.theme_for(0)
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		ArenaKit.crystal_cluster(dst, Vector3(side * 7.42, 0.02, 4.4), 0.85, theme2.crystal, theme2.crystal_hi, 17 + int(side), 5)
		ArenaKit.crystal_cluster(dst, Vector3(side * 7.44, 0.02, -8.6), 0.72, theme.crystal, theme.crystal_hi, 31 + int(side), 5)
		ArenaKit.crystal_cluster(dst, Vector3(side * 7.40, 0.02, -16.6), 0.80, theme2.crystal, theme2.crystal_hi, 47 + int(side), 4)
		ArenaKit.rune_stele(dst, Vector3(side * 7.42, 0.02, -5.6), 0.32, 1.75, theme.stone, theme.stone_hi, theme.rune, theme.trim, 16.0 * side)
		ArenaKit.rune_stele(dst, Vector3(side * 7.42, 0.02, -13.2), 0.32, 1.55, theme.stone, theme.stone_hi, theme.trim, theme.trim, -12.0 * side)
	_add_mesh(dst.commit(), _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "FixedPropKit", false)
	# Extra petals + fireflies for the fixed arena (same VFX language as scroll mode).
	_make_particle_layer(self, "FixedFireflies", "fireflies", 30, 6.5, Vector3(11.5, 2.6, 15.5), Vector3(0, 2.5, -3.5), Vector3(0, 1, 0), 0.04, 0.22, Vector3(0, 0.02, 0), Vector2(0.07, 0.16), Color(0.98, 0.90, 0.45, 0.22), "glow_soft", 0.26, 0.8)
	_make_particle_layer(self, "FixedPetals", "petals", 26, 8.0, Vector3(11.0, 0.4, 14.0), Vector3(0, 4.6, -3.5), Vector3(0.1, -1, 0.15), 0.18, 0.48, Vector3(0.06, -0.05, 0.04), Vector2(0.08, 0.16), Color(1.0, 0.86, 0.62, 0.75), "spark", 0.24, 1.0, 50.0)
