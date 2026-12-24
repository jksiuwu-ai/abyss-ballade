extends SceneTree
## Phase F QA: launches real balls at a normal (M) and a large (L) monster from all four
## footprint sides plus a diagonal corner, and prints normal / outgoing velocity evidence.
##   godot --headless --path . --script res://tools/qa_phasef_bounce.gd

const Data = preload("res://scripts/combat/combat_data.gd")

var _scene
var _combat
var _bm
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


func _launch_manual_ball(origin: Vector2, dir: Vector2) -> Dictionary:
	var rt: Dictionary = _bm._spawn_ball("temp", Data.ball("small"), null, {"state": "ready"}, 0, dir, origin)
	var b = rt.get("node", null)
	if b != null:
		b.set_physics_process(false)
	return rt


func _free_enemy(e) -> void:
	if e != null and is_instance_valid(e):
		_combat.enemies.erase(e)
		e.queue_free()


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(3)
	_combat = _scene
	_bm = _combat.ball_pool
	_combat.events.triggered.connect(_event_recorder)
	_combat.start_run("wanderer")
	_combat.set_layout_mode("scroll")
	_combat.events.allow_random_crits = false
	_combat.stage_director.set_director_paused(true)
	_combat.scroll_manager.tick(0.5)
	_combat.scroll_manager.segment_distance = 0.0
	var dt: float = 1.0 / 60.0
	var kinds: Array = ["mireling", "brute"]
	var axes: Array = [["top", Vector2(0, 1)], ["bottom", Vector2(0, -1)], ["right", Vector2(1, 0)], ["left", Vector2(-1, 0)]]
	for kind in kinds:
		for rec in axes:
			var side: String = str(rec[0])
			var axis: Vector2 = rec[1]
			for e0 in _combat.enemies.duplicate():
				_free_enemy(e0)
			_bm.clear_active()
			_events.clear()
			var e = _combat._spawn_enemy(str(kind), 0.0, -5.0, {"with_fx": false})
			e.set_process(false)
			var center := Vector2(0.0, -5.0)
			var hp0: float = float(e.hp)
			var half_axis: float = absf(axis.x) * float(e.hit_half_extents.x) + absf(axis.y) * float(e.hit_half_extents.y)
			var origin: Vector2 = center + axis * (half_axis + 1.25)
			var rt: Dictionary = _launch_manual_ball(origin, -axis)
			var b = rt.get("node", null)
			var v_in: Vector2 = b.vel
			var bounced: bool = false
			for i in 50:
				b._physics_process(dt)
				if b.vel.dot(axis) > 0.5:
					bounced = true
					break
			var evs: Array = _named("on_ball_hit_enemy")
			var en_n: Vector2 = evs[0].payload.get("normal", Vector2.ZERO) if evs.size() > 0 else Vector2.ZERO
			var bn: Vector2 = -en_n
			var ok: bool = bounced and evs.size() == 1 and bn.dot(axis) > 0.95 and float(e.hp) < hp0 and b.vel.dot(-axis) < 0.2
			if ok:
				_pass += 1
			else:
				_fail += 1
			print("BOUNCE %s kind=%s footprint=%s half=(%.3f,%.3f) hit_edge=%s attack_dir=(%.2f,%.2f) event_normal=(%.2f,%.2f) bounce_normal=(%.2f,%.2f) v_in=(%.2f,%.2f) v_out=(%.2f,%.2f) hits=%d hp=%.1f->%.1f %s" % [
				"PASS" if ok else "FAIL", str(kind), str(e.footprint_tiles), e.hit_half_extents.x, e.hit_half_extents.y, side,
				axis.x, axis.y, en_n.x, en_n.y, bn.x, bn.y, v_in.x, v_in.y, b.vel.x, b.vel.y, evs.size(), hp0, float(e.hp), ""])
			_bm._free_runtime_node(rt)
			_bm.clear_active()
			_free_enemy(e)

		# Diagonal corner contact on the same footprint.
		for e1 in _combat.enemies.duplicate():
			_free_enemy(e1)
		_bm.clear_active()
		_events.clear()
		var ec = _combat._spawn_enemy(str(kind), 0.0, -5.0, {"with_fx": false})
		ec.set_process(false)
		var center_c := Vector2(0.0, -5.0)
		var hp_c0: float = float(ec.hp)
		var corner_dir := Vector2(1, 1).normalized()
		var origin_c: Vector2 = center_c + Vector2(float(ec.hit_half_extents.x) + 0.85, float(ec.hit_half_extents.y) + 0.85)
		var rt_c: Dictionary = _launch_manual_ball(origin_c, -corner_dir)
		var bc = rt_c.get("node", null)
		var vc_in: Vector2 = bc.vel
		var bounced_c: bool = false
		for i in 50:
			bc._physics_process(dt)
			if bc.vel.dot(corner_dir) > 0.5:
				bounced_c = true
				break
		var evc: Array = _named("on_ball_hit_enemy")
		var enc: Vector2 = evc[0].payload.get("normal", Vector2.ZERO) if evc.size() > 0 else Vector2.ZERO
		var bnc: Vector2 = -enc
		var okc: bool = bounced_c and evc.size() == 1 and bnc.x > 0.3 and bnc.y > 0.3 and bnc.length() > 0.99 and float(ec.hp) < hp_c0
		if okc:
			_pass += 1
		else:
			_fail += 1
		print("BOUNCE %s kind=%s footprint=%s hit_edge=corner_tl_to_br attack_dir=(%.2f,%.2f) event_normal=(%.2f,%.2f) bounce_normal=(%.2f,%.2f) v_in=(%.2f,%.2f) v_out=(%.2f,%.2f) hits=%d hp=%.1f->%.1f" % [
			"PASS" if okc else "FAIL", str(kind), str(ec.footprint_tiles), -corner_dir.x, -corner_dir.y, enc.x, enc.y, bnc.x, bnc.y, vc_in.x, vc_in.y, bc.vel.x, bc.vel.y, evc.size(), hp_c0, float(ec.hp)])
		_bm._free_runtime_node(rt_c)
		_bm.clear_active()
		_free_enemy(ec)

	print("PHASEF_BOUNCE_RESULT pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
