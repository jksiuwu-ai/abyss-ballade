class_name EnemyPolyVisual
extends Node2D
## Pure Polygon2D layered enemy character (no external textures).
## Design space: 512x512, character centred at x=256, feet ~ y=496.
## Layers (back -> front):
##   ShadowBase (影底) -> Cloak (披風: main cape + inner + fold highlights + TailL/TailR)
##   -> LegL / LegR (腿甲、膝甲、護脛、尖頭靴) -> Torso (罩袍擺、腿甲裙板、胸甲、領甲、腰帶、寶石)
##   -> ArmL -> ArmR -> ShoulderL / ShoulderR -> Head (兜帽、角刺、面甲、眉甲) -> Eyes (發光眼)
##   -> Weapon (長刃/杖) + Grip (握持指節)
## Every shape is a custom multi-vertex polygon (curved outlines by hand-authored arcs plus sharp
## tips).  Outlines are generated with Geometry2D.offset_polygon behind each fill.
## Colors derive from the enemy definition palette (body / bar / accent / base colors).
## Custom shaders: shaders/enemy_poly.gdshader (top light gradient + rim + hit flash),
## shaders/enemy_poly_glow.gdshader (additive glow for eyes / gems).
## Animations (driven by update_anim from enemy.gd): breathing, cloak/tail sway, shoulder counter
## sway, weapon idle sway + windup raise + lunge tilt + hit recoil, eye blink & glow pulse.

const FILL_SHADER := preload("res://shaders/enemy_poly.gdshader")
const GLOW_SHADER := preload("res://shaders/enemy_poly_glow.gdshader")

const TORSO_PIVOT := Vector2(256.0, 300.0)
const CLOAK_PIVOT := Vector2(256.0, 196.0)
const HEAD_PIVOT := Vector2(256.0, 205.0)
const EYES_PIVOT := Vector2(256.0, 162.0)
const WEAPON_PIVOT := Vector2(410.0, 352.0)
const LEG_L_PIVOT := Vector2(222.0, 318.0)
const LEG_R_PIVOT := Vector2(290.0, 318.0)
const SHOULDER_L_PIVOT := Vector2(168.0, 222.0)
const SHOULDER_R_PIVOT := Vector2(344.0, 222.0)
const ARM_L_PIVOT := Vector2(154.0, 246.0)
const ARM_R_PIVOT := Vector2(356.0, 246.0)
const TAIL_L_PIVOT := Vector2(96.0, 392.0)
const TAIL_R_PIVOT := Vector2(416.0, 392.0)

var built: bool = false
var palette: Dictionary = {}
var _render_scale: float = 1.0
var _mat_fill: ShaderMaterial
var _mat_line: ShaderMaterial
var _mat_glow: ShaderMaterial
var _root: Node2D
var _cloak_root: Node2D
var _tail_l: Node2D
var _tail_r: Node2D
var _leg_l: Node2D
var _leg_r: Node2D
var _torso: Node2D
var _shoulder_l: Node2D
var _shoulder_r: Node2D
var _arm_l: Node2D
var _arm_r: Node2D
var _head: Node2D
var _eyes: Node2D
var _weapon: Node2D
var _grip: Node2D
var _glow_polys: Array = []
var _base_pos: Dictionary = {}
var _flash_value: float = 0.0
var _accent: Color = Color("#ffe35a")


# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------
func build(opts: Dictionary = {}, render_scale: float = 1.0) -> void:
	if built:
		return
	_render_scale = maxf(0.25, render_scale)
	_make_palette(opts)
	_make_materials()
	_root = Node2D.new()
	_root.name = "PolyRoot"
	add_child(_root)
	_build_shadow()
	_cloak_root = _mk_node(_root, "Cloak", CLOAK_PIVOT, Vector2.ZERO)
	_build_cloak(_cloak_root)
	_tail_l = _mk_node(_cloak_root, "TailL", TAIL_L_PIVOT, CLOAK_PIVOT)
	_build_tail(_tail_l, TAIL_L_PIVOT, -1.0)
	_tail_r = _mk_node(_cloak_root, "TailR", TAIL_R_PIVOT, CLOAK_PIVOT)
	_build_tail(_tail_r, TAIL_R_PIVOT, 1.0)
	_leg_l = _mk_node(_root, "LegL", LEG_L_PIVOT, Vector2.ZERO)
	_build_leg(_leg_l, LEG_L_PIVOT, 1.0)
	_leg_r = _mk_node(_root, "LegR", LEG_R_PIVOT, Vector2.ZERO)
	_build_leg(_leg_r, LEG_R_PIVOT, -1.0)
	_torso = _mk_node(_root, "Torso", TORSO_PIVOT, Vector2.ZERO)
	_build_torso(_torso)
	_arm_l = _mk_node(_torso, "ArmL", ARM_L_PIVOT, TORSO_PIVOT)
	_build_arm_l(_arm_l)
	_arm_r = _mk_node(_torso, "ArmR", ARM_R_PIVOT, TORSO_PIVOT)
	_build_arm_r(_arm_r)
	_shoulder_l = _mk_node(_torso, "ShoulderL", SHOULDER_L_PIVOT, TORSO_PIVOT)
	_build_shoulder(_shoulder_l, SHOULDER_L_PIVOT, 1.0)
	_shoulder_r = _mk_node(_torso, "ShoulderR", SHOULDER_R_PIVOT, TORSO_PIVOT)
	_build_shoulder(_shoulder_r, SHOULDER_R_PIVOT, -1.0)
	_head = _mk_node(_torso, "Head", HEAD_PIVOT, TORSO_PIVOT)
	_build_head(_head)
	_eyes = _mk_node(_head, "Eyes", EYES_PIVOT, HEAD_PIVOT)
	_build_eyes(_eyes)
	_weapon = _mk_node(_torso, "Weapon", WEAPON_PIVOT, TORSO_PIVOT)
	_build_weapon(_weapon)
	_grip = _mk_node(_torso, "Grip", WEAPON_PIVOT, TORSO_PIVOT)
	_build_grip(_grip)
	for nm in ["Cloak", "TailL", "TailR", "LegL", "LegR", "Torso", "ArmL", "ArmR", "ShoulderL", "ShoulderR", "Head", "Eyes", "Weapon", "Grip"]:
		var n := _find_node(nm)
		if n != null:
			_base_pos[nm] = n.position
	built = true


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
		"shadow": Color("#07060d"),
	}


