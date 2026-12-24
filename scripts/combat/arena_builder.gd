extends Node3D
## Builds the whole original 3D arena at runtime: pixel-textured floor, jagged low-poly
## cliffs on both sides, a rune seal, braziers, ruins, banners, crystals and a rift gate.
## All geometry is generated from primitives / SurfaceTool meshes. No external assets.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const Fx = preload("res://scripts/combat/fx.gd")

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
var _scroll_floor_mat: StandardMaterial3D = null
var _scroll_runner_mat: StandardMaterial3D = null
var _scroll_cliff_mat: StandardMaterial3D = null
var _scroll_cliff_far_mat: StandardMaterial3D = null
var _scroll_lantern_mat: StandardMaterial3D = null
var _scroll_glow_warm_mat: StandardMaterial3D = null
var _scroll_glow_teal_mat: StandardMaterial3D = null
var _scroll_glow_violet_mat: StandardMaterial3D = null
var _scroll_built: bool = false

## Scrolling-mode side scenery cycles through five deterministic compositions.
const SCROLL_SIDE_VARIANTS := 5

var _floor_mat: StandardMaterial3D
var _floor_center_mat: StandardMaterial3D
var _apron_mat: StandardMaterial3D
var _under_mat: StandardMaterial3D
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
var _banner_mat: StandardMaterial3D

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


func _ready() -> void:
	_rng.seed = 90210
	_setup_materials()
	_build_floor()
	_build_lane_trim()
	_build_cliffs()
	_build_gate()
	_build_braziers()
	_build_ruins()
	_build_banners()
	_build_spawn_sigil()
	_build_atmosphere()
	_group_fixed_arena()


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


func _setup_materials() -> void:
	_floor_mat = PixelArt.material(Color(0.78, 0.80, 0.92), {"tex": "floor", "uv": Vector3(FLOOR_WIDTH / TILE_PERIOD, LANE_LENGTH / TILE_PERIOD, 1.0), "roughness": 0.96})
	_floor_center_mat = PixelArt.material(Color(0.95, 0.9, 0.84), {"tex": "floor_center", "uv": Vector3(3.16 / TILE_PERIOD, LANE_LENGTH / TILE_PERIOD, 1.0), "roughness": 0.9})
	_apron_mat = PixelArt.material(Color(0.30, 0.30, 0.45), {"tex": "floor", "uv": Vector3(11.0 / TILE_PERIOD, LANE_LENGTH / TILE_PERIOD, 1.0), "roughness": 1.0})
	_under_mat = PixelArt.material(Color(0.14, 0.14, 0.26), {"tex": "floor", "uv": Vector3(64.0 / TILE_PERIOD, 48.0 / TILE_PERIOD, 1.0), "roughness": 1.0})
	_rock_mat = PixelArt.material(Color(1, 1, 1), {"tex": "rock", "vertex_color": true, "double_sided": true, "roughness": 0.98, "specular": 0.16})
	_lump_mat = PixelArt.material(Color(0.36, 0.35, 0.56), {"tex": "rock", "roughness": 0.98})
	_stone_mat = PixelArt.material(Color(0.40, 0.40, 0.62), {"tex": "stone", "roughness": 0.9})
	_stone_dark_mat = PixelArt.material(Color(0.23, 0.23, 0.42), {"tex": "stone", "roughness": 0.95})
	_iron_mat = PixelArt.material(Color(0.22, 0.20, 0.36), {"tex": "stone", "metallic": 0.45, "roughness": 0.55})
	_wood_mat = PixelArt.material(Color(0.20, 0.17, 0.33), {"tex": "speckle", "roughness": 0.85})
	_trim_gold_mat = PixelArt.material(Color(0.50, 0.40, 0.24), {"tex": "stone", "metallic": 0.45, "roughness": 0.5, "emission": Color("#c99b45"), "energy": 0.22})
	_rune_teal_mat = PixelArt.material(Color("#63f1e4"), {"tex": "speckle", "emission": Color("#39d9cc"), "energy": 1.35, "roughness": 0.4, "mipmaps": false})
	_rune_gold_mat = PixelArt.material(Color("#ffc86b"), {"tex": "speckle", "emission": Color("#f2a33a"), "energy": 1.2, "roughness": 0.4, "mipmaps": false})
	_crystal_teal_mat = PixelArt.material(Color("#55e9dc"), {"tex": "speckle", "emission": Color("#2fc9c4"), "energy": 1.15, "roughness": 0.25, "mipmaps": false})
	_crystal_violet_mat = PixelArt.material(Color("#c184ff"), {"tex": "speckle", "emission": Color("#9c4cf0"), "energy": 1.35, "roughness": 0.25, "mipmaps": false})
	_flame_mat = PixelArt.material(Color(1, 1, 1), {"tex": "flame", "unshaded": true, "alpha": true, "double_sided": true, "billboard": true, "mipmaps": false, "priority": 2})
	_banner_mat = PixelArt.material(Color(1, 1, 1), {"tex": "banner", "alpha_scissor": true, "mipmaps": false, "double_sided": true, "roughness": 0.9})
	_register_pulse(_rune_teal_mat, 1.35, 0.5, 2.3, 0.0)
	_register_pulse(_rune_gold_mat, 1.2, 0.35, 3.1, 1.2)
	_register_pulse(_crystal_teal_mat, 1.15, 0.32, 2.0, 0.6)
	_register_pulse(_crystal_violet_mat, 1.35, 0.4, 2.6, 2.0)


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
	# runner edge inlays
	for side in [-1.0, 1.0]:
		_add_mesh(PixelArt.box(Vector3(0.055, 0.03, 31.6)), _trim_gold_mat, Vector3(side * 1.61, 0.022, -3.5), Vector3.ZERO, Vector3.ONE, "RunnerTrim", false)
		# low curb separating lane from cliffs
		_add_mesh(PixelArt.box(Vector3(0.24, 0.13, 32.0)), _stone_dark_mat, Vector3(side * 6.68, 0.065, -3.5), Vector3.ZERO, Vector3.ONE, "Curb", false)
		# outer low curb pillars/blocks every 4 units
		for i in 8:
			var z: float = 9.5 - i * 4.0
			_add_mesh(PixelArt.box(Vector3(0.34, 0.2, 0.42)), _stone_mat, Vector3(side * 6.68, 0.1, z), Vector3.ZERO, Vector3.ONE, "CurbBlock", false)


