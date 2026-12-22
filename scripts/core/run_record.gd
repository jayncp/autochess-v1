class_name RunRecord
extends RefCounted
## 冒险模式的对局记录（文件和字段见 docs/design/save-data.md 第 5 节）：一局一个文件，边打边记。
## 只属于单人的冒险：AdventureRun.start、resume 开一份，接在 AdventureRun.on_op 上（这一局拿着它，它不拿这一局：WeakRef）。
## 每个做成了的操作记一笔：操作名（方法名）、参数（照调用时的原样，位置是 [区域, 下标]）、操作针对的牌或天赋的 id；没做成的不记。
## 阵容的每个单位是一项 {card, equip, tags, equip_tags}（units；tags 是开战时角色身上的全部标签：牌自己的和全队现算的，
## equip_tags 是装备的）。
## 只读当前格式（FORMAT）的记录（read、parse）：别的格式的在列表里只写一行"来自旧版本"（format_of 认出来），不能点开，可以删除。
## 每个回合记下开始时的数据指纹（GameVersion.fingerprint），读档接着记时 resume 也记一个：读档只挡认不得的卡、天赋、效果牌，
## 中途换过数据的一局（mixed）不能重演。
##
## 重演（replay）：按记录从第一个回合打一遍，每一步照原样调同一个操作，每回合核对开始时的状态、每次开战的结果，
## 打完的一局再核对最后一个回合结算之后的状态（at_end），对不上就停下来报是第几回合。
## 能不能重演（replayable）：战斗规则、对局状态的版本和每个回合的数据指纹都要和现在的游戏一样。
##
## 从记录接着打：每个回合"从这里开始"读的是那个回合的 start（can_continue 查能不能接，
## 同读档的规则）；没打完的记录最后一个回合另有"接着打"，从 start 把这一回合的操作（redo_ops）照原样重做一遍（redoable 先试一遍）。
## 重打了几次（调整阵容、重来这回合、再战）都从操作里现数（redos），不另存。
## 接出来的是独立的一份新记录，文件头的 from 记原记录的文件名和第几回合，debug 一律是真；一步都没做就放弃的不写文件（untouched）。
## 构造出来的（RunBuild）文件头的 built 是脚本的名字。
##
## 正在打的一局在 <dir>/current.json，和 run.json 同一个时机写（进入回合、选定天赋、选定事件、事件办完或放弃、选定对手、开战、
## 两种重来、再战）。
## 存档点的那一笔带 save（AdventureRun.is_save_point）。退出再进来接着记，先记一笔 resume（读回最近的存档点：回合开始、
## 带 save 的那一笔或选定对手那一刻）。一局结束（out、clear、stop）或放弃（abandon：开了新的一局）时写成
## <dir>/<结束的时间>-<结果>.json.gz，留最近 LIMIT 局，更早的删掉。标记了"留着"的文件名结尾加 -keep（set_kept 改名；
## 构造出来的写的时候就带着），不删，也不算在 LIMIT 局里；清理只看文件名，不读文件。

## 记录格式的版本：文件的结构变了加一（2：阵容的单位是一项 {card, equip}；3：单位带标签，对局状态里的牌是 {card, tags, equip}；
## 4：特殊事件：回合的 event，存档点的那一笔带 save；5：调试工具：回合的 debug（调试的赢、输，没有战斗），文件头的 from、built；
## 6：对手按强度分：对手的字段 {code, rating, kind, pack, gold, strong}；7：对手的看法 view，顺序未知的另有 order；
## 8：回合开始时的状态带这一局挣到的钻石 diamonds；9：对手是哪一种合成一项 tier、两个对手同一个卡包，回合不再存重来的次数（redos 现数），
## 打完的一局最后一个回合带结算之后的状态 at_end）
const FORMAT := 9
## 留最近几局（标记了"留着"的不算）
const LIMIT := 100
const CURRENT := "current.json"
const SUFFIX := ".json.gz"
## 标记了"留着"的文件名在 SUFFIX 前面加这个
const KEEP := "-keep"
## 调试的操作：用过就在文件头记下（header.debug）
const DEBUG_OPS := ["debug_gold", "debug_life", "debug_card", "debug_item", "debug_event", "debug_talent", "debug_next_talent", "debug_win",
	"debug_lose", "debug_bot"]
