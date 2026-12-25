extends SceneTree
## Windowed QA for the redesigned level-up draft overlay.
##   godot --path . --resolution 1280x720 --fixed-fps 30 --script res://tools/qa_draft_ui.gd -- <out_dir>

const Data = preload("res://scripts/combat/combat_data.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/draft_ui_qa"
var _scene
var _combat
var _hud
var _um


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path: String = _out_dir.path_join(tag + ".png")
	var err: int = img.save_png(path)
	print("DRAFT_QA_SNAP ", tag, " err=", err, " focus=", int(_hud._draft_focus_index), " banish=", bool(_hud._banish_mode), " gold=", int(_um.gold))


func _park_mouse() -> void:
	Input.warp_mouse(Vector2(1258.0, 700.0))
	await _frames(2)


func _open_manual(options: Array, focus: int = 0) -> void:
	_um.draft_options = options
	_um.draft_active = true
	_um.pending_level_ups = 1
	_hud.on_draft_opened()
	_hud._draft_arm_now_for_test()
	_hud._draft_focus_index = clampi(focus, 0, maxi(0, options.size() - 1))
	paused = true
	await _frames(3)


func _fill_loadout(specials: Array = ["serrated", "ember", "frost", "bomb"], slevels: Array = [2, 1, 3, 1], passives: Array = ["rapid_trigger", "magnet_core", "plating", "vitality"], plevels: Array = [2, 1, 2, 1]) -> void:
	var pool = _combat.ball_pool
	for i in pool.special_slots.size():
		pool.special_slots[i].instance = BallInstance.new(_combat.next_uid(), Data.ball(str(specials[i])), int(slevels[i]))
		pool.special_slots[i].state = "ready"
	for i in _um.passive_slots.size():
		_um.passive_slots[i] = PassiveInstance.new(_combat.next_uid(), Data.passive(str(passives[i])), int(plevels[i]))


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_hud = _combat.hud
	_um = _combat.upgrade_manager
	_combat.set_process(false)
	_combat.player.set_process(false)
	_combat.events.allow_random_crits = false
	_combat.set_layout_mode("scroll")
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.set_process(false)
	_combat.player.set_process(false)
	_combat.stage_director.set_director_paused(true)
	await _park_mouse()

	# 01 Fresh run: one starter ball, empty relic slots, all-new choices.
	_um.level = 2
	_um.gold = 0
	await _open_manual([
		_um._make_ball_card("new", Data.ball("venom"), 1, -1),
		_um._make_passive_card("new", Data.passive("swift_boots"), 1, -1),
		_um._make_ball_card("upgrade", Data.ball("serrated"), 2, 0),
	])
	await _snap("01_fresh_draft_new")

	# 02 Mid-run loadout + focus on the middle upgrade card.
	_hud._draft_action_skip()
	paused = false
	_um.draft_active = false
	_um.passive_slots = [null, null, null, null]
	_um.level = 5
	_um.gold = 72
	_fill_loadout()
	await _open_manual([
		_um._make_ball_card("upgrade", Data.ball("serrated"), 3, 0),
		_um._make_passive_card("upgrade", Data.passive("plating"), 3, 2),
		_um._make_ball_card("new", Data.ball("brood"), 1, -1),
	], 1)
	await _snap("02_filled_focus_plating")

	# 03 Hover over the new brood ball card; the real mouse hover drives focus/detail.
	Input.warp_mouse(_hud._draft_card_rect(2).get_center())
	await _frames(3)
	await _snap("03_filled_hover_brood")

	# 04 Banish mode styling (hover back to card 1 first).
	Input.warp_mouse(_hud._draft_card_rect(0).get_center())
	await _frames(2)
	_hud._banish_mode = true
	await _frames(2)
	await _snap("04_banish_mode")

	# 05 No free rerolls and not enough gold: disabled reroll button.
	_hud._draft_action_toggle_banish()
	_um.rerolls_free_left = 0
	_um.rerolls_paid = 0
	_um.gold = 0
	await _frames(2)
	await _snap("05_reroll_disabled_no_gold")

	# 06 Paid reroll available (15 base + 15 paid step = 30).
	_um.gold = 45
	_um.rerolls_paid = 1
	await _frames(2)
	await _snap("06_reroll_paid_30")

	# 07 / 08 Icon coverage: remaining ball + relic emblems in the roster and cards.
	_hud.on_draft_closed()
	paused = false
	_um.draft_active = false
	_combat.start_run("wanderer")
	_combat.set_process(false)
	_combat.player.set_process(false)
	_combat.stage_director.set_director_paused(true)
	_fill_loadout(["spark", "heavy", "venom", "brood"], [1, 2, 3, 1], ["crit_lens", "launch_spring", "corpse_charge", "blast_powder"], [1, 2, 1, 3])
	_um.level = 6
	_um.gold = 99
	await _park_mouse()
	await _open_manual([
		_um._make_ball_card("new", Data.ball("frost"), 1, -1),
		_um._make_ball_card("new", Data.ball("bomb"), 1, -1),
		_um._make_passive_card("new", Data.passive("ricochet_rune"), 1, -1),
	])
	await _snap("07_icon_coverage_frost")
	_hud._draft_focus_index = 1
	await _frames(2)
	await _snap("08_icon_coverage_bomb")

	# 09 Alternate warden (RAPIDIST) gets a class crest when not VESPER.
	_hud.on_draft_closed()
	paused = false
	_um.draft_active = false
	_combat.start_run("rapidist")
	_combat.set_process(false)
	_combat.player.set_process(false)
	_combat.stage_director.set_director_paused(true)
	_um.passive_slots = [PassiveInstance.new(_combat.next_uid(), Data.passive("rapid_trigger"), 1), null, null, null]
	_um.level = 3
	_um.gold = 18
	await _park_mouse()
	await _open_manual([
		_um._make_ball_card("new", Data.ball("frost"), 1, -1),
		_um._make_passive_card("upgrade", Data.passive("rapid_trigger"), 2, 0),
		_um._make_ball_card("upgrade", Data.ball("ember"), 2, 0),
	])
	await _snap("09_rapidist_crest")

	print("DRAFT_QA_DONE out=", _out_dir)
	quit(0)
