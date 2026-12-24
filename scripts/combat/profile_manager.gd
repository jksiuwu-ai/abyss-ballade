class_name ProfileManager
extends RefCounted
## Phase 5 persistent account profile: bests, permanent currencies, meta upgrade
## levels, lifetime counters and recent run history. Stored as JSON at
## user://abyss_profile.json by default; safe atomic-ish writes with graceful
## fallback to defaults when the file is missing or corrupt.
##
## Test isolation: when the game is launched through `--script` (gate tests / QA
## tools) CombatScene configures this manager as in-memory only (disk_enabled =
## false), so the player's real profile is never read or polluted. Tools that
## want real JSON I/O can pass `-- --profile=<path>` or call configure_storage().

const Data = preload("res://scripts/combat/combat_data.gd")

var storage_path: String = Data.PROFILE_PATH
var disk_enabled: bool = true
var profile: Dictionary = {}
var last_load_error: String = ""
var save_count: int = 0


func _init() -> void:
	profile = default_profile()


static func default_path() -> String:
	return Data.PROFILE_PATH


## Launch configuration. `--profile=<path>` (after `--`) overrides the storage path and
## always enables disk I/O. Otherwise `--script` runs use an in-memory profile and the
## normal game uses user://abyss_profile.json.
func configure_for_launch(user_args: PackedStringArray = PackedStringArray(), script_mode: bool = false) -> void:
	var override_path: String = ""
	for a in user_args:
		if a.begins_with("--profile="):
			override_path = a.substr(10).strip_edges()
	if override_path != "":
		storage_path = override_path
		disk_enabled = true
		return
	storage_path = Data.PROFILE_PATH
	disk_enabled = not script_mode


## Explicit storage override (tests / QA tools).
func configure_storage(path: String, enable_disk: bool = true) -> void:
	storage_path = path
	disk_enabled = enable_disk


static func default_profile() -> Dictionary:
	var meta_levels: Dictionary = {}
	for id in Data.META_UPGRADE_IDS:
		meta_levels[str(id)] = 0
	return {
		"version": Data.PROFILE_VERSION,
		"best_score": 0,
		"best_wave": 0,
		"last_character": "",
		"currencies": Data.empty_currencies(),
		"meta_levels": meta_levels,
		"lifetime": {
			"runs": 0, "victories": 0, "kills": 0, "gold_collected": 0,
			"xp_collected": 0, "fusions": 0, "fissions": 0, "evolutions": 0,
			"play_time": 0.0,
		},
		"history": [],
	}


func reset_to_defaults() -> void:
	profile = default_profile()


func _as_int(v, fallback: int = 0) -> int:
	if v is int or v is float:
		return int(v)
	if v is bool:
		return 1 if v else 0
	return fallback


## Build a clean, validated profile from any parsed JSON value.
static func sanitize(raw) -> Dictionary:
	var out := default_profile()
	if not (raw is Dictionary):
		return out
	var d: Dictionary = raw
	out["best_score"] = maxi(0, _int_of(d.get("best_score", 0)))
	out["best_wave"] = clampi(_int_of(d.get("best_wave", 0)), 0, Data.stage_count())
	var lc: String = str(d.get("last_character", ""))
	out["last_character"] = lc if Data.CHARACTER_IDS.has(lc) else ""
	if d.get("currencies", null) is Dictionary:
		var cur: Dictionary = d["currencies"]
		for cid in Data.CURRENCY_IDS:
			out["currencies"][cid] = maxi(0, _int_of(cur.get(cid, 0)))
	if d.get("meta_levels", null) is Dictionary:
		var ml: Dictionary = d["meta_levels"]
		for id in Data.META_UPGRADE_IDS:
			out["meta_levels"][id] = clampi(_int_of(ml.get(id, 0)), 0, Data.meta_max_level(id))
	if d.get("lifetime", null) is Dictionary:
		var lt: Dictionary = d["lifetime"]
		for k in out["lifetime"].keys():
			if k == "play_time":
				out["lifetime"][k] = maxf(0.0, float(lt.get(k, 0.0)))
			else:
				out["lifetime"][k] = maxi(0, _int_of(lt.get(k, 0)))
	if d.get("history", null) is Array:
		var hist: Array = d["history"]
		for entry in hist:
			if entry is Dictionary and out["history"].size() < Data.HISTORY_MAX:
				out["history"].append(entry.duplicate(true))
	return out


static func _int_of(v) -> int:
	if v is int or v is float:
		return int(v)
	return 0