## 读一个压缩的记录最多解出多少字节（别人给的文件）
const MAX_SIZE := 64 << 20

## 记录的目录；测试和截图改成各自的
static var dir := "user://records/adventure"
## 最近写成的正式文件（结算页的"对局记录"找刚打完的这一局）
static var last_path := ""

## {header, rounds}，字段见 docs/design/save-data.md 第 5 节
var data := {}
## 写不写文件（current.json、结束时的正式文件）；测试、命令行只在内存里记
var persist := true
var _run: WeakRef


func _init(adventure_run: AdventureRun, write := true) -> void:
	_run = weakref(adventure_run)
	persist = write
	data = {"header": _header(adventure_run), "rounds": []}
	adventure_run.on_op = func(op: String, args: Array, events: Array) -> void: _on_op(op, args, events)


## 新的一局（已经进入第 1 回合，或者从记录的某一回合接出来的：从这一回合记起），写一次 current.json。
## header 是文件头里调用的地方自己定的几项（写之前并进去）：从记录接出来的 from、debug，构造出来的 built、debug
static func begin(adventure_run: AdventureRun, write := true, header := {}) -> RunRecord:
	var record := RunRecord.new(adventure_run, write)
	record.data.header.merge(header.duplicate(true), true)
	record._open_round()
	record._save()
	return record


## 读档接着打：current.json 是这一局的（种子、难度、回合对得上）就接着记，先记一笔 resume；
## 不是（没有、对不上）就把它记成放弃，从这里重新记：读回来的是回合开始（还没选对手）就从这一回合记起，否则从下一回合记起
static func resume(adventure_run: AdventureRun, write := true) -> RunRecord:
	var record := RunRecord.new(adventure_run, write)
	var saved := read(current_path()) if write else {}
	if _continues(saved, adventure_run):
		record.data = saved
		record._add("resume", [], []).fingerprint = GameVersion.fingerprint()
		return record
	if write:
		abandon()
	if adventure_run.picked < 0:
		record._open_round()
	record._save()
	return record


## 正在打的那一局（current.json）记成放弃，写成正式文件（开新的一局时；别的格式的也照样写成文件，列表里是"来自旧版本"的一行）；
## 没有就什么都不做，读不了的删掉。从对局记录接出来的一局一步都没做（除了读档没有别的操作）就放弃的，不写文件，直接丢掉
static func abandon() -> void:
	var path := current_path()
	if not FileAccess.file_exists(path):
		return
	var saved := _parse_any(_text(path))
	if saved.is_empty():
		push_warning("对局记录读不了，删掉：%s" % path)
		DirAccess.remove_absolute(path)
		return
	if untouched(saved):
		DirAccess.remove_absolute(path)
		return
	saved.header.end = "abandon"
	saved.header.ended = _now()
	_store(saved)


## 从对局记录接出来、一步都没做的一局：文件头的 from 不空，除了读档（resume）没有别的操作。
## "接着打"重做的那几步记在记录里，算做过事
static func untouched(record: Dictionary) -> bool:
	return not record.header.get("from", {}).is_empty() and record.rounds.all(func(round): return round.ops.all(func(entry): return entry.op == "resume"))


static func current_path() -> String:
	return dir.path_join(CURRENT)


## 读一个记录（.json.gz 或 .json）：只读当前格式的；没有、读不了、不是记录、别的格式的都是 {}
static func read(path: String) -> Dictionary:
	return parse(_text(path))


## 从 JSON 的文字读一个记录：只认当前格式的，别的同 read 是 {}
static func parse(text: String) -> Dictionary:
	var data := _parse_any(text)
	return data if data and int(data.header.get("format", 0)) == FORMAT else {}


## 一个记录文件是哪个格式（文件头的 format）；没有、读不了、不是记录是 0（列表认出别的格式的，写"来自旧版本"）
static func format_of(path: String) -> int:
	var data := _parse_any(_text(path))
	return int(data.header.get("format", 0)) if data else 0


