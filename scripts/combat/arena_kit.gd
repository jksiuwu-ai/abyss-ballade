extends RefCounted
## Procedural geometry kit + colour themes for the 3D arena rework (no external assets).
## Every helper appends vertex-coloured triangles to an existing SurfaceTool so the arena
## can merge static scenery into a handful of batches. Geometry is intentionally richer
## than the old primitives: chamfered blocks, fluted columns, segmented arches, faceted
## crystal clusters, layered roofs, statues, sentinels and other ruined-citadel props.

const THEMES := [
	{
		"name": "sunken_garden",
		"stone": Color(0.58, 0.60, 0.62), "stone_hi": Color(0.88, 0.88, 0.82), "stone_dk": Color(0.30, 0.36, 0.40),
		"trim": Color(0.98, 0.80, 0.38), "metal": Color(0.30, 0.36, 0.42), "moss": Color(0.22, 0.62, 0.44),
		"moss_hi": Color(0.56, 0.88, 0.58), "wood": Color(0.40, 0.28, 0.20), "wood_hi": Color(0.66, 0.46, 0.28),
		"banner": Color(0.86, 0.30, 0.36), "banner_hi": Color(0.98, 0.62, 0.48), "crystal": Color(0.28, 0.90, 0.88),
		"crystal_hi": Color(0.82, 1.0, 0.96), "rune": Color(0.46, 0.98, 0.82), "roof": Color(0.16, 0.46, 0.42),
		"roof_hi": Color(0.34, 0.72, 0.62), "bone": Color(0.90, 0.86, 0.76),
	},
	{
		"name": "ember_forge",
		"stone": Color(0.64, 0.44, 0.36), "stone_hi": Color(0.92, 0.72, 0.54), "stone_dk": Color(0.34, 0.20, 0.20),
		"trim": Color(1.0, 0.72, 0.28), "metal": Color(0.42, 0.24, 0.18), "moss": Color(0.50, 0.46, 0.22),
		"moss_hi": Color(0.78, 0.72, 0.34), "wood": Color(0.34, 0.18, 0.12), "wood_hi": Color(0.58, 0.32, 0.18),
		"banner": Color(0.92, 0.36, 0.18), "banner_hi": Color(1.0, 0.70, 0.30), "crystal": Color(1.0, 0.58, 0.22),
		"crystal_hi": Color(1.0, 0.92, 0.62), "rune": Color(1.0, 0.54, 0.22), "roof": Color(0.42, 0.22, 0.16),
		"roof_hi": Color(0.72, 0.36, 0.22), "bone": Color(0.86, 0.76, 0.64),
	},
	{
		"name": "astral_shrine",
		"stone": Color(0.50, 0.48, 0.70), "stone_hi": Color(0.84, 0.80, 0.96), "stone_dk": Color(0.24, 0.22, 0.42),
		"trim": Color(0.98, 0.72, 0.46), "metal": Color(0.36, 0.34, 0.52), "moss": Color(0.40, 0.36, 0.66),
		"moss_hi": Color(0.68, 0.60, 0.96), "wood": Color(0.28, 0.24, 0.36), "wood_hi": Color(0.48, 0.40, 0.60),
		"banner": Color(0.56, 0.36, 0.94), "banner_hi": Color(0.92, 0.62, 1.0), "crystal": Color(0.78, 0.52, 1.0),
		"crystal_hi": Color(1.0, 0.84, 1.0), "rune": Color(0.72, 0.52, 1.0), "roof": Color(0.24, 0.20, 0.48),
		"roof_hi": Color(0.48, 0.42, 0.84), "bone": Color(0.88, 0.84, 0.92),
	},
	{
		"name": "bone_colonnade",
		"stone": Color(0.68, 0.64, 0.58), "stone_hi": Color(0.98, 0.94, 0.84), "stone_dk": Color(0.34, 0.32, 0.34),
		"trim": Color(0.86, 0.68, 0.34), "metal": Color(0.26, 0.42, 0.38), "moss": Color(0.28, 0.52, 0.42),
		"moss_hi": Color(0.56, 0.84, 0.66), "wood": Color(0.38, 0.30, 0.24), "wood_hi": Color(0.62, 0.50, 0.36),
		"banner": Color(0.24, 0.52, 0.48), "banner_hi": Color(0.56, 0.86, 0.74), "crystal": Color(0.42, 0.90, 0.80),
		"crystal_hi": Color(0.86, 1.0, 0.94), "rune": Color(0.38, 0.88, 0.74), "roof": Color(0.30, 0.30, 0.32),
		"roof_hi": Color(0.56, 0.54, 0.50), "bone": Color(0.96, 0.92, 0.82),
	},
	{
		"name": "crystal_grotto",
		"stone": Color(0.42, 0.42, 0.66), "stone_hi": Color(0.74, 0.74, 0.98), "stone_dk": Color(0.20, 0.20, 0.38),
		"trim": Color(0.60, 0.94, 0.98), "metal": Color(0.28, 0.34, 0.48), "moss": Color(0.36, 0.30, 0.62),
		"moss_hi": Color(0.60, 0.52, 0.94), "wood": Color(0.24, 0.22, 0.36), "wood_hi": Color(0.42, 0.38, 0.56),
		"banner": Color(0.92, 0.34, 0.72), "banner_hi": Color(1.0, 0.66, 0.90), "crystal": Color(0.46, 0.90, 1.0),
		"crystal_hi": Color(0.94, 0.98, 1.0), "rune": Color(0.42, 0.92, 1.0), "roof": Color(0.20, 0.22, 0.44),
		"roof_hi": Color(0.42, 0.44, 0.80), "bone": Color(0.84, 0.86, 0.94),
	},
	{
		"name": "royal_processional",
		"stone": Color(0.60, 0.52, 0.50), "stone_hi": Color(0.92, 0.84, 0.74), "stone_dk": Color(0.32, 0.24, 0.30),
		"trim": Color(1.0, 0.80, 0.34), "metal": Color(0.38, 0.26, 0.22), "moss": Color(0.26, 0.48, 0.36),
		"moss_hi": Color(0.46, 0.72, 0.52), "wood": Color(0.36, 0.22, 0.18), "wood_hi": Color(0.60, 0.38, 0.24),
		"banner": Color(0.82, 0.16, 0.24), "banner_hi": Color(1.0, 0.58, 0.40), "crystal": Color(0.48, 0.66, 1.0),
		"crystal_hi": Color(0.84, 0.92, 1.0), "rune": Color(1.0, 0.72, 0.32), "roof": Color(0.36, 0.18, 0.22),
		"roof_hi": Color(0.70, 0.30, 0.28), "bone": Color(0.92, 0.86, 0.78),
	},
	{
		"name": "fungal_terrace",
		"stone": Color(0.46, 0.46, 0.52), "stone_hi": Color(0.80, 0.80, 0.78), "stone_dk": Color(0.24, 0.24, 0.34),
		"trim": Color(0.98, 0.74, 0.30), "metal": Color(0.28, 0.34, 0.34), "moss": Color(0.42, 0.62, 0.26),
		"moss_hi": Color(0.72, 0.88, 0.42), "wood": Color(0.32, 0.26, 0.24), "wood_hi": Color(0.54, 0.42, 0.32),
		"banner": Color(0.70, 0.34, 0.78), "banner_hi": Color(0.98, 0.62, 0.86), "crystal": Color(0.72, 0.92, 0.34),
		"crystal_hi": Color(0.96, 1.0, 0.72), "rune": Color(0.78, 0.96, 0.40), "roof": Color(0.32, 0.24, 0.40),
		"roof_hi": Color(0.62, 0.40, 0.64), "bone": Color(0.90, 0.84, 0.72),
	},
]


## Anime-background floor palettes (one per scroll tile variant; index 5 reused by the fixed arena).
const FLOOR_THEMES := [
	{ # Sunken Garden
		"base": Color("#6f9784"), "light": Color("#cfe8cd"), "shadow": Color("#355a55"), "seam": Color("#152728"),
		"inlay": Color("#f6c95c"), "accent": Color("#55e0c4"), "moss": Color("#3f8f62"),
		"runner_base": Color("#275e57"), "runner_light": Color("#ffe0aa"), "runner_shadow": Color("#123234"), "gloss": 0.5,
	},
	{ # Ember Forge
		"base": Color("#a56a4d"), "light": Color("#ffc890"), "shadow": Color("#5a2f2c"), "seam": Color("#271415"),
		"inlay": Color("#ffd15c"), "accent": Color("#ff7e3e"), "moss": Color("#8a7038"),
		"runner_base": Color("#6a2823"), "runner_light": Color("#ffc57a"), "runner_shadow": Color("#321318"), "gloss": 0.46,
	},
	{ # Astral Shrine
		"base": Color("#6c66a8"), "light": Color("#d8c6ff"), "shadow": Color("#3c3472"), "seam": Color("#191532"),
		"inlay": Color("#ffd27a"), "accent": Color("#b58cff"), "moss": Color("#5a4c96"),
		"runner_base": Color("#2f2770"), "runner_light": Color("#f2ccff"), "runner_shadow": Color("#141040"), "gloss": 0.56,
	},
	{ # Bone Colonnade
		"base": Color("#b09e84"), "light": Color("#f5e4c4"), "shadow": Color("#6a5b56"), "seam": Color("#2a2426"),
		"inlay": Color("#f2b95e"), "accent": Color("#52d5b3"), "moss": Color("#4f8f6e"),
		"runner_base": Color("#2c5a54"), "runner_light": Color("#ffe2ac"), "runner_shadow": Color("#173032"), "gloss": 0.44,
	},
	{ # Crystal Grotto
		"base": Color("#5f82aa"), "light": Color("#c2eaff"), "shadow": Color("#344e78"), "seam": Color("#132036"),
		"inlay": Color("#86f1ff"), "accent": Color("#ff7ad9"), "moss": Color("#4c62a2"),
		"runner_base": Color("#1d3468"), "runner_light": Color("#b8f2ff"), "runner_shadow": Color("#0c1734"), "gloss": 0.6,
	},
	{ # Royal Processional
		"base": Color("#a48c7b"), "light": Color("#ffe3ba"), "shadow": Color("#5c464f"), "seam": Color("#261820"),
		"inlay": Color("#ffd35a"), "accent": Color("#ff6f5c"), "moss": Color("#557f61"),
		"runner_base": Color("#6e2233"), "runner_light": Color("#ffbe98"), "runner_shadow": Color("#30101c"), "gloss": 0.54,
	},
	{ # Fungal Terrace
		"base": Color("#839274"), "light": Color("#dfe9b4"), "shadow": Color("#4a574a"), "seam": Color("#1c2622"),
		"inlay": Color("#ffc85a"), "accent": Color("#c47fe0"), "moss": Color("#5b8f42"),
		"runner_base": Color("#3e315c"), "runner_light": Color("#ffc4ea"), "runner_shadow": Color("#1a1430"), "gloss": 0.46,
	},
]


