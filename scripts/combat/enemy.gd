extends Node3D
## Original low-poly enemy archetypes. Models are assembled in code from primitives,
## pixel-speckled materials and emissive accents. Gameplay runs on the XZ plane.
## Phase 3: definitions come from CombatData.ENEMY_DEFS via EnemyDefinition, with
## data-driven AI (melee / ranged / spawner / three-phase boss).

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

var slow_factor: float = 1.0
var slow_timer: float = 0.0
var attack_timer: float = 0.0
var windup_left: float = 0.0
var windup_total: float = 0.3
var kb: Vector2 = Vector2.ZERO
var hit_flash_left: float = 0.0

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
	speed = definition.speed
	damage = definition.damage * _damage_mult
	radius = definition.radius
	bar_height = definition.height
	bar_color = definition.bar_color
	accent_color = definition.accent_color
	body_color = definition.color
	is_boss = definition.boss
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
	pos2.x = clampf(pos2.x, -half_x, half_x)
	pos2.y = clampf(pos2.y, float(CombatData.ENEMY_ZONE_MIN_Z), float(CombatData.ENEMY_ZONE_MAX_Z))
	position = Vector3(pos2.x, 0.0, pos2.y)


# ---------------------------------------------------------------------------
# Mireling - squat moss-green bog creature
# ---------------------------------------------------------------------------
func _build_mireling() -> void:
	var green := _m(Color("#5bdc72"))
	var green_d := _m(Color("#2c8a55"))
	var lime := _m(Color("#c9f26a"))
	var lime_hi := _m(Color("#e4ff8a"))
	var eye := _glow(Color("#ffe35a"), 3.2)
	var dark := _m(Color("#142f2a"))
	_shadow.scale = Vector3(0.95, 1.0, 0.95)
	_part(_pivot, PixelArt.sphere(0.62, 8, 4), green, Vector3(0, 0.68, 0), Vector3.ZERO, Vector3(1.08, 0.95, 0.95), "Body")
	_part(_pivot, PixelArt.sphere(0.43, 6, 3), lime, Vector3(0, 0.55, 0.37), Vector3.ZERO, Vector3(0.96, 0.86, 0.55), "Belly")
	# mossy warts
	_part(_pivot, PixelArt.sphere(0.12, 5, 2), lime_hi, Vector3(0.36, 1.16, 0.02), Vector3.ZERO, Vector3(1, 0.8, 1))
	_part(_pivot, PixelArt.sphere(0.10, 5, 2), lime, Vector3(-0.32, 1.2, -0.06), Vector3.ZERO, Vector3(1, 0.8, 1))
	_part(_pivot, PixelArt.sphere(0.09, 5, 2), green_d, Vector3(0.05, 1.29, -0.12), Vector3.ZERO)
	# eyes
	_part(_pivot, PixelArt.sphere(0.115, 6, 3), eye, Vector3(-0.22, 0.87, 0.50), Vector3.ZERO, Vector3(1, 1, 0.7))
	_part(_pivot, PixelArt.sphere(0.115, 6, 3), eye, Vector3(0.22, 0.87, 0.50), Vector3.ZERO, Vector3(1, 1, 0.7))
	_part(_pivot, PixelArt.box(Vector3(0.055, 0.12, 0.05)), dark, Vector3(-0.2, 0.86, 0.605))
	_part(_pivot, PixelArt.box(Vector3(0.055, 0.12, 0.05)), dark, Vector3(0.2, 0.86, 0.605))
	# droopy ears / horns
	_part(_pivot, PixelArt.cone(0.14, 0.38, 5), green_d, Vector3(-0.37, 1.16, 0.05), Vector3(0, 0, 26))
	_part(_pivot, PixelArt.cone(0.14, 0.38, 5), green_d, Vector3(0.37, 1.16, 0.05), Vector3(0, 0, -26))
	# mouth + teeth
	_part(_pivot, PixelArt.box(Vector3(0.34, 0.045, 0.06)), dark, Vector3(0, 0.635, 0.632))
	_part(_pivot, PixelArt.box(Vector3(0.055, 0.075, 0.05)), _m(Color("#f4ecd2")), Vector3(-0.11, 0.665, 0.65))
	_part(_pivot, PixelArt.box(Vector3(0.055, 0.075, 0.05)), _m(Color("#f4ecd2")), Vector3(0.11, 0.665, 0.65))
	# feet
	_part(_pivot, PixelArt.sphere(0.18, 5, 2), green_d, Vector3(-0.27, 0.13, 0.2), Vector3.ZERO, Vector3(1.0, 0.55, 1.2))
	_part(_pivot, PixelArt.sphere(0.18, 5, 2), green_d, Vector3(0.27, 0.13, 0.2), Vector3.ZERO, Vector3(1.0, 0.55, 1.2))


