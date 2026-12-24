extends PanelContainer
## Dark translucent tactical / skill info card with a gold title. Pair with an
## optional 3x3 GridSelector inside for future Control-based screens.

const UiSkin = preload("res://scripts/ui/ui_skin.gd")

func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())

func _draw() -> void:
	UiSkin.draw_panel(self, Rect2(Vector2.ZERO, size), UiSkin.token("gold_border"), UiSkin.token("magic"), 1.0, "sunken", 8.0)
