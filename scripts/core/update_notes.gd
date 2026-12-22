class_name UpdateNotes
## 更新公告的数据（data/update_notes.json，字段见 data/README.md；面板是 UpdateNotesPanel，docs/design/ui.md 6.11）：
## 一版一项，新的在前；每一项有版本号、日期、可以没有的一行提醒、几个分组（类型和几条文字，文字里 [b] 是强调）。
## 数据里的版本号不带 -alpha；比较时去掉后缀（plain），游戏的 0.3.1-alpha 和正式的 0.3.1 是同一项。
## "看过"记在设置里（GameSettings.notes_seen：看过的最新一版），打开面板就算看过；有比它新的一项时主菜单的按钮带红点。

const PATH := "res://data/update_notes.json"
## 分组的类型的名字在翻译表里：这个前缀加类型（adventure 冒险、cards 卡牌、ui 界面、fixes 修复、other 其他）
const KIND_KEY := "ui.update_notes.kind_"
## 一项的字段；notice 可以没有
const FIELDS := ["version", "date", "notice", "groups"]

static var _entries: Array = []


## 全部公告，新的在前（读不了时是空的，数据检查会报）
static func entries() -> Array:
	if _entries.is_empty():
		var data = JsonIO.parse(FileAccess.get_file_as_string(PATH))
		_entries = data if data is Array else []
	return _entries


## 版本号去掉后缀：0.3.1-alpha → 0.3.1
static func plain(version: String) -> String:
	return version.get_slice("-", 0)


## 比较两个版本号（去掉后缀，一段一段比数，缺的段当 0）：a 新是正数，一样是 0，a 旧是负数
static func compare(a: String, b: String) -> int:
	var x := plain(a).split(".")
	var y := plain(b).split(".")
	for i in maxi(x.size(), y.size()):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return 1 if p > q else -1
	return 0


## 有没有没看过的一版：最新的一项比设置里记的新；设置里没记过（旧的设置文件）也算
static func has_unseen() -> bool:
	if entries().is_empty():
		return false
	return GameSettings.notes_seen == "" or compare(entries()[0].version, GameSettings.notes_seen) > 0


## 看过了（打开面板时）：设置里记下最新的一项
static func mark_seen() -> void:
	if not has_unseen():
		return
	GameSettings.notes_seen = entries()[0].version
	GameSettings.save()


## 数据检查（tests/data_tests.gd）：字段齐全、版本号不重复、按新到旧排、分组的类型都在翻译表里、游戏现在的版本（去掉 -alpha）有一项
static func problems() -> Array:
	var bad := []
	var data = JsonIO.parse(FileAccess.get_file_as_string(PATH))
	if not (data is Array and not data.is_empty()):
		return ["%s 应是不空的数组" % PATH]
	var versions := []
	for entry in data:
		if not entry is Dictionary:
			bad.append("一项应是字典：%s" % [entry])
			continue
		var label := "%s" % entry.get("version", "?")
		for key in entry:
			if key not in FIELDS:
				bad.append("%s：不认识的字段 %s" % [label, key])
		var version = entry.get("version")
		if not (version is String and version.split(".").size() == 3 and Array(version.split(".")).all(func(p): return p.is_valid_int())):
			bad.append("%s：版本号应是 x.y.z（不带 -alpha）" % label)
			continue
		if version in versions:
			bad.append("%s：版本号重复" % label)
		elif not versions.is_empty() and compare(version, versions[-1]) >= 0:
			bad.append("%s：应按新到旧排，排在 %s 后面" % [label, versions[-1]])
		versions.append(version)
		var date = entry.get("date")
		if not (date is String and RegEx.create_from_string("^\\d{4}-\\d{2}-\\d{2}$").search(date)):
			bad.append("%s：日期应是 YYYY-MM-DD" % label)
		if entry.has("notice") and not (entry.notice is String and entry.notice != ""):
			bad.append("%s：提醒应是不空的文字（没有就不写这个字段）" % label)
		var groups = entry.get("groups")
		if not (groups is Array and not groups.is_empty()):
			bad.append("%s：groups 应是不空的数组" % label)
			continue
		for group in groups:
			if not (group is Dictionary and group.keys().size() == 2 and group.get("type") is String and group.get("items") is Array):
				bad.append("%s：一组应正好是 type 和 items：%s" % [label, group])
				continue
			if TranslationServer.translate(KIND_KEY + group.type) == KIND_KEY + group.type:
				bad.append("%s：分组的类型 %s 不在翻译表里（%s）" % [label, group.type, KIND_KEY + group.type])
			if group.items.is_empty() or not group.items.all(func(item): return item is String and item != ""):
				bad.append("%s：%s 那一组应有几条不空的文字" % [label, group.type])
	var current := plain(GameVersion.number())
	if current not in versions:
		bad.append("游戏现在的版本 %s 没有一项（改版本号时在公告里加一项）" % current)
	return bad
