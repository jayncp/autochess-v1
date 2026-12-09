class_name ItemDB
## 效果牌（docs/plans/adventure-logic.md 3.6）：手牌里角色、装备之外的第三种牌，拿来直接用。种类（kind）：
## - pack：卡包，打开时按条件从牌库抽几种摆出来，选一张；
## - level：快速升级，立即升 1 级（max_level：这一级及以下才能用）；
## - clearance：清仓，把场上的角色和装备都按原价卖出；
## - target：对着一张牌用（docs/plans/target-items.md）：target 是能对谁用 {type: 角色还是装备, star: 星级或 [最低, 最高]}，
##   do 和参数是 TalentEngine 里"对着一张牌做"的一种（复制、进化、重铸、置换、打标签、随机的时机、给同种族的牌），天赋、事件共用。
## 读取 data/items.json（字段见 data/README.md），加载时校验，出错报错。不进牌库、不进阵容码；
## 名字和说明在翻译表 item.<id>、item_desc.<id>，图在 assets/items/<id>.png。
## 怎么用在 RunState.use 里。

const PATH := "res://data/items.json"
const KINDS := ["pack", "level", "clearance", "target"]
## 对着一张牌用的 target 能写的键
const TARGET_KEYS := ["type", "star"]
## 卡包的条件能写的键（CardPool.card_filter 的写法）
const FILTER_KEYS := ["type", "star", "races"]

static var _items := {}


## 全部效果牌：id -> 数据，顺序与文件一致
static func all() -> Dictionary:
	if _items.is_empty():
		_load()
	return _items


static func has(id: String) -> bool:
	return all().has(id)


## 一种效果牌（不认得的 id 报错，先用 has 查）
static func item(id: String) -> Dictionary:
	return all()[id]


## 名字（当前语言）
static func item_name(id: String) -> String:
	return String(TranslationServer.translate("item." + id))


static func _load() -> void:
	for raw in JSON.parse_string(FileAccess.get_file_as_string(PATH)):
		var item: Dictionary = _ints(raw)
		var bad := problems(item)
		if _items.has(item.get("id")) or CardDB.has(item.get("id", "")):
			bad.append("id 重复或和卡牌相同")
		if bad:
			push_error("items.json：%s 有误：%s" % [item.get("id"), ", ".join(bad)])
		_items[item.id] = item


## JSON 读进来的整数是浮点：整的都换成 int（星级的倍数这种小数留着）
static func _ints(value: Variant) -> Variant:
	if value is float and value == floorf(value):
		return int(value)
	if value is Array:
		return value.map(_ints)
	if value is Dictionary:
		var out := {}
		for key in value:
			out[key] = _ints(value[key])
		return out
	return value


## 一种效果牌的问题，没有则为空
static func problems(item: Dictionary) -> Array:
	var bad := []
	if not item.get("id") is String or item.id == "":
		bad.append("没有 id")
	if not item.get("kind") in KINDS:
		bad.append("种类 %s" % item.get("kind"))
		return bad
	if item.kind == "target":
		var target = item.get("target")
		if not target is Dictionary or not target.get("type") in CardDB.TYPES or target.keys().any(func(k): return not k in TARGET_KEYS):
			bad.append("target 要写 type（%s），可以写 star" % ", ".join(CardDB.TYPES))
		elif target.has("star") and not (target.star in [1, 2, 3, 4, 5] or target.star is Array and target.star.size() == 2
				and target.star.all(func(n): return n in [1, 2, 3, 4, 5]) and target.star[0] <= target.star[1]):
			bad.append("target 的 star 要是 1–5 或 [最低, 最高]")
		bad.append_array(TalentEngine.act_problems(item))
		return bad
	if item.kind == "level":
		if not item.get("max_level") is int or item.max_level < 1 or item.max_level > RunState.MAX_LEVEL:
			bad.append("max_level 要是 1 到 %d" % RunState.MAX_LEVEL)
		return bad
	if item.kind != "pack":
		return bad
	if not item.get("count") is int or item.count < 1:
		bad.append("count 要是正整数")
	var filter = item.get("filter")
	if not filter is Dictionary or filter.is_empty() or filter.keys().any(func(k): return not k in FILTER_KEYS):
		bad.append("filter 只能写 %s" % ", ".join(FILTER_KEYS))
	elif filter.has("type") and not filter.type in CardDB.TYPES or filter.get("races", []).any(func(r): return not r in CardDB.RACES):
		bad.append("filter 的类型或种族不认得")
	var weights = item.get("star_weights")
	if not weights is Array or weights.size() != 5 or weights.any(func(w): return not (w is float or w is int) or w < 0):
		bad.append("star_weights 要是 5 个不小于 0 的数")
	return bad
