extends Node3D
## Original low-poly enemy archetypes. Models are assembled in code from primitives,
## pixel-speckled materials and emissive accents. Gameplay runs on the XZ plane.
## Phase 3: definitions come from CombatData.ENEMY_DEFS via EnemyDefinition, with
## data-driven AI (melee / ranged / spawner / three-phase boss).

const HitShape = preload("res://scripts/combat/hit_shape.gd")
const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const CombatData = preload("res://scripts/combat/combat_data.gd")
const Fx = preload("res://scripts/combat/fx.gd")

signal died(enemy)

var kind: String = "mireling"
var definition: EnemyDefinition = null
var data: Dictionary = {}
var combat: Node = null
var ai: String = "melee"
var display_name: String = ""

var max_hp: float = 1.0
var hp: float = 1.0
var speed: float = 1.0
var damage: float = 1.0
var radius: float = 0.5
var bar_height: float = 2.0
var bar_color: Color = Color("#7dff8a")
var accent_color: Color = Color("#ffe35a")
var body_color: Color = Color("#62e36b")
var is_boss: bool = false
var is_dead: bool = false
var is_elite: bool = false
var elite_affix: String = ""

# Final boss push mode (driven only for StageDirector's final encounter).
var push_boss: bool = false
var push_speed: float = 0.0
var push_limit_z: float = 999.0
var push_track_speed: float = 0.32

var slow_factor: float = 1.0
var slow_timer: float = 0.0
var attack_timer: float = 0.0
var windup_left: float = 0.0
var windup_total: float = 0.3
var kb: Vector2 = Vector2.ZERO
var hit_flash_left: float = 0.0

# Convex XZ hit footprint (fixed world orientation) shared with the visible prism body.
var hit_shape_kind: String = "circle"
var hit_polygon_local: PackedVector2Array = PackedVector2Array()
var hit_size: Vector2 = Vector2.ZERO

# Phase 3 AI state
var boss_phase: int = 1
var boss_phase_count: int = 1
var spawned_total: int = 0
var spawn_timer: float = 0.0
var special_timer: float = 0.0
var summon_timer: float = 0.0
var _damage_mult: float = 1.0
var _ring_radius: float = 1.3
var _spawn_pulse: float = 0.0
var _vis_moving: float = 0.0
var _vis_speed_mult: float = 1.0
var _boss_eye_mat: StandardMaterial3D = null
var _core_light: OmniLight3D = null

# Phase 2 statuses: status_id -> {stacks, timer, timer_total, data, tick_timer}
var statuses: Dictionary = {}
var last_damage_info: Dictionary = {}

var _anim_t: float = 0.0
var _spawn_t: float = 0.0
var _spawn_dur: float = 0.42
var _lunge_left: float = 0.0
var _hit_punch: float = 0.0
var _pivot: Node3D
var _body_root: Node3D
var _outline: MeshInstance3D
var _outline_mat: StandardMaterial3D
var _outline_base_col: Color = Color("#ffe35a")
var _shadow: MeshInstance3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _core_mat2: StandardMaterial3D
var _arm_l: Node3D
var _arm_r: Node3D
var _arm_l_base: Vector3
var _arm_r_base: Vector3
var _flash_mat: StandardMaterial3D
var _flash_parts: Array[MeshInstance3D] = []
var _flash_on: bool = false
var _attack_started_sfx: bool = false


func setup(type_key: String, combat_ref: Node, opts: Dictionary = {}) -> void:
	combat = combat_ref
	if opts.get("custom_def", null) is Dictionary:
		# Boss-only definition instance (never mutates the cached CombatData catalogs).
		definition = EnemyDefinition.from_dict(opts["custom_def"])
	else:
		var key: String = type_key if CombatData.has_enemy(type_key) else CombatData.DEFAULT_ENEMY_ID
		definition = CombatData.enemy(key)
	kind = definition.id
	data = definition.raw
	ai = definition.ai
	display_name = definition.display_name
	_damage_mult = float(opts.get("damage_mult", 1.0))
	max_hp = definition.hp * float(opts.get("hp_mult", 1.0))
	if opts.has("hp"):
		max_hp = float(opts["hp"])
	hp = max_hp
	speed = definition.speed * float(opts.get("speed_mult", 1.0))
	damage = definition.damage * _damage_mult
	radius = definition.radius
	hit_shape_kind = HitShape.normalize_kind(definition.hit_shape)
	hit_size = definition.hit_size
	hit_polygon_local = HitShape.local_polygon(hit_shape_kind, hit_size, radius)
	bar_height = definition.height
	bar_color = opts.get("bar_color", definition.bar_color)
	accent_color = opts.get("accent_color", definition.accent_color)
	body_color = opts.get("body_color", definition.color)
	is_elite = bool(opts.get("elite", false))
	elite_affix = str(opts.get("elite_affix", ""))
	is_boss = definition.boss
	push_boss = bool(opts.get("push_boss", false))
	push_speed = float(opts.get("push_speed", 0.0))
	push_limit_z = float(opts.get("push_limit_z", CombatData.ENEMY_ZONE_MAX_Z))
	push_track_speed = float(opts.get("push_track_speed", 0.32))
	windup_total = definition.windup
	boss_phase = 1
	boss_phase_count = maxi(1, definition.boss_phases.size())
	spawned_total = 0
	spawn_timer = float(definition.spawner.get("first_delay", 1.2))
	special_timer = float(definition.phase_def(0).get("shot_interval", 4.0)) * 0.75
	summon_timer = float(definition.phase_def(0).get("summon_interval", 0.0))
	attack_timer = 0.0
	if ai == "ranged":
		attack_timer = definition.attack_interval * 0.65
	_ring_radius = definition.ring_radius()


func _ready() -> void:
	if definition == null:
		setup(kind, combat)
	_anim_t = randf() * 5.0
	_build_common()
	_body_root = Node3D.new()
	_body_root.name = "ShapeBody"
	# Geometry is authored in world units and then brought back to the pivot's
	# definition.scale so the prism wall matches the exact hit footprint.
	_body_root.scale = Vector3.ONE / maxf(0.05, float(definition.scale))
	_pivot.add_child(_body_root)
	match str(definition.model_id):
		"mireling":
			_build_mireling()
		"skitter":
			_build_skitter()
		"brute":
			_build_brute()
		"gravemaw":
			_build_gravemaw()
		"thorncast":
			_build_thorncast()
		"gloamjelly":
			_build_gloamjelly(false)
		"motejelly":
			_build_gloamjelly(true)
		"sporevent":
			_build_sporevent()
		"sporeling":
			_build_sporeling()
		_:
			_build_mireling()
	_build_floor_outline()
	if ai == "boss":
		_apply_boss_phase_visual(definition.phase_def(0))


func _m(color: Color, opts: Dictionary = {}) -> StandardMaterial3D:
	var o := opts.duplicate()
	if not o.has("tex") and not bool(o.get("unshaded", false)) and not bool(o.get("additive", false)):
		o["tex"] = "speckle"
	return PixelArt.material(color, o)


func _glow(color: Color, energy: float = 2.8) -> StandardMaterial3D:
	return PixelArt.material(color, {"tex": "speckle", "emission": color, "energy": energy, "roughness": 0.5})


func _part(parent: Node, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, node_name: String = "") -> MeshInstance3D:
	var mi := PixelArt.add_mesh(parent, mesh, mat, pos, rot, scl, node_name)
	mi.set_meta("base_mat", mat)
	_flash_parts.append(mi)
	return mi


