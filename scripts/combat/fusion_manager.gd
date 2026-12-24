class_name FusionManager
extends RefCounted
## Phase 4 Fusion Reactor: modal run-scoped station for Fusion (two Lv3 base orbs ->
## Lv1 fusion orb), Evolution (Lv3 fusion orb -> APEX) and Fission (fusion orb back
## into its two Lv3 components). All recipes/data live in CombatData.

const Data = preload("res://scripts/combat/combat_data.gd")

var combat = null
var reactor_open: bool = false
var selected_slot: int = -1
var fusions_done: int = 0
var fissions_done: int = 0
var evolutions_done: int = 0


func reset_run(combat_ref) -> void:
	combat = combat_ref
	reactor_open = false
	selected_slot = -1
	fusions_done = 0
	fissions_done = 0
	evolutions_done = 0


func _slots() -> Array:
	if combat == null or combat.ball_pool == null:
		return []
	return combat.ball_pool.special_slots


func slot_count() -> int:
	return _slots().size()


func slot_instance(index: int) -> BallInstance:
	var slots: Array = _slots()
	if index < 0 or index >= slots.size():
		return null
	return slots[index].get("instance", null)


func _is_in_flight(slot: Dictionary) -> bool:
	return str(slot.get("state", "")) == "in_flight"


func slot_for_ball(ball_id: String) -> int:
	var slots: Array = _slots()
	for i in slots.size():
		var inst: BallInstance = slots[i].get("instance", null)
		if inst != null and inst.definition != null and inst.ball_id() == ball_id:
			return i
	return -1


func _find_empty_slot_excluding(exclude_index: int) -> int:
	var slots: Array = _slots()
	for i in slots.size():
		if i != exclude_index and slots[i].get("instance", null) == null:
			return i
	return -1


# ---------------------------------------------------------------------------
# Reactor modal open / close
# ---------------------------------------------------------------------------
func can_open() -> bool:
	if combat == null or str(combat.state) != "playing":
		return false
	if reactor_open:
		return false
	if combat.get_tree().paused:
		return false
	if combat.upgrade_manager != null and bool(combat.upgrade_manager.draft_active):
		return false
	return true


func open_reactor() -> bool:
	if not can_open():
		return false
	reactor_open = true
	selected_slot = -1
	combat.get_tree().paused = true
	if combat.hud != null and combat.hud.has_method("on_reactor_opened"):
		combat.hud.on_reactor_opened()
	combat._sfx("select", 0.95)
	return true


func close_reactor() -> bool:
	if not reactor_open:
		return false
	reactor_open = false
	selected_slot = -1
	if combat != null and str(combat.state) == "playing":
		combat.get_tree().paused = false
	if combat != null and combat.hud != null and combat.hud.has_method("on_reactor_closed"):
		combat.hud.on_reactor_closed()
	if combat != null:
		combat._sfx("select", 0.82)
	return true


func toggle_reactor() -> bool:
	if reactor_open:
		close_reactor()
		return true
	return open_reactor()


# ---------------------------------------------------------------------------
# Recipe / action status
# ---------------------------------------------------------------------------
func recipe_status(index: int) -> Dictionary:
	var rec: Dictionary = Data.fusion_recipe(index)
	if rec.is_empty():
		return {}
	var inputs: Array = rec.inputs
	var a: String = str(inputs[0])
	var b: String = str(inputs[1])
	var result: String = str(rec.result)
	var def_a: BallDefinition = Data.ball(a)
	var def_b: BallDefinition = Data.ball(b)
	var def_res: BallDefinition = Data.ball(result)
	var ia: int = slot_for_ball(a)
	var ib: int = slot_for_ball(b)
	var slots: Array = _slots()
	var inst_a: BallInstance = slot_instance(ia) if ia >= 0 else null
	var inst_b: BallInstance = slot_instance(ib) if ib >= 0 else null
	var la: int = inst_a.level if inst_a != null else 0
	var lb: int = inst_b.level if inst_b != null else 0
	var sa: String = "missing"
	var sb: String = "missing"
	if ia >= 0 and ia < slots.size():
		sa = str(slots[ia].get("state", ""))
	if ib >= 0 and ib < slots.size():
		sb = str(slots[ib].get("state", ""))
	var result_owned: bool = slot_for_ball(result) >= 0
	var eligible: bool = true
	var reason: String = ""
	if result_owned:
		eligible = false
		reason = "RESULT ALREADY OWNED"
	elif ia < 0 or la < int(Data.FUSION_LEVEL):
		eligible = false
		reason = "NEEDS %s Lv%d" % [def_a.display_name, int(Data.FUSION_LEVEL)]
	elif sa == "in_flight":
		eligible = false
		reason = "%s IN FLIGHT" % def_a.display_name
	elif ib < 0 or lb < int(Data.FUSION_LEVEL):
		eligible = false
		reason = "NEEDS %s Lv%d" % [def_b.display_name, int(Data.FUSION_LEVEL)]
	elif sb == "in_flight":
		eligible = false
		reason = "%s IN FLIGHT" % def_b.display_name
	return {
		"index": index, "id": str(rec.id), "inputs": [a, b], "result": result,
		"summary": str(rec.get("summary", "")),
		"input_names": [def_a.display_name, def_b.display_name],
		"result_name": def_res.display_name,
		"input_levels": [la, lb], "input_states": [sa, sb],
		"slot_indices": [ia, ib], "result_owned": result_owned,
		"eligible": eligible, "reason": reason,
	}


