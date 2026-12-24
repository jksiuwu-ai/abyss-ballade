extends PanelContainer
## Compact character card: clipped portrait, blue index badge, bold HP text, thin
## green HP bar, optional rarity icon and glowing green selected frame.

const UiSkin = preload("res://scripts/ui/ui_skin.gd")
@export var selected: bool = false:
	set(v):
		selected = v
		queue_redraw()
@export var hp_ratio: float = 1.0:
	set(v):
		hp_ratio = clampf(v, 0.0, 1.0)
		queue_redraw()

func _ready() -> void:
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())

func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var border: Color = UiSkin.token("success") if selected else UiSkin.token("gold_border")
	UiSkin.draw_panel(self, r, border, Color(0, 0, 0, 0), 1.0, "normal" if not selected else "raised", 8.0)
	if selected:
		UiSkin.draw_round(self, r.grow(-2.0), Color(0, 0, 0, 0), 6.0, Color(UiSkin.token("success").r, UiSkin.token("success").g, UiSkin.token("success").b, 0.55), 1.2)
	# Thin green HP strip docked inside the bottom edge.
	var bar := Rect2(8.0, size.y - 14.0, maxf(0.0, size.x - 16.0), 5.0)
	UiSkin.draw_bar(self, bar, hp_ratio, UiSkin.token("success"), UiSkin.token("bar_bg"), UiSkin.token("gold_border"), false, 0, 1.0)
