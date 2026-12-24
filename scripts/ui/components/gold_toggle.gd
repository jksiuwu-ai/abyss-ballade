extends BaseButton
## Gold toggle switch used by future settings screens. Keeps the same widget bounds
## in every state; only track/knob colours and glow change.

const UiSkin = preload("res://scripts/ui/ui_skin.gd")
@export var text: String = ""
@export var checked: bool = false:
	set(v):
		checked = v
		queue_redraw()

func _ready() -> void:
	toggle_mode = true
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(148, 28)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func _pressed() -> void:
	checked = not checked
	queue_redraw()

func _draw() -> void:
	var text_w: float = 0.0
	if text != "":
		var f: Font = UiSkin.get_theme().get_font("font", "DarkGoldButton")
		text_w = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(f, Vector2(0, size.y * 0.5 + 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiSkin.token("text"))
	var tw: float = 48.0
	var th: float = 24.0
	var tr := Rect2(size.x - tw, (size.y - th) * 0.5, tw, th)
	var border: Color = UiSkin.token("gold_hi") if (checked or is_hovered() or has_focus()) else UiSkin.token("gold_border")
	UiSkin.draw_round(self, tr, UiSkin.token("gold_border") if checked else UiSkin.token("bar_bg"), 12.0, border, 1.2)
	var kr: float = 9.0
	var kc := Vector2(tr.position.x + (tw - 12.0 if checked else 12.0), tr.position.y + th * 0.5)
	UiSkin.draw_round(self, Rect2(kc.x - kr, kc.y - kr, kr * 2.0, kr * 2.0), UiSkin.token("gold_hi") if checked else UiSkin.token("text_muted"), kr, Color(0, 0, 0, 0), 0.0, true)
	if disabled:
		modulate = Color(1, 1, 1, 0.45)
