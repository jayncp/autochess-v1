class_name AdventureRun
extends RefCounted
## 冒险模式（单人）的一局（规则见 docs/design/adventure.md）：玩家的 RunState 加上一局的流程：
## 进入回合时抽两个对手（一弱一强，按强度分从对手库里抽，按难度定下玩家看得到多少（看法 view）；上一回合办了精英的只有一个精英，
## 最后一个回合只有一个首领）和这一回合的卡包（两个对手带同一个），
## 天赋的回合摆出天赋，事件的回合摆出两个事件；
## 选定一个对手，开战，结算（这个对手、这个结果给什么只问 payout），下一回合；
## 生命、出局、通关；存档点和"重来"。纯逻辑，不依赖场景。多人以后是另一个流程，共用 RunState。
## 钻石（局外货币）：每次结算记下这一局挣到的（diamonds，跟着存档点走：重来、退出重进都不会多算），一局结束（出局、通关、止步）时
## 一次加进进度存档（SaveData）；没打完就放弃的不给。
## 从对局记录接出来的一局（from 不空）不给局外的奖励：不加钻石、不记战绩（开了几局、最远的回合、通关），不算第一次通关。
## 开局时抽这一局三次天赋的品质（设定里的 talent_order）；对手的强度分按拿到的天赋补偿（talent_shift，现在补偿的比例是 0）。
##
## 操作和 RunState 一样：先检查（can_*），不能做什么都不改、返回带原因的 Outcome；能做就改状态，Outcome 带"发生了什么"。
## 备战那一半（买卖、摆阵、开卡包……）直接调 player 的操作。
##
## 存档点：进入回合、选定天赋、选定事件和事件办完或放弃（玩家的操作里做成之后存一次的 SAVE_OPS，is_save_point）、选定对手。
## 每个存档点把全部状态记进 snapshot，persist 为真时写进 RunSave。选定天赋、事件的存档点在选定对手之前（有天赋、事件没处理完时
## 不能选对手），选定对手之后只有它自己。事件办到一半（办了一步、还没办完）时不存（is_save_point）。
## 平了、输了有两种重来：retry 读回 snapshot（选定对手那一刻，"重来这回合"）；rewind 读回开战那一刻（before_fight，"调整阵容"，
## 只想调一下站位时用），它只在内存里、不算存档点。两种都连随机数一起退回，之后同样的操作得到同样的结果，可以交替用。
## 重来的次数：一个回合两种一共能用 retry_limit 次（难度的 retries，简单不限），各算一次，进入新的回合清零（retries_used）。
## 最后一个回合平了、输了，生命大于 1 时另有"再战"（rematch）：读回选定对手那一刻（同 retry），扣 1 点生命、给没赢的补偿，重来的次数回满，存档。
## 读回之后不跟着退回去的（用掉的次数、再战扣的生命和给的金币）都由 _reload 补上、写进 snapshot（要写文件就写），退出重进也退不回去。
## 退出重进读的是存档文件，和 retry 一样。开战不存档：战斗中途退出等于 retry，不算用掉一次（PROCESS.md 留着的问题）。
##
## 对局记录（RunRecord）：start、resume 开一份记录接在 on_op 上；流程的操作（FLOW_OPS）和玩家的备战操作（RunState.on_op 转过来）
## 做成之后都调 on_op。没有记录时（测试、机器人的统计）on_op 是空的，什么都不多做。
##
## 调试：赢、输这一回合（debug_win、debug_lose）是两个流程的操作：没选对手先选弱的（精英、首领的回合是它），
## 不开战，直接把结果记成赢或输，走平常的结算（settle 的里面那一半）；财富的金币是 0。代打的标记（debug_bot）自己不做事，
## 之后机器人做的每一步照常记。三个都记进对局记录（文件头记 debug），重演照样对得上。
##
## 原因（Outcome.reason）：
## - over：这一局已经结束
## - picked：已经选定对手，不能改
## - pending_talent：有天赋没选（不能选对手、不能开战）
## - pending_event：有事件没处理完（同上）
## - pending_cards：有待选的牌没选完（同上）。几样都有时按天赋、事件、牌的先后给（RunState.waiting）
## - invalid：没有这个对手；代打到的回合不在后面
## - no_pick：还没选对手
## - no_units：场上一个角色都没有
## - fought：已经打完这一场，等结算
## - not_fought：还没开战
## - won：赢了不能重来
## - no_retries：这一回合重来的次数用完了（retry_limit）
## - not_final：不是最后一个回合（再战只在最后一个回合）
## - low_life：只剩 1 点生命（不能再战）
##
## 发生了什么（除了 RunState 的那些）：
## - foes {foes}：这个回合的两个对手（foes 的格式见下）
## - pick {foe}：选定第 foe 个对手
## - battle {foe, result, fortune}：打完一场（结果、财富的金币；金币到结算时才给）
## - retry：读回选定对手那一刻
## - rewind：读回开战那一刻
## - rematch：再战（读回选定对手那一刻，之后是 life：扣 1 点生命，gold：没赢的补偿）
## - end {end}：这一局结束，out 出局、clear 通关、stop 止步（最后一回合没打赢，选了结束）
## - debug_result {result}：调试的赢、输这一回合（不开战），之后同结算
## - debug_bot {turn}：代打的标记（打到第 turn 回合的开始）

