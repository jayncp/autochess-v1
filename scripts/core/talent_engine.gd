class_name TalentEngine
## 天赋的引擎（docs/plans/adventure-logic.md 3.9）：天赋自己的那一层：效果什么时候触发、计数、拿到时、一直生效的。
## 做什么（一次性的效果）在 RunEffects，和事件、效果牌共用；全队的加成在 TeamBonus。写法的校验（TalentDB 读数据时用）和执行登记在同一张表里。
## RunState 只存天赋的状态（选了的、天赋池、品质的顺序），从几个入口调这里：
## 每个操作做完（react）、拿到一条天赋（take）、重算一直生效的（rebuild）、摆天赋时能出哪些（offerable）。
##
## 一条效果是 {when, do, 参数}（写法见 data/README.md）：
## - 加一种"什么时候"：在 WHENS 加一项，写明它听哪种事、怎么判断，函数写在这个文件里；
## - 加一种一次性的"做什么"：在 RunEffects.DOS 加一项；一直生效的：在 PASSIVES 加一项，函数写在这个文件里。
## 触发时把天赋自己的那一项交给效果（RunEffects.Context），效果直接改状态、不触发天赋，触发只在 react 里。

## 什么时候：每种一项。
## - event：听"发生了什么"里的哪种事（RunState 文件开头的列表）；hit(state, entry, j, e, ev)：这件事算不算，没写就是种类对上就算；
## - take(state, e)：拿到时立刻做不做；quiet：触发时不记 trigger；
## - passive：一直生效的，只能配 PASSIVES 里的 do，在 rebuild 里现算；needs：必须写的参数
## （两张表里放的是函数，只能写成 static var，当常量用，不要改）
static var WHENS := {
	"now": {"take": _take_now, "quiet": true},
	"always": {"passive": true},
	"round_start": {"event": "round", "hit": _hit_round_start},
	"reach_level": {"event": "level_up", "hit": _hit_reach_level, "take": _take_reached, "needs": ["level"]},
	"level_up": {"event": "level_up"},
	"refresh": {"event": "refresh", "hit": _hit_refresh},
	"buy": {"event": "buy"},
	"awaken": {"event": "awaken"},
	"battle_end": {"event": "result"},
}

## 一直生效的"做什么"（配 always）：每种一项。check(e)：参数的问题；apply(state, entry, e)：重算时把自己算进状态
static var PASSIVES := {
	"modifier": {"check": _check_modifier, "apply": _apply_modifier},
	"gold_floor": {"check": _check_gold_floor, "apply": _apply_gold_floor},
	"block": {"check": _check_block, "apply": _apply_block},
	"team": {"check": TeamBonus.check, "apply": _apply_team},
}

## 参数没写时的值：时机的 after 加上效果的（RunEffects.DEFAULTS）；说明的占位符也按它填（TalentDB.fill）
static var DEFAULTS: Dictionary = RunEffects.DEFAULTS.merged({"after": 1})
const OPS := ["add", "mul", "set"]
## 能禁止的操作（RunState.blocked）
const BLOCKS := ["buy", "refresh", "level_up", "sell"]

static var _events := []


# ---- 入口 ----

## 天赋对"发生了什么"的反应：从头逐条看，该触发的效果做掉，做出来的事接在后面，也接着看。改的是 events 本身
static func react(state: RunState, events: Array) -> Array:
	var i := 0
	while i < events.size():
		var ev: Dictionary = events[i]
		i += 1
		if not ev.type in listened():
			continue
		for k in state.talents.size():
			var effects: Array = state.config.talents[state.talents[k].id].effects
			for j in effects.size():
				if _triggers(state, state.talents[k], j, effects[j], ev):
					events.append_array(_fire(state, k, j, ev))
	return events


## 天赋听的事（WHENS 里的 event）
static func listened() -> Array:
	if _events.is_empty():
		for when in WHENS.values():
			if when.has("event") and not when.event in _events:
				_events.append(when.event)
	return _events


