extends SceneTree
## Windowed QA renders for the per-species enemy rigs (11 identities) + integrated base polygons.
## Usage: godot --path . --resolution 1280x720 --script res://tools/qa_enemy_rigs.gd -- <out_dir>

const Data = preload("res://scripts/combat/combat_data.gd")

const KINDS := [
	"mireling", "skitter", "brute", "thorncast", "gloamjelly", "motejelly", "sporevent", "sporeling", "gravemaw",
	"bog_tyrant", "thorn_oracle",
]
const BOSS_KINDS := ["bog_tyrant", "thorn_oracle", "gravemaw"]

var _out: String = "C:/Users/user/abyss-ballade/docs/renders/enemy_rigs"
var _scene
var _combat
var _player
var _hud
var _sd
var _sm
var _arena
var _qa_cam: Camera3D
var _game_cam: Camera3D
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
	await _frames(4)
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
	_sd._clear_formation_queue()


func _spawn_kind(kind: String, x: float, z: float, state: String = "idle"):
	var opts: Dictionary = {"with_fx": false, "director_spawn": false, "hp": 99999.0}
	if Data.MINIBOSS_DEFS.has(kind):
		opts["custom_def"] = Data.miniboss_def(kind)
	var e = _combat._spawn_enemy(kind, x, z, opts)
	if e == null:
		return null
	e.set_process(false)
	e.position = Vector3(x, 0.0, z)
	e._spawn_t = e._spawn_dur
	e._spawn_pulse = 0.0
	e.windup_left = 0.0
	e.hit_flash_left = 0.0
	e._hit_punch = 0.0
	e._lunge_left = 0.0
	if e._ring != null:
		e._ring.visible = false
	if state == "windup":
		e._anim_t = 0.6
		e.windup_total = 1.0
		e.windup_left = 0.72
		e._update_visual(0.0, 0.0, 1.0, true)
	elif state == "move":
		e._anim_t = 0.95
		e._update_visual(0.016, 1.0, 1.0, false)
	elif state == "hit":
		e._anim_t = 0.8
		e.hit_flash_left = 0.06
		e._hit_punch = 1.0
		e._update_visual(0.0, 0.0, 1.0, true)
	else:
		e._anim_t = 0.4
		e._update_visual(0.0, 0.0, 1.0, true)
	return e


