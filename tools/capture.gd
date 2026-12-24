extends SceneTree
## QA helper: runs the real combat scene (not the editor) and saves timed viewport grabs.
## Usage: godot --path . --script res://tools/capture.gd -- <output_dir>

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/abyss_ballade_shots"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run()


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("CAPTURE_FAILED ", tag)
		return
	var path := _out_dir.path_join(tag + ".png")
	var err := img.save_png(path)
	print("CAPTURE ", path, " err=", err, " size=", img.get_width(), "x", img.get_height())


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	var scene = packed.instantiate()
	root.add_child(scene)
	current_scene = scene
	await process_frame
	await process_frame
	var marks := [0.45, 1.6, 3.4, 6.2, 9.5]
	var start_ms := Time.get_ticks_msec()
	for t in marks:
		var wait_ms: int = int(t * 1000.0) - (Time.get_ticks_msec() - start_ms)
		if wait_ms > 0:
			await create_timer(float(wait_ms) / 1000.0).timeout
		await _snap("t%04d" % int(t * 10.0))
	quit()
