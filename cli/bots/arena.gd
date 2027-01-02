extends SceneTree
## 人机的竞技场（just bot-arena）：让几种人机同桌打完整的多人对局，每个座位每个回合记一行明细，写成 JSONL；统计和曲线另由
## tools/autochess_tools/bots/report.py 做（just bot-report）。分给几个进程同时跑（一半的核心），结果和一个进程跑的一样。
## 用法：just bot-arena <名字> <一桌> [局数，默认 64] [第一个种子，默认 1]
## 一桌写成"人机*几个,人机*几个"，如 base*8、base*4,human*4；人机见 _make。座位怎么分由种子定；
## 写成"人机|人机|…"（不带个数，可以多于一桌）是混桌：每个种子从里面抽 8 个不同的坐一桌，只打一局，扫参数用。
## 正好两种、各一半时同一个种子打两局，第二局两种对调座位：牌库、天赋、配对的运气抵消，比的就是人机（成对比较）。
##
## 每行：t 是回合的（一个座位一个回合，开战那一刻），或者是 end 的（一个座位一局）。字段见 _turn_row、_end_row。
## 另有审计：自己管时间的人机，一回合的账超过备战时间、最后几秒里还在动，都算出错；张数不对、没打完也是。有错退出码是 1

const Versus := preload("res://cli/versus_common.gd")
const PacedBot := preload("res://cli/bots/paced_bot.gd")
const HalfBot := preload("res://cli/bots/half_bot.gd")
const Yardstick := preload("res://cli/bots/yardstick.gd")
const BattleLength := preload("res://scenes/battle/battle_length.gd")
const DIR := "res://tools/bots/runs"
## 混桌一桌几个
const SEATS := 8
## 每几个种子量一个的强度分（量一局要两秒，比打一局还久；曲线看的是平均，够用）
const RATE_EVERY := 4

var _stick := Yardstick.new()
var _bad := []
## 量不量强度分：混桌不量，环境变量 ARENA_RATE=0 也不量（扫参数时快一倍）
var _rates := true
## 环境变量 ARENA_TRACE=1：每行多记看到过的牌、拿到的牌、每次刷新在等哪张（_trace），查钱花在哪、差在哪用
var _tracing := OS.get_environment("ARENA_TRACE") == "1"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("用法：just bot-arena <名字> <一桌，如 base*8> [局数] [第一个种子]")
		quit(1)
		return
	var table := _table(args[1])
	if table.is_empty():
		quit(1)
		return
	if args.size() == 5:  # 分出来的一段：输出、一桌、局数、第一个种子、标记
		_rates = not "|" in args[1] and OS.get_environment("ARENA_RATE") != "0"
		_play(args[0], table, int(args[2]), int(args[3]))
		quit(1 if _bad else 0)
		return
	var games := int(args[2]) if args.size() > 2 else 64
	quit(_split(args[0], args[1], games, int(args[3]) if args.size() > 3 else 1))


## 一种人机：base 是冻结的 RunBot，手速照游戏里现在的（versus.json 的 pace，没做完的最后一次做完）；
## new 是新策略（VersusBot），new:save=10/burst=8 换几个参数（VersusBot.DEFAULTS，另有手速 slow）；sense、spend 只换一半（half_bot.gd）；
## v11 这样的是冻结的旧版（tools/bots/freeze.sh，只留上一版，更早的从提交里取），v11:mind 带性格；mind 是新策略、每个座位由种子抽一组性格，后面也能换参数；
## human 是同样的打法、真人的手速（BotClock），human:2 是再慢一倍。没有这个名字是 false，base 是 null（VersusRun 用 RunBot）
static func _make(name: String, run: VersusRun, seat: int) -> Variant:
	var parts := name.split(":")
	match parts[0]:
		"base":
			return null
		"human":
			return PacedBot.new(run, seat, float(parts[1]) if parts.size() > 1 else 1.0)
		"new":
			var changes: Variant = _changes(parts)
			return VersusBot.new(run, seat, changes, changes.get("slow", 1.0)) if changes is Dictionary else false
		"mind":  # 每个座位由种子抽一组性格
			var changes: Variant = _changes(parts)
			return VersusBot.new(run, seat, VersusBot.draw_traits(run.config.rng_seed, seat).merged(changes, true), changes.get("slow", 1.0)) \
				if changes is Dictionary else false
		"sense":  # 只有选牌、装备、站位是新的，花钱照 RunBot 的规矩
			return HalfBot.Sense.new(run, seat)
		"spend":  # 只有花钱是新的，选牌、装备、站位照 RunBot
			return HalfBot.Spend.new(run, seat)
	var past := "res://cli/bots/past/%s_bot.gd" % parts[0]
	if not ResourceLoader.exists(past):
		return false
	return load(past).new(run, seat, load(past).draw_traits(run.config.rng_seed, seat) if parts.size() > 1 and parts[1] == "mind" else {})