static func theme_for(variant: int) -> Dictionary:
	return THEMES[((variant % THEMES.size()) + THEMES.size()) % THEMES.size()]


static func floor_theme_for(variant: int) -> Dictionary:
	return FLOOR_THEMES[((variant % FLOOR_THEMES.size()) + FLOOR_THEMES.size()) % FLOOR_THEMES.size()]


static func shade(col: Color, amount: float) -> Color:
	return Color(clampf(col.r * amount, 0.0, 1.0), clampf(col.g * amount, 0.0, 1.0), clampf(col.b * amount, 0.0, 1.0), col.a)


static func mix(a: Color, b: Color, t: float) -> Color:
	return a.lerp(b, clampf(t, 0.0, 1.0))


static func face_col(col: Color, n: Vector3) -> Color:
	# Cheap directional bake: top bright, sides medium, underside dark; ties vertex colour to silhouette.
	var up: float = clampf(n.y, 0.0, 1.0)
	var side: float = 1.0 - absf(n.y)
	return shade(col, 0.80 + 0.30 * up + 0.12 * side)


static func smoothstep01(x: float) -> float:
	var t: float = clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# ---------------------------------------------------------------------------
# Low-level SurfaceTool emitters (all faces checked against expected normal)
# ---------------------------------------------------------------------------
static func _v(st: SurfaceTool, p: Vector3, n: Vector3, c: Color, uv: Vector2 = Vector2.ZERO) -> void:
	st.set_normal(n)
	st.set_color(c)
	st.set_uv(uv)
	st.add_vertex(p)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	if (b - a).cross(c - a).dot(n) < 0.0:
		_v(st, a, n, ca, Vector2(a.x, a.z) * 0.5)
		_v(st, c, n, cc, Vector2(c.x, c.z) * 0.5)
		_v(st, b, n, cb, Vector2(b.x, b.z) * 0.5)
	else:
		_v(st, a, n, ca, Vector2(a.x, a.z) * 0.5)
		_v(st, b, n, cb, Vector2(b.x, b.z) * 0.5)
		_v(st, c, n, cc, Vector2(c.x, c.z) * 0.5)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	# Split along a-c, flipping winding so the face points along n.
	if (b - a).cross(c - a).dot(n) < 0.0:
		_v(st, a, n, ca, Vector2(a.x, a.z) * 0.5)
		_v(st, d, n, cd, Vector2(d.x, d.z) * 0.5)
		_v(st, c, n, cc, Vector2(c.x, c.z) * 0.5)
		_v(st, a, n, ca, Vector2(a.x, a.z) * 0.5)
		_v(st, c, n, cc, Vector2(c.x, c.z) * 0.5)
		_v(st, b, n, cb, Vector2(b.x, b.z) * 0.5)
	else:
		_v(st, a, n, ca, Vector2(a.x, a.z) * 0.5)
		_v(st, b, n, cb, Vector2(b.x, b.z) * 0.5)
		_v(st, c, n, cc, Vector2(c.x, c.z) * 0.5)
		_v(st, a, n, ca, Vector2(a.x, a.z) * 0.5)
		_v(st, c, n, cc, Vector2(c.x, c.z) * 0.5)
		_v(st, d, n, cd, Vector2(d.x, d.z) * 0.5)


## Simple oriented box with coloured faces.
static func box(st: SurfaceTool, center: Vector3, size: Vector3, rot_deg: Vector3, col: Color, top_col: Color = Color(0, 0, 0, 0)) -> void:
	var basis := Basis.from_euler(rot_deg * (PI / 180.0))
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
	var tc: Color = top_col if top_col.a > 0.0 else shade(col, 1.12)
	for f in faces:
		var idx: Array = f
		var ln: Vector3 = idx[4]
		var wn: Vector3 = basis * ln
		var c: Color = tc if ln.y > 0.5 else face_col(col, ln)
		var p0: Vector3 = center + basis * corners[int(idx[0])]
		var p1: Vector3 = center + basis * corners[int(idx[1])]
		var p2: Vector3 = center + basis * corners[int(idx[2])]
		var p3: Vector3 = center + basis * corners[int(idx[3])]
		_quad(st, p0, p1, p2, p3, wn, c, c, c, c)


## Chamfered (beveled) box: 6 inset faces + 12 edge bevels + 8 corner triangles (44 tris).
static func chamfered_box(st: SurfaceTool, center: Vector3, size: Vector3, rot_deg: Vector3, col: Color, bevel: float = 0.07, top_col: Color = Color(0, 0, 0, 0), panel_detail: bool = true) -> void:
	var basis := Basis.from_euler(rot_deg * (PI / 180.0))
	var h: Vector3 = size * 0.5
	var b: float = minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.42)
	if b <= 0.0005:
		box(st, center, size, rot_deg, col, top_col)
		return
	var hx: float = h.x
	var hy: float = h.y
	var hz: float = h.z
	var bc: Color = top_col if top_col.a > 0.0 else shade(col, 1.14)
	# 6 inset faces
	var px: Array[Vector3] = [Vector3(hx, -(hy - b), -(hz - b)), Vector3(hx, hy - b, -(hz - b)), Vector3(hx, hy - b, hz - b), Vector3(hx, -(hy - b), hz - b)]
	var nx: Array[Vector3] = [Vector3(-hx, -(hy - b), -(hz - b)), Vector3(-hx, -(hy - b), hz - b), Vector3(-hx, hy - b, hz - b), Vector3(-hx, hy - b, -(hz - b))]
	var py: Array[Vector3] = [Vector3(-(hx - b), hy, -(hz - b)), Vector3(-(hx - b), hy, hz - b), Vector3(hx - b, hy, hz - b), Vector3(hx - b, hy, -(hz - b))]
	var ny: Array[Vector3] = [Vector3(-(hx - b), -hy, hz - b), Vector3(-(hx - b), -hy, -(hz - b)), Vector3(hx - b, -hy, -(hz - b)), Vector3(hx - b, -hy, hz - b)]
	var pz: Array[Vector3] = [Vector3(-(hx - b), -(hy - b), hz), Vector3(hx - b, -(hy - b), hz), Vector3(hx - b, hy - b, hz), Vector3(-(hx - b), hy - b, hz)]
	var nz: Array[Vector3] = [Vector3(hx - b, -(hy - b), -hz), Vector3(-(hx - b), -(hy - b), -hz), Vector3(-(hx - b), hy - b, -hz), Vector3(hx - b, hy - b, -hz)]
	if panel_detail:
		_emit_face_panel(st, center, basis, px, Vector3(1, 0, 0), face_col(col, Vector3(1, 0, 0)), b * 0.20)
		_emit_face_panel(st, center, basis, nx, Vector3(-1, 0, 0), face_col(col, Vector3(-1, 0, 0)), b * 0.20)
		_emit_face_panel(st, center, basis, py, Vector3(0, 1, 0), face_col(bc, Vector3(0, 1, 0)), b * 0.20)
		_emit_face_panel(st, center, basis, ny, Vector3(0, -1, 0), face_col(col, Vector3(0, -1, 0)), b * 0.20)
		_emit_face_panel(st, center, basis, pz, Vector3(0, 0, 1), face_col(col, Vector3(0, 0, 1)), b * 0.20)
		_emit_face_panel(st, center, basis, nz, Vector3(0, 0, -1), face_col(col, Vector3(0, 0, -1)), b * 0.20)
	else:
		_emit_local_quad(st, center, basis, px, Vector3(1, 0, 0), face_col(col, Vector3(1, 0, 0)))
		_emit_local_quad(st, center, basis, nx, Vector3(-1, 0, 0), face_col(col, Vector3(-1, 0, 0)))
		_emit_local_quad(st, center, basis, py, Vector3(0, 1, 0), face_col(bc, Vector3(0, 1, 0)))
		_emit_local_quad(st, center, basis, ny, Vector3(0, -1, 0), face_col(col, Vector3(0, -1, 0)))
		_emit_local_quad(st, center, basis, pz, Vector3(0, 0, 1), face_col(col, Vector3(0, 0, 1)))
		_emit_local_quad(st, center, basis, nz, Vector3(0, 0, -1), face_col(col, Vector3(0, 0, -1)))
	# 12 edge bevels (4 along each axis)
	for sa in [-1.0, 1.0]:
		for sb in [-1.0, 1.0]:
			var sx: float = float(sa)
			var sy: float = float(sb)
			# edges parallel to Z: between X face and Y face
			var nz_xy: Vector3 = Vector3(sx, sy, 0.0).normalized()
			var a1 := Vector3(sx * hx, sy * (hy - b), -(hz - b))
			var a2 := Vector3(sx * hx, sy * (hy - b), hz - b)
			var b1 := Vector3(sx * (hx - b), sy * hy, -(hz - b))
			var b2 := Vector3(sx * (hx - b), sy * hy, hz - b)
			_emit_local_quad_arr(st, center, basis, [a1, b1, b2, a2], nz_xy, face_col(col, nz_xy))
			# edges parallel to Y: between X face and Z face
			var ny_xz: Vector3 = Vector3(sx, 0.0, sy).normalized()
			var c1 := Vector3(sx * hx, -(hy - b), sy * (hz - b))
			var c2 := Vector3(sx * hx, hy - b, sy * (hz - b))
			var d1 := Vector3(sx * (hx - b), -(hy - b), sy * hz)
			var d2 := Vector3(sx * (hx - b), hy - b, sy * hz)
			_emit_local_quad_arr(st, center, basis, [c1, c2, d2, d1], ny_xz, face_col(col, ny_xz))
			# edges parallel to X: between Y face and Z face
			var nx_yz: Vector3 = Vector3(0.0, sx, sy).normalized()
			var e1 := Vector3(-(hx - b), sx * hy, sy * (hz - b))
			var e2 := Vector3(hx - b, sx * hy, sy * (hz - b))
			var f1 := Vector3(-(hx - b), sx * (hy - b), sy * hz)
			var f2 := Vector3(hx - b, sx * (hy - b), sy * hz)
			_emit_local_quad_arr(st, center, basis, [e1, e2, f2, f1], nx_yz, face_col(col, nx_yz))
	# 8 corner triangles
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var fx: float = float(sx)
				var fy: float = float(sy)
				var fz: float = float(sz)
				var p_x := Vector3(fx * hx, fy * (hy - b), fz * (hz - b))
				var p_y := Vector3(fx * (hx - b), fy * hy, fz * (hz - b))
				var p_z := Vector3(fx * (hx - b), fy * (hy - b), fz * hz)
				var cn: Vector3 = Vector3(fx, fy, fz).normalized()
				_tri(st, center + basis * p_x, center + basis * p_y, center + basis * p_z, basis * cn, face_col(col, cn), face_col(col, cn), face_col(col, cn))


