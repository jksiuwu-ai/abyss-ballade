extends SceneTree
## Renders a standalone UI state sheet: panel variants, all button states, bars,
## and every original SVG icon at 48px and 24px in normal / hover / disabled tints.
## Usage: godot --path . --fixed-fps 30 --resolution 1280x720 --script res://tools/qa_ui_state_sheet.gd -- --out=<dir>

const UiSkin = preload("res://scripts/ui/ui_skin.gd")
const PF = preload("res://scripts/combat/pixel_font.gd")
const Tokens = preload("res://scripts/ui/ui_tokens.gd")

var _out_dir: String = "C:/Users/user/AppData/Local/Temp/opencode/ui_state_sheet"


class Sheet:
	extends Control
	func _draw() -> void:
		var Sk = preload("res://scripts/ui/ui_skin.gd")
		var F = preload("res://scripts/combat/pixel_font.gd")
		var T = preload("res://scripts/ui/ui_tokens.gd")
		Sk.draw_backdrop(self, Vector2(1280, 720), 1.0)
		F.draw_text(self, "DARK GOLD UI — STATE & ICON SHEET", Vector2(640, 22), 4, T.GOLD_HI, 1, Color(0, 0, 0, 0.8), true)
		F.draw_text(self, "原創向量元件／狀態圖示檢查（1280×720）", Vector2(640, 66), 1, T.TEXT_MUTED, 1)
		# Panel variants.
		Sk.draw_panel(self, Rect2(44, 100, 250, 122), T.GOLD_BORDER, Color(0, 0, 0, 0), 1.0, "normal")
		F.draw_text(self, "DarkGoldPanel", Vector2(58, 112), 2, T.GOLD_HI, 0, Color(0, 0, 0, 0.65))
		F.draw_text(self, "深藍紫漸變・1px 金邊・內側金光", Vector2(58, 142), 1, T.TEXT, 0)
		Sk.draw_panel(self, Rect2(310, 100, 250, 122), T.GOLD_BORDER, T.MAGIC, 1.0, "sunken")
		F.draw_text(self, "InfoCard", Vector2(324, 112), 2, T.GOLD_HI, 0, Color(0, 0, 0, 0.65))
		F.draw_text(self, "戰術／技能資料卡（太陽紋章角花）", Vector2(324, 142), 1, T.TEXT, 0)
		Sk.draw_panel(self, Rect2(576, 100, 250, 122), T.SUCCESS, T.SUCCESS, 1.0, "raised")
		F.draw_text(self, "PortraitCard 選中", Vector2(590, 112), 2, T.SUCCESS, 0, Color(0, 0, 0, 0.65))
		Sk.draw_bar(self, Rect2(590, 152, 222, 10), 0.72, T.SUCCESS, T.BAR_BG, T.GOLD_BORDER, false, 0, 1.0)
		F.draw_text(self, "HP 720 / 1000", Vector2(590, 172), 1, T.TEXT, 0)
		Sk.draw_panel(self, Rect2(842, 100, 250, 122), T.DANGER, T.DANGER, 1.0, "danger")
		F.draw_text(self, "Danger / Low HP", Vector2(856, 112), 2, T.DANGER, 0, Color(0, 0, 0, 0.65))
		F.draw_text(self, "危險面板：深紫紅漸變 + 紅金邊", Vector2(856, 142), 1, T.TEXT, 0)
		# Button states.
		F.draw_text(self, "BUTTON STATES", Vector2(44, 244), 2, T.GOLD_HI, 0, Color(0, 0, 0, 0.65))
		var states := ["normal", "hover", "pressed", "selected", "disabled", "focus"]
		var labels := ["Normal", "Hover", "Pressed", "Selected", "Disabled", "Focus"]
		for i in 6:
			var r := Rect2(44.0 + float(i % 3) * 188.0, 274.0 + float(i / 3) * 62.0, 170.0, 42.0)
			Sk.draw_gold_button(self, r, states[i], 1.0)
			var tc: Color = T.TEXT
			if states[i] == "hover" or states[i] == "focus": tc = T.GOLD_HI
			elif states[i] == "pressed": tc = T.GOLD_HI
			elif states[i] == "selected": tc = Color("#241909")
			elif states[i] == "disabled": tc = Color(T.ICON_DISABLED.r, T.ICON_DISABLED.g, T.ICON_DISABLED.b, 0.75)
			F.draw_text(self, labels[i], Vector2(r.position.x + r.size.x * 0.5, r.position.y + 11.0), 2, tc, 1, Color(0, 0, 0, 0.55))
		# Bars.
		F.draw_text(self, "BARS", Vector2(44, 424), 2, T.GOLD_HI, 0, Color(0, 0, 0, 0.65))
		Sk.draw_bar(self, Rect2(44, 454, 360, 16), 0.82, T.SUCCESS, T.BAR_BG, T.GOLD_BORDER, false, 0, 1.0)
		F.draw_text(self, "HP 82%", Vector2(54, 458), 1, Color("#0A1A0A"), 0)
		Sk.draw_bar(self, Rect2(44, 478, 360, 12), 0.56, T.MAGIC, T.BAR_BG, T.GOLD_BORDER, false, 0, 1.0)
		Sk.draw_bar(self, Rect2(44, 500, 360, 10), 0.38, T.MAGENTA, Color("#1C0D24"), T.GOLD_BORDER, false, 8, 1.0)
		Sk.draw_bar(self, Rect2(430, 454, 28, 96), 0.66, T.SUCCESS, T.BAR_BG, T.GOLD_BORDER, true, 4, 1.0)
		F.draw_text(self, "HP", Vector2(438, 558), 1, T.TEXT_MUTED, 0)
		# Icon sizes & tints.
		F.draw_text(self, "SVG ICONS — 48px / 24px", Vector2(520, 424), 2, T.GOLD_HI, 0, Color(0, 0, 0, 0.65))
		var icons := ["star_emblem", "orb_ball", "currency", "arrow_left", "arrow_right", "arrow_up", "arrow_down"]
		for i in icons.size():
			var nm: String = icons[i]
			var x0: float = 520.0 + float(i % 4) * 176.0
			var y0: float = 458.0 + float(i / 4) * 108.0
			var box := Rect2(x0, y0, 56, 56)
			Sk.draw_round(self, box, Color(0.04, 0.055, 0.14, 0.9), 8.0, Color(T.GOLD_BORDER.r, T.GOLD_BORDER.g, T.GOLD_BORDER.b, 0.35), 1.0)
			Sk.draw_icon(self, nm, box.grow(-6.0), T.ICON_NORMAL)
			Sk.draw_icon(self, nm, Rect2(x0 + 66, y0 + 8, 24, 24), T.ICON_HOVER)
			Sk.draw_icon(self, nm, Rect2(x0 + 66, y0 + 36, 24, 24), T.ICON_DISABLED)
			F.draw_text(self, nm, Vector2(x0, y0 + 64), 1, T.TEXT_MUTED, 0)
		F.draw_text(self, "Icon tints: Normal #EDE8DA  ·  Hover/Selected #F2D492  ·  Disabled #777184", Vector2(44, 636), 1, T.TEXT, 0)
		F.draw_text(self, "Noto Serif TC 標題 ／ Noto Sans TC 內文與粗體等寬數字", Vector2(44, 660), 1, T.TEXT_MUTED, 0)
		F.draw_text(self, "0123456789  +00  HP 100/100  SP 56%  TIME 02:47", Vector2(44, 684), 2, T.GOLD_HI, 0, Color(0, 0, 0, 0.65), false, 1, "number")


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out_dir = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_go()


func _go() -> void:
	var sheet := Sheet.new()
	sheet.size = Vector2(1280, 720)
	root.add_child(sheet)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png(_out_dir.path_join("ui_state_sheet.png"))
	print("UI_STATE_SHEET_DONE ", _out_dir)
	sheet.queue_free()
	await process_frame
	quit(0)
