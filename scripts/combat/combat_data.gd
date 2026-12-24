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
const PLAYER_ZONE_MIN_Z := 1.2
const PLAYER_ZONE_MAX_Z := 5.0
const PLAYER_WALL_MARGIN := 0.85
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
		"effects": [],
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
		"effects": [],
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
		"effects": [],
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
		"effects": [],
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
		"effects": [],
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
		"effects": [],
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
		"effects": [],
	},
}

static var _balls_cache: Dictionary = {}


static func _ensure_balls() -> void:
	if not _balls_cache.is_empty():
		return
	_balls_cache["small"] = BallDefinition.from_dict(SMALL_BALL_DATA)
	for id in BALL_DEFS.keys():
		_balls_cache[id] = BallDefinition.from_dict(BALL_DEFS[id])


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
