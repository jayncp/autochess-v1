class_name BotSense
extends RefCounted
## 人机看牌的眼光：只看自己这一套阵容的卡面，在纸面上估它值多少"战斗力"（worth）。不打、不涉及对手：每个角色大概轮到几次、每次加多少、
## 挡得住几下，按规则（docs/design/battle-rules.md）加起来。站位、装备给谁、买哪张牌都用它比大小，比的是相对的差：多一成大约是强度分 0.6。
## 估的是道理，不认具体的牌：加全队的放前面划算（后面的人都吃得到、自己先上），协战、"己方多触发一轮"放后面划算（活得久），
## 带特殊技能的装备给自己没有特殊技能的。各项的分量（W_*）由离线模拟校准，做法和 Python 的同一份算法在 tools/autochess_tools/bots/estimate.py，
## 两边要一起改（tests/versus_bot_tests.gd 核对）。

const SKILLS := ["rage", "rally", "support", "inspire", "corrode"]
enum { RAGE, RALLY, SUPPORT, INSPIRE, CORRODE }
## 第几位有多大机会轮到上前；上前一次平均交战几次
const REACH := [1.0, 0.95, 0.85, 0.7, 0.55, 0.4, 0.3]
const FIGHTS := 1.5
## 涨出来的战斗力（狂暴、集结、支援、振奋）一点顶自己本来的几点
const W_RAGE := 1.69
const W_RALLY := 3.21
const W_SUPPORT := 4.24
const W_INSPIRE := 1.78
## 一个人越高越不值钱：同一个人涨得再高也只打得了那么几下，高到一下的这么多倍之后明显打折；第几位的分量
const TALL := 2.29
const PLACE := [0.59, 0.68, 0.62, 0.66, 0.85, 0.89, 1.06]
## 直接打出去的伤害，一点值多少：腐蚀、触发振奋时另打的（二郎真君）、打前几位的（大王花）、协战、给对方的反噬；坚固是每次少挨的
const W_CORRODE := 1.62
const W_HIT := 3.21
const W_AREA := 1.64
const W_ASSIST := 0.45
const W_ENEMY_BACKLASH := 1.02
const W_STURDY := 0.97
## 抵对面几下的，一下多重是 BLOW + 自己平均战斗力的 BLOW_SHARE：庇护挡一下、致命和击杀打掉一个……
const BLOW := 19.35
const BLOW_SHARE := 0.44
const W_SHELTER := 1.39
const W_LETHAL := 0.72
const W_EXECUTE := 2.21
const W_CLEAR := 0.87
const W_COPY := 0.43
const W_HALF := 0.62
const W_HALVE := 0.18
const W_IMMUNE := 0.86
## 对方每结算一下全队加的（八咫镜）
const W_MIRROR := 3.04