# ---------------------------------------------------------------------------
# Skitter - quick magenta imp
# ---------------------------------------------------------------------------
func _build_skitter() -> void:
	var pink := _m(Color("#d43b84"))
	var pink_hi := _m(Color("#ff66ac"))
	var plum := _m(Color("#5f1b50"))
	var dark := _m(Color("#32102e"))
	var bone := _m(Color("#f0e4cf"))
	var eye := _glow(Color("#fff27a"), 3.4)
	_shadow.scale = Vector3(0.78, 1.0, 0.78)
	# torso + chest
	_part(_pivot, PixelArt.sphere(0.38, 7, 3), pink, Vector3(0, 1.22, 0), Vector3.ZERO, Vector3(0.82, 1.18, 0.82), "Body")
	_part(_pivot, PixelArt.sphere(0.26, 6, 3), pink_hi, Vector3(0, 1.3, 0.2), Vector3.ZERO, Vector3(0.9, 1.0, 0.6))
	# head
	_part(_pivot, PixelArt.sphere(0.33, 7, 4), pink_hi, Vector3(0, 1.78, 0.10), Vector3.ZERO, Vector3(1.05, 0.92, 0.98), "Head")
	# ears
	_part(_pivot, PixelArt.cone(0.13, 0.62, 5), plum, Vector3(-0.24, 2.2, 0.02), Vector3(0, 0, 19))
	_part(_pivot, PixelArt.cone(0.13, 0.62, 5), plum, Vector3(0.24, 2.2, 0.02), Vector3(0, 0, -19))
	# slanted glowing eyes
	_part(_pivot, PixelArt.box(Vector3(0.13, 0.075, 0.05)), eye, Vector3(-0.155, 1.81, 0.405), Vector3(0, 0, -18))
	_part(_pivot, PixelArt.box(Vector3(0.13, 0.075, 0.05)), eye, Vector3(0.155, 1.81, 0.405), Vector3(0, 0, 18))
	# mouth + fangs
	_part(_pivot, PixelArt.box(Vector3(0.26, 0.065, 0.05)), dark, Vector3(0, 1.63, 0.40))
	_part(_pivot, PixelArt.box(Vector3(0.05, 0.10, 0.05)), bone, Vector3(-0.085, 1.585, 0.43))
	_part(_pivot, PixelArt.box(Vector3(0.05, 0.10, 0.05)), bone, Vector3(0.085, 1.585, 0.43))
	# arms
	_arm_l = _arm_node(_pivot, "ArmL", Vector3(-0.4, 1.42, 0.1))
	_arm_r = _arm_node(_pivot, "ArmR", Vector3(0.4, 1.42, 0.1))
	_arm_l_base = _arm_l.position
	_arm_r_base = _arm_r.position
	_part(_arm_l, PixelArt.cylinder(0.09, 0.11, 0.62, 5), pink, Vector3(0.02, -0.22, 0.12), Vector3(0, 0, 34))
	_part(_arm_r, PixelArt.cylinder(0.09, 0.11, 0.62, 5), pink, Vector3(-0.02, -0.22, 0.12), Vector3(0, 0, -34))
	_part(_arm_l, PixelArt.sphere(0.145, 5, 2), pink_hi, Vector3(0.2, -0.43, 0.22))
	_part(_arm_r, PixelArt.sphere(0.145, 5, 2), pink_hi, Vector3(-0.2, -0.43, 0.22))
	# claws
	_part(_arm_l, PixelArt.cone(0.055, 0.2, 4), bone, Vector3(0.25, -0.55, 0.3), Vector3(160, 0, 20))
	_part(_arm_r, PixelArt.cone(0.055, 0.2, 4), bone, Vector3(-0.25, -0.55, 0.3), Vector3(160, 0, -20))
	# legs + feet
	_part(_pivot, PixelArt.cylinder(0.11, 0.14, 0.62, 5), plum, Vector3(-0.2, 0.5, 0.0), Vector3(8, 0, 0))
	_part(_pivot, PixelArt.cylinder(0.11, 0.14, 0.62, 5), plum, Vector3(0.2, 0.5, 0.0), Vector3(8, 0, 0))
	_part(_pivot, PixelArt.box(Vector3(0.24, 0.14, 0.46)), dark, Vector3(-0.22, 0.1, 0.15))
	_part(_pivot, PixelArt.box(Vector3(0.24, 0.14, 0.46)), dark, Vector3(0.22, 0.1, 0.15))
	# dorsal spikes for silhouette
	_part(_pivot, PixelArt.cone(0.13, 0.46, 4), plum, Vector3(0, 1.58, -0.27), Vector3(-52, 0, 0))
	_part(_pivot, PixelArt.cone(0.12, 0.42, 4), pink, Vector3(0, 1.22, -0.36), Vector3(-55, 0, 0))
	_part(_pivot, PixelArt.cone(0.10, 0.38, 4), plum, Vector3(0, 0.92, -0.3), Vector3(-62, 0, 0))


