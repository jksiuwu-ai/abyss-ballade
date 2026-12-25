class_name EnemyRig2DBase
extends Node2D
## Base class for the per-species 2D layered Polygon2D enemy rigs.
## Design space: 512x512, centre x=256, feet ~y=492 (content ~85% of canvas width) so the
## canvas maps 1:1 onto the enemy footprint via EnemyRig25D's billboard Sprite3D.
## Each species subclass overrides _build_rig() (part hierarchy: named Node2D pivots with
## Polygon2D layers + glow polygons) and _animate() (procedural state animation driven by
## update_anim from enemy.gd).

const FILL_SHADER := preload("res://shaders/enemy_poly.gdshader")
const GLOW_SHADER := preload("res://shaders/enemy_poly_glow.gdshader")
const DESIGN_CX := 256.0
const DESIGN_FEET := 492.0

var built: bool = false
var rig_kind: String = "generic"
var variant: String = ""
var palette: Dictionary = {}
var _render_scale: float = 1.0
var _mat_fill: ShaderMaterial
var _mat_line: ShaderMaterial
var _mat_glow: ShaderMaterial
var _root: Node2D
var _base_pos: Dictionary = {}
var _base_rot: Dictionary = {}
var _base_scale: Dictionary = {}
var _reg_nodes: Array = []
var _glow_polys: Array = []
var _flash_value: float = 0.0
var _accent: Color = Color("#ffe35a")
var _phase: int = 0
# Animation state (set by update_anim before _animate()).
var _t: float = 0.0
var _moving: float = 0.0
var _speed: float = 1.0
var _windup: float = 0.0
var _lunge: float = 0.0
var _hit: float = 0.0
var _spawn_w: float = 1.0
var _dead: bool = false
var _is_boss: bool = false
var _is_elite: bool = false


func build(opts: Dictionary = {}, render_scale: float = 1.0) -> void:
	if built:
		return
	_render_scale = maxf(0.25, render_scale)
	_is_boss = bool(opts.get("is_boss", false))
	_is_elite = bool(opts.get("is_elite", false))
	variant = str(opts.get("variant", ""))
	_make_palette(opts)
	_make_materials()
	_root = Node2D.new()
	_root.name = "RigRoot"
	add_child(_root)
	_build_rig()
	built = true


func _build_rig() -> void:
	pass


func _make_palette(opts: Dictionary) -> void:
	var body: Color = opts.get("body_color", Color("#62e36b"))
	var bar: Color = opts.get("bar_color", Color("#7dff8a"))
	var accent: Color = opts.get("accent_color", Color("#ffe35a"))
	var base_col: Color = opts.get("base_color", Color("#9B6CFF"))
	_accent = accent
	var slate := Color("#343a52")
	var ink := Color("#08070f")
	palette = {
		"outline": ink.lerp(body.darkened(0.85), 0.18),
		"metal_dark": body.darkened(0.62).lerp(Color("#161824"), 0.55),
		"metal_mid": body.darkened(0.34).lerp(slate, 0.42),
		"metal_light": body.darkened(0.06).lerp(Color("#7c86a6"), 0.40),
		"metal_hi": body.lightened(0.45).lerp(Color("#eef4ff"), 0.50),
		"cloth_dark": body.darkened(0.74).lerp(base_col.darkened(0.72), 0.45),
		"cloth_mid": body.darkened(0.52).lerp(base_col.darkened(0.50), 0.40),
		"cloth_light": base_col.darkened(0.20).lerp(bar.darkened(0.25), 0.35),
		"trim": bar.darkened(0.10),
		"trim_dark": bar.darkened(0.45),
		"accent": accent,
		"body": body,
		"body_light": body.lightened(0.28).lerp(Color("#f6ffe8"), 0.18),
		"body_dark": body.darkened(0.42),
		"belly": body.lightened(0.16).lerp(bar, 0.30),
		"bar": bar,
		"bar_hi": bar.lightened(0.40),
		"bar_dark": bar.darkened(0.55),
		"base_col": base_col,
		"base_dark": base_col.darkened(0.55),
		"base_light": base_col.lightened(0.35),
		"bone": Color("#e8dfc8").lerp(body.lightened(0.3), 0.25),
		"bone_dark": Color("#9c907e").lerp(body.darkened(0.4), 0.30),
		"shadow": Color("#07060d"),
	}


func _make_materials() -> void:
	_mat_fill = ShaderMaterial.new()
	_mat_fill.shader = FILL_SHADER
	_mat_fill.set_shader_parameter("light_top_y", 22.0 * _render_scale)
	_mat_fill.set_shader_parameter("light_bottom_y", 502.0 * _render_scale)
	_mat_fill.set_shader_parameter("top_strength", 0.30)
	_mat_fill.set_shader_parameter("bottom_shade", 0.32)
	_mat_fill.set_shader_parameter("rim_strength", 0.10)
	_mat_fill.set_shader_parameter("rim_color", palette["trim"])
	_mat_fill.set_shader_parameter("flash", 0.0)
	_mat_line = ShaderMaterial.new()
	_mat_line.shader = FILL_SHADER
	_mat_line.set_shader_parameter("light_top_y", 22.0 * _render_scale)
	_mat_line.set_shader_parameter("light_bottom_y", 502.0 * _render_scale)
	_mat_line.set_shader_parameter("top_strength", 0.06)
	_mat_line.set_shader_parameter("bottom_shade", 0.08)
	_mat_line.set_shader_parameter("rim_strength", 0.0)
	_mat_line.set_shader_parameter("flash", 0.0)
	_mat_glow = ShaderMaterial.new()
	_mat_glow.shader = GLOW_SHADER
	_mat_glow.set_shader_parameter("intensity", 1.0)


# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------
static func _mirror(pts: PackedVector2Array, cx: float = 256.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(Vector2(2.0 * cx - p.x, p.y))
	return out


static func _rel(pts: PackedVector2Array, pivot: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(p - pivot)
	return out


static func _arc(cx: float, cy: float, rx: float, ry: float, a0: float, a1: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(n + 1):
		var a: float = lerpf(a0, a1, float(i) / float(maxi(1, n)))
		out.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
	return out


static func _oval(cx: float, cy: float, rx: float, ry: float, n: int = 24) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a: float = TAU * float(i) / float(n)
		out.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
	return out


## Offset a list of local points around a pivot (convenience for limb shapes authored
## relative to their own joint pivot).
static func _loc(pv: Vector2, pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(pv + (p as Vector2))
	return out


func _mk_node(parent: Node, nm: String, pivot_abs: Vector2, parent_pivot_abs: Vector2) -> Node2D:
	var n := Node2D.new()
	n.name = nm
	n.position = pivot_abs - parent_pivot_abs
	parent.add_child(n)
	return n


func _reg(n: Node2D) -> Node2D:
	_reg_nodes.append(n)
	_base_pos[n] = n.position
	_base_rot[n] = n.rotation
	_base_scale[n] = n.scale
	return n


func _find(nm: String) -> Node2D:
	if _root == null:
		return null
	var stack: Array = [_root]
	while not stack.is_empty():
		var node = stack.pop_back()
		if node is Node2D and str(node.name) == nm:
			return node
		for c in node.get_children():
			stack.append(c)
	return null


func _add(parent: Node, pivot: Vector2, pts_abs: PackedVector2Array, col: Color, outline_px: float = 4.2, grad: bool = true, nm: String = "") -> Polygon2D:
	var pts := _rel(pts_abs, pivot)
	if outline_px > 0.0:
		var outs: Array = Geometry2D.offset_polygon(pts, outline_px, Geometry2D.JOIN_ROUND)
		if outs.is_empty():
			outs = Geometry2D.offset_polygon(_rel(_mirror(pts_abs), pivot), outline_px, Geometry2D.JOIN_ROUND)
		for o in outs:
			var op := Polygon2D.new()
			op.name = (nm + "_Out" if nm != "" else "Outline")
			op.polygon = o
			op.color = palette["outline"]
			op.material = _mat_line
			op.antialiased = true
			parent.add_child(op)
	var p := Polygon2D.new()
	if nm != "":
		p.name = nm
	p.polygon = pts
	p.material = _mat_fill
	p.antialiased = true
	if grad:
		var ymin := 1e9
		var ymax := -1e9
		for q in pts:
			ymin = minf(ymin, q.y)
			ymax = maxf(ymax, q.y)
		var span: float = maxf(1.0, ymax - ymin)
		var vc := PackedColorArray()
		for q in pts:
			var t: float = clampf((q.y - ymin) / span, 0.0, 1.0)
			var f: float = lerpf(1.14, 0.84, t)
			vc.append(Color(clampf(col.r * f, 0.0, 1.0), clampf(col.g * f, 0.0, 1.0), clampf(col.b * f, 0.0, 1.0), col.a))
		p.vertex_colors = vc
		p.color = Color(1, 1, 1, 1)
	else:
		p.color = col
	parent.add_child(p)
	return p


func _add_glow(parent: Node, pivot: Vector2, pts_abs: PackedVector2Array, col: Color, alpha_center: float = 0.6, alpha_edge: float = 0.0) -> Polygon2D:
	var p := Polygon2D.new()
	p.name = "Glow"
	p.polygon = _rel(pts_abs, pivot)
	p.material = _mat_glow
	p.color = col
	var c := Vector2.ZERO
	for q in pts_abs:
		c += q
	c /= float(maxi(1, pts_abs.size()))
	var rad := 0.0
	for q in pts_abs:
		rad = maxf(rad, q.distance_to(c))
	var vc := PackedColorArray()
	for q in pts_abs:
		var a: float = lerpf(alpha_center, alpha_edge, clampf(q.distance_to(c) / maxf(rad, 1.0), 0.0, 1.0))
		vc.append(Color(1, 1, 1, a))
	p.vertex_colors = vc
	p.antialiased = true
	parent.add_child(p)
	_glow_polys.append(p)
	return p


## Small helper: adds a layered "armor plate" (main fill + inner highlight + rivet dot).
func _plate(parent: Node, pivot: Vector2, pts_abs: PackedVector2Array, col: Color, hi_col: Color, nm: String = "", outline_px: float = 4.0) -> Polygon2D:
	var p := _add(parent, pivot, pts_abs, col, outline_px, true, nm)
	var cen := Vector2.ZERO
	for q in pts_abs:
		cen += q
	cen /= float(maxi(1, pts_abs.size()))
	var inset := PackedVector2Array()
	for q in pts_abs:
		inset.append(cen.lerp(q, 0.62) + Vector2(0, -2.0))
	_add(parent, pivot, inset, hi_col, 0.0, false, (nm + "_Hi") if nm != "" else "PlateHi")
	return p


func _add_eyes(parent: Node, pivot: Vector2, eye_specs: Array) -> Node2D:
	## eye_specs: [[pos(Vector2), rx, ry, angle_deg], ...] -> glow ovals + dark sockets.
	for e in eye_specs:
		var pos: Vector2 = e[0]
		var rx: float = float(e[1])
		var ry: float = float(e[2])
		var pts_outer := _oval(pos.x, pos.y, rx * 1.5, ry * 1.6, 16)
		_add(parent, pivot, pts_outer, palette["metal_dark"].lerp(Color("#000000"), 0.35), 2.4, false, "EyeSocket")
		_add_glow(parent, pivot, _oval(pos.x, pos.y, rx, ry, 14), _accent, 0.95, 0.45)
		_add(parent, pivot, _oval(pos.x, pos.y, rx * 0.75, ry * 0.78, 12), palette["bar_hi"], 0.0, false, "EyeCore")
	return parent


# ---------------------------------------------------------------------------
# Animation API (called from EnemyRig25D / enemy.gd)
# ---------------------------------------------------------------------------
func set_flash(amount: float) -> void:
	_flash_value = clampf(amount, 0.0, 1.0)
	if _mat_fill != null:
		_mat_fill.set_shader_parameter("flash", _flash_value)
	if _mat_line != null:
		_mat_line.set_shader_parameter("flash", _flash_value * 0.92)


func set_accent(col: Color) -> void:
	_accent = col
	if _mat_fill != null:
		_mat_fill.set_shader_parameter("rim_color", col)
	for p in _glow_polys:
		if is_instance_valid(p):
			p.color = col


func set_phase(p: int) -> void:
	_phase = p
	if built:
		_apply_phase()


func _apply_phase() -> void:
	pass


func update_anim(t: float, moving: float, speed_mult: float, windup_w: float, lunge_w: float, hit_punch: float, spawn_w: float, dead_flag: bool = false) -> void:
	if not built:
		return
	_t = t
	_moving = clampf(moving, 0.0, 1.0)
	_speed = maxf(0.35, speed_mult)
	_windup = clampf(windup_w, 0.0, 1.0)
	_lunge = clampf(lunge_w, 0.0, 1.0)
	_hit = clampf(hit_punch, 0.0, 1.0)
	_spawn_w = clampf(spawn_w, 0.0, 1.0)
	_dead = dead_flag
	_animate()
	if _mat_glow != null:
		var gi: float = 0.88 + 0.18 * sin(t * 4.2) + 0.55 * _windup + 0.30 * _hit + 0.25 * _moving
		_mat_glow.set_shader_parameter("intensity", gi)
	if _root != null:
		var pop: float = 0.86 + 0.14 * (1.0 - pow(1.0 - _spawn_w, 3.0))
		_root.scale = Vector2(pop, pop)


func _animate() -> void:
	pass


func reset_state() -> void:
	_flash_value = 0.0
	if _mat_fill != null:
		_mat_fill.set_shader_parameter("flash", 0.0)
	if _mat_line != null:
		_mat_line.set_shader_parameter("flash", 0.0)
	if _mat_glow != null:
		_mat_glow.set_shader_parameter("intensity", 1.0)
	if _root != null:
		_root.scale = Vector2.ONE
	for n in _reg_nodes:
		if is_instance_valid(n):
			n.position = _base_pos[n]
			n.rotation = _base_rot[n]
			n.scale = _base_scale[n]


func count_polygons() -> int:
	var n: int = 0
	var stack: Array = [self]
	while not stack.is_empty():
		var node = stack.pop_back()
		if node is Polygon2D:
			n += 1
		for c in node.get_children():
			stack.append(c)
	return n


func direct_parts() -> Array:
	var out: Array = []
	if _root != null:
		for c in _root.get_children():
			if c is Node2D and not (c is Polygon2D):
				out.append(str(c.name))
	return out


## Soft ground contact oval layered into the 2D canvas (drawn under the feet).
func _build_ground_shadow(width_px: float = 150.0, y: float = 492.0, alpha: float = 0.80) -> Node2D:
	var pv := Vector2(256.0, y)
	var n := _mk_node(_root, "ShadowBase", pv, Vector2.ZERO)
	_add(n, pv, _oval(256, y, width_px, 13.0, 22), Color(0.03, 0.025, 0.06, alpha), 0.0, false, "ShadowPool")
	_add(n, pv, _oval(256, y + 1.0, width_px * 0.72, 8.0, 18), Color(0.02, 0.015, 0.04, minf(1.0, alpha + 0.1)), 0.0, false, "ShadowCore")
	return n