func _build_lane_trim() -> void:
	# glowing pixel rune ticks just inside the curbs: they outline the playable lane
	for side in [-1.0, 1.0]:
		var i: int = 0
		var z: float = 9.0
		while z > -15.6:
			var mat: StandardMaterial3D = _rune_teal_mat if (i % 4 != 3) else _rune_gold_mat
			var w: float = 0.34 if (i % 2 == 0) else 0.22
			_add_mesh(PixelArt.box(Vector3(0.075, 0.02, w)), mat, Vector3(side * 6.4, 0.03, z), Vector3.ZERO, Vector3.ONE, "RuneTick", false)
			if i % 2 == 0:
				_add_mesh(PixelArt.box(Vector3(0.18, 0.02, 0.075)), mat, Vector3(side * 6.33, 0.03, z), Vector3.ZERO, Vector3.ONE, "RuneTickNub", false)
			z -= 2.05
			i += 1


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
		var with_light: bool = placed_lights < 3 and (i % 3 == 0 or near_gate)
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
	var cradle_mat := PixelArt.material(Color(0.24, 0.19, 0.46), {"tex": "speckle", "metallic": 0.5, "roughness": 0.45, "emission": Color("#5b3dbb"), "energy": 0.35})
	PixelArt.add_mesh(_portal_eye, PixelArt.torus(0.54, 0.72, 14, 5), cradle_mat, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE)
	# rotating faceted crystal core
	_portal_crystal = Node3D.new()
	_portal_crystal.name = "Crystal"
	_portal_eye.add_child(_portal_crystal)
	PixelArt.add_mesh(_portal_crystal, PixelArt.cone(0.38, 0.62, 6), _crystal_violet_mat, Vector3(0, 0.3, 0), Vector3.ZERO, Vector3.ONE)
	PixelArt.add_mesh(_portal_crystal, PixelArt.cone(0.38, 0.48, 6), _crystal_violet_mat, Vector3(0, -0.24, 0), Vector3(180, 0, 0), Vector3.ONE)
	PixelArt.add_mesh(_portal_crystal, PixelArt.sphere(0.17, 6, 3), PixelArt.material(Color("#ffe4ff"), {"emission": Color("#ff9df2"), "energy": 2.2, "tex": "speckle"}), Vector3.ZERO, Vector3.ZERO, Vector3.ONE)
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
	var embers := PixelArt.material(Color("#ff8a32"), {"tex": "speckle", "emission": Color("#ff7a24"), "energy": 2.3, "roughness": 0.6})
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
		PixelArt.add_mesh(root, PixelArt.sphere(0.25, 5, 2), PixelArt.material(Color("#3f8674"), {"tex": "speckle", "roughness": 1.0}), Vector3(-0.18, 0.36 + h + 0.08, 0.16), Vector3.ZERO, Vector3(1.0, 0.45, 1.0))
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
	dust.amount = 52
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
	embers.amount = 24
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
	for entry in _pulse_mats:
		var mat: StandardMaterial3D = entry.mat
		mat.emission_energy_multiplier = float(entry.base) + float(entry.amp) * sin(_t * float(entry.speed) + float(entry.phase))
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
		l.light_energy = float(fl2.base) + float(fl2.amp) * (0.6 * sin(_t * float(fl2.speed) + float(fl2.phase)) + 0.4 * sin(_t * float(fl2.speed) * 2.3 + float(fl2.phase) * 1.7))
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
	_scroll_floor_mat = PixelArt.material(Color(0.78, 0.80, 0.92), {"tex": "floor", "uv": Vector3(FLOOR_WIDTH / TILE_PERIOD, SCROLL_TILE_LEN / TILE_PERIOD, 1.0), "roughness": 0.96})
	_scroll_runner_mat = PixelArt.material(Color(0.95, 0.9, 0.84), {"tex": "floor_center", "uv": Vector3(3.16 / TILE_PERIOD, SCROLL_TILE_LEN / TILE_PERIOD, 1.0), "roughness": 0.9})
	_scroll_cliff_mat = PixelArt.material(Color(0.23, 0.24, 0.44), {"tex": "rock", "roughness": 0.98, "specular": 0.16})
	_scroll_cliff_far_mat = PixelArt.material(Color(0.10, 0.11, 0.24), {"tex": "rock", "roughness": 1.0, "specular": 0.08})
	_scroll_flame_mat = PixelArt.material(Color(1, 1, 1), {"tex": "flame", "unshaded": true, "alpha": true, "double_sided": true, "billboard": true, "mipmaps": false, "priority": 2})
	_scroll_embers_mat = PixelArt.material(Color("#ff8a32"), {"tex": "speckle", "emission": Color("#ff7a24"), "energy": 2.3, "roughness": 0.6})
	_scroll_energy_mat = PixelArt.material(Color("#63f1e4"), {"tex": "speckle", "emission": Color("#39d9cc"), "energy": 1.5, "roughness": 0.4, "mipmaps": false, "unshaded": true, "alpha": true, "double_sided": true})
	_scroll_energy_mat.albedo_color = Color(0.39, 0.95, 0.9, 0.36)
	_scroll_energy_glow_mat = PixelArt.glow_material("glow_soft", Color(0.32, 0.95, 0.92, 0.12), {"vertex_color": false, "billboard": false, "priority": 2, "mipmaps": false})
	_scroll_gate_glow_mat = PixelArt.material(Color("#b98cff"), {"tex": "speckle", "emission": Color("#8a4cf0"), "energy": 1.4, "roughness": 0.4, "mipmaps": false, "unshaded": true, "alpha": true, "double_sided": true})
	_scroll_lantern_mat = PixelArt.material(Color("#ffd28a"), {"tex": "speckle", "emission": Color("#ff9a3d"), "energy": 3.4, "roughness": 0.35, "mipmaps": false})
	_scroll_glow_warm_mat = PixelArt.glow_material("glow_soft", Color(1.0, 0.55, 0.22, 0.52), {"vertex_color": false, "billboard": true, "priority": 1})
	_scroll_glow_teal_mat = PixelArt.glow_material("glow_soft", Color(0.24, 0.86, 0.84, 0.42), {"vertex_color": false, "billboard": true, "priority": 1})
	_scroll_glow_violet_mat = PixelArt.glow_material("glow_soft", Color(0.68, 0.36, 1.0, 0.46), {"vertex_color": false, "billboard": true, "priority": 1})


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
	_scroll_root = Node3D.new()
	_scroll_root.name = "ScrollArena"
	add_child(_scroll_root)
	# Seven pooled moving corridor tiles, five deterministic side compositions cycling.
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


