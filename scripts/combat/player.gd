extends Node3D
## ABYSS BALLADE - Orbwarden. Moves freely in the lower battle zone (X/Z), aims with
## mouse or right stick inside a forward cone, toggles autofire, catches returning balls
## with the rune ring and can release the original Nova Ward pulse.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const Data = preload("res://scripts/combat/combat_data.gd")

const TEAL := Color("#5cf5e6")
const GOLD := Color("#ffc857")
const NOVA_COOLDOWN := 7.0
const NOVA_DAMAGE := 26.0
const NOVA_RADIUS := 4.8
const INVULN_TIME := 0.62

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
	if not alive or invuln > 0.0 or debug_invincible:
		return 0.0
	var mult: float = 1.0
	if combat != null and combat.stats != null:
		mult = float(combat.stats.damage_taken_mult)
	var applied: float = maxf(0.0, amount * mult)
	hp = maxf(0.0, hp - applied)
	invuln = INVULN_TIME
	_flash_left = 0.16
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
	if not alive or invuln > 0.0:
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
	_fire_state_timer = 0.0
	_flash_left = 0.0
	_flash_on = false
	_nova_anim = 0.0
	_lean_z = 0.0
	_lean_x = 0.0
	position = Vector3(Data.PLAYER_START_POS.x, 0.0, Data.PLAYER_START_POS.y)
	if _catch_ring != null:
		_catch_ring.visible = true
	if _pivot != null:
		_pivot.visible = true
		_pivot.position = Vector3.ZERO
		_pivot.rotation_degrees = Vector3.ZERO
		_pivot.scale = Vector3.ONE * 1.08
	for mi in _flash_parts:
		if is_instance_valid(mi):
			mi.material_override = mi.get_meta("base_mat")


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
	# Otherwise project the OS mouse cursor into the XZ aim plane.
	if combat != null and combat.camera != null:
		var mouse_pos: Vector2 = get_viewport().get_mouse_position()
		var ray_origin: Vector3 = combat.camera.project_ray_origin(mouse_pos)
		var ray_dir: Vector3 = combat.camera.project_ray_normal(mouse_pos)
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
	np.y = clampf(np.y, float(Data.PLAYER_ZONE_MIN_Z), float(Data.PLAYER_ZONE_MAX_Z))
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

	# tiny invulnerability blink
	if invuln > 0.0 and not _flash_on:
		_pivot.visible = fmod(invuln, 0.14) > 0.045
	else:
		_pivot.visible = true

	# movement animation (leans in both X and Z now that the Warden roams freely)
	var moving_now: bool = moving_amount > 0.06
	_walk_phase += delta * (10.0 if moving_now else 2.4)
	_lean_z = lerpf(_lean_z, clampf(-move_input.x * 9.0, -9.0, 9.0), 1.0 - exp(-13.0 * delta))
	_lean_x = lerpf(_lean_x, clampf(move_input.y * 6.0, -6.0, 6.0), 1.0 - exp(-13.0 * delta))
	var bob: float = absf(sin(_walk_phase)) * 0.1 if moving_now else sin(_walk_phase) * 0.035
	var cast_boost: float = clampf(_nova_anim / 0.38, 0.0, 1.0)
	var fire_boost: float = 1.0 if firing_slow_active else 0.0
	_pivot.position.y = bob + cast_boost * 0.1
	_pivot.rotation_degrees = Vector3((-4.0 * clampf(moving_amount, 0.0, 1.0) if moving_now else 0.0) + _lean_x, 0.0, _lean_z)
	_pivot.scale = Vector3(1.0 + cast_boost * 0.07, 1.0 - cast_boost * 0.05 + sin(_walk_phase * 2.0) * 0.012, 1.0 + cast_boost * 0.07) * 1.08

	var st: float = 1.0 + 0.08 * sin(_t * 4.3) + cast_boost * 0.55 + fire_boost * 0.16
	_staff_orb.scale = Vector3.ONE * (0.86 * st)
	_staff_orb.position.y = 2.78 + sin(_t * 3.4) * 0.025
	_staff_light.light_energy = 0.58 + 0.11 * sin(_t * 5.1) + cast_boost * 2.0 + fire_boost * 0.25
	_staff_glow_mat.albedo_color = Color(0.42, 0.96, 0.9, 0.25 + 0.05 * sin(_t * 4.1) + cast_boost * 0.28 + fire_boost * 0.08)
	_lantern_light.light_energy = 0.96 + 0.08 * sin(_t * 9.7) + 0.04 * sin(_t * 17.0)

	# catch ring reflects live catch radius (Magnet Core / Vacuum Runner in later phases)
	var pulse: float = 1.0 + 0.028 * sin(_t * 3.6) + cast_boost * 0.14 + fire_boost * 0.04
	var rs2: float = catch_radius * 1.15 * pulse
	_catch_ring.scale = Vector3(rs2, rs2, rs2)
	_catch_mat.albedo_color = Color(TEAL.r, TEAL.g, TEAL.b, 0.40 + 0.12 * sin(_t * 3.6) + cast_boost * 0.35)