func _frame_on(e, z: float) -> void:
	var hh: float = float(e._rig.tex_world_h)
	var target := Vector3(0.0, hh * 0.36, z)
	var cam_dist: float = hh * 1.65 + 2.6
	var elev: float = deg_to_rad(52.0)
	_qa_cam.position = target + Vector3(0.0, sin(elev), cos(elev)) * cam_dist
	_qa_cam.look_at(target, Vector3.UP)
	_qa_cam.current = true


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(4)
	_combat = _scene
	_player = _combat.player
	_hud = _combat.hud
	_sd = _combat.stage_director
	_sm = _combat.scroll_manager
	_arena = _combat.arena
	_combat.events.allow_random_crits = false
	_combat.set_layout_mode("fixed")
	_combat.start_run("wanderer")
	_combat.debug_invincible = true
	_player.debug_invincible = true
	await _frames(20)
	_sd.set_director_paused(true)
	_sd._scroll_spawn_dist_timer = 9999.0
	_sd._scroll_formation_timer = 9999.0
	_sd.spawn_budget = 0.0
	_clear_field()
	_hud.visible = false
	_player.visible = false
	_combat.atmosphere.debug_apply_time(0.0)
	_combat.get_node("HUD").get_node("Vignette").material.set_shader_parameter("depth", _combat.atmosphere.get_darkness())

	# Dedicated QA close-up camera (QA only; game camera framing untouched).
	_game_cam = root.get_viewport().get_camera_3d()
	_qa_cam = Camera3D.new()
	_qa_cam.name = "QaCam"
	_qa_cam.fov = 36.0
	_qa_cam.near = 0.1
	_qa_cam.far = 80.0
	_scene.add_child(_qa_cam)

	# 1) Individual close-ups per identity (idle, real PBR fixed arena backdrop).
	for i in KINDS.size():
		var kind: String = KINDS[i]
		_clear_field()
		var z: float = -4.0
		var e = _spawn_kind(kind, 0.0, z, "idle")
		await _frames(3)
		_frame_on(e, z)
		await _snap("%02d_%s_idle" % [i + 1, kind])

	# 2) State samples: mireling windup, skitter running, brute windup, thorncast windup, gravemaw windup.
	var state_specs := [
		["mireling", "windup", 30],
		["skitter", "move", 31],
		["brute", "windup", 32],
		["thorncast", "windup", 33],
		["gravemaw", "windup", 34],
	]
	for sp in state_specs:
		_clear_field()
		var kind2: String = str(sp[0])
		var e2 = _spawn_kind(kind2, 0.0, -4.0, str(sp[1]))
		await _frames(3)
		_frame_on(e2, -4.0)
		await _snap("%02d_%s_%s" % [int(sp[2]), kind2, str(sp[1])])

	# 3) Miniboss / oracle variants close-ups.
	var extra := [["bog_tyrant", "windup", 35], ["thorn_oracle", "windup", 36], ["gravemaw", "hit", 37]]
	for ex in extra:
		_clear_field()
		var e3 = _spawn_kind(str(ex[0]), 0.0, -4.0, str(ex[1]))
		await _frames(3)
		_frame_on(e3, -4.0)
		await _snap("%02d_%s_%s" % [int(ex[2]), str(ex[0]), str(ex[1])])

	# 4) Line-up: regular roster in the real fixed arena camera at dawn.
	_qa_cam.current = false
	if _game_cam != null:
		_game_cam.current = true
	_clear_field()
	var reg_layout := {
		"mireling": Vector3(-4.4, 0, -3.4), "skitter": Vector3(-1.9, 0, -3.1), "sporeling": Vector3(0.2, 0, -3.0),
		"motejelly": Vector3(2.0, 0, -3.2), "thorncast": Vector3(4.2, 0, -3.5),
		"brute": Vector3(-3.3, 0, -7.4), "gloamjelly": Vector3(2.7, 0, -7.6), "sporevent": Vector3(0.0, 0, -12.0),
	}
	for k3 in reg_layout.keys():
		var pos3: Vector3 = reg_layout[k3]
		_spawn_kind(str(k3), pos3.x, pos3.z, "idle")
	await _frames(3)
	await _snap("40_roster_regulars_fixed_arena")

	_clear_field()
	var boss_layout := {"bog_tyrant": Vector3(-2.2, 0, -3.2), "thorn_oracle": Vector3(1.2, 0, -7.6), "gravemaw": Vector3(0.0, 0, -14.4)}
	for k4 in boss_layout.keys():
		var pos4: Vector3 = boss_layout[k4]
		_spawn_kind(str(k4), pos4.x, pos4.z, "idle")
	await _frames(3)
	await _snap("41_roster_bosses_fixed_arena")

	# 5) Abyss gameplay-like line-up check (dark lighting readability, HUD visible).
	_clear_field()
	_combat.atmosphere.debug_apply_time(500.0)
	_combat.get_node("HUD").get_node("Vignette").material.set_shader_parameter("depth", _combat.atmosphere.get_darkness())
	_hud.visible = true
	_player.visible = true
	_player.position = Vector3(0.0, 0.0, 1.8)
	for k5 in reg_layout.keys():
		var pos5: Vector3 = reg_layout[k5]
		_spawn_kind(str(k5), pos5.x, pos5.z + 2.0, "idle")
	await _frames(4)
	await _snap("42_roster_abyss_gameplay")

	print("ENEMY_RIGS_QA_DONE captured=%d" % _captured.size())
	quit(0)
