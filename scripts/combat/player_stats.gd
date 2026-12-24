class_name PlayerStats
extends RefCounted
## Final stats for the current run, recomputed from CharacterDefinition + passives
## (Phase 5 adds profile permanent bonuses via the same `permanent_bonuses` argument).

var character_id: String = "wanderer"

# Six final attributes
var endurance: int = 5
var strength: int = 5
var leadership: int = 5
var speed: int = 5
var dexterity: int = 5
var intelligence: int = 5

# Derived combat stats
var max_hp: float = CombatData.BASE_MAX_HP
var base_damage: float = CombatData.BASE_DAMAGE
var fire_interval: float = CombatData.BASE_FIRE_INTERVAL
var move_speed: float = CombatData.BASE_MOVE_SPEED
var ball_speed: float = CombatData.BASE_BALL_SPEED
var small_ball_count: int = CombatData.BASE_SMALL_BALL_COUNT
var small_ball_damage_mult: float = 1.0
var catch_radius: float = CombatData.BASE_CATCH_RADIUS
var pickup_radius: float = CombatData.BASE_PICKUP_RADIUS
var crit_chance: float = CombatData.BASE_CRIT_CHANCE
var crit_multiplier: float = CombatData.BASE_CRIT_MULTIPLIER
var fire_state_hold: float = CombatData.FIRE_STATE_HOLD
var fire_move_multiplier: float = CombatData.FIRE_MOVE_MULT
var ignore_fire_penalty: bool = false
var pierce_enemies: bool = false
var autofire_only: bool = false
var aim_spread_deg: float = 0.0
var reload_time_mult: float = 1.0
var small_reload_time: float = CombatData.SMALL_RELOAD_TIME
var aoe_radius_mult: float = 1.0
var aoe_damage_mult: float = 1.0
var status_damage_mult: float = 1.0
var passive_damage_mult: float = 1.0
var damage_taken_mult: float = 1.0
# Phase 5 permanent (profile meta) outputs read by DropManager / UpgradeManager.
var gold_find_mult: float = 1.0
var xp_gain_mult: float = 1.0
var reroll_free_add: int = 0


func _init() -> void:
	reset_to_baseline()


## Baseline == Wanderer with attributes 5 / no passives (also used by Phase 1 gate tests).
func reset_to_baseline() -> void:
	character_id = "wanderer"
	endurance = 5
	strength = 5
	leadership = 5
	speed = 5
	dexterity = 5
	intelligence = 5
	max_hp = CombatData.BASE_MAX_HP
	base_damage = CombatData.BASE_DAMAGE
	fire_interval = CombatData.BASE_FIRE_INTERVAL
	move_speed = CombatData.BASE_MOVE_SPEED
	ball_speed = CombatData.BASE_BALL_SPEED
	small_ball_count = CombatData.BASE_SMALL_BALL_COUNT
	small_ball_damage_mult = 1.0
	catch_radius = CombatData.BASE_CATCH_RADIUS
	pickup_radius = CombatData.BASE_PICKUP_RADIUS
	crit_chance = CombatData.BASE_CRIT_CHANCE
	crit_multiplier = CombatData.BASE_CRIT_MULTIPLIER
	fire_state_hold = CombatData.FIRE_STATE_HOLD
	fire_move_multiplier = CombatData.FIRE_MOVE_MULT
	ignore_fire_penalty = false
	pierce_enemies = false
	autofire_only = false
	aim_spread_deg = 0.0
	reload_time_mult = 1.0
	small_reload_time = CombatData.SMALL_RELOAD_TIME
	aoe_radius_mult = 1.0
	aoe_damage_mult = 1.0
	status_damage_mult = 1.0
	passive_damage_mult = 1.0
	damage_taken_mult = 1.0
	gold_find_mult = 1.0
	xp_gain_mult = 1.0
	reroll_free_add = 0


