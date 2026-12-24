class_name CombatData
extends RefCounted
## Single source of truth for Phase 1 tunables and original ball definitions.
## Later phases extend this catalog with characters, passives, enemies, recipes and stages.

# --- Core loop tuning ---
const SMALL_BALL_ID := "small"
const BASE_SMALL_BALL_COUNT := 3
const SPECIAL_SLOT_COUNT := 4
const SMALL_RELOAD_TIME := 0.35
const SPECIAL_RELOAD_TIME := 1.4
const BALL_BASE_RADIUS_COLLISION_SCALE := 0.95
const BALL_WALL_INSET := 0.10
const HIT_COOLDOWN := 0.22
const MAX_ACTIVE_BALLS := 24
const BALL_LEVEL_DAMAGE_GROWTH := 0.35

# --- Temporary Phase 1 baseline stats (replaced by CharacterDefinition + PlayerStats in Phase 2) ---
const BASE_MAX_HP := 100.0
const BASE_DAMAGE := 18.0
const BASE_FIRE_INTERVAL := 0.58
const BASE_MOVE_SPEED := 7.2
const BASE_BALL_SPEED := 11.2
const BASE_CATCH_RADIUS := 1.32
const BASE_PICKUP_RADIUS := 1.5
const BASE_CRIT_CHANCE := 0.05
const BASE_CRIT_MULTIPLIER := 1.5
const CRIT_MULTIPLIER := 1.5  # read by Enemy.take_damage_info until stats replace it in Phase 2
const FIRE_MOVE_MULT := 0.65
const FIRE_STATE_HOLD := 0.28
const FIRE_MOVE_PENALTY := 0.35

# --- Player movement / aim ---
const PLAYER_START_POS := Vector2(0.0, 4.3)
# Whole-battlefield movement bounds (top just below the rift gate, bottom near the miss line).
const PLAYER_ZONE_MIN_Z := -12.8
const PLAYER_ZONE_MAX_Z := 6.1
const PLAYER_WALL_MARGIN := 0.55
# Enemies may chase across the full lane too instead of stopping at the player's old zone line.
const ENEMY_ZONE_MIN_Z := -14.1
const ENEMY_ZONE_MAX_Z := 6.6
const AIM_MAX_ANGLE_DEG := 72.0
const AIM_MIN_TARGET_DIST := 0.35
const AIM_PREVIEW_RADIUS := 0.36
const AIM_PREVIEW_BOUNCES := 2
const RIGHT_STICK_DEADZONE := 0.28
const JOY_MOVE_DEADZONE := 0.2

# --- Phase 1 starting loadout (Phase 2 replaces with CharacterDefinition.starting_ball) ---
const STARTER_SPECIAL_IDS := ["serrated", "ember", "frost", "bomb"]

const SMALL_BALL_DATA := {
	"id": "small",
	"display_name": "MOTE PEARL",
	"is_special": false,
	"description": "Pool ball. Fires when no special slot is ready.",
	"damage_mult": 0.55,
	"speed_mult": 1.0,
	"size": 0.33,
	"reload_time": SMALL_RELOAD_TIME,
	"knockback": 1.25,
	"max_level": 1,
	"tags": ["ball", "small"],
	"color": Color("#ffc247"),
	"ring_color": Color("#ffe39a"),
	"light_color": Color("#ffb23e"),
	"glow_alpha": 0.30,
	"texture_id": "small",
	"visual_rings": 1,
	"visual_studs": true,
	"visual_spikes": 0,
	"sfx_pitch": 1.0,
}