static func _emit_face_panel(st: SurfaceTool, center: Vector3, basis: Basis, pts: Array, n_local: Vector3, col: Color, raise_d: float) -> void:
	# Replaces a flat face by a raised inner panel + 4 sloped border quads (+8 triangles per face).
	var p0: Vector3 = pts[0] as Vector3
	var p1: Vector3 = pts[1] as Vector3
	var p2: Vector3 = pts[2] as Vector3
	var p3: Vector3 = pts[3] as Vector3
	var fc: Vector3 = (p0 + p1 + p2 + p3) * 0.25
	var q0: Vector3 = fc.lerp(p0, 0.72) + n_local * raise_d
	var q1: Vector3 = fc.lerp(p1, 0.72) + n_local * raise_d
	var q2: Vector3 = fc.lerp(p2, 0.72) + n_local * raise_d
	var q3: Vector3 = fc.lerp(p3, 0.72) + n_local * raise_d
	var edge_col: Color = shade(col, 0.88)
	_emit_local_quad_arr(st, center, basis, [p0, p1, q1, q0], n_local, edge_col)
	_emit_local_quad_arr(st, center, basis, [p1, p2, q2, q1], n_local, edge_col)
	_emit_local_quad_arr(st, center, basis, [p2, p3, q3, q2], n_local, edge_col)
	_emit_local_quad_arr(st, center, basis, [p3, p0, q0, q3], n_local, edge_col)
	_emit_local_quad_arr(st, center, basis, [q0, q1, q2, q3], n_local, shade(col, 1.06))


static func _emit_local_quad(st: SurfaceTool, center: Vector3, basis: Basis, pts: Array, n_local: Vector3, col: Color) -> void:
	_emit_local_quad_arr(st, center, basis, pts, n_local, col)


static func _emit_local_quad_arr(st: SurfaceTool, center: Vector3, basis: Basis, pts: Array, n_local: Vector3, col: Color) -> void:
	var p0: Vector3 = center + basis * (pts[0] as Vector3)
	var p1: Vector3 = center + basis * (pts[1] as Vector3)
	var p2: Vector3 = center + basis * (pts[2] as Vector3)
	var p3: Vector3 = center + basis * (pts[3] as Vector3)
	var n: Vector3 = (basis * n_local).normalized()
	_quad(st, p0, p1, p2, p3, n, col, col, col, col)


## Extruded n-gon prism with optional flute stripes and top highlight.
static func prism(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, sides: int, rot_deg: Vector3, col: Color, top_col: Color = Color(0, 0, 0, 0), stripe: bool = false, caps: bool = true, auto_detail: bool = true) -> void:
	var basis := Basis.from_euler(rot_deg * (PI / 180.0))
	var n: int = maxi(3, sides)
	if auto_detail and sides >= 5:
		n = int(ceil(float(sides) * 1.5))  # +50% detail on curved/round prisms (4-sided keep square)
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i in n:
		var a: float = TAU * float(i) / float(n)
		bot.append(base + basis * Vector3(cos(a) * r0, 0.0, sin(a) * r0))
		top.append(base + basis * Vector3(cos(a) * r1, h, sin(a) * r1))
	var tc: Color = top_col if top_col.a > 0.0 else shade(col, 1.16)
	for i in n:
		var j: int = (i + 1) % n
		var am: float = TAU * (float(i) + 0.5) / float(n)
		var nl := Vector3(cos(am), (r0 - r1) / maxf(h, 0.001), sin(am)).normalized()
		var wn: Vector3 = (basis * nl).normalized()
		var c: Color = shade(col, 0.90 if (stripe and i % 2 == 0) else 1.04)
		var bc: Color = shade(c, 0.82)
		_quad(st, bot[i], bot[j], top[j], top[i], wn, bc, bc, c, c)
	if caps:
		var up: Vector3 = (basis * Vector3(0, 1, 0)).normalized()
		var cpos: Vector3 = base + basis * Vector3(0, h, 0)
		for i in n:
			var j2: int = (i + 1) % n
			_tri(st, cpos, top[i], top[j2], up, tc, tc, tc)
		var dn: Vector3 = (basis * Vector3(0, -1, 0)).normalized()
		for i in n:
			var j3: int = (i + 1) % n
			_tri(st, base, bot[i], bot[j3], dn, shade(col, 0.62), shade(col, 0.62), shade(col, 0.62))


## Double-terminated faceted crystal (6 sides by default) with tip highlight.
static func crystal(st: SurfaceTool, base: Vector3, height: float, radius: float, sides: int, rot_deg: Vector3, col: Color, col_hi: Color) -> void:
	var basis := Basis.from_euler(rot_deg * (PI / 180.0))
	var n: int = maxi(4, int(ceil(float(sides) * 1.5)))
	var r0: float = radius * 0.30
	var r1: float = radius
	var r2: float = radius * 0.80
	var y0: float = 0.0
	var y1: float = height * 0.22
	var y2: float = height * 0.68
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	var ring2: Array[Vector3] = []
	for i in n:
		var a: float = TAU * float(i) / float(n) + 0.2
		ring0.append(base + basis * Vector3(cos(a) * r0, y0, sin(a) * r0))
		ring1.append(base + basis * Vector3(cos(a) * r1, y1, sin(a) * r1))
		ring2.append(base + basis * Vector3(cos(a) * r2, y2, sin(a) * r2))
	var tip_b: Vector3 = base + basis * Vector3(0, -height * 0.10, 0)
	var tip_t: Vector3 = base + basis * Vector3(0, height, 0)
	var c_lo: Color = shade(col, 0.78)
	var c_mid: Color = col
	var c_hi: Color = col_hi
	for i in n:
		var j: int = (i + 1) % n
		var am: float = TAU * (float(i) + 0.5) / float(n)
		var wn: Vector3 = (basis * Vector3(cos(am), 0.18, sin(am))).normalized()
		var cf: Color = shade(c_mid, 0.88 if i % 2 == 0 else 1.06)
		_quad(st, ring1[i], ring1[j], ring2[j], ring2[i], wn, c_lo, c_lo, cf, cf)
		var wt: Vector3 = (basis * Vector3(cos(am) * 0.6, 0.8, sin(am) * 0.6)).normalized()
		_tri(st, ring2[i], ring2[j], tip_t, wt, c_hi, c_hi, c_hi)
		var wb: Vector3 = (basis * Vector3(cos(am) * 0.6, -0.8, sin(am) * 0.6)).normalized()
		_tri(st, ring0[i], ring0[j], tip_b, wb, c_lo, c_lo, shade(c_lo, 0.8))


## Clustered crystals rooted on a small rocky mound (deterministic via seed).
static func crystal_cluster(st: SurfaceTool, base: Vector3, scl: float, col: Color, col_hi: Color, seed_v: int, count: int = 5) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7919 + 13
	for i in count:
		var ang: float = rng.randf_range(0.0, TAU)
		var off_r: float = rng.randf_range(0.0, 0.30) * scl if i > 0 else 0.0
		var h: float = (rng.randf_range(0.55, 1.05) if i > 0 else rng.randf_range(1.05, 1.4)) * scl
		var rad: float = rng.randf_range(0.10, 0.18) * scl * (1.0 if i > 0 else 1.15)
		var tilt := Vector3(rng.randf_range(-28.0, 28.0) if i > 0 else rng.randf_range(-6.0, 6.0), rng.randf_range(0.0, 360.0), rng.randf_range(-28.0, 28.0) if i > 0 else rng.randf_range(-6.0, 6.0))
		var p: Vector3 = base + Vector3(cos(ang) * off_r, 0.0, sin(ang) * off_r)
		crystal(st, p, h, rad, 6, tilt, col.lerp(col_hi, rng.randf_range(0.0, 0.35)), col_hi)


