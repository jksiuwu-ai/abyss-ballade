class_name FormationSpawner
extends RefCounted
## Expands stage formation groups into sorted timed spawn entries {t, type, x, formation}.
## Supports line / v / arc / pincer / columns / scatter / single. All coordinates are
## clamped to the live lane half-width so expanded arenas spawn across the wider floor.

const Data = preload("res://scripts/combat/combat_data.gd")

## FORMATION_DEFAULTS / StageDirector formation numbers were authored for the
## original 9.0-wide lane (half-width 4.5). Horizontal layout offsets scale with
## the live lane half-width so formations keep the same relative share of the
## floor on wider arenas without touching counts, timings or body sizes.
const DESIGN_LANE_HALF := 4.5


static func _lane_limit(lane_half: float) -> float:
	return maxf(1.0, lane_half - 0.82)


static func _layout_scale(lane_half: float) -> float:
	return maxf(0.01, lane_half) / DESIGN_LANE_HALF


static func _clamp_x(x: float, lane_half: float) -> float:
	var lim: float = _lane_limit(lane_half)
	return clampf(x, -lim, lim)


static func expand_group(group: Dictionary, lane_half: float, group_index: int = 0) -> Array:
	var formation: String = str(group.get("formation", "line"))
	var kind: String = str(group.get("kind", "mireling"))
	var count: int = maxi(1, int(group.get("count", 1)))
	var base_time: float = float(group.get("time", 0.8))
	var layout_scale: float = _layout_scale(lane_half)
	var center_x: float = float(group.get("center_x", 0.0)) * layout_scale
	var defaults: Dictionary = Data.formation_default(formation)
	var step: float = float(group.get("step", defaults.get("step", 0.08)))
	var spacing: float = float(group.get("spacing", defaults.get("spacing", 1.0))) * layout_scale
	var lim: float = _lane_limit(lane_half)
	var out: Array = []

	match formation:
		"line":
			for i in count:
				var x: float = center_x + (float(i) - float(count - 1) * 0.5) * spacing
				out.append({"t": base_time + float(i) * step, "type": kind, "x": _clamp_x(x, lane_half), "formation": formation})

		"v":
			# Center leads; wings follow in pairs, forming a V-shaped stream.
			for rank in count:
				var offset_steps: int = 0
				if rank > 0:
					var pair_idx: int = int((rank + 1) / 2)
					var side: float = 1.0 if rank % 2 == 1 else -1.0
					offset_steps = pair_idx * (1 if side > 0.0 else -1)
				var vx: float = center_x + float(offset_steps) * spacing
				out.append({"t": base_time + float(rank) * step, "type": kind, "x": _clamp_x(vx, lane_half), "formation": formation})

		"arc":
			var spread: float = float(group.get("spread", defaults.get("spread", 2.0))) * layout_scale
			spread = minf(spread, lim)
			var arc_delay: float = float(group.get("arc_delay", defaults.get("arc_delay", 0.3)))
			for i in count:
				var u: float = 0.0 if count <= 1 else (float(i) / float(count - 1)) * 2.0 - 1.0
				var ax: float = center_x + u * spread
				var delay: float = arc_delay * absf(u) + float(i) * step
				out.append({"t": base_time + delay, "type": kind, "x": _clamp_x(ax, lane_half), "formation": formation})

		"pincer":
			# Alternates left/right edges, marching inward by scaled spacing each pair.
			# edge_margin is absolute cliff clearance, so it is not scaled.
			var margin: float = float(group.get("edge_margin", defaults.get("edge_margin", 0.25)))
			for i in count:
				var pair_i: int = int(i / 2)
				var side: float = -1.0 if i % 2 == 0 else 1.0
				var dist_from_edge: float = margin + float(pair_i) * spacing
				var mag_x: float = maxf(0.0, lim - dist_from_edge)
				var px: float = center_x + side * mag_x
				var t_off: float = float(pair_i) * maxf(step, 0.01) * 2.0 + (0.0 if side < 0.0 else maxf(step, 0.01))
				out.append({"t": base_time + t_off, "type": kind, "x": _clamp_x(px, lane_half), "formation": formation})

		"columns":
			# Two columns marching forward in pairs.
			for i in count:
				var col: int = i % 2
				var row: int = int(i / 2)
				var col_x: float = center_x + (-0.5 + float(col)) * spacing
				if count == 1:
					col_x = center_x
				out.append({"t": base_time + float(row) * maxf(step, 0.01) + float(col) * 0.06, "type": kind, "x": _clamp_x(col_x, lane_half), "formation": formation})

		"scatter":
			# Samples the live lane limit (±lim), so the spread widens with lane_half
			# automatically; temporal jitter/seed stay untouched for determinism.
			var duration: float = float(group.get("duration", defaults.get("duration", 2.0)))
			var jitter: float = float(group.get("jitter", defaults.get("jitter", 0.12)))
			var seed_v: int = int(group.get("seed", defaults.get("seed", 101))) + group_index * 977
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_v
			for i in count:
				var sx: float = rng.randf_range(-lim, lim)
				var st: float = base_time + (0.0 if count <= 1 else float(i) / float(count - 1) * duration) + rng.randf_range(-jitter, jitter)
				out.append({"t": maxf(0.0, st), "type": kind, "x": _clamp_x(sx, lane_half), "formation": formation})

		_:
			var single_x: float = float(group.get("center_x", group.get("x", 0.0))) * layout_scale
			out.append({"t": base_time, "type": kind, "x": _clamp_x(single_x, lane_half), "formation": "single"})

	out.sort_custom(func(a, b):
		if is_equal_approx(float(a.t), float(b.t)):
			return float(a.x) < float(b.x)
		return float(a.t) < float(b.t)
	)
	return out