func _make_materials() -> void:
	_mat_fill = ShaderMaterial.new()
	_mat_fill.shader = FILL_SHADER
	_mat_fill.set_shader_parameter("light_top_y", 22.0 * _render_scale)
	_mat_fill.set_shader_parameter("light_bottom_y", 502.0 * _render_scale)
	_mat_fill.set_shader_parameter("top_strength", 0.22)
	_mat_fill.set_shader_parameter("bottom_shade", 0.24)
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


func _mk_node(parent: Node, nm: String, pivot_abs: Vector2, parent_pivot_abs: Vector2) -> Node2D:
	var n := Node2D.new()
	n.name = nm
	n.position = pivot_abs - parent_pivot_abs
	parent.add_child(n)
	return n


func _find_node(nm: String) -> Node2D:
	if _root == null:
		return null
	for c in _root.get_children():
		if c.name == nm:
			return c
		for cc in c.get_children():
			if cc.name == nm:
				return cc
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


# ---------------------------------------------------------------------------
# Parts
# ---------------------------------------------------------------------------
func _build_shadow() -> void:
	var shadow_pivot := Vector2(256.0, 494.0)
	var n := _mk_node(_root, "ShadowBase", shadow_pivot, Vector2.ZERO)
	var pts := PackedVector2Array([
		Vector2(256, 466), Vector2(196, 472), Vector2(128, 482), Vector2(82, 492),
		Vector2(44, 498), Vector2(88, 505), Vector2(150, 511), Vector2(256, 514),
		Vector2(362, 511), Vector2(424, 505), Vector2(468, 498), Vector2(430, 492),
		Vector2(384, 482), Vector2(316, 472),
	])
	_add(n, shadow_pivot, pts, Color("#0b0916", 0.82), 0.0, false, "ShadowPool")
	var inner := _oval(256, 498, 132, 11, 22)
	_add(n, shadow_pivot, inner, Color("#06050c", 0.9), 0.0, false, "ShadowCore")


func _build_cloak(parent: Node2D) -> void:
	var pv := CLOAK_PIVOT
	var left_side := PackedVector2Array([
		Vector2(176, 190), Vector2(132, 212), Vector2(96, 262), Vector2(68, 326),
		Vector2(48, 396), Vector2(28, 462), Vector2(66, 438), Vector2(82, 486),
		Vector2(116, 432), Vector2(146, 462), Vector2(176, 418), Vector2(206, 470),
	])
	# full cape: left curve + sharp tattered tips + mirror
	var cape := PackedVector2Array()
	for q in left_side:
		cape.append(q)
	cape.append(Vector2(256, 452))
	for i in range(left_side.size() - 1, -1, -1):
		cape.append(Vector2(512.0 - left_side[i].x, left_side[i].y))
	cape.append(Vector2(256, 172))
	_add(parent, pv, cape, palette["cloth_dark"], 5.5, true, "CloakMain")
	# inner cloak layer (lighter fold mass)
	var inner := PackedVector2Array([
		Vector2(192, 206), Vector2(152, 240), Vector2(120, 292), Vector2(100, 352),
		Vector2(92, 410), Vector2(114, 408), Vector2(130, 436), Vector2(156, 396),
		Vector2(190, 418), Vector2(222, 436), Vector2(256, 428), Vector2(290, 436),
		Vector2(322, 418), Vector2(356, 396), Vector2(382, 436), Vector2(398, 408),
		Vector2(420, 410), Vector2(412, 352), Vector2(392, 292), Vector2(360, 240),
		Vector2(320, 206), Vector2(256, 198),
	])
	_add(parent, pv, inner, palette["cloth_mid"], 3.2, true, "CloakInner")
	# fold highlights
	var fold_l := PackedVector2Array([
		Vector2(154, 246), Vector2(122, 318), Vector2(100, 396), Vector2(86, 434),
		Vector2(104, 412), Vector2(124, 352), Vector2(150, 296), Vector2(170, 246),
	])
	_add(parent, pv, fold_l, palette["cloth_light"], 0.0, true, "CloakFoldL")
	_add(parent, pv, _mirror(fold_l), palette["cloth_light"], 0.0, true, "CloakFoldR")
	var rim_l := PackedVector2Array([
		Vector2(68, 330), Vector2(50, 398), Vector2(34, 450), Vector2(48, 434),
		Vector2(64, 388), Vector2(82, 336), Vector2(102, 300),
	])
	_add(parent, pv, rim_l, palette["trim_dark"], 0.0, true, "CloakRimL")
	_add(parent, pv, _mirror(rim_l), palette["trim_dark"], 0.0, true, "CloakRimR")


