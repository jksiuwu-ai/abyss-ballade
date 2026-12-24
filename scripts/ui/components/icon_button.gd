extends "res://scripts/ui/components/dark_gold_button.gd"
## Dark-gold button with a leading SVG icon (tinted via Theme icon colours).

@export var icon_name: String = "":
	set(v):
		icon_name = v
		icon = UiSkin.icon_texture(v)

func _ready() -> void:
	super._ready()
	theme_type_variation = "IconButton"
	expand_icon = false
	if icon == null and icon_name != "":
		icon = UiSkin.icon_texture(icon_name)
