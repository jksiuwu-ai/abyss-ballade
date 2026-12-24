extends SceneTree
## QA helper: checks real keyboard polling (A/D + Space) and a natural enemy melee hit.

var _scene


func _initialize() -> void:
	_run()


func _send_key(keycode: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	var combat = _scene
	var player = combat.player
	# stop automatic orb launches so nothing interferes with the melee test
	for slot in combat.ball_slots:
		if slot.ball != null and is_instance_valid(slot.ball):
			slot.ball.queue_free()
		slot.ball = null
		slot.active = false
		slot.cooldown = 99.0
	var start_x: float = float(player.position.x)
	_send_key(KEY_D, true)
	await create_timer(0.5).timeout
	_send_key(KEY_D, false)
	await process_frame
	var right_x: float = float(player.position.x)
	_send_key(KEY_A, true)
	await create_timer(0.3).timeout
	_send_key(KEY_A, false)
	await process_frame
	var left_x: float = float(player.position.x)
	_send_key(KEY_SPACE, true)
	await process_frame
	_send_key(KEY_SPACE, false)
	await process_frame
	var nova_cd: float = float(player.nova_cd)
	print("INPUT_TEST start_x=%.2f right_x=%.2f left_x=%.2f nova_cd=%.2f moved_right=%s moved_left=%s nova_ok=%s" % [
		start_x, right_x, left_x, nova_cd, str(right_x > start_x + 0.8), str(left_x < right_x - 0.4), str(nova_cd > 5.0)
	])
	await create_timer(0.7).timeout
	# natural melee: park a wave-active flag false and place one mireling in front of the player
	combat.wave_active = false
	combat.intermission = 0.0
	combat.pending_next = -1
	combat.spawn_queue.clear()
	combat.spawn_cursor = 0
	for e in combat.enemies.duplicate():
		e.queue_free()
	combat.enemies.clear()
	await process_frame
	var enemy_scene: PackedScene = load("res://scenes/combat/enemy.tscn")
	var e = enemy_scene.instantiate()
	e.setup("mireling", combat)
	e.position = Vector3(float(player.position.x), 0.0, float(player.position.z) - 0.95)
	combat.enemies_root.add_child(e)
	combat.enemies.append(e)
	e.died.connect(combat._on_enemy_died)
	var hp_before: float = float(player.hp)
	await create_timer(1.05).timeout
	var hp_after: float = float(player.hp)
	print("MELEE_TEST hp_before=%.0f hp_after=%.0f enemy_dist=%.2f enemy_windup=%.2f took_damage=%s" % [
		hp_before, hp_after, Vector2(float(e.position.x) - float(player.position.x), float(e.position.z) - float(player.position.z)).length(), float(e.windup_left), str(hp_after < hp_before)
	])
	quit()
