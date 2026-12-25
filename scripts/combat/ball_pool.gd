class_name BallPool
extends RefCounted
## Phase 1 firing loop: small-ball pool + 4 special-slot runtimes.
## Launch priority: longest-waiting READY special slot; otherwise longest-waiting READY small ball;
## if nothing is ready, no launch. Handles catch/reload/consume cooldowns and publishes CombatEvents.

const Data = preload("res://scripts/combat/combat_data.gd")
const Fx = preload("res://scripts/combat/fx.gd")
const HitShape = preload("res://scripts/combat/hit_shape.gd")
const BallScene = preload("res://scenes/combat/ball.tscn")

var combat = null
var events: CombatEvents = null

var special_slots: Array[Dictionary] = []
var small_slots: Array[Dictionary] = []
var temp_balls: Array[Dictionary] = []

var clock: float = 0.0
var fire_timer: float = 0.0
var catches: int = 0
var misses: int = 0
var enabled: bool = true
var total_fired: int = 0

var _uid_counter: int = 1
var _free_balls: Dictionary = {}  # ball def id -> Array of hidden pooled ball nodes (scroll mode)


# ---------------------------------------------------------------------------
# Setup / reset
# ---------------------------------------------------------------------------
func setup(combat_ref, events_ref: CombatEvents, special_ids = null, character = null) -> void:
	combat = combat_ref
	events = events_ref
	_uid_counter = 1
	clock = 0.0
	fire_timer = 0.0
	catches = 0
	misses = 0
	total_fired = 0
	enabled = true
	var start_list: Array = []
	if special_ids != null:
		start_list = special_ids.duplicate()
	else:
		var ch = character if character != null else (combat.character if combat != null else null)
		if ch != null:
			start_list = [str(ch.starting_ball_id)]
		else:
			start_list = [Data.STARTER_SPECIAL_IDS[0]]
	rebuild_loadout(start_list)
	if combat != null and combat.has_method("rebuild_effects"):
		combat.rebuild_effects()


func rebuild_loadout(special_ids: Array = []) -> void:
	_clear_nodes_only()
	special_slots.clear()
	small_slots.clear()
	temp_balls.clear()
	var start_list: Array = special_ids
	for i in Data.SPECIAL_SLOT_COUNT:
		var slot: Dictionary = {
			"index": i,
			"instance": null,
			"state": "empty",
			"ready_since": 0.0,
			"timer_left": 0.0,
			"timer_total": 0.0,
			"runtime": {},
			"flash": 0.0,
		}
		if i < start_list.size():
			slot.instance = BallInstance.new(_next_uid(), Data.ball(str(start_list[i])), 1)
			slot.state = "ready"
			slot.ready_since = -0.001 * float(Data.SPECIAL_SLOT_COUNT - i)
		special_slots.append(slot)
	var small_count: int = maxi(1, int(combat.stats.small_ball_count)) if combat != null else Data.BASE_SMALL_BALL_COUNT
	for i in small_count:
		small_slots.append({
			"index": i,
			"state": "ready",
			"ready_since": 0.0,
			"timer_left": 0.0,
			"timer_total": 0.0,
			"runtime": {},
			"flash": 0.0,
		})


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		clear_active()


func _next_uid() -> int:
	if combat != null and combat.has_method("next_uid"):
		return int(combat.next_uid())
	var u: int = _uid_counter
	_uid_counter += 1
	return u


## Resize the small-ball pool to match Leadership (called after passive/stat refresh).
func sync_small_slots() -> void:
	var target: int = maxi(1, int(combat.stats.small_ball_count)) if combat != null else Data.BASE_SMALL_BALL_COUNT
	while small_slots.size() > target:
		var slot: Dictionary = small_slots.pop_back()
		_free_runtime_node(slot.get("runtime", {}))
	while small_slots.size() < target:
		small_slots.append({
			"index": small_slots.size(),
			"state": "ready",
			"ready_since": clock,
			"timer_left": 0.0,
			"timer_total": 0.0,
			"runtime": {},
			"flash": 0.0,
		})


func _clear_nodes_only() -> void:
	for slot in special_slots:
		_free_runtime_node(slot.get("runtime", {}))
	for slot in small_slots:
		_free_runtime_node(slot.get("runtime", {}))
	for rt in temp_balls:
		_free_runtime_node(rt)
	for slot in special_slots:
		slot["runtime"] = {}
	for slot in small_slots:
		slot["runtime"] = {}
	temp_balls.clear()
	_flush_ball_pool()


