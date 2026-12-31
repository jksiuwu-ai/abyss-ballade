extends Node3D
## ABYSS BALLADE - combat coordinator.
## Runs the continuous three-segment battle: StageDirector owns progression, spawning,
## boss flow and arena width; CombatScene only applies world/UI/combat presentation.

const LANE_HALF_WIDTH := 6.6
const PLAYER_Z := 4.5
const SPAWN_Z := -14.35
const BALL_TOP_Z := -14.3
const BALL_MISS_Z := 6.3
## Scroll-mode miss line sits this far below the player so catches work anywhere on the field.
const SCROLL_MISS_LEAD := 0.35
## Player can roam the whole visible battlefield; these keep the model/head inside the view.
const SCROLL_PLAYER_HEAD_Y := 4.2
const SCROLL_PLAYER_TOP_MARGIN := 0.45
const SCROLL_PLAYER_BOTTOM_MARGIN := 0.55
const SAVE_PATH := "user://abyss_ballade.cfg"

const EnemyScene = preload("res://scenes/combat/enemy.tscn")
const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const SfxScript = preload("res://scripts/combat/sfx.gd")
const Data = preload("res://scripts/combat/combat_data.gd")
const PlayerStatsScript = preload("res://scripts/combat/player_stats.gd")
const CombatEventsScript = preload("res://scripts/combat/combat_events.gd")
const BallPoolScript = preload("res://scripts/combat/ball_pool.gd")
const CombatInputScript = preload("res://scripts/combat/combat_input.gd")
const DropManagerScript = preload("res://scripts/combat/drop_manager.gd")
const UpgradeManagerScript = preload("res://scripts/combat/upgrade_manager.gd")
const FusionManagerScript = preload("res://scripts/combat/fusion_manager.gd")
const EffectRegistryScript = preload("res://scripts/combat/effects/effect_registry.gd")
const ProjectileManagerScript = preload("res://scripts/combat/enemy_projectile_manager.gd")
const StageDirectorScript = preload("res://scripts/combat/stage_director.gd")
const ProfileManagerScript = preload("res://scripts/combat/profile_manager.gd")
const CursorManagerScript = preload("res://scripts/combat/cursor_manager.gd")
const GridLayout = preload("res://scripts/combat/grid_layout.gd")
const RunAtmosphereScript = preload("res://scripts/combat/run_atmosphere.gd")

# Remember the chosen warden across an in-game R restart (scene reload keeps new instance).
static var _resume_character_id: String = ""

const TEAL := Color("#5cf5e6")
const GOLD := Color("#ffc857")
const RED := Color("#ff4f6a")

var state: String = "select"  # select / playing / victory / game_over

var enemies: Array = []
var boss_enemy = null

# Phase 1 + 2 + 3 systems (thin coordinator facade over dedicated managers)
var events
var stats
var ball_pool
var upgrade_manager
var drop_manager
var fusion_manager
var stage_director
var projectiles
var profile_manager
var last_settlement: Dictionary = {}
var debug_invincible: bool = false
var character: CharacterDefinition = null
var materials: Dictionary = {}
var _uid_seq: int = 1
var lane_half_width: float = 6.6
var _game_speed: int = 1  # 1x / 2x / 3x battle speed (HUD top-right buttons)
var _expansion_slow_active: bool = false  # pre-boss arena widening slow-motion
const ARENA_EXPANSION_SPEED_MULT := 0.3
var scroll_manager = null
var layout_mode: String = "scroll"  # "scroll" (default normal launch) or "fixed" (backup / legacy --script)
var _script_launched: bool = false

var score: int = 0
var best_score: int = 0
var best_stage: int = 0  # legacy save/profile keys still use "best_wave" / "wave_reached"
var elapsed: float = 0.0
var kills: int = 0
var catches: int = 0
var misses: int = 0

var player
var camera: Camera3D
var arena
var enemies_root: Node3D
var balls_root: Node3D
var effects_root: Node3D
var hud
var cursor_manager
var audio

var _rng := RandomNumberGenerator.new()
var _base_cam_pos := Vector3.ZERO
var _base_cam_rot := Vector3.ZERO
var _base_cam_fov: float = 52.0
var _cam_zoom: float = 1.0
var _cam_zoom_target: float = 1.0
# Mild telephoto lens: fixed 30° vertical FOV instead of 52°. The camera pose is solved
# per zoom/pressure state so the visible ground window matches the old 52° lens while
# perspective foreshortening between near and far field is roughly halved.
const TELEPHOTO_FOV_DEG := 30.0
const LEGACY_CAM_POS := Vector3(0.0, 17.0, 11.0)
const LEGACY_FOV_DEG := 52.0
const LEGACY_FOV_ZOOM_GAIN := 0.45
const LEGACY_PRESSURE_FOV_GAIN := 0.03
const PRESSURE_PITCH_DEG := -1.8
var _base_pitch: float = 0.0
var _shake: float = 0.0
var _shake_t: float = 0.0
var _victory_t: float = 0.0
var _victory_fx_t: float = 0.0
var _victory_fx_i: int = 0
var _end_saved: bool = false

# Final-boss pressure presentation (visuals only; StageDirector owns damage/bounds).
var _pressure_ratio: float = 0.0
var _pressure_active: bool = false
var _pressure_line: Node3D = null  # invisible logical marker only (no line/glow geometry; removed by request)
var _pressure_visual_t: float = 0.0
var atmosphere = null

# Guaranteed mini-boss Fusion Reactor drop visual (StageDirector opens the modal).
var _reactor_drop_node: Node3D = null
var _reactor_drop_t: float = 0.0
var _reactor_drop_ring: MeshInstance3D = null
var _web_perf_acc: float = 0.0
var _web_frame_ema: float = 0.016
var _web_scale: float = 1.0


func _ready() -> void:
	CombatInputScript.ensure_actions()
	if OS.has_feature("web"):
		# Mobile/web perf: desktop 1.5x supersampling + MSAA is far too costly on phones.
		Engine.max_fps = 60
		var vp: Viewport = get_viewport()
		vp.scaling_3d_scale = 1.0
		vp.msaa_3d = Viewport.MSAA_DISABLED
	player = $Player
	camera = $Camera3D
	arena = $Arena
	enemies_root = $Enemies
	balls_root = $Balls
	effects_root = $Effects
	hud = $HUD/HudView
	_rng.seed = 424242

	events = CombatEventsScript.new()
	stats = PlayerStatsScript.new()
	upgrade_manager = UpgradeManagerScript.new()
	drop_manager = DropManagerScript.new()
	fusion_manager = FusionManagerScript.new()
	stage_director = StageDirectorScript.new()
	projectiles = ProjectileManagerScript.new()
	profile_manager = ProfileManagerScript.new()
	_script_launched = OS.get_cmdline_args().has("--script")
	layout_mode = _resolve_default_layout()
	scroll_manager = $ScrollManager
	scroll_manager.setup(self, events)
	if arena != null and arena.has_method("set_scroll_layout"):
		arena.set_scroll_layout(false)
	var launch_args: PackedStringArray = OS.get_cmdline_args()
	profile_manager.configure_for_launch(OS.get_cmdline_user_args(), launch_args.has("--script"))
	profile_manager.load_profile()
	materials = Data.empty_materials()
	_ensure_pressure_line()
	player.combat = self
	player.position = Vector3(Data.PLAYER_START_POS.x, 0.0, Data.PLAYER_START_POS.y)
	player.hp = stats.max_hp
	player.max_hp = stats.max_hp

	ball_pool = BallPoolScript.new()
	ball_pool.setup(self, events, [])

	_setup_telephoto_camera()
	_base_cam_rot = camera.rotation
	_base_cam_fov = camera.fov
	_base_cam_pos = _solve_telephoto_pose(1.0, 1.0, 0.0)["pos"]
	camera.position = _base_cam_pos

	hud.bind(self, camera)

	# Progressive run atmosphere: bright multi-colour dawn deepening with combat time.
	atmosphere = RunAtmosphereScript.new()
	atmosphere.name = "RunAtmosphere"
	add_child(atmosphere)
	atmosphere.setup(self, arena, camera, hud)

	# Cosmetic custom mouse cursors (arrow outside play / centre reticle while mouse-aiming).
	cursor_manager = CursorManagerScript.new()
	cursor_manager.name = "CursorManager"
	cursor_manager.setup(self, hud)
	add_child(cursor_manager)

	audio = SfxScript.new()
	audio.name = "ProceduralAudio"
	audio.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(audio)

	_load_best()
	events.register("on_boss_phase_changed", _on_boss_phase_changed_event, "combat_scene")
	events.register("on_ball_bounce_wall", _on_ball_bounce_wall_event, "combat_scene")
	var auto_char: String = _detect_auto_character()
	if auto_char != "":
		start_run(auto_char)
	else:
		enter_character_select()


