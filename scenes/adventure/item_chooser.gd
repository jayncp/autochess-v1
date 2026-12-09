class_name ItemChooser
extends Modal
## 调试版的"拿一张效果牌"（齿轮菜单里，docs/plans/target-items.md 第 9 节）：对话框的框里每种效果牌一个按钮（名字），
## 点了就拿一张、面板关掉；右上角叉、点框外关闭。方便每种试一次。

const WIDTH := 1200.0
const COLUMNS := 4

var _on_pick: Callable


## 打开；on_pick(效果牌的 id) 是点了某一种时做什么
static func open(parent: Node, on_pick: Callable) -> ItemChooser:
	var chooser := ItemChooser.new()
	chooser._on_pick = on_pick
	chooser._build()
	parent.add_child(chooser)
	return chooser


func _build() -> void:
	var column := Dialog.frame(self, tr("ui.adventure.debug_item"), WIDTH)
	Dialog.add_close_button(column.get_parent().get_parent(), close)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	column.add_child(grid)
	for id in ItemDB.all():
		var button := UiButton.new()
		button.text = ItemDB.item_name(id)
		button.name = id
		button.custom_minimum_size = Vector2((WIDTH - 160) / COLUMNS - 16, 64 if not global_var.touch else 96)
		button.add_theme_font_size_override("font_size", 24)
		button.pressed.connect(func():
			close()
			_on_pick.call(id))
		grid.add_child(button)
