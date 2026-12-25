extends RefCounted
## Phase F tile-grid math shared by spawning, formations, splits and tests.
## Tile size is fixed for the whole run (base lane 13.2u / 7 = 1.8857u); the usable
## column count grows with the arena: Stage 1/2/3 -> 7 / 9 / 11 columns (lane widens, tile fixed).

const Data = preload("res://scripts/combat/combat_data.gd")
const TILE := Data.TILE_WIDTH


static func cols_for_lane(lane_half: float) -> int:
	return maxi(1, int(floor((lane_half * 2.0 + 0.0001) / TILE)))


static func grid_left(cols: int) -> float:
	return -float(cols) * TILE * 0.5


static func col_center(lane_half: float, col: int) -> float:
	var cols: int = cols_for_lane(lane_half)
	return grid_left(cols) + (float(col) + 0.5) * TILE


static func block_center(lane_half: float, col_start: int, width: int) -> float:
	var cols: int = cols_for_lane(lane_half)
	return grid_left(cols) + (float(col_start) + float(width) * 0.5) * TILE


static func footprint_tiles(kind: String) -> Vector2i:
	if Data.has_enemy(kind):
		return Data.enemy(kind).footprint_tiles
	return Vector2i(1, 1)


static func footprint_visual_scale(kind: String) -> float:
	if Data.has_enemy(kind):
		return Data.enemy(kind).visual_scale
	return 1.0


## Collision / rendered base size in world units (S uses visual_scale < 1).
static func footprint_size(kind: String) -> Vector2:
	if Data.has_enemy(kind):
		var d: EnemyDefinition = Data.enemy(kind)
		return Vector2(d.footprint_tiles) * d.visual_scale * TILE
	return Vector2(TILE, TILE)


## Bounding-box cells of a kind (legacy rect reservations / placement math).
static func reserved_cells(kind: String) -> Vector2i:
	return footprint_tiles(kind)


## Actual polyomino cells of a kind (row 0 = front). L shapes do not reserve their notch.
static func shape_cells(kind: String) -> Array:
	if Data.has_enemy(kind):
		return Data.enemy(kind).footprint_cells.duplicate()
	return [Vector2i(0, 0)]


static func cell_count(kind: String) -> int:
	return shape_cells(kind).size()


static func row_to_dist(row: int) -> float:
	return float(row) * TILE


static func dist_to_row(dist: float) -> int:
	return int(round(dist / TILE))


static func fits(cols: int, col_start: int, width: int) -> bool:
	return col_start >= 0 and width >= 1 and col_start + width <= cols


## Try to reserve cells at (col_start,row_start). With `cells` given, only the polyomino
## shape cells are reserved (L notches stay free); otherwise the fw x fh rectangle is used.
## Returns false (and leaves the map untouched) on conflict or out-of-bounds.
static func try_reserve(reserved: Dictionary, cols: int, col_start: int, row_start: int, fw: int, fh: int, cells: Array = []) -> bool:
	if row_start < 0 or not fits(cols, col_start, fw):
		return false
	var list: Array = cells
	if list.is_empty():
		list = []
		for dc in fw:
			for dr in fh:
				list.append(Vector2i(dc, dr))
	for c in list:
		if reserved.has(Vector2i(col_start + c.x, row_start + c.y)):
			return false
	for c in list:
		reserved[Vector2i(col_start + c.x, row_start + c.y)] = true
	return true


static func is_free(reserved: Dictionary, cols: int, col_start: int, row_start: int, fw: int, fh: int) -> bool:
	if not fits(cols, col_start, fw) or row_start < 0:
		return false
	for dc in fw:
		for dr in fh:
			if reserved.has(Vector2i(col_start + dc, row_start + dr)):
				return false
	return true


## Row-order columns by distance from the grid centre (for compact formations).
static func columns_by_centered_order(cols: int, start: int, count: int) -> Array:
	var out: Array = []
	for i in count:
		out.append(start + i)
	out.sort_custom(func(a, b):
		var ca: float = absf((float(a) + 0.5) - float(cols) * 0.5)
		var cb: float = absf((float(b) + 0.5) - float(cols) * 0.5)
		if is_equal_approx(ca, cb):
			return int(a) < int(b)
		return ca < cb
	)
	return out