# ---------------------------------------------------------------------------
# Stonebrute - heavy violet golem with an ember core
# ---------------------------------------------------------------------------
func _build_brute() -> void:
	var violet := _m(Color("#5a4fa8"))
	var violet_hi := _m(Color("#7668d6"))
	var indigo := _m(Color("#3d3579"))
	var deep := _m(Color("#282352"))
	var ember := _glow(Color("#ff9a3d"), 3.2)
	var eye := _glow(Color("#ffb347"), 3.4)
	var bone := _m(Color("#eadfc8"))
	_shadow.scale = Vector3(1.32, 1.0, 1.32)
	# torso
	_part(_pivot, PixelArt.sphere(0.74, 8, 4), violet, Vector3(0, 1.52, 0), Vector3.ZERO, Vector3(1.18, 1.02, 0.9), "Body")
	# chest plate + ember diamond
	_part(_pivot, PixelArt.box(Vector3(0.82, 0.52, 0.16)), indigo, Vector3(0, 1.55, 0.56))
	_part(_pivot, PixelArt.box(Vector3(0.46, 0.46, 0.11)), _m(Color("#a5572a")), Vector3(0, 1.55, 0.65), Vector3(0, 0, 45))
	_part(_pivot, PixelArt.box(Vector3(0.29, 0.29, 0.14)), ember, Vector3(0, 1.55, 0.7), Vector3(0, 0, 45))
	# shoulders
	_part(_pivot, PixelArt.sphere(0.48, 6, 3), violet_hi, Vector3(-0.88, 2.05, 0.02), Vector3.ZERO, Vector3(1.1, 0.95, 1.0))
	_part(_pivot, PixelArt.sphere(0.48, 6, 3), violet_hi, Vector3(0.88, 2.05, 0.02), Vector3.ZERO, Vector3(1.1, 0.95, 1.0))
	_part(_pivot, PixelArt.box(Vector3(0.16, 0.1, 0.08)), ember, Vector3(-0.88, 2.24, 0.43))
	_part(_pivot, PixelArt.box(Vector3(0.16, 0.1, 0.08)), ember, Vector3(0.88, 2.24, 0.43))
	# arms (pivoted for heavy swinging)
	_arm_l = _arm_node(_pivot, "ArmL", Vector3(-0.95, 1.92, 0.1))
	_arm_r = _arm_node(_pivot, "ArmR", Vector3(0.95, 1.92, 0.1))
	_arm_l_base = _arm_l.position
	_arm_r_base = _arm_r.position
	_part(_arm_l, PixelArt.cylinder(0.26, 0.36, 0.98, 6), _m(Color("#443b86")), Vector3(-0.04, -0.62, 0.13), Vector3(0, 0, 9))
	_part(_arm_r, PixelArt.cylinder(0.26, 0.36, 0.98, 6), _m(Color("#443b86")), Vector3(0.04, -0.62, 0.13), Vector3(0, 0, -9))
	_part(_arm_l, PixelArt.sphere(0.36, 6, 3), violet_hi, Vector3(-0.13, -1.22, 0.27), Vector3.ZERO, Vector3(1.05, 0.95, 1.05))
	_part(_arm_r, PixelArt.sphere(0.36, 6, 3), violet_hi, Vector3(0.13, -1.22, 0.27), Vector3.ZERO, Vector3(1.05, 0.95, 1.05))
	# knuckle studs
	for side in [-1, 1]:
		for k in 3:
			_part(_pivot, PixelArt.box(Vector3(0.09, 0.09, 0.09)), deep, Vector3(side * 1.12 + (k - 1) * 0.15, 0.62, 0.57))
	# head
	_part(_pivot, PixelArt.sphere(0.34, 7, 3), _m(Color("#6659bb")), Vector3(0, 2.32, 0.18), Vector3.ZERO, Vector3(1.15, 0.86, 0.95), "Head")
	_part(_pivot, PixelArt.box(Vector3(0.13, 0.075, 0.055)), eye, Vector3(-0.145, 2.35, 0.49))
	_part(_pivot, PixelArt.box(Vector3(0.13, 0.075, 0.055)), eye, Vector3(0.145, 2.35, 0.49))
	_part(_pivot, PixelArt.box(Vector3(0.37, 0.12, 0.13)), deep, Vector3(0, 2.17, 0.44))
	_part(_pivot, PixelArt.cone(0.07, 0.25, 4), bone, Vector3(-0.19, 2.24, 0.52))
	_part(_pivot, PixelArt.cone(0.07, 0.25, 4), bone, Vector3(0.19, 2.24, 0.52))
	# horns
	_part(_pivot, PixelArt.cone(0.14, 0.44, 5), _m(Color("#342c65")), Vector3(-0.26, 2.62, 0.08), Vector3(0, 0, 34))
	_part(_pivot, PixelArt.cone(0.14, 0.44, 5), _m(Color("#342c65")), Vector3(0.26, 2.62, 0.08), Vector3(0, 0, -34))
	# legs + feet
	_part(_pivot, PixelArt.cylinder(0.27, 0.33, 0.58, 6), _m(Color("#372f6b")), Vector3(-0.38, 0.34, 0.02))
	_part(_pivot, PixelArt.cylinder(0.27, 0.33, 0.58, 6), _m(Color("#372f6b")), Vector3(0.38, 0.34, 0.02))
	_part(_pivot, PixelArt.box(Vector3(0.46, 0.2, 0.6)), deep, Vector3(-0.4, 0.1, 0.13))
	_part(_pivot, PixelArt.box(Vector3(0.46, 0.2, 0.6)), deep, Vector3(0.4, 0.1, 0.13))


