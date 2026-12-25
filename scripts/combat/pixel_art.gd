extends RefCounted
## Procedural texture + low-poly mesh helpers.
## CC0-first policy (docs/reference/art_asset_policy.md): scene surfaces use the CC0 ambientCG
## PBR sets via CC0Materials and VFX aliases (glow_soft/spark/flame/crack/smoke/...) resolve to
## the CC0 Kenney Particle Pack sprites. What remains procedural here is gameplay readability
## art (telegraph rings, blob shadows, orb sprites) and legacy fallbacks kept for tests.

static var _tex_cache: Dictionary = {}

const C_INK := Color("#08091a")
const C_WHITE := Color("#f4f1e8")


static func _hash(x: int, y: int, seed: int = 0) -> int:
	var n: int = x * 374761393 + y * 668265263 + seed * 144665 + 1013904223
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return n & 0x7fffffff


static func _new_img(w: int, h: int) -> Image:
	return Image.create(w, h, false, Image.FORMAT_RGBA8)


static func _finish(img: Image, mipmaps: bool = true) -> ImageTexture:
	if mipmaps:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## CC0-first: VFX aliases (glow/spark/flame/smoke/...) resolve to the Kenney Particle Pack
## sprites in assets/cc0/vfx/kenney via CC0Materials; remaining gameplay sprites stay procedural.
static func tex(name: String) -> Texture2D:
	if _tex_cache.has(name):
		return _tex_cache[name]
	var cc0_tex: Texture2D = CC0Materials.vfx_for_alias(name)
	if cc0_tex != null:
		_tex_cache[name] = cc0_tex
		return cc0_tex
	var img: Image
	match name:
		"floor":
			img = _make_floor(false)
		"floor_center":
			img = _make_floor(true)
		"rock":
			img = _make_rock()
		"stone":
			img = _make_stone()
		"speckle":
			img = _make_speckle(17)
		"speckle_dark":
			img = _make_speckle(29)
		"glow_soft":
			img = _make_glow_soft()
		"spark":
			img = _make_spark()
		"ring":
			img = _make_ring()
		"shadow":
			img = _make_shadow()
		"crack":
			img = _make_crack()
		"flame":
			img = _make_flame()
		"orb_amber", "orb_tide", "orb_ember", "orb_volt", "orb_small", "orb_serrated", "orb_frost", "orb_venom", "orb_spark", "orb_heavy", "orb_brood", "orb_bomb", "orb_cinderfang", "orb_hoarfang", "orb_sparkhive", "orb_siegebreaker", "orb_rimebite", "orb_pyrebloom":
			img = _make_orb(name)
		"banner":
			img = _make_banner()
		_:
			img = _make_placeholder()
	var t: ImageTexture = _finish(img, name != "spark")
	_tex_cache[name] = t
	return t


## True when the texture id resolves to a CC0 raster sprite (smooth filtering, no pixel grid).


## All procedural textures are authored at +50% linear resolution (total pixels x2.25).
## UV repeats are unchanged so the extra texels simply add finer pixel detail.
static func _upscale_nearest_15(src: Image, new_w: int, new_h: int) -> Image:
	var out := Image.create(new_w, new_h, false, Image.FORMAT_RGBA8)
	var sw: int = src.get_width()
	var sh: int = src.get_height()
	for y in new_h:
		for x in new_w:
			var sx: int = clampi(int(float(x) * float(sw) / float(new_w)), 0, sw - 1)
			var sy: int = clampi(int(float(y) * float(sh) / float(new_h)), 0, sh - 1)
			out.set_pixel(x, y, src.get_pixel(sx, sy))
	return out


static func _make_placeholder() -> Image:
	var img := _new_img(12, 12)
	img.fill(Color(1, 0, 1, 1))
	return img


