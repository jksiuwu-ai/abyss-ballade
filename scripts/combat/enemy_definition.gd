class_name EnemyDefinition
extends RefCounted
## Data-driven enemy archetype. All numbers / patterns live in CombatData.ENEMY_DEFS.
## `raw` mirrors the source dictionary for compatibility/debug inspection.

const HitShape = preload("res://scripts/combat/hit_shape.gd")

var id: String = ""
var display_name: String = ""
var boss_title: String = ""
var ai: String = "melee"          # melee / ranged / spawner / boss
var model_id: String = "mireling"
var boss: bool = false
var is_elite: bool = false
var tags: Array = []

# Core combat stats
var base_hp: float = 20.0       # species/base HP before size-class multiplier
var hp: float = 20.0            # effective HP = base_hp * hp_multiplier
var speed: float = 1.0
var damage: float = 5.0
var radius: float = 0.5
var height: float = 2.0
var scale: float = 1.0

# Phase F: tile size system / footprint / sprite
var size_class: String = "M"                 # S / M / L / XL / XXL / MINIBOSS / BOSS
var footprint_tiles: Vector2i = Vector2i(1, 1)   # bounding box of footprint_cells
var footprint_cells: Array = [Vector2i(0, 0)]    # polyomino cells (col,row); row 0 = front (player side)
var base_form: String = "plate"                # plate / triangle / shield / wall / energy / altar
var base_tex: String = "rock_051"              # CC0 texture set id for the ground base
var visual_scale: float = 1.0
var hp_multiplier: float = 1.0
var base_color: Color = Color("#9B6CFF")     # base slab rim glow colour
var spawn_weight: float = 0.0

# Enemy ground base: convex polygon used for ball bounces (visual + collision).
# base_size is the world-space bounding box (width x depth) of the base polygon.
var base_shape: String = "rect"
var base_size: Vector2 = Vector2.ZERO
var windup: float = 0.3
var attack_range: float = 1.3
var attack_interval: float = 1.0
var kb_resist: float = 0.0
var telegraph_radius: float = 0.0
var score: int = 10
var xp: int = 4

# Visual palette (original procedural models still live in enemy.gd)
var color: Color = Color("#62e36b")
var bar_color: Color = Color("#7dff8a")
var accent_color: Color = Color("#ffe35a")

# Special behaviour blocks
var ranged: Dictionary = {}
var spawner: Dictionary = {}
var split: Dictionary = {}
var boss_phases: Array = []

# Phase 5 drop table (parsed from data["drops"]; defaults come from CombatData)
var gold_min: int = CombatData.DROP_DEFAULT_GOLD_MIN
var gold_max: int = CombatData.DROP_DEFAULT_GOLD_MAX
var gold_chunks: int = CombatData.DROP_DEFAULT_GOLD_CHUNKS
var material_chance: float = CombatData.DROP_DEFAULT_MATERIAL_CHANCE
var material_min: int = CombatData.DROP_DEFAULT_MATERIAL_MIN
var material_max: int = CombatData.DROP_DEFAULT_MATERIAL_MAX
var heal_chance: float = CombatData.DROP_DEFAULT_HEAL_CHANCE
var heal_amount: float = CombatData.DROP_DEFAULT_HEAL_AMOUNT
var heal_chunks: int = CombatData.DROP_DEFAULT_HEAL_CHUNKS

var raw: Dictionary = {}