func _build_tail(parent: Node2D, pv: Vector2, side: float) -> void:
	# side = -1 for left tail (design left), +1 for right tail mirror
	var pts := PackedVector2Array([
		Vector2(96, 392), Vector2(58, 430), Vector2(26, 478), Vector2(52, 462),
		Vector2(64, 494), Vector2(86, 456), Vector2(108, 478), Vector2(126, 436),
		Vector2(132, 400), Vector2(116, 390),
	])
	if side > 0.0:
		pts = _mirror(pts)
	_add(parent, pv, pts, palette["cloth_mid"], 4.5, true, "Tail" + ("R" if side > 0.0 else "L"))
	var hi := PackedVector2Array([
		Vector2(94, 404), Vector2(66, 438), Vector2(48, 466), Vector2(66, 452),
		Vector2(86, 432), Vector2(110, 408),
	])
	if side > 0.0:
		hi = _mirror(hi)
	_add(parent, pv, hi, palette["cloth_light"], 0.0, true, "TailHi")


func _build_leg(parent: Node2D, pv: Vector2, side: float) -> void:
	# side=+1: left leg design (x~222), side=-1: right leg mirror (x~290)
	var mir := side < 0.0
	var thigh := PackedVector2Array([
		Vector2(200, 316), Vector2(244, 314), Vector2(250, 346), Vector2(244, 382),
		Vector2(238, 400), Vector2(226, 408), Vector2(214, 402), Vector2(204, 382),
		Vector2(194, 350), Vector2(194, 326),
	])
	var thigh_sh := PackedVector2Array([
		Vector2(238, 322), Vector2(248, 342), Vector2(240, 388), Vector2(228, 400), Vector2(232, 360),
	])
	var thigh_hi := PackedVector2Array([
		Vector2(202, 326), Vector2(212, 322), Vector2(220, 350), Vector2(214, 386),
		Vector2(206, 366), Vector2(198, 342),
	])
	var knee := PackedVector2Array([
		Vector2(206, 392), Vector2(224, 382), Vector2(242, 392), Vector2(238, 412),
		Vector2(224, 420), Vector2(210, 412),
	])
	var shin := PackedVector2Array([
		Vector2(206, 410), Vector2(238, 408), Vector2(240, 436), Vector2(234, 462),
		Vector2(222, 468), Vector2(210, 462), Vector2(204, 438),
	])
	var shin_hi := PackedVector2Array([
		Vector2(216, 416), Vector2(222, 414), Vector2(224, 452), Vector2(220, 458), Vector2(214, 442),
	])
	var boot := PackedVector2Array([
		Vector2(204, 456), Vector2(240, 454), Vector2(246, 474), Vector2(244, 488),
		Vector2(232, 496), Vector2(206, 500), Vector2(180, 503), Vector2(186, 488),
		Vector2(196, 478), Vector2(200, 464),
	])
	var boot_hi := PackedVector2Array([
		Vector2(190, 492), Vector2(210, 494), Vector2(224, 488), Vector2(236, 484),
		Vector2(222, 497), Vector2(192, 500),
	])
	var trim_band := PackedVector2Array([
		Vector2(203, 455), Vector2(241, 453), Vector2(243, 465), Vector2(240, 472),
		Vector2(206, 470), Vector2(201, 467),
	])
	if mir:
		thigh = _mirror(thigh)
		thigh_sh = _mirror(thigh_sh)
		thigh_hi = _mirror(thigh_hi)
		knee = _mirror(knee)
		shin = _mirror(shin)
		shin_hi = _mirror(shin_hi)
		boot = _mirror(boot)
		boot_hi = _mirror(boot_hi)
		trim_band = _mirror(trim_band)
	_add(parent, pv, thigh, palette["metal_mid"], 4.4, true, "ThighPlate")
	_add(parent, pv, thigh_sh, palette["metal_dark"], 0.0, false, "ThighShade")
	_add(parent, pv, thigh_hi, palette["metal_light"], 0.0, true, "ThighHighlight")
	_add(parent, pv, knee, palette["metal_light"], 3.0, true, "KneeCap")
	_add(parent, pv, _oval(224.0 if not mir else 288.0, 401.0, 8.0, 10.0, 12), palette["metal_hi"], 0.0, true, "KneeGem")
	_add(parent, pv, shin, palette["metal_mid"], 4.0, true, "ShinGreave")
	_add(parent, pv, shin_hi, palette["metal_light"], 0.0, true, "ShinHighlight")
	_add(parent, pv, boot, palette["metal_dark"], 4.6, true, "Boot")
	_add(parent, pv, boot_hi, palette["metal_light"], 0.0, true, "BootToeHighlight")
	_add(parent, pv, trim_band, palette["trim_dark"], 2.4, false, "BootTrim")