## Jagged radial crack decal used when an enemy's base slab breaks on death. 64 -> 96px.
static func _make_crack() -> Image:
	var n: int = 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var raw_branches: Array = [
		[Vector2(32, 34), Vector2(27, 27), Vector2(34, 19), Vector2(29, 8), Vector2(25, 2)],
		[Vector2(32, 34), Vector2(40, 28), Vector2(44, 18), Vector2(54, 12)],
		[Vector2(32, 34), Vector2(22, 38), Vector2(14, 34), Vector2(3, 40)],
		[Vector2(32, 34), Vector2(38, 41), Vector2(48, 44), Vector2(60, 54)],
		[Vector2(32, 34), Vector2(30, 45), Vector2(36, 54), Vector2(33, 63)],
		[Vector2(34, 19), Vector2(44, 22), Vector2(50, 20)],
		[Vector2(38, 41), Vector2(44, 52), Vector2(52, 63)],
	]
	for raw_br in raw_branches:
		var br: Array = []
		for q in raw_br:
			br.append((q as Vector2) * 1.5)
		for i in range(br.size() - 1):
			var a: Vector2 = br[i]
			var b: Vector2 = br[i + 1]
			var steps: int = maxi(3, int(ceil(a.distance_to(b) * 1.4)))
			for s in steps + 1:
				var p: Vector2 = a.lerp(b, float(s) / float(steps))
				var px: int = clampi(int(round(p.x)), 1, n - 2)
				var py: int = clampi(int(round(p.y)), 1, n - 2)
				img.set_pixel(px, py, Color(1.0, 0.94, 1.0, 1.0))
				for off in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
					var qx: int = clampi(px + int(off.x), 0, n - 1)
					var qy: int = clampi(py + int(off.y), 0, n - 1)
					var cur: Color = img.get_pixel(qx, qy)
					if cur.a < 0.3:
						img.set_pixel(qx, qy, Color(0.92, 0.72, 1.0, 0.42))
	return img


## Flagstone floor 32 -> 48px (same 2-period world tile).
static func _make_floor(center: bool) -> Image:
	var img := _new_img(48, 48)
	var pal_normal: Array[Color] = [
		Color("#272b47"), Color("#2e3352"), Color("#353b5d"), Color("#30365a"), Color("#3b4267")
	]
	var pal_center: Array[Color] = [
		Color("#333753"), Color("#3b3f5e"), Color("#444968"), Color("#3a3d5c"), Color("#4a4d70")
	]
	var pal: Array[Color] = pal_center if center else pal_normal
	var grout := Color("#13152a") if center else Color("#101223")
	var moss := Color("#1d4a58")
	var glow_gold := Color("#6e5a35")
	var stone_w: int = 24 if center else 12
	for y in 48:
		for x in 48:
			var row: int = y / 12
			var off: int = (row % 2) * (stone_w / 2)
			var xo: int = (x + off) % 48
			var cell: int = xo / stone_w
			var lx: int = xo % stone_w
			var ly: int = y % 12
			var h: int = _hash(cell, row, 3 if center else 11)
			var col: Color = pal[h % pal.size()]
			if lx == 0 or ly == 0:
				col = grout
				# sparse teal moss creeping through the grout
				if _hash(x / 3, y / 3, 23) % 13 == 0:
					col = moss
			else:
				if lx == 1 and ly == 1:
					col = col.lightened(0.16)
				elif lx == stone_w - 1 or ly == 11:
					col = col.darkened(0.2)
				elif ly == 1 and (lx == 3 or lx == stone_w - 3):
					col = col.lightened(0.07)
				var h2: int = _hash(x, y, 5)
				if h2 % 19 == 0:
					col = col.lightened(0.10)
				if h2 % 29 == 0:
					col = col.darkened(0.13)
				# fine bevel highlight along the top-left stone edge
				if (lx == 2 and ly < 10) or (ly == 2 and lx < stone_w - 2):
					col = col.lightened(0.045)
				# a few cracked flagstones
				if h % 5 == 0 and ((lx == 6 and (ly == 3 or ly == 4)) or (lx == 7 and ly == 5) or (lx == 8 and ly == 6) or (lx == 9 and ly == 7)):
					col = col.darkened(0.28)
				if h % 7 == 0 and (lx == 5 and ly == 8):
					col = col.darkened(0.18)
				if center and h % 7 == 0 and ly == 6 and (lx == 4 or lx == 5 or lx == 6):
					col = glow_gold
			img.set_pixel(x, y, col)
	return img


