class_name RunBuild
extends RefCounted
## 构造对局（just run-build，docs/plans/debug-tools.md 第 6 节）：按一小段脚本跑一局冒险，得到一份对局记录（只在内存里；
## 命令行把它写进玩家的对局记录目录、标上"留着"）。tests/builds/ 里有几份常用的脚本，测试把它们都跑一遍。
##
## 脚本是一个 JSON：{name: 名字（记录的文件头 built、列表里那一行小字）, seed: 种子（默认 1）, difficulty: 难度（默认 easy）, steps: [...]}，
## 一步是下面之一：
## - {"bot_to": N}：机器人代打到第 N 回合刚开始（RunBot.take_over）
## - {"bot": K}：机器人代打 K 个回合
## - {"win": K}、{"lose": K}：赢、输 K 个回合（调试的，不开战；AdventureRun.debug_win、debug_lose）
## - {"op": 操作名, "args": [参数]}：游戏里已有的操作（RunState.PLAYER_OPS、AdventureRun.FLOW_OPS：买卖、摆阵、选天赋、选事件、
##   调试的各项……），和对局记录里记的是同一套名字和参数，照着一份记录就能写；args 没有参数时可以不写
## 哪一步没做成就停下，报是第几步、为什么（代打、赢、输的中途这一局结束了也算没做成）。文件头记 built（脚本的名字）和 debug；
## 没打完的记录的结束方式是 abandon（列表里写"未完成"），停在回合中间的，在记录的页面上点"接着打"回到那一刻。

const STEPS := ["bot_to", "bot", "win", "lose", "op"]


## 按脚本跑一局：返回 {ok, step: 没做成的是第几步（从 1 数，脚本本身不对是 0）, reason: 为什么, run, record（RunRecord）}
static func run(script: Dictionary) -> Dictionary:
	var result := {"ok": false, "step": 0, "reason": "", "run": null, "record": null}
	var why := problems(script)
	if why:
		result.reason = why
		return result
	var seed_value := int(script.get("seed", 1))
	var difficulty: String = script.get("difficulty", "easy")
	var adventure := AdventureRun.new(RunConfig.for_adventure(seed_value, difficulty))
	adventure.begin()
	var record := RunRecord.begin(adventure, false)
	record.data.header.built = script.name
	record.data.header.debug = true
	result.run = adventure
	result.record = record
	var steps: Array = script.steps
	for i in steps.size():
		result.step = i + 1
		why = _step(adventure, steps[i])
		if why:
			result.reason = why
			return result
	if adventure.end == "":
		record.finish("abandon")
	result.ok = true
	result.step = 0
	return result


## 脚本的写法有什么不对（"" 是没有）：name、steps 要有，每一步是 STEPS 里的一种
static func problems(script: Dictionary) -> String:
	if not script.get("name") is String or script.name == "":
		return "要有名字（name）"
	if script.has("difficulty") and not (script.difficulty is String and RunConfig.has_difficulty(script.difficulty)):
		return "没有这个难度：%s" % script.difficulty
	if script.has("seed") and not (script.seed is float or script.seed is int):
		return "种子（seed）要是一个数"
	if not script.get("steps") is Array:
		return "要有步骤（steps，一个列表）"
	for i in script.steps.size():
		var step = script.steps[i]
		var kinds: Array = STEPS.filter(func(key): return step is Dictionary and step.has(key))
		if kinds.size() != 1:
			return "第 %d 步：要是 %s 里的一种" % [i + 1, "、".join(STEPS)]
		if kinds[0] == "op" and not (step.op is String and step.get("args", []) is Array):
			return "第 %d 步：op 是操作名，args 是参数的列表" % (i + 1)
		if kinds[0] != "op" and not (step[kinds[0]] is float or step[kinds[0]] is int):
			return "第 %d 步：%s 后面要是一个数" % [i + 1, kinds[0]]
	return ""


## 做一步，做成了是 ""，没做成是原因
static func _step(adventure: AdventureRun, step: Dictionary) -> String:
	if step.has("op"):
		var out := RunRecord.apply_op(adventure, step.op, step.get("args", []))
		return "" if out.ok() else "%s 没做成（%s）" % [step.op, out.reason]
	if adventure.end:
		return "这一局已经结束了（%s）" % adventure.end
	if step.has("bot_to") or step.has("bot"):
		var turn := int(step.bot_to) if step.has("bot_to") else adventure.player.turn + int(step.bot)
		var out := RunBot.new(adventure.player).take_over(adventure, turn)
		if not out.ok():
			return "代打停在第 %d 回合（%s）" % [adventure.player.turn, out.reason]
		return "代打到第 %d 回合之前这一局结束了（第 %d 回合，%s）" % [turn, adventure.player.turn, adventure.end] if adventure.end and turn <= adventure.rounds() else ""
	var win := step.has("win")
	for k in int(step.win if win else step.lose):
		var out := adventure.debug_win() if win else adventure.debug_lose()
		if not out.ok():
			return "第 %d 回合%s没做成（%s）" % [adventure.player.turn, "赢" if win else "输", out.reason]
		if adventure.end and k < int(step.win if win else step.lose) - 1:
			return "第 %d 回合这一局结束了（%s）" % [adventure.player.turn, adventure.end]
	return ""
