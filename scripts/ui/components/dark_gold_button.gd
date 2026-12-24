extends Button
## Reusable dark-gold button with normal/hover/pressed/selected/disabled/focus states.
## Appearance never changes size or position.

const UiSkin = preload("res://scripts/ui/ui_skin.gd")
@export var selected: bool = false

func _ready() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)

func _state() -> String:
	if disabled:
		return "disabled"
	if button_pressed or (is_hovered() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		return "pressed"
	if selected:
		return "selected"
	if has_focus():
		return "focus"
	if is_hovered():
		return "hover"
	return "normal"

func _draw() -> void:
	UiSkin.draw_gold_button(self, Rect2(Vector2.ZERO, size), _state(), 1.0)
	if disabled:
		modulate = Color(1, 1, 1, 0.55)
	else:
		modulate = Color.WHITE