func _build_torso(parent: Node2D) -> void:
	var pv := TORSO_PIVOT
	# tattered under-skirt / cloth
	var skirt := PackedVector2Array([
		Vector2(194, 296), Vector2(318, 296), Vector2(332, 330), Vector2(352, 378),
		Vector2(364, 410), Vector2(332, 402), Vector2(312, 432), Vector2(286, 410),
		Vector2(256, 438), Vector2(226, 410), Vector2(200, 432), Vector2(180, 402),
		Vector2(148, 410), Vector2(160, 378), Vector2(180, 330),
	])
	_add(parent, pv, skirt, palette["cloth_dark"], 5.0, true, "SkirtCloth")
	var fold_l := PackedVector2Array([
		Vector2(204, 306), Vector2(246, 304), Vector2(228, 372), Vector2(206, 418),
		Vector2(190, 400), Vector2(200, 350),
	])
	_add(parent, pv, fold_l, palette["cloth_mid"], 0.0, true, "SkirtFoldL")
	_add(parent, pv, _mirror(fold_l), palette["cloth_mid"], 0.0, true, "SkirtFoldR")
	# tassets (hip armour)
	var tasset := PackedVector2Array([
		Vector2(186, 300), Vector2(232, 296), Vector2(238, 330), Vector2(224, 368),
		Vector2(206, 394), Vector2(184, 372), Vector2(172, 330),
	])
	var tasset_in := PackedVector2Array([
		Vector2(194, 310), Vector2(222, 306), Vector2(226, 334), Vector2(212, 366),
		Vector2(196, 362), Vector2(184, 338),
	])
	_add(parent, pv, tasset, palette["metal_mid"], 4.4, true, "TassetL")
	_add(parent, pv, tasset_in, palette["metal_light"], 0.0, true, "TassetInL")
	_add(parent, pv, _oval(204, 318, 5, 6, 10), palette["metal_hi"], 0.0, false, "TassetRivetL")
	_add(parent, pv, _mirror(tasset), palette["metal_mid"], 4.4, true, "TassetR")
	_add(parent, pv, _mirror(tasset_in), palette["metal_light"], 0.0, true, "TassetInR")
	_add(parent, pv, _oval(308, 318, 5, 6, 10), palette["metal_hi"], 0.0, false, "TassetRivetR")
	# cuirass
	var cuirass := PackedVector2Array([
		Vector2(194, 216), Vector2(212, 196), Vector2(238, 188), Vector2(256, 196),
		Vector2(274, 188), Vector2(300, 196), Vector2(318, 216), Vector2(314, 254),
		Vector2(300, 286), Vector2(288, 304), Vector2(272, 318), Vector2(256, 324),
		Vector2(240, 318), Vector2(224, 304), Vector2(212, 286), Vector2(198, 254),
	])
	_add(parent, pv, cuirass, palette["metal_mid"], 5.4, true, "Cuirass")
	var cuir_sh := PackedVector2Array([
		Vector2(196, 222), Vector2(210, 200), Vector2(212, 252), Vector2(222, 286),
		Vector2(206, 272), Vector2(194, 246),
	])
	_add(parent, pv, cuir_sh, palette["metal_dark"], 0.0, false, "CuirassShadeL")
	_add(parent, pv, _mirror(cuir_sh), palette["metal_dark"], 0.0, false, "CuirassShadeR")
	var chest_hi := PackedVector2Array([
		Vector2(240, 204), Vector2(256, 198), Vector2(272, 204), Vector2(266, 244),
		Vector2(256, 264), Vector2(246, 244),
	])
	_add(parent, pv, chest_hi, palette["metal_light"], 0.0, true, "ChestHighlight")
	var chest_ridge := PackedVector2Array([
		Vector2(252, 206), Vector2(260, 206), Vector2(262, 240), Vector2(256, 252), Vector2(250, 240),
	])
	_add(parent, pv, chest_ridge, palette["metal_hi"], 0.0, true, "ChestRidge")
	# pauldron risers / shoulder strap plates on chest
	var strap := PackedVector2Array([
		Vector2(212, 206), Vector2(236, 194), Vector2(240, 206), Vector2(218, 220), Vector2(206, 222),
	])
	_add(parent, pv, strap, palette["metal_dark"], 2.6, true, "ChestStrapL")
	_add(parent, pv, _mirror(strap), palette["metal_dark"], 2.6, true, "ChestStrapR")
	# gorget / collar
	var gorget := PackedVector2Array([
		Vector2(228, 184), Vector2(284, 184), Vector2(292, 204), Vector2(256, 220), Vector2(220, 204),
	])
	_add(parent, pv, gorget, palette["metal_light"], 4.0, true, "Gorget")
	var neck := PackedVector2Array([
		Vector2(238, 190), Vector2(274, 190), Vector2(256, 208),
	])
	_add(parent, pv, neck, Color("#0a0812"), 0.0, false, "NeckShadow")
	# belt + glowing emblem
	var belt := PackedVector2Array([
		Vector2(210, 284), Vector2(302, 284), Vector2(308, 304), Vector2(256, 314), Vector2(204, 304),
	])
	_add(parent, pv, belt, palette["cloth_dark"], 4.0, true, "Belt")
	var buckle := PackedVector2Array([
		Vector2(256, 274), Vector2(278, 296), Vector2(256, 318), Vector2(234, 296),
	])
	_add(parent, pv, buckle, palette["metal_hi"], 3.2, true, "BeltBuckle")
	var gem := PackedVector2Array([
		Vector2(256, 283), Vector2(269, 296), Vector2(256, 309), Vector2(243, 296),
	])
	_add_glow(parent, pv, _oval(256, 296, 30, 30, 20), _accent, 0.42, 0.0)
	_add_glow(parent, pv, gem, _accent, 1.0, 0.85)
	_add(parent, pv, _oval(253, 292, 3.2, 3.2, 10), Color("#ffffff"), 0.0, false, "GemSpark")