func _tile_mi(parent: Node, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, node_name: String = "", shadow: bool = false) -> MeshInstance3D:
	var mi := PixelArt.add_mesh(parent, mesh, mat, pos, rot, scl, node_name)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build_scroll_tile(variant: int, _index: int) -> Node3D:
	var tile := Node3D.new()
	tile.name = "ScrollTile_%d" % _index
	var rng := RandomNumberGenerator.new()
	rng.seed = 7710 + variant * 977
	var half_l: float = SCROLL_TILE_LEN * 0.5
	# Lane floor + center runner (texture repeats exactly 2x along 9.2u so seams vanish).
	_tile_mi(tile, PixelArt.quad_plane(FLOOR_WIDTH, SCROLL_TILE_LEN), _scroll_floor_mat, Vector3(0, 0.0, 0), Vector3.ZERO, Vector3.ONE, "LaneFloor")
	_tile_mi(tile, PixelArt.quad_plane(3.16, SCROLL_TILE_LEN), _scroll_runner_mat, Vector3(0, 0.015, 0), Vector3.ZERO, Vector3.ONE, "CenterRunner")
	for side in [-1.0, 1.0]:
		_tile_mi(tile, PixelArt.box(Vector3(0.24, 0.13, SCROLL_TILE_LEN + 0.06)), _stone_dark_mat, Vector3(side * 6.68, 0.065, 0), Vector3.ZERO, Vector3.ONE, "Curb", true)
		# curb blocks at 2.3u subdivisions (aligned inside the tile, clear of seams)
		for bi in 4:
			var bz: float = -half_l + 1.15 + float(bi) * 2.3
			_tile_mi(tile, PixelArt.box(Vector3(0.34, 0.2, 0.42)), _stone_mat, Vector3(side * 6.68, 0.1, bz), Vector3.ZERO, Vector3.ONE, "CurbBlock")
		# glowing rune ticks along both curbs
		for ti in 4:
			var tz: float = -half_l + 1.15 + float(ti) * 2.3
			var tick_mat: StandardMaterial3D = _rune_teal_mat if ((ti + variant) % 4 != 3) else _rune_gold_mat
			var w: float = 0.34 if ((ti % 2) == 0) else 0.22
			_tile_mi(tile, PixelArt.box(Vector3(0.075, 0.02, w)), tick_mat, Vector3(side * 6.4, 0.03, tz), Vector3.ZERO, Vector3.ONE, "RuneTick")
			if ti % 2 == 0:
				_tile_mi(tile, PixelArt.box(Vector3(0.18, 0.02, 0.075)), tick_mat, Vector3(side * 6.33, 0.03, tz), Vector3.ZERO, Vector3.ONE, "RuneTickNub")
	# Cliffs: overlapping shelf boxes seal every tile seam; columns add a jagged silhouette.
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		_tile_mi(tile, PixelArt.box(Vector3(4.5, 2.2, SCROLL_TILE_LEN + 0.24)), _scroll_cliff_mat, Vector3(side * 9.0, 0.36, 0.0), Vector3.ZERO, Vector3.ONE, "CliffShelfInner", true)
		_tile_mi(tile, PixelArt.box(Vector3(5.6, 3.3, SCROLL_TILE_LEN + 0.24)), _scroll_cliff_far_mat, Vector3(side * 13.0, 0.62, 0.0), Vector3.ZERO, Vector3.ONE, "CliffShelfFar", false)
		for layer in 3:
			var cols: int = 6 if layer == 0 else (5 if layer == 1 else 3)
			for j in cols:
				var lz: float = -half_l + 0.82 + (float(j) / float(maxi(1, cols - 1))) * (SCROLL_TILE_LEN - 1.64) + rng.randf_range(-0.22, 0.22)
				var base_r: float = rng.randf_range(0.92, 1.30) if layer == 0 else rng.randf_range(1.25, 1.75)
				var top_r: float = base_r * rng.randf_range(0.42, 0.62)
				var height: float = rng.randf_range(1.65, 2.65) if layer == 0 else (rng.randf_range(2.6, 3.7) if layer == 1 else rng.randf_range(3.5, 4.9))
				var shade: float = rng.randf_range(0.86, 1.06) * (1.0 if layer == 0 else (0.88 if layer == 1 else 0.72))
				var cb := Color(0.24, 0.24, 0.44) * shade
				var ct := Color(0.46, 0.47, 0.76) * shade
				var cc := Color(0.32, 0.56, 0.53) * shade
				var col_data: Dictionary = _make_rock_column(base_r, top_r, height, 6 if layer == 0 else 7, cb, ct, cc)
				var cx: float = side * ((7.05 + base_r * 0.62) if layer == 0 else ((9.8 + base_r + rng.randf_range(0.0, 0.8)) if layer == 1 else (13.6 + base_r + rng.randf_range(0.2, 1.3))))
				_tile_mi(tile, col_data.mesh, _rock_mat, Vector3(cx, 0.0, lz), Vector3.ZERO, Vector3.ONE, "Cliff_L%d" % layer, layer == 0)
				# teal crystal cluster on some inner cliff tops
				if layer == 0 and (j + variant) % 2 == 0:
					_add_tile_crystal(tile, Vector3(cx, height * 0.9, lz), side, rng, 0.55 + rng.randf_range(0.0, 0.25), variant)
		# rubble hugging the cliff feet
		for ri in 3:
			var rz: float = rng.randf_range(-half_l + 0.7, half_l - 0.7)
			var rr: float = rng.randf_range(0.22, 0.4)
			_tile_mi(tile, PixelArt.sphere(1.0, 5, 2), _lump_mat, Vector3(side * (7.08 + rr * 0.8 + rng.randf_range(0.0, 0.25)), rr * 0.42, rz), Vector3(rng.randf_range(-20, 20), rng.randf_range(0, 360), rng.randf_range(-20, 20)), Vector3(rr * 1.2, rr * 0.8, rr * 1.3), "RubbleRock")
		# Richer side environment: one merged landmark/clutter mesh per flank, plus sparse emissive accents.
		_add_scroll_side_scenery(tile, side, variant, rng)
	# Side-only props (none intrude the playable lane x within +/-6.6).
	_scroll_tile_props(tile, variant, rng)
	return tile


func _add_tile_crystal(tile: Node3D, top: Vector3, _side: float, rng: RandomNumberGenerator, scl: float, _variant: int) -> void:
	var count: int = 2
	for i in count:
		var h: float = rng.randf_range(0.5, 0.95) * scl
		var rad: float = rng.randf_range(0.10, 0.17) * scl
		var mat: StandardMaterial3D = _crystal_teal_mat if (i == 0) else _crystal_violet_mat
		_tile_mi(tile, PixelArt.cylinder(0.025 * scl, rad, h, 5), mat, top + Vector3((i - 0.5) * 0.22 * scl, h * 0.45, rng.randf_range(-0.15, 0.15)), Vector3(rng.randf_range(-24, 24), rng.randf_range(0, 360), rng.randf_range(-26, 26)), Vector3.ONE, "CliffCrystal")


func _add_scroll_brazier(tile: Node3D, pos: Vector3, seed_v: int) -> void:
	var root := Node3D.new()
	root.name = "ScrollBrazier"
	root.position = pos
	tile.add_child(root)
	_tile_mi(root, PixelArt.cylinder(0.42, 0.48, 0.14, 6), _stone_dark_mat, Vector3(0, 0.07, 0))
	_tile_mi(root, PixelArt.cylinder(0.26, 0.36, 0.72, 6), _stone_mat, Vector3(0, 0.5, 0))
	_tile_mi(root, PixelArt.cylinder(0.31, 0.31, 0.09, 6), _trim_gold_mat, Vector3(0, 0.86, 0))
	_tile_mi(root, PixelArt.cylinder(0.5, 0.26, 0.3, 7), _iron_mat, Vector3(0, 1.02, 0))
	_tile_mi(root, PixelArt.cylinder(0.43, 0.47, 0.1, 7), _trim_gold_mat, Vector3(0, 1.16, 0))
	_tile_mi(root, PixelArt.cylinder(0.36, 0.4, 0.08, 7), _scroll_embers_mat, Vector3(0, 1.2, 0))
	var flame_set := [
		[Vector3(0.0, 1.82, 0.0), Vector2(1.05, 1.25)],
		[Vector3(-0.2, 1.62, -0.05), Vector2(0.62, 0.8)],
		[Vector3(0.22, 1.6, 0.06), Vector2(0.55, 0.72)],
	]
	for fi in flame_set.size():
		var fs: Array = flame_set[fi]
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		qm.material = _scroll_flame_mat
		var q := _tile_mi(root, qm, _scroll_flame_mat, fs[0], Vector3.ZERO, Vector3((fs[1] as Vector2).x, (fs[1] as Vector2).y, 1.0), "ScrollFlame")
		q.set_meta("flame_phase", float(seed_v) + float(fi) * 1.9)