const BALL_DEFS := {
	"serrated": {
		"id": "serrated",
		"display_name": "SERRATED",
		"description": "Razor-tined orb.",
		"damage_mult": 1.0,
		"speed_mult": 1.05,
		"size": 0.37,
		"reload_time": SPECIAL_RELOAD_TIME,
		"knockback": 1.7,
		"tags": ["ball", "special", "slash"],
		"color": Color("#8dff5a"),
		"ring_color": Color("#e2ffb0"),
		"light_color": Color("#7dff4d"),
		"glow_alpha": 0.33,
		"texture_id": "serrated",
		"visual_rings": 1,
		"visual_studs": false,
		"visual_spikes": 6,
		"sfx_pitch": 1.08,
		"effects": [{"id": "bleed"}],
		"level_notes": [
			"DMG x1.00. Hits add 2 Bleed (cap 8, 5.0s). Any ball hit on a Bleeding foe deals +10% base damage per Bleed stack.",
			"DMG x1.00 -> x1.35. Bleed 2 -> 3 per hit (cap 8 -> 10), +10% -> +14% per stack, duration 5.0 -> 5.5s.",
			"DMG x1.35 -> x1.70. Bleed 3 -> 4 per hit (cap 10 -> 12), +14% -> +18% per stack, duration 5.5 -> 6.0s.",
		],
	},
	"ember": {
		"id": "ember",
		"display_name": "EMBER",
		"description": "Smouldering cinder orb.",
		"damage_mult": 0.9,
		"speed_mult": 1.0,
		"size": 0.40,
		"reload_time": SPECIAL_RELOAD_TIME,
		"knockback": 1.8,
		"tags": ["ball", "special", "fire"],
		"color": Color("#ff7a3d"),
		"ring_color": Color("#ffd166"),
		"light_color": Color("#ff7a3d"),
		"glow_alpha": 0.35,
		"texture_id": "ember",
		"visual_rings": 2,
		"visual_studs": true,
		"visual_spikes": 0,
		"sfx_pitch": 0.95,
		"effects": [{"id": "burn"}],
		"level_notes": [
			"DMG x0.90. Hits add 1 Burn stack (max 3) for 3.0s. Each second, each stack deals 22% of base damage.",
			"DMG x0.90 -> x1.22. Burn damage per stack 22% -> 30% of base per second (max 3 stacks, 3.0s).",
			"DMG x1.22 -> x1.53. Burn damage per stack 30% -> 40% of base per second (max 3 stacks, 3.0s).",
		],
	},
	"frost": {
		"id": "frost",
		"display_name": "FROST",
		"description": "Cold pearl with a frozen halo.",
		"damage_mult": 0.8,
		"speed_mult": 1.02,
		"size": 0.36,
		"reload_time": SPECIAL_RELOAD_TIME,
		"knockback": 1.6,
		"tags": ["ball", "special", "ice"],
		"color": Color("#49dcff"),
		"ring_color": Color("#d6f8ff"),
		"light_color": Color("#3fc9ff"),
		"glow_alpha": 0.34,
		"texture_id": "frost",
		"visual_rings": 2,
		"visual_studs": true,
		"visual_spikes": 0,
		"sfx_pitch": 1.12,
		"effects": [{"id": "frost"}],
		"level_notes": [
			"DMG x0.80. Hits have 25% chance to Freeze for 1.2s. Frozen foes take +20% damage from all sources.",
			"DMG x0.80 -> x1.08. Freeze chance 25% -> 38%, duration 1.2 -> 1.5s, vulnerability +20% -> +30%.",
			"DMG x1.08 -> x1.36. Freeze chance 38% -> 50%, duration 1.5 -> 1.8s, vulnerability +30% -> +40%.",
		],
	},
	"venom": {
		"id": "venom",
		"display_name": "VENOM",
		"description": "Bubbling violet toxin orb.",
		"damage_mult": 0.75,
		"speed_mult": 1.0,
		"size": 0.36,
		"reload_time": SPECIAL_RELOAD_TIME,
		"knockback": 1.4,
		"tags": ["ball", "special", "poison"],
		"color": Color("#b95cff"),
		"ring_color": Color("#eac6ff"),
		"light_color": Color("#b65cff"),
		"glow_alpha": 0.32,
		"texture_id": "venom",
		"visual_rings": 2,
		"visual_studs": true,
		"visual_spikes": 0,
		"sfx_pitch": 1.04,
		"effects": [{"id": "venom"}],
		"level_notes": [
			"DMG x0.75. Hits add 1 Poison stack (max 5) for 6.0s. Each second, each stack deals 14% of base damage.",
			"DMG x0.75 -> x1.01. Poison damage per stack 14% -> 19% of base per second (max 5 stacks, 6.0s).",
			"DMG x1.01 -> x1.28. Poison damage per stack 19% -> 25% of base per second (max 5 stacks, 6.0s).",
		],
	},
	"spark": {
		"id": "spark",
		"display_name": "SPARK",
		"description": "Charged storm bead.",
		"damage_mult": 0.8,
		"speed_mult": 1.08,
		"size": 0.34,
		"reload_time": SPECIAL_RELOAD_TIME,
		"knockback": 1.2,
		"tags": ["ball", "special", "shock"],
		"color": Color("#ffe24a"),
		"ring_color": Color("#fff8b0"),
		"light_color": Color("#ffe24a"),
		"glow_alpha": 0.36,
		"texture_id": "spark",
		"visual_rings": 2,
		"visual_studs": true,
		"visual_spikes": 4,
		"sfx_pitch": 1.2,
		"effects": [{"id": "chain"}],
		"level_notes": [
			"DMG x0.80. Hits chain to up to 2 nearby foes within 3.5u for 45% damage (2nd: 36%).",
			"DMG x0.80 -> x1.08. Chain up to 3 foes within 3.8u for 55% / 44% / 35% damage.",
			"DMG x1.08 -> x1.36. Chain up to 3 foes within 4.2u for 65% / 52% / 42% damage.",
		],
	},
	"heavy": {
		"id": "heavy",
		"display_name": "HEAVY",
		"description": "Dense bronze wrecking orb.",
		"damage_mult": 2.2,
		"speed_mult": 0.65,
		"size": 0.50,
		"reload_time": SPECIAL_RELOAD_TIME,
		"knockback": 3.2,
		"tags": ["ball", "special", "heavy"],
		"color": Color("#d9a05a"),
		"ring_color": Color("#ffe8bf"),
		"light_color": Color("#ffb44d"),
		"glow_alpha": 0.32,
		"texture_id": "heavy",
		"visual_rings": 1,
		"visual_studs": true,
		"visual_spikes": 0,
		"sfx_pitch": 0.75,
		"effects": [],
		"level_notes": [
			"DMG x2.20. Ball speed x0.65 (-35%). Heavy knockback 3.2.",
			"DMG x2.20 -> x2.97 (+35%). Ball speed stays x0.65 (-35%); knockback 3.2.",
			"DMG x2.97 -> x3.74 (+35%). Ball speed stays x0.65 (-35%); knockback 3.2.",
		],
	},
	"brood": {
		"id": "brood",
		"display_name": "BROOD",
		"description": "Spawning rose-magenta sac.",
		"damage_mult": 0.75,
		"speed_mult": 0.98,
		"size": 0.38,
		"reload_time": SPECIAL_RELOAD_TIME,
		"knockback": 1.5,
		"tags": ["ball", "special", "brood"],
		"color": Color("#ff5ccf"),
		"ring_color": Color("#ffd0f1"),
		"light_color": Color("#ff5ccf"),
		"glow_alpha": 0.34,
		"texture_id": "brood",
		"visual_rings": 1,
		"visual_studs": true,
		"visual_spikes": 4,
		"sfx_pitch": 1.15,
		"effects": [{"id": "brood"}],
		"level_notes": [
			"DMG x0.75. Hits have 30% chance to spawn a temporary small ball (max 6 alive).",
			"DMG x0.75 -> x1.01. Spawn chance 30% -> 45% (max 6 temporary balls alive).",
			"DMG x1.01 -> x1.28. Spawn chance 45% -> 60% (max 6 temporary balls alive).",
		],
	},
	"bomb": {
		"id": "bomb",
		"display_name": "BOMB",
		"description": "Detonates on first hit, then cools down for 3s.",
		"damage_mult": 0.9,
		"speed_mult": 0.95,
		"size": 0.44,
		"reload_time": SPECIAL_RELOAD_TIME,
		"knockback": 2.2,
		"tags": ["ball", "special", "bomb", "aoe"],
		"consume_on_hit": true,
		"special_cooldown": 3.0,
		"explosion_radius": 1.85,
		"explosion_damage_mult": 0.55,
		"color": Color("#ff5a36"),
		"ring_color": Color("#ffc266"),
		"light_color": Color("#ff5a36"),
		"glow_alpha": 0.34,
		"texture_id": "bomb",
		"visual_rings": 1,
		"visual_studs": false,
		"visual_spikes": 4,
		"sfx_pitch": 0.85,
		"effects": [{"id": "bomb"}],
		"level_notes": [
			"DMG x0.90. First hit explodes (radius 1.85u) for 55% of hit damage to nearby foes, then 3.0s cooldown.",
			"DMG x0.90 -> x1.22. Explosion 55% -> 65% of hit damage; radius 1.85 -> 2.13u. Cooldown stays 3.0s.",
			"DMG x1.22 -> x1.53. Explosion 65% -> 80% of hit damage; radius 2.13 -> 2.41u. Cooldown stays 3.0s.",
		],
	},
}

static var _balls_cache: Dictionary = {}


static func _ensure_balls() -> void:
	if not _balls_cache.is_empty():
		return
	_balls_cache["small"] = BallDefinition.from_dict(SMALL_BALL_DATA)
	for id in BALL_DEFS.keys():
		_balls_cache[id] = BallDefinition.from_dict(BALL_DEFS[id])
	for id in FUSION_BALL_DEFS.keys():
		_balls_cache[id] = BallDefinition.from_dict(FUSION_BALL_DEFS[id])


static func ball(id: String) -> BallDefinition:
	_ensure_balls()
	if _balls_cache.has(id):
		return _balls_cache[id]
	return _balls_cache["small"]


static func special_ids() -> Array:
	_ensure_balls()
	return BALL_DEFS.keys()


static func starter_special_ids() -> Array:
	return STARTER_SPECIAL_IDS.duplicate()


# ===========================================================================
# Phase 2 data: characters, six attributes, passives, effect params, draft rules
# ===========================================================================
const DEFAULT_CHARACTER_ID := "wanderer"
const CHARACTER_IDS := ["wanderer", "rapidist", "piercer"]
const PASSIVE_SLOT_COUNT := 4
const MATERIAL_IDS := ["ember_shard", "frost_shard", "void_ash"]

# --- XP / draft economy ---
const XP_BASE := 25.0
const XP_PER_LEVEL := 16.0
const REROLL_FREE_COUNT := 2
const REROLL_BASE_COST := 15
const REROLL_COST_STEP := 15
const BANISH_COUNT := 2
const SKIP_GOLD := 10
const SKIP_HEAL_PERCENT := 0.12