func _build_shoulder(parent: Node2D, pv: Vector2, side: float) -> void:
	var mir := side < 0.0
	var dome := PackedVector2Array([
		Vector2(110, 226), Vector2(122, 204), Vector2(146, 190), Vector2(176, 186),
		Vector2(202, 196), Vector2(214, 218), Vector2(206, 246), Vector2(184, 262),
		Vector2(156, 264), Vector2(132, 258), Vector2(114, 244),
	])
	var crest := PackedVector2Array([
		Vector2(132, 204), Vector2(158, 186), Vector2(184, 184), Vector2(200, 196),
		Vector2(184, 206), Vector2(160, 210), Vector2(140, 218),
	])
	var hi := PackedVector2Array([
		Vector2(140, 206), Vector2(162, 196), Vector2(186, 196), Vector2(200, 204),
		Vector2(182, 204), Vector2(158, 206), Vector2(144, 214),
	])
	var spike := PackedVector2Array([
		Vector2(114, 232), Vector2(96, 196), Vector2(82, 156), Vector2(104, 186),
		Vector2(128, 206), Vector2(140, 218), Vector2(134, 236),
	])
	var spike_hi := PackedVector2Array([
		Vector2(104, 192), Vector2(92, 168), Vector2(112, 192), Vector2(128, 208),
	])
	var rim := PackedVector2Array([
		Vector2(120, 240), Vector2(142, 254), Vector2(170, 260), Vector2(194, 254),
		Vector2(184, 264), Vector2(154, 266), Vector2(128, 256),
	])
	if mir:
		dome = _mirror(dome)
		crest = _mirror(crest)
		hi = _mirror(hi)
		spike = _mirror(spike)
		spike_hi = _mirror(spike_hi)
		rim = _mirror(rim)
	_add(parent, pv, spike, palette["metal_dark"], 4.4, true, "PauldronSpike")
	_add(parent, pv, spike_hi, palette["metal_light"], 0.0, true, "PauldronSpikeHi")
	_add(parent, pv, dome, palette["metal_mid"], 5.0, true, "Pauldron")
	_add(parent, pv, crest, palette["metal_light"], 2.8, true, "PauldronCrest")
	_add(parent, pv, hi, palette["metal_hi"], 0.0, true, "PauldronHi")
	_add(parent, pv, rim, palette["metal_dark"], 0.0, false, "PauldronRim")
	var rivet := _oval(150.0 if not mir else 362.0, 244.0, 6.0, 6.0, 12)
	_add(parent, pv, rivet, palette["metal_hi"], 0.0, false, "PauldronRivet")


func _build_arm_l(parent: Node2D) -> void:
	var pv := ARM_L_PIVOT
	var upper := PackedVector2Array([
		Vector2(148, 244), Vector2(176, 246), Vector2(178, 280), Vector2(166, 314),
		Vector2(144, 320), Vector2(128, 304), Vector2(132, 274), Vector2(136, 256),
	])
	_add(parent, pv, upper, palette["metal_mid"], 4.4, true, "ArmLUpper")
	var elbow := PackedVector2Array([
		Vector2(138, 304), Vector2(160, 300), Vector2(172, 316), Vector2(160, 338),
		Vector2(138, 338), Vector2(128, 320),
	])
	_add(parent, pv, elbow, palette["metal_light"], 3.4, true, "ArmLElbow")
	var fore := PackedVector2Array([
		Vector2(130, 330), Vector2(158, 334), Vector2(162, 362), Vector2(152, 392),
		Vector2(130, 398), Vector2(114, 386), Vector2(116, 358),
	])
	_add(parent, pv, fore, palette["metal_mid"], 4.4, true, "ArmLForearm")
	var fore_hi := PackedVector2Array([
		Vector2(132, 340), Vector2(144, 338), Vector2(146, 368), Vector2(136, 386),
		Vector2(124, 378), Vector2(126, 356),
	])
	_add(parent, pv, fore_hi, palette["metal_light"], 0.0, true, "ArmLForearmHi")
	var fist := PackedVector2Array([
		Vector2(116, 386), Vector2(130, 398), Vector2(152, 392), Vector2(162, 402),
		Vector2(148, 414), Vector2(124, 412), Vector2(106, 400),
	])
	_add(parent, pv, fist, palette["metal_dark"], 4.0, true, "ArmLGauntlet")
	var claw1 := PackedVector2Array([Vector2(116, 404), Vector2(102, 424), Vector2(122, 414), Vector2(128, 408)])
	var claw2 := PackedVector2Array([Vector2(132, 410), Vector2(124, 432), Vector2(142, 418), Vector2(148, 408)])
	var claw3 := PackedVector2Array([Vector2(148, 408), Vector2(150, 426), Vector2(160, 412), Vector2(160, 402)])
	_add(parent, pv, claw1, palette["metal_light"], 2.4, true, "ArmLClaw1")
	_add(parent, pv, claw2, palette["metal_light"], 2.4, true, "ArmLClaw2")
	_add(parent, pv, claw3, palette["metal_light"], 2.4, true, "ArmLClaw3")


func _build_arm_r(parent: Node2D) -> void:
	var pv := ARM_R_PIVOT
	var upper := PackedVector2Array([
		Vector2(346, 246), Vector2(372, 244), Vector2(388, 274), Vector2(398, 306),
		Vector2(380, 324), Vector2(356, 316), Vector2(348, 284),
	])
	_add(parent, pv, upper, palette["metal_mid"], 4.4, true, "ArmRUpper")
	var fore := PackedVector2Array([
		Vector2(366, 312), Vector2(392, 300), Vector2(414, 320), Vector2(420, 350),
		Vector2(408, 368), Vector2(382, 368), Vector2(364, 344),
	])
	_add(parent, pv, fore, palette["metal_mid"], 4.4, true, "ArmRForearm")
	var fore_hi := PackedVector2Array([
		Vector2(384, 312), Vector2(400, 316), Vector2(406, 342), Vector2(398, 358),
		Vector2(384, 352),
	])
	_add(parent, pv, fore_hi, palette["metal_light"], 0.0, true, "ArmRForearmHi")