func _pool_enabled() -> bool:
	return combat != null and combat.has_method("is_scroll_mode") and bool(combat.is_scroll_mode())


func _take_pooled_ball(def_id: String):
	var arr = _free_balls.get(def_id, [])
	while not arr.is_empty():
		var b = arr.pop_back()
		if b != null and is_instance_valid(b):
			return b
	return null


func _store_pooled_ball(node, def_id: String) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.has_method("deactivate_for_pool"):
		node.deactivate_for_pool()
	else:
		node.visible = false
		node.set_physics_process(false)
		node.set_process(false)
	var arr: Array = _free_balls.get(def_id, [])
	if arr.size() < 32:
		arr.append(node)
		_free_balls[def_id] = arr
	else:
		node.queue_free()


func _flush_ball_pool() -> void:
	for k in _free_balls.keys():
		for b in _free_balls[k]:
			if b != null and is_instance_valid(b):
				b.queue_free()
	_free_balls.clear()


func pooled_ball_count() -> int:
	var n: int = 0
	for k in _free_balls.keys():
		n += (_free_balls[k] as Array).size()
	return n


func _free_runtime_node(rt) -> void:
	if rt is Dictionary and not rt.is_empty():
		rt["finished"] = true
		var node = rt.get("node", null)
		if node != null and is_instance_valid(node):
			node.set("finished", true)
			if _pool_enabled() and rt.get("def", null) != null and node is Node3D:
				var def_id: String = str(rt.def.id)
				_store_pooled_ball(node, def_id)
			else:
				node.queue_free()
		rt["node"] = null


## Called on run end so no balls linger; containers keep valid state for HUD.
func clear_active() -> void:
	for slot in special_slots:
		var rt = slot.get("runtime", {})
		if not rt.is_empty():
			_free_runtime_node(rt)
			slot["runtime"] = {}
			slot["state"] = "ready" if slot.get("instance", null) != null else "empty"
			slot["ready_since"] = clock
			slot["timer_left"] = 0.0
	for slot in small_slots:
		var rt2 = slot.get("runtime", {})
		if not rt2.is_empty():
			_free_runtime_node(rt2)
			slot["runtime"] = {}
			slot["state"] = "ready"
			slot["ready_since"] = clock
			slot["timer_left"] = 0.0
	for rt3 in temp_balls:
		_free_runtime_node(rt3)
	temp_balls.clear()
	_flush_ball_pool()
	fire_timer = 0.0


# ---------------------------------------------------------------------------
# Frame update (called by CombatScene while state == "playing")
# ---------------------------------------------------------------------------
func update(delta: float, wants_fire: bool, aim_dir: Vector2, origin: Vector2) -> void:
	if combat == null or str(combat.state) != "playing":
		return
	clock += delta
	fire_timer = maxf(0.0, fire_timer - delta)

	# ready -> reloading / cooldown -> ready timers
	for slot in special_slots:
		slot["flash"] = maxf(0.0, float(slot.get("flash", 0.0)) - delta)
		var st: String = str(slot.get("state", "empty"))
		if st == "reloading" or st == "cooldown":
			slot["timer_left"] = maxf(0.0, float(slot.get("timer_left", 0.0)) - delta)
			if float(slot["timer_left"]) <= 0.0:
				slot["state"] = "ready" if slot.get("instance", null) != null else "empty"
				slot["ready_since"] = clock
				slot["timer_left"] = 0.0
				slot["timer_total"] = 0.0
	for slot in small_slots:
		slot["flash"] = maxf(0.0, float(slot.get("flash", 0.0)) - delta)
		if str(slot.get("state", "ready")) == "reloading":
			slot["timer_left"] = maxf(0.0, float(slot.get("timer_left", 0.0)) - delta)
			if float(slot["timer_left"]) <= 0.0:
				slot["state"] = "ready"
				slot["ready_since"] = clock
				slot["timer_left"] = 0.0
				slot["timer_total"] = 0.0

	_poll_slots(special_slots, "special")
	_poll_slots(small_slots, "small")
	_poll_temp_balls()

	if enabled and wants_fire and fire_timer <= 0.0:
		if _try_launch(aim_dir, origin):
			fire_timer = maxf(0.05, float(combat.stats.fire_interval))
			var player = combat.player
			if player != null and player.has_method("notify_fired"):
				player.notify_fired()