# --- Attribute formula constants (baseline attribute 5 gives Phase 1 values) ---
const STAT_BASE_HP := 60.0
const STAT_HP_PER_ENDURANCE := 8.0
const STAT_BASE_DAMAGE := 8.0
const STAT_DAMAGE_PER_STRENGTH := 2.0
const STAT_LEADERSHIP_BASE := 5
const STAT_LEADERSHIP_SMALL_STEP := 3          # +1 small ball per 3 Leadership above 5
const STAT_BASE_SMALL_MULT := 1.0
const STAT_SMALL_MULT_PER_LEADERSHIP := 0.04   # +4% small-ball damage per point above 5
const STAT_BASE_MOVE_SPEED := 6.2
const STAT_MOVE_PER_SPEED := 0.2
const STAT_BASE_BALL_SPEED := 9.2
const STAT_BALL_SPEED_PER_SPEED := 0.4
const STAT_BASE_FIRE_INTERVAL := 0.58
const STAT_BASE_CRIT := 0.02
const STAT_CRIT_PER_DEXTERITY := 0.006
const STAT_BASE_CATCH_RADIUS := 1.32
const STAT_BASE_PICKUP_RADIUS := 1.5
const STAT_AOE_PER_INTELLIGENCE := 0.06
const STAT_STATUS_PER_INTELLIGENCE := 0.08
const STAT_PASSIVE_PER_INTELLIGENCE := 0.06
const STAT_BASE_RELOAD_MULT := 1.0
const STAT_BASE_SMALL_RELOAD := 0.35

# --- Original playable characters ---
const CHARACTER_DEFS := {
	"wanderer": {
		"id": "wanderer",
		"display_name": "VESPER",
		"tagline": "TWILIGHT HEXER",
		"rules_text": "No special rules. Even attributes all round and a reliable Serrated starter.",
		"color": Color("#c46bff"),
		"model_id": "vesper",
		"starting_ball_id": "serrated",
		"endurance": 5, "strength": 5, "leadership": 5, "speed": 5, "dexterity": 5, "intelligence": 5,
	},
	"rapidist": {
		"id": "rapidist",
		"display_name": "RAPIDIST",
		"tagline": "FIRE WITHOUT PAUSE",
		"rules_text": "Fire interval halved (x0.50). Damage -25% (x0.75). Autofire locked ON. Ignores firing move slow. 5 degree aim spread.",
		"color": Color("#ff9a3d"),
		"starting_ball_id": "ember",
		"endurance": 4, "strength": 4, "leadership": 5, "speed": 6, "dexterity": 5, "intelligence": 5,
		"fire_interval_mult": 0.5, "damage_mult": 0.75,
		"autofire_only": true, "ignore_fire_penalty": true, "aim_spread_deg": 5.0,
	},
	"piercer": {
		"id": "piercer",
		"display_name": "PIERCER",
		"tagline": "THREAD THE CROWD",
		"rules_text": "All balls pierce enemies until they hit a wall. Damage -15% (x0.85). Starts with Venom.",
		"color": Color("#b95cff"),
		"starting_ball_id": "venom",
		"endurance": 5, "strength": 6, "leadership": 6, "speed": 5, "dexterity": 4, "intelligence": 6,
		"pierce_enemies": true, "damage_mult": 0.85,
	},
}

# --- Effect tuning (all effect components read these arrays by level index) ---
const EFFECT_PARAMS := {
	"bleed": {
		"stacks": [2, 3, 4], "max_stacks": [8, 10, 12],
		"per_stack": [0.10, 0.14, 0.18], "duration": [5.0, 5.5, 6.0],
	},
	"burn": {
		"max_stacks": 3, "duration": 3.0, "tick": 1.0, "dps": [0.22, 0.30, 0.40],
	},
	"frost": {
		"chance": [0.25, 0.38, 0.50], "duration": [1.2, 1.5, 1.8], "bonus": [0.20, 0.30, 0.40],
	},
	"venom": {
		"max_stacks": 5, "duration": 6.0, "tick": 1.0, "dps": [0.14, 0.19, 0.25],
	},
	"chain": {
		"jumps": [2, 3, 3], "damage": [0.45, 0.55, 0.65],
		"range": [3.5, 3.8, 4.2], "falloff": 0.8,
	},
	"brood": {
		"chance": [0.30, 0.45, 0.60], "cap": 6, "speed_mult": 1.05, "damage_mult": 1.0,
	},
	"bomb": {
		"radius": [1.0, 1.15, 1.30], "damage": [0.55, 0.65, 0.80],
	},
	"ricochet_rune": {
		"per_stack": [0.12, 0.16, 0.20], "max_stacks": [3, 4, 5],
	},
	"corpse_charge": {
		"damage": [0.90, 1.25, 1.65], "radius": [2.0, 2.4, 2.9],
	},
}

# --- First batch of 10 original passives ---
const PASSIVE_DEFS := {
	"rapid_trigger": {
		"id": "rapid_trigger", "display_name": "RAPID TRIGGER", "tagline": "Faster volleys",
		"color": Color("#5cf5e6"),
		"modifiers": {"fire_rate_bonus": [0.15, 0.32, 0.52]},
		"upgrade_texts": [
			"Fire rate +15%.",
			"Lv1 -> Lv2: Fire rate bonus +15% -> +32% (+17%).",
			"Lv2 -> Lv3: Fire rate bonus +32% -> +52% (+20%).",
		],
	},
	"swift_boots": {
		"id": "swift_boots", "display_name": "SWIFT BOOTS", "tagline": "Never slow down",
		"color": Color("#ffe27a"),
		"modifiers": {"move_speed_mult": [1.12, 1.25, 1.40], "cancel_fire_penalty": true},
		"upgrade_texts": [
			"Move speed +12%. Cancels the firing movement penalty.",
			"Lv1 -> Lv2: Move speed +12% -> +25% (+13%). Still cancels firing slow.",
			"Lv2 -> Lv3: Move speed +25% -> +40% (+15%). Still cancels firing slow.",
		],
	},
	"magnet_core": {
		"id": "magnet_core", "display_name": "MAGNET CORE", "tagline": "Wider pull",
		"color": Color("#7fe8ff"),
		"modifiers": {"catch_radius_add": [0.20, 0.42, 0.68], "pickup_radius_add": [0.50, 1.00, 1.60]},
		"upgrade_texts": [
			"Catch radius +0.20u. Pickup radius +0.50u.",
			"Lv1 -> Lv2: Catch radius +0.20 -> +0.42u (+0.22u). Pickup radius +0.50 -> +1.00u (+0.50u).",
			"Lv2 -> Lv3: Catch radius +0.42 -> +0.68u (+0.26u). Pickup radius +1.00 -> +1.60u (+0.60u).",
		],
	},
	"crit_lens": {
		"id": "crit_lens", "display_name": "CRIT LENS", "tagline": "Spot the weak point",
		"color": Color("#ffd166"),
		"modifiers": {"crit_chance_add": [0.06, 0.13, 0.22]},
		"upgrade_texts": [
			"Critical hit chance +6 percentage points.",
			"Lv1 -> Lv2: Critical chance bonus +6% -> +13% (+7 points).",
			"Lv2 -> Lv3: Critical chance bonus +13% -> +22% (+9 points).",
		],
	},
	"launch_spring": {
		"id": "launch_spring", "display_name": "LAUNCH SPRING", "tagline": "Faster rebounds",
		"color": Color("#ffb15c"),
		"modifiers": {"ball_speed_mult": [1.12, 1.25, 1.42]},
		"upgrade_texts": [
			"Ball speed +12% (x1.12).",
			"Lv1 -> Lv2: Ball speed x1.12 -> x1.25 (+13%).",
			"Lv2 -> Lv3: Ball speed x1.25 -> x1.42 (+17%).",
		],
	},
	"ricochet_rune": {
		"id": "ricochet_rune", "display_name": "RICOCHET RUNE", "tagline": "Bank shots hit harder",
		"color": Color("#9dff8a"),
		"effects": [{"id": "ricochet_rune"}],
		"upgrade_texts": [
			"Each wall bounce grants +12% next-hit damage (max 3 stacks); one hit consumes all stacks.",
			"Lv1 -> Lv2: Bonus per bounce +12% -> +16%; max stacks 3 -> 4.",
			"Lv2 -> Lv3: Bonus per bounce +16% -> +20%; max stacks 4 -> 5.",
		],
	},
	"blast_powder": {
		"id": "blast_powder", "display_name": "BLAST POWDER", "tagline": "Bigger bursts",
		"color": Color("#ff8a4c"),
		"modifiers": {"aoe_radius_mult": [1.15, 1.32, 1.55], "aoe_damage_mult": [1.15, 1.32, 1.55]},
		"upgrade_texts": [
			"AoE radius +15% (x1.15). AoE damage +15% (x1.15).",
			"Lv1 -> Lv2: AoE radius x1.15 -> x1.32 (+17%). AoE damage x1.15 -> x1.32 (+17%).",
			"Lv2 -> Lv3: AoE radius x1.32 -> x1.55 (+23%). AoE damage x1.32 -> x1.55 (+23%).",
		],
	},
	"vitality": {
		"id": "vitality", "display_name": "VITALITY", "tagline": "A deeper well",
		"color": Color("#7dff8a"),
		"modifiers": {"max_hp_add": [20.0, 45.0, 75.0]},
		"upgrade_texts": [
			"Max HP +20. Heal 20 HP immediately.",
			"Lv1 -> Lv2: Max HP bonus +20 -> +45 (+25). Heal 25 HP immediately.",
			"Lv2 -> Lv3: Max HP bonus +45 -> +75 (+30). Heal 30 HP immediately.",
		],
	},
	"plating": {
		"id": "plating", "display_name": "PLATING", "tagline": "Blunt the blows",
		"color": Color("#a9b8ff"),
		"modifiers": {"damage_taken_mult": [0.92, 0.84, 0.75]},
		"upgrade_texts": [
			"Damage taken -8% (x0.92).",
			"Lv1 -> Lv2: Damage taken x0.92 -> x0.84 (-16%).",
			"Lv2 -> Lv3: Damage taken x0.84 -> x0.75 (-25%).",
		],
	},
	"corpse_charge": {
		"id": "corpse_charge", "display_name": "CORPSE CHARGE", "tagline": "Death is contagious",
		"color": Color("#ff6b81"),
		"effects": [{"id": "corpse_charge"}],
		"upgrade_texts": [
			"Enemies explode on death: 90% base damage to foes within 2.0u.",
			"Lv1 -> Lv2: Death blast 90% -> 125% base damage; radius 2.0 -> 2.4u.",
			"Lv2 -> Lv3: Death blast 125% -> 165% base damage; radius 2.4 -> 2.9u.",
		],
	},
}