## Load from disk. Returns true when a valid JSON object was read. Missing/corrupt
## files silently reset to defaults (reason kept in last_load_error).
func load_profile() -> bool:
	last_load_error = ""
	if not disk_enabled:
		reset_to_defaults()
		return false
	if not FileAccess.file_exists(storage_path):
		reset_to_defaults()
		return false
	var f := FileAccess.open(storage_path, FileAccess.READ)
	if f == null:
		last_load_error = "open_failed"
		reset_to_defaults()
		return false
	var txt: String = f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(txt) != OK or not (json.data is Dictionary):
		last_load_error = "invalid_json"
		reset_to_defaults()
		return false
	profile = sanitize(json.data)
	return true


## Write JSON to disk (memory-only when disk_enabled is false). Writes a temp file
## first and swaps it in, falling back to a direct write if the swap fails.
func save_profile() -> bool:
	if not disk_enabled:
		save_count += 1
		return true
	var txt: String = JSON.stringify(profile, "\t")
	var tmp_path: String = storage_path + ".tmp"
	var wrote_tmp: bool = false
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f != null:
		f.store_string(txt)
		f.close()
		wrote_tmp = true
	var g_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var g_dst: String = ProjectSettings.globalize_path(storage_path)
	if wrote_tmp:
		if FileAccess.file_exists(storage_path):
			DirAccess.remove_absolute(g_dst)
		if DirAccess.rename_absolute(g_tmp, g_dst) == OK:
			save_count += 1
			return true
		DirAccess.remove_absolute(g_tmp)
	var f2 := FileAccess.open(storage_path, FileAccess.WRITE)
	if f2 == null:
		last_load_error = "save_failed"
		return false
	f2.store_string(txt)
	f2.close()
	save_count += 1
	return true


# ---------------------------------------------------------------------------
# Accessors
# ---------------------------------------------------------------------------
func best_score() -> int:
	return int(profile.get("best_score", 0))


func best_wave() -> int:
	# Legacy JSON key name; stores the highest segment number reached (0..3).
	return int(profile.get("best_wave", 0))


## Stage-facing alias for best_wave() (same legacy-backed value).
func best_stage() -> int:
	return best_wave()


func last_character() -> String:
	return str(profile.get("last_character", ""))


func currency(id: String) -> int:
	return int(profile.get("currencies", {}).get(id, 0))


func currencies() -> Dictionary:
	return profile.get("currencies", {}).duplicate()


func lifetime() -> Dictionary:
	return profile.get("lifetime", {}).duplicate()


func history() -> Array:
	return profile.get("history", []).duplicate(true)


func meta_level(id: String) -> int:
	return int(profile.get("meta_levels", {}).get(id, 0))


func total_meta_levels() -> int:
	var n: int = 0
	for id in Data.META_UPGRADE_IDS:
		n += meta_level(str(id))
	return n


## Dictionary consumed by PlayerStats.recalculate(..., permanent_bonuses).
func permanent_bonuses() -> Dictionary:
	var out: Dictionary = {}
	for id in Data.META_UPGRADE_IDS:
		var sid: String = str(id)
		var lvl: int = clampi(meta_level(sid), 0, Data.meta_max_level(sid))
		if lvl <= 0:
			continue
		var d: Dictionary = Data.meta_upgrade(sid)
		var vals: Array = d.get("values", [])
		if lvl - 1 < vals.size():
			out[str(d.get("bonus_key", sid))] = vals[lvl - 1]
	return out


## Cost to buy the next level of `id`; empty when already maxed / unknown.
func next_meta_cost(id: String) -> Dictionary:
	return Data.meta_cost(id, meta_level(id) + 1)


func can_buy_meta(id: String) -> bool:
	var cost: Dictionary = next_meta_cost(id)
	if cost.is_empty():
		return false
	return Data.can_afford(cost, profile.get("currencies", {}))


## Buy one level; deducts currencies, raises the level and saves immediately.
func buy_meta(id: String) -> bool:
	if not can_buy_meta(id):
		return false
	var cost: Dictionary = next_meta_cost(id)
	for cid in cost.keys():
		var key: String = str(cid)
		profile["currencies"][key] = maxi(0, int(profile["currencies"].get(key, 0)) - int(cost[cid]))
	profile["meta_levels"][id] = meta_level(id) + 1
	save_profile()
	return true


func add_currency(id: String, amount: int) -> int:
	if not Data.CURRENCY_IDS.has(id) or amount <= 0:
		return currency(id)
	profile["currencies"][id] = currency(id) + int(amount)
	return currency(id)


func add_currencies(gains: Dictionary) -> void:
	for cid in Data.CURRENCY_IDS:
		var key: String = str(cid)
		add_currency(key, int(gains.get(key, 0)))


