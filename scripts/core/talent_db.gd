class_name TalentDB
## 天赋的定义（docs/plans/adventure-logic.md 3.9）：读取 data/talents.json（字段和效果的写法见 data/README.md），
## 加载时校验，出错报错。文字在翻译表：说明 talent_desc.<id>，名字 talent.<id>（还没起），类别 talent_category.<id>。
## 天赋池、取 6 张、删除、选在 RunState 里，效果的写法、触发和执行在 TalentEngine；这里只管定义、写法认不认得。

const PATH := "res://data/talents.json"
## 类别（界面的图标，docs/plans/adventure-mvp-ui.md 4.4），按天赋表的顺序
const CATEGORIES := ["resource", "income", "interest", "life", "level", "shop", "character", "equipment", "awaken", "item",
	"power", "race", "gamble"]

static var _talents := {}


## 全部天赋：id -> 数据，顺序与文件一致
static func all() -> Dictionary:
	if _talents.is_empty():
		_load()
	return _talents


static func has(id: String) -> bool:
	return all().has(id)


## 一条天赋（不认得的 id 报错，先用 has 查）
static func talent(id: String) -> Dictionary:
	return all()[id]


## 单人里出现的（冒险模式的天赋池）
static func solo() -> Dictionary:
	var found := {}
	for id in all():
		if all()[id].solo:
			found[id] = all()[id]
	return found


## 说明（当前语言）
static func desc(id: String) -> String:
	return String(TranslationServer.translate("talent_desc." + id))


static func _load() -> void:
	for raw in JSON.parse_string(FileAccess.get_file_as_string(PATH)):
		var talent: Dictionary = _ints(raw)
		var bad := problems(talent)
		if _talents.has(talent.get("id")):
			bad.append("id 重复")
		if bad:
			push_error("talents.json：%s 有误：%s" % [talent.get("id"), ", ".join(bad)])
		_talents[talent.id] = talent


## JSON 读进来的整数是浮点：整的都换成 int（0.5、0.45 这种留着）
static func _ints(value: Variant) -> Variant:
	if value is float and value == floorf(value):
		return int(value)
	if value is Array:
		return value.map(func(v): return _ints(v))
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _ints(value[key])
		return out
	return value


## 一条天赋的问题，没有则为空
static func problems(talent: Dictionary) -> Array:
	var bad := []
	if not talent.get("id") is String or talent.id == "":
		bad.append("没有 id")
	if not talent.get("draft") is int:
		bad.append("draft（草稿编号）要是整数")
	if not talent.get("category") in CATEGORIES:
		bad.append("类别 %s" % talent.get("category"))
	if not talent.get("quality") in [1, 2, 3]:
		bad.append("品质要是 1、2、3")
	var stages = talent.get("stages")
	if not stages is Array or stages.is_empty() or stages.any(func(s): return not s in [1, 2, 3]):
		bad.append("stages 要是 1、2、3 里的几个")
	if not talent.get("solo") is bool or not talent.get("multi") is bool:
		bad.append("solo、multi 要是真假")
	var needs = talent.get("requires", {})
	if not needs is Dictionary or needs.keys().any(func(k): return k != "next_quality") \
			or needs.get("next_quality", [1]).any(func(q): return not q in [1, 2, 3]):
		bad.append("requires 只能写 next_quality（1、2、3 里的几个）")
	var effects = talent.get("effects")
	if not effects is Array or effects.is_empty():
		bad.append("没有效果")
		return bad
	for i in effects.size():
		for why in TalentEngine.problems(effects[i]):
			bad.append("第 %d 条效果：%s" % [i + 1, why])
	return bad