func _poll_slots(slots: Array[Dictionary], kind: String) -> void:
	var player_pos: Vector2 = Vector2(combat.player.position.x, combat.player.position.z)
	var stats = combat.stats
	var catch_r: float = float(stats.catch_radius)
	for slot in slots:
		if str(slot.get("state", "")) != "in_flight":
			continue
		var rt = slot.get("runtime", {})
		if not (rt is Dictionary) or rt.is_empty():
			slot["state"] = "reloading"
			slot["timer_left"] = float(slot.get("timer_total", 1.0))
			continue
		var node = rt.get("node", null)
		if node == null or not is_instance_valid(node):
			# Node vanished unexpectedly: treat as missed return so the slot recovers.
			slot["runtime"] = {}
			slot["state"] = "reloading"
			var lost_inst: BallInstance = slot.get("instance", null)
			var lost_mult: float = lost_inst.get_reload_multiplier() if lost_inst != null else 1.0
			slot["timer_left"] = float(combat.stats.small_reload_time) if kind == "small" else float(rt.def.reload_time) * float(combat.stats.reload_time_mult) * lost_mult
			slot["timer_total"] = slot["timer_left"]
			continue
		var pos2: Vector2 = Vector2(node.position.x, node.position.z)
		var dist: float = pos2.distance_to(player_pos)
		if not bool(rt.get("armed", false)) and dist > catch_r + 0.25:
			rt["armed"] = true
		if bool(rt.get("armed", false)) and dist <= catch_r:
			_finish_caught(slot, kind, rt)
			continue
		if pos2.y > get_miss_z():
			_finish_lost(slot, kind, rt, pos2)


func _poll_temp_balls() -> void:
	if temp_balls.is_empty():
		return
	var player_pos: Vector2 = Vector2(combat.player.position.x, combat.player.position.z)
	for i in range(temp_balls.size() - 1, -1, -1):
		var rt: Dictionary = temp_balls[i]
		var node = rt.get("node", null)
		if node == null or not is_instance_valid(node):
			temp_balls.remove_at(i)
			continue
		var pos2: Vector2 = Vector2(node.position.x, node.position.z)
		if pos2.distance_to(player_pos) > float(combat.stats.catch_radius) + 0.2:
			rt["armed"] = true
		if bool(rt.get("armed", false)) and pos2.distance_to(player_pos) <= float(combat.stats.catch_radius):
			rt["finished"] = true
			events.trigger("on_ball_caught", _payload(rt, "temp", {"reason": "caught"}))
			_free_runtime_node(rt)
			temp_balls.remove_at(i)
			continue
		if pos2.y > get_miss_z():
			rt["finished"] = true
			events.trigger("on_ball_expired", _payload(rt, "temp", {"reason": "bottom_miss", "position": pos2}))
			_free_runtime_node(rt)
			temp_balls.remove_at(i)


# ---------------------------------------------------------------------------
# Launching
# ---------------------------------------------------------------------------
func _pick_ready_slot(slots: Array[Dictionary], require_instance: bool) -> int:
	var best: int = -1
	var best_since: float = INF
	for slot in slots:
		if str(slot.get("state", "")) != "ready":
			continue
		if require_instance and slot.get("instance", null) == null:
			continue
		var since: float = float(slot.get("ready_since", 0.0))
		if since < best_since:
			best_since = since
			best = int(slot.get("index", 0))
	return best


func _try_launch(aim_dir: Vector2, origin: Vector2) -> bool:
	if total_active_count() >= Data.MAX_ACTIVE_BALLS:
		return false
	var special_i: int = _pick_ready_slot(special_slots, true)
	if special_i >= 0:
		return _launch_special(special_i, aim_dir, origin)
	var small_i: int = _pick_ready_slot(small_slots, false)
	if small_i >= 0:
		return _launch_small(small_i, aim_dir, origin)
	return false


func _launch_special(slot_i: int, aim_dir: Vector2, origin: Vector2) -> bool:
	if slot_i < 0 or slot_i >= special_slots.size():
		return false
	var slot: Dictionary = special_slots[slot_i]
	var inst: BallInstance = slot.get("instance", null)
	if inst == null or inst.definition == null:
		return false
	slot["state"] = "in_flight"
	slot["flash"] = 0.0
	var rt: Dictionary = _spawn_ball("special", inst.definition, inst, slot, slot_i, aim_dir, origin)
	slot["runtime"] = rt
	events.trigger("on_ball_fired", _payload(rt, "special", {"slot_index": slot_i, "origin": origin, "direction": rt.dir}))
	return true