## 能不能重看一个回合的战斗（这个回合最后一次开战的那一场，按记录里的双方阵容和标签重算）：""（能）、debug（结果是调试的赢、输，
## 不是哪一场战斗打出来的）、none（没开战）、battle（战斗规则的版本不一样）、cards（双方的阵容里有现在认不得的卡或标签）。
## 数据的指纹不看：只是数值变了照样能重算，重算的结果和记录里的不一样时由页面提示、不播（same_fight）
static func watchable(record: Dictionary, round: Dictionary) -> String:
	if round.debug:
		return "debug"
	if round.battles.is_empty():
		return "none"
	if int(record.header.battle_version) != BattleSim.VERSION:
		return "battle"
	var fight: Dictionary = round.battles[-1]
	for unit in lineup_of(fight.enemy) + lineup_of(fight.mine):
		if not CardDB.has(unit[0]) or unit[1] != "" and not CardDB.has(unit[1]):
			return "cards"
		if unit.slice(2).any(func(tags): return not tags.all(func(tag): return CardTags.known(tag))):
			return "cards"
	return ""


## 重算的这一场（BattleSim.simulate 的结果，对手是第 1 方）和记录里的一样：结果和财富都对得上
static func same_fight(fight: Dictionary, sim: Dictionary) -> bool:
	return AdventureRun.RESULTS[sim.winner] == fight.result and int(sim.wealth[1]) == int(fight.fortune)


## 能不能重演（just run-record）：""（能）、battle（战斗规则的版本不一样）、state（对局状态的版本不一样）、
## content（有现在没有的内容来源）、empty（一个回合都没有）、mixed（中途换过数据）、data（数据和现在的不一样）
static func replayable(record: Dictionary) -> String:
	var header: Dictionary = record.header
	if int(header.battle_version) != BattleSim.VERSION:
		return "battle"
	if int(header.state_version) != RunState.VERSION:
		return "state"
	if header.content.any(func(source): return source.name != "base"):
		return "content"
	if record.rounds.is_empty():
		return "empty"
	var prints := fingerprints(record)
	if prints.size() > 1:
		return "mixed"
	return "" if prints[0] == GameVersion.fingerprint() else "data"


## 重演：从记录的第一个回合打起（第 1 回合是新开一局，从别的回合记起的读那个回合开始时的状态），每一步照原样调同一个操作
## （resume 和读档一样：最近的存档点经过 JSON 读回来）。每回合核对开始时的状态，每次开战核对双方的阵容、结果和财富，最后核对怎么结束的。
## 返回 {ok, turn: 对不上的那个回合（0 是还没开始）, reason: 说明, rounds: 核对了几个回合, battles: 几次开战}；能不能重演先用 replayable 查
static func replay(record: Dictionary) -> Dictionary:
	var result := {"ok": false, "turn": 0, "reason": "", "rounds": 0, "battles": 0}
	var why := replayable(record)
	if why:
		result.reason = "不能重演（%s）" % why
		return result
	var header: Dictionary = record.header
	var config := RunConfig.for_saved(header)
	var run: AdventureRun
	if int(record.rounds[0].turn) == 1:
		run = AdventureRun.new(config)
		run.from = JsonIO.ints(header.get("from", {}))  # 从第 1 回合接出来的一局：回合开始时的状态里带着 from
		run.begin()
	else:
		run = AdventureRun.from_dict(record.rounds[0].start, config)
	for round in record.rounds:
		result.turn = int(round.turn)
		if run.player.turn != result.turn or _norm(run.to_dict()) != _norm(round.start):
			result.reason = "回合开始时的状态不一样"
			return result
		var fights := 0
		for entry in round.ops:
			var op: String = entry.op
			if op == "resume":
				run = _reload(run)
				continue
			var out := apply_op(run, op, entry.args)
			if out.reason == "unknown_op":
				result.reason = "不认得的操作 %s" % op
				return result
			if not out.ok():
				result.reason = "%s 没做成（%s）" % [op, out.reason]
				return result
			if op == "battle":
				var expected: Dictionary = round.battles[fights] if fights < round.battles.size() else {}
				fights += 1
				result.battles += 1
				if _norm(_fight_of(run)) != _norm(expected):
					result.reason = "第 %d 次开战不一样" % fights
					return result
		result.rounds += 1
	if header.end in ["out", "clear", "stop"]:
		if run.end != header.end:
			result.reason = "结束的方式不一样（记录是 %s，重演是 %s）" % [header.end, run.end if run.end else "没结束"]
			return result
		if _norm(_stats(run.player)) != _norm(record.rounds[-1].at_end):
			result.reason = "结算之后的状态不一样（记录是 %s，重演是 %s）" % [record.rounds[-1].at_end, _stats(run.player)]
			return result
	result.ok = true
	result.turn = 0
	return result


