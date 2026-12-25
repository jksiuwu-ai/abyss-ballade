extends SceneTree
## Bake Rigby2D 5-direction animations into per-frame PNG sequences for the Web flipbook player.
## Renders each view (RigbySkeleton2D, playing=false, advance(t)) inside a 512x512 transparent
## SubViewport placed exactly like VesperRigby25D (feet centre at (256,492), content height 448).
## Usage: godot --path . --resolution 1280x720 --script res://tools/bake_rigby25d_frames.gd -- <out_dir>

const MANIFEST := "res://assets/characters/demon_girl/rigby25d/rigby25d_manifest.json"
const VIEWS := ["aim_m72", "aim_m48", "aim_0", "aim_p48", "aim_p72"]
const CLIPS := [["idle", 10, true], ["run", 10, true], ["cast", 10, false], ["hit", 6, false]]
const DUR := {"idle": 2.0, "run": 0.6, "cast": 0.6, "hit": 0.35}
const TARGET_H := 448.0
const FEET_Y := 492.0
const CENTER_X := 256.0

var _out := "C:/Users/user/abyss-ballade/build/rigby25d/bake_frames"
var _manifest: Dictionary = {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_run()


func _run() -> void:
	_manifest = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var holder := Node2D.new()
	holder.position = Vector2(CENTER_X, FEET_Y)
	vp.add_child(holder)
	var total := 0
	for vid in VIEWS:
		var meta: Dictionary = _manifest["views"][vid]
		var rig = ClassDB.instantiate("RigbySkeleton2D")
		rig.name = "Rig_" + vid
		rig.set("skeleton_file", meta["skeleton_file"])
		rig.set("atlas_file", meta["atlas_file"])
		rig.set("playing", false)
		holder.add_child(rig)
		var body_h: float = float(meta["body_height_px"])
		var feet_cx: float = float(meta["feet_center_x_px"])
		var sole_y: float = float(meta["sole_y_px"])
		var sc: float = TARGET_H / body_h
		rig.set("scale", Vector2(sc, sc))
		rig.set("position", Vector2(-(feet_cx - 512.0) * sc, (1024.0 - sole_y) * sc))
		await process_frame
		await process_frame
		var dir_out: String = _out.path_join(vid)
		DirAccess.make_dir_recursive_absolute(dir_out)
		for c in CLIPS:
			var clip: String = c[0]
			var count: int = c[1]
			var dur: float = float(DUR[clip])
			for i in count:
				var t: float = dur * float(i) / float(count)
				rig.call("stop")
				rig.call("play", clip, false, 0.0)
				rig.call("advance", t)
				await process_frame
				await process_frame
				var img: Image = vp.get_texture().get_image()
				img.save_png(dir_out.path_join("%s_%02d.png" % [clip, i]))
				total += 1
			print("BAKED ", vid, " ", clip, " x", count)
		rig.queue_free()
		await process_frame
	print("BAKE_DONE frames=%d out=%s" % [total, _out])
	quit(0)
