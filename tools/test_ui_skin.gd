extends SceneTree
## Acceptance gate for the Dark Gold / Noto UI reskin: theme tokens, bundled fonts,
## original SVG icons, reusable components, no pixel-font remnants, frozen layout.

const Tokens = preload("res://scripts/ui/ui_tokens.gd")
const UiSkin = preload("res://scripts/ui/ui_skin.gd")
const PF = preload("res://scripts/combat/pixel_font.gd")

var _pass: int = 0
var _fail: int = 0


func _initialize() -> void:
	_run()
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("PASS ", label)
	else:
		_fail += 1
		print("FAIL ", label, (" | " + detail) if detail != "" else "")


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f != null else ""


func _run() -> void:
	# --- Theme ---
	UiSkin.reload_theme()
	var th: Theme = UiSkin.get_theme()
	_check(th != null, "theme_resource_loads")
	var colors_ok: bool = th != null
	if th != null:
		colors_ok = colors_ok and th.has_color("gold_border", "DarkGoldPalette") and th.get_color("gold_border", "DarkGoldPalette").is_equal_approx(Tokens.GOLD_BORDER)
		colors_ok = colors_ok and th.get_color("gold_hi", "DarkGoldPalette").is_equal_approx(Tokens.GOLD_HI)
		colors_ok = colors_ok and th.get_color("success", "DarkGoldPalette").is_equal_approx(Tokens.SUCCESS)
		colors_ok = colors_ok and th.get_color("magic", "DarkGoldPalette").is_equal_approx(Tokens.MAGIC)
		colors_ok = colors_ok and th.get_color("danger", "DarkGoldPalette").is_equal_approx(Tokens.DANGER)
	_check(colors_ok, "theme_palette_matches_tokens")
	var exact_hex: bool = Tokens.GOLD_BORDER.to_html(false) == "c9a45c" and Tokens.GOLD_HI.to_html(false) == "f2d492" and Tokens.TEXT.to_html(false) == "f5efe2" and Tokens.TEXT_MUTED.to_html(false) == "a9a3bc" and Tokens.MAGIC.to_html(false) == "b45cff" and Tokens.MAGENTA.to_html(false) == "ff4fd8" and Tokens.SUCCESS.to_html(false) == "7cff6b" and Tokens.DANGER.to_html(false) == "ff4b4b"
	_check(exact_hex, "palette_hex_values_exact")
	var component_types: Array = ["DarkGoldPanel", "DarkGoldButton", "IconButton", "ResourcePill", "PortraitCard", "InfoCard", "GridSelector", "BottomNavItem", "GoldToggle", "GoldSlider", "TooltipPanel"]
	var types_ok: bool = th != null
	if th != null:
		for ty in component_types:
			if not th.get_type_list().has(ty):
				types_ok = false
	_check(types_ok, "theme_declares_all_component_types")

	# --- Fonts ---
	_check(FileAccess.file_exists("res://assets/ui/fonts/NotoSansTC-VF.ttf") and FileAccess.file_exists("res://assets/ui/fonts/NotoSerifTC-VF.ttf"), "noto_tc_fonts_bundled")
	_check(FileAccess.file_exists("res://assets/ui/fonts/OFL-NotoSansTC.txt") and FileAccess.file_exists("res://assets/ui/fonts/OFL-NotoSerifTC.txt"), "ofl_licenses_bundled")
	var pf_src: String = _read("res://scripts/combat/pixel_font.gd")
	_check(not pf_src.contains("GLYPHS") and not pf_src.contains("_paint_ascii") and not pf_src.contains("draw_rect("), "pixel_font_glyph_table_removed")
	var sizes_ok: bool = PF.line_height(1) > 0 and PF.text_width("測試 Abyss 123", 2) > 60 and PF.text_width("12345", 2) > 0
	_check(sizes_ok, "noto_typography_measures_cjk_and_digits", "w=%d" % PF.text_width("測試 Abyss 123", 2))

	# --- Icons ---
	var icon_names: Array = ["star_emblem", "orb_ball", "currency", "arrow_left", "arrow_right", "arrow_up", "arrow_down", "grabber"]
	var icons_ok: bool = true
	var dims_ok: bool = true
	for nm in icon_names:
		var tex: Texture2D = UiSkin.icon_texture(str(nm))
		if tex == null:
			icons_ok = false
		else:
			var svg_txt: String = _read("res://assets/ui/icons/%s.svg" % str(nm))
			if not svg_txt.contains("viewBox=\"0 0 256 256\"") or not svg_txt.contains("stroke-linecap=\"round\"") or tex.get_width() != 256:
				dims_ok = false
	_check(icons_ok and dims_ok, "all_original_svg_icons_load_256", "count=%d" % icon_names.size())

	# --- Reusable components ---
	var comp_ok: bool = true
	for p in ["dark_gold_panel", "dark_gold_button", "icon_button", "resource_pill", "portrait_card", "info_card", "grid_selector", "bottom_nav_item", "gold_toggle", "gold_slider", "tooltip_panel"]:
		var scr = load("res://scripts/ui/components/%s.gd" % p)
		if scr == null or not scr.can_instantiate():
			comp_ok = false
	_check(comp_ok, "eleven_reusable_components_compile")

	# --- HUD skin integration ---
	var h_src: String = _read("res://scripts/combat/hud.gd")
	_check(not h_src.contains("_draw_bitmap") and not h_src.contains("_pixel_disc") and not h_src.contains("_orb_palette"), "hud_pixel_bitmap_draw_helpers_removed")
	_check(h_src.contains("UiSkin.draw_panel") and h_src.contains("UiSkin.draw_bar") and h_src.contains("UiSkin.draw_icon"), "hud_uses_shared_skin_painters")
	_check(not _read("res://assets/ui/theme/dark_gold_theme.tres").is_empty(), "theme_tres_file_exists")

	# --- Frozen layout: before vs after ---
	var before_path := "res://docs/ui_layout_before.json"
	var after_path := "res://docs/ui_layout_after.json"
	if FileAccess.file_exists(before_path) and FileAccess.file_exists(after_path):
		var b = JSON.parse_string(_read(before_path))
		var a = JSON.parse_string(_read(after_path))
		_check(str(JSON.stringify(a)) == str(JSON.stringify(b)), "layout_before_after_contract_identical")
	else:
		_check(false, "layout_before_after_present", "run ui_layout_snapshot for after")

	print("UI_SKIN_TEST_RESULT pass=%d fail=%d" % [_pass, _fail])
