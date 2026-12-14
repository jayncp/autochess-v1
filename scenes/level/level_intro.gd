class_name LevelIntro
extends Modal
## 关卡开场的框（教学关，docs/design/ui.md 6.3）：外框同对话框，顶上的菱形里是书的图标，标题"第 N 关 · 关卡名"；
## 这一关的文字（翻译表 level_intro.<id>，[b] 是强调），有说明的关下面一栏"说明"：时机和词条，画法和文字同细看面板（CardDetail.term_row）；
## 最下面"开始"。点"开始"、点框外、Esc 都是关掉。进关时弹一次，布阵页上关卡名左边的按钮再打开。

const WIDTH := 1100.0
const ICON := preload("res://assets/ui/icons/intro.png")


static func open(parent: Node, level_id: String) -> LevelIntro:
	var layer := LevelIntro.new()
	layer.close_on_outside = true
	layer._build(level_id)
	parent.add_child(layer)
	return layer


func _build(level_id: String) -> void:
	var column := Dialog.frame(self, tr("ui.level_intro.title") % [LevelDB.number(level_id), tr("level." + level_id)], WIDTH)
	var box: Dialog.Box = column.get_parent().get_parent()
	box.emblem_icon = ICON
	var inner := WIDTH - 120
	var text := UiLabel.prose(tr("level_intro." + level_id))
	text.name = "Text"
	text.custom_minimum_size.x = inner
	column.add_child(text)
	var terms := LevelDB.terms(level_id)
	if terms:
		column.add_child(Dialog.gap(30))
		var glossary := VBoxContainer.new()
		glossary.name = "Glossary"
		glossary.add_theme_constant_override("separation", 0)
		glossary.add_child(CardDetail.section_head("ui.detail.glossary"))
		for term in terms:
			glossary.add_child(CardDetail.term_row(term, inner))
		column.add_child(glossary)
	column.add_child(Dialog.gap(36))
	var start := UiButton.make("ui.level_intro.start", &"PrimaryButton", Vector2(260, 80), 32)
	start.name = "Start"
	start.touch_hit = true
	start.size_flags_horizontal = SIZE_SHRINK_CENTER
	start.pressed.connect(close)
	column.add_child(start)
