extends SceneTree
## Bake per-kind enemy flipbook atlases for the Web export.
## For each of the 11 enemy identities: instantiate the live Polygon2D rig in a
## 256px SubViewport (same size/scale as the Web runtime path), step scripted
## animation states (idle/walk/windup/lunge/hit/spawn/death), capture frames
## into one atlas PNG + manifest JSON under assets/monsters/flipbook/, and
## write a contact sheet to docs/renders/flipbook_contact.png for QA.
## Usage (windowed — headless has no rendering): godot --path . --script res://tools/bake_enemy_flipbooks.gd

const Data = preload("res://scripts/combat/combat_data.gd")
const Rig25D = preload("res://scripts/combat/enemy_rig/enemy_rig.gd")
const EnemyDefinition = preload("res://scripts/combat/enemy_definition.gd")

const OUT_DIR := "res://assets/monsters/flipbook"
const CELL := 256
const COLS := 8
const ROWS := 6
const KINDS := [
	"mireling", "skitter", "brute", "thorncast", "gloamjelly", "motejelly",
	"sporevent", "sporeling", "gravemaw", "bog_tyrant", "thorn_oracle",
]
# [clip name, frame count, fps]
const CLIPS := [
	["idle", 10, 12.0],
	["walk", 10, 12.0],
	["windup", 5, 12.0],
	["lunge", 4, 12.0],
	["hit", 3, 12.0],
	["spawn", 8, 12.0],
	["death", 6, 12.0],
]
const HIT_VALUES := [1.0, 0.55, 0.25]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/renders"))
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _pose(visual, clip_name: String, i: int, count: int) -> void:
	var frac: float = float(i) / float(maxi(1, count - 1))
	match clip_name:
		"idle":
			visual.update_anim(float(i) / 12.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
		"walk":
			visual.update_anim(float(i) / 12.0, 1.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
		"windup":
			visual.update_anim(0.5, 0.15, 1.0, frac, 0.0, 0.0, 1.0, false)
		"lunge":
			visual.update_anim(0.65, 0.3, 1.1, 0.7, frac, 0.0, 1.0, false)
		"hit":
			visual.update_anim(0.4 + 0.08 * float(i), 0.1, 1.0, 0.15, 0.0, float(HIT_VALUES[mini(i, HIT_VALUES.size() - 1)]), 1.0, false)
		"spawn":
			visual.update_anim(float(i) / 12.0, 0.0, 1.0, 0.0, 0.0, 0.0, frac, false)
		"death":
			visual.update_anim(0.3 + float(i) / 12.0, 0.0, 1.0, 0.0, 0.0, 0.3, 1.0, true)


func _run() -> void:
	var contact: Array = []
	for kind in KINDS:
		var def = null
		var mb_dict: Dictionary = Data.miniboss_def(kind)
		if not mb_dict.is_empty():
			def = EnemyDefinition.from_dict(mb_dict)
		else:
			def = Data.enemy(kind)
		var resolved: Array = Rig25D.resolve_species(kind, str(def.model_id) if def != null else kind)
		var opts: Dictionary = {
			"body_color": def.color if def != null else Color("#62e36b"),
			"bar_color": def.bar_color if def != null else Color("#7dff8a"),
			"accent_color": def.accent_color if def != null else Color("#ffe35a"),
			"base_color": def.base_color if def != null else Color("#9B6CFF"),
			"kind": kind,
			"model_id": str(def.model_id) if def != null else kind,
			"size_class": str(def.size_class) if def != null else "",
			"is_boss": bool(def.boss) if def != null else false,
			"is_elite": false,
			"variant": str(resolved[2]),
		}
		var vp := SubViewport.new()
		vp.name = "BakeViewport"
		vp.size = Vector2i(CELL, CELL)
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.gui_disable_input = true
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var visual = resolved[0].new()
		visual.name = "BakeVisual"
		visual.scale = Vector2(0.5, 0.5)
		vp.add_child(visual)
		visual.build(opts, 0.5)
		await _frames(3)
		await RenderingServer.frame_post_draw
		var atlas := Image.create(COLS * CELL, ROWS * CELL, false, Image.FORMAT_RGBA8)
		var clips_meta: Dictionary = {}
		var idx: int = 0
		var contact_frames: Dictionary = {}
		for clip in CLIPS:
			var clip_name: String = str(clip[0])
			var count: int = int(clip[1])
			var fps: float = float(clip[2])
			clips_meta[clip_name] = {"start": idx, "count": count, "fps": fps}
			for i in count:
				_pose(visual, clip_name, i, count)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var img: Image = vp.get_texture().get_image()
				if img.is_empty():
					img = Image.create(CELL, CELL, false, Image.FORMAT_RGBA8)
				if img.get_size() != Vector2i(CELL, CELL):
					img.resize(CELL, CELL)
				var col: int = idx % COLS
				var row: int = idx / COLS
				atlas.blit_rect(img, Rect2i(0, 0, CELL, CELL), Vector2i(col * CELL, row * CELL))
				if (clip_name == "idle" and i == 0) or (clip_name == "walk" and i == 2) or (clip_name == "windup" and i == count - 1):
					contact_frames[clip_name] = img.duplicate()
				idx += 1
		var png_path: String = ProjectSettings.globalize_path(OUT_DIR + "/" + kind + ".png")
		var err: Error = atlas.save_png(png_path)
		var manifest: Dictionary = {"kind": kind, "cell": CELL, "cols": COLS, "rows": ROWS, "clips": clips_meta}
		var jf: FileAccess = FileAccess.open(OUT_DIR + "/" + kind + ".json", FileAccess.WRITE)
		if jf != null:
			jf.store_string(JSON.stringify(manifest, "\t"))
			jf.close()
		print("BAKED %s err=%d frames=%d png_bytes=%d" % [kind, err, idx, FileAccess.get_file_as_bytes(OUT_DIR + "/" + kind + ".png").size()])
		contact.append({"kind": kind, "frames": contact_frames})
		vp.queue_free()
		await _frames(2)
	_write_contact(contact)
	print("BAKE_DONE")
	quit()


func _write_contact(contact: Array) -> void:
	var cw: int = 128
	var sheet := Image.create(cw * 3, cw * contact.size(), false, Image.FORMAT_RGBA8)
	var r: int = 0
	for entry in contact:
		var frames: Dictionary = entry.get("frames", {})
		var c: int = 0
		for clip_name in ["idle", "walk", "windup"]:
			if frames.has(clip_name):
				var img: Image = frames[clip_name].duplicate()
				img.resize(cw, cw)
				sheet.blit_rect(img, Rect2i(0, 0, cw, cw), Vector2i(c * cw, r * cw))
			c += 1
		r += 1
	var path: String = ProjectSettings.globalize_path("res://docs/renders/flipbook_contact.png")
	sheet.save_png(path)
	print("CONTACT_SHEET %s" % path)