func all_recipe_status() -> Array:
	var out: Array = []
	for i in Data.fusion_recipe_count():
		out.append(recipe_status(i))
	return out


func fission_reason(slot_index: int) -> String:
	var slots: Array = _slots()
	if slot_index < 0 or slot_index >= slots.size():
		return "NO SLOT"
	var slot: Dictionary = slots[slot_index]
	var inst: BallInstance = slot.get("instance", null)
	if inst == null or inst.definition == null or not inst.is_fusion():
		return "NOT A FUSION ORB"
	if _is_in_flight(slot):
		return "IN FLIGHT"
	var rec: Dictionary = Data.recipe_for_result(inst.ball_id())
	if rec.is_empty():
		return "NO RECIPE"
	for input_id in rec.inputs:
		var oi: int = slot_for_ball(str(input_id))
		if oi >= 0 and oi != slot_index:
			return "COMPONENT ALREADY OWNED"
	if _find_empty_slot_excluding(slot_index) < 0:
		return "NO FREE SLOT"
	return ""


func can_fission(slot_index: int) -> bool:
	return fission_reason(slot_index) == ""


func evolve_reason(slot_index: int) -> String:
	var slots: Array = _slots()
	if slot_index < 0 or slot_index >= slots.size():
		return "NO SLOT"
	var slot: Dictionary = slots[slot_index]
	var inst: BallInstance = slot.get("instance", null)
	if inst == null or inst.definition == null or not inst.is_fusion():
		return "NOT A FUSION ORB"
	if inst.evolved:
		return "ALREADY APEX"
	if inst.level < int(Data.FUSION_LEVEL) or inst.level < int(inst.definition.max_level):
		return "NEEDS Lv%d FUSION" % int(Data.FUSION_LEVEL)
	if _is_in_flight(slot):
		return "IN FLIGHT"
	return ""


func can_evolve(slot_index: int) -> bool:
	return evolve_reason(slot_index) == ""


func first_evolvable() -> int:
	for i in slot_count():
		if can_evolve(i):
			return i
	return -1


func first_fissionable() -> int:
	for i in slot_count():
		if can_fission(i):
			return i
	return -1


func has_any_action() -> bool:
	for i in Data.fusion_recipe_count():
		if bool(recipe_status(i).get("eligible", false)):
			return true
	return first_evolvable() >= 0 or first_fissionable() >= 0


func slot_summary(slot_index: int) -> Dictionary:
	var slots: Array = _slots()
	if slot_index < 0 or slot_index >= slots.size():
		return {"empty": true, "index": slot_index}
	var slot: Dictionary = slots[slot_index]
	var inst: BallInstance = slot.get("instance", null)
	if inst == null or inst.definition == null:
		return {
			"empty": true, "index": slot_index, "state": str(slot.get("state", "empty")),
			"can_evolve": false, "can_fission": false, "reasons": ["EMPTY SLOT"],
		}
	return {
		"empty": false, "index": slot_index, "instance": inst,
		"ball_id": inst.ball_id(), "name": inst.display_name(), "level": inst.level,
		"fusion": inst.is_fusion(), "evolved": inst.evolved,
		"state": str(slot.get("state", "ready")),
		"can_evolve": can_evolve(slot_index), "evolve_reason": evolve_reason(slot_index),
		"can_fission": can_fission(slot_index), "fission_reason": fission_reason(slot_index),
	}


# ---------------------------------------------------------------------------
# Slot mutation helpers
# ---------------------------------------------------------------------------
func _set_instance(slot_index: int, inst: BallInstance) -> void:
	var slots: Array = _slots()
	var slot: Dictionary = slots[slot_index]
	var old_rt = slot.get("runtime", {})
	if old_rt is Dictionary and not old_rt.is_empty():
		combat.ball_pool._free_runtime_node(old_rt)
	slot["runtime"] = {}
	slot["instance"] = inst
	slot["state"] = "ready"
	slot["timer_left"] = 0.0
	slot["timer_total"] = 0.0
	slot["flash"] = 0.0
	combat.ball_pool.clock += 0.001
	slot["ready_since"] = float(combat.ball_pool.clock)


