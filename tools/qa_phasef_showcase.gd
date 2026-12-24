extends SceneTree
## Phase F rendered QA: mixed S/M/ranged/L/XL formation on the Stage 1 7-column grid, the two
## mini-bosses on the Stage 2 8-column grid, and GRAVEMAW on the Stage 3 9-column grid.
## Windowed only:
##   godot --path . --fixed-fps 30 --resolution 1280x720 --script res://tools/qa_phasef_showcase.gd -- --out=<dir>

const Data = preload("res://scripts/combat/combat_data.gd")
const GridLayout = preload("res://scripts/combat/grid_layout.gd")
const OverlayScript = preload("res://tools/qa_phasef_grid_overlay.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/phasef_qa"
var _scene
var _combat
var _player
var _sd
var _sm
var _hud
var _overlay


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
		print("PHASEF_SNAP_FAIL ", tag)
		return
	var path: String = _out_dir.path_join(tag + ".png")
	var err: int = img.save_png(path)
	print("PHASEF_SNAP ", tag, " err=", err, " lane_half=", "%.2f" % float(_combat.lane_half_width), " cols=", GridLayout.cols_for_lane(float(_combat.lane_half_width)), " enemies=", _combat.enemies.size())


func _clear_field() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null
	_combat.ball_pool.enabled = false
	_combat.ball_pool.clear_active()
	_combat.drop_manager.clear()
	_sm.purge_obstacles(false)
	_sd._clear_formation_queue()


func _cell_x(col_start: int, fw: int) -> float:
	return GridLayout.block_center(float(_combat.lane_half_width), col_start, fw)


func _cell_z(anchor: float, row_start: int, fh: int) -> float:
	return anchor - (float(row_start) + float(fh - 1) * 0.5) * float(Data.TILE_WIDTH)


func _spawn_at(kind: String, col_start: int, row_start: int, anchor: float, opts: Dictionary = {}) -> Node3D:
	var fp: Vector2i = GridLayout.reserved_cells(kind)
	var o: Dictionary = opts.duplicate()
	if not o.has("with_fx"):
		o["with_fx"] = false
	var e = _combat._spawn_enemy(kind, _cell_x(col_start, fp.x), _cell_z(anchor, row_start, fp.y), o)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e._spawn_pulse = 0.0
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
	_hud = _combat.hud
	_combat.events.allow_random_crits = false
	_combat.set_layout_mode("scroll")
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.debug_invincible = true
	_player.debug_invincible = true
	_sd.set_director_paused(true)

	var layer := CanvasLayer.new()
	layer.layer = 9
	_scene.add_child(layer)
	_overlay = OverlayScript.new()
	_overlay.combat = _combat
	_overlay.position = Vector2.ZERO
	_overlay.size = Vector2(1280, 720)
	layer.add_child(_overlay)

	# Let the opening banner fade while the director is paused.
	await _frames(80)

	# ---- 01: Stage 1, 7 columns, mixed S / M / ranged / XL + elite row with L / splitter.
	_clear_field()
	var anchor1: float = -1.6
	_overlay.anchor_z = anchor1
	_overlay.grid_rows = 5
	_overlay.title_text = "PHASE F QA 01  ·  Stage 1 mixed formation on the 7-column tile grid"
	_overlay.note_text = "Row 0: 4 elites + BRUTE 2x1      Row 3: SKITTER, MIRELING, THORNCAST, SPOREVENT 3x1, SPORELING"
	# Near row (row 0): elite escorts / L / splitter / S
	_spawn_at("skitter", 0, 0, anchor1, {"elite": true, "elite_affix": "frenzied"})
	_spawn_at("thorncast", 1, 0, anchor1, {"elite": true, "elite_affix": "warded"})
	_spawn_at("brute", 2, 0, anchor1)
	_spawn_at("gloamjelly", 4, 0, anchor1, {"elite": true, "elite_affix": "frenzied"})
	_spawn_at("motejelly", 6, 0, anchor1, {"elite": true, "elite_affix": "warded"})
	# Far row (row 3): S / M / ranged / XL / S
	_spawn_at("skitter", 0, 3, anchor1)
	_spawn_at("mireling", 1, 3, anchor1)
	_spawn_at("thorncast", 2, 3, anchor1)
	_spawn_at("sporevent", 3, 3, anchor1)
	_spawn_at("sporeling", 6, 3, anchor1)
	await _frames(10)
	await _snap("01_mixed_formation_grid_7cols")

	# ---- 02: Stage 2, 8 columns, BOG TYRANT 3x2 + THORN ORACLE 4x2 (one empty gap column).
	_sd.set_director_paused(false)
	_sd.debug_force_segment(1, true)
	await _frames(12)
	_sd.set_director_paused(true)
	await _frames(76)
	_clear_field()
	var anchor2: float = -4.6
	_overlay.anchor_z = anchor2
	_overlay.grid_rows = 4
	_overlay.title_text = "PHASE F QA 02  ·  Stage 2 mini-bosses on the 8-column tile grid"
	_overlay.note_text = "BOG TYRANT 3x2 (cols 0-2, rows 0-1) + THORN ORACLE 4x2 (cols 4-7, rows 0-1); column 3 is left empty."
	_spawn_at("bog_tyrant", 0, 0, anchor2, {"custom_def": Data.miniboss_def("bog_tyrant"), "stage_boss": true})
	_spawn_at("thorn_oracle", 4, 0, anchor2, {"custom_def": Data.miniboss_def("thorn_oracle"), "stage_boss": true})
	await _frames(10)
	await _snap("02_minibosses_grid_8cols")

	# ---- 03: Stage 3, 9 columns, GRAVEMAW 6x3 (cols 1-6, rows 0-2).
	_sd.set_director_paused(false)
	_sd.debug_force_segment(2, true)
	await _frames(12)
	_sd.set_director_paused(true)
	await _frames(76)
	_clear_field()
	var anchor3: float = -4.2
	_overlay.anchor_z = anchor3
	_overlay.grid_rows = 4
	_overlay.title_text = "PHASE F QA 03  ·  Stage 3 final boss on the 9-column tile grid"
	_overlay.note_text = "GRAVEMAW 6x3 (cols 1-6, rows 0-2) snapped to the footprint-aligned block centre; 9 columns total."
	_spawn_at("gravemaw", 1, 0, anchor3, {"stage_boss": true})
	await _frames(10)
	await _snap("03_gravemaw_grid_9cols")

	print("PHASEF_SHOWCASE_DONE out=", _out_dir)
	quit(0)
