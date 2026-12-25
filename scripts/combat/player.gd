extends Node3D
## ABYSS BALLADE - playable warden rig. Moves freely across the whole battlefield (X/Z),
## aims with mouse / right stick / web aim stick inside a forward cone, toggles autofire,
## catches returning balls with the rune ring and can release the original Nova Ward pulse.
## The first character (VESPER, internal id "wanderer") is an original procedural 3D
## demon-girl model (black-violet hair, purple horns, bat wings, gothic dress, black staff
## with a violet orb), rebuilt from PixelArt primitives with no external assets. The model
## turns smoothly to face the current aim direction at all times.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const Data = preload("res://scripts/combat/combat_data.gd")
const CutoutRig = preload("res://scripts/combat/cutout/demon_girl_cutout_rig.gd")
const Vesper3DModel = preload("res://scripts/combat/vesper3d/vesper3d_model.gd")
const Rig25DRigby = preload("res://scripts/combat/rigby25d/vesper_rigby25d.gd")
const Rig25DWeb = preload("res://scripts/combat/rigby25d/vesper_web25d.gd")
const VESPER3D_SCALE := 1.032
# Playable character body is 30% smaller (visual only; catch radius / gameplay unchanged).
const PLAYER_VISUAL_SCALE := 0.70

const CUTOUT_VIEW_SIZE := Vector2i(512, 512)
const CUTOUT_WORLD_HEIGHT := 3.90 * PLAYER_VISUAL_SCALE
const CUTOUT_CONTENT_HEIGHT_PX := 448.0
const CUTOUT_FEET_PX := Vector2(256.0, 492.0)
const CUTOUT_TEXTURE_CENTER_PX := Vector2(256.0, 256.0)

const TEAL := Color("#5cf5e6")
const GOLD := Color("#ffc857")
const NOVA_COOLDOWN := 7.0
const NOVA_DAMAGE := 26.0
const NOVA_RADIUS := 4.8
const INVULN_TIME := 0.62
const BASE_PIVOT_SCALE := 1.08 * PLAYER_VISUAL_SCALE

const MODEL_VESPER := "vesper"
const MODEL_ORBWARDEN := "orbwarden"
const FACING_TURN_SPEED := 15.0
const VESPER_ACCENT := Color("#c46bff")
const VESPER_STAFF_LIGHT := Color("#cf86ff")
const VESPER_AURA_LIGHT := Color("#8d6bff")

var combat: Node = null

var max_hp: float = 100.0
var hp: float = 100.0
var catch_radius: float = 1.32
var nova_cd_max: float = NOVA_COOLDOWN
var nova_cd: float = 0.0
var invuln: float = 0.0
var alive: bool = true
var debug_invincible: bool = false  # Phase 5 F4 debug toggle (never saved)

# Phase 1 controls state
var autofire_enabled: bool = true
var aim_dir: Vector2 = Vector2(0.0, -1.0)
var aim_preview_points: PackedVector2Array = PackedVector2Array()
var move_input: Vector2 = Vector2.ZERO
var moving_amount: float = 0.0
var firing_slow_active: bool = false
# Scrolling layout presentation (auto-run animation + lower corridor movement zone).
var scroll_mode: bool = false
var auto_run_ratio: float = 0.0
var _run_dust_timer: float = 0.0

# Visual rig / aim facing state
var model_id: String = MODEL_VESPER
var _facing_root: Node3D
var _facing_yaw: float = 0.0
var _facing_target_yaw: float = 0.0
var _facing_turn_vel: float = 0.0
var _vesper_group: Node3D
var _legacy_group: Node3D
var _vesper_orb: MeshInstance3D
var _legacy_orb: MeshInstance3D
var _wing_l: Node3D
var _wing_r: Node3D
var _hair_pivot: Node3D
var _ribbon_pivot: Node3D
var _staff_orb_home: Vector3 = Vector3(-0.68, 2.78, 0.15)
var _staff_orb_pulse: float = 0.86
var _staff_glow_color: Color = Color(0.42, 0.96, 0.9)
var _staff_glow_base_alpha: float = 0.25
var _staff_light_base_energy: float = 0.58
var _lantern_light_base_energy: float = 0.96
var _accent: Color = TEAL
var _death_tween: Tween = null

var _pivot: Node3D
var _staff_orb: MeshInstance3D
var _staff_light: OmniLight3D
var _lantern_light: OmniLight3D
var _staff_glow_mat: StandardMaterial3D
var _lantern_glow_mat: StandardMaterial3D
var _catch_ring: MeshInstance3D
var _catch_mat: StandardMaterial3D
var _flash_mat: StandardMaterial3D
var _flash_parts: Array[MeshInstance3D] = []
var _flash_left: float = 0.0
var _flash_on: bool = false
var _walk_phase: float = 0.0
var _lean_z: float = 0.0
var _lean_x: float = 0.0
var _nova_anim: float = 0.0
var _fire_state_timer: float = 0.0
var _t: float = 0.0

# F6 visual mode for VESPER: final default = 2.5D Rigby2D rig (Desktop: VesperRigby25D via Rigby2D
# GDExtension; Web: VesperWeb25D baked flipbook).  F6 toggles to the new true-3D GLB model; the legacy
# v2 cutout rig remains available as a fallback when rig25d_enabled is turned off.
# The original procedural 3D Vesper stays in the tree as a code fallback (parked off-screen while another mode is active).
var cutout_2d_enabled: bool = true
var _cutout_viewport: SubViewport
var _cutout_rig = null
var _cutout_sprite: Sprite3D
var _cutout_shadow: MeshInstance3D
var _cutout_shadow_mat: StandardMaterial3D
var _vesper3d = null
var _vesper3d_group: Node3D
# 2.5D Rigby2D-based rig (default): the F6 2D alternate shows the VesperRigby25D (desktop, Rigby2D
# GDExtension) or VesperWeb25D (web, baked flipbook) rig.  When false the legacy v2 cutout rig is used.
var rig25d_enabled: bool = true
var _rig25d_viewport: SubViewport
var _rig25d_rig = null
var _rig25d_sprite: Sprite3D


func _ready() -> void:
	_build_model()


func _m(color: Color, opts: Dictionary = {}) -> StandardMaterial3D:
	var o := opts.duplicate()
	if not o.has("tex") and not bool(o.get("unshaded", false)) and not bool(o.get("additive", false)):
		o["tex"] = "speckle"
	return PixelArt.material(color, o)


func _glow(color: Color, energy: float = 2.6) -> StandardMaterial3D:
	return PixelArt.material(color, {"tex": "speckle", "emission": color, "energy": energy, "roughness": 0.45})


