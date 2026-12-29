class_name RunStatus
extends StatusPanel
## 冒险这一局的概况（docs/design/ui.md 6.9，样稿 mockups/adventure/build_status_*.png）：样子和天赋在 StatusPanel；
## 这里是冒险的回合进度和图例，天赋下面另有选过的特殊事件：一个一项，图标、名字和第几回合，放弃了的淡、写"（放弃）"；一个都没有时不画。

## 图例：图标、文字
const LEGEND := [["round_talent", "ui.adventure.mark_talent"], ["round_event", "ui.adventure.mark_event"],
	["round_elite", "ui.adventure.mark_elite"], ["round_final", "ui.adventure.mark_final"], ["round_win", "ui.adventure.win"],
	["round_draw", "ui.adventure.draw"], ["round_loss", "ui.adventure.loss"]]

var run: AdventureRun


static func open(parent: Control, run_: AdventureRun, anchor_: Rect2) -> RunStatus:
	var status := RunStatus.new()
	status.close_on_outside = true
	status.run = run_
	status.anchor = anchor_
	status.talents = {"rounds": run_.talent_rounds(), "seats": run_.talent_seats(), "turn": run_.player.turn,
		"extras": run_.extra_talents(), "taken": run_.player.talents}
	status._build()
	parent.add_child(status)
	return status


func _legend() -> Array:
	return LEGEND


func _make_track() -> RoundTrack:
	var made := RoundTrack.new()
	made.show_run(run)
	return made


func _add_more() -> void:
	if run.player.event_log:
		_column.add_child(_events())


## 选过的事件：标题，一道线，一个一项（图标、名字、第几回合；放弃了的淡、写"（放弃）"）
func _events() -> VBoxContainer:
	var block := VBoxContainer.new()
	block.name = "Events"
	block.add_theme_constant_override("separation", 16)
	block.add_child(UiLabel.title("ui.event.chosen", 34, 48.0))
	var line := ColorRect.new()
	line.color = Color(UiStyle.GOLD, 0.2)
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
		text.add_child(UiLabel.make(EventDB.event_name(entry.event) + (tr("ui.event.skipped") if skipped else ""), UiStyle.SERIF_HEAVY, 24, Color("ffcf6a")))
		text.add_child(UiLabel.make(tr("ui.adventure.round_n") % entry.turn, UiStyle.SANS_MEDIUM, 19, Color(1, 0.94, 0.84, 0.6)))
		item.add_child(text)
		item.modulate.a = 0.5 if skipped else 1.0
		row.add_child(item)
	block.add_child(row)
	return block
