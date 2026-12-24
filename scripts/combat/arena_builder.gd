extends Node3D
## Builds the whole original 3D arena at runtime: pixel-textured floor, jagged low-poly
## cliffs on both sides, a rune seal, braziers, ruins, banners, crystals and a rift gate.
## All geometry is generated from primitives / SurfaceTool meshes. No external assets.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const Fx = preload("res://scripts/combat/fx.gd")

const LANE_HALF := 4.5

var _rng := RandomNumberGenerator.new()
var _t: float = 0.0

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


func _setup_materials() -> void:
	_floor_mat = PixelArt.material(Color(0.78, 0.80, 0.92), {"tex": "floor", "uv": Vector3(5.0, 16.5, 1.0), "roughness": 0.96})
	_floor_center_mat = PixelArt.material(Color(0.95, 0.9, 0.84), {"tex": "floor_center", "uv": Vector3(1.65, 16.5, 1.0), "roughness": 0.9})
	_apron_mat = PixelArt.material(Color(0.30, 0.30, 0.45), {"tex": "floor", "uv": Vector3(5.0, 16.5, 1.0), "roughness": 1.0})
	_under_mat = PixelArt.material(Color(0.14, 0.14, 0.26), {"tex": "floor", "uv": Vector3(30.0, 22.0, 1.0), "roughness": 1.0})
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
	_add_mesh(PixelArt.quad_plane(11.0, 32.0), _apron_mat, Vector3(-10.0, -0.06, -3.5), Vector3.ZERO, Vector3.ONE, "ApronL", false)
	_add_mesh(PixelArt.quad_plane(11.0, 32.0), _apron_mat, Vector3(10.0, -0.06, -3.5), Vector3.ZERO, Vector3.ONE, "ApronR", false)
	# main 9-unit battle lane
	_add_mesh(PixelArt.quad_plane(9.4, 32.0), _floor_mat, Vector3(0, 0.0, -3.5), Vector3.ZERO, Vector3.ONE, "LaneFloor", false)
	_add_mesh(PixelArt.quad_plane(3.16, 32.0), _floor_center_mat, Vector3(0, 0.015, -3.5), Vector3.ZERO, Vector3.ONE, "CenterRunner", false)
	# runner edge inlays
	for side in [-1.0, 1.0]:
		_add_mesh(PixelArt.box(Vector3(0.055, 0.03, 31.6)), _trim_gold_mat, Vector3(side * 1.61, 0.022, -3.5), Vector3.ZERO, Vector3.ONE, "RunnerTrim", false)
		# low curb separating lane from cliffs
		_add_mesh(PixelArt.box(Vector3(0.24, 0.13, 32.0)), _stone_dark_mat, Vector3(side * 4.58, 0.065, -3.5), Vector3.ZERO, Vector3.ONE, "Curb", false)
		# outer low curb pillars/blocks every 4 units
		for i in 8:
			var z: float = 9.5 - i * 4.0
			_add_mesh(PixelArt.box(Vector3(0.34, 0.2, 0.42)), _stone_mat, Vector3(side * 4.58, 0.1, z), Vector3.ZERO, Vector3.ONE, "CurbBlock", false)


func _build_lane_trim() -> void:
	# glowing pixel rune ticks just inside the curbs: they outline the playable lane
	for side in [-1.0, 1.0]:
		var i: int = 0
		var z: float = 9.0
		while z > -15.6:
			var mat: StandardMaterial3D = _rune_teal_mat if (i % 4 != 3) else _rune_gold_mat
			var w: float = 0.34 if (i % 2 == 0) else 0.22
			_add_mesh(PixelArt.box(Vector3(0.075, 0.02, w)), mat, Vector3(side * 4.3, 0.03, z), Vector3.ZERO, Vector3.ONE, "RuneTick", false)
			if i % 2 == 0:
				_add_mesh(PixelArt.box(Vector3(0.18, 0.02, 0.075)), mat, Vector3(side * 4.23, 0.03, z), Vector3.ZERO, Vector3.ONE, "RuneTickNub", false)
			z -= 2.05
			i += 1


