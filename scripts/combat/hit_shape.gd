extends RefCounted
## Convex XZ hit shapes for enemies and exact circle-vs-polygon contact math.
## Shapes are expressed in world units with a fixed orientation; no rotation is
## applied during gameplay so reflections stay readable and learnable.
##
## Normal convention: normals returned by contact queries point OUT of the shape
## toward the circle/ball. Polygons are counter-clockwise in (x, z) space.

const KIND_CIRCLE := "circle"
const KIND_RECT := "rect"
const KIND_TRIANGLE := "triangle"
const KIND_DIAMOND := "diamond"
const KIND_TRAPEZOID := "trapezoid"
const KIND_KITE := "kite"
const KIND_PENTAGON := "pentagon"
const KIND_HEXAGON := "hexagon"
const KIND_HEPTAGON := "heptagon"
const KIND_OCTAGON := "octagon"
const KIND_NONAGON := "nonagon"
const KIND_DECAGON := "decagon"

const SUPPORTED_KINDS := [
	KIND_CIRCLE, KIND_RECT, KIND_TRIANGLE, KIND_DIAMOND, KIND_TRAPEZOID, KIND_KITE,
	KIND_PENTAGON, KIND_HEXAGON, KIND_HEPTAGON, KIND_OCTAGON, KIND_NONAGON, KIND_DECAGON,
]


static func normalize_kind(value: String) -> String:
	var k: String = value.strip_edges().to_lower()
	match k:
		"", "round", "circle":
			return KIND_CIRCLE
		"rect", "rectangle", "box", "square":
			return KIND_RECT
		"tri", "triangle", "wedge":
			return KIND_TRIANGLE
		"diamond", "rhombus":
			return KIND_DIAMOND
		"trapezoid", "trapezium":
			return KIND_TRAPEZOID
		"kite", "dart":
			return KIND_KITE
		"pentagon", "pent", "shield":
			return KIND_PENTAGON
		"hex", "hexagon":
			return KIND_HEXAGON
		"heptagon", "hept":
			return KIND_HEPTAGON
		"oct", "octagon", "octogon":
			return KIND_OCTAGON
		"nonagon", "non":
			return KIND_NONAGON
		"decagon", "dec":
			return KIND_DECAGON
	return KIND_CIRCLE


static func is_circle(kind: String) -> bool:
	return normalize_kind(kind) == KIND_CIRCLE


static func shape_label(kind: String) -> String:
	match normalize_kind(kind):
		KIND_RECT:
			return "長方形"
		KIND_TRIANGLE:
			return "三角形"
		KIND_DIAMOND:
			return "菱形"
		KIND_TRAPEZOID:
			return "梯形"
		KIND_KITE:
			return "風箏形"
		KIND_PENTAGON:
			return "五邊形"
		KIND_HEXAGON:
			return "六邊形"
		KIND_HEPTAGON:
			return "七邊形"
		KIND_OCTAGON:
			return "八邊形"
		KIND_NONAGON:
			return "九邊形"
		KIND_DECAGON:
			return "十邊形"
	return "圓形"