static func from_dict(data: Dictionary) -> EnemyDefinition:
	var d := EnemyDefinition.new()
	d.id = str(data.get("id", "mireling"))
	d.display_name = str(data.get("display_name", str(data.get("name", d.id.to_upper()))))
	d.boss_title = str(data.get("boss_title", ""))
	d.ai = str(data.get("ai", "melee"))
	d.model_id = str(data.get("model_id", d.id))
	d.boss = bool(data.get("boss", false))
	d.is_elite = bool(data.get("elite", false))
	for t in data.get("tags", []):
		d.tags.append(str(t))
	d.base_hp = float(data.get("hp", 20.0))
	d.hp_multiplier = float(data.get("hp_multiplier", 1.0))
	d.hp = d.base_hp * d.hp_multiplier
	d.size_class = str(data.get("size_class", "M")).to_upper()
	var fp = data.get("footprint_tiles", Vector2i(1, 1))
	if fp is Vector2i:
		d.footprint_tiles = fp
	elif fp is Vector2:
		d.footprint_tiles = Vector2i(maxi(1, int(round(fp.x))), maxi(1, int(round(fp.y))))
	elif fp is Array and fp.size() >= 2:
		d.footprint_tiles = Vector2i(maxi(1, int(fp[0])), maxi(1, int(fp[1])))
	d.visual_scale = maxf(0.05, float(data.get("visual_scale", 1.0)))
	# Polyomino footprint cells (authoritative shape; footprint_tiles is its bounding box).
	d.footprint_cells = []
	var raw_cells = data.get("footprint_cells", null)
	if raw_cells is Array:
		for c in raw_cells:
			if c is Vector2i:
				d.footprint_cells.append(c)
			elif c is Vector2:
				d.footprint_cells.append(Vector2i(int(c.x), int(c.y)))
			elif c is Array and c.size() >= 2:
				d.footprint_cells.append(Vector2i(int(c[0]), int(c[1])))
	if d.footprint_cells.is_empty():
		for cy in d.footprint_tiles.y:
			for cx in d.footprint_tiles.x:
				d.footprint_cells.append(Vector2i(cx, cy))
	else:
		var mn := Vector2i(999, 999)
		var mx := Vector2i(-999, -999)
		for c2 in d.footprint_cells:
			mn.x = mini(mn.x, c2.x); mn.y = mini(mn.y, c2.y)
			mx.x = maxi(mx.x, c2.x); mx.y = maxi(mx.y, c2.y)
		if mn != Vector2i.ZERO:
			for i in d.footprint_cells.size():
				d.footprint_cells[i] = d.footprint_cells[i] - mn
		d.footprint_tiles = Vector2i(mx.x - mn.x + 1, mx.y - mn.y + 1)
	d.base_form = str(data.get("base_form", "plate"))
	d.base_tex = str(data.get("base_tex", "rock_051"))
	var raw_bc = data.get("base_color", Color("#9B6CFF"))
	d.base_color = raw_bc if raw_bc is Color else Color(str(raw_bc))
	d.spawn_weight = maxf(0.0, float(data.get("spawn_weight", 0.0)))
	d.speed = float(data.get("speed", 1.0))
	d.damage = float(data.get("damage", 5.0))
	d.radius = float(data.get("radius", 0.5))
	d.height = float(data.get("height", 2.0))
	d.scale = float(data.get("scale", 1.0))
	d.base_shape = HitShape.normalize_kind(str(data.get("base_shape", "rect")))
	if d.base_shape == HitShape.KIND_CIRCLE:
		d.base_shape = HitShape.KIND_RECT
	var raw_size = data.get("base_size", null)
	if raw_size is Vector2:
		d.base_size = raw_size
	elif raw_size is Array and raw_size.size() >= 2:
		d.base_size = Vector2(float(raw_size[0]), float(raw_size[1]))
	elif raw_size is String:
		var parts: PackedStringArray = str(raw_size).split(",")
		if parts.size() >= 2:
			d.base_size = Vector2(float(parts[0]), float(parts[1]))
	d.windup = float(data.get("windup", 0.3))
	d.attack_range = float(data.get("attack_range", 1.3))
	d.attack_interval = float(data.get("attack_interval", 1.0))
	d.kb_resist = float(data.get("kb_resist", 0.0))
	d.telegraph_radius = float(data.get("telegraph_radius", 0.0))
	d.score = int(data.get("score", 10))
	d.xp = int(data.get("xp", 4))
	d.color = data.get("color", d.color)
	d.bar_color = data.get("bar_color", data.get("bar", d.bar_color))
	d.accent_color = data.get("accent_color", data.get("accent", d.accent_color))
	if data.get("ranged", null) is Dictionary:
		d.ranged = data["ranged"].duplicate(true)
	if data.get("spawner", null) is Dictionary:
		d.spawner = data["spawner"].duplicate(true)
	if data.get("split", null) is Dictionary:
		d.split = data["split"].duplicate(true)
	if data.get("boss_phases", null) is Array:
		for ph in data["boss_phases"]:
			if ph is Dictionary:
				d.boss_phases.append(ph.duplicate(true))
	if data.get("drops", null) is Dictionary:
		var dr: Dictionary = data["drops"]
		d.gold_min = maxi(0, int(dr.get("gold_min", CombatData.DROP_DEFAULT_GOLD_MIN)))
		d.gold_max = maxi(d.gold_min, int(dr.get("gold_max", CombatData.DROP_DEFAULT_GOLD_MAX)))
		d.gold_chunks = maxi(1, int(dr.get("gold_chunks", CombatData.DROP_DEFAULT_GOLD_CHUNKS)))
		d.material_chance = clampf(float(dr.get("material_chance", CombatData.DROP_DEFAULT_MATERIAL_CHANCE)), 0.0, 1.0)
		d.material_min = maxi(0, int(dr.get("material_min", CombatData.DROP_DEFAULT_MATERIAL_MIN)))
		d.material_max = maxi(d.material_min, int(dr.get("material_max", CombatData.DROP_DEFAULT_MATERIAL_MAX)))
		d.heal_chance = clampf(float(dr.get("heal_chance", CombatData.DROP_DEFAULT_HEAL_CHANCE)), 0.0, 1.0)
		d.heal_amount = maxf(0.0, float(dr.get("heal_amount", CombatData.DROP_DEFAULT_HEAL_AMOUNT)))
		d.heal_chunks = maxi(1, int(dr.get("heal_chunks", CombatData.DROP_DEFAULT_HEAL_CHUNKS)))
	d.raw = data
	return d


func footprint_world() -> Vector2:
	return Vector2(footprint_tiles) * visual_scale * CombatData.TILE_WIDTH


func cell_count() -> int:
	return footprint_cells.size()


func ring_radius() -> float:
	if telegraph_radius > 0.0:
		return telegraph_radius
	if ai == "melee" or ai == "boss":
		return attack_range
	return 1.0


func phase_def(index: int) -> Dictionary:
	if boss_phases.is_empty():
		return {}
	return boss_phases[clampi(index, 0, boss_phases.size() - 1)]
