extends Node3D
## The Lamplighter / Orbwarden. Moves along the bottom of the lane, catches returning orbs
## with the rune ring at its feet and can release a Nova Ward pulse.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")

const PLAYER_Z := 4.5
const LANE_LIMIT := 3.65
const TEAL := Color("#5cf5e6")
const GOLD := Color("#ffc857")

var combat: Node = null

var max_hp: float = 100.0
var hp: float = 100.0
var move_speed: float = 7.4
var catch_radius: float = 1.32
var nova_cd_max: float = 7.0
var nova_cd: float = 0.0
var invuln: float = 0.0
var alive: bool = true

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
var _lean: float = 0.0
var _nova_anim: float = 0.0
var _prev_space: bool = false
var _t: float = 0.0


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


func _build_model() -> void:
	_flash_mat = PixelArt.material(Color(1, 1, 0.95), {"unshaded": true})
	# blob shadow + catch ring live on the ground (not on the bobbing pivot)
	PixelArt.shadow_quad(self, 2.9, 0.022, 0.7)
	_catch_mat = PixelArt.glow_material("ring", Color(TEAL.r, TEAL.g, TEAL.b, 0.5), {"vertex_color": false, "priority": 1})
	_catch_ring = PixelArt.add_mesh(self, PixelArt.quad_plane(2.0, 2.0), _catch_mat, Vector3(0, 0.048, 0), Vector3.ZERO, Vector3.ONE, "CatchRing")
	_catch_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_pivot = Node3D.new()
	_pivot.name = "ModelPivot"
	add_child(_pivot)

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
	_part(_pivot, PixelArt.box(Vector3(0.24, 0.2, 0.38)), navy, Vector3(-0.23, 0.11, 0.06))
	_part(_pivot, PixelArt.box(Vector3(0.24, 0.2, 0.38)), navy, Vector3(0.23, 0.11, 0.06))
	_part(_pivot, PixelArt.box(Vector3(0.24, 0.08, 0.1)), gold, Vector3(-0.23, 0.14, 0.24))
	_part(_pivot, PixelArt.box(Vector3(0.24, 0.08, 0.1)), gold, Vector3(0.23, 0.14, 0.24))

	# flared robe / cape (tapered hexagonal silhouette)
	_part(_pivot, PixelArt.cylinder(0.35, 0.70, 1.14, 7), teal, Vector3(0, 0.76, 0), Vector3.ZERO, Vector3(1, 1, 0.86))
	_part(_pivot, PixelArt.cylinder(0.70, 0.76, 0.15, 7), teal_d, Vector3(0, 0.185, 0), Vector3.ZERO, Vector3(1, 1, 0.86))
	# bright cape stripe + original diamond sigil on the back
	_part(_pivot, PixelArt.box(Vector3(0.11, 0.26, 0.06)), teal_l, Vector3(0, 0.42, 0.56), Vector3(-8, 0, 0))
	_part(_pivot, PixelArt.box(Vector3(0.34, 0.34, 0.055)), gold, Vector3(0, 0.88, 0.49), Vector3(-6, 0, 45))
	_part(_pivot, PixelArt.box(Vector3(0.19, 0.19, 0.065)), teal_d, Vector3(0, 0.88, 0.505), Vector3(-6, 0, 45))
	_part(_pivot, PixelArt.box(Vector3(0.09, 0.09, 0.075)), gold_hi, Vector3(0, 0.88, 0.52), Vector3(-6, 0, 45))
	# waist sash + two fluttering tails
	_part(_pivot, PixelArt.cylinder(0.40, 0.45, 0.15, 7), gold, Vector3(0, 1.19, 0), Vector3.ZERO, Vector3(1, 1, 0.88))
	_part(_pivot, PixelArt.box(Vector3(0.16, 0.5, 0.055)), _m(Color("#e8ab43")), Vector3(0.11, 0.95, 0.52), Vector3(8, 0, -7))
	_part(_pivot, PixelArt.box(Vector3(0.12, 0.34, 0.055)), gold, Vector3(-0.12, 1.0, 0.51), Vector3(8, 0, 9))

	# shoulders
	_part(_pivot, PixelArt.sphere(0.27, 7, 3), gold, Vector3(-0.52, 1.38, 0.0), Vector3.ZERO, Vector3(1.16, 0.78, 1.04))
	_part(_pivot, PixelArt.sphere(0.27, 7, 3), gold, Vector3(0.52, 1.38, 0.0), Vector3.ZERO, Vector3(1.16, 0.78, 1.04))
	_part(_pivot, PixelArt.sphere(0.15, 6, 2), gold_hi, Vector3(-0.56, 1.49, 0.03), Vector3.ZERO, Vector3(1.0, 0.55, 0.95))
	_part(_pivot, PixelArt.sphere(0.15, 6, 2), gold_hi, Vector3(0.56, 1.49, 0.03), Vector3.ZERO, Vector3(1.0, 0.55, 0.95))

	# arms
	_part(_pivot, PixelArt.cylinder(0.13, 0.16, 0.58, 6), teal_d, Vector3(0.55, 1.05, 0.04), Vector3(0, 0, -7))
	_part(_pivot, PixelArt.cylinder(0.13, 0.16, 0.58, 6), teal_d, Vector3(-0.55, 1.05, 0.06), Vector3(0, 0, 8))
	_part(_pivot, PixelArt.sphere(0.16, 6, 2), navy, Vector3(0.59, 0.75, 0.08))
	_part(_pivot, PixelArt.sphere(0.17, 6, 2), gold, Vector3(-0.66, 1.15, 0.14))

	# hood + head + collar
	_part(_pivot, PixelArt.sphere(0.36, 7, 4), teal_l, Vector3(0, 1.72, 0.0), Vector3.ZERO, Vector3(1.0, 0.98, 0.96))
	_part(_pivot, PixelArt.cone(0.24, 0.5, 5), teal_d, Vector3(0, 1.95, 0.25), Vector3(42, 0, 0))
	_part(_pivot, PixelArt.torus(0.33, 0.48, 10, 4), gold, Vector3(0, 1.47, 0.0), Vector3.ZERO, Vector3(1.0, 0.85, 0.9))
	# hood back highlight patch
	_part(_pivot, PixelArt.box(Vector3(0.2, 0.07, 0.06)), teal_glow, Vector3(0, 1.8, 0.33), Vector3(-25, 0, 0))

	# back lantern (warm amber glow)
	_part(_pivot, PixelArt.box(Vector3(0.08, 0.2, 0.08)), wood, Vector3(0, 1.26, 0.4))
	_part(_pivot, PixelArt.box(Vector3(0.3, 0.38, 0.22)), gold_d, Vector3(0, 1.02, 0.55))
	_part(_pivot, PixelArt.box(Vector3(0.17, 0.24, 0.08)), amber_glow, Vector3(0, 1.02, 0.675))
	_part(_pivot, PixelArt.box(Vector3(0.36, 0.08, 0.26)), gold, Vector3(0, 1.24, 0.55))
	_part(_pivot, PixelArt.box(Vector3(0.34, 0.07, 0.25)), gold_d, Vector3(0, 0.81, 0.55))
	_lantern_glow_mat = PixelArt.glow_material("glow_soft", Color(1.0, 0.67, 0.25, 0.32), {"vertex_color": false, "mipmaps": false})
	var lq := MeshInstance3D.new()
	lq.name = "LanternGlow"
	var lq_mesh := QuadMesh.new()
	lq_mesh.size = Vector2(1.05, 1.05)
	lq_mesh.material = _lantern_glow_mat
	lq.mesh = lq_mesh
	lq.position = Vector3(0, 1.02, 0.73)
	lq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(lq)

	# staff with a faceted teal lantern crystal
	_part(_pivot, PixelArt.box(Vector3(0.07, 2.64, 0.07)), wood, Vector3(-0.68, 1.32, 0.15))
	_part(_pivot, PixelArt.cylinder(0.08, 0.08, 0.1, 6), gold, Vector3(-0.68, 0.3, 0.15))
	_part(_pivot, PixelArt.cylinder(0.085, 0.085, 0.1, 6), gold, Vector3(-0.68, 2.18, 0.15))
	_part(_pivot, PixelArt.torus(0.21, 0.32, 10, 4), gold, Vector3(-0.68, 2.45, 0.15), Vector3(90, 0, 0))
	_part(_pivot, PixelArt.cone(0.23, 0.34, 5), teal_glow, Vector3(-0.68, 2.94, 0.15))
	_part(_pivot, PixelArt.cone(0.23, 0.28, 5), teal_glow, Vector3(-0.68, 2.63, 0.15), Vector3(180, 0, 0))
	_staff_orb = _part(_pivot, PixelArt.sphere(0.16, 6, 3), teal_glow_hi, Vector3(-0.68, 2.78, 0.15))
	_staff_glow_mat = PixelArt.glow_material("glow_soft", Color(0.42, 0.96, 0.9, 0.28), {"vertex_color": false, "mipmaps": false})
	var sq := MeshInstance3D.new()
	sq.name = "StaffGlow"
	var sq_mesh := QuadMesh.new()
	sq_mesh.size = Vector2(1.25, 1.25)
	sq_mesh.material = _staff_glow_mat
	sq.mesh = sq_mesh
	sq.position = Vector3(-0.68, 2.78, 0.18)
	sq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot.add_child(sq)

	_lantern_light = OmniLight3D.new()
	_lantern_light.name = "LanternLight"
	_lantern_light.light_color = Color("#ffb347")
	_lantern_light.light_energy = 1.02
	_lantern_light.omni_range = 4.8
	_lantern_light.omni_attenuation = 1.5
	_lantern_light.shadow_enabled = false
	_lantern_light.position = Vector3(0, 1.1, 0.85)
	add_child(_lantern_light)

	_staff_light = OmniLight3D.new()
	_staff_light.name = "StaffLight"
	_staff_light.light_color = Color("#5cf5e6")
	_staff_light.light_energy = 0.6
	_staff_light.omni_range = 3.9
	_staff_light.omni_attenuation = 1.6
	_staff_light.shadow_enabled = false
	_staff_light.position = Vector3(-0.62, 2.65, 0.45)
	add_child(_staff_light)


