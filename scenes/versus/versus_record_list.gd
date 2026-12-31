class_name VersusRecordList
extends RecordList
## 多人的对局记录的列表（docs/design/ui.md 6.12）：样子、"留着"、删除、一行行往下加都是单人的那一套（RecordList）。
## 自己当房主打的局才有记录。一行：结束的时间、自己第几名（没打完写"未完成"，从头到尾在观战写"观战"）、打到第几回合、几人场、几个真人。
## 只读文件头（VersusRecord.read_header）：一局解开有 1 MB 左右，不整个读。点一行打开那一局的名次表（VersusResult）。

const TEXT := Color(1, 1, 1, 0.8)


func folder() -> String:
	return VersusRecord.dir


func empty_text() -> String:
	return "ui.versus.no_records"


func read(path: String) -> Dictionary:
	return VersusRecord.read_header(path)


func format_of(path: String) -> int:
	return VersusRecord.format_of(path)


func _fill(line: HBoxContainer, header: Dictionary) -> void:
	line.add_child(_time(header.ended))
	var rank := VersusRecord.my_rank(header)
	var done: bool = header.end == VersusRecord.OVER
	line.add_child(_result_icon(RunLook.icon_of("round_final" if rank == 1 else "round_normal")))
	var text := tr("ui.records.abandon") if not done else tr("ui.versus.watchers") if rank < 0 else tr("ui.versus.rank") % rank
	var result := UiLabel.make(text, UiStyle.SERIF_HEAVY, 30, UiStyle.GOLD if rank == 1 else Color("dfe4ee") if done else ENDS.abandon[2])
	result.name = "Result"
	result.custom_minimum_size.x = 210
	line.add_child(result)
	line.add_child(_cell("Turn", tr("ui.versus.turn") % header.turn, 200))
	line.add_child(_cell("Players", tr("ui.versus.players") % header.players, 110))
	var people := VersusLook.row(10)
	people.size_flags_horizontal = SIZE_EXPAND_FILL
	people.add_child(VersusLook.icon_rect("user", 32, TEXT))
	people.add_child(_cell("People", str(header.people), 40))
	line.add_child(people)


func _cell(name_: String, text: String, width: float) -> Label:
	var label := UiLabel.make(text, UiStyle.SANS_MEDIUM, 26, TEXT)
	label.name = name_
	label.custom_minimum_size.x = width
	return label
