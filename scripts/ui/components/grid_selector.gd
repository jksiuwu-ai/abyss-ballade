extends GridContainer
## 3x3 selection grid for future formation/skill screens. Unselected cells are dark
## navy with a gold outline; selected cells are gold with a check mark.

const UiSkin = preload("res://scripts/ui/ui_skin.gd")
@export var selected_index: int = -1:
	set(v):
		selected_index = v
		queue_redraw()
		for i in get_child_count():
			if get_child(i) is Control:
				(get_child(i) as Control).queue_redraw()

func _ready() -> void:
	columns = 3
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 6)

func _draw() -> void:
	for i in get_child_count():
		var c := get_child(i) as Control
		if c == null:
			continue
		var s := str(i) if i >= 10 else str(i)
		# Visual state is exposed for custom cell scripts; cells themselves use GridSelector theme.
		c.set_meta("grid_selected", i == selected_index)
