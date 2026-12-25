extends EnemyRig2DBase
## STONEBRUTE / BOG TYRANT ??hulking stone golem rig: boulder torso with an enchanted amber
## core, massive floating pauldrons, pillar forearms with knuckle fists, short stone legs,
## sunken horned head and back spires. Variant "tyrant" (bog_tyrant) adds a tall totem crown
## and extra pillar spires.

var _torso: Node2D
var _core: Node2D
var _head: Node2D
var _eyes: Node2D
var _shoulder_l: Node2D
var _shoulder_r: Node2D
var _arm_l: Node2D
var _arm_r: Node2D
var _leg_l: Node2D
var _leg_r: Node2D
var _spires: Node2D
var _crown: Node2D
var _pv_torso := Vector2(256, 300)
var _pv_core := Vector2(256, 312)
var _pv_head := Vector2(256, 192)
var _pv_sh_l := Vector2(122, 238)
var _pv_sh_r := Vector2(390, 238)
var _pv_arm_l := Vector2(126, 336)
var _pv_arm_r := Vector2(386, 336)
var _pv_leg_l := Vector2(204, 438)
var _pv_leg_r := Vector2(308, 438)
var _pv_spires := Vector2(256, 250)
var _pv_crown := Vector2(256, 150)
var _is_tyrant: bool = false


