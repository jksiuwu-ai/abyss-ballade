extends SceneTree
## Gate test for the redesigned enemy rigs (EnemyRig25D + per-species 2D layered Polygon2D rigs
## with the convex polygon base integrated):
## - all 11 enemy identities build through EnemyRig25D: own 2D rig script / skeleton parts,
##   SubViewport (512, boss/miniboss 768) -> billboard Sprite3D (ModelPivot/MonsterSprite)
## - base polygon mechanism is owned by the rig: EnemyRig25D.compute_base_polygon() matches
##   enemy.base_polygon_local and the BasePolygon visual layers (EnemyBaseVisual) exactly
## - BasePolygon is attached to the host (not the bob pivot); bob/windup never moves the base
## - every species animates (idle vs windup/move transforms differ), flash + accent propagate
## - boss phase switches accent on rig glow + base; pool/reactivate toggles viewport update
## Usage: godot --headless --path . --script res://tools/test_enemy_poly_visual.gd

const Data = preload("res://scripts/combat/combat_data.gd")

const SPECIES := {
	"mireling": {"species": "mireling", "variant": "", "kind": "mireling", "vp": 512, "base": 4, "parts": ["ShadowBase", "Body", "Head", "ArmL", "ArmR", "Club", "LegL", "LegR"], "min_polys": 60},
	"skitter": {"species": "skitter", "variant": "", "kind": "skitter", "vp": 512, "base": 4, "parts": ["ShadowBase", "LegL0", "LegL1", "LegL2", "LegR0", "LegR1", "LegR2", "SpineRidge", "Carapace", "Head", "MandibleL", "MandibleR"], "min_polys": 60},
	"brute": {"species": "brute", "variant": "", "kind": "brute", "vp": 512, "base": 4, "parts": ["ShadowBase", "Torso", "Head", "Crown", "ShoulderL", "ShoulderR", "ArmL", "ArmR", "LegL", "LegR", "BackSpires"], "min_polys": 60},
	"thorncast": {"species": "thorncast", "variant": "", "kind": "thorncast", "vp": 512, "base": 4, "parts": ["ShadowBase", "Cloak", "Hood", "Staff", "SeedOrb", "ArmL", "ArmR"], "min_polys": 55},
	"gloamjelly": {"species": "gloamjelly", "variant": "gloam", "kind": "jelly", "vp": 512, "base": 4, "parts": ["ShadowBase", "Tendril0", "Bell", "Skirt", "Crown"], "min_polys": 50},
	"motejelly": {"species": "motejelly", "variant": "mote", "kind": "jelly", "vp": 512, "base": 4, "parts": ["ShadowBase", "Tendril0", "Bell", "Skirt", "Crown"], "min_polys": 36},
	"sporevent": {"species": "sporevent", "variant": "", "kind": "sporevent", "vp": 512, "base": 3, "parts": ["ShadowBase", "Roots", "Stem", "Cap", "Vent", "PodL", "PodR", "SporePuff0"], "min_polys": 60},
	"sporeling": {"species": "sporeling", "variant": "", "kind": "sporeling", "vp": 512, "base": 4, "parts": ["ShadowBase", "Body", "Cap", "Sprout", "SporePuff", "LegL", "LegR", "ArmL", "ArmR"], "min_polys": 36},
	"gravemaw": {"species": "gravemaw", "variant": "", "kind": "gravemaw", "vp": 768, "base": 4, "parts": ["ShadowBase", "Skull", "Jaw", "MawCore", "CrystalCrown", "ClawL", "ClawR", "TendrilL0", "TendrilR0"], "min_polys": 100},
	"bog_tyrant": {"species": "brute", "variant": "tyrant", "kind": "brute", "vp": 768, "base": 6, "parts": ["ShadowBase", "Torso", "Head", "Crown", "ShoulderL", "ShoulderR", "ArmL", "ArmR", "BackSpires"], "min_polys": 60},
	"thorn_oracle": {"species": "thorncast", "variant": "oracle", "kind": "thorncast", "vp": 768, "base": 6, "parts": ["ShadowBase", "Cloak", "Hood", "Staff", "SeedOrb", "Halo", "OracleOrb0", "OracleOrb1", "OracleOrb2"], "min_polys": 70},
}