## Fluted column with layered base and capital; optional broken/jagged top.
static func column(st: SurfaceTool, base: Vector3, height: float, radius: float, col: Color, hi: Color, dark: Color, sides: int = 10, broken: bool = false, rng: RandomNumberGenerator = null, tilt_deg: Vector3 = Vector3.ZERO) -> void:
	var b: float = base.y
	var h: float = height
	var shaft_sides: int = maxi(5, sides)
	chamfered_box(st, Vector3(base.x, b + 0.11, base.z), Vector3(radius * 2.9, 0.22, radius * 2.9), Vector3.ZERO, dark, 0.05)
	chamfered_box(st, Vector3(base.x, b + 0.31, base.z), Vector3(radius * 2.35, 0.18, radius * 2.35), Vector3.ZERO, col, 0.045, hi)
	prism(st, Vector3(base.x, b + 0.40, base.z), radius * 1.28, radius * 1.05, 0.20, 12, Vector3.ZERO, shade(col, 0.95), hi, false)
	var shaft_top: float = 0.60 + h
	# shaft in two stacked drums for extra silhouette detail
	var h_a: float = h * 0.52
	var h_b: float = h - h_a
	prism(st, Vector3(base.x, b + 0.60, base.z), radius * 1.02, radius * 0.95, h_a, shaft_sides, Vector3(tilt_deg.x, 0.0, tilt_deg.z), col, hi, true, false)
	prism(st, Vector3(base.x, b + 0.60 + h_a, base.z), radius * 0.97, radius * 0.90, h_b, shaft_sides, Vector3(tilt_deg.x, 0.0, tilt_deg.z), shade(col, 0.97), hi, true)
	prism(st, Vector3(base.x, b + 0.60 + h_a, base.z), radius * 1.01, radius * 1.01, 0.08, 12, Vector3.ZERO, hi, shade(hi, 1.05))
	prism(st, Vector3(base.x, b + 0.60 + h, base.z), radius * 1.05, radius * 1.10, 0.18, 12, Vector3.ZERO, hi, shade(hi, 1.05))
	chamfered_box(st, Vector3(base.x, b + shaft_top + 0.23, base.z), Vector3(radius * 2.3, 0.26, radius * 2.3), Vector3.ZERO, col, 0.05, hi)
	if broken:
		var r: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
		if rng == null:
			r.seed = 1234
		for i in 6:
			var ang: float = TAU * float(i) / 6.0 + r.randf_range(-0.2, 0.2)
			prism(st, Vector3(base.x + cos(ang) * radius * 0.45, b + shaft_top + 0.36, base.z + sin(ang) * radius * 0.45), radius * 0.32, radius * 0.05, r.randf_range(0.25, 0.7), 5, Vector3(r.randf_range(-18, 18), rad_to_deg(ang), r.randf_range(-18, 18)), mix(dark, col, 0.45), hi, false)


## Curved segmented arch (voussoirs) in a YZ plane at x = side * x_abs.
static func arch_yz(st: SurfaceTool, side: float, x_abs: float, z_center: float, half_span: float, rise: float, y0: float, depth: float, thick: float, col: Color, hi: Color, key_col: Color, segs: int = 9, skip_from: int = -1, skip_to: int = -1) -> void:
	var n: int = maxi(4, int(ceil(float(segs) * 1.5)))
	var pts: Array[Vector3] = []
	for i in n + 1:
		var a: float = PI * float(i) / float(n)
		pts.append(Vector3(side * x_abs, y0 + sin(a) * rise, z_center + cos(a) * half_span))
	for i in n:
		if skip_from >= 0 and i >= skip_from and i <= skip_to:
			continue
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var mid: Vector3 = (p0 + p1) * 0.5
		var is_key: bool = i == n / 2
		var c: Color = key_col if is_key else mix(col, hi, 0.25 + 0.5 * (float(i) / float(maxi(1, n))))
		beam(st, p0, p1, thick, depth, c, Vector3(side, 0.0, 0.0))
		# slightly extruded cap block at each voussoir joint for extra silhouette
		if i % 2 == 0 or is_key:
			chamfered_box(st, mid + Vector3(side * depth * 0.34, 0.0, 0.0), Vector3(depth * 0.86, thick * 1.18, thick * 0.55), Vector3(rad_to_deg(atan2(p1.y - p0.y, p1.z - p0.z)), 0.0, 0.0), c, 0.03)


static func beam(st: SurfaceTool, p0: Vector3, p1: Vector3, thick: float, depth: float, col: Color, ref_axis: Vector3 = Vector3(0, 0, 1)) -> void:
	var axis: Vector3 = p1 - p0
	var ln: float = axis.length()
	if ln < 0.0001:
		return
	var dir: Vector3 = axis / ln
	var ref: Vector3 = ref_axis
	if absf(dir.dot(ref_axis)) > 0.94:
		ref = Vector3(0, 1, 0)
	if absf(dir.dot(ref)) > 0.94:
		ref = Vector3(1, 0, 0)
	var u: Vector3 = dir.cross(ref).normalized() * (thick * 0.5)
	var v: Vector3 = dir.cross(u).normalized() * (depth * 0.5)
	var c0: Color = face_col(col, dir)
	var a0: Vector3 = p0 - u - v
	var a1: Vector3 = p0 + u - v
	var a2: Vector3 = p0 + u + v
	var a3: Vector3 = p0 - u + v
	var b0: Vector3 = p1 - u - v
	var b1: Vector3 = p1 + u - v
	var b2: Vector3 = p1 + u + v
	var b3: Vector3 = p1 - u + v
	_quad(st, a0, a1, b1, b0, -v.normalized(), c0, c0, c0, c0)
	_quad(st, a2, a3, b3, b2, v.normalized(), c0, c0, c0, c0)
	_quad(st, a1, a2, b2, b1, u.normalized(), c0, c0, c0, c0)
	_quad(st, a3, a0, b0, b3, -u.normalized(), c0, c0, c0, c0)
	_quad(st, a0, a3, a2, a1, -dir, shade(c0, 0.82), shade(c0, 0.82), shade(c0, 0.82), shade(c0, 0.82))
	_quad(st, b0, b1, b2, b3, dir, c0, c0, c0, c0)


## Hipped layered roof with upturned corner tips (pagoda / citadel flavour).
static func roof(st: SurfaceTool, center: Vector3, width: float, depth: float, height: float, col: Color, hi: Color, trim: Color, tiers: int = 2, rot_y_deg: float = 0.0, detail_rafters: bool = true) -> void:
	var tiers_n: int = maxi(1, tiers)
	var cur_w: float = width
	var cur_d: float = depth
	var y: float = center.y
	var basis := Basis.from_euler(Vector3(0, deg_to_rad(rot_y_deg), 0))
	for t in tiers_n:
		var th: float = height / float(tiers_n)
		var top_w: float = cur_w * 0.28
		var top_d: float = cur_d * 0.28
		prism(st, Vector3(center.x, y, center.z), cur_w * 0.5, top_w * 0.5, th * 0.86, 4, Vector3(0, 45.0 + rot_y_deg, 0), col, hi, true)
		# flared eave slab + trim band
		chamfered_box(st, Vector3(center.x, y + 0.035, center.z), Vector3(cur_w * 1.08, 0.07, cur_d * 1.08), Vector3(0, rot_y_deg, 0), shade(trim, 0.92), 0.025)
		chamfered_box(st, Vector3(center.x, y + th * 0.42, center.z), Vector3(cur_w * 0.62, 0.055, cur_d * 0.62), Vector3(0, rot_y_deg, 0), hi, 0.02)
		# upturned corner horns
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var cw: Vector3 = Vector3(center.x, y + 0.10, center.z) + basis * Vector3(sx * cur_w * 0.52, 0.0, sz * cur_d * 0.52)
				var ct: Vector3 = Vector3(center.x, y + 0.34, center.z) + basis * Vector3(sx * cur_w * 0.64, 0.0, sz * cur_d * 0.64)
				beam(st, cw, ct, 0.07, 0.07, trim, Vector3(0, 1, 0))
		# mid-eave rafter tails + under-eave brackets (extra faceting under every roof tier)
		if detail_rafters:
			for side_i in 4:
				var rr: float = 0.5 if side_i < 2 else -0.5
				var along: float = 0.30 if side_i % 2 == 0 else -0.30
				var mid_pt: Vector3
				var bsize: Vector3
				if side_i < 2:
					mid_pt = basis * Vector3(rr * cur_w * 1.10, 0.0, along * cur_d) + Vector3(center.x, y + 0.03, center.z)
					bsize = Vector3(0.15, 0.09, 0.16)
				else:
					mid_pt = basis * Vector3(along * cur_w, 0.0, rr * cur_d * 1.10) + Vector3(center.x, y + 0.03, center.z)
					bsize = Vector3(0.16, 0.09, 0.15)
				box(st, mid_pt, bsize, Vector3(0.0, rot_y_deg, 0.0), shade(trim, 0.84), trim)
			for sx2 in [-1.0, 1.0]:
				for sz2 in [-1.0, 1.0]:
					var br_pt: Vector3 = Vector3(center.x, y - 0.07, center.z) + basis * Vector3(sx2 * cur_w * 0.32, 0.0, sz2 * cur_d * 0.32)
					box(st, br_pt, Vector3(0.10, 0.15, 0.10), Vector3(0.0, rot_y_deg, 0.0), shade(col, 0.70), hi)
		y += th * 0.84
		cur_w *= 0.72
		cur_d *= 0.72
	# finial
	prism(st, Vector3(center.x, y, center.z), 0.10, 0.02, 0.42, 6, Vector3.ZERO, trim, hi, false)


