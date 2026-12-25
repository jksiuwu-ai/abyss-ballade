extends SceneTree
## Rendered QA for the VESPER 2.5D rig (VesperRig25D): 5 aim directions + lean / run / cast / hit.
## Renders the rig inside a 512x512 transparent SubViewport and saves RGBA PNGs.
## Usage: godot --headless --path . --script res://tools/qa_rig25d.gd -- <output_dir>

const Rig = preload("res://scripts/combat/rig25d/vesper_rig25d.gd")

var _out_dir: String = "C:/Users/user/abyss-ballade/docs/renders/demon_girl/rig25d/qa"
var _viewport: SubViewport
var _rig
var _captured: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run()


func _snap(tag: String) -> void:
	await process_frame
	await process_frame
	var img: Image = _viewport.get_texture().get_image()
	var path: String = _out_dir.path_join(tag + ".png")
	var err: int = img.save_png(path)
	if err == OK:
		_captured.append(path)
	print("CAPTURE ", path, " err=", err, " size=", img.get_width(), "x", img.get_height())


func _run() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "Rig25DQAViewport"
	_viewport.size = Vector2i(512, 512)
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_rig = Rig.new()
	_rig.name = "VesperRig25D"
	_viewport.add_child(_rig)
	await process_frame
	await process_frame
	if not _rig.rig_ready:
		push_error("QA_RIG25D: rig not ready")
		quit(1)
		return

	# 1) five aim directions at idle
	var dirs := [[-72.0, "aim_m72"], [-48.0, "aim_m48"], [0.0, "aim_0"], [48.0, "aim_p48"], [72.0, "aim_p72"]]
	for i in dirs.size():
		_rig.reset_state()
		_rig.set_aim_deg(dirs[i][0])
		await create_timer(0.35).timeout
		await _snap("%02d_idle_%s" % [i + 1, dirs[i][1]])

	# 2) residual lean: aim_0 with +24 deg residual (clamped to +12 lean) and aim_m48 with aim -30
	_rig.reset_state()
	_rig.set_aim_deg(24.0)
	await create_timer(0.40).timeout
	await _snap("06_lean_aim_0_residual24")

	_rig.reset_state()
	_rig.set_aim_deg(-30.0)
	await create_timer(0.40).timeout
	await _snap("07_lean_aim_m48_aim-30")

	# 3) run pose (bounce phase)
	_rig.reset_state()
	_rig.set_motion(true, 1.0)
	await create_timer(0.13).timeout
	await _snap("08_run_aim_0")
	_rig.set_motion(false, 0.0)

	# 4) cast (mid-cast orb boost + hop)
	_rig.reset_state()
	await create_timer(0.1).timeout
	_rig.force_animation("cast")
	await create_timer(0.26).timeout
	await _snap("09_cast_aim_0")
	await create_timer(0.5).timeout

	# 5) hit (flash + shake)
	_rig.reset_state()
	await create_timer(0.1).timeout
	_rig.force_animation("hit")
	await create_timer(0.05).timeout
	await _snap("10_hit_aim_0")

	# 6) hit on a 3/4 view
	_rig.reset_state()
	_rig.set_aim_deg(48.0)
	await create_timer(0.2).timeout
	_rig.force_animation("hit")
	await create_timer(0.05).timeout
	await _snap("11_hit_aim_p48")

	print("RIG25D_QA_DONE captured=%d" % _captured.size())
	quit(0)