func _build_head(parent: Node2D) -> void:
	var pv := HEAD_PIVOT
	# hood side horns (behind hood)
	var horn := PackedVector2Array([
		Vector2(168, 134), Vector2(142, 96), Vector2(122, 52), Vector2(136, 92),
		Vector2(158, 112), Vector2(160, 150),
	])
	var horn_hi := PackedVector2Array([
		Vector2(130, 64), Vector2(144, 94), Vector2(158, 120), Vector2(150, 116), Vector2(138, 94),
	])
	_add(parent, pv, horn, palette["metal_dark"], 4.4, true, "HornL")
	_add(parent, pv, horn_hi, palette["metal_light"], 0.0, true, "HornHiL")
	_add(parent, pv, _mirror(horn), palette["metal_dark"], 4.4, true, "HornR")
	_add(parent, pv, _mirror(horn_hi), palette["metal_light"], 0.0, true, "HornHiR")
	# hood outer
	var hood := PackedVector2Array([
		Vector2(256, 34), Vector2(224, 46), Vector2(192, 68), Vector2(166, 102),
		Vector2(152, 142), Vector2(152, 184), Vector2(168, 206), Vector2(206, 208),
		Vector2(222, 198), Vector2(256, 206), Vector2(290, 198), Vector2(306, 208),
		Vector2(344, 208), Vector2(360, 184), Vector2(360, 142), Vector2(346, 102),
		Vector2(320, 68), Vector2(288, 46),
	])
	_add(parent, pv, hood, palette["cloth_dark"], 5.8, true, "Hood")
	var hood_in := PackedVector2Array([
		Vector2(256, 52), Vector2(228, 64), Vector2(200, 88), Vector2(178, 124),
		Vector2(168, 160), Vector2(170, 188), Vector2(196, 194), Vector2(226, 182),
		Vector2(256, 190), Vector2(286, 182), Vector2(316, 194), Vector2(342, 188),
		Vector2(344, 160), Vector2(334, 124), Vector2(312, 88), Vector2(284, 64),
	])
	_add(parent, pv, hood_in, palette["cloth_mid"], 2.8, true, "HoodInner")
	# hood top fold highlights
	var hood_hi_l := PackedVector2Array([
		Vector2(256, 44), Vector2(222, 58), Vector2(194, 82), Vector2(178, 112),
		Vector2(196, 92), Vector2(224, 68), Vector2(256, 56),
	])
	_add(parent, pv, hood_hi_l, palette["cloth_light"], 0.0, true, "HoodFoldHiL")
	_add(parent, pv, _mirror(hood_hi_l), palette["cloth_light"], 0.0, true, "HoodFoldHiR")
	# hood brim trim arch
	var brim := PackedVector2Array([
		Vector2(206, 196), Vector2(214, 168), Vector2(228, 140), Vector2(246, 120),
		Vector2(256, 114), Vector2(266, 120), Vector2(284, 140), Vector2(298, 168),
		Vector2(306, 196), Vector2(294, 190), Vector2(282, 160), Vector2(266, 136),
		Vector2(256, 130), Vector2(246, 136), Vector2(230, 160), Vector2(218, 190),
	])
	_add(parent, pv, brim, palette["metal_mid"], 3.0, true, "HoodBrim")
	# face void
	var void_pts := PackedVector2Array([
		Vector2(256, 128), Vector2(238, 136), Vector2(222, 160), Vector2(216, 184),
		Vector2(228, 198), Vector2(256, 204), Vector2(284, 198), Vector2(296, 184),
		Vector2(290, 160), Vector2(274, 136),
	])
	_add(parent, pv, void_pts, Color("#07060d"), 0.0, false, "FaceVoid")
	# angular mask
	var mask := PackedVector2Array([
		Vector2(256, 136), Vector2(234, 142), Vector2(222, 164), Vector2(224, 186),
		Vector2(238, 198), Vector2(256, 202), Vector2(274, 198), Vector2(288, 186),
		Vector2(290, 164), Vector2(278, 142),
	])
	_add(parent, pv, mask, palette["metal_mid"], 3.4, true, "Mask")
	var brow_plate := PackedVector2Array([
		Vector2(232, 140), Vector2(256, 124), Vector2(280, 140), Vector2(272, 152),
		Vector2(256, 148), Vector2(240, 152),
	])
	_add(parent, pv, brow_plate, palette["metal_light"], 2.6, true, "MaskBrow")
	var cheek_l := PackedVector2Array([
		Vector2(226, 168), Vector2(236, 158), Vector2(238, 182), Vector2(230, 190),
	])
	_add(parent, pv, cheek_l, palette["metal_light"], 0.0, true, "CheekHiL")
	_add(parent, pv, _mirror(cheek_l), palette["metal_light"], 0.0, true, "CheekHiR")
	var nose := PackedVector2Array([
		Vector2(256, 154), Vector2(262, 172), Vector2(256, 190), Vector2(250, 172),
	])
	_add(parent, pv, nose, palette["metal_dark"], 0.0, false, "NoseRidge")
	var chin := PackedVector2Array([
		Vector2(244, 196), Vector2(256, 212), Vector2(268, 196), Vector2(256, 201),
	])
	_add(parent, pv, chin, palette["metal_hi"], 2.2, true, "ChinSpike")
	# angry brow plates
	var brow_l := PackedVector2Array([
		Vector2(210, 150), Vector2(232, 140), Vector2(252, 146), Vector2(236, 152), Vector2(218, 160),
	])
	_add(parent, pv, brow_l, palette["metal_dark"], 3.0, true, "BrowL")
	_add(parent, pv, _mirror(brow_l), palette["metal_dark"], 3.0, true, "BrowR")


