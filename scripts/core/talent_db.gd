class_name TalentDB
## 天赋的定义（docs/plans/adventure-logic.md 3.9）：读取 data/talents.json（字段和效果的写法见 data/README.md），
## 加载时校验，出错报错。文字在翻译表：说明 talent_desc.<id>，名字 talent.<id>（还没起），类别 talent_category.<id>。
## 说明里的数写成占位符，显示时按这条天赋的效果填（desc、fill；just talents 生成的实装表也用 desc）。
## 天赋池、取 6 张、删除、选在 RunState 里，效果的写法、触发和执行在 TalentEngine；这里只管定义、写法认不认得。

const PATH := "res://data/talents.json"
## 类别（界面的图标，docs/plans/adventure-mvp-ui.md 4.4），按天赋表的顺序
const CATEGORIES := ["resource", "income", "interest", "life", "level", "shop", "character", "equipment", "awaken", "item",
	"power", "race", "gamble"]

static var _talents := {}
## 说明里的占位符：{第几条效果.参数[.子参数或第几个][:写法]}
static var _placeholder := RegEx.create_from_string("\\{(\\d+)\\.([a-z_]+(?:\\.[a-z_0-9]+)*)(?::([a-z]+))?\\}")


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


## 说明（当前语言），占位符按这条天赋的效果填好；不认得的 id 原样给翻译
static func desc(id: String) -> String:
	var text := String(TranslationServer.translate("talent_desc." + id))
	return fill(text, talent(id))[0] if has(id) else text


## 把说明里的占位符换成这条天赋的数：[填好的文字, 填不上的占位符]，填不上的原样留着。
## {i.参数} 是第 i 条效果（从 0 数）的参数，可以接着写子参数（{0.filter.star}、{0.amount.max}），几个数的写第几个（从 0 数，
## 全队的加成的几档：{0.need.at_least.1}、{0.tag.amount.1}）；取到的是卡牌的 id（card 给的那张）时接着取那张卡的数据
## （{0.card.strength}、{0.card.special_skills.grow_each_round.amount}）；
## 没写的参数按 TalentEngine.DEFAULTS 填（count、times……是 1）。数的写法：整数照写，负数用"−"；
## 小数是比例，写成百分数（0.45 → 45%）；数量的范围 [4, 18] 写成 4–18；别的列表（turns）用顿号隔开；
## 后面加 :abs 写绝对值（"减少 {0.value:abs}"）。骰子、{of, …} 整个填不了，要写到子参数（{0.amount.dice}、{0.amount.step}）
static func fill(text: String, talent: Dictionary) -> Array:
	var out := ""
	var bad := []
	var at := 0
	for m in _placeholder.search_all(text):
		var path := m.get_string(2).split(".")
		var shown = _show(_lookup(talent, int(m.get_string(1)), path), path[-1], m.get_string(3))
		out += text.substr(at, m.get_start() - at) + (shown if shown != null else m.get_string())
		if shown == null:
			bad.append(m.get_string())
		at = m.get_end()
	return [out + text.substr(at), bad]


## 第 index 条效果按 path 一层层取（没写的取默认值；卡牌的 id 接着取那张卡的数据），取不到是 null
static func _lookup(talent: Dictionary, index: int, path: PackedStringArray) -> Variant:
	var effects: Array = talent.get("effects", [])
	if index >= effects.size():
		return null
	var value: Variant = effects[index]
	for key in path:
		if value is String and CardDB.has(value):
			value = CardDB.card(value)
		if value is Array and key.is_valid_int():
			value = value[int(key)] if int(key) < value.size() else null
		elif value is Dictionary:
			value = value.get(key, TalentEngine.DEFAULTS.get(key))
		else:
			return null
	return value


## 一个数写成文字（key 是最后一层参数的名字，format 是写法）；写不了是 null
static func _show(value: Variant, key: String, format: String) -> Variant:
	if format == "abs" and (value is int or value is float):
		value = absi(value) if value is int else absf(value)
	elif format != "":
		return null
	if value is int:
		return "−%d" % -value if value < 0 else str(value)
	if value is float:
		return "%d%%" % floori(value * 100 + 0.5)
	if value is Array and not value.is_empty() and value.all(func(v): return v is int):
		return ("–" if key in TalentEngine.AMOUNTS else "、").join(value.map(func(v): return _show(v, "", "")))
	return null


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