## Sets up the telephoto lens helper state (base pitch, near/far, fog and shadow range).
## Actual camera position is solved by `_solve_telephoto_pose` so ground framing matches
## the legacy 52° camera at every zoom/pressure state.
func _setup_telephoto_camera() -> void:
	if camera == null:
		return
	_base_pitch = -camera.rotation.x
	camera.fov = TELEPHOTO_FOV_DEG
	camera.near = maxf(camera.near, 0.5)
	camera.far = maxf(camera.far, 220.0)
	var k: float = tan(deg_to_rad(LEGACY_FOV_DEG * 0.5)) / tan(deg_to_rad(TELEPHOTO_FOV_DEG * 0.5))
	var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment")
	if world_env != null and world_env.environment != null:
		world_env.environment.fog_density = float(world_env.environment.fog_density) / k
	var sun: DirectionalLight3D = get_node_or_null("DirectionalLight3D")
	if sun != null:
		sun.directional_shadow_max_distance = maxf(sun.directional_shadow_max_distance, 130.0)


## Ground Z at the top/bottom screen edges for the legacy 52° camera at a given zoom/pressure.
func _legacy_ground_bounds(zoom: float, push_zoom: float, pressure: float) -> Vector2:
	var theta: float = _base_pitch - deg_to_rad(PRESSURE_PITCH_DEG) * pressure
	var up := Vector3(0.0, cos(theta), -sin(theta))
	var forward := Vector3(0.0, -sin(theta), -cos(theta))
	var origin: Vector3 = LEGACY_CAM_POS * (zoom * push_zoom)
	var fov: float = LEGACY_FOV_DEG * (1.0 + (zoom - 1.0) * LEGACY_FOV_ZOOM_GAIN + LEGACY_PRESSURE_FOV_GAIN * pressure)
	var th: float = tan(deg_to_rad(fov * 0.5))
	var dt: Vector3 = up * th + forward
	var db: Vector3 = -up * th + forward
	var z_top: float = origin.z + dt.z * (-origin.y / dt.y)
	var z_bot: float = origin.z + db.z * (-origin.y / db.y)
	return Vector2(z_top, z_bot)


## Solves the telephoto camera pose whose 30° frustum hits the same ground top/bottom Z
## as the legacy camera, preserving every gameplay/screen boundary while reducing
## near-vs-far size falloff.
func _solve_telephoto_pose(zoom: float, push_zoom: float, pressure: float) -> Dictionary:
	var bounds: Vector2 = _legacy_ground_bounds(zoom, push_zoom, pressure)
	var z_top: float = bounds.x
	var z_bot: float = bounds.y
	var theta: float = _base_pitch - deg_to_rad(PRESSURE_PITCH_DEG) * pressure
	var s: float = sin(theta)
	var c: float = cos(theta)
	var th: float = tan(deg_to_rad(TELEPHOTO_FOV_DEG * 0.5))
	var dt_y: float = c * th - s
	var dt_z: float = -s * th - c
	var db_y: float = -c * th - s
	var db_z: float = s * th - c
	var kt: float = -dt_z / dt_y
	var kb: float = -db_z / db_y
	var cam_y: float = (z_top - z_bot) / (kt - kb)
	var cam_z: float = z_top - cam_y * kt
	return {
		"pos": Vector3(0.0, cam_y, cam_z),
		"rot": Vector3(-theta, 0.0, 0.0),
	}


func _resolve_default_layout() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--layout="):
			var wanted: String = a.substr(9).strip_edges().to_lower()
			if wanted == "scroll" or wanted == "fixed":
				return wanted
	# Normal launch defaults to scrolling; --script (legacy tests/QA tools) defaults to fixed.
	return "fixed" if _script_launched else "scroll"


func _detect_auto_character() -> String:
	if _resume_character_id != "":
		var resume_id: String = _resume_character_id
		_resume_character_id = ""
		return resume_id
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--character="):
			var wanted: String = a.substr(12).strip_edges().to_lower()
			if Data.CHARACTER_IDS.has(wanted):
				return wanted
			return Data.DEFAULT_CHARACTER_ID
	# QA tools launched via --script auto-start the default Wanderer; normal launch shows select.
	if OS.get_cmdline_args().has("--script"):
		return Data.DEFAULT_CHARACTER_ID
	return ""


## Normal startup: paused on the 3-warden select screen until a card is chosen.
func enter_character_select() -> void:
	_reset_game_speed()
	state = "select"
	character = null
	player.set_process(false)
	if atmosphere != null:
		atmosphere.reset_run()
	get_tree().paused = true


## Begin (or reset) a run for the chosen warden. Used by select screen, CLI and tests.
func start_run(character_id: String) -> void:
	_reset_game_speed()
	var ch: CharacterDefinition = Data.character(character_id)
	character = ch
	get_tree().paused = false
	_uid_seq = 1
	state = "playing"
	elapsed = 0.0
	score = 0
	kills = 0
	catches = 0
	misses = 0
	boss_enemy = null
	_shake = 0.0
	_victory_t = 0.0
	_pressure_ratio = 0.0
	_pressure_active = false
	_clear_reactor_drop_visual()
	if scroll_manager != null:
		scroll_manager.reset_run()
	# Clear leftover enemies / balls from any previous run in the same scene.
	for e in enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	enemies.clear()
	if ball_pool != null:
		ball_pool.clear_active()
	if projectiles != null:
		projectiles.reset(self)
	if stage_director != null:
		stage_director.reset_run(self)
	if fusion_manager != null:
		fusion_manager.reset_run(self)
	lane_half_width = float(Data.BASE_LANE_HALF_WIDTH)
	if arena != null:
		arena.scale = Vector3.ONE
	_cam_zoom = 1.0
	_cam_zoom_target = 1.0
	if camera != null:
		camera.position = _base_cam_pos
		camera.rotation = _base_cam_rot
		camera.fov = _base_cam_fov
	upgrade_manager.reset_for_run(self)
	materials = Data.empty_materials()
	last_settlement = {}
	_end_saved = false
	debug_invincible = false
	player.debug_invincible = false
	stats.recalculate(character, upgrade_manager.passive_slots, _permanent_bonuses())
	upgrade_manager.sync_meta_rerolls()
	player.set_process(true)
	player.reset_for_run()
	ball_pool.setup(self, events, [ch.starting_ball_id], ch)
	drop_manager.reset(self)
	refresh_stats(false)
	_apply_layout_for_run()
	if atmosphere != null:
		atmosphere.reset_run()
	if hud != null and hud.has_method("reset_for_run"):
		hud.reset_for_run()
	events.trigger("on_run_started", {"character": ch.id, "layout_mode": layout_mode})
	if stage_director != null:
		stage_director.start_run()
	_update_scroll_top_boundary()


func next_uid() -> int:
	var u: int = _uid_seq
	_uid_seq += 1
	return u


## Recompute stats from character + passive slots, sync player & pool, rebuild effects.
func refresh_stats(grant_hp_growth: bool = true) -> void:
	if character == null or stats == null:
		return
	var old_max: float = float(stats.max_hp)
	stats.recalculate(character, upgrade_manager.passive_slots if upgrade_manager != null else [], _permanent_bonuses())
	var new_max: float = float(stats.max_hp)
	if player != null:
		player.max_hp = new_max
		var growth: float = new_max - old_max if grant_hp_growth else 0.0
		if growth > 0.0:
			player.hp = minf(new_max, float(player.hp) + growth)
		player.hp = clampf(float(player.hp), 1.0 if bool(player.alive) else 0.0, new_max)
		player.catch_radius = float(stats.catch_radius)
		if bool(stats.autofire_only):
			player.autofire_enabled = true
	if ball_pool != null:
		ball_pool.sync_small_slots()
	rebuild_effects()


## Register small effect components for owned special balls (scoped to their UID)
## and owned passives (global).
func rebuild_effects() -> void:
	if events == null:
		return
	events.clear_components()
	if ball_pool != null:
		for slot in ball_pool.special_slots:
			var inst: BallInstance = slot.get("instance", null)
			if inst == null or inst.definition == null:
				continue
			for fx in inst.definition.effects:
				if not (fx is Dictionary):
					continue
				var comp = EffectRegistryScript.create(str(fx.get("id", "")), self, inst.uid, inst.level, false, inst.evolved)
				if comp != null:
					events.add_component(comp)
	if upgrade_manager != null:
		for pinst in upgrade_manager.passive_slots:
			if pinst == null or pinst.definition == null:
				continue
			for fx in pinst.definition.effects:
				if not (fx is Dictionary):
					continue
				var comp2 = EffectRegistryScript.create(str(fx.get("id", "")), self, -1, pinst.level, true)
				if comp2 != null:
					events.add_component(comp2)


## Apply a pre-built DamageInfo from an effect, with a floating damage number.
func effect_damage(enemy, info: Dictionary, color: Color = Color("#fff1b8"), scale: int = 2, dur: float = 0.55) -> float:
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead:
		return 0.0
	var enemy_pos := Vector3(float(enemy.position.x), float(enemy.bar_height) * 0.82 + 0.15, float(enemy.position.z))
	var applied: float = float(enemy.take_damage_info(info))
	if applied > 0.0:
		_float(enemy_pos, str(int(round(applied))), color, scale, dur)
	return applied


