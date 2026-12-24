extends Button
## Bottom navigation item: icon above a small caption; selected uses gold accent.

const UiSkin = preload("res://scripts/ui/ui_skin.gd")
@export var icon_name: String = "":
	set(v):
		icon_name = v
		icon = UiSkin.icon_texture(v)

func _ready() -> void:
	theme_type_variation = "BottomNavItem"
	toggle_mode = true
	flat = false
	vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if icon == null and icon_name != "":
		icon = UiSkin.icon_texture(icon_name)
