extends Node3D
## Original low-poly enemy archetypes. Models are assembled in code from primitives,
## pixel-speckled materials and emissive accents. Gameplay runs on the XZ plane.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const CombatData = preload("res://scripts/combat/combat_data.gd")

signal died(enemy)

const TYPES := {
	"mireling": {
		"name": "MIRELING", "hp": 34.0, "speed": 1.12, "damage": 6.0, "score": 10,
		"radius": 0.72, "height": 2.15, "scale": 1.20, "windup": 0.34, "attack_range": 1.42,
		"attack_interval": 1.15, "kb_resist": 0.0, "color": Color("#62e36b"), "bar": Color("#7dff8a"),
		"accent": Color("#ffe35a"), "boss": false,
	},
	"skitter": {
		"name": "SKITTER", "hp": 22.0, "speed": 1.85, "damage": 5.0, "score": 12,
		"radius": 0.58, "height": 2.70, "scale": 1.12, "windup": 0.24, "attack_range": 1.30,
		"attack_interval": 0.9, "kb_resist": 0.1, "color": Color("#ff4d9d"), "bar": Color("#ff79bb"),
		"accent": Color("#fff27a"), "boss": false,
	},
	"brute": {
		"name": "STONEBRUTE", "hp": 108.0, "speed": 0.78, "damage": 13.0, "score": 30,
		"radius": 0.90, "height": 3.15, "scale": 1.10, "windup": 0.48, "attack_range": 1.74,
		"attack_interval": 1.35, "kb_resist": 0.5, "color": Color("#8b6cff"), "bar": Color("#ffb15c"),
		"accent": Color("#ffb347"), "boss": false,
	},
	"gravemaw": {
		"name": "GRAVEMAW", "hp": 490.0, "speed": 0.68, "damage": 20.0, "score": 250,
		"radius": 1.18, "height": 4.85, "scale": 1.05, "windup": 0.62, "attack_range": 2.2,
		"attack_interval": 1.45, "kb_resist": 0.9, "color": Color("#ff4fd8"), "bar": Color("#ff5ce0"),
		"accent": Color("#ff4fd8"), "boss": true,
	},
}

var kind: String = "mireling"
var data: Dictionary = {}
var combat: Node = null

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


func setup(type_key: String, combat_ref: Node) -> void:
	kind = type_key if TYPES.has(type_key) else "mireling"
	data = TYPES[kind]
	combat = combat_ref
	max_hp = float(data.hp)
	hp = max_hp
	speed = float(data.speed)
	damage = float(data.damage)
	radius = float(data.radius)
	bar_height = float(data.height)
	bar_color = data.bar
	accent_color = data.accent
	body_color = data.color
	is_boss = bool(data.boss)
	windup_total = float(data["windup"])


func _ready() -> void:
	if data.is_empty():
		data = TYPES[kind]
		max_hp = float(data.hp)
		hp = max_hp
		speed = float(data.speed)
		damage = float(data.damage)
		radius = float(data.radius)
		bar_height = float(data.height)
		bar_color = data.bar
		accent_color = data.accent
		body_color = data.color
		is_boss = bool(data.boss)
		windup_total = float(data["windup"])
	_anim_t = randf() * 5.0
	_build_common()
	match kind:
		"mireling":
			_build_mireling()
		"skitter":
			_build_skitter()
		"brute":
			_build_brute()
		"gravemaw":
			_build_gravemaw()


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
	_ring.scale = Vector3(attack_range() * 1.15, attack_range() * 1.15, attack_range() * 1.15)


func attack_range() -> float:
	return float(data.get("attack_range", 1.3))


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


# ---------------------------------------------------------------------------
# Damage / status API
# ---------------------------------------------------------------------------
func is_slowed() -> bool:
	return slow_timer > 0.0


func apply_slow(factor: float, duration: float) -> void:
	if is_dead:
		return
	var f: float = max(factor, 0.82) if is_boss else factor
	slow_factor = min(slow_factor if slow_timer > 0.0 else 1.0, f)
	slow_timer = max(slow_timer, duration)


