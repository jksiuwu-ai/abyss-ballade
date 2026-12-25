extends RefCounted
## Pooled-free, one-shot visual effects built entirely from generated pixel textures.
## All effects are parented to the scene's "Effects" node and delete themselves.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")


static func _fade_ramp(mid_alpha: float = 0.82) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 1),
		Color(1, 1, 1, mid_alpha),
		Color(1, 1, 1, 0),
	])
	return g


static func burst(
	parent: Node3D,
	pos: Vector3,
	color: Color,
	amount: int = 12,
	speed: float = 3.6,
	size: float = 0.38,
	lifetime: float = 0.5,
	gravity: float = -7.0,
	tex_name: String = "spark"
) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var p := CPUParticles3D.new()
	p.name = "Burst"
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = true
	p.explosiveness = 0.95
	p.randomness = 0.35
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = max(0.08, size * 0.5)
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, gravity, 0)
	p.damping_min = 1.2
	p.damping_max = 2.8
	p.scale_amount_min = size * 0.45
	p.scale_amount_max = size
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -180.0
	p.angular_velocity_max = 180.0
	p.color = color
	p.color_ramp = _fade_ramp()
	p.mesh = PixelArt.particle_mesh(max(0.12, size * 0.9), tex_name, true)
	p.position = pos
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


static func glow_flash(
	parent: Node3D,
	pos: Vector3,
	color: Color,
	size: float = 2.2,
	duration: float = 0.28,
	alpha: float = 0.8,
	tall: float = 1.0,
	billboard: bool = true
) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mat := PixelArt.glow_material("glow_soft", Color(color.r, color.g, color.b, alpha), {
		"vertex_color": false,
		"billboard": billboard,
		"priority": 2,
	})
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size * tall)
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "GlowFlash"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.scale = Vector3(0.35, 0.6 if tall > 1.0 else 0.35, 1.0)
	parent.add_child(mi)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.15, 1.15, 1.0), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


