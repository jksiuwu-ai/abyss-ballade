extends EnemyRig2DBase
## SPOREVENT — rooted spore-totem rig: gnarled root cluster, segmented stalk, bulbous side
## spore pods, glowing vent maw beneath a wide spotted mushroom cap with hanging spore puffs.
## Stationary spawner: idles with a sway and pulses its pods / vent instead of walking.

var _roots: Node2D
var _stem: Node2D
var _cap: Node2D
var _vent: Node2D
var _pod_l: Node2D
var _pod_r: Node2D
var _puffs: Array = []
var _pv_roots := Vector2(256, 462)
var _pv_stem := Vector2(256, 360)
var _pv_cap := Vector2(256, 168)
var _pv_vent := Vector2(256, 232)
var _pv_pod_l := Vector2(148, 372)
var _pv_pod_r := Vector2(364, 372)


func _build_rig() -> void:
	rig_kind = "sporevent"
	_build_ground_shadow(182.0, 494.0)
	var hide: Color = palette["cloth_mid"]
	var hide_d: Color = palette["cloth_dark"]
	var hide_l: Color = palette["cloth_light"]
	var cap_c: Color = palette["base_col"].lerp(palette["body"], 0.25)
	var cap_d: Color = palette["base_dark"].lerp(hide_d, 0.3)
	var cap_l: Color = palette["base_light"].lerp(palette["bar"], 0.25)
	var core_c: Color = palette["accent"]
	var trim: Color = palette["trim"]

	# Spore puffs floating around the cap (behind).
	for k in 4:
		var a: float = TAU * float(k) / 4.0 + 0.55
		var pv := Vector2(256.0 + cos(a) * 150.0, 178.0 + sin(a) * 74.0)
		var pf: Node2D = _reg(_mk_node(_root, "SporePuff%d" % k, pv, Vector2.ZERO))
		_add_glow(pf, pv, _oval(pv.x, pv.y, 16.0 + float(k % 2) * 5.0, 16.0 + float(k % 2) * 5.0, 12), trim, 0.6, 0.0)
		_add(pf, pv, _oval(pv.x, pv.y, 7.0 + float(k % 2) * 2.0, 7.0 + float(k % 2) * 2.0, 10), trim.lightened(0.3), 0.0, false, "Puff")
		_puffs.append({"node": pf, "phase": float(k) * 1.6, "base": pv})

	# Root cluster.
	_roots = _reg(_mk_node(_root, "Roots", _pv_roots, Vector2.ZERO))
	_add(_roots, _pv_roots, PackedVector2Array([Vector2(176, 432), Vector2(128, 452), Vector2(78, 488), Vector2(136, 478), Vector2(190, 458)]), hide_d, 4.2, true, "RootL0")
	_add(_roots, _pv_roots, PackedVector2Array([Vector2(336, 432), Vector2(384, 452), Vector2(434, 488), Vector2(376, 478), Vector2(322, 458)]), hide_d, 4.2, true, "RootR0")
	_add(_roots, _pv_roots, PackedVector2Array([Vector2(216, 444), Vector2(180, 474), Vector2(150, 496), Vector2(196, 492), Vector2(236, 468)]), hide, 4.2, true, "RootL1")
	_add(_roots, _pv_roots, PackedVector2Array([Vector2(296, 444), Vector2(332, 474), Vector2(362, 496), Vector2(316, 492), Vector2(276, 468)]), hide, 4.2, true, "RootR1")
	_add(_roots, _pv_roots, PackedVector2Array([Vector2(238, 452), Vector2(224, 482), Vector2(240, 498), Vector2(262, 484), Vector2(272, 452)]), hide_d, 4.0, true, "RootC")

	# Segmented stalk.
	_stem = _reg(_mk_node(_root, "Stem", _pv_stem, Vector2.ZERO))
	_add(_stem, _pv_stem, PackedVector2Array([
		Vector2(214, 452), Vector2(298, 452), Vector2(292, 388), Vector2(284, 316), Vector2(296, 240),
		Vector2(280, 196), Vector2(232, 196), Vector2(216, 240), Vector2(228, 316), Vector2(220, 388),
	]), hide, 4.8, true, "Stalk")
	_add(_stem, _pv_stem, PackedVector2Array([Vector2(238, 436), Vector2(274, 436), Vector2(270, 372), Vector2(262, 300), Vector2(256, 252), Vector2(250, 300), Vector2(242, 372)]), hide_l.darkened(0.12), 0.0, true, "StalkRidge")
	for k in 4:
		var yy: float = 414.0 - float(k) * 56.0
		var w: float = 42.0 - float(k) * 4.0
		_add(_stem, _pv_stem, PackedVector2Array([Vector2(256 - w, yy), Vector2(256, yy - 9), Vector2(256 + w, yy), Vector2(256, yy + 8)]), cap_d, 3.6, true, "StalkRing%d" % k)
	# Engraved rune slit on the stalk.
	_add(_stem, _pv_stem, PackedVector2Array([Vector2(256, 286), Vector2(266, 312), Vector2(256, 338), Vector2(246, 312)]), core_c.darkened(0.15), 3.0, true, "StalkRune")

	# Side spore pods on curved stalks.
	_pod_l = _reg(_mk_node(_root, "PodL", _pv_pod_l, Vector2.ZERO))
	_add(_pod_l, _pv_pod_l, PackedVector2Array([Vector2(232, 398), Vector2(190, 380), Vector2(160, 352), Vector2(172, 336), Vector2(206, 356), Vector2(240, 366)]), hide_d, 4.0, true, "PodStalkL")
	_add(_pod_l, _pv_pod_l, PackedVector2Array([Vector2(150, 322), Vector2(176, 300), Vector2(160, 264), Vector2(124, 268), Vector2(98, 300), Vector2(104, 340), Vector2(130, 354)]), cap_c, 4.4, true, "PodBulbL")
	_add(_pod_l, _pv_pod_l, PackedVector2Array([Vector2(146, 312), Vector2(160, 292), Vector2(150, 276), Vector2(126, 286), Vector2(116, 310), Vector2(126, 330)]), cap_l, 0.0, true, "PodHiL")
	_add(_pod_l, _pv_pod_l, _oval(112, 292, 8, 8, 8), trim, 2.4, true, "PodSpotL")
	_pod_r = _reg(_mk_node(_root, "PodR", _pv_pod_r, Vector2.ZERO))
	_add(_pod_r, _pv_pod_r, PackedVector2Array([Vector2(280, 398), Vector2(322, 380), Vector2(352, 352), Vector2(340, 336), Vector2(306, 356), Vector2(272, 366)]), hide_d, 4.0, true, "PodStalkR")
	_add(_pod_r, _pv_pod_r, PackedVector2Array([Vector2(362, 322), Vector2(336, 300), Vector2(352, 264), Vector2(388, 268), Vector2(414, 300), Vector2(408, 340), Vector2(382, 354)]), cap_c, 4.4, true, "PodBulbR")
	_add(_pod_r, _pv_pod_r, PackedVector2Array([Vector2(366, 312), Vector2(352, 292), Vector2(362, 276), Vector2(386, 286), Vector2(396, 310), Vector2(386, 330)]), cap_l, 0.0, true, "PodHiR")
	_add(_pod_r, _pv_pod_r, _oval(400, 292, 8, 8, 8), trim, 2.4, true, "PodSpotR")

	# Vent maw under the cap.
	_vent = _reg(_mk_node(_root, "Vent", _pv_vent, Vector2.ZERO))
	_add(_vent, _pv_vent, PackedVector2Array([Vector2(206, 204), Vector2(256, 190), Vector2(306, 204), Vector2(318, 246), Vector2(288, 276), Vector2(256, 282), Vector2(224, 276), Vector2(194, 246)]), hide_d, 4.4, true, "MawRim")
	_add_glow(_vent, _pv_vent, _oval(256, 238, 44, 38, 18), core_c, 0.85, 0.0)
	_add(_vent, _pv_vent, _oval(256, 238, 30, 26, 16), core_c.lightened(0.25), 3.0, true, "MawGlow")
	for k in 4:
		var a: float = -0.9 + float(k) * 0.6
		_add(_vent, _pv_vent, PackedVector2Array([
			Vector2(256.0 + sin(a) * 28.0, 236.0 - cos(a) * 20.0),
			Vector2(256.0 + sin(a) * 40.0, 236.0 - cos(a) * 38.0),
			Vector2(256.0 + sin(a + 0.24) * 28.0, 236.0 - cos(a + 0.24) * 20.0),
		]), trim.darkened(0.1), 3.0, true, "MawFang")

	# Wide spotted mushroom cap.
	_cap = _reg(_mk_node(_root, "Cap", _pv_cap, Vector2.ZERO))
	_add(_cap, _pv_cap, PackedVector2Array([
		Vector2(256, 70), Vector2(322, 82), Vector2(386, 118), Vector2(424, 172), Vector2(416, 208),
		Vector2(370, 224), Vector2(256, 232), Vector2(142, 224), Vector2(96, 208), Vector2(88, 172),
		Vector2(126, 118), Vector2(190, 82),
	]), cap_c, 5.0, true, "CapDome")
	_add(_cap, _pv_cap, PackedVector2Array([
		Vector2(256, 92), Vector2(308, 104), Vector2(354, 134), Vector2(372, 172), Vector2(340, 190),
		Vector2(256, 198), Vector2(172, 190), Vector2(140, 172), Vector2(158, 134), Vector2(204, 104),
	]), cap_l, 0.0, true, "CapTop")
	# gills underside
	_add(_cap, _pv_cap, PackedVector2Array([Vector2(122, 206), Vector2(256, 226), Vector2(390, 206), Vector2(362, 222), Vector2(256, 236), Vector2(150, 222)]), cap_d, 0.0, false, "CapGills")
	# cap spots
	_add(_cap, _pv_cap, _oval(196, 138, 20, 15, 12), trim.lightened(0.1), 3.2, true, "CapSpotA")
	_add(_cap, _pv_cap, _oval(300, 124, 24, 17, 12), trim.lightened(0.1), 3.2, true, "CapSpotB")
	_add(_cap, _pv_cap, _oval(356, 168, 15, 12, 10), trim.lightened(0.1), 3.0, true, "CapSpotC")
	_add(_cap, _pv_cap, _oval(148, 174, 13, 11, 10), trim.lightened(0.1), 3.0, true, "CapSpotD")
	_add(_cap, _pv_cap, _oval(256, 106, 12, 9, 10), trim.lightened(0.25), 3.0, true, "CapSpotE")
	# horn nubs on the rim
	_add(_cap, _pv_cap, PackedVector2Array([Vector2(130, 116), Vector2(104, 78), Vector2(154, 96)]), cap_d, 3.6, true, "CapHornL")
	_add(_cap, _pv_cap, PackedVector2Array([Vector2(382, 116), Vector2(408, 78), Vector2(358, 96)]), cap_d, 3.6, true, "CapHornR")


