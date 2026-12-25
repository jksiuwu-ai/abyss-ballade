extends EnemyRig2DBase
## SPORELING — tiny hopping mushroom critter rig: plump stem body with stubby feet and arms,
## big spotted orange cap with a bobbing spore sprout + glow puff. Hops while moving and
## headbutts with the cap when attacking.

var _body: Node2D
var _eyes: Node2D
var _cap: Node2D
var _sprout: Node2D
var _puff: Node2D
var _arm_l: Node2D
var _arm_r: Node2D
var _leg_l: Node2D
var _leg_r: Node2D
var _pv_body := Vector2(256, 414)
var _pv_eyes := Vector2(256, 404)
var _pv_cap := Vector2(256, 316)
var _pv_sprout := Vector2(256, 214)
var _pv_puff := Vector2(256, 168)
var _pv_arm_l := Vector2(196, 406)
var _pv_arm_r := Vector2(316, 406)
var _pv_leg_l := Vector2(216, 462)
var _pv_leg_r := Vector2(296, 462)


func _build_rig() -> void:
	rig_kind = "sporeling"
	_build_ground_shadow(118.0, 494.0)
	var stem_c: Color = palette["body_light"].lerp(palette["bone"], 0.35)
	var stem_d: Color = palette["body_dark"].lerp(palette["cloth_mid"], 0.35)
	var cap_c: Color = palette["body"]
	var cap_l: Color = palette["body_light"]
	var cap_d: Color = palette["body_dark"].darkened(0.15)
	var spot: Color = palette["bone"].lightened(0.08)
	var core_c: Color = palette["accent"]

	# Tiny feet.
	_leg_l = _reg(_mk_node(_root, "LegL", _pv_leg_l, Vector2.ZERO))
	_add(_leg_l, _pv_leg_l, PackedVector2Array([Vector2(184, 468), Vector2(234, 464), Vector2(242, 488), Vector2(188, 492), Vector2(172, 482)]), stem_d, 4.0, true, "FootL")
	_leg_r = _reg(_mk_node(_root, "LegR", _pv_leg_r, Vector2.ZERO))
	_add(_leg_r, _pv_leg_r, PackedVector2Array([Vector2(328, 468), Vector2(278, 464), Vector2(270, 488), Vector2(324, 492), Vector2(340, 482)]), stem_d, 4.0, true, "FootR")

	# Plump stem body + face.
	_body = _reg(_mk_node(_root, "Body", _pv_body, Vector2.ZERO))
	_add(_body, _pv_body, PackedVector2Array([
		Vector2(256, 356), Vector2(306, 370), Vector2(330, 412), Vector2(318, 458), Vector2(282, 478),
		Vector2(256, 482), Vector2(230, 478), Vector2(194, 458), Vector2(182, 412), Vector2(206, 370),
	]), stem_c, 4.6, true, "Stem")
	_add(_body, _pv_body, _oval(256, 444, 40, 26, 16), palette["belly"].lerp(stem_c, 0.35), 0.0, true, "Belly")
	_add(_body, _pv_body, PackedVector2Array([Vector2(206, 386), Vector2(230, 374), Vector2(238, 390), Vector2(214, 404)]), stem_d, 0.0, false, "CheekL")
	_add(_body, _pv_body, PackedVector2Array([Vector2(306, 386), Vector2(282, 374), Vector2(274, 390), Vector2(298, 404)]), stem_d, 0.0, false, "CheekR")
	_eyes = _reg(_mk_node(_body, "Eyes", _pv_eyes, _pv_body))
	_add_eyes(_eyes, _pv_eyes, [[Vector2(232, 406), 12.0, 14.0, 0.0], [Vector2(280, 406), 12.0, 14.0, 0.0]])

	# Stubby arms.
	_arm_l = _reg(_mk_node(_root, "ArmL", _pv_arm_l, Vector2.ZERO))
	_add(_arm_l, _pv_arm_l, PackedVector2Array([Vector2(196, 384), Vector2(172, 392), Vector2(152, 424), Vector2(162, 442), Vector2(186, 426), Vector2(204, 406)]), stem_d, 3.8, true, "ArmL")
	_arm_r = _reg(_mk_node(_root, "ArmR", _pv_arm_r, Vector2.ZERO))
	_add(_arm_r, _pv_arm_r, PackedVector2Array([Vector2(316, 384), Vector2(340, 392), Vector2(360, 424), Vector2(350, 442), Vector2(326, 426), Vector2(308, 406)]), stem_d, 3.8, true, "ArmR")

	# Sprout + spore puff above the cap.
	_sprout = _reg(_mk_node(_root, "Sprout", _pv_sprout, Vector2.ZERO))
	_add(_sprout, _pv_sprout, PackedVector2Array([Vector2(250, 232), Vector2(240, 176), Vector2(222, 152), Vector2(250, 162), Vector2(262, 192), Vector2(274, 158), Vector2(294, 142), Vector2(278, 178), Vector2(262, 232)]), stem_d, 3.8, true, "SproutStem")
	_add(_sprout, _pv_sprout, _oval(222, 152, 13, 9, 10), cap_l, 3.0, true, "LeafL")
	_add(_sprout, _pv_sprout, _oval(294, 142, 14, 10, 10), cap_l, 3.0, true, "LeafR")
	_puff = _reg(_mk_node(_root, "SporePuff", _pv_puff, Vector2.ZERO))
	_add_glow(_puff, _pv_puff, _oval(256, 168, 22, 22, 14), core_c, 0.7, 0.0)
	_add(_puff, _pv_puff, _oval(256, 168, 8, 8, 10), core_c.lightened(0.5), 2.0, true, "PuffCore")

	# Big spotted mushroom cap.
	_cap = _reg(_mk_node(_root, "Cap", _pv_cap, Vector2.ZERO))
	_add(_cap, _pv_cap, PackedVector2Array([
		Vector2(256, 224), Vector2(324, 236), Vector2(384, 274), Vector2(418, 322), Vector2(408, 352),
		Vector2(358, 368), Vector2(256, 376), Vector2(154, 368), Vector2(104, 352), Vector2(94, 322),
		Vector2(128, 274), Vector2(188, 236),
	]), cap_c, 5.0, true, "CapDome")
	_add(_cap, _pv_cap, PackedVector2Array([
		Vector2(256, 246), Vector2(314, 258), Vector2(356, 290), Vector2(368, 326), Vector2(334, 342),
		Vector2(256, 348), Vector2(178, 342), Vector2(144, 326), Vector2(156, 290), Vector2(198, 258),
	]), cap_l, 0.0, true, "CapTop")
	_add(_cap, _pv_cap, PackedVector2Array([Vector2(128, 348), Vector2(256, 368), Vector2(384, 348), Vector2(356, 366), Vector2(256, 384), Vector2(156, 366)]), cap_d, 0.0, false, "CapUnderside")
	_add(_cap, _pv_cap, _oval(196, 296, 24, 18, 12), spot, 3.4, true, "CapSpotA")
	_add(_cap, _pv_cap, _oval(308, 286, 28, 20, 12), spot, 3.4, true, "CapSpotB")
	_add(_cap, _pv_cap, _oval(256, 262, 16, 12, 10), spot, 3.0, true, "CapSpotC")
	_add(_cap, _pv_cap, _oval(146, 332, 15, 11, 10), spot, 3.0, true, "CapSpotD")
	_add(_cap, _pv_cap, _oval(366, 326, 15, 11, 10), spot, 3.0, true, "CapSpotE")
	_add(_cap, _pv_cap, _oval(256, 336, 12, 9, 10), spot.lightened(0.12), 2.8, true, "CapSpotF")


