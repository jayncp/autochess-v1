class_name RunStatus
extends Modal
## 这一局的概况（docs/plans/adventure-mvp-ui.md 4.1，样稿 mockups/adventure/build_status_*.png）：点左下角的牌子展开，挂在它上面，
## 尖角指着它；叉在面板自己的右上角，点框外也关。上面是回合进度（RoundTrack），标题旁边是图例；
## 下面是天赋，三个座一排：拿到的是徽章和说明（天赋还没有名字），没到的是座和"第 N 回合"；有额外的天赋（不占座的）时下面一行"额外"，
## 每条是徽章、说明和小字的来源（"来自"那条天赋的小徽章和第几回合、那个事件的图标和名字，或"调试"），三条一排、和座对齐，多了换行。
## 再下面是选过的特殊事件（docs/plans/events.md 第 6 节）：一个一项，图标、名字和第几回合，放弃了的淡、写"（放弃）"；一个都没有时不画。

const WIDTH_MARGIN := 12.0
const GAP := 22.0
const GOLD := Color("ffd98a")
const SERIF := preload("res://assets/fonts/serif_heavy.tres")
const SANS_MEDIUM := preload("res://assets/fonts/sans_medium.tres")
## 图例：图标、文字
const LEGEND := [["round_talent", "ui.adventure.mark_talent"], ["round_event", "ui.adventure.mark_event"],
	["round_elite", "ui.adventure.mark_elite"], ["round_final", "ui.adventure.mark_final"], ["round_win", "ui.adventure.win"],
	["round_draw", "ui.adventure.draw"], ["round_loss", "ui.adventure.loss"]]

var run: AdventureRun
## 牌子在画布上的范围（面板挂在它上面，尖角指着它的中间）
var anchor := Rect2()
var track := RoundTrack.new()
var _panel := PanelContainer.new()
var _tip := Control.new()


static func open(parent: Control, run_: AdventureRun, anchor_: Rect2) -> RunStatus:
	var status := RunStatus.new()
	status.run = run_
	status.anchor = anchor_
	status._build()
	parent.add_child(status)
	return status


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.027, 0.063, 0.35)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(dim)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.04, 0.05, 0.13, 0.97)
	box.set_corner_radius_all(8)
	box.border_color = Color(GOLD, 0.8)
	box.set_border_width_all(2)
	box.shadow_color = Color(0, 0, 0, 0.6)
	box.shadow_size = 24
	box.content_margin_left = 34
	box.content_margin_right = 34
	box.content_margin_top = 26
	box.content_margin_bottom = 30
	_panel.add_theme_stylebox_override("panel", box)
	_panel.mouse_filter = MOUSE_FILTER_STOP
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	_panel.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 30)
	head.add_child(_title("ui.adventure.round"))
	for entry in LEGEND:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		var icon := TextureRect.new()
		icon.texture = RunPlaque.icon_of(entry[0])
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2(30, 30)
		icon.size_flags_vertical = SIZE_SHRINK_CENTER
		item.add_child(icon)
		var label := Label.new()
		label.text = entry[1]
		label.add_theme_font_override("font", SANS_MEDIUM)
		label.add_theme_font_size_override("font_size", 20)
		label.add_theme_color_override("font_color", Color(1, 0.94, 0.84, 0.85))
		item.add_child(label)
		head.add_child(item)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 50
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(spacer)
	column.add_child(head)
	track.icon = 46.0 if global_var.touch else 42.0
	track.show_run(run)
	column.add_child(track)
	column.add_child(_talents())
	if run.player.event_log:
		column.add_child(_events())
	var close := Dialog.add_close_button(_panel, close)
	close.name = "Close"
	_tip.mouse_filter = MOUSE_FILTER_IGNORE
	_tip.draw.connect(func():
		var c := _tip.size / 2
		_tip.draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(_tip.size.x, 0), Vector2(c.x, _tip.size.y)]), Color(0.04, 0.05, 0.13, 0.97))
		_tip.draw_polyline(PackedVector2Array([Vector2(0, 0), Vector2(c.x, _tip.size.y), Vector2(_tip.size.x, 0)]), Color(GOLD, 0.8), 2, true))
	add_child(_tip)
	resized.connect(_layout)


func _ready() -> void:
	_layout()
	_layout.call_deferred()  # 说明折行之后高度才定


## 金色的标题
func _title(key: String) -> Label:
	var title := Label.new()
	title.text = key
	title.theme_type_variation = &"TitleLabel"
	title.add_theme_font_size_override("font_size", 34)
	var gold := ShaderMaterial.new()
	gold.shader = Dialog.GOLD_TEXT_SHADER
	gold.set_shader_parameter("height", 48.0)
	title.material = gold
	return title


## 天赋：标题，一道线，三个座一排（拿到的：徽章和说明；没到的：座和"第 N 回合"，这一回合要选的发亮）
func _talents() -> VBoxContainer:
	var block := VBoxContainer.new()
	block.name = "Talents"
	block.add_theme_constant_override("separation", 16)
	block.add_child(_title("ui.adventure.mark_talent"))
	var line := ColorRect.new()
	line.color = Color(GOLD, 0.2)
	line.custom_minimum_size.y = 1
	block.add_child(line)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	var rounds := run.talent_rounds()
	var seats := run.talent_seats()
	for i in rounds.size():
		var item := HBoxContainer.new()
		item.size_flags_horizontal = SIZE_EXPAND_FILL
		item.add_theme_constant_override("separation", 16)
		var text: Label
		if seats[i]:
			item.add_child(TalentBadge.make(seats[i], 72))
			text = UiLabel.make(TalentDB.desc(seats[i]), SANS_MEDIUM, 21, Color(1, 1, 1, 0.9))
			text.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.size_flags_horizontal = SIZE_EXPAND_FILL
		else:
			item.add_child(TalentBadge.make("", 64, rounds[i], rounds[i] == run.player.turn))
			text = UiLabel.make(tr("ui.adventure.round_n") % rounds[i], SANS_MEDIUM, 21, Color(1, 0.94, 0.84, 0.45))
		text.size_flags_vertical = SIZE_SHRINK_CENTER
		item.add_child(text)
		row.add_child(item)
	block.add_child(row)
	var extras := run.extra_talents()
	if extras:
		block.add_child(_extras(extras, maxi(rounds.size(), 1)))
	return block