func _build_rig() -> void:
	rig_kind = "brute"
	_is_tyrant = variant == "tyrant"
	if _is_tyrant:
		_build_ground_shadow(184.0, 494.0)
	else:
		_build_ground_shadow(112.0, 489.0, 0.32)
	var rock: Color = palette["metal_mid"]
	var rock_d: Color = palette["metal_dark"]
	var rock_l: Color = palette["metal_light"]
	var rune: Color = palette["bar"]
	var gold: Color = palette["trim"]
	var core_c: Color = palette["accent"]

	# Back spires behind everything.
	_spires = _reg(_mk_node(_root, "BackSpires", _pv_spires, Vector2.ZERO))
	_add(_spires, _pv_spires, PackedVector2Array([Vector2(180, 262), Vector2(120, 176), Vector2(160, 130), Vector2(208, 214), Vector2(222, 270)]), rock_d, 4.4, true, "SpireL")
	_add(_spires, _pv_spires, PackedVector2Array([Vector2(332, 262), Vector2(392, 176), Vector2(352, 130), Vector2(304, 214), Vector2(290, 270)]), rock_d, 4.4, true, "SpireR")
	_add(_spires, _pv_spires, PackedVector2Array([Vector2(236, 226), Vector2(256, 56 if _is_tyrant else 94), Vector2(276, 226)]), palette["base_light"], 4.4, true, "SpireBack")
	if _is_tyrant:
		_add(_spires, _pv_spires, PackedVector2Array([Vector2(150, 250), Vector2(70, 150), Vector2(112, 96), Vector2(170, 190)]), rock_d.darkened(0.1), 4.4, true, "TotemL")
		_add(_spires, _pv_spires, PackedVector2Array([Vector2(362, 250), Vector2(442, 150), Vector2(400, 96), Vector2(342, 190)]), rock_d.darkened(0.1), 4.4, true, "TotemR")

	# Short pillar legs.
	_leg_l = _reg(_mk_node(_root, "LegL", _pv_leg_l, Vector2.ZERO))
	_add(_leg_l, _pv_leg_l, PackedVector2Array([Vector2(166, 432), Vector2(242, 432), Vector2(246, 486), Vector2(160, 490), Vector2(150, 464)]), rock_d, 4.6, true, "LegLStone")
	_plate(_leg_l, _pv_leg_l, PackedVector2Array([Vector2(172, 448), Vector2(236, 446), Vector2(238, 474), Vector2(168, 478)]), rock, rock_l, "LegLPlate")
	_leg_r = _reg(_mk_node(_root, "LegR", _pv_leg_r, Vector2.ZERO))
	_add(_leg_r, _pv_leg_r, PackedVector2Array([Vector2(346, 432), Vector2(270, 432), Vector2(266, 486), Vector2(352, 490), Vector2(362, 464)]), rock_d, 4.6, true, "LegRStone")
	_add(_leg_r, _pv_leg_r, PackedVector2Array([Vector2(340, 448), Vector2(276, 446), Vector2(274, 474), Vector2(344, 478)]), rock, 0.0, true, "LegRPlate")

	# Boulder torso.
	_torso = _reg(_mk_node(_root, "Torso", _pv_torso, Vector2.ZERO))
	_add(_torso, _pv_torso, PackedVector2Array([
		Vector2(256, 188), Vector2(320, 198), Vector2(366, 244), Vector2(374, 316), Vector2(352, 380),
		Vector2(310, 428), Vector2(256, 440), Vector2(202, 428), Vector2(160, 380), Vector2(138, 316),
		Vector2(146, 244), Vector2(192, 198),
	]), rock, 5.0, true, "ChestStone")
	_add(_torso, _pv_torso, PackedVector2Array([
		Vector2(256, 222), Vector2(304, 236), Vector2(320, 292), Vector2(302, 350), Vector2(256, 384),
		Vector2(210, 350), Vector2(192, 292), Vector2(208, 236),
	]), rock_d, 0.0, true, "ChestInset")
	_add(_torso, _pv_torso, PackedVector2Array([Vector2(178, 250), Vector2(226, 214), Vector2(238, 236), Vector2(190, 282)]), rock_l, 0.0, false, "ChestFacetL")
	_add(_torso, _pv_torso, PackedVector2Array([Vector2(334, 250), Vector2(286, 214), Vector2(274, 236), Vector2(322, 282)]), rock_l, 0.0, false, "ChestFacetR")
	_add(_torso, _pv_torso, PackedVector2Array([Vector2(196, 344), Vector2(256, 360), Vector2(316, 344), Vector2(300, 384), Vector2(256, 404), Vector2(212, 384)]), rock_d.darkened(0.12), 0.0, false, "BellyShadow")
	# Rune inlay lines on the chest.
	_add(_torso, _pv_torso, PackedVector2Array([Vector2(160, 300), Vector2(182, 286), Vector2(196, 320), Vector2(180, 340)]), rune.darkened(0.25), 0.0, false, "RuneL")
	_add(_torso, _pv_torso, PackedVector2Array([Vector2(352, 300), Vector2(330, 286), Vector2(316, 320), Vector2(332, 340)]), rune.darkened(0.25), 0.0, false, "RuneR")
	# Enchanted core.
	_core = _reg(_mk_node(_torso, "Core", _pv_core, _pv_torso))
	_add_glow(_core, _pv_core, _oval(256, 312, 42, 46, 20), core_c, 0.85, 0.0)
	_add(_core, _pv_core, PackedVector2Array([Vector2(256, 276), Vector2(284, 312), Vector2(256, 348), Vector2(228, 312)]), core_c, 4.0, true, "CoreGem")
	_add(_core, _pv_core, PackedVector2Array([Vector2(256, 290), Vector2(272, 312), Vector2(256, 334), Vector2(240, 312)]), core_c.lightened(0.5), 0.0, false, "CoreInner")

	# Sunken head.
	_head = _reg(_mk_node(_root, "Head", _pv_head, Vector2.ZERO))
	_add(_head, _pv_head, PackedVector2Array([Vector2(206, 176), Vector2(224, 138), Vector2(256, 128), Vector2(288, 138), Vector2(306, 176), Vector2(300, 220), Vector2(256, 236), Vector2(212, 220)]), rock_d, 4.6, true, "Skull")
	_add(_head, _pv_head, PackedVector2Array([Vector2(214, 196), Vector2(256, 208), Vector2(298, 196), Vector2(286, 222), Vector2(256, 232), Vector2(226, 222)]), rock, 0.0, false, "JawPlate")
	# curled ram horns
	_add(_head, _pv_head, PackedVector2Array([Vector2(212, 158), Vector2(170, 142), Vector2(142, 110), Vector2(158, 96), Vector2(190, 122), Vector2(226, 142)]), palette["bone"], 4.2, true, "HornL")
	_add(_head, _pv_head, PackedVector2Array([Vector2(300, 158), Vector2(342, 142), Vector2(370, 110), Vector2(354, 96), Vector2(322, 122), Vector2(286, 142)]), palette["bone"], 4.2, true, "HornR")
	_eyes = _reg(_mk_node(_head, "Eyes", Vector2(256, 184), _pv_head))
	_add_eyes(_eyes, Vector2(256, 184), [[Vector2(236, 184), 9.0, 7.0, 0.0], [Vector2(276, 184), 9.0, 7.0, 0.0]])
	# Crest / crown (bigger for the Bog Tyrant).
	_crown = _reg(_mk_node(_root, "Crown", _pv_crown, Vector2.ZERO))
	if _is_tyrant:
		_add(_crown, _pv_crown, PackedVector2Array([Vector2(206, 150), Vector2(196, 76), Vector2(226, 112), Vector2(236, 44), Vector2(256, 96), Vector2(276, 44), Vector2(286, 112), Vector2(316, 76), Vector2(306, 150)]), gold, 4.4, true, "CrownGold")
		_add_glow(_crown, _pv_crown, _oval(256, 118, 20, 20, 14), core_c, 0.8, 0.0)
		_add(_crown, _pv_crown, PackedVector2Array([Vector2(256, 100), Vector2(272, 118), Vector2(256, 136), Vector2(240, 118)]), core_c.lightened(0.3), 2.8, true, "CrownGem")
	else:
		_add(_crown, _pv_crown, PackedVector2Array([Vector2(226, 148), Vector2(236, 112), Vector2(256, 100), Vector2(276, 112), Vector2(286, 148), Vector2(256, 158)]), rock_l, 3.8, true, "Crest")

	# Floating boulder pauldrons.
	_shoulder_l = _reg(_mk_node(_root, "ShoulderL", _pv_sh_l, Vector2.ZERO))
	_add(_shoulder_l, _pv_sh_l, PackedVector2Array([Vector2(186, 208), Vector2(132, 184), Vector2(70, 204), Vector2(46, 258), Vector2(66, 316), Vector2(122, 334), Vector2(176, 308), Vector2(194, 256)]), rock, 4.8, true, "PauldronL")
	_add(_shoulder_l, _pv_sh_l, PackedVector2Array([Vector2(160, 214), Vector2(112, 202), Vector2(72, 226), Vector2(84, 262), Vector2(132, 270), Vector2(170, 246)]), rock_d, 0.0, true, "PauldronLInset")
	_add(_shoulder_l, _pv_sh_l, PackedVector2Array([Vector2(64, 250), Vector2(48, 226), Vector2(72, 204), Vector2(82, 232)]), rock_l, 3.0, true, "PauldronLFel")
	_add(_shoulder_l, _pv_sh_l, _oval(104, 256, 12, 12, 10), (gold if _is_tyrant else rune.darkened(0.15)), 3.0, true, "PauldronLStud")
	_shoulder_r = _reg(_mk_node(_root, "ShoulderR", _pv_sh_r, Vector2.ZERO))
	_add(_shoulder_r, _pv_sh_r, PackedVector2Array([Vector2(326, 208), Vector2(380, 184), Vector2(442, 204), Vector2(466, 258), Vector2(446, 316), Vector2(390, 334), Vector2(336, 308), Vector2(318, 256)]), rock, 4.8, true, "PauldronR")
	_add(_shoulder_r, _pv_sh_r, PackedVector2Array([Vector2(352, 214), Vector2(400, 202), Vector2(440, 226), Vector2(428, 262), Vector2(380, 270), Vector2(342, 246)]), rock_d, 0.0, true, "PauldronRInset")
	_add(_shoulder_r, _pv_sh_r, PackedVector2Array([Vector2(448, 250), Vector2(464, 226), Vector2(440, 204), Vector2(430, 232)]), rock_l, 3.0, true, "PauldronRFel")
	_add(_shoulder_r, _pv_sh_r, _oval(408, 256, 12, 12, 10), (gold if _is_tyrant else rune.darkened(0.15)), 3.0, true, "PauldronRStud")

	# Lift Brute's forearm artwork above the bevels without moving its animation pivots.
	var arm_l_origin := _pv_arm_l + (Vector2.ZERO if _is_tyrant else Vector2(-10, 38))
	var arm_r_origin := _pv_arm_r + (Vector2.ZERO if _is_tyrant else Vector2(10, 38))
	_arm_l = _reg(_mk_node(_root, "ArmL", _pv_arm_l, Vector2.ZERO))
	_add(_arm_l, arm_l_origin, PackedVector2Array([Vector2(100, 326), Vector2(162, 318), Vector2(176, 372), Vector2(168, 424), Vector2(104, 434), Vector2(62, 398), Vector2(68, 350)]), rock_d, 4.8, true, "ForearmL")
	_add(_arm_l, arm_l_origin, PackedVector2Array([Vector2(60, 408), Vector2(96, 392), Vector2(142, 400), Vector2(152, 446), Vector2(128, 486), Vector2(72, 482), Vector2(46, 448)]), rock, 4.8, true, "FistL")
	_add(_arm_l, arm_l_origin, PackedVector2Array([Vector2(64, 440), Vector2(92, 428), Vector2(118, 442), Vector2(102, 470), Vector2(70, 468)]), rock_l, 0.0, false, "FistLHi")
	_add(_arm_l, arm_l_origin, PackedVector2Array([Vector2(136, 434), Vector2(160, 430), Vector2(164, 448), Vector2(140, 456)]), rune.darkened(0.2), 0.0, false, "FistLRune")
	_arm_r = _reg(_mk_node(_root, "ArmR", _pv_arm_r, Vector2.ZERO))
	_add(_arm_r, arm_r_origin, PackedVector2Array([Vector2(412, 326), Vector2(350, 318), Vector2(336, 372), Vector2(344, 424), Vector2(408, 434), Vector2(450, 398), Vector2(444, 350)]), rock_d, 4.8, true, "ForearmR")
	_add(_arm_r, arm_r_origin, PackedVector2Array([Vector2(452, 408), Vector2(416, 392), Vector2(370, 400), Vector2(360, 446), Vector2(384, 486), Vector2(440, 482), Vector2(466, 448)]), rock, 4.8, true, "FistR")
	_add(_arm_r, arm_r_origin, PackedVector2Array([Vector2(448, 440), Vector2(420, 428), Vector2(394, 442), Vector2(410, 470), Vector2(442, 468)]), rock_l, 0.0, false, "FistRHi")
	_add(_arm_r, arm_r_origin, PackedVector2Array([Vector2(376, 434), Vector2(352, 430), Vector2(348, 448), Vector2(372, 456)]), rune.darkened(0.2), 0.0, false, "FistRRune")