## Meta upgrades bought in the Workshop (empty dict when no profile / nothing bought).
func _permanent_bonuses() -> Dictionary:
	if profile_manager == null:
		return {}
	return profile_manager.permanent_bonuses()


func _load_best() -> void:
	var cfg := ConfigFile.new()
	var err: int = cfg.load(SAVE_PATH)
	if err == OK:
		best_score = int(cfg.get_value("records", "best_score", 0))
		# Legacy persistent key retained for save compatibility; value is best segment reached.
		best_stage = int(cfg.get_value("records", "best_wave", 0))
	if profile_manager != null:
		# Merge legacy ConfigFile records with the JSON profile's bests.
		best_score = maxi(best_score, profile_manager.best_score())
		best_stage = maxi(best_stage, profile_manager.best_stage())
	# Legacy "best_wave" values came from the old 6-wave build; clamp to the 3 segments.
	best_stage = clampi(best_stage, 0, Data.stage_count())


func _save_best() -> void:
	# The JSON profile's bests are banked at settlement (ProfileManager.record_run); this
	# legacy ConfigFile remains for backward compatibility and is skipped in sandbox runs.
	if profile_manager != null and not profile_manager.disk_enabled:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("records", "best_score", best_score)
	cfg.set_value("records", "best_wave", best_stage)
	cfg.save(SAVE_PATH)


## Called by StageDirector when a segment starts (keeps legacy best-stage record in sync).
func _note_segment_reached(segment_number: int) -> void:
	best_stage = maxi(best_stage, segment_number)


func _sfx(event_name: String, pitch: float = 1.0) -> void:
	if audio != null and is_instance_valid(audio):
		audio.play(event_name, pitch)


# ---------------------------------------------------------------------------
# Main loop
# ---------------------------------------------------------------------------
func _web_perf_tick(delta: float) -> void:
	if not OS.has_feature("web"):
		return
	_web_frame_ema = lerpf(_web_frame_ema, minf(delta, 0.05), 0.04)
	_web_perf_acc += delta
	if _web_perf_acc < 0.25:
		return
	_web_perf_acc = 0.0
	var vp: Viewport = get_viewport()
	if _web_frame_ema > 0.019 and _web_scale > 0.6:
		_web_scale = maxf(0.6, _web_scale - 0.1)
		vp.scaling_3d_scale = _web_scale
	elif _web_frame_ema < 0.013 and _web_scale < 1.0:
		_web_scale = minf(1.0, _web_scale + 0.05)
		vp.scaling_3d_scale = _web_scale
	# Ball lights: only the two nearest balls keep their OmniLight on web.
	if player != null and balls_root != null:
		var pp: Vector3 = player.position
		var ranked: Array = []
		for b in balls_root.get_children():
			var lgt = b.get("_light")
			if lgt == null:
				continue
			ranked.append([pp.distance_squared_to(b.position), lgt])
		ranked.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
		for i in ranked.size():
			(ranked[i][1] as OmniLight3D).visible = i < 2


func _process(delta: float) -> void:
	_web_perf_tick(delta)
	_update_camera(delta)
	if atmosphere != null:
		atmosphere.update_atmosphere(delta)
	# Defensive cleanup: slow-motion only lives while StageDirector is widening.
	if _expansion_slow_active and (stage_director == null or not stage_director.is_preboss_expanding()):
		_set_arena_expansion_slow_motion(false)

	if state == "select":
		return
	if state == "victory":
		_victory_t += delta
		_victory_fx_t -= delta
		if _victory_fx_t <= 0.0 and _victory_t < 4.0:
			_victory_fx_t = 0.22
			_victory_fx_i += 1
			_spawn_victory_fx(_victory_fx_i)
		return
	if state == "game_over":
		return

	_update_pressure_visual(delta)
	_update_reactor_drop_visual(delta)
	elapsed += delta

	# Scrolling mode: odometer/carrier tick before firing, drops, projectiles and StageDirector.
	if scroll_manager != null and layout_mode == "scroll" and (stage_director == null or not stage_director.director_paused):
		scroll_manager.tick(delta)

	# Phase 1 firing loop: pool ticks timers, catches/returns, then launches with priority.
	ball_pool.update(delta, player.wants_to_fire(), player.get_aim_direction(), player.get_aim_origin())
	if drop_manager != null:
		drop_manager.update(delta)
	if projectiles != null:
		projectiles.update(delta)
	if state != "playing":
		return

	# Single authority for progression, spawning, boss flow and arena width.
	if stage_director != null:
		stage_director.update(delta)
	if state != "playing":
		return
	_prune_enemies()
	_separate_enemies()


func _update_camera(delta: float) -> void:
	if camera == null:
		return
	var k: float = 1.0 - exp(-3.2 * maxf(0.0, delta))
	_cam_zoom = lerpf(_cam_zoom, _cam_zoom_target, k)
	if absf(_cam_zoom - _cam_zoom_target) < 0.0005:
		_cam_zoom = _cam_zoom_target
	# Final-boss pressure gently pulls back/tilts; zero in all other states.
	var push_zoom: float = 1.0 + 0.055 * _pressure_ratio + (0.018 if _pressure_active else 0.0)
	var pose: Dictionary = _solve_telephoto_pose(_cam_zoom, push_zoom, _pressure_ratio)
	var zoom_pos: Vector3 = pose["pos"]
	var cam_rot: Vector3 = pose["rot"]
	if absf(camera.fov - TELEPHOTO_FOV_DEG) > 0.001:
		camera.fov = TELEPHOTO_FOV_DEG
	if _shake > 0.0005:
		_shake_t += delta
		_shake = max(0.0, _shake - delta * 1.9)
		var amp: float = _shake * 0.11  # max ~0.08 world units: barely perceptible, never rotates far
		var off := Vector3(sin(_shake_t * 57.0) * amp, sin(_shake_t * 73.0 + 1.3) * amp * 0.65, 0.0)
		camera.position = zoom_pos + off
		camera.rotation = cam_rot
	elif camera.position != zoom_pos or camera.rotation != cam_rot:
		camera.position = zoom_pos
		camera.rotation = cam_rot
	_update_scroll_top_boundary()


func _set_camera_zoom_target(zoom: float, snap: bool = false) -> void:
	_cam_zoom_target = clampf(zoom, 0.8, 1.8)
	if snap and camera != null:
		_cam_zoom = _cam_zoom_target
		var push_zoom: float = 1.0 + 0.055 * _pressure_ratio + (0.018 if _pressure_active else 0.0)
		var pose: Dictionary = _solve_telephoto_pose(_cam_zoom, push_zoom, _pressure_ratio)
		camera.position = pose["pos"]
		camera.rotation = pose["rot"]
		camera.fov = TELEPHOTO_FOV_DEG


func get_lane_half_width() -> float:
	return lane_half_width


func get_layout_mode() -> String:
	return layout_mode


func is_scroll_mode() -> bool:
	return layout_mode == "scroll"


func get_ball_top_z() -> float:
	if layout_mode == "scroll" and scroll_manager != null:
		return float(scroll_manager.top_boundary_z)
	return float(BALL_TOP_Z)


## Bottom miss/catch expiry line for returning balls. Fixed mode keeps BALL_MISS_Z; scroll
## mode follows the player so they can fire and catch from any position on the battlefield.
func get_ball_miss_z() -> float:
	if layout_mode == "scroll" and player != null:
		return float(player.position.z) + SCROLL_MISS_LEAD
	return float(BALL_MISS_Z)


## Far/top end of the player's walkable area in scroll mode: the ground point where the
## camera's top screen ray passes player head height (+ margin), keeping the whole model visible.
func get_scroll_player_min_z() -> float:
	if scroll_manager == null:
		return float(Data.PLAYER_ZONE_MIN_Z)
	if camera != null:
		var cam_basis: Basis = camera.global_transform.basis
		var dir: Vector3 = cam_basis.y * tan(deg_to_rad(camera.fov * 0.5)) - cam_basis.z
		if dir.y < -0.0001:
			var origin: Vector3 = camera.global_position
			var t: float = (SCROLL_PLAYER_HEAD_Y - origin.y) / dir.y
			if t > 0.0:
				return origin.z + dir.z * t + SCROLL_PLAYER_TOP_MARGIN
	return float(scroll_manager.top_boundary_z) + SCROLL_PLAYER_TOP_MARGIN


## Near/bottom end of the player's walkable area in scroll mode: just inside the live
## bottom screen edge (follows stage zoom and final-boss pressure).
func get_scroll_player_max_z() -> float:
	var minimum: float = get_scroll_player_min_z()
	return maxf(minimum + 1.0, get_screen_bottom_ground_z() - SCROLL_PLAYER_BOTTOM_MARGIN)