# ===========================================================================
# Phase 3 data: EnemyDefinition catalog, FormationSpawner defaults, Stages
# ===========================================================================
const ENEMY_IDS := ["mireling", "skitter", "brute", "thorncast", "gloamjelly", "motejelly", "sporevent", "sporeling", "gravemaw"]
const DEFAULT_ENEMY_ID := "mireling"

const ENEMY_DEFS := {
	"mireling": {
		"id": "mireling", "display_name": "MIRELING", "ai": "melee", "model_id": "mireling",
		"tags": ["enemy", "bog", "swarm"],
		"hp": 34.0, "speed": 1.12, "damage": 6.0, "score": 10, "xp": 4,
		"radius": 0.72, "height": 2.15, "scale": 1.20, "windup": 0.34, "attack_range": 1.42,
		"attack_interval": 1.15, "kb_resist": 0.0, "telegraph_radius": 1.42,
		"color": Color("#62e36b"), "bar_color": Color("#7dff8a"), "accent_color": Color("#ffe35a"), "boss": false,
		"drops": {"gold_min": 1, "gold_max": 2, "gold_chunks": 1, "material_chance": 0.07, "heal_chance": 0.025, "heal_amount": 8.0},
	},
	"skitter": {
		"id": "skitter", "display_name": "SKITTER", "ai": "melee", "model_id": "skitter",
		"tags": ["enemy", "swarm", "fast"],
		"hp": 22.0, "speed": 1.85, "damage": 5.0, "score": 12, "xp": 5,
		"radius": 0.58, "height": 2.70, "scale": 1.12, "windup": 0.24, "attack_range": 1.30,
		"attack_interval": 0.90, "kb_resist": 0.10, "telegraph_radius": 1.30,
		"color": Color("#ff4d9d"), "bar_color": Color("#ff79bb"), "accent_color": Color("#fff27a"), "boss": false,
		"drops": {"gold_min": 1, "gold_max": 2, "gold_chunks": 1, "material_chance": 0.08, "heal_chance": 0.02, "heal_amount": 8.0},
	},
	"brute": {
		"id": "brute", "display_name": "STONEBRUTE", "ai": "melee", "model_id": "brute",
		"tags": ["enemy", "heavy"],
		"hp": 108.0, "speed": 0.78, "damage": 13.0, "score": 30, "xp": 12,
		"radius": 0.90, "height": 3.15, "scale": 1.10, "windup": 0.48, "attack_range": 1.74,
		"attack_interval": 1.35, "kb_resist": 0.50, "telegraph_radius": 1.74,
		"color": Color("#8b6cff"), "bar_color": Color("#ffb15c"), "accent_color": Color("#ffb347"), "boss": false,
		"drops": {"gold_min": 4, "gold_max": 7, "gold_chunks": 3, "material_chance": 0.30, "material_min": 1, "material_max": 2, "heal_chance": 0.10, "heal_amount": 14.0},
	},
	"thorncast": {
		"id": "thorncast", "display_name": "THORNCAST", "ai": "ranged", "model_id": "thorncast",
		"tags": ["enemy", "ranged", "reed"],
		"hp": 44.0, "speed": 0.92, "damage": 6.0, "score": 22, "xp": 9,
		"radius": 0.64, "height": 2.45, "scale": 1.16, "windup": 0.48, "attack_range": 7.4,
		"attack_interval": 2.65, "kb_resist": 0.05, "telegraph_radius": 0.92,
		"color": Color("#8fd44a"), "bar_color": Color("#d7ff6b"), "accent_color": Color("#ffb347"), "boss": false,
		"drops": {"gold_min": 2, "gold_max": 4, "gold_chunks": 2, "material_chance": 0.16, "heal_chance": 0.04, "heal_amount": 8.0},
		"ranged": {
			"retreat_dist": 2.7,
			"pattern": {"pattern": "fan", "count": 1, "spread_deg": 0.0, "speed": 5.4, "radius": 0.22, "lifetime": 6.0, "color": Color("#ffcf5c")},
		},
	},
	"gloamjelly": {
		"id": "gloamjelly", "display_name": "GLOAMJELLY", "ai": "melee", "model_id": "gloamjelly",
		"tags": ["enemy", "splitter", "jelly"],
		"hp": 88.0, "speed": 0.82, "damage": 9.0, "score": 28, "xp": 14,
		"radius": 0.82, "height": 2.10, "scale": 1.22, "windup": 0.42, "attack_range": 1.50,
		"attack_interval": 1.40, "kb_resist": 0.15, "telegraph_radius": 1.50,
		"color": Color("#39c9d6"), "bar_color": Color("#8ff7ff"), "accent_color": Color("#c4ff5a"), "boss": false,
		"drops": {"gold_min": 3, "gold_max": 5, "gold_chunks": 2, "material_chance": 0.18, "heal_chance": 0.05, "heal_amount": 12.0},
		"split": {"kind": "motejelly", "count": 2, "hp_mult": 0.70, "damage_mult": 0.65, "spread": 0.72, "offset_z": 0.18},
	},
	"motejelly": {
		"id": "motejelly", "display_name": "MOTEJELLY", "ai": "melee", "model_id": "motejelly",
		"tags": ["enemy", "jelly", "split_child"],
		"hp": 34.0, "speed": 1.38, "damage": 6.0, "score": 10, "xp": 7,
		"radius": 0.52, "height": 1.45, "scale": 1.0, "windup": 0.24, "attack_range": 1.10,
		"attack_interval": 0.95, "kb_resist": 0.0, "telegraph_radius": 1.10,
		"color": Color("#6fe7f0"), "bar_color": Color("#b8fbff"), "accent_color": Color("#d6ff7a"), "boss": false,
		"drops": {"gold_min": 1, "gold_max": 2, "gold_chunks": 1, "material_chance": 0.08, "heal_chance": 0.02, "heal_amount": 6.0},
	},
	"sporevent": {
		"id": "sporevent", "display_name": "SPOREVENT", "ai": "spawner", "model_id": "sporevent",
		"tags": ["enemy", "spawner", "nest"],
		"hp": 122.0, "speed": 0.42, "damage": 0.0, "score": 40, "xp": 16,
		"radius": 0.95, "height": 2.85, "scale": 1.25, "windup": 0.60, "attack_range": 1.20,
		"attack_interval": 99.0, "kb_resist": 0.35, "telegraph_radius": 1.20,
		"color": Color("#c95cff"), "bar_color": Color("#e0a0ff"), "accent_color": Color("#ffb347"), "boss": false,
		"drops": {"gold_min": 4, "gold_max": 6, "gold_chunks": 3, "material_chance": 0.28, "material_min": 1, "material_max": 2, "heal_chance": 0.10, "heal_amount": 14.0},
		"spawner": {
			"kind": "sporeling", "interval": 2.9, "first_delay": 1.2, "cap": 4, "max_total": 10,
			"hold_range": 7.6, "offsets": [-0.78, 0.78],
		},
	},
	"sporeling": {
		"id": "sporeling", "display_name": "SPORELING", "ai": "melee", "model_id": "sporeling",
		"tags": ["enemy", "spore", "swarm"],
		"hp": 18.0, "speed": 1.55, "damage": 4.0, "score": 6, "xp": 3,
		"radius": 0.45, "height": 1.35, "scale": 1.05, "windup": 0.22, "attack_range": 1.10,
		"attack_interval": 0.95, "kb_resist": 0.0, "telegraph_radius": 1.10,
		"color": Color("#ff8f5c"), "bar_color": Color("#ffb37a"), "accent_color": Color("#ffe35a"), "boss": false,
		"drops": {"gold_min": 1, "gold_max": 1, "gold_chunks": 1, "material_chance": 0.04, "heal_chance": 0.015, "heal_amount": 6.0},
	},
	"gravemaw": {
		"id": "gravemaw", "display_name": "GRAVEMAW", "boss_title": "THE GATE EYE", "ai": "boss", "model_id": "gravemaw",
		"tags": ["enemy", "boss", "abyss"],
		"hp": 490.0, "speed": 0.68, "damage": 20.0, "score": 250, "xp": 40,
		"radius": 1.18, "height": 4.85, "scale": 1.05, "windup": 0.62, "attack_range": 2.20,
		"attack_interval": 1.45, "kb_resist": 0.90, "telegraph_radius": 2.20,
		"color": Color("#ff4fd8"), "bar_color": Color("#ff5ce0"), "accent_color": Color("#ff4fd8"), "boss": true,
		"drops": {"gold_min": 24, "gold_max": 34, "gold_chunks": 6, "material_chance": 1.0, "material_min": 4, "material_max": 6, "heal_chance": 1.0, "heal_amount": 30.0, "heal_chunks": 2},
		"boss_phases": [
			{
				"name": "PHASE I", "threshold": 1.0, "speed_mult": 1.0, "attack_interval_mult": 1.0, "damage_mult": 1.0,
				"shot_interval": 4.2, "summon_interval": 0.0, "summon_kind": "", "summon_count": 0,
				"shot_pattern": {"pattern": "fan", "count": 3, "spread_deg": 28.0, "speed": 5.2, "radius": 0.24, "lifetime": 6.5, "color": Color("#ff6be0")},
				"core_color": Color("#ff4fd8"), "bar_color": Color("#ff5ce0"),
			},
			{
				"name": "PHASE II", "threshold": 0.66, "speed_mult": 1.12, "attack_interval_mult": 0.88, "damage_mult": 1.10,
				"shot_interval": 3.3, "summon_interval": 9.5, "summon_kind": "skitter", "summon_count": 2,
				"enter_summon": {"kind": "skitter", "count": 2},
				"shot_pattern": {"pattern": "fan", "count": 5, "spread_deg": 44.0, "speed": 5.7, "radius": 0.25, "lifetime": 6.5, "color": Color("#ffb04d")},
				"core_color": Color("#ff9a3d"), "bar_color": Color("#ffb04d"),
			},
			{
				"name": "PHASE III", "threshold": 0.33, "speed_mult": 1.24, "attack_interval_mult": 0.78, "damage_mult": 1.20,
				"shot_interval": 2.6, "summon_interval": 7.5, "summon_kind": "sporeling", "summon_count": 3,
				"enter_summon": {"kind": "sporeling", "count": 3},
				"shot_pattern": {"pattern": "ring", "count": 12, "spread_deg": 0.0, "speed": 5.0, "radius": 0.26, "lifetime": 6.0, "color": Color("#ff526d")},
				"core_color": Color("#ff3b5c"), "bar_color": Color("#ff526d"),
			},
		],
	},
}