## Chamfered carved stele / obelisk with coloured rune bands.
static func rune_stele(st: SurfaceTool, base: Vector3, width: float, height: float, col: Color, hi: Color, rune_col: Color, trim: Color, rot_y_deg: float = 0.0) -> void:
	var basis := Basis.from_euler(Vector3(0, deg_to_rad(rot_y_deg), 0))
	chamfered_box(st, base + Vector3(0, 0.16, 0), Vector3(width * 1.5, 0.32, width * 1.2), Vector3(0, rot_y_deg, 0), shade(col, 0.72), 0.06, hi)
	chamfered_box(st, base + Vector3(0, 0.45, 0), Vector3(width, 0.30, width * 0.8), Vector3(0, rot_y_deg, 0), col, 0.05, hi)
	prism(st, base + Vector3(0, 0.60, 0), width * 0.46, width * 0.32, height * 0.72, 4, Vector3(0, 45.0 + rot_y_deg, 0), col, hi, true)
	prism(st, base + Vector3(0, 0.60 + height * 0.72, 0), width * 0.32, width * 0.04, height * 0.28, 4, Vector3(0, 45.0 + rot_y_deg, 0), hi, rune_col, true)
	for k in 3:
		var yy: float = 0.85 + float(k) * height * 0.22
		var fwd: Vector3 = basis * Vector3(0, 0, width * 0.40)
		chamfered_box(st, base + Vector3(0, yy, 0) + fwd, Vector3(width * 0.5, 0.08, 0.05), Vector3(0, rot_y_deg, 0), rune_col, 0.02)
	chamfered_box(st, base + Vector3(0, 0.60 + height * 0.58, 0), Vector3(width * 0.74, 0.07, width * 0.74), Vector3(0, 45.0 + rot_y_deg, 0), trim, 0.02)


# ---------------------------------------------------------------------------
# New themed hero landmarks (each stays inside the reserved hero bay around hz)
# ---------------------------------------------------------------------------
static func hero_sun_altar(st: SurfaceTool, side: float, hz: float, b: float, theme: Dictionary, variant: int) -> void:
	var stone: Color = theme.stone
	var hi: Color = theme.stone_hi
	var dk: Color = theme.stone_dk
	var trim: Color = theme.trim
	var glow: Color = theme.crystal_hi
	# stepped 12-sided circular dais
	prism(st, Vector3(side * 10.0, b, hz), 1.72, 1.58, 0.26, 12, Vector3.ZERO, dk, stone, true)
	prism(st, Vector3(side * 10.0, b + 0.26, hz), 1.42, 1.30, 0.22, 12, Vector3.ZERO, stone, hi, true)
	prism(st, Vector3(side * 10.0, b + 0.48, hz), 1.08, 1.02, 0.16, 12, Vector3.ZERO, hi, trim, false)
	chamfered_box(st, Vector3(side * 10.0, b + 0.82, hz), Vector3(1.15, 0.56, 1.15), Vector3(0, 15.0 * side, 0), stone, 0.08, hi)
	chamfered_box(st, Vector3(side * 10.0, b + 1.14, hz), Vector3(0.82, 0.14, 0.82), Vector3(0, 15.0 * side, 0), trim, 0.04)
	# four corner obelisks
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			rune_stele(st, Vector3(side * 10.0 + float(sx) * 1.34, b + 0.26, hz + float(sz) * 1.22), 0.30, 2.15, stone, hi, trim, trim, 20.0 * side + float(sz) * 12.0)
	# vertical sun-ring behind the altar (two-sided ring of 16 voussoir blocks around a crystal core)
	var ring_c := Vector3(side * 10.15, b + 2.75, hz)
	for i in 16:
		var a0: float = TAU * float(i) / 16.0
		var a1: float = TAU * float(i + 1) / 16.0
		var r: float = 0.98
		var p0: Vector3 = ring_c + Vector3(0.0, sin(a0) * r, cos(a0) * r)
		var p1: Vector3 = ring_c + Vector3(0.0, sin(a1) * r, cos(a1) * r)
		var c: Color = trim if i % 2 == 0 else hi
		if i % 4 == 0:
			c = glow
		beam(st, p0, p1, 0.19, 0.22, c, Vector3(side, 0.0, 0.0))
	# radial sun rays
	for i in 8:
		var ang: float = TAU * float(i) / 8.0 + PI * 0.125
		var dirv: Vector3 = Vector3(0.0, sin(ang), cos(ang))
		beam(st, ring_c + dirv * 1.12, ring_c + dirv * 1.58, 0.06, 0.09, trim if i % 2 == 0 else hi, Vector3(side, 0.0, 0.0))
	# central standing crystal + altar bowl
	crystal(st, Vector3(side * 10.2, b + 1.25, hz), 1.55, 0.34, 6, Vector3(0.0, 15.0 * side, 0.0), theme.crystal, glow)
	prism(st, Vector3(side * 10.0, b + 1.20, hz), 0.54, 0.66, 0.26, 8, Vector3.ZERO, dk, hi, true)
	# tumbled blocks on the steps
	chamfered_box(st, Vector3(side * 8.58, b + 0.20, hz - 1.42), Vector3(0.62, 0.40, 0.52), Vector3(8, 30.0 * side, -10), mix(stone, dk, 0.4), 0.05, hi)
	chamfered_box(st, Vector3(side * 11.30, b + 0.18, hz + 1.28), Vector3(0.55, 0.36, 0.48), Vector3(-6, -22.0 * side, 12), mix(dk, stone, 0.5), 0.05, hi)


static func hero_grand_arch(st: SurfaceTool, side: float, hz: float, b: float, theme: Dictionary, variant: int) -> void:
	var stone: Color = theme.stone
	var hi: Color = theme.stone_hi
	var dk: Color = theme.stone_dk
	var trim: Color = theme.trim
	# two tall fluted columns and a thick segmented arch spanning the bay
	var x_abs: float = 10.0
	var z_a: float = hz - 1.30
	var z_b: float = hz + 1.30
	column(st, Vector3(side * x_abs, b, z_a), 2.35, 0.27, stone, hi, dk, 10, false)
	column(st, Vector3(side * x_abs, b, z_b), 2.35, 0.27, stone, hi, dk, 10, false)
	arch_yz(st, side, x_abs, hz, 1.30, 1.58, b + 3.18, 0.46, 0.28, stone, hi, trim, 10)
	# raised keystone + hanging crown crystal
	chamfered_box(st, Vector3(side * x_abs, b + 4.86, hz), Vector3(0.74, 0.66, 0.60), Vector3(0, 0, 0), trim, 0.07, hi)
	crystal(st, Vector3(side * x_abs, b + 4.35, hz), 0.62, 0.17, 6, Vector3(180, 0, 0), theme.crystal, theme.crystal_hi)
	# spandrel medallions & lower tie-beam
	for sz in [-1.0, 1.0]:
		chamfered_box(st, Vector3(side * (x_abs + 0.24), b + 3.86, hz + float(sz) * 0.66), Vector3(0.16, 0.42, 0.42), Vector3(0, 0, 0), theme.banner, 0.04, theme.banner_hi)
		beam(st, Vector3(side * x_abs, b + 3.12, hz + float(sz) * 0.95), Vector3(side * x_abs, b + 4.05, hz), 0.10, 0.16, trim, Vector3(side, 0, 0))
	# base plinth with stacked steps and urns
	chamfered_box(st, Vector3(side * x_abs, b + 0.16, hz), Vector3(1.9, 0.32, 3.65), Vector3.ZERO, dk, 0.08, stone)
	chamfered_box(st, Vector3(side * x_abs, b + 0.39, hz), Vector3(1.45, 0.18, 3.15), Vector3.ZERO, stone, 0.05, hi)
	for sz in [-1.0, 1.0]:
		prism(st, Vector3(side * (x_abs - 0.68), b + 0.48, hz + float(sz) * 1.72), 0.22, 0.30, 0.40, 8, Vector3.ZERO, dk, hi, true)
		prism(st, Vector3(side * (x_abs - 0.68), b + 0.88, hz + float(sz) * 1.72), 0.30, 0.17, 0.34, 8, Vector3.ZERO, trim, hi, true)
	# flank banners hanging inside
	chamfered_box(st, Vector3(side * (x_abs - 0.26), b + 2.45, hz - 0.95), Vector3(0.06, 1.05, 0.42), Vector3(0, 0, 0), theme.banner, 0.02, theme.banner_hi)
	chamfered_box(st, Vector3(side * (x_abs - 0.26), b + 2.15, hz + 0.95), Vector3(0.06, 0.90, 0.36), Vector3(0, 0, 0), theme.banner, 0.02, theme.banner_hi)
	# rubble at foot
	chamfered_box(st, Vector3(side * 8.72, b + 0.19, hz + 1.55), Vector3(0.58, 0.38, 0.48), Vector3(6, 24, -8), mix(dk, stone, 0.5), 0.05, hi)


