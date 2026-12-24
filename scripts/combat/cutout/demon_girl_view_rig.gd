class_name DemonGirlViewRig
extends Node2D
## One direction view of the v2 2D cutout rig.
## - Body/hair/wings/skirt are a continuous 32x32 grid of skinned Polygon2D strips.
## - Left/right legs are rigid cutout Sprite2D layers parented to the leg_left/leg_right
##   Bone2D joints so the `run` animation swings/lifts the boots cleanly without mesh smear.
## - Orb glow is an independent pulsing overlay; hit flash is a white silhouette overlay.

const CANVAS := 512.0
const GRID_COLS := 32
const GRID_ROWS := 32

const HIPS_POS := Vector2(256.0, 326.0)
const TORSO_LOCAL := Vector2(0.0, -62.0)
const HEAD_LOCAL := Vector2(0.0, -64.0)
const HAIR_L_LOCAL := Vector2(-30.0, 22.0)
const HAIR_R_LOCAL := Vector2(30.0, 22.0)
const WING_L_LOCAL := Vector2(-44.0, -18.0)
const WING_R_LOCAL := Vector2(44.0, -18.0)
const ARM_L_LOCAL := Vector2(-42.0, 6.0)
const ARM_R_LOCAL := Vector2(42.0, 6.0)
const STAFF_LOCAL := Vector2(16.0, 26.0)
const STAFF_AIM_LOCAL := Vector2(14.0, 16.0)
const SKIRT_LOCAL := Vector2(0.0, 12.0)

const ALL_BONES := [
	"hips", "torso", "torso_aim", "head", "head_aim", "hair_left", "hair_right",
	"wing_left", "wing_right", "arm_left", "arm_right", "staff", "staff_aim",
	"skirt", "leg_left", "leg_right",
]

static var _orb_texture: GradientTexture2D

var view_id: String = ""
var key_angle_deg: float = 0.0
var orb_center: Vector2 = Vector2(378.0, 169.0)
var staff_bottom_x: float = 296.0
var leg_left_pivot: Vector2 = Vector2(232.0, 335.0)
var leg_right_pivot: Vector2 = Vector2(268.0, 335.0)
var _leg_left_rest_local: Vector2 = Vector2(-24.0, 9.0)
var _leg_right_rest_local: Vector2 = Vector2(12.0, 9.0)
var skeleton: Skeleton2D
var anim_player: AnimationPlayer
var _anim_library: AnimationLibrary
var bones: Dictionary = {}
var mesh_root: Node2D
var orb_glow: Sprite2D
var flash_overlay: Sprite2D
var leg_left_sprite: Sprite2D
var leg_right_sprite: Sprite2D
var strips: Array[Polygon2D] = []
var built: bool = false


func setup(meta: Dictionary) -> void:
	view_id = str(meta.get("dir", ""))
	key_angle_deg = float(meta.get("key_angle_deg", 0.0))
	var orb_arr = meta.get("orb_center", [378.0, 169.0])
	orb_center = Vector2(float(orb_arr[0]), float(orb_arr[1]))
	staff_bottom_x = orb_center.x - 88.0
	var ll = meta.get("leg_left_pivot", [232.0, 335.0])
	var rr = meta.get("leg_right_pivot", [268.0, 335.0])
	leg_left_pivot = Vector2(float(ll[0]), float(ll[1]))
	leg_right_pivot = Vector2(float(rr[0]), float(rr[1]))
	var body_rel: String = str(meta.get("body_texture", ""))
	var flash_rel: String = str(meta.get("flash_texture", ""))
	var leg_l_rel: String = str(meta.get("leg_left_texture", ""))
	var leg_r_rel: String = str(meta.get("leg_right_texture", ""))
	var body_tex: Texture2D = load("res://" + body_rel) as Texture2D
	var flash_tex: Texture2D = load("res://" + flash_rel) as Texture2D
	var leg_l_tex: Texture2D = load("res://" + leg_l_rel) as Texture2D
	var leg_r_tex: Texture2D = load("res://" + leg_r_rel) as Texture2D
	if body_tex == null or flash_tex == null or leg_l_tex == null or leg_r_tex == null:
		push_error("DemonGirlViewRig: missing v2 texture(s) for %s" % view_id)
		return
	_build_skeleton()
	_build_legs(leg_l_tex, leg_r_tex)
	_build_mesh(body_tex)
	_build_overlays(flash_tex)
	_build_animations()
	built = true
	modulate = Color(1, 1, 1, 0)
	visible = false