## Build the local convex polygon for a shape. `size` is the full bounding-box
## width x depth in world units (exactly centred on the origin). Every polygon is
## counter-clockwise in (x, z) space and +Z is the front (toward the player):
## - rect: flat all round
## - triangle: flat back, apex toward +Z
## - diamond / kite: vertices on +/-X, front tip toward +Z (kite has a longer front)
## - trapezoid: wide front edge, narrow back
## - pentagon: shield with apex toward +Z
## - hexagon/heptagon/octagon/nonagon/decagon: regular n-gons with a flat edge facing +Z
## Empty for circles (legacy round shape).
static func local_polygon(kind: String, size: Vector2, fallback_radius: float = 1.0) -> PackedVector2Array:
	var k: String = normalize_kind(kind)
	var fallback_d: float = maxf(0.2, fallback_radius * 2.0)
	var w: float = size.x if size.x > 0.001 else fallback_d
	var d: float = size.y if size.y > 0.001 else w
	if k == KIND_CIRCLE:
		return PackedVector2Array()
	var unit := PackedVector2Array()
	match k:
		KIND_RECT:
			unit = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
		KIND_TRIANGLE:
			unit = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.0, 0.5)])
		KIND_DIAMOND:
			unit = PackedVector2Array([Vector2(-0.5, 0.0), Vector2(0.0, -0.5), Vector2(0.5, 0.0), Vector2(0.0, 0.5)])
		KIND_TRAPEZOID:
			# narrow back (-Z), full-width front edge (+Z)
			unit = PackedVector2Array([Vector2(-0.28, -0.5), Vector2(0.28, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
		KIND_KITE:
			# short rear tip at -Z, wide shoulders behind centre, long front tip at +Z
			unit = PackedVector2Array([Vector2(0.0, -0.5), Vector2(0.5, -0.14), Vector2(0.0, 0.5), Vector2(-0.5, -0.14)])
		KIND_PENTAGON:
			unit = PackedVector2Array([
				Vector2(-0.42, -0.5), Vector2(0.42, -0.5), Vector2(0.5, 0.05),
				Vector2(0.0, 0.5), Vector2(-0.5, 0.05),
			])
		KIND_HEXAGON:
			unit = regular_polygon(6, 1.0)
		KIND_HEPTAGON:
			unit = regular_polygon(7, 1.0)
		KIND_OCTAGON:
			unit = regular_polygon(8, 1.0)
		KIND_NONAGON:
			unit = regular_polygon(9, 1.0)
		KIND_DECAGON:
			unit = regular_polygon(10, 1.0)
		_:
			return PackedVector2Array()
	# Normalise the unit polygon so its bounding box is exactly [-w/2, w/2] x [-d/2, d/2]
	# (keeps aspect ratios and centres odd-sided regular n-gons inside the enemy footprint).
	var minx: float = INF
	var maxx: float = -INF
	var minz: float = INF
	var maxz: float = -INF
	for p in unit:
		minx = minf(minx, p.x)
		maxx = maxf(maxx, p.x)
		minz = minf(minz, p.y)
		maxz = maxf(maxz, p.y)
	var cx: float = (minx + maxx) * 0.5
	var cz: float = (minz + maxz) * 0.5
	var sx: float = 1.0 / maxf(maxx - minx, 0.0001)
	var sz: float = 1.0 / maxf(maxz - minz, 0.0001)
	var pts := PackedVector2Array()
	for p in unit:
		pts.append(Vector2((p.x - cx) * sx * w, (p.y - cz) * sz * d))
	return ensure_ccw(pts)


## Regular n-gon with a flat edge centred on +Z (front, toward the player).
## `radius` is the circumradius; local_polygon() normalises the bounding box.
static func regular_polygon(sides: int, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n: int = maxi(3, sides)
	var offset: float = PI * 0.5 - PI / float(n)
	for i in n:
		var ang: float = offset + TAU * float(i) / float(n)
		pts.append(Vector2(cos(ang), sin(ang)) * radius)
	return pts


## Outward unit normals of every edge, in the same order as the polygon vertices.
static func edge_normals(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n: int = points.size()
	for i in n:
		out.append(edge_outward_normal(points[i], points[(i + 1) % n]))
	return out


static func ensure_ccw(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 3:
		return points
	if signed_area(points) >= 0.0:
		return points
	var reversed := PackedVector2Array()
	for i in range(points.size() - 1, -1, -1):
		reversed.append(points[i])
	return reversed


static func signed_area(points: PackedVector2Array) -> float:
	var acc: float = 0.0
	var n: int = points.size()
	for i in n:
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % n]
		acc += a.x * b.y - a.y * b.x
	return acc * 0.5


static func centroid(points: PackedVector2Array) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	var acc := Vector2.ZERO
	for p in points:
		acc += p
	return acc / float(points.size())


## Uniformly scale a polygon around its own centroid (used for top plates/decor only).
static func scaled_polygon(points: PackedVector2Array, factor: float) -> PackedVector2Array:
	if points.is_empty():
		return PackedVector2Array()
	var c: Vector2 = centroid(points)
	var out := PackedVector2Array()
	for p in points:
		out.append(c + (p - c) * factor)
	return out


## Outward normal of a CCW polygon edge a -> b in the XZ plane.
static func edge_outward_normal(a: Vector2, b: Vector2) -> Vector2:
	var e: Vector2 = b - a
	if e.length_squared() < 0.0000001:
		return Vector2(0.0, 1.0)
	return Vector2(e.y, -e.x).normalized()


static func polygon_extents(points: PackedVector2Array) -> Vector2:
	var mx: float = 0.0
	var mz: float = 0.0
	for p in points:
		mx = maxf(mx, absf(p.x))
		mz = maxf(mz, absf(p.y))
	return Vector2(mx, mz)


static func polygon_bounding_radius(points: PackedVector2Array) -> float:
	var r: float = 0.0
	for p in points:
		r = maxf(r, p.length())
	return r


static func _closest_point_on_segment(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab: Vector2 = b - a
	var denom: float = ab.length_squared()
	if denom < 0.0000001:
		return a
	var t: float = clampf((p - a).dot(ab) / denom, 0.0, 1.0)
	return a + ab * t


## Even-odd ray-cast point-in-polygon test (works for convex and concave outlines).
static func _point_in_polygon(p: Vector2, polygon: PackedVector2Array) -> bool:
	var inside: bool = false
	var n: int = polygon.size()
	for i in n:
		var a: Vector2 = polygon[i]
		var b: Vector2 = polygon[(i + 1) % n]
		if (a.y > p.y) != (b.y > p.y):
			var x_at: float = a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x)
			if p.x < x_at:
				inside = not inside
	return inside


## Exact polygon vs circle contact in the polygon's local XZ space (convex or concave).
## `center` is the circle center relative to the polygon origin.
## Returns {} when separated; otherwise:
##   { "normal": Vector2 (out of polygon toward circle),
##     "penetration": float, "point": Vector2 (contact point on polygon boundary) }
static func circle_vs_polygon(center: Vector2, radius: float, polygon: PackedVector2Array) -> Dictionary:
	var n: int = polygon.size()
	if n < 3 or radius <= 0.0:
		return {}
	# Broad phase against the polygon's bounding circle around its centroid.
	var c: Vector2 = centroid(polygon)
	var br: float = polygon_bounding_radius(polygon)
	if center.distance_to(c) > br + radius + 0.001:
		return {}
	if _point_in_polygon(center, polygon):
		# Inside (possibly concave): push out through the nearest boundary segment.
		var in_dist2: float = INF
		var in_point := Vector2.ZERO
		var in_edge: int = 0
		for i in n:
			var a: Vector2 = polygon[i]
			var b: Vector2 = polygon[(i + 1) % n]
			var q: Vector2 = _closest_point_on_segment(center, a, b)
			var d2: float = center.distance_squared_to(q)
			if d2 < in_dist2:
				in_dist2 = d2
				in_point = q
				in_edge = i
		var ea: Vector2 = polygon[in_edge]
		var eb: Vector2 = polygon[(in_edge + 1) % n]
		var en: Vector2 = edge_outward_normal(ea, eb)
		return {
			"normal": en,
			"penetration": radius + sqrt(in_dist2),
			"point": in_point,
		}
	# Outside: find the nearest point on the polygon boundary.
	var best_dist2: float = INF
	var best_point := Vector2.ZERO
	var best_normal := Vector2(0.0, 1.0)
	for i in n:
		var a2: Vector2 = polygon[i]
		var b2: Vector2 = polygon[(i + 1) % n]
		var q: Vector2 = _closest_point_on_segment(center, a2, b2)
		var diff: Vector2 = center - q
		var d2: float = diff.length_squared()
		if d2 < best_dist2:
			best_dist2 = d2
			best_point = q
			best_normal = diff.normalized() if d2 > 0.0000001 else edge_outward_normal(a2, b2)
	if best_dist2 >= radius * radius:
		return {}
	return {
		"normal": best_normal,
		"penetration": maxf(0.0, radius - sqrt(best_dist2)),
		"point": best_point,
	}


## Circle vs axis-aligned rectangle (enemy base footprint). `center` is relative to the rect
## centre. Returns the same dictionary shape as circle_vs_polygon: normal points out of the
## rectangle toward the circle, point is on the rectangle boundary, penetration > 0.
static func circle_vs_rect(center: Vector2, radius: float, half_extents: Vector2) -> Dictionary:
	var hx: float = maxf(0.001, half_extents.x)
	var hz: float = maxf(0.001, half_extents.y)
	var cx: float = clampf(center.x, -hx, hx)
	var cz: float = clampf(center.y, -hz, hz)
	var inside: bool = absf(center.x) <= hx and absf(center.y) <= hz
	if inside:
		var dx: float = hx - absf(center.x)
		var dz: float = hz - absf(center.y)
		if dx <= dz:
			var nx: float = signf(center.x) if absf(center.x) > 0.0001 else 1.0
			return {"normal": Vector2(nx, 0.0), "penetration": radius + dx, "point": Vector2(nx * hx, center.y)}
		var nz: float = signf(center.y) if absf(center.y) > 0.0001 else 1.0
		return {"normal": Vector2(0.0, nz), "penetration": radius + dz, "point": Vector2(center.x, nz * hz)}
	var closest := Vector2(cx, cz)
	var diff: Vector2 = center - closest
	var d2: float = diff.length_squared()
	if d2 >= radius * radius:
		return {}
	var dist: float = sqrt(d2)
	var normal: Vector2 = diff / dist if dist > 0.000001 else Vector2(0.0, 1.0)
	return {"normal": normal, "penetration": maxf(0.0, radius - dist), "point": closest}


## Circle vs circle using the same outward-normal convention as circle_vs_polygon.
## `diff` is circle center minus shape center.
static func circle_vs_circle(diff: Vector2, radius: float, shape_radius: float) -> Dictionary:
	var min_d: float = radius + shape_radius
	var d2: float = diff.length_squared()
	if d2 >= min_d * min_d:
		return {}
	var dist: float = sqrt(d2)
	var normal: Vector2 = diff / dist if dist > 0.000001 else Vector2(0.0, 1.0)
	return {
		"normal": normal,
		"penetration": maxf(0.0, min_d - dist),
		"point": normal * shape_radius,
	}


## Swept circle (radius) along a ray `origin + direction * t` against a convex polygon.
## Used by the aim preview so dotted lines can show enemy-base bounces.
## Returns {} when the ray never overlaps; otherwise:
##   { "t": earliest travel distance >= 0, "normal": outward normal at contact,
##     "point": contact point on the polygon boundary }
static func sweep_circle_vs_polygon(origin: Vector2, direction: Vector2, radius: float, polygon: PackedVector2Array) -> Dictionary:
	var n: int = polygon.size()
	if n < 3 or radius <= 0.0 or direction.length_squared() < 0.0000001:
		return {}
	var d: Vector2 = direction.normalized()
	var start_contact: Dictionary = circle_vs_polygon(origin, radius, polygon)
	if not start_contact.is_empty():
		return {"t": 0.0, "normal": start_contact.get("normal", Vector2(0.0, 1.0)), "point": start_contact.get("point", origin)}
	var best_t: float = INF
	# Vertex disks: earliest ray entry into any disc of radius r around a polygon vertex.
	for i in n:
		var v: Vector2 = polygon[i]
		var m: Vector2 = origin - v
		var b: float = m.dot(d)
		if b >= 0.0:
			continue
		var c: float = m.length_squared() - radius * radius
		if c <= 0.0:
			continue
		var disc: float = b * b - c
		if disc < 0.0:
			continue
		var t_v: float = -b - sqrt(disc)
		if t_v > 0.00001 and t_v < best_t:
			best_t = t_v
	# Offset edge lines: crossing distance = radius from an edge segment.
	for i in n:
		var a: Vector2 = polygon[i]
		var b2: Vector2 = polygon[(i + 1) % n]
		var en: Vector2 = edge_outward_normal(a, b2)
		var dn: float = d.dot(en)
		if dn >= -0.000001:
			continue
		var dist_a: float = (origin - a).dot(en)
		if dist_a <= radius:
			continue
		var t_edge: float = (dist_a - radius) / (-dn)
		if t_edge <= 0.00001 or t_edge >= best_t:
			continue
		var hit: Vector2 = origin + d * t_edge
		var ab: Vector2 = b2 - a
		var ab2: float = ab.length_squared()
		if ab2 < 0.0000001:
			continue
		var u: float = (hit - a).dot(ab) / ab2
		if u < 0.0 or u > 1.0:
			continue
		best_t = t_edge
	if best_t == INF:
		return {}
	var hit_center: Vector2 = origin + d * best_t
	var contact: Dictionary = circle_vs_polygon(hit_center, radius + 0.0005, polygon)
	var normal := Vector2(0.0, 1.0)
	var point: Vector2 = hit_center
	if not contact.is_empty():
		normal = contact.get("normal", normal)
		point = contact.get("point", point)
	return {"t": best_t, "normal": normal, "point": point}
