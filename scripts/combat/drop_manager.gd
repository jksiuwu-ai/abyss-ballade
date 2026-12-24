class_name DropManager
extends RefCounted
## Phase 2 XP gems + Phase 5 run drops: gold coins, material shards (ember / frost / void)
## and occasional heal motes. Everything on the floor flies to the player once inside
## magnet range (stats.pickup_radius * 2.5) and is collected on contact.
## Drop tables live in CombatData.ENEMY_DEFS[kind].drops (parsed by EnemyDefinition).
##   - gold      -> upgrade_manager.gold (scaled by stats.gold_find_mult)
##   - material  -> combat.materials[id] (run tally, banked at settlement)
##   - heal      -> player.heal(amount)
## XP gems keep their original gem_count() / total_value() / total_collected API.

const Data = preload("res://scripts/combat/combat_data.gd")
const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const Fx = preload("res://scripts/combat/fx.gd")

const MAX_GEMS := 200
const GEM_COLOR := Color("#6ff2ff")
const GEM_CORE_COLOR := Color("#d9fbff")
const MAGNET_MULT := 2.5
const COLLECT_RADIUS := 0.5
const SPIN_SPEED := 2.8

# Phase 5 pickup tuning (values from CombatData where they are shared with data / tests)
const GOLD_SPIN_SPEED := 3.6
const SHARD_SPIN_SPEED := 2.3
const HEAL_BOB_SPEED := 3.4
const PICKUP_Y := 0.06

var combat = null
var gems: Array = []
var gold_coins: Array = []
var shards: Array = []
var heal_motes: Array = []

# XP gem counters (kept from Phase 2)
var total_spawned: int = 0
var total_collected: int = 0

# Phase 5 counters (used by settlement / HUD / tests)
var total_gold_spawned: int = 0
var total_gold_collected: int = 0
var gold_coins_collected: int = 0
var total_materials_spawned: int = 0
var total_materials_collected: int = 0
var shards_by_material: Dictionary = {}
var total_heals_spawned: int = 0
var total_heals_collected: int = 0
var total_healed: float = 0.0
var total_random_heal_orbs_spawned: int = 0
var heal_orb_pity: int = 0

var _collect_fx_t: float = 0.0
var _gold_fx_t: float = 0.0
var _mat_fx_t: float = 0.0
var _heal_fx_t: float = 0.0
var _spawn_seq: int = 0
var _rng := RandomNumberGenerator.new()
var _pooled_pickups: Dictionary = {}  # scroll-mode pickup node free lists by visual key


func _scroll_mode() -> bool:
	return combat != null and combat.has_method("is_scroll_mode") and bool(combat.is_scroll_mode())


func _scroll_dz() -> float:
	if _scroll_mode() and combat.has_method("get_scroll_dz"):
		return float(combat.get_scroll_dz())
	return 0.0


func _despawn_z() -> float:
	if _scroll_mode() and combat.has_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			# Keep pickups alive through the live zoomed/expanded battlefield and just past the exit line.
			return float(sm.escape_z) + 0.15
	return 100000.0


func _spawn_clamp_z(z: float) -> float:
	if _scroll_mode() and combat.has_method("get_scroll_manager"):
		var sm = combat.get_scroll_manager()
		if sm != null:
			return clampf(z, float(sm.get_spawn_z()) + 0.2, float(sm.escape_z) - 0.05)
	return clampf(z, -13.4, 4.2)


func _take_pickup_node(key: String):
	var arr = _pooled_pickups.get(key, [])
	while not arr.is_empty():
		var n = arr.pop_back()
		if n != null and is_instance_valid(n):
			return n
	return null


func _spawn_pickup_node(key: String, kind: String, p: Vector2, phase: float, material_id: String = "") -> Node3D:
	var node = _take_pickup_node(key) if _scroll_mode() else null
	if node != null:
		node.position = Vector3(p.x, 0.0, p.y)
		node.rotation = Vector3.ZERO
		node.visible = true
		return node
	match kind:
		"gem":
			node = _make_gem_node(p, phase)
		"gold":
			node = _make_gold_node(p, phase)
		"shard":
			node = _make_shard_node(p, phase, material_id)
		_:
			node = _make_heal_node(p, phase)
	combat.effects_root.add_child(node)
	return node


func _release_pickup_node(node, key: String) -> void:
	if node == null or not is_instance_valid(node):
		return
	if _scroll_mode():
		node.visible = false
		var arr: Array = _pooled_pickups.get(key, [])
		if arr.size() < 48:
			arr.append(node)
			_pooled_pickups[key] = arr
			return
	if node.get_parent() != null:
		node.queue_free()