func _add_bone(parent: Node, bone_name: String, local_pos: Vector2) -> Bone2D:
	var b := Bone2D.new()
	b.name = bone_name
	b.set_autocalculate_length_and_angle(false)
	parent.add_child(b)
	b.position = local_pos
	b.rest = Transform2D(0.0, local_pos)
	b.set_length(18.0)
	bones[bone_name] = b
	return b


func _build_skeleton() -> void:
	_leg_left_rest_local = leg_left_pivot - HIPS_POS
	_leg_right_rest_local = leg_right_pivot - HIPS_POS
	skeleton = Skeleton2D.new()
	skeleton.name = "Skeleton2D"
	add_child(skeleton)
	var hips := _add_bone(skeleton, "hips", HIPS_POS)
	var torso := _add_bone(hips, "torso", TORSO_LOCAL)
	var torso_aim := _add_bone(torso, "torso_aim", Vector2.ZERO)
	var head := _add_bone(torso_aim, "head", HEAD_LOCAL)
	var head_aim := _add_bone(head, "head_aim", Vector2.ZERO)
	_add_bone(head_aim, "hair_left", HAIR_L_LOCAL)
	_add_bone(head_aim, "hair_right", HAIR_R_LOCAL)
	_add_bone(torso_aim, "wing_left", WING_L_LOCAL)
	_add_bone(torso_aim, "wing_right", WING_R_LOCAL)
	_add_bone(torso_aim, "arm_left", ARM_L_LOCAL)
	var arm_r := _add_bone(torso_aim, "arm_right", ARM_R_LOCAL)
	var staff := _add_bone(arm_r, "staff", STAFF_LOCAL)
	_add_bone(staff, "staff_aim", STAFF_AIM_LOCAL)
	_add_bone(hips, "skirt", SKIRT_LOCAL)
	_add_bone(hips, "leg_left", _leg_left_rest_local)
	_add_bone(hips, "leg_right", _leg_right_rest_local)


func _add_leg_sprite(bone: Bone2D, tex: Texture2D, pivot_global: Vector2, sprite_name: String) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.name = sprite_name
	sp.texture = tex
	sp.centered = false
	sp.position = -pivot_global
	sp.z_as_relative = false
	sp.z_index = 1
	bone.add_child(sp)
	return sp


func _build_legs(leg_l_tex: Texture2D, leg_r_tex: Texture2D) -> void:
	leg_left_sprite = _add_leg_sprite(bones["leg_left"], leg_l_tex, leg_left_pivot, "LegLeftSprite")
	leg_right_sprite = _add_leg_sprite(bones["leg_right"], leg_r_tex, leg_right_pivot, "LegRightSprite")


func _smooth(a: float, b: float, x: float) -> float:
	if is_equal_approx(a, b):
		return 0.0 if x < a else 1.0
	var t: float = clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Smooth spatial weights for body/hair/wings/skirt (legs are separate cutout sprites).