## Build a compact grid-based scroll formation. Entries use the same fields as the legacy
## continuous formation queue ({dist, type, x, formation, row, col}) and reserve every grid
## cell covered by each monster's footprint. Obstacles reserve a 1x1 cell.
static func expand_scroll_grid_group(group: Dictionary, lane_half: float, segment_index: int = 0) -> Array:
	var out: Array = []
	var reserved: Dictionary = {}
	var cols: int = cols_for_lane(lane_half)
	var pattern: String = str(group.get("formation", "row"))
	var kind: String = str(group.get("kind", Data.DEFAULT_ENEMY_ID))
	if not Data.has_enemy(kind):
		kind = Data.DEFAULT_ENEMY_ID
	var count: int = maxi(2, int(group.get("count", 5)))
	var fp: Vector2i = reserved_cells(kind)
	match pattern:
		"row":
			var start: int = maxi(0, int(floor((float(cols) - float(count)) * 0.5)))
			var placed: int = 0
			for i in count:
				var row: int = 0
				var col: int = start + i
				while col >= cols:
					col -= cols
					row += 1
				if try_reserve(reserved, cols, col, row, fp.x, fp.y, shape_cells(kind)):
					out.append(_entry(kind, col, row, fp.x, pattern, lane_half))
					placed += 1
			if placed < 2:
				out = _fallback_rows(kind, count, pattern, lane_half, reserved)
		"block":
			# 3 + 2 staggered rows with one virtual row gap so bases/belts keep a clear lane.
			var counts: Array = [3, 2] if count <= 5 else [3, 2, 1]
			var row_i: int = 0
			var left: int = count
			for cnt in counts:
				var take: int = mini(int(cnt), left)
				if take <= 0:
					break
				var start2: int = maxi(0, int(floor((float(cols) - float(take)) * 0.5)))
				if row_i % 2 == 1:
					start2 = clampi(start2 + 1, 0, maxi(0, cols - take * fp.x))
				for c in take:
					var col2: int = start2 + c * fp.x
					if try_reserve(reserved, cols, col2, row_i * 2, fp.x, fp.y, shape_cells(kind)):
						out.append(_entry(kind, col2, row_i * 2, fp.x, pattern, lane_half))
				left -= take
				row_i += 1
			if out.size() < 2:
				out = _fallback_rows(kind, count, pattern, lane_half, reserved)
		"wedge", "v":
			var made: int = 0
			var center: int = cols / 2
			var c0: int = clampi(center - (fp.x / 2), 0, cols - fp.x)
			if try_reserve(reserved, cols, c0, 0, fp.x, fp.y, shape_cells(kind)):
				out.append(_entry(kind, c0, 0, fp.x, pattern, lane_half))
				made += 1
			var pair_i: int = 1
			while made < count and pair_i <= 6:
				var row2: int = pair_i * 2
				for side in [-1, 1]:
					if made >= count:
						break
					var col3: int = center + side * pair_i * fp.x - (fp.x / 2 if side > 0 else (fp.x + 1) / 2)
					# robust clamping for odd widths
					if fp.x == 1:
						col3 = center + side * pair_i
					col3 = clampi(col3, 0, cols - fp.x)
					if try_reserve(reserved, cols, col3, row2, fp.x, fp.y, shape_cells(kind)):
						out.append(_entry(kind, col3, row2, fp.x, pattern, lane_half))
						made += 1
				pair_i += 1
			if out.size() < 2:
				out = _fallback_rows(kind, count, pattern, lane_half, reserved)
		"side_columns", "columns":
			var left_col: int = 0
			var right_col: int = maxi(0, cols - fp.x)
			for i in count:
				var row3: int = (i / 2) * 2
				var col4: int = left_col if (i % 2) == 0 else right_col
				if try_reserve(reserved, cols, col4, row3, fp.x, fp.y, shape_cells(kind)):
					out.append(_entry(kind, col4, row3, fp.x, pattern, lane_half))
			if out.size() < 2:
				out = _fallback_rows(kind, count, pattern, lane_half, reserved)
		"big_escort":
			var big_kind: String = "brute" if segment_index >= 1 else "gloamjelly"
			if not Data.has_enemy(big_kind):
				big_kind = kind
			var bfp: Vector2i = reserved_cells(big_kind)
			var bcol: int = clampi(int(floor((float(cols) - float(bfp.x)) * 0.5)), 0, cols - bfp.x)
			if try_reserve(reserved, cols, bcol, 0, bfp.x, bfp.y, shape_cells(big_kind)):
				out.append(_entry(big_kind, bcol, 0, bfp.x, pattern, lane_half))
			var escorts: int = maxi(0, count - 1)
			var left_slots: Array = []
			var right_slots: Array = []
			for c in bcol:
				left_slots.append(c)
			for c in range(bcol + bfp.x, cols):
				right_slots.append(c)
			left_slots.reverse()
			var picked: int = 0
			for c in left_slots + right_slots:
				if picked >= escorts:
					break
				if try_reserve(reserved, cols, int(c), 0, fp.x, fp.y, shape_cells(kind)):
					out.append(_entry(kind, int(c), 0, fp.x, pattern, lane_half))
					picked += 1
			var extra_row: int = 2
			while picked < escorts and extra_row <= 10:
				for c in range(cols - fp.x, -1, -1):
					if picked >= escorts:
						break
					if try_reserve(reserved, cols, int(c), extra_row, fp.x, fp.y, shape_cells(kind)):
						out.append(_entry(kind, int(c), extra_row, fp.x, pattern, lane_half))
						picked += 1
				extra_row += 2
		"obstacle_mix":
			var obs_col: int = 1 if cols >= 5 else 0
			if try_reserve(reserved, cols, obs_col, 0, 1, 1):
				out.append({"dist": 0.0, "type": "__obstacle__", "x": col_center(lane_half, obs_col), "formation": pattern, "row": 0, "col": obs_col})
			var foes: int = maxi(0, count - 1)
			var placed2: int = 0
			var order: Array = columns_by_centered_order(cols, 0, cols)
			for c in order:
				if placed2 >= foes:
					break
				if try_reserve(reserved, cols, int(c), 0, fp.x, fp.y, shape_cells(kind)):
					out.append(_entry(kind, int(c), 0, fp.x, pattern, lane_half))
					placed2 += 1
			var row4: int = 2
			while placed2 < foes and row4 <= 10:
				for c in order:
					if placed2 >= foes:
						break
					if try_reserve(reserved, cols, int(c), row4, fp.x, fp.y, shape_cells(kind)):
						out.append(_entry(kind, int(c), row4, fp.x, pattern, lane_half))
						placed2 += 1
				row4 += 2
		_:
			out = _fallback_rows(kind, count, pattern, lane_half, reserved)
	out.sort_custom(func(a, b):
		if is_equal_approx(float(a.get("dist", 0.0)), float(b.get("dist", 0.0))):
			return float(a.get("x", 0.0)) < float(b.get("x", 0.0))
		return float(a.get("dist", 0.0)) < float(b.get("dist", 0.0))
	)
	return out


