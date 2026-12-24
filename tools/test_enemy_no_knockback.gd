extends SceneTree
## Regression: hitting an enemy with any knockback value must not displace it.

var _scene
var _combat
var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	_run()


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("PASS ", label, (" | " + detail) if detail != "" else "")
	else:
		_fail += 1
		print("FAIL ", label, (" | " + detail) if detail != "" else "")


func _make_hit(knock: Vector2, dmg: float = 10.0) -> Dictionary:
	return _combat.events.make_damage({
		"source": "test", "base_damage": dmg, "multiplier": 1.0, "is_critical": false,
		"tags": ["test"], "status_effects": [], "aoe_radius": 0.0, "knockback": knock, "origin": Vector2.ZERO,
	})


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await process_frame
	await process_frame
	_combat = _scene
	_combat.start_run("wanderer")
	_combat.stage_director.set_director_paused(true)
	_combat.player.set_process(false)
	for e in _combat.enemies.duplicate():
		if e != null and is_instance_valid(e):
			e.queue_free()
	_combat.enemies.clear()

	var kinds: Array = ["mireling", "skitter", "brute", "thorncast", "gloamjelly", "sporevent", "sporeling"]
	for kind in kinds:
		var e = _combat.spawn_enemy_at(str(kind), Vector2(3.6, 2.0), {"summoned": true, "with_fx": false})
		if e == null:
			_check(false, "spawn_" + str(kind))
			continue
		e.set_process(false)
		e.position = Vector3(3.6, 0.0, 2.0)
		e.attack_timer = 999.0
		var p0 := Vector3(float(e.position.x), 0.0, float(e.position.z))
		var hp0: float = float(e.hp)
		var applied: float = float(e.take_damage_info(_make_hit(Vector2(-48.0, 26.0), 8.0)))
		_check(applied > 0.0 and float(e.hp) < hp0, str(kind) + "_still_takes_damage")
		_check(float(e.position.x) == p0.x and float(e.position.z) == p0.z and e.kb == Vector2.ZERO, str(kind) + "_hit_does_not_displace", "pos=(%.3f,%.3f) kb=%s" % [float(e.position.x), float(e.position.z), str(e.kb)])
		# Even direct knockback or a manual movement resolve must not drift the enemy.
		e.apply_knockback(Vector2(1.0, -1.0), 99.0)
		e._apply_kb_and_place(Vector2(float(e.position.x), float(e.position.z)), 0.2)
		_check(float(e.position.x) == p0.x and float(e.position.z) == p0.z and e.kb == Vector2.ZERO, str(kind) + "_direct_knockback_ignored")

	# Bosses are also anchored against hit displacement.
	var boss = _combat.spawn_enemy_at("gravemaw", Vector2(2.2, 1.0), {"summoned": true, "with_fx": false})
	if boss != null:
		boss.set_process(false)
		boss.position = Vector3(2.2, 0.0, 1.0)
		var bp0 := Vector3(float(boss.position.x), 0.0, float(boss.position.z))
		boss.take_damage_info(_make_hit(Vector2(60.0, 0.0), 5.0))
		boss.apply_knockback(Vector2(-1.0, 0.0), 200.0)
		_check(float(boss.position.x) == bp0.x and float(boss.position.z) == bp0.z and boss.kb == Vector2.ZERO, "boss_hit_does_not_displace", "from=(%.3f,%.3f) to=(%.3f,%.3f) kb=%s phase=%d" % [bp0.x, bp0.z, float(boss.position.x), float(boss.position.z), str(boss.kb), int(boss.boss_phase)])
	else:
		_check(false, "spawn_gravemaw")

	print("ENEMY_NO_KNOCKBACK_RESULT pass=%d fail=%d" % [_pass, _fail])
	_combat.queue_free()
	await process_frame
	quit(1 if _fail > 0 else 0)
