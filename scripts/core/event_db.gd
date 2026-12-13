class_name EventDB
## 特殊事件（docs/design/adventure.md 第 7 节）：读取 data/events.json（字段见 data/README.md），加载时校验，出错报错。
## 事件里的效果和天赋、效果牌共用 RunEffects 的登记表："做什么"的一次性的那几种（run_problems、run）和"对着一张牌做"的那几种
## （act_problems、aim、act）。随回合变的数写成 {"by_turn": [[从第几回合起, 值], ...]}（第一项从第 1 回合起），用的时候按回合
## 换成那个值（at_turn；精英赢了给的按打精英的那个回合，on_turn）。名字和说明在翻译表 event.<id>、event_desc.<id>，选项的名字 event_option.<事件>.<选项>。
## 怎么走（摆出两个、选、办一步、放弃或停下）在 RunState，抽哪两个、精英在 AdventureRun。

const PATH := "res://data/events.json"
## 一个事件能写的键
const KEYS := ["id", "steps", "skip", "min_life", "effects", "options", "target", "pair", "act", "price", "elite", "reward"]
## 选项能写的键
const OPTION_KEYS := ["id", "effects", "act"]
## 目标能写的键：type 角色或装备（一种或几种）、star 星级或 [最低, 最高]、awakened 为 false 时觉醒的不行
const TARGET_KEYS := ["type", "star", "awakened"]
const BY_TURN := "by_turn"

static var _events := {}


## 全部事件：id -> 数据，顺序与文件一致
static func all() -> Dictionary:
	if _events.is_empty():
		_load()
	return _events


static func has(id: String) -> bool:
	return all().has(id)


## 一个事件（不认得的 id 报错，先用 has 查）
static func event(id: String) -> Dictionary:
	return all()[id]


## 名字（当前语言）
static func event_name(id: String) -> String:
	return String(TranslationServer.translate("event." + id))


## 一个事件在第 turn 回合（摆出来、办的那个回合）的定义：随回合变的数换好（at_turn）；精英赢了给的（reward）是下一回合打精英时给的，
## 按下一回合取
static func on_turn(event: Dictionary, turn: int) -> Dictionary:
	var out: Dictionary = at_turn(event, turn)
	if event.has("reward"):
		out.reward = at_turn(event.reward, turn + 1)
	return out


## 一个值在第 turn 回合是多少：{"by_turn": [[从第几回合起, 值], ...]} 取起始回合不超过 turn 的最后一项，字典、数组里的逐层换掉
static func at_turn(value: Variant, turn: int) -> Variant:
	if value is Dictionary:
		if value.has(BY_TURN):
			var picked: Variant = null
			for pair in value[BY_TURN]:
				if int(pair[0]) <= turn:
					picked = pair[1]
			return at_turn(picked, turn)
		var out := {}
		for key in value:
			out[key] = at_turn(value[key], turn)
		return out
	if value is Array:
		return value.map(func(v): return at_turn(v, turn))
	return value


static func _load() -> void:
	for raw in JSON.parse_string(FileAccess.get_file_as_string(PATH)):
		var event: Dictionary = JsonIO.ints(raw)
		var bad := problems(event)
		if _events.has(event.get("id")):
			bad.append("id 重复")
		if bad:
			push_error("events.json：%s 有误：%s" % [event.get("id"), ", ".join(bad)])
		_events[event.id] = event