func _clear_slot(slot_index: int) -> void:
	var slots: Array = _slots()
	var slot: Dictionary = slots[slot_index]
	var old_rt = slot.get("runtime", {})
	if old_rt is Dictionary and not old_rt.is_empty():
		combat.ball_pool._free_runtime_node(old_rt)
	slot["runtime"] = {}
	slot["instance"] = null
	slot["state"] = "empty"
	slot["timer_left"] = 0.0
	slot["timer_total"] = 0.0
	slot["flash"] = 0.0
	slot["ready_since"] = float(combat.ball_pool.clock)


func _notify(action: String, text: String, sfx_name: String, pitch: float) -> void:
	if combat == null:
		return
	if combat.hud != null and combat.hud.has_method("on_reactor_action"):
		combat.hud.on_reactor_action(action, text)
	combat._sfx(sfx_name, pitch)


# ---------------------------------------------------------------------------
# Fusion / Fission / Evolution
# ---------------------------------------------------------------------------
func fuse(recipe_index: int) -> bool:
	if combat == null:
		return false
	var st: Dictionary = recipe_status(recipe_index)
	if st.is_empty() or not bool(st.get("eligible", false)):
		return false
	var ia: int = int(st.slot_indices[0])
	var ib: int = int(st.slot_indices[1])
	if ia < 0 or ib < 0 or ia == ib:
		return false
	var result_id: String = str(st.result)
	var def: BallDefinition = Data.ball(result_id)
	if def == null:
		return false
	var inst := BallInstance.new(combat.next_uid(), def, 1)
	inst.fused = true
	inst.evolved = false
	_set_instance(ia, inst)
	_clear_slot(ib)
	fusions_done += 1
	selected_slot = ia
	combat.refresh_stats(true)
	if combat.events != null:
		combat.events.trigger("on_ball_fused", {
			"recipe_id": str(st.id), "inputs": [str(st.inputs[0]), str(st.inputs[1])],
			"result": result_id, "slot_index": ia, "freed_slot_index": ib,
			"uid": inst.uid, "level": 1,
		})
	_notify("fuse", "FUSED: %s" % def.display_name, "upgrade", 1.12)
	return true


func fission(slot_index: int) -> bool:
	if combat == null or not can_fission(slot_index):
		return false
	var slots: Array = _slots()
	var inst: BallInstance = slots[slot_index].get("instance", null)
	if inst == null:
		return false
	var result_id: String = inst.ball_id()
	var rec: Dictionary = Data.recipe_for_result(result_id)
	if rec.is_empty():
		return false
	var empty_i: int = _find_empty_slot_excluding(slot_index)
	if empty_i < 0:
		return false
	var comp_ids: Array = rec.inputs
	var comp_level: int = int(Data.FUSION_LEVEL)
	var def_a: BallDefinition = Data.ball(str(comp_ids[0]))
	var def_b: BallDefinition = Data.ball(str(comp_ids[1]))
	var new_a := BallInstance.new(combat.next_uid(), def_a, comp_level)
	var new_b := BallInstance.new(combat.next_uid(), def_b, comp_level)
	_clear_slot(slot_index)
	_set_instance(slot_index, new_a)
	_set_instance(empty_i, new_b)
	fissions_done += 1
	selected_slot = slot_index
	combat.refresh_stats(true)
	if combat.events != null:
		combat.events.trigger("on_ball_fissioned", {
			"result": result_id, "components": [str(comp_ids[0]), str(comp_ids[1])],
			"slot_indices": [slot_index, empty_i],
			"uids": [new_a.uid, new_b.uid], "component_level": comp_level,
		})
	_notify("fission", "FISSION: %s + %s" % [def_a.display_name, def_b.display_name], "split", 0.95)
	return true


func fission_slot_preferred(preferred: int = -1) -> bool:
	if preferred >= 0 and can_fission(preferred):
		return fission(preferred)
	var idx: int = first_fissionable()
	if idx >= 0:
		return fission(idx)
	return false


func evolve(slot_index: int) -> bool:
	if combat == null or not can_evolve(slot_index):
		return false
	var inst: BallInstance = slot_instance(slot_index)
	if inst == null or inst.definition == null:
		return false
	inst.evolved = true
	inst.level = int(Data.FUSION_LEVEL)
	evolutions_done += 1
	selected_slot = slot_index
	combat.refresh_stats(true)
	if combat.events != null:
		combat.events.trigger("on_ball_evolved", {
			"slot_index": slot_index, "ball_id": inst.ball_id(), "uid": inst.uid,
			"level": inst.level, "name": inst.display_name(),
		})
	_notify("evolve", "APEX EVOLVED: %s" % inst.definition.display_name, "levelup", 1.12)
	return true


func evolve_slot_preferred(preferred: int = -1) -> bool:
	if preferred >= 0 and can_evolve(preferred):
		return evolve(preferred)
	var idx: int = first_evolvable()
	if idx >= 0:
		return evolve(idx)
	return false
