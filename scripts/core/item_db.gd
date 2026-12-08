class_name ItemDB
## 效果牌（docs/plans/adventure-logic.md 3.6）：手牌里角色、装备之外的第三种牌，拿来直接用，现在只有卡包。
## 读取 data/items.json（字段见 data/README.md），加载时校验，出错报错。不进牌库、不进阵容码；
## 名字和说明在翻译表 item.<id>、item_desc.<id>，图在 assets/items/<id>.png。
## 怎么用（打开卡包）在 RunState.use 里。

const PATH := "res://data/items.json"
const KINDS := ["pack"]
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
		var item: Dictionary = raw.duplicate(true)
		if item.has("count"):
			item.count = int(item.count)
		var filter: Dictionary = item.get("filter", {})
		if filter.get("star") is float:
			filter.star = int(filter.star)
		elif filter.get("star") is Array:
			filter.star = filter.star.map(func(s): return int(s))
		var bad := problems(item)
		if _items.has(item.get("id")) or CardDB.has(item.get("id", "")):
			bad.append("id 重复或和卡牌相同")
		if bad:
			push_error("items.json：%s 有误：%s" % [item.get("id"), ", ".join(bad)])
		_items[item.id] = item


## 一种效果牌的问题，没有则为空
static func problems(item: Dictionary) -> Array:
	var bad := []
	if not item.get("id") is String or item.id == "":
		bad.append("没有 id")
	if not item.get("kind") in KINDS:
		bad.append("种类 %s" % item.get("kind"))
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
