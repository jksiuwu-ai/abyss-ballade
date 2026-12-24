extends Node3D
## Active projectile ball. Purely handles XZ motion, wall bounce, enemy contact callbacks
## and its original low-poly pixel visuals read from BallDefinition.
## No aim logic, no slot bookkeeping, no hardcoded element effects live here.

const HitShape = preload("res://scripts/combat/hit_shape.gd")
const PixelArt = preload("res://scripts/combat/pixel_art.gd")

const HOVER_Y := 0.86

var pool = null
var runtime: Dictionary = {}
var definition = null
var finished: bool = false

var visual_radius: float = 0.36
var collision_radius: float = 0.342
var vel: Vector2 = Vector2.ZERO

var _launch_speed: float = 11.2
var _phase: float = 0.0
var _t: float = 0.0
var _evolve_ring: MeshInstance3D
var _pivot: Node3D
var _ring_a: MeshInstance3D
var _ring_b: MeshInstance3D
var _ground_glow: MeshInstance3D
var _ground_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _light: OmniLight3D
var _trail: CPUParticles3D


func configure(pool_ref, runtime_ref: Dictionary) -> void:
	pool = pool_ref
	runtime = runtime_ref
	definition = runtime.get("def", null)
	finished = false
	_phase = randf() * TAU
	if definition != null:
		visual_radius = float(definition.size)
		collision_radius = visual_radius * 0.95


func _ready() -> void:
	if definition == null:
		return
	_build_visuals()


func launch(origin: Vector2, dir: Vector2, launch_speed: float) -> void:
	_launch_speed = maxf(0.5, launch_speed)
	var d: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2(0, -1)
	vel = d * _launch_speed
	position = Vector3(origin.x, HOVER_Y, origin.y)
	finished = false
	set_physics_process(true)
	set_process(true)
	visible = true
	if runtime is Dictionary:
		runtime["speed"] = _launch_speed


## Scroll-mode pooling: reuse the same node (same ball definition visuals).
func reset_for_reuse(pool_ref, runtime_ref: Dictionary) -> void:
	configure(pool_ref, runtime_ref)
	finished = false
	vel = Vector2.ZERO
	_t = 0.0
	_phase = randf() * TAU
	if _pivot != null:
		_pivot.position = Vector3.ZERO
	if _ground_glow != null:
		_ground_glow.scale = Vector3.ONE
	set_physics_process(true)
	set_process(true)
	visible = true


func deactivate_for_pool() -> void:
	finished = true
	vel = Vector2.ZERO
	visible = false
	set_physics_process(false)
	set_process(false)
	runtime = {}


func _fade_ramp(alpha_mid: float = 0.7) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 1), Color(1, 1, 1, alpha_mid), Color(1, 1, 1, 0)
	])
	return g