## Rock strata texture 32 -> 48px.
static func _make_rock() -> Image:
	var img := _new_img(48, 48)
	for y in 48:
		for x in 48:
			# neutral lavender-grey strata: vertex colours tint this in the cliffs
			var band: int = _hash(x / 6, y / 12, 7) % 5
			var v: float = 0.70 + 0.055 * float(band)
			var col := Color(v * 0.93, v * 0.91, v * 1.05)
			if y % 12 == 0:
				col = col.darkened(0.34)
			elif y % 12 <= 2 and _hash(x / 3, y, 9) % 3 == 0:
				col = col.darkened(0.2)
			var h: int = _hash(x, y, 31)
			if h % 11 == 0:
				col = col.lightened(0.16)
			elif h % 17 == 0:
				col = col.darkened(0.15)
			# diagonal crack lines
			if (x + y * 2) % 34 == 0 and _hash(x / 4, y / 4, 4) % 2 == 0:
				col = col.darkened(0.3)
			# tiny lichen / moss pixels
			if _hash(x / 3, y / 3, 19) % 23 == 0:
				col = Color("#4f8774").lerp(col, 0.25)
			img.set_pixel(x, y, col)
	return img


## Cut-stone texture 16 -> 24px.
static func _make_stone() -> Image:
	var img := _new_img(24, 24)
	for y in 24:
		for x in 24:
			var v: float = 0.78 + 0.04 * float(_hash(x / 3, y / 3, 3) % 5)
			var col := Color(v, v * 0.97, v * 1.06)
			if x == 0 or y == 0 or x == 12 or y == 12:
				col = col.darkened(0.28)
			if (x == 1 or x == 13) and (y == 1 or y == 13):
				col = col.lightened(0.16)
			if _hash(x, y, 41) % 17 == 0:
				col = Color("#72a58e").lerp(col, 0.3)
			img.set_pixel(x, y, col)
	return img


## Speckle texture 16 -> 24px.
static func _make_speckle(seed: int) -> Image:
	var img := _new_img(24, 24)
	for y in 24:
		for x in 24:
			var c: int = _hash(x / 3, y / 3, seed) % 7
			var v: float = 0.80 + 0.04 * float(c)
			# small clusters of light/dark pixels keep the low-poly faces readable
			var p: int = _hash(x, y, seed + 5) % 13
			if p == 0:
				v = 1.0
			elif p == 1 or p == 2:
				v = 0.66
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return img


## Soft radial glow 32 -> 48px.
static func _make_glow_soft() -> Image:
	var img := _new_img(48, 48)
	for y in 48:
		for x in 48:
			var dx: float = (float(x) + 0.5) / 48.0 * 2.0 - 1.0
			var dy: float = (float(y) + 0.5) / 48.0 * 2.0 - 1.0
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = clamp(1.0 - d, 0.0, 1.0)
			a = floor(a * a * 9.0 + 0.25) / 9.0
			# ordered dithering near the rim for a chunky pixel halo
			if d > 0.58 and ((x + y) % 2 == 0):
				a *= 0.45
			img.set_pixel(x, y, Color(1, 1, 1, clamp(a, 0.0, 1.0)))
	return img


## Four-point spark 8 -> 12px (crisp star silhouette at the new resolution).
static func _make_spark() -> Image:
	var img := _new_img(12, 12)
	for y in 12:
		for x in 12:
			var dx: float = absf(float(x) - 5.5)
			var dy: float = absf(float(y) - 5.5)
			var on: bool = (dx <= 1.5 and dy <= 5.5) or (dy <= 1.5 and dx <= 5.5) or (dx + dy <= 5.0)
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 if on else 0.0))
	return img


## Rune ring 64 -> 96px.
static func _make_ring() -> Image:
	var img := _new_img(96, 96)
	for y in 96:
		for x in 96:
			var dx: float = float(x) - 47.5
			var dy: float = float(y) - 47.5
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = 0.0
			# crisp outer rune ring
			if d >= 37.8 and d <= 41.7:
				a = 1.0
			elif d >= 34.5 and d < 37.8:
				a = 0.45 if ((x + y) % 2 == 0) else 0.15
			elif d > 41.7 and d <= 45.0:
				a = 0.40 if ((x + y) % 2 == 0) else 0.0
			# soft inner dither band
			elif d >= 25.5 and d < 34.5:
				a = 0.10 if ((x + y) % 2 == 0) else 0.0
			# inner dashed ring
			if d >= 22.5 and d <= 24.9 and (((int(atan2(dy, dx) * 8.0 / PI) % 2) + 2) % 2 == 0):
				a = max(a, 0.55)
			# four cardinal rune notches
			if (abs(dx) < 3.3 and abs(abs(dy) - 39.6) < 4.8) or (abs(dy) < 3.3 and abs(abs(dx) - 39.6) < 4.8):
				a = 1.0
			img.set_pixel(x, y, Color(1, 1, 1, clamp(a, 0.0, 1.0)))
	return img