## 照记录里的一笔再做一次（重演、接着打、构造对局）：对这一局（流程的操作，AdventureRun.FLOW_OPS）或玩家（RunState.PLAYER_OPS）
## 调同名的方法，参数照原样（整数变回整数）。不认得的操作名是 unknown_op，参数的个数不对、调不成的是 bad_args（都不做）
static func apply_op(run: AdventureRun, op: String, args: Array) -> RunState.Outcome:
	var target: Object = run if op in AdventureRun.FLOW_OPS else run.player if op in RunState.PLAYER_OPS else null
	if target == null:
		return RunState.Outcome.new("unknown_op")
	var method: Array = target.get_method_list().filter(func(m): return m.name == op)
	if method.is_empty() or args.size() > method[0].args.size() or args.size() < method[0].args.size() - method[0].default_args.size():
		return RunState.Outcome.new("bad_args")
	var out = target.callv(op, JsonIO.ints(args))
	return out if out is RunState.Outcome else RunState.Outcome.new("bad_args")


## 能不能从记录的这个回合开始接着打（同读档的规则，RunSave.check）：""（能）、newer（对局状态来自更新版本的游戏）、
## old（对局状态的版本旧了，或者有现在认不得的难度、卡、天赋、效果牌、事件）、rules（战斗规则的版本不一样）
static func can_continue(record: Dictionary, round: Dictionary) -> String:
	var version := int(round.start.player.version)
	if version > RunState.VERSION:
		return "newer"
	if version < RunState.VERSION:
		return "old"
	if int(record.header.battle_version) != BattleSim.VERSION:
		return "rules"
	return "old" if AdventureRun.unknown(round.start) else ""


## "接着打"要重做的操作：这个回合的全部操作照原样（开战、两种重来、再战、读档都在里面，用掉的次数、再战扣的生命和给的金币都重做出来），
## 只去掉最后那一笔开战（开战不存档：战斗中途退出等于回到开战之前）
static func redo_ops(round: Dictionary) -> Array:
	var ops: Array = round.ops.duplicate()
	if ops and ops[-1].op == "battle":
		ops.pop_back()
	return ops


## 一个回合重打了几次：{rewind: 调整阵容, retry: 重来这回合, rematch: 再战}，从操作里数（读档退不回这几样，每一笔都算）
static func redos(round: Dictionary) -> Dictionary:
	var counts := {"rewind": 0, "retry": 0, "rematch": 0}
	for entry in round.ops:
		if counts.has(entry.op):
			counts[entry.op] += 1
	return counts


## "接着打"重做得下去：在一个不存档、不记录的局里从这个回合的 start 把 redo_ops 试一遍（读档同重演），每一步都做成
## （数据变了做不下去时是 false）
static func redoable(record: Dictionary, round: Dictionary) -> bool:
	var run := AdventureRun.from_dict(round.start.duplicate(true), RunConfig.for_saved(record.header))
	for entry in redo_ops(round):
		if entry.op == "resume":
			run = _reload(run)
		elif not apply_op(run, entry.op, entry.args).ok():
			return false
	return true


## 不写文件的局里的读档（重演、试着重做）：最近的存档点经过一次 JSON 读回来
static func _reload(run: AdventureRun) -> AdventureRun:
	return AdventureRun.from_dict(JSON.parse_string(JSON.stringify(run.snapshot)), run.config)


## BattleSim 的阵容（[[角色, 装备, 角色的标签, 装备的标签], ...]，标签可以不给）写成记录里的单位：每个一项 {card, equip, tags, equip_tags}
static func units(lineup: Array) -> Array:
	return lineup.map(func(unit): return {"card": unit[0], "equip": unit[1], "tags": unit[2] if unit.size() > 2 else [],
		"equip_tags": unit[3] if unit.size() > 3 else []})


## 记录里的阵容读成 BattleSim 的格式 [角色, 装备, 角色的标签, 装备的标签]
static func lineup_of(record_units: Array) -> Array:
	return record_units.map(func(unit): return [unit.card, unit.equip, unit.tags, unit.equip_tags])


