extends Node
## Applies original pixel-art custom mouse cursors:
##   - arrow / pointing hand outside active mouse-aiming gameplay
##   - exact-centre reticle while playing and mouse aim is allowed
##   - falls back to the OS cursor on unsupported/headless platforms
## Purely cosmetic: never touches input routing, aim, draft guard or click logic.

const CursorIcons = preload("res://scripts/combat/cursor_icons.gd")

var combat = null
var hud = null
var current_mode: String = "system"
var custom_available: bool = false

var _icons_ready: bool = false
var _arrow_tex: ImageTexture
var _hand_tex: ImageTexture
var _reticle_tex: ImageTexture

## Test hook: lets logic tests exercise desired_mode() without a real display.
var force_custom_for_test: bool = false


func setup(combat_ref, hud_ref) -> void:
	combat = combat_ref
	hud = hud_ref
	_ensure_icons()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_icons()
	custom_available = _detect_custom_cursor_support()


func _detect_custom_cursor_support() -> bool:
	var ds_name: String = DisplayServer.get_name()
	if ds_name == "headless":
		return false
	return DisplayServer.has_feature(DisplayServer.FEATURE_CUSTOM_CURSOR_SHAPE)


func _ensure_icons() -> void:
	if _icons_ready:
		return
	_icons_ready = true
	_arrow_tex = CursorIcons.arrow_texture()
	_hand_tex = CursorIcons.hand_texture()
	_reticle_tex = CursorIcons.reticle_texture()


## Pure mode selection shared by runtime and tests.
static func desired_mode_for(combat_ref, hud_ref, paused: bool, custom_ok: bool) -> String:
	if not custom_ok:
		return "system"
	if combat_ref == null:
		return "ui"
	if str(combat_ref.state) != "playing":
		return "ui"
	if paused:
		return "ui"
	if combat_ref.upgrade_manager != null and bool(combat_ref.upgrade_manager.draft_active):
		return "ui"
	if combat_ref.fusion_manager != null and bool(combat_ref.fusion_manager.reactor_open):
		return "ui"
	if hud_ref != null:
		if hud_ref.has_method("workshop_open") and bool(hud_ref.workshop_open()):
			return "ui"
		if hud_ref.has_method("is_cursor_aim_allowed") and not bool(hud_ref.is_cursor_aim_allowed()):
			return "ui"
	return "aim"


func _custom_ok() -> bool:
	if force_custom_for_test:
		return true
	return custom_available


func _process(_delta: float) -> void:
	var paused: bool = false
	if is_inside_tree():
		paused = get_tree().paused
	var mode: String = desired_mode_for(combat, hud, paused, _custom_ok())
	if mode != current_mode:
		_apply_mode(mode)


func _apply_mode(mode: String) -> void:
	if not _custom_ok():
		current_mode = "system"
		return
	_ensure_icons()
	current_mode = mode
	if mode == "aim":
		Input.set_custom_mouse_cursor(_reticle_tex, Input.CURSOR_ARROW, CursorIcons.hotspot("reticle"))
		Input.set_custom_mouse_cursor(_reticle_tex, Input.CURSOR_CROSS, CursorIcons.hotspot("reticle"))
	else:
		Input.set_custom_mouse_cursor(_arrow_tex, Input.CURSOR_ARROW, CursorIcons.hotspot("arrow"))
		Input.set_custom_mouse_cursor(_arrow_tex, Input.CURSOR_CROSS, CursorIcons.hotspot("arrow"))
	Input.set_custom_mouse_cursor(_hand_tex, Input.CURSOR_POINTING_HAND, CursorIcons.hotspot("hand"))


func _reset_cursors() -> void:
	if not _custom_ok():
		return
	Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)
	Input.set_custom_mouse_cursor(null, Input.CURSOR_CROSS)
	Input.set_custom_mouse_cursor(null, Input.CURSOR_POINTING_HAND)
	current_mode = "system"


func _exit_tree() -> void:
	_reset_cursors()
