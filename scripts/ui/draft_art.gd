extends RefCounted
## Procedural upgrade emblems for the level-up draft. Everything is drawn at runtime from
## CanvasItem primitives so the Web/desktop packs need no extra icon assets and every
## ball/relic colour stays in sync with its combat definition.


static func _pt(center: Vector2, r: float, x: float, y: float) -> Vector2:
	return center + Vector2(x, y) * r


static func _fill(canvas: CanvasItem, pts: Array, col: Color) -> void:
	if pts.size() < 3 or col.a <= 0.001:
		return
	var pa := PackedVector2Array()
	for p in pts:
		pa.append(p)
	canvas.draw_colored_polygon(pa, col)


static func _line(canvas: CanvasItem, pts: Array, col: Color, width: float, closed: bool = false) -> void:
	if pts.size() < 2 or col.a <= 0.001:
		return
	var pa := PackedVector2Array()
	for p in pts:
		pa.append(p)
	if closed:
		pa.append(pts[0])
	canvas.draw_polyline(pa, col, maxf(1.0, width), true)


static func _circle(canvas: CanvasItem, center: Vector2, r: float, col: Color) -> void:
	if r <= 0.0 or col.a <= 0.001:
		return
	canvas.draw_circle(center, r, col)


static func _ring(canvas: CanvasItem, center: Vector2, r: float, col: Color, width: float, a0: float = 0.0, a1: float = TAU) -> void:
	if r <= 0.0 or width <= 0.0 or col.a <= 0.001:
		return
	canvas.draw_arc(center, r, a0, a1, 32, col, width, true)


static func _diamond(canvas: CanvasItem, center: Vector2, r: float, col: Color, outline: bool = false, width: float = 1.5) -> void:
	var pts: Array = [
		center + Vector2(0.0, -r), center + Vector2(r, 0.0),
		center + Vector2(0.0, r), center + Vector2(-r, 0.0),
	]
	if outline:
		_line(canvas, pts, col, width, true)
	else:
		_fill(canvas, pts, col)


static func _star_poly(center: Vector2, r: float, points: int, inner: float, rot: float = -PI * 0.5) -> Array:
	var out: Array = []
	var n: int = points * 2
	for i in n:
		var ang: float = rot + TAU * float(i) / float(n)
		var rr: float = r if (i % 2) == 0 else r * inner
		out.append(center + Vector2(cos(ang), sin(ang)) * rr)
	return out


