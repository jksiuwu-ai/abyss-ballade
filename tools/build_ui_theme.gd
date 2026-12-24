extends SceneTree
## Generates assets/ui/theme/dark_gold_theme.tres from scripts/ui/ui_tokens.gd.
## Run after importing the Noto TC fonts:
##   godot --headless --path . --script res://tools/build_ui_theme.gd

const Tokens = preload("res://scripts/ui/ui_tokens.gd")
const OUT_PATH := "res://assets/ui/theme/dark_gold_theme.tres"
const SANS := "res://assets/ui/fonts/NotoSansTC-VF.ttf"
const SERIF := "res://assets/ui/fonts/NotoSerifTC-VF.ttf"


func _initialize() -> void:
	_build()
	quit(0)


func _tag(n: String) -> int:
	return TextServerManager.get_primary_interface().name_to_tag(n)


func _font(path: String, weight: float, embolden: float, tabular: bool = false) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = load(path)
	fv.variation_embolden = embolden
	var axes: Dictionary = {}
	axes[_tag("wght")] = weight
	fv.variation_opentype = axes
	if tabular:
		var feats: Dictionary = {}
		feats[_tag("tnum")] = 1
		fv.opentype_features = feats
	return fv


func _flat(bg: Color, border: Color, bw: int = 1, radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 6
	sb.anti_aliasing = true
	return sb


func _build() -> void:
	var sans := _font(SANS, 430.0, 0.0)
	var sans_mid := _font(SANS, 560.0, 0.08)
	var sans_bold := _font(SANS, 740.0, 0.24, true)
	var serif := _font(SERIF, 650.0, 0.12)
	var serif_bold := _font(SERIF, 780.0, 0.24)
	var th := Theme.new()
	th.default_font = sans
	th.default_font_size = 14
	# Palette mirrors ui_tokens.gd under a dedicated custom type.
	for key in Tokens.ALL.keys():
		th.set_color(str(key), "DarkGoldPalette", Tokens.ALL[key])
	# Fonts.
	th.set_font("font", "DarkGoldTitle", serif_bold)
	th.set_font("font", "DarkGoldSubtitle", serif)
	th.set_font("font", "DarkGoldBody", sans)
	th.set_font("font", "DarkGoldButtonText", sans_mid)
	th.set_font("font", "DarkGoldNumber", sans_bold)
	th.set_font("font", "TooltipLabel", sans)
	# Panel.
	var panel := _flat(Color(Tokens.PANEL_BG.r, Tokens.PANEL_BG.g, Tokens.PANEL_BG.b, 0.82), Tokens.GOLD_BORDER, 1, 8)
	panel.content_margin_left = 12.0
	panel.content_margin_right = 12.0
	panel.content_margin_top = 10.0
	panel.content_margin_bottom = 10.0
	th.set_stylebox("panel", "DarkGoldPanel", panel)
	th.set_type_variation("DarkGoldPanel", "PanelContainer")
	th.set_font("font", "DarkGoldPanel", sans)
	th.set_font_size("font_size", "DarkGoldPanel", 14)
	th.set_color("font_color", "DarkGoldPanel", Tokens.TEXT)
	# Button states.
	th.set_type_variation("DarkGoldButton", "Button")
	th.set_font("font", "DarkGoldButton", sans_mid)
	th.set_font_size("font_size", "DarkGoldButton", 14)
	th.set_stylebox("normal", "DarkGoldButton", _flat(Color("#151A3A"), Tokens.GOLD_BORDER, 1, 7))
	th.set_stylebox("hover", "DarkGoldButton", _flat(Color("#222858"), Tokens.GOLD_HI, 1, 7))
	th.set_stylebox("pressed", "DarkGoldButton", _flat(Color("#0B1026"), Tokens.GOLD_BORDER, 1, 7))
	th.set_stylebox("disabled", "DarkGoldButton", _flat(Color(0.15, 0.15, 0.23, 0.45), Tokens.ICON_DISABLED, 1, 7))
	var focus := _flat(Color(0, 0, 0, 0), Tokens.GOLD_HI, 2, 7)
	th.set_stylebox("focus", "DarkGoldButton", focus)
	th.set_color("font_color", "DarkGoldButton", Tokens.TEXT)
	th.set_color("font_hover_color", "DarkGoldButton", Tokens.GOLD_HI)
	th.set_color("font_pressed_color", "DarkGoldButton", Tokens.GOLD_HI)
	th.set_color("font_focus_color", "DarkGoldButton", Tokens.GOLD_HI)
	th.set_color("font_disabled_color", "DarkGoldButton", Tokens.ICON_DISABLED)
	th.set_color("icon_normal_color", "DarkGoldButton", Tokens.ICON_NORMAL)
	th.set_color("icon_hover_color", "DarkGoldButton", Tokens.ICON_HOVER)
	th.set_color("icon_pressed_color", "DarkGoldButton", Tokens.ICON_HOVER)
	th.set_color("icon_disabled_color", "DarkGoldButton", Tokens.ICON_DISABLED)
	# Icon button.
	th.set_type_variation("IconButton", "Button")
	th.set_font("font", "IconButton", sans_mid)
	th.set_font_size("font_size", "IconButton", 13)
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var base: StyleBox = th.get_stylebox(st, "DarkGoldButton")
		if base is StyleBoxFlat:
			var c := (base as StyleBoxFlat).duplicate() as StyleBoxFlat
			c.set_corner_radius_all(6)
			th.set_stylebox(st, "IconButton", c)
	th.set_constant("icon_max_width", "IconButton", 24)
	th.set_color("icon_normal_color", "IconButton", Tokens.ICON_NORMAL)
	th.set_color("icon_hover_color", "IconButton", Tokens.ICON_HOVER)
	th.set_color("icon_pressed_color", "IconButton", Tokens.ICON_HOVER)
	th.set_color("icon_disabled_color", "IconButton", Tokens.ICON_DISABLED)
	th.set_color("font_color", "IconButton", Tokens.TEXT)
	th.set_color("font_hover_color", "IconButton", Tokens.GOLD_HI)
	# Resource pill.
	th.set_type_variation("ResourcePill", "PanelContainer")
	var pill := _flat(Color(0.03, 0.04, 0.11, 0.92), Color(Tokens.GOLD_BORDER.r, Tokens.GOLD_BORDER.g, Tokens.GOLD_BORDER.b, 0.62), 1, 12)
	pill.content_margin_left = 10.0
	pill.content_margin_right = 10.0
	pill.content_margin_top = 4.0
	pill.content_margin_bottom = 4.0
	th.set_stylebox("panel", "ResourcePill", pill)
	th.set_font("font", "ResourcePill", sans_bold)
	th.set_font_size("font_size", "ResourcePill", 13)
	th.set_color("font_color", "ResourcePill", Tokens.GOLD_HI)
	# Portrait card / info card / tooltip.
	th.set_type_variation("PortraitCard", "PanelContainer")
	th.set_stylebox("panel", "PortraitCard", _flat(Color(0.063, 0.086, 0.18, 0.90), Tokens.GOLD_BORDER, 1, 8))
	th.set_type_variation("InfoCard", "PanelContainer")
	th.set_stylebox("panel", "InfoCard", _flat(Color(0.055, 0.07, 0.16, 0.86), Color(Tokens.GOLD_BORDER.r, Tokens.GOLD_BORDER.g, Tokens.GOLD_BORDER.b, 0.7), 1, 8))
	th.set_type_variation("TooltipPanel", "PanelContainer")
	var tip := _flat(Color(0.035, 0.045, 0.12, 0.95), Tokens.GOLD_BORDER, 1, 6)
	tip.shadow_color = Color(0, 0, 0, 0.35)
	tip.shadow_size = 4
	th.set_stylebox("panel", "TooltipPanel", tip)
	th.set_type_variation("TooltipLabel", "Label")
	th.set_font("font", "TooltipLabel", sans)
	th.set_font_size("font_size", "TooltipLabel", 12)
	th.set_color("font_color", "TooltipLabel", Tokens.TEXT)
	# Grid selector cell (BaseButton). Selected state is applied by the HUD/painter.
	th.set_type_variation("GridSelector", "Button")
	th.set_stylebox("normal", "GridSelector", _flat(Color("#111731"), Color(Tokens.GOLD_BORDER.r, Tokens.GOLD_BORDER.g, Tokens.GOLD_BORDER.b, 0.5), 1, 5))
	th.set_stylebox("hover", "GridSelector", _flat(Color("#222858"), Tokens.GOLD_HI, 1, 5))
	th.set_stylebox("pressed", "GridSelector", _flat(Color("#96733E"), Color("#FFF2CC"), 1, 5))
	th.set_stylebox("disabled", "GridSelector", _flat(Color(0.08, 0.09, 0.16, 0.45), Tokens.ICON_DISABLED, 1, 5))
	# Bottom nav item.
	th.set_type_variation("BottomNavItem", "Button")
	th.set_stylebox("normal", "BottomNavItem", _flat(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 6))
	th.set_stylebox("hover", "BottomNavItem", _flat(Color(1, 0.86, 0.58, 0.08), Color(0, 0, 0, 0), 0, 6))
	th.set_stylebox("pressed", "BottomNavItem", _flat(Color(Tokens.GOLD_BORDER, 0.28), Tokens.GOLD_HI, 1, 6))
	th.set_stylebox("focus", "BottomNavItem", _flat(Color(0, 0, 0, 0), Tokens.GOLD_HI, 1, 6))
	th.set_color("font_color", "BottomNavItem", Tokens.TEXT_MUTED)
	th.set_color("font_hover_color", "BottomNavItem", Tokens.GOLD_HI)
	th.set_color("font_pressed_color", "BottomNavItem", Tokens.GOLD_HI)
	# Gold toggle (CheckButton) and slider (HSlider).
	th.set_type_variation("GoldToggle", "CheckButton")
	th.set_color("font_color", "GoldToggle", Tokens.TEXT)
	th.set_color("font_pressed_color", "GoldToggle", Tokens.GOLD_HI)
	th.set_color("icon_normal_color", "GoldToggle", Tokens.ICON_DISABLED)
	th.set_color("icon_pressed_color", "GoldToggle", Tokens.GOLD_HI)
	th.set_type_variation("GoldSlider", "HSlider")
	var track := _flat(Color("#0B1026"), Color(Tokens.GOLD_BORDER.r, Tokens.GOLD_BORDER.g, Tokens.GOLD_BORDER.b, 0.6), 1, 3)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	th.set_stylebox("slider", "GoldSlider", track)
	th.set_stylebox("grabber_area", "GoldSlider", _flat(Tokens.GOLD_BORDER, Color(0, 0, 0, 0), 0, 3))
	th.set_stylebox("grabber_area_highlight", "GoldSlider", _flat(Tokens.GOLD_HI, Color(0, 0, 0, 0), 0, 3))
	# Save resource.
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/theme"))
	var err: int = ResourceSaver.save(th, OUT_PATH)
	print("BUILD_UI_THEME path=", OUT_PATH, " err=", err, " types=", th.get_type_list().size())