## 拿到一条天赋（第 stage 次天赋时；source 是来源 {kind, id}：talent 别的天赋给的、event 事件给的、debug 调试控制台给的，自己选的是空的）：
## 记进 talents，重算一直生效的，拿到时该做的做掉（拿到时的、等级已经到了的"升到几级时"）
static func take(state: RunState, id: String, stage: int, source := {}) -> Array:
	var effects: Array = state.config.talents[id].effects
	var entry := {"id": id, "turn": state.turn, "stage": stage, "source": source, "counts": [], "fired": [], "kept": "", "stored": 0}
	for e in effects:
		entry.counts.append(0)
		entry.fired.append(0)
	state.talents.append(entry)
	var k := state.talents.size() - 1
	var events: Array = [{"type": "talent", "talent": id, "source": source}]
	rebuild(state)
	events.append_array(state._xp_levels())  # 升级要的经验可能变少了
	for j in effects.size():
		var e: Dictionary = effects[j]
		var now = WHENS[e.when].get("take")
		if now and now.call(state, e):
			events.append_array(_fire(state, k, j, {}))
	return events


## 重算一直生效的效果：改数的条目、金币的下限、这个回合不能做的操作、全队的加成有哪几条，都从选了的天赋和每条的状态现算，不存档。
## 选了天赋、读档、进入回合（限时的到期）时调
static func rebuild(state: RunState) -> void:
	state.modifiers = []
	state.gold_floor = 0
	state.blocked = []
	state.team = []
	for entry in state.talents:
		for e in state.config.talents[entry.id].effects:
			if WHENS[e.when].get("passive", false):
				PASSIVES[e.do].apply.call(state, entry, e)


## 第 stage 次天赋能不能摆出这一条：品质对、这一次能出、条件满足
static func offerable(state: RunState, id: String, stage: int, quality: int) -> bool:
	var def: Dictionary = state.config.talents[id]
	return def.quality == quality and stage in def.stages and _allowed(state, def, stage)


## 一条效果的写法的问题，没有则为空：什么时候、做什么认得，配得上；计数和计时的参数；各自的参数（needs、check）
static func problems(e: Dictionary) -> Array:
	var when = e.get("when")
	if not WHENS.has(when):
		return ["when %s" % when]
	var action = e.get("do")
	var table: Dictionary = PASSIVES if WHENS[when].get("passive", false) else RunEffects.DOS
	if not table.has(action) or table[action].get("target", false):
		return ["%s 时不能 %s" % [when, action]]
	var bad := []
	for key in ["after", "every", "limit", "level", "rounds", "count", "gain"]:
		if e.has(key) and (not e[key] is int or e[key] < 1):
			bad.append("%s 要是正整数" % key)
	if e.has("turns") and (not e.turns is Array or e.turns.any(func(t): return not t is int)):
		bad.append("turns 要是几个回合数")
	if e.has("chance") and (not (e.chance is float or e.chance is int) or e.chance <= 0 or e.chance > 1):
		bad.append("chance 要在 0 到 1 之间")
	for key in WHENS[when].get("needs", []):
		if not e.has(key):
			bad.append("%s 要写 %s" % [when, key])
	if table[action].has("check"):
		bad.append_array(table[action].check.call(e))
	return bad


## "随机获得另一个天赋的效果"能抽到哪些：同 offerable，不含这一类自己
static func random_fits(state: RunState, id: String, quality: int, stage: int) -> bool:
	var def: Dictionary = state.config.talents[id]
	return offerable(state, id, stage, quality) and not def.effects.any(func(e): return e.do == "random_talent")


# ---- 触发 ----

## 第 j 条效果遇到 ev 要不要触发：时机对得上，没到次数上限；遇到一次记一次（every 按它数），再看概率
static func _triggers(state: RunState, entry: Dictionary, j: int, e: Dictionary, ev: Dictionary) -> bool:
	var when: Dictionary = WHENS[e.when]
	if when.get("event") != ev.type or when.has("hit") and not when.hit.call(state, entry, j, e, ev):
		return false
	if e.has("limit") and entry.fired[j] >= e.limit:
		return false
	entry.counts[j] += 1
	if e.has("every") and entry.counts[j] % e.every != 0:
		return false
	return not e.has("chance") or state.rng.randf() < e.chance