## 名字后面换的参数（save=10/burst=8）；有不认得的是 false
static func _changes(parts: PackedStringArray) -> Variant:
	var changes := {}
	for part in parts.slice(1):
		for pair in part.split("/"):
			var bits := pair.split("=")
			if bits.size() != 2 or not (VersusBot.DEFAULTS.has(bits[0]) or bits[0] == "slow"):
				return false
			changes[bits[0]] = str_to_var(bits[1])
	return changes


func _table(text: String) -> Array:
	var table := []
	if "|" in text:
		for name in text.split("|"):
			if _make(name, VersusRun.new(RunConfig.for_versus(1, 8), Versus.fake_seconds), 0) is bool:
				printerr("没有这种人机：%s" % name)
				return []
			table.append(name)
		if table.size() < SEATS:
			printerr("混桌至少要 %d 种" % SEATS)
			return []
		return table
	for part in text.split(","):
		var pair := part.split("*")
		if pair.size() != 2 or _make(pair[0], VersusRun.new(RunConfig.for_versus(1, 8), Versus.fake_seconds), 0) is bool:
			printerr("一桌写得不对：%s" % part)
			return []
		for k in int(pair[1]):
			table.append(pair[0])
	if not table.size() in RunConfig.load_versus().players:
		printerr("一桌是 %d 个，要是 %s" % [table.size(), RunConfig.load_versus().players])
		return []
	return table