func _flush_pickup_pool() -> void:
	for k in _pooled_pickups.keys():
		for n in _pooled_pickups[k]:
			if n != null and is_instance_valid(n):
				n.queue_free()
	_pooled_pickups.clear()


func pooled_pickup_count() -> int:
	var n: int = 0
	for k in _pooled_pickups.keys():
		n += (_pooled_pickups[k] as Array).size()
	return n


func reset(combat_ref) -> void:
	clear()
	combat = combat_ref
	total_spawned = 0
	total_collected = 0
	total_gold_spawned = 0
	total_gold_collected = 0
	gold_coins_collected = 0
	total_materials_spawned = 0
	total_materials_collected = 0
	shards_by_material = Data.empty_materials()
	total_heals_spawned = 0
	total_heals_collected = 0
	total_healed = 0.0
	total_random_heal_orbs_spawned = 0
	heal_orb_pity = 0
	_collect_fx_t = 0.0
	_gold_fx_t = 0.0
	_mat_fx_t = 0.0
	_heal_fx_t = 0.0
	_spawn_seq = 0
	_rng.seed = int(Data.DROP_RNG_SEED)


func set_drop_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func clear() -> void:
	for arr in [gems, gold_coins, shards, heal_motes]:
		for g in arr:
			var node = g.get("node", null)
			if node != null and is_instance_valid(node):
				node.queue_free()
		arr.clear()
	_flush_pickup_pool()


func gem_count() -> int:
	return gems.size()


func total_value() -> int:
	var sum: int = 0
	for g in gems:
		if bool(g.get("collected", false)):
			continue
		sum += int(g.get("value", 0))
	return sum


func gold_count() -> int:
	return gold_coins.size()


func gold_on_floor() -> int:
	var sum: int = 0
	for g in gold_coins:
		sum += int(g.get("value", 0))
	return sum


func shard_count() -> int:
	return shards.size()


func materials_on_floor() -> Dictionary:
	var out: Dictionary = Data.empty_materials()
	for g in shards:
		var id: String = str(g.get("kind", ""))
		out[id] = int(out.get(id, 0)) + int(g.get("amount", 1))
	return out


func heal_count() -> int:
	return heal_motes.size()


func heal_on_floor() -> float:
	var sum: float = 0.0
	for g in heal_motes:
		sum += float(g.get("value", 0.0))
	return sum


func pickup_count() -> int:
	return gold_coins.size() + shards.size() + heal_motes.size()


# ---------------------------------------------------------------------------
# Floor bounds
# ---------------------------------------------------------------------------
func _lane_lim() -> float:
	if combat != null and combat.has_method("get_lane_half_width"):
		return maxf(1.2, float(combat.get_lane_half_width()) - 0.78)
	return 3.72


func _clamp_floor(p: Vector2) -> Vector2:
	var lim: float = _lane_lim()
	return Vector2(clampf(p.x, -lim, lim), _spawn_clamp_z(p.y))


func _scatter_pos(pos: Vector2, i: int, count: int, radius: float, z_scale: float = 0.72) -> Vector2:
	var ang: float = TAU * float(i) / float(maxi(1, count)) + float(_spawn_seq) * 0.83
	var r: float = radius * (0.62 + 0.3 * float(i % 3))
	return _clamp_floor(Vector2(pos.x + cos(ang) * r, pos.y + sin(ang) * r * z_scale))


# ---------------------------------------------------------------------------
# Visuals (original procedural primitives in the existing pixel style)
# ---------------------------------------------------------------------------
func _glow_quad(root: Node3D, pos: Vector3, color: Color, size: float, alpha: float, node_name: String) -> void:
	var glow_mat := PixelArt.glow_material("glow_soft", Color(color.r, color.g, color.b, alpha), {"vertex_color": false, "billboard": true, "mipmaps": false, "priority": 2})
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.material = glow_mat
	var glow := MeshInstance3D.new()
	glow.name = node_name
	glow.mesh = qm
	glow.position = pos
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow)


