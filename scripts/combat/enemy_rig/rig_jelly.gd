extends EnemyRig2DBase
## GLOAMJELLY / MOTEJELLY — floating jellyfish rig: translucent layered bell dome with a
## glowing nucleus core, scalloped skirt, dangling animated tentacles and (gloam) a spiked
## crown frill / (mote) a pair of small antennae.

var _bell: Node2D
var _core: Node2D
var _skirt: Node2D
var _crown: Node2D
var _tendrils: Array = []
var _pv_bell := Vector2(256, 286)
var _pv_core := Vector2(256, 304)
var _pv_skirt := Vector2(256, 372)
var _pv_crown := Vector2(256, 176)
var _is_mote: bool = false


func _build_rig() -> void:
	rig_kind = "jelly"
	_is_mote = variant == "mote"
	_build_ground_shadow(128.0 if _is_mote else 158.0, 494.0)
	var gel: Color = palette["cloth_mid"].lerp(palette["bar"], 0.28)
	var gel_d: Color = palette["cloth_dark"].lerp(palette["base_dark"], 0.25)
	var gel_l: Color = palette["cloth_light"].lerp(palette["bar_hi"], 0.30)
	var core_c: Color = palette["accent"]

	# Tentacles (behind the bell).
	var n_t: int = 4 if _is_mote else 6
	for i in n_t:
		var u: float = float(i) / float(maxi(1, n_t - 1)) - 0.5
		var pv := Vector2(256.0 + u * 168.0, 382.0 + absf(u) * 18.0)
		var node: Node2D = _reg(_mk_node(_root, "Tendril%d" % i, pv, Vector2.ZERO))
		var len: float = (78.0 if _is_mote else 104.0) * (1.0 - absf(u) * 0.35)
		var bend: float = u * 26.0
		_add(node, pv, _loc(pv, [
			Vector2(-10, 0), Vector2(10, 0), Vector2(11 + bend * 0.3, len * 0.42), Vector2(6 + bend * 0.8, len * 0.78),
			Vector2(bend, len), Vector2(-4 + bend * 0.8, len * 0.80), Vector2(-11 + bend * 0.4, len * 0.44),
		]), gel_d.lerp(gel, 0.35), 3.8, true, "Tentacle")
		_add(node, pv, _loc(pv, _oval(bend * 0.9, len * 0.62, 5, 7, 8)), gel_l, 0.0, false, "TentacleGlow")
		_tendrils.append({"node": node, "phase": float(i) * 0.95, "u": u})

	# Scalloped skirt under the bell.
	_skirt = _reg(_mk_node(_root, "Skirt", _pv_skirt, Vector2.ZERO))
	_add(_skirt, _pv_skirt, PackedVector2Array([
		Vector2(140, 358), Vector2(372, 358), Vector2(366, 396), Vector2(326, 384), Vector2(296, 400),
		Vector2(256, 386), Vector2(216, 400), Vector2(186, 384), Vector2(146, 396),
	]), gel_d, 4.4, true, "SkirtFrill")
	_add(_skirt, _pv_skirt, PackedVector2Array([Vector2(182, 366), Vector2(330, 366), Vector2(314, 384), Vector2(256, 376), Vector2(198, 384)]), gel_l, 0.0, false, "SkirtInner")

	# Bell dome (layered translucency).
	_bell = _reg(_mk_node(_root, "Bell", _pv_bell, Vector2.ZERO))
	_add(_bell, _pv_bell, PackedVector2Array([
		Vector2(256, 156), Vector2(316, 168), Vector2(360, 208), Vector2(380, 270), Vector2(376, 330),
		Vector2(346, 368), Vector2(256, 382), Vector2(166, 368), Vector2(136, 330), Vector2(132, 270),
		Vector2(152, 208), Vector2(196, 168),
	]), gel, 4.8, true, "BellOuter")
	_add(_bell, _pv_bell, PackedVector2Array([
		Vector2(256, 182), Vector2(306, 194), Vector2(338, 230), Vector2(348, 282), Vector2(336, 330),
		Vector2(300, 354), Vector2(256, 360), Vector2(212, 354), Vector2(176, 330), Vector2(164, 282),
		Vector2(174, 230), Vector2(206, 194),
	]), gel_l, 0.0, true, "BellInner")
	_add(_bell, _pv_bell, PackedVector2Array([Vector2(196, 206), Vector2(236, 180), Vector2(262, 188), Vector2(224, 224), Vector2(190, 250)]), Color(1, 1, 1, 0.30), 0.0, false, "BellSheen")
	_add(_bell, _pv_bell, _oval(214, 322, 12, 16, 10), Color(1, 1, 1, 0.22), 0.0, false, "BubbleA")
	_add(_bell, _pv_bell, _oval(304, 236, 8, 10, 8), Color(1, 1, 1, 0.26), 0.0, false, "BubbleB")
	_add(_bell, _pv_bell, _oval(296, 326, 6, 7, 8), Color(1, 1, 1, 0.22), 0.0, false, "BubbleC")

	# Glowing nucleus core + face.
	_core = _reg(_mk_node(_bell, "Core", _pv_core, _pv_bell))
	_add_glow(_core, _pv_core, _oval(256, 304, 62, 66, 20), core_c, 0.85, 0.0)
	_add(_core, _pv_core, _oval(256, 304, 38, 42, 18), core_c.lightened(0.18), 3.6, true, "Nucleus")
	_add(_core, _pv_core, _oval(256, 302, 21, 24, 14), core_c.lightened(0.65), 0.0, false, "NucleusHi")
	_add_eyes(_core, _pv_core, [[Vector2(232, 292), 8.0 if _is_mote else 6.0, 9.0 if _is_mote else 7.0, 0.0], [Vector2(280, 292), 8.0 if _is_mote else 6.0, 9.0 if _is_mote else 7.0, 0.0]])

	# Crown frill (gloam) / antennae (mote).
	_crown = _reg(_mk_node(_root, "Crown", _pv_crown, Vector2.ZERO))
	if _is_mote:
		_add(_crown, _pv_crown, PackedVector2Array([Vector2(232, 178), Vector2(212, 122), Vector2(242, 158)]), gel_l, 3.4, true, "AntennaL")
		_add(_crown, _pv_crown, PackedVector2Array([Vector2(280, 178), Vector2(300, 122), Vector2(270, 158)]), gel_l, 3.4, true, "AntennaR")
		_add_glow(_crown, _pv_crown, _oval(212, 122, 10, 10, 10), core_c, 0.9, 0.2)
		_add_glow(_crown, _pv_crown, _oval(300, 122, 10, 10, 10), core_c, 0.9, 0.2)
	else:
		for k in 5:
			var a: float = lerpf(-1.25, 1.25, float(k) / 4.0)
			var bx: float = 256.0 + sin(a) * 92.0
			var by: float = 180.0 - cos(a) * 30.0
			var tx: float = 256.0 + sin(a) * 128.0
			var ty: float = 118.0 - cos(a) * 24.0
			_add(_crown, _pv_crown, PackedVector2Array([
				Vector2(bx - 13, by + 8), Vector2(tx, ty), Vector2(bx + 13, by + 8), Vector2(bx, by - 4),
			]), gel_d, 3.8, true, "CrownSpike")
			_add(_crown, _pv_crown, _oval(tx, ty, 6, 6, 8), core_c, 2.2, true, "CrownBead")


