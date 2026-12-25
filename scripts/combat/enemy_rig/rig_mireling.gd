extends EnemyRig2DBase
## MIRELING — hunched bog goblin rig: pear body + belly, wide tusked head with hinged jaw,
## long ears, spined back ridge, long clawed arms and a crude bone club. Green palette.

var _body: Node2D
var _head: Node2D
var _jaw: Node2D
var _ears: Node2D
var _eyes: Node2D
var _arm_l: Node2D
var _arm_r: Node2D
var _club: Node2D
var _leg_l: Node2D
var _leg_r: Node2D
var _back: Node2D
var _pv_body := Vector2(256, 340)
var _pv_head := Vector2(256, 252)
var _pv_jaw := Vector2(256, 282)
var _pv_arm_l := Vector2(178, 322)
var _pv_arm_r := Vector2(334, 322)
var _pv_club := Vector2(364, 428)
var _pv_leg_l := Vector2(212, 432)
var _pv_leg_r := Vector2(300, 432)


func _build_rig() -> void:
	rig_kind = "mireling"
	_build_ground_shadow(150.0, 494.0)
	var body_c: Color = palette["body_dark"].lerp(palette["cloth_mid"], 0.35)
	var hide: Color = palette["body"]
	var belly_c: Color = palette["belly"]
	var bone: Color = palette["bone"]

	# Back ridge spikes (behind the body).
	_back = _reg(_mk_node(_root, "BackSpines", _pv_body, Vector2.ZERO))
	_add(_back, _pv_body, PackedVector2Array([Vector2(196, 262), Vector2(150, 210), Vector2(176, 246), Vector2(146, 190), Vector2(196, 232), Vector2(186, 168), Vector2(222, 226)]), palette["bar_dark"], 4.0, true, "SpineL")
	_add(_back, _pv_body, PackedVector2Array([Vector2(270, 214), Vector2(262, 146), Vector2(292, 206)]), bone, 4.0, true, "SpineC")
	_add(_back, _pv_body, PackedVector2Array([Vector2(302, 230), Vector2(346, 168), Vector2(330, 232), Vector2(366, 200), Vector2(326, 264)]), palette["bar_dark"], 4.0, true, "SpineR")

	# Stubby legs.
	_leg_l = _reg(_mk_node(_root, "LegL", _pv_leg_l, Vector2.ZERO))
	_add(_leg_l, _pv_leg_l, PackedVector2Array([Vector2(178, 438), Vector2(196, 424), Vector2(234, 432), Vector2(242, 466), Vector2(226, 490), Vector2(172, 490), Vector2(160, 468)]), body_c.darkened(0.15), 4.2, true, "LegLLimb")
	_add(_leg_l, _pv_leg_l, PackedVector2Array([Vector2(162, 478), Vector2(170, 468), Vector2(196, 476), Vector2(196, 490), Vector2(160, 490)]), bone.darkened(0.2), 0.0, false, "FootL")
	_leg_r = _reg(_mk_node(_root, "LegR", _pv_leg_r, Vector2.ZERO))
	_add(_leg_r, _pv_leg_r, PackedVector2Array([Vector2(334, 438), Vector2(316, 424), Vector2(278, 432), Vector2(270, 466), Vector2(286, 490), Vector2(340, 490), Vector2(352, 468)]), body_c.darkened(0.15), 4.2, true, "LegRLimb")
	_add(_leg_r, _pv_leg_r, PackedVector2Array([Vector2(350, 478), Vector2(342, 468), Vector2(316, 476), Vector2(316, 490), Vector2(352, 490)]), bone.darkened(0.2), 0.0, false, "FootR")

	# Hunched pear body.
	_body = _reg(_mk_node(_root, "Body", _pv_body, Vector2.ZERO))
	_add(_body, _pv_body, PackedVector2Array([
		Vector2(256, 246), Vector2(306, 252), Vector2(346, 286), Vector2(366, 346), Vector2(358, 404),
		Vector2(326, 448), Vector2(282, 468), Vector2(256, 470), Vector2(230, 468), Vector2(186, 448),
		Vector2(154, 404), Vector2(146, 346), Vector2(166, 286), Vector2(206, 252),
	]), hide, 4.6, true, "Torso")
	_add(_body, _pv_body, _oval(256, 388, 66, 74, 22), belly_c, 0.0, true, "Belly")
	_add(_body, _pv_body, PackedVector2Array([Vector2(212, 330), Vector2(256, 344), Vector2(300, 330), Vector2(288, 362), Vector2(256, 372), Vector2(224, 362)]), body_c, 0.0, false, "ChestShadow")
	# shoulder warts / bog sacs
	_add(_body, _pv_body, _oval(196, 292, 22, 18, 12), palette["bar_dark"], 3.2, true, "SacL")
	_add(_body, _pv_body, _oval(316, 300, 18, 15, 12), palette["bar_dark"], 3.2, true, "SacR")

	# Long clawed arms.
	_arm_l = _reg(_mk_node(_root, "ArmL", _pv_arm_l, Vector2.ZERO))
	_add(_arm_l, _pv_arm_l, PackedVector2Array([Vector2(150, 316), Vector2(188, 312), Vector2(206, 352), Vector2(190, 408), Vector2(162, 436), Vector2(132, 424), Vector2(126, 378), Vector2(138, 340)]), hide.darkened(0.12), 4.2, true, "ArmLLimb")
	_add(_arm_l, _pv_arm_l, PackedVector2Array([Vector2(128, 420), Vector2(158, 428), Vector2(164, 460), Vector2(142, 474), Vector2(118, 460), Vector2(112, 438)]), body_c, 3.6, true, "HandL")
	for k in 3:
		var cx: float = 122.0 + float(k) * 14.0
		_add(_arm_l, _pv_arm_l, PackedVector2Array([Vector2(cx, 458), Vector2(cx + 12, 456), Vector2(cx + 4, 486)]), bone, 2.6, true, "ClawL")
	_arm_r = _reg(_mk_node(_root, "ArmR", _pv_arm_r, Vector2.ZERO))
	_add(_arm_r, _pv_arm_r, PackedVector2Array([Vector2(362, 316), Vector2(324, 312), Vector2(306, 352), Vector2(322, 408), Vector2(350, 436), Vector2(380, 424), Vector2(386, 378), Vector2(374, 340)]), hide.darkened(0.12), 4.2, true, "ArmRLimb")
	_add(_arm_r, _pv_arm_r, PackedVector2Array([Vector2(384, 420), Vector2(354, 428), Vector2(348, 460), Vector2(370, 474), Vector2(394, 460), Vector2(400, 438)]), body_c, 3.6, true, "HandR")

	# Crude bone club (right hand).
	_club = _reg(_mk_node(_root, "Club", _pv_club, Vector2.ZERO))
	_add(_club, _pv_club, PackedVector2Array([Vector2(358, 444), Vector2(372, 436), Vector2(416, 336), Vector2(408, 326), Vector2(352, 430)]), palette["bone_dark"], 4.0, true, "ClubShaft")
	_add(_club, _pv_club, PackedVector2Array([Vector2(396, 336), Vector2(404, 288), Vector2(432, 266), Vector2(462, 290), Vector2(456, 326), Vector2(426, 348), Vector2(406, 342)]), bone, 4.4, true, "ClubHead")
	_add(_club, _pv_club, PackedVector2Array([Vector2(430, 286), Vector2(446, 262), Vector2(456, 292)]), bone, 3.2, true, "ClubSpur")

	# Head (wide tusked goblin face).
	_head = _reg(_mk_node(_root, "Head", _pv_head, Vector2.ZERO))
	# ears
	_add(_head, _pv_head, PackedVector2Array([Vector2(190, 226), Vector2(104, 196), Vector2(88, 160), Vector2(140, 172), Vector2(196, 204)]), hide.lightened(0.05), 4.2, true, "EarL")
	_add(_head, _pv_head, PackedVector2Array([Vector2(322, 226), Vector2(408, 196), Vector2(424, 160), Vector2(372, 172), Vector2(316, 204)]), hide.lightened(0.05), 4.2, true, "EarR")
	_add(_head, _pv_head, PackedVector2Array([Vector2(186, 220), Vector2(250, 178), Vector2(262, 182), Vector2(270, 176), Vector2(330, 216), Vector2(346, 262), Vector2(300, 286), Vector2(256, 290), Vector2(212, 286), Vector2(166, 260)]), hide.lightened(0.10), 4.6, true, "Skull")
	# brow ridge
	_add(_head, _pv_head, PackedVector2Array([Vector2(196, 226), Vector2(252, 208), Vector2(306, 224), Vector2(300, 240), Vector2(256, 228), Vector2(206, 240)]), body_c, 0.0, false, "Brow")
	# nostrils
	_add(_head, _pv_head, _oval(244, 262, 6, 4, 8), palette["outline"], 0.0, false, "NoseL")
	_add(_head, _pv_head, _oval(268, 262, 6, 4, 8), palette["outline"], 0.0, false, "NoseR")
	# eyes
	_eyes = _reg(_mk_node(_head, "Eyes", Vector2(256, 232), _pv_head))
	_add_eyes(_eyes, Vector2(256, 232), [[Vector2(228, 232), 13.0, 10.0, 0.0], [Vector2(284, 232), 13.0, 10.0, 0.0], [Vector2(246, 246), 5.0, 4.5, 0.0], [Vector2(266, 246), 5.0, 4.5, 0.0]])
	# hinged jaw with tusks
	_jaw = _reg(_mk_node(_head, "Jaw", _pv_jaw, _pv_head))
	_add(_jaw, _pv_jaw, PackedVector2Array([Vector2(184, 270), Vector2(212, 292), Vector2(256, 302), Vector2(300, 292), Vector2(328, 270), Vector2(312, 314), Vector2(256, 330), Vector2(200, 314)]), body_c.darkened(0.1), 4.2, true, "JawBone")
	_add(_jaw, _pv_jaw, PackedVector2Array([Vector2(206, 312), Vector2(222, 314), Vector2(230, 348)]), bone, 3.4, true, "TuskL")
	_add(_jaw, _pv_jaw, PackedVector2Array([Vector2(306, 312), Vector2(290, 314), Vector2(282, 348)]), bone, 3.4, true, "TuskR")
	_add(_jaw, _pv_jaw, PackedVector2Array([Vector2(238, 320), Vector2(250, 320), Vector2(244, 336)]), bone.lightened(0.2), 2.4, true, "ToothL")
	_add(_jaw, _pv_jaw, PackedVector2Array([Vector2(274, 320), Vector2(262, 320), Vector2(268, 336)]), bone.lightened(0.2), 2.4, true, "ToothR")


