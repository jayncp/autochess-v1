class_name ItemChooser
extends Modal
## 调试版的"拿一张效果牌"（齿轮菜单里，docs/plans/target-items.md 第 9 节）：对话框的框里每种效果牌一个按钮（名字），
## 点了就拿一张、面板关掉；右上角叉、点框外关闭。方便每种试一次。"指定下一个事件"（docs/plans/events.md 第 7 节）也用它，按钮是每个事件。

const WIDTH := 1200.0
const COLUMNS := 4

var _on_pick: Callable
var _title := "ui.adventure.debug_item"
## 每个按钮 [id, 名字]；不给是全部效果牌
var _entries: Array = []


## 打开；on_pick(id) 是点了某一个时做什么；title 是标题的翻译 key，entries 是按钮（[id, 名字]，不给是全部效果牌）
static func open(parent: Node, on_pick: Callable, title := "ui.adventure.debug_item", entries := []) -> ItemChooser:
	var chooser := ItemChooser.new()
	chooser._on_pick = on_pick
	chooser._title = title
	chooser._entries = entries if entries else ItemDB.all().keys().map(func(id): return [id, ItemDB.item_name(id)])
	chooser._build()
	parent.add_child(chooser)
	return chooser


func _build() -> void:
	var column := Dialog.frame(self, tr(_title), WIDTH)
	Dialog.add_close_button(column.get_parent().get_parent(), close)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	column.add_child(grid)
	for entry in _entries:
		var id: String = entry[0]
		var button := UiButton.new()
		button.text = entry[1]
		button.name = id
		button.custom_minimum_size = Vector2((WIDTH - 160) / COLUMNS - 16, 64 if not global_var.touch else 96)
		button.add_theme_font_size_override("font_size", 24)
		button.pressed.connect(func():
			close()
			_on_pick.call(id))
		grid.add_child(button)