## BattleSim 的胜者 -> 玩家的结果：对手是第 1 方（战斗页面的上面一排）、玩家是第 2 方，和闯关、科研模式一样，界面直接回放这一份
const RESULTS := {2: "win", 1: "loss", 3: "draw"}
## 最后几个回合是收尾（docs/design/adventure.md 第 1 节：第 16–20 回合）：界面上牌子和回合进度那一段变暗红
const FINALE_ROUNDS := 5
## 难度的 harder（对手的强度分整体加多少）从第几回合起算
const HARDER_FROM := 4
## 抽对手：先取目标分上下这么多以内的，没出现过的不到 FEW_FOES 套就把范围翻倍
const FOE_WIDTH := 0.15
const FEW_FOES := 6
## 对手的信息的看法（docs/design/adventure.md 第 8 节）：all 全部、half 前一半（后面的是未知的牌）、equip 装备未知、order 顺序未知。
## 难度的 mask 是这几种里的一种或几种，每个对手从里面随机一种
const VIEWS := ["all", "half", "equip", "order"]
## 流程的操作（方法名）：做成之后调 on_op
const FLOW_OPS := ["pick_opponent", "battle", "retry", "rewind", "rematch", "settle", "debug_win", "debug_lose", "debug_bot"]
## 玩家的操作（RunState.PLAYER_OPS）里做成之后存一次档的（条件见 is_save_point）：选定天赋、选定事件、事件办一步
## （办完了才存）、放弃或停下事件。对局记录按 is_save_point 写 current.json、记下哪一步是存档点（RunRecord.effective 算读档退回到哪）
const SAVE_OPS := ["choose_talent", "choose_event", "event_step", "skip_event"]

## 正在进行的这一局，场景之间共用；没有为 null
static var current: AdventureRun

var config: RunConfig
var player: RunState
## 这个回合的两个对手：[弱的, 强的]，每个 {code: 阵容码（英文 id）, rating: 强度分, kind: 哪一类（meta 均衡的、built 凑出来的）,
## tier: 哪一种（foe_kind：weak、strong、elite、boss）, pack: 这一回合的卡包（两个对手是同一个；给不给看 payout）, gold: 强的赢了另给的金币（别的是 0）,
## view: 玩家看得到多少（VIEWS）}，顺序未知的另有 order（打乱的顺序：第 k 个位置摆阵容里的第 order[k] 个）；
## 精英的回合只有一个 [精英]，pack 是 ""，elite 是办了的那个事件的 id（赢了给它的 reward）；最后一个回合只有一个 [首领]，pack 是 ""
var foes: Array = []
## 选定了第几个对手，没选是 -1
var picked := -1
## 每个结算了的回合的结果：win、draw、loss（重来的那几次不记）
var results: Array = []
## 这一局出现过的对手的阵容码（不再抽到）
var used: Array = []
## 对手和卡包的抽取用自己的随机数，不占牌库和玩家的
var rng := RandomNumberGenerator.new()
## 事件的抽取也用自己的随机数，不占对手的
var event_rng := RandomNumberGenerator.new()
## 这一局结束了没有：""、out、clear、stop
var end := ""
## 这一局挣到的钻石：progress 进度（活着过了给钻石的回合）、strong 打赢强对手和精英、clear 通关（docs/design/adventure.md 第 11.1 节）
var diamonds := {"progress": 0, "strong": 0, "clear": 0}
## 打完还没结算的这一场：{foe, result, fortune, sim}，sim 是 BattleSim.simulate 的结果（界面拿去回放）；没有是 {}。不存
var fight := {}
## 从对局记录接出来的一局：{file: 原记录的文件名, turn: 第几回合}（同对局记录文件头的 from）；不是是 {}。
## 跟着存档走（to_dict 里不空时才有），接出来的一局不给局外的奖励
var from := {}
## 存档点要不要写存档文件（RunSave）
var persist := false
## 最近一个存档点的全部状态（to_dict）：退出重进读的那份；能重来时（选定对手之后）就是选定对手那一刻，"重来这回合"读它
var snapshot := {}
## 开战那一刻的全部状态（to_dict），"调整阵容"读它；只在内存里（不写存档文件），没开战、结算了、读回选定对手那一刻之后是 {}
var before_fight := {}
## 这个回合重来了几次（调整阵容、重来这回合各算一次），进入新的回合清零、再战回满；跟着存档走
var retries_used := 0
## 每个做成了的操作调用一次：on_op.call(操作名, 参数, 发生了什么)，流程的和玩家的（RunState.on_op）都在这里。不存档
var on_op := Callable()


func _init(run_config: RunConfig) -> void:
	config = run_config
	if config.talent_order.is_empty() and config.adventure.get("talent_orders"):
		var orders: Array = config.adventure.talent_orders
		var pick := RandomNumberGenerator.new()
		pick.seed = hash([config.rng_seed, "talent_order"])
		config.talent_order = orders[pick.randi_range(0, orders.size() - 1)].duplicate()
	player = RunState.new(config)
	player.on_op = _forward
	player.max_life = int(config.adventure.life)
	player.life = player.max_life
	rng.seed = hash([config.rng_seed, "foes"])
	event_rng.seed = hash([config.rng_seed, "events"])