func _build_visuals() -> void:
	var color: Color = definition.color
	var ring_col: Color = definition.ring_color
	var r: float = visual_radius
	_pivot = Node3D.new()
	_pivot.name = "OrbPivot"
	add_child(_pivot)

	# pixel-textured low-poly core
	var orb_mat := PixelArt.material(Color(1, 1, 1), {
		"tex": "orb_" + str(definition.texture_id),
		"emission": color, "energy": 0.62, "roughness": 0.35, "specular": 0.6, "mipmaps": false
	})
	var core := PixelArt.add_mesh(_pivot, PixelArt.sphere(r, 12, 6), orb_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "Core")
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# rune rings: 1 or 2 depending on definition
	var ring_mat := PixelArt.material(ring_col, {
		"metallic": 0.45, "roughness": 0.3, "emission": ring_col, "energy": 0.45, "tex": "speckle"
	})
	if int(definition.visual_rings) >= 1:
		_ring_a = PixelArt.add_mesh(_pivot, PixelArt.torus(r * 1.08, r * 1.24, 12, 4), ring_mat, Vector3.ZERO, Vector3(24, 0, 14), Vector3.ONE, "RingA")
		_ring_a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if int(definition.visual_rings) >= 2:
		_ring_b = PixelArt.add_mesh(_pivot, PixelArt.torus(r * 1.18, r * 1.3, 10, 4), ring_mat, Vector3.ZERO, Vector3(-52, 30, 0), Vector3.ONE, "RingB")
		_ring_b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Phase 4: fusion orbs wear an extra orbiting ring; evolved APEX orbs glow gold.
	var orb_inst = runtime.get("instance", null) if runtime is Dictionary else null
	if orb_inst != null:
		var is_fusion_orb: bool = bool(orb_inst.is_fusion()) if orb_inst.has_method("is_fusion") else false
		var is_evolved_orb: bool = bool(orb_inst.evolved) if orb_inst.get("evolved") != null else false
		if is_fusion_orb or is_evolved_orb:
			var ev_col: Color = Color("#ffd166") if is_evolved_orb else definition.ring_color.lightened(0.25)
			var ev_mat := PixelArt.material(ev_col, {
				"metallic": 0.5, "roughness": 0.25, "emission": ev_col, "energy": 0.9 if not is_evolved_orb else 1.35, "tex": "speckle"
			})
			_evolve_ring = PixelArt.add_mesh(_pivot, PixelArt.torus(r * 1.34, r * 1.46, 12, 4), ev_mat, Vector3.ZERO, Vector3(64, 20, 0), Vector3.ONE, "FusionRing")
			_evolve_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# four crystal studs (N/S/E/W)
	if bool(definition.visual_studs):
		var stud_mat := PixelArt.material(ring_col, {
			"metallic": 0.3, "roughness": 0.4, "emission": color, "energy": 0.75, "tex": "speckle"
		})
		var stud_defs := [
			[Vector3.UP, Vector3.ZERO],
			[Vector3.DOWN, Vector3(180, 0, 0)],
			[Vector3.LEFT, Vector3(0, 0, 90)],
			[Vector3.RIGHT, Vector3(0, 0, -90)],
		]
		for sd in stud_defs:
			var dir: Vector3 = sd[0]
			var stud := PixelArt.add_mesh(_pivot, PixelArt.cone(r * 0.26, r * 0.62, 4), stud_mat, dir * r * 1.04, sd[1])
			stud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# outward spikes (Serrated 6, Spark/Brood/Bomb 4, etc.)
	var spikes: int = clampi(int(definition.visual_spikes), 0, 6)
	if spikes > 0:
		var spike_mat := PixelArt.material(ring_col.lightened(0.1), {
			"roughness": 0.4, "emission": color, "energy": 0.55, "tex": "speckle"
		})
		var spike_defs := [
			[Vector3(0, r * 0.92, 0), Vector3(0, 0, 0)],
			[Vector3(0, -r * 0.92, 0), Vector3(180, 0, 0)],
			[Vector3(-r * 0.92, 0, 0), Vector3(0, 0, 90)],
			[Vector3(r * 0.92, 0, 0), Vector3(0, 0, -90)],
			[Vector3(0, 0, r * 0.92), Vector3(90, 0, 0)],
			[Vector3(0, 0, -r * 0.92), Vector3(-90, 0, 0)],
		]
		for i in spikes:
			var sp := PixelArt.add_mesh(_pivot, PixelArt.cone(r * 0.24, r * 0.64, 4), spike_mat, spike_defs[i][0], spike_defs[i][1])
			sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# camera-facing pixel halo
	_glow_mat = PixelArt.glow_material("glow_soft", Color(color.r, color.g, color.b, float(definition.glow_alpha)), {"vertex_color": false, "billboard": true, "priority": 2})
	var glow := MeshInstance3D.new()
	glow.name = "Halo"
	var qm := QuadMesh.new()
	qm.size = Vector2(r * 4.4, r * 4.4)
	qm.material = _glow_mat
	glow.mesh = qm
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)

	# additive light pool on the floor (helps read catch positions)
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
	_light.light_color = definition.light_color
	_light.light_energy = 0.95
	_light.omni_range = 3.9
	_light.omni_attenuation = 1.6
	_light.shadow_enabled = false
	add_child(_light)


func _physics_process(delta: float) -> void:
	if finished or pool == null or runtime.is_empty():
		return
	if bool(runtime.get("finished", false)):
		finished = true
		return
	if pool.combat == null or str(pool.combat.state) != "playing":
		return
	# Sub-step long frames / fast balls so a circle can never tunnel through a
	# narrow polygon edge or clip a corner before contact is resolved.
	var move_len: float = vel.length() * delta
	var max_step: float = maxf(0.055, collision_radius * 0.34)
	var steps: int = clampi(int(ceil(move_len / max_step)), 1, 16)
	var sub_dt: float = delta / float(steps)
	for _i in steps:
		if finished or runtime.is_empty() or bool(runtime.get("finished", false)):
			return
		if not _step_motion(sub_dt):
			return


