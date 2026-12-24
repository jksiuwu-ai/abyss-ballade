extends Node3D
## A relay orb. It travels and ricochets on the XZ plane, strikes enemies, then falls
## back toward the ward line. Move the Orbwarden under a descending orb to catch it
## and relaunch it almost immediately.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")

const HOVER_Y := 0.86

const TYPES := {
	"amber": {
		"name": "SUNSTONE", "tag": "BALANCED", "color": Color("#ffc247"), "light": Color("#ffb23e"),
		"ring": Color("#ffe39a"), "damage": 20.0, "speed": 11.2, "size": 0.41, "cooldown": 1.35,
	},
	"tide": {
		"name": "FROSTPEARL", "tag": "SLOWS FOES", "color": Color("#49dcff"), "light": Color("#3fc9ff"),
		"ring": Color("#d6f8ff"), "damage": 14.0, "speed": 12.1, "size": 0.37, "cooldown": 1.2,
	},
	"ember": {
		"name": "CINDERBALL", "tag": "SPLASH HIT", "color": Color("#ff6a3d"), "light": Color("#ff6a3d"),
		"ring": Color("#ffd166"), "damage": 16.0, "speed": 10.7, "size": 0.46, "cooldown": 1.5,
	},
	"volt": {
		"name": "STORMGLASS", "tag": "CHAIN ZAP", "color": Color("#ddff5a"), "light": Color("#d4ff4d"),
		"ring": Color("#f6ffc0"), "damage": 12.0, "speed": 12.9, "size": 0.35, "cooldown": 1.15,
	},
}

var slot_index: int = 0
var kind: String = "amber"
var data: Dictionary = {}
var combat: Node = null

var visual_radius: float = 0.41
var collision_radius: float = 0.39
var speed: float = 11.0
var vel: Vector2 = Vector2.ZERO
var age: float = 0.0
var finished: bool = false

var _phase: float = 0.0
var _t: float = 0.0
var _pivot: Node3D
var _ring_a: MeshInstance3D
var _ring_b: MeshInstance3D
var _ground_glow: MeshInstance3D
var _ground_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _light: OmniLight3D
var _trail: CPUParticles3D
var _checked_catch: bool = false


func setup(slot: int, kind_key: String, combat_ref: Node) -> void:
	slot_index = slot
	kind = kind_key if TYPES.has(kind_key) else "amber"
	data = TYPES[kind]
	combat = combat_ref
	visual_radius = float(data.size)
	collision_radius = visual_radius * 0.95
	speed = float(data.speed)


func _ready() -> void:
	if data.is_empty():
		data = TYPES[kind]
		visual_radius = float(data.size)
		collision_radius = visual_radius * 0.95
		speed = float(data.speed)
	_phase = randf() * TAU
	_build_visuals()


func _fade_ramp(alpha_mid: float = 0.7) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 1), Color(1, 1, 1, alpha_mid), Color(1, 1, 1, 0)
	])
	return g


