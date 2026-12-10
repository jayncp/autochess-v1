class_name TeamBonus
## 全队的加成（docs/plans/card-tags.md 第 5 节）：天赋的 team 效果不存在牌上：TalentEngine.rebuild 只记下有哪几条（RunState.team），
## 问牌的标签时按场上的阵容现算（tags）。"给谁"、条件各是一张登记表（UNIT_FILTERS、NEEDS），加一种只动那一处。
## "给谁"的写法、按档取的标签也给一次性的"给场上的牌打标签"（RunEffects 的 tag）和按场上的数量算的数量（{of: field, to}）用。

## 全队的加成、给场上的牌打标签"给谁"（to、per 的写法，几个一起写是都要满足）：每种 {check(值) → 认不认得, keep(场上的一项, 值) → 算不算}。
## to 还可以写 nth：符合的里面开战时的第几位（最后算）；什么都不写是场上全体
## （两张表里放的是函数，只能写成 static var，当常量用，不要改）
static var UNIT_FILTERS := {
	"race": {"check": _is_race, "keep": _keep_race},
	"bare": {"check": _is_true, "keep": _keep_bare},
	"awakened": {"check": _is_true, "keep": _keep_awakened},
	"star": {"check": _is_star, "keep": _keep_star},
}
## 全队的加成的条件（need，写一种，kind 是哪种）：每种 {params：要写的参数，check(need) → 参数认不认得，count(场上的项, need) → 和 at_least 比的数}。
## at_least 写一个数或几档（从小到大，不写是 1）：满足了几档就是第几档，tag 里写成几个数的按档取
static var NEEDS := {
	"race": {"params": ["race"], "check": _need_race_ok, "count": _count_race},
	"races": {"params": [], "check": _need_ok, "count": _count_races},
	"same_race": {"params": [], "check": _need_ok, "count": _count_same_race},
}


## 全队的加成的写法的问题，没有则为空：{to, tag, per, need}。tag 是一条标签（CardTags，不写 source：来源是这条天赋）；to 给谁（不写是场上全体）；
## per 按数量算（场上每有 1 名符合的，tag 的次数加一份，一名都没有就不给）；need 条件（几档时 tag 里的数写成一样多的几个）
static func check(e: Dictionary) -> Array:
	var bad := filter_errors(e.get("to", {}), true) + filter_errors(e.get("per", {}), false)
	if e.has("per") and (not e.per is Dictionary or e.per.is_empty()):
		bad.append("per 要写按哪种算")
	var tiers := 1
	if e.has("need"):
		var need = e.need
		var kind = need.get("kind") if need is Dictionary else null
		if not NEEDS.has(kind) or need.keys().any(func(k): return not k in ["kind", "at_least"] + NEEDS[kind].params) \
				or not NEEDS[kind].check.call(need):
			return bad + ["need 的写法不认得：%s" % [need]]
		var steps = need.get("at_least", 1)
		if steps is Array:
			tiers = steps.size()
		if not _ascending(steps if steps is Array else [steps]):
			bad.append("need 的 at_least 要是正整数或从小到大的几个")
	return bad + tag_errors(e, tiers)


## 全队的加成现在给场上每张牌的标签：{卡位: [标签]}（只算解锁了的卡位上的角色）。按 rebuild 记下的几条，用现在的阵容现算，不存档
static func tags(state: RunState) -> Dictionary:
	var out := {}
	if state.team.is_empty():
		return out
	var places := field(state)
	var items := places.map(func(place): return place[1])
	for rule in state.team:
		var e: Dictionary = rule.effect
		var tier := _tier(items, e.get("need", {}))
		var times: int = targets(places, e.per).size() if e.has("per") else 1
		if tier == 0 or times == 0:
			continue
		var tag := tag_at(e.tag, tier, rule.talent)
		if times > 1:
			tag["count"] = times
		for place in targets(places, e.get("to", {})):
			if not out.has(place[0]):
				out[place[0]] = []
			CardTags.add(out[place[0]], tag)
	return out


## 场上的牌（解锁了的卡位，按开战时的先后）：[[卡位, 那一项], ...]
static func field(state: RunState) -> Array:
	var places := []
	for k in state.slots():
		if not state.lineup_slots[k].is_empty():
			places.append([k, state.lineup_slots[k]])
	return places


