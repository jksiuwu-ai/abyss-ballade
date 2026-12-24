extends PanelContainer
## Reusable dark-navy / gold-gradient panel. Drop into future Control scenes; the
## immediate-mode HUD uses the same UiSkin.draw_panel painter directly.

const UiSkin = preload("res://scripts/ui/ui_skin.gd")
@export var accent: Color = Color(0, 0, 0, 0)
@export var corner_radius: float = 8.0

func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())

func _draw() -> void:
	UiSkin.draw_panel(self, Rect2(Vector2.ZERO, size), UiSkin.token("gold_border"), accent, 1.0, "", corner_radius)