## Ground-plane Z seen at the top edge of the screen for the current camera framing.
## Uses the top-center camera ray (basis.y * tan(vfov/2) - basis.z) intersected with y=0.
func get_screen_top_ground_z() -> float:
	if camera == null:
		return float(BALL_TOP_Z)
	var cam_basis: Basis = camera.global_transform.basis
	var dir: Vector3 = cam_basis.y * tan(deg_to_rad(camera.fov * 0.5)) - cam_basis.z
	if dir.y >= -0.0001:
		return float(BALL_TOP_Z)
	var origin: Vector3 = camera.global_position
	var t: float = -origin.y / dir.y
	return origin.z + dir.z * t


## Ground-plane Z seen at the bottom edge of the screen for the current camera framing.
## Uses the bottom-center camera ray (-basis.y * tan(vfov/2) - basis.z) against y=0.
func get_screen_bottom_ground_z() -> float:
	if camera == null:
		return float(BALL_MISS_Z)
	var cam_basis: Basis = camera.global_transform.basis
	var dir: Vector3 = -cam_basis.y * tan(deg_to_rad(camera.fov * 0.5)) - cam_basis.z
	if dir.y >= -0.0001:
		return float(BALL_MISS_Z)
	var origin: Vector3 = camera.global_position
	var t: float = -origin.y / dir.y
	return origin.z + dir.z * t


## Keeps scroll mode's far/top boundary (invisible bounce boundary + spawn line) and the
## bottom exit line in sync with the live camera. Fixed mode is untouched.
func _update_scroll_top_boundary() -> void:
	if layout_mode != "scroll" or scroll_manager == null:
		return
	var ground_z: float = get_screen_top_ground_z()
	if is_finite(ground_z):
		var inset: float = clampf(float(scroll_manager.top_boundary_inset), 0.0, 6.0)
		scroll_manager.set_top_boundary_z(ground_z + inset)
	var bottom_ground_z: float = get_screen_bottom_ground_z()
	if is_finite(bottom_ground_z):
		var margin: float = clampf(float(scroll_manager.escape_margin), 0.0, 6.0)
		scroll_manager.set_escape_z(bottom_ground_z + margin)


func get_scroll_manager():
	return scroll_manager


func get_scroll_dz() -> float:
	if scroll_manager != null and layout_mode == "scroll":
		return float(scroll_manager.get_scroll_delta_z())
	return 0.0


func get_player_min_z() -> float:
	# Scroll mode: the whole visible battlefield is walkable. Only the final boss's
	# pressure front can raise the lower bound (pushing the player toward the bottom edge).
	if layout_mode == "scroll" and scroll_manager != null:
		var base_min: float = get_scroll_player_min_z()
		if stage_director != null and stage_director.is_final_boss_active():
			return maxf(base_min, float(stage_director.get_player_min_z()))
		return base_min
	var sd_min: float = float(Data.PLAYER_ZONE_MIN_Z)
	if stage_director != null:
		sd_min = float(stage_director.get_player_min_z())
	return sd_min


func get_player_max_z() -> float:
	if layout_mode == "scroll" and scroll_manager != null:
		return get_scroll_player_max_z()
	return float(Data.PLAYER_ZONE_MAX_Z)


## Dynamic enemy clamp bounds: scroll mode allows spawns above the old top edge and
## lets marching monsters walk down past the bottom screen edge before escaping.
func get_enemy_zone_bounds() -> Vector2:
	var top: float = float(Data.ENEMY_ZONE_MIN_Z)
	var bottom: float = float(Data.ENEMY_ZONE_MAX_Z)
	if layout_mode == "scroll" and scroll_manager != null:
		top = float(scroll_manager.get_enemy_zone_min_z())
		bottom = maxf(bottom, float(scroll_manager.escape_z) + 1.0)
	return Vector2(top, bottom)


## Apply the current layout for a fresh run (start_run). StageDirector.start_run follows.
func _apply_layout_for_run() -> void:
	var scrolling: bool = layout_mode == "scroll"
	if scroll_manager != null:
		scroll_manager.set_mode_active(scrolling, 0.0)
		scroll_manager.lane_width = float(Data.BASE_LANE_HALF_WIDTH) * 2.0
	if arena != null and arena.has_method("set_scroll_layout"):
		arena.set_scroll_layout(scrolling)
	if arena != null and scrolling and arena.has_method("set_scroll_lane_half_width"):
		arena.scale = Vector3.ONE
		arena.set_scroll_lane_half_width(lane_half_width)
	if stage_director != null:
		stage_director.scroll_driven = scrolling
	if player != null and player.has_method("set_scroll_mode"):
		player.set_scroll_mode(scrolling)
	_update_scroll_top_boundary()


## Runtime layout switch (F7): no scene reload; maps time/distance progress both ways.
func set_layout_mode(mode: String) -> String:
	var wanted: String = "scroll" if str(mode).to_lower() == "scroll" else "fixed"
	if wanted == layout_mode and arena != null and (arena.is_scroll_layout() == (wanted == "scroll") or str(state) != "playing"):
		return layout_mode
	var was_playing: bool = str(state) == "playing"
	var progress_now: float = 0.0
	var in_segment: bool = false
	if stage_director != null:
		progress_now = clampf(float(stage_director.progress), 0.0, 1.0)
		in_segment = str(stage_director.state) == "segment"
	layout_mode = wanted
	var scrolling: bool = wanted == "scroll"
	if scroll_manager != null:
		scroll_manager.set_mode_active(scrolling, progress_now if in_segment else (1.0 if progress_now >= 1.0 else 0.0))
	if stage_director != null:
		stage_director.set_scroll_driven(scrolling, progress_now)
	if arena != null and arena.has_method("set_scroll_layout"):
		arena.set_scroll_layout(scrolling)
	# Sync framing immediately on F7: scroll keeps a fixed camera and widens the arena in-world;
	# fixed legacy restores stage x-scale + stage camera zoom.
	var stage_zoom: float = float(stage_director.definition.camera_zoom) if stage_director != null and stage_director.definition != null else 1.0
	if scrolling:
		if arena != null:
			arena.scale = Vector3.ONE
			if arena.has_method("set_scroll_lane_half_width"):
				arena.set_scroll_lane_half_width(lane_half_width)
		_set_camera_zoom_target(1.0, true)
	else:
		if arena != null:
			arena.scale = Vector3(lane_half_width / float(Data.BASE_LANE_HALF_WIDTH), 1.0, 1.0)
		_set_camera_zoom_target(stage_zoom, true)
	if player != null and player.has_method("set_scroll_mode"):
		player.set_scroll_mode(scrolling)
		if was_playing and player.has_method("clamp_to_current_bounds"):
			player.clamp_to_current_bounds()
	_update_scroll_top_boundary()
	if was_playing and events != null:
		events.trigger("on_layout_mode_changed", {"mode": layout_mode, "progress": progress_now})
	return layout_mode


func toggle_layout_mode() -> String:
	return set_layout_mode("fixed" if layout_mode == "scroll" else "scroll")


func get_stage_camera_zoom_target() -> float:
	return _cam_zoom_target


## Apply live arena width. Scroll mode widens in-world (side groups slide out, fixed
## camera); fixed legacy mode keeps the old x-scale + camera zoom framing.
func apply_arena_framing(half_w: float, zoom: float, snap: bool = false) -> void:
	var base_half: float = float(Data.BASE_LANE_HALF_WIDTH)
	lane_half_width = clampf(half_w, base_half, base_half * 3.0)
	var scroll_arena: bool = layout_mode == "scroll" and arena != null and arena.has_method("set_scroll_lane_half_width")
	if arena != null:
		if scroll_arena:
			arena.scale = Vector3.ONE
			arena.set_scroll_lane_half_width(lane_half_width)
		else:
			arena.scale = Vector3(lane_half_width / base_half, 1.0, 1.0)
	if scroll_manager != null:
		scroll_manager.lane_width = lane_half_width * 2.0
	# Scroll expansion never zooms the camera; legacy fixed mode retains stage zoom.
	_set_camera_zoom_target(1.0 if layout_mode == "scroll" else zoom, snap)
	_update_scroll_top_boundary()


func add_shake(amount: float) -> void:
	_shake = clamp(max(_shake, amount) + amount * 0.15, 0.0, 0.7)


func set_pressure_feedback(ratio: float, active: bool) -> void:
	_pressure_ratio = clampf(ratio, 0.0, 1.0)
	_pressure_active = active


func clear_pressure_feedback() -> void:
	_pressure_ratio = 0.0
	_pressure_active = false
	if _pressure_line != null and is_instance_valid(_pressure_line):
		_pressure_line.visible = false


# ---------------------------------------------------------------------------
# Final-boss pressure line + arena expansion FX (visuals for StageDirector state)
# ---------------------------------------------------------------------------
## Final-boss pressure marker is an invisible logical anchor only; the old glowing
## front line (PressureCore / PressureGlow) has been removed.
func _ensure_pressure_line() -> void:
	if _pressure_line != null and is_instance_valid(_pressure_line):
		return
	if effects_root == null:
		return
	_pressure_line = Node3D.new()
	_pressure_line.name = "PressureFront"
	_pressure_line.visible = false
	effects_root.add_child(_pressure_line)