func _make_gem_node(pos: Vector2, phase: float) -> Node3D:
	var root := Node3D.new()
	root.name = "XpGem"
	root.position = Vector3(pos.x, 0.0, pos.y)
	var mat := PixelArt.material(GEM_COLOR, {"emission": GEM_COLOR, "energy": 1.5, "tex": "speckle", "roughness": 0.35})
	var core := PixelArt.add_mesh(root, PixelArt.sphere(0.16, 6, 3), mat, Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(1.0, 1.35, 1.0), "GemCore")
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core_mat := PixelArt.material(GEM_CORE_COLOR, {"emission": GEM_CORE_COLOR, "energy": 2.1, "tex": "speckle", "roughness": 0.3})
	var tip := PixelArt.add_mesh(root, PixelArt.cone(0.10, 0.26, 4), core_mat, Vector3(0, 0.86, 0), Vector3.ZERO, Vector3.ONE, "GemTip")
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow_quad(root, Vector3(0, 0.55, 0), GEM_COLOR, 0.85, 0.36, "GemGlow")
	root.set_meta("phase", phase)
	return root


## Gold coin: upright faceted disc with a bright inner stamp and warm glow.
func _make_gold_node(pos: Vector2, phase: float) -> Node3D:
	var root := Node3D.new()
	root.name = "GoldCoin"
	root.position = Vector3(pos.x, 0.0, pos.y)
	var col: Color = Data.DROP_GOLD_COLOR
	var mat := PixelArt.material(col, {"emission": col, "energy": 1.15, "metallic": 0.55, "roughness": 0.32, "tex": "speckle"})
	var coin := PixelArt.add_mesh(root, PixelArt.cylinder(0.20, 0.20, 0.055, 8), mat, Vector3(0, 0.56, 0), Vector3(90, 0, 0), Vector3(1.0, 1.0, 1.0), "CoinBody")
	coin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core: Color = Data.DROP_GOLD_CORE_COLOR
	var core_mat := PixelArt.material(core, {"emission": core, "energy": 2.2, "roughness": 0.3, "tex": "speckle"})
	var stamp := PixelArt.add_mesh(root, PixelArt.cylinder(0.105, 0.105, 0.075, 4), core_mat, Vector3(0, 0.56, 0), Vector3(90, 0, 0), Vector3.ONE, "CoinStamp")
	stamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow_quad(root, Vector3(0, 0.56, 0), col, 1.0, 0.34, "CoinGlow")
	root.set_meta("phase", phase)
	return root