## Recompute everything from the character sheet, passive slots and out-of-run bonuses.
func recalculate(character: CharacterDefinition, passives: Array = [], permanent_bonuses: Dictionary = {}) -> void:
	reset_to_baseline()
	if character == null:
		return
	character_id = character.id

	# 1) six attributes = character base + permanent bonuses (Phase 5 interface)
	endurance = character.endurance + int(permanent_bonuses.get("endurance", 0))
	strength = character.strength + int(permanent_bonuses.get("strength", 0))
	leadership = character.leadership + int(permanent_bonuses.get("leadership", 0))
	speed = character.speed + int(permanent_bonuses.get("speed", 0))
	dexterity = character.dexterity + int(permanent_bonuses.get("dexterity", 0))
	intelligence = character.intelligence + int(permanent_bonuses.get("intelligence", 0))

	# 2) attribute -> derived formulas (all constants in CombatData)
	var extra_lead: int = leadership - int(CombatData.STAT_LEADERSHIP_BASE)
	max_hp = float(CombatData.STAT_BASE_HP + float(endurance) * float(CombatData.STAT_HP_PER_ENDURANCE))
	base_damage = float(CombatData.STAT_BASE_DAMAGE + float(strength) * float(CombatData.STAT_DAMAGE_PER_STRENGTH))
	small_ball_count = int(CombatData.BASE_SMALL_BALL_COUNT + int(floor(float(maxi(0, extra_lead)) / float(CombatData.STAT_LEADERSHIP_SMALL_STEP))))
	small_ball_damage_mult = clampf(float(CombatData.STAT_BASE_SMALL_MULT) + float(extra_lead) * float(CombatData.STAT_SMALL_MULT_PER_LEADERSHIP), 0.7, 2.0)
	move_speed = float(CombatData.STAT_BASE_MOVE_SPEED) + float(speed) * float(CombatData.STAT_MOVE_PER_SPEED)
	ball_speed = float(CombatData.STAT_BASE_BALL_SPEED) + float(speed) * float(CombatData.STAT_BALL_SPEED_PER_SPEED)
	var dex: float = float(maxi(1, dexterity))
	fire_interval = float(CombatData.STAT_BASE_FIRE_INTERVAL) * 5.0 / dex
	crit_chance = clampf(float(CombatData.STAT_BASE_CRIT) + float(dexterity) * float(CombatData.STAT_CRIT_PER_DEXTERITY), 0.0, 0.85)
	reload_time_mult = clampf(5.0 / dex, 0.35, 2.2)
	small_reload_time = float(CombatData.STAT_BASE_SMALL_RELOAD) * reload_time_mult
	var intel_extra: float = float(intelligence - 5)
	aoe_radius_mult = maxf(0.5, 1.0 + intel_extra * float(CombatData.STAT_AOE_PER_INTELLIGENCE))
	aoe_damage_mult = maxf(0.5, 1.0 + intel_extra * float(CombatData.STAT_AOE_PER_INTELLIGENCE))
	status_damage_mult = maxf(0.5, 1.0 + intel_extra * float(CombatData.STAT_STATUS_PER_INTELLIGENCE))
	passive_damage_mult = maxf(0.5, 1.0 + intel_extra * float(CombatData.STAT_PASSIVE_PER_INTELLIGENCE))
	crit_multiplier = CombatData.BASE_CRIT_MULTIPLIER
	fire_state_hold = CombatData.FIRE_STATE_HOLD
	fire_move_multiplier = CombatData.FIRE_MOVE_MULT
	catch_radius = CombatData.BASE_CATCH_RADIUS
	pickup_radius = CombatData.BASE_PICKUP_RADIUS
	ignore_fire_penalty = false
	pierce_enemies = false
	autofire_only = false
	aim_spread_deg = 0.0
	damage_taken_mult = 1.0

	# 3) character trait modifiers
	fire_interval *= character.fire_interval_mult
	base_damage *= character.damage_mult
	ignore_fire_penalty = character.ignore_fire_penalty
	pierce_enemies = character.pierce_enemies
	autofire_only = character.autofire_only
	aim_spread_deg = character.aim_spread_deg

	# 4) passive slot modifiers (generic keys, values in PassiveDefinition)
	var fire_rate_bonus: float = 0.0
	var move_mult: float = 1.0
	var ball_speed_mult: float = 1.0
	var hp_add: float = 0.0
	var catch_add: float = 0.0
	var pickup_add: float = 0.0
	var crit_add: float = 0.0
	for inst in passives:
		if inst == null or not (inst is PassiveInstance) or inst.definition == null:
			continue
		var def: PassiveDefinition = inst.definition
		var lvl: int = inst.level
		for key in def.modifiers.keys():
			var val = def.modifier_value(str(key), lvl)
			if val == null:
				continue
			match str(key):
				"fire_rate_bonus":
					fire_rate_bonus += float(val)
				"move_speed_mult":
					move_mult *= float(val)
				"cancel_fire_penalty":
					if bool(val):
						ignore_fire_penalty = true
				"catch_radius_add":
					catch_add += float(val)
				"pickup_radius_add":
					pickup_add += float(val)
				"crit_chance_add":
					crit_add += float(val)
				"ball_speed_mult":
					ball_speed_mult *= float(val)
				"aoe_radius_mult":
					aoe_radius_mult *= float(val)
				"aoe_damage_mult":
					aoe_damage_mult *= float(val)
				"max_hp_add":
					hp_add += float(val)
				"damage_taken_mult":
					damage_taken_mult *= float(val)
	fire_interval = maxf(0.08, fire_interval / (1.0 + fire_rate_bonus))
	move_speed *= move_mult
	ball_speed *= ball_speed_mult
	max_hp = maxf(1.0, max_hp + hp_add)
	catch_radius = maxf(0.5, catch_radius + catch_add)
	pickup_radius = maxf(0.5, pickup_radius + pickup_add)
	crit_chance = clampf(crit_chance + crit_add, 0.0, 0.85)
	damage_taken_mult = clampf(damage_taken_mult, 0.35, 2.0)

	# 5) Permanent profile bonuses (Phase 5 meta upgrades). Neutral when absent/empty.
	if not permanent_bonuses.is_empty():
		max_hp += float(permanent_bonuses.get("max_hp_add", 0.0))
		base_damage *= float(permanent_bonuses.get("damage_mult", 1.0))
		pickup_radius += float(permanent_bonuses.get("pickup_radius_add", 0.0))
		gold_find_mult = maxf(0.1, float(permanent_bonuses.get("gold_find_mult", 1.0)))
		xp_gain_mult = maxf(0.1, float(permanent_bonuses.get("xp_gain_mult", 1.0)))
		reroll_free_add = maxi(0, int(permanent_bonuses.get("reroll_free_add", 0)))
		damage_taken_mult = clampf(damage_taken_mult * float(permanent_bonuses.get("damage_taken_mult", 1.0)), 0.35, 2.0)
	max_hp = maxf(1.0, max_hp)
	pickup_radius = maxf(0.5, pickup_radius)