func _weights_at(p: Vector2) -> Dictionary:
	var x: float = p.x
	var y: float = p.y
	var cx: float = 256.0
	var top: float = 44.0
	var feet: float = 492.0
	var hips_y: float = 326.0
	var torso_y: float = 264.0

	var t_c: float = clampf((y - orb_center.y) / maxf(1.0, feet - orb_center.y), 0.0, 1.0)
	var staff_cx: float = lerpf(orb_center.x, staff_bottom_x, t_c)
	var half_w: float = lerpf(17.0, 10.0, _smooth(0.0, 0.75, t_c))
	var corridor: float = 1.0 - _smooth(half_w, half_w + 7.0, absf(x - staff_cx))
	var orb_disc: float = 1.0 - _smooth(30.0, 42.0, p.distance_to(orb_center))
	var w_staff: float = maxf(corridor, orb_disc) * _smooth(orb_center.y - 55.0, orb_center.y - 28.0, y)

	var wing_y: float = _smooth(torso_y - 42.0, torso_y - 12.0, y) * (1.0 - _smooth(torso_y + 40.0, torso_y + 70.0, y))
	var hair_y: float = _smooth(top + 78.0, top + 128.0, y) * (1.0 - _smooth(hips_y + 10.0, hips_y + 70.0, y))
	var w_wing_l: float = (1.0 - _smooth(cx - 64.0, cx - 20.0, x)) * wing_y
	var w_wing_r: float = _smooth(cx + 20.0, cx + 64.0, x) * wing_y * (1.0 - w_staff)
	var w_hair_l: float = (1.0 - _smooth(cx - 28.0, cx + 12.0, x)) * hair_y * (1.0 - w_staff)
	var w_hair_r: float = _smooth(cx - 12.0, cx + 28.0, x) * hair_y * (1.0 - w_staff)

	var w_head_zone: float = 1.0 - _smooth(torso_y - 28.0, torso_y + 10.0, y)
	var w_upper: float = _smooth(torso_y - 30.0, torso_y, y) * (1.0 - _smooth(hips_y - 15.0, hips_y + 20.0, y))
	var w_skirt_zone: float = _smooth(hips_y - 15.0, hips_y + 25.0, y)

	var dx: float = x - cx
	var core_x: float = 1.0 - _smooth(85.0, 135.0, absf(dx))
	var limb_x: float = 1.0 - _smooth(105.0, 145.0, absf(dx))

	var raw := {
		"hips": 0.01,
		"torso_aim": w_staff * 1.65 + w_upper * (1.0 - 0.94 * w_staff) * 1.45 * core_x,
		"wing_left": w_wing_l * 0.5 * limb_x,
		"wing_right": w_wing_r * 0.5 * limb_x,
		"hair_left": w_hair_l * 0.46 * limb_x,
		"hair_right": w_hair_r * 0.46 * limb_x,
		"head_aim": w_head_zone * (1.0 - 0.94 * w_staff) * 1.5 * core_x,
		"skirt": w_skirt_zone * (1.0 - 0.9 * w_staff) * 1.1 * core_x,
	}
	var pairs: Array = []
	for k in raw.keys():
		var w: float = float(raw[k])
		if w > 0.001:
			pairs.append([k, w])
	pairs.sort_custom(func(a, b): return float(a[1]) > float(b[1]))
	var out := {}
	var total: float = 0.0
	for i in mini(4, pairs.size()):
		var nm: String = str(pairs[i][0])
		var ww: float = float(pairs[i][1])
		out[nm] = ww
		total += ww
	if total <= 0.0:
		out["hips"] = 1.0
	else:
		for k in out.keys():
			out[k] = float(out[k]) / total
	return out


func _build_mesh(tex: Texture2D) -> void:
	mesh_root = Node2D.new()
	mesh_root.name = "MeshRoot"
	mesh_root.z_as_relative = false
	mesh_root.z_index = 2
	add_child(mesh_root)
	var cols: int = GRID_COLS
	var rows: int = GRID_ROWS
	var cw: float = CANVAS / float(cols)
	var ch: float = CANVAS / float(rows)
	strips.clear()
	for r in rows:
		var top_y: float = float(r) * ch
		var bot_y: float = float(r + 1) * ch
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		var vweights: Array = []
		for c in cols + 1:
			var x: float = float(c) * cw
			pts.append(Vector2(x, top_y))
			uvs.append(Vector2(x, top_y))
			vweights.append(_weights_at(Vector2(x, top_y)))
		for c in range(cols, -1, -1):
			var x: float = float(c) * cw
			pts.append(Vector2(x, bot_y))
			uvs.append(Vector2(x, bot_y))
			vweights.append(_weights_at(Vector2(x, bot_y)))
		var poly := Polygon2D.new()
		poly.name = "Strip_%02d" % r
		poly.texture = tex
		poly.polygon = pts
		poly.uv = uvs
		poly.antialiased = false
		mesh_root.add_child(poly)
		poly.skeleton = poly.get_path_to(skeleton)
		for bn in ALL_BONES:
			var has_weight: bool = false
			for vw in vweights:
				if float((vw as Dictionary).get(bn, 0.0)) > 0.0005:
					has_weight = true
					break
			if not has_weight:
				continue
			var w_arr := PackedFloat32Array()
			w_arr.resize(pts.size())
			for i in pts.size():
				w_arr[i] = float((vweights[i] as Dictionary).get(bn, 0.0))
			poly.add_bone(skeleton.get_path_to(bones[bn]), w_arr)
		poly.queue_redraw()
		strips.append(poly)