func _build_visuals() -> void:
	var color: Color = data.color
	var ring_col: Color = data.ring
	var r: float = visual_radius
	_pivot = Node3D.new()
	_pivot.name = "OrbPivot"
	add_child(_pivot)

	# faceted pixel-textured core
	var orb_mat := PixelArt.material(Color(1, 1, 1), {
		"tex": "orb_" + kind, "emission": color, "energy": 0.62, "roughness": 0.35, "specular": 0.6, "mipmaps": false
	})
	var core := PixelArt.add_mesh(_pivot, PixelArt.sphere(r, 12, 6), orb_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "Core")
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# gyroscope rune rings
	var ring_mat := PixelArt.material(ring_col, {
		"metallic": 0.45, "roughness": 0.3, "emission": ring_col, "energy": 0.45, "tex": "speckle"
	})
	_ring_a = PixelArt.add_mesh(_pivot, PixelArt.torus(r * 1.08, r * 1.24, 12, 4), ring_mat, Vector3.ZERO, Vector3(24, 0, 14), Vector3.ONE, "RingA")
	_ring_b = PixelArt.add_mesh(_pivot, PixelArt.torus(r * 1.18, r * 1.3, 10, 4), ring_mat, Vector3.ZERO, Vector3(-52, 30, 0), Vector3.ONE, "RingB")
	_ring_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# four crystal studs (north / south / left / right)
	var stud_mat := PixelArt.material(ring_col, {"metallic": 0.3, "roughness": 0.4, "emission": color, "energy": 0.75, "tex": "speckle"})
	for dir in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT]:
		var pos: Vector3 = dir * r * 1.04
		var rot := Vector3.ZERO
		if dir == Vector3.DOWN:
			rot = Vector3(180, 0, 0)
		elif dir == Vector3.LEFT:
			rot = Vector3(0, 0, 90)
		elif dir == Vector3.RIGHT:
			rot = Vector3(0, 0, -90)
		var stud := PixelArt.add_mesh(_pivot, PixelArt.cone(r * 0.26, r * 0.62, 4), stud_mat, pos, rot)
		stud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# camera-facing pixel glow halo
	_glow_mat = PixelArt.glow_material("glow_soft", Color(color.r, color.g, color.b, 0.36), {"vertex_color": false, "billboard": true, "priority": 2})
	var glow := MeshInstance3D.new()
	glow.name = "Halo"
	var qm := QuadMesh.new()
	qm.size = Vector2(r * 4.4, r * 4.4)
	qm.material = _glow_mat
	glow.mesh = qm
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)

	# additive pool of light on the floor (telegraphs the catch lane while descending)
	_ground_mat = PixelArt.glow_material("glow_soft", Color(color.r, color.g, color.b, 0.32), {"vertex_color": false, "priority": 1})
	_ground_glow = PixelArt.add_mesh(
		self, PixelArt.quad_plane(r * 4.6, r * 4.6), _ground_mat,
		Vector3(0, 0.045 - HOVER_Y, 0), Vector3.ZERO, Vector3.ONE, "GroundGlow"
	)
	_ground_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# pixel spark trail
	_trail = CPUParticles3D.new()
	_trail.name = "Trail"
	_trail.amount = 20
	_trail.lifetime = 0.3
	_trail.preprocess = 0.15
	_trail.randomness = 0.4
	_trail.local_coords = false
	_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_trail.emission_sphere_radius = r * 0.28
	_trail.direction = Vector3(0, 1, 0)
	_trail.spread = 180.0
	_trail.initial_velocity_min = 0.05
	_trail.initial_velocity_max = 0.4
	_trail.gravity = Vector3(0, 0.35, 0)
	_trail.scale_amount_min = 0.2
	_trail.scale_amount_max = 0.42
	_trail.angle_min = 0.0
	_trail.angle_max = 360.0
	_trail.angular_velocity_min = -120.0
	_trail.angular_velocity_max = 120.0
	_trail.color = color.lightened(0.1)
	_trail.color_ramp = _fade_ramp(0.55)
	_trail.mesh = PixelArt.particle_mesh(r * 0.74, "spark", true)
	add_child(_trail)

	_light = OmniLight3D.new()
	_light.name = "OrbLight"
	_light.light_color = data.light
	_light.light_energy = 0.95
	_light.omni_range = 3.9
	_light.omni_attenuation = 1.6
	_light.shadow_enabled = false
	add_child(_light)


func launch(pos2d: Vector2, dir: Vector2) -> void:
	var d: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2(0, -1)
	vel = d * speed
	position = Vector3(pos2d.x, HOVER_Y, pos2d.y)
	age = 0.0
	finished = false
	_checked_catch = false