# --- FormationSpawner layout defaults (positions/times are clamped by live lane width) ---
const FORMATION_DEFAULTS := {
	"line": {"step": 0.06, "spacing": 1.15},
	"v": {"step": 0.18, "spacing": 1.0},
	"arc": {"step": 0.0, "spread": 2.1, "arc_delay": 0.32},
	"pincer": {"step": 0.16, "spacing": 0.85, "edge_margin": 0.25},
	"columns": {"step": 0.45, "spacing": 1.6},
	"scatter": {"duration": 2.0, "jitter": 0.12, "seed": 101},
	"single": {"step": 0.0},
}

const FORMATION_TYPES := ["line", "v", "arc", "pincer", "columns", "scatter", "single"]

# --- 6 original handcrafted stages (Phase 3). arena_half_width drives expansion + camera framing. ---
const BASE_LANE_HALF_WIDTH := 4.5
const STAGE_DEFS := [
	{
		"title": "MIRELING SCOUTS", "subtitle": "THE DEEP STIRS", "color": Color("#7dff8a"),
		"arena_half_width": 4.5, "camera_zoom": 1.0,
		"groups": [
			{"formation": "line", "kind": "mireling", "count": 5, "time": 0.8, "spacing": 1.05},
			{"formation": "v", "kind": "mireling", "count": 4, "time": 2.6, "spacing": 0.95, "step": 0.18},
		],
	},
	{
		"title": "THORNCAST RIDGE", "subtitle": "ARROWS IN THE REEDS", "color": Color("#d7ff6b"),
		"arena_half_width": 4.5, "camera_zoom": 1.0,
		"groups": [
			{"formation": "arc", "kind": "skitter", "count": 6, "time": 0.7, "spread": 1.85, "arc_delay": 0.30},
			{"formation": "line", "kind": "mireling", "count": 4, "time": 1.5, "spacing": 1.2},
			{"formation": "columns", "kind": "thorncast", "count": 3, "time": 2.7, "spacing": 1.7, "step": 0.5},
		],
	},
	{
		"title": "GLOAMJELLY BLOOM", "subtitle": "EVERY DROP SPLITS", "color": Color("#8ff7ff"),
		"arena_half_width": 4.75, "camera_zoom": 1.03,
		"groups": [
			{"formation": "pincer", "kind": "skitter", "count": 6, "time": 0.8, "spacing": 0.82, "step": 0.16},
			{"formation": "v", "kind": "gloamjelly", "count": 3, "time": 2.1, "spacing": 1.35, "step": 0.28},
			{"formation": "line", "kind": "thorncast", "count": 2, "time": 3.5, "spacing": 1.8},
		],
	},
	{
		"title": "SPOREVENT GARDEN", "subtitle": "THE NEST BREATHES", "color": Color("#e0a0ff"),
		"arena_half_width": 5.0, "camera_zoom": 1.06,
		"groups": [
			{"formation": "line", "kind": "sporevent", "count": 2, "time": 1.0, "spacing": 2.5},
			{"formation": "arc", "kind": "gloamjelly", "count": 3, "time": 2.4, "spread": 2.05, "arc_delay": 0.30},
			{"formation": "pincer", "kind": "skitter", "count": 6, "time": 3.8, "spacing": 0.85, "step": 0.15},
			{"formation": "scatter", "kind": "mireling", "count": 5, "time": 5.2, "duration": 2.0, "seed": 441},
		],
	},
	{
		"title": "THE CRIMSON PRESS", "subtitle": "HOLD THE LANE", "color": Color("#ff6b81"),
		"arena_half_width": 5.25, "camera_zoom": 1.09,
		"groups": [
			{"formation": "columns", "kind": "brute", "count": 3, "time": 1.0, "spacing": 1.75, "step": 0.6},
			{"formation": "pincer", "kind": "skitter", "count": 8, "time": 2.4, "spacing": 0.78, "step": 0.14},
			{"formation": "v", "kind": "thorncast", "count": 4, "time": 4.0, "spacing": 1.15, "step": 0.2},
			{"formation": "line", "kind": "mireling", "count": 5, "time": 5.8, "spacing": 1.15},
			{"formation": "scatter", "kind": "gloamjelly", "count": 2, "time": 7.2, "duration": 1.2, "seed": 882},
		],
	},
	{
		"title": "GRAVEMAW", "subtitle": "THE GATE OPENS ITS EYE", "color": Color("#ff5ce0"),
		"arena_half_width": 5.7, "camera_zoom": 1.13, "boss": true,
		"groups": [
			{"formation": "line", "kind": "skitter", "count": 4, "time": 0.7, "spacing": 1.4},
			{"formation": "line", "kind": "mireling", "count": 4, "time": 1.5, "spacing": 1.5},
			{"formation": "single", "kind": "gravemaw", "count": 1, "time": 2.3, "center_x": 0.0},
		],
	},
]

