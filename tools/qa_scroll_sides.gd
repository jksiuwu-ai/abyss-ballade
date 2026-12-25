extends SceneTree
## QA capture for the enriched scroll-mode side scenery.
## Usage: godot --path . --fixed-fps 30 --resolution 1280x720 --script res://tools/qa_scroll_sides.gd -- --out=<dir>

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/arena_sides"
var _baseline: bool = false
var _scene
var _combat
var _player
var _sd
var _arena
var _hud


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_dir = a.substr(6)
		elif a == "--baseline":
			_baseline = true
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run()

	# Baseline mode hides only the newly added scroll-side scenery for an exact geometry A/B.


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png(_out_dir.path_join(tag + ".png"))
	print("SCROLL_SIDES_SNAP ", tag)


func _hide_new_side_decor() -> void:
	var prefixes: Array = ["SideBatch_", "SideCrystal", "SideBannerPivot", "SideLanternPivot", "Colossus", "Spine", "Keystone", "Altar", "Obelisk", "Skull", "Bell", "TowerRune", "FloorInlays", "CliffFacade", "CurbBalustrade", "CurbKit", "HeroAuraGlow", "HeroGlowLight"]
	for tile in _arena._scroll_tiles:
		for ch in tile.find_children("*", "", true, false):
			var nm: String = str(ch.name)
			for px in prefixes:
				if nm.begins_with(str(px)):
					ch.visible = false
					break
		for ch in tile.get_children():
			if str(ch.name) == "ScrollBanner":
				ch.visible = false
	for far in _arena._scroll_far_tiles:
		far.visible = false
	for d in _arena._scroll_dust_nodes:
		d.visible = false


func _clear_enemies() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(2)
	_combat = _scene
	_player = _combat.player
	_sd = _combat.stage_director
	_arena = _combat.arena
	_hud = _combat.hud
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_sd.set_director_paused(true)
	_clear_enemies()
	if _combat.ball_pool != null:
		_combat.ball_pool.enabled = false
	_hud._banner = {}
	_player.position = Vector3(0.0, 0.0, 4.3)
	await _frames(5)
	if _baseline:
		_hide_new_side_decor()
		await _frames(2)
	_hud.visible = false
	for k in 6:
		if k > 0:
			_arena.advance_scroll(-9.2, 0.0)
			_clear_enemies()
			await _frames(3)
		await _snap("%02d_scroll_side_variant" % k)
	# Wider stages reveal more flank content (same tile pool, arena x-scale only).
	_hud.visible = true
	_sd.debug_force_segment(1, true)
	_combat.set_layout_mode("scroll")
	_sd.set_director_paused(true)
	_clear_enemies()
	_hud._banner = {}
	await _frames(20)
	await _snap("06_scroll_stage2_wider")
	_sd.debug_force_segment(2, true)
	_combat.set_layout_mode("scroll")
	_sd.set_director_paused(true)
	_clear_enemies()
	_hud._banner = {}
	await _frames(28)
	await _snap("07_scroll_stage3_widest")
	_combat.queue_free()
	await _frames(1)
	quit(0)