func _physics_process(delta: float) -> void:
	if finished or combat == null or not is_instance_valid(combat) or combat.state != "playing":
		return
	age += delta
	var pos2 := Vector2(position.x, position.z)
	pos2 += vel * delta

	# side cliffs
	var x_limit: float = combat.LANE_HALF_WIDTH - 0.10 - collision_radius
	if pos2.x > x_limit:
		pos2.x = 2.0 * x_limit - pos2.x
		vel.x = -absf(vel.x)
		combat.on_ball_bounce(Vector3(x_limit, HOVER_Y, pos2.y), Vector2(-1, 0), self)
	elif pos2.x < -x_limit:
		pos2.x = -2.0 * x_limit - pos2.x
		vel.x = absf(vel.x)
		combat.on_ball_bounce(Vector3(-x_limit, HOVER_Y, pos2.y), Vector2(1, 0), self)

	# rune seal at the top of the lane
	var top_limit: float = combat.BALL_TOP_Z + collision_radius
	if pos2.y < top_limit:
		pos2.y = 2.0 * top_limit - pos2.y
		vel.y = absf(vel.y)
		combat.on_ball_bounce(Vector3(pos2.x, HOVER_Y, top_limit), Vector2(0, 1), self)

	# enemy collisions (2D circles on XZ)
	var enemies: Array = combat.get_enemies()
	for e in enemies:
		if e == null or not is_instance_valid(e) or e.is_dead:
			continue
		var ep := Vector2(e.position.x, e.position.z)
		var diff := ep - pos2
		var min_d: float = collision_radius + float(e.radius)
		var d2: float = diff.length_squared()
		if d2 < min_d * min_d:
			var n: Vector2 = diff.normalized() if d2 > 0.000001 else Vector2(0, -1)
			# push the orb cleanly outside the enemy then bounce off its round hide
			pos2 = ep - n * (min_d + 0.025)
			var vn: float = vel.dot(n)
			if vn > 0.0:
				# proper reflection about the enemy's tangent plus a hair of bounce energy
				vel -= (2.04 * vn) * n
				if vel.length() > speed * 1.12:
					vel = vel.normalized() * speed * 1.12
			if vel.length_squared() < 0.5:
				vel = -n * speed
			var hit_xz: Vector2 = pos2.lerp(ep, 0.55)
			combat.apply_ball_hit(self, e, Vector3(hit_xz.x, 0.78, hit_xz.y), n)
			break

	position.x = pos2.x
	position.z = pos2.y

	# relay catch test when descending across the ward line
	if not _checked_catch and vel.y > 0.0 and pos2.y >= combat.player.position.z - 0.58:
		_checked_catch = true
		var caught: bool = absf(pos2.x - combat.player.position.x) <= combat.player.catch_radius + 0.06
		if caught:
			finished = true
			combat.on_ball_finished(self, true, pos2)
			return
		else:
			combat.on_ball_missed(self, pos2)

	# missed orbs fall past the player and fade out
	if pos2.y > combat.BALL_MISS_Z:
		finished = true
		combat.on_ball_finished(self, false, pos2)
		return
	if age > 18.0:
		finished = true
		combat.on_ball_finished(self, false, pos2)
		return


func _process(delta: float) -> void:
	_t += delta
	if _pivot == null:
		return
	position.y = HOVER_Y + sin(_t * 5.6 + _phase) * 0.055
	# spin the faceted core along its motion
	var av: Vector3 = Vector3(vel.y, 0.25, -vel.x)
	if av.length_squared() > 0.01:
		_pivot.rotate(av.normalized(), delta * 5.2)
	if _ring_a != null:
		_ring_a.rotate_y(delta * 3.4)
		_ring_a.rotate_x(delta * 1.7)
	if _ring_b != null:
		_ring_b.rotate_y(-delta * 2.6)
		_ring_b.rotate_z(delta * 1.9)
	var pulse: float = 0.5 + 0.5 * sin(_t * 7.0 + _phase)
	if _light != null:
		_light.light_energy = 0.85 + 0.2 * pulse
	if _ground_glow != null:
		var descending: bool = vel.y > 0.2
		var s: float = 1.0 + (0.24 if descending else 0.0) + 0.08 * pulse
		_ground_glow.scale = Vector3(s, s, s)
		var target_alpha: float = 0.54 if descending else 0.32
		_ground_mat.albedo_color = Color(data.color.r, data.color.g, data.color.b, target_alpha)

	position.y = max(position.y, 0.3)