static func draw_emblem(canvas: CanvasItem, kind: String, id: String, center: Vector2, r: float, col: Color, alpha: float = 1.0) -> void:
	if r <= 0.5 or alpha <= 0.001:
		return
	var c := Color(col.r, col.g, col.b, alpha)
	var hi := Color(col.lightened(0.46).r, col.lightened(0.46).g, col.lightened(0.46).b, alpha)
	var lo := Color(col.darkened(0.36).r, col.darkened(0.36).g, col.darkened(0.36).b, alpha)
	var deep := Color(0.035, 0.045, 0.105, alpha)
	var line_w: float = maxf(1.6, r * 0.12)

	match id:
		"serrated":
			var pts: Array = []
			var teeth: int = 12
			for i in teeth * 2:
				var ang: float = -PI * 0.5 + TAU * float(i) / float(teeth * 2)
				var rad: float = r if (i % 2) == 0 else r * 0.70
				pts.append(center + Vector2(cos(ang), sin(ang)) * rad)
			_fill(canvas, pts, c)
			_line(canvas, pts, hi, maxf(1.4, r * 0.07), true)
			_circle(canvas, center, r * 0.46, deep)
			_ring(canvas, center, r * 0.46, hi, maxf(1.4, r * 0.09))
			_circle(canvas, center, r * 0.14, hi)
		"ember":
			var flame: Array = [
				_pt(center, r, 0.0, -1.05), _pt(center, r, 0.30, -0.40),
				_pt(center, r, 0.62, -0.04), _pt(center, r, 0.50, 0.42),
				_pt(center, r, 0.20, 0.72), _pt(center, r, 0.0, 0.80),
				_pt(center, r, -0.28, 0.72), _pt(center, r, -0.58, 0.38),
				_pt(center, r, -0.62, -0.04), _pt(center, r, -0.34, -0.36),
				_pt(center, r, -0.12, -0.68),
			]
			_fill(canvas, flame, c)
			_line(canvas, flame, hi, maxf(1.3, r * 0.06), true)
			var inner: Array = [
				_pt(center, r, 0.02, -0.42), _pt(center, r, 0.30, 0.10),
				_pt(center, r, 0.18, 0.48), _pt(center, r, -0.04, 0.56),
				_pt(center, r, -0.28, 0.36), _pt(center, r, -0.22, 0.04),
			]
			_fill(canvas, inner, hi)
			_circle(canvas, _pt(center, r, 0.48, -0.62), r * 0.09, hi)
			_circle(canvas, _pt(center, r, -0.55, -0.50), r * 0.07, hi)
		"frost":
			for k in 6:
				var ang: float = -PI * 0.5 + TAU * float(k) / 6.0
				var dir := Vector2(cos(ang), sin(ang))
				var tip: Vector2 = center + dir * r * 0.96
				_line(canvas, [center, tip], hi, line_w * 1.05)
				var b0: Vector2 = center + dir * r * 0.62
				for s in [-1.0, 1.0]:
					var bdir := Vector2(cos(ang + 0.72 * s), sin(ang + 0.72 * s))
					_line(canvas, [b0, b0 + bdir * r * 0.30], hi, line_w * 0.85)
					var b1: Vector2 = center + dir * r * 0.38
					_line(canvas, [b1, b1 + bdir * r * 0.18], c, line_w * 0.75)
			_diamond(canvas, center, r * 0.22, c)
			_diamond(canvas, center, r * 0.12, hi)
		"venom":
			_circle(canvas, _pt(center, r, 0.0, 0.18), r * 0.62, deep)
			_circle(canvas, _pt(center, r, 0.0, 0.18), r * 0.54, c)
			_circle(canvas, _pt(center, r, 0.43, -0.27), r * 0.39, deep)
			_circle(canvas, _pt(center, r, 0.43, -0.27), r * 0.32, hi)
			_circle(canvas, _pt(center, r, -0.46, -0.18), r * 0.28, deep)
			_circle(canvas, _pt(center, r, -0.46, -0.18), r * 0.22, c)
			_circle(canvas, _pt(center, r, -0.13, 0.06), r * 0.12, hi)
			_circle(canvas, _pt(center, r, 0.14, 0.37), r * 0.08, hi)
			_circle(canvas, _pt(center, r, 0.37, -0.36), r * 0.08, Color(1, 1, 1, 0.72 * alpha))
		"spark":
			_circle(canvas, center, r * 0.92, Color(col.r, col.g, col.b, 0.14 * alpha))
			var bolt: Array = [
				_pt(center, r, 0.16, -1.02), _pt(center, r, -0.58, 0.06),
				_pt(center, r, -0.10, 0.06), _pt(center, r, -0.24, 1.02),
				_pt(center, r, 0.62, -0.22), _pt(center, r, 0.12, -0.22),
			]
			_fill(canvas, bolt, c)
			_line(canvas, bolt, hi, maxf(1.4, r * 0.06), true)
			_diamond(canvas, _pt(center, r, -0.52, -0.56), r * 0.10, hi)
			_diamond(canvas, _pt(center, r, 0.50, 0.54), r * 0.10, hi)
		"heavy":
			_circle(canvas, center, r * 0.88, deep)
			_circle(canvas, center, r * 0.78, lo)
			_circle(canvas, center, r * 0.64, c)
			_ring(canvas, center, r * 0.76, hi, maxf(1.8, r * 0.12))
			_ring(canvas, center, r * 0.58, Color(deep.r, deep.g, deep.b, 0.75 * alpha), maxf(1.4, r * 0.08))
			_circle(canvas, _pt(center, r, -0.26, -0.28), r * 0.15, Color(1, 1, 1, 0.42 * alpha))
			_diamond(canvas, _pt(center, r, 0.0, 0.08), r * 0.20, hi)
			_circle(canvas, _pt(center, r, 0.46, 0.46), r * 0.10, hi)
		"brood":
			_circle(canvas, _pt(center, r, 0.0, 0.22), r * 0.56, deep)
			_circle(canvas, _pt(center, r, 0.0, 0.22), r * 0.48, c)
			_circle(canvas, _pt(center, r, -0.02, 0.24), r * 0.24, hi)
			_circle(canvas, _pt(center, r, -0.02, 0.24), r * 0.11, deep)
			_circle(canvas, _pt(center, r, 0.46, -0.40), r * 0.30, deep)
			_circle(canvas, _pt(center, r, 0.46, -0.40), r * 0.23, hi)
			_circle(canvas, _pt(center, r, -0.48, -0.32), r * 0.24, deep)
			_circle(canvas, _pt(center, r, -0.48, -0.32), r * 0.18, c)
			_circle(canvas, _pt(center, r, 0.20, 0.70), r * 0.16, hi)
		"bomb":
			var iron := Color(0.10, 0.12, 0.22, alpha)
			_circle(canvas, _pt(center, r, 0.0, 0.06), r * 0.66, iron)
			_ring(canvas, _pt(center, r, 0.0, 0.06), r * 0.64, c, maxf(2.0, r * 0.14))
			_circle(canvas, _pt(center, r, -0.24, -0.16), r * 0.12, hi)
			_line(canvas, [_pt(center, r, 0.22, -0.52), _pt(center, r, 0.42, -0.76), _pt(center, r, 0.60, -0.86)], c, maxf(2.0, r * 0.13))
			_fill(canvas, _star_poly(_pt(center, r, 0.64, -0.90), r * 0.26, 4, 0.34), hi)
			_circle(canvas, _pt(center, r, 0.64, -0.90), r * 0.10, Color(1.0, 0.96, 0.82, alpha))
		"rapid_trigger":
			for k in 3:
				var x: float = -0.52 + 0.46 * float(k)
				var pts2: Array = [
					_pt(center, r, x - 0.20, -0.66), _pt(center, r, x + 0.24, 0.0),
					_pt(center, r, x - 0.20, 0.66),
				]
				_line(canvas, pts2, hi if k == 2 else c, line_w * 1.15)
				_circle(canvas, _pt(center, r, x + 0.22, 0.0), r * 0.07, hi)
			_line(canvas, [_pt(center, r, -0.78, -0.34), _pt(center, r, -0.56, -0.34)], hi, line_w * 0.8)
			_line(canvas, [_pt(center, r, -0.78, 0.34), _pt(center, r, -0.56, 0.34)], hi, line_w * 0.8)
		"swift_boots":
			_line(canvas, [_pt(center, r, -0.82, -0.42), _pt(center, r, -0.48, -0.42)], hi, line_w * 0.8)
			_line(canvas, [_pt(center, r, -0.90, -0.04), _pt(center, r, -0.48, -0.04)], hi, line_w * 0.8)
			_line(canvas, [_pt(center, r, -0.78, 0.34), _pt(center, r, -0.48, 0.34)], hi, line_w * 0.8)
			var boot: Array = [
				_pt(center, r, -0.30, -0.92), _pt(center, r, 0.25, -0.92),
				_pt(center, r, 0.30, -0.24), _pt(center, r, 0.68, 0.06),
				_pt(center, r, 0.76, 0.56), _pt(center, r, -0.26, 0.56),
				_pt(center, r, -0.40, 0.22), _pt(center, r, -0.22, -0.24),
			]
			_fill(canvas, boot, c)
			_line(canvas, boot, hi, maxf(1.5, r * 0.07), true)
			_line(canvas, [_pt(center, r, -0.26, 0.56), _pt(center, r, 0.76, 0.56)], hi, line_w * 0.9)
			_line(canvas, [_pt(center, r, -0.02, -0.50), _pt(center, r, 0.02, -0.10)], deep, line_w * 0.7)
		"magnet_core":
			canvas.draw_arc(_pt(center, r, 0.0, 0.12), r * 0.58, 0.0, PI, 24, c, maxf(3.0, r * 0.38), true)
			_line(canvas, [_pt(center, r, 0.58, 0.12), _pt(center, r, 0.58, -0.66)], c, maxf(3.0, r * 0.38))
			_line(canvas, [_pt(center, r, -0.58, 0.12), _pt(center, r, -0.58, -0.66)], c, maxf(3.0, r * 0.38))
			_line(canvas, [_pt(center, r, 0.58, -0.68), _pt(center, r, 0.58, -0.94)], hi, maxf(3.0, r * 0.38))
			_line(canvas, [_pt(center, r, -0.58, -0.68), _pt(center, r, -0.58, -0.94)], hi, maxf(3.0, r * 0.38))
			_circle(canvas, _pt(center, r, 0.0, 0.62), r * 0.13, hi)
			_circle(canvas, _pt(center, r, 0.58, -0.86), r * 0.10, Color(1, 1, 1, 0.55 * alpha))
			_circle(canvas, _pt(center, r, -0.58, -0.86), r * 0.10, Color(1, 1, 1, 0.55 * alpha))
		"crit_lens":
			_ring(canvas, center, r * 0.64, c, maxf(2.4, r * 0.16))
			_ring(canvas, center, r * 0.64, hi, maxf(1.4, r * 0.06), -PI * 0.75, -PI * 0.15)
			_line(canvas, [_pt(center, r, -0.92, 0.0), _pt(center, r, -0.36, 0.0)], c, line_w * 0.85)
			_line(canvas, [_pt(center, r, 0.36, 0.0), _pt(center, r, 0.92, 0.0)], c, line_w * 0.85)
			_line(canvas, [_pt(center, r, 0.0, -0.92), _pt(center, r, 0.0, -0.36)], c, line_w * 0.85)
			_line(canvas, [_pt(center, r, 0.0, 0.36), _pt(center, r, 0.0, 0.92)], c, line_w * 0.85)
			_diamond(canvas, center, r * 0.26, hi)
			_circle(canvas, center, r * 0.10, deep)
		"launch_spring":
			var spring: Array = []
			for k in 7:
				spring.append(_pt(center, r, -0.56 + 0.19 * float(k), 0.76 if (k % 2) == 0 else 0.46))
			_line(canvas, spring, c, line_w * 1.05)
			_line(canvas, [_pt(center, r, -0.62, 0.86), _pt(center, r, 0.62, 0.86)], hi, line_w * 0.95)
			_line(canvas, [_pt(center, r, 0.0, 0.22), _pt(center, r, 0.0, -0.56)], hi, line_w * 1.25)
			_fill(canvas, [
				_pt(center, r, 0.0, -0.98), _pt(center, r, 0.42, -0.48),
				_pt(center, r, 0.0, -0.58), _pt(center, r, -0.42, -0.48),
			], hi)
		"ricochet_rune":
			var dia: Array = [
				_pt(center, r, 0.0, -0.94), _pt(center, r, 0.94, 0.0),
				_pt(center, r, 0.0, 0.94), _pt(center, r, -0.94, 0.0),
			]
			_fill(canvas, dia, lo)
			_line(canvas, dia, hi, maxf(1.6, r * 0.08), true)
			_diamond(canvas, _pt(center, r, 0.0, 0.02), r * 0.42, c)
			_line(canvas, [_pt(center, r, 0.26, -0.34), _pt(center, r, 0.0, 0.0), _pt(center, r, 0.26, 0.34)], hi, line_w * 0.95)
			_line(canvas, [_pt(center, r, -0.26, -0.34), _pt(center, r, 0.0, 0.0), _pt(center, r, -0.26, 0.34)], hi, line_w * 0.95)
			_line(canvas, [_pt(center, r, -0.70, -0.50), _pt(center, r, -0.70, 0.50)], hi, line_w * 0.7)
			_line(canvas, [_pt(center, r, 0.70, -0.50), _pt(center, r, 0.70, 0.50)], hi, line_w * 0.7)
		"blast_powder":
			var outer: Array = _star_poly(center, r * 0.98, 8, 0.46, -PI * 0.5 + 0.2)
			_fill(canvas, outer, c)
			_line(canvas, outer, hi, maxf(1.4, r * 0.06), true)
			var inner: Array = _star_poly(center, r * 0.60, 8, 0.42, -PI * 0.5 + 0.55)
			_fill(canvas, inner, hi)
			_circle(canvas, center, r * 0.22, deep)
			_circle(canvas, center, r * 0.10, hi)
			_circle(canvas, _pt(center, r, -0.62, -0.56), r * 0.08, hi)
			_circle(canvas, _pt(center, r, 0.64, 0.52), r * 0.09, hi)
		"vitality":
			_circle(canvas, _pt(center, r, -0.32, -0.28), r * 0.44, c)
			_circle(canvas, _pt(center, r, 0.32, -0.28), r * 0.44, c)
			_fill(canvas, [
				_pt(center, r, -0.72, -0.12), _pt(center, r, 0.72, -0.12),
				_pt(center, r, 0.0, 0.86),
			], c)
			_line(canvas, [_pt(center, r, 0.0, -0.34), _pt(center, r, 0.0, 0.36)], hi, maxf(2.4, r * 0.18))
			_line(canvas, [_pt(center, r, -0.35, 0.01), _pt(center, r, 0.35, 0.01)], hi, maxf(2.4, r * 0.18))
			_circle(canvas, _pt(center, r, -0.42, -0.42), r * 0.10, Color(1, 1, 1, 0.55 * alpha))
		"plating":
			var shield: Array = [
				_pt(center, r, -0.74, -0.80), _pt(center, r, 0.74, -0.80),
				_pt(center, r, 0.74, 0.08), _pt(center, r, 0.48, 0.56),
				_pt(center, r, 0.0, 0.92), _pt(center, r, -0.48, 0.56),
				_pt(center, r, -0.74, 0.08),
			]
			_fill(canvas, shield, c)
			_line(canvas, shield, hi, maxf(1.6, r * 0.08), true)
			_fill(canvas, [
				_pt(center, r, -0.46, -0.50), _pt(center, r, 0.46, -0.50),
				_pt(center, r, 0.40, 0.06), _pt(center, r, 0.0, 0.52),
				_pt(center, r, -0.40, 0.06),
			], Color(deep.r, deep.g, deep.b, 0.55 * alpha))
			_line(canvas, [_pt(center, r, 0.0, -0.64), _pt(center, r, 0.0, 0.58)], hi, maxf(1.5, r * 0.08))
			_line(canvas, [_pt(center, r, -0.52, -0.62), _pt(center, r, 0.52, -0.62)], hi, line_w * 0.85)
			_circle(canvas, _pt(center, r, -0.48, -0.50), r * 0.08, hi)
			_circle(canvas, _pt(center, r, 0.48, -0.50), r * 0.08, hi)
		"corpse_charge":
			var burst: Array = _star_poly(center, r * 0.98, 8, 0.52, -PI * 0.5 + 0.12)
			_fill(canvas, burst, c)
			_line(canvas, burst, hi, maxf(1.4, r * 0.06), true)
			_circle(canvas, center, r * 0.40, deep)
			_ring(canvas, center, r * 0.40, hi, maxf(1.8, r * 0.09))
			_diamond(canvas, center, r * 0.20, c)
			_diamond(canvas, center, r * 0.10, hi)
		_:
			if kind == "passive":
				_diamond(canvas, center, r * 0.86, lo)
				_line(canvas, [
					_pt(center, r, 0.0, -0.86), _pt(center, r, 0.86, 0.0),
					_pt(center, r, 0.0, 0.86), _pt(center, r, -0.86, 0.0),
				], hi, maxf(1.6, r * 0.08), true)
				_diamond(canvas, center, r * 0.34, hi)
			else:
				_circle(canvas, center, r * 0.82, deep)
				_circle(canvas, center, r * 0.72, c)
				_ring(canvas, center, r * 0.74, hi, maxf(1.6, r * 0.08))
				_circle(canvas, _pt(center, r, -0.24, -0.24), r * 0.20, hi)