func _launch_small(slot_i: int, aim_dir: Vector2, origin: Vector2) -> bool:
	if slot_i < 0 or slot_i >= small_slots.size():
		return false
	var slot: Dictionary = small_slots[slot_i]
	var def: BallDefinition = Data.ball(Data.SMALL_BALL_ID)
	slot["state"] = "in_flight"
	slot["flash"] = 0.0
	var rt: Dictionary = _spawn_ball("small", def, null, slot, slot_i, aim_dir, origin)
	slot["runtime"] = rt
	events.trigger("on_ball_fired", _payload(rt, "small", {"slot_index": slot_i, "origin": origin, "direction": rt.dir}))
	return true


func _spawn_ball(kind: String, def: BallDefinition, inst: BallInstance, slot: Dictionary, slot_i: int, aim_dir: Vector2, origin: Vector2) -> Dictionary:
	var dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2(0, -1)
	var spread_deg: float = float(combat.stats.aim_spread_deg)
	if spread_deg > 0.0:
		var spread_rad: float = deg_to_rad(spread_deg)
		dir = dir.rotated(events.random_range(-spread_rad, spread_rad)).normalized()
	var level: int = inst.level if inst != null else 1
	var speed_mult: float = inst.get_speed_multiplier() if inst != null else def.speed_mult
	var speed: float = float(combat.stats.ball_speed) * speed_mult
	var rt: Dictionary = {
		"uid": inst.uid if inst != null else _next_uid(),
		"kind": kind,
		"def": def,
		"instance": inst,
		"slot": slot,
		"slot_index": slot_i,
		"level": level,
		"armed": false,
		"hit_cd": {},
		"node": null,
		"finished": false,
		"dir": dir,
		"fired_at": clock,
		"effect_state": {},
	}
	var ball = _take_pooled_ball(str(def.id)) if _pool_enabled() else null
	if ball != null:
		ball.reset_for_reuse(self, rt)
	else:
		ball = BallScene.instantiate()
		ball.configure(self, rt)
		combat.balls_root.add_child(ball)
	ball.launch(origin, dir, speed)
	rt["node"] = ball
	total_fired += 1
	# launch feedback (original pop style)
	var fx_pos := Vector3(origin.x + dir.x * 0.35, 1.15, origin.y + dir.y * 0.35)
	Fx.glow_flash(combat.effects_root, fx_pos, def.color, 1.1, 0.2, 0.34, 1.0, true)
	Fx.burst(combat.effects_root, fx_pos, def.color, 5, 1.9, 0.24, 0.28, -2.0, "spark")
	combat._sfx("launch", def.sfx_pitch)
	return rt


func _payload(rt: Dictionary, kind: String, extra: Dictionary = {}) -> Dictionary:
	var payload: Dictionary = {
		"kind": kind,
		"ball_id": rt.def.id,
		"source": rt.def.id,
		"instance": rt.instance,
		"level": int(rt.get("level", 1)),
		"slot_index": int(rt.get("slot_index", -1)),
		"source_uid": int(rt.get("uid", -1)),
		"runtime": rt,
	}
	for k in extra.keys():
		payload[k] = extra[k]
	return payload


func total_active_count() -> int:
	var count: int = temp_balls.size()
	for slot in special_slots:
		if str(slot.get("state", "")) == "in_flight":
			count += 1
	for slot in small_slots:
		if str(slot.get("state", "")) == "in_flight":
			count += 1
	return count


