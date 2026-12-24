class_name EnemyProjectileManager
extends RefCounted
## Pooled-free enemy projectile field: aimed thorns, boss fans and radial rings.
## All hits go through unified DamageInfo + CombatEvents (never raw HP edits).

const Data = preload("res://scripts/combat/combat_data.gd")
const PixelArt = preload("res://scripts/combat/pixel_art.gd")

const MAX_PROJECTILES := 140
const HIT_RADIUS := 0.48
const HOVER_Y := 0.86

var combat = null
var entries: Array = []
var _serial: int = 0


func reset(combat_ref) -> void:
	clear()
	combat = combat_ref
	_serial = 0


func clear() -> void:
	for e in entries:
		var node = e.get("node", null)
		if node != null and is_instance_valid(node):
			node.queue_free()
	entries.clear()


func count() -> int:
	return entries.size()


func _make_node(color: Color, radius: float) -> Node3D:
	var root := Node3D.new()
	root.name = "EnemyProjectile"
	var r: float = maxf(0.08, radius)
	var mat := PixelArt.material(color, {"emission": color, "energy": 2.4, "tex": "speckle", "roughness": 0.3})
	var core := PixelArt.add_mesh(root, PixelArt.sphere(r, 8, 4), mat, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.0, 1.0), "Core")
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tip := PixelArt.add_mesh(root, PixelArt.cone(r * 0.7, r * 2.2, 4), mat, Vector3(0, 0, -r * 1.2), Vector3(90, 0, 0), Vector3.ONE, "Tip")
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow_mat := PixelArt.glow_material("glow_soft", Color(color.r, color.g, color.b, 0.42), {"vertex_color": false, "billboard": true, "mipmaps": false, "priority": 2})
	var qm := QuadMesh.new()
	qm.size = Vector2(r * 6.0, r * 6.0)
	qm.material = glow_mat
	var halo := MeshInstance3D.new()
	halo.name = "Halo"
	halo.mesh = qm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)
	return root


## Fire a pattern from origin (XZ) toward target (XZ). Returns number of projectiles spawned.
func fire_pattern(origin: Vector2, target: Vector2, spec: Dictionary, damage_value: float, source: String, source_uid: int, default_color: Color = Color("#ff7a5c")) -> int:
	if combat == null or str(combat.state) != "playing":
		return 0
	var pattern: String = str(spec.get("pattern", "aimed"))
	var count: int = maxi(1, int(spec.get("count", 1)))
	var speed: float = float(spec.get("speed", 5.4))
	var lifetime: float = float(spec.get("lifetime", 6.0))
	var radius: float = float(spec.get("radius", 0.24))
	var spread_rad: float = deg_to_rad(float(spec.get("spread_deg", 0.0)))
	var color: Color = spec.get("color", default_color)
	var to_target: Vector2 = target - origin
	var base_dir: Vector2 = to_target.normalized() if to_target.length_squared() > 0.0001 else Vector2(0, 1)
	var dirs: Array = []
	if pattern == "ring":
		for i in count:
			var ang: float = TAU * float(i) / float(count)
			dirs.append(Vector2(cos(ang), sin(ang)))
	elif pattern == "fan":
		if count <= 1:
			dirs.append(base_dir)
		else:
			for i in count:
				var u: float = float(i) / float(count - 1) - 0.5
				dirs.append(base_dir.rotated(u * spread_rad).normalized())
	else:
		# aimed: single precise bolt (or a slight jittered volley when count > 1)
		var jitter_rad: float = deg_to_rad(5.0)
		for i in count:
			var off: float = 0.0 if count <= 1 else (float(i) / float(count - 1) - 0.5) * jitter_rad * 2.0
			dirs.append(base_dir.rotated(off).normalized())

	var spawned: int = 0
	for dir in dirs:
		if entries.size() >= MAX_PROJECTILES:
			break
		var node: Node3D = _make_node(color, radius)
		combat.effects_root.add_child(node)
		var start: Vector2 = origin + dir * 0.46
		node.position = Vector3(start.x, HOVER_Y, start.y)
		var entry: Dictionary = {
			"node": node,
			"pos": start,
			"vel": dir * speed,
			"dir": dir,
			"age": 0.0,
			"life": lifetime,
			"damage": damage_value,
			"source": source,
			"source_uid": source_uid,
			"radius": radius,
			"color": color,
			"phase": float(_serial) * 1.37,
		}
		entries.append(entry)
		spawned += 1
		_serial += 1
	if spawned > 0 and combat.events != null:
		combat.events.trigger("on_enemy_projectile_fired", {
			"source": source, "source_uid": source_uid, "pattern": pattern,
			"count": spawned, "origin": origin, "damage": damage_value, "color": color,
		})
	return spawned


func update(delta: float) -> void:
	if combat == null or str(combat.state) != "playing":
		return
	if entries.is_empty():
		return
	var player = combat.player
	if player == null:
		return
	var ppos := Vector2(float(player.position.x), float(player.position.z))
	var lane_half: float = combat.get_lane_half_width() if combat.has_method("get_lane_half_width") else float(combat.LANE_HALF_WIDTH)

	for i in range(entries.size() - 1, -1, -1):
		var e: Dictionary = entries[i]
		var node = e.get("node", null)
		if node == null or not is_instance_valid(node):
			entries.remove_at(i)
			continue
		e.age = float(e.age) + delta
		var pos: Vector2 = e.pos + e.vel * delta
		e.pos = pos
		# keep the projectile node alive while it travels
		var bob: float = sin(float(e.age) * 11.0 + float(e.phase)) * 0.05
		node.position = Vector3(pos.x, HOVER_Y + bob, pos.y)
		node.rotation.y += delta * 5.0

		# out of bounds / expired
		var top_cleanup_z: float = float(combat.get_ball_top_z()) if combat.has_method("get_ball_top_z") else float(combat.BALL_TOP_Z)
		var miss_cleanup_z: float = float(combat.get_ball_miss_z()) if combat.has_method("get_ball_miss_z") else float(combat.BALL_MISS_Z)
		if float(e.age) >= float(e.life) or pos.y > miss_cleanup_z + 0.4 or pos.y < top_cleanup_z - 2.4 or absf(pos.x) > lane_half + 1.2:
			_free_entry(i)
			continue

		# player contact -> unified DamageInfo
		if bool(player.alive) and str(combat.state) == "playing":
			var hit_r: float = HIT_RADIUS + float(e.radius) * 0.5
			if pos.distance_to(ppos) <= hit_r:
				var info: Dictionary = combat.events.make_damage({
					"source": str(e.source), "source_uid": int(e.source_uid),
					"base_damage": float(e.damage), "multiplier": 1.0, "is_critical": false,
					"tags": ["enemy", "projectile", "ranged"], "status_effects": [],
					"aoe_radius": 0.0, "knockback": Vector2.ZERO, "origin": pos,
				})
				combat.events.trigger("on_enemy_projectile_hit", {
					"source": str(e.source), "source_uid": int(e.source_uid),
					"position": pos, "damage_info": info,
				})
				_free_entry(i)
				combat.damage_player_info(info)
				# game over / victory may have cleared the field during the callback
				if entries.is_empty() or str(combat.state) != "playing":
					return


func _free_entry(index: int) -> void:
	var e: Dictionary = entries[index]
	var node = e.get("node", null)
	if node != null and is_instance_valid(node):
		node.queue_free()
	entries.remove_at(index)