## StageDirector gives the live pressure boundary Z and lane width; kept as invisible state.
func set_pressure_line(active: bool, z_pos: float, _ratio: float, half_width: float) -> void:
	_ensure_pressure_line()
	if _pressure_line == null or not is_instance_valid(_pressure_line):
		return
	_pressure_line.visible = active
	if not active:
		return
	var width: float = maxf(2.0, half_width * 2.0 + 1.8)
	_pressure_line.position = Vector3(0.0, 0.0, z_pos)
	_pressure_line.scale = Vector3(width, 1.0, 1.0)


func _update_pressure_visual(delta: float) -> void:
	# No visible pressure line anymore; only camera feedback (handled via _pressure_ratio) remains.
	_pressure_visual_t += delta


func arena_expand_fx(half_width: float) -> void:
	if effects_root == null:
		return
	var w: float = maxf(4.0, half_width)
	Fx.ring_pulse(effects_root, Vector3(0, 0.06, -3.5), GOLD, w, 0.85, 0.25, 0.55)
	Fx.glow_flash(effects_root, Vector3(-half_width, 1.1, -3.5), GOLD, 3.0, 4.5, 0.45, 0.8, true)
	Fx.glow_flash(effects_root, Vector3(half_width, 1.1, -3.5), GOLD, 3.0, 4.5, 0.45, 0.8, true)


# ---------------------------------------------------------------------------
# Guaranteed Fusion Reactor drop from mini-bosses (opens the existing Phase 4 flow)
# ---------------------------------------------------------------------------
func spawn_reactor_drop(pos: Vector2) -> void:
	_clear_reactor_drop_visual()
	if effects_root == null:
		return
	_reactor_drop_t = 0.0
	var root := Node3D.new()
	root.name = "ReactorDrop"
	root.position = Vector3(pos.x, 0.72, pos.y)
	effects_root.add_child(root)
	_reactor_drop_node = root
	var core_mat := PixelArt.material(Color("#ffd66b"), {"tex": "speckle", "emission": Color("#ffb13b"), "energy": 3.4, "roughness": 0.22, "mipmaps": false})
	PixelArt.add_mesh(root, PixelArt.sphere(0.36, 8, 5), core_mat, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, "ReactorCore")
	var ring_mat := PixelArt.glow_material("ring", Color(0.42, 0.96, 1.0, 0.95), {"vertex_color": false, "priority": 3})
	_reactor_drop_ring = PixelArt.add_mesh(root, PixelArt.quad_plane(2.4, 2.4), ring_mat, Vector3(0, -0.60, 0), Vector3.ZERO, Vector3.ONE, "ReactorRing")
	_reactor_drop_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.name = "ReactorLight"
	light.light_color = Color("#ffd66b")
	light.light_energy = 2.2
	light.omni_range = 5.8
	light.position = Vector3(0, 0.2, 0)
	root.add_child(light)
	Fx.glow_flash(effects_root, root.position, Color("#ffe08a"), 2.8, 0.55, 0.55, 1.0, true)
	Fx.ring_pulse(effects_root, Vector3(pos.x, 0.06, pos.y), Color("#5cf5e6"), 2.4, 0.65, 0.2, 0.9)


func _update_reactor_drop_visual(delta: float) -> void:
	if _reactor_drop_node == null or not is_instance_valid(_reactor_drop_node):
		return
	_reactor_drop_t += delta
	var bob: float = 0.72 + 0.14 * sin(_reactor_drop_t * 4.2)
	var cx: float = float(_reactor_drop_node.position.x)
	var cz: float = float(_reactor_drop_node.position.z)
	# After the 2s expansion, the core drifts to the warden during the respite.
	if _reactor_drop_t > 1.4 and player != null and is_instance_valid(player):
		var k: float = 1.0 - exp(-2.8 * maxf(0.0, delta))
		cx = lerpf(cx, float(player.position.x), k)
		cz = lerpf(cz, float(player.position.z), k)
	_reactor_drop_node.position = Vector3(cx, bob, cz)
	_reactor_drop_node.rotation.y += delta * 2.2
	if _reactor_drop_ring != null and is_instance_valid(_reactor_drop_ring):
		_reactor_drop_ring.rotation.y -= delta * 1.2


## Opens the existing Fusion Reactor modal (Phase 4 flow). StageDirector retries if false.
func collect_reactor_drop() -> bool:
	if fusion_manager == null:
		_clear_reactor_drop_visual()
		return true
	if bool(fusion_manager.reactor_open):
		_clear_reactor_drop_visual()
		return true
	var opened: bool = bool(fusion_manager.open_reactor())
	if opened:
		_clear_reactor_drop_visual()
		return true
	return false


func _clear_reactor_drop_visual() -> void:
	if _reactor_drop_node != null and is_instance_valid(_reactor_drop_node):
		_reactor_drop_node.queue_free()
	_reactor_drop_node = null
	_reactor_drop_ring = null
	_reactor_drop_t = 0.0



func _spawn_enemy(type_key: String, x: float, z_pos: float = SPAWN_Z, opts: Dictionary = {}) -> Node3D:
	var e: Node3D = null
	var kind_key: String = type_key if Data.has_enemy(type_key) else Data.DEFAULT_ENEMY_ID
	var pooled_ok: bool = (
		layout_mode == "scroll" and scroll_manager != null
		and not bool(opts.get("elite", false))
		and not bool(opts.get("stage_boss", false))
		and not bool(opts.get("push_boss", false))
		and not (opts.get("custom_def", null) is Dictionary)
		and not bool(Data.enemy(kind_key).boss)
	)
	if pooled_ok:
		e = scroll_manager.take_pooled_enemy(kind_key)
	if e != null:
		e.reparent(enemies_root, false)
		e.reactivate(type_key, self, opts)
	else:
		e = EnemyScene.instantiate()
		e.setup(type_key, self, opts)
		enemies_root.add_child(e)
	# Snap exactly to the lane edge (no extra clamp inset) so edge grid columns on the 7-column
	# Stage 1 lane stay on the fixed 1.8857u grid.
	var half_lim: float = maxf(0.05, lane_half_width - float(e.hit_half_extents.x))
	e.position = Vector3(clampf(x, -half_lim, half_lim), 0.0, z_pos)
	if bool(opts.get("director_spawn", false)):
		e.set_meta("director_spawn", true)
	if bool(opts.get("director_progress", false)):
		e.set_meta("director_progress", true)
	if bool(opts.get("elite", false)):
		e.set_meta("elite", true)
		e.set_meta("elite_affix", str(opts.get("elite_affix", "")))
	if bool(opts.get("stage_boss", false)):
		e.set_meta("stage_boss", true)
	enemies.append(e)
	if not e.died.is_connected(_on_enemy_died):
		e.died.connect(_on_enemy_died)
	var summoned: bool = bool(opts.get("summoned", false))
	var with_fx: bool = bool(opts.get("with_fx", true))
	var col: Color = e.body_color
	if with_fx:
		Fx.portal(effects_root, Vector3(e.position.x, 0.06, z_pos), col, bool(e.is_boss))
	if summoned:
		_sfx("spawn", 1.18)
	else:
		_sfx("spawn", 0.8 if not e.is_boss else 1.4)
	if e.is_boss:
		boss_enemy = e
		add_shake(0.32)
		_sfx("boss_roar")
	if events != null:
		events.trigger("on_enemy_spawned", {
			"enemy": e, "kind": e.kind, "position": Vector2(e.position.x, e.position.z),
			"summoned": summoned, "formation": str(opts.get("formation", "")),
			"director_spawn": bool(opts.get("director_spawn", false)),
			"elite": bool(opts.get("elite", false)),
			"elite_affix": str(opts.get("elite_affix", "")),
		})
	return e


## Public summon/split helper. pos is XZ in lane space.
func spawn_enemy_at(kind: String, pos: Vector2, opts: Dictionary = {}) -> Node3D:
	var o: Dictionary = opts.duplicate()
	if not o.has("summoned"):
		o["summoned"] = true
	if not o.has("with_fx"):
		o["with_fx"] = true
	var zb: Vector2 = get_enemy_zone_bounds()
	var zc: float = clampf(pos.y, zb.x, zb.y)
	return _spawn_enemy(kind, pos.x, zc, o)