func _part(parent: Node, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := PixelArt.add_mesh(parent, mesh, mat, pos, rot, scl)
	mi.set_meta("base_mat", mat)
	_flash_parts.append(mi)
	return mi


func _glow_quad(parent: Node, nm: String, size: float, pos: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	q.name = nm
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.material = mat
	q.mesh = qm
	q.position = pos
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(q)
	return q


func _billboard_glow(parent: Node, pos: Vector3, color: Color, size: float, billboard: bool = true) -> MeshInstance3D:
	var mat := PixelArt.glow_material("glow_soft", color, {"vertex_color": false, "billboard": billboard, "mipmaps": false})
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Glow"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	parent.add_child(mi)
	return mi


## Tapered cylinder between two 3D points (arms, limbs).
func _limb(parent: Node, a: Vector3, b: Vector3, r_a: float, r_b: float, mat: Material, radial: int = 6) -> MeshInstance3D:
	var d: Vector3 = b - a
	var ln: float = d.length()
	if ln < 0.0001:
		return null
	var mi := _part(parent, PixelArt.cylinder(r_b, r_a, ln, radial), mat, (a + b) * 0.5)
	var dir: Vector3 = d / ln
	var up := Vector3.UP
	var axis: Vector3 = up.cross(dir)
	if axis.length() > 0.00001:
		mi.quaternion = Quaternion(axis.normalized(), acos(clampf(up.dot(dir), -1.0, 1.0)))
	elif up.dot(dir) < 0.0:
		mi.rotation_degrees = Vector3(180, 0, 0)
	return mi


## Tapered hair / ribbon strand helper (wide at +Y top, narrow at -Y tip).
func _strand(parent: Node, top_r: float, bottom_r: float, length: float, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, radial: int = 5, nm: String = "") -> MeshInstance3D:
	var mi := _part(parent, PixelArt.cylinder(top_r, bottom_r, length, radial), mat, pos)
	mi.rotation_degrees = rot_deg
	if nm != "":
		mi.name = nm
	return mi


## Thin 2D bone (in the local XY plane) used for wing fingers.
func _bone2d(parent: Node, a: Vector2, b: Vector2, radius: float, mat: Material, z: float) -> MeshInstance3D:
	var d: Vector2 = b - a
	var ln: float = d.length()
	var mi := _part(parent, PixelArt.cylinder(radius * 0.82, radius, ln, 5), mat, Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, z))
	mi.rotation_degrees = Vector3(0, 0, rad_to_deg(atan2(-d.x, d.y)))
	mi.name = "Bone"
	return mi


## Extrudes a 2D polygon (XY) into a thin prism with flat normals + tiled UVs.
## Used for the original bat-wing membranes (concave polygons triangulated at runtime).
func _poly_prism(points: PackedVector2Array, thickness: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = points.size()
	var area2: float = 0.0
	var min_x: float = points[0].x
	var min_y: float = points[0].y
	for i in n:
		var p: Vector2 = points[i]
		var q: Vector2 = points[(i + 1) % n]
		area2 += p.x * q.y - q.x * p.y
		min_x = minf(min_x, p.x)
		min_y = minf(min_y, p.y)
	var half: float = thickness * 0.5
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(points)
	if tris.is_empty():
		for i in range(1, n - 1):
			tris.append(0)
			tris.append(i)
			tris.append(i + 1)
	for ti in range(0, tris.size(), 3):
		var a: Vector2 = points[tris[ti]]
		var b: Vector2 = points[tris[ti + 1]]
		var c: Vector2 = points[tris[ti + 2]]
		# front (+Z) face
		st.set_normal(Vector3(0, 0, 1))
		for v in [a, b, c]:
			st.set_uv((v - Vector2(min_x, min_y)) * 1.7)
			st.add_vertex(Vector3(v.x, v.y, half))
		# back (-Z) face
		st.set_normal(Vector3(0, 0, -1))
		for v in [a, c, b]:
			st.set_uv((v - Vector2(min_x, min_y)) * 1.7)
			st.add_vertex(Vector3(v.x, v.y, -half))
	# side walls so the membrane keeps its thickness from every angle
	for i in n:
		var a2: Vector2 = points[i]
		var b2: Vector2 = points[(i + 1) % n]
		var e: Vector2 = b2 - a2
		var el: float = e.length()
		if el < 0.00001:
			continue
		var n2: Vector2 = Vector2(e.y, -e.x) / el if area2 > 0.0 else Vector2(-e.y, e.x) / el
		var nrm := Vector3(n2.x, n2.y, 0.0)
		st.set_normal(nrm)
		st.set_uv(Vector2(0, 0))
		st.add_vertex(Vector3(a2.x, a2.y, half))
		st.set_uv(Vector2(el * 1.7, 0))
		st.add_vertex(Vector3(b2.x, b2.y, half))
		st.set_uv(Vector2(el * 1.7, thickness * 1.7))
		st.add_vertex(Vector3(b2.x, b2.y, -half))
		st.set_uv(Vector2(0, 0))
		st.add_vertex(Vector3(a2.x, a2.y, half))
		st.set_uv(Vector2(el * 1.7, thickness * 1.7))
		st.add_vertex(Vector3(b2.x, b2.y, -half))
		st.set_uv(Vector2(0, thickness * 1.7))
		st.add_vertex(Vector3(a2.x, a2.y, -half))
	return st.commit()


func _mirror_pts(points: PackedVector2Array, side: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(Vector2(p.x * side, p.y))
	return out


## One curved purple horn (mirrored by side = -1 / +1) built from three tapering segments.
func _add_horn(parent: Node3D, side: float, mat_base: StandardMaterial3D, mat_mid: StandardMaterial3D, mat_tip: StandardMaterial3D) -> Node3D:
	var grp := Node3D.new()
	grp.name = "HornR" if side > 0.0 else "HornL"
	parent.add_child(grp)
	var pos := Vector3(0.22 * side, 2.40, 0.03)
	var angles: Array = [18.0, 42.0, 68.0]
	var lens: Array = [0.24, 0.20, 0.22]
	var radii: Array = [0.115, 0.085, 0.055, 0.0]
	var mats: Array[StandardMaterial3D] = [mat_base, mat_mid, mat_tip]
	var part_names: Array = ["Base", "Mid", "Tip"]
	for i in 3:
		var ang: float = float(angles[i])
		var rad: float = deg_to_rad(ang)
		var dir := Vector3(side * sin(rad), cos(rad), 0.0)
		var ln: float = float(lens[i])
		var center: Vector3 = pos + dir * (ln * 0.5)
		var mi: MeshInstance3D
		if i == 2:
			mi = _part(grp, PixelArt.cone(float(radii[i]), ln, 6), mats[i], center)
		else:
			mi = _part(grp, PixelArt.cylinder(float(radii[i + 1]), float(radii[i]), ln, 6), mats[i], center)
		mi.rotation_degrees = Vector3(0, 0, -side * ang)
		mi.name = str(part_names[i])
		pos += dir * ln
	return grp


## One bat wing pivot (local +X outward for right wing, mirrored by side) with an
## extruded dark membrane, lighter inner membrane, arm/finger bones, wrist gem and claw.
func _add_wing(
	parent: Node3D,
	side: float,
	membrane_mat: StandardMaterial3D,
	inner_mat: StandardMaterial3D,
	bone_mat: StandardMaterial3D,
	claw_mat: StandardMaterial3D,
	gem_mat: StandardMaterial3D
) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "WingR" if side > 0.0 else "WingL"
	pivot.position = Vector3(0.22 * side, 1.72, 0.26)
	pivot.scale = Vector3.ONE * 1.16
	parent.add_child(pivot)
	var right_pts := PackedVector2Array([
		Vector2(0.00, 0.08), Vector2(0.18, 0.32), Vector2(0.46, 0.44), Vector2(0.86, 0.40),
		Vector2(0.68, 0.14), Vector2(0.76, -0.12), Vector2(0.52, -0.02), Vector2(0.46, -0.30),
		Vector2(0.28, -0.10), Vector2(0.10, -0.20),
	])
	var center := Vector2(0.42, 0.14)
	var inner_right := PackedVector2Array()
	for p in right_pts:
		inner_right.append(center + (p - center) * 0.72)
	var membrane := _part(pivot, _poly_prism(_mirror_pts(right_pts, side), 0.06), membrane_mat, Vector3.ZERO)
	membrane.name = "Membrane"
	var inner := _part(pivot, _poly_prism(_mirror_pts(inner_right, side), 0.03), inner_mat, Vector3(0, 0, 0.05))
	inner.name = "Inner"
	# arm ridge + finger bones fan out from the wrist
	var arm := [
		[Vector2(0.00, 0.08), Vector2(0.18, 0.32), 0.036],
		[Vector2(0.18, 0.32), Vector2(0.46, 0.44), 0.034],
		[Vector2(0.46, 0.44), Vector2(0.86, 0.40), 0.030],
	]
	for seg in arm:
		_bone2d(pivot, Vector2(seg[0].x * side, seg[0].y), Vector2(seg[1].x * side, seg[1].y), float(seg[2]), bone_mat, 0.078)
	var fingers := [
		[Vector2(0.46, 0.44), Vector2(0.76, -0.12)],
		[Vector2(0.46, 0.44), Vector2(0.46, -0.30)],
		[Vector2(0.46, 0.44), Vector2(0.10, -0.20)],
	]
	for seg in fingers:
		_bone2d(pivot, Vector2(seg[0].x * side, seg[0].y), Vector2(seg[1].x * side, seg[1].y), 0.022, bone_mat, 0.072)
	var wrist := _part(pivot, PixelArt.sphere(0.062, 6, 3), gem_mat, Vector3(0.46 * side, 0.44, 0.085))
	wrist.name = "Wrist"
	var claw := _part(pivot, PixelArt.cone(0.05, 0.18, 5), claw_mat, Vector3(0.41 * side, 0.55, 0.075))
	claw.rotation_degrees = Vector3(0, 0, -side * 32.0)
	claw.name = "Claw"
	return pivot


func _build_model() -> void:
	_flash_mat = PixelArt.material(Color(1, 1, 0.95), {"unshaded": true})
	# blob shadow + catch ring live on the ground (not on the bobbing facing rig)
	PixelArt.shadow_quad(self, 2.9 * PLAYER_VISUAL_SCALE, 0.022, 0.7)
	_catch_mat = PixelArt.glow_material("ring", Color(TEAL.r, TEAL.g, TEAL.b, 0.5), {"vertex_color": false, "priority": 1})
	_catch_ring = PixelArt.add_mesh(self, PixelArt.quad_plane(2.0, 2.0), _catch_mat, Vector3(0, 0.048, 0), Vector3.ZERO, Vector3.ONE, "CatchRing")
	_catch_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# FacingRoot owns only yaw (faces aim direction); ModelPivot keeps bob/lean/scale/cast.
	_facing_root = Node3D.new()
	_facing_root.name = "FacingRoot"
	add_child(_facing_root)
	_pivot = Node3D.new()
	_pivot.name = "ModelPivot"
	_pivot.scale = Vector3.ONE * BASE_PIVOT_SCALE
	_facing_root.add_child(_pivot)

	_legacy_group = Node3D.new()
	_legacy_group.name = "OrbwardenModel"
	_pivot.add_child(_legacy_group)
	_vesper_group = Node3D.new()
	_vesper_group.name = "VesperModel"
	_pivot.add_child(_vesper_group)

	_build_legacy_model(_legacy_group)
	_build_vesper_model(_vesper_group)
	_build_vesper3d_model()
	_build_lights()
	_build_cutout_visual()
	if rig25d_enabled:
		_build_rig25d_visual()
	_apply_model(MODEL_VESPER)


## Original Phase 1-5 lantern warden kept intact for Rapidist / Piercer.
func _build_legacy_model(parent: Node3D) -> void:
	var teal := _m(Color("#176c7d"))
	var teal_d := _m(Color("#0f495b"))
	var teal_l := _m(Color("#26949c"))
	var navy := _m(Color("#1c2745"))
	var gold := _m(Color("#d19638"), {"metallic": 0.35, "roughness": 0.55})
	var gold_d := _m(Color("#8e5c24"), {"metallic": 0.25, "roughness": 0.6})
	var gold_hi := _glow(Color("#ffcf66"), 0.9)
	var teal_glow := _glow(Color("#48d6ca"), 1.0)
	var teal_glow_hi := _glow(Color("#c9fbf6"), 1.5)
	var amber_glow := _glow(Color("#ffb23e"), 1.9)
	var wood := _m(Color("#282745"), {"roughness": 0.7})

	# boots
	_part(parent, PixelArt.box(Vector3(0.24, 0.2, 0.38)), navy, Vector3(-0.23, 0.11, 0.06))
	_part(parent, PixelArt.box(Vector3(0.24, 0.2, 0.38)), navy, Vector3(0.23, 0.11, 0.06))
	_part(parent, PixelArt.box(Vector3(0.24, 0.08, 0.1)), gold, Vector3(-0.23, 0.14, 0.24))
	_part(parent, PixelArt.box(Vector3(0.24, 0.08, 0.1)), gold, Vector3(0.23, 0.14, 0.24))

	# flared robe / cape (tapered hexagonal silhouette)
	_part(parent, PixelArt.cylinder(0.35, 0.70, 1.14, 7), teal, Vector3(0, 0.76, 0), Vector3.ZERO, Vector3(1, 1, 0.86))
	_part(parent, PixelArt.cylinder(0.70, 0.76, 0.15, 7), teal_d, Vector3(0, 0.185, 0), Vector3.ZERO, Vector3(1, 1, 0.86))
	# bright cape stripe + original diamond sigil on the back
	_part(parent, PixelArt.box(Vector3(0.11, 0.26, 0.06)), teal_l, Vector3(0, 0.42, 0.56), Vector3(-8, 0, 0))
	_part(parent, PixelArt.box(Vector3(0.34, 0.34, 0.055)), gold, Vector3(0, 0.88, 0.49), Vector3(-6, 0, 45))
	_part(parent, PixelArt.box(Vector3(0.19, 0.19, 0.065)), teal_d, Vector3(0, 0.88, 0.505), Vector3(-6, 0, 45))
	_part(parent, PixelArt.box(Vector3(0.09, 0.09, 0.075)), gold_hi, Vector3(0, 0.88, 0.52), Vector3(-6, 0, 45))
	# waist sash + two fluttering tails
	_part(parent, PixelArt.cylinder(0.40, 0.45, 0.15, 7), gold, Vector3(0, 1.19, 0), Vector3.ZERO, Vector3(1, 1, 0.88))
	_part(parent, PixelArt.box(Vector3(0.16, 0.5, 0.055)), _m(Color("#e8ab43")), Vector3(0.11, 0.95, 0.52), Vector3(8, 0, -7))
	_part(parent, PixelArt.box(Vector3(0.12, 0.34, 0.055)), gold, Vector3(-0.12, 1.0, 0.51), Vector3(8, 0, 9))

	# shoulders
	_part(parent, PixelArt.sphere(0.27, 7, 3), gold, Vector3(-0.52, 1.38, 0.0), Vector3.ZERO, Vector3(1.16, 0.78, 1.04))
	_part(parent, PixelArt.sphere(0.27, 7, 3), gold, Vector3(0.52, 1.38, 0.0), Vector3.ZERO, Vector3(1.16, 0.78, 1.04))
	_part(parent, PixelArt.sphere(0.15, 6, 2), gold_hi, Vector3(-0.56, 1.49, 0.03), Vector3.ZERO, Vector3(1.0, 0.55, 0.95))
	_part(parent, PixelArt.sphere(0.15, 6, 2), gold_hi, Vector3(0.56, 1.49, 0.03), Vector3.ZERO, Vector3(1.0, 0.55, 0.95))

	# arms
	_part(parent, PixelArt.cylinder(0.13, 0.16, 0.58, 6), teal_d, Vector3(0.55, 1.05, 0.04), Vector3(0, 0, -7))
	_part(parent, PixelArt.cylinder(0.13, 0.16, 0.58, 6), teal_d, Vector3(-0.55, 1.05, 0.06), Vector3(0, 0, 8))
	_part(parent, PixelArt.sphere(0.16, 6, 2), navy, Vector3(0.59, 0.75, 0.08))
	_part(parent, PixelArt.sphere(0.17, 6, 2), gold, Vector3(-0.66, 1.15, 0.14))

	# hood + head + collar
	_part(parent, PixelArt.sphere(0.36, 7, 4), teal_l, Vector3(0, 1.72, 0.0), Vector3.ZERO, Vector3(1.0, 0.98, 0.96))
	_part(parent, PixelArt.cone(0.24, 0.5, 5), teal_d, Vector3(0, 1.95, 0.25), Vector3(42, 0, 0))
	_part(parent, PixelArt.torus(0.33, 0.48, 10, 4), gold, Vector3(0, 1.47, 0.0), Vector3.ZERO, Vector3(1.0, 0.85, 0.9))
	# hood back highlight patch
	_part(parent, PixelArt.box(Vector3(0.2, 0.07, 0.06)), teal_glow, Vector3(0, 1.8, 0.33), Vector3(-25, 0, 0))

	# back lantern (warm amber glow)
	_part(parent, PixelArt.box(Vector3(0.08, 0.2, 0.08)), wood, Vector3(0, 1.26, 0.4))
	_part(parent, PixelArt.box(Vector3(0.3, 0.38, 0.22)), gold_d, Vector3(0, 1.02, 0.55))
	_part(parent, PixelArt.box(Vector3(0.17, 0.24, 0.08)), amber_glow, Vector3(0, 1.02, 0.675))
	_part(parent, PixelArt.box(Vector3(0.36, 0.08, 0.26)), gold, Vector3(0, 1.24, 0.55))
	_part(parent, PixelArt.box(Vector3(0.34, 0.07, 0.25)), gold_d, Vector3(0, 0.81, 0.55))
	_lantern_glow_mat = PixelArt.glow_material("glow_soft", Color(1.0, 0.67, 0.25, 0.32), {"vertex_color": false, "mipmaps": false, "billboard": true})
	_glow_quad(parent, "LanternGlow", 1.05, Vector3(0, 1.02, 0.73), _lantern_glow_mat)

	# staff with a faceted teal lantern crystal
	_part(parent, PixelArt.box(Vector3(0.07, 2.64, 0.07)), wood, Vector3(-0.68, 1.32, 0.15))
	_part(parent, PixelArt.cylinder(0.08, 0.08, 0.1, 6), gold, Vector3(-0.68, 0.3, 0.15))
	_part(parent, PixelArt.cylinder(0.085, 0.085, 0.1, 6), gold, Vector3(-0.68, 2.18, 0.15))
	_part(parent, PixelArt.torus(0.21, 0.32, 10, 4), gold, Vector3(-0.68, 2.45, 0.15), Vector3(90, 0, 0))
	_part(parent, PixelArt.cone(0.23, 0.34, 5), teal_glow, Vector3(-0.68, 2.94, 0.15))
	_part(parent, PixelArt.cone(0.23, 0.28, 5), teal_glow, Vector3(-0.68, 2.63, 0.15), Vector3(180, 0, 0))
	_legacy_orb = _part(parent, PixelArt.sphere(0.16, 6, 3), teal_glow_hi, Vector3(-0.68, 2.78, 0.15))
	_legacy_orb.name = "StaffOrb"
	_staff_glow_mat = PixelArt.glow_material("glow_soft", Color(0.42, 0.96, 0.9, 0.28), {"vertex_color": false, "mipmaps": false, "billboard": true})
	_glow_quad(parent, "StaffGlow", 1.25, Vector3(-0.68, 2.78, 0.18), _staff_glow_mat)


## VESPER: original low-poly chibi demon girl, built with local forward = -Z.
func _build_vesper_model(parent: Node3D) -> void:
	# palette (deep violet blacks, glowing purple accents, pale self-lit skin)
	var hair := _m(Color("#191521"), {"roughness": 0.76})
	var hair_d := _m(Color("#100d18"), {"roughness": 0.72})
	var hair_hi := _m(Color("#2a2340"), {"roughness": 0.64})
	var violet := _glow(Color("#7a49d8"), 0.52)
	var violet_d := _m(Color("#57389a"), {"roughness": 0.66})
	var horn_base := _m(Color("#4a2694"), {"roughness": 0.5})
	var horn_mid := _glow(Color("#7a3fe0"), 0.5)
	var horn_tip := _glow(Color("#c77dff"), 1.2)
	var skin := _m(Color("#fbe2d8"), {"roughness": 0.82, "emission": Color("#d9a99e"), "energy": 0.38})
	var lip := _m(Color("#b45a86"), {"roughness": 0.7})
	var dress := _m(Color("#55358f"), {"roughness": 0.8, "emission": Color("#2a1652"), "energy": 0.38})
	var dress_d := _m(Color("#2f1e50"), {"roughness": 0.82, "emission": Color("#1a0f33"), "energy": 0.3})
	var dress_l := _m(Color("#7350b3"), {"roughness": 0.74, "emission": Color("#34205e"), "energy": 0.34})
	var trim := _m(Color("#a97bf0"), {"roughness": 0.58, "emission": Color("#5a35a8"), "energy": 0.5})
	var trim_glow := _glow(Color("#d9a6ff"), 1.05)
	var black := _m(Color("#100d18"), {"roughness": 0.68})
	var black_l := _m(Color("#231d36"), {"roughness": 0.62})
	var metal := _m(Color("#342b54"), {"metallic": 0.45, "roughness": 0.4, "emission": Color("#2a1b55"), "energy": 0.45})
	var eye_dark := _m(Color("#2a1740"), {"roughness": 0.4})
	var eye_glow := _glow(Color("#d27bff"), 1.0)
	var wing_mat := _m(Color("#452a75"), {"emission": Color("#2c1755"), "energy": 0.65, "roughness": 0.72, "double_sided": true})
	var wing_in_mat := _m(Color("#6d45ae"), {"emission": Color("#452380"), "energy": 0.65, "roughness": 0.66, "double_sided": true})
	var wing_bone := _m(Color("#1a1428"), {"roughness": 0.55})
	var orb_glow := _glow(Color("#efc4ff"), 2.0)
	var orb_crystal := _glow(Color("#b05cff"), 1.25)

	# ------------------------------------------------------------------ legs
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		var sx: float = 0.185 * side
		var tag: String = "R" if side > 0.0 else "L"
		_part(parent, PixelArt.box(Vector3(0.23, 0.20, 0.33)), black, Vector3(sx, 0.10, 0.03)).name = "Boot" + tag
		_part(parent, PixelArt.box(Vector3(0.24, 0.13, 0.20)), black_l, Vector3(sx, 0.065, -0.12)).name = "BootToe" + tag
		_part(parent, PixelArt.box(Vector3(0.245, 0.042, 0.34)), trim, Vector3(sx, 0.195, 0.03)).name = "BootCuff" + tag
		_part(parent, PixelArt.box(Vector3(0.06, 0.10, 0.03)), trim, Vector3(sx, 0.12, 0.20))
		_part(parent, PixelArt.cylinder(0.108, 0.092, 0.36, 6), black_l, Vector3(sx, 0.395, 0.02)).name = "Stocking" + tag
		_part(parent, PixelArt.cylinder(0.118, 0.118, 0.045, 6), trim, Vector3(sx, 0.578, 0.02)).name = "StockingBand" + tag
		_part(parent, PixelArt.box(Vector3(0.075, 0.06, 0.03)), black, Vector3(sx + 0.10 * side, 0.56, 0.02), Vector3(0, 0, side * 18.0))
		_part(parent, PixelArt.cylinder(0.115, 0.115, 0.17, 6), skin, Vector3(sx, 0.665, 0.02))

	# ------------------------------------------------------------------ gothic dress / skirt
	_part(parent, PixelArt.cylinder(0.27, 0.62, 0.66, 9), dress, Vector3(0, 1.02, 0.0), Vector3.ZERO, Vector3(1, 1, 0.88)).name = "Skirt"
	_part(parent, PixelArt.cylinder(0.44, 0.68, 0.26, 9), dress_d, Vector3(0, 0.80, 0.0), Vector3.ZERO, Vector3(1, 1, 0.88)).name = "Underskirt"
	_part(parent, PixelArt.torus(0.56, 0.71, 12, 4), trim, Vector3(0, 0.695, 0.0), Vector3.ZERO, Vector3(1.0, 0.36, 0.88)).name = "HemFrill"
	var panel := _part(parent, PixelArt.box(Vector3(0.26, 0.62, 0.05)), dress_l, Vector3(0, 1.02, 0.43), Vector3(-25, 0, 0))
	panel.name = "SkirtPanel"
	_part(panel, PixelArt.box(Vector3(0.03, 0.54, 0.025)), trim, Vector3(-0.085, 0.0, 0.04))
	_part(panel, PixelArt.box(Vector3(0.03, 0.54, 0.025)), trim, Vector3(0.085, 0.0, 0.04))
	var sigil := _part(panel, PixelArt.box(Vector3(0.105, 0.105, 0.03)), trim_glow, Vector3(0, -0.16, 0.05), Vector3(0, 0, 45))
	sigil.name = "SkirtSigil"

	# corset + back lacing
	_part(parent, PixelArt.cylinder(0.24, 0.285, 0.30, 8), black, Vector3(0, 1.44, 0.0), Vector3.ZERO, Vector3(1, 1, 0.86)).name = "Corset"
	for i in 2:
		var ly: float = 1.385 + float(i) * 0.11
		var lz: float = 0.240 - float(i) * 0.010
		_part(parent, PixelArt.box(Vector3(0.022, 0.135, 0.02)), trim, Vector3(0, ly, lz), Vector3(0, 0, 42)).name = "Lace"
		_part(parent, PixelArt.box(Vector3(0.022, 0.135, 0.02)), trim, Vector3(0, ly, lz + 0.004), Vector3(0, 0, -42)).name = "Lace"
	_part(parent, PixelArt.cylinder(0.252, 0.252, 0.032, 8), trim, Vector3(0, 1.578, 0.0), Vector3.ZERO, Vector3(1, 1, 0.86)).name = "WaistBand"

	# bodice, bare shoulders / neckline, neck + choker
	_part(parent, PixelArt.cylinder(0.30, 0.25, 0.22, 8), dress, Vector3(0, 1.69, 0.0), Vector3.ZERO, Vector3(1, 1, 0.82)).name = "Bodice"
	_part(parent, PixelArt.sphere(0.22, 7, 3), skin, Vector3(0, 1.815, 0.0), Vector3.ZERO, Vector3(1.15, 0.55, 0.82)).name = "ShouldersSkin"
	_part(parent, PixelArt.torus(0.21, 0.30, 10, 4), black, Vector3(0, 1.80, 0.0), Vector3.ZERO, Vector3(1.06, 0.45, 0.82)).name = "Neckline"
	# front bodice placket + small ribbon bow (visible when turning in profile)
	_part(parent, PixelArt.box(Vector3(0.14, 0.24, 0.03)), black, Vector3(0, 1.67, -0.262)).name = "BodicePlacket"
	_part(parent, PixelArt.sphere(0.055, 5, 2), black_l, Vector3(-0.075, 1.745, -0.275), Vector3(0, 0, 14), Vector3(1.3, 0.65, 0.4))
	_part(parent, PixelArt.sphere(0.055, 5, 2), black_l, Vector3(0.075, 1.745, -0.275), Vector3(0, 0, -14), Vector3(1.3, 0.65, 0.4))
	_part(parent, PixelArt.box(Vector3(0.05, 0.05, 0.035)), black, Vector3(0, 1.745, -0.30))
	_part(parent, PixelArt.box(Vector3(0.035, 0.035, 0.025)), trim_glow, Vector3(0, 1.745, -0.325), Vector3(0, 0, 45))
	_part(parent, PixelArt.cylinder(0.085, 0.105, 0.18, 6), skin, Vector3(0, 1.90, 0.0)).name = "Neck"
	_part(parent, PixelArt.torus(0.092, 0.135, 8, 4), black, Vector3(0, 1.875, 0.0), Vector3.ZERO, Vector3(1.0, 0.62, 0.94)).name = "Choker"
	_part(parent, PixelArt.sphere(0.036, 5, 2), trim_glow, Vector3(0, 1.875, 0.128)).name = "ChokerGem"

	# ------------------------------------------------------------------ arms
	# puffed off-shoulder sleeves
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		_part(parent, PixelArt.sphere(0.17, 6, 3), dress, Vector3(0.385 * side, 1.735, 0.01), Vector3.ZERO, Vector3(1.12, 0.86, 1.02))
		_part(parent, PixelArt.sphere(0.10, 6, 2), dress_l, Vector3(0.42 * side, 1.775, 0.06), Vector3.ZERO, Vector3(1.15, 0.62, 0.85))
	# right arm holds the staff
	_limb(parent, Vector3(0.40, 1.70, 0.0), Vector3(0.60, 1.55, -0.03), 0.086, 0.076, skin)
	_limb(parent, Vector3(0.60, 1.55, -0.03), Vector3(0.72, 1.64, -0.08), 0.068, 0.060, skin)
	_limb(parent, Vector3(0.612, 1.556, -0.034), Vector3(0.675, 1.605, -0.06), 0.098, 0.086, black_l)
	_part(parent, PixelArt.torus(0.072, 0.10, 8, 4), trim, Vector3(0.612, 1.556, -0.034), Vector3(0, 0, 130)).name = "CuffTrimR"
	_part(parent, PixelArt.sphere(0.10, 6, 3), black, Vector3(0.752, 1.66, -0.095), Vector3.ZERO, Vector3(1.0, 0.9, 1.0)).name = "GloveR"
	# left arm relaxed
	_limb(parent, Vector3(-0.40, 1.70, 0.0), Vector3(-0.55, 1.45, -0.01), 0.086, 0.076, skin)
	_limb(parent, Vector3(-0.55, 1.45, -0.01), Vector3(-0.635, 1.17, -0.05), 0.066, 0.056, skin)
	_limb(parent, Vector3(-0.556, 1.442, -0.012), Vector3(-0.606, 1.30, -0.03), 0.094, 0.082, black_l)
	_part(parent, PixelArt.torus(0.07, 0.098, 8, 4), trim, Vector3(-0.556, 1.442, -0.012), Vector3(0, 0, 19)).name = "CuffTrimL"
	_part(parent, PixelArt.sphere(0.09, 6, 3), black, Vector3(-0.645, 1.145, -0.05), Vector3.ZERO, Vector3(1.0, 0.9, 1.0)).name = "GloveL"

	# ------------------------------------------------------------------ head + face
	_part(parent, PixelArt.sphere(0.39, 9, 5), skin, Vector3(0, 2.13, -0.03), Vector3.ZERO, Vector3(1.0, 0.97, 0.95)).name = "Head"
	for side_v in [-1.0, 1.0]:
		var side: float = float(side_v)
		_part(parent, PixelArt.sphere(0.068, 6, 3), eye_dark, Vector3(0.145 * side, 2.11, -0.365), Vector3.ZERO, Vector3(0.82, 1.18, 0.38))
		_part(parent, PixelArt.sphere(0.026, 5, 2), eye_glow, Vector3(0.135 * side, 2.14, -0.398))
	_part(parent, PixelArt.box(Vector3(0.05, 0.02, 0.02)), lip, Vector3(0, 2.00, -0.392)).name = "Mouth"

	# ------------------------------------------------------------------ horns
	_add_horn(parent, 1.0, horn_base, horn_mid, horn_tip)
	_add_horn(parent, -1.0, horn_base, horn_mid, horn_tip)

	# ------------------------------------------------------------------ bat wings
	_wing_r = _add_wing(parent, 1.0, wing_mat, wing_in_mat, wing_bone, horn_tip, trim_glow)
	_wing_l = _add_wing(parent, -1.0, wing_mat, wing_in_mat, wing_bone, horn_tip, trim_glow)
	_wing_r.rotation_degrees = Vector3(32, 0, 8)
	_wing_l.rotation_degrees = Vector3(32, 0, -8)

	# ------------------------------------------------------------------ long black-violet hair (sways as one group)
	_hair_pivot = Node3D.new()
	_hair_pivot.name = "HairPivot"
	_hair_pivot.position = Vector3(0, 2.06, 0.10)
	parent.add_child(_hair_pivot)
	var hp: Node3D = _hair_pivot
	# full hair cap + back volume + long cape (hair reaches the hem, boots stay readable)
	_part(hp, PixelArt.sphere(0.48, 9, 5), hair, Vector3(0, 0.10, 0.09), Vector3.ZERO, Vector3(1.03, 1.0, 0.90)).name = "HairCap"
	_part(hp, PixelArt.sphere(0.45, 8, 4), hair_d, Vector3(0, -0.16, 0.14), Vector3.ZERO, Vector3(1.03, 0.82, 0.62)).name = "HairVolume"
	_part(hp, PixelArt.sphere(0.45, 9, 5), hair, Vector3(0, -0.62, 0.14), Vector3.ZERO, Vector3(1.12, 1.42, 0.46)).name = "HairCape"
	# bold tapered back locks with pointed tips and a slight outward flick
	_strand(hp, 0.20, 0.025, 1.42, hair, Vector3(-0.10, -0.72, 0.32), Vector3(-5, 0, 4), 6, "HairLockA")
	_strand(hp, 0.18, 0.02, 1.34, hair_hi, Vector3(0.17, -0.68, 0.34), Vector3(-4, 0, -5), 6, "HairLockB")
	_strand(hp, 0.16, 0.02, 1.12, hair, Vector3(0.39, -0.58, 0.25), Vector3(-3, 0, -9), 6, "HairLockC")
	_strand(hp, 0.16, 0.02, 1.16, hair, Vector3(-0.39, -0.60, 0.24), Vector3(-3, 0, 8), 6, "HairLockD")
	_strand(hp, 0.13, 0.02, 1.0, hair_d, Vector3(0.03, -0.58, 0.29), Vector3(-4, 0, 1), 6, "HairLockE")
	# violet streaks on the back locks (short tapered brush strokes, not straight bars)
	_strand(hp, 0.04, 0.008, 0.82, violet, Vector3(0.26, -0.62, 0.455), Vector3(-4, 0, -6), 5, "HairHighlightA")
	_strand(hp, 0.035, 0.008, 0.70, violet, Vector3(-0.20, -0.60, 0.445), Vector3(-4, 0, 5), 5, "HairHighlightB")
	_strand(hp, 0.03, 0.008, 0.62, violet, Vector3(-0.44, -0.50, 0.36), Vector3(-3, 0, 9), 5, "HairHighlightC")
	_strand(hp, 0.028, 0.008, 0.58, violet, Vector3(0.45, -0.49, 0.355), Vector3(-3, 0, -9), 5, "HairHighlightD")
	# violet sheen brushed across the crown (reads from the top-down camera)
	_part(hp, PixelArt.sphere(0.07, 6, 2), violet, Vector3(0.15, 0.42, 0.45), Vector3(-34, 0, -22), Vector3(2.1, 0.42, 0.85)).name = "HairSheenR"
	_part(hp, PixelArt.sphere(0.06, 6, 2), violet, Vector3(-0.13, 0.46, 0.41), Vector3(-30, 0, 18), Vector3(1.7, 0.38, 0.8)).name = "HairSheenL"
	_part(hp, PixelArt.sphere(0.05, 6, 2), violet_d, Vector3(0.02, 0.52, 0.33), Vector3(-26, 0, -4), Vector3(1.4, 0.36, 0.7)).name = "HairSheenTop"
	# side locks framing the face (set back from the cheeks so profile stays readable)
	_strand(hp, 0.115, 0.035, 0.95, hair, Vector3(0.47, -0.28, -0.08), Vector3(0, 0, 7), 5, "SideLockR")
	_strand(hp, 0.115, 0.035, 0.95, hair, Vector3(-0.47, -0.28, -0.08), Vector3(0, 0, -7), 5, "SideLockL")
	_strand(hp, 0.028, 0.008, 0.62, violet, Vector3(0.52, -0.25, -0.135), Vector3(0, 0, 7), 5, "SideLockHighlightR")
	_strand(hp, 0.028, 0.008, 0.62, violet, Vector3(-0.52, -0.25, -0.135), Vector3(0, 0, -7), 5, "SideLockHighlightL")
	# bangs + cheek locks (kept above the eyes)
	_part(hp, PixelArt.sphere(0.16, 6, 3), hair, Vector3(-0.20, 0.32, -0.37), Vector3(0, 0, 8), Vector3(0.95, 1.18, 0.56))
	_part(hp, PixelArt.sphere(0.18, 6, 3), hair, Vector3(0.0, 0.35, -0.39), Vector3.ZERO, Vector3(0.85, 1.18, 0.60))
	_part(hp, PixelArt.sphere(0.16, 6, 3), hair, Vector3(0.20, 0.32, -0.37), Vector3(0, 0, -8), Vector3(0.95, 1.18, 0.56))
	_part(hp, PixelArt.sphere(0.16, 6, 3), hair, Vector3(-0.37, -0.02, -0.25), Vector3.ZERO, Vector3(0.82, 1.35, 0.80))
	_part(hp, PixelArt.sphere(0.16, 6, 3), hair, Vector3(0.37, -0.02, -0.25), Vector3.ZERO, Vector3(0.82, 1.35, 0.80))
	_part(hp, PixelArt.sphere(0.09, 6, 2), violet_d, Vector3(0.20, 0.33, -0.415), Vector3(0, 0, -16), Vector3(0.30, 1.15, 0.36)).name = "FringeHighlight"

	# ------------------------------------------------------------------ back waist ribbon bow (sits over the hair, gothic trim)
	_ribbon_pivot = Node3D.new()
	_ribbon_pivot.name = "RibbonBow"
	_ribbon_pivot.position = Vector3(0, 1.46, 0.58)
	parent.add_child(_ribbon_pivot)
	var rb: Node3D = _ribbon_pivot
	_part(rb, PixelArt.sphere(0.13, 6, 3), black_l, Vector3(-0.20, 0.02, 0.01), Vector3(0, 0, 14), Vector3(1.4, 0.72, 0.44)).name = "BowLoopL"
	_part(rb, PixelArt.sphere(0.13, 6, 3), black_l, Vector3(0.20, 0.02, 0.01), Vector3(0, 0, -14), Vector3(1.4, 0.72, 0.44)).name = "BowLoopR"
	_part(rb, PixelArt.sphere(0.085, 6, 2), trim, Vector3(-0.20, 0.02, 0.05), Vector3(0, 0, 14), Vector3(1.08, 0.46, 0.28))
	_part(rb, PixelArt.sphere(0.085, 6, 2), trim, Vector3(0.20, 0.02, 0.05), Vector3(0, 0, -14), Vector3(1.08, 0.46, 0.28))
	_part(rb, PixelArt.box(Vector3(0.14, 0.125, 0.10)), black, Vector3(0, 0, 0.045)).name = "BowKnot"
	_part(rb, PixelArt.box(Vector3(0.075, 0.075, 0.035)), trim_glow, Vector3(0, 0, 0.105), Vector3(0, 0, 45)).name = "BowGem"
	_part(rb, PixelArt.box(Vector3(0.105, 0.44, 0.035)), black_l, Vector3(-0.085, -0.21, 0.03), Vector3(8, 0, 8)).name = "BowTailL"
	_part(rb, PixelArt.box(Vector3(0.105, 0.42, 0.035)), black_l, Vector3(0.085, -0.20, 0.03), Vector3(8, 0, -8)).name = "BowTailR"
	_part(rb, PixelArt.box(Vector3(0.11, 0.05, 0.04)), trim, Vector3(-0.115, -0.415, 0.0), Vector3(8, 0, 8)).name = "BowTailTipL"
	_part(rb, PixelArt.box(Vector3(0.11, 0.05, 0.04)), trim, Vector3(0.115, -0.395, 0.0), Vector3(8, 0, -8)).name = "BowTailTipR"

	# ------------------------------------------------------------------ black staff with violet crystal orb (right hand)
	var staff_x: float = 0.76
	var staff_z: float = -0.10
	_part(parent, PixelArt.cylinder(0.032, 0.044, 2.48, 6), black, Vector3(staff_x, 1.34, staff_z)).name = "StaffShaft"
	_part(parent, PixelArt.cone(0.055, 0.13, 5), metal, Vector3(staff_x, 0.065, staff_z), Vector3(180, 0, 0)).name = "StaffSpike"
	_part(parent, PixelArt.cylinder(0.056, 0.056, 0.05, 6), trim, Vector3(staff_x, 0.24, staff_z))
	_part(parent, PixelArt.cylinder(0.053, 0.053, 0.05, 6), trim, Vector3(staff_x, 0.95, staff_z))
	_part(parent, PixelArt.cylinder(0.051, 0.051, 0.05, 6), trim, Vector3(staff_x, 2.20, staff_z))
	# tiny ribbon under the staff head
	_part(parent, PixelArt.sphere(0.06, 5, 2), violet_d, Vector3(staff_x - 0.10, 2.29, staff_z), Vector3(0, 0, 18), Vector3(1.3, 0.7, 0.5))
	_part(parent, PixelArt.sphere(0.06, 5, 2), violet_d, Vector3(staff_x + 0.10, 2.29, staff_z), Vector3(0, 0, -18), Vector3(1.3, 0.7, 0.5))
	_part(parent, PixelArt.sphere(0.045, 5, 2), black, Vector3(staff_x, 2.29, staff_z + 0.01))
	var orb_pos := Vector3(staff_x, 2.86, staff_z)
	var ring := _part(parent, PixelArt.torus(0.19, 0.265, 10, 4), metal, orb_pos, Vector3(90, 0, 0))
	ring.name = "StaffRing"
	# crescent claws + finial around the orb
	var crescent_r := _part(parent, PixelArt.cone(0.065, 0.26, 5), horn_mid, Vector3(staff_x + 0.20, 3.06, staff_z))
	crescent_r.rotation_degrees = Vector3(0, 0, -35)
	crescent_r.name = "StaffCrescentR"
	var crescent_l := _part(parent, PixelArt.cone(0.065, 0.26, 5), horn_mid, Vector3(staff_x - 0.20, 3.06, staff_z))
	crescent_l.rotation_degrees = Vector3(0, 0, 35)
	crescent_l.name = "StaffCrescentL"
	_part(parent, PixelArt.cone(0.05, 0.16, 5), horn_tip, Vector3(staff_x, 3.13, staff_z)).name = "StaffFinial"
	_vesper_orb = _part(parent, PixelArt.sphere(0.19, 7, 4), orb_glow, orb_pos)
	_vesper_orb.name = "StaffOrb"
	_part(parent, PixelArt.cone(0.14, 0.19, 5), orb_crystal, Vector3(staff_x, 3.06, staff_z), Vector3.ZERO, Vector3.ONE).name = "OrbCrown"
	_part(parent, PixelArt.cone(0.14, 0.19, 5), orb_crystal, Vector3(staff_x, 2.66, staff_z), Vector3(180, 0, 0)).name = "OrbDrop"
	_glow_quad(parent, "StaffGlow", 1.95, orb_pos + Vector3(0, 0, 0.02), _staff_glow_mat)
	# violet lantern aura billboard (shares the legacy LanternGlow material slot)
	_glow_quad(parent, "LanternGlow", 1.75, Vector3(0, 1.42, 0.42), _lantern_glow_mat)


func _build_lights() -> void:
	# Both lights ride on the facing root so the staff / aura follow aim yaw.
	_lantern_light = OmniLight3D.new()
	_lantern_light.name = "LanternLight"
	_lantern_light.light_color = Color("#ffb347")
	_lantern_light.light_energy = 0.96
	_lantern_light.omni_range = 4.8
	_lantern_light.omni_attenuation = 1.5
	_lantern_light.shadow_enabled = false
	_lantern_light.position = Vector3(0, 1.1, 0.85) * PLAYER_VISUAL_SCALE
	_facing_root.add_child(_lantern_light)

	_staff_light = OmniLight3D.new()
	_staff_light.name = "StaffLight"
	_staff_light.light_color = TEAL
	_staff_light.light_energy = 0.58
	_staff_light.omni_range = 3.9
	_staff_light.omni_attenuation = 1.6
	_staff_light.shadow_enabled = false
	_staff_light.position = Vector3(-0.62, 2.65, 0.45) * PLAYER_VISUAL_SCALE
	_facing_root.add_child(_staff_light)


func _make_soft_shadow_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.42, 0.78, 1.0])
	grad.colors = PackedColorArray([
		Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.48), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.0),
	])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 64
	gt.height = 64
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.repeat = GradientTexture2D.REPEAT_NONE
	return gt