## 开一局并进入第 1 回合，放进 current；save 为真时每个存档点写存档文件，开一份对局记录（没打完的上一局记成放弃），
## 这一档难度的战绩记一局（SaveData）
static func start(seed_value := randi(), difficulty_name := "easy", save := true) -> AdventureRun:
	if save:
		RunRecord.abandon()
		SaveData.note_run_start(difficulty_name, 1)
	var run := AdventureRun.new(RunConfig.for_adventure(seed_value, difficulty_name))
	run.persist = save
	run.begin()
	if save:
		RunRecord.begin(run)
	current = run
	return run


## 从对局记录的一个回合开始的那一刻接着打：读这个回合的 start（file 是记录的文件名），记下 from（原记录的文件名和第几回合；
## 从接出来的局的记录再接，读出来的旧的 from 换成这一份），写存档，开一份新的对局记录（文件头的 from 同它，debug 一律是真），放进 current；
## 正在打的那一局记成放弃。接出来的一局不给局外的奖励（不记战绩、不给钻石）。
## redo 为真时（"接着打"）再把这个回合的操作（RunRecord.redo_ops：开战、重来、再战、读档都在里面，只去掉最后那一笔开战）
## 照原样重做一遍，回到记录停下的那一刻：用掉的重来次数、再战扣的生命和给的金币都是重做出来的，一步一步记进新的记录
## （读档那一笔同读档：读回最近的存档点，resume）。能不能接先用 RunRecord.can_continue 查，重做得下去先用 RunRecord.redoable 查
static func start_from(record: Dictionary, round: Dictionary, file: String, redo := false) -> AdventureRun:
	RunRecord.abandon()
	RunSave.clear()
	var config := RunConfig.for_saved(record.header)
	var run := AdventureRun.from_dict(round.start.duplicate(true), config)
	run.from = {"file": file, "turn": int(round.turn)}
	run.persist = true
	run._save()
	RunRecord.begin(run, true, {"from": run.from.duplicate(), "debug": true})
	current = run
	if redo:
		for entry in RunRecord.redo_ops(round):
			if entry.op == "resume":
				run = resume()
			else:
				RunRecord.apply_op(run, entry.op, entry.args)
	return run


## 继续存着的一局（读存档文件，能不能继续先用 RunSave.check 查），放进 current；对局记录接着记
static func resume() -> AdventureRun:
	var run := RunSave.load_run()
	if run:
		RunRecord.resume(run)
	current = run
	return run


## 进入第 1 回合
func begin() -> RunState.Outcome:
	return _start_round()


# ---- 查询 ----

## 一共几个回合
func rounds() -> int:
	return config.adventure.rounds.size()


## 这个回合在回合表里的那一项：{weak, strong, gold, pack, talent, event}；event 是 {count: 摆出几个事件, elite_plus: 精英比下一回合的强对手高多少}，
## 没有事件是 {}
func round_info() -> Dictionary:
	return config.adventure.rounds[player.turn - 1]


## 是不是最后一个回合（必须打赢才算通关）
func final_round() -> bool:
	return player.turn >= rounds()


## 第 r 个回合有什么（界面的回合标记）：final（最后一个回合：首领）、elite（打精英：这一回合是，或者这一回合办了精英、下一回合打）、
## talent（选天赋）、event（事件）、""（普通的回合）
func round_mark(r: int) -> String:
	if r < rounds() and r == elite_round():
		return "elite"
	return mark_in(config.adventure, r)


## 打精英的回合：这一回合是精英就是这一回合；这一回合办了精英是下一回合；都不是是 0
func elite_round() -> int:
	if elite_event() != "":
		return player.turn
	return player.turn + 1 if _elite_in(player.turn) != "" else 0


## 同 round_mark，按一个难度的规则（RunConfig.load_adventure；对局记录的页面用）
static func mark_in(rules: Dictionary, r: int) -> String:
	if r == rules.rounds.size():
		return "final"
	var info: Dictionary = rules.rounds[r - 1]
	if info.talent:
		return "talent"
	return "event" if info.get("event", {}) else ""


## 第 r 个回合是不是收尾（最后 FINALE_ROUNDS 个回合）
func is_finale(r: int) -> bool:
	return finale_in(config.adventure, r)


## 同 is_finale，按一个难度的规则
static func finale_in(rules: Dictionary, r: int) -> bool:
	return r > rules.rounds.size() - FINALE_ROUNDS


## 有天赋的回合（回合表里 talent 为真的，从 1 数）
func talent_rounds() -> Array:
	var found := []
	for r in rounds():
		if config.adventure.rounds[r].talent:
			found.append(r + 1)
	return found


## 天赋的座（第几次天赋一个座，同 talent_rounds 的顺序）：那一次自己选的天赋的 id，还没选的是空的；额外的天赋不占座
func talent_seats() -> Array:
	var seats := []
	seats.resize(talent_rounds().size())
	seats.fill("")
	for entry in player.talents:
		var stage := int(entry.stage)
		if RunState.picked_talent(entry) and stage >= 1 and stage <= seats.size():
			seats[stage - 1] = entry.id
	return seats