func _on_enemy_died(enemy) -> void:
	if enemy == null:
		return
	var def: EnemyDefinition = enemy.definition
	var was_boss: bool = bool(enemy.is_boss)
	if enemy == boss_enemy:
		boss_enemy = null
		if projectiles != null:
			projectiles.clear()
	var idx: int = enemies.find(enemy)
	if idx >= 0:
		enemies.remove_at(idx)
	kills += 1
	var epos := Vector3(enemy.position.x, 0.0, enemy.position.z)
	Fx.death_burst(effects_root, epos, enemy.body_color, was_boss)
	Fx.soul_orb(effects_root, epos + Vector3(0, 0.55, 0), enemy.body_color, was_boss)
	if def != null:
		Fx.base_crack(effects_root, epos, enemy.hit_half_extents, def.base_color, was_boss)
	add_shake(0.6 if was_boss else (0.16 if enemy.kind == "brute" else 0.045))
	_sfx("boss_down" if was_boss else ("kill_big" if enemy.kind == "brute" else "kill"))
	var pts: int = def.score if def != null else 10
	add_score(pts)
	_float(Vector3(epos.x, float(enemy.bar_height) * 0.75 + 0.2, epos.z), "+%d" % pts, Color("#ffe27a"), 2, 0.7)
	if was_boss:
		# extra celebratory shockwave around the boss
		Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), enemy.body_color, 5.4, 0.75, 0.12, 0.95, 0.08)
		Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), Color("#fff1b8"), 3.4, 0.6, 0.12, 0.9, 0.2)
		Fx.glow_flash(effects_root, epos + Vector3(0, 2.0, 0), Color("#ffd1fb"), 3.8, 0.55, 0.42, 1.0, true)
	# Splitter death children
	var split_children: Array = []
	if def != null and not def.split.is_empty():
		var child_kind: String = str(def.split.get("kind", ""))
		var n: int = int(def.split.get("count", 2))
		var hp_mult: float = float(def.split.get("hp_mult", 0.42))
		var dmg_mult: float = float(def.split.get("damage_mult", 0.65))
		# Reserve neighbouring grid cells for the children (left/right first), never stacking
		# them inside the parent corpse footprint or another living monster.
		var split_blockers: Array = enemies.duplicate()
		split_blockers.append({
			"position": Vector3(float(epos.x), 0.0, float(epos.z)),
			"hit_half_extents": enemy.hit_half_extents,
		})
		var spots: Array = GridLayout.find_free_spots_near(
			lane_half_width, child_kind, Vector2(float(epos.x), float(epos.z)), split_blockers, n
		)
		for cpos in spots:
			var child = spawn_enemy_at(child_kind, cpos, {
				"hp_mult": hp_mult, "damage_mult": dmg_mult, "summoned": true, "with_fx": false,
			})
			if child != null:
				split_children.append(child)
		if not split_children.is_empty():
			Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), enemy.body_color, 1.7, 0.32, 0.2, 0.85)
			_sfx("split", 1.0)
			if events != null:
				events.trigger("on_enemy_split", {
					"enemy": enemy, "kind": enemy.kind, "child_kind": child_kind,
					"count": split_children.size(), "children": split_children,
				})
	# Phase 2: on-kill effects (Corpse Charge) fire first, then XP gems drop at the corpse.
	var xp_value: int = def.xp if def != null else Data.xp_for_enemy(str(enemy.kind))
	if events != null:
		events.trigger("on_enemy_killed", {
			"enemy": enemy, "kind": str(enemy.kind), "xp": xp_value,
			"position": Vector2(epos.x, epos.z), "is_boss": was_boss,
		})
	if drop_manager != null and str(state) == "playing":
		drop_manager.spawn_enemy_drops(def, Vector2(epos.x, epos.z), bool(enemy.is_elite))
	# StageDirector observes every death last, after score/drops/FX are fully processed.
	if stage_director != null:
		stage_director.notify_enemy_killed(enemy)


func _trigger_victory() -> void:
	if state != "playing":
		return
	_reset_game_speed()
	_stop_scroll_for_end()
	state = "victory"
	_clear_orbs_for_end()
	var bonus: int = 500 + int(round(player.hp)) * 3
	add_score(bonus)
	best_stage = Data.stage_count()
	_save_best()
	_settle_run("victory")
	_victory_t = 0.0
	_victory_fx_t = 0.0
	_sfx("victory")
	add_shake(0.25)
	hud.on_victory()
	if stage_director != null:
		stage_director.on_run_ended("victory")


func _trigger_game_over() -> void:
	if state != "playing":
		return
	_reset_game_speed()
	_stop_scroll_for_end()
	state = "game_over"
	_clear_orbs_for_end()
	_save_best()
	_settle_run("game_over")
	add_shake(0.55)
	_sfx("game_over")
	hud.on_game_over()
	if stage_director != null:
		stage_director.on_run_ended("defeat")


## Formal end-of-run settlement: banks run materials + leftover gold (as aether) into the
## persistent profile, records history/lifetime stats, saves, and fires on_run_settled.
## Guarded by _end_saved so repeated end triggers never double-bank.
func _settle_run(result: String) -> Dictionary:
	if _end_saved:
		return last_settlement
	_end_saved = true
	var seg_count: int = Data.stage_count()
	var current_seg: int = 1
	if stage_director != null:
		current_seg = clampi(int(stage_director.segment_index) + 1, 1, seg_count)
	var segment_reached_val: int = seg_count if result == "victory" else current_seg
	# Legacy persistence keys (`wave_reached` / `wave_count` / profile `best_wave`) keep
	# save compatibility; their values now represent segments (1..3).
	var wave_reached: int = segment_reached_val
	var wave_count_legacy: int = seg_count
	var summary := {
		"character": character.id if character != null else "",
		"result": result, "score": score,
		"wave_reached": wave_reached, "wave_count": wave_count_legacy,
		"segment_reached": segment_reached_val, "segment_count": seg_count,
		"kills": kills, "time": elapsed,
		"level": int(upgrade_manager.level) if upgrade_manager != null else 1,
		"gold_collected": int(drop_manager.total_gold_collected) if drop_manager != null else 0,
		"gold_unspent": int(upgrade_manager.gold) if upgrade_manager != null else 0,
		"materials": materials.duplicate() if materials != null else Data.empty_materials(),
		"xp_collected": int(drop_manager.total_collected) if drop_manager != null else 0,
		"heals_collected": int(drop_manager.total_heals_collected) if drop_manager != null else 0,
		"total_healed": float(drop_manager.total_healed) if drop_manager != null else 0.0,
		"fusions": int(fusion_manager.fusions_done) if fusion_manager != null else 0,
		"fissions": int(fusion_manager.fissions_done) if fusion_manager != null else 0,
		"evolutions": int(fusion_manager.evolutions_done) if fusion_manager != null else 0,
		"catches": catches, "misses": misses,
	}
	if profile_manager != null:
		last_settlement = profile_manager.record_run(summary)
	else:
		last_settlement = {
			"result": result, "score": score, "wave_reached": wave_reached,
			"best_score": best_score, "best_wave": best_stage, "new_best_score": false,
			"gains": Data.empty_currencies(), "currencies": Data.empty_currencies(),
			"runs": 0, "meta_hint": {},
		}
	# Screen-facing extras (kept out of the compact history entry).
	last_settlement["character"] = summary.character
	last_settlement["result"] = result
	last_settlement["score"] = score
	last_settlement["wave_reached"] = wave_reached
	last_settlement["wave_count"] = wave_count_legacy
	last_settlement["segment_reached"] = segment_reached_val
	last_settlement["segment_count"] = seg_count
	last_settlement["kills"] = kills
	last_settlement["time"] = elapsed
	last_settlement["level"] = summary.level
	last_settlement["gold_collected"] = summary.gold_collected
	last_settlement["gold_unspent"] = summary.gold_unspent
	last_settlement["materials"] = summary.materials
	last_settlement["xp_collected"] = summary.xp_collected
	last_settlement["heals_collected"] = summary.heals_collected
	last_settlement["fusions"] = summary.fusions
	last_settlement["fissions"] = summary.fissions
	last_settlement["evolutions"] = summary.evolutions
	last_settlement["catches"] = catches
	last_settlement["misses"] = misses
	if events != null:
		events.trigger("on_run_settled", last_settlement.duplicate(true))
	return last_settlement


