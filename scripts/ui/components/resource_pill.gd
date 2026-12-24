extends PanelContainer
## Black/navy rounded resource capsule (icon + gold value) for future Control scenes.

const UiSkin = preload("res://scripts/ui/ui_skin.gd")
@export var icon_name: String = ""
@export var value_text: String = ""

func _ready() -> void:
	theme_type_variation = "ResourcePill"