## 一个事件的问题，没有则为空。随回合变的数按每个起始回合各换一遍再查
static func problems(event: Dictionary) -> Array:
	var bad := []
	if not event.get("id") is String or event.id == "":
		bad.append("没有 id")
	var unknown: Array = event.keys().filter(func(k): return not k in KEYS)
	if unknown:
		bad.append("不认得的键 %s" % [unknown])
	if not event.get("steps") is int or event.steps < 0:
		bad.append("steps 要是不小于 0 的整数")
	if not event.get("skip") is bool:
		bad.append("skip 要写真假")
	if event.has("min_life") and not (event.min_life is int and event.min_life > 0):
		bad.append("min_life 要是正整数")
	var turns := _turns(event, [1])
	if turns.is_empty():
		return bad + ["by_turn 要写成 [[从第几回合起, 值], ...]，第一项从第 1 回合起、往后递增"]
	for turn in turns:
		var shown := "（第 %d 回合起）" % turn if turns.size() > 1 else ""
		for e in _effects_of(at_turn(event, turn)):
			bad.append_array(RunEffects.run_problems(e).map(func(p): return p + shown))
		for act in _acts_of(at_turn(event, turn)):
			bad.append_array(RunEffects.act_problems(act).map(func(p): return p + shown))
	var options = event.get("options", [])
	if not options is Array or options.any(func(o): return not o is Dictionary or not o.get("id") is String \
			or o.keys().any(func(k): return not k in OPTION_KEYS) or o.has("act") == o.has("effects")):
		bad.append("options 每项要写 id，effects、act 写一个")
	var targeted: bool = event.has("act") or options is Array and options.any(func(o): return o is Dictionary and o.has("act"))
	if targeted != event.has("target"):
		bad.append("对着牌做的（act）要写 target，别的不写")
	if event.has("act") and event.get("options"):
		bad.append("act 和 options 只写一个")
	if event.steps is int and (event.steps > 0) != (event.has("act") or options is Array and not options.is_empty()):
		bad.append("steps 大于 0 的要写 options 或 act，等于 0 的不写")
	if event.has("target"):
		bad.append_array(_target_problems(event.target))
	if event.has("price") and not (event.price is int and event.price >= 0 \
			or event.price is Array and event.price.size() == 5 and event.price.all(func(n): return n is int and n >= 0)):
		bad.append("price 要是一个数或 1★–5★ 各一个")
	if event.has("pair") and not event.pair is bool:
		bad.append("pair 要写真假")
	if event.has("elite") != event.has("reward") or event.has("elite") and not event.elite is bool:
		bad.append("精英写 elite: true 和 reward")
	return bad


## 目标的写法的问题
static func _target_problems(target: Variant) -> Array:
	if not target is Dictionary or target.keys().any(func(k): return not k in TARGET_KEYS):
		return ["target 只能写 %s" % ", ".join(TARGET_KEYS)]
	var types = target.get("type")
	types = types if types is Array else [types]
	if types.is_empty() or types.any(func(t): return not t in CardDB.TYPES):
		return ["target 的 type 要是 %s 里的一种或几种" % ", ".join(CardDB.TYPES)]
	if not CardPool.star_ok(target.get("star", 1)):
		return ["target 的 star 要是 1–5 或 [最低, 最高]"]
	return [] if target.get("awakened", true) is bool else ["target 的 awakened 要写真假"]


## 一个事件里所有的一次性效果（选定时做的、选项的、精英赢了给的）
static func _effects_of(event: Dictionary) -> Array:
	var found: Array = event.get("effects", []) + event.get("reward", [])
	for option in event.get("options", []):
		if option is Dictionary:
			found.append_array(option.get("effects", []))
	return found


## 一个事件里所有对着牌做的效果
static func _acts_of(event: Dictionary) -> Array:
	var found := [event.act] if event.has("act") else []
	for option in event.get("options", []):
		if option is Dictionary and option.has("act"):
			found.append(option.act)
	return found


## 随回合变的数的起始回合（加上 found 里的），写法不对时是 []
static func _turns(value: Variant, found: Array) -> Array:
	if value is Dictionary and value.has(BY_TURN):
		var pairs = value[BY_TURN]
		if not pairs is Array or pairs.is_empty() or value.size() != 1:
			return []
		var last := 0
		for pair in pairs:
			if not (pair is Array and pair.size() == 2 and pair[0] is int and pair[0] > last) or last == 0 and pair[0] != 1:
				return []
			last = pair[0]
			if not pair[0] in found:
				found.append(pair[0])
			if _turns(pair[1], found).is_empty():
				return []
		return found
	for child in (value.values() if value is Dictionary else value if value is Array else []):
		if _turns(child, found).is_empty():
			return []
	return found
