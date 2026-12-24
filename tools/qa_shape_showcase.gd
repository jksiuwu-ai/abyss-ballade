extends SceneTree
## Rendered lineup of every geometric monster shape (regulars + both mini-bosses + final boss)
## plus a cursor-icon export strip for visual QA.
## Windowed: godot --path . --fixed-fps 30 --resolution 1280x720 --script res://tools/qa_shape_showcase.gd -- --out=<dir>

const Data = preload("res://scripts/combat/combat_data.gd")
const CursorIcons = preload("res://scripts/combat/cursor_icons.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/scroll_ab/p5/shape_showcase"
var _scene
var _combat
var _player
var _sd
var _sm


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("SHAPE_SNAP_FAIL ", tag)
		return
	var path: String = _out_dir.path_join(tag + ".png")
	var err: int = img.save_png(path)
	print("SHAPE_SNAP ", tag, " err=", err, " state=", str(_sd.state), " foes=", _combat.get_living_enemy_count())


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
	_sd._clear_formation_queue()


func _quiet_spawns() -> void:
	_sd.set_director_paused(true)
	_sd._scroll_spawn_dist_timer = 9999.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 0.0


func _spawn_frozen(kind: String, x: float, z: float, custom_def: Dictionary = {}):
	var opts: Dictionary = {"with_fx": false, "director_spawn": false}
	if not custom_def.is_empty():
		opts["custom_def"] = custom_def.duplicate(true)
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
	e._update_visual(0.0, 0.0, 0.0, true)
	return e


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_player = _combat.player
	_sd = _combat.stage_director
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

	# 01: every regular monster silhouette, lined up on the base lane.
	var back_row: Array = [
		["mireling", -5.15, -7.0],
		["sporeling", -3.65, -6.6],
		["skitter", -2.05, -6.9],
		["thorncast", -0.25, -6.7],
		["gloamjelly", 1.55, -6.9],
		["sporevent", 3.35, -6.8],
		["brute", 5.15, -6.7],
	]
	for row in back_row:
		_spawn_frozen(str(row[0]), float(row[1]), float(row[2]))
	_spawn_frozen("motejelly", -1.0, -2.4)
	_spawn_frozen("sporeling", 1.0, -2.4)
	await _frames(8)
	await _snap("01_regular_shapes_lineup")

	# 02: BOG TYRANT (boss square)
	_clear_field()
	_spawn_frozen("bog_tyrant", 0.0, -4.6, Data.miniboss_def("bog_tyrant"))
	await _frames(6)
	await _snap("02_bog_tyrant_square_boss")

	# 03: THORN ORACLE (boss diamond)
	_clear_field()
	_spawn_frozen("thorn_oracle", 0.0, -4.6, Data.miniboss_def("thorn_oracle"))
	await _frames(6)
	await _snap("03_thorn_oracle_diamond_boss")

	# 04: GRAVEMAW (octagon final boss)
	_clear_field()
	_spawn_frozen("gravemaw", 0.0, -4.3)
	await _frames(6)
	await _snap("04_gravemaw_octagon_boss")

	# Export cursor textures at 8x for inspection in an external contact sheet.
	for icon in [["arrow", CursorIcons.arrow_texture()], ["hand", CursorIcons.hand_texture()], ["reticle", CursorIcons.reticle_texture()]]:
		var tex: ImageTexture = icon[1]
		if tex != null:
			var im: Image = tex.get_image()
			if im != null:
				im.resize(256, 256, Image.INTERPOLATE_NEAREST)
				var cpath: String = _out_dir.path_join("cursor_%s_x8.png" % str(icon[0]))
				im.save_png(cpath)

	print("SHAPE_SHOWCASE_DONE out=", _out_dir)
	quit(0)
