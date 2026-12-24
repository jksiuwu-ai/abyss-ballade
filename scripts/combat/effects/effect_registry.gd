class_name EffectRegistry
extends RefCounted
## Maps effect ids to small EffectComponent scripts. Adding a new ball/passive effect
## means adding one component file here, not editing a giant if/else in ball.gd.

static var _scripts: Dictionary = {}


static func _ensure() -> void:
	if not _scripts.is_empty():
		return
	_scripts = {
		"bleed": preload("res://scripts/combat/effects/bleed_effect.gd"),
		"burn": preload("res://scripts/combat/effects/burn_effect.gd"),
		"frost": preload("res://scripts/combat/effects/frost_effect.gd"),
		"venom": preload("res://scripts/combat/effects/venom_effect.gd"),
		"chain": preload("res://scripts/combat/effects/spark_effect.gd"),
		"brood": preload("res://scripts/combat/effects/brood_effect.gd"),
		"bomb": preload("res://scripts/combat/effects/bomb_effect.gd"),
		"ricochet_rune": preload("res://scripts/combat/effects/ricochet_effect.gd"),
		"corpse_charge": preload("res://scripts/combat/effects/corpse_charge_effect.gd"),
	}


static func create(effect_id: String, combat_ref, owner_uid: int, level: int, global: bool = false, evolved: bool = false) -> EffectComponent:
	_ensure()
	if not _scripts.has(effect_id):
		return null
	var comp: EffectComponent = _scripts[effect_id].new()
	comp.setup(combat_ref, effect_id, owner_uid, level, global, evolved)
	return comp
