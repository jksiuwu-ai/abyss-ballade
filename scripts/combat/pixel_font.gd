extends RefCounted
## Dark-gold UI typography facade. Keeps the legacy PixelFont API (`text_width`,
## `line_height`, `draw_text`) so every existing HUD draw call and layout anchor stays
## untouched, while rendering real outline/anti-aliased Noto Traditional Chinese fonts.
## No bitmap glyph table remains here.

const SANS_PATH := "res://assets/ui/fonts/NotoSansTC-VF.ttf"

# Legacy scale -> real font size. The CJK path already used these presentation sizes before.
const SIZES := {1: 12, 2: 14, 3: 21, 4: 28, 5: 35}

static var _fonts: Dictionary = {}
static var _missing_reported: Dictionary = {}
static var _width_cache: Dictionary = {}


static func _string_width(font: Font, size: int, text: String) -> float:
	if text.is_empty():
		return 0.0
	var key: String = str(font.get_instance_id()) + "|" + str(size) + "|" + text
	var hit = _width_cache.get(key)
	if hit != null:
		return float(hit)
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if _width_cache.size() > 512:
		_width_cache.clear()
	_width_cache[key] = w
	return w


static func _tag(name: String) -> int:
	var ts: TextServer = TextServerManager.get_primary_interface()
	return ts.name_to_tag(name) if ts != null else 0


static func _make_variation(path: String, weight: float, embolden: float, tabular: bool = false) -> Font:
	var base = load(path)
	if base == null or not (base is Font):
		if not _missing_reported.has(path):
			_missing_reported[path] = true
			push_warning("UI font missing: %s" % path)
		return ThemeDB.fallback_font
	var fv := FontVariation.new()
	fv.base_font = base as Font
	fv.variation_embolden = embolden
	# Variable-font weight axis; harmless if the font has no such axis.
	var axes: Dictionary = {}
	axes[_tag("wght")] = weight
	fv.variation_opentype = axes
	if tabular:
		var feats: Dictionary = {}
		feats[_tag("tnum")] = 1
		fv.opentype_features = feats
	return fv


static func _ensure_fonts() -> void:
	if not _fonts.is_empty():
		return
	_fonts["body"] = _make_variation(SANS_PATH, 430.0, 0.0)
	_fonts["body_mid"] = _make_variation(SANS_PATH, 560.0, 0.08)
	_fonts["body_bold"] = _make_variation(SANS_PATH, 720.0, 0.22, true)
	_fonts["number"] = _make_variation(SANS_PATH, 760.0, 0.28, true)
	_fonts["title"] = _make_variation(SANS_PATH, 620.0, 0.10)
	_fonts["title_bold"] = _make_variation(SANS_PATH, 760.0, 0.22)


static func _is_numeric_only(text: String) -> bool:
	var has_digit: bool = false
	for i in text.length():
		var c: String = text[i]
		if c >= "0" and c <= "9":
			has_digit = true
			continue
		if c == " " or c == "." or c == "," or c == ":" or c == "/" or c == "%" or c == "+" or c == "-" or c == "x" or c == "X" or c == "[" or c == "]":
			continue
		return false
	return has_digit


static func _style_for(text: String, scale: int, role: String = "") -> Dictionary:
	_ensure_fonts()
	var s: int = clampi(scale, 1, 5)
	var size: int = int(SIZES.get(s, 14))
	var r: String = role.strip_edges().to_lower()
	if r == "number" or (r == "" and _is_numeric_only(text)):
		return {"font": _fonts["number"], "size": maxi(10, size - 1 if s >= 3 else size)}
	if r == "title" or r == "heading" or r == "serif":
		return {"font": _fonts["title_bold"] if s >= 4 else _fonts["title"], "size": size}
	if r == "body" or r == "label" or r == "button":
		return {"font": _fonts["body_mid"] if s >= 2 else _fonts["body"], "size": size}
	# Auto: large display text uses the elegant serif face; small copy/buttons use sans.
	if s >= 3:
		return {"font": _fonts["title_bold"] if s >= 4 else _fonts["title"], "size": size}
	if s == 2:
		return {"font": _fonts["body_mid"], "size": size}
	return {"font": _fonts["body"], "size": size}


static func _font_height(font: Font, size: int) -> float:
	return float(font.get_height(size))