# ---------------------------------------------------------------------------
# Gravemaw - wave 6 boss: horned violet colossus with a burning core
# ---------------------------------------------------------------------------
func _build_gravemaw() -> void:
	var robe := _m(Color("#2b2258"))
	var armor := _m(Color("#403285"))
	var armor_hi := _m(Color("#5c4bb5"))
	var deep := _m(Color("#1d173f"))
	var bone := _m(Color("#d6c9f7"))
	var bone_hi := _m(Color("#efe8ff"))
	var trim := _glow(Color("#9b83e8"), 0.9)
	_core_mat = _glow(Color("#ff4fd8"), 3.6)
	_core_mat2 = _glow(Color("#ffe0fb"), 4.2)
	var eye := _glow(Color("#ff62e4"), 3.8)
	_boss_eye_mat = eye
	_shadow.scale = Vector3(1.95, 1.0, 1.95)
	# robe / lower body
	_part(_pivot, PixelArt.cylinder(0.62, 1.05, 1.7, 8), robe, Vector3(0, 0.86, 0), Vector3.ZERO, Vector3.ONE, "Robe")
	_part(_pivot, PixelArt.cylinder(1.03, 1.10, 0.16, 8), _m(Color("#7f6bd4")), Vector3(0, 0.1, 0))
	_part(_pivot, PixelArt.cylinder(0.72, 0.8, 0.13, 8), trim, Vector3(0, 1.5, 0))
	# torso
	_part(_pivot, PixelArt.sphere(0.78, 8, 4), armor, Vector3(0, 2.12, 0), Vector3.ZERO, Vector3(1.12, 0.96, 0.86), "Torso")
	# exposed ribs around the core
	for i in 3:
		var w: float = 0.94 - i * 0.08
		_part(_pivot, PixelArt.box(Vector3(w, 0.085, 0.14)), bone, Vector3(0, 1.88 + i * 0.22, 0.595))
	# burning core
	_part(_pivot, PixelArt.box(Vector3(0.52, 0.52, 0.14)), _m(Color("#3b2164")), Vector3(0, 2.23, 0.64), Vector3(0, 0, 45))
	_part(_pivot, PixelArt.box(Vector3(0.45, 0.45, 0.14)), _core_mat, Vector3(0, 2.23, 0.69), Vector3(0, 0, 45))
	_part(_pivot, PixelArt.box(Vector3(0.25, 0.25, 0.15)), _core_mat2, Vector3(0, 2.23, 0.72), Vector3(0, 0, 45))
	# shoulders and crescent spikes
	_part(_pivot, PixelArt.sphere(0.62, 7, 3), armor_hi, Vector3(-1.08, 2.72, 0), Vector3.ZERO, Vector3(1.05, 0.9, 0.98))
	_part(_pivot, PixelArt.sphere(0.62, 7, 3), armor_hi, Vector3(1.08, 2.72, 0), Vector3.ZERO, Vector3(1.05, 0.9, 0.98))
	_part(_pivot, PixelArt.cone(0.25, 1.0, 5), bone, Vector3(-1.36, 3.32, 0.02), Vector3(0, 0, 30))
	_part(_pivot, PixelArt.cone(0.25, 1.0, 5), bone, Vector3(1.36, 3.32, 0.02), Vector3(0, 0, -30))
	_part(_pivot, PixelArt.cone(0.17, 0.62, 5), armor_hi, Vector3(-1.0, 3.22, 0.12), Vector3(0, 0, 12))
	_part(_pivot, PixelArt.cone(0.17, 0.62, 5), armor_hi, Vector3(1.0, 3.22, 0.12), Vector3(0, 0, -12))
	# arms + clawed hands
	_arm_l = _arm_node(_pivot, "ArmL", Vector3(-1.15, 2.62, 0.1))
	_arm_r = _arm_node(_pivot, "ArmR", Vector3(1.15, 2.62, 0.1))
	_arm_l_base = _arm_l.position
	_arm_r_base = _arm_r.position
	_part(_arm_l, PixelArt.cylinder(0.25, 0.34, 1.35, 6), _m(Color("#2c235f")), Vector3(-0.14, -0.72, 0.16), Vector3(0, 0, 10))
	_part(_arm_r, PixelArt.cylinder(0.25, 0.34, 1.35, 6), _m(Color("#2c235f")), Vector3(0.14, -0.72, 0.16), Vector3(0, 0, -10))
	_part(_arm_l, PixelArt.cylinder(0.34, 0.38, 0.24, 6), _m(Color("#7d68db")), Vector3(-0.24, -1.08, 0.22), Vector3(0, 0, 10))
	_part(_arm_r, PixelArt.cylinder(0.34, 0.38, 0.24, 6), _m(Color("#7d68db")), Vector3(0.24, -1.08, 0.22), Vector3(0, 0, -10))
	_part(_arm_l, PixelArt.sphere(0.31, 6, 3), bone, Vector3(-0.3, -1.38, 0.32), Vector3.ZERO, Vector3(1, 0.9, 1.1))
	_part(_arm_r, PixelArt.sphere(0.31, 6, 3), bone, Vector3(0.3, -1.38, 0.32), Vector3.ZERO, Vector3(1, 0.9, 1.1))
	for side in [-1, 1]:
		for c in 3:
			_part(_pivot, PixelArt.cone(0.06, 0.28, 4), bone_hi, Vector3(side * 1.5 + (c - 1) * 0.13, 1.1, 0.56), Vector3(150, 0, (c - 1) * 14))
	# head + bone mask
	_part(_pivot, PixelArt.sphere(0.46, 7, 4), deep, Vector3(0, 3.33, 0.12), Vector3.ZERO, Vector3(1.0, 1.05, 0.95), "Head")
	_part(_pivot, PixelArt.box(Vector3(0.64, 0.5, 0.17)), bone, Vector3(0, 3.3, 0.47))
	_part(_pivot, PixelArt.box(Vector3(0.44, 0.2, 0.17)), bone_hi, Vector3(0, 3.02, 0.46))
	_part(_pivot, PixelArt.box(Vector3(0.21, 0.16, 0.06)), deep, Vector3(-0.165, 3.37, 0.565), Vector3(0, 0, -12))
	_part(_pivot, PixelArt.box(Vector3(0.21, 0.16, 0.06)), deep, Vector3(0.165, 3.37, 0.565), Vector3(0, 0, 12))
	_part(_pivot, PixelArt.box(Vector3(0.13, 0.08, 0.07)), eye, Vector3(-0.16, 3.365, 0.59), Vector3(0, 0, -12))
	_part(_pivot, PixelArt.box(Vector3(0.13, 0.08, 0.07)), eye, Vector3(0.16, 3.365, 0.59), Vector3(0, 0, 12))
	_part(_pivot, PixelArt.box(Vector3(0.13, 0.13, 0.07)), eye, Vector3(0, 3.5, 0.57), Vector3(0, 0, 45))
	# fanged cut-outs on the mask
	for i in 3:
		_part(_pivot, PixelArt.box(Vector3(0.055, 0.11, 0.05)), deep, Vector3((i - 1) * 0.13, 3.07, 0.57))
	# great crescent horns
	_part(_pivot, PixelArt.cylinder(0.3, 0.2, 0.86, 5), bone, Vector3(-0.46, 3.84, 0.06), Vector3(0, 0, 34))
	_part(_pivot, PixelArt.cylinder(0.3, 0.2, 0.86, 5), bone, Vector3(0.46, 3.84, 0.06), Vector3(0, 0, -34))
	_part(_pivot, PixelArt.cone(0.21, 0.7, 5), bone_hi, Vector3(-0.96, 4.18, 0.06), Vector3(0, 0, 64))
	_part(_pivot, PixelArt.cone(0.21, 0.7, 5), bone_hi, Vector3(0.96, 4.18, 0.06), Vector3(0, 0, -64))
	# small crown crystals
	_part(_pivot, PixelArt.cone(0.1, 0.4, 4), _core_mat, Vector3(-0.2, 3.92, 0.16))
	_part(_pivot, PixelArt.cone(0.1, 0.4, 4), _core_mat, Vector3(0.2, 3.92, 0.16))
	_part(_pivot, PixelArt.cone(0.11, 0.5, 4), _core_mat2, Vector3(0, 4.05, 0.16))
	# feet peeking from the robe
	_part(_pivot, PixelArt.box(Vector3(0.52, 0.24, 0.72)), deep, Vector3(-0.46, 0.12, 0.42))
	_part(_pivot, PixelArt.box(Vector3(0.52, 0.24, 0.72)), deep, Vector3(0.46, 0.12, 0.42))
	# menacing magenta under-light
	var l := OmniLight3D.new()
	l.name = "CoreLight"
	l.light_color = Color("#ff5cd8")
	l.light_energy = 1.5
	l.omni_range = 6.0
	l.omni_attenuation = 1.6
	l.position = Vector3(0, 2.3, 1.0)
	add_child(l)
	_core_light = l