func _animate() -> void:
	var t := _t
	var sp := _speed
	var mv := _moving
	var breath: float = sin(t * 2.0)
	var stomp: float = sin(t * 5.2 * sp)
	_torso.scale = Vector2(1.0 - 0.010 * breath + 0.02 * _windup, 1.0 + 0.022 * breath - 0.035 * _windup + 0.035 * _lunge)
	_torso.position = _base_pos[_torso] + Vector2(0.0, -2.0 * breath)
	_torso.rotation = deg_to_rad(1.2 * mv * stomp - 4.0 * _windup + 6.0 * _lunge - 3.0 * _hit)
	_core.scale = Vector2.ONE * (1.0 + 0.06 * sin(t * 4.4) + 0.26 * _windup + 0.12 * _hit)
	_head.position = _base_pos[_head] + Vector2(0.0, 2.0 * breath + 4.0 * _windup - 2.0 * _lunge)
	_head.rotation = deg_to_rad(1.5 * breath - 6.0 * _windup + 7.0 * _lunge)
	_crown.position = _head.position + (_base_pos[_crown] - _base_pos[_head])
	_crown.rotation = _head.rotation
	_shoulder_l.position = _base_pos[_shoulder_l] + Vector2(0.0, -3.0 * breath - 8.0 * _windup + 4.0 * _lunge)
	_shoulder_r.position = _base_pos[_shoulder_r] + Vector2(0.0, -3.0 * breath - 8.0 * _windup + 4.0 * _lunge)
	_shoulder_l.rotation = deg_to_rad(-2.0 * breath - 10.0 * _windup + 8.0 * _lunge)
	_shoulder_r.rotation = deg_to_rad(2.0 * breath + 10.0 * _windup - 8.0 * _lunge)
	_arm_l.rotation = deg_to_rad(2.0 * breath - 6.0 * mv * stomp - 26.0 * _windup + 44.0 * _lunge)
	_arm_r.rotation = deg_to_rad(-2.0 * breath + 6.0 * mv * stomp + 26.0 * _windup - 44.0 * _lunge)
	_arm_l.position = _base_pos[_arm_l] + Vector2(0.0, -5.0 * _windup + 6.0 * _lunge)
	_arm_r.position = _base_pos[_arm_r] + Vector2(0.0, -5.0 * _windup + 6.0 * _lunge)
	_leg_l.rotation = deg_to_rad(4.0 * mv * stomp)
	_leg_r.rotation = deg_to_rad(-4.0 * mv * stomp)
	_spires.rotation = deg_to_rad(1.5 * breath + 3.0 * _hit - 2.0 * _windup)
	_spires.position = _base_pos[_spires] + Vector2(3.0 * _hit * sin(t * 31.0), 0.0)
	var ey: float = 1.0 - 0.55 * _hit * (0.5 + 0.5 * sin(t * 42.0))
	_eyes.scale = Vector2(1.0 + 0.25 * _windup, ey)