func apply_knockback(dir: Vector2, force: float) -> void:
	if is_dead:
		return
	var resist: float = float(data.get("kb_resist", 0.0))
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
	## status_effects, aoe_radius, knockback). Phase 2 adds status components here.
	if is_dead:
		return 0.0
	var base: float = float(damage_info.get("base_damage", 0.0))
	var mult: float = float(damage_info.get("multiplier", 1.0))
	var applied: float = maxf(0.0, base * mult)
	if bool(damage_info.get("is_critical", false)):
		applied *= float(CombatData.CRIT_MULTIPLIER)
	hp = maxf(0.0, hp - applied)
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
	var base_scale: float = float(data.scale)
	var tw := create_tween()
	tw.tween_property(_pivot, "scale", Vector3(base_scale * 0.08, base_scale * 0.04, base_scale * 0.08), 0.45 if is_boss else 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_pivot, "rotation_degrees:z", 160.0 if not is_boss else 45.0, 0.45 if is_boss else 0.2)
	tw.tween_callback(queue_free)


# ---------------------------------------------------------------------------
# Per-frame simulation + animation
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	if combat == null or not is_instance_valid(combat):
		return
	_anim_t += delta
	_hit_punch = maxf(0.0, _hit_punch - delta * 12.0)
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

	if slow_timer > 0.0:
		slow_timer = max(0.0, slow_timer - delta)
		if slow_timer <= 0.0:
			slow_factor = 1.0
	_lunge_left = max(0.0, _lunge_left - delta)

	var player: Node3D = combat.player
	var px: float = player.position.x
	var pz: float = player.position.z
	var pos2 := Vector2(position.x, position.z)
	var to_player := Vector2(px - pos2.x, pz - pos2.y)
	var dist: float = to_player.length()
	var moving: float = 0.0
	var range_now: float = attack_range()

	if windup_left > 0.0:
		windup_left -= delta
		if windup_left <= 0.0:
			_ring.visible = false
			windup_left = 0.0
			if dist <= range_now + 0.42 and combat.state == "playing":
				combat.damage_player(damage, self)
				_lunge_left = 0.24
				attack_timer = float(data.attack_interval)
			else:
				attack_timer = 0.5
			_update_visual(delta, 0.0, 0.0, false)
			return
	else:
		attack_timer = max(0.0, attack_timer - delta)

	var speed_mult: float = slow_factor if slow_timer > 0.0 else 1.0
	if windup_left <= 0.0:
		if attack_timer <= 0.0 and dist <= range_now:
			# begin telegraphed melee windup
			windup_left = windup_total
			_attack_started_sfx = false
			_ring.visible = true
			combat.on_enemy_windup(self)
		elif dist > range_now * 0.8:
			var dir: Vector2
			if pos2.y < pz - 1.35:
				dir = Vector2(clamp(to_player.x * 0.5, -0.48, 0.48), 1.0).normalized()
			else:
				dir = to_player.normalized()
			pos2 += dir * speed * speed_mult * delta
			moving = 1.0

	# knockback and damping
	pos2 += kb * delta
	kb *= exp(-6.5 * delta)
	if kb.length_squared() < 0.001:
		kb = Vector2.ZERO

	# loose lane separation: keep enemies from stacking, clamp to the lane
	pos2.x = clamp(pos2.x, -3.82, 3.82)
	pos2.y = clamp(pos2.y, -14.2, pz - 0.62)
	position = Vector3(pos2.x, 0.0, pos2.y)
	_update_visual(delta, moving, speed_mult, false)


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
	var base_scale: float = float(data.scale)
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
				_core_mat.emission_energy_multiplier = 3.1 + 1.1 * sin(t * 4.2)
				_core_mat2.emission_energy_multiplier = 3.8 + 0.9 * sin(t * 5.4 + 1.0)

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
			var rs: float = attack_range() * 1.15 * (0.65 + 0.35 * w)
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
