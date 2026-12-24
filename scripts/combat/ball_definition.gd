class_name BallDefinition
extends RefCounted
## Data-driven definition for one ball family (small pool ball or special-slot ball).
## All gameplay numbers live here / in CombatData; ball.gd and BallPool only read them.

var id: String = ""
var display_name: String = ""
var is_special: bool = true
var description: String = ""

# Combat tuning
var damage_mult: float = 1.0
var speed_mult: float = 1.0
var size: float = 0.36
var reload_time: float = 1.4
var knockback: float = 1.8
var max_level: int = 3
var damage_growth_per_level: float = 0.35
var tags: Array = []
var is_fusion: bool = false

# One-hit consumable specials (e.g. Bomb): disappear on hit and enter this cooldown.
var consume_on_hit: bool = false
var special_cooldown: float = 0.0
var explosion_radius: float = 0.0
var explosion_damage_mult: float = 0.0

# Phase 2 hooks: effect components live here as [{ "id": "...", "params": {...} }]
var effects: Array = []
# Explicit card copy per target level (index 0 = Lv1, 1 = Lv2, 2 = Lv3).
var level_notes: Array = []

# Visual tuning (read by ball.gd, original procedural placeholder visuals)
var color: Color = Color("#ffc247")
var ring_color: Color = Color("#ffe39a")
var light_color: Color = Color("#ffb23e")
var glow_alpha: float = 0.34
var texture_id: String = "small"
var visual_rings: int = 2
var visual_studs: bool = true
var visual_spikes: int = 0
var sfx_pitch: float = 1.0


static func from_dict(data: Dictionary) -> BallDefinition:
	var d := BallDefinition.new()
	d.id = str(data.get("id", ""))
	d.display_name = str(data.get("display_name", d.id.to_upper()))
	d.is_special = bool(data.get("is_special", true))
	d.description = str(data.get("description", ""))
	d.damage_mult = float(data.get("damage_mult", 1.0))
	d.speed_mult = float(data.get("speed_mult", 1.0))
	d.size = float(data.get("size", 0.36))
	d.reload_time = float(data.get("reload_time", 1.4))
	d.knockback = float(data.get("knockback", 1.8))
	d.max_level = int(data.get("max_level", 3))
	d.damage_growth_per_level = float(data.get("damage_growth_per_level", 0.35))
	d.is_fusion = bool(data.get("is_fusion", data.get("fusion", false)))
	var raw_tags = data.get("tags", [])
	d.tags.clear()
	for t in raw_tags:
		d.tags.append(str(t))
	d.consume_on_hit = bool(data.get("consume_on_hit", false))
	d.special_cooldown = float(data.get("special_cooldown", 0.0))
	d.explosion_radius = float(data.get("explosion_radius", 0.0))
	d.explosion_damage_mult = float(data.get("explosion_damage_mult", 0.0))
	var raw_fx = data.get("effects", [])
	d.effects.clear()
	for fx in raw_fx:
		if fx is Dictionary:
			d.effects.append(fx.duplicate(true))
	d.level_notes.clear()
	for note in data.get("level_notes", []):
		d.level_notes.append(str(note))
	d.color = data.get("color", d.color)
	d.ring_color = data.get("ring_color", d.ring_color)
	d.light_color = data.get("light_color", d.light_color)
	d.glow_alpha = float(data.get("glow_alpha", d.glow_alpha))
	d.texture_id = str(data.get("texture_id", d.texture_id))
	d.visual_rings = int(data.get("visual_rings", d.visual_rings))
	d.visual_studs = bool(data.get("visual_studs", d.visual_studs))
	d.visual_spikes = int(data.get("visual_spikes", d.visual_spikes))
	d.sfx_pitch = float(data.get("sfx_pitch", d.sfx_pitch))
	return d


func damage_multiplier_for(level: int) -> float:
	var lv: int = clampi(level, 1, maxi(1, max_level))
	return damage_mult * (1.0 + damage_growth_per_level * float(lv - 1))


func level_note_for(level: int) -> String:
	if level_notes.is_empty():
		return ""
	var i: int = clampi(level - 1, 0, level_notes.size() - 1)
	return str(level_notes[i])