## Advance one short step and resolve walls, scrolling obstacles and enemy hit shapes.
## Returns false when the ball was consumed/finished and must stop simulating.
func _step_motion(dt: float) -> bool:
	var pos2 := Vector2(position.x, position.z)
	pos2 += vel * dt

	# side cliffs / walls
	var x_limit: float = pool.get_wall_limit(collision_radius)
	if pos2.x > x_limit:
		pos2.x = 2.0 * x_limit - pos2.x
		vel.x = -absf(vel.x)
		pool.on_wall_bounce(self, pos2, Vector2(-1, 0))
	elif pos2.x < -x_limit:
		pos2.x = -2.0 * x_limit - pos2.x
		vel.x = absf(vel.x)
		pool.on_wall_bounce(self, pos2, Vector2(1, 0))

	# rune seal at the top of the lane
	var top_limit: float = pool.get_top_limit(collision_radius)
	if pos2.y < top_limit:
		pos2.y = 2.0 * top_limit - pos2.y
		vel.y = absf(vel.y)
		pool.on_wall_bounce(self, pos2, Vector2(0, 1))

	position.x = pos2.x
	position.z = pos2.y

	# pooled scrolling obstacles (solid bog-stone monoliths)
	if pool.combat != null and pool.combat.has_method("get_scroll_manager"):
		var sm = pool.combat.get_scroll_manager()
		if sm != null:
			for o in sm.get_obstacles():
				if o == null or not is_instance_valid(o):
					continue
				var oc := Vector2(float(o.position.x), float(o.position.z))
				var odiff := pos2 - oc
				var omin: float = collision_radius + float(o.radius) * 0.94
				var od2: float = odiff.length_squared()
				if od2 >= omin * omin:
					continue
				var on: Vector2 = odiff.normalized() if od2 > 0.000001 else Vector2(0, 1)
				pos2 = oc + on * (omin + 0.025)
				var ovn: float = vel.dot(on)
				if ovn < 0.0:
					vel -= (2.02 * ovn) * on
					if vel.length() > _launch_speed * 1.08:
						vel = vel.normalized() * _launch_speed * 1.08
				position.x = pos2.x
				position.z = pos2.y
				pool.on_obstacle_bounce(self, pos2, on)

	# enemies: exact convex-polygon or circle contact on XZ; snapshot so summons/splits
	# spawned mid-hit stay safe.
	var enemies: Array = pool.combat.get_enemies().duplicate()
	for e in enemies:
		if e == null or not is_instance_valid(e) or e.is_dead:
			continue
		var ep := Vector2(float(e.position.x), float(e.position.z))
		var poly: PackedVector2Array = e.hit_polygon_local
		if poly.size() >= 3:
			var contact: Dictionary = HitShape.circle_vs_polygon(pos2 - ep, collision_radius, poly)
			if contact.is_empty():
				continue
			# `n` points out of the monster toward the ball (bounce + correction).
			var n: Vector2 = contact.get("normal", Vector2(0.0, 1.0))
			var hit_xz: Vector2 = ep + Vector2(contact.get("point", Vector2.ZERO))
			# Keep the callback's historical normal orientation (incoming ball -> enemy).
			var outcome: String = pool.resolve_enemy_contact(self, e, -n, hit_xz)
			if finished or bool(runtime.get("finished", false)):
				return false
			if outcome == "bounce":
				pos2 = hit_xz + n * (collision_radius + 0.025)
				var vn: float = vel.dot(n)
				if vn < 0.0:
					vel -= (2.04 * vn) * n
					if vel.length() > _launch_speed * 1.08:
						vel = vel.normalized() * _launch_speed * 1.08
				if vel.length_squared() < 0.5:
					vel = n * _launch_speed
				position.x = pos2.x
				position.z = pos2.y
				break
			elif outcome == "consumed":
				return false
			# "pass": piercing or on cooldown; keep flying through.
			continue
		# Circle-bodied monsters keep the exact original contact response.
		var diff := ep - pos2
		var min_d: float = collision_radius + float(e.radius)
		var d2: float = diff.length_squared()
		if d2 >= min_d * min_d:
			continue
		var cn: Vector2 = diff.normalized() if d2 > 0.000001 else Vector2(0, -1)
		var chit_xz: Vector2 = pos2.lerp(ep, 0.55)
		var c_outcome: String = pool.resolve_enemy_contact(self, e, cn, chit_xz)
		if finished or bool(runtime.get("finished", false)):
			return false
		if c_outcome == "bounce":
			pos2 = ep - cn * (min_d + 0.025)
			var cvn: float = vel.dot(cn)
			if cvn > 0.0:
				vel -= (2.04 * cvn) * cn
				if vel.length() > _launch_speed * 1.08:
					vel = vel.normalized() * _launch_speed * 1.08
			if vel.length_squared() < 0.5:
				vel = -cn * _launch_speed
			position.x = pos2.x
			position.z = pos2.y
			break
		elif c_outcome == "consumed":
			return false
		# "pass": piercing or on cooldown; keep flying.
	return true


func _process(delta: float) -> void:
	_t += delta
	if _pivot == null or definition == null:
		return
	position.y = HOVER_Y + sin(_t * 5.6 + _phase) * 0.055
	var av: Vector3 = Vector3(vel.y, 0.25, -vel.x)
	if av.length_squared() > 0.01:
		_pivot.rotate(av.normalized(), delta * 5.2)
	if _ring_a != null:
		_ring_a.rotate_y(delta * 3.4)
		_ring_a.rotate_x(delta * 1.7)
	if _ring_b != null:
		_ring_b.rotate_y(-delta * 2.6)
		_ring_b.rotate_z(delta * 1.9)
	if _evolve_ring != null:
		_evolve_ring.rotate_y(delta * 4.2)
		_evolve_ring.rotate_x(delta * 2.3)
	var pulse: float = 0.5 + 0.5 * sin(_t * 7.0 + _phase)
	if _light != null:
		_light.light_energy = 0.85 + 0.2 * pulse
	if _ground_glow != null:
		var descending: bool = vel.y > 0.2
		var s: float = 1.0 + (0.24 if descending else 0.0) + 0.08 * pulse
		_ground_glow.scale = Vector3(s, s, s)
		var target_alpha: float = 0.54 if descending else 0.32
		var col: Color = definition.color
		_ground_mat.albedo_color = Color(col.r, col.g, col.b, target_alpha)