static var _character_cache: Dictionary = {}
static var _passive_cache: Dictionary = {}
static var _enemy_cache: Dictionary = {}


static func _ensure_characters() -> void:
	if not _character_cache.is_empty():
		return
	for id in CHARACTER_DEFS.keys():
		_character_cache[id] = CharacterDefinition.from_dict(CHARACTER_DEFS[id])


static func character(id: String) -> CharacterDefinition:
	_ensure_characters()
	if _character_cache.has(id):
		return _character_cache[id]
	return _character_cache[DEFAULT_CHARACTER_ID]


static func character_ids() -> Array:
	return CHARACTER_IDS.duplicate()


static func _ensure_passives() -> void:
	if not _passive_cache.is_empty():
		return
	for id in PASSIVE_DEFS.keys():
		_passive_cache[id] = PassiveDefinition.from_dict(PASSIVE_DEFS[id])


static func passive(id: String) -> PassiveDefinition:
	_ensure_passives()
	if _passive_cache.has(id):
		return _passive_cache[id]
	return null


static func passive_ids() -> Array:
	return PASSIVE_DEFS.keys()


static func xp_to_next(level: int) -> float:
	var l: int = maxi(1, level)
	return XP_BASE + float(l - 1) * XP_PER_LEVEL + floor(pow(float(l - 1), 1.35) * 4.0)


static func xp_for_enemy(kind: String) -> int:
	return enemy(kind).xp


static func _ensure_enemies() -> void:
	if not _enemy_cache.is_empty():
		return
	for id in ENEMY_DEFS.keys():
		_enemy_cache[id] = EnemyDefinition.from_dict(ENEMY_DEFS[id])


static func enemy(kind: String) -> EnemyDefinition:
	_ensure_enemies()
	if _enemy_cache.has(kind):
		return _enemy_cache[kind]
	return _enemy_cache[DEFAULT_ENEMY_ID]


static func has_enemy(kind: String) -> bool:
	return ENEMY_DEFS.has(kind)


static func enemy_ids() -> Array:
	return ENEMY_IDS.duplicate()


static func stage_count() -> int:
	return STAGE_DEFS.size()


static func stage_def(index: int) -> Dictionary:
	return STAGE_DEFS[clampi(index, 0, STAGE_DEFS.size() - 1)]


static func formation_default(formation: String) -> Dictionary:
	return FORMATION_DEFAULTS.get(formation, FORMATION_DEFAULTS["single"])


static func empty_materials() -> Dictionary:
	var out: Dictionary = {}
	for id in MATERIAL_IDS:
		out[str(id)] = 0
	return out


# ===========================================================================
# Phase 4 data: Fusion Reactor / Fission / Fusion / Evolution / 6 recipes
# ===========================================================================
const FUSION_LEVEL := 3                  # both components (and evolution input) must be Lv3
const FUSION_SLOT_COUNT := 4
const EVOLVED_DAMAGE_MULT := 1.30
const EVOLVED_SPEED_MULT := 1.08
const EVOLVED_RELOAD_MULT := 0.85
const EVOLVED_EFFECT_MULT := 1.25

const FUSION_IDS := ["cinderfang", "hoarfang", "sparkhive", "siegebreaker", "rimebite", "pyrebloom"]