## Build the 512x512 transparent SubViewport cutout rig + billboard Sprite3D + soft ground shadow.
func _build_cutout_visual() -> void:
	_cutout_viewport = SubViewport.new()
	_cutout_viewport.name = "CutoutViewport"
	_cutout_viewport.size = CUTOUT_VIEW_SIZE
	_cutout_viewport.transparent_bg = true
	_cutout_viewport.disable_3d = true
	_cutout_viewport.gui_disable_input = true
	_cutout_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_cutout_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_cutout_viewport)
	_cutout_rig = CutoutRig.new()
	_cutout_rig.name = "DemonGirlCutoutRig"
	_cutout_viewport.add_child(_cutout_rig)

	_cutout_sprite = Sprite3D.new()
	_cutout_sprite.name = "CutoutSprite3D"
	_cutout_sprite.texture = _cutout_viewport.get_texture()
	_cutout_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_cutout_sprite.shaded = false
	_cutout_sprite.double_sided = true
	_cutout_sprite.centered = true
	_cutout_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_cutout_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cutout_sprite.pixel_size = CUTOUT_WORLD_HEIGHT / CUTOUT_CONTENT_HEIGHT_PX
	# Shift the 512x512 texture so the character's feet (view-space y=492, 236 px below centre) sit at the node origin.
	_cutout_sprite.offset = Vector2(0.0, CUTOUT_FEET_PX.y - CUTOUT_TEXTURE_CENTER_PX.y)
	_cutout_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cutout_sprite.visible = false
	add_child(_cutout_sprite)

	_cutout_shadow = MeshInstance3D.new()
	_cutout_shadow.name = "CutoutSoftShadow"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.35, 2.35) * PLAYER_VISUAL_SCALE
	_cutout_shadow.mesh = quad
	_cutout_shadow_mat = StandardMaterial3D.new()
	_cutout_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cutout_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cutout_shadow_mat.albedo_texture = _make_soft_shadow_texture()
	_cutout_shadow_mat.albedo_color = Color(0.015, 0.01, 0.035, 0.74)
	_cutout_shadow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cutout_shadow_mat.disable_receive_shadows = true
	_cutout_shadow_mat.disable_ambient_light = true
	_cutout_shadow.material_override = _cutout_shadow_mat
	_cutout_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cutout_shadow.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_cutout_shadow.position = Vector3(0.0, 0.038, 0.02)
	_cutout_shadow.visible = false
	add_child(_cutout_shadow)