## 额外的天赋（不占座的：别的天赋给的、事件给的、调试控制台拿的），按拿到的先后：{id, source（来源 {kind, id}）}
func extra_talents() -> Array:
	return player.talents.filter(func(entry): return not RunState.picked_talent(entry)).map(func(entry):
		return {"id": entry.id, "source": entry.source})


## 生命的上限一开始是几（这个难度的生命）；现在的上限比它少的是被扣掉的（界面的裂开的灰心）
func life_cap() -> int:
	return int(config.adventure.life)


## 一个回合能重来几次（这个难度的 retries；调整阵容、重来这回合共用）：-1 是不限（回合表里写 null，简单）
func retry_limit() -> int:
	var limit = config.adventure.retries
	return -1 if limit == null else int(limit)


## 这个回合还能重来几次：-1 是不限
func retries_left() -> int:
	var limit := retry_limit()
	return -1 if limit < 0 else maxi(limit - retries_used, 0)


## 这个回合是第几次天赋（回合表里到这个回合为止有几个天赋的回合）；这个回合没有天赋也照数
func talent_stage() -> int:
	var count := 0
	for i in player.turn:
		if config.adventure.rounds[i].talent:
			count += 1
	return count


## 天赋的补偿（3.4）：拿到的天赋星数减去平均应有的（每次是几种品质顺序的平均），乘以补偿的比例（talent_comp），折成强度分。
## 抽对手时加在这个回合的目标分上；三次都拿完、品质没被改过时是 0。现在补偿的比例是 0（关掉）
func talent_shift() -> float:
	var orders: Array = config.adventure.get("talent_orders", [])
	if orders.is_empty():
		return 0.0
	var total := 0.0
	var count := 0
	for order in orders:
		for q in order:
			total += q
			count += 1
	return (player.talent_stars() - player.talent_picks() * total / count) * float(config.adventure.talent_comp)


## 第 i 个对手的阵容（BattleSim 的格式 [[角色, 装备], ...]）
func foe_lineup(i: int) -> Array:
	return lineup_of(foes[i].code)


## 阵容码（英文 id）读成 BattleSim 的格式，空的卡位去掉
static func lineup_of(code: String) -> Array:
	return LineupCode.read(code).slots.filter(func(u): return not u.is_empty())


func can_pick(i: int) -> String:
	if end:
		return "over"
	if picked >= 0:
		return "picked"
	var waiting := player.waiting()
	if waiting:
		return waiting
	return "" if i >= 0 and i < foes.size() else "invalid"


## 对手是哪一种：weak 弱、strong 强、elite 精英、boss 首领（界面、命令行都问它，不各自看对手的字段）
static func foe_kind(foe: Dictionary) -> String:
	return foe.tier


## 打完这个对手、结果是 result 时给什么、扣什么（docs/design/adventure.md 第 1 节）：payout_of 按这一局现在的样子问
## （玩家的生命、这一回合精英的奖励）。结算（_settle）、再战、调试的赢输、界面上预告的都问它。rematch 为真时是首领没打赢、选了再战
func payout(foe: Dictionary, result: String, rematch := false) -> Dictionary:
	return payout_of(config.adventure, foe, result, player.life, elite_reward(), rematch)


## 结算的规则：单人冒险的，数在这一档的规则 rules 里（没赢的补偿 loss_gold；这一回合的卡包、强对手的金币在对手上）；
## 多人以后是另一套，不走这里。life 是结算之前的生命，reward 是精英赢了给的（几条一次性的效果，不是精英的不用）。
## 返回 {pack: 给的卡包（"" 没有）, gold: 另给的金币, reward: 精英的奖励, life: 扣几点生命, comp: 扣生命时给的金币,
## end: 这一局怎么结束（"" 接着打、clear 通关、stop 止步、out 出局）}：
## - 赢了：弱的给卡包，强的给卡包和金币，精英给精英的奖励，首领是通关；
## - 没赢（输了、平了一样）：扣 1 点生命、给 loss_gold，弱的照给卡包；只剩 1 点生命时是出局（别的不给）；
##   首领没赢是止步（不扣生命），选了再战是扣 1 点、给 loss_gold
static func payout_of(rules: Dictionary, foe: Dictionary, result: String, life: int, reward: Array, rematch := false) -> Dictionary:
	var pay := {"pack": "", "gold": 0, "reward": [], "life": 0, "comp": 0, "end": ""}
	var kind := foe_kind(foe)
	if result == "win":
		match kind:
			"boss":
				pay.end = "clear"
			"elite":
				pay.reward = reward
			_:
				pay.pack = foe.pack
				pay.gold = int(foe.gold)
		return pay
	if kind == "boss" and not rematch:
		pay.end = "stop"
		return pay
	pay.life = 1
	if life <= pay.life:
		pay.end = "out"
		return pay
	pay.comp = int(rules.loss_gold)
	if kind == "weak":
		pay.pack = foe.pack
	return pay