# ---------------------------------------------------------------------------
# Phase 5: F1-F5 debug actions (handled from HUD input while playing & unpaused)
# ---------------------------------------------------------------------------
func handle_debug_action(action: String) -> bool:
	if str(state) != "playing" or get_tree().paused or player == null:
		return false
	match action:
		"debug_level_up":
			if upgrade_manager == null or upgrade_manager.draft_active:
				return false
			var need: float = maxf(1.0, float(upgrade_manager.xp_to_next) - float(upgrade_manager.xp) + 0.01)
			_float(Vector3(player.position.x, 2.7, player.position.z), "除錯：升級", GOLD, 2, 0.9)
			upgrade_manager.add_xp(need)
			return true
		"debug_reactor":
			if fusion_manager == null:
				return false
			var opened: bool = bool(fusion_manager.open_reactor())
			if opened:
				hud.on_reactor_action("debug", "除錯：反應爐已開啟")
			return opened
		"debug_checkpoint":
			if stage_director == null:
				return false
			var jumped: bool = bool(stage_director.debug_jump_to_checkpoint())
			if jumped:
				_float(Vector3(player.position.x, 2.7, player.position.z), "除錯：檢查點", TEAL, 2, 0.9)
			return jumped
		"debug_invincible":
			debug_invincible = not debug_invincible
			player.debug_invincible = debug_invincible
			_float(Vector3(player.position.x, 2.7, player.position.z), "無敵開啟" if debug_invincible else "無敵關閉", TEAL if debug_invincible else GOLD, 2, 1.0)
			_sfx("select", 1.25 if debug_invincible else 0.85)
			return true
		"debug_boss":
			if stage_director == null or enemies_root == null:
				return false
			var summoned: bool = bool(stage_director.debug_summon_boss())
			if summoned:
				_float(Vector3(player.position.x, 2.7, player.position.z), "除錯：召喚", RED.lightened(0.2), 2, 1.0)
			return summoned
		"cutout_toggle":
			if not player.has_method("toggle_cutout_mode"):
				return false
			var is_2d: bool = bool(player.toggle_cutout_mode())
			if is_2d:
				_float(Vector3(player.position.x, 2.7, player.position.z), "2D 拆骨模式", Color("#c46bff"), 2, 1.1)
			else:
				_float(Vector3(player.position.x, 2.7, player.position.z), "3D 高精度模式", GOLD, 2, 1.1)
			_sfx("select", 1.25 if is_2d else 0.85)
			return true
		"layout_toggle":
			var now_mode: String = toggle_layout_mode()
			var scroll_now: bool = now_mode == "scroll"
			_float(Vector3(player.position.x, 2.7, player.position.z), "捲動模式" if scroll_now else "固定模式", TEAL if scroll_now else GOLD, 2, 1.1)
			_sfx("select", 1.2 if scroll_now else 0.85)
			return true
		"scroll_debug_x2":
			if layout_mode != "scroll" or scroll_manager == null:
				return false
			var on_x2: bool = scroll_manager.toggle_debug_speed_x2()
			_float(Vector3(player.position.x, 2.7, player.position.z), "捲動除錯 ×2" if on_x2 else "捲動除錯 ×1", GOLD if on_x2 else TEAL, 2, 1.0)
			_sfx("select", 1.25 if on_x2 else 0.85)
			return true
		"scroll_debug_overlay":
			if hud != null and hud.has_method("toggle_scroll_debug_overlay"):
				var shown: bool = bool(hud.toggle_scroll_debug_overlay())
				_sfx("select", 1.1 if shown else 0.85)
				return true
			return false
	return false


## Bounce off the top energy wall in scrolling mode -> flash the visible boundary.
func _on_ball_bounce_wall_event(payload: Dictionary) -> void:
	if layout_mode != "scroll" or arena == null or not arena.has_method("pulse_top_wall"):
		return
	var n = payload.get("normal", Vector2.ZERO)
	if n is Vector2 and float(n.y) > 0.5:
		arena.pulse_top_wall()


func _stop_scroll_for_end() -> void:
	if scroll_manager != null:
		scroll_manager.current_speed = 0.0
		scroll_manager.scroll_dz = 0.0
		scroll_manager.segment_dz = 0.0
		scroll_manager.is_scrolling = false
		scroll_manager.reverse_timer = 0.0
	if arena != null and arena.has_method("set_scroll_gate_locked"):
		arena.set_scroll_gate_locked(true, false)


func _clear_orbs_for_end() -> void:
	if ball_pool != null:
		ball_pool.clear_active()
	if projectiles != null:
		projectiles.clear()


func _spawn_victory_fx(i: int) -> void:
	var cols: Array[Color] = [Color("#ffc857"), Color("#5cf5e6"), Color("#ff6a9e"), Color("#b98cff"), Color("#9dff6a")]
	var col: Color = cols[i % cols.size()]
	var spread_x: float = maxf(3.3, lane_half_width * 0.5)
	var x: float = _rng.randf_range(-spread_x, spread_x)
	var z: float = _rng.randf_range(-11.5, 1.5)
	Fx.ring_pulse(effects_root, Vector3(x, 0.06, z), col, _rng.randf_range(1.4, 2.7), 0.55, 0.15, 0.8)
	Fx.burst(effects_root, Vector3(x, 1.2, z), col, 14, 4.2, 0.4, 0.65, -4.5, "spark")
	Fx.glow_flash(effects_root, Vector3(x, 1.8, z), col, 1.8, 0.4, 0.36, 1.0, true)


func get_living_enemy_count() -> int:
	var n: int = 0
	for e in enemies:
		if e != null and is_instance_valid(e) and not bool(e.is_dead):
			n += 1
	return n


func enemies_remaining() -> int:
	return get_living_enemy_count()


# ---------------------------------------------------------------------------
# Phase 1 pool bridge + queries
# ---------------------------------------------------------------------------
func get_enemies() -> Array:
	return enemies


func get_move_vector() -> Vector2:
	if hud != null and hud.has_method("get_joystick_vector"):
		return hud.get_joystick_vector()
	return Vector2.ZERO


func get_joystick_vector() -> Vector2:
	if hud != null and hud.has_method("get_joystick_vector"):
		return hud.get_joystick_vector()
	return Vector2.ZERO


## Kept for compatibility with older tools/tests; horizontal component of the web stick.
func get_move_axis() -> float:
	return get_move_vector().x


func _float(world_pos: Vector3, text: String, color: Color, scale: int = 2, duration: float = 0.7, kind: String = "") -> void:
	if hud != null:
		hud.add_float_text(world_pos, text, color, scale, duration, kind)


func _prune_enemies() -> void:
	for i in range(enemies.size() - 1, -1, -1):
		var e = enemies[i]
		if e == null or not is_instance_valid(e):
			enemies.remove_at(i)
	if boss_enemy != null and (not is_instance_valid(boss_enemy) or boss_enemy.is_dead):
		boss_enemy = null


func _separate_enemies() -> void:
	var list: Array = []
	for e in enemies:
		if e != null and is_instance_valid(e) and not bool(e.is_dead):
			list.append(e)
	if list.size() < 2:
		return
	if layout_mode == "scroll":
		_separate_enemies_scroll(list)
	else:
		_separate_enemies_fixed(list)


## Scroll mode keeps columns; faster monsters may not pass through slower ones. Frontmost
## (larger Z) keeps marching, rear monsters queue behind with a clean footprint gap.
func _separate_enemies_scroll(list: Array) -> void:
	var gap: float = 0.14
	list.sort_custom(func(a, b): return float(a.position.z) > float(b.position.z))
	var n: int = list.size()
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	var hxs := PackedFloat32Array()
	var hys := PackedFloat32Array()
	xs.resize(n)
	zs.resize(n)
	hxs.resize(n)
	hys.resize(n)
	for i in n:
		var e = list[i]
		xs[i] = float(e.position.x)
		zs[i] = float(e.position.z)
		var he: Vector2 = e.hit_half_extents
		hxs[i] = he.x
		hys[i] = he.y
	for _pass_i in 2:
		for i in n:
			for j in range(i + 1, n):
				if absf(xs[j] - xs[i]) >= (hxs[i] + hxs[j] - 0.02):
					continue
				var min_dz: float = hys[i] + hys[j] + gap
				var dz: float = zs[i] - zs[j]
				if dz < min_dz:
					zs[j] = zs[i] - min_dz
					list[j].position.z = zs[j]


## Fixed legacy mode: footprint AABB separation on the axis of least penetration.
func _separate_enemies_fixed(list: Array) -> void:
	var half_x: float = maxf(0.2, lane_half_width - 0.12)
	var zb: Vector2 = get_enemy_zone_bounds()
	var n: int = list.size()
	var xs := PackedFloat32Array()
	var zs := PackedFloat32Array()
	var hxs := PackedFloat32Array()
	var hys := PackedFloat32Array()
	var boss_flags := PackedByteArray()
	xs.resize(n)
	zs.resize(n)
	hxs.resize(n)
	hys.resize(n)
	boss_flags.resize(n)
	for i in n:
		var e = list[i]
		xs[i] = float(e.position.x)
		zs[i] = float(e.position.z)
		var he: Vector2 = e.hit_half_extents
		hxs[i] = he.x
		hys[i] = he.y
		boss_flags[i] = 1 if bool(e.is_boss) else 0
	for _pass_i in 3:
		var moved: bool = false
		for i in n:
			for j in range(i + 1, n):
				var dx: float = xs[j] - xs[i]
				var dz: float = zs[j] - zs[i]
				var ox: float = hxs[i] + hxs[j] + 0.02 - absf(dx)
				var oz: float = hys[i] + hys[j] + 0.02 - absf(dz)
				if ox <= 0.0 or oz <= 0.0:
					continue
				moved = true
				var a_share: float = 0.15 if boss_flags[i] else (0.85 if boss_flags[j] else 0.5)
				var b_share: float = 1.0 - a_share
				if ox < oz:
					var dirx: float = signf(dx) if absf(dx) > 0.0001 else (-1.0 if (i + j) % 2 == 0 else 1.0)
					xs[i] = clampf(xs[i] - dirx * ox * a_share, -half_x, half_x)
					xs[j] = clampf(xs[j] + dirx * ox * b_share, -half_x, half_x)
					list[i].position.x = xs[i]
					list[j].position.x = xs[j]
				else:
					var dirz: float = signf(dz) if absf(dz) > 0.0001 else 1.0
					zs[i] = clampf(zs[i] - dirz * oz * a_share, zb.x, zb.y)
					zs[j] = clampf(zs[j] + dirz * oz * b_share, zb.x, zb.y)
					list[i].position.z = zs[i]
					list[j].position.z = zs[j]
		if not moved:
			break