static func line_height(scale: int) -> int:
	_ensure_fonts()
	var s: int = clampi(scale, 1, 5)
	var st: Dictionary = _style_for("", s, "body")
	return int(ceil(_font_height(st.font, int(st.size))))


static func text_width(text: String, scale: int, _spacing: int = 1) -> int:
	if text.is_empty():
		return 0
	var st: Dictionary = _style_for(text, scale)
	var font: Font = st.font
	var size: int = int(st.size)
	return int(ceil(_string_width(font, size, text)))


static func draw_text(
	canvas: CanvasItem,
	text: String,
	pos: Vector2,
	scale: int,
	color: Color,
	align: int = 0,
	shadow: Color = Color(0, 0, 0, 0.55),
	outline: bool = false,
	_spacing: int = 1,
	role: String = ""
) -> void:
	if text.is_empty() or color.a <= 0.001:
		return
	var st: Dictionary = _style_for(text, scale, role)
	var font: Font = st.font
	var size: int = int(st.size)
	var w: float = _string_width(font, size, text)
	var ox: float = pos.x
	if align == 1:
		ox -= w * 0.5
	elif align == 2:
		ox -= w
	var s_clamped: int = clampi(scale, 1, 5)
	var asc: float = font.get_ascent(size)
	var desc: float = font.get_descent(size)
	# Keep the legacy text cell anchor: center the real font's ascent/descent inside the
	# old 7*scale cell. This preserves the original vertical placement without drift.
	var oy: float = pos.y + (float(7 * s_clamped) + asc - desc) * 0.5
	var soft_shadow := Color(0.01, 0.015, 0.05, shadow.a)
	# A single soft drop shadow; titles get one extra faint halo, never a thick outline.
	if shadow.a > 0.0:
		canvas.draw_string(font, Vector2(ox + 1.0, oy + 1.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, soft_shadow)
	if outline and color.a > 0.0:
		canvas.draw_string(font, Vector2(ox, oy + 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(soft_shadow.r, soft_shadow.g, soft_shadow.b, minf(0.55, soft_shadow.a * 0.45)))
	canvas.draw_string(font, Vector2(ox, oy), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Exact styled text box (glyph ink bounds) for true vertical/horizontal centering.
## Unlike the legacy `draw_text` cell anchor, this does not assume the old 7*scale cell.
static func text_box_size(text: String, scale: int, role: String = "") -> Vector2:
	if text.is_empty():
		return Vector2.ZERO
	_ensure_fonts()
	var st: Dictionary = _style_for(text, scale, role)
	var font: Font = st.font
	var size: int = int(st.size)
	var w: float = _string_width(font, size, text)
	var h: float = font.get_ascent(size) + font.get_descent(size)
	return Vector2(w, h)


## Draw `text` inside `rect` using the real font metrics: horizontally aligned left/center/right
## and vertically centered in the rect. Returns the occupied ink rect for audits/QA.
static func draw_text_in_box(
	canvas: CanvasItem,
	text: String,
	rect: Rect2,
	scale: int,
	color: Color,
	align_h: int = 1,
	role: String = "",
	shadow: Color = Color(0, 0, 0, 0.55),
	outline: bool = false
) -> Rect2:
	if text.is_empty() or color.a <= 0.001:
		return Rect2(rect.position, Vector2.ZERO)
	_ensure_fonts()
	var st: Dictionary = _style_for(text, scale, role)
	var font: Font = st.font
	var size: int = int(st.size)
	var w: float = _string_width(font, size, text)
	var asc: float = font.get_ascent(size)
	var desc: float = font.get_descent(size)
	var h: float = asc + desc
	var x: float = rect.position.x
	if align_h == 1:
		x += (rect.size.x - w) * 0.5
	elif align_h == 2:
		x = rect.end.x - w
	var baseline: float = rect.position.y + (rect.size.y - h) * 0.5 + asc
	var soft_shadow := Color(0.01, 0.015, 0.05, shadow.a)
	if shadow.a > 0.0:
		canvas.draw_string(font, Vector2(x + 1.0, baseline + 1.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, soft_shadow)
	if outline and color.a > 0.0:
		canvas.draw_string(font, Vector2(x, baseline + 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(soft_shadow.r, soft_shadow.g, soft_shadow.b, minf(0.55, soft_shadow.a * 0.45)))
	canvas.draw_string(font, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return Rect2(x, baseline - asc, w, h)