## 一局的概况（对局记录的列表、一局的页面）：怎么结束的、结束的时间、难度、记到第几回合、每个回合的结果（从第 1 回合起，
## 没记到的回合是 ""，还没结算的回合不算）、胜场、最后一次开战时我方的阵容（BattleSim 的格式）、拿到的天赋（按先后，含别的天赋给的）
static func overview(record: Dictionary) -> Dictionary:
	var rounds: Array = record.rounds
	var results := []
	var lineup := []
	var talents := []
	for round in rounds:
		if round.result == "":
			continue
		while results.size() < int(round.turn) - 1:
			results.append("")
		results.append(round.result)
	for round in rounds:
		if round.lineup:
			lineup = round.lineup
		talents.append_array(round.talents)
	return {
		"end": record.header.end,
		"ended": record.header.ended,
		"difficulty": record.header.difficulty,
		"turn": int(rounds[-1].turn) if rounds else 0,
		"results": results,
		"wins": results.count("win"),
		"lineup": lineup_of(lineup),
		"talents": talents,
	}


## 这一局里出现过的数据指纹（回合开始时的、读档时的），按先后，不重复
static func fingerprints(record: Dictionary) -> Array:
	var found := []
	for round in record.rounds:
		var seen: Array = [round.fingerprint]
		for entry in round.ops:
			if entry.op == "resume":
				seen.append(entry.fingerprint)
		for value in seen:
			if not value in found:
				found.append(value)
	return found


## 一个回合里最后算数的操作：去掉被退回去的（重来、再战退回选定对手那一刻，调整阵容退回开战前，
## 读档退回最近的存档点：回合开始、带 save 的那一笔（选定天赋、选定事件、事件办完这类，AdventureRun.is_save_point）或选定对手）
static func effective(ops: Array) -> Array:
	var kept := []
	var at_pick := 0
	var at_save := 0
	var at_battle := 0
	for entry in ops:
		match entry.op:
			"retry", "rematch":
				kept.resize(at_pick)
				at_save = at_pick
			"resume":
				kept.resize(at_save)
			"rewind":
				kept.resize(at_battle)
			_:
				if entry.op == "battle":
					at_battle = kept.size()
				kept.append(entry)
				if entry.op == "pick_opponent":
					at_pick = kept.size()
				if entry.op == "pick_opponent" or entry.get("save", false):
					at_save = kept.size()
	return kept


## 记录目录里打完的记录的文件名（按文件名排，新的在前；正在打的 current.json 不算）
static func files() -> Array:
	if not DirAccess.dir_exists_absolute(dir):
		return []
	var names := Array(DirAccess.get_files_at(dir)).filter(func(name: String): return name.ends_with(SUFFIX))
	names.sort_custom(func(a: String, b: String): return _order(a) > _order(b))
	return names


## 排序用：[结束的时间（到分钟）, 同一分钟里的第几局]。文件名是 <时间>-<结果>[-<第几局>][-keep]，同一分钟的第一局不写第几局
static func _order(name: String) -> Array:
	var parts := name.trim_suffix(SUFFIX).trim_suffix(KEEP).split("-")
	var n := int(parts[-1]) if parts.size() > 3 and parts[-1].is_valid_int() else 1
	return [name.left(13), n, name]


## 留最近 LIMIT 局（按文件名排，前面是结束的时间），更早的删掉；标记了"留着"的不删、不算
static func prune() -> void:
	for name in files().filter(func(name: String): return not kept(name)).slice(LIMIT):
		DirAccess.remove_absolute(dir.path_join(name))


## 一个记录（文件名或路径）标记了"留着"没有
static func kept(path: String) -> bool:
	return path.get_file().trim_suffix(SUFFIX).ends_with(KEEP)


## 标记、取消"留着"：改文件名。返回改完的路径（已经是这样就是原来的；改不了是 ""）
static func set_kept(path: String, on: bool) -> String:
	if kept(path) == on:
		return path
	var base := path.trim_suffix(SUFFIX)
	var target := (base + KEEP if on else base.trim_suffix(KEEP)) + SUFFIX
	if FileAccess.file_exists(target) or DirAccess.rename_absolute(path, target) != OK:
		return ""
	return target