# ---------------------------------------------------------------------------
# Ball <-> Enemy / Wall callbacks
# ---------------------------------------------------------------------------
## Called from ball.gd when the ball overlaps an enemy.
## Returns "bounce", "pass", or "consumed".
func resolve_enemy_contact(ball_node, enemy, normal: Vector2, hit_xz: Vector2) -> String:
	if combat == null or str(combat.state) != "playing":
		return "pass"
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead:
		return "pass"
	var rt = ball_node.runtime
	if not (rt is Dictionary) or rt.is_empty() or bool(rt.get("finished", false)):
		return "pass"
	var eid: int = int(enemy.get_instance_id())
	var last_hit: float = float(rt.hit_cd.get(eid, -9999.0))
	if last_hit > clock:
		return "pass"  # short per-ball/per-enemy hit cooldown
	rt.hit_cd[eid] = clock + Data.HIT_COOLDOWN

	var def: BallDefinition = rt.def
	var inst: BallInstance = rt.get("instance", null)
	var level: int = int(rt.get("level", 1))
	var stats = combat.stats
	var dir: Vector2 = ball_node.vel.normalized() if ball_node.vel.length_squared() > 0.0001 else -normal
	var mult: float = _damage_mult_for(rt, def, inst, level)
	var info: Dictionary = events.make_damage({
		"source": def.id,
		"source_uid": rt.uid,
		"base_damage": float(stats.base_damage),
		"multiplier": mult,
		"tags": def.tags,
		"status_effects": [],
		"aoe_radius": def.explosion_radius if def.consume_on_hit else 0.0,
		"knockback": dir * def.knockback,
		"origin": Vector2(ball_node.position.x, ball_node.position.z),
		"crit_chance": float(stats.crit_chance),
	})
	# Effect components may modify the incoming DamageInfo (e.g. Ricochet Rune).
	events.apply_hit_modifiers(rt, enemy, info)
	var enemy_pos_before := Vector3(float(enemy.position.x), float(enemy.bar_height), float(enemy.position.z))
	var applied: float = float(enemy.take_damage_info(info))
	var pop_color: Color = def.color.lightened(0.18)
	var pop_text: String = str(int(round(applied))) + ("!" if bool(info.is_critical) else "")
	# Display-only damage category: warm-white physical, gold crit, purple/magenta magic.
	var d_tags: Array = def.tags
	var physical_hit: bool = d_tags.has("small") or d_tags.has("slash") or (d_tags.has("heavy") and not d_tags.has("bomb") and not d_tags.has("fusion"))
	var pop_kind: String = "normal" if physical_hit else "magic"
	if bool(info.is_critical):
		pop_kind = "crit"
	_float(Vector3(enemy_pos_before.x, float(enemy.bar_height) * 0.9 + 0.15, enemy_pos_before.z), pop_text, pop_color, 2, 0.62, pop_kind)
	Fx.hit_spark(combat.effects_root, Vector3(hit_xz.x, 0.78, hit_xz.y), def.color, 8, def.id == "bomb" or def.id == "heavy")
	Fx.ring_pulse(combat.effects_root, Vector3(hit_xz.x, 0.055, hit_xz.y), def.ring_color, 0.62, 0.25, 0.3, 0.55)
	combat.add_shake(0.055 if def.id != "bomb" else 0.09)
	combat._sfx("hit", def.sfx_pitch)
	events.trigger("on_ball_hit_enemy", _payload(rt, str(rt.kind), {
		"enemy": enemy,
		"damage_info": info,
		"applied_damage": applied,
		"hit_position": Vector3(hit_xz.x, 0.78, hit_xz.y),
		"normal": normal,
		"direct": true,
		"splash": false,
	}))

	if def.consume_on_hit:
		# Generic consume + cooldown only; BombEffect (on_ball_hit_enemy) owns the AoE.
		_consume_ball(rt, hit_xz)
		return "consumed"
	if bool(stats.pierce_enemies):
		return "pass"
	return "bounce"


func _damage_mult_for(rt: Dictionary, def: BallDefinition, inst: BallInstance, level: int) -> float:
	var stats = combat.stats
	var kind: String = str(rt.get("kind", ""))
	if inst != null:
		return inst.get_damage_multiplier()
	if kind == "small" or kind == "temp":
		return def.damage_mult * float(stats.small_ball_damage_mult)
	return def.damage_multiplier_for(level)


## Spawn a temporary Brood ball at a world XZ point. Capped by EFFECT_PARAMS["brood"].cap.
func spawn_temp_ball(origin: Vector2, dir: Vector2, owner_uid: int = -1) -> bool:
	if combat == null or str(combat.state) != "playing":
		return false
	var cap: int = int(Data.EFFECT_PARAMS["brood"].get("cap", 6))
	# Drop dead entries first so the cap counts only live temporary balls.
	for i in range(temp_balls.size() - 1, -1, -1):
		var rt0: Dictionary = temp_balls[i]
		var n0 = rt0.get("node", null)
		if n0 == null or not is_instance_valid(n0) or bool(rt0.get("finished", false)):
			temp_balls.remove_at(i)
	if temp_balls.size() >= cap:
		return false
	if total_active_count() >= Data.MAX_ACTIVE_BALLS + cap:
		return false
	var def: BallDefinition = Data.ball(Data.SMALL_BALL_ID)
	var bonus: Dictionary = Data.EFFECT_PARAMS["brood"]
	var dir2: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2(0, -1)
	var speed: float = float(combat.stats.ball_speed) * float(bonus.get("speed_mult", 1.05))
	var rt: Dictionary = {
		"uid": _next_uid(),
		"kind": "temp",
		"def": def,
		"instance": null,
		"slot": {},
		"slot_index": -1,
		"level": 1,
		"armed": false,
		"hit_cd": {},
		"node": null,
		"finished": false,
		"dir": dir2,
		"fired_at": clock,
		"effect_state": {},
		"temp": true,
		"owner_uid": owner_uid,
	}
	var ball = _take_pooled_ball(str(def.id)) if _pool_enabled() else null
	if ball != null:
		ball.reset_for_reuse(self, rt)
	else:
		ball = BallScene.instantiate()
		ball.configure(self, rt)
		combat.balls_root.add_child(ball)
	ball.launch(origin, dir2, speed)
	rt["node"] = ball
	temp_balls.append(rt)
	total_fired += 1
	var fx_pos := Vector3(origin.x + dir2.x * 0.25, 1.1, origin.y + dir2.y * 0.25)
	Fx.glow_flash(combat.effects_root, fx_pos, Color("#ff8fe0"), 1.25, 0.22, 0.38, 1.0, true)
	Fx.burst(combat.effects_root, fx_pos, Color("#ff5ccf"), 7, 2.3, 0.28, 0.32, -2.4, "spark")
	combat._sfx("launch", 1.32)
	return true