func _get_orb_texture() -> GradientTexture2D:
	if _orb_texture != null:
		return _orb_texture
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.22, 0.55, 0.82, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.92, 1.0, 0.95),
		Color(1.0, 0.55, 1.0, 0.72),
		Color(1.0, 0.30, 0.95, 0.38),
		Color(0.95, 0.18, 0.90, 0.12),
		Color(0.9, 0.1, 0.9, 0.0),
	])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.width = 128
	gt.height = 128
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.repeat = GradientTexture2D.REPEAT_NONE
	_orb_texture = gt
	return gt


func _build_overlays(flash_tex: Texture2D) -> void:
	orb_glow = Sprite2D.new()
	orb_glow.name = "OrbGlow"
	orb_glow.texture = _get_orb_texture()
	orb_glow.position = orb_center - Vector2(256.0, 264.0)
	orb_glow.scale = Vector2(0.95, 0.95)
	orb_glow.modulate = Color(1, 1, 1, 0.86)
	orb_glow.z_as_relative = false
	orb_glow.z_index = 10
	bones["torso_aim"].add_child(orb_glow)

	flash_overlay = Sprite2D.new()
	flash_overlay.name = "FlashOverlay"
	flash_overlay.texture = flash_tex
	flash_overlay.centered = false
	flash_overlay.position = Vector2.ZERO
	flash_overlay.modulate = Color(1, 1, 1, 0.0)
	flash_overlay.z_as_relative = false
	flash_overlay.z_index = 20
	add_child(flash_overlay)


func _add_track(anim: Animation, node: Node, keys: Array, cubic: bool = true) -> int:
	var idx: int = anim.add_track(Animation.TYPE_VALUE)
	var first_value = keys[0][1]
	var prop: String = "rotation"
	if first_value is Vector2:
		prop = "position" if node is Bone2D else "scale"
	elif first_value is Color:
		prop = "modulate"
	anim.track_set_path(idx, NodePath("%s:%s" % [String(get_path_to(node)), prop]))
	anim.track_set_interpolation_type(idx, Animation.INTERPOLATION_CUBIC if cubic else Animation.INTERPOLATION_LINEAR)
	anim.value_track_set_update_mode(idx, Animation.UPDATE_CONTINUOUS)
	for k in keys:
		var v = k[1]
		if prop == "rotation" and node is Bone2D:
			var mul: float = 1.0 if String(node.name).begins_with("leg_") else 0.10
			v = float(v) * mul
		anim.track_insert_key(idx, float(k[0]), v)
	return idx


func _make_anim(anim_name: String, length: float, loop: bool) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	a.step = 0.05
	if _anim_library.has_animation(anim_name):
		_anim_library.remove_animation(anim_name)
	_anim_library.add_animation(anim_name, a)
	return a


