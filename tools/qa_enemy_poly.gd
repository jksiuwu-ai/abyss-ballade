extends SceneTree
## Rendered QA for the pure-Polygon2D enemy visual (EnemyPolyVisual):
## states (idle / moving / windup / hit flash) for mireling + palette variants for every enemy kind.
## Usage: godot --path . --resolution 1280x720 --script res://tools/qa_enemy_poly.gd -- <out_dir>

const Poly = preload("res://scripts/combat/enemy_poly_visual.gd")
const Data = preload("res://scripts/combat/combat_data.gd")
const KINDS := ["mireling", "skitter", "brute", "thorncast", "gloamjelly", "motejelly", "sporevent", "sporeling", "gravemaw"]

var _out: String = "C:/Users/user/abyss-ballade/docs/renders/demon_girl/enemy_poly"
var _vp: SubViewport
var _vis
var _captured: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_run()


func _snap(tag: String) -> void:
	await process_frame
	await process_frame
	var img: Image = _vp.get_texture().get_image()
	var path: String = _out.path_join(tag + ".png")
	img.save_png(path)
	_captured.append(path)
	print("CAPTURE ", path)


func _make_visual(kind: String, boss_color_override: Color = Color(0, 0, 0, 0)) -> Node2D:
	if _vis != null and is_instance_valid(_vis):
		_vis.queue_free()
		await process_frame
	var d = Data.enemy(kind)
	var body: Color = d.color if d != null else Color("#62e36b")
	var bar: Color = d.bar_color if d != null else Color("#7dff8a")
	var acc: Color = d.accent_color if d != null else Color("#ffe35a")
	var base: Color = d.base_color if d != null else Color("#9B6CFF")
	if boss_color_override.a > 0.0:
		acc = boss_color_override
	var v = Poly.new()
	v.name = "Vis"
	_vp.add_child(v)
	v.build({"body_color": body, "bar_color": bar, "accent_color": acc, "base_color": base, "kind": kind}, 1.0)
	_vis = v
	return v


func _run() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(512, 512)
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	await _make_visual("mireling")
	# states for mireling
	var shots := [
		["01_mireling_idle", 0.42, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
		["02_mireling_moving", 0.17, 1.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0],
		["03_mireling_windup", 0.30, 0.0, 1.0, 0.8, 0.0, 0.0, 1.0, 0.0],
		["04_mireling_hit_flash", 0.62, 0.0, 1.0, 0.0, 0.0, 1.0, 1.0, 0.9],
		["05_mireling_lunge", 0.52, 1.0, 1.0, 0.0, 1.0, 0.0, 1.0, 0.0],
	]
	for s in shots:
		_vis.reset_state()
		_vis.update_anim(float(s[1]), float(s[2]), float(s[3]), float(s[4]), float(s[5]), float(s[6]), float(s[7]), false)
		_vis.set_flash(float(s[8]))
		await _snap(str(s[0]))
	# palette variants for all kinds
	await _make_visual("mireling")
	for k in KINDS:
		await _make_visual(str(k))
		_vis.reset_state()
		_vis.update_anim(0.42, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, false)
		await _snap("kind_%s" % str(k))
	print("ENEMY_POLY_QA_DONE captured=%d" % _captured.size())
	quit(0)