static func hero_guardian_statue(st: SurfaceTool, side: float, hz: float, b: float, theme: Dictionary, variant: int) -> void:
	var stone: Color = theme.stone
	var hi: Color = theme.stone_hi
	var dk: Color = theme.stone_dk
	var trim: Color = theme.trim
	var x: float = side * 10.0
	# stepped pedestal
	chamfered_box(st, Vector3(x, b + 0.18, hz), Vector3(2.55, 0.36, 2.50), Vector3.ZERO, dk, 0.09, stone)
	chamfered_box(st, Vector3(x, b + 0.46, hz), Vector3(2.10, 0.20, 2.05), Vector3.ZERO, stone, 0.06, hi)
	prism(st, Vector3(x, b + 0.56, hz), 1.02, 0.92, 0.26, 12, Vector3.ZERO, stone, hi, true)
	# legs / greaves
	for sz in [-1.0, 1.0]:
		chamfered_box(st, Vector3(x + side * 0.10, b + 1.05, hz + float(sz) * 0.36), Vector3(0.62, 0.70, 0.50), Vector3(0, 0, 0), stone, 0.08, hi)
		chamfered_box(st, Vector3(x + side * 0.28, b + 0.86, hz + float(sz) * 0.38), Vector3(0.52, 0.34, 0.46), Vector3(0, 0, 0), dk, 0.05, hi)
	# skirt / tassets
	prism(st, Vector3(x, b + 1.36, hz), 0.82, 0.70, 0.62, 8, Vector3.ZERO, mix(stone, dk, 0.4), hi, true)
	chamfered_box(st, Vector3(x, b + 1.42, hz), Vector3(1.22, 0.16, 0.98), Vector3.ZERO, trim, 0.04)
	# torso cuirass
	chamfered_box(st, Vector3(x, b + 2.14, hz), Vector3(1.26, 0.92, 0.86), Vector3(0, 0, -4.0 * side), mix(stone, hi, 0.25), 0.10, hi)
	chamfered_box(st, Vector3(x - side * 0.34, b + 2.14, hz), Vector3(0.46, 0.58, 0.90), Vector3(0, 0, 0), dk, 0.06, stone)
	# chest sigil + belt gem
	chamfered_box(st, Vector3(x - side * 0.56, b + 2.22, hz), Vector3(0.12, 0.40, 0.40), Vector3(0, 0, 0), theme.crystal, 0.03, theme.crystal_hi)
	crystal(st, Vector3(x - side * 0.64, b + 2.16, hz), 0.34, 0.11, 6, Vector3(0, 0, -90.0 * side), theme.crystal, theme.crystal_hi)
	# pauldrons (massive layered shoulder blocks)
	for sz in [-1.0, 1.0]:
		chamfered_box(st, Vector3(x, b + 2.58, hz + float(sz) * 0.72), Vector3(0.95, 0.48, 0.68), Vector3(0, float(sz) * 12.0, 8.0 * side), mix(stone, hi, 0.35), 0.09, hi)
		chamfered_box(st, Vector3(x, b + 2.82, hz + float(sz) * 0.86), Vector3(0.68, 0.24, 0.50), Vector3(0, float(sz) * 18.0, 14.0 * side), trim, 0.05, hi)
		prism(st, Vector3(x + side * 0.15, b + 2.82, hz + float(sz) * 0.86), 0.13, 0.02, 0.46, 5, Vector3(0, 0, -18.0 * side), trim, hi, false)
	# arms + gauntlet resting on a greatsword (lane side) and a shield (outer side)
	chamfered_box(st, Vector3(x - side * 0.05, b + 1.90, hz - 0.84), Vector3(0.42, 0.92, 0.42), Vector3(0, 0, 10.0 * side), stone, 0.07, hi)
	chamfered_box(st, Vector3(x - side * 0.12, b + 1.42, hz - 0.94), Vector3(0.36, 0.34, 0.36), Vector3(0, 0, 0), dk, 0.05, hi)
	chamfered_box(st, Vector3(x - side * 0.04, b + 1.90, hz + 0.84), Vector3(0.42, 0.92, 0.42), Vector3(0, 0, 10.0 * side), stone, 0.07, hi)
	chamfered_box(st, Vector3(x - side * 0.10, b + 1.44, hz + 0.92), Vector3(0.36, 0.32, 0.36), Vector3(0, 0, 0), dk, 0.05, hi)
	# greatsword planted upright on lane side
	chamfered_box(st, Vector3(x - side * 0.42, b + 1.68, hz - 1.10), Vector3(0.12, 2.35, 0.34), Vector3(0, 0, 6.0 * side), hi, 0.03, mix(hi, trim, 0.4))
	chamfered_box(st, Vector3(x - side * 0.42, b + 2.86, hz - 1.10), Vector3(0.62, 0.14, 0.16), Vector3(0, 0, 6.0 * side), trim, 0.03)
	prism(st, Vector3(x - side * 0.42, b + 2.95, hz - 1.10), 0.10, 0.02, 0.42, 6, Vector3(0, 0, 6.0 * side), trim, hi, false)
	# round shield on outer side
	prism(st, Vector3(side * 11.32, b + 1.56, hz + 0.48), 0.68, 0.62, 0.16, 12, Vector3(0, 0, 90.0 * side), mix(stone, dk, 0.3), hi, true)
	prism(st, Vector3(side * 11.46, b + 1.56, hz + 0.48), 0.26, 0.20, 0.10, 8, Vector3(0, 0, 90.0 * side), trim, theme.crystal_hi, true)
	# helmet: faceted dome, cheek guards, crown horns
	chamfered_box(st, Vector3(x, b + 2.92, hz), Vector3(0.72, 0.66, 0.66), Vector3(0, 15.0 * side, 0), mix(stone, hi, 0.4), 0.10, hi)
	chamfered_box(st, Vector3(x - side * 0.38, b + 2.86, hz), Vector3(0.14, 0.34, 0.46), Vector3(0, 0, 0), dk, 0.03, hi)
	chamfered_box(st, Vector3(x - side * 0.48, b + 2.94, hz), Vector3(0.07, 0.12, 0.40), Vector3(0, 0, 0), theme.crystal, 0.02, theme.crystal_hi)
	for sz in [-1.0, 1.0]:
		beam(st, Vector3(x, b + 3.20, hz + float(sz) * 0.26), Vector3(x - side * 0.22, b + 3.66, hz + float(sz) * 0.56), 0.14, 0.14, trim, Vector3(side, 0, 0))
	chamfered_box(st, Vector3(x, b + 3.58, hz), Vector3(0.22, 0.26, 0.52), Vector3(0, 15.0 * side, 0), trim, 0.03, hi)
	# tattered cape behind (seen in profile)
	chamfered_box(st, Vector3(side * 10.62, b + 2.05, hz + 0.10), Vector3(0.18, 1.85, 1.30), Vector3(6.0, 0, -7.0 * side), theme.banner, 0.05, theme.banner_hi)


static func hero_crystal_organ(st: SurfaceTool, side: float, hz: float, b: float, theme: Dictionary, variant: int) -> void:
	var stone: Color = theme.stone
	var hi: Color = theme.stone_hi
	var dk: Color = theme.stone_dk
	var trim: Color = theme.trim
	var ccol: Color = theme.crystal
	var chi: Color = theme.crystal_hi
	var x: float = side * 10.05
	# faceted plinth & rib frame
	chamfered_box(st, Vector3(x, b + 0.18, hz), Vector3(2.6, 0.36, 2.7), Vector3(0, 8.0 * side, 0), dk, 0.09, stone)
	chamfered_box(st, Vector3(x, b + 0.45, hz), Vector3(2.1, 0.20, 2.2), Vector3(0, 8.0 * side, 0), stone, 0.06, hi)
	# arched ribcage of stone around the crystal pipes
	arch_yz(st, side, x + 0.34 * side, hz, 1.42, 2.9, b + 0.6, 0.34, 0.22, dk, stone, trim, 9)
	arch_yz(st, side, x - 0.46 * side, hz, 1.12, 2.25, b + 0.6, 0.26, 0.17, mix(stone, dk, 0.3), hi, trim, 8)
	# tall faceted crystals of varying height (the "pipes")
	var heights := [2.9, 2.35, 2.05, 1.72, 1.35]
	var offs := [0.0, -0.62, 0.62, -1.08, 1.08]
	for i in heights.size():
		var h: float = float(heights[i])
		var z: float = hz + float(offs[i])
		var tilt_x: float = float(offs[i]) * 10.0
		crystal(st, Vector3(x + float(i % 2) * 0.22 * side - 0.08 * side, b + 0.62, z), h, 0.30 - float(i % 2) * 0.05, 6, Vector3(tilt_x, 12.0 * side, -6.0 * side), ccol.lerp(theme.rune, float(i) * 0.08), chi)
		prism(st, Vector3(x - 0.1 * side, b + 0.42, z), 0.34, 0.25, 0.24, 8, Vector3.ZERO, trim, hi, true)
	# glowing rune strips on the plinth front (lane-facing)
	for k in 3:
		chamfered_box(st, Vector3(x - side * 1.32, b + 0.14 + float(k) * 0.14, hz + (float(k) - 1.0) * 0.62), Vector3(0.05, 0.08, 0.42), Vector3(0, 0, 0), theme.rune, 0.015, chi)
	# crystal seedlings spilling off the dais
	crystal_cluster(st, Vector3(side * 8.68, b + 0.36, hz + 1.05), 0.48, theme.crystal, chi, variant * 17 + 5, 4)
	# fallen broken rib at back edge
	beam(st, Vector3(side * 11.45, b + 0.56, hz - 1.0), Vector3(side * 11.75, b + 1.48, hz - 0.35), 0.22, 0.26, mix(dk, stone, 0.5), Vector3(0, 0, 1))