func _add_scroll_pillar(tile: Node3D, pos: Vector3, h: float, tilt: float) -> void:
	var root := Node3D.new()
	root.name = "ScrollPillar"
	root.position = pos
	tile.add_child(root)
	_tile_mi(root, PixelArt.box(Vector3(1.0, 0.22, 1.0)), _stone_dark_mat, Vector3(0, 0.11, 0), Vector3.ZERO, Vector3.ONE, "PillarPlinth", true)
	_tile_mi(root, PixelArt.box(Vector3(0.82, 0.14, 0.82)), _stone_mat, Vector3(0, 0.29, 0))
	_tile_mi(root, PixelArt.cylinder(0.34, 0.4, h, 6), _stone_mat, Vector3(0, 0.36 + h * 0.5, 0))
	_tile_mi(root, PixelArt.cylinder(0.38, 0.38, 0.12, 6), _stone_dark_mat, Vector3(0, 0.75, 0))
	_tile_mi(root, PixelArt.cylinder(0.3, 0.36, 0.34, 6), _stone_dark_mat, Vector3(0.04, 0.36 + h + 0.1, 0.02), Vector3(0, 20, tilt * 2.0))
	_tile_mi(root, PixelArt.cylinder(0.02, 0.09, 0.38, 5), _rune_teal_mat, Vector3(0.12, 0.36 + h + 0.28, 0.06), Vector3(0, 0, -14))


func _scroll_tile_props(tile: Node3D, variant: int, rng: RandomNumberGenerator) -> void:
	# Alternating sides per variant; all x magnitudes stay beyond the curb at 6.68.
	if variant == 0:
		_add_scroll_brazier(tile, Vector3(-7.2, 0, -2.9), 1)
		_add_scroll_brazier(tile, Vector3(7.2, 0, 0.1), 2)
		_add_scroll_pillar(tile, Vector3(7.28, 0, 2.85), 1.75, 5.0)
		_add_scroll_pillar(tile, Vector3(-7.3, 0, -0.4), 2.05, -4.0)
	elif variant == 1:
		_add_scroll_brazier(tile, Vector3(7.2, 0, -2.3), 3)
		_add_scroll_brazier(tile, Vector3(-7.2, 0, 2.0), 4)
		_add_scroll_pillar(tile, Vector3(-7.28, 0, -2.7), 1.95, -6.0)
		_add_scroll_pillar(tile, Vector3(7.3, 0, 1.4), 1.45, 7.0)
		# small banner outside the lane
		var br := Node3D.new()
		br.name = "ScrollBanner"
		br.position = Vector3(7.72, 0, 3.35)
		tile.add_child(br)
		_tile_mi(br, PixelArt.cylinder(0.065, 0.1, 4.1, 6), _wood_mat, Vector3(0, 2.05, 0))
		_tile_mi(br, PixelArt.cylinder(0.14, 0.18, 0.22, 6), _stone_dark_mat, Vector3(0, 0.11, 0))
		_tile_mi(br, PixelArt.box(Vector3(0.86, 0.07, 0.07)), _wood_mat, Vector3(-0.42, 3.88, 0.0))
		var cloth := QuadMesh.new()
		cloth.size = Vector2(0.66, 1.0)
		cloth.material = _banner_mat
		_tile_mi(br, cloth, _banner_mat, Vector3(-0.44, 3.34, 0.06), Vector3(0, 0, -3.5))
	elif variant == 2:
		_add_scroll_brazier(tile, Vector3(7.2, 0, -3.1), 5)
		_add_scroll_pillar(tile, Vector3(7.28, 0, -0.5), 2.05, 4.0)
		_add_scroll_pillar(tile, Vector3(-7.28, 0, 0.9), 1.55, -6.0)
		_add_scroll_brazier(tile, Vector3(-7.2, 0, 3.0), 6)
	elif variant == 3:
		_add_scroll_brazier(tile, Vector3(-7.22, 0, -3.15), 7)
		_add_scroll_brazier(tile, Vector3(7.22, 0, 2.9), 8)
		_add_scroll_pillar(tile, Vector3(-7.3, 0, -0.8), 1.85, -5.0)
		_add_scroll_pillar(tile, Vector3(7.28, 0, 0.25), 2.2, 4.0)
		_add_scroll_pillar(tile, Vector3(7.4, 0, -2.4), 1.25, 9.0)
	else:
		_add_scroll_brazier(tile, Vector3(7.22, 0, 3.05), 9)
		_add_scroll_brazier(tile, Vector3(-7.22, 0, -2.75), 10)
		_add_scroll_pillar(tile, Vector3(-7.28, 0, 1.05), 2.15, -4.0)
		_add_scroll_pillar(tile, Vector3(7.3, 0, -0.9), 1.7, 6.0)
	# fallen column chunk on outer apron and a crystal tuft near the cliff foot
	var side: float = -1.0 if (variant % 2) == 0 else 1.0
	_tile_mi(tile, PixelArt.cylinder(0.3, 0.34, 1.25, 6), _stone_mat, Vector3(side * rng.randf_range(9.0, 9.7), 0.28, rng.randf_range(-2.5, 2.5)), Vector3(84, 25 + float(variant) * 40.0, 0))
	_tile_mi(tile, PixelArt.cylinder(0.04, 0.11, 0.48, 5), _crystal_teal_mat, Vector3(-side * 7.32, 0.42, rng.randf_range(-2.6, 2.6)), Vector3(0, 0, side * 14.0))


# ---------------------------------------------------------------------------
# Scroll-mode side scenery
# Each flank gets one merged low-poly static mesh (terraces, broken walls, clutter
# and a hero landmark) plus a few sparse emissive / animated accents. Everything
# stays outside |x| >= 7.2 so the playable lane, bounce bounds and readability are
# untouched. FixedArena is never touched by these helpers.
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


## Arc in the X-Y plane (runs along Z when repeated): leviathan ribs / stone vaults.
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


## Arch in the Z-Y plane (runs along Z, fixed X): aqueduct / bridge spans.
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


func _sst_colossus(st: SurfaceTool, side: float, variant: int, stone: Color, stone_hi: Color, stone_dk: Color, gold: Color) -> void:
	var zc: float = -0.45 + float(variant % 3) * 0.18
	_sst_box(st, Vector3(side * 10.1, 0.5, zc), Vector3(2.7, 0.8, 2.5), Vector3(0, 8, 0), stone_dk)
	_sst_box(st, Vector3(side * 9.155, 1.02, zc), Vector3(2.15, 0.35, 2.0), Vector3(0, 8, 0), stone)
	_sst_box(st, Vector3(side * 9.95, 2.05, zc), Vector3(1.55, 1.85, 1.15), Vector3(0, 12, -6.0 * side), stone.lerp(stone_hi, 0.25))
	_sst_box(st, Vector3(side * 9.75, 3.25, zc + 0.02), Vector3(2.25, 1.1, 1.2), Vector3(4, 16, -8.0 * side), stone_hi)
	_sst_box(st, Vector3(side * 9.38, 4.15, zc + 0.08), Vector3(0.95, 0.85, 0.9), Vector3(6, 20, -14.0 * side), stone_hi.lightened(0.06))
	_sst_box(st, Vector3(side * 9.3, 4.65, zc + 0.1), Vector3(1.1, 0.22, 0.72), Vector3(0, 20, -18.0 * side), stone_dk)
	# inner arm resting on the cliff shelf (stays outside the lane)
	_sst_box(st, Vector3(side * 8.88, 3.1, zc + 0.46), Vector3(0.66, 1.7, 0.64), Vector3(-10, 18, 12.0 * side), stone)
	_sst_box(st, Vector3(side * 8.64, 2.12, zc + 0.72), Vector3(0.58, 1.1, 0.58), Vector3(15, 18, 8.0 * side), stone.lerp(stone_hi, 0.3))
	# broken outer back slab
	_sst_box(st, Vector3(side * 10.9, 3.0, zc - 0.55), Vector3(1.2, 1.45, 1.0), Vector3(10, -16, 9.0 * side), stone_dk.lerp(stone, 0.4))
	# gold collar / brow trim and fallen rubble
	_sst_box(st, Vector3(side * 9.7, 3.79, zc + 0.42), Vector3(1.5, 0.16, 0.18), Vector3(8, 16, -8.0 * side), gold)
	_sst_box(st, Vector3(side * 9.15, 4.22, zc + 0.5), Vector3(0.42, 0.12, 0.12), Vector3(0, 20, -14.0 * side), gold)
	_sst_box(st, Vector3(side * 8.65, 0.42, zc - 1.1), Vector3(1.0, 0.72, 0.8), Vector3(8, 30, -12), stone_dk)