# ---------------------------------------------------------------------------
# Phase 3 original archetypes: Thorncast, Gloamjelly, Sporevent, Sporeling
# ---------------------------------------------------------------------------
func _build_thorncast() -> void:
	# Hunched reed-archer with a bone-bow and glowing amber thorn nocked and ready.
	var olive := _m(Color("#5f8f3d"))
	var olive_d := _m(Color("#315a2c"))
	var moss := _m(Color("#8fbf4a"))
	var bark := _m(Color("#6b4f2c"))
	var dark := _m(Color("#1e2a1c"))
	var bone := _m(Color("#f0e6c8"))
	var amber := _glow(Color("#ffb347"), 3.5)
	var lime := _glow(Color("#d7ff6b"), 2.2)
	_shadow.scale = Vector3(0.82, 1.0, 0.82)
	# legs / root feet
	_part(_pivot, PixelArt.cylinder(0.11, 0.16, 0.72, 5), olive_d, Vector3(-0.2, 0.36, 0.02), Vector3(0, 0, -6))
	_part(_pivot, PixelArt.cylinder(0.11, 0.16, 0.72, 5), olive_d, Vector3(0.2, 0.36, 0.02), Vector3(0, 0, 6))
	_part(_pivot, PixelArt.box(Vector3(0.26, 0.12, 0.44)), dark, Vector3(-0.22, 0.08, 0.12))
	_part(_pivot, PixelArt.box(Vector3(0.26, 0.12, 0.44)), dark, Vector3(0.22, 0.08, 0.12))
	# lean robed torso
	_part(_pivot, PixelArt.cylinder(0.28, 0.44, 0.95, 6), olive, Vector3(0, 1.08, 0.0), Vector3(0, 0, 0), Vector3(1.0, 1.0, 0.82), "Body")
	_part(_pivot, PixelArt.cylinder(0.44, 0.50, 0.13, 6), olive_d, Vector3(0, 0.62, 0.0), Vector3.ZERO, Vector3(1.0, 1.0, 0.85))
	# chest strap + lime rune
	_part(_pivot, PixelArt.box(Vector3(0.09, 0.72, 0.06)), bark, Vector3(-0.08, 1.13, 0.365), Vector3(0, 0, 26))
	_part(_pivot, PixelArt.box(Vector3(0.16, 0.16, 0.06)), lime, Vector3(0.13, 1.07, 0.38), Vector3(0, 0, 45))
	# shoulder guard / thorny pauldrons
	_part(_pivot, PixelArt.sphere(0.22, 6, 3), moss, Vector3(-0.42, 1.48, 0.0), Vector3.ZERO, Vector3(1.1, 0.7, 1.0))
	_part(_pivot, PixelArt.sphere(0.2, 6, 3), moss, Vector3(0.42, 1.46, 0.0), Vector3.ZERO, Vector3(1.1, 0.7, 1.0))
	_part(_pivot, PixelArt.cone(0.08, 0.34, 4), bark, Vector3(-0.52, 1.68, 0.02), Vector3(0, 0, 28))
	_part(_pivot, PixelArt.cone(0.08, 0.34, 4), bark, Vector3(0.52, 1.68, 0.02), Vector3(0, 0, -28))
	# hooded head + bone beak mask
	_part(_pivot, PixelArt.sphere(0.30, 7, 3), olive_d, Vector3(0, 1.78, 0.08), Vector3.ZERO, Vector3(1.0, 0.94, 0.98), "Head")
	_part(_pivot, PixelArt.cone(0.18, 0.42, 4), bark, Vector3(0.0, 1.72, 0.34), Vector3(78, 0, 45))
	_part(_pivot, PixelArt.sphere(0.11, 5, 2), bone, Vector3(-0.14, 1.82, 0.26), Vector3.ZERO, Vector3(1.0, 0.72, 0.62))
	_part(_pivot, PixelArt.sphere(0.11, 5, 2), bone, Vector3(0.14, 1.82, 0.26), Vector3.ZERO, Vector3(1.0, 0.72, 0.62))
	_part(_pivot, PixelArt.box(Vector3(0.07, 0.07, 0.05)), amber, Vector3(-0.14, 1.83, 0.33))
	_part(_pivot, PixelArt.box(Vector3(0.07, 0.07, 0.05)), amber, Vector3(0.14, 1.83, 0.33))
	# hood plume / reed crest
	_part(_pivot, PixelArt.cone(0.12, 0.55, 4), moss, Vector3(0.0, 2.14, -0.14), Vector3(-38, 0, 0))
	_part(_pivot, PixelArt.cone(0.08, 0.38, 4), olive_d, Vector3(0.12, 2.06, -0.22), Vector3(-46, 0, 14))
	# bone bow limb arcing on the right side + string + glowing thorn arrow
	var bow_wood := _m(Color("#d8c496"), {"roughness": 0.55})
	_part(_pivot, PixelArt.cylinder(0.045, 0.055, 0.78, 5), bow_wood, Vector3(0.56, 1.52, 0.26), Vector3(0, 0, -22))
	_part(_pivot, PixelArt.cylinder(0.045, 0.055, 0.78, 5), bow_wood, Vector3(0.56, 0.84, 0.26), Vector3(0, 0, 22))
	_part(_pivot, PixelArt.sphere(0.095, 5, 2), amber, Vector3(0.70, 1.18, 0.26))
	_part(_pivot, PixelArt.box(Vector3(0.025, 0.98, 0.025)), bone, Vector3(0.44, 1.18, 0.27))
	_part(_pivot, PixelArt.box(Vector3(0.055, 0.78, 0.055)), bark, Vector3(0.47, 1.18, 0.26))
	_part(_pivot, PixelArt.cone(0.085, 0.34, 4), amber, Vector3(0.47, 1.18, 0.45), Vector3(90, 0, 0))
	# quiver on the back with glowing fletchings
	_part(_pivot, PixelArt.cylinder(0.12, 0.14, 0.62, 5), bark, Vector3(-0.3, 1.45, -0.26), Vector3(-14, 0, -16))
	for q in 3:
		_part(_pivot, PixelArt.cone(0.055, 0.24, 4), amber if q != 1 else lime, Vector3(-0.37 + q * 0.06, 1.82, -0.34), Vector3(-14, 0, -16))
	# arm reaching to the bow grip
	_part(_pivot, PixelArt.cylinder(0.075, 0.095, 0.55, 5), olive_d, Vector3(0.42, 1.36, 0.18), Vector3(0, 0, -54))