func can_battle() -> String:
	if end:
		return "over"
	if fight:
		return "fought"
	if picked < 0:
		return "no_pick"
	var waiting := player.waiting()
	if waiting:
		return waiting
	return "" if player.lineup() else "no_units"


## 平了、输了，这一回合还有次数时可以重来（两种都是）；赢了不行
func can_retry() -> String:
	if not fight:
		return "not_fought"
	if fight.result == "win":
		return "won"
	return "" if retries_left() != 0 else "no_retries"


## 再战：最后一个回合平了、输了，生命大于 1 时（不看重来的次数）
func can_rematch() -> String:
	if not fight:
		return "not_fought"
	if fight.result == "win":
		return "won"
	if not final_round():
		return "not_final"
	return "" if player.life > 1 else "low_life"


func can_settle() -> String:
	return "" if fight else "not_fought"


## 调试的赢、输这一回合能不能用：同选对手、开战（这一局结束了、打完了等结算、有天赋、事件、待选的牌没处理完时不能）；不用场上有角色
func can_debug_result() -> String:
	if end:
		return "over"
	if fight:
		return "fought"
	return player.waiting()


## 一局的小结（结算页、入口的对话框）：难度、打到第几回合、每个回合的结果、赢了几场、生命（和一开始的上限）、
## 拿到的天赋（id，含额外的）、有天赋的回合和天赋的座（talent_seats）、额外的天赋（id，按先后）、最后的阵容（BattleSim 的格式）、怎么结束的、
## 挣到的钻石（diamonds 的三项）
func summary() -> Dictionary:
	return {
		"difficulty": config.difficulty,
		"turn": player.turn,
		"rounds": rounds(),
		"results": results.duplicate(),
		"wins": results.count("win"),
		"life": player.life,
		"max_life": player.max_life,
		"life_cap": life_cap(),
		"talents": player.talents.map(func(entry): return entry.id),
		"talent_rounds": talent_rounds(),
		"seats": talent_seats(),
		"extras": extra_talents().map(func(entry): return entry.id),
		"lineup": player.lineup(),
		"end": end,
		"diamonds": diamonds.duplicate(),
		"from": from.duplicate(),
	}


## 这一局挣到的钻石一共几个
func diamond_total() -> int:
	return diamonds.values().reduce(func(a, b): return a + b, 0)


# ---- 操作 ----

## 选定第 i 个对手，不能改。存档
func pick_opponent(i: int) -> RunState.Outcome:
	var why := can_pick(i)
	if why:
		return RunState.Outcome.new(why)
	picked = i
	_save()
	return _done("pick_opponent", [i], [{"type": "pick", "foe": i}])


## 开战：用 BattleSim 算出结果和事件日志（fight.sim，界面拿去回放；对手是第 1 方）。不存档
func battle() -> RunState.Outcome:
	var why := can_battle()
	if why:
		return RunState.Outcome.new(why)
	before_fight = to_dict()
	var sim := BattleSim.simulate(foe_lineup(picked), player.lineup())
	var result: String = RESULTS[sim.winner]
	fight = {"foe": picked, "result": result, "fortune": int(sim.wealth[1]), "sim": sim}
	return _done("battle", [], [{"type": "battle", "foe": picked, "result": result, "fortune": fight.fortune}])


## 重来这回合（平了、输了）：读回选定对手那一刻，之后的操作、随机数都退回去；用掉一次。player 换成读回来的新对象，界面要重新取
func retry() -> RunState.Outcome:
	var why := can_retry()
	if why:
		return RunState.Outcome.new(why)
	_reload(true, retries_used + 1)
	return _done("retry", [], [{"type": "retry"}])


## 调整阵容（平了、输了）：读回开战那一刻（阵容、手牌、金币、商店、随机数都和开战时一样），存档点只记上用掉的次数；用掉一次。
## player 换成读回来的新对象，界面要重新取
func rewind() -> RunState.Outcome:
	var why := can_retry()
	if why:
		return RunState.Outcome.new(why)
	_reload(false, retries_used + 1)
	return _done("rewind", [], [{"type": "rewind"}])


## 再战（最后一个回合平了、输了）：读回选定对手那一刻（同 retry），扣生命、给补偿（payout 的再战），这一回合重来的次数回满；
## 这一刻存档（生命、金币、次数跟着存，重来、退出重进都退不回去）。player 换成读回来的新对象，界面要重新取
func rematch() -> RunState.Outcome:
	var why := can_rematch()
	if why:
		return RunState.Outcome.new(why)
	var events: Array = [{"type": "rematch"}]
	events.append_array(_reload(true, 0, payout(foes[picked], fight.result, true)))
	return _done("rematch", [], events)


## 结算（赢了，或者平了、输了选"继续"）：给什么、扣什么问 payout，先后是：财富的金币 → 战斗结束时的天赋 → 扣生命和补偿的金币
## （RunState.after_battle）→ 卡包、强对手的金币（和事件的金币一样走 RunEffects 的 gold）、精英的奖励 → 进入下一回合（存档）；
## 记下挣到的钻石（_earn_diamonds）。出局、通关（这一档难度的战绩记一次通关）、止步：这一局结束，删掉存档文件，挣到的钻石加进进度存档
func settle() -> RunState.Outcome:
	var why := can_settle()
	if why:
		return RunState.Outcome.new(why)
	return _done("settle", [], _settle())