var _scene
var _combat
var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	_run()


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("PASS ", label, ((" | " + detail) if detail != "" else ""))
	else:
		_fail += 1
		print("FAIL ", label, ((" | " + detail) if detail != "" else ""))


func _near(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) <= eps


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _spawn(kind: String):
	var opts: Dictionary = {"with_fx": false, "director_spawn": false}
	if Data.MINIBOSS_DEFS.has(kind):
		opts["custom_def"] = Data.miniboss_def(kind)
	var e = _combat._spawn_enemy(kind, 0.0, -4.0, opts)
	if e != null:
		e.set_process(false)
		e.position = Vector3(0.0, 0.0, -4.0)
	return e


func _transform_sig(vis) -> float:
	var acc: float = 0.0
	for n in vis._reg_nodes:
		if is_instance_valid(n):
			acc += n.position.x * 0.013 + n.position.y * 0.017 + n.rotation * 3.1 + n.scale.x * 0.7 + n.scale.y * 1.3
	acc += vis._root.scale.x * 0.5
	return acc


func _run() -> void:
	var packed: PackedScene = load("res://scenes/combat/combat_scene.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(4)
	_combat = _scene
	_combat.start_run("wanderer")
	_combat.set_layout_mode("fixed")
	_combat.stage_director.set_director_paused(true)
	await _frames(3)

	var palette_sigs := {}
	var layout_sigs := {}
	var flashes_ok := true
	var anim_ok := true
	var anim_detail := ""
	var base_ok := true
	var base_detail := ""
	var viewports_ok := true
	var parts_ok := true
	var parts_detail := ""

	for kind in SPECIES.keys():
		var spec: Dictionary = SPECIES[kind]
		var e = _spawn(str(kind))
		_check(e != null, "spawn_%s" % str(kind))
		if e == null:
			continue
		var rig = e._rig
		var rig_ok: bool = rig != null and rig is EnemyRig25D and rig == e.get_node_or_null("EnemyRig")
		_check(rig_ok, "rig_node_owned_%s" % str(kind))
		if not rig_ok:
			continue
		# --- visual pipeline ---
		var spr = e.get_node_or_null("ModelPivot/MonsterSprite")
		var vp = e.get_node_or_null("PolyViewport")
		var vis = e.get_node_or_null("PolyViewport/PolyVisual")
		var pipe_ok: bool = (
			spr != null and spr is Sprite3D and spr.texture is ViewportTexture and spr.billboard == BaseMaterial3D.BILLBOARD_ENABLED
			and not spr.shaded and spr.double_sided and spr.visible
			and vp != null and vp is SubViewport and vp.size == Vector2i(int(spec.vp), int(spec.vp)) and vp.transparent_bg
			and vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS
			and vis != null and vis is EnemyRig2DBase and vis.built
		)
		_check(pipe_ok, "species_viewport_sprite_rig_%s" % str(kind), "vp=%s" % (str(vp.size) if vp != null else "null"))
		viewports_ok = viewports_ok and spr != null and spr.texture is ViewportTexture and vp != null and vp.transparent_bg
		if vis == null:
			continue
		_check(vis.rig_kind == str(spec.kind) and str(rig.species_key) == str(spec.species) and str(rig.variant) == str(spec.variant), "species_rig_mapping_%s" % str(kind), "%s/%s/%s" % [str(vis.rig_kind), str(rig.species_key), str(rig.variant)])
		var polys: int = int(vis.count_polygons())
		_check(polys >= int(spec.min_polys), "species_polygon_budget_%s" % str(kind), "polys=%d min=%d" % [polys, int(spec.min_polys)])
		var dp: Array = vis.direct_parts()
		var missing := []
		for pn in spec.parts:
			if not dp.has(pn):
				missing.append(str(pn))
		if not missing.is_empty():
			parts_ok = false
			parts_detail += "%s missing %s; " % [str(kind), str(missing)]
		layout_sigs[str(dp)] = true
		palette_sigs[(vis.palette["metal_mid"] as Color).to_html() + "|" + (vis.palette["cloth_dark"] as Color).to_html()] = true

		# --- integrated base polygon ---
		var def = e.definition
		var fw: float = float(e.footprint_tiles.x) * float(e.visual_scale) * float(Data.TILE_WIDTH)
		var fd: float = float(e.footprint_tiles.y) * float(e.visual_scale) * float(Data.TILE_WIDTH)
		var bp_poly: PackedVector2Array = EnemyRig25D.compute_cell_polygon(def.footprint_cells, def.base_form, float(Data.TILE_WIDTH))
		var base_node = e.get_node_or_null("BasePolygon")
		var ok: bool = (
			base_node != null and base_node == e._base_visual and base_node.get_parent() == e
			and e._base_visual != null and e._base_visual.built and e._base_visual.get_parent() == e
			and e._base_visual.count_base_meshes() == (2 if str(kind) == "thorn_oracle" else 1)
			and e.base_polygon_local == e._rig.base_polygon_local
			and e.base_polygon_local == bp_poly
			and e._base_visual.polygon == e.base_polygon_local
			and e.base_polygon_local.size() == int(spec.base)
			and e.base_shape_kind == str(def.base_form)
		)
		if not ok:
			base_ok = false
			base_detail += "%s(base=%d want=%d, rig_eq=%s, parent=%s); " % [str(kind), e.base_polygon_local.size(), int(spec.base), str(e.base_polygon_local == e._rig.base_polygon_local), str(base_node.get_parent().name if base_node != null else "null")]
		# BasePolygon must not be a descendant of the bob pivot ModelPivot.
		var node_walk: Node = base_node
		var under_pivot := false
		while node_walk != null:
			if node_walk == e._pivot:
				under_pivot = true
			node_walk = node_walk.get_parent()
		if under_pivot:
			base_ok = false
			base_detail += "%s base_under_pivot; " % str(kind)

		# --- animation, flash, accent ---
		e._anim_t = 0.55
		e._update_visual(0.0, 0.0, 1.0, true)
		var sig_idle: float = _transform_sig(vis)
		var base_y0: float = e._base_visual.position.y
		e._pivot.position = Vector3(0.0, 0.42, 0.0)
		if not _near(e._base_visual.position.y, base_y0, 0.0001):
			base_ok = false
			base_detail += "%s base_moved_with_pivot; " % str(kind)
		e._update_visual(0.0, 1.0, 1.0, false)
		e._anim_t = 0.9
		e._update_visual(0.016, 1.0, 1.0, false)
		var sig_move: float = _transform_sig(vis)
		e._lunge_left = 0.2
		e._hit_punch = 0.8
		e._update_visual(0.016, 1.0, 1.0, false)
		var sig_hit: float = _transform_sig(vis)
		if absf(sig_move - sig_idle) < 0.02 and absf(sig_hit - sig_idle) < 0.02:
			anim_ok = false
			anim_detail += "%s static; " % str(kind)
		e._lunge_left = 0.0
		e._hit_punch = 0.0
		e._update_visual(0.0, 0.0, 1.0, true)
		# every rig exposes at least one glow polygon that follows set_accent
		if vis._glow_polys.size() < 1:
			flashes_ok = false
		vis.set_accent(Color("#ff22aa"))
		if not (vis._glow_polys[0].color as Color).is_equal_approx(Color("#ff22aa")):
			flashes_ok = false
		vis.set_flash(0.7)
		if not _near(float(vis._flash_value), 0.7, 0.01):
			flashes_ok = false
		vis.set_flash(0.0)
		# restore accent colour
		vis.set_accent(e.accent_color)
		e.queue_free()
		await _frames(1)

	_check(parts_ok, "species_skeleton_parts_present", parts_detail)
	_check(base_ok, "rig_owns_base_polygon_and_base_visual_matches", base_detail)
	_check(anim_ok, "every_species_rig_animates_states", anim_detail)
	_check(flashes_ok, "flash_and_accent_propagate_to_rig_glow_polys")
	_check(layout_sigs.size() >= 9, "nine_distinct_skeleton_layouts_across_species", str(layout_sigs.size()))
	_check(palette_sigs.size() >= 8, "palettes_differ_across_species", str(palette_sigs.size()))
	_check(viewports_ok, "all_species_sprites_use_viewport_textures")

	# Boss / miniboss special checks.
	var gm = _spawn("gravemaw")
	_check(gm != null and gm.get_node("PolyViewport").size == Vector2i(768, 768), "boss_gravemaw_viewport_768")
	if gm != null:
		var vis_gm = gm.get_node("PolyViewport/PolyVisual")
		_check(vis_gm.rig_kind == "gravemaw" and vis_gm.direct_parts().has("Jaw") and vis_gm.direct_parts().has("MawCore") and vis_gm.direct_parts().has("CrystalCrown"), "gravemaw_maw_jaw_crown_parts")
		gm._apply_boss_phase_visual({"core_color": Color("#ff22aa")})
		_check(vis_gm._accent.is_equal_approx(Color("#ff22aa")) and gm._base_visual.accent_color.is_equal_approx(Color("#ff22aa")), "boss_phase_accent_updates_rig_and_base")
		var has_maw_glow := false
		for p in vis_gm._glow_polys:
			if (p.color as Color).is_equal_approx(Color("#ff22aa")):
				has_maw_glow = true
		_check(has_maw_glow and gm._rig.base_polygon_local == gm.base_polygon_local, "boss_phase_accent_reaches_glow_polys_and_polygon_matches")
		gm.queue_free()
		await _frames(1)
	var ty = _spawn("bog_tyrant")
	var orc = _spawn("thorn_oracle")
	_check(ty != null and ty._rig.variant == "tyrant" and ty.get_node("PolyViewport").size == Vector2i(768, 768), "bog_tyrant_variant_rig_768")
	var ty_crown = ty.get_node("PolyViewport/PolyVisual")._find("CrownGold") if ty != null else null
	_check(ty_crown != null, "bog_tyrant_golden_crown_geometry")
	_check(orc != null and orc._rig.variant == "oracle" and orc.get_node("PolyViewport").size == Vector2i(768, 768), "thorn_oracle_variant_rig_768")
	var orc_mask = orc.get_node("PolyViewport/PolyVisual")._find("OracleMask") if orc != null else null
	_check(orc_mask != null and orc.get_node("PolyViewport/PolyVisual")._find("HaloRing") != null, "thorn_oracle_mask_and_halo_geometry")
	if ty != null:
		ty.queue_free()
	if orc != null:
		orc.queue_free()
	await _frames(1)

	# Pool / reactivate viewport update.
	var e_pool = _spawn("mireling")
	if e_pool != null:
		e_pool.prepare_for_pool()
		_check(e_pool.get_node("PolyViewport").render_target_update_mode == SubViewport.UPDATE_DISABLED, "pool_disables_viewport_update")
		e_pool.reactivate("mireling", _combat)
		_check(e_pool.get_node("PolyViewport").render_target_update_mode == SubViewport.UPDATE_ALWAYS and e_pool.get_node_or_null("PolyViewport/PolyVisual") != null and e_pool.get_node_or_null("ModelPivot/MonsterSprite") != null, "reactivate_reenables_viewport_and_visual")
		e_pool.queue_free()
		await _frames(1)

	_combat.queue_free()
	await _frames(2)
	print("ENEMY_POLY_TEST_DONE pass=%d fail=%d" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
