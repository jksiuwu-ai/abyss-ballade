extends EnemyRig2DBase
## GRAVEMAW — final boss rig: colossal horned skull with a crystal crown, six glowing eyes,
## a cavernous hinged jaw with fang rows around a blazing maw core, six writhing tendrils
## and two skeletal foreclaws. Boss phases (set_phase 0..2) widen the resting jaw, grow the
## crown shards and intensify the core glow.

var _skull: Node2D
var _jaw: Node2D
var _maw: Node2D
var _eyes: Node2D
var _crown: Node2D
var _claw_l: Node2D
var _claw_r: Node2D
var _tendrils: Array = []
var _pv_skull := Vector2(256, 244)
var _pv_jaw := Vector2(256, 336)
var _pv_maw := Vector2(256, 372)
var _pv_eyes := Vector2(256, 250)
var _pv_crown := Vector2(256, 128)
var _pv_claw_l := Vector2(124, 412)
var _pv_claw_r := Vector2(388, 412)
var _tendril_defs := [
	["TendrilL0", Vector2(112, 318), -0.9], ["TendrilL1", Vector2(84, 250), -1.25], ["TendrilL2", Vector2(132, 392), -0.5],
	["TendrilR0", Vector2(400, 318), 0.9], ["TendrilR1", Vector2(428, 250), 1.25], ["TendrilR2", Vector2(380, 392), 0.5],
]


