extends SceneTree
## Windowed QA renders for the enemy polygon bases + 30% smaller player:
## - regular enemy lineup, mini-bosses, final boss in the live arena
## - aim preview dotted line bouncing off an enemy base facet
## - player next to enemies after the size reduction
## - top-down orthographic sheet of every base polygon (front = +Z = bottom of each cell)
## Usage: godot --path . --resolution 1280x720 --script res://tools/qa_enemy_base.gd -- <out_dir>

const Data = preload("res://scripts/combat/combat_data.gd")
const HitShape = preload("res://scripts/combat/hit_shape.gd")
const EnemyDefinition = preload("res://scripts/combat/enemy_definition.gd")
const EnemyBaseVisual = preload("res://scripts/combat/enemy_base_visual.gd")

const KINDS := [
	"mireling", "skitter", "brute", "thorncast", "gloamjelly", "motejelly",
	"sporevent", "sporeling", "gravemaw", "bog_tyrant", "thorn_oracle",
]
var _out: String = "C:/Users/user/abyss-ballade/docs/renders/demon_girl/enemy_base"
var _scene
var _combat
var _player
var _hud
var _sm
var _captured: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _snap(tag: String) -> void:
	_hud._banner = {}
	await _frames(3)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path: String = _out.path_join(tag + ".png")
	img.save_png(path)
	_captured.append(path)
	print("CAPTURE ", path)


func _clear_field() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null
	_combat.ball_pool.enabled = false
	_combat.ball_pool.clear_active()
	_combat.drop_manager.clear()
	_combat.projectiles.clear()
	_sm.purge_obstacles(false)
	_combat.stage_director._clear_formation_queue()
	if _player != null:
		_player.aim_preview_points = PackedVector2Array()


func _spawn_frozen(kind: String, x: float, z: float, extra: Dictionary = {}):
	var opts: Dictionary = {"with_fx": false, "director_spawn": false}
	for k in extra.keys():
		opts[k] = extra[k]
	if kind == "bog_tyrant" or kind == "thorn_oracle":
		opts["custom_def"] = Data.miniboss_def(kind)
		opts["stage_boss"] = true
	var e = _combat._spawn_enemy(kind, x, z, opts)
	if e == null or not is_instance_valid(e):
		return null
	e.set_process(false)
	e.position = Vector3(x, 0.0, z)
	e._spawn_t = e._spawn_dur
	e._spawn_pulse = 0.0
	e.windup_left = 0.0
	e.hit_flash_left = 0.0
	e._hit_punch = 0.0
	if e._ring != null:
		e._ring.visible = false
	e._update_visual(0.0, 0.0, 1.0, true)
	return e


func _quiet_spawns() -> void:
	_combat.stage_director.set_director_paused(true)
	_combat.stage_director._scroll_spawn_dist_timer = 9999.0
	_combat.stage_director._scroll_formation_timer = 9999.0
	_combat.stage_director.spawn_budget = 0.0


func _spawn_base_visual(kind: String, x: float, z: float) -> Node3D:
	var d: EnemyDefinition = EnemyDefinition.from_dict(Data.miniboss_def(kind)) if (kind == "bog_tyrant" or kind == "thorn_oracle") else Data.enemy(kind)
	var poly: PackedVector2Array = HitShape.local_polygon(d.base_shape, d.base_size)
	var vis = EnemyBaseVisual.new()
	vis.build(poly, d.accent_color, d.base_color)
	vis.position = Vector3(x, 0.0, z)
	vis.update_visual(0.55, 0.0, 0.0, 1.0)
	return vis


func _render_topdown() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1700, 1150)
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#211a30")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.65)
	env.ambient_light_energy = 1.0
	we.environment = env
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 15.2
	cam.position = Vector3(0.0, 12.0, 0.0)
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	cam.current = true
	vp.add_child(cam)
	# 4 x 3 grid, top row = z -4.5 (back), front (+Z) faces the bottom of each cell.
	var cells := [
		["mireling", -8.25, -4.5], ["skitter", -2.75, -4.5], ["brute", 2.75, -4.5], ["thorncast", 8.25, -4.5],
		["gloamjelly", -8.25, 0.0], ["motejelly", -2.75, 0.0], ["sporevent", 2.75, 0.0], ["sporeling", 8.25, 0.0],
		["gravemaw", -8.25, 4.5], ["bog_tyrant", -2.75, 4.5], ["thorn_oracle", 2.75, 4.5],
	]
	for cell in cells:
		var vis = _spawn_base_visual(str(cell[0]), float(cell[1]), float(cell[2]))
		vp.add_child(vis)
	await _frames(4)
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	var path: String = _out.path_join("07_base_shapes_topdown.png")
	img.save_png(path)
	_captured.append(path)
	print("CAPTURE ", path)
	print("TOPDOWN_GRID row0: mireling pentagon | skitter triangle | brute octagon | thorncast diamond")
	print("TOPDOWN_GRID row1: gloamjelly heptagon | motejelly trapezoid | sporevent nonagon | sporeling hexagon")
	print("TOPDOWN_GRID row2: gravemaw decagon | bog_tyrant rect | thorn_oracle kite")
	vp.queue_free()
	await _frames(2)