## Soft blob shadow 32 -> 48px.
static func _make_shadow() -> Image:
	var img := _new_img(48, 48)
	for y in 48:
		for x in 48:
			var dx: float = (float(x) + 0.5) / 48.0 * 2.0 - 1.0
			var dy: float = (float(y) + 0.5) / 48.0 * 2.0 - 1.0
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = clamp(1.0 - d, 0.0, 1.0)
			a = clamp(a * 1.4, 0.0, 1.0)
			# quantize for a chunky pixel shadow
			a = floor(a * 7.0) / 7.0
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return img


## Pixel flame 16 -> 24px (authored at 16x16 and nearest-upscaled x1.5).
static func _make_flame() -> Image:
	var src := _new_img(16, 16)
	var rows := [
		"......#.........",
		".....###....#...",
		"....#ooo#..##...",
		"....#oyo#..#o#..",
		"...#ooyoo##oo#..",
		"..#ooyyyooooy#..",
		"..#oyywwyyoyy#..",
		".#ooyywwwyyoo#..",
		".#oyywwwwwyyoo#.",
		".#oyywwwwwyyoo#.",
		"..#oyywwwyyoo#..",
		"..#ooyyyyyoo#...",
		"...#ooyyyoo#....",
		"....#ooooo#.....",
		".....#ooo#......",
		"......###.......",
	]
	var cmap := {
		"#": Color("#c9431c"),
		"o": Color("#ff7a24"),
		"y": Color("#ffd04a"),
		"w": Color("#fff6c8"),
	}
	for y in 16:
		for x in 16:
			var ch: String = rows[y][x]
			if cmap.has(ch):
				src.set_pixel(x, y, cmap[ch])
			else:
				src.set_pixel(x, y, Color(1, 1, 1, 0))
	return _upscale_nearest_15(src, 24, 24)


## Orb texture 16 -> 24px.
static func _make_orb(name: String) -> Image:
	var amber_pal := [Color("#9c4c14"), Color("#e88922"), Color("#ffbf3f"), Color("#ffe680"), Color("#fff8d6")]
	var palettes := {
		"orb_amber": amber_pal,
		"orb_small": amber_pal,
		"orb_tide": [Color("#0f4d88"), Color("#1a8fc4"), Color("#35cdf0"), Color("#93efff"), Color("#effdff")],
		"orb_frost": [Color("#0f4d88"), Color("#1a8fc4"), Color("#35cdf0"), Color("#93efff"), Color("#effdff")],
		"orb_ember": [Color("#7c1d21"), Color("#c93524"), Color("#ff5a36"), Color("#ff9c4d"), Color("#fff2ba")],
		"orb_volt": [Color("#3d721c"), Color("#6fa82a"), Color("#b7e63e"), Color("#e8ff7a"), Color("#fdffe0")],
		"orb_serrated": [Color("#1b5e20"), Color("#3c9a3a"), Color("#7fe04d"), Color("#c8ff7a"), Color("#f4ffd9")],
		"orb_venom": [Color("#3b145a"), Color("#7b2bb5"), Color("#b64be0"), Color("#df8bff"), Color("#f7e6ff")],
		"orb_spark": [Color("#7a5a0a"), Color("#c6961a"), Color("#ffe24a"), Color("#fff59a"), Color("#ffffff")],
		"orb_heavy": [Color("#3a2a25"), Color("#6f4a34"), Color("#b9793d"), Color("#e9b36a"), Color("#fff1d0")],
		"orb_brood": [Color("#5a1550"), Color("#a82a7e"), Color("#f056b0"), Color("#ff93d0"), Color("#ffe2f5")],
		"orb_bomb": [Color("#2b0c12"), Color("#7c1720"), Color("#d9302b"), Color("#ff6a3d"), Color("#ffe2a6")],
		"orb_cinderfang": [Color("#4a1a12"), Color("#9a3a1f"), Color("#ff8a3d"), Color("#ffd06a"), Color("#f2ffb0")],
		"orb_hoarfang": [Color("#0c3b55"), Color("#1c7fa8"), Color("#63e6ff"), Color("#c7fbff"), Color("#e8ff9a")],
		"orb_sparkhive": [Color("#5a1550"), Color("#a82a7e"), Color("#ff5ccf"), Color("#ffe24a"), Color("#fffbd0")],
		"orb_siegebreaker": [Color("#1b1514"), Color("#57341c"), Color("#c9762e"), Color("#ffb347"), Color("#fff0c8")],
		"orb_rimebite": [Color("#153a3f"), Color("#2c7a5c"), Color("#6fe0a0"), Color("#bff7ef"), Color("#f0ffe0")],
		"orb_pyrebloom": [Color("#4a1830"), Color("#8a2c6b"), Color("#e04a6a"), Color("#ffb04d"), Color("#fff0b0")],
	}
	var pal: Array = palettes.get(name, amber_pal)
	var img := _new_img(24, 24)
	for y in 24:
		for x in 24:
			var swirl: int = _hash(x / 3 + (y / 6), y / 3, 53) % 9
			var idx: int = 2
			if swirl >= 7:
				idx = 4
			elif swirl >= 4:
				idx = 3
			elif swirl == 3:
				idx = 1
			elif swirl <= 1:
				idx = 0
			# deterministic bright pin-pricks
			if _hash(x, y, 91) % 11 == 0:
				idx = 4
			img.set_pixel(x, y, pal[idx])
	return img