## New true-3D VESPER (Blender-built GLB with skeleton + idle/run/cast/hit clips, cel + outline shaders).
func _build_vesper3d_model() -> void:
	_vesper3d_group = Node3D.new()
	_vesper3d_group.name = "Vesper3DModel"
	_vesper3d_group.visible = false
	_vesper3d_group.scale = Vector3.ONE * VESPER3D_SCALE
	_pivot.add_child(_vesper3d_group)
	_vesper3d = Vesper3DModel.new()
	_vesper3d.name = "Vesper3D"
	_vesper3d_group.add_child(_vesper3d)


func _is_cutout_showing() -> bool:
	return model_id == MODEL_VESPER and cutout_2d_enabled and alive


## Build the 2.5D Rigby2D flipbook/native rig viewport + billboard Sprite3D (lazy, on first enable).
func _build_rig25d_visual() -> void:
	if _rig25d_viewport != null:
		return
	_rig25d_viewport = SubViewport.new()
	_rig25d_viewport.name = "Rig25DViewport"
	_rig25d_viewport.size = CUTOUT_VIEW_SIZE
	_rig25d_viewport.transparent_bg = true
	_rig25d_viewport.disable_3d = true
	_rig25d_viewport.gui_disable_input = true
	_rig25d_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_rig25d_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_rig25d_viewport)
	var script = Rig25DWeb if OS.has_feature("web") else Rig25DRigby
	_rig25d_rig = script.new()
	_rig25d_rig.name = "VesperRig25D"
	_rig25d_viewport.add_child(_rig25d_rig)
	_rig25d_sprite = Sprite3D.new()
	_rig25d_sprite.name = "Rig25DSprite3D"
	_rig25d_sprite.texture = _rig25d_viewport.get_texture()
	_rig25d_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_rig25d_sprite.shaded = false
	_rig25d_sprite.double_sided = true
	_rig25d_sprite.centered = true
	_rig25d_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_rig25d_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_rig25d_sprite.pixel_size = CUTOUT_WORLD_HEIGHT / CUTOUT_CONTENT_HEIGHT_PX
	_rig25d_sprite.offset = Vector2(0.0, CUTOUT_FEET_PX.y - CUTOUT_TEXTURE_CENTER_PX.y)
	_rig25d_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rig25d_sprite.visible = false
	add_child(_rig25d_sprite)