static func expand_stage(stage: Dictionary, lane_half: float) -> Array:
	var queue: Array = []
	var groups: Array = stage.get("groups", [])
	for gi in groups.size():
		var group = groups[gi]
		if group is Dictionary:
			queue.append_array(expand_group(group, lane_half, gi))
	queue.sort_custom(func(a, b):
		if is_equal_approx(float(a.t), float(b.t)):
			return str(a.type) < str(b.type)
		return float(a.t) < float(b.t)
	)
	return queue


## Helpers for tests / HUD formation labels.
static func formation_summary(queue: Array) -> String:
	var seen: Array = []
	for e in queue:
		var f: String = str(e.get("formation", ""))
		if f != "" and not seen.has(f):
			seen.append(f)
	return ", ".join(seen)


# ---------------------------------------------------------------------------
# Scrolling-mode distance-space formations {dist, type, x, formation}
# dist is the extra forward distance (world units) behind the current spawn line.
# All x positions are radius-aware and clamped inside the live lane (no wall spawn).
# ---------------------------------------------------------------------------
static func _enemy_radius(kind: String) -> float:
	if Data.has_enemy(kind):
		return float(Data.enemy(kind).radius)
	return 0.72


static func _clamped_x(x: float, lane_half: float, radius: float) -> float:
	var lim: float = maxf(0.35, lane_half - radius - 0.28)
	return clampf(x, -lim, lim)


static func _s_entry(kind: String, x: float, dist: float, formation: String, lane_half: float, radius: float = -1.0) -> Dictionary:
	var r: float = radius if radius >= 0.0 else _enemy_radius(kind)
	return {"dist": maxf(0.0, dist), "type": kind, "x": _clamped_x(x, lane_half, r), "formation": formation}