func on_wall_bounce(ball_node, pos2: Vector2, normal: Vector2) -> void:
	if combat == null:
		return
	var rt = ball_node.runtime
	if not (rt is Dictionary) or rt.is_empty():
		return
	var def: BallDefinition = rt.def
	var hit_world := Vector3(pos2.x, 0.78, pos2.y)
	Fx.burst(combat.effects_root, hit_world, def.ring_color, 5, 1.9, 0.24, 0.28, -2.2, "spark")
	Fx.ring_pulse(combat.effects_root, Vector3(pos2.x, 0.055, pos2.y), def.ring_color, 0.62, 0.26, 0.35, 0.55)
	combat._sfx("bounce", 0.85 + randf() * 0.2)
	events.trigger("on_ball_bounce_wall", _payload(rt, str(rt.kind), {
		"normal": normal, "wall_normal": normal, "position": pos2, "world_position": hit_world,
	}))


## Solid lane obstacle bounce (scroll mode). Kept separate from wall events so the
## top energy-boundary flash only reacts to real top-wall bounces.
func on_obstacle_bounce(ball_node, pos2: Vector2, normal: Vector2) -> void:
	if combat == null:
		return
	var rt = ball_node.runtime
	if not (rt is Dictionary) or rt.is_empty():
		return
	var def: BallDefinition = rt.def
	var hit_world := Vector3(pos2.x, 0.78, pos2.y)
	Fx.burst(combat.effects_root, hit_world, def.ring_color, 8, 2.3, 0.26, 0.3, -2.0, "spark")
	Fx.ring_pulse(combat.effects_root, Vector3(pos2.x, 0.055, pos2.y), Color("#b98cff"), 0.78, 0.28, 0.32, 0.65)
	combat.add_shake(0.045)
	combat._sfx("bounce", 0.78 + randf() * 0.2)
	events.trigger("on_obstacle_bounce", _payload(rt, str(rt.kind), {
		"normal": normal, "position": pos2, "world_position": hit_world,
	}))


# ---------------------------------------------------------------------------
# End states
# ---------------------------------------------------------------------------
func _finish_caught(slot: Dictionary, kind: String, rt: Dictionary) -> void:
	if bool(rt.get("finished", false)):
		return
	rt["finished"] = true
	var def: BallDefinition = rt.def
	_free_runtime_node(rt)
	slot["runtime"] = {}
	slot["state"] = "ready"
	slot["ready_since"] = clock
	slot["flash"] = 0.35
	if kind == "special" and slot.get("instance", null) == null:
		slot["state"] = "empty"
	# Scroll mode: catching near the player refunds the global fire gate so the next
	# ready ball launches immediately ("catch = immediate fire, no cooldown").
	if _pool_enabled():
		fire_timer = 0.0
	var pp := Vector3(combat.player.position.x, 0.0, combat.player.position.z)
	catches += 1
	combat.catches = catches
	events.trigger("on_ball_caught", _payload(rt, kind, {"reason": "caught"}))
	Fx.ring_pulse(combat.effects_root, Vector3(pp.x, 0.06, pp.z), def.color, 1.45, 0.38, 0.25, 0.95)
	Fx.ring_pulse(combat.effects_root, Vector3(pp.x, 0.06, pp.z), Color("#fff1b8"), 0.9, 0.32, 0.2, 0.8, 0.04)
	Fx.burst(combat.effects_root, Vector3(pp.x, 1.4, pp.z - 0.2), def.color.lightened(0.2), 10, 2.7, 0.32, 0.45, -2.4, "spark")
	Fx.glow_flash(combat.effects_root, Vector3(pp.x, 1.45, pp.z - 0.1), def.color, 1.4, 0.24, 0.38, 1.0, true)
	combat.player.on_caught_ball()
	combat.add_score(5)
	_float(Vector3(pp.x, 2.95, pp.z), "接球 +5", def.color.lightened(0.25), 2, 0.65)
	combat._sfx("catch", def.sfx_pitch)