func _sst_ribs(st: SurfaceTool, side: float, bone: Color, dark: Color) -> void:
	for ri in 4:
		var rz: float = -2.45 + float(ri) * 1.63
		var rx: float = 2.62 + (0.16 if ri % 2 == 0 else 0.0)
		var ry: float = 3.45 + float(ri % 2) * 0.32
		var skip_from: int = 2 if ri == 1 else (0 if ri == 3 else -1)
		var skip_to: int = 3 if ri == 1 else (1 if ri == 3 else -1)
		_sst_rib_arc(st, side, 10.25, rx, ry, 0.35, rz, 0.42, 0.34, bone.darkened(0.07 * float(ri)), 0.03, PI - 0.08, 9, skip_from, skip_to)
		_sst_box(st, Vector3(side * (10.25 + rx), 0.55, rz), Vector3(0.55, 0.55, 0.55), Vector3(0, float(ri) * 17.0, 10), bone.darkened(0.12))
		_sst_box(st, Vector3(side * (10.25 - rx * 0.88), 0.8, rz), Vector3(0.5, 0.5, 0.5), Vector3(5, float(ri) * 23.0, -12), dark.lerp(bone, 0.35))
	# broken spine ridge along Z
	_sst_box(st, Vector3(side * 10.3, 4.08, -0.6), Vector3(0.42, 0.38, 3.4), Vector3(0, 0, side * 4.0), bone.darkened(0.18))
	_sst_box(st, Vector3(side * 10.55, 3.95, 2.45), Vector3(0.36, 0.34, 2.1), Vector3(0, 0, side * 8.0), bone.darkened(0.25))
	for k in 3:
		_sst_prism(st, Vector3(side * (10.4 + float(k) * 0.18), 4.25, -1.8 + float(k) * 1.55), 0.16, 0.02, 0.8, 4, Vector3(0, 0, -6.0 * side), bone.darkened(0.1), true)


func _sst_aqueduct(st: SurfaceTool, side: float, stone: Color, stone_hi: Color, stone_dk: Color, moss: Color, gold: Color) -> void:
	var x_abs: float = 9.75
	for pi in 3:
		var pz: float = -3.5 + float(pi) * 3.05
		_sst_box(st, Vector3(side * x_abs, 0.38, pz), Vector3(1.15, 0.5, 1.15), Vector3.ZERO, stone_dk)
		_sst_box(st, Vector3(side * x_abs, 0.95, pz), Vector3(0.9, 0.68, 0.9), Vector3.ZERO, stone_dk.lightened(0.06))
		var lean: float = (side * 4.0) if pi == 2 else 0.0
		_sst_box(st, Vector3(side * x_abs, 2.72, pz), Vector3(0.72, 3.45, 0.72), Vector3(0, 6.0 * float(pi), lean), stone)
		_sst_box(st, Vector3(side * x_abs, 4.1, pz), Vector3(1.02, 0.24, 1.02), Vector3.ZERO, stone_hi)
	# vaulted spans (one intentionally broken)
	_sst_z_arch(st, side, x_abs, -3.5, -0.55, 3.5, 0.95, 0.34, 0.55, stone.darkened(0.06), -1, 6)
	_sst_z_arch(st, side, x_abs, -0.55, 2.55, 3.5, 0.95, 0.34, 0.55, stone.darkened(0.06), 3, 6)
	# broken top channel slabs
	_sst_box(st, Vector3(side * x_abs, 4.69, -2.35), Vector3(1.05, 0.36, 2.25), Vector3(0, 0, side * 2), stone_dk.lightened(0.12))
	_sst_box(st, Vector3(side * x_abs, 4.66, 0.9), Vector3(1.05, 0.36, 2.35), Vector3(0, 0, -side * 3), stone_dk.lightened(0.08))
	# fallen slab on outer shelf
	_sst_box(st, Vector3(side * (x_abs + 1.45), 0.55, 2.95), Vector3(1.0, 0.34, 1.9), Vector3(21, 12.0 * side, 14), stone_dk.lightened(0.05))
	# gold keystone + inner banner bracket + moss stripe
	_sst_box(st, Vector3(side * x_abs, 4.46, -2.02), Vector3(0.52, 0.3, 0.32), Vector3(0, 0, side * 4), gold)
	_sst_box(st, Vector3(side * 8.9, 4.27, -0.55), Vector3(1.95, 0.2, 0.2), Vector3(0, 0, side * 3), stone_dk.lightened(0.08))
	_sst_box(st, Vector3(side * (x_abs - 0.42), 2.7, -0.55), Vector3(0.14, 0.9, 0.5), Vector3.ZERO, moss.darkened(0.15))


func _sst_shrine(st: SurfaceTool, side: float, stone: Color, stone_hi: Color, stone_dk: Color, moss: Color, gold: Color, iron: Color) -> void:
	var zc: float = 0.2
	_sst_box(st, Vector3(side * 9.75, 0.3, zc), Vector3(3.3, 0.52, 3.5), Vector3.ZERO, stone_dk)
	_sst_box(st, Vector3(side * 9.55, 0.6, zc), Vector3(2.6, 0.2, 2.9), Vector3.ZERO, stone)
	for px_abs in [8.92, 10.9]:
		for pz in [zc - 1.25, zc + 1.25]:
			var broken: bool = float(px_abs) > 10.2 and float(pz) > zc
			var ph: float = 2.2 if broken else 3.7
			_sst_box(st, Vector3(side * float(px_abs), 0.95, float(pz)), Vector3(0.92, 0.48, 0.92), Vector3.ZERO, stone_dk)
			_sst_box(st, Vector3(side * float(px_abs), 1.2 + ph * 0.5, float(pz)), Vector3(0.62, ph, 0.62), Vector3(0, float(pz) * 5.0, 0), stone.lerp(stone_hi, 0.2))
			_sst_box(st, Vector3(side * float(px_abs), 1.3 + ph, float(pz)), Vector3(0.86, 0.22, 0.86), Vector3(0, 0, side * 11.0 if broken else 0), stone_dk if broken else gold.darkened(0.1))
	# crossbeams: one full, one broken; longitudinal ridge along Z
	_sst_box(st, Vector3(side * 9.92, 4.0, zc - 1.25), Vector3(2.5, 0.3, 0.48), Vector3(0, 0, -2.0 * side), stone_dk.lightened(0.08))
	_sst_box(st, Vector3(side * 9.5, 3.7, zc + 1.25), Vector3(1.55, 0.28, 0.46), Vector3(0, 0, 6.0 * side), stone_dk)
	_sst_box(st, Vector3(side * 8.92, 4.1, zc), Vector3(0.44, 0.3, 2.9), Vector3.ZERO, stone_hi.darkened(0.25))
	# altar slab + gold plinth
	_sst_box(st, Vector3(side * 9.95, 1.05, zc), Vector3(1.15, 0.5, 0.9), Vector3(0, 12.0 * side, 0), stone)
	_sst_box(st, Vector3(side * 9.95, 1.38, zc), Vector3(0.94, 0.16, 0.72), Vector3(0, 12.0 * side, 0), gold.darkened(0.15))
	# fixed outer chain + hanging cage (animated lantern added separately)
	for k in 4:
		_sst_box(st, Vector3(side * 9.35, 3.72 - float(k) * 0.28, zc - 1.25), Vector3(0.11, 0.22, 0.11), Vector3(0, float(k % 2) * 90.0, 0), iron)
	_sst_box(st, Vector3(side * 9.35, 2.38, zc - 1.25), Vector3(0.46, 0.55, 0.46), Vector3(0, 45, 0), iron)
	# offering urn on the platform
	_sst_prism(st, Vector3(side * 10.55, 0.7, zc + 0.25), 0.22, 0.28, 0.55, 6, Vector3.ZERO, stone_dk.lerp(moss, 0.25), true)