func _build_rig() -> void:
	rig_kind = "gravemaw"
	_build_ground_shadow(200.0, 494.0)
	var bone: Color = palette["bone"]
	var bone_d: Color = palette["bone_dark"]
	var hide: Color = palette["metal_mid"].lerp(palette["base_dark"], 0.45)
	var hide_d: Color = palette["metal_dark"].lerp(palette["base_dark"], 0.35)
	var crystal: Color = palette["base_light"].lerp(palette["trim"], 0.35)
	var core_c: Color = palette["accent"]
	var trim: Color = palette["trim"]

	# Back tendrils (behind the skull).
	for i in _tendril_defs.size():
		var nm: String = str(_tendril_defs[i][0])
		var pv: Vector2 = _tendril_defs[i][1]
		var dir: float = float(_tendril_defs[i][2])
		var node: Node2D = _reg(_mk_node(_root, nm, pv, Vector2.ZERO))
		var sgn: float = signf(dir)
		var ext: float = 1.0 if absf(dir) > 0.8 else 0.78
		_add(node, pv, _loc(pv, [
			Vector2(-20, 18), Vector2(20, 18),
			Vector2(sgn * 86 * ext + 36, -46 * dir * 0.2),
			Vector2(sgn * 132 * ext, -118 - 34.0 * (1.0 - ext)),
			Vector2(sgn * 96 * ext, -156 - 30.0 * (1.0 - ext)),
			Vector2(sgn * 52 * ext, -104),
			Vector2(sgn * 22 * ext, -22),
		]), hide_d, 4.8, true, "TendrilBody")
		_add(node, pv, _loc(pv, _oval(sgn * 112 * ext, -126 - 30.0 * (1.0 - ext), 15, 15, 10)), trim.darkened(0.15), 3.2, true, "TendrilKnob")
		_add(node, pv, _loc(pv, [Vector2(sgn * 30, -70), Vector2(sgn * 66 * ext, -92), Vector2(sgn * 40, -44)]), hide, 0.0, false, "TendrilHi")
		_tendrils.append({"node": node, "phase": float(i) * 0.8, "dir": dir, "sgn": sgn})

	# Skeletal foreclaws on the ground.
	_claw_l = _reg(_mk_node(_root, "ClawL", _pv_claw_l, Vector2.ZERO))
	_add(_claw_l, _pv_claw_l, PackedVector2Array([Vector2(102, 380), Vector2(156, 398), Vector2(176, 446), Vector2(142, 478), Vector2(76, 476), Vector2(48, 446), Vector2(64, 406)]), bone_d, 4.6, true, "ClawLPalm")
	for k in 3:
		var fx: float = 68.0 + float(k) * 38.0
		_add(_claw_l, _pv_claw_l, PackedVector2Array([Vector2(fx, 462), Vector2(fx + 26, 458), Vector2(fx + 14, 492), Vector2(fx - 8, 486)]), bone, 3.8, true, "ClawLFinger")
	_add(_claw_l, _pv_claw_l, PackedVector2Array([Vector2(64, 420), Vector2(96, 408), Vector2(110, 428), Vector2(78, 442)]), hide, 0.0, false, "ClawLPlate")
	_claw_r = _reg(_mk_node(_root, "ClawR", _pv_claw_r, Vector2.ZERO))
	_add(_claw_r, _pv_claw_r, PackedVector2Array([Vector2(410, 380), Vector2(356, 398), Vector2(336, 446), Vector2(370, 478), Vector2(436, 476), Vector2(464, 446), Vector2(448, 406)]), bone_d, 4.6, true, "ClawRPalm")
	for k in 3:
		var fx2: float = 334.0 + float(k) * 38.0
		_add(_claw_r, _pv_claw_r, PackedVector2Array([Vector2(fx2 + 26, 462), Vector2(fx2, 458), Vector2(fx2 + 12, 492), Vector2(fx2 + 34, 486)]), bone, 3.8, true, "ClawRFinger")
	_add(_claw_r, _pv_claw_r, PackedVector2Array([Vector2(448, 420), Vector2(416, 408), Vector2(402, 428), Vector2(434, 442)]), hide, 0.0, false, "ClawRPlate")

	# Blazing maw core inside the throat (behind jaw/teeth).
	_maw = _reg(_mk_node(_root, "MawCore", _pv_maw, Vector2.ZERO))
	_add_glow(_maw, _pv_maw, _oval(256, 372, 116, 84, 26), core_c, 0.95, 0.0)
	_add(_maw, _pv_maw, _oval(256, 372, 78, 56, 20), core_c.lightened(0.22), 4.0, true, "CoreOrb")
	_add(_maw, _pv_maw, _oval(256, 370, 44, 32, 16), core_c.lightened(0.6), 0.0, false, "CoreHi")

	# Colossal horned skull.
	_skull = _reg(_mk_node(_root, "Skull", _pv_skull, Vector2.ZERO))
	_add(_skull, _pv_skull, PackedVector2Array([
		Vector2(256, 104), Vector2(322, 116), Vector2(384, 156), Vector2(422, 226), Vector2(438, 300),
		Vector2(414, 330), Vector2(350, 344), Vector2(256, 348), Vector2(162, 344), Vector2(98, 330),
		Vector2(74, 300), Vector2(90, 226), Vector2(128, 156), Vector2(190, 116),
	]), hide, 5.4, true, "Cranium")
	_add(_skull, _pv_skull, PackedVector2Array([
		Vector2(256, 136), Vector2(312, 148), Vector2(364, 186), Vector2(388, 246), Vector2(380, 304),
		Vector2(330, 318), Vector2(256, 322), Vector2(182, 318), Vector2(132, 304), Vector2(124, 246),
		Vector2(148, 186), Vector2(200, 148),
	]), bone_d, 0.0, true, "BrowPlate")
	# Horns sweeping outward.
	_add(_skull, _pv_skull, PackedVector2Array([Vector2(148, 168), Vector2(86, 132), Vector2(30, 74), Vector2(48, 118), Vector2(96, 176), Vector2(132, 204)]), bone, 4.8, true, "HornL")
	_add(_skull, _pv_skull, PackedVector2Array([Vector2(364, 168), Vector2(426, 132), Vector2(482, 74), Vector2(464, 118), Vector2(416, 176), Vector2(380, 204)]), bone, 4.8, true, "HornR")
	_add(_skull, _pv_skull, PackedVector2Array([Vector2(74, 278), Vector2(36, 306), Vector2(54, 330), Vector2(90, 314)]), bone_d, 4.0, true, "CheekSpurL")
	_add(_skull, _pv_skull, PackedVector2Array([Vector2(438, 278), Vector2(476, 306), Vector2(458, 330), Vector2(422, 314)]), bone_d, 4.0, true, "CheekSpurR")
	# Brow ridges + crack marks.
	_add(_skull, _pv_skull, PackedVector2Array([Vector2(150, 236), Vector2(224, 210), Vector2(256, 222), Vector2(236, 246), Vector2(178, 262)]), hide_d, 3.6, true, "BrowL")
	_add(_skull, _pv_skull, PackedVector2Array([Vector2(362, 236), Vector2(288, 210), Vector2(256, 222), Vector2(276, 246), Vector2(334, 262)]), hide_d, 3.6, true, "BrowR")
	_add(_skull, _pv_skull, PackedVector2Array([Vector2(256, 228), Vector2(278, 272), Vector2(256, 318), Vector2(234, 272)]), hide_d, 0.0, false, "ForeheadRune")
	# Upper fang row.
	for k in 7:
		var tx: float = 158.0 + float(k) * 32.6
		var tl: float = 44.0 if k % 2 == 0 else 30.0
		_add(_skull, _pv_skull, PackedVector2Array([Vector2(tx - 13, 332), Vector2(tx + 13, 332), Vector2(tx + (4.0 if k < 3 else -4.0), 332 + tl)]), bone, 3.8, true, "UpperFang")
	# Six glowing eyes.
	_eyes = _reg(_mk_node(_skull, "Eyes", _pv_eyes, _pv_skull))
	_add_eyes(_eyes, _pv_eyes, [
		[Vector2(206, 252), 21.0, 15.0, 0.0], [Vector2(306, 252), 21.0, 15.0, 0.0],
		[Vector2(166, 222), 11.0, 8.0, 0.0], [Vector2(346, 222), 11.0, 8.0, 0.0],
		[Vector2(226, 214), 8.0, 6.0, 0.0], [Vector2(286, 214), 8.0, 6.0, 0.0],
	])

	# Hinged lower jaw with lower fangs.
	_jaw = _reg(_mk_node(_root, "Jaw", _pv_jaw, Vector2.ZERO))
	_add(_jaw, _pv_jaw, PackedVector2Array([
		Vector2(106, 336), Vector2(162, 356), Vector2(256, 366), Vector2(350, 356), Vector2(406, 336),
		Vector2(410, 386), Vector2(364, 436), Vector2(300, 462), Vector2(256, 468), Vector2(212, 462),
		Vector2(148, 436), Vector2(102, 386),
	]), hide, 5.2, true, "JawBone")
	_add(_jaw, _pv_jaw, PackedVector2Array([
		Vector2(146, 372), Vector2(256, 388), Vector2(366, 372), Vector2(356, 404), Vector2(256, 426),
		Vector2(156, 404),
	]), bone_d, 0.0, true, "JawPlate")
	for k in 6:
		var tx2: float = 174.0 + float(k) * 32.8
		var tl2: float = 38.0 if k % 2 == 0 else 26.0
		_add(_jaw, _pv_jaw, PackedVector2Array([Vector2(tx2 - 12, 362), Vector2(tx2 + 12, 362), Vector2(tx2, 362 - tl2)]), bone, 3.8, true, "LowerFang")
	_add(_jaw, _pv_jaw, PackedVector2Array([Vector2(214, 456), Vector2(256, 468), Vector2(298, 456), Vector2(256, 486)]), bone, 3.8, true, "ChinSpike")

	# Crystal crown shards on top of the skull.
	_crown = _reg(_mk_node(_root, "CrystalCrown", _pv_crown, Vector2.ZERO))
	var shard_defs := [
		[Vector2(196, 136), 92.0, 26.0, -0.25], [Vector2(232, 122), 150.0, 30.0, -0.10],
		[Vector2(256, 116), 178.0, 34.0, 0.0], [Vector2(280, 122), 142.0, 30.0, 0.10], [Vector2(316, 136), 96.0, 26.0, 0.25],
	]
	for i in shard_defs.size():
		var b: Vector2 = shard_defs[i][0]
		var h: float = float(shard_defs[i][1])
		var w: float = float(shard_defs[i][2])
		var tilt: float = float(shard_defs[i][3])
		var tip := Vector2(b.x + tilt * h, b.y - h)
		_add(_crown, _pv_crown, PackedVector2Array([
			Vector2(b.x - w, b.y), Vector2(b.x + tilt * 8.0, b.y - h * 0.35), tip,
			Vector2(b.x + w, b.y), Vector2(b.x, b.y + 12),
		]), crystal, 4.2, true, "CrownShard%d" % i)
		_add_glow(_crown, _pv_crown, _oval(tip.x, tip.y + 12.0, 14, 14, 10), core_c, 0.7, 0.0)