## One clean 420x320 render per base polygon (used by the annotated contact sheet builder).
func _render_base_cells() -> void:
	for k in KINDS:
		var kind: String = str(k)
		var d: EnemyDefinition = EnemyDefinition.from_dict(Data.miniboss_def(kind)) if (kind == "bog_tyrant" or kind == "thorn_oracle") else Data.enemy(kind)
		var vp := SubViewport.new()
		vp.size = Vector2i(420, 320)
		vp.own_world_3d = true
		vp.transparent_bg = false
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.msaa_3d = Viewport.MSAA_4X
		root.add_child(vp)
		var we := WorldEnvironment.new()
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("#211a30")
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.55, 0.55, 0.65)
		env.ambient_light_energy = 1.0
		we.environment = env
		vp.add_child(we)
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		var fit_h: float = maxf(d.base_size.y, d.base_size.x * 320.0 / 420.0)
		cam.size = fit_h * 1.28 + 0.15
		cam.position = Vector3(0.0, 12.0, 0.0)
		cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		cam.current = true
		vp.add_child(cam)
		var vis = _spawn_base_visual(kind, 0.0, 0.0)
		vp.add_child(vis)
		await _frames(2)
		await RenderingServer.frame_post_draw
		var img: Image = vp.get_texture().get_image()
		img.save_png(_out.path_join("cell_%s.png" % kind))
		vp.queue_free()
		await _frames(1)
	_captured.append(_out.path_join("cell_*.png"))


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(4)
	_combat = _scene
	_player = _combat.player
	_hud = _combat.hud
	_sm = _combat.scroll_manager
	_combat.events.allow_random_crits = false
	_combat.set_layout_mode("scroll")
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.debug_invincible = true
	_player.debug_invincible = true
	await _frames(75)
	_quiet_spawns()
	_clear_field()
	_sm.tick(0.5)
	_sm.segment_distance = 0.0
	_player.set_process(false)
	_player.position = Vector3(0.0, 0.0, 2.8)
	_player.aim_dir = Vector2(0.0, -1.0)
	_player._update_aim(0.016)
	_hud.queue_redraw()

	# 01: regular enemies lineup (all 9 non-boss kinds)
	var regulars := [
		["mireling", -4.8, -8.0], ["skitter", -3.4, -8.1], ["sporeling", -2.3, -7.9], ["thorncast", -0.9, -8.0],
		["gloamjelly", 1.5, -8.1], ["brute", 4.9, -8.0],
		["motejelly", -4.3, -5.4], ["sporevent", 0.6, -5.3],
	]
	for rec in regulars:
		_spawn_frozen(str(rec[0]), float(rec[1]), float(rec[2]))
	await _snap("01_regular_lineup")

	# 02: BOG TYRANT mini-boss (rect base)
	_clear_field()
	_spawn_frozen("bog_tyrant", 0.0, -6.0, Data.miniboss_def("bog_tyrant"))
	await _snap("02_bog_tyrant_rect_base")

	# 03: THORN ORACLE mini-boss (kite base)
	_clear_field()
	_spawn_frozen("thorn_oracle", 0.0, -6.0, Data.miniboss_def("thorn_oracle"))
	await _snap("03_thorn_oracle_kite_base")

	# 04: GRAVEMAW final boss (decagon base)
	_clear_field()
	_spawn_frozen("gravemaw", 0.0, -6.4)
	await _snap("04_gravemaw_decagon_base")

	# 05: aim preview dotted line reflecting off a diagonal brute base facet
	_clear_field()
	var brute = _spawn_frozen("brute", 0.0, -5.8)
	_player.position = Vector3(0.0, 0.0, 0.3)
	var bpoly: PackedVector2Array = brute.base_polygon_local
	var bnorm: PackedVector2Array = HitShape.edge_normals(bpoly)
	var bi: int = 0
	var best_sc: float = -2.0
	for i in bnorm.size():
		var sc: float = bnorm[i].dot(Vector2(0.65, 0.65))
		if sc > best_sc:
			best_sc = sc
			bi = i
	var ba: Vector2 = bpoly[bi]
	var bb: Vector2 = bpoly[(bi + 1) % bpoly.size()]
	var bmid: Vector2 = (ba + bb) * 0.5
	var aim_point: Vector2 = Vector2(0.0, -5.8) + bmid
	var aim_vec: Vector2 = (aim_point - Vector2(_player.position.x, _player.position.z)).normalized()
	_player.aim_dir = _player.clamp_aim_direction(aim_vec)
	var aim_origin: Vector2 = _player.get_aim_origin()
	_player.aim_preview_points = _combat.ball_pool.build_aim_preview(aim_origin, _player.aim_dir, float(Data.AIM_PREVIEW_RADIUS), int(Data.AIM_PREVIEW_BOUNCES))
	_player._update_facing(0.016)
	_hud.queue_redraw()
	await _frames(3)
	print("AIM_PREVIEW_POINTS ", _player.get_aim_preview_points())
	await _snap("05_aim_preview_base_bounce")

	# 06: smaller player (default Rigby2D 2.5D rig) next to enemies
	_clear_field()
	_spawn_frozen("mireling", -1.35, -2.8)
	_spawn_frozen("skitter", 0.95, -2.9)
	_spawn_frozen("brute", 0.0, -5.4)
	_player.position = Vector3(0.0, 0.0, 2.4)
	_player.aim_dir = Vector2(0.0, -1.0)
	_player.aim_preview_points = _combat.ball_pool.build_aim_preview(_player.get_aim_origin(), _player.aim_dir, float(Data.AIM_PREVIEW_RADIUS), int(Data.AIM_PREVIEW_BOUNCES))
	_player._update_facing(0.016)
	_hud.queue_redraw()
	await _snap("06_smaller_player_with_enemies")

	# 07: top-down sheet of all 11 base polygons + clean per-shape cells for the annotated sheet
	await _render_topdown()
	await _render_base_cells()

	print("ENEMY_BASE_QA_DONE captured=%d" % _captured.size())
	quit(0)