func _sst_geode_obelisk(st: SurfaceTool, side: float, stone: Color, stone_hi: Color, stone_dk: Color, moss: Color, gold: Color) -> void:
	# broken dais ring
	for k in 6:
		var a: float = TAU * float(k) / 6.0
		if k == 4:
			continue
		_sst_box(st, Vector3(side * (9.95 + cos(a) * 1.25), 0.38, sin(a) * 1.15), Vector3(0.72, 0.3, 0.64), Vector3(0, rad_to_deg(a) + 90.0, 0), stone_dk.lerp(stone, 0.35))
	# leaning obelisk
	_sst_prism(st, Vector3(side * 10.15, 0.45, 0.0), 0.62, 0.46, 1.55, 4, Vector3(0, 45, -4.0 * side), stone, true)
	_sst_prism(st, Vector3(side * 10.3, 1.95, 0.0), 0.43, 0.24, 2.75, 4, Vector3(0, 63, -7.0 * side), stone.lerp(stone_hi, 0.25), true)
	_sst_prism(st, Vector3(side * 10.65, 4.62, 0.0), 0.2, 0.03, 0.72, 4, Vector3(0, 63, -18.0 * side), stone_hi, true)
	_sst_box(st, Vector3(side * 10.32, 1.94, 0.02), Vector3(0.78, 0.15, 0.78), Vector3(0, 45, -4.0 * side), gold.darkened(0.05))
	# shorter cracked obelisk
	_sst_prism(st, Vector3(side * 10.6, 0.35, -2.55), 0.48, 0.35, 1.0, 4, Vector3(0, 30, 6.0 * side), stone_dk.lerp(stone, 0.5), true)
	_sst_prism(st, Vector3(side * 10.78, 1.3, -2.55), 0.32, 0.08, 1.65, 4, Vector3(0, 42, 16.0 * side), stone, true)
	# rough large crystal fins (emissive clusters added separately)
	_sst_prism(st, Vector3(side * 9.15, 0.4, 0.55), 0.34, 0.06, 2.35, 5, Vector3(8, 20, 25.0 * side), moss.lerp(Color(0.30, 0.46, 0.72), 0.55), true)
	_sst_prism(st, Vector3(side * 9.35, 0.3, -0.95), 0.28, 0.05, 1.75, 5, Vector3(-12, 55, 32.0 * side), moss.lerp(Color(0.38, 0.32, 0.76), 0.6), true)
	_sst_prism(st, Vector3(side * 9.75, 0.3, 1.45), 0.3, 0.06, 1.95, 5, Vector3(16, 80, 18.0 * side), stone_dk.lerp(stone_hi, 0.4), true)
	_sst_box(st, Vector3(side * 8.0, 0.4, -1.8), Vector3(0.9, 0.55, 1.25), Vector3(6, 20, 8.0 * side), stone_dk.lerp(moss, 0.35))


