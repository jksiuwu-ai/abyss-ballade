class_name PassiveDefinition
extends RefCounted
## Data-driven passive relic definition. `modifiers` are applied generically by PlayerStats
## (values may be a scalar or a [Lv1, Lv2, Lv3] array). `effects` instantiate small
## EffectComponent scripts on CombatEvents. `upgrade_texts[target_level - 1]` gives exact
## card copy for Lv1 / Lv2 / Lv3.

var id: String = ""
var display_name: String = ""
var tagline: String = ""
var color: Color = Color("#b98cff")
var max_level: int = 3
var modifiers: Dictionary = {}
var effects: Array = []
var upgrade_texts: Array = []
var tags: Array = []


static func from_dict(data: Dictionary) -> PassiveDefinition:
	var p := PassiveDefinition.new()
	p.id = str(data.get("id", ""))
	p.display_name = str(data.get("display_name", p.id.to_upper()))
	p.tagline = str(data.get("tagline", ""))
	p.color = data.get("color", p.color)
	p.max_level = int(data.get("max_level", 3))
	p.modifiers = data.get("modifiers", {}).duplicate(true)
	p.tags.clear()
	for t in data.get("tags", []):
		p.tags.append(str(t))
	p.effects.clear()
	for fx in data.get("effects", []):
		if fx is Dictionary:
			p.effects.append(fx.duplicate(true))
	p.upgrade_texts.clear()
	for txt in data.get("upgrade_texts", []):
		p.upgrade_texts.append(str(txt))
	return p


func text_for_level(target_level: int) -> String:
	var i: int = clampi(target_level - 1, 0, upgrade_texts.size() - 1)
	if i >= 0 and i < upgrade_texts.size():
		return upgrade_texts[i]
	return tagline


func modifier_value(key: String, level: int) -> Variant:
	if not modifiers.has(key):
		return null
	var spec = modifiers[key]
	if spec is Array:
		var arr: Array = spec
		if arr.is_empty():
			return null
		return arr[clampi(level - 1, 0, arr.size() - 1)]
	return spec