# ---------------------------------------------------------------------------
# Player interactions
# ---------------------------------------------------------------------------
func on_enemy_windup(enemy) -> void:
	_sfx("windup", 0.8 if enemy != null and enemy.kind == "skitter" else 1.0)


func damage_player(amount: float, enemy = null) -> float:
	if events == null or player == null:
		return 0.0
	var src: String = str(enemy.kind) if enemy != null else "hazard"
	var uid: int = int(enemy.get_instance_id()) if enemy != null else -1
	var info: Dictionary = events.make_damage({
		"source": src, "source_uid": uid, "base_damage": amount, "multiplier": 1.0,
		"is_critical": false, "tags": ["enemy", "legacy"], "status_effects": [],
		"aoe_radius": 0.0, "knockback": Vector2.ZERO,
		"origin": Vector2(float(player.position.x), float(player.position.z)),
	})
	return damage_player_info(info)


## Phase 3 unified player-damage entry (enemy melee / projectiles / hazards).
func damage_player_info(info: Dictionary) -> float:
	if state != "playing" or player == null:
		return 0.0
	var applied: float = float(player.take_damage_info(info))
	if applied <= 0.0:
		return 0.0
	var pp := Vector3(player.position.x, 0.0, player.position.z)
	Fx.burst(effects_root, Vector3(pp.x, 1.25, pp.z), RED, 14, 4.0, 0.38, 0.48, -5.5, "spark")
	Fx.ring_pulse(effects_root, Vector3(pp.x, 0.06, pp.z), RED, 2.0, 0.38, 0.2, 0.9)
	Fx.light_flash(effects_root, pp, RED, 3.2, 5.2, 0.25)
	_float(Vector3(pp.x, 3.0, pp.z), "-%d" % int(round(applied)), Color("#ff6b81"), 3, 0.85)
	hud.on_player_hurt()
	add_shake(0.3)
	_sfx("hurt")
	if player.hp <= 0.0:
		_trigger_game_over()
	return applied


func do_nova(pos: Vector3) -> void:
	if state != "playing":
		return
	var origin := Vector2(pos.x, pos.z)
	var radius: float = 4.8
	if stats != null:
		radius *= maxf(1.0, float(stats.aoe_radius_mult))
	var fx_pos := Vector3(pos.x, 0.06, pos.z)
	Fx.ring_pulse(effects_root, fx_pos, TEAL, radius, 0.55, 0.12, 0.95)
	Fx.ring_pulse(effects_root, fx_pos, Color("#fff1b8"), radius * 0.72, 0.48, 0.12, 0.9, 0.06)
	Fx.ring_pulse(effects_root, fx_pos, Color("#8bfff4"), radius * 0.42, 0.4, 0.12, 0.85, 0.12)
	Fx.glow_flash(effects_root, Vector3(pos.x, 1.4, pos.z), TEAL, 4.0, 0.4, 0.42, 1.0, true)
	Fx.burst(effects_root, Vector3(pos.x, 1.2, pos.z), TEAL, 34, 6.2, 0.42, 0.7, -2.0, "spark")
	Fx.burst(effects_root, Vector3(pos.x, 1.0, pos.z), Color("#fff1b8"), 10, 3.4, 0.36, 0.45, -1.0, "spark")
	Fx.light_flash(effects_root, pos, TEAL, 6.0, 9.5, 0.45)
	Fx.light_flash(effects_root, pos, GOLD, 3.0, 6.5, 0.35)
	add_shake(0.34)
	_sfx("nova")
	for e in enemies.duplicate():
		if e == null or not is_instance_valid(e) or e.is_dead:
			continue
		var ep := Vector2(e.position.x, e.position.z)
		var d: float = ep.distance_to(origin)
		if d <= radius + float(e.radius) * 0.4:
			var dir: Vector2 = (ep - origin).normalized() if d > 0.01 else Vector2(0, 1)
			var info: Dictionary = events.make_damage({
				"source": "nova_ward", "source_uid": -1, "base_damage": 26.0, "multiplier": 1.0,
				"is_critical": false, "tags": ["player", "nova", "aoe"], "status_effects": [],
				"aoe_radius": radius, "knockback": dir * 3.4, "origin": origin,
			})
			var applied: float = float(e.take_damage_info(info))
			if e != null and is_instance_valid(e) and not e.is_dead:
				e.stagger(0.4 if not e.is_boss else 0.15)
			_float(Vector3(ep.x, float(e.bar_height) * 0.85 + 0.2, ep.y), str(int(round(applied))), Color("#7dfff4"), 2, 0.65)


func _on_boss_phase_changed_event(payload: Dictionary) -> void:
	var enemy = payload.get("enemy", null)
	if enemy == null or not is_instance_valid(enemy):
		return
	var phase: int = int(payload.get("phase", 1))
	var col: Color = payload.get("color", RED)
	var epos := Vector3(float(enemy.position.x), 0.0, float(enemy.position.z))
	var numerals: Array = ["I", "II", "III", "IV"]
	var roman: String = str(numerals[clampi(phase - 1, 0, numerals.size() - 1)])
	Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), col, 4.8, 0.65, 0.1, 0.95)
	Fx.ring_pulse(effects_root, epos + Vector3(0, 0.06, 0), Color("#fff1b8"), 3.0, 0.5, 0.12, 0.85, 0.08)
	Fx.glow_flash(effects_root, epos + Vector3(0, 2.6, 0), col, 4.2, 0.45, 0.42, 1.0, true)
	Fx.burst(effects_root, epos + Vector3(0, 1.5, 0), col, 20, 4.6, 0.36, 0.5, -2.0, "spark")
	Fx.light_flash(effects_root, epos, col, 4.6, 8.5, 0.4)
	add_shake(0.38)
	_sfx("boss_roar", 0.78 + 0.1 * float(phase))
	_float(epos + Vector3(0, float(enemy.bar_height) + 0.5, 0), "第 " + roman + " 階段", col.lightened(0.25), 3, 1.1)
	hud.show_banner("%s  //  第 %s 階段" % [str(enemy.display_name), roman], str(payload.get("name", "階段")), "巨門的飢渴改變了", col, 1.25, 0.0)


func restart_run() -> void:
	_resume_character_id = character.id if character != null else ""
	_reset_game_speed()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _exit_tree() -> void:
	# Never leak a selected 2x/3x speed or expansion slow-motion into another scene/test.
	if _game_speed != 1 or _expansion_slow_active or absf(Engine.time_scale - 1.0) > 0.0001:
		Engine.time_scale = 1.0
		_game_speed = 1
		_expansion_slow_active = false


## Current selected battle speed multiplier: 1 (normal), 2 or 3.
func get_game_speed() -> int:
	return _game_speed


func is_arena_expansion_slow_active() -> bool:
	return _expansion_slow_active


## Effective gameplay time scale: selected speed, further multiplied by 0.3 only while
## the pre-boss arena widening transition is running.
func get_effective_game_speed() -> float:
	var mult: float = ARENA_EXPANSION_SPEED_MULT if _expansion_slow_active else 1.0
	return float(_game_speed) * mult


func _apply_effective_game_speed() -> void:
	Engine.time_scale = get_effective_game_speed()


## Called by StageDirector when the 2.0s pre-boss widening begins / finishes (or resets).
func _set_arena_expansion_slow_motion(active: bool) -> void:
	if _expansion_slow_active == active:
		return
	_expansion_slow_active = active
	_apply_effective_game_speed()


## Directly set battle speed (1/2/3). Use toggle_game_speed() for the HUD buttons.
func set_game_speed(multiplier: int) -> int:
	var target: int = multiplier if multiplier in [1, 2, 3] else 1
	_game_speed = target
	_apply_effective_game_speed()
	if events != null:
		events.trigger("on_game_speed_changed", {
			"multiplier": target,
			"effective_multiplier": get_effective_game_speed(),
			"expansion_slow": _expansion_slow_active,
		})
	return _game_speed


## HUD 2X / 3X button behaviour: pressing the active multiplier toggles back to 1X.
func toggle_game_speed(multiplier: int) -> int:
	var target: int = multiplier if multiplier in [2, 3] else 1
	if _game_speed == target:
		target = 1
	return set_game_speed(target)


func _reset_game_speed() -> void:
	if _game_speed != 1 or _expansion_slow_active or absf(Engine.time_scale - 1.0) > 0.0001:
		Engine.time_scale = 1.0
	_game_speed = 1
	_expansion_slow_active = false


func add_score(points: int) -> void:
	if points <= 0:
		return
	score += points
	if score > best_score:
		best_score = score
