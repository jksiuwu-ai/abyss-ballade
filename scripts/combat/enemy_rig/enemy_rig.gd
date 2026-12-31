class_name EnemyRig25D
extends Node
## Unified enemy rig (all 11 enemy identities).
## Owns:
##  - the convex ground-base polygon mechanism: compute_base_polygon() produces
##    base_polygon_local exactly as the gameplay collision/aim-preview expect, and the
##    rig builds the 3D `BasePolygon` (EnemyBaseVisual) from that same polygon;
##  - the per-species 2D layered Polygon2D rig (SubViewport 512 / boss 768 -> billboard Sprite3D);
##  - the blob shadow, attack telegraph ring and boss phase glow.
## Visual nodes are attached to the host enemy so the established scene paths
## (ModelPivot/MonsterSprite, PolyViewport/PolyVisual, BasePolygon) remain valid.

const PixelArt = preload("res://scripts/combat/pixel_art.gd")
const EnemyBaseVisual = preload("res://scripts/combat/enemy_base_visual.gd")
const HitShape = preload("res://scripts/combat/hit_shape.gd")

const RIG_MIRELING := preload("res://scripts/combat/enemy_rig/rig_mireling.gd")
const RIG_SKITTER := preload("res://scripts/combat/enemy_rig/rig_skitter.gd")
const RIG_BRUTE := preload("res://scripts/combat/enemy_rig/rig_brute.gd")
const RIG_THORNCAST := preload("res://scripts/combat/enemy_rig/rig_thorncast.gd")
const RIG_JELLY := preload("res://scripts/combat/enemy_rig/rig_jelly.gd")
const RIG_SPOREVENT := preload("res://scripts/combat/enemy_rig/rig_sporevent.gd")
const RIG_SPORELING := preload("res://scripts/combat/enemy_rig/rig_sporeling.gd")
const RIG_GRAVEMAW := preload("res://scripts/combat/enemy_rig/rig_gravemaw.gd")
const EnemyFlipbook = preload("res://scripts/combat/enemy_rig/enemy_flipbook.gd")

var host_ref: Node3D = null
var model_pivot: Node3D = null
var viewport: SubViewport = null
var visual = null
var sprite: Sprite3D = null
var sprite_tex: Texture2D = null
var base_visual: EnemyBaseVisual = null
var shadow: MeshInstance3D = null
var telegraph_ring: MeshInstance3D = null
var telegraph_mat: StandardMaterial3D = null
var phase_glow: Sprite3D = null
var phase_glow_base: Color = Color(1, 1, 1, 0.55)

var base_polygon_local: PackedVector2Array = PackedVector2Array()
var base_shape_kind: String = "rect"
var base_size: Vector2 = Vector2.ZERO
var poly_px: int = 512
var tex_world_w: float = 2.0
var tex_world_h: float = 2.0
var visual_top_y: float = 2.0
var species_key: String = ""
var variant: String = ""
var built: bool = false


## Convex ground-base polygon for ball bounces / aim preview / BasePolygon visual.
## Guaranteed to fit inside the enemy footprint rectangle (same clamp as before).
static func compute_base_polygon(shape_kind: String, size_hint: Vector2, fw_world: float, fd_world: float) -> Dictionary:
	var kind := HitShape.normalize_kind(shape_kind)
	if kind == HitShape.KIND_CIRCLE:
		kind = HitShape.KIND_RECT
	var size: Vector2 = size_hint
	if size.x <= 0.01 or size.y <= 0.01:
		size = Vector2(fw_world, fd_world) * 0.62
	var poly: PackedVector2Array = HitShape.local_polygon(kind, size)
	if poly.size() < 3:
		kind = HitShape.KIND_RECT
		poly = HitShape.local_polygon(kind, size)
	var ext: Vector2 = HitShape.polygon_extents(poly)
	var lim_x: float = maxf(0.05, fw_world * 0.5 - 0.02)
	var lim_z: float = maxf(0.05, fd_world * 0.5 - 0.02)
	var fit: float = minf(1.0, minf(lim_x / maxf(ext.x, 0.0001), lim_z / maxf(ext.y, 0.0001)))
	if fit < 0.9999:
		for i in poly.size():
			poly[i] *= fit
		size *= fit
	return {"kind": kind, "size": size, "polygon": poly}


