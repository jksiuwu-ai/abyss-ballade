class_name CombatInput
extends RefCounted
## Registers gameplay InputMap actions at runtime (WASD/arrows, left stick,
## fire mouse/trigger, F autofire, Space Nova, debug keys). No project.godot
## serialization fragility and works in editor / exported builds.

const ACTIONS := {
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"toggle_autofire": [KEY_F],
	"nova": [KEY_SPACE],
	"pause": [KEY_P, KEY_ESCAPE],
	"restart": [KEY_R],
	"debug_level_up": [KEY_F1],
	"debug_reactor": [KEY_F2],
	"debug_checkpoint": [KEY_F3],
	"debug_invincible": [KEY_F4],
	"debug_boss": [KEY_F5],
	"debug_cutout_2d": [KEY_F6],
	"toggle_layout_mode": [KEY_F7],
	"debug_scroll_x2": [KEY_F8],
	"toggle_scroll_debug": [KEY_F9],
}


static func ensure_actions() -> void:
	for action in ACTIONS.keys():
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for code in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.keycode = code
			ev.physical_keycode = code
			InputMap.action_add_event(action, ev)
	_add_axis("move_left", JOY_AXIS_LEFT_X, -1.0, "move_left_joy")
	_add_axis("move_right", JOY_AXIS_LEFT_X, 1.0, "move_right_joy")
	_add_axis("move_up", JOY_AXIS_LEFT_Y, -1.0, "move_up_joy")
	_add_axis("move_down", JOY_AXIS_LEFT_Y, 1.0, "move_down_joy")
	if not InputMap.has_action("fire"):
		InputMap.add_action("fire", 0.2)
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("fire", mouse)
		var btn := InputEventJoypadButton.new()
		btn.button_index = JOY_BUTTON_A
		InputMap.action_add_event("fire", btn)
		# Right trigger (axis 5) also fires.
		var trig := InputEventJoypadMotion.new()
		trig.axis = JOY_AXIS_TRIGGER_RIGHT
		trig.axis_value = 1.0
		InputMap.action_add_event("fire", trig)


static func _add_axis(action: String, axis: int, axis_value: float, tag: String) -> void:
	if InputMap.action_get_events(action).any(func(e): return e is InputEventJoypadMotion and e.axis == axis and is_equal_approx(e.axis_value, axis_value)):
		return
	var motion := InputEventJoypadMotion.new()
	motion.axis = axis
	motion.axis_value = axis_value
	motion.device = -1
	InputMap.action_add_event(action, motion)
