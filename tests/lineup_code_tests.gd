extends RefCounted
## 阵容码（tests/cases/lineup_codes.json，正式卡）：写出的文字、读回的卡位和问题都符合期望，写出的再读回来不变；
## 有 setup 的是"加人、改人之后"，先改卡牌数据或翻译，核对完撤销。最后全部卡各写一次再读回来
## 由 run_tests.gd 调用。

## 阵容码的用例（正式卡）：docs/plans/lineup-code.md 第 3 节
const LINEUP_CODES_PATH := "res://tests/cases/lineup_codes.json"

var failures: Array[String] = []


func run() -> Array[String]:
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string(LINEUP_CODES_PATH))
	var numbers := {}
	for c in cases:
		numbers[int(c.case)] = true
		var label := "[lineup-code %d] %s" % [c.case, c.note]
		var undo := _lineup_setup(c.get("setup", {}))
		if c.has("lineup") and LineupCode.write(c.lineup) != c.text:
			failures.append("%s：应写成 %s，实际 %s" % [label, c.text, LineupCode.write(c.lineup)])
		var result := LineupCode.read(c.text)
		var slots: Array = c.get("slots", c.get("lineup", []))
		slots = slots.duplicate()
		while slots.size() < LineupCode.SLOTS:
			slots.append([])
		if result.slots != slots:
			failures.append("%s：应读成 %s，实际 %s" % [label, slots, result.slots])
		var problems: Array = JsonIO.ints(c.get("problems", []))
		if result.problems != problems:
			failures.append("%s：问题应是 %s，实际 %s" % [label, problems, result.problems])
		if c.has("lineup") and LineupCode.write(result.slots) != c.text:
			failures.append("%s：读回来再写应不变，实际 %s" % [label, LineupCode.write(result.slots)])
		undo.call()
	var characters := CardDB.ids("character")
	for id in CardDB.all().keys() + CardDB.all_awakened().keys():
		var lineup := [[id, ""]] if id in characters or CardDB.is_awakened(id) else [[characters[0], id]]
		var result := LineupCode.read(LineupCode.write(lineup))
		if result.slots.slice(0, 1) != lineup or not result.problems.is_empty():
			failures.append("[lineup-code] %s 写成 %s，读回来是 %s %s" % [id, LineupCode.write(lineup), result.slots[0], result.problems])
	print("阵容码：%d 条用例（%d 项），全部 %d 张卡（含觉醒牌）写一次再读回来" % [numbers.size(), cases.size(), CardDB.all().size() + CardDB.all_awakened().size()])
	return failures


## 阵容码用例的前提：add 加卡（names 是它们的名字），change 改卡的字段，remove 删卡，rename_id 改 id（名字不变），
## locale 换语言（names 是这种语言的卡名）。返回撤销的函数
func _lineup_setup(setup: Dictionary) -> Callable:
	var cards := CardDB.all()
	var saved := cards.duplicate()
	var locale := TranslationServer.get_locale()
	var names := Translation.new()
	names.locale = setup.get("locale", "zh_CN")
	for id in setup.get("names", {}):
		names.add_message("card." + id, setup.names[id])
	CardDB.add_cards(setup.get("add", []))
	for id in setup.get("change", {}):
		cards[id] = cards[id].duplicate(true)
		cards[id].merge(setup.change[id], true)
	for id in setup.get("remove", []):
		cards.erase(id)
	for id in setup.get("rename_id", {}):
		var renamed: Dictionary = cards[id].duplicate(true)
		renamed.id = setup.rename_id[id]
		names.add_message("card." + renamed.id, tr("card." + id))
		cards.erase(id)
		cards[renamed.id] = renamed
	TranslationServer.add_translation(names)
	if setup.has("locale"):
		TranslationServer.set_locale(setup.locale)
	return func() -> void:
		TranslationServer.set_locale(locale)
		TranslationServer.remove_translation(names)
		cards.clear()
		cards.merge(saved)