# Six original fusion orbs. Non-evolved effect values match the base effect tables at
# each ball level; evolving a Lv3 fusion orb applies EVOLVED_* multipliers globally.
const FUSION_BALL_DEFS := {
	"cinderfang": {
		"id": "cinderfang", "display_name": "CINDERFANG", "description": "Serrated x Ember fusion. Razor fire.",
		"is_fusion": true, "damage_mult": 1.35, "speed_mult": 1.04, "size": 0.42,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 1.9,
		"tags": ["ball", "special", "fusion", "bleed", "burn"],
		"color": Color("#ff9a3d"), "ring_color": Color("#ffe6a8"), "light_color": Color("#ffb347"), "glow_alpha": 0.36,
		"texture_id": "cinderfang", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 1.02,
		"effects": [{"id": "bleed"}, {"id": "burn"}],
		"level_notes": [
			"DMG x1.35. Hits add Bleed 2 (cap 8, 5.0s) and Burn 1 (max 3, 3.0s, 22%/s).",
			"DMG x1.82. Bleed 3 (cap 10, 5.5s, 14%/stack); Burn 30%/s (max 3, 3.0s).",
			"DMG x2.30. Bleed 4 (cap 12, 6.0s, 18%/stack); Burn 40%/s (max 3, 3.0s).",
		],
	},
	"hoarfang": {
		"id": "hoarfang", "display_name": "HOARFANG", "description": "Frost x Venom fusion. Freezing toxin.",
		"is_fusion": true, "damage_mult": 1.15, "speed_mult": 1.03, "size": 0.40,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 1.6,
		"tags": ["ball", "special", "fusion", "frost", "venom"],
		"color": Color("#7fe8ff"), "ring_color": Color("#e6fbff"), "light_color": Color("#6fdcff"), "glow_alpha": 0.35,
		"texture_id": "hoarfang", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 1.10,
		"effects": [{"id": "frost"}, {"id": "venom"}],
		"level_notes": [
			"DMG x1.15. Freeze 25% for 1.2s (+20% dmg); Poison 1 (max 5, 6.0s, 14%/s).",
			"DMG x1.55. Freeze 38% for 1.5s (+30% dmg); Poison 19%/s (max 5, 6.0s).",
			"DMG x1.96. Freeze 50% for 1.8s (+40% dmg); Poison 25%/s (max 5, 6.0s).",
		],
	},
	"sparkhive": {
		"id": "sparkhive", "display_name": "SPARKHIVE", "description": "Spark x Brood fusion. Living storm.",
		"is_fusion": true, "damage_mult": 1.18, "speed_mult": 1.06, "size": 0.40,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 1.3,
		"tags": ["ball", "special", "fusion", "chain", "brood"],
		"color": Color("#ffe24a"), "ring_color": Color("#fff4a8"), "light_color": Color("#ffd84a"), "glow_alpha": 0.36,
		"texture_id": "sparkhive", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 1.18,
		"effects": [{"id": "chain"}, {"id": "brood"}],
		"level_notes": [
			"DMG x1.18. Chain 2 foes (3.5u, 45%/36%); Brood 30% chance (max 6 alive).",
			"DMG x1.59. Chain 3 foes (3.8u, 55%/44%/35%); Brood 45% chance (max 6).",
			"DMG x2.01. Chain 3 foes (4.2u, 65%/52%/42%); Brood 60% chance (max 6).",
		],
	},
	"siegebreaker": {
		"id": "siegebreaker", "display_name": "SIEGEBREAKER", "description": "Heavy x Bomb fusion. Walking mortar.",
		"is_fusion": true, "damage_mult": 2.45, "speed_mult": 0.72, "size": 0.56,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 3.4,
		"consume_on_hit": true, "special_cooldown": 4.0, "explosion_radius": 2.1, "explosion_damage_mult": 0.55,
		"tags": ["ball", "special", "fusion", "heavy", "bomb", "aoe"],
		"color": Color("#ff8a3d"), "ring_color": Color("#ffd9a0"), "light_color": Color("#ff9a3d"), "glow_alpha": 0.38,
		"texture_id": "siegebreaker", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 0.78,
		"effects": [{"id": "bomb"}],
		"level_notes": [
			"DMG x2.45. First hit explodes (2.1u) for 55% of hit damage, then 4.0s cooldown.",
			"DMG x3.31. Explosion 2.4u for 65% of hit damage, then 4.0s cooldown.",
			"DMG x4.17. Explosion 2.7u for 80% of hit damage, then 4.0s cooldown.",
		],
	},
	"rimebite": {
		"id": "rimebite", "display_name": "RIMEBITE", "description": "Serrated x Frost fusion. Shivering cuts.",
		"is_fusion": true, "damage_mult": 1.12, "speed_mult": 1.05, "size": 0.41,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 1.8,
		"tags": ["ball", "special", "fusion", "bleed", "frost"],
		"color": Color("#6fe0a0"), "ring_color": Color("#d6ffec"), "light_color": Color("#7fffd4"), "glow_alpha": 0.34,
		"texture_id": "rimebite", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 1.06,
		"effects": [{"id": "bleed"}, {"id": "frost"}],
		"level_notes": [
			"DMG x1.12. Bleed 2 (cap 8, 5.0s); Freeze 25% for 1.2s (+20% dmg).",
			"DMG x1.51. Bleed 3 (cap 10, 5.5s); Freeze 38% for 1.5s (+30% dmg).",
			"DMG x1.90. Bleed 4 (cap 12, 6.0s); Freeze 50% for 1.8s (+40% dmg).",
		],
	},
	"pyrebloom": {
		"id": "pyrebloom", "display_name": "PYREBLOOM", "description": "Ember x Venom fusion. Blooming plague-fire.",
		"is_fusion": true, "damage_mult": 1.10, "speed_mult": 1.04, "size": 0.41,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 1.7,
		"tags": ["ball", "special", "fusion", "burn", "venom"],
		"color": Color("#e04a8a"), "ring_color": Color("#ffc2e2"), "light_color": Color("#ff5ca8"), "glow_alpha": 0.35,
		"texture_id": "pyrebloom", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 1.05,
		"effects": [{"id": "burn"}, {"id": "venom"}],
		"level_notes": [
			"DMG x1.10. Burn 1 stack (max 3, 3.0s, 22%/s) + Poison 1 (max 5, 6.0s, 14%/s).",
			"DMG x1.49. Burn 30%/s (max 3, 3.0s); Poison 19%/s (max 5, 6.0s).",
			"DMG x1.87. Burn 40%/s (max 3, 3.0s); Poison 25%/s (max 5, 6.0s).",
		],
	},
}

# 6 fusion recipes: two max-level (Lv3) base specials -> one fusion orb at Lv1.
const FUSION_RECIPES := [
	{"id": "cinderfang", "inputs": ["serrated", "ember"], "result": "cinderfang", "summary": "BLEED + BURN"},
	{"id": "hoarfang", "inputs": ["frost", "venom"], "result": "hoarfang", "summary": "FREEZE + POISON"},
	{"id": "sparkhive", "inputs": ["spark", "brood"], "result": "sparkhive", "summary": "CHAIN + BROOD"},
	{"id": "siegebreaker", "inputs": ["heavy", "bomb"], "result": "siegebreaker", "summary": "HEAVY DETONATOR"},
	{"id": "rimebite", "inputs": ["serrated", "frost"], "result": "rimebite", "summary": "BLEED + FREEZE"},
	{"id": "pyrebloom", "inputs": ["ember", "venom"], "result": "pyrebloom", "summary": "BURN + POISON"},
]

static var _fusion_recipe_cache: Dictionary = {}


static func fusion_ids() -> Array:
	return FUSION_IDS.duplicate()


static func is_fusion_id(id: String) -> bool:
	return FUSION_IDS.has(id)


static func fusion_recipes() -> Array:
	return FUSION_RECIPES.duplicate(true)


static func fusion_recipe_count() -> int:
	return FUSION_RECIPES.size()


static func fusion_recipe(index: int) -> Dictionary:
	if index < 0 or index >= FUSION_RECIPES.size():
		return {}
	return FUSION_RECIPES[index]


static func recipe_for_result(result_id: String) -> Dictionary:
	if _fusion_recipe_cache.is_empty():
		for rec in FUSION_RECIPES:
			_fusion_recipe_cache[str(rec.result)] = rec
	return _fusion_recipe_cache.get(result_id, {})


# ===========================================================================
# Phase 5 data: drops, persistent profile, permanent currencies, meta upgrades
# ===========================================================================
const PROFILE_PATH := "user://abyss_profile.json"
const PROFILE_VERSION := 1
const HISTORY_MAX := 12

# Permanent currencies: three shard types collected in runs + aether from unspent gold.
const CURRENCY_IDS := ["ember_shard", "frost_shard", "void_ash", "aether"]
const CURRENCY_NAMES := {"ember_shard": "EMBER", "frost_shard": "FROST", "void_ash": "VOID", "aether": "AETHER"}
const CURRENCY_COLORS := {
	"ember_shard": Color("#ff8a3d"),
	"frost_shard": Color("#5cd8ff"),
	"void_ash": Color("#b06cff"),
	"aether": Color("#ffe27a"),
}
const AETHER_GOLD_COST := 5              # every 5 unspent run gold banks as 1 aether at settlement
const MATERIAL_WEIGHTS := {"ember_shard": 0.38, "frost_shard": 0.34, "void_ash": 0.28}