## 调试：赢这一回合（不开战，走平常的结算）
func debug_win() -> RunState.Outcome:
	return _debug_result("debug_win", "win")


## 调试：输这一回合（不开战，走平常的结算：同没赢，最后一个回合是止步）
func debug_lose() -> RunState.Outcome:
	return _debug_result("debug_lose", "loss")


## 赢、输这一回合：没选对手先选弱的（选对手是一步自己记的操作；精英、首领的回合只有它，也是第 0 个），把结果记成 result、财富 0，结算
func _debug_result(op: String, result: String) -> RunState.Outcome:
	var why := can_debug_result()
	if why:
		return RunState.Outcome.new(why)
	var events := []
	if picked < 0:
		events.append_array(pick_opponent(0).events)
	fight = {"foe": picked, "result": result, "fortune": 0, "sim": {}}
	events.append({"type": "debug_result", "result": result})
	events.append_array(_settle())
	return _done(op, [], events)


## 调试：代打的标记（RunBot.take_over 先记这一笔，之后机器人做的每一步照常记）：自己不做事，只是记进对局记录（文件头记 debug）；
## turn 是打到第几回合的开始，要在这个回合后面
func debug_bot(turn: int) -> RunState.Outcome:
	if end:
		return RunState.Outcome.new("over")
	if turn <= player.turn:
		return RunState.Outcome.new("invalid")
	return _done("debug_bot", [turn], [{"type": "debug_bot", "turn": turn}])


## 结算的里面（settle、调试的赢输共用）：返回发生了什么
func _settle() -> Array:
	var result: String = fight.result
	var foe: Dictionary = foes[picked]
	var pay := payout(foe, result)
	var events := player.after_battle(result, fight.fortune, pay.life, pay.comp).events
	results.append(result)
	end = pay.end
	_earn_diamonds(result)
	fight = {}
	before_fight = {}
	if end:
		events.append({"type": "end", "end": end})
		if persist:
			RunSave.clear()
		if persist and from.is_empty():
			if end == "clear":
				SaveData.note_clear(config.difficulty)
			SaveData.add_diamonds(diamond_total())
		return events
	if pay.reward:
		events.append_array(player.run_effects(pay.reward, foe.elite).events)
	if pay.pack != "":
		events.append_array(player.gain(pay.pack).events)
	if pay.gold > 0:
		events.append_array(player.run_effects([{"do": "gold", "amount": pay.gold}], "").events)
	events.append_array(_start_round().events)
	return events


## 这一场结算时挣到的钻石（回合表的 diamonds；这一局结没结束已经定了）：活着进到下一回合给这个回合的进度（赢、平、输了没出局都算）；
## 赢了精英给精英的，赢了强对手、首领给强对手的；通关给这一档通关的
func _earn_diamonds(result: String) -> void:
	var rules: Dictionary = config.adventure.diamonds
	var kind := foe_kind(foes[picked])
	if end == "":
		diamonds.progress += int(rules.progress.get(str(player.turn), 0))
	if result == "win" and kind == "elite":
		diamonds.strong += int(rules.elite)
	elif result == "win" and kind in ["strong", "boss"]:
		diamonds.strong += int(rules.strong)
	if end == "clear":
		diamonds.clear = int(rules.clear)


# ---- 存和读 ----

## 全部状态，可以直接写成 JSON
func to_dict() -> Dictionary:
	var data := {
		"seed": str(config.rng_seed),
		"difficulty": config.difficulty,
		"player": RunStateCodec.to_dict(player),
		"foes": foes.duplicate(true),
		"picked": picked,
		"results": results.duplicate(),
		"used": used.duplicate(),
		"rng": JsonIO.save_rng(rng),
		"event_rng": JsonIO.save_rng(event_rng),
		"diamonds": diamonds.duplicate(),
		"retries_used": retries_used,
	}
	# 只有从对局记录接出来的一局有 from：别的局的存档、对局记录里回合开始时的状态和原来一样
	if from:
		data.from = from.duplicate()
	return data


## 存档（to_dict 的结果）里认不得的：难度、对手的阵容里的卡、对手的卡包，加上玩家的（RunStateCodec.unknown）。有就不能接着打
static func unknown(data: Dictionary) -> Array:
	if not RunConfig.has_difficulty(data.difficulty):
		return [data.difficulty]
	var found := RunStateCodec.unknown(data.player, TalentDB.solo(), EventDB.all())
	for foe in data.foes:
		if not LineupCode.read(foe.code).problems.is_empty():
			found.append(foe.code)
		if foe.pack != "" and not ItemDB.has(foe.pack):
			found.append(foe.pack)
		if foe_kind(foe) == "elite" and not EventDB.has(foe.elite):
			found.append(foe.elite)
	return found


## 从 to_dict 的结果恢复（经过 JSON 的也行）；设定另给（RunSave 按种子和难度现读）。读回来的就是最近的存档点
static func from_dict(data: Dictionary, run_config: RunConfig) -> AdventureRun:
	var run := AdventureRun.new(run_config)
	run._restore(data)
	run.snapshot = data.duplicate(true)
	return run