func _build_eyes(parent: Node2D) -> void:
	var pv := EYES_PIVOT
	# wide soft glow behind the eyes
	_add_glow(parent, pv, _oval(256, 162, 52, 26, 26), _accent, 0.34, 0.0)
	# eye sockets (dark recess)
	var sock_l := PackedVector2Array([
		Vector2(218, 164), Vector2(234, 148), Vector2(252, 154), Vector2(246, 172), Vector2(228, 176),
	])
	_add(parent, pv, _oval(236, 162, 17, 12, 18), Color("#06050c"), 0.0, false, "EyeSocketL")
	_add(parent, pv, _oval(276, 162, 17, 12, 18), Color("#06050c"), 0.0, false, "EyeSocketR")
	# slanted glowing eyes (outer corners tilted up-out)
	var eye_l := PackedVector2Array([
		Vector2(220, 163), Vector2(232, 150), Vector2(249, 155), Vector2(242, 170), Vector2(228, 174),
	])
	_add_glow(parent, pv, _oval(236, 162, 30, 20, 22), _accent, 0.42, 0.0)
	_add_glow(parent, pv, _oval(276, 162, 30, 20, 22), _accent, 0.42, 0.0)
	_add_glow(parent, pv, eye_l, _accent, 1.0, 0.9)
	_add_glow(parent, pv, _mirror(eye_l), _accent, 1.0, 0.9)
	# hot core slits
	var core_l := PackedVector2Array([
		Vector2(231, 160), Vector2(239, 156), Vector2(243, 160), Vector2(236, 166),
	])
	_add_glow(parent, pv, core_l, Color("#fffbe8"), 1.0, 0.9)
	_add_glow(parent, pv, _mirror(core_l), Color("#fffbe8"), 1.0, 0.9)


func _build_weapon(parent: Node2D) -> void:
	var pv := WEAPON_PIVOT
	var shaft := PackedVector2Array([
		Vector2(438, 488), Vector2(453, 484), Vector2(397, 170), Vector2(384, 176),
	])
	_add(parent, pv, shaft, palette["metal_dark"], 4.4, true, "WeaponShaft")
	var shaft_hi := PackedVector2Array([
		Vector2(443, 482), Vector2(449, 480), Vector2(392, 174), Vector2(388, 176),
	])
	_add(parent, pv, shaft_hi, palette["metal_light"], 0.0, true, "WeaponShaftHi")
	var butt := PackedVector2Array([
		Vector2(430, 482), Vector2(460, 480), Vector2(452, 510), Vector2(438, 504),
	])
	_add(parent, pv, butt, palette["metal_dark"], 4.0, true, "WeaponButt")
	# guard / collar
	var guard := PackedVector2Array([
		Vector2(368, 196), Vector2(386, 170), Vector2(402, 176), Vector2(424, 190),
		Vector2(408, 208), Vector2(384, 214), Vector2(366, 210),
	])
	_add(parent, pv, guard, palette["metal_mid"], 4.4, true, "WeaponGuard")
	var guard_hi := PackedVector2Array([
		Vector2(378, 180), Vector2(394, 178), Vector2(410, 190), Vector2(396, 198),
	])
	_add(parent, pv, guard_hi, palette["metal_light"], 0.0, true, "WeaponGuardHi")
	# crescent glaive blade (outer sweep + inner hook)
	var blade := PackedVector2Array([
		Vector2(388, 178), Vector2(366, 152), Vector2(360, 120), Vector2(370, 88),
		Vector2(392, 62), Vector2(422, 44), Vector2(452, 38), Vector2(444, 62),
		Vector2(426, 84), Vector2(410, 100), Vector2(398, 116), Vector2(420, 120),
		Vector2(438, 128), Vector2(418, 140), Vector2(398, 142), Vector2(396, 158),
		Vector2(402, 176),
	])
	_add(parent, pv, blade, palette["metal_light"], 4.8, true, "WeaponBlade")
	var blade_dark := PackedVector2Array([
		Vector2(388, 172), Vector2(372, 148), Vector2(368, 122), Vector2(376, 96),
		Vector2(392, 78), Vector2(386, 104), Vector2(388, 128), Vector2(398, 150),
	])
	_add(parent, pv, blade_dark, palette["metal_dark"], 0.0, true, "WeaponBladeSpine")
	var blade_hi := PackedVector2Array([
		Vector2(404, 60), Vector2(424, 48), Vector2(448, 42), Vector2(438, 60),
		Vector2(418, 80), Vector2(402, 94), Vector2(392, 108), Vector2(396, 92),
		Vector2(404, 78),
	])
	_add(parent, pv, blade_hi, palette["metal_hi"], 0.0, true, "WeaponBladeEdge")
	var prong := PackedVector2Array([
		Vector2(402, 128), Vector2(436, 96), Vector2(454, 70), Vector2(430, 108), Vector2(412, 136),
	])
	_add(parent, pv, prong, palette["metal_mid"], 3.8, true, "WeaponProng")
	# glowing core gem on guard
	_add_glow(parent, pv, _oval(400, 204, 30, 26, 20), _accent, 0.40, 0.0)
	var gem := PackedVector2Array([
		Vector2(400, 192), Vector2(414, 204), Vector2(402, 220), Vector2(388, 206),
	])
	_add_glow(parent, pv, gem, _accent, 1.0, 0.85)
	_add(parent, pv, _oval(398, 201, 3.0, 3.0, 10), Color("#ffffff"), 0.0, false, "WeaponSpark")


func _build_grip(parent: Node2D) -> void:
	var pv := WEAPON_PIVOT
	var hand := PackedVector2Array([
		Vector2(392, 336), Vector2(418, 324), Vector2(436, 336), Vector2(442, 356),
		Vector2(430, 372), Vector2(404, 376), Vector2(388, 362),
	])
	_add(parent, pv, hand, palette["metal_mid"], 4.0, true, "GripGauntlet")
	var knuckle := PackedVector2Array([
		Vector2(398, 338), Vector2(418, 330), Vector2(432, 340), Vector2(436, 354),
		Vector2(422, 352), Vector2(404, 350),
	])
	_add(parent, pv, knuckle, palette["metal_light"], 2.2, true, "GripKnuckle")
	var band := PackedVector2Array([
		Vector2(386, 356), Vector2(444, 346), Vector2(446, 358), Vector2(388, 368),
	])
	_add(parent, pv, band, palette["trim_dark"], 2.0, false, "GripBand")