func _is_rig25d_showing() -> bool:
	return model_id == MODEL_VESPER and cutout_2d_enabled and rig25d_enabled and alive and _rig25d_rig != null


## Enable/disable the 2.5D Rigby2D rig as the F6 2D alternate (enter_2d also switches to it now).
func set_rig25d_enabled(enabled: bool, enter_2d: bool = true) -> bool:
	rig25d_enabled = enabled
	if enabled:
		_build_rig25d_visual()
		if enter_2d:
			cutout_2d_enabled = true
	elif enter_2d:
		cutout_2d_enabled = false
	_apply_cutout_visibility()
	if _cutout_rig != null and bool(_cutout_rig.rig_ready):
		_cutout_rig.reset_state()
	if _rig25d_rig != null and bool(_rig25d_rig.rig_ready):
		_rig25d_rig.reset_state()
	if _vesper3d != null:
		_vesper3d.reset_state()
	_update_cutout_visual()
	_update_vesper3d_visual()
	return rig25d_enabled


func is_rig25d_enabled() -> bool:
	return rig25d_enabled


func get_rig25d_rig():
	return _rig25d_rig


func get_rig25d_sprite() -> Sprite3D:
	return _rig25d_sprite


func get_rig25d_viewport() -> SubViewport:
	return _rig25d_viewport