## Banner texture 16x24 -> 24x36px.
static func _make_banner() -> Image:
	var img := _new_img(24, 36)
	var teal := Color("#1a7b83")
	var teal_d := Color("#12535c")
	var teal_l := Color("#2aa6a4")
	var gold := Color("#e9ab45")
	var dark := Color("#10293a")
	for y in 36:
		for x in 24:
			var c := teal
			if x == 0 or x == 23:
				c = teal_d
			if y == 0 or y == 35:
				c = gold
			if y == 3 or y == 32:
				c = teal_l if (x % 3 == 0) else c
			# notched swallow-tail bottom
			if y >= 30 and absf(float(x) - 11.5) < float(y - 29) * 1.5:
				c = Color(0, 0, 0, 0)
			# original lantern sigil
			var dx: float = float(x) - 11.5
			var dy: float = float(y) - 15.75
			if absf(dx) + absf(dy) <= 6.3 and absf(dx) + absf(dy) >= 3.3:
				c = gold
			if absf(dx) + absf(dy) < 3.3:
				c = dark
			if absf(dx) + absf(dy) < 1.65:
				c = gold.lightened(0.3)
			img.set_pixel(x, y, c)
	return img


# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------

## Generic StandardMaterial3D factory.
## Keys: tex, uv, roughness, metallic, specular, emission, energy, unshaded,
##       vertex_color, double_sided, alpha, additive, billboard, no_depth,
##       mipmaps, rim, rim_tint, alpha_scissor.
static func material(color: Color, opts: Dictionary = {}) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = float(opts.get("roughness", 0.86))
	m.metallic = float(opts.get("metallic", 0.0))
	m.metallic_specular = float(opts.get("specular", 0.35))
	var is_cc0_tex: bool = opts.has("tex") and CC0Materials.VFX_ALIASES.has(str(opts["tex"]))
	if is_cc0_tex:
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if bool(opts.get("mipmaps", true)) else BaseMaterial3D.TEXTURE_FILTER_LINEAR
	else:
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS if bool(opts.get("mipmaps", true)) else BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if opts.has("tex"):
		m.albedo_texture = tex(str(opts["tex"]))
	if opts.has("uv"):
		m.uv1_scale = opts["uv"]
	if opts.has("emission"):
		m.emission_enabled = true
		m.emission = opts["emission"]
		m.emission_energy_multiplier = float(opts.get("energy", 1.4))
	if bool(opts.get("unshaded", false)):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if bool(opts.get("vertex_color", false)):
		m.vertex_color_use_as_albedo = true
	if bool(opts.get("double_sided", false)):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if bool(opts.get("alpha", false)):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if bool(opts.get("alpha_scissor", false)):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
	if bool(opts.get("additive", false)):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		# Additive black-background sprites (CC0 Kenney pack) must not receive scene fog on
		# their opaque black texels, otherwise the whole quad shows up as a fog-coloured square.
		m.disable_fog = true
	if bool(opts.get("billboard", false)):
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
	if bool(opts.get("no_depth", false)):
		m.no_depth_test = true
	if opts.has("rim"):
		m.rim_enabled = true
		m.rim = float(opts["rim"])
		m.rim_tint = float(opts.get("rim_tint", 0.6))
	if opts.has("priority"):
		m.render_priority = int(opts["priority"])
	return m