## Ground-base polygon from a polyomino footprint (cells are (col,row), row 0 = front).
## `form == "triangle"` presents an L-tromino (2x2 minus one cell) as a right triangle
## through the outer corners; other forms use the exact orthogonal cell outline (L shapes
## stay concave). The result is slightly inset and wound CCW-positive in local XZ space.
static func compute_cell_polygon(cells: Array, form: String, tile: float) -> PackedVector2Array:
	if cells.is_empty():
		return PackedVector2Array()
	var mn := Vector2i(999, 999)
	var mx := Vector2i(-999, -999)
	var cell_set: Dictionary = {}
	for c in cells:
		var cc: Vector2i = c
		cell_set[cc] = true
		mn.x = mini(mn.x, cc.x); mn.y = mini(mn.y, cc.y)
		mx.x = maxi(mx.x, cc.x); mx.y = maxi(mx.y, cc.y)
	var bw: int = mx.x - mn.x + 1
	var bh: int = mx.y - mn.y + 1
	var grid_pts: Array = []
	if form == "triangle" and bw == 2 and bh == 2:
		grid_pts = [Vector2i(0, 0), Vector2i(2, 0), Vector2i(0, 2)]
	else:
		# Directed boundary edges, CCW in (col,row) space (interior on the left).
		var edges: Dictionary = {}
		for c3 in cells:
			var cc2: Vector2i = c3
			var rel := Vector2i(cc2.x - mn.x, cc2.y - mn.y)
			if not cell_set.has(Vector2i(cc2.x, cc2.y - 1)):
				edges[Vector2i(rel.x, rel.y)] = Vector2i(rel.x + 1, rel.y)
			if not cell_set.has(Vector2i(cc2.x + 1, cc2.y)):
				edges[Vector2i(rel.x + 1, rel.y)] = Vector2i(rel.x + 1, rel.y + 1)
			if not cell_set.has(Vector2i(cc2.x, cc2.y + 1)):
				edges[Vector2i(rel.x + 1, rel.y + 1)] = Vector2i(rel.x, rel.y + 1)
			if not cell_set.has(Vector2i(cc2.x - 1, cc2.y)):
				edges[Vector2i(rel.x, rel.y + 1)] = Vector2i(rel.x, rel.y)
		if edges.is_empty():
			return PackedVector2Array()
		var start: Vector2i = edges.keys()[0]
		var cur: Vector2i = start
		var guard: int = 0
		while guard <= edges.size():
			grid_pts.append(cur)
			if not edges.has(cur):
				break
			cur = edges[cur]
			guard += 1
			if cur == start:
				break
	var poly := PackedVector2Array()
	for gp in grid_pts:
		var g: Vector2i = gp
		poly.append(Vector2((float(g.x) - float(bw) * 0.5) * tile, (float(bh) * 0.5 - float(g.y)) * tile))
	if poly.size() < 3:
		return PackedVector2Array()
	var inset: Array = Geometry2D.offset_polygon(poly, -0.035, Geometry2D.JOIN_MITER)
	if not inset.is_empty() and PackedVector2Array(inset[0]).size() >= 3:
		poly = PackedVector2Array(inset[0])
	if HitShape.signed_area(poly) < 0.0:
		poly.reverse()
	return poly


## Resolve [script, species_key, variant] for an enemy identity.
static func resolve_species(kind: String, model_id: String) -> Array:
	var key: String = model_id if model_id != "" else kind
	match key:
		"mireling":
			return [RIG_MIRELING, "mireling", ""]
		"skitter":
			return [RIG_SKITTER, "skitter", ""]
		"brute":
			return [RIG_BRUTE, "brute", ("tyrant" if kind == "bog_tyrant" else "")]
		"thorncast":
			return [RIG_THORNCAST, "thorncast", ("oracle" if kind == "thorn_oracle" else "")]
		"gloamjelly":
			return [RIG_JELLY, "gloamjelly", "gloam"]
		"motejelly":
			return [RIG_JELLY, "motejelly", "mote"]
		"sporevent":
			return [RIG_SPOREVENT, "sporevent", ""]
		"sporeling":
			return [RIG_SPORELING, "sporeling", ""]
		"gravemaw":
			return [RIG_GRAVEMAW, "gravemaw", ""]
	return [RIG_MIRELING, "mireling", ""]