func _finish_lost(slot: Dictionary, kind: String, rt: Dictionary, pos2: Vector2) -> void:
	if bool(rt.get("finished", false)):
		return
	rt["finished"] = true
	var def: BallDefinition = rt.def
	_free_runtime_node(rt)
	slot["runtime"] = {}
	slot["state"] = "reloading"
	var lost_inst2: BallInstance = rt.get("instance", null)
	var lost_mult2: float = lost_inst2.get_reload_multiplier() if lost_inst2 != null else 1.0
	var reload: float = float(combat.stats.small_reload_time) if kind == "small" else maxf(0.05, def.reload_time * float(combat.stats.reload_time_mult) * lost_mult2)
	slot["timer_left"] = reload
	slot["timer_total"] = reload
	misses += 1
	combat.misses = misses
	events.trigger("on_ball_expired", _payload(rt, kind, {"reason": "bottom_miss", "position": pos2}))
	Fx.ring_pulse(combat.effects_root, Vector3(pos2.x, 0.055, pos2.y), def.color.darkened(0.35), 0.85, 0.3, 0.3, 0.45)
	Fx.burst(combat.effects_root, Vector3(pos2.x, 0.55, pos2.y), def.color.darkened(0.25), 5, 1.8, 0.24, 0.3, -2.0, "spark")
	combat._sfx("miss", def.sfx_pitch)


func _consume_ball(rt: Dictionary, pos2: Vector2) -> void:
	if bool(rt.get("finished", false)):
		return
	rt["finished"] = true
	var def: BallDefinition = rt.def
	var slot: Dictionary = rt.slot
	_free_runtime_node(rt)
	slot["runtime"] = {}
	slot["state"] = "cooldown"
	var used_inst: BallInstance = rt.get("instance", null)
	var cd_mult: float = used_inst.get_reload_multiplier() if used_inst != null else 1.0
	var cd: float = maxf(0.05, def.special_cooldown * cd_mult)
	slot["timer_left"] = cd
	slot["timer_total"] = cd
	slot["ready_since"] = clock
	events.trigger("on_ball_expired", _payload(rt, str(rt.kind), {"reason": "consumed", "position": pos2}))


func _float(world_pos: Vector3, text: String, color: Color, scale: int = 2, duration: float = 0.7, kind: String = "") -> void:
	if combat != null and combat.has_method("_float"):
		combat._float(world_pos, text, color, scale, duration, kind)


# ---------------------------------------------------------------------------
# Aim preview + HUD views
# ---------------------------------------------------------------------------
func get_wall_limit(radius: float = 0.36) -> float:
	var half_lane: float = float(combat.get_lane_half_width()) if combat != null and combat.has_method("get_lane_half_width") else float(combat.LANE_HALF_WIDTH)
	return half_lane - Data.BALL_WALL_INSET - radius


func get_top_limit(radius: float = 0.36) -> float:
	var top_z: float = float(combat.get_ball_top_z()) if combat != null and combat.has_method("get_ball_top_z") else float(combat.BALL_TOP_Z)
	return top_z + radius


## Bottom return/miss line. Scroll mode follows the player; fixed mode keeps BALL_MISS_Z.
func get_miss_z() -> float:
	if combat != null and combat.has_method("get_ball_miss_z"):
		return float(combat.get_ball_miss_z())
	return float(combat.BALL_MISS_Z) if combat != null else 6.3