## Material shard: floating four-sided crystal (two mirrored cones) in the shard's colour.
func _make_shard_node(pos: Vector2, phase: float, material_id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "MaterialShard_" + material_id
	root.position = Vector3(pos.x, 0.0, pos.y)
	var col: Color = Data.material_color(material_id)
	var mat := PixelArt.material(col, {"emission": col, "energy": 1.6, "roughness": 0.3, "tex": "speckle"})
	var top := PixelArt.add_mesh(root, PixelArt.cone(0.17, 0.36, 4), mat, Vector3(0, 0.64, 0), Vector3.ZERO, Vector3(0.85, 1.0, 0.85), "ShardTop")
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bottom := PixelArt.add_mesh(root, PixelArt.cone(0.17, 0.26, 4), mat, Vector3(0, 0.33, 0), Vector3(180, 0, 0), Vector3(0.85, 1.0, 0.85), "ShardBottom")
	bottom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core: Color = col.lightened(0.55)
	var core_mat := PixelArt.material(core, {"emission": core, "energy": 2.4, "tex": "speckle", "roughness": 0.25})
	var glint := PixelArt.add_mesh(root, PixelArt.sphere(0.065, 5, 3), core_mat, Vector3(0, 0.52, 0), Vector3.ZERO, Vector3(1.0, 1.5, 1.0), "ShardGlint")
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow_quad(root, Vector3(0, 0.52, 0), col, 1.15, 0.4, "ShardGlow")
	root.set_meta("phase", phase)
	return root


## Heal mote: green heart-lantern bead with a pale medical cross.
func _make_heal_node(pos: Vector2, phase: float) -> Node3D:
	var root := Node3D.new()
	root.name = "HealMote"
	root.position = Vector3(pos.x, 0.0, pos.y)
	var col: Color = Data.DROP_HEAL_COLOR
	var mat := PixelArt.material(col, {"emission": col, "energy": 1.7, "roughness": 0.34, "tex": "speckle"})
	var bead := PixelArt.add_mesh(root, PixelArt.sphere(0.23, 6, 4), mat, Vector3(0, 0.62, 0), Vector3.ZERO, Vector3(1.0, 1.0, 1.0), "HealBead")
	bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core: Color = Data.DROP_HEAL_CORE_COLOR
	var core_mat := PixelArt.material(core, {"emission": core, "energy": 1.85, "roughness": 0.25, "tex": "speckle"})
	var cross_v := PixelArt.add_mesh(root, PixelArt.box(Vector3(0.10, 0.28, 0.10)), core_mat, Vector3(0, 0.62, 0), Vector3(0, 0, 0), Vector3.ONE, "HealCrossV")
	cross_v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cross_h := PixelArt.add_mesh(root, PixelArt.box(Vector3(0.28, 0.10, 0.10)), core_mat, Vector3(0, 0.62, 0), Vector3(0, 0, 0), Vector3.ONE, "HealCrossH")
	cross_h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow_quad(root, Vector3(0, 0.62, 0), col, 1.75, 0.54, "HealGlow")
	root.set_meta("phase", phase)
	return root


# ---------------------------------------------------------------------------
# XP gems (Phase 2 behaviour preserved)
# ---------------------------------------------------------------------------
func _spawn_entries(pos: Vector2, value: int) -> void:
	if value <= 0:
		return
	# Split chunky awards into a few readable gems, keeping their total value.
	var count: int = 1
	if value >= 30:
		count = 5
	elif value >= 12:
		count = 3
	elif value >= 6:
		count = 2
	count = mini(count, value)
	if gems.size() >= MAX_GEMS:
		# Merge overflow into the newest gem so no XP is ever lost.
		if not gems.is_empty():
			gems[gems.size() - 1]["value"] = int(gems[gems.size() - 1].get("value", 0)) + value
			return
	for i in count:
		var share: int = int(value / count) + (1 if i < value % count else 0)
		var ang: float = TAU * float(i) / float(max(1, count)) + float(total_spawned) * 0.71
		var scatter: float = 0.22 + 0.16 * float(i % 3)
		var lane_lim: float = float(combat.get_lane_half_width()) - 0.78 if combat != null and combat.has_method("get_lane_half_width") else 3.72
		var p := Vector2(clampf(pos.x + cos(ang) * scatter, -lane_lim, lane_lim), _spawn_clamp_z(pos.y + sin(ang) * scatter))
		var phase: float = float(total_spawned) * 1.37
		var node: Node3D = _spawn_pickup_node("gem", "gem", p, phase)
		gems.append({
			"node": node,
			"pos": p,
			"value": share,
			"vel": Vector2(cos(ang), sin(ang)) * (1.4 + 0.5 * float(i % 2)),
			"age": 0.0,
			"magnet": false,
			"magnet_age": 0.0,
			"phase": phase,
			"collected": false,
		})
		total_spawned += 1


func spawn_xp(pos: Vector2, amount: int) -> void:
	if combat == null or amount <= 0:
		return
	_spawn_entries(pos, amount)


# ---------------------------------------------------------------------------
# Phase 5 drops: gold coins, material shards, heal motes
# ---------------------------------------------------------------------------
## Spawn gold coins whose values sum to `amount`, split across `chunks` coins.
func spawn_gold(pos: Vector2, amount: int, chunks: int = 1) -> void:
	if combat == null or amount <= 0:
		return
	var n: int = clampi(chunks, 1, maxi(1, amount))
	for i in n:
		var share: int = int(amount / n) + (1 if i < amount % n else 0)
		if share <= 0:
			continue
		total_gold_spawned += share
		if gold_coins.size() >= int(Data.DROP_MAX_GOLD):
			# Merge overflow into the newest coin so no gold is ever lost.
			if not gold_coins.is_empty():
				gold_coins[gold_coins.size() - 1]["value"] = int(gold_coins[gold_coins.size() - 1].get("value", 0)) + share
			continue
		_spawn_seq += 1
		var p: Vector2 = _scatter_pos(pos, i, n, 0.34)
		var phase: float = float(_spawn_seq) * 1.61 + float(i) * 0.9
		var node: Node3D = _spawn_pickup_node("gold", "gold", p, phase)
		var ang: float = TAU * float(i) / float(maxi(1, n)) + float(_spawn_seq) * 0.61
		gold_coins.append({
			"node": node, "pos": p, "value": share,
			"vel": Vector2(cos(ang), sin(ang)) * (1.5 + 0.45 * float(i % 2)),
			"age": 0.0, "magnet": false, "magnet_age": 0.0, "phase": phase, "collected": false,
		})


## Spawn `count` material shards of one material id (ember_shard / frost_shard / void_ash).
func spawn_material(pos: Vector2, material_id: String, count: int = 1) -> void:
	if combat == null or count <= 0 or not Data.MATERIAL_IDS.has(material_id):
		return
	if shards.size() >= int(Data.DROP_MAX_MATERIALS):
		# Merge into an existing shard of the same material, else give up the overflow.
		for g in shards:
			if str(g.get("kind", "")) == material_id:
				g["amount"] = int(g.get("amount", 1)) + count
				total_materials_spawned += count
				return
		return
	_spawn_seq += 1
	var p: Vector2 = _scatter_pos(pos, _spawn_seq % 4, 4, 0.42)
	var phase: float = float(_spawn_seq) * 1.93
	var node: Node3D = _spawn_pickup_node("shard_" + material_id, "shard", p, phase, material_id)
	shards.append({
		"node": node, "pos": p, "kind": material_id, "amount": count,
		"vel": Vector2(cos(float(_spawn_seq) * 1.7), sin(float(_spawn_seq) * 1.7)) * 1.35,
		"age": 0.0, "magnet": false, "magnet_age": 0.0, "phase": phase, "collected": false,
	})
	total_materials_spawned += count


## Spawn heal motes (split into `chunks` motes) worth `amount` HP in total.
func spawn_heal(pos: Vector2, amount: float, chunks: int = 1) -> void:
	if combat == null or amount <= 0.0:
		return
	var n: int = clampi(chunks, 1, 6)
	for i in n:
		var share: float = amount / float(n)
		if share <= 0.0:
			continue
		total_heals_spawned += 1
		if heal_motes.size() >= int(Data.DROP_MAX_HEALS):
			if not heal_motes.is_empty():
				heal_motes[heal_motes.size() - 1]["value"] = float(heal_motes[heal_motes.size() - 1].get("value", 0.0)) + share
			continue
		_spawn_seq += 1
		var p: Vector2 = _scatter_pos(pos, i, n, 0.38)
		var phase: float = float(_spawn_seq) * 2.11
		var node: Node3D = _spawn_pickup_node("heal", "heal", p, phase)
		var ang: float = TAU * float(i) / float(maxi(1, n)) + float(_spawn_seq) * 0.47
		heal_motes.append({
			"node": node, "pos": p, "value": share,
			"vel": Vector2(cos(ang), sin(ang)) * 1.25,
			"age": 0.0, "magnet": false, "magnet_age": 0.0, "phase": phase, "collected": false,
		})


func _roll_material_id() -> String:
	var roll: float = _rng.randf()
	var acc: float = 0.0
	for mid in Data.MATERIAL_IDS:
		acc += float(Data.MATERIAL_WEIGHTS.get(mid, 0.0))
		if roll <= acc:
			return str(mid)
	return str(Data.MATERIAL_IDS[Data.MATERIAL_IDS.size() - 1])


## Roll an enemy's drop table without spawning anything. Pure data + deterministic RNG.
## Returns {"gold": int, "gold_chunks": int, "materials": {id: count}, "heal": float, "heal_chunks": int}.
func roll_drops(def: EnemyDefinition) -> Dictionary:
	var out := {"gold": 0, "gold_chunks": 1, "materials": {}, "heal": 0.0, "heal_chunks": 1}
	if def == null:
		return out
	if def.gold_max > 0 and def.gold_max >= def.gold_min:
		out["gold"] = _rng.randi_range(maxi(0, def.gold_min), def.gold_max)
		out["gold_chunks"] = clampi(def.gold_chunks, 1, maxi(1, int(out["gold"])))
	if def.material_chance > 0.0 and _rng.randf() < def.material_chance:
		var lo: int = maxi(1, def.material_min)
		var hi: int = maxi(lo, def.material_max)
		var count: int = _rng.randi_range(lo, hi)
		for i in count:
			var mid: String = _roll_material_id()
			out["materials"][mid] = int(out["materials"].get(mid, 0)) + 1
	if def.heal_chance > 0.0 and def.heal_amount > 0.0 and _rng.randf() < def.heal_chance:
		out["heal"] = def.heal_amount
		out["heal_chunks"] = clampi(def.heal_chunks, 1, 6)
	return out


func _player_hurting() -> bool:
	if combat == null or combat.player == null:
		return false
	return bool(combat.player.alive) and float(combat.player.hp) < float(combat.player.max_hp) - 0.01


func _random_heal_orb_amount() -> float:
	if combat == null or combat.player == null:
		return float(Data.HEAL_ORB_MIN_HEAL)
	var pct_amount: float = float(combat.player.max_hp) * float(Data.HEAL_ORB_HEAL_PERCENT)
	return maxf(float(Data.HEAL_ORB_MIN_HEAL), ceilf(pct_amount))


## Random heal orb on non-boss kills while hurt; pity guarantees one within HEAL_ORB_PITY_KILLS.
func _try_spawn_random_heal_orb(pos: Vector2, is_elite: bool, rolled: Dictionary) -> bool:
	heal_orb_pity += 1
	var chance: float = float(Data.HEAL_ORB_ELITE_CHANCE) if is_elite else float(Data.HEAL_ORB_NORMAL_CHANCE)
	var pity: bool = heal_orb_pity >= int(Data.HEAL_ORB_PITY_KILLS)
	if not pity and _rng.randf() >= chance:
		return false
	var amount: float = _random_heal_orb_amount()
	spawn_heal(pos, amount, 1)
	total_random_heal_orbs_spawned += 1
	heal_orb_pity = 0
	rolled["heal"] = amount
	rolled["heal_chunks"] = 1
	rolled["random_heal_orb"] = true
	rolled["heal_pity_trigger"] = pity
	if combat != null and combat.events != null:
		combat.events.trigger("on_heal_orb_dropped", {
			"position": pos, "amount": amount, "elite": is_elite, "pity": pity,
			"total_random": total_random_heal_orbs_spawned,
		})
	return true


## Roll the drop table and spawn XP gems + rolled gold / material / heal pickups at `pos`.
func spawn_enemy_drops(def: EnemyDefinition, pos: Vector2, is_elite: bool = false) -> Dictionary:
	if combat == null or def == null:
		return {}
	# XP gems first (identical split rules to Phase 2).
	if def.xp > 0:
		spawn_xp(pos, def.xp)
	var rolled: Dictionary = roll_drops(def)
	if int(rolled.gold) > 0:
		spawn_gold(pos, int(rolled.gold), int(rolled.gold_chunks))
	var mats: Dictionary = rolled.materials
	for mid in mats.keys():
		spawn_material(pos, str(mid), int(mats[mid]))
	var hurt: bool = _player_hurting()
	if float(rolled.heal) > 0.0 and hurt:
		spawn_heal(pos, float(rolled.heal), int(rolled.heal_chunks))
		heal_orb_pity = 0
	elif hurt and not def.boss:
		_try_spawn_random_heal_orb(pos, is_elite, rolled)
	return rolled


# ---------------------------------------------------------------------------
# Update / magnet / collect
# ---------------------------------------------------------------------------
func update(delta: float) -> void:
	if combat == null or str(combat.state) != "playing":
		return
	if gems.is_empty() and gold_coins.is_empty() and shards.is_empty() and heal_motes.is_empty():
		return
	var stats = combat.stats
	var player = combat.player
	if stats == null or player == null or not bool(player.alive):
		return
	var ppos := Vector2(float(player.position.x), float(player.position.z))
	var magnet_r: float = float(stats.pickup_radius) * MAGNET_MULT
	_collect_fx_t = maxf(0.0, _collect_fx_t - delta)
	_gold_fx_t = maxf(0.0, _gold_fx_t - delta)
	_mat_fx_t = maxf(0.0, _mat_fx_t - delta)
	_heal_fx_t = maxf(0.0, _heal_fx_t - delta)
	_update_gems(delta, ppos, magnet_r)
	if not gold_coins.is_empty():
		_update_pickups(gold_coins, delta, ppos, magnet_r, "gold")
	if not shards.is_empty():
		_update_pickups(shards, delta, ppos, magnet_r, "material")
	if not heal_motes.is_empty():
		_update_pickups(heal_motes, delta, ppos, magnet_r, "heal")


func _update_gems(delta: float, ppos: Vector2, magnet_r: float) -> void:
	for i in range(gems.size() - 1, -1, -1):
		var g: Dictionary = gems[i]
		var node = g.get("node", null)
		if node == null or not is_instance_valid(node):
			gems.remove_at(i)
			continue
		g.age = float(g.age) + delta
		var p: Vector2 = g.pos
		var d: float = p.distance_to(ppos)
		if not bool(g.magnet) and d <= magnet_r:
			g.magnet = true
		if bool(g.magnet):
			g.magnet_age = float(g.magnet_age) + delta
			var pull_speed: float = minf(32.0, 7.5 + float(g.magnet_age) * 26.0)
			p = p.move_toward(ppos, pull_speed * delta)
			# slight swirl while flying in so streams of gems read clearly
			var side: Vector2 = (ppos - p).normalized().orthogonal()
			p += side * sin(float(g.age) * 9.0 + float(g.phase)) * 0.35 * delta
			g.pos = p
			if p.distance_to(ppos) <= COLLECT_RADIUS:
				g.collected = true
				total_collected += int(g.value)
				var xp_mult: float = float(combat.stats.xp_gain_mult) if combat.stats != null else 1.0
				var gained: float = float(int(g.value)) * xp_mult
				combat.upgrade_manager.add_xp(gained)
				if combat.events != null:
					combat.events.trigger("on_xp_collected", {"value": int(g.value), "gained": gained, "total": total_collected})
				if _collect_fx_t <= 0.0:
					_collect_fx_t = 0.055
					Fx.burst(combat.effects_root, Vector3(ppos.x, 1.15, ppos.y), GEM_COLOR, 4, 1.8, 0.22, 0.26, -2.5, "spark")
					combat._sfx("xp", 1.0 + fmod(float(total_collected) * 0.03, 0.25))
				_release_pickup_node(node, "gem")
				gems.remove_at(i)
				continue
		else:
			# little scatter hop then settle
			var vel: Vector2 = g.vel
			p += vel * delta
			vel *= exp(-5.5 * delta)
			g.vel = vel
			var lane_lim2: float = float(combat.get_lane_half_width()) - 0.78 if combat.has_method("get_lane_half_width") else 3.72
			p.x = clampf(p.x, -lane_lim2, lane_lim2)
			if _scroll_mode():
				# Scroll carrier drifts non-magnet pickups toward the warden; despawn/recycle past line.
				p.y += _scroll_dz()
				if p.y >= _despawn_z():
					_release_pickup_node(node, "gem")
					gems.remove_at(i)
					continue
			else:
				p.y = clampf(p.y, -13.4, 4.25)
			g.pos = p
		# keep visual synced (bobbing + spin)
		node.position = Vector3(p.x, 0.0, p.y)
		node.rotation.y = float(g.phase) + float(g.age) * SPIN_SPEED * (2.2 if bool(g.magnet) else 1.0)
		node.position.y = 0.08 + 0.07 * sin(float(g.age) * 4.2 + float(g.phase))


func _pickup_spin(group: String) -> float:
	match group:
		"gold":
			return GOLD_SPIN_SPEED
		"material":
			return SHARD_SPIN_SPEED
		_:
			return 0.9


func _pickup_key(group: String, g: Dictionary) -> String:
	if group == "material":
		return "shard_" + str(g.get("kind", "ember_shard"))
	return group


func _update_pickups(list: Array, delta: float, ppos: Vector2, magnet_r: float, group: String) -> void:
	var spin: float = _pickup_spin(group)
	for i in range(list.size() - 1, -1, -1):
		var g: Dictionary = list[i]
		var node = g.get("node", null)
		if node == null or not is_instance_valid(node):
			list.remove_at(i)
			continue
		g.age = float(g.age) + delta
		var p: Vector2 = g.pos
		var d: float = p.distance_to(ppos)
		if not bool(g.magnet) and d <= magnet_r:
			g.magnet = true
		if bool(g.magnet):
			g.magnet_age = float(g.magnet_age) + delta
			var pull_speed: float = minf(34.0, 8.0 + float(g.magnet_age) * 28.0)
			p = p.move_toward(ppos, pull_speed * delta)
			var side: Vector2 = (ppos - p).normalized().orthogonal()
			p += side * sin(float(g.age) * 9.0 + float(g.phase)) * 0.32 * delta
			g.pos = p
			if p.distance_to(ppos) <= float(Data.DROP_COLLECT_RADIUS):
				g.collected = true
				_collect_pickup(g, group, ppos)
				_release_pickup_node(node, _pickup_key(group, g))
				list.remove_at(i)
				continue
		else:
			var vel: Vector2 = g.vel
			p += vel * delta
			vel *= exp(-5.8 * delta)
			g.vel = vel
			if _scroll_mode():
				p.y += _scroll_dz()
				var lim_scr: float = _lane_lim()
				p.x = clampf(p.x, -lim_scr, lim_scr)
				if p.y >= _despawn_z():
					_release_pickup_node(node, _pickup_key(group, g))
					list.remove_at(i)
					continue
			else:
				p = _clamp_floor(p)
			g.pos = p
		node.position = Vector3(p.x, 0.0, p.y)
		node.rotation.y = float(g.phase) + float(g.age) * spin * (2.2 if bool(g.magnet) else 1.0)
		var bob_amp: float = 0.10 if group == "heal" else 0.07
		var bob_rate: float = HEAL_BOB_SPEED if group == "heal" else 4.4
		node.position.y = PICKUP_Y + 0.04 + bob_amp * sin(float(g.age) * bob_rate + float(g.phase))


func _collect_pickup(g: Dictionary, group: String, ppos: Vector2) -> void:
	if combat == null:
		return
	var pos: Vector2 = g.pos
	var ev = combat.events
	match group:
		"gold":
			var base_value: int = int(g.value)
			var mult: float = float(combat.stats.gold_find_mult) if combat.stats != null else 1.0
			var gain: int = maxi(1, int(round(float(base_value) * mult)))
			combat.upgrade_manager.gold += gain
			total_gold_collected += gain
			gold_coins_collected += 1
			if ev != null:
				ev.trigger("on_gold_collected", {"value": gain, "base": base_value, "total": total_gold_collected, "gold": int(combat.upgrade_manager.gold), "position": pos})
			combat._float(Vector3(pos.x, 1.5, pos.y), "+%d 金幣" % gain, Data.DROP_GOLD_COLOR, 2, 0.62)
			if combat.hud != null and combat.hud.has_method("on_pickup_feedback"):
				combat.hud.on_pickup_feedback("gold", gain)
			if _gold_fx_t <= 0.0:
				_gold_fx_t = 0.07
				Fx.burst(combat.effects_root, Vector3(ppos.x, 1.2, ppos.y), Data.DROP_GOLD_COLOR, 6, 2.2, 0.26, 0.32, -3.0, "spark")
				Fx.ring_pulse(combat.effects_root, Vector3(ppos.x, 0.06, ppos.y), Data.DROP_GOLD_COLOR, 0.9, 0.26, 0.2, 0.6, 0.05)
				combat._sfx("gold", 0.96 + fmod(float(gold_coins_collected) * 0.045, 0.22))
		"material":
			var mid: String = str(g.get("kind", "ember_shard"))
			var amount: int = maxi(1, int(g.get("amount", 1)))
			combat.materials[mid] = int(combat.materials.get(mid, 0)) + amount
			shards_by_material[mid] = int(shards_by_material.get(mid, 0)) + amount
			total_materials_collected += amount
			var col: Color = Data.material_color(mid)
			if ev != null:
				ev.trigger("on_material_collected", {"id": mid, "amount": amount, "total": int(combat.materials.get(mid, 0)), "material_total": total_materials_collected, "position": pos})
			combat._float(Vector3(pos.x, 1.62, pos.y), "+%d %s" % [amount, Data.currency_name(mid)], col.lightened(0.2), 2, 0.78)
			if combat.hud != null and combat.hud.has_method("on_pickup_feedback"):
				combat.hud.on_pickup_feedback("material", amount)
			if _mat_fx_t <= 0.0:
				_mat_fx_t = 0.08
				var pitch: float = 0.95 + 0.08 * float(Data.MATERIAL_IDS.find(mid))
				Fx.burst(combat.effects_root, Vector3(ppos.x, 1.25, ppos.y), col, 8, 2.8, 0.3, 0.38, -3.2, "spark")
				Fx.ring_pulse(combat.effects_root, Vector3(ppos.x, 0.06, ppos.y), col, 1.2, 0.32, 0.18, 0.75, 0.04)
				combat._sfx("material", pitch)
		"heal":
			var amount_hp: float = float(g.value)
			var before: float = float(combat.player.hp)
			combat.player.heal(amount_hp)
			var healed: float = maxf(0.0, float(combat.player.hp) - before)
			total_healed += healed
			total_heals_collected += 1
			if ev != null:
				ev.trigger("on_heal_collected", {"amount": amount_hp, "healed": healed, "hp": float(combat.player.hp), "total_healed": total_healed, "position": pos})
			combat._float(Vector3(pos.x, 1.7, pos.y), "+%d 生命" % int(round(healed)), Data.DROP_HEAL_COLOR.lightened(0.15), 2, 0.82)
			if combat.hud != null and combat.hud.has_method("on_pickup_feedback"):
				combat.hud.on_pickup_feedback("heal", int(round(healed)))
			if _heal_fx_t <= 0.0:
				_heal_fx_t = 0.1
				Fx.ring_pulse(combat.effects_root, Vector3(ppos.x, 0.06, ppos.y), Data.DROP_HEAL_COLOR, 1.7, 0.42, 0.16, 0.85, 0.05)
				Fx.burst(combat.effects_root, Vector3(ppos.x, 1.25, ppos.y), Data.DROP_HEAL_COLOR, 10, 2.6, 0.34, 0.42, -2.6, "spark")
				combat._sfx("heal", 1.0)