func build(host: Node3D, cfg: Dictionary) -> void:
	host_ref = host
	var fw: float = float(cfg.get("fw_world", 2.0))
	var fd: float = float(cfg.get("fd_world", 2.0))
	var fp: Vector2i = cfg.get("footprint_tiles", Vector2i.ONE)
	var accent: Color = cfg.get("accent_color", Color("#ffe35a"))
	var base_col: Color = cfg.get("base_color", Color("#9B6CFF"))
	var use_stone_plate: bool = true # every identity now stands on a CC0-textured base plate
	var base_form: String = str(cfg.get("base_form", "plate"))
	var base_tex: String = str(cfg.get("base_tex", "rock_051"))

	# 1) Polygon base mechanism lives in the rig: outline of the footprint cells
	#    (triangle presentation for the 3-cell L form), same polygon for collision + base mesh.
	var cells_cfg: Array = cfg.get("footprint_cells", [])
	if cells_cfg.is_empty():
		var bp: Dictionary = compute_base_polygon(str(cfg.get("base_shape", "rect")), cfg.get("base_size", Vector2.ZERO), fw, fd)
		base_shape_kind = str(bp["kind"])
		base_size = bp["size"]
		base_polygon_local = bp["polygon"]
	else:
		base_polygon_local = compute_cell_polygon(cells_cfg, base_form, float(cfg.get("tile_width", 1.885714)))
		base_shape_kind = base_form
		base_size = Vector2(fp) * float(cfg.get("tile_width", 1.885714))

	# 2) 2D rig -> billboard Sprite3D. Desktop: live Polygon2D rig inside a transparent
	#    SubViewport. Web (or --flipbook QA): baked flipbook atlas player with the same
	#    update_anim/set_flash/set_accent/reset_state API — no per-enemy render targets.
	var fb_kind: String = str(cfg.get("kind", ""))
	var fb_path: String = EnemyFlipbook.atlas_path_for(fb_kind)
	var use_flipbook: bool = (OS.has_feature("web") or OS.get_cmdline_user_args().has("--flipbook")) and ResourceLoader.exists(fb_path)
	if use_flipbook:
		poly_px = 256
	elif OS.has_feature("web"):
		poly_px = 384 if maxi(fp.x, fp.y) >= 3 else 256
	else:
		poly_px = 768 if maxi(fp.x, fp.y) >= 3 else 512
	model_pivot = Node3D.new()
	model_pivot.name = "ModelPivot"
	host.add_child(model_pivot)

	var resolved: Array = resolve_species(str(cfg.get("kind", "")), str(cfg.get("model_id", "")))
	species_key = str(resolved[1])
	variant = str(resolved[2])
	var rig_script: Script = resolved[0]
	var scale_f: float = float(poly_px) / 512.0
	var rig_opts: Dictionary = {
		"body_color": cfg.get("body_color", Color("#62e36b")),
		"bar_color": cfg.get("bar_color", Color("#7dff8a")),
		"accent_color": accent,
		"base_color": base_col,
		"kind": cfg.get("kind", ""),
		"model_id": cfg.get("model_id", ""),
		"size_class": cfg.get("size_class", ""),
		"is_boss": bool(cfg.get("is_boss", false)),
		"is_elite": bool(cfg.get("is_elite", false)),
		"variant": variant,
	}
	if use_flipbook:
		visual = EnemyFlipbook.new()
		visual.name = "PolyVisual"
		visual.build(rig_opts, scale_f)
		sprite_tex = load(fb_path) as Texture2D
	else:
		viewport = SubViewport.new()
		viewport.name = "PolyViewport"
		viewport.size = Vector2i(poly_px, poly_px)
		viewport.transparent_bg = true
		viewport.disable_3d = true
		viewport.gui_disable_input = true
		viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		host.add_child(viewport)
		visual = rig_script.new()
		visual.name = "PolyVisual"
		visual.scale = Vector2(scale_f, scale_f)
		viewport.add_child(visual)
		visual.build(rig_opts, scale_f)
		sprite_tex = viewport.get_texture()

	sprite = Sprite3D.new()
	sprite.name = "MonsterSprite"
	sprite.texture = sprite_tex
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.double_sided = true
	sprite.centered = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.modulate = Color(1, 1, 1, 1)
	# Draw after any translucent base layers (priority 1..6).
	sprite.render_priority = 7
	if use_flipbook:
		sprite.region_enabled = true
		visual.setup_sprite(sprite)
	model_pivot.add_child(sprite)

	# Content fills 85% of canvas width -> scale so the rig spans the footprint width exactly.
	tex_world_w = fw / 0.85
	var tex_w: float = float(poly_px) if use_flipbook else float(sprite_tex.get_width())
	var tex_h: float = float(poly_px) if use_flipbook else float(sprite_tex.get_height())
	tex_world_h = tex_world_w * tex_h / maxf(1.0, tex_w)
	sprite.pixel_size = tex_world_w / maxf(1.0, tex_w)
	sprite.position = Vector3(0.0, tex_world_h * 0.5 - 0.03 * tex_world_h, 0.0)
	visual_top_y = tex_world_h * 0.97
	if use_stone_plate:
		# Billboard around the feet: tilting the camera no longer swings the feet out
		# in front of the plate. The visual offset lives on the sprite, not ModelPivot.
		sprite.position.y = EnemyBaseVisual.top_y_for(base_form)
		sprite.offset.y = float(poly_px) * 0.46
		visual_top_y += tex_world_h * 0.12 # Keep the crown and windup indicator above the horns.

	# 3) Soft ground shadow (direct child of the host, not the bob pivot).
	shadow = PixelArt.shadow_quad(host, 2.0, 0.035, 0.52)
	shadow.name = "BlobShadow"
	shadow.position = Vector3(0.0, 0.035, 0.0)
	shadow.scale = Vector3(fw * 0.56, 1.0, fd * 0.56)

	# 4) 3D polygon base built by the rig from base_polygon_local (under host, not the bob pivot).
	base_visual = EnemyBaseVisual.new()
	base_visual.name = "BasePolygon"
	host.add_child(base_visual)
	base_visual.build(base_polygon_local, accent, base_col, use_stone_plate, base_form, base_tex)

	# 5) Attack windup telegraph ring.
	telegraph_mat = PixelArt.glow_material("ring", Color(1.0, 0.28, 0.2, 0.0), {"vertex_color": false, "priority": 2})
	telegraph_ring = PixelArt.add_mesh(host, PixelArt.quad_plane(2.0, 2.0), telegraph_mat, Vector3(0, 0.06, 0), Vector3.ZERO, Vector3.ONE, "AttackTelegraph")
	telegraph_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	telegraph_ring.visible = false
	var rr: float = float(cfg.get("ring_radius", 1.2))
	telegraph_ring.scale = Vector3(rr * 1.15, rr * 1.15, rr * 1.15)

	# 6) Boss phase aura glow.
	if bool(cfg.get("is_boss", false)):
		phase_glow = Sprite3D.new()
		phase_glow.name = "PhaseGlow"
		phase_glow.texture = PixelArt.tex("glow_soft")
		phase_glow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		phase_glow.shaded = false
		phase_glow.double_sided = true
		phase_glow.centered = true
		phase_glow.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		phase_glow.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		phase_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		phase_glow.render_priority = 2
		var gsize: float = tex_world_w * (0.42 if str(cfg.get("kind", "")) == "gravemaw" else 0.34)
		phase_glow.pixel_size = gsize / float(maxi(1, phase_glow.texture.get_width()))
		phase_glow.position = Vector3(0.0, tex_world_h * (0.50 if str(cfg.get("kind", "")) == "gravemaw" else 0.47), 0.08)
		phase_glow.modulate = phase_glow_base
		model_pivot.add_child(phase_glow)
	built = true


