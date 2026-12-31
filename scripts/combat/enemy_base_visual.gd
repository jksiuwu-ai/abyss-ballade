extends Node3D
## Enemy ground base: either layered markers or a low stone plate, built from the
## exact collision polygon in enemy.base_polygon_local so players can read bounce angles.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const HitShape = preload("res://scripts/combat/hit_shape.gd")

const Y_FILL := 0.041
const Y_INSET := 0.043
const Y_INSET_RING := 0.0445
const Y_OUTLINE := 0.046
const Y_RIM := 0.048
const Y_PIP := 0.050
const STONE_TOP_Y := 0.135

var polygon: PackedVector2Array = PackedVector2Array()
var accent_color: Color = Color("#ffe35a")
var base_color: Color = Color("#9B6CFF")
var built: bool = false

var _fill: MeshInstance3D
var _inset: MeshInstance3D
var _inset_ring: MeshInstance3D
var _outline: MeshInstance3D
var _rim: MeshInstance3D
var _pips: MeshInstance3D
var _fill_mat: StandardMaterial3D
var _inset_mat: StandardMaterial3D
var _inset_ring_mat: StandardMaterial3D
var _outline_mat: StandardMaterial3D
var _rim_mat: StandardMaterial3D
var _pip_mat: StandardMaterial3D
var _stone_plate: bool = false
var _base_form: String = "plate"
var _base_tex: String = "rock_051"
var _fill_base: Color = Color("#2b2147", 0.68)
var _t: float = 0.0
var _windup: float = 0.0
var _flash: float = 0.0
var _spawn_w: float = 1.0


## Plate top height per base form (rigs stand the sprite feet on this plane).
static func top_y_for(form: String) -> float:
	match form:
		"altar":
			return 0.26
		"wall":
			return 0.21
		"shield":
			return 0.17
		"energy":
			return 0.15
		_:
			return STONE_TOP_Y


func build(poly: PackedVector2Array, accent: Color, base_col: Color, use_stone_plate: bool = false, form: String = "plate", tex: String = "rock_051") -> void:
	if built or poly.size() < 3:
		return
	polygon = poly.duplicate()
	accent_color = accent
	base_color = base_col
	_stone_plate = use_stone_plate
	_base_form = form
	_base_tex = tex
	if _stone_plate:
		_build_stone_plate()
		built = true
		return
	var ext: Vector2 = HitShape.polygon_extents(polygon)
	var max_ext: float = maxf(ext.x, ext.y)
	var dark_hw: float = clampf(max_ext * 0.045, 0.050, 0.100)
	var rim_hw: float = dark_hw * 0.46
	var inset_hw: float = clampf(dark_hw * 0.20, 0.012, 0.022)
	var inset_poly: PackedVector2Array = HitShape.scaled_polygon(polygon, 0.70)
	_fill_base = Color("#0d0a19").lerp(base_col.darkened(0.42), 0.48)
	_fill_base.a = 0.68

	_fill_mat = PixelArt.material(_fill_base, {"unshaded": true, "alpha": true, "priority": 1})
	_fill = _mk_mesh("BaseFill", PixelArt.polygon_plate(polygon, Y_FILL), _fill_mat)

	_inset_mat = PixelArt.material(Color(accent_color.r, accent_color.g, accent_color.b, 0.16), {"unshaded": true, "alpha": true, "priority": 2})
	_inset = _mk_mesh("BaseInset", PixelArt.polygon_plate(inset_poly, Y_INSET), _inset_mat)

	_inset_ring_mat = PixelArt.material(Color(accent_color.r, accent_color.g, accent_color.b, 0.40), {"unshaded": true, "alpha": true, "priority": 3})
	_inset_ring = _mk_mesh("BaseInsetRing", PixelArt.polygon_ring(inset_poly, inset_hw, Y_INSET_RING), _inset_ring_mat)

	_outline_mat = PixelArt.material(Color(0.02, 0.016, 0.035, 0.94), {"unshaded": true, "alpha": true, "priority": 4})
	_outline = _mk_mesh("BaseOutline", PixelArt.polygon_ring(polygon, dark_hw, Y_OUTLINE), _outline_mat)

	_rim_mat = PixelArt.material(accent_color.lightened(0.12), {"unshaded": true, "alpha": true, "priority": 5})
	_rim = _mk_mesh("BaseRim", PixelArt.polygon_ring(polygon, rim_hw, Y_RIM), _rim_mat)

	_pip_mat = PixelArt.material(accent_color.lightened(0.50), {"unshaded": true, "alpha": true, "additive": true, "priority": 6})
	var pip_r: float = clampf(max_ext * 0.060, 0.045, 0.105)
	_pips = _mk_mesh("BasePips", _build_pips_mesh(polygon, pip_r), _pip_mat)
	built = true
	_apply_colors()