# ---------------------------------------------------------------------------
# Runtime API (called from enemy.gd)
# ---------------------------------------------------------------------------
func set_flash(amount: float) -> void:
	_flash_value = clampf(amount, 0.0, 1.0)
	if _mat_fill != null:
		_mat_fill.set_shader_parameter("flash", _flash_value)
	if _mat_line != null:
		_mat_line.set_shader_parameter("flash", _flash_value * 0.92)


func set_accent(col: Color) -> void:
	_accent = col
	for p in _glow_polys:
		if is_instance_valid(p):
			p.color = col


func update_anim(t: float, moving: float, speed_mult: float, windup_w: float, lunge_w: float, hit_punch: float, spawn_w: float, dead_flag: bool = false) -> void:
	if not built:
		return
	var sp: float = maxf(0.35, speed_mult)
	var move: float = clampf(moving, 0.0, 1.0)
	var breath: float = sin(t * 2.6)
	if _torso != null:
		_torso.scale = Vector2(1.0 - 0.008 * breath, 1.0 + 0.022 * breath)
		_torso.position = _base_pos["Torso"] + Vector2(0.0, -1.6 * breath)
	if _head != null:
		_head.rotation = deg_to_rad(1.4 * sin(t * 2.6 + 0.7) + 2.0 * move * sin(t * (7.0 + 5.0 * sp) + 0.4) + 2.4 * hit_punch - 1.5 * windup_w)
		_head.position = _base_pos["Head"] + Vector2(0.0, -1.0 * breath)
	if _shoulder_l != null:
		_shoulder_l.rotation = deg_to_rad(-2.0 * breath + 2.6 * move * sin(t * 10.5 * sp) - 4.5 * windup_w + 3.0 * hit_punch)
	if _shoulder_r != null:
		_shoulder_r.rotation = deg_to_rad(2.0 * breath - 2.6 * move * sin(t * 10.5 * sp + 0.3) + 4.5 * windup_w - 3.0 * hit_punch)
	if _arm_l != null:
		_arm_l.rotation = deg_to_rad(1.8 * sin(t * 2.3 + 1.0) + 2.2 * move * sin(t * 9.5 * sp) + 2.0 * hit_punch)
	if _arm_r != null:
		_arm_r.rotation = deg_to_rad(-1.2 * sin(t * 2.3 + 1.4) - 3.5 * windup_w + 2.4 * lunge_w)
	if _weapon != null:
		_weapon.rotation = deg_to_rad(3.8 * sin(t * 1.9) + 3.0 * move * sin(t * 10.0 * sp) - 15.0 * windup_w - 8.0 * lunge_w + 6.0 * hit_punch)
		_weapon.position = _base_pos["Weapon"] + Vector2(2.5 * lunge_w - 2.0 * windup_w, -2.0 * lunge_w - 1.0 * breath)
	if _grip != null:
		_grip.rotation = 0.0
		_grip.position = _weapon.position if _weapon != null else _base_pos["Grip"]
	if _cloak_root != null:
		_cloak_root.rotation = deg_to_rad(2.0 * sin(t * 2.0 + 0.5) + 3.4 * move * sin(t * 8.5 * sp) + 1.2 * windup_w - 2.0 * hit_punch)
		_cloak_root.scale = Vector2(1.0 + 0.015 * sin(t * 2.0), 1.0 + 0.012 * sin(t * 2.0 + 0.6))
	if _tail_l != null:
		_tail_l.rotation = deg_to_rad(3.6 * sin(t * 2.3 + 0.8) + 6.0 * move * sin(t * 9.5 * sp + 0.5) + 2.4 * hit_punch)
	if _tail_r != null:
		_tail_r.rotation = deg_to_rad(3.2 * sin(t * 2.1 + 2.0) + 5.6 * move * sin(t * 9.0 * sp + 1.6) + 2.4 * hit_punch)
	if _leg_l != null:
		_leg_l.rotation = deg_to_rad(2.2 * move * sin(t * 11.0 * sp))
	if _leg_r != null:
		_leg_r.rotation = deg_to_rad(-2.2 * move * sin(t * 11.0 * sp))
	if _eyes != null:
		# periodic blink (~ every 3.7s for ~0.2s)
		var cyc: float = fmod(t + 1.1, 3.7)
		var blink: float = 0.0
		if cyc > 3.48:
			blink = clampf((cyc - 3.48) / 0.08, 0.0, 1.0)
			if cyc > 3.56:
				blink = 1.0 - clampf((cyc - 3.56) / 0.10, 0.0, 1.0)
		_eyes.scale = Vector2(1.0 + 0.03 * breath, maxf(0.06, 1.0 - 0.94 * blink))
	if _mat_glow != null:
		var gi: float = 0.86 + 0.20 * sin(t * 4.2) + 0.55 * windup_w + 0.30 * hit_punch + 0.25 * move
		_mat_glow.set_shader_parameter("intensity", gi)
	# spawn pop: quick scale-in of the whole visual (subtle, _pivot also scales)
	if _root != null:
		var sw: float = clampf(spawn_w, 0.0, 1.0)
		var pop: float = 0.86 + 0.14 * (1.0 - pow(1.0 - sw, 3.0))
		_root.scale = Vector2(pop, pop)


func reset_state() -> void:
	_flash_value = 0.0
	if _mat_fill != null:
		_mat_fill.set_shader_parameter("flash", 0.0)
	if _mat_line != null:
		_mat_line.set_shader_parameter("flash", 0.0)
	if _root != null:
		_root.scale = Vector2.ONE
	if _torso != null:
		_torso.scale = Vector2.ONE
		_torso.position = _base_pos.get("Torso", _torso.position)
	if _head != null:
		_head.rotation = 0.0
		_head.position = _base_pos.get("Head", _head.position)
	if _eyes != null and _base_pos.has("Eyes"):
		_eyes.scale = Vector2.ONE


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