# ---- 内部 ----

## 进入下一回合：重来的次数清零，玩家进入回合（发钱、利息、商店），天赋的回合摆出天赋，事件的回合摆出事件，抽两个对手和各自的卡包
## （最后一个回合是首领，办了精英的下一回合是精英，都只有一个）。
## 存档，这一档难度最远的回合跟着更新
func _start_round() -> RunState.Outcome:
	retries_used = 0
	var events := player.start_round().events
	if round_info().talent:
		events.append_array(player.offer_talents(talent_stage()).events)
	if round_info().get("event", {}):
		var ids := _draw_events(int(round_info().event.count))
		if ids:
			events.append_array(player.offer_events(ids).events)
	if final_round():
		foes = _draw_boss()
	elif elite_event() != "":
		foes = _draw_elite()
	else:
		foes = _draw_foes()
	picked = -1
	events.append({"type": "foes", "foes": foes.duplicate(true)})
	_save()
	if persist and from.is_empty():
		SaveData.note_turn(config.difficulty, player.turn)
	return RunState.Outcome.new("", events)


## 抽两个对手（3.4）：弱的、强的各按这一回合的目标分（_target）抽一套（_draw_foe），再抽这一回合的卡包（两个对手带同一个），
## 强的另带赢了给的金币，再各自定下看法（_set_view）。
## 出现过的阵容不再抽到。这个回合的天赋在抽完对手之后才选，所以它的补偿从下一个回合起算
func _draw_foes() -> Array:
	var info := round_info()
	var weak := _draw_foe(_target(float(info.weak)), _kind_for("weak"))
	var strong := _draw_foe(_target(float(info.strong)), _kind_for("strong"))
	var pack := RunConfig.draw_pack([info.pack], config.adventure.pack_groups, rng)
	weak.merge({"tier": "weak", "pack": pack, "gold": 0})
	strong.merge({"tier": "strong", "pack": pack, "gold": int(info.gold)})
	_set_view(weak)
	_set_view(strong)
	used.append_array([weak.code, strong.code])
	return [weak, strong]


## 定下玩家看这个对手看得到多少：难度的 mask 里随机一种（只有一种时不用随机数）；顺序未知的另记打乱的顺序 order。
## 写进对手的字典，进存档和对局记录，重来不变
func _set_view(foe: Dictionary) -> void:
	var mask: Array = config.adventure.mask
	foe["view"] = mask[0] if mask.size() == 1 else mask[rng.randi_range(0, mask.size() - 1)]
	if foe.view != "order":
		return
	var order := range(lineup_of(foe.code).size())
	for k in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var other: int = order[j]
		order[j] = order[k]
		order[k] = other
	foe["order"] = order


## 这一回合的目标强度分：回合表的数 base，第 HARDER_FROM 回合起加上难度的 harder，加上天赋的补偿，再经过改数的条目
func _target(base: float) -> float:
	var harder := float(config.adventure.harder) if player.turn >= HARDER_FROM else 0.0
	return player.amount("opponent_rating", base + harder + talent_shift())


## 弱（weak）或强（strong）对手从哪一类里抽：凑出来的占难度的 share
func _kind_for(pick: String) -> String:
	return "built" if rng.randf() < float(config.adventure.share[pick]) else "meta"


## 从 kind 这一类（空的就用另一类）里抽一套：取目标分 target 上下 FOE_WIDTH 以内没出现过的，不到 FEW_FOES 套就把范围翻倍，
## 随机取一套。整类都出现过时不管出现过没有。返回对手库里那一项的副本 {code, rating, kind}
func _draw_foe(target: float, kind: String) -> Dictionary:
	var list: Array = config.opponents[kind]
	if list.is_empty():
		list = config.opponents[RunConfig.OPPONENT_KINDS[1 - RunConfig.OPPONENT_KINDS.find(kind)]]
	var width := FOE_WIDTH
	var found := []
	while true:
		var low := list.bsearch_custom(target - width, _rating_below)
		var high := list.bsearch_custom(target + width, _rating_below, false)
		found = list.slice(low, high).filter(func(o): return not o.code in used)
		if found.size() >= FEW_FOES or low == 0 and high == list.size():
			break
		width *= 2
	if found.is_empty():
		found = list
	return found[rng.randi_range(0, found.size() - 1)].duplicate()


## 二分时比强度分：两边可能是对手库的一项，也可能是要找的分
static func _rating_below(a: Variant, b: Variant) -> bool:
	return (a.rating if a is Dictionary else a) < (b.rating if b is Dictionary else b)


## 这个回合是不是精英（docs/design/adventure.md 第 7 节）：上一回合办了精英（事件的定义里 elite 为真）就是，给那个事件的 id；不是是 ""
func elite_event() -> String:
	return _elite_in(player.turn - 1)


## 这一回合的精英赢了给的（事件的 reward，按这一回合取）；这一回合不是精英是 []
func elite_reward() -> Array:
	var elite := elite_event()
	return EventDB.at_turn(config.events[elite].reward, player.turn) if elite != "" else []