## 第 k 条天赋的第 j 条效果触发一次（ev 是因为哪件事，拿到时是 {}）
static func _fire(state: RunState, k: int, j: int, ev: Dictionary) -> Array:
	var entry: Dictionary = state.talents[k]
	var e: Dictionary = state.config.talents[entry.id].effects[j]
	entry.fired[j] += 1
	var events: Array = [] if WHENS[e.when].get("quiet", false) else [{"type": "trigger", "talent": entry.id, "effect": j}]
	events.append_array(RunEffects.run(state, e, RunEffects.Context.new("talent", entry.id, entry.stage, ev, entry)))
	return events


# ---- 什么时候 ----

## now：拿到时就做
static func _take_now(_state: RunState, _e: Dictionary) -> bool:
	return true


## round_start：之后每回合开始时（选的那个回合之后第 after 个回合起）；写了 turns 的只在这几个回合
static func _hit_round_start(_state: RunState, entry: Dictionary, _j: int, e: Dictionary, ev: Dictionary) -> bool:
	return ev.turn >= entry.turn + e.get("after", DEFAULTS.after) and (not e.has("turns") or ev.turn in e.turns)


## reach_level：升到 level 级（或更高）时，只一次
static func _hit_reach_level(_state: RunState, entry: Dictionary, j: int, e: Dictionary, ev: Dictionary) -> bool:
	return ev.level >= e.level and entry.fired[j] == 0


## reach_level：拿到时已经到了就立刻做
static func _take_reached(state: RunState, e: Dictionary) -> bool:
	return state.level >= e.level


## refresh：花钱的和免费的刷新（进入回合的、天赋刷的不算）
static func _hit_refresh(_state: RunState, _entry: Dictionary, _j: int, _e: Dictionary, ev: Dictionary) -> bool:
	return ev.source in ["manual", "free"]


# ---- 一直生效的 ----

## 改数的条目（RunState.stat）：{stat, op, value}
static func _check_modifier(e: Dictionary) -> Array:
	if not e.get("stat") in RunState.STATS or not e.get("op") in OPS or not (e.get("value") is int or e.get("value") is float):
		return ["改数要写 stat（RunState.STATS 里的）、op、value"]
	return []


static func _apply_modifier(state: RunState, _entry: Dictionary, e: Dictionary) -> void:
	state.modifiers.append({"stat": e.stat, "op": e.op, "value": e.value})


## 金币的下限（透支）：几条取低的
static func _check_gold_floor(e: Dictionary) -> Array:
	return [] if e.get("value") is int and e.value <= 0 else ["gold_floor 的 value 要是不大于 0 的整数"]


static func _apply_gold_floor(state: RunState, _entry: Dictionary, e: Dictionary) -> void:
	state.gold_floor = mini(state.gold_floor, e.value)


## 不能做的操作 ops：写了 rounds 的从选的那个回合起 rounds 个回合（没写是一直）；
## 写了 debt 的只在负债的回合（RunState.debt：回合开始时发完钱、天赋做完，金币还小于 0）
static func _check_block(e: Dictionary) -> Array:
	if not e.get("ops") is Array or e.ops.is_empty() or e.ops.any(func(o): return not o in BLOCKS):
		return ["block 的 ops 只能写 %s" % ", ".join(BLOCKS)]
	return [] if e.get("debt", false) is bool else ["block 的 debt 要是真假"]


static func _apply_block(state: RunState, entry: Dictionary, e: Dictionary) -> void:
	if e.has("rounds") and state.turn >= entry.turn + e.rounds or e.get("debt", false) and not state.debt:
		return
	for op in e.ops:
		if not op in state.blocked:
			state.blocked.append(op)


## 全队的加成：只记下有哪几条，牌的标签由 TeamBonus.tags 按阵容现算
static func _apply_team(state: RunState, entry: Dictionary, e: Dictionary) -> void:
	state.team.append({"talent": entry.id, "effect": e})


# ---- 内部 ----

## 出现的条件：next_quality 是下一次天赋的品质要在这几个里（没有下一次就不出现）
static func _allowed(state: RunState, def: Dictionary, stage: int) -> bool:
	var need: Array = def.get("requires", {}).get("next_quality", [])
	return need.is_empty() or stage < state.talent_order.size() and state.talent_order[stage] in need