## Apply 2D-vs-3D visual state. The legacy 3D Vesper stays "visible" (so old 3D gates keep inspecting it)
## but is parked far below the arena while the 2D cutout is selected.
func _apply_cutout_visibility() -> void:
	var is_vesper: bool = model_id == MODEL_VESPER
	var show_cutout: bool = is_vesper and cutout_2d_enabled and alive and not rig25d_enabled
	var show_rig25d: bool = is_vesper and cutout_2d_enabled and alive and rig25d_enabled and _rig25d_rig != null
	var new3d_ready: bool = _vesper3d != null and bool(_vesper3d.model_ready)
	var show_new3d: bool = is_vesper and not cutout_2d_enabled and alive and new3d_ready
	var show_old3d: bool = is_vesper and not cutout_2d_enabled and alive and not new3d_ready
	if _cutout_sprite != null:
		_cutout_sprite.visible = show_cutout
	if _cutout_shadow != null:
		_cutout_shadow.visible = show_cutout or show_rig25d
	if _cutout_viewport != null:
		_cutout_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show_cutout else SubViewport.UPDATE_DISABLED
	if _rig25d_sprite != null:
		_rig25d_sprite.visible = show_rig25d
	if _rig25d_viewport != null:
		_rig25d_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show_rig25d else SubViewport.UPDATE_DISABLED
	if _vesper3d != null:
		_vesper3d.set_active(show_new3d)
	if _vesper3d_group != null:
		_vesper3d_group.visible = show_new3d
	if _vesper_group != null:
		# Legacy procedural 3D Vesper: kept in the tree as a fallback, parked far below the arena otherwise.
		_vesper_group.position = Vector3(0.0, 0.0 if show_old3d else -1000.0, 0.0)
	if _staff_light != null:
		_staff_light.visible = (not is_vesper) or show_old3d
	if _lantern_light != null:
		_lantern_light.visible = (not is_vesper) or show_old3d


func _vesper3d_showing() -> bool:
	return model_id == MODEL_VESPER and not cutout_2d_enabled and alive and _vesper3d != null and bool(_vesper3d.model_ready)


## Per-frame 2D rig update: aim pose weights, 0.08s crossfade, continuous aim residual, locomotion state.
func _update_cutout_visual() -> void:
	if model_id != MODEL_VESPER or not cutout_2d_enabled or not alive:
		return
	var aim_deg: float = rad_to_deg(atan2(aim_dir.x, -aim_dir.y))
	var playing: bool = combat != null and str(combat.state) == "playing"
	var moving: bool = playing and (moving_amount > 0.06 or auto_run_ratio > 0.1)
	if rig25d_enabled:
		if _rig25d_rig != null and bool(_rig25d_rig.rig_ready):
			_rig25d_rig.set_aim_deg(aim_deg)
			_rig25d_rig.set_motion(moving, auto_run_ratio if playing else 0.0)
		return
	if _cutout_rig == null or not bool(_cutout_rig.rig_ready):
		return
	_cutout_rig.set_aim_deg(aim_deg)
	_cutout_rig.set_motion(moving, auto_run_ratio if playing else 0.0)


## Per-frame 3D rig update: locomotion (idle / run speed) follows movement, never the aim angle.
func _update_vesper3d_visual() -> void:
	if _vesper3d == null or not bool(_vesper3d.model_ready):
		return
	if model_id != MODEL_VESPER or cutout_2d_enabled or not alive:
		return
	var playing: bool = combat != null and str(combat.state) == "playing"
	var moving: bool = playing and (moving_amount > 0.06 or auto_run_ratio > 0.1)
	_vesper3d.set_motion(moving, auto_run_ratio if playing else 0.0)


## F6: toggle between the new true-3D VESPER (default) and the 2D alternate (legacy v2 cutout, or the
## 2.5D Rigby2D rig when rig25d_enabled). Returns true when 2D is active.
func toggle_cutout_mode() -> bool:
	cutout_2d_enabled = not cutout_2d_enabled
	_apply_cutout_visibility()
	if _cutout_rig != null and bool(_cutout_rig.rig_ready):
		_cutout_rig.reset_state()
	if _rig25d_rig != null and bool(_rig25d_rig.rig_ready):
		_rig25d_rig.reset_state()
	if _vesper3d != null:
		_vesper3d.reset_state()
	if cutout_2d_enabled and alive and model_id == MODEL_VESPER:
		_update_cutout_visual()
	_update_vesper3d_visual()
	return cutout_2d_enabled


func is_cutout_mode_enabled() -> bool:
	return cutout_2d_enabled


func is_cutout_showing() -> bool:
	return _is_cutout_showing()


func get_cutout_rig():
	return _cutout_rig


func get_cutout_sprite() -> Sprite3D:
	return _cutout_sprite


func get_cutout_viewport() -> SubViewport:
	return _cutout_viewport


func get_vesper3d_model():
	return _vesper3d


func get_vesper3d_group() -> Node3D:
	return _vesper3d_group


## Switch the visible model group + palette/lights for the chosen character.
func _apply_model(id: String) -> void:
	model_id = id if id in [MODEL_VESPER, MODEL_ORBWARDEN] else MODEL_ORBWARDEN
	var is_vesper: bool = model_id == MODEL_VESPER
	if _vesper_group != null:
		_vesper_group.visible = is_vesper
	if _legacy_group != null:
		_legacy_group.visible = not is_vesper
	if _staff_light == null or _lantern_light == null:
		return
	if is_vesper:
		_staff_orb = _vesper_orb
		_staff_orb_home = Vector3(0.76, 2.86, -0.10)
		_staff_orb_pulse = 0.90
		_staff_glow_color = Color(0.86, 0.52, 1.0)
		_staff_glow_base_alpha = 0.30
		_staff_light_base_energy = 0.62
		_lantern_light_base_energy = 0.46
		_accent = VESPER_ACCENT
		_staff_light.light_color = VESPER_STAFF_LIGHT
		_staff_light.light_energy = _staff_light_base_energy
		_staff_light.omni_range = 3.8
		_staff_light.position = Vector3(0.78, 2.98, 0.10) * PLAYER_VISUAL_SCALE
		_lantern_light.light_color = VESPER_AURA_LIGHT
		_lantern_light.light_energy = _lantern_light_base_energy
		_lantern_light.omni_range = 4.4
		_lantern_light.position = Vector3(0.0, 1.40, 0.62) * PLAYER_VISUAL_SCALE
		_staff_glow_mat.albedo_color = Color(0.86, 0.52, 1.0, _staff_glow_base_alpha)
		_lantern_glow_mat.albedo_color = Color(0.64, 0.36, 1.0, 0.15)
	else:
		_staff_orb = _legacy_orb
		_staff_orb_home = Vector3(-0.68, 2.78, 0.15)
		_staff_orb_pulse = 0.86
		_staff_glow_color = Color(0.42, 0.96, 0.9)
		_staff_glow_base_alpha = 0.25
		_staff_light_base_energy = 0.58
		_lantern_light_base_energy = 0.96
		_accent = TEAL
		_staff_light.light_color = Color("#5cf5e6")
		_staff_light.light_energy = _staff_light_base_energy
		_staff_light.omni_range = 3.9
		_staff_light.position = Vector3(-0.62, 2.65, 0.45) * PLAYER_VISUAL_SCALE
		_lantern_light.light_color = Color("#ffb347")
		_lantern_light.light_energy = _lantern_light_base_energy
		_lantern_light.omni_range = 4.8
		_lantern_light.position = Vector3(0, 1.1, 0.85) * PLAYER_VISUAL_SCALE
		_staff_glow_mat.albedo_color = Color(0.42, 0.96, 0.9, _staff_glow_base_alpha)
		_lantern_glow_mat.albedo_color = Color(1.0, 0.67, 0.25, 0.32)
	if is_vesper and _vesper3d != null:
		_vesper3d.reset_state()
	_apply_cutout_visibility()


# ---------------------------------------------------------------------------
# Health / active ability (kept from the original prototype)
# ---------------------------------------------------------------------------
func _sync_stats() -> void:
	if combat == null or combat.stats == null:
		return
	var stats = combat.stats
	var old_max: float = max_hp
	max_hp = float(stats.max_hp)
	if old_max != max_hp and hp > max_hp:
		hp = max_hp
	catch_radius = float(stats.catch_radius)
	if bool(stats.autofire_only):
		autofire_enabled = true


func apply_damage(amount: float, source_info: Dictionary = {}) -> float:
	# Escaped-enemy leaks set ignore_invuln: every monster costs HP and leaks never grant i-frames.
	var ignore_invuln: bool = bool(source_info.get("ignore_invuln", false))
	if not alive or debug_invincible:
		return 0.0
	if invuln > 0.0 and not ignore_invuln:
		return 0.0
	var mult: float = 1.0
	if combat != null and combat.stats != null:
		mult = float(combat.stats.damage_taken_mult)
	var applied: float = maxf(0.0, amount * mult)
	hp = maxf(0.0, hp - applied)
	if not ignore_invuln:
		invuln = INVULN_TIME
	_flash_left = 0.16
	if _is_cutout_showing():
		if rig25d_enabled and _rig25d_rig != null and bool(_rig25d_rig.rig_ready):
			_rig25d_rig.play_hit()
		elif _cutout_rig != null and bool(_cutout_rig.rig_ready):
			_cutout_rig.play_hit()
	if _vesper3d_showing():
		_vesper3d.play_hit()
	if not _flash_on:
		_flash_on = true
		for mi in _flash_parts:
			if is_instance_valid(mi):
				mi.material_override = _flash_mat
	if combat != null:
		combat.events.trigger("on_player_damaged", {
			"amount": applied, "raw_amount": amount, "hp": hp, "max_hp": max_hp,
			"damage_info": source_info,
		})
	if hp <= 0.0:
		play_death()
	return applied


## Phase 3 unified player damage entry (enemy melee, enemy projectiles, etc.).
func take_damage_info(damage_info: Dictionary) -> float:
	if not alive:
		return 0.0
	if invuln > 0.0 and not bool(damage_info.get("ignore_invuln", false)):
		return 0.0
	var base: float = float(damage_info.get("base_damage", 0.0))
	var mult: float = float(damage_info.get("multiplier", 1.0))
	var raw: float = maxf(0.0, base * mult)
	if bool(damage_info.get("is_critical", false)):
		raw *= float(Data.CRIT_MULTIPLIER)
	return apply_damage(raw, damage_info)


