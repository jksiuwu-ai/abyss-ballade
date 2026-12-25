extends Node3D
## Pooled solid lane obstacle for scrolling mode: an original procedural bog-stone
## monolith. Carried by ScrollManager, bounces balls, pushes the player and enemies
## out of its XZ circle, and recycles at the despawn line. No external assets.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const ArenaKit = preload("res://scripts/combat/arena_kit.gd")

var radius: float = 0.68
var active: bool = false
var variant: int = 0

var _built: bool = false
var _pivot: Node3D
var _rune_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _t: float = 0.0


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var rock := PixelArt.material(Color("#3a3f6e"), {"tex": "rock", "roughness": 0.96, "double_sided": true})
	var rock_d := PixelArt.material(Color("#252a4d"), {"tex": "rock", "roughness": 0.98})
	var stone := PixelArt.material(Color("#5b4f8e"), {"tex": "stone", "roughness": 0.9})
	var iron := PixelArt.material(Color("#2c2748"), {"tex": "stone", "metallic": 0.45, "roughness": 0.55})
	_rune_mat = PixelArt.material(Color("#63f1e4"), {"tex": "speckle", "emission": Color("#39d9cc"), "energy": 1.35, "roughness": 0.4, "mipmaps": false})
	_core_mat = PixelArt.material(Color("#c184ff"), {"tex": "speckle", "emission": Color("#9c4cf0"), "energy": 1.45, "roughness": 0.3, "mipmaps": false})
	PixelArt.shadow_quad(self, 2.3, 0.045, 0.72)
	_pivot = Node3D.new()
	_pivot.name = "ObstaclePivot"
	add_child(_pivot)
	# jagged stacked monolith chunks
	PixelArt.add_mesh(_pivot, PixelArt.box(Vector3(1.28, 0.34, 1.05)), rock_d, Vector3(0, 0.17, 0), Vector3(0, 8, 0), Vector3.ONE, "BaseSlab")
	PixelArt.add_mesh(_pivot, PixelArt.cylinder(0.56, 0.74, 0.92, 7), rock, Vector3(-0.05, 0.78, 0.02), Vector3(4, 18, -3), Vector3(1.0, 1.0, 0.86), "MainStone")
	PixelArt.add_mesh(_pivot, PixelArt.cylinder(0.34, 0.50, 0.66, 6), stone, Vector3(0.10, 1.52, -0.03), Vector3(-7, 42, 6), Vector3(0.94, 1.0, 0.84), "TopStone")
	PixelArt.add_mesh(_pivot, PixelArt.sphere(0.44, 6, 3), rock_d, Vector3(-0.44, 0.47, 0.26), Vector3(12, 30, 18), Vector3(1.0, 0.74, 0.92), "SideBoulderL")
	PixelArt.add_mesh(_pivot, PixelArt.sphere(0.36, 6, 3), rock, Vector3(0.48, 0.36, -0.18), Vector3(-8, 62, -14), Vector3(0.95, 0.78, 1.0), "SideBoulderR")
	# iron bindings and a glowing rune band
	PixelArt.add_mesh(_pivot, PixelArt.cylinder(0.62, 0.62, 0.13, 8), iron, Vector3(-0.04, 1.02, 0.02), Vector3(3, 18, -2), Vector3(1.0, 1.0, 0.88), "IronBand")
	PixelArt.add_mesh(_pivot, PixelArt.box(Vector3(0.12, 0.52, 0.05)), _rune_mat, Vector3(-0.02, 0.78, 0.66), Vector3(3, 6, 12), Vector3.ONE, "RuneStripA")
	PixelArt.add_mesh(_pivot, PixelArt.box(Vector3(0.34, 0.09, 0.055)), _rune_mat, Vector3(-0.02, 0.98, 0.67), Vector3(3, 6, -28), Vector3.ONE, "RuneCross")
	# violet crystal shard core crowning the heap
	PixelArt.add_mesh(_pivot, PixelArt.cone(0.21, 0.55, 5), _core_mat, Vector3(0.08, 2.02, 0.0), Vector3(0, 0, -12), Vector3.ONE, "CoreShard")
	PixelArt.add_mesh(_pivot, PixelArt.cone(0.13, 0.38, 5), _rune_mat, Vector3(-0.24, 1.88, 0.08), Vector3(0, 0, 24), Vector3.ONE, "SideShard")
	# Rich chamfered monolith upgrade + crystal crown (vertex-coloured kit batch).
	var th: Dictionary = ArenaKit.theme_for(4)
	var kit_mat := PixelArt.material(Color(1, 1, 1), {"tex": "rock", "vertex_color": true, "double_sided": true, "roughness": 0.95, "specular": 0.2})
	var kst := SurfaceTool.new()
	kst.begin(Mesh.PRIMITIVE_TRIANGLES)
	ArenaKit.chamfered_box(kst, Vector3(0.0, 0.20, 0.0), Vector3(1.16, 0.40, 0.94), Vector3(0, 8, 0), th.stone_dk, 0.075, th.stone)
	ArenaKit.prism(kst, Vector3(-0.04, 0.38, 0.02), 0.62, 0.50, 0.84, 9, Vector3(3, 12, -3), th.stone, th.stone_hi, true)
	ArenaKit.prism(kst, Vector3(0.06, 1.20, -0.02), 0.46, 0.30, 0.70, 8, Vector3(-5, 28, 5), mix_col(th.stone, th.stone_hi, 0.35), th.stone_hi, true)
	ArenaKit.chamfered_box(kst, Vector3(0.06, 1.94, 0.0), Vector3(0.62, 0.18, 0.52), Vector3(0, 20, 4), th.trim, 0.045)
	ArenaKit.crystal(kst, Vector3(0.10, 2.02, 0.02), 0.86, 0.22, 6, Vector3(-8, 22, 10), th.crystal, th.crystal_hi)
	ArenaKit.crystal(kst, Vector3(-0.34, 1.72, 0.10), 0.52, 0.13, 6, Vector3(12, 0, 26), th.crystal, th.crystal_hi)
	ArenaKit.crystal(kst, Vector3(0.44, 1.62, -0.12), 0.44, 0.11, 6, Vector3(-10, 40, -22), th.crystal_hi.lerp(th.crystal, 0.3), th.crystal_hi)
	var kit_mi := MeshInstance3D.new()
	kit_mi.name = "ObstacleKit"
	kit_mi.mesh = kst.commit()
	kit_mi.material_override = kit_mat
	kit_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_pivot.add_child(kit_mi)
	var glow_mat := PixelArt.glow_material("glow_soft", Color(0.68, 0.42, 1.0, 0.30), {"vertex_color": false, "billboard": true, "priority": 1})
	var quad := QuadMesh.new()
	quad.size = Vector2(2.6, 2.6)
	quad.material = glow_mat
	var glow := MeshInstance3D.new()
	glow.name = "ObstacleGlow"
	glow.mesh = quad
	glow.position = Vector3(0.05, 1.25, 0.0)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(glow)


func mix_col(a: Color, b: Color, t: float) -> Color:
	return a.lerp(b, clampf(t, 0.0, 1.0))


func activate(x: float, z: float, idx: int = 0) -> void:
	_ensure_built()
	active = true
	variant = idx
	position = Vector3(x, 0.0, z)
	visible = true
	set_process(true)
	if _pivot != null:
		_pivot.rotation = Vector3.ZERO
		_pivot.position = Vector3.ZERO
		_pivot.scale = Vector3.ONE


func deactivate() -> void:
	active = false
	visible = false
	set_process(false)


func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	if _core_mat != null:
		_core_mat.emission_energy_multiplier = 1.35 + 0.35 * sin(_t * 3.4 + float(variant) * 1.3)
	if _rune_mat != null:
		_rune_mat.emission_energy_multiplier = 1.25 + 0.22 * sin(_t * 2.2 + float(variant))
