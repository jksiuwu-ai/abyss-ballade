extends Control
## QA-only overlay for Phase F monster/grid verification renders. Draws the fixed tile grid
## (Stage 1/2/3 = 7/8/9 columns), each monster's reserved cell block + actual base footprint
## rectangle, and readable class tags. Never instantiated by the game.

const Data = preload("res://scripts/combat/combat_data.gd")
const GridLayout = preload("res://scripts/combat/grid_layout.gd")

var combat = null
var anchor_z: float = -5.6
var grid_rows: int = 5
var title_text: String = ""
var note_text: String = ""
var show_tags: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _process(_delta: float) -> void:
	if combat != null and is_instance_valid(combat):
		queue_redraw()


func _class_color(size_class: String) -> Color:
	match size_class:
		"S":
			return Color("#5BE7FF")
		"M":
			return Color("#7DFF8A")
		"L":
			return Color("#FFB347")
		"XL":
			return Color("#C77DFF")
		"XXL":
			return Color("#FF8AE0")
		"MINIBOSS":
			return Color("#FF5E7A")
		"BOSS":
			return Color("#FF4FD8")
	return Color("#EEEEEE")


func _proj_poly(cam: Camera3D, cx: float, cz: float, hx: float, hz: float, y: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners: Array = [
		Vector3(cx - hx, y, cz - hz), Vector3(cx + hx, y, cz - hz),
		Vector3(cx + hx, y, cz + hz), Vector3(cx - hx, y, cz + hz),
	]
	for c in corners:
		if cam.is_position_behind(c):
			return PackedVector2Array()
		pts.append(cam.unproject_position(c))
	return pts


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p)
	if out.size() > 0:
		out.append(out[0])
	return out