static func ring_pulse(
	parent: Node3D,
	pos: Vector3,
	color: Color,
	radius_end: float = 2.4,
	duration: float = 0.45,
	start_fraction: float = 0.2,
	alpha: float = 0.95,
	delay: float = 0.0
) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mat := PixelArt.glow_material("ring", Color(color.r, color.g, color.b, alpha), {
		"vertex_color": false,
		"priority": 2,
	})
	var mi := MeshInstance3D.new()
	mi.name = "RingPulse"
	# Quad size is 2.0, and the ring texture's bright edge sits at ~0.87 of the half-size.
	mi.mesh = PixelArt.quad_plane(2.0, 2.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(pos.x, max(pos.y, 0.055), pos.z)
	var end_scale: float = radius_end * 1.15
	var start_scale: float = max(0.02, end_scale * start_fraction)
	mi.scale = Vector3(start_scale, start_scale, start_scale)
	parent.add_child(mi)
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(end_scale, end_scale, end_scale), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


static func light_flash(
	parent: Node3D,
	pos: Vector3,
	color: Color,
	energy: float = 3.0,
	light_range: float = 5.5,
	duration: float = 0.3
) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var l := OmniLight3D.new()
	l.name = "LightFlash"
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	l.position = pos + Vector3(0, 0.8, 0)
	parent.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(l.queue_free)


static func lightning(parent: Node3D, from: Vector3, to: Vector3, color: Color, width: float = 0.11, duration: float = 0.2) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var dir: Vector3 = to - from
	var length: float = dir.length()
	if length < 0.05:
		return
	var dir_n: Vector3 = dir / length
	var mid: Vector3 = (from + to) * 0.5
	var view_dir: Vector3 = (Vector3(0, 17, 11) - mid).normalized()
	var side: Vector3 = dir_n.cross(view_dir)
	if side.length() < 0.01:
		side = dir_n.cross(Vector3.UP)
	side = side.normalized()
	var segments: int = max(3, int(length / 0.55))
	var points: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(from.x * 731.0 + from.z * 133.0 + to.x * 451.0 + to.z * 617.0)) + 17
	for i in segments + 1:
		var t: float = float(i) / float(segments)
		var p: Vector3 = from.lerp(to, t)
		if i > 0 and i < segments:
			p += side * rng.randf_range(-0.28, 0.28) + Vector3(0, rng.randf_range(-0.12, 0.12), 0)
		points.append(p)
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in segments:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var w0: float = width * (0.75 + 0.25 * sin(float(i) * 2.7))
		var w1: float = width * (0.75 + 0.25 * sin(float(i + 1) * 2.7))
		var base: int = verts.size()
		verts.append(a - side * w0)
		verts.append(a + side * w0)
		verts.append(b - side * w1)
		verts.append(b + side * w1)
		idx.append(base)
		idx.append(base + 1)
		idx.append(base + 2)
		idx.append(base + 1)
		idx.append(base + 3)
		idx.append(base + 2)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := PixelArt.material(Color(color.r, color.g, color.b, 1.0), {
		"unshaded": true,
		"additive": true,
		"double_sided": true,
		"priority": 3,
	})
	# bright white core made by adding a second, narrower ribbon on top
	var core := ArrayMesh.new()
	var verts2 := PackedVector3Array()
	var idx2 := PackedInt32Array()
	for i in segments:
		var a2: Vector3 = points[i]
		var b2: Vector3 = points[i + 1]
		var base2: int = verts2.size()
		verts2.append(a2 - side * width * 0.35)
		verts2.append(a2 + side * width * 0.35)
		verts2.append(b2 - side * width * 0.35)
		verts2.append(b2 + side * width * 0.35)
		idx2.append(base2)
		idx2.append(base2 + 1)
		idx2.append(base2 + 2)
		idx2.append(base2 + 1)
		idx2.append(base2 + 3)
		idx2.append(base2 + 2)
	var arrays2 := []
	arrays2.resize(Mesh.ARRAY_MAX)
	arrays2[Mesh.ARRAY_VERTEX] = verts2
	arrays2[Mesh.ARRAY_INDEX] = idx2
	core.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays2)
	var mat2 := PixelArt.material(Color(1.0, 1.0, 0.92, 1.0).lerp(color, 0.25), {
		"unshaded": true,
		"additive": true,
		"double_sided": true,
		"priority": 4,
	})
	var holder := Node3D.new()
	holder.name = "Lightning"
	parent.add_child(holder)
	var outer := MeshInstance3D.new()
	outer.mesh = am
	outer.material_override = mat
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(outer)
	var inner := MeshInstance3D.new()
	inner.mesh = core
	inner.material_override = mat2
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(inner)
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mat, "albedo_color:a", 0.0, duration)
	tw.tween_property(mat2, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(holder.queue_free)


static func hit_spark(parent: Node3D, pos: Vector3, color: Color, amount: int = 7, big: bool = false) -> void:
	burst(parent, pos, color.lightened(0.15), amount, 3.8 if big else 3.0, 0.34 if big else 0.26, 0.38, -6.0, "spark")
	ring_pulse(parent, Vector3(pos.x, 0.06, pos.z), color, 1.15 if big else 0.85, 0.28, 0.25, 0.75)


static func portal(parent: Node3D, pos: Vector3, color: Color, strong: bool = false) -> void:
	var base_y: float = max(0.055, pos.y)
	ring_pulse(parent, Vector3(pos.x, base_y, pos.z), color, 1.65 if strong else 1.25, 0.55, 0.15, 0.95)
	ring_pulse(parent, Vector3(pos.x, base_y, pos.z), color.lightened(0.3), 0.95 if strong else 0.75, 0.42, 0.15, 0.7, 0.06)
	glow_flash(parent, pos + Vector3(0, 1.1, 0), color, 1.9 if strong else 1.4, 0.36, 0.42, 1.5, true)
	burst(parent, pos + Vector3(0, 0.35, 0), color, 14 if strong else 9, 2.8, 0.28, 0.65, -2.2, "spark")
	light_flash(parent, pos, color, 3.2 if strong else 2.0, 6.0 if strong else 4.8, 0.36)


static func death_burst(parent: Node3D, pos: Vector3, color: Color, big: bool = false) -> void:
	var c: Vector3 = pos + Vector3(0, 0.7, 0)
	burst(parent, c, color, 24 if big else 14, 5.2 if big else 4.2, 0.5 if big else 0.38, 0.62, -8.0, "spark")
	burst(parent, c, color.lightened(0.4), 5 if big else 3, 1.4, 0.34, 0.28, -2.0, "spark")
	ring_pulse(parent, Vector3(pos.x, 0.06, pos.z), color, 2.7 if big else 1.8, 0.46, 0.15, 0.9)
	glow_flash(parent, c + Vector3(0, 0.3, 0), color.lightened(0.1), 2.1 if big else 1.4, 0.24, 0.4, 1.0, true)
	light_flash(parent, pos, color, 3.6 if big else 2.2, 6.8 if big else 5.0, 0.32)


## Rising soul orb on enemy death: a soft glow core + small bright pip that lifts and fades.
static func soul_orb(parent: Node3D, pos: Vector3, color: Color, big: bool = false) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var holder := Node3D.new()
	holder.name = "SoulOrb"
	holder.set_meta("fx_kind", "soul_orb")
	holder.position = pos
	parent.add_child(holder)
	var outer_mat := PixelArt.glow_material("glow_soft", Color(color.r, color.g, color.b, 0.85), {"vertex_color": false, "billboard": true, "priority": 3})
	var outer := MeshInstance3D.new()
	var q1 := QuadMesh.new()
	q1.size = Vector2(1.25 if big else 0.85, 1.25 if big else 0.85)
	q1.material = outer_mat
	outer.mesh = q1
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(outer)
	var core_mat := PixelArt.glow_material("glow_soft", Color(1.0, 0.97, 1.0, 0.95), {"vertex_color": false, "billboard": true, "priority": 4})
	var core := MeshInstance3D.new()
	var q2 := QuadMesh.new()
	var cs: float = 0.42 if big else 0.28
	q2.size = Vector2(cs, cs)
	q2.material = core_mat
	core.mesh = q2
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(core)
	var dur: float = 0.95 if big else 0.68
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(holder, "position:y", pos.y + (2.3 if big else 1.55), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(outer_mat, "albedo_color:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(core_mat, "albedo_color:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(holder.queue_free)


## Ground crack decal matching the footprint, fading out after death.
static func base_crack(parent: Node3D, pos: Vector3, half_extents: Vector2, color: Color, big: bool = false) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var mat := PixelArt.material(color.lightened(0.35), {"tex": "crack", "additive": true, "mipmaps": true, "priority": 3})
	mat.albedo_color = Color(color.r * 0.7 + 0.3, color.g * 0.7 + 0.3, color.b * 0.7 + 0.3, 0.92)
	var mi := MeshInstance3D.new()
	mi.name = "BaseCrack"
	mi.set_meta("fx_kind", "base_crack")
	var q := QuadMesh.new()
	q.size = Vector2(maxf(0.8, half_extents.x * 2.1), maxf(0.8, half_extents.y * 2.05))
	q.material = mat
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(pos.x, 0.058, pos.z)
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	parent.add_child(mi)
	var dur: float = 0.7 if big else 0.42
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mat, "albedo_color:a", 0.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(mi, "scale", Vector3(1.16, 1.16, 1.0), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(mi.queue_free)