func build_aim_preview(origin: Vector2, dir: Vector2, radius: float = Data.AIM_PREVIEW_RADIUS, max_bounces: int = Data.AIM_PREVIEW_BOUNCES) -> PackedVector2Array:
	var points := PackedVector2Array()
	points.append(origin)
	if dir.length_squared() < 0.0001:
		return points
	var p: Vector2 = origin
	var d: Vector2 = dir.normalized()
	var limit: float = get_wall_limit(radius)
	var top_z: float = get_top_limit(radius)
	var bottom_z: float = get_miss_z()
	# Living enemy base polygons: the dotted line can reflect off their angled facets just like
	# real balls do (snapshot once per preview call; fixed orientation, no rotation in gameplay).
	var enemy_bases: Array = []
	if combat != null and combat.has_method("get_enemies"):
		for e in combat.get_enemies():
			if e == null or not is_instance_valid(e) or e.is_dead:
				continue
			var poly: PackedVector2Array = e.base_polygon_local
			if poly.size() >= 3:
				enemy_bases.append({
					"center": Vector2(float(e.position.x), float(e.position.z)),
					"poly": poly,
					"bound": HitShape.polygon_bounding_radius(poly),
				})
	for _step in maxi(1, max_bounces):
		var best_t: float = INF
		var best_n := Vector2.ZERO
		var hit_exit: bool = false
		if absf(d.x) > 0.0001:
			var wx: float = limit if d.x > 0.0 else -limit
			var tx: float = (wx - p.x) / d.x
			if tx > 0.0001 and tx < best_t:
				best_t = tx
				best_n = Vector2(-signf(d.x), 0.0)
				hit_exit = false
		if d.y < -0.0001:
			var tz: float = (top_z - p.y) / d.y
			if tz > 0.0001 and tz < best_t:
				best_t = tz
				best_n = Vector2(0.0, 1.0)
				hit_exit = false
		elif d.y > 0.0001:
			var tb: float = (bottom_z - p.y) / d.y
			if tb > 0.0001 and tb < best_t:
				best_t = tb
				best_n = Vector2(0.0, -1.0)
				hit_exit = true
		# Enemy bases: earliest swept-circle contact before the wall hit.
		for eb in enemy_bases:
			var ec: Vector2 = eb["center"]
			var rel: Vector2 = p - ec
			var bound: float = float(eb["bound"])
			if -rel.dot(d) + bound + radius < 0.0:
				continue
			if -rel.dot(d) - bound - radius > best_t:
				continue
			var sw: Dictionary = HitShape.sweep_circle_vs_polygon(rel, d, radius, eb["poly"])
			if sw.is_empty():
				continue
			var et: float = float(sw.get("t", INF))
			if et > 0.0005 and et < best_t:
				best_t = et
				best_n = Vector2(sw.get("normal", Vector2(0.0, 1.0))).normalized()
				hit_exit = false
		if best_t == INF:
			break
		p = p + d * best_t
		points.append(p)
		if hit_exit:
			break
		d = d.bounce(best_n).normalized()
	return points


func get_hud_slots() -> Array:
	var out: Array = []
	for slot in special_slots:
		var inst: BallInstance = slot.get("instance", null)
		if inst == null or inst.definition == null:
			out.append({"empty": true, "name": "空", "color": Color("#4d5680"), "ring_color": Color("#4d5680"), "state": "empty", "label": "空球槽", "ratio": 0.0, "active": false, "flash": 0.0, "level": 0, "kind": ""})
			continue
		var def: BallDefinition = inst.definition
		var st: String = str(slot.get("state", "ready"))
		var label: String = ""
		var ratio: float = 0.0
		var active: bool = st == "in_flight"
		if st == "ready":
			label = "接球！" if float(slot.get("flash", 0.0)) > 0.0 else "就緒"
			ratio = 1.0
		elif st == "in_flight":
			label = "飛行中"
			ratio = 1.0
		elif st == "reloading":
			label = "裝填 %.1f 秒" % float(slot.get("timer_left", 0.0))
			ratio = 1.0 - clampf(float(slot.get("timer_left", 0.0)) / maxf(0.001, float(slot.get("timer_total", 1.0))), 0.0, 1.0)
		elif st == "cooldown":
			label = "冷卻 %.1f 秒" % float(slot.get("timer_left", 0.0))
			ratio = 1.0 - clampf(float(slot.get("timer_left", 0.0)) / maxf(0.001, float(slot.get("timer_total", 1.0))), 0.0, 1.0)
		out.append({
			"empty": false,
			"name": def.display_name,
			"color": def.color,
			"ring_color": def.ring_color,
			"state": st,
			"label": label,
			"ratio": clampf(ratio, 0.0, 1.0),
			"active": active,
			"flash": float(slot.get("flash", 0.0)),
			"level": inst.level,
			"kind": def.id,
			"evolved": inst.evolved,
			"fusion": def.is_fusion,
			"display_name": inst.display_name(),
		})
	return out


func get_hud_small() -> Dictionary:
	var states: Array = []
	var ready: int = 0
	for slot in small_slots:
		var st: String = str(slot.get("state", "ready"))
		states.append(st)
		if st == "ready":
			ready += 1
	return {"total": small_slots.size(), "ready": ready, "states": states, "color": Data.ball(Data.SMALL_BALL_ID).color}
