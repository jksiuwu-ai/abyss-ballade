extends EnemyRig2DBase
## SKITTER — low six-legged beetle/spider rig: plated abdomen carapace with spine ridge,
## armoured thorax head with four glowing eyes and snapping mandibles, six jointed legs
## with alternating-tripod scuttle gait. Magenta palette.

var _carapace: Node2D
var _thorax: Node2D
var _mand_l: Node2D
var _mand_r: Node2D
var _spines: Node2D
var _eyes: Node2D
var _legs: Array = []   # [{node, base_rot, side, idx}]
var _pv_car := Vector2(256, 292)
var _pv_thorax := Vector2(256, 388)
var _pv_mand_l := Vector2(226, 432)
var _pv_mand_r := Vector2(286, 432)
var _leg_defs := [
	# side, attach pivot, base rotation deg, tier scale, phase offset
	[-1.0, Vector2(170, 318), -28.0, 1.0, 0.0],
	[-1.0, Vector2(156, 356), 2.0, 1.08, 2.1],
	[-1.0, Vector2(172, 394), 30.0, 1.0, 4.2],
	[1.0, Vector2(342, 318), 28.0, 1.0, 2.1],
	[1.0, Vector2(356, 356), -2.0, 1.08, 0.0],
	[1.0, Vector2(340, 394), -30.0, 1.0, 4.2],
]


func _build_rig() -> void:
	rig_kind = "skitter"
	_build_ground_shadow(168.0, 494.0)
	var hide: Color = palette["body"]
	var hide_d: Color = palette["body_dark"]
	var hide_l: Color = palette["body_light"]
	var plate: Color = palette["base_dark"].lerp(hide_d, 0.4)
	var plate_hi: Color = palette["base_light"].lerp(hide_l, 0.3)

	# Six jointed legs (behind body).
	for i in _leg_defs.size():
		var d: Array = _leg_defs[i]
		var side: float = float(d[0])
		var pv: Vector2 = d[1]
		var node: Node2D = _reg(_mk_node(_root, "Leg%s%d" % ["L" if side < 0.0 else "R", i if side < 0.0 else i - 3], pv, Vector2.ZERO))
		node.rotation = deg_to_rad(float(d[2]))
		_base_rot[node] = node.rotation
		var sc: float = float(d[3])
		# upper segment
		_add(node, pv, _loc(pv, [Vector2(-10, -13), Vector2(8, -16), Vector2(96 * side * sc, -44 * sc - 10), Vector2(108 * side * sc, -24 * sc), Vector2(20, 14)]), hide_d, 4.0, true, "Upper")
		# knee joint + lower segment + claw tip
		_add(node, pv, _loc(pv, [Vector2(86 * side * sc, -48 * sc - 8), Vector2(118 * side * sc, -44 * sc), Vector2(166 * side * sc, 14 * sc), Vector2(176 * side * sc, 34 * sc), Vector2(150 * side * sc, 24 * sc), Vector2(108 * side * sc, -12 * sc)]), hide, 4.0, true, "Lower")
		_add(node, pv, _loc(pv, [Vector2(144 * side * sc, 8 * sc), Vector2(184 * side * sc, 34 * sc), Vector2(152 * side * sc, 30 * sc)]), plate_hi, 3.4, true, "Claw")
		_add(node, pv, _loc(pv, _oval(100 * side * sc, -38 * sc, 14, 14, 10)), plate, 3.0, true, "Knee")
		_legs.append({"node": node, "base_rot": node.rotation, "side": side, "phase": float(d[4])})

	# Spine ridge on top of the carapace.
	_spines = _reg(_mk_node(_root, "SpineRidge", _pv_car, Vector2.ZERO))
	_add(_spines, _pv_car, PackedVector2Array([Vector2(204, 240), Vector2(170, 150), Vector2(226, 222)]), hide_l, 4.2, true, "SpineL")
	_add(_spines, _pv_car, PackedVector2Array([Vector2(240, 224), Vector2(256, 106), Vector2(274, 224)]), plate_hi, 4.4, true, "SpineC")
	_add(_spines, _pv_car, PackedVector2Array([Vector2(288, 222), Vector2(344, 150), Vector2(310, 240)]), hide_l, 4.2, true, "SpineR")

	# Plated abdomen carapace.
	_carapace = _reg(_mk_node(_root, "Carapace", _pv_car, Vector2.ZERO))
	_add(_carapace, _pv_car, PackedVector2Array([
		Vector2(256, 200), Vector2(316, 212), Vector2(360, 256), Vector2(372, 316),
		Vector2(352, 370), Vector2(304, 398), Vector2(256, 404), Vector2(208, 398),
		Vector2(160, 370), Vector2(140, 316), Vector2(152, 256), Vector2(196, 212),
	]), plate, 4.8, true, "Shell")
	_add(_carapace, _pv_car, PackedVector2Array([
		Vector2(256, 226), Vector2(300, 242), Vector2(322, 290), Vector2(304, 342),
		Vector2(256, 366), Vector2(208, 342), Vector2(190, 290), Vector2(212, 242),
	]), hide, 0.0, true, "ShellInner")
	_add(_carapace, _pv_car, PackedVector2Array([Vector2(256, 258), Vector2(282, 288), Vector2(268, 322), Vector2(256, 336), Vector2(244, 322), Vector2(230, 288)]), plate_hi, 0.0, false, "ShellSigil")
	_add(_carapace, _pv_car, _oval(204, 300, 20, 26, 12), plate_hi.darkened(0.15), 3.0, true, "PlateL")
	_add(_carapace, _pv_car, _oval(308, 300, 20, 26, 12), plate_hi.darkened(0.15), 3.0, true, "PlateR")
	_add(_carapace, _pv_car, PackedVector2Array([Vector2(168, 344), Vector2(196, 352), Vector2(184, 386), Vector2(158, 366)]), hide_l, 3.2, true, "FlankL")
	_add(_carapace, _pv_car, PackedVector2Array([Vector2(344, 344), Vector2(316, 352), Vector2(328, 386), Vector2(354, 366)]), hide_l, 3.2, true, "FlankR")

	# Thorax + head.
	_thorax = _reg(_mk_node(_root, "Head", _pv_thorax, Vector2.ZERO))
	_add(_thorax, _pv_thorax, PackedVector2Array([
		Vector2(256, 350), Vector2(306, 362), Vector2(330, 398), Vector2(316, 434),
		Vector2(278, 452), Vector2(256, 454), Vector2(234, 452), Vector2(196, 434),
		Vector2(182, 398), Vector2(206, 362),
	]), hide, 4.6, true, "ThoraxPlate")
	_add(_thorax, _pv_thorax, PackedVector2Array([Vector2(222, 376), Vector2(256, 362), Vector2(290, 376), Vector2(282, 408), Vector2(256, 422), Vector2(230, 408)]), plate_hi, 0.0, false, "Brow")
	_eyes = _reg(_mk_node(_thorax, "Eyes", Vector2(256, 368), _pv_thorax))
	_add_eyes(_eyes, Vector2(256, 368), [
		[Vector2(222, 398), 9.0, 10.0, 0.0], [Vector2(290, 398), 9.0, 10.0, 0.0],
		[Vector2(238, 372), 6.0, 7.0, 0.0], [Vector2(274, 372), 6.0, 7.0, 0.0],
	])
	# Mandibles.
	_mand_l = _reg(_mk_node(_root, "MandibleL", _pv_mand_l, Vector2.ZERO))
	_add(_mand_l, _pv_mand_l, _loc(_pv_mand_l, [Vector2(-18, -10), Vector2(18, -12), Vector2(34, 16), Vector2(14, 44), Vector2(-8, 26), Vector2(-20, 10)]), hide_d, 4.0, true, "MandL")
	_add(_mand_l, _pv_mand_l, _loc(_pv_mand_l, [Vector2(10, 16), Vector2(28, 20), Vector2(18, 44)]), plate_hi, 3.0, true, "FangL")
	_mand_r = _reg(_mk_node(_root, "MandibleR", _pv_mand_r, Vector2.ZERO))
	_add(_mand_r, _pv_mand_r, _loc(_pv_mand_r, [Vector2(18, -10), Vector2(-18, -12), Vector2(-34, 16), Vector2(-14, 44), Vector2(8, 26), Vector2(20, 10)]), hide_d, 4.0, true, "MandR")
	_add(_mand_r, _pv_mand_r, _loc(_pv_mand_r, [Vector2(-10, 16), Vector2(-28, 20), Vector2(-18, 44)]), plate_hi, 3.0, true, "FangR")


