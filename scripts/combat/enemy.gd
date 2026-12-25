extends Node3D
## Original low-poly enemy archetypes. Models are assembled in code from primitives,
## pixel-speckled materials and emissive accents. Gameplay runs on the XZ plane.
## Phase 3: definitions come from CombatData.ENEMY_DEFS via EnemyDefinition, with
## data-driven AI (melee / ranged / spawner / three-phase boss).

const HitShape = preload("res://scripts/combat/hit_shape.gd")
const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const EnemyPolyVisual = preload("res://scripts/combat/enemy_poly_visual.gd")
const EnemyBaseVisual = preload("res://scripts/combat/enemy_base_visual.gd")
const CombatData = preload("res://scripts/combat/combat_data.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const GridLayout = preload("res://scripts/combat/grid_layout.gd")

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

# Phase F tile footprint / sprite rig (collision = base slab footprint rectangle).
var size_class: String = "M"
var footprint_tiles: Vector2i = Vector2i(1, 1)
var visual_scale: float = 1.0
var hit_half_extents: Vector2 = Vector2(0.94, 0.94)
var visual_top_y: float = 2.0
# Ground base polygon: balls bounce off this convex shape (visual base rim matches it).
var base_shape_kind: String = "rect"
var base_size: Vector2 = Vector2.ZERO
var base_polygon_local: PackedVector2Array = PackedVector2Array()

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
var _sprite: Sprite3D
var _sprite_tex: Texture2D
var _poly_viewport: SubViewport
var _poly_visual = null
var _poly_px: int = 512
var _base_visual = null
var _phase_glow: Sprite3D
var _phase_glow_base: Color = Color(1, 1, 1, 0.55)
var _tex_world_w: float = 2.0
var _tex_world_h: float = 2.0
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
	size_class = definition.size_class
	footprint_tiles = definition.footprint_tiles
	visual_scale = definition.visual_scale
	hit_half_extents = Vector2(footprint_tiles) * visual_scale * CombatData.TILE_WIDTH * 0.5
	_setup_base_polygon()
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


## Build the convex ground-base polygon used by ball bounces and the BasePolygon visual.
## Data `base_shape` / `base_size` define the shape; it is guaranteed to fit inside the
## enemy's footprint rectangle so grid placement, lane clamping and separation stay valid.
func _setup_base_polygon() -> void:
	var fw_world: float = float(footprint_tiles.x) * visual_scale * CombatData.TILE_WIDTH
	var fd_world: float = float(footprint_tiles.y) * visual_scale * CombatData.TILE_WIDTH
	base_shape_kind = HitShape.normalize_kind(definition.base_shape if definition != null else "rect")
	if base_shape_kind == HitShape.KIND_CIRCLE:
		base_shape_kind = HitShape.KIND_RECT
	base_size = definition.base_size if definition != null else Vector2.ZERO
	if base_size.x <= 0.01 or base_size.y <= 0.01:
		base_size = Vector2(fw_world, fd_world) * 0.62
	var poly: PackedVector2Array = HitShape.local_polygon(base_shape_kind, base_size)
	if poly.size() < 3:
		base_shape_kind = HitShape.KIND_RECT
		poly = HitShape.local_polygon(base_shape_kind, base_size)
	var ext: Vector2 = HitShape.polygon_extents(poly)
	var lim_x: float = maxf(0.05, fw_world * 0.5 - 0.02)
	var lim_z: float = maxf(0.05, fd_world * 0.5 - 0.02)
	var fit: float = minf(1.0, minf(lim_x / maxf(ext.x, 0.0001), lim_z / maxf(ext.y, 0.0001)))
	if fit < 0.9999:
		for i in poly.size():
			poly[i] *= fit
		base_size *= fit
	base_polygon_local = poly


func _ready() -> void:
	if definition == null:
		setup(kind, combat)
	_anim_t = randf() * 5.0
	_build_sprite_rig()
	if ai == "boss":
		_apply_boss_phase_visual(definition.phase_def(0))


func _build_sprite_rig() -> void:
	_pivot = Node3D.new()
	_pivot.name = "ModelPivot"
	add_child(_pivot)

	# Pure Polygon2D layered enemy character rendered in a transparent SubViewport and shown on the
	# billboard Sprite3D (no external sprite images).  Minibosses/bosses render at 768px for crispness.
	_poly_px = 768 if maxi(footprint_tiles.x, footprint_tiles.y) >= 3 else 512
	_poly_viewport = SubViewport.new()
	_poly_viewport.name = "PolyViewport"
	_poly_viewport.size = Vector2i(_poly_px, _poly_px)
	_poly_viewport.transparent_bg = true
	_poly_viewport.disable_3d = true
	_poly_viewport.gui_disable_input = true
	_poly_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_poly_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_poly_viewport)
	var vis := EnemyPolyVisual.new()
	vis.name = "PolyVisual"
	var scale_f: float = float(_poly_px) / 512.0
	vis.scale = Vector2(scale_f, scale_f)
	vis.build({
		"body_color": body_color, "bar_color": bar_color,
		"accent_color": accent_color, "base_color": definition.base_color if definition != null else Color("#9B6CFF"),
		"kind": kind, "model_id": str(definition.model_id) if definition != null else kind,
		"size_class": size_class, "is_boss": is_boss, "is_elite": is_elite,
	}, scale_f)
	_poly_viewport.add_child(vis)
	_poly_visual = vis
	_sprite_tex = _poly_viewport.get_texture()

	_sprite = Sprite3D.new()
	_sprite.name = "MonsterSprite"
	_sprite.texture = _sprite_tex
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.shaded = false
	_sprite.double_sided = true
	_sprite.centered = true
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sprite.modulate = Color(1, 1, 1, 1)
	_pivot.add_child(_sprite)

	var fw: float = float(footprint_tiles.x) * visual_scale * CombatData.TILE_WIDTH
	var fd: float = float(footprint_tiles.y) * visual_scale * CombatData.TILE_WIDTH
	# Content occupies 85% of canvas width in final sprites; scale so the rendered base fills
	# exactly footprint_tiles.x * visual_scale tiles. Depth comes from grid footprint.
	_tex_world_w = fw / 0.85
	_tex_world_h = _tex_world_w * float(_sprite_tex.get_height()) / float(maxi(1, _sprite_tex.get_width()))
	_sprite.pixel_size = _tex_world_w / float(maxi(1, _sprite_tex.get_width()))
	# Bottom aligned: content bottom sits 3% of canvas above texture bottom; put it at ground.
	_sprite.position = Vector3(0.0, _tex_world_h * 0.5 - 0.03 * _tex_world_h, 0.0)
	visual_top_y = _tex_world_h * 0.97

	# Subtle ground shadow under the slab footprint.
	_shadow = PixelArt.shadow_quad(self, 2.0, 0.035, 0.52)
	_shadow.position = Vector3(0.0, 0.035, 0.0)
	_shadow.scale = Vector3(fw * 0.56, 1.0, fd * 0.56)

	# Coloured polygon base: exact collision outline on the ground (does not inherit _pivot bob/pop).
	var base_vis = EnemyBaseVisual.new()
	base_vis.name = "BasePolygon"
	add_child(base_vis)
	base_vis.build(base_polygon_local, accent_color, definition.base_color if definition != null else Color("#9B6CFF"))
	_base_visual = base_vis

	# Attack windup telegraph ring (attack range, not body footprint).
	_ring_mat = PixelArt.glow_material("ring", Color(1.0, 0.28, 0.2, 0.0), {"vertex_color": false, "priority": 2})
	_ring = PixelArt.add_mesh(self, PixelArt.quad_plane(2.0, 2.0), _ring_mat, Vector3(0, 0.06, 0), Vector3.ZERO, Vector3.ONE, "AttackTelegraph")
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	_ring.scale = Vector3(_ring_radius * 1.15, _ring_radius * 1.15, _ring_radius * 1.15)

	if ai == "boss":
		_core_mat = PixelArt.material(Color("#ff4fd8"), {"emission": Color("#ff4fd8"), "energy": 2.4, "roughness": 0.4})
		_phase_glow = Sprite3D.new()
		_phase_glow.name = "PhaseGlow"
		_phase_glow.texture = PixelArt.tex("glow_soft")
		_phase_glow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_phase_glow.shaded = false
		_phase_glow.double_sided = true
		_phase_glow.centered = true
		_phase_glow.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		_phase_glow.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_phase_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_phase_glow.render_priority = 2
		var gsize: float = _tex_world_w * (0.42 if kind == "gravemaw" else 0.34)
		_phase_glow.pixel_size = gsize / float(maxi(1, _phase_glow.texture.get_width()))
		_phase_glow.position = Vector3(0.0, _tex_world_h * (0.50 if kind == "gravemaw" else 0.47), 0.08)
		_phase_glow.modulate = _phase_glow_base
		_pivot.add_child(_phase_glow)