## 额外的天赋："额外"，下面每条一项（徽章；说明，下面小字的来源），columns 条一排（和座一样宽、一样的间距），最后一排用空的补齐
func _extras(extras: Array, columns: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Extras"
	box.add_theme_constant_override("separation", 12)
	box.add_child(UiLabel.make(tr("ui.adventure.extra"), SERIF, 24, Color(GOLD, 0.85)))
	var row: HBoxContainer
	for k in extras.size() + posmod(-extras.size(), columns):
		if k % columns == 0:
			row = HBoxContainer.new()
			row.add_theme_constant_override("separation", 26)
			box.add_child(row)
		var item := HBoxContainer.new()
		item.size_flags_horizontal = SIZE_EXPAND_FILL
		item.add_theme_constant_override("separation", 16)
		row.add_child(item)
		if k >= extras.size():
			continue
		var entry: Dictionary = extras[k]
		item.name = "Extra%d" % k
		var badge := TalentBadge.make(entry.id, 64)
		badge.size_flags_vertical = SIZE_SHRINK_CENTER
		item.add_child(badge)
		var text := VBoxContainer.new()
		text.size_flags_horizontal = SIZE_EXPAND_FILL
		text.size_flags_vertical = SIZE_SHRINK_CENTER
		text.add_theme_constant_override("separation", 4)
		var desc := UiLabel.make(TalentDB.desc(entry.id), SANS_MEDIUM, 21, Color(1, 1, 1, 0.9))
		desc.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(desc)
		text.add_child(_source(entry))
		item.add_child(text)
	return box


## 一条额外的天赋的来源（小字）："来自"，按来源的种类：给它的天赋的小徽章和"第 N 回合的天赋"、给它的事件的图标和名字、"调试"
func _source(entry: Dictionary) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.name = "Source"
	line.add_theme_constant_override("separation", 6)
	var dim := Color(1, 0.94, 0.84, 0.6)
	line.add_child(UiLabel.make(tr("ui.adventure.extra_from"), SANS_MEDIUM, 17, dim))
	var source: Dictionary = entry.source
	var caption := ""
	match source.kind:
		"talent":
			var badge := TalentBadge.make(source.id, 22)
			badge.size_flags_vertical = SIZE_SHRINK_CENTER
			line.add_child(badge)
			var giver: Array = run.player.talents.filter(func(t): return t.id == source.id)
			caption = tr("ui.adventure.extra_from_talent") % int(giver[0].turn) if giver else ""
		"event":
			var icon := TextureRect.new()
			icon.texture = EventCard.icon(source.id)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.custom_minimum_size = Vector2.ONE * 24
			icon.size_flags_vertical = SIZE_SHRINK_CENTER
			line.add_child(icon)
			caption = EventDB.event_name(source.id)
		"debug":
			caption = tr("ui.adventure.extra_from_debug")
	var label := UiLabel.make(caption, SANS_MEDIUM, 17, dim)
	label.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	line.add_child(label)
	return line


## 选过的事件：标题，一道线，一个一项（图标、名字、第几回合；放弃了的淡、写"（放弃）"）
func _events() -> VBoxContainer:
	var block := VBoxContainer.new()
	block.name = "Events"
	block.add_theme_constant_override("separation", 16)
	block.add_child(_title("ui.event.chosen"))
	var line := ColorRect.new()
	line.color = Color(GOLD, 0.2)
	line.custom_minimum_size.y = 1
	block.add_child(line)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 36)
	row.add_theme_constant_override("v_separation", 10)
	for entry in run.player.event_log:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 12)
		var icon := TextureRect.new()
		icon.texture = EventCard.icon(entry.event)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2.ONE * 64
		item.add_child(icon)
		var skipped: bool = entry.end == "skip"
		var text := VBoxContainer.new()
		text.alignment = BoxContainer.ALIGNMENT_CENTER
		text.add_child(UiLabel.make(EventDB.event_name(entry.event) + (tr("ui.event.skipped") if skipped else ""), SERIF, 24, Color("ffcf6a")))
		text.add_child(UiLabel.make(tr("ui.adventure.round_n") % entry.turn, SANS_MEDIUM, 19, Color(1, 0.94, 0.84, 0.6)))
		item.add_child(text)
		item.modulate.a = 0.5 if skipped else 1.0
		row.add_child(item)
	block.add_child(row)
	return block


## 面板贴着牌子的上面，左边和牌子对齐，宽到安全区的右边
func _layout() -> void:
	var safe := SafeArea.margins(get_viewport())
	var right: float = size.x - safe.right - WIDTH_MARGIN
	var left := anchor.position.x - 6
	_panel.size = Vector2(right - left, 0)
	_panel.size = Vector2(right - left, _panel.get_combined_minimum_size().y)
	_panel.position = Vector2(left, anchor.position.y - GAP - _panel.size.y)
	_tip.size = Vector2(26, 14)
	_tip.position = Vector2(anchor.get_center().x - 13, _panel.get_rect().end.y - 2)


## 点框外关闭
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		close()
