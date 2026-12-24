extends RefCounted
## Dark-gold visual system for the immediate-mode HUD. Every painter draws strictly
## inside the Rect2 it is given; this module never computes or moves UI layout.
## Colors and fonts come from assets/ui/theme/dark_gold_theme.tres (with token fallback).

const Tokens = preload("res://scripts/ui/ui_tokens.gd")

const THEME_PATH := "res://assets/ui/theme/dark_gold_theme.tres"
const ICON_PATHS := {
	"star_emblem": "res://assets/ui/icons/star_emblem.svg",
	"orb_ball": "res://assets/ui/icons/orb_ball.svg",
	"currency": "res://assets/ui/icons/currency.svg",
	"arrow_left": "res://assets/ui/icons/arrow_left.svg",
	"arrow_right": "res://assets/ui/icons/arrow_right.svg",
	"arrow_up": "res://assets/ui/icons/arrow_up.svg",
	"arrow_down": "res://assets/ui/icons/arrow_down.svg",
	"grabber": "res://assets/ui/icons/grabber.svg",
}

static var _theme: Theme = null
static var _theme_loaded: bool = false
static var _icons: Dictionary = {}
static var _sb_cache: Dictionary = {}
static var _panel_tex_cache: Dictionary = {}
static var _panel_sb_cache: Dictionary = {}

const VARIANT_COLORS := {
	"normal": [Tokens.PANEL_TOP, Tokens.PANEL_BOTTOM],
	"raised": [Color("#252252"), Color("#111834")],
	"sunken": [Color("#0E142C"), Color("#070B1E")],
	"danger": [Color("#2A1830"), Color("#150C1E")],
	"gold": [Color("#D8B36B"), Color("#96733E")],
	"purple": [Color("#281F56"), Color("#111334")],
	"pill": [Color("#181C3C"), Color("#090D20")],
}


static func reload_theme() -> void:
	_theme = null
	_theme_loaded = false
	_sb_cache.clear()
	_panel_tex_cache.clear()
	_panel_sb_cache.clear()


static func get_theme() -> Theme:
	if not _theme_loaded:
		_theme_loaded = true
		if ResourceLoader.exists(THEME_PATH):
			var res = load(THEME_PATH)
			if res is Theme:
				_theme = res
	return _theme


static func token(name: String) -> Color:
	var th: Theme = get_theme()
	if th != null and th.has_color(name, "DarkGoldPalette"):
		return th.get_color(name, "DarkGoldPalette")
	return Tokens.ALL.get(name, Color.MAGENTA)


static func icon_texture(name: String) -> Texture2D:
	if _icons.has(name):
		return _icons[name]
	var tex: Texture2D = null
	if ResourceLoader.exists(str(ICON_PATHS.get(name, ""))):
		var res = load(ICON_PATHS[name])
		if res is Texture2D:
			tex = res
	_icons[name] = tex
	return tex


# ---------------------------------------------------------------------------
# Rounded vector primitives (cached StyleBoxFlat)
# ---------------------------------------------------------------------------
static func _sb_key(fill: Color, radius: int, border_col: Color, border_w: int) -> String:
	return "%s|%d|%s|%d" % [fill.to_html(true), radius, border_col.to_html(true), border_w]


static func _round_sb(fill: Color, radius: int, border_col: Color = Color(0, 0, 0, 0), border_w: int = 0) -> StyleBoxFlat:
	var key: String = _sb_key(fill, radius, border_col, border_w)
	if _sb_cache.has(key):
		return _sb_cache[key]
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(maxi(0, radius))
	sb.corner_detail = 6
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75
	if border_w > 0 and border_col.a > 0.0:
		sb.set_border_width_all(border_w)
		sb.border_color = border_col
	else:
		sb.set_border_width_all(0)
	if _sb_cache.size() > 900:
		_sb_cache.clear()
	_sb_cache[key] = sb
	return sb


static func draw_round(canvas: CanvasItem, rect: Rect2, fill: Color, radius: float = 8.0, border_col: Color = Color(0, 0, 0, 0), border_w: float = 0.0, clip_circle: bool = false) -> void:
	if rect.size.x <= 0.01 or rect.size.y <= 0.01 or (fill.a <= 0.001 and border_col.a <= 0.001):
		return
	var rad: int = int(roundf(clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5)))
	if clip_circle and absf(rect.size.x - rect.size.y) < 0.5:
		rad = int(floor(rect.size.x * 0.5))
	var sb: StyleBoxFlat = _round_sb(fill, rad, border_col, int(roundf(border_w)))
	canvas.draw_style_box(sb, rect)