static func expand_scroll_group(group: Dictionary, lane_half: float, group_index: int = 0, segment_index: int = 0) -> Array:
	var formation: String = str(group.get("formation", "row"))
	var kind: String = str(group.get("kind", Data.DEFAULT_ENEMY_ID))
	var count: int = maxi(2, int(group.get("count", 5)))
	var rng_seed: int = 101 + group_index * 977 + segment_index * 37
	var center_x: float = float(group.get("center_x", 0.0))
	var out: Array = []
	var r: float = _enemy_radius(kind)
	match formation:
		"line", "row":
			var lim: float = maxf(0.35, lane_half - r - 0.35)
			var spacing: float = minf(2.7, (lim * 2.0) / float(maxi(1, count - 1)))
			for i in count:
				var x: float = center_x + (float(i) - float(count - 1) * 0.5) * spacing
				out.append(_s_entry(kind, x, 0.0, "row", lane_half))
		"block":
			# 2-3 staggered rows filling `count` (e.g. 5 -> 2 + 3)
			var lim2: float = maxf(0.35, lane_half - r - 0.35)
			var rows: int = 2 if count <= 5 else 3
			var per_row: Array = []
			var left: int = count
			for ri in rows:
				var take: int = int(ceil(float(left) / float(rows - ri)))
				per_row.append(take)
				left -= take
			var widest: int = 0
			for v in per_row:
				widest = maxi(widest, int(v))
			var spacingx: float = minf(2.55, (lim2 * 2.0) / float(maxi(1, widest - 1)))
			var row_gap: float = maxf(1.65, r * 2.0 + 0.42)
			for ri2 in rows:
				var n_row: int = int(per_row[ri2])
				var shift: float = (0.6 if (ri2 % 2) == 0 else -0.6) * (spacingx * 0.22)
				for ci in n_row:
					var bx: float = center_x + shift + (float(ci) - float(n_row - 1) * 0.5) * spacingx
					out.append(_s_entry(kind, bx, float(ri2) * row_gap, "block", lane_half))
		"wedge", "v":
			# Leader ahead at dist 0, pairs trail behind at increasing width.
			out.append(_s_entry(kind, center_x, 0.0, "wedge", lane_half))
			var made: int = 1
			var pair_i: int = 1
			while made < count:
				var gap: float = maxf(1.55, r * 2.0 + 0.38)
				var dist: float = float(pair_i) * gap
				var side_gap: float = minf(2.5, maxf(1.25, r * 1.8 + 0.45))
				var pair_w: float = float(pair_i) * side_gap
				var lim3: float = maxf(0.35, lane_half - r - 0.3)
				# if wings would clamp together far outside, shift inward symmetric
				if pair_w > lim3:
					pair_w = lim3
				out.append(_s_entry(kind, center_x - pair_w, dist, "wedge", lane_half))
				made += 1
				if made < count:
					out.append(_s_entry(kind, center_x + pair_w, dist, "wedge", lane_half))
					made += 1
				pair_i += 1
				if pair_i > 8:
					break
		"side_columns", "columns":
			# Left/right edge columns with a clear middle corridor at least ~2.8u wide.
			var edge_lim: float = maxf(0.35, lane_half - r - 0.32)
			var col_x: float = maxf(1.45, edge_lim - 0.12)
			col_x = minf(col_x, edge_lim)
			var row_gap2: float = maxf(1.7, r * 2.0 + 0.42)
			for i2 in count:
				var side: float = -1.0 if (i2 % 2) == 0 else 1.0
				var row_i: int = int(i2 / 2)
				out.append(_s_entry(kind, side * col_x, float(row_i) * row_gap2 + (0.0 if side < 0.0 else 0.0), "side_columns", lane_half))
		"big_escort":
			var big_kind: String = "brute" if segment_index >= 1 else "gloamjelly"
			if not Data.has_enemy(big_kind):
				big_kind = kind
			var br: float = _enemy_radius(big_kind)
			var big_x: float = clampf(center_x, -(lane_half - br - 0.3), lane_half - br - 0.3)
			out.append(_s_entry(big_kind, big_x, 0.0, "big_escort", lane_half))
			var escorts: int = count - 1
			var er: float = _enemy_radius(kind)
			var flank_x: float = minf(2.35, br + er + 0.85)
			var row_gap3: float = maxf(1.65, er * 2.0 + 0.4)
			for ei in escorts:
				var eside: float = -1.0 if (ei % 2) == 0 else 1.0
				var erow: int = int(ei / 2)
				var ex: float = big_x + eside * (flank_x + float(erow) * (er * 2.0 + 0.35))
				out.append(_s_entry(kind, ex, 0.25 + float(erow) * row_gap3, "big_escort", lane_half))
		"obstacle_mix":
			# One solid bog-stone monolith on one side + escorts on the other side / behind.
			var rng := RandomNumberGenerator.new()
			rng.seed = rng_seed
			var obs_side: float = -1.0 if (group_index % 2) == 0 else 1.0
			var obs_x_lim: float = maxf(1.0, lane_half - 0.68 - 0.9)
			var obs_x: float = clampf(obs_side * maxf(1.55, lane_half * 0.50), -obs_x_lim, obs_x_lim)
			out.append({"dist": 0.0, "type": "__obstacle__", "x": obs_x, "formation": "obstacle_mix"})
			var foes: int = count - 1
			var er2: float = _enemy_radius(kind)
			var safe_gap: float = 0.68 + er2 + 0.55
			var row_gap4: float = maxf(1.65, er2 * 2.0 + 0.42)
			var same_row_gap: float = maxf(1.55, er2 * 2.0 + 0.28)
			var side_slot0: float = minf(lane_half - er2 - 0.4, maxf(1.5, lane_half * 0.42))
			var side_slot1: float = maxf(0.42, side_slot0 - same_row_gap)
			for fi in foes:
				var fx: float = 0.0
				var fdist: float = 0.0
				if fi == 0:
					fx = -obs_side * side_slot0
					fdist = 0.0
				elif fi == 1:
					fx = -obs_side * side_slot1
					fdist = 0.0
				else:
					var side2: float = -obs_side if (fi % 2) == 0 else obs_side
					fx = side2 * (side_slot0 - (0.0 if fi % 2 == 0 else maxf(0.0, side_slot0 - side_slot1)))
					fdist = row_gap4 * float(fi - 1) + 0.2
				# guarantee no overlap with the obstacle at spawn distance
				if absf(fx - obs_x) < safe_gap and fdist < 1.2:
					fx = -obs_side * minf(lane_half - er2 - 0.4, maxf(safe_gap + 0.4, side_slot0))
				out.append(_s_entry(kind, fx, fdist, "obstacle_mix", lane_half))
		_:
			var lim_f: float = maxf(0.35, lane_half - r - 0.35)
			var spacing_f: float = minf(2.7, (lim_f * 2.0) / float(maxi(1, count - 1)))
			for i3 in count:
				out.append(_s_entry(kind, center_x + (float(i3) - float(count - 1) * 0.5) * spacing_f, 0.0, formation, lane_half))
	out.sort_custom(func(a, b):
		if is_equal_approx(float(a.get("dist", 0.0)), float(b.get("dist", 0.0))):
			return float(a.get("x", 0.0)) < float(b.get("x", 0.0))
		return float(a.get("dist", 0.0)) < float(b.get("dist", 0.0))
	)
	return out
