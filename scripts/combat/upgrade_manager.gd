class_name UpgradeManager
extends RefCounted
## Phase 2 progression director: XP curve, level-up 3-card drafts, rerolls, banishes,
## skips, gold and the 4 owned passive relic slots. CombatScene.refresh_stats() applies
## the resulting loadout to PlayerStats / EffectComponents.

const Data = preload("res://scripts/combat/combat_data.gd")

var combat = null
var passive_slots: Array = [null, null, null, null]

var level: int = 1
var xp: float = 0.0
var xp_to_next: float = Data.XP_BASE
var gold: int = 0

var pending_level_ups: int = 0
var draft_active: bool = false
var draft_options: Array = []

var rerolls_free_left: int = Data.REROLL_FREE_COUNT
var rerolls_paid: int = 0
var banishes_left: int = Data.BANISH_COUNT
var banished_keys: Array = []

# Small run stats (shown on end overlay later / useful for tests)
var picked_count: int = 0
var reroll_count: int = 0
var skip_count: int = 0
var banish_count: int = 0


func reset_for_run(combat_ref) -> void:
	combat = combat_ref
	passive_slots = [null, null, null, null]
	level = 1
	xp = 0.0
	xp_to_next = Data.xp_to_next(1)
	gold = 0
	pending_level_ups = 0
	draft_active = false
	draft_options.clear()
	rerolls_free_left = Data.REROLL_FREE_COUNT
	rerolls_paid = 0
	banishes_left = Data.BANISH_COUNT
	banished_keys.clear()
	picked_count = 0
	reroll_count = 0
	skip_count = 0
	banish_count = 0
	if combat != null:
		combat.materials = Data.empty_materials()


## Phase 5: apply the profile's free-reroll meta bonus once at run start.
func sync_meta_rerolls() -> void:
	var extra: int = 0
	if combat != null and combat.stats != null:
		extra = maxi(0, int(combat.stats.reroll_free_add))
	rerolls_free_left = int(Data.REROLL_FREE_COUNT) + extra


# ---------------------------------------------------------------------------
# XP / levelling
# ---------------------------------------------------------------------------
func xp_ratio() -> float:
	return clampf(xp / maxf(0.001, xp_to_next), 0.0, 1.0)


func add_xp(amount: float) -> void:
	if amount <= 0.0 or combat == null:
		return
	xp += amount
	var leveled: bool = false
	while xp >= xp_to_next and level < 999:
		xp -= xp_to_next
		level += 1
		pending_level_ups += 1
		xp_to_next = Data.xp_to_next(level)
		leveled = true
		if combat.events != null:
			combat.events.trigger("on_level_up", {"level": level})
	if leveled:
		combat._sfx("levelup")
		if combat.hud != null and combat.hud.has_method("on_level_up"):
			combat.hud.on_level_up()
	if pending_level_ups > 0 and not draft_active:
		open_draft()


func open_draft() -> void:
	if combat == null:
		return
	draft_options = _roll_cards()
	if draft_options.is_empty():
		# Nothing left worth offering (everything maxed / slots capped): bank the level.
		draft_active = false
		pending_level_ups = maxi(0, pending_level_ups - 1)
		if pending_level_ups > 0:
			open_draft()
		else:
			_close_overlay_state()
		return
	draft_active = true
	if str(combat.state) == "playing":
		combat.get_tree().paused = true
	if combat.hud != null and combat.hud.has_method("on_draft_opened"):
		combat.hud.on_draft_opened()
	combat._sfx("levelup", 1.25)


func _close_overlay_state() -> void:
	draft_options.clear()
	if combat != null and str(combat.state) == "playing":
		combat.get_tree().paused = false
	if combat != null and combat.hud != null and combat.hud.has_method("on_draft_closed"):
		combat.hud.on_draft_closed()


# ---------------------------------------------------------------------------
# Draft generation
# ---------------------------------------------------------------------------
func _owned_special_ids() -> Array:
	var ids: Array = []
	if combat == null or combat.ball_pool == null:
		return ids
	for slot in combat.ball_pool.special_slots:
		var inst: BallInstance = slot.get("instance", null)
		if inst != null and inst.definition != null:
			ids.append(inst.ball_id())
	return ids


func _owned_passive_ids() -> Array:
	var ids: Array = []
	for i in passive_slots.size():
		var inst = passive_slots[i]
		if inst != null and inst.definition != null:
			ids.append(inst.passive_id())
	return ids


func _has_empty_special_slot() -> bool:
	if combat == null or combat.ball_pool == null:
		return false
	for slot in combat.ball_pool.special_slots:
		if slot.get("instance", null) == null:
			return true
	return false


