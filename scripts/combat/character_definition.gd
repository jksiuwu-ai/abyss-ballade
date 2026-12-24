class_name CharacterDefinition
extends RefCounted
## Phase 2 original playable characters. Base attributes are integers; all derived
## formulas live in CombatData / PlayerStats.

var id: String = ""
var display_name: String = ""
var tagline: String = ""
var rules_text: String = ""
var color: Color = Color("#5cf5e6")
var starting_ball_id: String = "serrated"
var model_id: String = "orbwarden"

# Six attributes (baseline 5 = Wanderer averages)
var endurance: int = 5
var strength: int = 5
var leadership: int = 5
var speed: int = 5
var dexterity: int = 5
var intelligence: int = 5

# Trait multipliers / rules
var fire_interval_mult: float = 1.0
var damage_mult: float = 1.0
var autofire_only: bool = false
var ignore_fire_penalty: bool = false
var pierce_enemies: bool = false
var aim_spread_deg: float = 0.0


static func from_dict(data: Dictionary) -> CharacterDefinition:
	var c := CharacterDefinition.new()
	c.id = str(data.get("id", "wanderer"))
	c.display_name = str(data.get("display_name", c.id.to_upper()))
	c.tagline = str(data.get("tagline", ""))
	c.rules_text = str(data.get("rules_text", ""))
	c.color = data.get("color", c.color)
	c.starting_ball_id = str(data.get("starting_ball_id", "serrated"))
	c.model_id = str(data.get("model_id", "orbwarden"))
	c.endurance = int(data.get("endurance", 5))
	c.strength = int(data.get("strength", 5))
	c.leadership = int(data.get("leadership", 5))
	c.speed = int(data.get("speed", 5))
	c.dexterity = int(data.get("dexterity", 5))
	c.intelligence = int(data.get("intelligence", 5))
	c.fire_interval_mult = float(data.get("fire_interval_mult", 1.0))
	c.damage_mult = float(data.get("damage_mult", 1.0))
	c.autofire_only = bool(data.get("autofire_only", false))
	c.ignore_fire_penalty = bool(data.get("ignore_fire_penalty", false))
	c.pierce_enemies = bool(data.get("pierce_enemies", false))
	c.aim_spread_deg = float(data.get("aim_spread_deg", 0.0))
	return c


func stat_dict() -> Dictionary:
	return {
		"endurance": endurance,
		"strength": strength,
		"leadership": leadership,
		"speed": speed,
		"dexterity": dexterity,
		"intelligence": intelligence,
	}
