extends HSlider
## Gold round-handle slider for future settings screens. Track and fill are rounded;
## the handle uses the original generated grabber SVG.

const UiSkin = preload("res://scripts/ui/ui_skin.gd")

func _ready() -> void:
	theme_type_variation = "GoldSlider"
	custom_minimum_size = Vector2(180, 24)
	var tex: Texture2D = null
	if ResourceLoader.exists("res://assets/ui/icons/grabber.svg"):
		tex = load("res://assets/ui/icons/grabber.svg")
	if tex != null:
		add_theme_icon_override("grabber", tex)
		add_theme_icon_override("grabber_highlight", tex)
		add_theme_icon_override("grabber_disabled", tex)