## 第 turn 回合办了的精英事件的 id，没有是 ""
func _elite_in(turn: int) -> String:
	for entry in player.event_log:
		if entry.turn == turn and entry.end == "done" and config.events.get(entry.event, {}).get("elite", false):
			return entry.event
	return ""


## 精英：只有一个对手，目标分是这一回合强对手的目标分加上办精英的那个回合在回合表里写的 elite_plus，只从均衡的里抽，
## 没出现过的里抽一套，看法同普通的对手。赢了给事件的 reward，没有卡包
func _draw_elite() -> Array:
	var plus := float(config.adventure.rounds[player.turn - 2].event.get("elite_plus", 0.0))
	var foe := _draw_foe(_target(float(round_info().strong) + plus), "meta")
	foe.merge({"tier": "elite", "pack": "", "gold": 0, "elite": elite_event()})
	_set_view(foe)
	used.append(foe.code)
	return [foe]


## 首领（最后一个回合）：只有一个对手，照强对手抽（这一回合强对手的目标分，两类按强对手的比例），看法同普通的对手；
## 没有卡包和金币（打完这一局就结束了），赢了的钻石照强对手算
func _draw_boss() -> Array:
	var foe := _draw_foe(_target(float(round_info().strong)), _kind_for("strong"))
	foe.merge({"tier": "boss", "pack": "", "gold": 0})
	_set_view(foe)
	used.append(foe.code)
	return [foe]


## 抽 count 个不同的事件（docs/design/adventure.md 第 7 节）：办过的不出，要求的生命（min_life）不够的不出；按定义的顺序等概率抽，不够有几个出几个。
## 调试控制台指定了下一个事件（RunState.next_event）时先放它（办过的也行，生命不够的不放），用掉
func _draw_events(count: int) -> Array:
	var done := player.events_done()
	var fits := func(id: String) -> bool: return player.life >= int(config.events[id].get("min_life", 0))
	var left: Array = config.events.keys().filter(func(id): return not id in done and fits.call(id))
	var picked := []
	var forced := player.next_event
	player.next_event = ""
	if config.events.has(forced) and fits.call(forced):
		picked.append(forced)
		left.erase(forced)
	while picked.size() < count and left:
		picked.append(left.pop_at(event_rng.randi_range(0, left.size() - 1)))
	return picked


## 玩家的操作 op 刚做成，这一刻是不是存档点：在 SAVE_OPS 里，还没选定对手（那时的存档点是选定对手那一刻，"重来这回合"读它，
## 不能盖掉；现在选定对手之后也不会有天赋、事件要处理），事件没有办到一半（办了一步、还没办完）。对局记录按同一条记
func is_save_point(op: String) -> bool:
	return op in SAVE_OPS and picked < 0 and not player.event_in_progress()


## 存档点（进入回合、选定对手，玩家的操作里 is_save_point 的那几步）：记下全部状态，要写文件就写
func _save() -> void:
	snapshot = to_dict()
	if persist:
		RunSave.write(snapshot)


## 读回一个存档点之后，补上不跟着退回去的（重来这回合、调整阵容、再战都走这里）：这一回合用掉的重来次数 spent，
## 再战扣的生命和给的金币（pay：payout 的 life、comp，RunState.setback）。
## to_pick 为真时读回选定对手那一刻（snapshot）：之后存档点就是现在，存档；否则读回开战那一刻（before_fight，调整阵容），
## 存档点还是选定对手那一刻，只改上面用掉的次数。要写文件就写：退出重进也退不回去。player 换成读回来的新对象。返回发生了什么
func _reload(to_pick: bool, spent: int, pay := {}) -> Array:
	_restore((snapshot if to_pick else before_fight).duplicate(true))
	fight = {}
	retries_used = spent
	var events := player.setback(pay.get("life", 0), pay.get("comp", 0))
	if to_pick:
		before_fight = {}
		_save()
		return events
	snapshot.retries_used = spent
	if persist:
		RunSave.write(snapshot)
	return events


## 流程的一个操作做成了：告诉 on_op，返回 Outcome
func _done(op: String, args: Array, events: Array) -> RunState.Outcome:
	_forward(op, args, events)
	return RunState.Outcome.new("", events)


## 玩家的操作（RunState.on_op）和流程的都从这里交给 on_op；是存档点的（is_save_point）先存一次
func _forward(op: String, args: Array, events: Array) -> void:
	if is_save_point(op):
		_save()
	if on_op.is_valid():
		on_op.call(op, args, events)


func _restore(data: Dictionary) -> void:
	player = RunStateCodec.from_dict(data.player, config)
	player.on_op = _forward
	foes = JsonIO.ints(data.foes)
	for foe in foes:
		foe.rating = float(foe.rating)  # 强度分正好是整数时 JsonIO.ints 会把它变成整数
	picked = int(data.picked)
	results = data.results.duplicate()
	used = data.used.duplicate()
	JsonIO.load_rng(rng, data.rng)
	JsonIO.load_rng(event_rng, data.event_rng)
	diamonds = JsonIO.ints(data.diamonds)
	retries_used = int(data.retries_used)
	from = JsonIO.ints(data.get("from", {}))