## 这一局结束（out、clear、stop；构造对局没打完的是 abandon）：打完的一局最后一个回合记下结算之后的状态（at_end），
## 写成正式文件，删掉 current.json。返回文件路径（不写文件、没有回合时是 ""）
func finish(end: String) -> String:
	if data.rounds:
		_summarize(data.rounds[-1])
		if _adventure().end:
			data.rounds[-1].at_end = _stats(_adventure().player)
	data.header.end = end
	data.header.ended = _now()
	return _store(data) if persist else ""


# ---- 内部 ----

func _adventure() -> AdventureRun:
	return _run.get_ref()


func _on_op(op: String, args: Array, events: Array) -> void:
	if data.rounds.is_empty():
		# 读档时已经选了对手：这一回合不记，从下一回合记起
		if op in ["settle", "debug_win", "debug_lose"]:
			_after_settle()
		return
	var entry := _add(op, args, events)
	var run := _adventure()
	var round: Dictionary = data.rounds[-1]
	match op:
		"pick_opponent":
			round.picked = run.picked
			_save()
		"battle":
			round.battles.append(_fight_of(run))
			round.at_battle = _stats(run.player)
			round.lineup = units(run.player.lineup())
			_save()
		"retry", "rewind", "rematch":
			_save()
		"settle":
			round.result = run.results[-1]
			_after_settle()
		"debug_win", "debug_lose":
			round.result = run.results[-1]
			round.debug = true
			_after_settle()
	if run.is_save_point(op):
		entry.save = true
		_save()


## 记一笔：操作名、参数，操作针对的牌、天赋或事件（第一件事里的 card、talent、event、source：买的、卖的、摆的牌，用的效果牌，
## 选的牌和它从哪来（卡包、天赋、置换、事件），选的、删的天赋，选的、办的事件）。返回记下的这一笔
func _add(op: String, args: Array, events: Array) -> Dictionary:
	var entry := {"op": op, "args": args.duplicate(true)}
	if events:
		for key in ["card", "talent", "event", "source"]:
			var id = events[0].get(key)
			if id is String and id != "":
				entry[key] = id
	data.rounds[-1].ops.append(entry)
	if op in DEBUG_OPS:
		data.header.debug = true
	return entry


## 结算之后：这一局结束了就写成正式文件，否则开下一个回合
func _after_settle() -> void:
	var run := _adventure()
	if run.end:
		finish(run.end)
		return
	_open_round()
	_save()


## 开一个回合（这一局正在回合开始的那一刻）：上一个回合的概要算好，这一个记下对手、开始时的金币等、完整的状态
func _open_round() -> void:
	if data.rounds:
		_summarize(data.rounds[-1])
	var run := _adventure()
	data.rounds.append({
		"turn": run.player.turn,
		"fingerprint": GameVersion.fingerprint(),
		"foes": run.foes.duplicate(true),
		"picked": run.picked,
		"result": "",
		"debug": false,
		"at_start": _stats(run.player),
		"at_battle": {},
		"at_end": {},
		"lineup": [],
		"talents": [],
		"packs": [],
		"event": {"offer": run.player.event_offer().get("offer", []).duplicate(), "event": "", "end": "", "steps": 0},
		"start": run.to_dict(),
		"ops": [],
		"battles": [],
	})


## 回合的概要里从操作和状态算的：这个回合拿到的天赋（含别的天赋给的），开的卡包和选的牌（选了放到哪都算：choose_card、
## 从待选的牌插入的 insert；被退回去的不算；置换、事件摆的不算），
## 事件选了哪个、怎么结束的、办了几步（RunState.event_log 里这个回合的那一项；还没处理完时是选了的那个）
func _summarize(round: Dictionary) -> void:
	var run := _adventure()
	if run == null:
		return
	var turn := int(round.turn)
	round.talents = run.player.talents.filter(func(entry): return entry.turn == turn).map(func(entry): return entry.id)
	var logged: Array = run.player.event_log.filter(func(entry): return entry.turn == turn)
	var head: Dictionary = run.player.event_offer() if run.player.turn == turn else {}
	var info: Dictionary = logged[-1] if logged else {"event": head.get("event", ""), "end": "", "steps": head.get("steps", 0)}
	round.event.event = info.event
	round.event.end = info.end
	round.event.steps = int(info.steps)
	var opened := effective(round.ops).filter(func(entry): return entry.op in ["choose_card", "insert"] and ItemDB.has(entry.get("source", "")))
	round.packs = opened.filter(func(entry): return ItemDB.item(entry.source).kind == "pack").map(func(entry): return {"item": entry.source, "card": entry.card})