func _animate() -> void:
	var t := _t
	var sp := _speed
	var mv := _moving
	var breath: float = sin(t * 3.4)
	var gait: float = 13.0 * sp
	for leg in _legs:
		var node: Node2D = leg.node
		var side: float = float(leg.side)
		var ph: float = float(leg.phase)
		var swing: float = sin(t * gait + ph) * (14.0 * mv + 2.0)
		var idle: float = sin(t * 2.1 + ph * 0.7) * 1.8
		# Legs kick outward with the side sign so the gait reads like a scuttle.
		node.rotation = float(leg.base_rot) + deg_to_rad((swing * side + idle))
	_carapace.position = _base_pos[_carapace] + Vector2(0.0, -3.0 * breath * 0.4 - 2.0 * _lunge + 3.0 * _windup)
	_carapace.scale = Vector2(1.0 + 0.018 * breath - 0.05 * _windup + 0.03 * _lunge, 1.0 - 0.020 * breath + 0.05 * _windup - 0.03 * _hit)
	_carapace.rotation = deg_to_rad(2.0 * mv * sin(t * gait) - 7.0 * _windup + 8.0 * _lunge - 4.0 * _hit)
	_thorax.position = _base_pos[_thorax] + Vector2(0.0, 2.5 * breath * 0.5 + 3.0 * _windup - 2.0 * _lunge + 4.0 * _hit)
	_thorax.rotation = deg_to_rad(3.0 * mv * sin(t * gait + 0.6) - 10.0 * _windup + 14.0 * _lunge)
	_spines.rotation = deg_to_rad(-2.0 * breath - 5.0 * _windup + 4.0 * _lunge)
	_spines.position = _base_pos[_spines] + Vector2(0.0, -2.0 * _windup)
	_mand_l.rotation = deg_to_rad(6.0 * breath + 26.0 * _windup + 30.0 * _lunge)
	_mand_r.rotation = deg_to_rad(-6.0 * breath - 26.0 * _windup - 30.0 * _lunge)
	_eyes.scale = Vector2(1.0, 1.0 - 0.55 * _windup if _windup < 0.2 else 1.0 + 0.15 * _windup)
