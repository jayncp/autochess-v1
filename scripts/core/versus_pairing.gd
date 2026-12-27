class_name VersusPairing
## 多人每回合的配对（docs/plans/multiplayer.md 2.3），都是纯函数。
## 一种配法是 {pairs: [[a, b], …], mirror: [打镜像的人, 被抄的人]}（座位号，a 在前面的座位；人数是偶数时 mirror 是 []）。
## 历史是每回合用了的配法，按先后，最后一项是最近的。
## 选法：全部列出来，数有几对"最近"打过，取最少的，一样少的随机。"最近"几个回合按活着的人数（规则的 recent，没写的人数不管）。
## 打镜像的人轮着来：上一回合打过镜像的不算，剩下的里取打镜像次数最少的。抄的人最近打过（真人、镜像都算）也数一对；
## 反过来，打过某人的镜像不算打过他本人。


## ids（座位号，从小到大）的全部配法：偶数时是全部两两配对（8 人 105 种）；奇数时每个人打镜像、抄别的每个人各列一遍（7 人 630 种）
static func all(ids: Array) -> Array:
	if ids.size() % 2 == 0:
		return _matchings(ids).map(func(pairs): return {"pairs": pairs, "mirror": []})
	var found := []
	for fighter in ids:
		var rest := ids.filter(func(i): return i != fighter)
		for pairs in _matchings(rest):
			for copied in rest:
				found.append({"pairs": pairs, "mirror": [fighter, copied]})
	return found


## 这一回合的配法
static func pick(ids: Array, history: Array, recent: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var window := int(recent.get(str(ids.size()), 0))
	var last := history.slice(maxi(0, history.size() - window))
	var options := all(ids)
	if ids.size() % 2:
		var fighters := next_fighters(ids, history)
		options = options.filter(func(o): return o.mirror[0] in fighters)
	var best := []
	var least := INF
	for option in options:
		var n := repeats(option, last)
		if n < least:
			least = n
			best = []
		if n == least:
			best.append(option)
	return best[rng.randi_range(0, best.size() - 1)].duplicate(true)


## 这一回合可以轮到谁打镜像
static func next_fighters(ids: Array, history: Array) -> Array:
	var previous: Array = history[-1].mirror if history else []
	var times := {}
	for i in ids:
		if previous.is_empty() or i != previous[0]:
			times[i] = history.filter(func(past): return past.mirror and past.mirror[0] == i).size()
	var least: int = times.values().min()
	return times.keys().filter(func(i): return times[i] == least)


## 一种配法里有几对在 last 这几个回合里打过
static func repeats(option: Dictionary, last: Array) -> int:
	var count := 0
	for past in last:
		for pair in option.pairs:
			if pair in past.pairs:
				count += 1
	if option.mirror:
		var pair: Array = option.mirror.duplicate()
		pair.sort()
		if last.any(func(past): return pair in past.pairs or past.mirror == option.mirror):
			count += 1
	return count


## 偶数个人的全部两两配对
static func _matchings(ids: Array) -> Array:
	if ids.is_empty():
		return [[]]
	var found := []
	for k in range(1, ids.size()):
		for rest in _matchings(ids.slice(1, k) + ids.slice(k + 1)):
			found.append([[ids[0], ids[k]]] + rest)
	return found