func _build_animations() -> void:
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimationPlayer"
	add_child(anim_player)
	anim_player.root_node = NodePath("..")
	_anim_library = AnimationLibrary.new()
	anim_player.add_animation_library("", _anim_library)

	var B := bones
	var H: Bone2D = B["hips"]
	var T: Bone2D = B["torso"]
	var HD: Bone2D = B["head"]
	var HL: Bone2D = B["hair_left"]
	var HR: Bone2D = B["hair_right"]
	var WL: Bone2D = B["wing_left"]
	var WR: Bone2D = B["wing_right"]
	var AL: Bone2D = B["arm_left"]
	var AR: Bone2D = B["arm_right"]
	var SK: Bone2D = B["skirt"]
	var LL: Bone2D = B["leg_left"]
	var LR: Bone2D = B["leg_right"]
	var ST: Bone2D = B["staff"]

	# ---------------- idle (2.6s loop) ----------------
	var idle := _make_anim("idle", 2.6, true)
	_add_track(idle, H, [[0.0, HIPS_POS], [0.65, HIPS_POS + Vector2(0, -3.0)], [1.3, HIPS_POS], [1.95, HIPS_POS + Vector2(0, -2.2)], [2.6, HIPS_POS]])
	_add_track(idle, T, [[0.0, 0.0], [0.65, 0.015], [1.3, 0.0], [1.95, -0.008], [2.6, 0.0]])
	_add_track(idle, HD, [[0.0, 0.0], [0.65, -0.02], [1.3, 0.0], [1.95, 0.012], [2.6, 0.0]])
	_add_track(idle, HL, [[0.0, 0.0], [0.65, 0.045], [1.3, 0.0], [1.95, -0.04], [2.6, 0.0]])
	_add_track(idle, HR, [[0.0, 0.0], [0.65, -0.035], [1.3, 0.0], [1.95, 0.045], [2.6, 0.0]])
	_add_track(idle, WL, [[0.0, 0.0], [0.65, 0.075], [1.3, 0.0], [1.95, 0.05], [2.6, 0.0]])
	_add_track(idle, WR, [[0.0, 0.0], [0.65, -0.075], [1.3, 0.0], [1.95, -0.05], [2.6, 0.0]])
	_add_track(idle, SK, [[0.0, 0.0], [0.65, 0.025], [1.3, 0.0], [1.95, -0.02], [2.6, 0.0]])
	_add_track(idle, AL, [[0.0, 0.0], [0.65, 0.035], [1.3, 0.0], [1.95, -0.02], [2.6, 0.0]])
	_add_track(idle, AR, [[0.0, 0.0], [0.65, -0.02], [1.3, 0.0], [1.95, 0.015], [2.6, 0.0]])
	_add_track(idle, ST, [[0.0, 0.0], [0.65, 0.015], [1.3, 0.0], [1.95, -0.012], [2.6, 0.0]])
	_add_track(idle, orb_glow, [[0.0, Vector2(0.95, 0.95)], [0.65, Vector2(1.10, 1.10)], [1.3, Vector2(0.95, 0.95)], [1.95, Vector2(1.04, 1.04)], [2.6, Vector2(0.95, 0.95)]])
	_add_track(idle, orb_glow, [[0.0, Color(1, 1, 1, 0.82)], [0.65, Color(1, 1, 1, 0.95)], [1.3, Color(1, 1, 1, 0.82)], [1.95, Color(1, 1, 0.9, 0.9)], [2.6, Color(1, 1, 1, 0.82)]], false)
	_add_track(idle, flash_overlay, [[0.0, Color(1, 1, 1, 0.0)], [2.6, Color(1, 1, 1, 0.0)]], false)

	# ---------------- run (0.62s loop) ----------------
	var run := _make_anim("run", 0.62, true)
	_add_track(run, H, [[0.0, HIPS_POS], [0.155, HIPS_POS + Vector2(0, -6.0)], [0.31, HIPS_POS + Vector2(0, -2.0)], [0.465, HIPS_POS + Vector2(0, -6.0)], [0.62, HIPS_POS]])
	_add_track(run, T, [[0.0, 0.035], [0.155, 0.05], [0.31, 0.03], [0.465, 0.05], [0.62, 0.035]])
	_add_track(run, HD, [[0.0, -0.02], [0.155, 0.0], [0.31, -0.03], [0.465, 0.0], [0.62, -0.02]])
	# rigid cutout legs: alternate outward swing + step lift (full amplitude, no mesh smear)
	_add_track(run, LL, [[0.0, 0.0], [0.155, 0.20], [0.31, 0.0], [0.465, -0.20], [0.62, 0.0]])
	_add_track(run, LR, [[0.0, 0.0], [0.155, -0.20], [0.31, 0.0], [0.465, 0.20], [0.62, 0.0]])
	_add_track(run, LL, [[0.0, _leg_left_rest_local], [0.155, _leg_left_rest_local + Vector2(0, -5.0)], [0.31, _leg_left_rest_local], [0.465, _leg_left_rest_local], [0.62, _leg_left_rest_local]])
	_add_track(run, LR, [[0.0, _leg_right_rest_local], [0.155, _leg_right_rest_local], [0.31, _leg_right_rest_local], [0.465, _leg_right_rest_local + Vector2(0, -5.0)], [0.62, _leg_right_rest_local]])
	_add_track(run, SK, [[0.0, 0.0], [0.155, 0.07], [0.31, 0.0], [0.465, -0.07], [0.62, 0.0]])
	_add_track(run, HL, [[0.0, 0.0], [0.155, -0.07], [0.31, 0.0], [0.465, 0.085], [0.62, 0.0]])
	_add_track(run, HR, [[0.0, 0.0], [0.155, 0.085], [0.31, 0.0], [0.465, -0.07], [0.62, 0.0]])
	_add_track(run, WL, [[0.0, 0.0], [0.155, 0.16], [0.31, 0.0], [0.465, -0.08], [0.62, 0.0]])
	_add_track(run, WR, [[0.0, 0.0], [0.155, -0.16], [0.31, 0.0], [0.465, 0.08], [0.62, 0.0]])
	_add_track(run, AL, [[0.0, 0.0], [0.155, 0.12], [0.31, 0.0], [0.465, -0.12], [0.62, 0.0]])
	_add_track(run, AR, [[0.0, 0.0], [0.155, -0.04], [0.31, 0.0], [0.465, 0.04], [0.62, 0.0]])
	_add_track(run, ST, [[0.0, 0.0], [0.155, 0.03], [0.31, 0.0], [0.465, -0.02], [0.62, 0.0]])
	_add_track(run, orb_glow, [[0.0, Vector2(0.95, 0.95)], [0.155, Vector2(1.06, 1.06)], [0.31, Vector2(0.96, 0.96)], [0.465, Vector2(1.04, 1.04)], [0.62, Vector2(0.95, 0.95)]])
	_add_track(run, orb_glow, [[0.0, Color(1, 1, 1, 0.84)], [0.155, Color(1, 1, 1, 0.93)], [0.31, Color(1, 1, 1, 0.84)], [0.465, Color(1, 1, 1, 0.92)], [0.62, Color(1, 1, 1, 0.84)]], false)
	_add_track(run, flash_overlay, [[0.0, Color(1, 1, 1, 0.0)], [0.62, Color(1, 1, 1, 0.0)]], false)

	# ---------------- cast (0.9s one-shot) ----------------
	var cast := _make_anim("cast", 0.9, false)
	_add_track(cast, AR, [[0.0, 0.0], [0.18, -0.30], [0.45, -0.34], [0.70, -0.10], [0.9, 0.0]])
	_add_track(cast, ST, [[0.0, 0.0], [0.18, -0.18], [0.45, -0.22], [0.70, -0.05], [0.9, 0.0]])
	_add_track(cast, T, [[0.0, 0.0], [0.18, -0.06], [0.45, -0.08], [0.70, -0.02], [0.9, 0.0]])
	_add_track(cast, HD, [[0.0, 0.0], [0.18, 0.06], [0.45, 0.08], [0.70, 0.02], [0.9, 0.0]])
	_add_track(cast, HL, [[0.0, 0.0], [0.18, 0.12], [0.45, 0.16], [0.70, 0.05], [0.9, 0.0]])
	_add_track(cast, HR, [[0.0, 0.0], [0.18, -0.12], [0.45, -0.16], [0.70, -0.05], [0.9, 0.0]])
	_add_track(cast, SK, [[0.0, 0.0], [0.18, 0.10], [0.45, 0.14], [0.70, 0.04], [0.9, 0.0]])
	_add_track(cast, WL, [[0.0, 0.0], [0.18, 0.22], [0.45, 0.28], [0.70, 0.10], [0.9, 0.0]])
	_add_track(cast, WR, [[0.0, 0.0], [0.18, -0.22], [0.45, -0.28], [0.70, -0.10], [0.9, 0.0]])
	_add_track(cast, AL, [[0.0, 0.0], [0.18, -0.10], [0.45, -0.14], [0.70, -0.04], [0.9, 0.0]])
	_add_track(cast, orb_glow, [[0.0, Vector2(0.95, 0.95)], [0.18, Vector2(1.15, 1.15)], [0.45, Vector2(1.35, 1.35)], [0.70, Vector2(1.12, 1.12)], [0.9, Vector2(0.95, 0.95)]])
	_add_track(cast, orb_glow, [[0.0, Color(1, 1, 1, 0.85)], [0.18, Color(1, 0.95, 1, 1.0)], [0.45, Color(1, 1, 1, 1.0)], [0.70, Color(1, 1, 1, 0.95)], [0.9, Color(1, 1, 1, 0.85)]], false)
	_add_track(cast, flash_overlay, [[0.0, Color(1, 1, 1, 0.0)], [0.9, Color(1, 1, 1, 0.0)]], false)

	# ---------------- hit (0.5s one-shot) ----------------
	var hit := _make_anim("hit", 0.5, false)
	_add_track(hit, H, [[0.0, HIPS_POS], [0.08, HIPS_POS + Vector2(-4.0, 2.0)], [0.20, HIPS_POS + Vector2(-2.0, 0.5)], [0.35, HIPS_POS + Vector2(0, -1.0)], [0.5, HIPS_POS]])
	_add_track(hit, T, [[0.0, 0.0], [0.08, -0.12], [0.20, -0.08], [0.35, 0.03], [0.5, 0.0]])
	_add_track(hit, HD, [[0.0, 0.0], [0.08, 0.14], [0.20, 0.08], [0.35, -0.03], [0.5, 0.0]])
	_add_track(hit, HL, [[0.0, 0.0], [0.08, 0.22], [0.20, 0.16], [0.35, -0.05], [0.5, 0.0]])
	_add_track(hit, HR, [[0.0, 0.0], [0.08, -0.24], [0.20, -0.18], [0.35, 0.05], [0.5, 0.0]])
	_add_track(hit, SK, [[0.0, 0.0], [0.08, -0.12], [0.20, -0.08], [0.35, 0.03], [0.5, 0.0]])
	_add_track(hit, WL, [[0.0, 0.0], [0.08, 0.25], [0.20, 0.18], [0.35, 0.04], [0.5, 0.0]])
	_add_track(hit, WR, [[0.0, 0.0], [0.08, -0.25], [0.20, -0.18], [0.35, -0.04], [0.5, 0.0]])
	_add_track(hit, orb_glow, [[0.0, Vector2(0.95, 0.95)], [0.08, Vector2(0.60, 0.60)], [0.20, Vector2(0.85, 0.85)], [0.35, Vector2(0.92, 0.92)], [0.5, Vector2(0.95, 0.95)]])
	_add_track(hit, orb_glow, [[0.0, Color(1, 1, 1, 0.85)], [0.08, Color(1, 1, 1, 0.35)], [0.20, Color(1, 1, 1, 0.70)], [0.35, Color(1, 1, 1, 0.80)], [0.5, Color(1, 1, 1, 0.85)]], false)
	_add_track(hit, flash_overlay, [[0.0, Color(1, 1, 1, 0.0)], [0.06, Color(1, 1, 1, 0.88)], [0.18, Color(1, 1, 1, 0.38)], [0.32, Color(1, 1, 1, 0.0)], [0.5, Color(1, 1, 1, 0.0)]], false)

	anim_player.play("idle")