func _animate() -> void:
	var t := _t
	var sp := _speed
	var mv := _moving
	var hop: float = absf(sin(t * 5.6 * sp)) * mv
	var breath: float = sin(t * 2.8)
	_body.position = _base_pos[_body] + Vector2(0.0, -16.0 * hop - 2.0 * breath + 6.0 * _windup - 5.0 * _lunge)
	_body.scale = Vector2(1.0 + 0.02 * breath + 0.06 * hop - 0.06 * _windup + 0.05 * _lunge, 1.0 - 0.03 * breath - 0.05 * hop + 0.08 * _windup - 0.04 * _lunge - 0.05 * _hit)
	_body.rotation = deg_to_rad(2.0 * mv * sin(t * 5.6 * sp) - 7.0 * _windup + 10.0 * _lunge)
	_cap.position = _base_pos[_cap] + Vector2(0.0, -14.0 * hop - 2.0 * breath + 8.0 * _windup - 7.0 * _lunge)
	_cap.rotation = deg_to_rad(3.0 * sin(t * 2.4) + 4.0 * mv * sin(t * 5.6 * sp + 0.5) - 14.0 * _windup + 16.0 * _lunge - 6.0 * _hit)
	_cap.scale = Vector2(1.0 + 0.025 * breath + 0.05 * hop + 0.05 * _windup, 1.0 - 0.02 * breath - 0.03 * hop - 0.06 * _windup + 0.03 * _lunge)
	_sprout.position = _base_pos[_sprout] + Vector2(0.0, -14.0 * hop - 3.0 * breath + 8.0 * _windup - 7.0 * _lunge)
	_sprout.rotation = deg_to_rad(6.0 * sin(t * 3.1) + 10.0 * mv * sin(t * 5.6 * sp) - 16.0 * _windup + 20.0 * _lunge)
	_puff.position = _sprout.position + (_base_pos[_puff] - _base_pos[_sprout]) + Vector2(4.0 * sin(t * 2.2), -3.0 * sin(t * 3.0))
	_puff.scale = Vector2.ONE * (0.9 + 0.14 * sin(t * 3.6) + 0.25 * _windup)
	_arm_l.rotation = deg_to_rad(8.0 * sin(t * 4.8 * sp) * mv + 5.0 * breath - 20.0 * _windup + 18.0 * _lunge)
	_arm_r.rotation = deg_to_rad(-8.0 * sin(t * 4.8 * sp) * mv - 5.0 * breath + 20.0 * _windup - 18.0 * _lunge)
	_arm_l.position = _base_pos[_arm_l] + Vector2(0.0, -14.0 * hop - 8.0 * _windup + 8.0 * _lunge)
	_arm_r.position = _base_pos[_arm_r] + Vector2(0.0, -14.0 * hop - 8.0 * _windup + 8.0 * _lunge)
	_leg_l.rotation = deg_to_rad(10.0 * mv * sin(t * 5.6 * sp))
	_leg_r.rotation = deg_to_rad(-10.0 * mv * sin(t * 5.6 * sp))
	_leg_l.position = _base_pos[_leg_l] + Vector2(0.0, -6.0 * hop)
	_leg_r.position = _base_pos[_leg_r] + Vector2(0.0, -6.0 * hop)
	var blink: float = 1.0
	var cyc: float = fmod(t + 0.4, 3.1)
	if cyc > 2.9:
		blink = maxf(0.08, absf(1.0 - clampf((cyc - 2.9) / 0.1, 0.0, 1.0) * 2.0))
	_eyes.scale = Vector2(1.0, blink)
