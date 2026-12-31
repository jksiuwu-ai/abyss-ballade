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
	"display_name": "微光珠",
	"is_special": false,
	"description": "基礎球。特殊球槽尚未就緒時發射。",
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
		"display_name": "鋸齒球",
		"description": "鋒刃如鋸的棘刺球。",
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
			"傷害 x1.00。命中附加 2 層流血（上限 8 層，5.0 秒）。任何球命中流血敵人時，每層流血使基礎傷害 +10%。",
			"傷害 x1.00 -> x1.35。每次命中流血 2 -> 3 層（上限 8 -> 10 層），每層加成 +10% -> +14%，持續 5.0 -> 5.5 秒。",
			"傷害 x1.35 -> x1.70。每次命中流血 3 -> 4 層（上限 10 -> 12 層），每層加成 +14% -> +18%，持續 5.5 -> 6.0 秒。",
		],
	},
	"ember": {
		"id": "ember",
		"display_name": "餘燼球",
		"description": "悶燒不息的炭火球。",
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
			"傷害 x0.90。命中附加 1 層燃燒（上限 3 層），持續 3.0 秒。每秒每層造成基礎傷害的 22%。",
			"傷害 x0.90 -> x1.22。每層燃燒每秒傷害 22% -> 30% 基礎傷害（上限 3 層，3.0 秒）。",
			"傷害 x1.22 -> x1.53。每層燃燒每秒傷害 30% -> 40% 基礎傷害（上限 3 層，3.0 秒）。",
		],
	},
	"frost": {
		"id": "frost",
		"display_name": "寒霜球",
		"description": "環繞冰暈的寒冷珠體。",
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
			"傷害 x0.80。命中時有 25% 機率凍結敵人 1.2 秒。被凍結的敵人受到的所有傷害 +20%。",
			"傷害 x0.80 -> x1.08。凍結機率 25% -> 38%，持續 1.2 -> 1.5 秒，易傷 +20% -> +30%。",
			"傷害 x1.08 -> x1.36。凍結機率 38% -> 50%，持續 1.5 -> 1.8 秒，易傷 +30% -> +40%。",
		],
	},
	"venom": {
		"id": "venom",
		"display_name": "劇毒球",
		"description": "沸騰冒泡的紫羅蘭毒液球。",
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
			"傷害 x0.75。命中附加 1 層中毒（上限 5 層），持續 6.0 秒。每秒每層造成基礎傷害的 14%。",
			"傷害 x0.75 -> x1.01。每層中毒每秒傷害 14% -> 19% 基礎傷害（上限 5 層，6.0 秒）。",
			"傷害 x1.01 -> x1.28。每層中毒每秒傷害 19% -> 25% 基礎傷害（上限 5 層，6.0 秒）。",
		],
	},
	"spark": {
		"id": "spark",
		"display_name": "電弧球",
		"description": "蓄滿電流的風暴雷珠。",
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
			"傷害 x0.80。命中時連鎖至 3.5u 內最多 2 名附近敵人，造成 45% 傷害（第 2 名：36%）。",
			"傷害 x0.80 -> x1.08。連鎖 3.8u 內最多 3 名敵人，造成 55% / 44% / 35% 傷害。",
			"傷害 x1.08 -> x1.36。連鎖 4.2u 內最多 3 名敵人，造成 65% / 52% / 42% 傷害。",
		],
	},
	"heavy": {
		"id": "heavy",
		"display_name": "重型球",
		"description": "沉重厚實的青銅破城球。",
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
			"傷害 x2.20。球速 x0.65（-35%）。強力擊退 3.2。",
			"傷害 x2.20 -> x2.97（+35%）。球速維持 x0.65（-35%）；擊退 3.2。",
			"傷害 x2.97 -> x3.74（+35%）。球速維持 x0.65（-35%）；擊退 3.2。",
		],
	},
	"brood": {
		"id": "brood",
		"display_name": "繁衍球",
		"description": "會孕育子球的玫紅胞囊。",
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
			"傷害 x0.75。命中時有 30% 機率孕育一顆臨時小球（最多同時存在 6 顆）。",
			"傷害 x0.75 -> x1.01。孕育機率 30% -> 45%（最多同時存在 6 顆臨時球）。",
			"傷害 x1.01 -> x1.28。孕育機率 45% -> 60%（最多同時存在 6 顆臨時球）。",
		],
	},
	"bomb": {
		"id": "bomb",
		"display_name": "爆破球",
		"description": "首次命中即引爆，之後冷卻 3 秒。",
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
			"傷害 x0.90。首次命中時引爆（半徑 1.85u），對附近敵人造成命中傷害的 55%，之後冷卻 3.0 秒。",
			"傷害 x0.90 -> x1.22。爆炸威力 55% -> 65% 命中傷害；半徑 1.85 -> 2.13u。冷卻維持 3.0 秒。",
			"傷害 x1.22 -> x1.53。爆炸威力 65% -> 80% 命中傷害；半徑 2.13 -> 2.41u。冷卻維持 3.0 秒。",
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
		"tagline": "暮光咒師",
		"rules_text": "沒有特殊規則。六項屬性平均發展，開局配備可靠的鋸齒球。",
		"color": Color("#c46bff"),
		"model_id": "vesper",
		"starting_ball_id": "serrated",
		"endurance": 5, "strength": 5, "leadership": 5, "speed": 5, "dexterity": 5, "intelligence": 5,
	},
	"rapidist": {
		"id": "rapidist",
		"display_name": "RAPIDIST",
		"tagline": "射擊永不停歇",
		"rules_text": "射擊間隔減半（x0.50）。傷害 -25%（x0.75）。自動射擊鎖定開啟。無視射擊時的移動減速。瞄準散佈 5 度。",
		"color": Color("#ff9a3d"),
		"starting_ball_id": "ember",
		"endurance": 4, "strength": 4, "leadership": 5, "speed": 6, "dexterity": 5, "intelligence": 5,
		"fire_interval_mult": 0.5, "damage_mult": 0.75,
		"autofire_only": true, "ignore_fire_penalty": true, "aim_spread_deg": 5.0,
	},
	"piercer": {
		"id": "piercer",
		"display_name": "PIERCER",
		"tagline": "貫穿層層敵陣",
		"rules_text": "所有球在撞牆前都會貫穿敵人。傷害 -15%（x0.85）。開局配備劇毒球。",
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
		"id": "rapid_trigger", "display_name": "迅捷扳機", "tagline": "更快連射",
		"color": Color("#5cf5e6"),
		"modifiers": {"fire_rate_bonus": [0.15, 0.32, 0.52]},
		"upgrade_texts": [
			"射速 +15%。",
			"等級 1 -> 等級 2：射速加成 +15% -> +32%（+17%）。",
			"等級 2 -> 等級 3：射速加成 +32% -> +52%（+20%）。",
		],
	},
	"swift_boots": {
		"id": "swift_boots", "display_name": "疾風之靴", "tagline": "永不減速",
		"color": Color("#ffe27a"),
		"modifiers": {"move_speed_mult": [1.12, 1.25, 1.40], "cancel_fire_penalty": true},
		"upgrade_texts": [
			"移動速度 +12%。抵銷射擊時的移動懲罰。",
			"等級 1 -> 等級 2：移動速度 +12% -> +25%（+13%）。仍抵銷射擊減速。",
			"等級 2 -> 等級 3：移動速度 +25% -> +40%（+15%）。仍抵銷射擊減速。",
		],
	},
	"magnet_core": {
		"id": "magnet_core", "display_name": "磁力核心", "tagline": "更廣的牽引範圍",
		"color": Color("#7fe8ff"),
		"modifiers": {"catch_radius_add": [0.20, 0.42, 0.68], "pickup_radius_add": [0.50, 1.00, 1.60]},
		"upgrade_texts": [
			"接球半徑 +0.20u。拾取半徑 +0.50u。",
			"等級 1 -> 等級 2：接球半徑 +0.20 -> +0.42u（+0.22u）。拾取半徑 +0.50 -> +1.00u（+0.50u）。",
			"等級 2 -> 等級 3：接球半徑 +0.42 -> +0.68u（+0.26u）。拾取半徑 +1.00 -> +1.60u（+0.60u）。",
		],
	},
	"crit_lens": {
		"id": "crit_lens", "display_name": "暴擊透鏡", "tagline": "看穿弱點",
		"color": Color("#ffd166"),
		"modifiers": {"crit_chance_add": [0.06, 0.13, 0.22]},
		"upgrade_texts": [
			"暴擊率 +6 個百分點。",
			"等級 1 -> 等級 2：暴擊率加成 +6% -> +13%（+7 個百分點）。",
			"等級 2 -> 等級 3：暴擊率加成 +13% -> +22%（+9 個百分點）。",
		],
	},
	"launch_spring": {
		"id": "launch_spring", "display_name": "彈射彈簧", "tagline": "反彈更快更猛",
		"color": Color("#ffb15c"),
		"modifiers": {"ball_speed_mult": [1.12, 1.25, 1.42]},
		"upgrade_texts": [
			"球速 +12%（x1.12）。",
			"等級 1 -> 等級 2：球速 x1.12 -> x1.25（+13%）。",
			"等級 2 -> 等級 3：球速 x1.25 -> x1.42（+17%）。",
		],
	},
	"ricochet_rune": {
		"id": "ricochet_rune", "display_name": "彈跳符文", "tagline": "反彈球威力更強",
		"color": Color("#9dff8a"),
		"effects": [{"id": "ricochet_rune"}],
		"upgrade_texts": [
			"每次撞牆反彈使下次命中傷害 +12%（最多 3 層）；命中一次消耗所有層數。",
			"等級 1 -> 等級 2：每次反彈加成 +12% -> +16%；最大層數 3 -> 4。",
			"等級 2 -> 等級 3：每次反彈加成 +16% -> +20%；最大層數 4 -> 5。",
		],
	},
	"blast_powder": {
		"id": "blast_powder", "display_name": "爆破火藥", "tagline": "爆炸更大更痛",
		"color": Color("#ff8a4c"),
		"modifiers": {"aoe_radius_mult": [1.15, 1.32, 1.55], "aoe_damage_mult": [1.15, 1.32, 1.55]},
		"upgrade_texts": [
			"範圍半徑 +15%（x1.15）。範圍傷害 +15%（x1.15）。",
			"等級 1 -> 等級 2：範圍半徑 x1.15 -> x1.32（+17%）。範圍傷害 x1.15 -> x1.32（+17%）。",
			"等級 2 -> 等級 3：範圍半徑 x1.32 -> x1.55（+23%）。範圍傷害 x1.32 -> x1.55（+23%）。",
		],
	},
	"vitality": {
		"id": "vitality", "display_name": "生命力", "tagline": "更豐沛的生命泉源",
		"color": Color("#7dff8a"),
		"modifiers": {"max_hp_add": [20.0, 45.0, 75.0]},
		"upgrade_texts": [
			"最大生命 +20。立即回復 20 點生命。",
			"等級 1 -> 等級 2：最大生命加成 +20 -> +45（+25）。立即回復 25 點生命。",
			"等級 2 -> 等級 3：最大生命加成 +45 -> +75（+30）。立即回復 30 點生命。",
		],
	},
	"plating": {
		"id": "plating", "display_name": "裝甲板", "tagline": "減緩來襲的衝擊",
		"color": Color("#a9b8ff"),
		"modifiers": {"damage_taken_mult": [0.92, 0.84, 0.75]},
		"upgrade_texts": [
			"承受傷害 -8%（x0.92）。",
			"等級 1 -> 等級 2：承受傷害 x0.92 -> x0.84（-16%）。",
			"等級 2 -> 等級 3：承受傷害 x0.84 -> x0.75（-25%）。",
		],
	},
	"corpse_charge": {
		"id": "corpse_charge", "display_name": "屍爆充能", "tagline": "死亡會傳染",
		"color": Color("#ff6b81"),
		"effects": [{"id": "corpse_charge"}],
		"upgrade_texts": [
			"敵人死亡時爆炸：對 2.0u 內敵人造成 90% 基礎傷害。",
			"等級 1 -> 等級 2：死亡爆炸 90% -> 125% 基礎傷害；半徑 2.0 -> 2.4u。",
			"等級 2 -> 等級 3：死亡爆炸 125% -> 165% 基礎傷害；半徑 2.4 -> 2.9u。",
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
		"hp": 34.0, "speed": 1.12, "damage": 6.0, "score": 10, "xp": 4, "size_class": "M", "footprint_tiles": Vector2i(1, 1), "visual_scale": 1.0, "hp_multiplier": 1.0, "footprint_cells": [Vector2i(0, 0)], "base_form": "plate", "base_tex": "rock_058", "base_color": Color("#9B6CFF"), "spawn_weight": 62.0,
		"radius": 0.72, "height": 2.15, "scale": 1.20, "base_shape": "pentagon", "base_size": Vector2(1.50, 1.20), "windup": 0.34, "attack_range": 1.42,
		"attack_interval": 1.15, "kb_resist": 0.0, "telegraph_radius": 1.42,
		"color": Color("#62e36b"), "bar_color": Color("#7dff8a"), "accent_color": Color("#ffe35a"), "boss": false,
		"drops": {"gold_min": 1, "gold_max": 2, "gold_chunks": 1, "material_chance": 0.07, "heal_chance": 0.025, "heal_amount": 8.0},
	},
	"skitter": {
		"id": "skitter", "display_name": "SKITTER", "ai": "melee", "model_id": "skitter",
		"tags": ["enemy", "swarm", "fast"],
		"hp": 34.0, "speed": 1.85, "damage": 5.0, "score": 12, "xp": 5, "size_class": "S", "footprint_tiles": Vector2i(1, 1), "visual_scale": 1.0, "hp_multiplier": 1.0, "footprint_cells": [Vector2i(0, 0)], "base_form": "plate", "base_tex": "rock_030", "base_color": Color("#9B6CFF"), "spawn_weight": 20.0,
		"radius": 0.58, "height": 2.70, "scale": 1.12, "base_shape": "triangle", "base_size": Vector2(1.00, 1.02), "windup": 0.24, "attack_range": 1.30,
		"attack_interval": 0.90, "kb_resist": 0.10, "telegraph_radius": 1.30,
		"color": Color("#ff4d9d"), "bar_color": Color("#ff79bb"), "accent_color": Color("#fff27a"), "boss": false,
		"drops": {"gold_min": 1, "gold_max": 2, "gold_chunks": 1, "material_chance": 0.08, "heal_chance": 0.02, "heal_amount": 8.0},
	},
	"brute": {
		"id": "brute", "display_name": "STONEBRUTE", "ai": "melee", "model_id": "brute",
		"tags": ["enemy", "heavy"],
		"hp": 34.0, "speed": 0.78, "damage": 13.0, "score": 30, "xp": 12, "size_class": "L", "footprint_tiles": Vector2i(2, 1), "visual_scale": 1.0, "hp_multiplier": 2.0, "footprint_cells": [Vector2i(0, 0), Vector2i(1, 0)], "base_form": "plate", "base_tex": "rock_051", "base_color": Color("#FF9A3D"), "spawn_weight": 7.0,
		"radius": 0.90, "height": 3.15, "scale": 1.10, "base_shape": "octagon", "base_size": Vector2(2.50, 1.55), "windup": 0.48, "attack_range": 1.74,
		"attack_interval": 1.35, "kb_resist": 0.50, "telegraph_radius": 1.74,
		"color": Color("#8b6cff"), "bar_color": Color("#ffb15c"), "accent_color": Color("#ffb347"), "boss": false,
		"drops": {"gold_min": 4, "gold_max": 7, "gold_chunks": 3, "material_chance": 0.30, "material_min": 1, "material_max": 2, "heal_chance": 0.10, "heal_amount": 14.0},
	},
	"thorncast": {
		"id": "thorncast", "display_name": "THORNCAST", "ai": "ranged", "model_id": "thorncast",
		"tags": ["enemy", "ranged", "reed"],
		"hp": 34.0, "speed": 0.92, "damage": 6.0, "score": 22, "xp": 9, "size_class": "M", "footprint_tiles": Vector2i(1, 1), "visual_scale": 1.0, "hp_multiplier": 1.0, "footprint_cells": [Vector2i(0, 0)], "base_form": "wall", "base_tex": "bricks_108a", "base_color": Color("#5BE7FF"), "spawn_weight": 16.0,
		"radius": 0.64, "height": 2.45, "scale": 1.16, "base_shape": "diamond", "base_size": Vector2(1.55, 1.60), "windup": 0.48, "attack_range": 7.4,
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
		"hp": 34.0, "speed": 0.82, "damage": 9.0, "score": 28, "xp": 14, "size_class": "L", "footprint_tiles": Vector2i(2, 1), "visual_scale": 1.0, "hp_multiplier": 2.0, "footprint_cells": [Vector2i(0, 0), Vector2i(1, 0)], "base_form": "plate", "base_tex": "rock_051", "base_color": Color("#9B6CFF"), "spawn_weight": 14.0,
		"radius": 0.82, "height": 2.10, "scale": 1.22, "base_shape": "heptagon", "base_size": Vector2(2.30, 1.55), "windup": 0.42, "attack_range": 1.50,
		"attack_interval": 1.40, "kb_resist": 0.15, "telegraph_radius": 1.50,
		"color": Color("#39c9d6"), "bar_color": Color("#8ff7ff"), "accent_color": Color("#c4ff5a"), "boss": false,
		"drops": {"gold_min": 3, "gold_max": 5, "gold_chunks": 2, "material_chance": 0.18, "heal_chance": 0.05, "heal_amount": 12.0},
		"split": {"kind": "motejelly", "count": 2, "hp_mult": 0.70, "damage_mult": 0.65, "spread": 0.72, "offset_z": 0.18},
	},
	"motejelly": {
		"id": "motejelly", "display_name": "MOTEJELLY", "ai": "melee", "model_id": "motejelly",
		"tags": ["enemy", "jelly", "split_child"],
		"hp": 34.0, "speed": 1.38, "damage": 6.0, "score": 10, "xp": 7, "size_class": "S", "footprint_tiles": Vector2i(1, 1), "visual_scale": 1.0, "hp_multiplier": 1.0, "footprint_cells": [Vector2i(0, 0)], "base_form": "plate", "base_tex": "ice_003", "base_color": Color("#9B6CFF"), "spawn_weight": 0.0,
		"radius": 0.52, "height": 1.45, "scale": 1.0, "base_shape": "trapezoid", "base_size": Vector2(0.92, 0.88), "windup": 0.24, "attack_range": 1.10,
		"attack_interval": 0.95, "kb_resist": 0.0, "telegraph_radius": 1.10,
		"color": Color("#6fe7f0"), "bar_color": Color("#b8fbff"), "accent_color": Color("#d6ff7a"), "boss": false,
		"drops": {"gold_min": 1, "gold_max": 2, "gold_chunks": 1, "material_chance": 0.08, "heal_chance": 0.02, "heal_amount": 6.0},
	},
	"sporevent": {
		"id": "sporevent", "display_name": "SPOREVENT", "ai": "spawner", "model_id": "sporevent",
		"tags": ["enemy", "spawner", "nest"],
		"hp": 34.0, "speed": 0.42, "damage": 0.0, "score": 40, "xp": 16, "size_class": "XL", "footprint_tiles": Vector2i(2, 2), "visual_scale": 1.0, "hp_multiplier": 3.0, "footprint_cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)], "base_form": "triangle", "base_tex": "paving_138", "base_color": Color("#9B6CFF"), "spawn_weight": 5.0,
		"radius": 0.95, "height": 2.85, "scale": 1.25, "base_shape": "nonagon", "base_size": Vector2(3.40, 1.55), "windup": 0.60, "attack_range": 1.20,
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
		"hp": 34.0, "speed": 1.55, "damage": 4.0, "score": 6, "xp": 3, "size_class": "S", "footprint_tiles": Vector2i(1, 1), "visual_scale": 1.0, "hp_multiplier": 1.0, "footprint_cells": [Vector2i(0, 0)], "base_form": "plate", "base_tex": "paving_153", "base_color": Color("#9B6CFF"), "spawn_weight": 22.0,
		"radius": 0.45, "height": 1.35, "scale": 1.05, "base_shape": "hexagon", "base_size": Vector2(1.05, 1.05), "windup": 0.22, "attack_range": 1.10,
		"attack_interval": 0.95, "kb_resist": 0.0, "telegraph_radius": 1.10,
		"color": Color("#ff8f5c"), "bar_color": Color("#ffb37a"), "accent_color": Color("#ffe35a"), "boss": false,
		"drops": {"gold_min": 1, "gold_max": 1, "gold_chunks": 1, "material_chance": 0.04, "heal_chance": 0.015, "heal_amount": 6.0},
	},
	"gravemaw": {
		"id": "gravemaw", "display_name": "GRAVEMAW", "boss_title": "巨門之眼", "ai": "boss", "model_id": "gravemaw",
		"tags": ["enemy", "boss", "abyss"],
		"hp": 34.0, "speed": 0.68, "damage": 20.0, "score": 250, "xp": 40, "size_class": "BOSS", "footprint_tiles": Vector2i(4, 3), "visual_scale": 1.0, "hp_multiplier": 12.0, "footprint_cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2)], "base_form": "altar", "base_tex": "rock_060", "base_color": Color("#FF4F6A"), "spawn_weight": 0.0,
		"radius": 1.18, "height": 4.85, "scale": 1.05, "base_shape": "decagon", "base_size": Vector2(5.20, 3.60), "windup": 0.62, "attack_range": 2.20,
		"attack_interval": 1.45, "kb_resist": 0.90, "telegraph_radius": 2.20,
		"color": Color("#ff4fd8"), "bar_color": Color("#ff5ce0"), "accent_color": Color("#ff4fd8"), "boss": true,
		"drops": {"gold_min": 24, "gold_max": 34, "gold_chunks": 6, "material_chance": 1.0, "material_min": 4, "material_max": 6, "heal_chance": 1.0, "heal_amount": 30.0, "heal_chunks": 2},
		"boss_phases": [
			{
				"name": "第一階段", "threshold": 1.0, "speed_mult": 1.0, "attack_interval_mult": 1.0, "damage_mult": 1.0,
				"shot_interval": 4.2, "summon_interval": 0.0, "summon_kind": "", "summon_count": 0,
				"shot_pattern": {"pattern": "fan", "count": 3, "spread_deg": 28.0, "speed": 5.2, "radius": 0.24, "lifetime": 6.5, "color": Color("#ff6be0")},
				"core_color": Color("#ff4fd8"), "bar_color": Color("#ff5ce0"),
			},
			{
				"name": "第二階段", "threshold": 0.66, "speed_mult": 1.12, "attack_interval_mult": 0.88, "damage_mult": 1.10,
				"shot_interval": 3.3, "summon_interval": 9.5, "summon_kind": "skitter", "summon_count": 2,
				"enter_summon": {"kind": "skitter", "count": 2},
				"shot_pattern": {"pattern": "fan", "count": 5, "spread_deg": 44.0, "speed": 5.7, "radius": 0.25, "lifetime": 6.5, "color": Color("#ffb04d")},
				"core_color": Color("#ff9a3d"), "bar_color": Color("#ffb04d"),
			},
			{
				"name": "第三階段", "threshold": 0.33, "speed_mult": 1.24, "attack_interval_mult": 0.78, "damage_mult": 1.20,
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

# ===========================================================================
# Continuous three-segment run (StageDirector). All stage tunables live here.
# ===========================================================================
const BASE_LANE_HALF_WIDTH := 6.6
## Phase F tile system: one tile = base lane width / 7 (fixed for the whole run).
## Stage 1/2/3 lanes are exactly 7 / 9 / 11 tiles wide (tile fixed, lane widens).
const TILE_WIDTH := (BASE_LANE_HALF_WIDTH * 2.0) / 7.0
const CLASS_HP_BASE := 34.0
## HP = CLASS_HP_BASE (34) x footprint cell count x class factor (normal 1, MINIBOSS 4, BOSS 1).
const SIZE_CLASS_HP_MULT := {"S": 1.0, "M": 1.0, "L": 1.0, "XL": 1.0, "XXL": 1.0, "MINIBOSS": 4.0, "BOSS": 1.0}
const CLASS_BASE_COLORS := {
	"normal": Color("#9B6CFF"), "ranged": Color("#5BE7FF"), "heavy": Color("#FF9A3D"),
	"elite": Color("#FFD166"), "boss": Color("#FF4F6A"),
}
const SEGMENT_COUNT := 3
const STAGE_RNG_SEED := 20261224

## Top-level balance knobs for the three run segments (indices 0/1/2).
## StageDefinition builds typed per-segment objects from this table.
const RUN_TUNING := {
	"segment_durations": [180.0, 180.0, 180.0],
	"arena_width_multipliers": [1.0, 1.285714, 1.571429],
	"max_alive_enemies": [41, 61, 82],
	"enemy_hp_multipliers": [1.0, 1.6, 2.4],
	"enemy_damage_multipliers": [1.0, 1.25, 1.5],
	"enemy_speed_multipliers": [1.0, 1.08, 1.16],
	"elite_chances": [0.02, 0.05, 0.08],
	# Legacy fixed-mode camera pull-back per stage (scroll mode keeps a fixed camera);
	# segment 3 uses 1.30 so the pushed-back camera under final-boss pressure still stays
	# inside the built floor.
	"camera_zooms": [1.0, 1.22, 1.30],
	# Continuous spawn director: interval shrinks + budget/group size rise with progress.
	"spawn_interval_start": [0.97, 0.76, 0.62],
	"spawn_interval_end": [0.48, 0.36, 0.28],
	"spawn_budget_per_sec": [1.7, 2.89, 4.42],
	"spawn_budget_cap": [7.0, 12.0, 17.0],
	"spawn_group_max": [3, 5, 7],
	"spawn_first_delay": [0.9, 0.65, 0.50],
	"special_formation_interval": [0.0, 0.0, 8.5],
	"special_formation_count": 9,
	"miniboss_max_alive": [17, 27, 27],
	"miniboss_spawn_rate_multiplier": 0.5,
	"boss_warning_duration": 2.2,
	"expand_duration": 2.0,
	"respite_duration": 2.2,
	"kill_progress_bonus": 0.0025,
	"max_kill_progress_bonus": 0.15,
	"elite_hp_multiplier": 1.75,
	"elite_damage_multiplier": 1.25,
	"elite_speed_multiplier": 1.08,
	"spawn_z": -14.35,
	"boss_spawn_z": -13.6,
	# Final boss push/pressure (tunable; boss_push_speed is world units per second).
	"boss_push_speed": 0.44,
	"boss_push_limit_z": 3.4,
	"boss_pressure_clearance": 2.15,
	"boss_pressure_grace": 1.2,
	"boss_pressure_tick_interval": 0.7,
	"boss_pressure_tick_damage": 7.0,
	"boss_track_speed": 0.32,
}

## Elite variants reuse the exact same enemy models/bodies; only stats, names and
## bar/burst colours change. Chosen only when a spawn rolls elite_chance.
const ELITE_AFFIXES := {
	"frenzied": {"label": "狂亂", "hp_mult": 1.0, "damage_mult": 1.0, "speed_mult": 1.18, "bar_color": Color("#ffb347")},
	"warded": {"label": "護佑", "hp_mult": 1.28, "damage_mult": 1.15, "speed_mult": 0.96, "bar_color": Color("#7fe7ff")},
}

## Segment catalogs: enemy pools drive the continuous spawner (weights normalized at runtime).
const SEGMENT_DEFS := [
	{
		"title": "溺沒之門", "subtitle": "守住窄道", "color": Color("#7dff8a"),
		"enemy_pool": [
			{"kind": "mireling", "weight": 62},
			{"kind": "sporeling", "weight": 22},
			{"kind": "thorncast", "weight": 16},
		],
		"boss": {"kind": "bog_tyrant", "name": "BOG TYRANT", "subtitle": "第一道封印破碎", "is_final": false},
	},
	{
		"title": "裂生之花", "subtitle": "每滴皆分裂", "color": Color("#8ff7ff"),
		"enemy_pool": [
			{"kind": "mireling", "weight": 26},
			{"kind": "sporeling", "weight": 12},
			{"kind": "skitter", "weight": 20},
			{"kind": "thorncast", "weight": 16},
			{"kind": "gloamjelly", "weight": 14},
			{"kind": "sporevent", "weight": 5},
			{"kind": "brute", "weight": 7},
		],
		"boss": {"kind": "thorn_oracle", "name": "THORN ORACLE", "subtitle": "蘆葦在荊棘中低語", "is_final": false},
	},
	{
		"title": "最後封印", "subtitle": "寸土不讓", "color": Color("#ff6b81"),
		"enemy_pool": [
			{"kind": "mireling", "weight": 16},
			{"kind": "sporeling", "weight": 10},
			{"kind": "skitter", "weight": 16},
			{"kind": "brute", "weight": 8},
			{"kind": "thorncast", "weight": 14},
			{"kind": "gloamjelly", "weight": 12},
			{"kind": "sporevent", "weight": 6},
		],
		"boss": {"kind": "gravemaw", "name": "GRAVEMAW", "subtitle": "巨門睜開了眼", "is_final": true},
	},
]

## Reused-model mini-bosses. Body radius / height / scale match their base model exactly;
## only name, colours, stats and boss skill patterns differ from the normal enemy.
const MINIBOSS_DEFS := {
	"bog_tyrant": {
		"id": "bog_tyrant", "display_name": "BOG TYRANT", "boss_title": "第一道封印", "ai": "boss", "model_id": "brute",
		"tags": ["enemy", "boss", "mini_boss", "bog"],
		"hp": 34.0, "speed": 0.60, "damage": 14.0, "score": 150, "xp": 24, "size_class": "MINIBOSS", "footprint_tiles": Vector2i(3, 2), "visual_scale": 1.0, "hp_multiplier": 20.0, "footprint_cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1)], "base_form": "shield", "base_tex": "metal_055a", "base_color": Color("#FF4F6A"), "spawn_weight": 0.0,
		"radius": 0.90, "height": 3.15, "scale": 1.10, "base_shape": "rect", "base_size": Vector2(3.20, 2.00), "windup": 0.55, "attack_range": 1.90,
		"attack_interval": 1.30, "kb_resist": 0.80, "telegraph_radius": 1.90,
		"color": Color("#59d68a"), "bar_color": Color("#7dffb0"), "accent_color": Color("#ffd35c"), "boss": true,
		"drops": {"gold_min": 14, "gold_max": 20, "gold_chunks": 4, "material_chance": 1.0, "material_min": 2, "material_max": 3, "heal_chance": 0.5, "heal_amount": 18.0, "heal_chunks": 2},
		"boss_phases": [
			{
				"name": "第一階段", "threshold": 1.0, "speed_mult": 1.0, "attack_interval_mult": 1.0, "damage_mult": 1.0,
				"shot_interval": 4.8, "summon_interval": 0.0, "summon_kind": "", "summon_count": 0,
				"shot_pattern": {"pattern": "fan", "count": 3, "spread_deg": 30.0, "speed": 4.8, "radius": 0.23, "lifetime": 6.0, "color": Color("#9dffb0")},
				"core_color": Color("#5cffb0"), "bar_color": Color("#7dffb0"),
			},
			{
				"name": "第二階段", "threshold": 0.5, "speed_mult": 1.15, "attack_interval_mult": 0.85, "damage_mult": 1.15,
				"shot_interval": 3.6, "summon_interval": 8.5, "summon_kind": "mireling", "summon_count": 2,
				"enter_summon": {"kind": "mireling", "count": 2},
				"shot_pattern": {"pattern": "fan", "count": 5, "spread_deg": 44.0, "speed": 5.0, "radius": 0.24, "lifetime": 6.2, "color": Color("#ffd35c")},
				"core_color": Color("#ffd35c"), "bar_color": Color("#ffd35c"),
			},
		],
	},
	"thorn_oracle": {
		"id": "thorn_oracle", "display_name": "THORN ORACLE", "boss_title": "蘆葦低語", "ai": "boss", "model_id": "thorncast",
		"tags": ["enemy", "boss", "mini_boss", "reed"],
		"hp": 34.0, "speed": 0.70, "damage": 16.0, "score": 200, "xp": 30, "size_class": "MINIBOSS", "footprint_tiles": Vector2i(4, 2), "visual_scale": 1.0, "hp_multiplier": 24.0, "footprint_cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(0, 1), Vector2i(1, 1)], "base_form": "energy", "base_tex": "rock_058", "base_color": Color("#FF4F6A"), "spawn_weight": 0.0,
		"radius": 0.64, "height": 2.45, "scale": 1.16, "base_shape": "kite", "base_size": Vector2(3.60, 2.30), "windup": 0.50, "attack_range": 1.55,
		"attack_interval": 1.25, "kb_resist": 0.70, "telegraph_radius": 1.55,
		"color": Color("#63d8e8"), "bar_color": Color("#9ff4ff"), "accent_color": Color("#ff7ad9"), "boss": true,
		"drops": {"gold_min": 18, "gold_max": 26, "gold_chunks": 4, "material_chance": 1.0, "material_min": 3, "material_max": 4, "heal_chance": 0.6, "heal_amount": 20.0, "heal_chunks": 2},
		"boss_phases": [
			{
				"name": "第一階段", "threshold": 1.0, "speed_mult": 1.0, "attack_interval_mult": 1.0, "damage_mult": 1.0,
				"shot_interval": 3.4, "summon_interval": 0.0, "summon_kind": "", "summon_count": 0,
				"shot_pattern": {"pattern": "fan", "count": 5, "spread_deg": 42.0, "speed": 5.1, "radius": 0.24, "lifetime": 6.0, "color": Color("#aef7ff")},
				"core_color": Color("#5ce6ff"), "bar_color": Color("#9ff4ff"),
			},
			{
				"name": "第二階段", "threshold": 0.55, "speed_mult": 1.15, "attack_interval_mult": 0.80, "damage_mult": 1.15,
				"shot_interval": 2.6, "summon_interval": 7.0, "summon_kind": "skitter", "summon_count": 2,
				"enter_summon": {"kind": "skitter", "count": 2},
				"shot_pattern": {"pattern": "ring", "count": 10, "spread_deg": 0.0, "speed": 4.8, "radius": 0.25, "lifetime": 6.0, "color": Color("#ff8ad9")},
				"core_color": Color("#ff7ad9"), "bar_color": Color("#ff8ad9"),
			},
		],
	},
}

static var _segment_cache: Dictionary = {}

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


## Number of continuous run segments (StageDirector's three acts).
static func stage_count() -> int:
	return SEGMENT_DEFS.size()


## Typed, cached StageDefinition for segment index 0..2.
static func run_segment(index: int) -> StageDefinition:
	var idx: int = clampi(index, 0, SEGMENT_DEFS.size() - 1)
	if not _segment_cache.has(idx):
		_segment_cache[idx] = StageDefinition.from_dict(SEGMENT_DEFS[idx], RUN_TUNING, idx)
	return _segment_cache[idx]


## Raw dictionary catalog entry (tools/tests/debug inspection).
static func stage_def(index: int) -> Dictionary:
	return SEGMENT_DEFS[clampi(index, 0, SEGMENT_DEFS.size() - 1)]


static func miniboss_def(kind: String) -> Dictionary:
	return MINIBOSS_DEFS.get(kind, {})


static func elite_affix(affix_id: String) -> Dictionary:
	return ELITE_AFFIXES.get(affix_id, {})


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
		"id": "cinderfang", "display_name": "炎牙球", "description": "鋸齒球 × 餘燼球融合。鋒刃烈焰。",
		"is_fusion": true, "damage_mult": 1.35, "speed_mult": 1.04, "size": 0.42,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 1.9,
		"tags": ["ball", "special", "fusion", "bleed", "burn"],
		"color": Color("#ff9a3d"), "ring_color": Color("#ffe6a8"), "light_color": Color("#ffb347"), "glow_alpha": 0.36,
		"texture_id": "cinderfang", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 1.02,
		"effects": [{"id": "bleed"}, {"id": "burn"}],
		"level_notes": [
			"傷害 x1.35。命中附加 2 層流血（上限 8 層，5.0 秒）與 1 層燃燒（上限 3 層，3.0 秒，每秒 22%）。",
			"傷害 x1.82。流血 3 層（上限 10 層，5.5 秒，每層 14%）；燃燒每秒 30%（上限 3 層，3.0 秒）。",
			"傷害 x2.30。流血 4 層（上限 12 層，6.0 秒，每層 18%）；燃燒每秒 40%（上限 3 層，3.0 秒）。",
		],
	},
	"hoarfang": {
		"id": "hoarfang", "display_name": "霜牙球", "description": "寒霜球 × 劇毒球融合。凍骨劇毒。",
		"is_fusion": true, "damage_mult": 1.15, "speed_mult": 1.03, "size": 0.40,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 1.6,
		"tags": ["ball", "special", "fusion", "frost", "venom"],
		"color": Color("#7fe8ff"), "ring_color": Color("#e6fbff"), "light_color": Color("#6fdcff"), "glow_alpha": 0.35,
		"texture_id": "hoarfang", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 1.10,
		"effects": [{"id": "frost"}, {"id": "venom"}],
		"level_notes": [
			"傷害 x1.15。25% 機率凍結 1.2 秒（易傷 +20%）；中毒 1 層（上限 5 層，6.0 秒，每秒 14%）。",
			"傷害 x1.55。38% 機率凍結 1.5 秒（易傷 +30%）；中毒每秒 19%（上限 5 層，6.0 秒）。",
			"傷害 x1.96。50% 機率凍結 1.8 秒（易傷 +40%）；中毒每秒 25%（上限 5 層，6.0 秒）。",
		],
	},
	"sparkhive": {
		"id": "sparkhive", "display_name": "雷巢球", "description": "電弧球 × 繁衍球融合。活生生的風暴。",
		"is_fusion": true, "damage_mult": 1.18, "speed_mult": 1.06, "size": 0.40,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 1.3,
		"tags": ["ball", "special", "fusion", "chain", "brood"],
		"color": Color("#ffe24a"), "ring_color": Color("#fff4a8"), "light_color": Color("#ffd84a"), "glow_alpha": 0.36,
		"texture_id": "sparkhive", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 1.18,
		"effects": [{"id": "chain"}, {"id": "brood"}],
		"level_notes": [
			"傷害 x1.18。連鎖 2 名敵人（3.5u，45%/36%）；30% 機率繁衍子球（最多同時存在 6 顆）。",
			"傷害 x1.59。連鎖 3 名敵人（3.8u，55%/44%/35%）；45% 機率繁衍子球（最多 6 顆）。",
			"傷害 x2.01。連鎖 3 名敵人（4.2u，65%/52%/42%）；60% 機率繁衍子球（最多 6 顆）。",
		],
	},
	"siegebreaker": {
		"id": "siegebreaker", "display_name": "破城球", "description": "重型球 × 爆破球融合。移動迫擊砲。",
		"is_fusion": true, "damage_mult": 2.45, "speed_mult": 0.72, "size": 0.56,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 3.4,
		"consume_on_hit": true, "special_cooldown": 4.0, "explosion_radius": 2.1, "explosion_damage_mult": 0.55,
		"tags": ["ball", "special", "fusion", "heavy", "bomb", "aoe"],
		"color": Color("#ff8a3d"), "ring_color": Color("#ffd9a0"), "light_color": Color("#ff9a3d"), "glow_alpha": 0.38,
		"texture_id": "siegebreaker", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 0.78,
		"effects": [{"id": "bomb"}],
		"level_notes": [
			"傷害 x2.45。首次命中引爆（2.1u），造成命中傷害的 55%，之後冷卻 4.0 秒。",
			"傷害 x3.31。爆炸範圍 2.4u，造成命中傷害的 65%，之後冷卻 4.0 秒。",
			"傷害 x4.17。爆炸範圍 2.7u，造成命中傷害的 80%，之後冷卻 4.0 秒。",
		],
	},
	"rimebite": {
		"id": "rimebite", "display_name": "霜噬球", "description": "鋸齒球 × 寒霜球融合。刺骨寒刃。",
		"is_fusion": true, "damage_mult": 1.12, "speed_mult": 1.05, "size": 0.41,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 1.8,
		"tags": ["ball", "special", "fusion", "bleed", "frost"],
		"color": Color("#6fe0a0"), "ring_color": Color("#d6ffec"), "light_color": Color("#7fffd4"), "glow_alpha": 0.34,
		"texture_id": "rimebite", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 1.06,
		"effects": [{"id": "bleed"}, {"id": "frost"}],
		"level_notes": [
			"傷害 x1.12。流血 2 層（上限 8 層，5.0 秒）；25% 機率凍結 1.2 秒（易傷 +20%）。",
			"傷害 x1.51。流血 3 層（上限 10 層，5.5 秒）；38% 機率凍結 1.5 秒（易傷 +30%）。",
			"傷害 x1.90。流血 4 層（上限 12 層，6.0 秒）；50% 機率凍結 1.8 秒（易傷 +40%）。",
		],
	},
	"pyrebloom": {
		"id": "pyrebloom", "display_name": "焰毒花", "description": "餘燼球 × 劇毒球融合。綻放的疫火。",
		"is_fusion": true, "damage_mult": 1.10, "speed_mult": 1.04, "size": 0.41,
		"reload_time": SPECIAL_RELOAD_TIME, "knockback": 1.7,
		"tags": ["ball", "special", "fusion", "burn", "venom"],
		"color": Color("#e04a8a"), "ring_color": Color("#ffc2e2"), "light_color": Color("#ff5ca8"), "glow_alpha": 0.35,
		"texture_id": "pyrebloom", "visual_rings": 2, "visual_studs": true, "visual_spikes": 4, "sfx_pitch": 1.05,
		"effects": [{"id": "burn"}, {"id": "venom"}],
		"level_notes": [
			"傷害 x1.10。燃燒 1 層（上限 3 層，3.0 秒，每秒 22%）＋中毒 1 層（上限 5 層，6.0 秒，每秒 14%）。",
			"傷害 x1.49。燃燒每秒 30%（上限 3 層，3.0 秒）；中毒每秒 19%（上限 5 層，6.0 秒）。",
			"傷害 x1.87。燃燒每秒 40%（上限 3 層，3.0 秒）；中毒每秒 25%（上限 5 層，6.0 秒）。",
		],
	},
}

# 6 fusion recipes: two max-level (Lv3) base specials -> one fusion orb at Lv1.
const FUSION_RECIPES := [
	{"id": "cinderfang", "inputs": ["serrated", "ember"], "result": "cinderfang", "summary": "流血＋燃燒"},
	{"id": "hoarfang", "inputs": ["frost", "venom"], "result": "hoarfang", "summary": "凍結＋中毒"},
	{"id": "sparkhive", "inputs": ["spark", "brood"], "result": "sparkhive", "summary": "連鎖＋繁衍"},
	{"id": "siegebreaker", "inputs": ["heavy", "bomb"], "result": "siegebreaker", "summary": "重型引爆"},
	{"id": "rimebite", "inputs": ["serrated", "frost"], "result": "rimebite", "summary": "流血＋凍結"},
	{"id": "pyrebloom", "inputs": ["ember", "venom"], "result": "pyrebloom", "summary": "燃燒＋中毒"},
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
const CURRENCY_NAMES := {"ember_shard": "餘燼", "frost_shard": "寒霜", "void_ash": "虛空", "aether": "乙太"}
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
## Global random heal-orb roll (on top of per-enemy table heals), only while the player is hurt.
const HEAL_ORB_NORMAL_CHANCE := 0.06
const HEAL_ORB_ELITE_CHANCE := 0.15
const HEAL_ORB_PITY_KILLS := 18
const HEAL_ORB_HEAL_PERCENT := 0.08
const HEAL_ORB_MIN_HEAL := 8.0
const DROP_MATERIAL_IDS_BY_KEY := ["ember_shard", "frost_shard", "void_ash"]

# --- Permanent (meta) upgrades: bought with banked currencies in the Workshop ---
# Each level applies its `values[level - 1]` total to PlayerStats.permanent_bonuses().
const META_UPGRADE_IDS := ["warded_soul", "ember_edge", "magnet_sigil", "gilded_pact", "scholar_lamp", "fortune_charm"]

const META_UPGRADE_DEFS := {
	"warded_soul": {
		"id": "warded_soul", "display_name": "守護之魂", "tagline": "更深的提燈泉源",
		"color": Color("#7dff8a"), "bonus_key": "max_hp_add", "values": [10.0, 20.0, 30.0, 40.0, 50.0],
		"costs": [
			{"ember_shard": 2},
			{"ember_shard": 4, "frost_shard": 1},
			{"ember_shard": 6, "frost_shard": 3},
			{"ember_shard": 9, "frost_shard": 5, "void_ash": 1},
			{"ember_shard": 12, "frost_shard": 7, "void_ash": 3},
		],
		"level_texts": ["最大生命 +10", "最大生命 +20", "最大生命 +30", "最大生命 +40", "最大生命 +50"],
	},
	"ember_edge": {
		"id": "ember_edge", "display_name": "餘燼鋒刃", "tagline": "每顆球都咬得更深",
		"color": Color("#ff9a3d"), "bonus_key": "damage_mult", "values": [1.04, 1.08, 1.12, 1.16, 1.20],
		"costs": [
			{"ember_shard": 3},
			{"ember_shard": 5, "void_ash": 1},
			{"ember_shard": 8, "void_ash": 2},
			{"ember_shard": 11, "frost_shard": 4, "void_ash": 4},
			{"ember_shard": 15, "frost_shard": 6, "void_ash": 6},
		],
		"level_texts": ["基礎傷害 +4%（x1.04）", "基礎傷害 +8%（x1.08）", "基礎傷害 +12%（x1.12）", "基礎傷害 +16%（x1.16）", "基礎傷害 +20%（x1.20）"],
	},
	"magnet_sigil": {
		"id": "magnet_sigil", "display_name": "磁力符印", "tagline": "將落下的獎勵拉得更近",
		"color": Color("#7fe8ff"), "bonus_key": "pickup_radius_add", "values": [0.25, 0.50, 0.75, 1.00],
		"costs": [
			{"frost_shard": 2},
			{"frost_shard": 4, "ember_shard": 1},
			{"frost_shard": 7, "ember_shard": 3},
			{"frost_shard": 10, "ember_shard": 5, "void_ash": 2},
		],
		"level_texts": ["拾取半徑 +0.25u", "拾取半徑 +0.50u", "拾取半徑 +0.75u", "拾取半徑 +1.00u"],
	},
	"gilded_pact": {
		"id": "gilded_pact", "display_name": "鎏金契約", "tagline": "深淵獻上貢品",
		"color": Color("#ffc857"), "bonus_key": "gold_find_mult", "values": [1.10, 1.20, 1.30, 1.40],
		"costs": [
			{"ember_shard": 2, "frost_shard": 2},
			{"ember_shard": 4, "frost_shard": 4},
			{"ember_shard": 6, "frost_shard": 6, "void_ash": 1},
			{"ember_shard": 9, "frost_shard": 8, "void_ash": 3},
		],
		"level_texts": ["金幣與跳過獎勵的金幣 +10%（x1.10）", "金幣與跳過獎勵的金幣 +20%（x1.20）", "金幣與跳過獎勵的金幣 +30%（x1.30）", "金幣與跳過獎勵的金幣 +40%（x1.40）"],
	},
	"scholar_lamp": {
		"id": "scholar_lamp", "display_name": "學者之燈", "tagline": "從每一點微光汲取更多",
		"color": Color("#b98cff"), "bonus_key": "xp_gain_mult", "values": [1.08, 1.16, 1.24, 1.32],
		"costs": [
			{"void_ash": 1, "frost_shard": 2},
			{"void_ash": 2, "frost_shard": 4},
			{"void_ash": 3, "frost_shard": 6, "ember_shard": 3},
			{"void_ash": 5, "frost_shard": 8, "ember_shard": 6},
		],
		"level_texts": ["經驗寶石提供的經驗 +8%（x1.08）", "經驗寶石提供的經驗 +16%（x1.16）", "經驗寶石提供的經驗 +24%（x1.24）", "經驗寶石提供的經驗 +32%（x1.32）"],
	},
	"fortune_charm": {
		"id": "fortune_charm", "display_name": "幸運護符", "tagline": "命運的抉擇為你傾斜",
		"color": Color("#ff6bae"), "bonus_key": "reroll_free_add", "values": [1, 2],
		"costs": [
			{"frost_shard": 3, "void_ash": 1},
			{"frost_shard": 6, "void_ash": 3, "ember_shard": 4},
		],
		"level_texts": ["每局 +1 次免費重抽抉擇", "每局 +2 次免費重抽抉擇"],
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
