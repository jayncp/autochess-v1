class_name TalentDB
## 天赋的定义（docs/plans/adventure-logic.md 3.9）：读取 data/talents.json（字段和效果的写法见 data/README.md），
## 加载时校验，出错报错。文字在翻译表：说明 talent_desc.<id>，名字 talent.<id>（还没起），类别 talent_category.<id>。
## 天赋池、取 6 张、删除、选和效果的触发在 RunState 里；这里只管定义、写法认不认得。
##
## 一条效果是 {when, do, 参数}：when 是什么时候，do 是做什么。一直生效（always）的只能改数、金币的下限、不能做的操作；
## 别的时候做的是一次性的事（给金币、给牌……）。计数和计时：after（选了之后第几个回合起）、turns（只在这几个回合）、
## every（每发生几次触发一次）、limit（一共触发几次）、chance（触发的概率）。

const PATH := "res://data/talents.json"
## 类别（界面的图标，docs/plans/adventure-mvp-ui.md 4.4），按天赋表的顺序
const CATEGORIES := ["resource", "income", "interest", "life", "level", "shop", "character", "equipment", "awaken", "item",
	"power", "race", "gamble"]
## 什么时候：now 拿到时、always 一直、round_start 之后每回合开始时、reach_level 等级到了 level（已经到了就立刻）；
## 其余是"发生了什么"里的事：level_up 升级、refresh 刷新商店（花钱的和免费的，不算进入回合的）、buy 买、awaken 合成觉醒
const WHENS := ["now", "always", "round_start", "reach_level", "level_up", "refresh", "buy", "awaken"]
## 一直生效的能做的
const PASSIVE := ["modifier", "gold_floor", "block"]
## 别的时候能做的
const ACTIONS := ["gold", "xp", "free_refreshes", "card", "pick", "shop", "shop_card", "sell_all", "deposit", "random_talent",
	"next_quality"]
const OPS := ["add", "mul", "set"]
## 能禁止的操作（RunState.blocked）
const BLOCKS := ["buy", "refresh", "level_up", "sell"]
## 数量按什么算（amount 写成 {of, …}）：手里的金币、等级、这件事那张牌的星级、存入的金币
const AMOUNT_OF := ["gold", "level", "star", "stored"]
## card 写的不是牌的 id 时：kept 是这条天赋记住的那张，event 是这件事那张牌（买的那张）
const CARD_REFS := ["kept", "event"]
const FILTER_KEYS := ["type", "star", "races"]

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
		for why in effect_problems(effects[i]):
			bad.append("第 %d 条效果：%s" % [i + 1, why])
	return bad


## 一条效果的问题
static func effect_problems(e: Dictionary) -> Array:
	var bad := []
	var when = e.get("when")
	if not when in WHENS:
		return ["when %s" % when]
	var action = e.get("do")
	if when == "always" and not action in PASSIVE or when != "always" and not action in ACTIONS:
		return ["%s 时不能 %s" % [when, action]]
	for key in ["after", "every", "limit", "level", "rounds", "count", "gain"]:
		if e.has(key) and (not e[key] is int or e[key] < 1):
			bad.append("%s 要是正整数" % key)
	if e.has("turns") and (not e.turns is Array or e.turns.any(func(t): return not t is int)):
		bad.append("turns 要是几个回合数")
	if e.has("chance") and (not (e.chance is float or e.chance is int) or e.chance <= 0 or e.chance > 1):
		bad.append("chance 要在 0 到 1 之间")
	if when == "reach_level" and not e.has("level"):
		bad.append("reach_level 要写 level")
	match action:
		"modifier":
			if not e.get("stat") in RunState.STATS or not e.get("op") in OPS or not (e.get("value") is int or e.get("value") is float):
				bad.append("改数要写 stat（RunState.STATS 里的）、op、value")
		"gold_floor":
			if not e.get("value") is int or e.value > 0:
				bad.append("gold_floor 的 value 要是不大于 0 的整数")
		"block":
			if not e.get("ops") is Array or e.ops.is_empty() or e.ops.any(func(o): return not o in BLOCKS):
				bad.append("block 的 ops 只能写 %s" % ", ".join(BLOCKS))
		"gold", "xp", "free_refreshes", "next_quality":
			if not amount_ok(e.get("amount")):
				bad.append("amount 的写法不认得")
		"card":
			var card = e.get("card")
			if card != null and not (card in CARD_REFS or CardDB.has(card) or ItemDB.has(card)):
				bad.append("card %s 不认得" % card)
			if (card == null) == (e.get("filter") == null):
				bad.append("card、filter 要写一个")
			bad.append_array(_filter_problems(e))
		"pick":
			if e.get("filter") == null or not e.has("count"):
				bad.append("pick 要写 filter、count")
			bad.append_array(_filter_problems(e))
		"shop":
			if not e.get("star") in [1, 2, 3, 4, 5]:
				bad.append("shop 要写 star（1 到 5）")
		"random_talent":
			if not e.get("quality") in [1, 2, 3]:
				bad.append("random_talent 要写 quality（1、2、3）")
	return bad


static func _filter_problems(e: Dictionary) -> Array:
	var where = e.get("filter", {})
	if not where is Dictionary or where.keys().any(func(k): return not k in FILTER_KEYS):
		return ["filter 只能写 %s" % ", ".join(FILTER_KEYS)]
	if where.has("type") and not where.type in CardDB.TYPES or where.get("races", []).any(func(r): return not r in CardDB.RACES):
		return ["filter 的类型或种族不认得"]
	if e.has("star") and not amount_ok(e.star):
		return ["star 的写法不认得"]
	if e.has("odds") and (not e.odds is int or e.odds < 0 or not where.has("type")):
		return ["odds 要是不小于 0 的整数，filter 要写 type"]
	return []


## 数量的写法：整数；[最小, 最大]（均匀随机）；{dice, sides, times}（掷骰子，点数之和乘 times）；
## {of, step, times, add, max}（按 of 算：floor(of / step) × times + add，不超过 max）
static func amount_ok(amount: Variant) -> bool:
	if amount is int:
		return true
	if amount is Array:
		return amount.size() == 2 and amount.all(func(n): return n is int) and amount[0] <= amount[1]
	if not amount is Dictionary:
		return false
	if amount.has("dice"):
		return ["dice", "sides", "times"].all(func(k): return amount.get(k) is int and amount[k] > 0) and amount.size() == 3
	return amount.get("of") in AMOUNT_OF and amount.keys().all(func(k): return k == "of" or k in ["step", "times", "add", "max"] and amount[k] is int)