func attack_range() -> float:
	return definition.attack_range if definition != null else 1.3


func lane_half() -> float:
	if combat != null and combat.has_method("get_lane_half_width"):
		return float(combat.get_lane_half_width())
	if combat != null:
		return float(combat.LANE_HALF_WIDTH)
	return 4.5


func _clamp_and_place(pos2: Vector2) -> void:
	# Exact lane edge (no extra inset): edge grid columns on the 7-column Stage 1 lane sit flush.
	var half_x: float = maxf(0.08, lane_half() - hit_half_extents.x)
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
	if _sprite != null:
		_sprite.visible = true
		_sprite.modulate = Color(1, 1, 1, 1)
	if _phase_glow != null:
		_phase_glow.visible = true
		_phase_glow.modulate = _phase_glow_base
	if _outline != null:
		_outline.visible = false
	if _poly_viewport != null:
		_poly_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _poly_visual != null and is_instance_valid(_poly_visual):
		_poly_visual.reset_state()
	if _base_visual != null and is_instance_valid(_base_visual):
		_base_visual.reset_state()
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
	if _sprite != null:
		_sprite.visible = true
		_sprite.modulate = Color(1, 1, 1, 1)
	if _phase_glow != null:
		_phase_glow.visible = true
		_phase_glow.modulate = _phase_glow_base
	if _pivot != null:
		_pivot.position = Vector3.ZERO
		_pivot.rotation_degrees = Vector3.ZERO
		_pivot.scale = Vector3.ONE
	if _poly_viewport != null:
		_poly_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if _poly_visual != null and is_instance_valid(_poly_visual):
		_poly_visual.reset_state()
	if _base_visual != null and is_instance_valid(_base_visual):
		_base_visual.reset_state()
		_base_visual.set_accent(accent_color)
		_base_visual.visible = true
	visible = true
	set_process(true)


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


