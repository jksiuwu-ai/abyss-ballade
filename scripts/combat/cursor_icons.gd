extends RefCounted
## Original 32x32 pixel-art cursor textures generated at runtime.
## No external cursor images; transparent backgrounds keep the playfield visible.

const C_OUTLINE := Color("#07111f")
const C_IVORY := Color("#f4f1e8")
const C_TEAL := Color("#5de4d8")
const C_AMBER := Color("#ffd166")

const ARROW_ROWS := [
	"o...............",
	"oo..............",
	"o#o.............",
	"o##o............",
	"o###o...........",
	"o####o..........",
	"o#####o.........",
	"o######o........",
	"o#######o.......",
	"o########o......",
	"o#########o.....",
	"o##########o....",
	"o#####ooooo.....",
	"o##o#o..........",
	"o#o.o#o.........",
	"oo...oo.........",
]

const HAND_ROWS := [
	"....oo..........",
	"...o##o.........",
	"...o##o.........",
	"...o##o.........",
	"...o##o.........",
	"...o##ooo.......",
	"...o##o##oo.....",
	"ooo##o##o##oo...",
	"o##o##o##o##o...",
	"o###oo##o##o#o..",
	".o####o##o##o...",
	"..o###o##o##o...",
	"...o##o##o##o...",
	"....o#o##o#o....",
	"....oooooooo....",
	"................",
]


static func arrow_texture() -> ImageTexture:
	return _texture_from_rows(ARROW_ROWS)


static func hand_texture() -> ImageTexture:
	return _texture_from_rows(HAND_ROWS)


static func reticle_texture() -> ImageTexture:
	var img: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var center := Vector2(7.5, 7.5)
	for y in 16:
		for x in 16:
			var d: Vector2 = Vector2(float(x), float(y)) - center
			var r: float = d.length()
			var ax: float = absf(d.x)
			var ay: float = absf(d.y)
			var col := Color(0, 0, 0, 0)
			var in_gap: bool = ax < 1.75 or ay < 1.75
			# Dark backing so the reticle stays readable on bright floors.
			if not in_gap and r >= 4.25 and r <= 7.45:
				col = C_OUTLINE
			if ax <= 1.85 and ay >= 2.35 and ay <= 7.9:
				col = C_OUTLINE
			if ay <= 1.85 and ax >= 2.35 and ax <= 7.9:
				col = C_OUTLINE
			# Bright teal ring + ivory ticks.
			if not in_gap and r >= 5.0 and r <= 6.7:
				col = C_TEAL
			if ax <= 0.95 and ay >= 3.1 and ay <= 7.7:
				col = C_IVORY
			if ay <= 0.95 and ax >= 3.1 and ax <= 7.7:
				col = C_IVORY
			# Dark hub + amber centre dot.
			if r <= 2.35:
				col = C_OUTLINE
			if r <= 1.55:
				col = C_AMBER
			if r <= 0.80:
				col = C_IVORY
			# Transparent gap actually means transparent (clear the dark tick backing
			# between the centre hub and the ring ticks).
			if in_gap and r > 2.25 and r < 3.0:
				col = Color(0, 0, 0, 0)
			img.set_pixel(x, y, col)
	return _scaled_texture(img, 2)


static func hotspot(kind: String) -> Vector2:
	match kind:
		"hand":
			return Vector2(10.0, 2.0)
		"reticle":
			return Vector2(16.0, 16.0)
	return Vector2(1.0, 1.0)


static func icon_size() -> Vector2:
	return Vector2(32.0, 32.0)


static func _texture_from_rows(rows: Array) -> ImageTexture:
	var img: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in mini(16, rows.size()):
		var row: String = str(rows[y])
		for x in mini(16, row.length()):
			var ch: String = row[x]
			var col := Color(0, 0, 0, 0)
			match ch:
				"o":
					col = C_OUTLINE
				"#":
					col = C_IVORY
				"t":
					col = C_TEAL
				"a":
					col = C_AMBER
			img.set_pixel(x, y, col)
	return _scaled_texture(img, 2)


static func _scaled_texture(src: Image, scale: int) -> ImageTexture:
	var w: int = src.get_width()
	var h: int = src.get_height()
	var out: Image = Image.create(w * scale, h * scale, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var c: Color = src.get_pixel(x, y)
			for oy in scale:
				for ox in scale:
					out.set_pixel(x * scale + ox, y * scale + oy, c)
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)
