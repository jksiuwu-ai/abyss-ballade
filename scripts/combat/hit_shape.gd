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
const KIND_HEXAGON := "hexagon"
const KIND_OCTAGON := "octagon"

const SUPPORTED_KINDS := [KIND_CIRCLE, KIND_RECT, KIND_TRIANGLE, KIND_DIAMOND, KIND_HEXAGON, KIND_OCTAGON]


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
		"hex", "hexagon":
			return KIND_HEXAGON
		"oct", "octagon", "octogon":
			return KIND_OCTAGON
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
		KIND_HEXAGON:
			return "六邊形"
		KIND_OCTAGON:
			return "八邊形"
	return "圓形"


## Build the local convex polygon for a shape. `size` is full width x depth in world
## units. Rectangles use (width, depth); the triangle uses width and depth with its
## apex pointing toward +Z (toward the player); diamond uses its two diagonals;
## hexagon/octagon use `size.x` as the circumdiameter. Empty for circles.
static func local_polygon(kind: String, size: Vector2, fallback_radius: float = 1.0) -> PackedVector2Array:
	var k: String = normalize_kind(kind)
	var fallback_d: float = maxf(0.2, fallback_radius * 2.0)
	var w: float = size.x if size.x > 0.001 else fallback_d
	var d: float = size.y if size.y > 0.001 else w
	if k == KIND_CIRCLE:
		return PackedVector2Array()
	var pts := PackedVector2Array()
	match k:
		KIND_RECT:
			var hx: float = w * 0.5
			var hz: float = d * 0.5
			pts.append(Vector2(-hx, -hz))
			pts.append(Vector2(hx, -hz))
			pts.append(Vector2(hx, hz))
			pts.append(Vector2(-hx, hz))
		KIND_TRIANGLE:
			# Isosceles wedge: flat back edge toward the top of the lane, apex toward +Z.
			var hw: float = w * 0.5
			pts.append(Vector2(-hw, -d * 0.38))
			pts.append(Vector2(hw, -d * 0.38))
			pts.append(Vector2(0.0, d * 0.62))
		KIND_DIAMOND:
			pts.append(Vector2(-w * 0.5, 0.0))
			pts.append(Vector2(0.0, -d * 0.5))
			pts.append(Vector2(w * 0.5, 0.0))
			pts.append(Vector2(0.0, d * 0.5))
		KIND_HEXAGON:
			pts = regular_polygon(6, maxf(0.1, w * 0.5))
		KIND_OCTAGON:
			pts = regular_polygon(8, maxf(0.1, w * 0.5))
		_:
			return PackedVector2Array()
	return ensure_ccw(pts)


## Regular n-gon. Hexagons get vertices on +/-X so the top and bottom edges are flat;
## octagons are rotated half a step so all four cardinal sides are flat.
static func regular_polygon(sides: int, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n: int = maxi(3, sides)
	var offset: float = PI / float(n) if n == 8 else 0.0
	for i in n:
		var ang: float = offset + TAU * float(i) / float(n)
		pts.append(Vector2(cos(ang), sin(ang)) * radius)
	return pts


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


## Exact convex polygon vs circle contact in the polygon's local XZ space.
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
	# Inside test: all signed edge distances are non-positive for a CCW polygon.
	var inside: bool = true
	var best_d: float = -INF
	var best_edge: int = 0
	for i in n:
		var a: Vector2 = polygon[i]
		var b: Vector2 = polygon[(i + 1) % n]
		var out_n: Vector2 = edge_outward_normal(a, b)
		var d: float = (center - a).dot(out_n)
		if d > 0.0:
			inside = false
			break
		if d > best_d:
			best_d = d
			best_edge = i
	if inside:
		var ea: Vector2 = polygon[best_edge]
		var eb: Vector2 = polygon[(best_edge + 1) % n]
		var en: Vector2 = edge_outward_normal(ea, eb)
		var contact: Vector2 = center - en * best_d
		return {
			"normal": en,
			"penetration": maxf(0.0, radius - best_d),
			"point": contact,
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