# ---------------------------------------------------------------------------
# Health / actions
# ---------------------------------------------------------------------------
func apply_damage(amount: float) -> bool:
	if not alive or invuln > 0.0:
		return false
	hp = max(0.0, hp - amount)
	invuln = 0.62
	_flash_left = 0.16
	if not _flash_on:
		_flash_on = true
		for mi in _flash_parts:
			if is_instance_valid(mi):
				mi.material_override = _flash_mat
	if hp <= 0.0:
		play_death()
	return true


func heal(amount: float) -> void:
	if not alive:
		return
	hp = min(max_hp, hp + amount)


func cast_nova() -> bool:
	if combat == null or combat.state != "playing":
		return false
	if nova_cd > 0.0 or not alive:
		return false
	nova_cd = nova_cd_max
	_nova_anim = 0.38
	combat.do_nova(global_position)
	return true


func play_death() -> void:
	if not alive:
		return
	alive = false
	_catch_ring.visible = false
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_pivot, "rotation_degrees:z", -72.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_pivot, "position:y", 0.12, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_staff_light, "light_energy", 0.0, 0.7)
	tw.tween_property(_staff_glow_mat, "albedo_color:a", 0.0, 0.7)
	tw.tween_property(_lantern_light, "light_energy", 0.35, 0.8)