## Mid-run best update (called from CombatScene._save_best). Returns true when changed.
func record_best(score_value: int, wave_value: int) -> bool:
	var changed: bool = false
	if score_value > best_score():
		profile["best_score"] = score_value
		changed = true
	if wave_value > best_wave():
		profile["best_wave"] = clampi(wave_value, 0, Data.stage_count())
		changed = true
	return changed


## Next meta upgrade the player is closest to affording (for settlement hints).
func next_meta_hint() -> Dictionary:
	var best: Dictionary = {}
	var best_cost: int = 1 << 30
	for id in Data.META_UPGRADE_IDS:
		var sid: String = str(id)
		var cost: Dictionary = next_meta_cost(sid)
		if cost.is_empty():
			continue
		var total: int = 0
		for cid in cost.keys():
			total += int(cost[cid])
		if total < best_cost:
			best_cost = total
			var d: Dictionary = Data.meta_upgrade(sid)
			best = {
				"id": sid, "name": str(d.get("display_name", sid)), "cost": cost.duplicate(),
				"affordable": Data.can_afford(cost, profile.get("currencies", {})),
				"next_level": meta_level(sid) + 1,
			}
	if not best.is_empty():
		return best
	return {"id": "", "name": "", "cost": {}, "affordable": false, "next_level": 0}


## Settle a finished run: bank collected materials, convert leftover gold to aether,
## update bests / lifetime / history, and save. Returns the settlement summary the
## end-of-run screen and `on_run_settled` consume.
func record_run(summary: Dictionary) -> Dictionary:
	var result: String = "victory" if str(summary.get("result", "game_over")) == "victory" else "game_over"
	var mats: Dictionary = summary.get("materials", {})
	var gains: Dictionary = Data.empty_currencies()
	for mid in Data.MATERIAL_IDS:
		gains[mid] = maxi(0, int(mats.get(mid, 0)))
	gains["aether"] = maxi(0, int(summary.get("gold_unspent", 0)) / int(Data.AETHER_GOLD_COST))
	add_currencies(gains)

	var score_value: int = maxi(0, int(summary.get("score", 0)))
	var wave_value: int = maxi(0, int(summary.get("segment_reached", summary.get("wave_reached", 0))))
	var old_best: int = best_score()
	var new_best_score: bool = score_value > old_best and score_value > 0
	if score_value > best_score():
		profile["best_score"] = score_value
	if wave_value > best_wave():
		profile["best_wave"] = clampi(wave_value, 0, Data.stage_count())
	var ch: String = str(summary.get("character", ""))
	if Data.CHARACTER_IDS.has(ch):
		profile["last_character"] = ch

	var lt: Dictionary = profile["lifetime"]
	lt["runs"] = int(lt.get("runs", 0)) + 1
	if result == "victory":
		lt["victories"] = int(lt.get("victories", 0)) + 1
	lt["kills"] = int(lt.get("kills", 0)) + maxi(0, int(summary.get("kills", 0)))
	lt["gold_collected"] = int(lt.get("gold_collected", 0)) + maxi(0, int(summary.get("gold_collected", 0)))
	lt["xp_collected"] = int(lt.get("xp_collected", 0)) + maxi(0, int(summary.get("xp_collected", 0)))
	lt["fusions"] = int(lt.get("fusions", 0)) + maxi(0, int(summary.get("fusions", 0)))
	lt["fissions"] = int(lt.get("fissions", 0)) + maxi(0, int(summary.get("fissions", 0)))
	lt["evolutions"] = int(lt.get("evolutions", 0)) + maxi(0, int(summary.get("evolutions", 0)))
	lt["play_time"] = float(lt.get("play_time", 0.0)) + maxf(0.0, float(summary.get("time", 0.0)))

	var entry := {
		"character": ch, "result": result, "score": score_value, "wave_reached": wave_value,
		"segment_reached": wave_value,
		"kills": maxi(0, int(summary.get("kills", 0))), "time": float(summary.get("time", 0.0)),
		"level": maxi(1, int(summary.get("level", 1))),
		"gold_collected": maxi(0, int(summary.get("gold_collected", 0))),
		"fusions": maxi(0, int(summary.get("fusions", 0))),
		"evolutions": maxi(0, int(summary.get("evolutions", 0))),
		"gains": gains.duplicate(),
	}
	var hist: Array = profile["history"]
	hist.append(entry)
	while hist.size() > int(Data.HISTORY_MAX):
		hist.pop_front()

	save_profile()
	return {
		"result": result,
		"score": score_value,
		"new_best_score": new_best_score,
		"best_score": best_score(),
		"wave_reached": wave_value,
		"segment_reached": wave_value,
		"best_wave": best_wave(),
		"best_stage": best_stage(),
		"gains": gains,
		"currencies": currencies(),
		"runs": int(lt.get("runs", 0)),
		"meta_hint": next_meta_hint(),
	}