func apply_knockback(_dir: Vector2, _force: float) -> void:
	# Enemies stay anchored when hit; knockback values remain data-only for compatibility.
	kb = Vector2.ZERO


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
	hit_flash_left = 0.06
	_hit_punch = 1.0
	_flash_on = true
	if _sprite != null:
		_sprite.modulate = Color(4.0, 4.0, 4.0, 1.0)
	if _poly_visual != null and is_instance_valid(_poly_visual):
		_poly_visual.set_flash(1.0)
	if _base_visual != null and is_instance_valid(_base_visual):
		_base_visual.set_flash(1.0)


func _clear_flash() -> void:
	_flash_on = false
	if _sprite != null and is_instance_valid(_sprite):
		_sprite.modulate = Color(1, 1, 1, 1)
	if _poly_visual != null and is_instance_valid(_poly_visual):
		_poly_visual.set_flash(0.0)
	if _base_visual != null and is_instance_valid(_base_visual):
		_base_visual.set_flash(0.0)
	for mi in _flash_parts:
		if is_instance_valid(mi):
			mi.material_override = mi.get_meta("base_mat")


func _die() -> void:
	if is_dead:
		return
	is_dead = true
	_clear_flash()
	if _ring != null:
		_ring.visible = false
	if _shadow != null:
		_shadow.visible = false
	if _outline != null:
		_outline.visible = false
	if _phase_glow != null:
		_phase_glow.visible = false
	if _base_visual != null and is_instance_valid(_base_visual):
		_base_visual.visible = false
	died.emit(self)
	var tw := create_tween()
	tw.set_parallel(true)
	if _pivot != null:
		var end_scale: Vector3 = Vector3(0.45, 0.08, 0.45) if is_boss else Vector3(0.32, 0.06, 0.32)
		tw.tween_property(_pivot, "scale", end_scale, 0.42 if is_boss else 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	if _sprite != null:
		tw.tween_property(_sprite, "modulate", Color(1.6, 1.35, 1.35, 0.0), 0.42 if is_boss else 0.24)
	tw.chain().tween_callback(queue_free)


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
	if _phase_glow != null:
		_phase_glow.modulate = Color(core_col.r, core_col.g, core_col.b, _phase_glow_base.a)
	if _poly_visual != null and is_instance_valid(_poly_visual):
		_poly_visual.set_accent(core_col)
	if _base_visual != null and is_instance_valid(_base_visual):
		_base_visual.set_accent(core_col)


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
	var spots: Array = GridLayout.find_free_spots_near(
		lane_half(), kind, Vector2(float(position.x), float(position.z) + 0.25), combat.get_enemies(), count
	)
	var spawned_n: int = 0
	for spot in spots:
		var e = combat.spawn_enemy_at(kind, spot, {"summoned": true, "summoner_id": int(get_instance_id())})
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


func _apply_kb_and_place(pos2: Vector2, _delta: float) -> void:
	# Hit knockback never displaces enemies; movement comes only from AI/push scripts.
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
	var spots: Array = GridLayout.find_free_spots_near(
		lane_half(), add_kind, Vector2(float(position.x) + off_x, float(position.z) + 0.15), combat.get_enemies(), 1
	)
	if spots.is_empty():
		spawn_timer = 0.35
		return
	if combat.has_method("is_scroll_mode") and combat.is_scroll_mode() and combat.has_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			var sp: Vector2 = spots[0]
			sp.y = minf(sp.y, float(sm.escape_z) - 0.35)
			spots[0] = sp
	var spawned = combat.spawn_enemy_at(add_kind, spots[0], {"summoned": true, "summoner_id": int(get_instance_id())})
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
	var appear_s: float = 1.0
	if _spawn_t < _spawn_dur:
		var a: float = clampf(_spawn_t / _spawn_dur, 0.0, 1.0)
		appear_s = 0.35 + 0.65 * (1.0 - pow(1.0 - a, 3.0))
		y_off += (1.0 - a) * 0.10
	var rate: float = maxf(0.35, speed_mult) if moving > 0.01 else 1.0
	var m: float = 1.0 if (not idle_only and moving > 0.01) else 0.4

	# Gentle float + squash only; total scale stays within +/-5% so the footprint reads clean.
	match str(definition.model_id):
		"mireling":
			y_off += absf(sin(t * 6.4 * rate)) * 0.045 * m
			sy *= 1.0 + sin(t * 12.8 * rate) * 0.022 * m
			sx *= 1.0 - sin(t * 12.8 * rate) * 0.012 * m
		"skitter":
			y_off += absf(sin(t * 10.5 * rate)) * 0.06 * m
			sz *= 1.0 + sin(t * 10.5 * rate) * 0.02 * m
			sx *= 1.0 - sin(t * 10.5 * rate) * 0.015 * m
		"brute":
			y_off += absf(sin(t * 4.1 * rate)) * 0.03 * m
			sy *= 1.0 - absf(sin(t * 4.1 * rate)) * 0.022 * m
		"gravemaw":
			y_off += 0.03 + sin(t * 2.1) * 0.03
			sy *= 1.0 + sin(t * 2.1) * 0.012
		"thorncast":
			y_off += absf(sin(t * 4.6 * rate)) * 0.03 * m
			sy *= 1.0 + sin(t * 7.0 * rate) * 0.015 * m
		"gloamjelly":
			var squash: float = sin(t * 5.2 * rate)
			y_off += absf(squash) * 0.045 * m
			sy *= 1.0 + squash * 0.028 * m - 0.012 * _spawn_pulse
			sx *= 1.0 - squash * 0.014 * m + 0.012 * _spawn_pulse
			sz *= 1.0 - squash * 0.014 * m + 0.012 * _spawn_pulse
		"motejelly":
			var sq2: float = sin(t * 7.2 * rate)
			y_off += absf(sq2) * 0.05 * m
			sy *= 1.0 + sq2 * 0.026 * m
			sx *= 1.0 - sq2 * 0.014 * m
			sz *= 1.0 - sq2 * 0.014 * m
		"sporevent":
			sy *= 1.0 + sin(t * 2.4) * 0.02 + _spawn_pulse * 0.025
			sx *= 1.0 - sin(t * 2.4) * 0.012 - _spawn_pulse * 0.014
			sz *= 1.0 - sin(t * 2.4) * 0.012 - _spawn_pulse * 0.014
		"sporeling":
			y_off += 0.025 + sin(t * 5.6 * rate) * 0.05 * m
			sy *= 1.0 + sin(t * 5.6 * rate) * 0.022 * m

	# Attack windup: pull the body slightly back, squash down and brighten the eyes/weapon.
	var windup_w: float = 0.0
	if windup_left > 0.0 and windup_total > 0.0:
		windup_w = clampf(1.0 - windup_left / windup_total, 0.0, 1.0)
		sy *= 1.0 - 0.05 * windup_w
		sx *= 1.0 + 0.035 * windup_w
		sz *= 1.0 + 0.035 * windup_w
		z_off -= (0.16 if is_boss else 0.10) * windup_w
		if _ring_mat != null:
			var r: float = 0.55 + 0.35 * windup_w + 0.1 * sin(t * 26.0)
			_ring_mat.albedo_color = Color(1.0, 0.27, 0.20, r)
			var rs: float = _ring_radius * 1.15 * (0.65 + 0.35 * windup_w)
			_ring.scale = Vector3(rs, rs, rs)

	var lunge_w: float = 0.0
	if _lunge_left > 0.0:
		var l: float = clampf(_lunge_left / 0.24, 0.0, 1.0)
		lunge_w = l
		z_off += (0.16 if is_boss else 0.13) * l

	if _hit_punch > 0.0:
		sy *= 1.0 - 0.055 * _hit_punch
		sx *= 1.0 + 0.035 * _hit_punch
		sz *= 1.0 + 0.035 * _hit_punch

	if _pivot != null:
		_pivot.position = Vector3(0.0, y_off, z_off)
		_pivot.rotation_degrees = Vector3.ZERO
		_pivot.scale = Vector3(sx, sy, sz) * appear_s

	if _sprite != null and not is_dead:
		# 0.06s white-hot flash (bright modulate) blended with the windup glow pulse.
		var flash: float = clampf(hit_flash_left / 0.06, 0.0, 1.0)
		var bright: float = 1.0 + 0.22 * windup_w + 2.8 * flash
		_sprite.modulate = Color(bright, bright, bright, 1.0)

	var flash_v: float = clampf(hit_flash_left / 0.06, 0.0, 1.0)
	var spawn_w: float = clampf(_spawn_t / _spawn_dur, 0.0, 1.0)
	if _base_visual != null and is_instance_valid(_base_visual):
		_base_visual.update_visual(t, windup_w, flash_v, spawn_w)
	if _poly_visual != null and is_instance_valid(_poly_visual):
		var move_f: float = 0.0 if idle_only else clampf(moving, 0.0, 1.0)
		var sp_m: float = (maxf(0.35, speed_mult) if move_f > 0.01 else 1.0)
		_poly_visual.update_anim(t, move_f, sp_m, windup_w, lunge_w, _hit_punch, spawn_w, is_dead)
		_poly_visual.set_flash(flash_v)

	if _phase_glow != null and not is_dead:
		var pulse: float = 1.0 + 0.10 * sin(t * 4.2) + 0.12 * _spawn_pulse
		_phase_glow.scale = Vector3(pulse, pulse, pulse)
		var base_c: Color = _phase_glow.modulate
		_phase_glow.modulate = Color(base_c.r, base_c.g, base_c.b, clampf(_phase_glow_base.a + 0.10 * sin(t * 3.4), 0.0, 1.0))
	if _arm_l != null:
		_arm_l.rotation_degrees = Vector3.ZERO
	if _arm_r != null:
		_arm_r.rotation_degrees = Vector3.ZERO