func _apply_phase() -> void:
	# Higher boss phases: crown shards grow, eyes flare.
	if _crown != null and _base_scale.has(_crown):
		var s: float = 1.0 + 0.12 * float(_phase)
		_crown.scale = Vector2(s, s)


func _animate() -> void:
	var t := _t
	var mv := _moving
	var breath: float = sin(t * 2.1)
	var gnash: float = sin(t * 5.4 * _speed) * mv
	var base_open: float = -3.0 - 5.0 * float(_phase)
	_skull.position = _base_pos[_skull] + Vector2(0.0, -3.0 * breath + 4.0 * _windup - 4.0 * _lunge)
	_skull.rotation = deg_to_rad(1.4 * breath + 1.6 * gnash - 5.0 * _windup + 7.0 * _lunge - 2.5 * _hit)
	_skull.scale = Vector2(1.0 + 0.02 * _windup - 0.015 * _lunge, 1.0 + 0.018 * breath)
	_eyes.scale = Vector2(1.0 + 0.10 * _windup, 1.0 - 0.35 * _hit * (0.5 + 0.5 * sin(t * 44.0)))
	_crown.position = _skull.position + (_base_pos[_crown] - _base_pos[_skull])
	_crown.rotation = _skull.rotation * 0.8
	var sway: float = 1.0 + 0.12 * _phase
	_crown.scale = Vector2(sway, sway) * (1.0 + 0.04 * breath + 0.10 * _windup)
	_jaw.position = _base_pos[_jaw] + Vector2(0.0, 4.0 * _windup + 2.0 * breath)
	_jaw.rotation = deg_to_rad(base_open + 2.5 * gnash - 24.0 * _windup - 20.0 * _lunge + 8.0 * _hit)
	_maw.scale = Vector2.ONE * (0.92 + 0.08 * sin(t * 3.6) + 0.30 * _windup + 0.18 * _phase + 0.12 * _hit)
	_maw.position = Vector2(0.0, 6.0 * _windup - 4.0 * _lunge)
	_maw.rotation = deg_to_rad(4.0 * sin(t * 1.8) - 6.0 * _windup)
	_claw_l.rotation = deg_to_rad(3.0 * breath + 4.0 * gnash - 16.0 * _windup + 20.0 * _lunge)
	_claw_r.rotation = deg_to_rad(-3.0 * breath - 4.0 * gnash + 16.0 * _windup - 20.0 * _lunge)
	_claw_l.position = _base_pos[_claw_l] + Vector2(0.0, -4.0 * _windup + 6.0 * _lunge)
	_claw_r.position = _base_pos[_claw_r] + Vector2(0.0, -4.0 * _windup + 6.0 * _lunge)
	for td in _tendrils:
		var node: Node2D = td.node
		var ph: float = float(td.phase)
		var dir: float = float(td.dir)
		var sgn: float = float(td.sgn)
		node.rotation = deg_to_rad(sin(t * 2.3 + ph) * 6.0 * sgn + 10.0 * _windup * sgn - 8.0 * _lunge + 6.0 * _hit * sin(t * 26.0 + ph))
		node.scale = Vector2(1.0 + 0.03 * sin(t * 3.1 + ph) + 0.10 * _windup, 1.0 + 0.04 * sin(t * 2.7 + ph) + 0.06 * _windup)
		node.position = _base_pos[node] + Vector2(0.0, -3.0 * breath + 4.0 * _windup - 4.0 * _lunge)