func _animate() -> void:
	var t := _t
	var sp := _speed
	var mv := _moving
	var breath: float = sin(t * 2.6)
	_body.scale = Vector2(1.0 - 0.012 * breath + 0.02 * _hit, 1.0 + 0.030 * breath - 0.04 * _hit - 0.05 * _windup)
	_body.position = _base_pos[_body] + Vector2(0.0, -2.0 * breath + 2.0 * _windup - 3.0 * _lunge)
	_body.rotation = deg_to_rad(1.5 * mv * sin(t * 8.0 * sp) - 5.0 * _windup + 8.0 * _lunge - 4.0 * _hit)
	_head.rotation = deg_to_rad(2.0 * breath + 2.6 * mv * sin(t * 8.4 * sp + 0.5) - 6.0 * _windup + 7.0 * _lunge)
	_head.position = _base_pos[_head] + Vector2(0.0, -1.5 * breath + 3.0 * _windup)
	_jaw.rotation = deg_to_rad(-2.0 * breath - 14.0 * _windup - 18.0 * _lunge + 4.0 * _hit)
	_arm_l.rotation = deg_to_rad(3.0 * breath + 6.0 * mv * sin(t * 9.0 * sp) - 34.0 * _windup + 26.0 * _lunge)
	_arm_r.rotation = deg_to_rad(-3.0 * breath - 6.0 * mv * sin(t * 9.0 * sp) + 30.0 * _windup - 30.0 * _lunge)
	_club.position = _arm_r.position + _base_pos[_club] - _base_pos[_arm_r] + Vector2(-8.0 * _windup, -10.0 * _windup + 12.0 * _lunge)
	_club.rotation = _arm_r.rotation + deg_to_rad(-10.0 * _windup + 16.0 * _lunge)
	_leg_l.rotation = deg_to_rad(9.0 * mv * sin(t * 13.0 * sp))
	_leg_r.rotation = deg_to_rad(-9.0 * mv * sin(t * 13.0 * sp))
	_back.rotation = deg_to_rad(-2.0 * breath - 4.0 * _windup)
	# periodic blink
	var cyc: float = fmod(t + 0.9, 3.9)
	var blink: float = 1.0
	if cyc > 3.68:
		blink = maxf(0.08, 1.0 - clampf((cyc - 3.68) / 0.12, 0.0, 1.0))
		if cyc > 3.80:
			blink = maxf(0.08, clampf((cyc - 3.80) / 0.08, 0.0, 1.0))
	_eyes.scale = Vector2(1.0, blink)
