extends SceneTree
## Phase F QA: launches real balls at every convex base-polygon edge of all 11 enemy kinds
## (9 regular + 2 mini-bosses) and prints normal / outgoing velocity evidence.
##   godot --headless --path . --script res://tools/qa_phasef_bounce.gd

const Data = preload("res://scripts/combat/combat_data.gd")
const HitShape = preload("res://scripts/combat/hit_shape.gd")

const KINDS := [
	"mireling", "skitter", "brute", "thorncast", "gloamjelly", "motejelly",
	"sporevent", "sporeling", "gravemaw", "bog_tyrant", "thorn_oracle",
]

var _scene
var _combat
var _bm
var _sm
var _events: Array = []
var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _event_recorder(id: String, payload: Dictionary) -> void:
	_events.append({"id": id, "payload": payload})


func _named(id: String) -> Array:
	var out: Array = []
	for ev in _events:
		if str(ev.id) == id:
			out.append(ev)
	return out


func _clear_field() -> void:
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			_combat.enemies.erase(e)
			e.queue_free()
	_combat.enemies.clear()
	_combat.boss_enemy = null
	_bm.clear_active()


func _spawn(kind: String):
	var opts: Dictionary = {"with_fx": false, "hp": 100000.0}
	if kind == "bog_tyrant" or kind == "thorn_oracle":
		opts["custom_def"] = Data.miniboss_def(kind)
		opts["stage_boss"] = true
	var e = _combat._spawn_enemy(kind, 0.0, -5.0, opts)
	if e != null:
		e.set_process(false)
		e._spawn_t = e._spawn_dur
		e._spawn_pulse = 0.0
	return e


func _launch(origin: Vector2, dir: Vector2) -> Dictionary:
	var rt: Dictionary = _bm._spawn_ball("temp", Data.ball("small"), null, {"state": "ready"}, 0, dir, origin)
	var b = rt.get("node", null)
	if b != null:
		b.set_physics_process(false)
	return rt


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_bm = _combat.ball_pool
	_sm = _combat.scroll_manager
	_combat.events.triggered.connect(_event_recorder)
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.events.allow_random_crits = false
	_combat.stage_director.set_director_paused(true)
	_sm.tick(0.5)
	_sm.segment_distance = 0.0
	_bm.enabled = false
	await _frames(2)
	var dt: float = 1.0 / 60.0
	var center := Vector2(0.0, -5.0)
	for k in KINDS:
		var kind: String = str(k)
		_clear_field()
		var e = _spawn(kind)
		var poly: PackedVector2Array = e.base_polygon_local
		var normals: PackedVector2Array = HitShape.edge_normals(poly)
		for ei in poly.size():
			_events.clear()
			_bm.clear_active()
			var a: Vector2 = poly[ei]
			var b: Vector2 = poly[(ei + 1) % poly.size()]
			var mid: Vector2 = (a + b) * 0.5
			var n: Vector2 = normals[ei]
			var hp0: float = float(e.hp)
			var rt: Dictionary = _launch(center + mid + n * (0.342 + 0.85), -n)
			var bn = rt.get("node", null)
			var bounced: bool = false
			for i in 90:
				bn._physics_process(dt)
				if bn.vel.dot(n) > 0.5:
					bounced = true
					break
			var evs: Array = _named("on_ball_hit_enemy")
			var en_n: Vector2 = evs[0].payload.get("normal", Vector2.ZERO) if evs.size() > 0 else Vector2.ZERO
			var ok: bool = bounced and evs.size() == 1 and en_n.dot(-n) > 0.98 and float(e.hp) < hp0 and bn.vel.dot(-n) < 0.2
			if ok:
				_pass += 1
			else:
				_fail += 1
			print("BOUNCE %s kind=%s shape=%s edge=%d/%d n=(%.2f,%.2f) ev_n=(%.2f,%.2f) v_out=(%.2f,%.2f) hits=%d hp=%.1f->%.1f" % [
				"PASS" if ok else "FAIL", kind, str(e.base_shape_kind), ei, poly.size(), n.x, n.y, en_n.x, en_n.y, bn.vel.x, bn.vel.y, evs.size(), hp0, float(e.hp)])
			_bm._free_runtime_node(rt)
			_bm.clear_active()
	_clear_field()
	print("PHASEF_BOUNCE_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
