extends EnemyRig2DBase
## THORNCAST / THORN ORACLE — hooded thorn-caster rig: long layered robe with tattered hems,
## deep hood with glowing eyes, floating seed orb in the left hand, gnarled branch staff in
## the right hand. Variant "oracle" (thorn_oracle) adds a golden oracle mask, halo ring and
## three orbiting rune orbs.

var _robe: Node2D
var _hem: Node2D
var _hood: Node2D
var _eyes: Node2D
var _mask: Node2D
var _halo: Node2D
var _arm_l: Node2D
var _orb: Node2D
var _arm_r: Node2D
var _staff: Node2D
var _staff_orb: Node2D
var _orbs: Array = []
var _pv_robe := Vector2(256, 310)
var _pv_hem := Vector2(256, 440)
var _pv_hood := Vector2(256, 204)
var _pv_arm_l := Vector2(186, 304)
var _pv_orb := Vector2(146, 352)
var _pv_arm_r := Vector2(324, 302)
var _pv_staff := Vector2(356, 404)
var _pv_staff_orb := Vector2(404, 150)
var _is_oracle: bool = false


func _build_rig() -> void:
	rig_kind = "thorncast"
	_is_oracle = variant == "oracle"
	_build_ground_shadow(140.0, 494.0)
	var cloth: Color = palette["cloth_mid"]
	var cloth_d: Color = palette["cloth_dark"]
	var cloth_l: Color = palette["cloth_light"]
	var olive: Color = palette["body_dark"].lerp(cloth, 0.4)
	var trim: Color = palette["trim"]
	var wood: Color = palette["bone_dark"]
	var orb_c: Color = palette["accent"]

	# Halo ring behind the hood (oracle).
	_halo = _reg(_mk_node(_root, "Halo", Vector2(256, 188), Vector2.ZERO))
	if _is_oracle:
		_add_glow(_halo, Vector2(256, 188), _oval(256, 188, 112, 112, 28), orb_c, 0.30, 0.0)
		_add(_halo, Vector2(256, 188), _oval(256, 188, 96, 96, 28), trim, 5.0, true, "HaloRing")
		_add(_halo, Vector2(256, 188), _oval(256, 188, 76, 76, 24), palette["cloth_dark"].darkened(0.3), 0.0, false, "HaloInner")
		for k in 5:
			var a: float = TAU * float(k) / 5.0 - 0.5
			_add(_halo, Vector2(256, 188), _loc(Vector2(256.0 + cos(a) * 86.0, 188.0 + sin(a) * 86.0), [Vector2(0, -11), Vector2(10, 0), Vector2(0, 11), Vector2(-10, 0)]), trim.lightened(0.2), 2.6, true, "HaloRune")

	# Staff (behind the body, held in right hand).
	_arm_r = _reg(_mk_node(_root, "ArmR", _pv_arm_r, Vector2.ZERO))
	_staff = _reg(_mk_node(_root, "Staff", _pv_staff, Vector2.ZERO))
	_add(_staff, _pv_staff, _loc(_pv_staff, [Vector2(-9, 70), Vector2(-7, 16), Vector2(-12, -96), Vector2(-4, -206), Vector2(10, -236), Vector2(22, -214), Vector2(10, -98), Vector2(9, 8), Vector2(11, 70)]), wood, 4.4, true, "StaffShaft")
	# thorn crook at the top curling around the orb
	_add(_staff, _pv_staff, _loc(_pv_staff, [Vector2(10, -224), Vector2(36, -262), Vector2(74, -256), Vector2(92, -222), Vector2(82, -198), Vector2(72, -218), Vector2(60, -236), Vector2(38, -240), Vector2(18, -212)]), wood, 4.2, true, "StaffCrook")
	_add(_staff, _pv_staff, _loc(_pv_staff, [Vector2(36, -262), Vector2(58, -284), Vector2(52, -252)]), palette["bar_dark"], 3.2, true, "StaffThornA")
	_add(_staff, _pv_staff, _loc(_pv_staff, [Vector2(-8, -64), Vector2(-38, -78), Vector2(-12, -44)]), palette["bar_dark"], 3.2, true, "StaffThornB")
	_add(_staff, _pv_staff, _loc(_pv_staff, [Vector2(7, 24), Vector2(34, 12), Vector2(12, 42)]), palette["bar_dark"], 3.2, true, "StaffThornC")
	_staff_orb = _reg(_mk_node(_staff, "StaffOrb", _pv_staff_orb, _pv_staff))
	_add_glow(_staff_orb, _pv_staff_orb, _oval(404, 150, 34, 36, 18), orb_c, 0.9, 0.0)
	_add(_staff_orb, _pv_staff_orb, _oval(404, 150, 17, 19, 14), orb_c.lightened(0.35), 3.4, true, "OrbCore")
	_add(_staff_orb, _pv_staff_orb, _oval(400, 145, 6, 7, 10), orb_c.lightened(0.8), 0.0, false, "OrbGlint")

	# Left arm + floating seed orb.
	_arm_l = _reg(_mk_node(_root, "ArmL", _pv_arm_l, Vector2.ZERO))
	_add(_arm_l, _pv_arm_l, PackedVector2Array([Vector2(178, 286), Vector2(210, 290), Vector2(214, 326), Vector2(182, 356), Vector2(154, 350), Vector2(146, 322)]), cloth, 4.2, true, "SleeveL")
	_add(_arm_l, _pv_arm_l, PackedVector2Array([Vector2(150, 344), Vector2(176, 350), Vector2(170, 374), Vector2(148, 370)]), palette["bone"], 3.2, true, "HandL")
	_orb = _reg(_mk_node(_root, "SeedOrb", _pv_orb, Vector2.ZERO))
	_add_glow(_orb, _pv_orb, _oval(146, 352, 26, 26, 14), orb_c, 0.85, 0.0)
	_add(_orb, _pv_orb, PackedVector2Array([Vector2(146, 334), Vector2(162, 352), Vector2(146, 370), Vector2(130, 352)]), palette["bar_hi"], 3.2, true, "SeedGem")

	# Long layered robe.
	_robe = _reg(_mk_node(_root, "Cloak", _pv_robe, Vector2.ZERO))
	_add(_robe, _pv_robe, PackedVector2Array([
		Vector2(256, 218), Vector2(300, 232), Vector2(324, 284), Vector2(336, 358), Vector2(344, 430),
		Vector2(310, 452), Vector2(276, 438), Vector2(256, 456), Vector2(236, 438), Vector2(202, 452),
		Vector2(168, 430), Vector2(176, 358), Vector2(188, 284), Vector2(212, 232),
	]), cloth, 4.8, true, "RobeMain")
	_add(_robe, _pv_robe, PackedVector2Array([Vector2(256, 238), Vector2(290, 254), Vector2(304, 318), Vector2(296, 388), Vector2(256, 420), Vector2(216, 388), Vector2(208, 318), Vector2(222, 254)]), cloth_d, 0.0, true, "RobeInset")
	_add(_robe, _pv_robe, PackedVector2Array([Vector2(256, 250), Vector2(268, 300), Vector2(256, 372), Vector2(244, 300)]), trim.darkened(0.15), 0.0, false, "RobeSigil")
	_add(_robe, _pv_robe, PackedVector2Array([Vector2(186, 320), Vector2(206, 312), Vector2(214, 430), Vector2(186, 442), Vector2(172, 394)]), cloth_l.darkened(0.12), 0.0, true, "FoldL")
	_add(_robe, _pv_robe, PackedVector2Array([Vector2(326, 320), Vector2(306, 312), Vector2(298, 430), Vector2(326, 442), Vector2(340, 394)]), cloth_l.darkened(0.12), 0.0, true, "FoldR")
	# Thorny vines curling up the robe.
	_add(_robe, _pv_robe, PackedVector2Array([Vector2(196, 436), Vector2(188, 396), Vector2(218, 374), Vector2(206, 344), Vector2(226, 356), Vector2(214, 386), Vector2(204, 408), Vector2(208, 438)]), olive, 3.2, true, "VineL")
	_add(_robe, _pv_robe, PackedVector2Array([Vector2(316, 436), Vector2(324, 396), Vector2(294, 374), Vector2(306, 344), Vector2(286, 356), Vector2(298, 386), Vector2(308, 408), Vector2(304, 438)]), olive, 3.2, true, "VineR")
	# Tattered hem tendrils (animated separately).
	_hem = _reg(_mk_node(_robe, "Hem", _pv_hem, _pv_robe))
	_add(_hem, _pv_hem, PackedVector2Array([Vector2(174, 430), Vector2(198, 446), Vector2(186, 488), Vector2(164, 466)]), cloth_d, 3.6, true, "HemA")
	_add(_hem, _pv_hem, PackedVector2Array([Vector2(222, 444), Vector2(250, 452), Vector2(240, 496), Vector2(212, 474)]), cloth_d, 3.6, true, "HemB")
	_add(_hem, _pv_hem, PackedVector2Array([Vector2(270, 448), Vector2(300, 446), Vector2(304, 490), Vector2(278, 488)]), cloth_d, 3.6, true, "HemC")
	_add(_hem, _pv_hem, PackedVector2Array([Vector2(320, 436), Vector2(342, 428), Vector2(352, 468), Vector2(328, 482)]), cloth_d, 3.6, true, "HemD")

	# Hood + eyes + mask.
	_hood = _reg(_mk_node(_root, "Hood", _pv_hood, Vector2.ZERO))
	_add(_hood, _pv_hood, PackedVector2Array([
		Vector2(256, 104), Vector2(300, 128), Vector2(322, 186), Vector2(320, 252), Vector2(296, 280),
		Vector2(256, 288), Vector2(216, 280), Vector2(192, 252), Vector2(190, 186), Vector2(212, 128),
	]), cloth, 4.8, true, "HoodOuter")
	_add(_hood, _pv_hood, PackedVector2Array([Vector2(256, 150), Vector2(292, 174), Vector2(296, 232), Vector2(280, 264), Vector2(256, 272), Vector2(232, 264), Vector2(216, 232), Vector2(220, 174)]), palette["outline"].lerp(cloth_d, 0.35), 0.0, false, "HoodVoid")
	_add(_hood, _pv_hood, PackedVector2Array([Vector2(256, 104), Vector2(272, 144), Vector2(256, 160), Vector2(240, 144)]), cloth_l.darkened(0.15), 3.0, true, "HoodCrest")
	_eyes = _reg(_mk_node(_hood, "Eyes", Vector2(256, 212), _pv_hood))
	_add_eyes(_eyes, Vector2(256, 212), [[Vector2(236, 212), 10.0, 8.0, 0.0], [Vector2(276, 212), 10.0, 8.0, 0.0]])
	_mask = _reg(_mk_node(_hood, "Mask", Vector2(256, 224), _pv_hood))
	if _is_oracle:
		_add(_mask, Vector2(256, 224), PackedVector2Array([Vector2(256, 190), Vector2(290, 222), Vector2(278, 266), Vector2(256, 282), Vector2(234, 266), Vector2(222, 222)]), trim, 4.0, true, "OracleMask")
		_add(_mask, Vector2(256, 224), PackedVector2Array([Vector2(256, 206), Vector2(272, 224), Vector2(256, 242), Vector2(240, 224)]), trim.lightened(0.4), 0.0, false, "MaskDiamond")
		_add_glow(_mask, Vector2(256, 224), _oval(256, 224, 9, 9, 10), orb_c, 0.95, 0.2)
	else:
		_add(_mask, Vector2(256, 224), PackedVector2Array([Vector2(236, 238), Vector2(256, 250), Vector2(276, 238), Vector2(256, 270)]), palette["bar_dark"], 3.2, true, "ScarfPin")

	# Right arm sleeve (in front of the staff shaft, behind the orb).
	_add(_arm_r, _pv_arm_r, PackedVector2Array([Vector2(334, 284), Vector2(302, 290), Vector2(298, 328), Vector2(332, 358), Vector2(362, 348), Vector2(366, 320)]), cloth, 4.2, true, "SleeveR")
	_add(_arm_r, _pv_arm_r, PackedVector2Array([Vector2(358, 344), Vector2(334, 352), Vector2(340, 376), Vector2(364, 370)]), palette["bone"], 3.2, true, "HandR")

	# Orbiting rune orbs (oracle).
	for k in 3:
		var pv := Vector2(256.0 + cos(TAU * float(k) / 3.0) * 120.0, 150.0 + sin(TAU * float(k) / 3.0) * 70.0)
		var ob := _reg(_mk_node(_root, "OracleOrb%d" % k, pv, Vector2.ZERO))
		_add_glow(ob, pv, _oval(pv.x, pv.y, 19, 19, 12), orb_c, 0.85, 0.0)
		_add(ob, pv, PackedVector2Array([pv + Vector2(0, -11), pv + Vector2(10, 0), pv + Vector2(0, 11), pv + Vector2(-10, 0)]), orb_c.lightened(0.4), 2.6, true, "Orb")
		_orbs.append({"node": ob, "base": pv, "angle": TAU * float(k) / 3.0})