func _has_empty_passive_slot() -> bool:
	for i in passive_slots.size():
		if passive_slots[i] == null:
			return true
	return false


func _make_ball_card(card_type: String, def: BallDefinition, target_level: int, slot_index: int) -> Dictionary:
	var is_new: bool = card_type == "new"
	return {
		"item_key": "special:" + def.id,
		"kind": "special", "id": def.id, "name": def.display_name,
		"tagline": def.description, "color": def.color, "ring_color": def.ring_color,
		"card_type": "ball_new" if is_new else "ball_upgrade",
		"is_new": is_new, "target_level": target_level, "slot_index": slot_index,
		"level_label": "LV 1" if is_new else "LV %d > LV %d" % [target_level - 1, target_level],
		"tag": "NEW SPECIAL" if is_new else "UPGRADE SPECIAL",
		"text": def.level_note_for(target_level),
	}


func _make_passive_card(card_type: String, def: PassiveDefinition, target_level: int, slot_index: int) -> Dictionary:
	var is_new: bool = card_type == "new"
	return {
		"item_key": "passive:" + def.id,
		"kind": "passive", "id": def.id, "name": def.display_name,
		"tagline": def.tagline, "color": def.color, "ring_color": def.color,
		"card_type": "passive_new" if is_new else "passive_upgrade",
		"is_new": is_new, "target_level": target_level, "slot_index": slot_index,
		"level_label": "LV 1" if is_new else "LV %d > LV %d" % [target_level - 1, target_level],
		"tag": "NEW RELIC" if is_new else "UPGRADE RELIC",
		"text": def.text_for_level(target_level),
	}


## All valid cards for the current loadout, before banishing/dedupe.
func build_candidates() -> Array:
	var out: Array = []
	if combat == null:
		return out
	# --- Special ball cards ---
	var owned_specials: Array = _owned_special_ids()
	var can_add_special: bool = _has_empty_special_slot()
	if combat.ball_pool != null:
		for i in combat.ball_pool.special_slots.size():
			var slot: Dictionary = combat.ball_pool.special_slots[i]
			var inst: BallInstance = slot.get("instance", null)
			if inst == null or inst.definition == null:
				continue
			if not inst.is_max_level():
				out.append(_make_ball_card("upgrade", inst.definition, inst.level + 1, i))
	for id in Data.special_ids():
		var sid: String = str(id)
		if can_add_special and not owned_specials.has(sid):
			out.append(_make_ball_card("new", Data.ball(sid), 1, -1))
	# --- Passive relic cards ---
	var owned_passives: Array = _owned_passive_ids()
	var can_add_passive: bool = _has_empty_passive_slot()
	for i in passive_slots.size():
		var pinst = passive_slots[i]
		if pinst == null or pinst.definition == null:
			continue
		if not pinst.is_max_level():
			out.append(_make_passive_card("upgrade", pinst.definition, pinst.level + 1, i))
	for id in Data.passive_ids():
		var pid: String = str(id)
		if can_add_passive and not owned_passives.has(pid):
			var pdef: PassiveDefinition = Data.passive(pid)
			if pdef != null:
				out.append(_make_passive_card("new", pdef, 1, -1))
	# Banished item keys never appear again, even as upgrades of owned items.
	if not banished_keys.is_empty():
		var filtered: Array = []
		for card in out:
			if not banished_keys.has(str(card.item_key)):
				filtered.append(card)
		return filtered
	return out


func _roll_cards(exclude_keys: Array = [], count: int = 3) -> Array:
	if combat == null or combat.events == null:
		return []
	var filtered: Array = []
	for card in build_candidates():
		var key: String = str(card.item_key)
		if banished_keys.has(key) or exclude_keys.has(key):
			continue
		filtered.append(card)
	var out: Array = []
	var want: int = mini(count, filtered.size())
	for _i in want:
		var idx: int = combat.events.random_int(0, filtered.size() - 1)
		out.append(filtered[idx])
		filtered.remove_at(idx)
	return out


# ---------------------------------------------------------------------------
# Reroll / banish / skip / choose
# ---------------------------------------------------------------------------
func reroll_cost() -> int:
	if rerolls_free_left > 0:
		return 0
	return int(Data.REROLL_BASE_COST) + int(Data.REROLL_COST_STEP) * rerolls_paid


func can_reroll() -> bool:
	if not draft_active:
		return false
	return rerolls_free_left > 0 or gold >= reroll_cost()