static func hero_forge_shrine(st: SurfaceTool, side: float, hz: float, b: float, theme: Dictionary, variant: int) -> void:
	var stone: Color = theme.stone
	var hi: Color = theme.stone_hi
	var dk: Color = theme.stone_dk
	var trim: Color = theme.trim
	var x: float = side * 10.0
	# stepped forge base
	chamfered_box(st, Vector3(x, b + 0.18, hz), Vector3(2.85, 0.36, 2.85), Vector3.ZERO, dk, 0.09, stone)
	chamfered_box(st, Vector3(x, b + 0.47, hz), Vector3(2.25, 0.22, 2.35), Vector3.ZERO, stone, 0.06, hi)
	# back wall / chimney stack with pagoda hood
	chamfered_box(st, Vector3(side * 10.68, b + 1.46, hz), Vector3(0.82, 2.0, 2.05), Vector3(0, 0, 0), mix(stone, dk, 0.35), 0.08, hi)
	chamfered_box(st, Vector3(side * 10.52, b + 2.55, hz), Vector3(1.02, 0.22, 2.32), Vector3(0, 0, 0), trim, 0.05, hi)
	prism(st, Vector3(side * 10.66, b + 2.66, hz), 0.56, 0.42, 1.62, 8, Vector3.ZERO, dk, stone, true)
	roof(st, Vector3(side * 10.66, b + 4.28, hz), 1.35, 1.35, 0.72, theme.roof, theme.roof_hi, trim, 2, 0.0)
	# furnace mouth with ember glow blocks
	chamfered_box(st, Vector3(side * 10.28, b + 1.05, hz), Vector3(0.14, 0.78, 1.05), Vector3(0, 0, 0), shade(dk, 0.6), 0.04)
	for k in 3:
		chamfered_box(st, Vector3(side * 10.19, b + 0.78 + float(k) * 0.24, hz + (float(k % 2) - 0.5) * 0.52), Vector3(0.06, 0.15, 0.44), Vector3(0, 0, 0), theme.crystal, 0.02, theme.crystal_hi)
	# two side fluted pillars holding the hood
	for sz in [-1.0, 1.0]:
		column(st, Vector3(x - side * 0.05, b + 0.58, hz + float(sz) * 1.16), 1.48, 0.17, stone, hi, dk, 8, false)
	# anvil + hammer + ingots on centre pad
	chamfered_box(st, Vector3(x - side * 0.44, b + 1.02, hz - 0.12), Vector3(0.78, 0.22, 0.44), Vector3(0, 8.0 * side, 0), mix(theme.metal, hi, 0.45), 0.05, hi)
	chamfered_box(st, Vector3(x - side * 0.58, b + 0.80, hz - 0.12), Vector3(0.46, 0.32, 0.36), Vector3(0, 8.0 * side, 0), dk, 0.05, hi)
	chamfered_box(st, Vector3(x - side * 0.98, b + 1.06, hz - 0.12), Vector3(0.28, 0.18, 0.22), Vector3(0, 8.0 * side, 0), theme.metal, 0.04, hi)
	beam(st, Vector3(x - side * 0.22, b + 1.02, hz + 0.44), Vector3(x - side * 0.78, b + 1.42, hz + 0.58), 0.08, 0.10, theme.wood_hi, Vector3(0, 1, 0))
	chamfered_box(st, Vector3(x - side * 0.82, b + 1.46, hz + 0.60), Vector3(0.30, 0.16, 0.22), Vector3(0, 20, 25.0 * side), trim, 0.03)
	for k in 2:
		chamfered_box(st, Vector3(x - side * 0.52, b + 0.68, hz + 0.58 + float(k) * 0.22), Vector3(0.44, 0.12, 0.18), Vector3(0, 20.0 * side, 0), trim, 0.025)
	# rows of small golden ingots / crystal cutters in front
	for k in 3:
		prism(st, Vector3(x - side * 0.68, b + 0.60, hz - 0.72 + float(k) * 0.26), 0.12, 0.08, 0.16, 6, Vector3.ZERO, trim, hi, false)
	# chain hanging with lantern-crystal
	for k in 4:
		var yy: float = b + 2.55 - float(k) * 0.16
		chamfered_box(st, Vector3(x - side * 0.72, yy, hz + 0.82), Vector3(0.05, 0.12, 0.05), Vector3(0, 45.0 * float(k), 0), theme.metal, 0.012)
	crystal(st, Vector3(x - side * 0.72, b + 1.82, hz + 0.82), 0.44, 0.14, 6, Vector3(180, 0, 0), theme.crystal, theme.crystal_hi)
	# coal bin / rubble
	prism(st, Vector3(side * 11.28, b + 0.58, hz - 0.72), 0.34, 0.44, 0.42, 8, Vector3.ZERO, mix(dk, stone, 0.4), hi, true)


static func hero_fungal_grove(st: SurfaceTool, side: float, hz: float, b: float, theme: Dictionary, variant: int) -> void:
	var stem: Color = mix(theme.stone, theme.bone, 0.45)
	var stem_dk: Color = mix(theme.stone_dk, theme.wood, 0.35)
	var cap: Color = theme.banner
	var cap_hi: Color = theme.banner_hi
	var glow: Color = theme.crystal_hi
	var x: float = side * 10.0
	# outcrop base with mossy steps
	prism(st, Vector3(x, b, hz), 1.62, 1.30, 0.34, 10, Vector3.ZERO, theme.moss, theme.moss_hi, true)
	prism(st, Vector3(x - side * 0.08, b + 0.34, hz), 1.15, 0.92, 0.30, 9, Vector3.ZERO, theme.moss_hi, theme.moss, true)
	chamfered_box(st, Vector3(x - side * 0.05, b + 0.58, hz), Vector3(1.3, 0.34, 1.22), Vector3(0, 14.0 * side, 0), theme.stone, 0.08, theme.stone_hi)
	# giant twisted trunk: stacked angled prisms with tiered branch collars
	var tx: float = x - side * 0.10
	var tz: float = hz
	var ty: float = b + 0.74
	for k in 5:
		var seg_h: float = 0.46 - float(k) * 0.035
		var rad0: float = 0.44 - float(k) * 0.065
		prism(st, Vector3(tx + sin(float(k) * 1.1) * 0.10 * side, ty, tz + cos(float(k) * 1.4) * 0.08), rad0, rad0 * 0.82, seg_h, 8, Vector3(3.0 * side, float(k) * 17.0, -4.0 * side), mix(stem, stem_dk, float(k) * 0.14), stem, true)
		ty += seg_h
		if k == 1 or k == 3:
			# shelf bracket fungus rings
			prism(st, Vector3(tx - side * 0.20, ty - 0.20, tz + 0.32), 0.26, 0.10, 0.10, 8, Vector3.ZERO, cap, cap_hi, true)
			prism(st, Vector3(tx + side * 0.18, ty - 0.02, tz - 0.30), 0.20, 0.08, 0.08, 8, Vector3.ZERO, cap_hi, cap, true)
	# giant umbrella cap with tiered underside gills
	var cap_base := Vector3(tx, ty - 0.06, tz)
	prism(st, cap_base, 0.30, 1.42, 0.34, 12, Vector3.ZERO, theme.banner, cap_hi, true)
	prism(st, cap_base + Vector3(0, 0.30, 0), 1.42, 0.92, 0.26, 12, Vector3.ZERO, cap, cap_hi, true)
	prism(st, cap_base + Vector3(0, 0.54, 0), 0.92, 0.34, 0.22, 10, Vector3.ZERO, cap_hi, cap, true)
	prism(st, cap_base + Vector3(0, -0.16, 0), 0.26, 0.88, 0.16, 12, Vector3(0, 0, 180), theme.stone_dk, cap, true)
	for i in 6:
		var a: float = TAU * float(i) / 6.0 + 0.26
		prism(st, cap_base + Vector3(cos(a) * 0.94, 0.20, sin(a) * 0.94), 0.12, 0.02, 0.24, 5, Vector3(0, 0, 40.0 * cos(a)), glow, cap_hi, false)
	# glowing spore pods under cap
	for i in 4:
		var a2: float = TAU * float(i) / 4.0 + 0.5
		prism(st, Vector3(tx + cos(a2) * 0.46, ty - 0.32, tz + sin(a2) * 0.46), 0.10, 0.03, 0.42, 5, Vector3(180, 0, 0), glow, theme.crystal, false)
	# satellite mushrooms around the base
	var mus := [[-1.05, 0.55, 0.72, 0.53], [0.92, 0.94, 0.58, 0.64], [-0.55, -0.98, 0.64, 0.58], [1.08, -0.55, 0.50, 0.42]]
	for rec in mus:
		var px: float = x - side * 0.0 + float(rec[0]) * 1.0 + side * 0.0
		var pz: float = hz + float(rec[1])
		var mh: float = float(rec[2])
		var mr: float = float(rec[3])
		prism(st, Vector3(side * 10.0 + float(rec[0]) * 0.92, b + 0.30, pz), mr * 0.24, mr * 0.20, mh, 7, Vector3(3.0, float(rec[0]) * 40.0, -3.0), stem, stem_dk, true)
		prism(st, Vector3(side * 10.0 + float(rec[0]) * 0.92, b + 0.30 + mh, pz), mr * 0.90, mr * 0.34, 0.16, 9, Vector3.ZERO, cap if float(rec[1]) > 0.0 else cap_hi, cap_hi, true)
		prism(st, Vector3(side * 10.0 + float(rec[0]) * 0.92, b + 0.30 + mh - 0.10, pz), mr * 0.22, mr * 0.55, 0.12, 9, Vector3(0, 0, 180), stem_dk, cap, true)
	# roots crawling over the base
	for k in 4:
		var a3: float = TAU * float(k) / 4.0 + 0.4
		beam(st, Vector3(tx, b + 0.66, tz), Vector3(x + cos(a3) * 1.25, b + 0.24, hz + sin(a3) * 1.18), 0.13, 0.16, stem_dk, Vector3(0, 1, 0))
	# moss cushions & firefly buds
	for k in 5:
		var a4: float = TAU * float(k) / 5.0 + 0.2
		prism(st, Vector3(x + cos(a4) * 1.15, b + 0.24, hz + sin(a4) * 1.1), 0.18, 0.08, 0.14, 6, Vector3.ZERO, theme.moss_hi, glow, false)