func _animate() -> void:
	var t := _t
	var sp := _speed
	var mv := _moving
	var pulse: float = sin(t * (5.2 if not _is_mote else 7.2) * (0.7 + 0.3 * sp))
	var swell: float = 0.06 * _windup
	_bell.scale = Vector2(1.0 + 0.035 * pulse + swell + 0.05 * _hit, 1.0 - 0.045 * pulse - swell * 0.6 + 0.04 * _lunge)
	_bell.position = _base_pos[_bell] + Vector2(0.0, -3.0 * pulse - 8.0 * _windup + 6.0 * _lunge)
	_skirt.scale = Vector2(1.0 + 0.04 * pulse + swell, 1.0 - 0.03 * pulse)
	_skirt.position = _base_pos[_skirt] + Vector2(0.0, -2.0 * pulse - 4.0 * _windup)
	_core.scale = Vector2.ONE * (1.0 + 0.06 * sin(t * 4.2) + 0.22 * _windup + 0.10 * _hit)
	_core.position = _base_pos[_core] + Vector2(0.0, 2.0 * pulse)
	_core.rotation = deg_to_rad(4.0 * mv * sin(t * 6.0 * sp) - 8.0 * _windup + 10.0 * _lunge)
	_crown.rotation = deg_to_rad(2.5 * pulse - 5.0 * _windup + 6.0 * _lunge)
	_crown.position = _base_pos[_crown] + Vector2(0.0, -2.5 * pulse - 4.0 * _windup)
	for td in _tendrils:
		var node: Node2D = td.node
		var ph: float = float(td.phase)
		var u: float = float(td.u)
		node.rotation = deg_to_rad(sin(t * (3.6 + 1.4 * sp) + ph) * (7.0 + 5.0 * mv) - 16.0 * _windup * (0.4 + u) + 12.0 * _lunge + 5.0 * _hit * sin(t * 30.0 + ph))
		node.position = _base_pos[node] + Vector2(0.0, -2.0 * pulse - 5.0 * _windup)
		node.scale = Vector2(1.0, 1.0 + 0.06 * sin(t * 3.0 + ph) + 0.10 * _windup)