func on_caught_ball() -> void:
	# tiny joyful hop / pulse when an orb is caught
	_nova_anim = max(_nova_anim, 0.14)


func _process(delta: float) -> void:
	if combat == null:
		return
	_t += delta
	nova_cd = max(0.0, nova_cd - delta)
	invuln = max(0.0, invuln - delta)
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0 and _flash_on:
			_flash_on = false
			for mi in _flash_parts:
				if is_instance_valid(mi):
					mi.material_override = mi.get_meta("base_mat")
	if not alive:
		return

	var playing: bool = combat.state == "playing"
	if not playing:
		# release Space edge so the next run starts clean
		_prev_space = Input.is_key_pressed(KEY_SPACE)

	var axis: float = 0.0
	if playing:
		var left: bool = Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
		var right: bool = Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
		axis = (1.0 if right else 0.0) - (1.0 if left else 0.0)
		var space_down: bool = Input.is_key_pressed(KEY_SPACE)
		if space_down and not _prev_space:
			cast_nova()
		_prev_space = space_down
		# Web-only virtual joystick (analog horizontal axis). Keyboard still works when idle/centred.
		var joy_axis: float = float(combat.get_move_axis())
		if absf(joy_axis) > 0.001:
			axis = clampf(joy_axis, -1.0, 1.0)

	if axis != 0.0:
		position.x = clamp(position.x + axis * move_speed * delta, -LANE_LIMIT, LANE_LIMIT)
	position.z = PLAYER_Z
	_nova_anim = max(0.0, _nova_anim - delta)

	# movement animation
	var moving: bool = abs(axis) > 0.01
	_walk_phase += delta * (10.0 if moving else 2.4)
	var target_lean: float = -axis * 8.0
	_lean = lerp(_lean, target_lean, 1.0 - exp(-13.0 * delta))
	var bob: float = abs(sin(_walk_phase)) * 0.11 if moving else sin(_walk_phase) * 0.035
	var cast_boost: float = clamp(_nova_anim / 0.38, 0.0, 1.0)
	_pivot.position.y = bob + cast_boost * 0.1
	_pivot.rotation_degrees = Vector3(-4.0 if moving else 0.0, 0.0, _lean + (sin(_walk_phase) * 2.0 if moving else 0.0))
	_pivot.scale = Vector3(1.0 + cast_boost * 0.07, 1.0 - cast_boost * 0.05 + sin(_walk_phase * 2.0) * 0.012, 1.0 + cast_boost * 0.07) * 1.08

	# glow + light pulses
	var st: float = 1.0 + 0.08 * sin(_t * 4.3) + cast_boost * 0.55
	_staff_orb.scale = Vector3.ONE * (0.86 * st)
	_staff_orb.position.y = 2.78 + sin(_t * 3.4) * 0.025
	_staff_light.light_energy = 0.58 + 0.11 * sin(_t * 5.1) + cast_boost * 2.0
	_staff_glow_mat.albedo_color = Color(0.42, 0.96, 0.9, 0.25 + 0.05 * sin(_t * 4.1) + cast_boost * 0.28)
	_lantern_light.light_energy = 0.96 + 0.08 * sin(_t * 9.7) + 0.04 * sin(_t * 17.0)

	# catch ring at the feet
	var pulse: float = 1.0 + 0.028 * sin(_t * 3.6) + cast_boost * 0.14
	var rs: float = catch_radius * 1.15 * pulse
	_catch_ring.scale = Vector3(rs, rs, rs)
	_catch_mat.albedo_color = Color(TEAL.r, TEAL.g, TEAL.b, 0.40 + 0.12 * sin(_t * 3.6) + cast_boost * 0.35)