func _build_stone_plate() -> void:
	const FLOOR_Y := 0.012
	const CONTACT_Y := 0.065
	var top_y: float = top_y_for(_base_form)
	var top_scale: float = 0.78
	match _base_form:
		"triangle":
			top_scale = 0.82
		"shield", "altar":
			top_scale = 0.84
		"wall":
			top_scale = 0.86
	var tint := Color.WHITE
	match _base_form:
		"shield":
			tint = Color(1.0, 0.92, 0.82)
		"wall":
			tint = Color(0.9, 0.95, 0.85)
		"altar":
			tint = Color(0.88, 0.78, 0.82)
		"triangle":
			tint = Color(0.95, 1.0, 0.9)
		"energy":
			tint = Color(0.82, 0.97, 1.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var bevel := SurfaceTool.new()
	bevel.begin(Mesh.PRIMITIVE_TRIANGLES)
	bevel.set_smooth_group(-1)
	# Bevel inwards: the upper edge of each side wall is still the real bounce edge.
	var top := PackedVector3Array()
	for p in polygon:
		top.append(Vector3(p.x * top_scale, top_y, p.y * top_scale))
	for i in polygon.size():
		var j := (i + 1) % polygon.size()
		var a := Vector3(polygon[i].x, CONTACT_Y, polygon[i].y)
		var b := Vector3(polygon[j].x, CONTACT_Y, polygon[j].y)
		var foot_a := Vector3(a.x, FLOOR_Y, a.z)
		var foot_b := Vector3(b.x, FLOOR_Y, b.z)
		st.set_color(Color("#666b85"))
		for v in [foot_a, foot_b, b, foot_a, b, a]:
			st.add_vertex(v)
		# Hold the stone facets at a readable value in Abyss lighting, without emission.
		var normal_x := (polygon[j] - polygon[i]).normalized().y
		var facet := Color("#9296ae").lerp(Color("#666d89"), (1.0 - normal_x) * 0.5)
		bevel.set_color(facet)
		for v in [a, b, top[j], a, top[j], top[i]]:
			bevel.add_vertex(v)
	st.set_color(Color("#868ba8"))
	var top2d := PackedVector2Array()
	for tp in top:
		top2d.append(Vector2(tp.x, tp.z))
	for tri in _triangulate_simple(top2d):
		for vi in tri:
			st.add_vertex(top[int(vi)])
	st.generate_normals()
	st.set_material(CC0Materials.pbr(_base_tex, tint, {
		"vertex_color": true, "triplanar": true, "uv_scale": 1.1,
		"normal_scale": 0.18, "specular": 0.16,
	}))
	bevel.generate_normals()
	bevel.set_material(CC0Materials.pbr(_base_tex, tint, {
		"vertex_color": true, "triplanar": true, "uv_scale": 1.1, "unshaded": true,
	}))
	if OS.has_feature("web"):
		_mk_mesh("StonePlate", st.commit(), null)
	else:
		_mk_mesh("StonePlate", bevel.commit(st.commit()), null)
	if _base_form == "energy" and not OS.has_feature("web"):
		var shield_mat := PixelArt.material(Color(0.35, 0.9, 1.0, 0.5), {"unshaded": true, "alpha": true, "priority": 3})
		_mk_mesh("EnergyShield", PixelArt.polygon_plate(HitShape.scaled_polygon(polygon, 0.66), top_y + 0.025), shield_mat)


## Ear-clipping triangulation for simple (possibly concave) polygons, CCW-positive input.
## Returns triangles as Arrays of vertex indices.
static func _triangulate_simple(poly: PackedVector2Array) -> Array:
	var idx: Array = []
	for i in poly.size():
		idx.append(i)
	var tris: Array = []
	var guard: int = 0
	while idx.size() > 3 and guard < 4096:
		guard += 1
		var clipped: bool = false
		for ii in idx.size():
			var n: int = idx.size()
			var i0: int = int(idx[posmod(ii - 1, n)])
			var i1: int = int(idx[ii])
			var i2: int = int(idx[posmod(ii + 1, n)])
			var a: Vector2 = poly[i0]
			var b: Vector2 = poly[i1]
			var c: Vector2 = poly[i2]
			if (b - a).cross(c - b) <= 0.0:
				continue
			var has_point: bool = false
			for jj in idx.size():
				var v: int = int(idx[jj])
				if v == i0 or v == i1 or v == i2:
					continue
				if _point_in_triangle(poly[v], a, b, c):
					has_point = true
					break
			if has_point:
				continue
			tris.append([i0, i1, i2])
			idx.remove_at(ii)
			clipped = true
			break
		if not clipped:
			break
	if idx.size() == 3:
		tris.append([int(idx[0]), int(idx[1]), int(idx[2])])
	elif idx.size() > 3:
		for ii in range(1, idx.size() - 1):
			tris.append([int(idx[0]), int(idx[ii]), int(idx[ii + 1])])
	return tris


static func _point_in_triangle(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1: float = (p - a).cross(b - a)
	var d2: float = (p - b).cross(c - b)
	var d3: float = (p - c).cross(a - c)
	var has_neg: bool = (d1 < -0.000001) or (d2 < -0.000001) or (d3 < -0.000001)
	var has_pos: bool = (d1 > 0.000001) or (d2 > 0.000001) or (d3 > 0.000001)
	return not (has_neg and has_pos)


## One combined mesh for every vertex diamond (keeps each base at 6 MeshInstance3D total).
func _build_pips_mesh(poly: PackedVector2Array, pip_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	for v in poly:
		var d0: Vector2 = v + Vector2(0.0, -pip_r)
		var d1: Vector2 = v + Vector2(pip_r * 0.78, 0.0)
		var d2: Vector2 = v + Vector2(0.0, pip_r)
		var d3: Vector2 = v + Vector2(-pip_r * 0.78, 0.0)
		for tri in [[d0, d1, d2], [d0, d2, d3]]:
			for q in tri:
				st.set_normal(up)
				st.set_uv(q * 0.5)
				st.add_vertex(Vector3(q.x, Y_PIP, q.y))
	return st.commit()


func _mk_mesh(nm: String, mesh: ArrayMesh, mat: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func set_accent(col: Color) -> void:
	accent_color = col
	if built:
		_apply_colors()


func set_flash(amount: float) -> void:
	_flash = clampf(amount, 0.0, 1.0)
	if built:
		_apply_colors()


func update_visual(t: float, windup_w: float, flash: float, spawn_w: float) -> void:
	if not built or _stone_plate:
		return
	_t = t
	_windup = clampf(windup_w, 0.0, 1.0)
	_flash = clampf(flash, 0.0, 1.0)
	_spawn_w = clampf(spawn_w, 0.0, 1.0)
	var pop: float = 0.82 + 0.18 * (1.0 - pow(1.0 - _spawn_w, 3.0))
	scale = Vector3(pop, 1.0, pop)
	_apply_colors()


func _apply_colors() -> void:
	if _stone_plate:
		return
	var pulse: float = 0.5 + 0.5 * sin(_t * 2.6)
	var w: float = _windup
	var fl: float = _flash
	if _fill_mat != null:
		var fc: Color = _fill_base.lerp(Color(1.0, 0.97, 0.92, _fill_base.a), 0.58 * fl + 0.06 * w)
		fc.a = clampf(_fill_base.a + 0.10 * w + 0.24 * fl, 0.0, 1.0)
		_fill_mat.albedo_color = fc
	if _inset_mat != null:
		var ic: Color = accent_color.lerp(Color(1.0, 0.96, 0.88), 0.25 + 0.60 * fl)
		ic.a = clampf(0.12 + 0.07 * pulse + 0.20 * w + 0.42 * fl, 0.0, 1.0)
		_inset_mat.albedo_color = ic
	if _inset_ring_mat != null:
		var irc: Color = accent_color.lerp(Color(1.0, 0.96, 0.88), 0.15 + 0.65 * fl)
		irc.a = clampf(0.32 + 0.12 * pulse + 0.26 * w + 0.38 * fl, 0.0, 1.0)
		_inset_ring_mat.albedo_color = irc
	if _rim_mat != null:
		var rc: Color = accent_color.lightened(0.10).lerp(Color(1.0, 0.98, 0.94), 0.30 + 0.65 * fl)
		rc.a = clampf(0.80 + 0.12 * pulse + 0.14 * w + 0.14 * fl, 0.0, 1.0)
		_rim_mat.albedo_color = rc
	if _pip_mat != null:
		var pc: Color = accent_color.lightened(0.50).lerp(Color(1.0, 0.98, 0.94), 0.35 + 0.65 * fl)
		pc.a = clampf(0.72 + 0.20 * pulse + 0.22 * w + 0.08 * fl, 0.0, 1.0)
		_pip_mat.albedo_color = pc


func reset_state() -> void:
	_t = 0.0
	_windup = 0.0
	_flash = 0.0
	_spawn_w = 1.0
	scale = Vector3.ONE
	if built:
		_apply_colors()


func count_base_meshes() -> int:
	return get_child_count()