# --- Drop tuning (per-enemy tables live in ENEMY_DEFS[kind].drops) ---
const DROP_RNG_SEED := 90210
const DROP_GOLD_COLOR := Color("#ffc857")
const DROP_GOLD_CORE_COLOR := Color("#fff0b0")
const DROP_HEAL_COLOR := Color("#7dff9a")
const DROP_HEAL_CORE_COLOR := Color("#e8ffef")
const DROP_MAGNET_MULT := 2.5
const DROP_COLLECT_RADIUS := 0.55
const DROP_MAX_GOLD := 90                # live gold coins on the floor
const DROP_MAX_MATERIALS := 48           # live material shards on the floor
const DROP_MAX_HEALS := 14               # live heal motes on the floor
const DROP_DEFAULT_GOLD_MIN := 1
const DROP_DEFAULT_GOLD_MAX := 2
const DROP_DEFAULT_GOLD_CHUNKS := 1
const DROP_DEFAULT_MATERIAL_CHANCE := 0.06
const DROP_DEFAULT_MATERIAL_MIN := 1
const DROP_DEFAULT_MATERIAL_MAX := 1
const DROP_DEFAULT_HEAL_CHANCE := 0.02
const DROP_DEFAULT_HEAL_AMOUNT := 8.0
const DROP_DEFAULT_HEAL_CHUNKS := 1
const DROP_MATERIAL_IDS_BY_KEY := ["ember_shard", "frost_shard", "void_ash"]

# --- Debug (F1-F5) tunables ---
const DEBUG_MINIBOSS_KIND := "brute"
const DEBUG_MINIBOSS_HP_MULT := 2.4
const DEBUG_MINIBOSS_DAMAGE_MULT := 1.4
const DEBUG_MINIBOSS_Z := -4.6

# --- Permanent (meta) upgrades: bought with banked currencies in the Workshop ---
# Each level applies its `values[level - 1]` total to PlayerStats.permanent_bonuses().
const META_UPGRADE_IDS := ["warded_soul", "ember_edge", "magnet_sigil", "gilded_pact", "scholar_lamp", "fortune_charm"]

const META_UPGRADE_DEFS := {
	"warded_soul": {
		"id": "warded_soul", "display_name": "WARDED SOUL", "tagline": "A deeper lantern well",
		"color": Color("#7dff8a"), "bonus_key": "max_hp_add", "values": [10.0, 20.0, 30.0, 40.0, 50.0],
		"costs": [
			{"ember_shard": 2},
			{"ember_shard": 4, "frost_shard": 1},
			{"ember_shard": 6, "frost_shard": 3},
			{"ember_shard": 9, "frost_shard": 5, "void_ash": 1},
			{"ember_shard": 12, "frost_shard": 7, "void_ash": 3},
		],
		"level_texts": ["Max HP +10", "Max HP +20", "Max HP +30", "Max HP +40", "Max HP +50"],
	},
	"ember_edge": {
		"id": "ember_edge", "display_name": "EMBER EDGE", "tagline": "Every orb bites deeper",
		"color": Color("#ff9a3d"), "bonus_key": "damage_mult", "values": [1.04, 1.08, 1.12, 1.16, 1.20],
		"costs": [
			{"ember_shard": 3},
			{"ember_shard": 5, "void_ash": 1},
			{"ember_shard": 8, "void_ash": 2},
			{"ember_shard": 11, "frost_shard": 4, "void_ash": 4},
			{"ember_shard": 15, "frost_shard": 6, "void_ash": 6},
		],
		"level_texts": ["Base damage +4% (x1.04)", "Base damage +8% (x1.08)", "Base damage +12% (x1.12)", "Base damage +16% (x1.16)", "Base damage +20% (x1.20)"],
	},
	"magnet_sigil": {
		"id": "magnet_sigil", "display_name": "MAGNET SIGIL", "tagline": "Call the fallen closer",
		"color": Color("#7fe8ff"), "bonus_key": "pickup_radius_add", "values": [0.25, 0.50, 0.75, 1.00],
		"costs": [
			{"frost_shard": 2},
			{"frost_shard": 4, "ember_shard": 1},
			{"frost_shard": 7, "ember_shard": 3},
			{"frost_shard": 10, "ember_shard": 5, "void_ash": 2},
		],
		"level_texts": ["Pickup radius +0.25u", "Pickup radius +0.50u", "Pickup radius +0.75u", "Pickup radius +1.00u"],
	},
	"gilded_pact": {
		"id": "gilded_pact", "display_name": "GILDED PACT", "tagline": "The deep pays tribute",
		"color": Color("#ffc857"), "bonus_key": "gold_find_mult", "values": [1.10, 1.20, 1.30, 1.40],
		"costs": [
			{"ember_shard": 2, "frost_shard": 2},
			{"ember_shard": 4, "frost_shard": 4},
			{"ember_shard": 6, "frost_shard": 6, "void_ash": 1},
			{"ember_shard": 9, "frost_shard": 8, "void_ash": 3},
		],
		"level_texts": ["Gold from coins & skips +10% (x1.10)", "Gold from coins & skips +20% (x1.20)", "Gold from coins & skips +30% (x1.30)", "Gold from coins & skips +40% (x1.40)"],
	},
	"scholar_lamp": {
		"id": "scholar_lamp", "display_name": "SCHOLAR LAMP", "tagline": "Drink deeper of every mote",
		"color": Color("#b98cff"), "bonus_key": "xp_gain_mult", "values": [1.08, 1.16, 1.24, 1.32],
		"costs": [
			{"void_ash": 1, "frost_shard": 2},
			{"void_ash": 2, "frost_shard": 4},
			{"void_ash": 3, "frost_shard": 6, "ember_shard": 3},
			{"void_ash": 5, "frost_shard": 8, "ember_shard": 6},
		],
		"level_texts": ["XP from gems +8% (x1.08)", "XP from gems +16% (x1.16)", "XP from gems +24% (x1.24)", "XP from gems +32% (x1.32)"],
	},
	"fortune_charm": {
		"id": "fortune_charm", "display_name": "FORTUNE CHARM", "tagline": "The draft bends your way",
		"color": Color("#ff6bae"), "bonus_key": "reroll_free_add", "values": [1, 2],
		"costs": [
			{"frost_shard": 3, "void_ash": 1},
			{"frost_shard": 6, "void_ash": 3, "ember_shard": 4},
		],
		"level_texts": ["+1 free draft reroll each run", "+2 free draft rerolls each run"],
	},
}


static func empty_currencies() -> Dictionary:
	var out: Dictionary = {}
	for id in CURRENCY_IDS:
		out[str(id)] = 0
	return out


static func currency_name(id: String) -> String:
	return str(CURRENCY_NAMES.get(id, str(id).to_upper()))


static func currency_color(id: String) -> Color:
	if CURRENCY_COLORS.has(id):
		return CURRENCY_COLORS[id]
	return Color("#c5cdf2")


static func material_color(id: String) -> Color:
	return currency_color(id)


static func meta_upgrade_ids() -> Array:
	return META_UPGRADE_IDS.duplicate()


static func meta_count() -> int:
	return META_UPGRADE_IDS.size()


static func meta_upgrade(id: String) -> Dictionary:
	if META_UPGRADE_DEFS.has(id):
		return META_UPGRADE_DEFS[id]
	return {}


static func meta_max_level(id: String) -> int:
	var d: Dictionary = meta_upgrade(id)
	return int(d.get("values", []).size())


## Cost dictionary for buying `next_level` (1-based) of a meta upgrade. Empty when maxed/invalid.
static func meta_cost(id: String, next_level: int) -> Dictionary:
	var d: Dictionary = meta_upgrade(id)
	if d.is_empty():
		return {}
	var costs: Array = d.get("costs", [])
	if next_level < 1 or next_level > costs.size():
		return {}
	return costs[next_level - 1]


## True when `cost` can be paid from `bank` (currency id -> int).
static func can_afford(cost: Dictionary, bank: Dictionary) -> bool:
	for cid in cost.keys():
		if int(bank.get(str(cid), 0)) < int(cost[cid]):
			return false
	return true