func _build_gloamjelly(small: bool) -> void:
	# Faceted translucent-looking jelly blob with a glowing lime nucleus and orbiting motes.
	var blob := _m(Color("#33c3d6"), {"roughness": 0.25, "specular": 0.8})
	var blob_hi := _m(Color("#8ff7ff"), {"roughness": 0.2, "specular": 0.9})
	var belly := _m(Color("#1c7c9e"))
	var deep := _m(Color("#174263"))
	var nucleus := _glow(Color("#c4ff5a"), 3.4)
	_core_mat = nucleus
	var rs: float = 0.62 if not small else 0.46
	_shadow.scale = Vector3(1.12 if not small else 0.86, 1.0, 1.12 if not small else 0.86)
	# gelatinous body: stacked squashed spheres
	_part(_pivot, PixelArt.sphere(rs, 9, 5), blob, Vector3(0, rs * 0.9, 0), Vector3.ZERO, Vector3(1.05, 0.86, 0.98), "Body")
	_part(_pivot, PixelArt.sphere(rs * 0.74, 8, 4), blob_hi, Vector3(0, rs * 1.36, 0.07), Vector3.ZERO, Vector3(1.0, 0.72, 0.95), "Cap")
	_part(_pivot, PixelArt.sphere(rs * 0.62, 7, 3), belly, Vector3(0, rs * 0.52, 0.16), Vector3.ZERO, Vector3(1.05, 0.55, 0.72))
	# dangling drip lobes
	_part(_pivot, PixelArt.sphere(rs * 0.32, 6, 3), blob, Vector3(-rs * 0.72, rs * 0.78, 0.04), Vector3.ZERO, Vector3(0.8, 1.22, 0.8))
	_part(_pivot, PixelArt.sphere(rs * 0.28, 6, 3), blob, Vector3(rs * 0.78, rs * 0.62, -0.04), Vector3.ZERO, Vector3(0.8, 1.28, 0.8))
	_part(_pivot, PixelArt.sphere(rs * 0.24, 5, 2), blob_hi, Vector3(rs * 0.28, rs * 2.0, 0.16), Vector3.ZERO, Vector3(0.9, 1.3, 0.9))
	# glowing nucleus and dark swallowed core
	_part(_pivot, PixelArt.sphere(rs * 0.34, 7, 4), nucleus, Vector3(0, rs * 1.02, 0.34), Vector3.ZERO, Vector3(1.0, 0.9, 0.72), "Nucleus")
	_part(_pivot, PixelArt.box(Vector3(rs * 0.42, rs * 0.16, 0.06)), deep, Vector3(-rs * 0.22, rs * 1.36, 0.48), Vector3(0, 0, 12))
	_part(_pivot, PixelArt.box(Vector3(rs * 0.42, rs * 0.16, 0.06)), deep, Vector3(rs * 0.22, rs * 1.36, 0.48), Vector3(0, 0, -12))
	# bubbles trapped inside
	for b in 3:
		var ang: float = 1.3 + float(b) * 1.9
		_part(_pivot, PixelArt.sphere(rs * 0.12, 5, 2), blob_hi, Vector3(cos(ang) * rs * 0.62, rs * (0.85 + 0.25 * b), sin(ang) * rs * 0.5 + 0.12))
	# crown of tiny glowing motes
	for c in 3:
		var ca: float = -0.9 + float(c) * 0.9
		_part(_pivot, PixelArt.sphere(0.065 if not small else 0.05, 5, 2), nucleus, Vector3(sin(ca) * rs * 0.7, rs * 2.16, cos(ca) * 0.12), Vector3.ZERO, Vector3(1.0, 1.4, 1.0))


func _build_sporevent() -> void:
	# Rooted abyssal seed-pod / nest: bulbous sac on splayed roots with breathing vents.
	var purple := _m(Color("#5c2f96"))
	var purple_d := _m(Color("#33205c"))
	var violet := _m(Color("#8d4bd6"))
	var bark := _m(Color("#3a2a4a"))
	var bone := _m(Color("#d6c9f7"))
	var vent := _glow(Color("#ffb347"), 3.2)
	_core_mat = vent
	var spore_glow := _glow(Color("#ff7ad9"), 2.6)
	_core_mat2 = spore_glow
	_shadow.scale = Vector3(1.25, 1.0, 1.25)
	# roots / tentacle base
	for r in 6:
		var ang: float = TAU * float(r) / 6.0 + 0.3
		_part(_pivot, PixelArt.cylinder(0.11, 0.2, 0.78, 5), bark, Vector3(cos(ang) * 0.62, 0.34, sin(ang) * 0.62), Vector3(sin(ang) * 28.0, -rad_to_deg(ang), cos(ang) * -28.0))
		_part(_pivot, PixelArt.sphere(0.16, 5, 2), purple_d, Vector3(cos(ang) * 0.9, 0.1, sin(ang) * 0.9), Vector3.ZERO, Vector3(1.2, 0.55, 1.2))
	# main pod sac
	_part(_pivot, PixelArt.sphere(0.8, 9, 5), purple, Vector3(0, 1.35, 0), Vector3.ZERO, Vector3(1.0, 1.15, 0.95), "Body")
	_part(_pivot, PixelArt.sphere(0.58, 8, 4), violet, Vector3(0, 1.82, 0.08), Vector3.ZERO, Vector3(0.95, 0.82, 0.92))
	# ribbed shell plates
	for i in 3:
		var ry: float = 0.88 + i * 0.36
		var w: float = 1.05 - i * 0.17
		_part(_pivot, PixelArt.torus(w * 0.55, 0.07, 10, 4), bone if i == 1 else purple_d, Vector3(0, ry, 0), Vector3(0, 0, 0), Vector3(1.25, 0.7, 1.05))
	# glowing vents (mouth-like openings) around the pod
	for v in 4:
		var ang2: float = float(v) * TAU / 4.0 + 0.78
		var vx: float = cos(ang2) * 0.68
		var vz: float = sin(ang2) * 0.6
		_part(_pivot, PixelArt.cone(0.16, 0.34, 5), vent, Vector3(vx, 1.42 + 0.18 * (v % 2), vz), Vector3(90 if vz > 0.0 else -90, rad_to_deg(ang2), 0))
	# crown chimney / spore chimney
	_part(_pivot, PixelArt.cylinder(0.22, 0.34, 0.5, 6), purple_d, Vector3(0, 2.58, -0.05), Vector3(-8, 0, 0))
	_part(_pivot, PixelArt.torus(0.25, 0.36, 8, 4), violet, Vector3(0, 2.8, -0.08), Vector3(90, 0, 0), Vector3(1.0, 0.82, 1.0))
	_part(_pivot, PixelArt.sphere(0.2, 6, 3), spore_glow, Vector3(0, 2.94, -0.08), Vector3.ZERO, Vector3(1.0, 0.72, 1.0))
	# spore bulbs clinging around the base
	for s in 5:
		var sa: float = float(s) * TAU / 5.0 + 0.2
		_part(_pivot, PixelArt.sphere(0.16, 5, 3), spore_glow if s % 2 == 0 else violet, Vector3(cos(sa) * 0.74, 0.56 + 0.08 * (s % 2), sin(sa) * 0.7), Vector3.ZERO, Vector3(1.0, 1.15, 1.0))
	# raised front sac plate with bone studs
	_part(_pivot, PixelArt.sphere(0.34, 7, 3), purple_d, Vector3(0, 1.18, 0.58), Vector3.ZERO, Vector3(1.0, 1.15, 0.45))
	for b in 3:
		_part(_pivot, PixelArt.cone(0.07, 0.22, 4), bone, Vector3((b - 1) * 0.18, 1.34, 0.78), Vector3(76, 0, 0))