static func _entry(kind: String, col_start: int, row: int, fw: int, formation: String, lane_half: float) -> Dictionary:
	return {
		"dist": row_to_dist(row), "type": kind, "x": block_center(lane_half, col_start, fw),
		"formation": formation, "row": row, "col": col_start,
	}


static func _fallback_rows(kind: String, count: int, formation: String, lane_half: float, reserved: Dictionary) -> Array:
	var out: Array = []
	var cols: int = cols_for_lane(lane_half)
	var fp: Vector2i = reserved_cells(kind)
	var made: int = 0
	var row: int = 0
	while made < count and row < 24:
		var col: int = 0
		while col + fp.x <= cols and made < count:
			if try_reserve(reserved, cols, col, row, fp.x, fp.y, shape_cells(kind)):
				out.append(_entry(kind, col, row, fp.x, formation, lane_half))
				made += 1
			col += fp.x
		row += 2
	return out


## Pick a free grid-aligned column block for a single spawn at (near) spawn_z. Checks active
## enemy footprints to avoid overlap; tries rows 0..max_rows behind the spawn line.
static func find_free_spot(lane_half: float, kind: String, enemies: Array, spawn_z: float, rng: RandomNumberGenerator = null, max_rows: int = 4, gap: float = 0.08) -> Dictionary:
	var cols: int = cols_for_lane(lane_half)
	var fp: Vector2i = footprint_tiles(kind)
	var size: Vector2 = footprint_size(kind)
	if fp.x > cols:
		return {}
	var starts: Array = []
	for s in range(0, cols - fp.x + 1):
		starts.append(s)
	if rng != null:
		# Fisher-Yates with the director RNG (deterministic).
		for i in range(starts.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var t = starts[i]
			starts[i] = starts[j]
			starts[j] = t
	else:
		starts.shuffle()
	for row in max_rows:
		var z: float = spawn_z - float(row) * TILE
		for st in starts:
			var x: float = block_center(lane_half, int(st), fp.x)
			if not overlaps_active(Vector2(x, z), size, enemies, gap):
				return {"x": x, "z": z, "col": int(st), "row": row}
	return {}


static func overlaps_active(center: Vector2, size: Vector2, enemies: Array, gap: float = 0.08) -> bool:
	for e in enemies:
		if e == null:
			continue
		var ep := Vector2.ZERO
		var eh := Vector2(TILE, TILE) * 0.5
		if e is Dictionary:
			var p3: Vector3 = e.get("position", Vector3.ZERO)
			ep = Vector2(p3.x, p3.z)
			eh = e.get("hit_half_extents", eh)
		else:
			if not is_instance_valid(e) or bool(e.is_dead):
				continue
			ep = Vector2(float(e.position.x), float(e.position.z))
			eh = e.hit_half_extents
		if absf(ep.x - center.x) < (size.x * 0.5 + eh.x + gap) and absf(ep.y - center.y) < (size.y * 0.5 + eh.y + gap):
			return true
	return false


## Try to find `count` grid-aligned free adjacent spots for split children / spawner adds /
## boss summons around a source position. Left/right neighbours first, then other columns,
## then rows further back. Returns Array[Vector2] (may be shorter than count).
static func find_free_spots_near(lane_half: float, kind: String, origin: Vector2, enemies: Array, count: int, spawn_z_floor: float = -999.0, gap: float = 0.12) -> Array:
	var out: Array = []
	var cols: int = cols_for_lane(lane_half)
	var fp: Vector2i = footprint_tiles(kind)
	var size: Vector2 = footprint_size(kind)
	if fp.x > cols or count <= 0:
		return out
	var origin_col: int = clampi(int(floor((origin.x - grid_left(cols)) / TILE)), 0, cols - 1)
	var origin_row: int = maxi(0, int(round((origin.y - spawn_z_floor) / TILE))) if spawn_z_floor > -900.0 else 0
	var candidates: Array = []
	# Row 0 first: nearest columns alternating left/right around the origin column, so split
	# children land side-by-side before any fallback row behind. Extra rows come afterwards.
	var col_order: Array = []
	for d in range(0, cols):
		for side in [-1, 1]:
			if d == 0 and side > 0:
				continue
			var c: int = origin_col + side * d if d > 0 else origin_col
			if c >= 0 and c + fp.x <= cols:
				col_order.append(c)
	for rr in range(0, 5):
		for c in col_order:
			var logical_col: int = c if fp.x <= 1 else c - int(fp.x / 2)
			candidates.append({"col": logical_col, "row": origin_row + rr * (1 if rr == 0 else 2)})
	# clamp columns and dedupe
	var seen: Dictionary = {}
	for cand in candidates:
		var col: int = clampi(int(cand.col), 0, cols - fp.x)
		var row: int = int(cand.row)
		var key: String = "%d:%d" % [col, row]
		if seen.has(key):
			continue
		seen[key] = true
		var x: float = block_center(lane_half, col, fp.x)
		var z: float = origin.y
		if spawn_z_floor > -900.0:
			z = spawn_z_floor - float(row) * TILE
		else:
			z = origin.y - float(row) * TILE * 0.6
		if overlaps_active(Vector2(x, z), size, enemies + out_phantom(out, size), gap):
			continue
		out.append(Vector2(x, z))
		if out.size() >= count:
			return out
	return out


static func out_phantom(out: Array, size: Vector2) -> Array:
	# helper so subsequent candidate spots also avoid already-selected spots
	var arr: Array = []
	for p in out:
		var fake := {"position": Vector3(p.x, 0.0, p.y), "hit_half_extents": size * 0.5, "is_dead": false}
		arr.append(fake)
	return arr