func _arm_node(parent: Node, name_str: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = name_str
	n.position = pos
	parent.add_child(n)
	return n


func _build_common() -> void:
	_flash_mat = PixelArt.material(Color(1.0, 0.68, 0.38), {"unshaded": true})
	_pivot = Node3D.new()
	_pivot.name = "ModelPivot"
	add_child(_pivot)
	_shadow = PixelArt.shadow_quad(self, 2.0, 0.04, 0.72)
	_ring_mat = PixelArt.glow_material("ring", Color(1.0, 0.28, 0.2, 0.0), {"vertex_color": false, "priority": 2})
	_ring = PixelArt.add_mesh(self, PixelArt.quad_plane(2.0, 2.0), _ring_mat, Vector3(0, 0.06, 0), Vector3.ZERO, Vector3.ONE, "AttackTelegraph")
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	_ring.scale = Vector3(_ring_radius * 1.15, _ring_radius * 1.15, _ring_radius * 1.15)


func attack_range() -> float:
	return definition.attack_range if definition != null else 1.3


func lane_half() -> float:
	if combat != null and combat.has_method("get_lane_half_width"):
		return float(combat.get_lane_half_width())
	if combat != null:
		return float(combat.LANE_HALF_WIDTH)
	return 4.5


func _clamp_and_place(pos2: Vector2) -> void:
	var half_x: float = lane_half() - float(radius) * 0.55
	var zb := Vector2(CombatData.ENEMY_ZONE_MIN_Z, CombatData.ENEMY_ZONE_MAX_Z)
	if combat != null and combat.has_method("get_enemy_zone_bounds"):
		zb = combat.get_enemy_zone_bounds()
	pos2.x = clampf(pos2.x, -half_x, half_x)
	pos2.y = clampf(pos2.y, zb.x, zb.y)
	position = Vector3(pos2.x, 0.0, pos2.y)


# ---------------------------------------------------------------------------
# Scroll-mode recycling: escaped enemies are hidden, reset and reused by kind.
# ---------------------------------------------------------------------------
func prepare_for_pool() -> void:
	is_dead = false
	visible = false
	set_process(false)
	statuses.clear()
	slow_factor = 1.0
	slow_timer = 0.0
	kb = Vector2.ZERO
	windup_left = 0.0
	hit_flash_left = 0.0
	spawned_total = 0
	attack_timer = 0.0
	_spawn_t = 0.0
	_spawn_pulse = 0.0
	_lunge_left = 0.0
	_hit_punch = 0.0
	_flash_on = false
	_attack_started_sfx = false
	if _ring != null:
		_ring.visible = false
	if _shadow != null:
		_shadow.visible = true
	if _outline != null:
		_outline.visible = true
	for mi in _flash_parts:
		if is_instance_valid(mi):
			mi.material_override = mi.get_meta("base_mat")


func reactivate(type_key: String, combat_ref: Node, opts: Dictionary = {}) -> void:
	is_dead = false
	_clear_flash()
	_flash_on = false
	for k in ["director_spawn", "director_progress", "elite", "elite_affix", "stage_boss"]:
		if has_meta(k):
			remove_meta(k)
	setup(type_key, combat_ref, opts)
	statuses.clear()
	last_damage_info = {}
	slow_factor = 1.0
	slow_timer = 0.0
	kb = Vector2.ZERO
	windup_left = 0.0
	hit_flash_left = 0.0
	spawned_total = 0
	_spawn_t = 0.0
	_anim_t = randf() * 5.0
	_spawn_pulse = 0.0
	_lunge_left = 0.0
	_hit_punch = 0.0
	_vis_moving = 0.0
	_vis_speed_mult = 1.0
	_attack_started_sfx = false
	if _ring != null:
		_ring.visible = false
	if _shadow != null:
		_shadow.visible = true
	if _outline != null:
		_outline.visible = true
	if _pivot != null:
		_pivot.position = Vector3.ZERO
		_pivot.rotation_degrees = Vector3.ZERO
		var bscale: float = definition.scale if definition != null else 1.0
		_pivot.scale = Vector3.ONE * bscale
	visible = true
	set_process(true)


# ---------------------------------------------------------------------------
# Geometric bumper models
# Each monster is a low-poly extruded prism whose silhouette IS the hit shape.
# Identity colours, cores and glowing eyes sit on top, inside the footprint, so
# the visible wall and bounce surface always agree.
# ---------------------------------------------------------------------------
func _shape_polygon(for_body: bool = true) -> PackedVector2Array:
	if hit_shape_kind == HitShape.KIND_CIRCLE:
		return HitShape.regular_polygon(24 if for_body else 36, radius)
	if hit_polygon_local.size() >= 3:
		return hit_polygon_local
	return HitShape.regular_polygon(24 if for_body else 36, radius)


func _shape_extents() -> Vector2:
	if hit_shape_kind == HitShape.KIND_CIRCLE:
		return Vector2(radius, radius)
	return HitShape.polygon_extents(_shape_polygon(true))


func _build_shell(height: float, top_scale: float) -> PackedVector2Array:
	var poly: PackedVector2Array = _shape_polygon(true)
	var side_col: Color = body_color.darkened(0.34)
	var top_col: Color = body_color.lightened(0.16)
	_part(_body_root, PixelArt.prism(poly, 0.08, height), _m(side_col, {"roughness": 0.72, "emission": body_color.darkened(0.30), "energy": 0.12}), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "Body")
	var cap: PackedVector2Array = HitShape.scaled_polygon(poly, top_scale)
	_part(_body_root, PixelArt.prism(cap, height, height + 0.055), _m(top_col, {"roughness": 0.62, "emission": body_color, "energy": 0.20}), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "TopPlate")
	_part(_body_root, PixelArt.polygon_ring(cap, 0.022, height + 0.069), _glow(accent_color, 1.5), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "TopTrim")
	return cap


func _add_top_panel(height: float, factor: float, color: Color, panel_name: String = "TopPanel") -> void:
	var poly: PackedVector2Array = _shape_polygon(true)
	var inner: PackedVector2Array = HitShape.scaled_polygon(poly, factor)
	_part(_body_root, PixelArt.polygon_plate(inner, height + 0.064), _m(color, {"roughness": 0.58}), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, panel_name)


func _add_eye_pair(eye_mat: Material, socket_mat: Material, sep: float, y: float, z: float, eye_size: Vector3, yaw_deg: float = 0.0) -> void:
	var socket_size := Vector3(eye_size.x * 1.42, eye_size.y * 0.9, eye_size.z * 1.45)
	for side in [-1.0, 1.0]:
		var rot := Vector3(0.0, float(side) * yaw_deg, 0.0)
		_part(_body_root, PixelArt.box(socket_size), socket_mat, Vector3(float(side) * sep, y, z), rot, Vector3.ONE, "EyeSocket")
		_part(_body_root, PixelArt.box(eye_size), eye_mat, Vector3(float(side) * sep, y + eye_size.y * 0.52 + 0.012, z), rot, Vector3.ONE, "Eye")


func _build_floor_outline() -> void:
	var poly: PackedVector2Array = _shape_polygon(false)
	var ext: Vector2 = _shape_extents()
	if _shadow != null:
		_shadow.scale = Vector3(maxf(0.5, ext.x * 1.45), 1.0, maxf(0.5, ext.y * 1.45))
	var boss_scale: float = 1.18 if is_boss else 1.0
	var dark_col := Color(0.015, 0.02, 0.055, 0.82)
	var dark_mat := PixelArt.material(dark_col, {"unshaded": true, "alpha": true, "priority": 1})
	var dark_ring: MeshInstance3D = PixelArt.add_mesh(self, PixelArt.polygon_ring(poly, 0.085 * boss_scale, 0.049), dark_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "HitOutlineDark")
	dark_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline_base_col = accent_color.lerp(Color("#fff2c4"), 0.18)
	_outline_mat = PixelArt.material(_outline_base_col, {"emission": _outline_base_col, "energy": 1.65, "roughness": 0.4, "priority": 2})
	_outline = PixelArt.add_mesh(self, PixelArt.polygon_ring(poly, 0.032 * boss_scale, 0.057), _outline_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "HitOutline")
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------------------------------------------------------------------------
# Mireling - squat moss-green block with a wide rectangular footprint
# ---------------------------------------------------------------------------
func _build_mireling() -> void:
	var accent: Color = accent_color
	var dark := _m(Color("#10231e"))
	var eye := _glow(accent, 3.2)
	_core_mat = eye
	_boss_eye_mat = eye
	var h: float = 1.22
	_build_shell(h, 0.80)
	_add_top_panel(h, 0.58, body_color.darkened(0.05), "BellyPanel")
	var ext: Vector2 = _shape_extents()
	var tx: float = ext.x * 0.80
	var tz: float = ext.y * 0.80
	# Glowing amber eyes on the top face near the front edge.
	_add_eye_pair(eye, dark, tx * 0.44, h + 0.088, tz * 0.55, Vector3(tx * 0.30, 0.055, 0.135), 0.0)
	# Dark mouth slot + two ivory teeth.
	_part(_body_root, PixelArt.box(Vector3(tx * 0.62, 0.036, 0.075)), dark, Vector3(0.0, h + 0.086, tz * 0.83), Vector3.ZERO, Vector3.ONE, "Mouth")
	for side in [-1.0, 1.0]:
		_part(_body_root, PixelArt.box(Vector3(0.052, 0.04, 0.055)), _m(Color("#f4ecd2")), Vector3(float(side) * tx * 0.20, h + 0.092, tz * 0.845), Vector3.ZERO, Vector3.ONE, "Tooth")
	# Mossy warts clustered on the back half.
	var wart_a := _glow(accent.lerp(body_color, 0.35), 0.9)
	var wart_b := _m(body_color.lightened(0.34))
	_part(_body_root, PixelArt.sphere(0.105, 6, 3), wart_b, Vector3(-tx * 0.50, h + 0.105, -tz * 0.50), Vector3.ZERO, Vector3(1.0, 0.62, 1.0), "Wart")
	_part(_body_root, PixelArt.sphere(0.082, 6, 3), wart_a, Vector3(tx * 0.40, h + 0.105, -tz * 0.58), Vector3.ZERO, Vector3(1.0, 0.62, 1.0), "Wart")
	_part(_body_root, PixelArt.sphere(0.065, 5, 2), wart_b, Vector3(tx * 0.05, h + 0.11, -tz * 0.72), Vector3.ZERO, Vector3(1.0, 0.62, 1.0), "Wart")
	# Tucked ear horns (vertical, they never widen the hit footprint).
	var dark_green := _m(body_color.darkened(0.42))
	for side in [-1.0, 1.0]:
		_part(_body_root, PixelArt.cone(0.095, 0.34, 5), dark_green, Vector3(float(side) * tx * 0.70, h + 0.22, -tz * 0.36), Vector3(0, 0, -12.0 * float(side)), Vector3.ONE, "EarHorn")


# ---------------------------------------------------------------------------
# Skitter - quick magenta arrowhead with an apex-down triangle footprint
# ---------------------------------------------------------------------------
func _build_skitter() -> void:
	var accent: Color = accent_color
	var dark := _m(Color("#2b0b2a"))
	var bone := _m(Color("#f0e4cf"))
	var eye := _glow(accent, 3.4)
	_core_mat = eye
	_boss_eye_mat = eye
	var h: float = 1.12
	_build_shell(h, 0.69)
	_add_top_panel(h, 0.47, body_color.darkened(0.12), "ChevronPanel")
	var ext: Vector2 = _shape_extents()
	# Eyes follow the converging triangle edges, so they stay inside the top plate.
	_add_eye_pair(eye, dark, ext.x * 0.23, h + 0.088, ext.y * 0.42, Vector3(0.145, 0.055, 0.092), 22.0)
	# Small dark mouth and two ivory fangs near the apex.
	_part(_body_root, PixelArt.box(Vector3(0.235, 0.038, 0.068)), dark, Vector3(0.0, h + 0.088, ext.y * 0.68), Vector3.ZERO, Vector3.ONE, "Mouth")
	for side in [-1.0, 1.0]:
		_part(_body_root, PixelArt.box(Vector3(0.046, 0.042, 0.052)), bone, Vector3(float(side) * 0.07, h + 0.094, ext.y * 0.69), Vector3.ZERO, Vector3.ONE, "Fang")
	# Three dorsal spines shrink toward the tail: sharp, readable silhouette.
	var spine_mat := _m(body_color.darkened(0.22))
	var spine_hi := _glow(accent.lerp(body_color, 0.5), 1.1)
	_part(_body_root, PixelArt.cone(0.125, 0.42, 4), spine_mat, Vector3(0.0, h + 0.28, -ext.y * 0.43), Vector3.ZERO, Vector3.ONE, "DorsalSpine")
	_part(_body_root, PixelArt.cone(0.095, 0.31, 4), spine_hi, Vector3(-ext.x * 0.35, h + 0.235, -ext.y * 0.33), Vector3(0, 0, 18), Vector3.ONE, "DorsalSpine")
	_part(_body_root, PixelArt.cone(0.095, 0.31, 4), spine_hi, Vector3(ext.x * 0.35, h + 0.235, -ext.y * 0.33), Vector3(0, 0, -18), Vector3.ONE, "DorsalSpine")


# ---------------------------------------------------------------------------
# Stonebrute (and BOG TYRANT) - heavy square block with an ember core
# ---------------------------------------------------------------------------
func _build_brute() -> void:
	var accent: Color = accent_color
	var dark := _m(body_color.darkened(0.62))
	var bone := _m(Color("#eadfc8"))
	var eye := _glow(accent, 3.3)
	_core_mat = _glow(accent, 3.2)
	_core_mat2 = _glow(accent.lightened(0.42), 4.0)
	_boss_eye_mat = eye
	var h: float = 2.00 if is_boss else 1.76
	var top_scale: float = 0.82
	_build_shell(h, top_scale)
	_add_top_panel(h, 0.62, body_color.lightened(0.045), "InnerPanel")
	var ext: Vector2 = _shape_extents()
	var tx: float = ext.x * top_scale
	var tz: float = ext.y * top_scale
	# Four heavy corner studs sitting just inside the square.
	var stud_mat := _m(body_color.darkened(0.46))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_part(_body_root, PixelArt.box(Vector3(0.19, 0.105, 0.19)), stud_mat, Vector3(float(sx) * tx * 0.78, h + 0.082, float(sz) * tz * 0.78), Vector3(0, 45, 0), Vector3.ONE, "CornerStud")
			_part(_body_root, PixelArt.box(Vector3(0.09, 0.115, 0.09)), eye, Vector3(float(sx) * tx * 0.78, h + 0.10, float(sz) * tz * 0.78), Vector3(0, 45, 0), Vector3.ONE, "CornerRivet")
	# Big ember diamond core in the middle of the top plate.
	var core_pos := Vector3(0.0, h + 0.115, -0.02)
	_part(_body_root, PixelArt.box(Vector3(0.56, 0.10, 0.56)), dark, core_pos, Vector3(0, 45, 0), Vector3.ONE, "CoreFrame")
	_part(_body_root, PixelArt.box(Vector3(0.40, 0.13, 0.40)), _core_mat, core_pos, Vector3(0, 45, 0), Vector3.ONE, "Core")
	_part(_body_root, PixelArt.box(Vector3(0.22, 0.145, 0.22)), _core_mat2, core_pos, Vector3(0, 45, 0), Vector3.ONE, "CoreHeart")
	# Eyes + low brow on the front edge.
	_add_eye_pair(eye, dark, tx * 0.38, h + 0.094, tz * 0.60, Vector3(tx * 0.26, 0.06, 0.115), 0.0)
	_part(_body_root, PixelArt.box(Vector3(tx * 0.72, 0.05, 0.075)), dark, Vector3(0.0, h + 0.085, tz * 0.80), Vector3.ZERO, Vector3.ONE, "MouthSlot")
	for side in [-1.0, 1.0]:
		_part(_body_root, PixelArt.box(Vector3(0.055, 0.07, 0.055)), bone, Vector3(float(side) * tx * 0.19, h + 0.095, tz * 0.815), Vector3.ZERO, Vector3.ONE, "Tusk")
	if is_boss:
		# Boss crown: four tall corner pylons + a glowing octagonal ring around the core.
		_part(_body_root, PixelArt.polygon_ring(HitShape.regular_polygon(8, 0.60), 0.032, h + 0.09), _glow(accent, 2.4), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "BossCoreRing")
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_part(_body_root, PixelArt.cone(0.11, 0.40, 4), _glow(accent, 1.4), Vector3(float(sx) * tx * 0.80, h + 0.28, float(sz) * tz * 0.80), Vector3.ZERO, Vector3.ONE, "BossPylon")


# ---------------------------------------------------------------------------
# Thorncast (and THORN ORACLE) - diamond caster with an amber arrow motif
# ---------------------------------------------------------------------------
func _build_thorncast() -> void:
	var accent: Color = accent_color
	var dark := _m(Color("#1c2a19"))
	var bone := _m(Color("#f0e6c8"))
	var eye := _glow(accent, 3.4)
	var lime := _glow(Color("#d7ff6b"), 1.7)
	_core_mat = eye
	_boss_eye_mat = eye
	var h: float = 1.58 if is_boss else 1.38
	var top_scale: float = 0.68
	_build_shell(h, top_scale)
	_add_top_panel(h, 0.46, body_color.darkened(0.10), "DiamondPanel")
	var ext: Vector2 = _shape_extents()
	var tx: float = ext.x * top_scale
	var tz: float = ext.y * top_scale
	_add_eye_pair(eye, dark, tx * 0.43, h + 0.09, tz * 0.27, Vector3(tx * 0.36, 0.058, 0.095), 14.0)
	# Arrow laid across the top diamond: shaft points toward the player (+Z).
	_part(_body_root, PixelArt.box(Vector3(0.058, 0.06, tz * 0.78)), bone, Vector3(0.0, h + 0.10, -tz * 0.20), Vector3.ZERO, Vector3.ONE, "ArrowShaft")
	_part(_body_root, PixelArt.cone(0.115, 0.26, 4), eye, Vector3(0.0, h + 0.115, tz * 0.35), Vector3(82, 0, 0), Vector3.ONE, "ArrowHead")
	# Bow limbs fan out to the left/right inside the diamond shoulders.
	for side in [-1.0, 1.0]:
		_part(_body_root, PixelArt.box(Vector3(0.055, 0.065, tz * 0.58)), dark, Vector3(float(side) * tx * 0.52, h + 0.092, tz * 0.04), Vector3(0, -24.0 * float(side), 0), Vector3.ONE, "BowLimb")
		_part(_body_root, PixelArt.box(Vector3(0.12, 0.06, 0.12)), lime, Vector3(float(side) * tx * 0.50, h + 0.098, -tz * 0.36), Vector3(0, 45, 0), Vector3.ONE, "Rune")
	# Feather fletching near the rear point.
	for side in [-1.0, 1.0]:
		_part(_body_root, PixelArt.box(Vector3(0.15, 0.055, 0.055)), bone, Vector3(float(side) * 0.09, h + 0.102, -tz * 0.50), Vector3(0, 38.0 * float(side), 0), Vector3.ONE, "Fletching")
	if is_boss:
		_part(_body_root, PixelArt.polygon_ring(HitShape.regular_polygon(8, 0.42), 0.028, h + 0.09), _glow(accent, 2.2), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "BossCoreRing")
		for side in [-1.0, 1.0]:
			_part(_body_root, PixelArt.cone(0.085, 0.34, 4), eye, Vector3(float(side) * tx * 0.68, h + 0.22, 0.0), Vector3.ZERO, Vector3.ONE, "BossObelisk")
		_part(_body_root, PixelArt.cone(0.08, 0.30, 4), eye, Vector3(0.0, h + 0.20, -tz * 0.70), Vector3.ZERO, Vector3.ONE, "BossObelisk")


# ---------------------------------------------------------------------------
# Gloamjelly / Motejelly - round faceted bumpers with a glowing nucleus
# ---------------------------------------------------------------------------
func _build_gloamjelly(small: bool) -> void:
	var accent: Color = accent_color
	var r: float = radius
	var dark := _m(body_color.darkened(0.66))
	var hi := _m(body_color.lightened(0.52), {"roughness": 0.28, "specular": 0.7})
	var eye_glow := _glow(accent, 3.2)
	_core_mat = _glow(accent, 3.1)
	_boss_eye_mat = eye_glow
	var h: float = 0.78 if small else 1.18
	var top_scale: float = 0.78
	_build_shell(h, top_scale)
	var tr: float = r * top_scale
	# Inner glassy disc + central nucleus.
	_part(_body_root, PixelArt.polygon_plate(HitShape.regular_polygon(24, tr * 0.62), h + 0.066), _m(body_color.lightened(0.08), {"roughness": 0.35, "specular": 0.6}), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "InnerDisc")
	var nucleus_r: float = 0.24 * tr / 0.46
	_part(_body_root, PixelArt.sphere(nucleus_r, 8, 4), _core_mat, Vector3(0.0, h + 0.075 + nucleus_r * 0.35, 0.02), Vector3.ZERO, Vector3(1.0, 0.62, 1.0), "Nucleus")
	_part(_body_root, PixelArt.torus(nucleus_r * 1.28, nucleus_r * 1.58, 12, 4), _glow(accent, 1.7), Vector3(0.0, h + 0.082, 0.02), Vector3.ZERO, Vector3.ONE, "NucleusRing")
	# Dark jelly eyes near the front edge.
	_add_eye_pair(hi, dark, tr * 0.34, h + 0.086, tr * 0.42, Vector3(tr * 0.36, 0.05, 0.085), 16.0)
	# Trapped bubbles around the ring.
	for i in 3:
		var ang: float = 2.1 + float(i) * 1.75
		var br: float = tr * (0.16 if i != 1 else 0.11)
		_part(_body_root, PixelArt.sphere(br, 6, 3), hi, Vector3(cos(ang) * tr * 0.66, h + 0.095, -0.02 + sin(ang) * tr * 0.62), Vector3.ZERO, Vector3(1.0, 0.55, 1.0), "Bubble")
	# Two crown droplets hovering above the nucleus.
	for side in [-1.0, 1.0]:
		_part(_body_root, PixelArt.cone(0.055, 0.19, 4), eye_glow, Vector3(float(side) * tr * 0.33, h + 0.22, -tr * 0.10), Vector3.ZERO, Vector3.ONE, "CrownMote")


# ---------------------------------------------------------------------------
# Sporevent - rooted spawner pod with a tall rectangular footprint
# ---------------------------------------------------------------------------
func _build_sporevent() -> void:
	var accent: Color = accent_color
	var dark := _m(body_color.darkened(0.62))
	var bone := _m(Color("#d6c9f7"))
	var glow_hi := accent.lerp(Color("#ff7ad9"), 0.55)
	var vent := _glow(accent, 3.2)
	var spore := _glow(glow_hi, 2.8)
	_core_mat = vent
	_core_mat2 = spore
	_boss_eye_mat = vent
	var h: float = 1.86
	var top_scale: float = 0.80
	_build_shell(h, top_scale)
	_add_top_panel(h, 0.64, body_color.darkened(0.14), "PodPanel")
	var ext: Vector2 = _shape_extents()
	var tx: float = ext.x * top_scale
	var tz: float = ext.y * top_scale
	# Central breathing vent: dark rim, glowing throat, pale spore core.
	_part(_body_root, PixelArt.torus(0.25, 0.37, 12, 5), dark, Vector3(0.0, h + 0.115, 0.0), Vector3.ZERO, Vector3.ONE, "VentRim")
	_part(_body_root, PixelArt.sphere(0.235, 9, 4), vent, Vector3(0.0, h + 0.10, 0.0), Vector3.ZERO, Vector3(1.0, 0.55, 1.0), "VentGlow")
	_part(_body_root, PixelArt.sphere(0.12, 7, 3), spore, Vector3(0.0, h + 0.155, 0.0), Vector3.ZERO, Vector3(1.0, 0.72, 1.0), "VentCore")
	# Four corner puff vents: dark cones with small glowing spore tips.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var vx: float = float(sx) * tx * 0.62
			var vz: float = float(sz) * tz * 0.62
			_part(_body_root, PixelArt.cone(0.11, 0.30, 5), dark, Vector3(vx, h + 0.20, vz), Vector3(0, 0, -10.0 * float(sx)), Vector3.ONE, "VentPylon")
			_part(_body_root, PixelArt.sphere(0.075, 6, 3), spore, Vector3(vx, h + 0.37, vz), Vector3.ZERO, Vector3(1.0, 0.9, 1.0), "VentTip")
	# Bone ribs across the front/back shoulders.
	for zr in [-tz * 0.72, tz * 0.76]:
		_part(_body_root, PixelArt.box(Vector3(tx * 0.62, 0.055, 0.07)), bone, Vector3(0.0, h + 0.085, zr), Vector3.ZERO, Vector3.ONE, "BoneRib")
	# Eyes midway between centre and front edge.
	_add_eye_pair(vent, dark, tx * 0.42, h + 0.09, tz * 0.46, Vector3(tx * 0.30, 0.052, 0.075), 0.0)


# ---------------------------------------------------------------------------
# Sporeling - tiny hopping hexagon capped with glowing spores
# ---------------------------------------------------------------------------
func _build_sporeling() -> void:
	var accent: Color = accent_color
	var dark := _m(Color("#3b1a22"))
	var stem_hi := _m(body_color.lightened(0.48))
	var spot := _glow(accent, 3.2)
	_core_mat = spot
	_boss_eye_mat = spot
	var h: float = 0.76
	var top_scale: float = 0.76
	_build_shell(h, top_scale)
	_add_top_panel(h, 0.54, body_color.lightened(0.10), "CapPanel")
	var ext: Vector2 = _shape_extents()
	var tr: float = ext.x * top_scale
	# Glowing cap spots around the hexagon.
	for i in 4:
		var ang: float = deg_to_rad(45.0 + float(i) * 90.0)
		var rad: float = tr * 0.60
		_part(_body_root, PixelArt.sphere(0.07, 6, 3), spot, Vector3(cos(ang) * rad, h + 0.098, sin(ang) * rad), Vector3.ZERO, Vector3(1.0, 0.55, 1.0), "CapSpot")
	# Eyes + tiny mouth on the front half.
	_add_eye_pair(dark, dark, tr * 0.30, h + 0.086, tr * 0.50, Vector3(0.095, 0.05, 0.07), 0.0)
	_part(_body_root, PixelArt.box(Vector3(0.11, 0.035, 0.055)), dark, Vector3(0.0, h + 0.088, tr * 0.72), Vector3.ZERO, Vector3.ONE, "Mouth")
	# Little stem gills at the rear.
	for side in [-1.0, 1.0]:
		_part(_body_root, PixelArt.cone(0.055, 0.24, 4), stem_hi, Vector3(float(side) * tr * 0.42, h + 0.17, -tr * 0.35), Vector3(-22, 0, 12.0 * float(side)), Vector3.ONE, "StemGill")


# ---------------------------------------------------------------------------
# Gravemaw - final octagonal colossus with a burning core and bone mask
# ---------------------------------------------------------------------------
func _build_gravemaw() -> void:
	var robe := _m(Color("#3a2e78"), {"roughness": 0.74, "emission": Color("#3a2e78"), "energy": 0.26})
	var armor := Color("#443589")
	var armor_hi := _m(Color("#7662d6"), {"roughness": 0.58, "emission": Color("#5f4bc0"), "energy": 0.28})
	var deep := _m(Color("#1c163d"))
	var bone := _m(Color("#d6c9f7"))
	var bone_hi := _m(Color("#efe8ff"))
	_core_mat = _glow(Color("#ff4fd8"), 3.6)
	_core_mat2 = _glow(Color("#ffe0fb"), 4.2)
	var eye := _glow(Color("#ff62e4"), 3.8)
	_boss_eye_mat = eye
	var h: float = 2.78
	var top_scale: float = 0.80
	var poly: PackedVector2Array = _shape_polygon(true)
	_part(_body_root, PixelArt.prism(poly, 0.08, h), robe, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "Body")
	# Massive diagonal armor bands on the wall (thin raised strips, no footprint change).
	var cap: PackedVector2Array = HitShape.scaled_polygon(poly, top_scale)
	_part(_body_root, PixelArt.prism(cap, h, h + 0.06), armor_hi, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "TopPlate")
	_part(_body_root, PixelArt.polygon_ring(cap, 0.033, h + 0.075), _glow(Color("#9b83e8"), 1.8), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "TopTrim")
	_part(_body_root, PixelArt.polygon_plate(HitShape.regular_polygon(8, 0.80), h + 0.068), _m(armor.darkened(0.16)), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "InnerOctagon")
	var tr: float = 1.04
	# Corner pylons around the octagon rim.
	for i in 4:
		var ang: float = deg_to_rad(45.0 + float(i) * 90.0)
		var px: float = cos(ang) * tr * 0.74
		var pz: float = sin(ang) * tr * 0.74
		_part(_body_root, PixelArt.cone(0.095, 0.32, 4), deep, Vector3(px, h + 0.21, pz), Vector3.ZERO, Vector3.ONE, "CornerPylon")
		_part(_body_root, PixelArt.sphere(0.06, 5, 2), eye, Vector3(px, h + 0.38, pz), Vector3.ZERO, Vector3.ONE, "PylonRune")
	# Giant burning core: dark diamond frame, glowing diamond, bright heart.
	var core_pos := Vector3(0.0, h + 0.125, -0.05)
	_part(_body_root, PixelArt.polygon_ring(HitShape.regular_polygon(8, 0.62), 0.032, h + 0.085), _glow(Color("#b69cff"), 1.8), Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "CoreRing")
	_part(_body_root, PixelArt.box(Vector3(0.68, 0.11, 0.68)), deep, core_pos, Vector3(0, 45, 0), Vector3.ONE, "CoreFrame")
	_part(_body_root, PixelArt.box(Vector3(0.50, 0.14, 0.50)), _core_mat, core_pos, Vector3(0, 45, 0), Vector3.ONE, "Core")
	_part(_body_root, PixelArt.box(Vector3(0.26, 0.17, 0.26)), _core_mat2, core_pos, Vector3(0, 45, 0), Vector3.ONE, "CoreHeart")
	# Bone mask plate + hollow eye sockets + glowing pupils.
	_part(_body_root, PixelArt.box(Vector3(0.88, 0.085, 0.40)), bone, Vector3(0.0, h + 0.10, 0.67), Vector3.ZERO, Vector3.ONE, "BoneMask")
	_part(_body_root, PixelArt.box(Vector3(0.56, 0.06, 0.11)), bone_hi, Vector3(0.0, h + 0.13, 0.78), Vector3.ZERO, Vector3.ONE, "BoneBrow")
	for side in [-1.0, 1.0]:
		_part(_body_root, PixelArt.box(Vector3(0.255, 0.052, 0.115)), deep, Vector3(float(side) * 0.215, h + 0.13, 0.70), Vector3(0, -10.0 * float(side), 0), Vector3.ONE, "EyeSocket")
		_part(_body_root, PixelArt.box(Vector3(0.16, 0.058, 0.07)), eye, Vector3(float(side) * 0.215, h + 0.158, 0.735), Vector3(0, -10.0 * float(side), 0), Vector3.ONE, "Eye")
	# Fanged cut-outs along the mask front.
	for i in 3:
		_part(_body_root, PixelArt.box(Vector3(0.06, 0.06, 0.055)), deep, Vector3(float(i - 1) * 0.155, h + 0.09, 0.885), Vector3(0, 45, 0), Vector3.ONE, "MaskFang")
	# Crown of crystal shards near the rear point.
	for i in 3:
		var ch: float = 0.50 if i == 1 else 0.34
		_part(_body_root, PixelArt.cone(0.105, ch, 4), _core_mat if i != 1 else _core_mat2, Vector3(float(i - 1) * 0.24, h + 0.09 + ch * 0.5, -0.56), Vector3.ZERO, Vector3.ONE, "CrownCrystal")
	# Dark under-light around the core.
	var l := OmniLight3D.new()
	l.name = "CoreLight"
	l.light_color = Color("#ff5cd8")
	l.light_energy = 1.5
	l.omni_range = 6.0
	l.omni_attenuation = 1.6
	l.position = Vector3(0.0, 2.3, 0.7)
	add_child(l)
	_core_light = l


# ---------------------------------------------------------------------------
# Damage / status API
# ---------------------------------------------------------------------------
func is_slowed() -> bool:
	return slow_timer > 0.0


# ---------------------------------------------------------------------------
# Phase 2 status API (used by effect components, HUD and tests)
# ---------------------------------------------------------------------------
func add_status(status_id: String, stacks: int = 1, duration: float = 1.0, data: Dictionary = {}) -> void:
	if is_dead or status_id == "":
		return
	var existing: Dictionary = statuses.get(status_id, {})
	if existing.is_empty():
		statuses[status_id] = {
			"stacks": maxi(0, stacks),
			"timer": maxf(0.0, duration),
			"timer_total": maxf(0.0, duration),
			"data": data.duplicate(true),
			"tick_timer": 0.0,
		}
		return
	existing["stacks"] = int(existing.get("stacks", 0)) + maxi(0, stacks)
	existing["timer"] = maxf(float(existing.get("timer", 0.0)), duration)
	existing["timer_total"] = maxf(float(existing.get("timer_total", 0.0)), duration)
	var merged: Dictionary = existing.get("data", {})
	for k in data.keys():
		merged[k] = data[k]
	existing["data"] = merged


func get_status(status_id: String) -> Dictionary:
	return statuses.get(status_id, {})


func has_status(status_id: String) -> bool:
	return statuses.has(status_id)


func is_frozen() -> bool:
	return statuses.has("frozen")


func clear_statuses() -> void:
	statuses.clear()


func status_list() -> Array:
	var out: Array = []
	for id in statuses.keys():
		var st: Dictionary = statuses[id]
		out.append({
			"id": str(id),
			"stacks": int(st.get("stacks", 0)),
			"timer": float(st.get("timer", 0.0)),
			"timer_total": float(st.get("timer_total", 0.0)),
		})
	return out


func _update_statuses(delta: float) -> void:
	if statuses.is_empty():
		return
	for id in statuses.keys().duplicate():
		var status: Dictionary = statuses.get(id, {})
		if status.is_empty():
			continue
		status["timer"] = float(status.get("timer", 0.0)) - delta
		if combat != null and combat.events != null:
			combat.events.tick_status(self, str(id), status, delta)
		if is_dead:
			return
		if float(status.get("timer", 0.0)) <= 0.0:
			statuses.erase(id)


func apply_slow(factor: float, duration: float) -> void:
	if is_dead:
		return
	var f: float = max(factor, 0.82) if is_boss else factor
	slow_factor = min(slow_factor if slow_timer > 0.0 else 1.0, f)
	slow_timer = max(slow_timer, duration)


func apply_knockback(dir: Vector2, force: float) -> void:
	if is_dead:
		return
	var resist: float = definition.kb_resist if definition != null else 0.0
	kb += dir.normalized() * force * (1.0 - resist)


func stagger(seconds: float) -> void:
	if is_dead:
		return
	windup_left = 0.0
	_lunge_left = 0.0
	kb = Vector2.ZERO
	attack_timer = max(attack_timer, seconds)
	if _ring != null:
		_ring.visible = false


func take_damage_info(damage_info: Dictionary) -> float:
	## Unified DamageInfo entry (source, base_damage, multiplier, is_critical, tags,
	## status_effects, aoe_radius, knockback). Frozen targets take bonus damage.
	if is_dead:
		return 0.0
	last_damage_info = damage_info.duplicate(true)
	var base: float = float(damage_info.get("base_damage", 0.0))
	var mult: float = float(damage_info.get("multiplier", 1.0))
	var applied: float = maxf(0.0, base * mult)
	if bool(damage_info.get("is_critical", false)):
		applied *= float(CombatData.CRIT_MULTIPLIER)
	if has_status("frozen"):
		var frozen_data: Dictionary = get_status("frozen").get("data", {})
		applied *= 1.0 + maxf(0.0, float(frozen_data.get("bonus", 0.0)))
	var raw_effects = damage_info.get("status_effects", [])
	if raw_effects is Array:
		for st in raw_effects:
			if st is Dictionary and st.has("id"):
				add_status(str(st.id), int(st.get("stacks", 1)), float(st.get("duration", 1.0)), st.get("data", {}))
	hp = maxf(0.0, hp - applied)
	if is_boss and hp > 0.0:
		_update_boss_phase_from_ratio()
	_trigger_flash()
	var kb = damage_info.get("knockback", Vector2.ZERO)
	if kb is Vector2 and kb.length_squared() > 0.0001:
		apply_knockback(kb.normalized(), kb.length())
	if hp <= 0.0:
		_die()
	return applied


## Legacy numeric wrapper (Nova Ward / older tools). Converts to DamageInfo.
func take_damage(amount: float, _source: String = "", dir: Vector2 = Vector2.ZERO, kb_force: float = 0.0) -> float:
	var kb := Vector2.ZERO
	if kb_force > 0.0 and dir.length_squared() > 0.0001:
		kb = dir.normalized() * kb_force
	return take_damage_info({
		"source": _source, "base_damage": amount, "multiplier": 1.0, "is_critical": false,
		"tags": [], "status_effects": [], "aoe_radius": 0.0, "knockback": kb,
	})


func _trigger_flash() -> void:
	if is_dead:
		return
	hit_flash_left = 0.045
	_hit_punch = 1.0
	# No full-material white overlay: keeps enemies readable when many balls hit at once.
	# _flash_on / _flash_mat stay for future buffs/status tints.


func _clear_flash() -> void:
	if not _flash_on:
		return
	_flash_on = false
	for mi in _flash_parts:
		if is_instance_valid(mi):
			mi.material_override = mi.get_meta("base_mat")


func _die() -> void:
	if is_dead:
		return
	is_dead = true
	_clear_flash()
	_ring.visible = false
	if _shadow != null:
		_shadow.visible = false
	if _outline != null:
		_outline.visible = false
	died.emit(self)
	var base_scale: float = definition.scale if definition != null else 1.0
	var tw := create_tween()
	tw.tween_property(_pivot, "scale", Vector3(base_scale * 0.08, base_scale * 0.04, base_scale * 0.08), 0.45 if is_boss else 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_pivot, "rotation_degrees:z", 160.0 if not is_boss else 45.0, 0.45 if is_boss else 0.2)
	tw.tween_callback(queue_free)


# ---------------------------------------------------------------------------
# Phase 3 AI: melee / ranged / spawner / three-phase boss
# ---------------------------------------------------------------------------
func _phase_def() -> Dictionary:
	if definition == null or definition.boss_phases.is_empty():
		return {}
	return definition.phase_def(boss_phase - 1)


func get_phase_color() -> Color:
	var ph: Dictionary = _phase_def()
	if ph.is_empty():
		return bar_color
	return ph.get("bar_color", bar_color)


func _apply_boss_phase_visual(phase: Dictionary) -> void:
	var core_col: Color = phase.get("core_color", Color("#ff4fd8"))
	if _core_mat != null:
		_core_mat.albedo_color = core_col
		_core_mat.emission = core_col
	if _core_mat2 != null:
		_core_mat2.albedo_color = core_col.lightened(0.45)
		_core_mat2.emission = core_col.lightened(0.45)
	if _boss_eye_mat != null:
		_boss_eye_mat.albedo_color = core_col.lightened(0.2)
		_boss_eye_mat.emission = core_col.lightened(0.2)
	if _core_light != null:
		_core_light.light_color = core_col


func _update_boss_phase_from_ratio() -> void:
	if not is_boss or definition == null or definition.boss_phases.size() <= 1:
		return
	var ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	var target: int = 1
	for i in range(1, definition.boss_phases.size()):
		if ratio <= float(definition.boss_phases[i].get("threshold", 0.0)):
			target = i + 1
	if target > boss_phase:
		_enter_phase(target)


func _enter_phase(new_phase: int) -> void:
	boss_phase = clampi(new_phase, 1, boss_phase_count)
	var phase: Dictionary = _phase_def()
	bar_color = phase.get("bar_color", bar_color)
	body_color = phase.get("bar_color", body_color)
	_apply_boss_phase_visual(phase)
	windup_left = 0.0
	_ring.visible = false
	attack_timer = maxf(attack_timer, 0.35)
	special_timer = maxf(0.9, float(phase.get("shot_interval", 3.0)) * 0.55)
	var summon_interval: float = float(phase.get("summon_interval", 0.0))
	summon_timer = summon_interval if summon_interval > 0.0 else 0.0
	var enter_sum: Dictionary = phase.get("enter_summon", {})
	if not enter_sum.is_empty():
		_summon_adds(str(enter_sum.get("kind", "")), int(enter_sum.get("count", 2)))
	_spawn_pulse = 1.0
	if combat != null and combat.events != null:
		combat.events.trigger("on_boss_phase_changed", {
			"enemy": self, "phase": boss_phase, "max_phase": boss_phase_count,
			"name": str(phase.get("name", "階段")), "color": bar_color,
		})


func _fire_boss_pattern(phase: Dictionary) -> void:
	if combat == null or combat.projectiles == null:
		return
	var player = combat.player
	if player == null:
		return
	var spec: Dictionary = phase.get("shot_pattern", {})
	if spec.is_empty():
		return
	var dmg: float = damage * float(phase.get("damage_mult", 1.0))
	combat.projectiles.fire_pattern(
		Vector2(position.x, position.z),
		Vector2(float(player.position.x), float(player.position.z)),
		spec, dmg, definition.id, int(get_instance_id()), definition.accent_color
	)
	combat._sfx("enemy_shot", 0.72)


func _summon_adds(kind: String, count: int) -> void:
	if combat == null or kind == "" or count <= 0:
		return
	if combat.get_enemies().size() >= 28:
		return
	var half: float = lane_half()
	var zb: Vector2 = Vector2(CombatData.ENEMY_ZONE_MIN_Z, CombatData.ENEMY_ZONE_MAX_Z)
	if combat.has_method("get_enemy_zone_bounds"):
		zb = combat.get_enemy_zone_bounds()
	var spawned_n: int = 0
	for i in count:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var row: float = float(int(i / 2)) * 0.55
		var px: float = clampf(float(position.x) + side * (1.15 + row), -half + 0.7, half - 0.7)
		var pz: float = clampf(float(position.z) + 0.35 + row, zb.x + 0.2, zb.y - 0.4)
		var e = combat.spawn_enemy_at(kind, Vector2(px, pz), {"summoned": true, "summoner_id": int(get_instance_id())})
		if e != null:
			spawned_n += 1
	if spawned_n > 0 and combat.events != null:
		combat.events.trigger("on_enemy_summon", {"enemy": self, "kind": kind, "count": spawned_n, "boss_phase": boss_phase})


func _count_living_adds(add_kind: String) -> int:
	var n: int = 0
	if combat == null:
		return 0
	for e in combat.get_enemies():
		if e != null and is_instance_valid(e) and not e.is_dead and str(e.kind) == add_kind:
			n += 1
	return n


func _melee_strike(phase: Dictionary) -> void:
	if combat == null or str(combat.state) != "playing":
		return
	var player = combat.player
	if player == null or not bool(player.alive):
		return
	var dir := Vector2(float(player.position.x) - position.x, float(player.position.z) - position.z).normalized()
	var dmg: float = damage * float(phase.get("damage_mult", 1.0))
	var info: Dictionary = combat.events.make_damage({
		"source": definition.id, "source_uid": int(get_instance_id()),
		"base_damage": dmg, "multiplier": 1.0, "is_critical": false,
		"tags": ["enemy", "melee"], "status_effects": [], "aoe_radius": 0.0,
		"knockback": dir * 1.2, "origin": Vector2(position.x, position.z),
	})
	combat.events.trigger("on_enemy_attack", {
		"enemy": self, "kind": definition.id, "attack": "melee", "damage_info": info,
	})
	combat.damage_player_info(info)


func _fire_ranged_attack() -> void:
	if combat == null or combat.projectiles == null:
		return
	var player = combat.player
	if player == null or not bool(player.alive):
		return
	var pat: Dictionary = definition.ranged.get("pattern", {})
	combat.projectiles.fire_pattern(
		Vector2(position.x, position.z),
		Vector2(float(player.position.x), float(player.position.z)),
		pat, damage, definition.id, int(get_instance_id()), definition.accent_color
	)
	combat._sfx("enemy_shot", 1.25)


func _apply_kb_and_place(pos2: Vector2, delta: float) -> void:
	pos2 += kb * delta
	kb *= exp(-6.5 * delta)
	if kb.length_squared() < 0.001:
		kb = Vector2.ZERO
	_clamp_and_place(pos2)


func _process_melee(delta: float, phase: Dictionary) -> void:
	var player: Node3D = combat.player
	if player == null:
		return
	var pos2 := Vector2(position.x, position.z)
	var ppos := Vector2(float(player.position.x), float(player.position.z))
	var to_player := ppos - pos2
	var dist: float = to_player.length()
	var range_now: float = attack_range()
	var phase_speed: float = float(phase.get("speed_mult", 1.0))
	var interval_mult: float = float(phase.get("attack_interval_mult", 1.0))
	var moving: float = 0.0
	var speed_mult: float = _vis_speed_mult

	if windup_left > 0.0:
		windup_left -= delta
		if windup_left <= 0.0:
			_ring.visible = false
			windup_left = 0.0
			if dist <= range_now + 0.42 and str(combat.state) == "playing":
				_melee_strike(phase)
				_lunge_left = 0.24
				attack_timer = float(definition.attack_interval) * interval_mult
			else:
				attack_timer = 0.5
			_apply_kb_and_place(pos2, delta)
			_vis_moving = 0.0
			return
	else:
		attack_timer = maxf(0.0, attack_timer - delta)
		if attack_timer <= 0.0 and dist <= range_now:
			windup_left = windup_total
			_attack_started_sfx = false
			_ring.visible = true
			combat.on_enemy_windup(self)
		elif dist > range_now * 0.8:
			var dir: Vector2
			if pos2.y < ppos.y - 1.35:
				dir = Vector2(clampf(to_player.x * 0.5, -0.48, 0.48), 1.0).normalized()
			else:
				dir = to_player.normalized() if dist > 0.001 else Vector2(0, 1)
			pos2 += dir * speed * phase_speed * speed_mult * delta
			moving = 1.0
	_apply_kb_and_place(pos2, delta)
	_vis_moving = moving


func _process_ranged(delta: float) -> void:
	var player: Node3D = combat.player
	if player == null:
		return
	var pos2 := Vector2(position.x, position.z)
	var ppos := Vector2(float(player.position.x), float(player.position.z))
	var to_player := ppos - pos2
	var dist: float = to_player.length()
	if windup_left > 0.0:
		windup_left -= delta
		if windup_left <= 0.0:
			_ring.visible = false
			windup_left = 0.0
			_fire_ranged_attack()
			attack_timer = float(definition.attack_interval)
		_apply_kb_and_place(pos2, delta)
		_vis_moving = 0.0
		return
	attack_timer = maxf(0.0, attack_timer - delta)
	var hold_dist: float = maxf(1.0, attack_range())
	var retreat_dist: float = float(definition.ranged.get("retreat_dist", 2.7))
	var speed_mult: float = _vis_speed_mult
	var moving: float = 0.0
	if dist > hold_dist * 0.92:
		var dir: Vector2 = to_player.normalized() if dist > 0.001 else Vector2(0, 1)
		pos2 += dir * speed * speed_mult * delta
		moving = 1.0
	elif dist < retreat_dist:
		var back: Vector2 = (-to_player).normalized() if dist > 0.001 else Vector2(0, 1)
		pos2 += back * speed * 0.85 * speed_mult * delta
		moving = 1.0
	else:
		var strafe: float = sin(_anim_t * 1.2 + float(get_instance_id() % 7)) * 0.35
		pos2.x += strafe * speed * speed_mult * delta
		moving = 0.6 if absf(strafe) > 0.06 else 0.0
	if attack_timer <= 0.0 and dist <= hold_dist:
		windup_left = windup_total
		_attack_started_sfx = false
		_ring.visible = true
		combat.on_enemy_windup(self)
	_apply_kb_and_place(pos2, delta)
	_vis_moving = moving


func _process_spawner(delta: float) -> void:
	var player: Node3D = combat.player
	if player == null:
		return
	var pos2 := Vector2(position.x, position.z)
	var ppos := Vector2(float(player.position.x), float(player.position.z))
	var dist: float = ppos.distance_to(pos2)
	var moving: float = 0.0
	var hold_range: float = float(definition.spawner.get("hold_range", 7.0))
	if dist > hold_range:
		var dir: Vector2 = (ppos - pos2).normalized() if dist > 0.001 else Vector2(0, 1)
		pos2 += dir * speed * _vis_speed_mult * delta
		moving = 1.0
	_apply_kb_and_place(pos2, delta)
	_vis_moving = moving
	_tick_spawner_spawns(delta)


## Spawner ability timer/adds, shared by fixed-mode hold-position AI and scroll-mode marching.
func _tick_spawner_spawns(delta: float) -> void:
	if combat == null:
		return
	var player = combat.player
	if str(combat.state) != "playing" or player == null or not bool(player.alive):
		return
	spawn_timer -= delta
	if spawn_timer > 0.0:
		return
	var cfg: Dictionary = definition.spawner
	var max_total: int = int(cfg.get("max_total", 10))
	if spawned_total >= max_total:
		spawn_timer = 9999.0
		return
	var add_kind: String = str(cfg.get("kind", "sporeling"))
	var cap: int = int(cfg.get("cap", 4))
	if _count_living_adds(add_kind) >= cap:
		spawn_timer = 1.0
		return
	var offsets: Array = cfg.get("offsets", [-0.7, 0.7])
	var off_x: float = float(offsets[spawned_total % offsets.size()])
	var half: float = lane_half()
	var spawn_pos := Vector2(clampf(float(position.x) + off_x, -half + 0.7, half - 0.7), float(position.z) + 0.35)
	if combat.has_method("is_scroll_mode") and combat.is_scroll_mode() and combat.has_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			spawn_pos.y = minf(spawn_pos.y, float(sm.escape_z) - 0.35)
	var spawned = combat.spawn_enemy_at(add_kind, spawn_pos, {"summoned": true, "summoner_id": int(get_instance_id())})
	if spawned != null:
		spawned_total += 1
		spawn_timer = float(cfg.get("interval", 3.0))
		_spawn_pulse = 1.0
		if combat.events != null:
			combat.events.trigger("on_enemy_summon", {
				"enemy": self, "kind": add_kind, "count": 1, "spawned": spawned, "total": spawned_total,
			})


func _process_boss(delta: float) -> void:
	var phase: Dictionary = _phase_def()
	if phase.is_empty():
		_process_melee(delta, {})
		return
	var player = combat.player
	if player != null and bool(player.alive):
		var shot_interval: float = float(phase.get("shot_interval", 0.0))
		if shot_interval > 0.0:
			special_timer -= delta
			if special_timer <= 0.0:
				special_timer = shot_interval
				_fire_boss_pattern(phase)
		var summon_interval: float = float(phase.get("summon_interval", 0.0))
		var summon_kind: String = str(phase.get("summon_kind", ""))
		if summon_interval > 0.0 and summon_kind != "":
			summon_timer -= delta
			if summon_timer <= 0.0:
				summon_timer = summon_interval
				_summon_adds(summon_kind, int(phase.get("summon_count", 2)))
	if push_boss:
		_process_push_boss(delta, phase)
	else:
		_process_melee(delta, phase)


## Final boss (StageDirector final encounter): advance steadily toward the player's
## last line while still firing/summoning and meleeing anything in reach. The boss's
## Z position is the pressure front source; this method never changes model scale.
func _scroll_march_enabled() -> bool:
	if is_boss or combat == null or not combat.has_method("is_scroll_mode"):
		return false
	return bool(combat.is_scroll_mode())


## Scroll-mode non-boss movement: fixed lane column, always +Z straight down, no chasing,
## stopping, strafing or retreating. Ranged/spawner/melee abilities still trigger while moving.
func _process_scroll_march(delta: float) -> void:
	if combat == null:
		return
	var pos2 := Vector2(float(position.x), float(position.z) + speed * _vis_speed_mult * delta)
	_apply_kb_and_place(pos2, delta)
	_vis_moving = 1.0
	if ai == "ranged":
		_march_ranged_attack(delta)
	elif ai == "spawner":
		_tick_spawner_spawns(delta)
	else:
		_march_melee_attack(delta)


func _march_melee_attack(delta: float) -> void:
	var player = combat.player
	if player == null:
		return
	var ppos := Vector2(float(player.position.x), float(player.position.z))
	var dist: float = ppos.distance_to(Vector2(position.x, position.z))
	var range_now: float = attack_range()
	if windup_left > 0.0:
		windup_left -= delta
		if windup_left <= 0.0:
			_ring.visible = false
			windup_left = 0.0
			if dist <= range_now + 0.42 and str(combat.state) == "playing":
				_melee_strike({})
				_lunge_left = 0.24
				attack_timer = float(definition.attack_interval)
			else:
				attack_timer = 0.5
		return
	attack_timer = maxf(0.0, attack_timer - delta)
	if attack_timer <= 0.0 and dist <= range_now:
		windup_left = windup_total
		_attack_started_sfx = false
		_ring.visible = true
		combat.on_enemy_windup(self)


func _march_ranged_attack(delta: float) -> void:
	var player = combat.player
	if player == null:
		return
	var ppos := Vector2(float(player.position.x), float(player.position.z))
	var dist: float = ppos.distance_to(Vector2(position.x, position.z))
	if windup_left > 0.0:
		windup_left -= delta
		if windup_left <= 0.0:
			_ring.visible = false
			windup_left = 0.0
			_fire_ranged_attack()
			attack_timer = float(definition.attack_interval)
		return
	attack_timer = maxf(0.0, attack_timer - delta)
	var hold_dist: float = maxf(1.0, attack_range())
	if attack_timer <= 0.0 and dist <= hold_dist:
		windup_left = windup_total
		_attack_started_sfx = false
		_ring.visible = true
		combat.on_enemy_windup(self)


func _process_push_boss(delta: float, phase: Dictionary) -> void:
	var player: Node3D = combat.player
	if player == null:
		return
	var pos2 := Vector2(position.x, position.z)
	var ppos := Vector2(float(player.position.x), float(player.position.z))
	var limit_z: float = minf(push_limit_z, float(CombatData.ENEMY_ZONE_MAX_Z) - 0.25)
	pos2.y = minf(limit_z, pos2.y + push_speed * delta)
	var half_x: float = maxf(0.5, lane_half() - radius * 0.55)
	pos2.x = move_toward(pos2.x, clampf(ppos.x, -half_x, half_x), push_track_speed * delta)
	kb = Vector2.ZERO
	var dist: float = pos2.distance_to(ppos)
	var range_now: float = attack_range()
	var moving: float = 1.0 if pos2.y < limit_z - 0.001 else 0.0
	if windup_left > 0.0:
		windup_left -= delta
		if windup_left <= 0.0:
			_ring.visible = false
			windup_left = 0.0
			if dist <= range_now + 0.6 and str(combat.state) == "playing":
				_melee_strike(phase)
				_lunge_left = 0.24
				attack_timer = float(definition.attack_interval) * float(phase.get("attack_interval_mult", 1.0))
			else:
				attack_timer = 0.5
			_clamp_and_place(pos2)
			_vis_moving = moving
			return
	attack_timer = maxf(0.0, attack_timer - delta)
	if attack_timer <= 0.0 and dist <= range_now + 0.25:
		windup_left = windup_total
		_attack_started_sfx = false
		_ring.visible = true
		combat.on_enemy_windup(self)
	_clamp_and_place(pos2)
	_vis_moving = moving


# ---------------------------------------------------------------------------
# Per-frame simulation + animation
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	if combat == null or not is_instance_valid(combat):
		return
	_anim_t += delta
	_hit_punch = maxf(0.0, _hit_punch - delta * 12.0)
	_spawn_pulse = maxf(0.0, _spawn_pulse - delta * 2.6)
	if hit_flash_left > 0.0:
		hit_flash_left -= delta
		if hit_flash_left <= 0.0:
			_clear_flash()
	if _spawn_t < _spawn_dur:
		_spawn_t = min(_spawn_dur, _spawn_t + delta)
		_update_visual(delta, 0.0, 0.0, true)
		return
	if is_dead:
		_ring.visible = false
		return
	if combat.state != "playing":
		_update_visual(delta, 0.0, 0.0, true)
		_ring.visible = false
		return

	_update_statuses(delta)
	if is_dead:
		return
	if is_frozen():
		# Frozen: statuses still tick (above) but movement, attacks and windups halt.
		_update_visual(delta, 0.0, 0.12, true)
		return

	if slow_timer > 0.0:
		slow_timer = maxf(0.0, slow_timer - delta)
		if slow_timer <= 0.0:
			slow_factor = 1.0
	_lunge_left = maxf(0.0, _lunge_left - delta)

	_vis_moving = 0.0
	_vis_speed_mult = slow_factor if slow_timer > 0.0 else 1.0
	if ai == "boss":
		_process_boss(delta)
	elif _scroll_march_enabled():
		_process_scroll_march(delta)
	elif ai == "spawner":
		_process_spawner(delta)
	elif ai == "ranged":
		_process_ranged(delta)
	else:
		_process_melee(delta, {})
	_update_visual(delta, _vis_moving, _vis_speed_mult, false)


func _update_visual(delta: float, moving: float, speed_mult: float, idle_only: bool) -> void:
	var t: float = _anim_t
	var y_off: float = 0.0
	var z_off: float = 0.0
	var sx: float = 1.0
	var sy: float = 1.0
	var sz: float = 1.0
	var base_scale: float = definition.scale if definition != null else 1.0
	var appear_s: float = 1.0
	if _spawn_t < _spawn_dur:
		var a: float = clampf(_spawn_t / _spawn_dur, 0.0, 1.0)
		appear_s = 0.25 + 0.75 * (1.0 - pow(1.0 - a, 3.0))
		y_off += (1.0 - a) * 0.15
	var rate: float = maxf(0.35, speed_mult) if moving > 0.01 else 1.0
	var m: float = 1.0 if (not idle_only and moving > 0.01) else 0.35

	# Rigid prism bodies never rotate or tilt: only gentle bob/pulse keeps the
	# collision footprint visually trustworthy. All identity faces stay upright.
	match str(definition.model_id):
		"mireling":
			y_off += absf(sin(t * 6.4 * rate)) * 0.075 * m
			sy *= 1.0 + sin(t * 12.8 * rate) * 0.026 * m
			sx *= 1.0 - sin(t * 12.8 * rate) * 0.012 * m
		"skitter":
			y_off += absf(sin(t * 10.5 * rate)) * 0.12 * m
			sz *= 1.0 + sin(t * 10.5 * rate) * 0.022 * m
			sx *= 1.0 - sin(t * 10.5 * rate) * 0.018 * m
		"brute":
			y_off += absf(sin(t * 4.1 * rate)) * 0.045 * m
			sy *= 1.0 - absf(sin(t * 4.1 * rate)) * 0.024 * m
		"gravemaw":
			y_off += 0.055 + sin(t * 2.1) * 0.055
			sy *= 1.0 + sin(t * 2.1) * 0.012
		"thorncast":
			y_off += absf(sin(t * 4.6 * rate)) * 0.04 * m
			sy *= 1.0 + sin(t * 7.0 * rate) * 0.018 * m
		"gloamjelly":
			var squash: float = sin(t * 5.2 * rate)
			y_off += absf(squash) * 0.10 * m
			sy *= 1.0 + squash * 0.032 * m - 0.018 * _spawn_pulse
			sx *= 1.0 - squash * 0.02 * m + 0.018 * _spawn_pulse
			sz *= 1.0 - squash * 0.02 * m + 0.018 * _spawn_pulse
		"motejelly":
			var sq2: float = sin(t * 7.2 * rate)
			y_off += absf(sq2) * 0.09 * m
			sy *= 1.0 + sq2 * 0.03 * m
			sx *= 1.0 - sq2 * 0.018 * m
			sz *= 1.0 - sq2 * 0.018 * m
		"sporevent":
			sy *= 1.0 + sin(t * 2.4) * 0.024 + _spawn_pulse * 0.035
			sx *= 1.0 - sin(t * 2.4) * 0.016 - _spawn_pulse * 0.02
			sz *= 1.0 - sin(t * 2.4) * 0.016 - _spawn_pulse * 0.02
		"sporeling":
			y_off += 0.04 + sin(t * 5.6 * rate) * 0.085 * m
			sy *= 1.0 + sin(t * 5.6 * rate) * 0.025 * m

	# Core / vent pulses keep each monster readable while shapes stay fixed.
	match str(definition.model_id):
		"gravemaw":
			var pb: float = 1.0 + float(boss_phase - 1) * 0.3
			if _core_mat != null:
				_core_mat.emission_energy_multiplier = (3.1 + 1.1 * sin(t * 4.2)) * pb
			if _core_mat2 != null:
				_core_mat2.emission_energy_multiplier = (3.8 + 0.9 * sin(t * 5.4 + 1.0)) * pb
			if _core_light != null:
				_core_light.light_energy = 1.35 + 0.25 * sin(t * 3.6)
		"gloamjelly":
			if _core_mat != null:
				_core_mat.emission_energy_multiplier = 3.0 + 0.9 * sin(t * 6.2)
		"motejelly":
			if _core_mat != null:
				_core_mat.emission_energy_multiplier = 2.8 + 0.8 * sin(t * 7.2)
		"sporevent":
			if _core_mat != null:
				_core_mat.emission_energy_multiplier = 2.6 + 1.2 * sin(t * 3.3) + _spawn_pulse * 2.5
			if _core_mat2 != null:
				_core_mat2.emission_energy_multiplier = 2.2 + 0.9 * sin(t * 4.4 + 1.0) + _spawn_pulse * 2.0
		"sporeling":
			if _core_mat != null:
				_core_mat.emission_energy_multiplier = 2.7 + 0.7 * sin(t * 6.5)
		_:
			var bp: float = 1.0 + float(boss_phase - 1) * 0.28
			if _core_mat != null:
				_core_mat.emission_energy_multiplier = (2.9 + 0.65 * sin(t * 4.4)) * bp
			if _core_mat2 != null:
				_core_mat2.emission_energy_multiplier = (3.4 + 0.55 * sin(t * 5.2 + 1.0)) * bp

	var windup_w: float = 0.0
	if windup_left > 0.0 and windup_total > 0.0:
		windup_w = clampf(1.0 - windup_left / windup_total, 0.0, 1.0)
		var wobble: float = sin(t * 32.0) * 0.008
		sy *= 1.0 - 0.032 * windup_w + wobble
		sx *= 1.0 + 0.028 * windup_w
		sz *= 1.0 + 0.028 * windup_w
		if _ring_mat != null:
			var r: float = 0.55 + 0.35 * windup_w + 0.1 * sin(t * 26.0)
			_ring_mat.albedo_color = Color(1.0, 0.27, 0.2, r)
			var rs: float = _ring_radius * 1.15 * (0.65 + 0.35 * windup_w)
			_ring.scale = Vector3(rs, rs, rs)

	if _lunge_left > 0.0:
		var l: float = clampf(_lunge_left / 0.24, 0.0, 1.0)
		z_off += (0.24 if kind == "brute" or is_boss else 0.16) * l

	if _hit_punch > 0.0:
		sy *= 1.0 - 0.032 * _hit_punch
		sx *= 1.0 + 0.024 * _hit_punch
		sz *= 1.0 + 0.024 * _hit_punch

	_pivot.position = Vector3(0.0, y_off, z_off)
	_pivot.rotation_degrees = Vector3.ZERO
	_pivot.scale = Vector3(sx, sy, sz) * base_scale * appear_s
	if _outline_mat != null:
		var energy: float = 1.55 + 0.20 * sin(t * 3.1) + 1.5 * windup_w + 1.2 * _hit_punch + 0.5 * _spawn_pulse
		_outline_mat.emission_energy_multiplier = energy
	if _arm_l != null:
		_arm_l.rotation_degrees = Vector3.ZERO
	if _arm_r != null:
		_arm_r.rotation_degrees = Vector3.ZERO