func _add_scroll_side_scenery(tile: Node3D, side: float, variant: int, rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := Color(0.48, 0.50, 0.80)
	var stone_hi := Color(0.68, 0.70, 1.0)
	var stone_dk := Color(0.26, 0.27, 0.52)
	var bone := Color(0.75, 0.72, 0.78)
	var wood := Color(0.30, 0.20, 0.30)
	var iron := Color(0.16, 0.16, 0.28)
	var moss := Color(0.24, 0.50, 0.48)
	var gold := Color(0.84, 0.65, 0.32)
	# Broken outer terraces (alternating chunks so each flank feels hand-built, not tiled).
	for k in 3:
		if rng.randf() < 0.14:
			continue
		var tz: float = -3.15 + float(k) * 3.15 + rng.randf_range(-0.2, 0.2)
		var th: float = rng.randf_range(0.55, 0.95)
		_sst_box(st, Vector3(side * (12.15 + rng.randf_range(0.0, 0.45)), 0.35 + th * 0.5, tz), Vector3(2.8, th, 2.25), Vector3(0, rng.randf_range(-7, 7), 0), stone_dk.lerp(stone, rng.randf_range(0.2, 0.55)))
		_sst_box(st, Vector3(side * 12.08, 0.4 + th + 0.05, tz), Vector3(3.0, 0.12, 2.42), Vector3(0, 0, rng.randf_range(-2, 2)), moss.darkened(0.18))
	# Ruined low retaining wall following the inner shelf (x stays beyond 7.7).
	var zc: float = -4.05
	var guard: int = 0
	while zc < 3.9 and guard < 12:
		guard += 1
		var wl: float = rng.randf_range(0.75, 1.5)
		if rng.randf() < 0.82:
			var wh: float = rng.randf_range(0.35, 0.92)
			_sst_box(st, Vector3(side * (8.03 + rng.randf_range(0.0, 0.22)), 0.2 + wh * 0.5, zc + wl * 0.5), Vector3(0.42, wh, wl), Vector3(0, rng.randf_range(-4, 4), rng.randf_range(-4, 4)), stone.lerp(stone_dk, rng.randf_range(0.15, 0.65)))
			if rng.randf() < 0.6:
				_sst_box(st, Vector3(side * 8.01, 0.24 + wh, zc + wl * 0.5), Vector3(0.56, 0.11, wl * 0.9), Vector3(0, 0, rng.randf_range(-4, 4)), moss.lerp(stone_hi, 0.45))
		zc += wl + rng.randf_range(0.18, 0.36)
	# Clutter: offering urns, supply crates and broken column stubs.
	for p in 3:
		var pz: float = rng.randf_range(-3.5, 3.5)
		var px: float = side * (8.42 + rng.randf_range(0.0, 0.45))
		if p == 0:
			_sst_prism(st, Vector3(px, 0.2, pz), 0.18, 0.24, 0.55, 6, Vector3.ZERO, stone.lerp(moss, 0.25), true)
			_sst_box(st, Vector3(px, 0.82, pz), Vector3(0.44, 0.08, 0.44), Vector3.ZERO, stone_dk.lerp(stone_hi, 0.4))
		elif p == 1:
			_sst_box(st, Vector3(px, 0.42, pz), Vector3(0.48, 0.42, 0.46), Vector3(0, rng.randf_range(-18, 18), 0), wood.lerp(stone, 0.15))
			_sst_box(st, Vector3(px, 0.64, pz), Vector3(0.52, 0.045, 0.5), Vector3(0, rng.randf_range(-18, 18), 0), wood.lightened(0.15))
		else:
			var ph: float = rng.randf_range(0.65, 1.5)
			_sst_prism(st, Vector3(px, 0.2, pz), 0.3, 0.28, ph, 6, Vector3(0, rng.randf_range(0, 90), rng.randf_range(-6, 6)), stone_dk.lerp(stone_hi, 0.3), true)
	# Creeping roots / hanging moss along the shelf wall.
	for r in 2:
		var rz0: float = rng.randf_range(-3.2, 2.8)
		_sst_beam(st, Vector3(side * 8.15, rng.randf_range(1.3, 1.7), rz0), Vector3(side * 8.38, 0.6, rz0 + rng.randf_range(-0.5, 0.5)), 0.1, 0.12, moss.darkened(0.15))
	# Hero landmark alternates by flank so left/right never mirror each other.
	var hero_type: int = variant if side < 0.0 else (variant + 2) % SCROLL_SIDE_VARIANTS
	match hero_type:
		0:
			_sst_colossus(st, side, variant, stone, stone_hi, stone_dk, gold)
		1:
			_sst_ribs(st, side, bone, stone_dk)
		2:
			_sst_aqueduct(st, side, stone, stone_hi, stone_dk, moss, gold)
		3:
			_sst_shrine(st, side, stone, stone_hi, stone_dk, moss, gold, iron)
		_:
			_sst_geode_obelisk(st, side, stone, stone_hi, stone_dk, moss, gold)
	var mesh: ArrayMesh = st.commit()
	_tile_mi(tile, mesh, _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "SideBatch_L" if side < 0.0 else "SideBatch_R", false)
	_add_scroll_side_extras(tile, side, variant, hero_type, rng)


func _add_scroll_crystal_cluster(tile: Node3D, origin: Vector3, scl: float, violet: bool, rng: RandomNumberGenerator) -> void:
	var count: int = 3
	var mat: StandardMaterial3D = _crystal_violet_mat if violet else _crystal_teal_mat
	for i in count:
		var h: float = rng.randf_range(0.55, 1.15) * scl
		var rad: float = rng.randf_range(0.10, 0.17) * scl
		var off := Vector3((float(i) - float(count - 1) * 0.5) * 0.23 * scl, h * 0.42, rng.randf_range(-0.16, 0.16) * scl)
		_tile_mi(tile, PixelArt.cylinder(0.025 * scl, rad, h, 5), mat, origin + off, Vector3(rng.randf_range(-26, 26), rng.randf_range(0, 360), rng.randf_range(-28, 28)), Vector3.ONE, "SideCrystal")
	var glow: StandardMaterial3D = _scroll_glow_violet_mat if violet else _scroll_glow_teal_mat
	var qm := QuadMesh.new()
	qm.size = Vector2(2.3 * scl, 2.3 * scl)
	qm.material = glow
	_tile_mi(tile, qm, glow, origin + Vector3(0, 0.55 * scl, 0), Vector3.ZERO, Vector3.ONE, "SideCrystalGlow")


func _add_scroll_banner(tile: Node3D, top_pos: Vector3, _side: float, rng: RandomNumberGenerator) -> void:
	var pivot := Node3D.new()
	pivot.name = "SideBannerPivot"
	pivot.position = top_pos
	tile.add_child(pivot)
	_tile_mi(pivot, PixelArt.box(Vector3(0.82, 0.06, 0.06)), _trim_gold_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "BannerRod")
	var cloth := QuadMesh.new()
	cloth.size = Vector2(0.66, 1.12)
	cloth.material = _banner_mat
	_tile_mi(pivot, cloth, _banner_mat, Vector3(0, -0.60, 0.03), Vector3.ZERO, Vector3.ONE, "BannerCloth")
	_spin_nodes.append({"node": pivot, "base": Vector3.ZERO, "type": "banner", "phase": rng.randf() * TAU})


func _add_scroll_lantern(tile: Node3D, top_pos: Vector3, chain_len: float, rng: RandomNumberGenerator) -> void:
	var pivot := Node3D.new()
	pivot.name = "SideLanternPivot"
	pivot.position = top_pos
	tile.add_child(pivot)
	var links: int = 4
	var chain_span: float = chain_len * 0.6
	for i in links:
		var ly: float = -chain_span * (float(i) + 0.5) / float(links)
		_tile_mi(pivot, PixelArt.box(Vector3(0.11, 0.24, 0.11)), _iron_mat, Vector3(0, ly, 0), Vector3(0, float(i % 2) * 90.0, 0), Vector3.ONE, "LanternChain")
	var cy: float = -(chain_span + 0.28)
	_tile_mi(pivot, PixelArt.box(Vector3(0.36, 0.08, 0.36)), _trim_gold_mat, Vector3(0, cy + 0.25, 0), Vector3.ZERO, Vector3.ONE, "LanternCap")
	_tile_mi(pivot, PixelArt.box(Vector3(0.3, 0.06, 0.3)), _iron_mat, Vector3(0, cy - 0.25, 0), Vector3.ZERO, Vector3.ONE, "LanternBase")
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_tile_mi(pivot, PixelArt.box(Vector3(0.045, 0.5, 0.045)), _iron_mat, Vector3(float(sx) * 0.17, cy, float(sz) * 0.17), Vector3.ZERO, Vector3.ONE, "LanternPost")
	_tile_mi(pivot, PixelArt.sphere(0.15, 6, 3), _scroll_lantern_mat, Vector3(0, cy, 0), Vector3.ZERO, Vector3(1.0, 1.15, 1.0), "LanternCore")
	var qm := QuadMesh.new()
	qm.size = Vector2(0.95, 0.95)
	qm.material = _scroll_glow_warm_mat
	_tile_mi(pivot, qm, _scroll_glow_warm_mat, Vector3(0, cy, 0), Vector3.ZERO, Vector3.ONE, "LanternGlow")
	_spin_nodes.append({"node": pivot, "base": Vector3.ZERO, "type": "lantern", "phase": rng.randf() * TAU})


func _add_scroll_glow(tile: Node3D, pos: Vector3, size: float, mat: StandardMaterial3D, node_name: String) -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.material = mat
	_tile_mi(tile, qm, mat, pos, Vector3.ZERO, Vector3.ONE, node_name)


func _add_scroll_side_extras(tile: Node3D, side: float, variant: int, hero_type: int, rng: RandomNumberGenerator) -> void:
	match hero_type:
		0:
			# Colossus: two teal eyes, gold brow/crest and a crystal tuft by the pedestal.
			var zc: float = -0.45 + float(variant % 3) * 0.18
			_tile_mi(tile, PixelArt.box(Vector3(0.2, 0.075, 0.1)), _rune_teal_mat, Vector3(side * 9.08, 4.17, zc + 0.52), Vector3(0, 0, -14.0 * side), Vector3.ONE, "ColossusEye")
			_tile_mi(tile, PixelArt.box(Vector3(0.2, 0.075, 0.1)), _rune_teal_mat, Vector3(side * 9.43, 4.17, zc + 0.52), Vector3(0, 0, -14.0 * side), Vector3.ONE, "ColossusEye")
			_tile_mi(tile, PixelArt.box(Vector3(0.36, 0.11, 0.1)), _rune_gold_mat, Vector3(side * 9.37, 3.46, zc + 0.66), Vector3(0, 0, -8.0 * side), Vector3.ONE, "ColossusCrest")
			_add_scroll_glow(tile, Vector3(side * 9.25, 4.2, zc + 0.62), 1.25, _scroll_glow_teal_mat, "ColossusEyeGlow")
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.87, 0.72, zc - 1.55), 0.82, false, rng)
		1:
			# Leviathan ribs: glowing spine nodes and clusters at both feet.
			_tile_mi(tile, PixelArt.box(Vector3(0.19, 0.19, 0.34)), _rune_teal_mat, Vector3(side * 10.26, 4.46, -0.4), Vector3(10, 0, 0), Vector3.ONE, "SpineRune")
			_tile_mi(tile, PixelArt.box(Vector3(0.17, 0.17, 0.3)), _rune_gold_mat, Vector3(side * 10.52, 4.38, 2.25), Vector3(10, 0, 0), Vector3.ONE, "SpineRune")
			_add_scroll_glow(tile, Vector3(side * 10.28, 4.55, -0.4), 1.25, _scroll_glow_teal_mat, "SpineGlow")
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.9, 0.7, -2.25), 0.9, true, rng)
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.85, 0.65, 2.45), 0.78, false, rng)
		2:
			# Aqueduct: keystone glow + animated banner under the repaired span.
			_tile_mi(tile, PixelArt.box(Vector3(0.34, 0.2, 0.16)), _rune_gold_mat, Vector3(side * 9.58, 4.44, -2.0), Vector3(0, 0, 4.0 * side), Vector3.ONE, "KeystoneRune")
			_add_scroll_glow(tile, Vector3(side * 9.58, 4.46, -2.0), 0.8, _scroll_glow_warm_mat, "KeystoneGlow")
			_add_scroll_banner(tile, Vector3(side * 8.28, 4.14, -0.55), side, rng)
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.9, 0.66, 2.7), 0.72, false, rng)
		3:
			# Chain shrine: swinging lantern under the beam, banners and altar rune.
			_add_scroll_lantern(tile, Vector3(side * 9.3, 3.84, 0.2 - 1.05), 1.65, rng)
			_add_scroll_banner(tile, Vector3(side * 8.8, 3.98, 0.2 - 0.55), side, rng)
			_add_scroll_banner(tile, Vector3(side * 8.8, 3.98, 0.2 + 0.55), side, rng)
			_tile_mi(tile, PixelArt.box(Vector3(0.38, 0.1, 0.52)), _rune_gold_mat, Vector3(side * 9.95, 1.52, 0.2), Vector3(0, 12.0 * side, 0), Vector3.ONE, "AltarRune")
			_add_scroll_glow(tile, Vector3(side * 9.95, 1.62, 0.2), 0.85, _scroll_glow_warm_mat, "AltarGlow")
			_add_scroll_crystal_cluster(tile, Vector3(side * 10.4, 0.84, 0.22), 0.72, false, rng)
		_:
			# Crystal geode + obelisk: bright geode clusters and a vertical rune seam.
			var violet_main: bool = side > 0.0
			_add_scroll_crystal_cluster(tile, Vector3(side * 9.22, 0.46, 0.92), 1.2, violet_main, rng)
			_add_scroll_crystal_cluster(tile, Vector3(side * 8.75, 0.52, -1.55), 0.92, not violet_main, rng)
			_tile_mi(tile, PixelArt.box(Vector3(0.14, 0.86, 0.14)), _rune_gold_mat if violet_main else _rune_teal_mat, Vector3(side * 10.46, 3.05, 0.28), Vector3(0, 0, -7.0 * side), Vector3.ONE, "ObeliskSeam")
			_add_scroll_glow(tile, Vector3(side * 10.48, 3.05, 0.42), 1.1, _scroll_glow_violet_mat if violet_main else _scroll_glow_teal_mat, "ObeliskSeamGlow")