# ---------------------------------------------------------------------------
# Rounded gradient panels (9-slice texture generated once, clipped to corners)
# ---------------------------------------------------------------------------
static func _panel_texture(variant: String) -> ImageTexture:
	if _panel_tex_cache.has(variant):
		return _panel_tex_cache[variant]
	var pair: Array = VARIANT_COLORS.get(variant, VARIANT_COLORS["normal"])
	var top: Color = pair[0]
	var bottom: Color = pair[1]
	var w: int = 64
	var h: int = 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rad: float = 9.0
	for y in h:
		var ty: float = float(y) / float(h - 1)
		# Slight curved gradient: more purple at the top, deep navy at the bottom.
		var col: Color = top.lerp(bottom, pow(ty, 0.9))
		if y < 5:
			col = col.lightened(0.05 * (1.0 - float(y) / 5.0))
		for x in w:
			var px: float = float(x) + 0.5
			var py: float = float(y) + 0.5
			var dx: float = maxf(absf(px - float(w) * 0.5) - (float(w) * 0.5 - rad), 0.0)
			var dy: float = maxf(absf(py - float(h) * 0.5) - (float(h) * 0.5 - rad), 0.0)
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = clampf(rad + 0.5 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	var tex := ImageTexture.create_from_image(img)
	_panel_tex_cache[variant] = tex
	return tex


static func _panel_sb(variant: String, alpha: float) -> StyleBoxTexture:
	var aq: int = int(roundf(clampf(alpha, 0.0, 1.0) * 100.0))
	var key: String = "%s|%d" % [variant, aq]
	if _panel_sb_cache.has(key):
		return _panel_sb_cache[key]
	var sb := StyleBoxTexture.new()
	sb.texture = _panel_texture(variant)
	sb.texture_margin_left = 10.0
	sb.texture_margin_top = 10.0
	sb.texture_margin_right = 10.0
	sb.texture_margin_bottom = 10.0
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.modulate_color = Color(1, 1, 1, float(aq) / 100.0)
	if _panel_sb_cache.size() > 300:
		_panel_sb_cache.clear()
	_panel_sb_cache[key] = sb
	return sb


static func _is_danger_color(c: Color) -> bool:
	return c.r > 0.72 and c.r > c.g * 1.45 and c.r > c.b * 1.2


static func _is_gold_color(c: Color) -> bool:
	return c.r > 0.62 and c.g > 0.50 and c.b < 0.62 and c.r > c.b * 1.25


static func draw_panel(canvas: CanvasItem, rect: Rect2, border: Color, accent: Color = Color(0, 0, 0, 0), alpha: float = 1.0, variant: String = "", radius: float = 8.0) -> void:
	"""Rounded navy/purple gradient panel with a 1px gold border, faint inner gold
	glow and tiny corner ornaments kept strictly inside `rect`."""
	if rect.size.x <= 1.0 or rect.size.y <= 1.0 or alpha <= 0.001:
		return
	var danger: bool = _is_danger_color(border)
	var var_name: String = variant
	if var_name == "":
		var_name = "danger" if danger else "normal"
	var a: float = clampf(alpha, 0.0, 1.0)
	# Main gradient body (approx. 82% opacity as specified; param alpha scales it further).
	canvas.draw_style_box(_panel_sb(var_name, 0.84 * a), rect)
	# 1px gold (or contextual) border, clipped to rounded corners.
	var bcol: Color = border
	if bcol.a <= 0.001:
		bcol = token("gold_border")
	bcol.a = minf(1.0, bcol.a * a)
	draw_round(canvas, rect, Color(0, 0, 0, 0), radius, bcol, 1.0)
	# Faint inner gold glow line (second inset border, no outward growth).
	var inner := rect.grow(-2.0)
	if inner.size.x > 8.0 and inner.size.y > 8.0:
		draw_round(canvas, inner, Color(0, 0, 0, 0), maxf(2.0, radius - 2.0), Color(token("gold_hi").r, token("gold_hi").g, token("gold_hi").b, 0.16 * a), 1.0)
	# Top sheen: a tiny highlight line kept fully inside the rect.
	if rect.size.y > 22.0:
		var sheen_col := Color(token("gold_hi").r, token("gold_hi").g, token("gold_hi").b, 0.18 * a)
		canvas.draw_line(Vector2(rect.position.x + radius + 2.0, rect.position.y + 1.5), Vector2(rect.end.x - radius - 2.0, rect.position.y + 1.5), sheen_col, 1.0, true)
	# Optional contextual accent strip on the left inside edge.
	if accent.a > 0.05 and rect.size.x > 20.0 and rect.size.y > 24.0:
		draw_round(canvas, Rect2(rect.position.x + 3.0, rect.position.y + radius + 2.0, 2.4, rect.size.y - (radius + 2.0) * 2.0), Color(accent.r, accent.g, accent.b, minf(1.0, accent.a * 0.9) * a), 1.2)
	# Tiny corner star ornaments on panels large enough to carry them (inside bounds).
	if rect.size.x >= 112.0 and rect.size.y >= 74.0:
		var star: Texture2D = icon_texture("star_emblem")
		if star != null:
			var s: float = 8.0
			var inset: float = 6.0
			var oc := Color(token("gold_hi").r, token("gold_hi").g, token("gold_hi").b, 0.58 * a)
			canvas.draw_texture_rect(star, Rect2(rect.position.x + inset, rect.position.y + inset, s, s), false, oc)
			canvas.draw_texture_rect(star, Rect2(rect.end.x - inset - s, rect.position.y + inset, s, s), false, oc)
			canvas.draw_texture_rect(star, Rect2(rect.position.x + inset, rect.end.y - inset - s, s, s), false, oc)
			canvas.draw_texture_rect(star, Rect2(rect.end.x - inset - s, rect.end.y - inset - s, s, s), false, oc)


static func draw_gold_button(canvas: CanvasItem, rect: Rect2, state: String = "normal", alpha: float = 1.0) -> void:
	var variant: String = "raised" if state == "hover" or state == "focus" else ("sunken" if state == "pressed" else "normal")
	if state == "selected":
		variant = "gold"
	var border: Color = token("gold_hi") if state in ["hover", "selected", "focus"] else token("gold_border")
	if state == "disabled":
		border = Color(token("icon_disabled").r, token("icon_disabled").g, token("icon_disabled").b, 0.55)
		alpha *= 0.45
	draw_panel(canvas, rect, border, Color(0, 0, 0, 0), alpha, variant, 7.0)
	if state == "hover" and alpha > 0.0:
		# Hover glow is drawn INSIDE the button rect (no geometry change).
		draw_round(canvas, rect.grow(-2.0), Color(0, 0, 0, 0), 5.0, Color(token("gold_hi").r, token("gold_hi").g, token("gold_hi").b, 0.38 * alpha), 1.2)
	elif state in ["selected", "focus"]:
		draw_round(canvas, rect.grow(-2.0), Color(0, 0, 0, 0), 5.0, Color(1.0, 0.96, 0.80, 0.55 * alpha), 1.0)


# ---------------------------------------------------------------------------
# Progress bars
# ---------------------------------------------------------------------------
static func draw_bar(canvas: CanvasItem, rect: Rect2, ratio: float, fill_col: Color, bg: Color = Color(0, 0, 0, 0), border: Color = Color(0, 0, 0, 0), vertical: bool = false, segments: int = 0, alpha: float = 1.0) -> void:
	if rect.size.x <= 0.5 or rect.size.y <= 0.5 or alpha <= 0.001:
		return
	var rr: float = clampf(ratio, 0.0, 1.0)
	var track := bg if bg.a > 0.0 else Color(token("bar_bg").r, token("bar_bg").g, token("bar_bg").b, 0.95)
	var bcol: Color = border if border.a > 0.0 else token("gold_border")
	track.a = minf(1.0, track.a * alpha)
	bcol.a = minf(1.0, bcol.a * alpha)
	var rad: float = clampf(minf(rect.size.x, rect.size.y) * 0.5, 2.0, 5.0)
	draw_round(canvas, rect, track, rad, bcol, 1.0)
	var inner := rect.grow(-1.0)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return
	var icol := Color(fill_col.r, fill_col.g, fill_col.b, minf(1.0, fill_col.a * alpha))
	if vertical:
		var hh: float = inner.size.y * rr
		if hh > 0.2:
			var fr := Rect2(inner.position.x, inner.end.y - hh, inner.size.x, hh)
			draw_round(canvas, fr, icol, minf(rad - 1.0, minf(fr.size.x, fr.size.y) * 0.5))
			# Soft top gloss inside the track.
			if fr.size.x > 5.0 and fr.size.y > 5.0:
				var gloss := Color(fill_col.lightened(0.45).r, fill_col.lightened(0.45).g, fill_col.lightened(0.45).b, 0.38 * alpha)
				draw_round(canvas, Rect2(fr.position.x + 1.0, fr.position.y, maxf(1.0, fr.size.x * 0.38), fr.size.y), gloss, minf(rad - 1.0, 2.0))
	else:
		var ww: float = inner.size.x * rr
		if ww > 0.2:
			var fr2 := Rect2(inner.position.x, inner.position.y, ww, inner.size.y)
			draw_round(canvas, fr2, icol, minf(rad - 1.0, minf(fr2.size.x, fr2.size.y) * 0.5))
			if fr2.size.x > 5.0 and fr2.size.y > 4.0:
				var gloss2 := Color(fill_col.lightened(0.45).r, fill_col.lightened(0.45).g, fill_col.lightened(0.45).b, 0.36 * alpha)
				draw_round(canvas, Rect2(fr2.position.x, fr2.position.y + 1.0, fr2.size.x, maxf(1.0, fr2.size.y * 0.34)), gloss2, minf(2.0, fr2.size.y * 0.2))
	if segments > 1:
		for i in range(1, segments):
			if vertical:
				var sy: float = inner.position.y + inner.size.y * float(i) / float(segments)
				canvas.draw_line(Vector2(inner.position.x, sy), Vector2(inner.end.x, sy), Color(0.02, 0.025, 0.07, 0.55 * alpha), 1.0, true)
			else:
				var sx: float = inner.position.x + inner.size.x * float(i) / float(segments)
				canvas.draw_line(Vector2(sx, inner.position.y), Vector2(sx, inner.end.y), Color(0.02, 0.025, 0.07, 0.55 * alpha), 1.0, true)


# ---------------------------------------------------------------------------
# Icons (original SVG, tinted; aspect and slot rect preserved by callers)
# ---------------------------------------------------------------------------
static func draw_icon(canvas: CanvasItem, icon_name: String, rect: Rect2, color: Color = Color(1, 1, 1, 1), pad: float = 0.0) -> void:
	var tex: Texture2D = icon_texture(icon_name)
	if tex == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var rr := rect.grow(-pad)
	if rr.size.x <= 0.0 or rr.size.y <= 0.0:
		return
	var side: float = minf(rr.size.x, rr.size.y)
	var dst := Rect2(rr.position.x + (rr.size.x - side) * 0.5, rr.position.y + (rr.size.y - side) * 0.5, side, side)
	canvas.draw_texture_rect(tex, dst, false, color)


static func draw_star_ornament(canvas: CanvasItem, center: Vector2, size: float, color: Color, alpha: float = 1.0) -> void:
	var c := Color(color.r, color.g, color.b, color.a * alpha)
	var s: float = size
	var pts := PackedVector2Array([
		center + Vector2(0, -s), center + Vector2(s * 0.26, -s * 0.26), center + Vector2(s, 0), center + Vector2(s * 0.26, s * 0.26),
		center + Vector2(0, s), center + Vector2(-s * 0.26, s * 0.26), center + Vector2(-s, 0), center + Vector2(-s * 0.26, -s * 0.26),
	])
	canvas.draw_colored_polygon(pts, c)


static func draw_backdrop(canvas: CanvasItem, size: Vector2, alpha: float, tint: Color = Color(0.027, 0.043, 0.118), top_glow: Color = Color(0.106, 0.09, 0.251)) -> void:
	"""Full-screen atmospheric dim layer: deep navy base + faint purple-gold top aura."""
	if alpha <= 0.001:
		return
	# Solid deep navy wash.
	canvas.draw_rect(Rect2(0.0, 0.0, size.x, size.y), Color(tint.r, tint.g, tint.b, 0.88 * alpha))
	# Soft central/top violet aura built from translucent rounded ellipses inside screen bounds.
	for i in 5:
		var f: float = float(i) / 4.0
		var w: float = size.x * (0.92 - 0.14 * f)
		var h: float = size.y * (0.62 - 0.10 * f)
		var r := Rect2((size.x - w) * 0.5, -h * 0.42 + size.y * 0.06, w, h)
		draw_round(canvas, r, Color(top_glow.r, top_glow.g, top_glow.b, (0.045 - 0.006 * float(i)) * alpha), h * 0.48)
	# Faint warm gold horizon inside the lower third.
	for j in 3:
		var gw: float = size.x * (0.72 - 0.12 * float(j))
		var gh: float = 150.0 - 24.0 * float(j)
		var gr := Rect2((size.x - gw) * 0.5, size.y * 0.72 + float(j) * 28.0, gw, gh)
		draw_round(canvas, gr, Color(token("gold_border").r, token("gold_border").g, token("gold_border").b, (0.020 - 0.004 * float(j)) * alpha), gh * 0.45)


static func draw_header_band(canvas: CanvasItem, rect: Rect2, alpha: float = 1.0, accent: Color = Color(0, 0, 0, 0)) -> void:
	"""Slim gradient header/banner strip with thin gold rules, entirely inside `rect`."""
	draw_panel(canvas, rect, Color(token("gold_border").r, token("gold_border").g, token("gold_border").b, 0.85 * alpha), accent, alpha, "sunken", 0.0)
	if rect.size.y > 6.0:
		canvas.draw_line(Vector2(rect.position.x + 12.0, rect.end.y - 1.0), Vector2(rect.end.x - 12.0, rect.end.y - 1.0), Color(token("gold_border").r, token("gold_border").g, token("gold_border").b, 0.7 * alpha), 1.0, true)
