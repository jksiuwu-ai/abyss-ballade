class_name PlayerStats
extends RefCounted
## Final stats for the current run. Phase 1 uses CombatData baseline values;
## Phase 2 will recompute these from CharacterDefinition + PassiveInstances + profile bonuses.

var max_hp: float = CombatData.BASE_MAX_HP
var base_damage: float = CombatData.BASE_DAMAGE
var fire_interval: float = CombatData.BASE_FIRE_INTERVAL
var move_speed: float = CombatData.BASE_MOVE_SPEED
var ball_speed: float = CombatData.BASE_BALL_SPEED
var small_ball_count: int = CombatData.BASE_SMALL_BALL_COUNT
var catch_radius: float = CombatData.BASE_CATCH_RADIUS
var pickup_radius: float = CombatData.BASE_PICKUP_RADIUS
var crit_chance: float = CombatData.BASE_CRIT_CHANCE
var crit_multiplier: float = CombatData.BASE_CRIT_MULTIPLIER
var fire_state_hold: float = CombatData.FIRE_STATE_HOLD
var fire_move_multiplier: float = CombatData.FIRE_MOVE_MULT
var ignore_fire_penalty: bool = false
var pierce_enemies: bool = false
var age: float = 0.0


func reset_to_baseline() -> void:
	max_hp = CombatData.BASE_MAX_HP
	base_damage = CombatData.BASE_DAMAGE
	fire_interval = CombatData.BASE_FIRE_INTERVAL
	move_speed = CombatData.BASE_MOVE_SPEED
	ball_speed = CombatData.BASE_BALL_SPEED
	small_ball_count = CombatData.BASE_SMALL_BALL_COUNT
	catch_radius = CombatData.BASE_CATCH_RADIUS
	pickup_radius = CombatData.BASE_PICKUP_RADIUS
	crit_chance = CombatData.BASE_CRIT_CHANCE
	crit_multiplier = CombatData.BASE_CRIT_MULTIPLIER
	fire_state_hold = CombatData.FIRE_STATE_HOLD
	fire_move_multiplier = CombatData.FIRE_MOVE_MULT
	ignore_fire_penalty = false
	pierce_enemies = false