func _draw() -> void:
	if combat == null or not is_instance_valid(combat) or combat.camera == null or not is_instance_valid(combat.camera):
		return
	var cam: Camera3D = combat.camera
	var lane: float = float(combat.lane_half_width)
	var cols: int = GridLayout.cols_for_lane(lane)
	var left: float = GridLayout.grid_left(cols)
	var tile: float = float(Data.TILE_WIDTH)
	var font: Font = ThemeDB.fallback_font
	var z_front: float = anchor_z + tile * 0.5
	var z_back: float = anchor_z - float(grid_rows) * tile + tile * 0.5
	var y_grid: float = 0.025

	# Translucent cell checker + grid lines.
	for r in grid_rows:
		var zf: float = z_front - float(r) * tile
		var zb: float = zf - tile
		for c in cols:
			var x0: float = left + float(c) * tile
			var x1: float = x0 + tile
			var quad := PackedVector2Array()
			var ok: bool = true
			for cpt in [Vector3(x0, y_grid, zf), Vector3(x1, y_grid, zf), Vector3(x1, y_grid, zb), Vector3(x0, y_grid, zb)]:
				if cam.is_position_behind(cpt):
					ok = false
					break
				quad.append(cam.unproject_position(cpt))
			if ok and quad.size() == 4:
				var shade: float = 0.050 if (r + c) % 2 == 0 else 0.018
				draw_colored_polygon(quad, Color(0.45, 0.92, 1.0, shade))
	# column lines
	for c in range(cols + 1):
		var x: float = left + float(c) * tile
		var a := Vector3(x, y_grid, z_front)
		var b := Vector3(x, y_grid, z_back)
		if not cam.is_position_behind(a) and not cam.is_position_behind(b):
			draw_line(cam.unproject_position(a), cam.unproject_position(b), Color(0.40, 0.95, 1.0, 0.62), 1.5, true)
	# row lines
	for r in range(grid_rows + 1):
		var z: float = z_front - float(r) * tile
		var a2 := Vector3(left, y_grid, z)
		var b2 := Vector3(left + float(cols) * tile, y_grid, z)
		if not cam.is_position_behind(a2) and not cam.is_position_behind(b2):
			draw_line(cam.unproject_position(a2), cam.unproject_position(b2), Color(0.40, 0.95, 1.0, 0.62), 1.5, true)
	# far-left column labels 0..cols-1
	for c in cols:
		var lc := Vector3(left + (float(c) + 0.5) * tile, y_grid, z_front + 0.10)
		if not cam.is_position_behind(lc):
			var lp: Vector2 = cam.unproject_position(lc)
			var col_txt: String = "c%d" % c
			var cw: float = font.get_string_size(col_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string_outline(font, lp - Vector2(cw * 0.5, -4.0), col_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0.01, 0.02, 0.05, 0.9))
			draw_string(font, lp - Vector2(cw * 0.5, -4.0), col_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.62, 0.97, 1.0, 0.95))

	# Monsters: reserved block cells, actual base footprint and label.
	for e in combat.enemies:
		if e == null or not is_instance_valid(e) or bool(e.is_dead):
			continue
		var ex: float = float(e.position.x)
		var ez: float = float(e.position.z)
		var hx: float = float(e.hit_half_extents.x)
		var hz: float = float(e.hit_half_extents.y)
		var fp: Vector2i = e.footprint_tiles
		var sc: String = str(e.size_class)
		var col: Color = _class_color(sc)
		var elite: bool = bool(e.is_elite)
		# Reserved cell block (recovers the snapped start col/row from the world position).
		var start_col: int = int(round((ex - left) / tile - float(fp.x) * 0.5))
		var start_row: int = int(round((anchor_z - ez) / tile - float(fp.y - 1) * 0.5))
		var bx: float = GridLayout.block_center(lane, start_col, fp.x)
		var bz: float = anchor_z - (float(start_row) + float(fp.y - 1) * 0.5) * tile
		var block := _proj_poly(cam, bx, bz, float(fp.x) * tile * 0.5, float(fp.y) * tile * 0.5, 0.04)
		if block.size() == 4:
			draw_colored_polygon(block, Color(col.r, col.g, col.b, 0.085))
			draw_polyline(_closed(block), Color(0.82, 0.98, 1.0, 0.92), 1.8, true)
		# Actual base footprint rectangle.
		var foot := _proj_poly(cam, ex, ez, hx, hz, 0.055)
		if foot.size() == 4:
			draw_colored_polygon(foot, Color(col.r, col.g, col.b, 0.17))
			var edge_col := Color("#FFD166") if elite else col
			draw_polyline(_closed(foot), Color(0.02, 0.02, 0.04, 0.85), 4.2, true)
			draw_polyline(_closed(foot), edge_col, 2.2, true)

		if not show_tags:
			continue
		var top_y: float = float(e.visual_top_y) + 0.40 + (0.34 if elite else 0.0)
		var tp := Vector3(ex, top_y, ez)
		if cam.is_position_behind(tp):
			continue
		var sp: Vector2 = cam.unproject_position(tp)
		var fs_name: int = 11 if not bool(e.is_boss) else 17
		var fs_sub: int = 10 if not bool(e.is_boss) else 13
		var name_txt: String = str(e.display_name)
		var sub_txt: String = sc
		if fp.x > 1 or fp.y > 1:
			sub_txt += " %dx%d" % [fp.x, fp.y]
		if elite:
			sub_txt += " ELITE"
		var nw: float = font.get_string_size(name_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_name).x
		var sw: float = font.get_string_size(sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_sub).x
		var sub_pos := Vector2(sp.x - sw * 0.5, sp.y - 2.0)
		var name_pos := Vector2(sp.x - nw * 0.5, sub_pos.y - float(fs_sub) - 3.0)
		draw_string_outline(font, name_pos, name_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_name, 4, Color(0.015, 0.015, 0.035, 0.96))
		draw_string(font, name_pos, name_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_name, Color("#FFE9A8") if elite else Color("#F4FBFF"))
		draw_string_outline(font, sub_pos, sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_sub, 3, Color(0.015, 0.015, 0.035, 0.96))
		draw_string(font, sub_pos, sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_sub, Color("#FFD166") if elite else Color(0.72, 0.92, 1.0, 0.98))

	# Header panel in the top of the playable strip (does not cover the HUD side panels).
	if title_text != "":
		var panel := Rect2(104.0, 10.0, 1040.0, 50.0)
		draw_rect(panel, Color(0.025, 0.03, 0.07, 0.82), true)
		draw_rect(panel, Color(0.40, 0.95, 1.0, 0.55), false, 1.5)
		draw_string(font, Vector2(116.0, 30.0), title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("#F4FBFF"))
		if note_text != "":
			draw_string(font, Vector2(116.0, 49.0), note_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.72, 0.92, 1.0, 0.95))