func _build_scroll_far_layer() -> void:
	# Slow 0.22x parallax layer: giant distant citadel spires / leviathan arches on both flanks.
	var rng := RandomNumberGenerator.new()
	rng.seed = 88421
	for i in SCROLL_TILE_COUNT:
		var far := Node3D.new()
		far.name = "ScrollFar_%d" % i
		var z0: float = -18.6 + float(i) * SCROLL_TILE_LEN
		far.position = Vector3(0, 0, z0)
		_scroll_root.add_child(far)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side_v in [-1.0, 1.0]:
			var side: float = float(side_v)
			for k in 2:
				var x_abs: float = 19.4 + float(k) * 4.2 + rng.randf_range(0.0, 1.5)
				var bh: float = rng.randf_range(11.0, 17.5) if k == 0 else rng.randf_range(7.0, 11.5)
				var br: float = rng.randf_range(2.3, 3.6)
				var zz: float = rng.randf_range(-3.2, 3.2)
				var col: Color = Color(0.25, 0.25, 0.47).lerp(Color(0.39, 0.37, 0.66), rng.randf_range(0.0, 0.55))
				if k == 1:
					col = col.darkened(0.12)
				_sst_prism(st, Vector3(side * x_abs, -0.8, zz), br, br * 0.32, bh, 6, Vector3(0, rng.randf_range(0, 360), rng.randf_range(-6, 6)), col, true)
				_sst_prism(st, Vector3(side * (x_abs - 2.7), -0.7, zz + rng.randf_range(-2.1, 2.1)), br * 0.55, br * 0.1, bh * 0.52, 5, Vector3(0, rng.randf_range(0, 360), rng.randf_range(-10, 10)), col.darkened(0.12), true)
				if k == 0 and (i + (0 if side < 0.0 else 2)) % 3 == 0:
					_sst_rib_arc(st, side, 18.3, 4.0, 8.4, -0.2, zz + 2.0, 1.0, 0.8, col.darkened(0.06), 0.1, PI * 0.9, 8)
		var mesh: ArrayMesh = st.commit()
		_tile_mi(far, mesh, _rock_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "FarSilhouettes", false)
		# a tiny violet beacon slit gives the far layer a sense of scale
		if i % 2 == 0:
			_tile_mi(far, PixelArt.box(Vector3(0.24, 1.7, 0.2)), _crystal_violet_mat, Vector3(20.6, 6.2 + float(i % 3) * 0.6, float(i % 5) - 2.0), Vector3(0, 0, -6), Vector3.ONE, "FarBeacon")
		_scroll_far_tiles.append(far)


func _build_scroll_atmosphere() -> void:
	# Two side-only drifting motes emitters: nothing hugs the center play lane.
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var motes := CPUParticles3D.new()
		motes.name = "ScrollSideMotes_L" if side < 0.0 else "ScrollSideMotes_R"
		motes.amount = 18
		motes.lifetime = 7.5
		motes.preprocess = 7.5
		motes.randomness = 0.9
		motes.local_coords = true
		motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		motes.emission_box_extents = Vector3(3.2, 1.4, 13.8)
		motes.position = Vector3(side * 11.2, 2.2, -6.0)
		motes.direction = Vector3(0, 1, 0)
		motes.spread = 28.0
		motes.initial_velocity_min = 0.05
		motes.initial_velocity_max = 0.24
		motes.gravity = Vector3(0, 0.025, 0)
		motes.scale_amount_min = 0.09
		motes.scale_amount_max = 0.2
		motes.color = Color(0.56, 0.86, 1.0, 0.46) if side < 0.0 else Color(1.0, 0.62, 0.42, 0.42)
		motes.color_ramp = _soft_ramp()
		motes.mesh = PixelArt.particle_mesh(0.28, "glow_soft", true)
		_scroll_root.add_child(motes)
		_scroll_dust_nodes.append(motes)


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
			for k in 2:
				var base_r: float = rng.randf_range(1.9, 2.8)
				var top_r: float = base_r * rng.randf_range(0.4, 0.6)
				var height: float = rng.randf_range(5.0, 8.2)
				var col_data: Dictionary = _make_rock_column(base_r, top_r, height, 7, Color(0.08, 0.08, 0.19), Color(0.15, 0.16, 0.34), Color(0.10, 0.20, 0.27))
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