func reroll_draft() -> bool:
	if not can_reroll():
		return false
	var cost: int = reroll_cost()
	if rerolls_free_left > 0:
		rerolls_free_left -= 1
	else:
		gold -= cost
		rerolls_paid += 1
	reroll_count += 1
	var rolled: Array = _roll_cards()
	if rolled.is_empty():
		return false
	draft_options = rolled
	if combat.hud != null and combat.hud.has_method("on_draft_opened"):
		combat.hud.on_draft_opened()
	combat._sfx("select", 1.12)
	return true


func can_banish() -> bool:
	return draft_active and banishes_left > 0 and not draft_options.is_empty()


func banish_card(index: int) -> bool:
	if not can_banish():
		return false
	if index < 0 or index >= draft_options.size():
		return false
	var card: Dictionary = draft_options[index]
	var key: String = str(card.item_key)
	banishes_left -= 1
	banish_count += 1
	if not banished_keys.has(key):
		banished_keys.append(key)
	var exclude: Array = [key]
	for i in draft_options.size():
		if i != index:
			exclude.append(str(draft_options[i].item_key))
	var replacement: Array = _roll_cards(exclude, 1)
	if replacement.is_empty():
		draft_options.remove_at(index)
	else:
		draft_options[index] = replacement[0]
	if combat != null:
		combat._sfx("miss", 1.3)
	return true


func skip_draft() -> bool:
	if not draft_active or combat == null:
		return false
	var gold_mult: float = float(combat.stats.gold_find_mult) if combat.stats != null else 1.0
	gold += maxi(1, int(round(float(Data.SKIP_GOLD) * gold_mult)))
	skip_count += 1
	if combat.player != null and combat.player.has_method("heal"):
		combat.player.heal(float(Data.SKIP_HEAL_PERCENT) * float(combat.player.max_hp))
	combat._sfx("catch", 0.88)
	_finish_pick()
	return true


func choose(index: int) -> bool:
	if not draft_active or combat == null:
		return false
	if index < 0 or index >= draft_options.size():
		return false
	var card: Dictionary = draft_options[index]
	if not _apply_card(card):
		return false
	picked_count += 1
	combat.events.trigger("on_upgrade_chosen", {"card": card.duplicate(true)})
	combat._sfx("upgrade", 1.0)
	_finish_pick()
	return true


func _apply_card(card: Dictionary) -> bool:
	if combat == null:
		return false
	var card_type: String = str(card.get("card_type", ""))
	match card_type:
		"ball_new":
			if combat.ball_pool == null:
				return false
			var bdef: BallDefinition = Data.ball(str(card.id))
			for slot in combat.ball_pool.special_slots:
				if slot.get("instance", null) == null:
					slot["instance"] = BallInstance.new(combat.next_uid(), bdef, 1)
					slot["state"] = "ready"
					slot["ready_since"] = float(combat.ball_pool.clock)
					slot["timer_left"] = 0.0
					slot["timer_total"] = 0.0
					slot["flash"] = 0.0
					combat.ball_pool.clock += 0.001
					slot["ready_since"] = float(combat.ball_pool.clock)
					combat.refresh_stats(true)
					return true
			return false
		"ball_upgrade":
			if combat.ball_pool == null:
				return false
			var idx: int = int(card.get("slot_index", -1))
			if idx < 0 or idx >= combat.ball_pool.special_slots.size():
				return false
			var inst: BallInstance = combat.ball_pool.special_slots[idx].get("instance", null)
			if inst == null or inst.definition == null:
				return false
			inst.level = clampi(int(card.get("target_level", inst.level + 1)), 1, inst.definition.max_level)
			combat.refresh_stats(true)
			return true
		"passive_new":
			var pdef: PassiveDefinition = Data.passive(str(card.id))
			if pdef == null:
				return false
			for i in passive_slots.size():
				if passive_slots[i] == null:
					passive_slots[i] = PassiveInstance.new(combat.next_uid(), pdef, 1)
					combat.refresh_stats(true)
					return true
			return false
		"passive_upgrade":
			var i2: int = int(card.get("slot_index", -1))
			if i2 < 0 or i2 >= passive_slots.size():
				return false
			var pinst = passive_slots[i2]
			if pinst == null or pinst.definition == null:
				return false
			pinst.level = clampi(int(card.get("target_level", pinst.level + 1)), 1, pinst.definition.max_level)
			combat.refresh_stats(true)
			return true
	return false


func _finish_pick() -> void:
	pending_level_ups = maxi(0, pending_level_ups - 1)
	if pending_level_ups > 0:
		draft_active = false
		open_draft()
	else:
		draft_active = false
		_close_overlay_state()