## 口味：一个人机偏爱、看不上哪些路数，估的时候这一项乘它（下标同 Taste），不给是一视同仁
enum Taste { RAGE, RALLY, INSPIRE, CORRODE, GUARD, STRIKE }
const PLAIN := [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
## 口味后面可以多给一项，只乘协战（不含致命），规则试验用
const ASSIST := 6
## 再后面几项（不给是 1）：战前减半、清除技能、第二张起的协战
const HALVE := 7
const CLEAR := 8
const TWIN := 9

static var _known := {}


## 一个角色带着一件装备的样子（CardDB.combine 合并之后的）：{card, equip, power, when: [战前, 入场, 交战], base: 五种基础技能的数, special, double}
static func unit(card: String, equip := "", tags := [], equip_tags := []) -> Dictionary:
	var plain := tags.is_empty() and equip_tags.is_empty()
	var key := card + "+" + equip
	if plain and _known.has(key):
		return _known[key]
	var c := CardDB.combine(card, equip, tags, equip_tags)
	var out := {"card": card, "equip": equip, "power": float(c.strength), "when": CardDB.TIMINGS.map(func(t): return t in c.timings),
		"base": SKILLS.map(func(s): return float(c.base_skills.get(s, 0))), "special": c.special_skills,
		"double": 2.0 if c.special_skills.has("double_skills") else 1.0}
	if plain:
		_known[key] = out
	return out


## 一套阵容（unit 的结果，从前往后）值多少；空场是 1。taste 见 Taste：GUARD 是庇护、坚固、神佑，STRIKE 是协战、致命，支援算在 INSPIRE 里
static func worth(units: Array, taste := PLAIN) -> float:
	var n := units.size()
	if n == 0:
		return 1.0
	var dealt := 0.0  # 打出去的
	var blows := 0.0  # 抵对面几下
	var total := 1.0
	var body := 0.0
	var base := []
	var gain := []  # 自己涨的（不含别人的振奋）
	var tall := []  # 涨完之后多高（按上面的分量折过）
	var cheered := []  # 别人的振奋一共加了多少
	var again := []  # 腐蚀多结算几次
	var sting := []  # 腐蚀每下多几点
	var hit := []  # 触发一次振奋另打几点
	var cheer := []  # 触发一次入场全队加多少
	var rage_boost := []
	var rally_boost := []
	var climb_corrode := []
	var climb_inspire := []
	var rounds := [[], [], []]
	var woken := []
	var woken_pre := []
	for u in units:
		body += u.power
		tall.append(u.power)
		base.append(u.base.duplicate())
	for list in [gain, cheered, again, sting, hit, cheer, rage_boost, rally_boost, climb_corrode, climb_inspire, woken, woken_pre]:
		list.resize(n)
		list.fill(0.0)
	for list in rounds:
		list.resize(n)
		list.fill(1.0)
	var blow := BLOW + BLOW_SHARE * body / n
	# 一直生效的：持有者还在场时才有，所以只算给自己和前面的
	for j in n:
		var special: Dictionary = units[j].special
		for kind in special:
			match kind:
				"on_trigger_boost":
					_add(rage_boost if special[kind].skill == "rage" else rally_boost, j, special[kind].amount)
				"extra_resolve":
					if special[kind].scope == "allies":
						_add(again, j, special[kind].get("times", 1))
					else:
						again[j] += special[kind].get("times", 1)
				"on_resolve_bonus":
					_add(sting, j, special[kind].amount)
				"on_trigger_raise":
					_add(climb_corrode if special[kind].skill == "corrode" else climb_inspire, j, special[kind].amount)
				"on_trigger_damage":
					_add(hit, j, special[kind].amount)
				"on_timing_gain_all":
					_add(cheer, j, special[kind].amount)
				"extra_round":
					_more_rounds(rounds[CardDB.TIMINGS.find(special[kind].timing)], special[kind], j, n)
	# 各个时机大概触发几次
	var runs := []
	for i in n:
		runs.append([rounds[0][i], REACH[i] * rounds[1][i], REACH[i] * FIGHTS * rounds[2][i]])
	# 带时机的特殊技能
	for j in n:
		var special: Dictionary = units[j].special
		for kind in special:
			var p: Variant = special[kind]
			if not p is Dictionary:
				continue
			var times := 0.0
			var early := false
			for t in p.get("timings", []):
				times += runs[j][CardDB.TIMINGS.find(t)]
				early = early or t == "pre_battle"
			match kind:
				"awaken":
					if j + 1 < n:
						woken[j + 1] += times
						woken_pre[j + 1] += runs[j][0] if early else 0.0
				"bless":
					if j + 1 < n:
						blows += taste[Taste.GUARD] * W_SHELTER * p.amount * times * REACH[j + 1]
				"raise_skills":
					for i in range(0 if early else j, n):
						for k in 5:
							if base[i][k] and (p.skill == CardDB.ANY or p.skill == SKILLS[k]):
								base[i][k] += p.amount * minf(times, 2.0) * units[i].double
				"grant":
					var k := SKILLS.find(p.skill)
					match p.target:
						"self":
							if k >= 0:
								base[j][k] += p.amount * (1 + times) / 2 * units[j].double
							else:
								dealt += taste[Taste.GUARD] * W_STURDY * p.amount * times
						"allies":
							for i in range(j, n):
								base[i][k] += p.amount * times * units[i].double
						"next":
							for i in range(j + 1, mini(n, j + 1 + p.get("count", 1))):
								if not units[i].special.has("lethal"):
									blows += taste[Taste.STRIKE] * W_LETHAL * REACH[i]
						"enemies":
							dealt += W_ENEMY_BACKLASH * p.amount * times * (n - j)
				"copy_skills":
					blows += W_COPY * times * p.get("times", 1)
				"damage_half_strength":
					blows += W_HALF * times
				"damage_targets":
					dealt += taste[Taste.CORRODE] * W_AREA * p.amount * p.get("count", 1) * times
				"execute":
					blows += W_EXECUTE * times
				"clear_skills":
					blows += (taste[CLEAR] if taste.size() > CLEAR else 1.0) * W_CLEAR * times * p.get("count", 1)
				"on_enemy_resolve_gain_all":
					total += W_MIRROR * p.amount * n * n
				"gain_skill_sum":
					for i in range(j, n):
						for k in 5:
							gain[j] += times * base[i][k]
							tall[j] += W_RAGE * times * base[i][k]
	# 基础技能，从前往后：越往后越晚轮到，前面触发过的"之后 +N"已经攒上了
	var corroded := 0.0
	var inspired := 0.0
	var rally_left := 0.0
	for i in n:
		rally_left += base[i][RALLY]
	var rally_all := rally_left
	for i in n:
		var b: Array = base[i]
		var u: Dictionary = units[i]
		for step in 5:  # 自己的三个时机，被唤醒的（战前、之后）
			var times: float
			if step < 3:
				times = runs[i][step] if u.when[step] else 0.0
			else:
				times = woken_pre[i] if step == 3 else woken[i] - woken_pre[i]
			if times <= 0:
				continue
			var before: bool = step == 0 or step == 3
			if b[RAGE]:
				var more: float = (b[RAGE] + rage_boost[i]) * times
				gain[i] += more
				tall[i] += taste[Taste.RAGE] * W_RAGE * more
			if b[RALLY]:
				var sum: float = ((rally_all if before else rally_left) + rally_boost[i]) * times
				tall[i] += taste[Taste.RALLY] * W_RALLY * sum
				gain[i] += sum
			if b[SUPPORT] and i + 1 < n:
				tall[i + 1] += taste[Taste.INSPIRE] * W_SUPPORT * b[SUPPORT] * times
				gain[i + 1] += b[SUPPORT] * times
			if b[INSPIRE]:
				var each: float = (b[INSPIRE] + climb_inspire[i] * inspired) * times
				for k in range(0 if before else i, n):
					cheered[k] += each
				dealt += taste[Taste.INSPIRE] * W_HIT * hit[i] * times
				inspired += times
			if b[CORRODE]:
				dealt += taste[Taste.CORRODE] * W_CORRODE * (b[CORRODE] + sting[i] + climb_corrode[i] * corroded) * times * (1 + again[i])
				corroded += times
		if cheer[i] and (u.when[1] and b.any(func(x): return x > 0) or _enters(u.special)):
			for k in range(i, n):
				cheered[k] += cheer[i] * runs[i][1]
		rally_left -= b[RALLY]
	var strikers := 0
	# 自己身上的
	for j in n:
		var special: Dictionary = units[j].special
		var power: float = units[j].power
		var grown := 0.0
		for kind in special:
			match kind:
				"on_trigger_gain":
					grown += special[kind].amount * (corroded if special[kind].skill == "corrode" else inspired)
				"on_resolve_gain":
					for i in j + 1:
						var often := 0.0
						for t in 3:
							often += runs[i][t] if units[i].when[t] else 0.0
						for k in 5:
							grown += special[kind].amount * often if base[i][k] else 0.0
				"shelter":
					blows += taste[Taste.GUARD] * W_SHELTER * pow(special[kind], 0.8) * REACH[j]
				"sturdy":
					dealt += taste[Taste.GUARD] * W_STURDY * special[kind] * FIGHTS * REACH[j]
				"lethal":
					blows += taste[Taste.STRIKE] * W_LETHAL * REACH[j]
				"halve_noncombat_damage", "halve_pre_battle_damage":
					blows += (taste[HALVE] if taste.size() > HALVE else 1.0) * W_HALVE * REACH[j]
				"immune_lethal":
					blows += W_IMMUNE * REACH[j]
		tall[j] += taste[Taste.RAGE] * W_RAGE * grown + taste[Taste.INSPIRE] * W_INSPIRE * cheered[j]
		total += PLACE[j] * TALL * blow * log(1 + tall[j] / (TALL * blow))
		if special.has("assist"):
			strikers += 1
			var ahead := 0.0
			for i in j:
				ahead += REACH[i]
			dealt += taste[Taste.STRIKE] * (taste[ASSIST] if taste.size() > ASSIST else 1.0) * (taste[TWIN] if strikers > 1 and taste.size() > TWIN else 1.0) * W_ASSIST * (power + (gain[j] + grown + cheered[j]) * 0.5) * ahead * FIGHTS
	return maxf(total + dealt + blow * blows, 1.0)


## 这套阵容走的是哪一路（Taste）：去掉哪一项掉得最多；空场、哪项都没有是 -1
static func route(units: Array) -> int:
	var whole := worth(units)
	var found := -1
	var most := 0.0
	for k in PLAIN.size():
		var without := PLAIN.duplicate()
		without[k] = 0.0
		var lost := whole - worth(units, without)
		if lost > most:
			most = lost
			found = k
	return found


## 有入场的特殊技能
static func _enters(special: Dictionary) -> bool:
	return special.values().any(func(p): return p is Dictionary and "on_enter" in p.get("timings", []))


## 给第 0 到 j 位各加 amount
static func _add(list: Array, j: int, amount: float) -> void:
	for i in j + 1:
		list[i] += amount


static func _more_rounds(list: Array, p: Dictionary, j: int, n: int) -> void:
	var times: int = p.get("times", 1)
	match p.scope:
		"self":
			list[j] += times
		"allies":
			_add(list, j, times)
		"first":
			if j:
				list[0] += times
		"self_and_second":
			list[j] += times
			if n > 1 and j != 1:
				list[1] += times
		"self_and_front":
			for i in range(maxi(0, j - p.get("count", 1)), j + 1):
				list[i] += times