func _build_sporeling() -> void:
	# Tiny hopping spore puff: bright cap, stubby feet, trailing wisps.
	var cap := _m(Color("#ff8a54"))
	var cap_d := _m(Color("#b84f34"))
	var stem := _m(Color("#ffd7a3"))
	var dark := _m(Color("#3f1f26"))
	var glow := _glow(Color("#ffe35a"), 3.2)
	_core_mat = glow
	_shadow.scale = Vector3(0.68, 1.0, 0.68)
	# stem body
	_part(_pivot, PixelArt.cylinder(0.2, 0.27, 0.55, 6), stem, Vector3(0, 0.46, 0), Vector3.ZERO, Vector3(1.0, 1.0, 0.92), "Body")
	# cap dome
	_part(_pivot, PixelArt.sphere(0.4, 8, 4), cap, Vector3(0, 0.92, 0.02), Vector3.ZERO, Vector3(1.05, 0.72, 1.0), "Cap")
	_part(_pivot, PixelArt.cylinder(0.4, 0.36, 0.14, 8), cap_d, Vector3(0, 0.79, 0.02))
	# glowing spots on the cap
	for i in 4:
		var ang: float = float(i) * TAU / 4.0 + 0.5
		_part(_pivot, PixelArt.sphere(0.095, 5, 2), glow, Vector3(cos(ang) * 0.24, 1.05, sin(ang) * 0.22 + 0.02), Vector3.ZERO, Vector3(1.0, 0.55, 1.0))
	# eyes + tiny mouth
	_part(_pivot, PixelArt.box(Vector3(0.065, 0.12, 0.045)), dark, Vector3(-0.11, 0.55, 0.26))
	_part(_pivot, PixelArt.box(Vector3(0.065, 0.12, 0.045)), dark, Vector3(0.11, 0.55, 0.26))
	_part(_pivot, PixelArt.box(Vector3(0.12, 0.045, 0.04)), dark, Vector3(0, 0.4, 0.265))
	# stubby feet
	_part(_pivot, PixelArt.box(Vector3(0.16, 0.1, 0.24)), dark, Vector3(-0.14, 0.08, 0.08))
	_part(_pivot, PixelArt.box(Vector3(0.16, 0.1, 0.24)), dark, Vector3(0.14, 0.08, 0.08))
	# little wisps / gills trailing behind
	for w in 3:
		_part(_pivot, PixelArt.cone(0.055, 0.28, 4), cap_d, Vector3((w - 1) * 0.14, 0.5, -0.28), Vector3(-64, 0, (w - 1) * 18))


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
			"name": str(phase.get("name", "PHASE")), "color": bar_color,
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
	var spawned_n: int = 0
	for i in count:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var row: float = float(int(i / 2)) * 0.55
		var px: float = clampf(float(position.x) + side * (1.15 + row), -half + 0.7, half - 0.7)
		var pz: float = clampf(float(position.z) + 0.35 + row, float(CombatData.ENEMY_ZONE_MIN_Z) + 0.2, float(CombatData.ENEMY_ZONE_MAX_Z) - 0.4)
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
	if str(combat.state) != "playing" or not bool(player.alive):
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
	_process_melee(delta, phase)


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
	if ai == "spawner":
		_process_spawner(delta)
	elif ai == "ranged":
		_process_ranged(delta)
	elif ai == "boss":
		_process_boss(delta)
	else:
		_process_melee(delta, {})
	_update_visual(delta, _vis_moving, _vis_speed_mult, false)