## Reset run-scoped state when CombatScene.start_run() chooses this warden.
func reset_for_run() -> void:
	alive = true
	if _death_tween != null and _death_tween.is_valid():
		_death_tween.kill()
	_death_tween = null
	var wanted_model: String = MODEL_ORBWARDEN
	if combat != null and combat.character != null:
		wanted_model = str(combat.character.model_id)
	_apply_model(wanted_model)
	var st_max: float = float(combat.stats.max_hp) if combat != null and combat.stats != null else 100.0
	max_hp = st_max
	hp = st_max
	catch_radius = float(combat.stats.catch_radius) if combat != null and combat.stats != null else Data.BASE_CATCH_RADIUS
	nova_cd = 0.0
	nova_cd_max = NOVA_COOLDOWN
	invuln = 0.0
	debug_invincible = false
	autofire_enabled = true
	aim_dir = Vector2(0.0, -1.0)
	aim_preview_points = PackedVector2Array()
	move_input = Vector2.ZERO
	moving_amount = 0.0
	firing_slow_active = false
	auto_run_ratio = 0.0
	_run_dust_timer = 0.0
	_fire_state_timer = 0.0
	_flash_left = 0.0
	_flash_on = false
	_nova_anim = 0.0
	_lean_z = 0.0
	_lean_x = 0.0
	_facing_yaw = 0.0
	_facing_target_yaw = 0.0
	_facing_turn_vel = 0.0
	position = Vector3(Data.PLAYER_START_POS.x, 0.0, Data.PLAYER_START_POS.y)
	if _facing_root != null:
		_facing_root.rotation = Vector3.ZERO
	if _catch_ring != null:
		_catch_ring.visible = true
	if _pivot != null:
		_pivot.visible = true
		_pivot.position = Vector3.ZERO
		_pivot.rotation_degrees = Vector3.ZERO
		_pivot.scale = Vector3.ONE * BASE_PIVOT_SCALE
	if _staff_orb != null:
		_staff_orb.scale = Vector3.ONE * _staff_orb_pulse
		_staff_orb.position = _staff_orb_home
	if _staff_light != null:
		_staff_light.light_energy = _staff_light_base_energy
	if _lantern_light != null:
		_lantern_light.light_energy = _lantern_light_base_energy
	if _staff_glow_mat != null:
		_staff_glow_mat.albedo_color = Color(_staff_glow_color.r, _staff_glow_color.g, _staff_glow_color.b, _staff_glow_base_alpha)
	if _wing_l != null and _wing_r != null:
		_wing_l.rotation_degrees = Vector3(32, 0, -8)
		_wing_r.rotation_degrees = Vector3(32, 0, 8)
	if _hair_pivot != null:
		_hair_pivot.rotation_degrees = Vector3.ZERO
	if _ribbon_pivot != null:
		_ribbon_pivot.rotation_degrees = Vector3.ZERO
	if _catch_mat != null:
		_catch_mat.albedo_color = Color(_accent.r, _accent.g, _accent.b, 0.5)
	for mi in _flash_parts:
		if is_instance_valid(mi):
			mi.material_override = mi.get_meta("base_mat")
	if _cutout_rig != null and bool(_cutout_rig.rig_ready):
		_cutout_rig.reset_state()
	if _rig25d_rig != null and bool(_rig25d_rig.rig_ready):
		_rig25d_rig.reset_state()
	if _vesper3d != null:
		_vesper3d.reset_state()
	_apply_cutout_visibility()


func heal(amount: float) -> void:
	if not alive:
		return
	hp = minf(max_hp, hp + amount)


func cast_nova() -> bool:
	if combat == null or str(combat.state) != "playing":
		return false
	if nova_cd > 0.0 or not alive:
		return false
	nova_cd = nova_cd_max
	_nova_anim = 0.38
	if _is_cutout_showing():
		if rig25d_enabled and _rig25d_rig != null and bool(_rig25d_rig.rig_ready):
			_rig25d_rig.play_cast()
		elif _cutout_rig != null and bool(_cutout_rig.rig_ready):
			_cutout_rig.play_cast()
	if _vesper3d_showing():
		_vesper3d.play_cast()
	combat.do_nova(global_position)
	return true