static func glow_material(tex_name: String, color: Color, opts: Dictionary = {}) -> StandardMaterial3D:
	var o := opts.duplicate()
	o["tex"] = tex_name
	o["additive"] = true
	o["vertex_color"] = bool(opts.get("vertex_color", true))
	o["mipmaps"] = bool(opts.get("mipmaps", false))
	o["priority"] = int(opts.get("priority", 1))
	if bool(opts.get("billboard", false)):
		o["billboard"] = true
	return material(color, o)


static func particle_mesh(size: float, tex_name: String = "spark", additive: bool = true) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	if additive:
		var m := glow_material(tex_name, Color(1, 1, 1, 1), {"billboard": true, "vertex_color": true})
		q.material = m
	else:
		var m2 := material(Color(1, 1, 1, 1), {"tex": tex_name, "alpha": true, "unshaded": true, "double_sided": true, "billboard": true, "vertex_color": true, "mipmaps": false})
		q.material = m2
	return q


static func add_mesh(
	parent: Node,
	mesh: Mesh,
	mat: Material,
	pos: Vector3 = Vector3.ZERO,
	rot_deg: Vector3 = Vector3.ZERO,
	scl: Vector3 = Vector3.ONE,
	node_name: String = ""
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	if node_name != "":
		mi.name = node_name
	parent.add_child(mi)
	return mi


static func sphere(radius: float, radial: int = 7, rings: int = 4) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = radial
	m.rings = rings
	return m


static func box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func cylinder(top_radius: float, bottom_radius: float, height: float, radial: int = 6) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top_radius
	m.bottom_radius = bottom_radius
	m.height = height
	m.radial_segments = radial
	m.rings = 1
	return m


static func cone(radius: float, height: float, radial: int = 5) -> CylinderMesh:
	return cylinder(0.0, radius, height, radial)


static func torus(inner_radius: float, outer_radius: float, rings: int = 10, ring_segments: int = 5) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner_radius
	m.outer_radius = outer_radius
	m.rings = rings
	m.ring_segments = ring_segments
	return m


static func quad_plane(sx: float, sz: float) -> PlaneMesh:
	var m := PlaneMesh.new()
	m.size = Vector2(sx, sz)
	return m


static func shadow_quad(parent: Node, size: float, y: float = 0.035, alpha: float = 0.62) -> MeshInstance3D:
	var mat := material(Color(0.01, 0.01, 0.04, alpha), {"tex": "shadow", "unshaded": true, "alpha": true, "mipmaps": false, "priority": -1})
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var mi := add_mesh(parent, quad_plane(size, size), mat, Vector3(0, y, 0), Vector3.ZERO, Vector3.ONE, "BlobShadow")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Extruded convex prism from a CCW XZ polygon. Flat-shaded side walls match the
## collision footprint exactly from y_bottom to y_top; the top cap is triangulated
## as a fan (all gameplay hit shapes are convex).
static func prism(points: PackedVector2Array, y_bottom: float, y_top: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var n: int = points.size()
	if n < 3:
		return mesh
	var y0: float = minf(y_bottom, y_top)
	var y1: float = maxf(y_bottom, y_top)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u_run: float = 0.0
	for i in n:
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % n]
		var edge: Vector2 = b - a
		var elen: float = maxf(0.0001, edge.length())
		var on: Vector2 = Vector2(edge.y, -edge.x).normalized()
		var normal := Vector3(on.x, 0.0, on.y)
		var a0 := Vector3(a.x, y0, a.y)
		var b0 := Vector3(b.x, y0, b.y)
		var b1 := Vector3(b.x, y1, b.y)
		var a1 := Vector3(a.x, y1, a.y)
		var uv_a0 := Vector2(u_run, y0 * 0.55)
		var uv_b0 := Vector2(u_run + elen, y0 * 0.55)
		var uv_b1 := Vector2(u_run + elen, y1 * 0.55)
		var uv_a1 := Vector2(u_run, y1 * 0.55)
		# Clockwise as seen from outside (Godot front-face winding).
		_add_st_vertex(st, a0, normal, uv_a0)
		_add_st_vertex(st, b0, normal, uv_b0)
		_add_st_vertex(st, b1, normal, uv_b1)
		_add_st_vertex(st, a0, normal, uv_a0)
		_add_st_vertex(st, b1, normal, uv_b1)
		_add_st_vertex(st, a1, normal, uv_a1)
		u_run += elen
	var top_n := Vector3(0.0, 1.0, 0.0)
	var p0: Vector2 = points[0]
	var t0 := Vector3(p0.x, y1, p0.y)
	for i in range(1, n - 1):
		var pi: Vector2 = points[i]
		var pj: Vector2 = points[i + 1]
		_add_st_vertex(st, t0, top_n, Vector2(p0.x * 0.5, p0.y * 0.5))
		_add_st_vertex(st, Vector3(pi.x, y1, pi.y), top_n, Vector2(pi.x * 0.5, pi.y * 0.5))
		_add_st_vertex(st, Vector3(pj.x, y1, pj.y), top_n, Vector2(pj.x * 0.5, pj.y * 0.5))
	mesh = st.commit()
	return mesh


static func _add_st_vertex(st: SurfaceTool, v: Vector3, n: Vector3, uv: Vector2) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(v)


## Thin flat ribbon following a CCW XZ polygon. Used for crisp floor hit outlines
## and inset trim lines. Front faces point up (+Y).
static func polygon_ring(points: PackedVector2Array, half_width: float, y: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var n: int = points.size()
	if n < 3 or half_width <= 0.0:
		return mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3(0.0, 1.0, 0.0)
	for i in n:
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % n]
		var edge: Vector2 = b - a
		if edge.length_squared() < 0.0000001:
			continue
		var out_n: Vector2 = Vector2(edge.y, -edge.x).normalized()
		var a_in: Vector2 = a - out_n * half_width
		var a_out: Vector2 = a + out_n * half_width
		var b_in: Vector2 = b - out_n * half_width
		var b_out: Vector2 = b + out_n * half_width
		var ai := Vector3(a_in.x, y, a_in.y)
		var ao := Vector3(a_out.x, y, a_out.y)
		var bo := Vector3(b_out.x, y, b_out.y)
		var bi := Vector3(b_in.x, y, b_in.y)
		_add_st_vertex(st, ai, up, a_in)
		_add_st_vertex(st, ao, up, a_out)
		_add_st_vertex(st, bo, up, b_out)
		_add_st_vertex(st, ai, up, a_in)
		_add_st_vertex(st, bo, up, b_out)
		_add_st_vertex(st, bi, up, b_in)
	mesh = st.commit()
	return mesh


## Crisp filled polygon plate (top-face only) used for inset top panels.
static func polygon_plate(points: PackedVector2Array, y: float) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var n: int = points.size()
	if n < 3:
		return mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3(0.0, 1.0, 0.0)
	var p0: Vector2 = points[0]
	var v0 := Vector3(p0.x, y, p0.y)
	for i in range(1, n - 1):
		var pi: Vector2 = points[i]
		var pj: Vector2 = points[i + 1]
		_add_st_vertex(st, v0, up, Vector2(p0.x * 0.5, p0.y * 0.5))
		_add_st_vertex(st, Vector3(pi.x, y, pi.y), up, Vector2(pi.x * 0.5, pi.y * 0.5))
		_add_st_vertex(st, Vector3(pj.x, y, pj.y), up, Vector2(pj.x * 0.5, pj.y * 0.5))
	mesh = st.commit()
	return mesh