func _update_visual(delta: float, moving: float, speed_mult: float, idle_only: bool) -> void:
	var t: float = _anim_t
	var y_off: float = 0.0
	var z_off: float = 0.0
	var rx: float = 0.0
	var ry: float = 0.0
	var rz: float = 0.0
	var sx: float = 1.0
	var sy: float = 1.0
	var sz: float = 1.0
	var arm_l_rot := Vector3.ZERO
	var arm_r_rot := Vector3.ZERO
	var base_scale: float = definition.scale if definition != null else 1.0
	var appear_s: float = 1.0
	if _spawn_t < _spawn_dur:
		var a: float = clamp(_spawn_t / _spawn_dur, 0.0, 1.0)
		appear_s = 0.25 + 0.75 * (1.0 - pow(1.0 - a, 3.0))
		y_off += (1.0 - a) * 0.15
	var rate: float = max(0.35, speed_mult) if moving > 0.01 else 1.0
	var m: float = 1.0 if (not idle_only and moving > 0.01) else 0.35

	match kind:
		"mireling":
			y_off += abs(sin(t * 6.4 * rate)) * 0.17 * m
			rz = sin(t * 3.1) * 5.0
			sy *= 1.0 + sin(t * 12.8 * rate) * 0.045 * m
			sx *= 1.0 - sin(t * 12.8 * rate) * 0.03 * m
		"skitter":
			y_off += abs(sin(t * 11.0 * rate)) * 0.22 * m
			rz = sin(t * 11.0 * rate) * 7.0 * m
			rx = 7.0 * m
			var swing: float = sin(t * 11.0 * rate) * 0.7 * m
			arm_l_rot = Vector3(-35.0 + swing * 30.0, 0, 0)
			arm_r_rot = Vector3(-35.0 - swing * 30.0, 0, 0)
		"brute":
			y_off += abs(sin(t * 4.1 * rate)) * 0.075 * m
			rz = sin(t * 2.05 * rate) * 3.8 * m
			var stomp: float = sin(t * 4.1 * rate) * 8.0 * m
			sy *= 1.0 - abs(sin(t * 4.1 * rate)) * 0.025 * m
			arm_l_rot = Vector3(stomp, 0, 0)
			arm_r_rot = Vector3(-stomp, 0, 0)
		"gravemaw":
			y_off += 0.09 + sin(t * 2.1) * 0.09
			rz = sin(t * 1.6) * 2.2
			arm_l_rot = Vector3(sin(t * 1.8) * 6.0, 0, 0)
			arm_r_rot = Vector3(-sin(t * 1.8) * 6.0, 0, 0)
			if _core_mat != null:
				var pb: float = 1.0 + float(boss_phase - 1) * 0.3
				_core_mat.emission_energy_multiplier = (3.1 + 1.1 * sin(t * 4.2)) * pb
				_core_mat2.emission_energy_multiplier = (3.8 + 0.9 * sin(t * 5.4 + 1.0)) * pb
		"thorncast":
			y_off += absf(sin(t * 4.6 * rate)) * 0.06 * m
			rz = sin(t * 2.3) * 3.0 * m + 2.0
			sy *= 1.0 + sin(t * 7.0 * rate) * 0.02 * m
		"gloamjelly":
			var squash: float = sin(t * 5.2 * rate)
			y_off += absf(squash) * 0.26 * m
			sy *= 1.0 + squash * 0.09 * m - 0.04 * _spawn_pulse
			sx *= 1.0 - squash * 0.06 * m + 0.08 * _spawn_pulse
			sz *= 1.0 - squash * 0.06 * m + 0.08 * _spawn_pulse
			rz = sin(t * 2.7) * 4.0
			if _core_mat != null:
				_core_mat.emission_energy_multiplier = 3.0 + 0.9 * sin(t * 6.2)
		"motejelly":
			var sq2: float = sin(t * 7.2 * rate)
			y_off += absf(sq2) * 0.2 * m
			sy *= 1.0 + sq2 * 0.08 * m
			sx *= 1.0 - sq2 * 0.05 * m
			sz *= 1.0 - sq2 * 0.05 * m
			rz = sin(t * 4.1) * 5.0
		"sporevent":
			sy *= 1.0 + sin(t * 2.4) * 0.045 + _spawn_pulse * 0.12
			sx *= 1.0 - sin(t * 2.4) * 0.028 - _spawn_pulse * 0.06
			sz *= 1.0 - sin(t * 2.4) * 0.028 - _spawn_pulse * 0.06
			rz = sin(t * 1.3) * 2.0
			if _core_mat != null:
				_core_mat.emission_energy_multiplier = 2.6 + 1.2 * sin(t * 3.3) + _spawn_pulse * 2.5
			if _core_mat2 != null:
				_core_mat2.emission_energy_multiplier = 2.2 + 0.9 * sin(t * 4.4 + 1.0) + _spawn_pulse * 2.0
		"sporeling":
			y_off += 0.08 + sin(t * 5.6 * rate) * 0.12 * m
			rz = sin(t * 4.7 * rate) * 6.0 * m
			if _core_mat != null:
				_core_mat.emission_energy_multiplier = 2.7 + 0.7 * sin(t * 6.5)

	if windup_left > 0.0 and windup_total > 0.0:
		var w: float = clamp(1.0 - windup_left / windup_total, 0.0, 1.0)
		var wobble: float = sin(t * 32.0) * 0.015
		rx -= (15.0 if not is_boss else 9.0) * w
		sy *= 1.0 - 0.12 * w + wobble
		sx *= 1.0 + 0.09 * w
		sz *= 1.0 + 0.05 * w
		if _ring_mat != null:
			var r: float = 0.55 + 0.35 * w + 0.1 * sin(t * 26.0)
			_ring_mat.albedo_color = Color(1.0, 0.27, 0.2, r)
			var rs: float = _ring_radius * 1.15 * (0.65 + 0.35 * w)
			_ring.scale = Vector3(rs, rs, rs)
		if is_boss:
			arm_l_rot = Vector3(-55.0 * w, 0, -14.0 * w)
			arm_r_rot = Vector3(-55.0 * w, 0, 14.0 * w)
		elif kind == "brute":
			arm_l_rot = Vector3(-48.0 * w, 0, 0)
			arm_r_rot = Vector3(-48.0 * w, 0, 0)
		elif kind == "skitter":
			arm_l_rot = Vector3(-70.0 * w + arm_l_rot.x, 0, 0)
			arm_r_rot = Vector3(-70.0 * w + arm_r_rot.x, 0, 0)

	if _lunge_left > 0.0:
		var l: float = clamp(_lunge_left / 0.24, 0.0, 1.0)
		rx += 17.0 * l
		z_off += 0.32 * l
		if kind == "brute" or is_boss:
			arm_l_rot = Vector3(55.0 * l, 0, 0)
			arm_r_rot = Vector3(55.0 * l, 0, 0)
		if is_boss:
			z_off += 0.25 * l

	if _hit_punch > 0.0:
		sy *= 1.0 - 0.10 * _hit_punch
		sx *= 1.0 + 0.07 * _hit_punch
		sz *= 1.0 + 0.07 * _hit_punch
	_pivot.position = Vector3(0, y_off, z_off)
	_pivot.rotation_degrees = Vector3(rx, ry, rz)
	_pivot.scale = Vector3(sx, sy, sz) * base_scale * appear_s
	if _arm_l != null:
		_arm_l.rotation_degrees = arm_l_rot
		_arm_r.rotation_degrees = arm_r_rot