## 符合 to 的：每种都要满足；写了 nth 的是这些里面的第 nth 位（没有这么多就没有）
static func targets(places: Array, to: Dictionary) -> Array:
	var found := places.filter(func(place): return to.keys().all(func(key): return key == "nth" or UNIT_FILTERS[key].keep.call(place[1], to[key])))
	if to.has("nth"):
		return [found[to.nth - 1]] if to.nth <= found.size() else []
	return found


## 第 tier 档的标签：写成几个数的参数取第 tier 个，来源是 source
static func tag_at(tag: Dictionary, tier: int, source: String) -> Dictionary:
	var out := {}
	for key in tag:
		out[key] = tag[key][tier - 1] if tag[key] is Array else tag[key]
	out["source"] = source
	return out


## to、per 的问题（per 不能写 nth）
static func filter_errors(filter: Variant, nth: bool) -> Array:
	if not filter is Dictionary:
		return ["to、per 要写成字典"]
	var bad := []
	for key in filter:
		if key == "nth" and nth:
			if not (filter.nth is int and filter.nth > 0):
				bad.append("nth 要是正整数")
		elif not UNIT_FILTERS.has(key) or not UNIT_FILTERS[key].check.call(filter[key]):
			bad.append("给谁的写法不认得：%s" % key)
	return bad


## tag 的问题：每一档取出来都是认得的标签（写成几个数的参数要正好 tiers 个）；不写 source
static func tag_errors(e: Dictionary, tiers: int) -> Array:
	var tag = e.get("tag")
	if not tag is Dictionary or tag.has("source") or tag.has("count"):
		return ["tag 要写一条标签（不写 source、count）"]
	if tag.values().any(func(v): return v is Array and v.size() != tiers):
		return ["tag 里写成几个数的要和 need 的档一样多"]
	var bad := []
	for tier in range(1, tiers + 1):
		bad.append_array(CardTags.problems(tag_at(tag, tier, "talent")))
	return bad


# ---- 内部 ----

## 条件满足了几档（没写条件是 1，不满足是 0）
static func _tier(items: Array, need: Dictionary) -> int:
	if need.is_empty():
		return 1
	var n: int = NEEDS[need.kind].count.call(items, need)
	var steps: Array = need.at_least if need.get("at_least") is Array else [need.get("at_least", 1)]
	return steps.filter(func(step): return n >= step).size()


static func _ascending(steps: Array) -> bool:
	for i in steps.size():
		if not steps[i] is int or steps[i] < 1 or i > 0 and steps[i] <= steps[i - 1]:
			return false
	return true


static func _is_race(v: Variant) -> bool:
	return v in CardDB.RACES


static func _is_true(v: Variant) -> bool:
	return v is bool and v


static func _is_star(v: Variant) -> bool:
	return v in [1, 2, 3, 4, 5]


static func _keep_race(item: Dictionary, race: String) -> bool:
	return race in CardDB.card(item.card).races


## 没有装备的
static func _keep_bare(item: Dictionary, _v: bool) -> bool:
	return item.equip.is_empty()


static func _keep_awakened(item: Dictionary, _v: bool) -> bool:
	return CardDB.is_awakened(item.card)


static func _keep_star(item: Dictionary, star: int) -> bool:
	return CardDB.card(item.card).star == star


static func _need_ok(_need: Dictionary) -> bool:
	return true


static func _need_race_ok(need: Dictionary) -> bool:
	return need.get("race") in CardDB.RACES


## 场上有几名这个种族的
static func _count_race(items: Array, need: Dictionary) -> int:
	return items.filter(func(item): return need.race in CardDB.card(item.card).races).size()


## 场上的角色一共有几个不同的种族
static func _count_races(items: Array, _need: Dictionary) -> int:
	var races := {}
	for item in items:
		for race in CardDB.card(item.card).races:
			races[race] = true
	return races.size()


## 场上的角色都有同一个种族：是 1，不是（或场上没有角色）是 0
static func _count_same_race(items: Array, _need: Dictionary) -> int:
	if items.is_empty():
		return 0
	var shared: Array = CardDB.card(items[0].card).races
	for item in items:
		shared = shared.filter(func(race): return race in CardDB.card(item.card).races)
	return 1 if shared else 0