func _animate() -> void:
	var t := _t
	var mv := _moving
	var breath: float = sin(t * 2.4)
	var pulse: float = 0.5 + 0.5 * sin(t * 3.2)
	_cap.position = _base_pos[_cap] + Vector2(0.0, -3.0 * breath + 6.0 * _windup - 8.0 * _lunge)
	_cap.rotation = deg_to_rad(2.2 * sin(t * 1.7) + 1.8 * mv * sin(t * 5.2) - 6.0 * _windup + 9.0 * _lunge - 4.0 * _hit)
	_cap.scale = Vector2(1.0 + 0.025 * breath + 0.05 * _lunge, 1.0 - 0.02 * breath + 0.04 * _windup)
	_stem.rotation = deg_to_rad(1.6 * sin(t * 1.6 + 0.4) - 3.5 * _windup + 5.0 * _lunge - 2.0 * _hit)
	_stem.scale = Vector2(1.0 - 0.012 * breath, 1.0 + 0.015 * breath - 0.03 * _windup)
	_vent.scale = Vector2.ONE * (0.94 + 0.10 * pulse + 0.22 * _windup + 0.10 * _hit)
	_vent.rotation = deg_to_rad(4.0 * sin(t * 2.0) + 12.0 * _windup)
	_pod_l.scale = Vector2(1.0 + 0.05 * sin(t * 3.4), 1.0 + 0.08 * sin(t * 3.4 + 0.6) + 0.16 * _windup)
	_pod_l.position = _base_pos[_pod_l] + Vector2(-2.0 * pulse - 6.0 * _windup, 0.0)
	_pod_r.scale = Vector2(1.0 + 0.05 * sin(t * 3.4 + 2.4), 1.0 + 0.08 * sin(t * 3.4 + 3.0) + 0.16 * _windup)
	_pod_r.position = _base_pos[_pod_r] + Vector2(2.0 * pulse + 6.0 * _windup, 0.0)
	_roots.scale = Vector2(1.0 + 0.02 * breath + 0.05 * _hit, 1.0)
	for pf in _puffs:
		var node: Node2D = pf.node
		var ph: float = float(pf.phase)
		var rot: float = t * 0.6 + ph
		node.position = Vector2(256.0 + cos(rot) * 152.0, 178.0 + sin(rot * 1.3) * 72.0 - 4.0 * sin(t * 2.0 + ph))
		node.scale = Vector2.ONE * (0.9 + 0.16 * sin(t * 2.8 + ph) + 0.3 * _windup)
		node.rotation = rot * 0.4