func play_death() -> void:
	if not alive:
		return
	alive = false
	_catch_ring.visible = false
	_death_tween = create_tween()
	_death_tween.set_parallel(true)
	_death_tween.tween_property(_pivot, "rotation_degrees:z", -72.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_death_tween.tween_property(_pivot, "position:y", 0.12, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_death_tween.tween_property(_staff_light, "light_energy", 0.0, 0.7)
	_death_tween.tween_property(_staff_glow_mat, "albedo_color:a", 0.0, 0.7)
	_death_tween.tween_property(_lantern_light, "light_energy", 0.3, 0.8)
	_apply_cutout_visibility()


func on_caught_ball() -> void:
	_nova_anim = maxf(_nova_anim, 0.12)


# ---------------------------------------------------------------------------
# Phase 1 public API used by CombatScene / BallPool / HUD
# ---------------------------------------------------------------------------
func wants_to_fire() -> bool:
	if not alive or combat == null or str(combat.state) != "playing":
		return false
	if combat.stats != null and bool(combat.stats.autofire_only):
		return true
	if autofire_enabled:
		return true
	if combat.hud != null and combat.hud.has_method("is_aim_joystick_active") and bool(combat.hud.is_aim_joystick_active()):
		return true
	return Input.is_action_pressed("fire")


func notify_fired() -> void:
	_fire_state_timer = float(combat.stats.fire_state_hold) if combat != null and combat.stats != null else Data.FIRE_STATE_HOLD


func get_aim_origin() -> Vector2:
	return Vector2(position.x, position.z)


func get_aim_direction() -> Vector2:
	return aim_dir


func get_aim_preview_points() -> PackedVector2Array:
	return aim_preview_points


func get_model_id() -> String:
	return model_id


func get_facing_yaw() -> float:
	return _facing_yaw


## World-space XZ direction the model currently faces (local -Z of FacingRoot).
func get_facing_forward() -> Vector3:
	if _facing_root == null:
		return Vector3(0.0, 0.0, -1.0)
	var f: Vector3 = -_facing_root.transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 0.000001 else Vector3(0.0, 0.0, -1.0)


## Clamp any XZ direction vector into the forward cone (max +/- AIM_MAX_ANGLE_DEG from -Z).
## A vector pointing behind the player is always folded into a forward diagonal.
func clamp_aim_direction(dir: Vector2) -> Vector2:
	if dir.length_squared() < 0.000001:
		return aim_dir if aim_dir.length_squared() > 0.000001 else Vector2(0.0, -1.0)
	var angle: float = atan2(dir.x, -dir.y)  # 0 = forward (-Z), +right
	var limit: float = deg_to_rad(float(Data.AIM_MAX_ANGLE_DEG))
	angle = clampf(angle, -limit, limit)
	return Vector2(sin(angle), -cos(angle)).normalized()


func _read_aim_vector() -> Vector2:
	# Gamepad right stick has priority when pushed past deadzone.
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > float(Data.RIGHT_STICK_DEADZONE):
		return stick
	# Web right virtual joystick next, then OS mouse cursor projected to the aim plane.
	if combat != null and combat.hud != null and combat.hud.has_method("get_aim_vector"):
		var web_aim: Vector2 = combat.hud.get_aim_vector()
		if web_aim.length() > 0.05:
			return web_aim
		if combat.hud.has_method("is_cursor_aim_allowed") and not bool(combat.hud.is_cursor_aim_allowed()):
			return Vector2.ZERO
	# Otherwise project the OS mouse cursor into the XZ aim plane.
	return _aim_from_screen_point(get_viewport().get_mouse_position())


## Project a screen-space point (mouse cursor) onto the XZ aim plane relative to the player.
func _aim_from_screen_point(screen_pos: Vector2) -> Vector2:
	if combat == null or combat.camera == null:
		return Vector2.ZERO
	var ray_origin: Vector3 = combat.camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = combat.camera.project_ray_normal(screen_pos)
	if absf(ray_dir.y) > 0.0001:
		var t: float = (0.3 - ray_origin.y) / ray_dir.y
		if t > 0.0:
			var hit: Vector3 = ray_origin + ray_dir * t
			var v := Vector2(hit.x - position.x, hit.z - position.z)
			if v.length() >= float(Data.AIM_MIN_TARGET_DIST):
				return v
	return Vector2.ZERO


func _update_aim(_delta: float) -> void:
	var raw: Vector2 = _read_aim_vector()
	if raw.length_squared() > 0.000001:
		aim_dir = clamp_aim_direction(raw)
	if combat != null and combat.ball_pool != null and combat.camera != null:
		var origin := get_aim_origin()
		aim_preview_points = combat.ball_pool.build_aim_preview(origin, aim_dir, float(Data.AIM_PREVIEW_RADIUS), int(Data.AIM_PREVIEW_BOUNCES))


## Smoothly yaw FacingRoot toward aim_dir (forward / left / right within the +/-72 deg cone).
## Uses the shortest angular path; the Player root and pivot yaw stay untouched.
func _update_facing(delta: float) -> void:
	if _facing_root == null:
		return
	if aim_dir.length_squared() > 0.000001:
		_facing_target_yaw = atan2(-aim_dir.x, -aim_dir.y)
	var dt: float = maxf(delta, 0.0)
	if dt <= 0.0:
		_facing_root.rotation = Vector3(0.0, _facing_yaw, 0.0)
		return
	var prev: float = _facing_yaw
	var k: float = 1.0 - exp(-FACING_TURN_SPEED * dt)
	_facing_yaw = wrapf(lerp_angle(_facing_yaw, _facing_target_yaw, k), -PI, PI)
	if absf(angle_difference(_facing_yaw, _facing_target_yaw)) < 0.0006:
		_facing_yaw = _facing_target_yaw
	_facing_root.rotation = Vector3(0.0, _facing_yaw, 0.0)
	_facing_turn_vel = lerpf(_facing_turn_vel, angle_difference(prev, _facing_yaw) / dt, 1.0 - exp(-12.0 * dt))


func set_scroll_mode(enabled: bool) -> void:
	scroll_mode = enabled
	if not enabled:
		auto_run_ratio = 0.0
		_run_dust_timer = 0.0
	elif combat != null and bool(alive):
		clamp_to_current_bounds()


func clamp_to_current_bounds() -> void:
	if combat == null:
		return
	var half_lane: float = float(combat.get_lane_half_width()) if combat.has_method("get_lane_half_width") else 6.6
	var half_x: float = maxf(1.0, half_lane - float(Data.PLAYER_WALL_MARGIN))
	var min_z: float = float(Data.PLAYER_ZONE_MIN_Z)
	if combat.has_method("get_player_min_z"):
		min_z = float(combat.get_player_min_z())
	var max_z: float = float(Data.PLAYER_ZONE_MAX_Z)
	if combat.has_method("get_player_max_z"):
		max_z = float(combat.get_player_max_z())
	position.x = clampf(float(position.x), -half_x, half_x)
	position.z = clampf(float(position.z), min_z, maxf(min_z, max_z))


func _push_out_of_obstacles(np: Vector2, half_x: float, min_z: float, max_z: float) -> Vector2:
	if not scroll_mode or combat == null or not combat.has_method("get_scroll_manager"):
		return np
	var sm = combat.get_scroll_manager()
	if sm == null:
		return np
	var obs: Array = sm.get_obstacles()
	if obs.is_empty():
		return np
	var pr: float = 0.42
	for o in obs:
		if o == null or not is_instance_valid(o):
			continue
		var oc := Vector2(float(o.position.x), float(o.position.z))
		var min_d: float = pr + float(o.radius)
		var d: Vector2 = np - oc
		var dl: float = d.length()
		if dl >= min_d:
			continue
		if dl < 0.001:
			d = Vector2(1.0, 0.0)
			dl = 1.0
		np = oc + d / dl * min_d
	np.x = clampf(np.x, -half_x, half_x)
	np.y = clampf(np.y, min_z, maxf(min_z, max_z))
	return np


func process_input(delta: float, arena_half: float) -> void:
	if not alive or combat == null:
		return
	var stats = combat.stats
	if stats == null:
		return

	# Movement: WASD / arrows / left stick via InputMap, plus the web touch stick.
	var mv: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down", float(Data.JOY_MOVE_DEADZONE))
	if combat.has_method("get_joystick_vector"):
		var jv: Vector2 = combat.get_joystick_vector()
		if jv.length() > 0.08:
			mv = jv
	if mv.length() > 1.0:
		mv = mv.normalized()
	move_input = mv
	firing_slow_active = _fire_state_timer > 0.0
	var speed: float = float(stats.move_speed)
	if firing_slow_active and not bool(stats.ignore_fire_penalty):
		speed *= float(stats.fire_move_multiplier)
	var half_x: float = maxf(1.0, arena_half - float(Data.PLAYER_WALL_MARGIN))
	var np: Vector2 = Vector2(position.x, position.z) + mv * speed * delta
	np.x = clampf(np.x, -half_x, half_x)
	var min_z: float = float(Data.PLAYER_ZONE_MIN_Z)
	if combat.has_method("get_player_min_z"):
		min_z = float(combat.get_player_min_z())
	var max_z: float = float(Data.PLAYER_ZONE_MAX_Z)
	if combat.has_method("get_player_max_z"):
		max_z = float(combat.get_player_max_z())
	max_z = maxf(max_z, min_z)
	np.y = clampf(np.y, min_z, max_z)
	np = _push_out_of_obstacles(np, half_x, min_z, max_z)
	position.x = np.x
	position.z = np.y
	moving_amount = mv.length()

	# F toggles autofire (default ON). Rapidist locks it ON permanently.
	if Input.is_action_just_pressed("toggle_autofire"):
		if bool(stats.autofire_only):
			autofire_enabled = true
			combat._sfx("launch", 0.75)
		else:
			autofire_enabled = not autofire_enabled
			combat._sfx("launch", 1.25 if autofire_enabled else 0.8)
	if Input.is_action_just_pressed("nova"):
		cast_nova()

	_update_aim(delta)


func _process(delta: float) -> void:
	_t += delta
	if combat == null:
		return
	_sync_stats()
	invuln = maxf(0.0, invuln - delta)
	nova_cd = maxf(0.0, nova_cd - delta)
	_nova_anim = maxf(0.0, _nova_anim - delta)
	_fire_state_timer = maxf(0.0, _fire_state_timer - delta)
	if _fire_state_timer <= 0.0:
		firing_slow_active = false
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0 and _flash_on:
			_flash_on = false
			for mi in _flash_parts:
				if is_instance_valid(mi):
					mi.material_override = mi.get_meta("base_mat")
	if not alive:
		return

	var playing: bool = str(combat.state) == "playing"
	var half_lane: float = float(combat.get_lane_half_width()) if combat.has_method("get_lane_half_width") else float(combat.LANE_HALF_WIDTH)
	if playing:
		process_input(delta, half_lane)
	else:
		move_input = Vector2.ZERO
		moving_amount = 0.0
		firing_slow_active = false

	# Characters always face the current aim direction (clamped to the forward aim cone).
	_update_facing(delta)
	_update_cutout_visual()
	_update_vesper3d_visual()

	# tiny invulnerability blink
	if invuln > 0.0 and not _flash_on:
		_pivot.visible = fmod(invuln, 0.14) > 0.045
	else:
		_pivot.visible = true

	# movement animation: bob / cast squash + lean expressed in the model's local frame
	auto_run_ratio = 0.0
	if scroll_mode and combat != null and str(combat.state) == "playing" and combat.scroll_manager != null:
		auto_run_ratio = clampf(absf(float(combat.scroll_manager.current_speed)) / maxf(0.05, float(combat.scroll_manager.scroll_speed)), 0.0, 1.5)
	var auto_ratio: float = auto_run_ratio
	var moving_now: bool = moving_amount > 0.06 or auto_ratio > 0.1
	_walk_phase += delta * ((10.0 + 2.5 * auto_ratio) if moving_now else 2.4)
	var fc: float = cos(_facing_yaw)
	var fs: float = sin(_facing_yaw)
	var local_mv := Vector2(move_input.x * fc - move_input.y * fs, move_input.x * fs + move_input.y * fc)
	_lean_z = lerpf(_lean_z, clampf(-local_mv.x * 9.0, -9.0, 9.0), 1.0 - exp(-13.0 * delta))
	_lean_x = lerpf(_lean_x, clampf(local_mv.y * 6.0 - 5.0 * auto_ratio, -9.0, 6.0), 1.0 - exp(-13.0 * delta))
	var bob: float = absf(sin(_walk_phase)) * (0.1 + 0.02 * auto_ratio) if moving_now else sin(_walk_phase) * 0.035
	var cast_boost: float = clampf(_nova_anim / 0.38, 0.0, 1.0)
	var fire_boost: float = 1.0 if firing_slow_active else 0.0
	_pivot.position.y = bob + cast_boost * 0.1
	var run_lean_base: float = maxf(clampf(moving_amount, 0.0, 1.0), 0.78 * minf(auto_ratio, 1.0))
	_pivot.rotation_degrees = Vector3((-4.0 * run_lean_base if moving_now else 0.0) + _lean_x, 0.0, _lean_z)
	_pivot.scale = Vector3(1.0 + cast_boost * 0.07, 1.0 - cast_boost * 0.05 + sin(_walk_phase * 2.0) * 0.012, 1.0 + cast_boost * 0.07) * BASE_PIVOT_SCALE

	# Vesper secondary motion: bat wings, long hair inertia, back ribbon (react to auto-run speed)
	if _wing_r != null and _wing_l != null:
		var wing_energy: float = maxf(0.55 if moving_now else 0.0, 0.95 * minf(auto_ratio, 1.2))
		var flap_speed: float = 1.0 + 0.55 * minf(auto_ratio, 1.0)
		var flap: float = sin(_t * 2.4 * flap_speed) * 2.6 + sin(_t * 5.9 * flap_speed) * 0.9 + wing_energy * 1.9 + fire_boost * 1.2 + cast_boost * 5.0
		var sweep: float = sin(_t * 1.7 + 0.6) * (2.0 + 1.5 * auto_ratio)
		var wing_x: float = 32.0 + sin(_t * 2.4 + 0.4) * 1.8 + 3.0 * auto_ratio
		_wing_r.rotation_degrees = Vector3(wing_x, -sweep, 8.0 + flap)
		_wing_l.rotation_degrees = Vector3(wing_x, sweep, -8.0 - flap)
	if _is_vesper_model() and _hair_pivot != null:
		var hair_sway: float = sin(_t * 1.9 + auto_ratio * 0.6) * (1.5 + 1.8 * auto_ratio) + clampf(_facing_turn_vel * 0.7, -5.0, 5.0)
		var hair_lift: float = _lean_x * 0.45 - (1.8 if moving_now else 0.0) - 2.6 * auto_ratio + sin(_t * 7.0) * 0.8 * auto_ratio
		var hair_twist: float = clampf(-_facing_turn_vel * 2.0, -12.0, 12.0)
		_hair_pivot.rotation_degrees = Vector3(clampf(hair_lift, -7.5, 5.0), hair_twist, clampf(hair_sway, -9.0, 9.0))
	if _is_vesper_model() and _ribbon_pivot != null:
		_ribbon_pivot.rotation_degrees = Vector3(
			-1.5 + sin(_t * 2.6 + 0.8) * 2.0 + clampf(_lean_x * 0.25, -2.0, 2.0) - 3.2 * auto_ratio,
			0.0,
			sin(_t * (2.1 + 2.4 * auto_ratio) + 0.3) * (2.2 + 2.6 * auto_ratio) + clampf(-_facing_turn_vel * 1.2, -4.0, 4.0)
		)

	# Foot dust / speed motes kicked behind the auto-running warden while scrolling.
	if auto_ratio > 0.25 and combat != null and combat.effects_root != null and bool(alive):
		_run_dust_timer -= delta
		if _run_dust_timer <= 0.0:
			_run_dust_timer = 0.105
			var side_dust: float = 1.0 if randf() > 0.5 else -1.0
			var dust_pos := Vector3(position.x + side_dust * (0.34 + randf() * 0.42) * PLAYER_VISUAL_SCALE, 0.085, position.z + (0.52 + randf() * 0.32) * PLAYER_VISUAL_SCALE)
			var dust_col := Color(0.58, 0.46, 0.96, 0.62) if randf() > 0.35 else Color(0.42, 0.94, 0.9, 0.55)
			Fx.burst(combat.effects_root, dust_pos, dust_col, 2, 1.35, 0.26, 0.17, 0.55, "spark")
	else:
		_run_dust_timer = 0.0

	var st: float = 1.0 + 0.08 * sin(_t * 4.3) + cast_boost * 0.55 + fire_boost * 0.16
	_staff_orb.scale = Vector3.ONE * (_staff_orb_pulse * st)
	_staff_orb.position.y = _staff_orb_home.y + sin(_t * 3.4) * 0.025
	_staff_light.light_energy = _staff_light_base_energy + 0.11 * sin(_t * 5.1) + cast_boost * 2.0 + fire_boost * 0.25
	_staff_glow_mat.albedo_color = Color(_staff_glow_color.r, _staff_glow_color.g, _staff_glow_color.b, _staff_glow_base_alpha + 0.05 * sin(_t * 4.1) + cast_boost * 0.28 + fire_boost * 0.08)
	_lantern_light.light_energy = _lantern_light_base_energy + 0.08 * sin(_t * 9.7) + 0.04 * sin(_t * 17.0)

	# catch ring reflects live catch radius (Magnet Core / Vacuum Runner in later phases)
	var pulse: float = 1.0 + 0.028 * sin(_t * 3.6) + cast_boost * 0.14 + fire_boost * 0.04
	var rs2: float = catch_radius * 1.15 * pulse
	_catch_ring.scale = Vector3(rs2, rs2, rs2)
	_catch_mat.albedo_color = Color(_accent.r, _accent.g, _accent.b, 0.40 + 0.12 * sin(_t * 3.6) + cast_boost * 0.35)


func _is_vesper_model() -> bool:
	return model_id == MODEL_VESPER