## 写 current.json
func _save() -> void:
	if data.rounds:
		_summarize(data.rounds[-1])
	if persist:
		JsonIO.write(current_path(), JSON.stringify(data).to_utf8_buffer())


func _header(run: AdventureRun) -> Dictionary:
	return {
		"format": FORMAT,
		"game_version": GameVersion.number(),
		"battle_version": BattleSim.VERSION,
		"state_version": RunState.VERSION,
		"content": [{"name": "base", "version": GameVersion.number(), "fingerprint": GameVersion.fingerprint()}],
		"mode": "adventure",
		"started": _now(),
		"ended": "",
		"seed": str(run.config.rng_seed),
		"difficulty": run.config.difficulty,
		"end": "",
		"platform": "mobile" if OS.has_feature("mobile") else "pc",
		"debug": false,
		"from": {},
		"built": "",
	}


## 刚打完的这一场记成一项：对手是第几个、双方的阵容（units）、结果、财富
static func _fight_of(run: AdventureRun) -> Dictionary:
	return {"foe": run.fight.foe, "enemy": units(run.foe_lineup(run.fight.foe)), "mine": units(run.player.lineup()),
		"result": run.fight.result, "fortune": run.fight.fortune}


static func _stats(state: RunState) -> Dictionary:
	return {"gold": state.gold, "level": state.level, "xp": state.xp, "life": state.life}


## current.json 是不是这一局的：种子、难度一样，还没结束，记到的最后一个回合就是现在这个回合
static func _continues(saved: Dictionary, run: AdventureRun) -> bool:
	if saved.is_empty() or saved.rounds.is_empty() or saved.header.end != "":
		return false
	return saved.header.seed == str(run.config.rng_seed) and saved.header.difficulty == run.config.difficulty \
		and int(saved.rounds[-1].turn) == run.player.turn


## 一份不是正在打的记录（构造出来的，RunBuild）写成记录目录里的正式文件，一写就标着"留着"（不算在 LIMIT 局里，
## 不会因为它删掉玩家的记录）；不动正在打的 current.json。返回文件路径（没有回合时是 ""）
static func store_kept(record: Dictionary) -> String:
	return _store(record, true)


## 写成正式文件（<结束的时间>-<结果>.json.gz，同一分钟已经有记录时加 -2、-3……），删掉 current.json，留最近 LIMIT 局；
## keep 为真时（store_kept）文件名直接带 -keep，不删 current.json、不清理。没有回合的不写
static func _store(record: Dictionary, keep := false) -> String:
	if not keep and FileAccess.file_exists(current_path()):
		DirAccess.remove_absolute(current_path())
	if record.rounds.is_empty():
		return ""
	var stamp: String = record.header.ended.replace("-", "").replace(":", "").replace("T", "-").left(13)
	# 同一分钟已经有记录（不管结果）：接着数第几局，排序时在它们后面
	var n := 0
	for name in files():
		if name.left(13) == stamp:
			n = maxi(n, _order(name)[1])
	var base := dir.path_join("%s-%s" % [stamp, record.header.end])
	var path := (base if n == 0 else "%s-%d" % [base, n + 1]) + (KEEP if keep else "") + SUFFIX
	JsonIO.write(path, JSON.stringify(record).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	last_path = path
	if not keep:
		prune()
	return path


## 比较用：经过一次 JSON（整数、小数一样看待），键排好序
static func _norm(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(value)), "", true)


## 一个文件的文字（.gz 的先解压）；没有是 ""
static func _text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var bytes := FileAccess.get_file_as_bytes(path)
	if path.ends_with(".gz"):
		bytes = bytes.decompress_dynamic(MAX_SIZE, FileAccess.COMPRESSION_GZIP)
	return bytes.get_string_from_utf8()


## 从 JSON 的文字读一个任何格式的记录（有文件头和回合就算），整数变回整数；不是记录是 {}
static func _parse_any(text: String) -> Dictionary:
	var parsed = JsonIO.parse(text)
	if not (parsed is Dictionary and parsed.get("header") is Dictionary and parsed.get("rounds") is Array):
		return {}
	return JsonIO.ints(parsed)


## 本地时间，如 2026-12-10T21:35:02
static func _now() -> String:
	return Time.get_datetime_string_from_system()