# ---------------------------------------------------------------------------
# Floor / cliff / far-layer dressing helpers (append to a SurfaceTool batch)
# ---------------------------------------------------------------------------
## Low-relief lane inlays: border bands, medallions, rune seams, central mosaic.
## Keeps all geometry <= 0.035 high so balls/enemies/aim preview stay readable.
static func floor_inlays(st: SurfaceTool, theme: Dictionary, variant: int, half_len: float) -> void:
	var ft: Dictionary = floor_theme_for(variant)
	var gold: Color = ft.inlay
	var hi: Color = (ft.base as Color).lerp(ft.light, 0.55)
	var rune: Color = ft.accent
	var deep: Color = (ft.seam as Color).lerp(ft.shadow, 0.5)
	var dark_band: Color = (ft.runner_base as Color).lerp(ft.shadow, 0.25)
	var glint: Color = ft.light
	# (removed: all lane-side trim bands/bars — dark band, gold/accent border lines, border plates,
	#  wedges, studs, dashed runner-edge seams, full-lane slab-seam lines, glowing ticks)
	# centre runner mosaic: alternating diamonds + cross bands + inner studs
	for k in 5:
		var zc: float = -half_len + 1.0 + float(k) * (half_len * 2.0 - 2.0) / 4.0
		var rr: float = 0.56 if (k + variant) % 2 == 0 else 0.42
		prism(st, Vector3(0.0, 0.012, zc), rr, rr, 0.026, 4, Vector3(0, 45, 0), gold if (k + variant) % 2 == 0 else hi, hi, false)
		prism(st, Vector3(0.0, 0.026, zc), rr * 0.55, rr * 0.55, 0.018, 4, Vector3(0, 45, 0), deep if (k + variant) % 2 == 0 else dark_band, rune, false)
		prism(st, Vector3(0.0, 0.034, zc), rr * 0.22, rr * 0.22, 0.014, 4, Vector3(0, 45, 0), glint, hi, false)
		box(st, Vector3(0.0, 0.014, zc), Vector3(1.66, 0.022, 0.055), Vector3(0, 0, 0), hi, hi)
		box(st, Vector3(0.0, 0.016, zc), Vector3(0.055, 0.026, 1.22), Vector3(0, 0, 0), hi, hi)
	# (removed: dashed runner-edge seams, full-lane dark slab-seam lines, border diamond plates,
	#  corner wedge plates and small border studs)


## Faceted strata cladding for the lane-facing vertical shelf walls (hides plain box faces).
static func cliff_facade(st: SurfaceTool, side: float, x_abs: float, y_bottom: float, y_top: float, half_len: float, theme: Dictionary, variant: int, seed_v: int, rows: int = 4, cols: int = 8) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 9973 + 41
	rows = maxi(2, int(ceil(float(rows) * 1.5)))
	cols = maxi(3, int(ceil(float(cols) * 1.5)))
	var palette := [theme.stone_dk, theme.stone, mix(theme.stone, theme.moss, 0.25), mix(theme.stone, theme.stone_hi, 0.35), mix(theme.stone_dk, theme.wood, 0.3)]
	var h: float = y_top - y_bottom
	var row_h: float = h / float(rows)
	var col_w: float = (half_len * 2.0) / float(cols)
	for r in rows:
		for cidx in cols:
			var z0: float = -half_len + float(cidx) * col_w + rng.randf_range(-0.12, 0.12)
			var z1: float = z0 + col_w + rng.randf_range(-0.08, 0.08)
			var y0: float = y_bottom + float(r) * row_h + rng.randf_range(-0.05, 0.05)
			var y1: float = y0 + row_h + rng.randf_range(-0.03, 0.05)
			var depth: float = rng.randf_range(0.03, 0.12) + (0.06 if r == 0 else 0.0)
			var c: Color = palette[(r * 2 + cidx + variant + (0 if side < 0.0 else 2)) % palette.size()]
			c = mix(c, theme.stone_hi, rng.randf_range(0.0, 0.14))
			if r == rows - 1:
				c = mix(c, theme.moss, rng.randf_range(0.25, 0.5))
			# Each facet is a slightly protruding trapezoid (front face + top/bottom shadow strips).
			var xf: float = side * (x_abs - depth)
			var inset: float = rng.randf_range(0.02, 0.06)
			var p_lo0 := Vector3(xf, y0, z0 + inset)
			var p_lo1 := Vector3(xf, y0, z1 - inset)
			var p_hi1 := Vector3(xf, y1, z1 - inset * 0.5)
			var p_hi0 := Vector3(xf, y1, z0 + inset * 0.5)
			var nrm := Vector3(-side, 0.12, 0.0).normalized()
			var ctop: Color = mix(c, theme.stone_hi, 0.35)
			_quad(st, p_lo0, p_lo1, p_hi1, p_hi0, nrm, shade(c, 0.86), shade(c, 0.86), ctop, ctop)
			# bevel back to the wall plane (top + one side) to add polygon richness
			var pb0 := Vector3(side * x_abs, y1, z0)
			var pb1 := Vector3(side * x_abs, y1, z1)
			_quad(st, p_hi0, p_hi1, pb1, pb0, Vector3(0, 1, 0), ctop, ctop, shade(ctop, 0.8), shade(ctop, 0.8))
		# horizontal coloured stratum ribbon between rows
		if r < rows - 1:
			var ry: float = y_bottom + float(r + 1) * row_h
			var ribbon: Color = [theme.trim, theme.moss_hi, theme.rune, theme.stone_hi][(r + variant) % 4]
			box(st, Vector3(side * (x_abs - 0.02), ry, 0.0), Vector3(0.05, 0.055, half_len * 2.0 - 0.5), Vector3.ZERO, shade(ribbon, 0.82), ribbon)
	# embedded glowing rune slabs / crystal veins at deterministic spots
	for k in 2:
		var zz: float = (-half_len + 1.4 if k == 0 else half_len - 1.5) + rng.randf_range(-0.2, 0.2)
		var yy: float = y_bottom + h * (0.45 if k == 0 else 0.68)
		prism(st, Vector3(side * (x_abs - 0.12), yy, zz), 0.22, 0.22, 0.05, 4, Vector3(0, 45.0, 0), theme.rune, theme.crystal_hi, false)
	# moss / rubble foot line along floor
	for k in 5:
		var zz2: float = -half_len + 0.7 + float(k) * (half_len * 2.0 - 1.4) / 4.0 + rng.randf_range(-0.2, 0.2)
		prism(st, Vector3(side * (x_abs - 0.18), y_bottom, zz2), rng.randf_range(0.16, 0.28), rng.randf_range(0.05, 0.1), rng.randf_range(0.10, 0.24), 6, Vector3(0, rng.randf_range(0, 360), 0), mix(theme.moss, theme.stone_dk, rng.randf_range(0.1, 0.5)), theme.moss_hi, true)


## Richer distant citadel silhouettes (one flank of the far layer).
static func far_citadel(st: SurfaceTool, side: float, theme: Dictionary, variant: int, rng: RandomNumberGenerator) -> void:
	var stone: Color = mix(theme.stone_dk, theme.stone, 0.35)
	var hi: Color = theme.stone_hi
	var trim: Color = theme.trim
	var roofc: Color = theme.roof
	var rooff: Color = theme.roof_hi
	for k in 2:
		var x_abs: float = 19.2 + float(k) * 4.2 + rng.randf_range(0.0, 1.1)
		var zz: float = rng.randf_range(-3.2, 3.2)
		var bh: float = rng.randf_range(10.5, 16.5) if k == 0 else rng.randf_range(7.0, 11.5)
		var br: float = rng.randf_range(2.0, 3.1)
		var col: Color = mix(stone, theme.stone, rng.randf_range(0.0, 0.55))
		if k == 1:
			col = shade(col, 0.80)
		# multi-tier tower: octagonal shaft, flared tiers, pagoda roofs (far layer keeps lighter detail)
		prism(st, Vector3(side * x_abs, -0.8, zz), br, br * 0.80, bh * 0.46, 8, Vector3(0, rng.randf_range(0, 360), 0), col, hi, true, true, false)
		chamfered_box(st, Vector3(side * x_abs, -0.8 + bh * 0.46, zz), Vector3(br * 2.0, 0.26, br * 2.0), Vector3.ZERO, trim, 0.08, hi, false)
		prism(st, Vector3(side * x_abs, -0.8 + bh * 0.48, zz), br * 0.84, br * 0.55, bh * 0.34, 8, Vector3(0, 22.0, 0), col, hi, true, true, false)
		roof(st, Vector3(side * x_abs, -0.8 + bh * 0.82, zz), br * 1.7, br * 1.7, bh * 0.22, roofc, rooff, trim, 2, 0.0, false)
		# buttress wings & flying bridge
		var bx: float = x_abs - 2.5
		prism(st, Vector3(side * bx, -0.8, zz + rng.randf_range(-1.6, 1.6)), br * 0.5, br * 0.28, bh * 0.46, 6, Vector3(0, rng.randf_range(0, 360), 0), shade(col, 0.88), hi, true, true, false)
		arch_yz(st, side, x_abs - 1.6, zz, 1.9, 3.2, -0.2 + bh * 0.30, 0.7, 0.62, shade(col, 0.92), hi, trim, 5)
		# lit window strips / beacon rings (bright vertex colours; far layer glows at night)
		for w in 3:
			chamfered_box(st, Vector3(side * (x_abs - br * 0.72), -0.8 + bh * 0.26 + float(w) * bh * 0.17, zz), Vector3(0.16, 0.28, 0.42), Vector3(0, 0, 0), theme.crystal, 0.04, theme.crystal_hi, false)
		if k == 0:
			# floating halo ring above primary spire
			var top_y: float = -0.8 + bh * 1.04
			for i in 10:
				var a0: float = TAU * float(i) / 10.0
				var a1: float = TAU * float(i + 1) / 10.0
				beam(st, Vector3(side * x_abs + cos(a0) * 1.2, top_y + 0.5, zz + sin(a0) * 1.2), Vector3(side * x_abs + cos(a1) * 1.2, top_y + 0.5, zz + sin(a1) * 1.2), 0.10, 0.12, trim if i % 2 == 0 else rooff, Vector3(0, 1, 0))
			crystal(st, Vector3(side * x_abs, top_y + 0.75, zz), 1.4, 0.26, 6, Vector3(0, 30.0 * side, 0), theme.crystal, theme.crystal_hi)