# ---------------------------------------------------------------------------
# Jagged low-poly cliffs generated from SurfaceTool columns
# ---------------------------------------------------------------------------
func _build_cliffs() -> void:
	# Inner cliff line: its lane-facing base sits just outside x = 4.95.
	for side in [-1.0, 1.0]:
		_cliff_row(side, 0, -19.8, 12.4, 1.6, 1.3, 1.75, 0.48, 0.68, 2.5, 3.75, 4.95, 0.28, 0.0, 6, 7,
			Color(0.26, 0.26, 0.45), Color(0.47, 0.48, 0.75), Color(0.32, 0.56, 0.53), _inner_tops)
		_cliff_row(side, 1, -20.2, 12.8, 1.9, 1.7, 2.25, 0.45, 0.65, 4.1, 5.5, 5.4, 1.5, 0.0, 6, 8,
			Color(0.19, 0.19, 0.36), Color(0.36, 0.36, 0.62), Color(0.25, 0.45, 0.47), _mid_tops)
		_cliff_row(side, 2, -21.0, 13.2, 2.25, 2.25, 2.9, 0.45, 0.65, 5.8, 7.3, 8.2, 1.8, 0.0, 6, 8,
			Color(0.12, 0.12, 0.25), Color(0.24, 0.25, 0.47), Color(0.18, 0.31, 0.40), [])

	# rocky rubble hugging the cliff feet
	for side in [-1.0, 1.0]:
		for i in 16:
			var z: float = _rng.randf_range(-17.5, 11.2)
			var r: float = _rng.randf_range(0.24, 0.46)
			var x: float = side * (4.98 + r + _rng.randf_range(0.0, 0.35))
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
	_add_mesh(PixelArt.box(Vector3(9.1, 0.14, 1.35)), _stone_dark_mat, Vector3(0, 0.07, z_gate), Vector3.ZERO, Vector3.ONE, "GateDais")
	_add_mesh(PixelArt.box(Vector3(7.4, 0.08, 0.95)), _stone_mat, Vector3(0, 0.17, z_gate), Vector3.ZERO, Vector3.ONE, "GateStep")
	for side in [-1.0, 1.0]:
		var px: float = side * 4.04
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
			_add_mesh(PixelArt.cylinder(0.025, 0.15, hh, 5), _crystal_violet_mat, Vector3(side * (3.62 - k * 0.2), 0.26 + hh * 0.5, zz), Vector3(0, 0, side * (-8.0 - k * 10.0)), Vector3.ONE, "GateShard", false)

func _build_spawn_sigil() -> void:
	# faint violet rune ring in front of the gate marks the spawn line (z = -13.5)
	_spawn_ring_mat = PixelArt.glow_material("ring", Color(0.72, 0.42, 1.0, 0.38), {"vertex_color": false, "priority": 1})
	var rs: float = 4.0 * 1.15
	var mi := _add_mesh(PixelArt.quad_plane(2.0, 2.0), _spawn_ring_mat, Vector3(0, 0.032, -13.5), Vector3.ZERO, Vector3(rs, rs, rs), "SpawnSigil", false)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# inner dashed glyph ring
	var inner_mat := PixelArt.glow_material("ring", Color(0.46, 0.95, 0.9, 0.24), {"vertex_color": false, "priority": 1})
	var mi2 := _add_mesh(PixelArt.quad_plane(2.0, 2.0), inner_mat, Vector3(0, 0.034, -13.5), Vector3(0, 35, 0), Vector3(rs * 0.55, rs * 0.55, rs * 0.55), "SpawnSigilInner", false)
	mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# small facing chevrons along the spawn line
	for side in [-1.0, 1.0]:
		for k in 2:
			var x: float = side * (1.05 + k * 0.8)
			_add_mesh(PixelArt.box(Vector3(0.42, 0.022, 0.08)), _crystal_violet_mat, Vector3(x, 0.04, -13.15 + k * 0.2), Vector3(0, 0, 0), Vector3.ONE, "SpawnMark", false)


# ---------------------------------------------------------------------------
# Braziers, ruins, banners
# ---------------------------------------------------------------------------
func _build_braziers() -> void:
	var spots := [
		Vector3(-5.08, 0, 2.5), Vector3(5.08, 0, -0.7), Vector3(-5.08, 0, -3.9),
		Vector3(5.08, 0, -7.1), Vector3(-5.08, 0, -10.3), Vector3(5.08, 0, -12.4),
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
		{"pos": Vector3(5.1, 0, 1.15), "h": 1.75, "tilt": 5.0},
		{"pos": Vector3(-5.12, 0, -1.9), "h": 2.05, "tilt": -4.0},
		{"pos": Vector3(5.12, 0, -5.25), "h": 1.45, "tilt": 7.0},
		{"pos": Vector3(-5.12, 0, -8.55), "h": 1.95, "tilt": -6.0},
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
			var x: float = side * _rng.randf_range(6.9, 7.6)
			_add_mesh(PixelArt.cylinder(0.3, 0.34, 1.25, 6), _stone_mat, Vector3(x, 0.28, z), Vector3(84, 25 + k * 50, 0), Vector3.ONE, "FallenColumn")


func _build_banners() -> void:
	var banners := [
		{"pos": Vector3(-5.55, 0, -3.45), "side": -1.0},
		{"pos": Vector3(5.55, 0, -8.55), "side": 1.0},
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
	dust.emission_box_extents = Vector3(9.5, 2.6, 15.5)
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
	embers.emission_box_extents = Vector3(5.1, 0.4, 13.0)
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
		if sp.get("type", "") == "banner":
			var b: Vector3 = sp.base
			n.rotation_degrees = Vector3(b.x + sin(_t * 1.8 + float(sp.phase)) * 2.5, b.y + sin(_t * 1.1 + float(sp.phase)) * 5.0, b.z + sin(_t * 2.3 + float(sp.phase)) * 3.0)