func play_anim(anim_name: String, restart: bool = true) -> void:
	if not built or anim_player == null:
		return
	if not anim_player.has_animation(anim_name):
		return
	anim_player.play(anim_name)
	if restart:
		anim_player.seek(0.0, true)


func set_anim_speed(speed: float) -> void:
	if anim_player != null:
		anim_player.speed_scale = clampf(speed, 0.25, 2.5)


func get_anim_length(anim_name: String) -> float:
	if anim_player != null and anim_player.has_animation(anim_name):
		return anim_player.get_animation(anim_name).length
	return 0.0


## Subtle continuous aim lean for the active view (degrees relative to its bin key).
func set_aim_residual(delta_deg: float) -> void:
	if not built:
		return
	var d: float = clampf(delta_deg, -24.0, 24.0)
	var torso_aim: Bone2D = bones["torso_aim"]
	var head_aim: Bone2D = bones["head_aim"]
	torso_aim.position = Vector2(d * 0.10, 0.0)
	torso_aim.rotation = deg_to_rad(d * 0.08)
	head_aim.position = Vector2(d * 0.04, 0.0)
	head_aim.rotation = deg_to_rad(-d * 0.05)


func get_leg_motion_probe() -> Dictionary:
	## Lightweight read-only state for tests / QA.
	if not built:
		return {}
	return {
		"leg_left_rot": float(bones["leg_left"].rotation),
		"leg_right_rot": float(bones["leg_right"].rotation),
		"leg_left_pos": (bones["leg_left"] as Bone2D).position,
		"leg_right_pos": (bones["leg_right"] as Bone2D).position,
	}