func _split(name: String, table: String, games: int, first: int) -> int:
	var began := Time.get_ticks_msec()
	var folder := ProjectSettings.globalize_path(DIR)
	DirAccess.make_dir_recursive_absolute(folder)
	var target := folder.path_join(name + ".jsonl")
	var wanted := OS.get_environment("ARENA_PROCS")  # 集群上给
	var parts := clampi(int(wanted) if wanted else OS.get_processor_count() / 2, 1, games)
	var running := []
	for k in parts:
		var from := games * k / parts
		var path := "%s.part%d" % [target, k]
		running.append([OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://cli/bots/arena.gd", "--", path, table, str(games * (k + 1) / parts - from), str(first + from), "part"]), path])
	var out := FileAccess.open(target, FileAccess.WRITE)
	var failed := 0
	for part in running:
		while OS.is_process_running(part[0]):
			OS.delay_msec(50)
		if OS.get_process_exit_code(part[0]) != 0 or not FileAccess.file_exists(part[1]):
			failed += 1
		if FileAccess.file_exists(part[1]):
			out.store_string(FileAccess.get_file_as_string(part[1]))
			DirAccess.remove_absolute(part[1])
	out.close()
	print("%s：%s，种子 %d–%d，%.1f 秒%s" % [target, table, first, first + games - 1, (Time.get_ticks_msec() - began) / 1000.0,
		"，%d 段出错（上面有原因）" % failed if failed else ""])
	return 1 if failed else 0


func _play(path: String, table: Array, games: int, first: int) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	for seed_value in range(first, first + games):
		var order := table.duplicate()
		var draw := RandomNumberGenerator.new()
		draw.seed = hash([seed_value, "table"])
		for i in range(order.size() - 1, 0, -1):
			var j := draw.randi_range(0, i)
			var held: String = order[i]
			order[i] = order[j]
			order[j] = held
		order.resize(mini(order.size(), SEATS))
		var kinds := {}
		for name in order:
			kinds[name] = kinds.get(name, 0) + 1
		var names := kinds.keys()
		var paired: bool = names.size() == 2 and kinds[names[0]] == kinds[names[1]]
		for swap in (2 if paired else 1):
			for row in _game(seed_value, swap, order if swap == 0 else order.map(func(n): return names[1 - names.find(n)])):
				file.store_line(JSON.stringify(row))
	file.close()


## 打一局，返回全部的行
func _game(seed_value: int, swap: int, order: Array) -> Array:
	var run := VersusRun.new(RunConfig.for_versus(seed_value, order.size()), Versus.fake_seconds)
	var rows := []
	var bots := {}  # 座位 -> 这一回合的人机
	var notes := {}  # 座位 -> 这一回合记着的
	var key := {"seed": seed_value, "swap": swap}
	run.brain = func(r: VersusRun, seat: int) -> RefCounted:
		bots[seat] = _make(order[seat], r, seat)
		return bots[seat]
	var held := {}  # 座位 -> {id: 有几张}，trace 用
	run.on_op = func(seat: int, op: String, _args: Array, events: Array, auto: bool) -> void:
		if seat < 0 or op == "bid" or op == "auction_award":
			return
		var note: Dictionary = notes[seat]
		if _tracing:
			_trace(run.seats[seat].state, note, held, seat, op, events)
		if op == "ready":
			note.ready = run.time - run.phase_start
		elif auto:
			note.auto += 1
		else:
			note.ops[op] = note.ops.get(op, 0) + 1
			if run.frozen and bots[seat]:
				_bad.append("种子 %d 第 %d 回合：%d 号座位最后几秒里还在动（%s）" % [seed_value, run.turn, seat, op])
	run.on_point = func(point: String) -> void:
		if point == "round":
			for seat in run.alive():
				notes[seat.index] = {"gold": seat.state.gold, "ops": {}, "auto": 0, "ready": -1.0, "talents": not seat.state.pending_talents.is_empty()}
				if _tracing:
					_trace(seat.state, notes[seat.index], held, seat.index, "round", [])
		elif point == "battle":
			for seat in run.alive():
				rows.append(key.merged(_turn_row(run, seat, order, notes[seat.index], bots.get(seat.index))))
	run.begin()
	run.advance(0)
	while run.phase != VersusRun.OVER and run.turn < 100:
		Versus.step(run)
	var problem := Versus.count_problem(run)
	if problem or run.phase != VersusRun.OVER:
		_bad.append("种子 %d：%s" % [seed_value, problem if problem else "100 个回合没打完"])
	for seat in run.seats:
		rows.append(key.merged(_end_row(run, seat, order)))
	run.on_op = Callable()  # 这几个抓着 run，不断开就放不掉
	run.on_point = Callable()
	run.brain = Callable()
	for text in _bad:
		printerr(text)
	return rows


## 记进 note：show 商店里摆出来过的（每摆一次算一次），got 新到手的（几张算几次），awoke 合成了哪张，
## rolls 每次刷新 [花了几金币, {等着的牌（正好两张、没觉醒）: 刷新之前牌库里还剩几张}, 刷出来的是哪几张等着的]；hand 是开战时的手牌
func _trace(state: RunState, note: Dictionary, held: Dictionary, seat: int, op: String, events: Array) -> void:
	if not note.has("show"):
		note.merge({"show": [], "got": [], "awoke": [], "rolls": []})
	var now := {}
	for item in state.hand + state.lineup_slots:
		for id in [item.get("card", ""), RunState.equip_id(item) if item else ""]:
			if CardDB.has(id):
				now[id] = now.get(id, 0) + 1
	var was: Dictionary = held.get(seat, {})
	held[seat] = now
	for id in now:
		var base := CardDB.base_id(id)
		if id != base:
			if now[id] > was.get(id, 0):
				note.awoke.append(base)
			continue
		for k in now[id] - was.get(id, 0):
			note.got.append(id)
	if op == "round" or op == "refresh":
		note.show.append_array(state.shop.filter(func(id): return CardDB.has(id)))
	if op == "refresh":
		var waits := {}
		for id in now:
			if now[id] == 2 and not CardDB.is_awakened(id) and CardDB.card(id).type == "character":
				waits[id] = state.stock(id) + state.shop.count(id)
		note.rolls.append([events[0].cost, waits, waits.keys().filter(func(id): return id in state.shop)])


## 一个座位一个回合（阵容锁定、胜负算出来了、还没结算）：
## p 人机；turn、seat、foe（对手的座位）、foe_p；gold 回合开始时的金币（发完钱、拍卖之前），left 开战时剩下的；level、life、streak（打之前的）、
## earned 到现在总共拿到多少；ops {操作: 次数}（到点替他选的不算，次数在 auto）、looks 看了几个人；
## work 这些按 BotClock 的账真人要几秒、budget 能用几秒（到冻结为止）、done 第几秒点的准备（没点是 -1）、cut 时间不够没做完；
## lineup [[角色, 装备]…]、value 值多少金币、rate 强度分（没量的是 null）、result、loss；
## secs 这一场 1 倍速演几秒、engages 交战几次；
## route 走的是哪一路（BotSense.Taste）、likes 偏爱哪一路（-1 没有）；
## 沉默的毛病：empty 有空卡位而手牌里有角色、bare 有没带装备的角色而手牌里有装备（各几个）、bench 手牌里几张卡
func _turn_row(run: VersusRun, seat: VersusRun.Seat, order: Array, note: Dictionary, bot: Variant) -> Dictionary:
	var fight := run.fight_of(seat.index)
	var side := 0 if fight.a == seat.index else 1
	var foe: int = fight.b if side == 0 else fight.a
	var state := seat.state
	var clock: BotClock = bot.clock if bot else null
	var work := BotClock.cost("start") + (BotClock.cost("read_talents") if note.talents else 0.0)
	for op in note.ops:
		work += BotClock.cost(op) * note.ops[op]
	var looks := clock.looked.size() if clock else 0
	work += looks * BotClock.cost("look")
	var budget := run.build_seconds(run.turn) - float(run.rules.freeze)
	# 随机的长短最短是 SPREAD[0]：再怎么碰巧也不能比这更挤；最后一步的尾巴可以压在冻结上（按最长的一种算）
	if clock and work * clock.slow * BotClock.SPREAD[0] > budget + BotClock.cost("read_talents") * clock.slow:
		_bad.append("种子 %d 第 %d 回合：%d 号座位做了 %.0f 秒的事，只有 %.0f 秒" % [run.config.rng_seed, run.turn, seat.index, work * clock.slow, budget])
	var hand := state.hand.filter(func(item): return CardDB.has(item.get("card", "")))
	var gear := hand.filter(func(item): return CardDB.card(item.card).type == "equipment").size()
	var units := state.lineup_slots.filter(func(u): return not u.is_empty())
	var row := {"t": "turn", "p": order[seat.index], "turn": run.turn, "seat": seat.index, "foe": foe, "foe_p": order[foe],
		"gold": note.gold, "left": state.gold, "level": state.level, "life": seat.life, "streak": seat.streak, "earned": seat.earned,
		"ops": note.ops, "auto": note.auto, "looks": looks, "work": snappedf(work, 0.1), "budget": budget, "done": snappedf(note.ready, 0.1),
		"cut": clock != null and clock.cut,
		"lineup": seat.lineup.map(func(u): return [u[0], u[1]]), "value": VersusRun.lineup_value(seat.lineup), "rate": snappedf(_stick.rate(seat.lineup), 0.01) if _rates and run.config.rng_seed % RATE_EVERY == 0 else null,
		"route": BotSense.route(seat.lineup.map(func(u): return BotSense.unit(u[0], u[1]))), "likes": bot.traits.likes if bot is VersusBot else -1,
		"secs": snappedf(BattleLength.seconds(fight.sim), 0.1), "engages": fight.sim.events.filter(func(e): return e.type == "engage").size(),
		"result": fight.result if side == 0 else {"win": "loss", "loss": "win", "draw": "draw"}[fight.result], "loss": fight.losses[side],
		"empty": mini(state.slots() - units.size(), hand.size() - gear), "bare": mini(units.filter(func(u): return u.equip.is_empty()).size(), gear),
		"bench": hand.size()}
	if _tracing:
		for what in ["show", "got", "awoke", "rolls"]:
			row[what] = note[what]
		row.hand = hand.map(func(item): return [item.card, RunState.equip_id(item)])
	return row


## 一个座位一局：rank、turn 出局的回合（赢的是最后一个回合）、talents 自己选的几条的 id（离线看哪一类值钱；人机只许看类别）
func _end_row(run: VersusRun, seat: VersusRun.Seat, order: Array) -> Dictionary:
	return {"t": "end", "p": order[seat.index], "seat": seat.index, "rank": seat.rank, "turn": seat.out_turn if seat.out_turn else run.turn,
		"earned": seat.earned, "life": seat.life, "talents": seat.state.talents.filter(RunState.picked_talent).map(func(t): return t.id)}