func update_anim(t: float, move_f: float, sp_m: float, windup_w: float, lunge_w: float, hit_punch: float, spawn_w: float, dead_flag: bool, flash_v: float) -> void:
	if not built:
		return
	if visual != null and is_instance_valid(visual):
		visual.update_anim(t, move_f, sp_m, windup_w, lunge_w, hit_punch, spawn_w, dead_flag)
		visual.set_flash(flash_v)
	if base_visual != null and is_instance_valid(base_visual):
		base_visual.update_visual(t, windup_w, flash_v, spawn_w)


func set_flash(amount: float) -> void:
	if visual != null and is_instance_valid(visual):
		visual.set_flash(amount)
	if base_visual != null and is_instance_valid(base_visual):
		base_visual.set_flash(amount)


func set_accent(col: Color) -> void:
	if visual != null and is_instance_valid(visual):
		visual.set_accent(col)
	if base_visual != null and is_instance_valid(base_visual):
		base_visual.set_accent(col)


func set_boss_phase(phase_index: int, core_col: Color) -> void:
	set_accent(core_col)
	if visual != null and is_instance_valid(visual):
		visual.set_phase(phase_index)
	if phase_glow != null:
		phase_glow.modulate = Color(core_col.r, core_col.g, core_col.b, phase_glow_base.a)


func set_viewport_active(active: bool) -> void:
	if viewport == null:
		return
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED


func reset_state() -> void:
	if visual != null and is_instance_valid(visual):
		visual.reset_state()
	if base_visual != null and is_instance_valid(base_visual):
		base_visual.reset_state()


func base_polygon() -> PackedVector2Array:
	return base_polygon_local
