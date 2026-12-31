extends SceneTree
## Windowed perf soak at segment-3 max density: fills the field to the alive
## cap with mixed enemies, keeps temp balls in play, and samples engine
## Performance monitors + RenderingServer info over ~10 s.
## Usage: godot --path . --resolution 1280x720 --script res://tools/qa_perf_density.gd

const KINDS := [
	"mireling", "skitter", "brute", "thorncast", "gloamjelly", "motejelly",
	"sporevent", "sporeling", "mireling", "skitter",
]
var _scene
var _combat
var _player


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _launch_balls(count: int, base_angle_deg: float) -> void:
	for i in count:
		var ang: float = deg_to_rad(base_angle_deg + float(i) * 13.0)
		_combat.ball_pool.spawn_temp_ball(Vector2(0.0, 4.5), Vector2(sin(ang), -cos(ang)))


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(4)
	_combat = _scene
	_player = _combat.player
	_combat.set_layout_mode("scroll")
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.debug_invincible = true
	_player.debug_invincible = true
	_combat.stage_director.spawn_fx_enabled = false
	_combat.stage_director.debug_force_segment(2, true)
	_combat.stage_director.spawn_budget = _combat.stage_director.definition.spawn_budget_cap
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()
	for i in 80:
		var kind: String = str(KINDS[i % KINDS.size()])
		var x: float = -10.2 + fmod(float(i) * 1.73, 20.4)
		var z: float = -6.0 + fmod(float(i) * 2.37, 11.5)
		_combat._spawn_enemy(kind, x, z, {"with_fx": false, "hp": 600.0, "damage_mult": 0.0})
	_combat.ball_pool.enabled = true
	_launch_balls(12, -40.0)
	await _frames(120)
	var n: int = 600
	var sum_process: float = 0.0
	var sum_physics: float = 0.0
	var sum_draws: float = 0.0
	var sum_objects: float = 0.0
	var sum_prims: float = 0.0
	var sum_fps: float = 0.0
	for i in n:
		await process_frame
		if i % 120 == 60:
			_launch_balls(6, -35.0 + float(i))
		sum_process += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sum_physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		sum_draws += float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		sum_objects += float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
		sum_prims += float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		sum_fps += float(Engine.get_frames_per_second())
	var alive: int = _combat.get_living_enemy_count()
	var balls: int = _combat.ball_pool.total_active_count()
	var vmem: float = float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	print("PERF_QA alive=%d balls=%d fps=%.1f process_ms=%.2f physics_ms=%.2f draws=%.0f objects=%.0f prims=%.0f video_mem_mb=%.1f" % [
		alive, balls, sum_fps / n, sum_process / n, sum_physics / n,
		sum_draws / n, sum_objects / n, sum_prims / n, vmem])
	quit()
