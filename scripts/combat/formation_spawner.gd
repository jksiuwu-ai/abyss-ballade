class_name FormationSpawner
extends RefCounted
## Expands stage formation groups into sorted timed spawn entries {t, type, x, formation}.
## Supports line / v / arc / pincer / columns / scatter / single. All coordinates are
## clamped to the live lane half-width so expanded arenas spawn across the wider floor.

const Data = preload("res://scripts/combat/combat_data.gd")


static func _lane_limit(lane_half: float) -> float:
	return maxf(1.0, lane_half - 0.82)


static func _clamp_x(x: float, lane_half: float) -> float:
	var lim: float = _lane_limit(lane_half)
	return clampf(x, -lim, lim)


static func expand_group(group: Dictionary, lane_half: float, group_index: int = 0) -> Array:
	var formation: String = str(group.get("formation", "line"))
	var kind: String = str(group.get("kind", "mireling"))
	var count: int = maxi(1, int(group.get("count", 1)))
	var base_time: float = float(group.get("time", 0.8))
	var center_x: float = float(group.get("center_x", 0.0))
	var defaults: Dictionary = Data.formation_default(formation)
	var step: float = float(group.get("step", defaults.get("step", 0.08)))
	var spacing: float = float(group.get("spacing", defaults.get("spacing", 1.0)))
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
			var spread: float = float(group.get("spread", defaults.get("spread", 2.0)))
			spread = minf(spread, lim)
			var arc_delay: float = float(group.get("arc_delay", defaults.get("arc_delay", 0.3)))
			for i in count:
				var u: float = 0.0 if count <= 1 else (float(i) / float(count - 1)) * 2.0 - 1.0
				var ax: float = center_x + u * spread
				var delay: float = arc_delay * absf(u) + float(i) * step
				out.append({"t": base_time + delay, "type": kind, "x": _clamp_x(ax, lane_half), "formation": formation})

		"pincer":
			# Alternates left/right edges, marching inward by spacing each pair.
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
			var single_x: float = float(group.get("center_x", group.get("x", 0.0)))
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