func _animate() -> void:
	var t := _t
	var sp := _speed
	var mv := _moving
	var breath: float = sin(t * 2.2)
	var sway: float = sin(t * 1.6 + 0.4)
	_robe.scale = Vector2(1.0 + 0.012 * breath, 1.0 - 0.014 * breath)
	_robe.position = _base_pos[_robe] + Vector2(0.0, 2.0 * breath + 4.0 * _windup - 3.0 * _lunge)
	_robe.rotation = deg_to_rad(1.6 * sway + 2.4 * mv * sin(t * 7.0 * sp) - 5.0 * _windup + 7.0 * _lunge - 3.0 * _hit)
	_hood.position = _base_pos[_hood] + Vector2(0.0, -2.0 * breath - 2.0 * _windup)
	_hood.rotation = deg_to_rad(2.0 * sway + 2.0 * mv * sin(t * 7.4 * sp) - 6.0 * _windup + 5.0 * _lunge)
	_hem.rotation = deg_to_rad(2.6 * sin(t * 2.4 + 1.1) + 4.0 * mv * sin(t * 8.0 * sp))
	_hem.scale = Vector2(1.0 + 0.03 * sin(t * 2.4), 1.0)
	_eyes.scale = Vector2(1.0 + 0.2 * _windup, 1.0 - (0.5 * _hit * (0.5 + 0.5 * sin(t * 40.0))))
	_staff.position = _base_pos[_staff] + Vector2(0.0, -2.0 * breath - 12.0 * _windup + 4.0 * _lunge)
	_staff.rotation = deg_to_rad(2.2 * sin(t * 1.8) - 16.0 * _windup + 14.0 * _lunge + 3.0 * _hit)
	_staff_orb.scale = Vector2.ONE * (1.0 + 0.08 * sin(t * 4.6) + 0.35 * _windup)
	_orb.position = _base_pos[_orb] + Vector2(4.0 * sin(t * 2.7), -6.0 + 5.0 * sin(t * 3.1 + 0.8) - 10.0 * _windup)
	_orb.rotation = deg_to_rad(12.0 * sin(t * 2.2) + 20.0 * _windup)
	_orb.scale = Vector2.ONE * (1.0 + 0.07 * sin(t * 5.0) + 0.25 * _windup)
	_arm_l.rotation = deg_to_rad(3.0 * breath + 2.0 * mv * sin(t * 7.0 * sp) - 10.0 * _windup)
	_arm_r.rotation = deg_to_rad(-3.0 * breath - 2.0 * mv * sin(t * 7.0 * sp) - 6.0 * _windup)
	if _is_oracle:
		_halo.rotation = deg_to_rad(t * 14.0)
		_halo.scale = Vector2.ONE * (1.0 + 0.03 * sin(t * 3.0) + 0.06 * _windup)
		for o in _orbs:
			var a: float = float(o.angle) + t * (0.9 + 0.8 * _windup)
			var ob: Node2D = o.node
			var base_c: Vector2 = o.base - Vector2(256, 150)
			ob.position = Vector2(256.0 + cos(a) * 124.0, 150.0 + sin(a) * 72.0 - 4.0 * sin(t * 2.4 + float(o.angle)) - 8.0 * _windup)
			ob.rotation = a * 0.5
			ob.scale = Vector2.ONE * (1.0 + 0.08 * sin(t * 4.0 + float(o.angle)) + 0.18 * _windup)
