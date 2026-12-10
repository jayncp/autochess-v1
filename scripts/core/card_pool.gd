class_name CardPool
extends RefCounted
## 牌库（docs/plans/run-state.md 3.6）：每种牌还剩几张，带自己的随机数序列。纯逻辑。
## 只认 id 和张数，不关心是不是卡牌（以后每个玩家的天赋池也用它）；按卡牌的条件过滤用 card_filter。
## 所有进出都经过这里的函数，别处不直接加减 counts。
## - 张数可以是负数：拿出就减、放回就加，小于等于 0 抽不到；指定要一张、一次拿 3 张（觉醒）时照样给，不够就欠着，
##   放回时先填平。这样"牌库 + 移除的 + 拿出去的 = 总数"始终成立。显示用 left()，负数是 0。
## - 抽和拿分开：draw 只决定是哪一种（先过滤，再按剩余张数加权），拿几张由调用的地方 take。
## - 摆出来等人选的牌（商店、以后的卡包）算已经拿出，没选的再 put 回来。

## 放回时的去向：回牌库，或这一局移除（以后天赋的删除、销毁）
const RETURN := "return"
const REMOVE := "remove"
## 数据里（卡包、天赋给牌）写卡牌的条件能写的键（card_filter 的写法，exclude 只在代码里用）
const FILTER_KEYS := ["type", "star", "races"]

## id -> 还剩几张（可以是负数）
var counts := {}
## id -> 这一局移除了几张
var removed := {}
var rng := RandomNumberGenerator.new()


func _init(start := {}, seed_value := 0) -> void:
	counts = start.duplicate()
	rng.seed = seed_value


## 还剩几张，显示用（负数是 0）
func left(id: String) -> int:
	return maxi(0, counts.get(id, 0))


## 有没有能抽到的（keep 过滤）
func has_any(keep := Callable()) -> bool:
	return counts.keys().any(func(id): return counts[id] > 0 and (not keep.is_valid() or keep.call(id)))


## 拿出 n 张（不够就欠着，记成负数）；n 是 0 时什么都不做（衍生卡、效果牌不进牌库）
func take(id: String, n := 1) -> void:
	if n == 0:
		return
	counts[id] = counts.get(id, 0) - n


## 放回 n 张：先填平欠着的；回牌库就加回去，这一局移除的记在 removed；n 是 0 时什么都不做
func put(id: String, n := 1, to := RETURN) -> void:
	if n == 0:
		return
	var back: int = n if to == RETURN else clampi(-counts.get(id, 0), 0, n)
	if back:
		counts[id] = counts.get(id, 0) + back
	if n > back:
		removed[id] = removed.get(id, 0) + n - back


## 抽一种（不拿出）：只看剩余大于 0、keep(id) 为真的，按 剩余张数 × weight(id) 加权；一种都没有返回 ""
func draw(keep := Callable(), weight := Callable()) -> String:
	var ids := []
	var weights := []
	for id in _sorted_ids():
		if counts[id] <= 0 or keep.is_valid() and not keep.call(id):
			continue
		var w: float = counts[id] * (weight.call(id) if weight.is_valid() else 1.0)
		if w > 0:
			ids.append(id)
			weights.append(w)
	var at := _pick(weights)
	return ids[at] if at >= 0 else ""


## 抽几种不同的（不拿出）：抽到一种就排除它再抽下一种，不够就少出
func draw_distinct(count: int, keep := Callable(), weight := Callable()) -> Array:
	var picked := []
	while picked.size() < count:
		var id := draw(func(x): return not x in picked and (not keep.is_valid() or keep.call(x)), weight)
		if id == "":
			break
		picked.append(id)
	return picked


## 按一张权重表抽一项（商店的星级概率，以后的类型比例、天赋品质）：available(下标) 为假的项去掉，其余按原比例放大。
## 返回下标，一项都抽不出返回 -1
func draw_table(weights: Array, available := Callable()) -> int:
	var kept := []
	for i in weights.size():
		kept.append(weights[i] if weights[i] > 0 and (not available.is_valid() or available.call(i)) else 0.0)
	return _pick(kept)


## 按卡牌的条件过滤（给 draw、has_any 用）：type 类型；star 星级，一个数或 [最低, 最高]；
## races 种族，有其中一个就算；exclude 排除这几种
static func card_filter(where: Dictionary) -> Callable:
	return func(id: String) -> bool:
		if id in where.get("exclude", []):
			return false
		if not CardDB.has(id):
			return false
		var c := CardDB.card(id)
		if where.has("type") and c.type != where.type:
			return false
		if where.has("star"):
			var stars: Array = where.star if where.star is Array else [where.star, where.star]
			if c.star < stars[0] or c.star > stars[1]:
				return false
		return not where.has("races") or c.get("races", []).any(func(r): return r in where.races)


## 星级的写法：1 到 5 的一个数，或 [最低, 最高]
static func star_ok(star: Variant) -> bool:
	return star in [1, 2, 3, 4, 5] or star is Array and star.size() == 2 and star.all(func(n): return n in [1, 2, 3, 4, 5]) \
		and star[0] <= star[1]


## 数据里写的卡牌的条件（card_filter 的写法）的问题，没有则为空：只能写 FILTER_KEYS，类型、种族认得，星级见 star_ok
static func filter_problems(filter: Variant) -> Array:
	if not filter is Dictionary or filter.keys().any(func(k): return not k in FILTER_KEYS):
		return ["filter 只能写 %s" % ", ".join(FILTER_KEYS)]
	if filter.has("type") and not filter.type in CardDB.TYPES or filter.get("races", []).any(func(r): return not r in CardDB.RACES):
		return ["filter 的类型或种族不认得"]
	return [] if not filter.has("star") or star_ok(filter.star) else ["filter 的 star 要是 1–5 或 [最低, 最高]"]


func to_dict() -> Dictionary:
	return {"counts": counts.duplicate(), "removed": removed.duplicate()}.merged(JsonIO.save_rng(rng))


## 从 to_dict 的结果恢复（经过 JSON 的也行：数是浮点、随机数的状态是字符串）
static func from_dict(data: Dictionary) -> CardPool:
	var pool := CardPool.new()
	pool.counts = JsonIO.ints(data.counts)
	pool.removed = JsonIO.ints(data.removed)
	JsonIO.load_rng(pool.rng, data)
	return pool


## 按 id 排好的顺序（字典的顺序经过 JSON 会变，抽的结果不能跟着变）
func _sorted_ids() -> Array:
	var ids := counts.keys()
	ids.sort()
	return ids


## 按权重抽一个下标，权重都是 0 时 -1
func _pick(weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += w
	if total <= 0:
		return -1
	var x := rng.randf() * total
	var last := -1
	for i in weights.size():
		if weights[i] <= 0:
			continue
		last = i
		x -= weights[i]
		if x < 0:
			return i
	return last
