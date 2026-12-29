extends "res://tests/run_state_tests.gd"
## 冒险模式的对局记录（RunRecord）和版本（GameVersion）的测试（和记录有关的几条）：
## 记录只是旁观（记不记，一局的结果都一样）；机器人打一局（输了的回合两种重来、中途退出再继续），写出的记录按格式核对，
## 用它重演每回合、每次开战都对上；版本、指纹不一样时拒绝重演，数据中途变了的标出来，改过的记录重演时报出是第几回合；
## 放弃的一局也存、调试入口记在文件头、没做成的操作不记；读档时没有 current.json 从下一回合记起；100 局的上限和"留着"；
## 选定天赋的存档点（run.json、current.json 都写，读档退回到它，重演对得上）。
## 由 run_tests.gd 调用。用正式数据；存档、记录用测试专用的文件和目录，结束时清掉。


func _init(prefix := "[run-record] ") -> void:
	super(prefix)


func run() -> Array[String]:
	_use_records("records/unit")
	RunSave.path = TestFiles.path("record_run.json")
	_clean()
	_test_version()
	_test_onlooker()
	_test_whole_run()
	_test_refuse()
	_test_abandon()
	_test_resume_fresh()
	_test_retry_saves()
	_test_rematch()
	_test_tagged_record()
	_test_choose_drop()
	_test_insert_split_ops()
	_test_talent_save_point()
	_test_limit()
	_clean()
	_restore_records()
	print("对局记录：%d 组" % _groups)
	return failures


## 记录目录里打完的记录（文件名排好序）
func _finished() -> Array:
	var names := Array(DirAccess.get_files_at(records_dir)).filter(func(name: String): return name.ends_with(RecordFiles.SUFFIX))
	names.sort()
	return names


## 机器人把这一局打到 stop_turn 回合开始（0 是打完）；输了、平了的回合先调整阵容、再重来这回合，各一次（还是没赢就结算）
func _play(run: AdventureRun, stop_turn := 0) -> AdventureRun:
	var bot := RunBot.new(run.player)
	while run.end == "" and run.player.turn != stop_turn:
		bot.play(run)
		run.battle()
		if run.fight.result != "win":
			run.rewind()
			run.battle()
		if run.fight.result != "win":
			run.retry()
			run.battle()
		run.settle()
	return run


## 游戏的版本号在项目设置里（x.y.z，还在试的版本后面加 -alpha），数据的指纹是 16 位十六进制、算一次之后不变；冒险模式读的数据文件（卡牌、觉醒牌、衍生卡、
## 天赋、效果牌、经济规则、回合表、对手库）都算进指纹
func _test_version() -> void:
	_groups += 1
	_check(RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+(-alpha)?$").search(GameVersion.number()) != null, "版本号是 x.y.z（还在试的加 -alpha）：%s" % GameVersion.number())
	var print_ := GameVersion.fingerprint()
	_check(print_.length() == 16 and print_.is_valid_hex_number() and GameVersion.fingerprint() == print_, "数据的指纹：%s" % print_)
	var used := [CardDB.PATH, CardDB.AWAKENED_PATH, CardDB.DERIVED_PATH, TalentDB.PATH, ItemDB.PATH, RunConfig.ECONOMY_PATH,
		RunConfig.ADVENTURE_PATH, RunConfig.OPPONENTS_PATH].map(func(path: String): return path.get_file().get_basename())
	_same(used.filter(func(name): return not name in GameVersion.DATA_FILES), [], "冒险模式读的数据文件都算进指纹")


## 记录只是旁观：同一个种子、同样的打法，接着记录和不接的打完逐项相同（不动随机数）
func _test_onlooker() -> void:
	_groups += 1
	var plain := AdventureRun.new(RunConfig.for_adventure(41))
	plain.begin()
	_play(plain)
	var watched := AdventureRun.new(RunConfig.for_adventure(41))
	watched.begin()
	var record := RunRecord.begin(watched, false)
	_play(watched)
	_same(_json(watched.to_dict()), _json(plain.to_dict()), "接着记录打完和不接的一样")
	_same([watched.end, watched.results], [plain.end, plain.results], "结果一样")
	_check(record.data.rounds.size() == plain.results.size(), "每个结算了的回合一项")


## 机器人打一局（第 6 回合开战之后退出再继续），写出的记录按格式核对，用它重演都对上
func _test_whole_run() -> void:
	_groups += 1
	var run := AdventureRun.start(42)
	_play(run, 6)
	var bot := RunBot.new(run.player)
	bot.play(run)
	var failed := run.player.refresh() if run.player.can_refresh() != "" else run.player.buy(99)
	_check(not failed.ok(), "做一个做不成的操作")
	var ops_before: int = RunRecord.read(RunRecord.current_path()).rounds[-1].ops.size()
	run.battle()
	var saved := RunRecord.read(RunRecord.current_path())
	_same(saved.rounds[-1].ops.size(), ops_before + 1, "开战时写 current.json；没做成的操作不记")
	_same(saved.rounds[-1].ops[-1].op, "battle", "最后一笔是开战")
	run = AdventureRun.resume()
	_play(run)
	_same([FileAccess.file_exists(RunRecord.current_path()), _finished().size()], [false, 1], "一局结束：写成正式文件，删掉 current.json")
	if _finished().size() != 1:
		return
	var name: String = _finished()[0]
	_check(RegEx.create_from_string("^\\d{8}-\\d{4}-(out|clear|stop)\\.json\\.gz$").search(name) != null, "文件名是结束的时间加结果：" + name)
	var record := RunRecord.read(records_dir.path_join(name))
	var h: Dictionary = record.header
	_same([h.format, h.game_version, h.battle_version, h.state_version, h.mode, h.seed, h.difficulty, h.end, h.platform, h.debug],
		[RunRecord.FORMAT, GameVersion.number(), BattleSim.VERSION, RunState.VERSION, "adventure", "42", "easy", run.end, "pc", false],
		"文件头")
	_same(h.content, [{"name": "base", "version": GameVersion.number(), "fingerprint": GameVersion.fingerprint()}], "内容来源是列表，现在只有 base")
	_check(h.started != "" and h.ended >= h.started, "开始和结束的时间")
	var rounds: Array = record.rounds
	_same(rounds.map(func(r): return r.turn), range(1, run.results.size() + 1), "每个回合一项，从第 1 回合起")
	_same(rounds.map(func(r): return r.result), run.results, "每个回合的结果")
	var talents := []
	var rewinds := 0
	var retries := 0
	for r in rounds:
		var ops: Array = r.ops
		var battles := ops.filter(func(e): return e.op == "battle").size()
		# 精英的回合只有一个对手
		_check(r.fingerprint == GameVersion.fingerprint() and r.start.player.turn == r.turn and r.picked >= 0 and r.picked < r.foes.size()
			and r.foes.size() == (1 if r.foes[0].get("elite", "") else 2), "第 %d 回合：指纹、开始时的状态、选的对手" % r.turn)
		_check(r.lineup.all(func(u): return u is Dictionary and u.has_all(["card", "equip", "tags", "equip_tags"]) and u.size() == 4)
			and r.battles.all(func(b): return (b.enemy + b.mine).all(func(u): return u is Dictionary)),
			"第 %d 回合：阵容的每个单位是一项 {card, equip, tags, equip_tags}" % r.turn)
		_check(battles == r.battles.size() and r.lineup == r.battles[-1].mine and r.battles[-1].result == r.result
			and r.at_battle.has_all(["gold", "level", "xp", "life"]), "第 %d 回合：每次开战一项，最后一次的阵容和结果" % r.turn)
		_check(ops.all(func(e): return e.op in RunState.PLAYER_OPS + AdventureRun.FLOW_OPS + ["resume"]), "第 %d 回合：操作都认得" % r.turn)
		_check(ops.filter(func(e): return e.op in ["buy", "sell", "use", "choose_card", "choose_talent"]).all(func(e): return e.has("card") or e.has("talent")),
			"第 %d 回合：买卖、用的、选的牌和天赋记 id" % r.turn)
		for pack in r.packs:
			_check(ItemDB.has(pack.item) and CardDB.has(pack.card), "第 %d 回合：开的卡包和选的牌" % r.turn)
		talents.append_array(r.talents)
		rewinds += RunRecord.redos(r).rewind
		retries += RunRecord.redos(r).retry
	_same(talents, run.player.talents.map(func(entry): return entry.id), "每回合拿到的天赋合起来就是这一局的")
	_check(rewinds > 0 and retries > 0, "这一局两种重来都有（调整阵容 %d 次、重来这回合 %d 次）" % [rewinds, retries])
	var resumed: Array = rounds[5].ops.filter(func(e): return e.op == "resume")
	_check(resumed.size() == 1 and resumed[0].fingerprint == GameVersion.fingerprint(), "第 6 回合退出再继续：记一笔 resume 和当时的指纹")
	_same(RunRecord.replayable(record), "", "版本和指纹都一样，能重演")
	var replayed := RunRecord.replay(record)
	_check(replayed.ok and replayed.rounds == rounds.size()
		and replayed.battles == rounds.reduce(func(n, r): return n + r.battles.size(), 0), "重演都对上：%s" % replayed)
	# 打完的一局：最后一个回合记下结算之后的状态，重演核对它（改了生命或金币就对不上）
	_same(rounds[-1].at_end, {"gold": run.player.gold, "level": run.player.level, "xp": run.player.xp, "life": run.player.life}, "最后一个回合结算之后的状态")
	_check(rounds.slice(0, -1).all(func(r): return r.at_end.is_empty()), "别的回合没有 at_end（下一回合开始时的状态就是）")
	for key in ["life", "gold"]:
		var changed := record.duplicate(true)
		changed.rounds[-1].at_end[key] += 1
		var off := RunRecord.replay(changed)
		_check(not off.ok and off.turn == rounds[-1].turn and off.reason.begins_with("结算之后的状态不一样"), "结算之后的%s不一样：%s" % [key, off])
	# 开的卡包按最后算数的操作：重来退回去的不算
	var ops := [{"op": "use"}, {"op": "choose_card", "item": "a"}, {"op": "pick_opponent"}, {"op": "choose_card", "item": "b"},
		{"op": "battle"}, {"op": "choose_card", "item": "c"}, {"op": "rewind"}, {"op": "battle"}, {"op": "retry"}, {"op": "choose_card", "item": "d"}]
	_same(RunRecord.effective(ops).map(func(e): return e.get("item", e.op)), ["use", "a", "pick_opponent", "d"], "被重来退回去的操作不算")


## 只读当前格式的记录；版本、指纹不一样时拒绝重演；数据中途变了的标出来；改过的记录重演时报出是第几回合
func _test_refuse() -> void:
	_groups += 1
	var run := AdventureRun.new(RunConfig.for_adventure(43))
	run.begin()
	var record := RunRecord.begin(run, false)
	_play(run, 6)
	var good := RunRecord.parse(JSON.stringify(record.data))
	_same(RunRecord.replay(good).ok, true, "没写文件的记录（经过 JSON）也能重演")
	var cases := [
		["battle", func(d): d.header.battle_version = BattleSim.VERSION - 1],
		["state", func(d): d.header.state_version = RunState.VERSION - 1],
		["content", func(d): d.header.content.append({"name": "mod", "version": "1", "fingerprint": "x"})],
		["mixed", func(d): d.rounds[3].fingerprint = "0000"],
		["data", func(d): d.rounds.assign(d.rounds.map(func(r): return r.merged({"fingerprint": "0000"}, true)))],
		["empty", func(d): d.rounds.clear()],
	]
	for c in cases:
		var data := good.duplicate(true)
		c[1].call(data)
		var replayed := RunRecord.replay(data)
		_same([RunRecord.replayable(data), replayed.ok], [c[0], false], "拒绝重演：" + c[0])
	# 别的格式的（来自旧版本、更新版本的）：只读当前格式的，读出来是 {}
	for format in [1, RunRecord.FORMAT - 1, RunRecord.FORMAT + 1]:
		var other := good.duplicate(true)
		other.header.format = format
		_same(RunRecord.parse(JSON.stringify(other)), {}, "只读当前格式的：格式 %d 的读不出来" % format)
	var mixed := good.duplicate(true)
	mixed.rounds[3].fingerprint = "0000"
	_same([RunRecord.fingerprints(good), RunRecord.fingerprints(mixed)], [[GameVersion.fingerprint()], [GameVersion.fingerprint(), "0000"]],
		"中途换过数据的一局标出来")
	var bad_start := good.duplicate(true)
	bad_start.rounds[2].start.player.gold += 1
	_same([RunRecord.replay(bad_start).turn, RunRecord.replay(bad_start).reason], [3, "回合开始时的状态不一样"], "开始时的状态改了：报第 3 回合")
	var bad_fight := good.duplicate(true)
	bad_fight.rounds[3].battles[0].fortune += 1
	_same([RunRecord.replay(bad_fight).turn, RunRecord.replay(bad_fight).reason], [4, "第 1 次开战不一样"], "开战的结果改了：报第 4 回合")


## 没打完放弃的一局也存（开新的一局时）；调试的加金币记在文件头
func _test_abandon() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(44)
	run.player.debug_gold(50)
	_play(run, 3)
	AdventureRun.start(45)
	var names := _finished()
	_check(names.size() == 1 and names[0].ends_with("-abandon.json.gz"), "开新的一局：上一局记成放弃，写成正式文件 %s" % [names])
	if names.size() != 1:
		return
	var record := RunRecord.read(records_dir.path_join(names[0]))
	_same([record.header.end, record.header.debug, record.rounds.size(), record.rounds[0].ops[0].op], ["abandon", true, 3, "debug_gold"],
		"放弃的一局：结束方式、用过调试入口、记到第 3 回合")
	_same(RunRecord.replay(record).ok, true, "放弃的一局也能重演")
	var current := RunRecord.read(RunRecord.current_path())
	_same([current.header.seed, current.rounds.size()], ["45", 1], "新的一局从第 1 回合记起")
	AdventureRun.current = null
	_clean()


## 两种重来都写 current.json（和 run.json 同一个时机）：退出再进来，用掉的次数不回满；打到底重演对得上（重演里读档读回的次数也对）
func _test_retry_saves() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(44)
	var bot := RunBot.new(run.player)
	while run.end == "":
		bot.play(run)
		run.battle()
		if run.fight.result != "win":
			break
		run.settle()
	_check(run.fight.get("result", "win") != "win", "要有一场没赢（换个种子）")
	run.rewind()
	var saved: Dictionary = RunRecord.read(RunRecord.current_path()).rounds[-1]
	_same([RunRecord.redos(saved).rewind, saved.ops[-1].op], [1, "rewind"], "调整阵容写 current.json")
	run.battle()
	run.retry()
	saved = RunRecord.read(RunRecord.current_path()).rounds[-1]
	_same([RunRecord.redos(saved), saved.ops[-1].op], [{"rewind": 1, "retry": 1, "rematch": 0}, "retry"], "重来这回合写 current.json")
	run = AdventureRun.resume()
	_same(run.retries_used, 2, "退出再进来：次数不回满")
	_play(run)
	var record := RunRecord.read(records_dir.path_join(_finished()[0]))
	var replayed := RunRecord.replay(record)
	_check(replayed.ok, "重来之后退出再进来的一局能重演：%s" % replayed)
	_clean()


## 再战记进对局记录（流程的操作，写 current.json），重演对得上；重打了几次从操作里数（redos：读档退不回去，每一笔都算）；
## "接着打"把这一回合的操作照原样重做（再战扣的生命、给的金币、之后用掉的重来次数都是重做出来的），一步一步记进新的记录；
## 接出来的一局打完，它的记录也能重演（核对结算之后的生命和金币）
func _test_rematch() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(45)
	var bot := RunBot.new(run.player)
	while not run.final_round():
		bot.play(run)
		run.debug_win()
	bot.play(run)
	run.battle()
	_check(run.fight.result != "win", "机器人打不过首领（换个种子）")
	var life := run.player.life
	var gold := run.player.gold
	_check(life > 1, "最后一个回合生命大于 1")
	run.rematch()
	var saved: Dictionary = RunRecord.read(RunRecord.current_path()).rounds[-1]
	_same([run.player.life, run.player.gold, saved.ops[-1].op], [life - 1, gold + 7, "rematch"], "再战扣 1 点生命、给 7 金币，写 current.json")
	run.battle()
	run.retry()
	run = AdventureRun.resume()
	run.battle()
	RunRecord.abandon()
	AdventureRun.current = null
	var path: String = records_dir.path_join(_finished()[0])
	var record := RunRecord.read(path)
	var replayed := RunRecord.replay(record)
	_check(replayed.ok, "带再战的记录能重演：%s" % replayed)
	var last: Dictionary = record.rounds[-1]
	_same(RunRecord.redos(last), {"rewind": 0, "retry": 1, "rematch": 1}, "这一回合再战 1 次，之后重来 1 次（读档之后照算）")
	_same(RunRecord.redos({"ops": [{"op": "retry"}, {"op": "resume"}, {"op": "rewind"}, {"op": "rematch"}, {"op": "retry"}, {"op": "buy"}]}),
		{"rewind": 1, "retry": 2, "rematch": 1}, "redos 数每一笔")
	run = AdventureRun.start_from(record, last, path.get_file(), true)
	_same([run.player.life, run.player.gold, run.retries_used, run.picked, int(run.snapshot.player.life), int(run.snapshot.retries_used)],
		[life - 1, gold + 7, 1, 0, life - 1, 1], "接着打：再战扣掉的生命、给的金币、之后用掉的次数都重做出来（存档点也是）")
	run.battle()
	var carried: Array = RunRecord.read(RunRecord.current_path()).rounds[-1].ops.map(func(e): return e.op)
	_same([carried.filter(func(op): return op in ["rematch", "retry", "resume"]), RunRecord.redos({"ops": carried.map(func(op): return {"op": op})})],
		[["rematch", "retry", "resume"], RunRecord.redos(last)], "这些都一步一步记进新的记录（读档也是）")
	run.settle()
	_same(run.end, "stop", "止步")
	var finished := RunRecord.read(RunRecord.last_path)
	replayed = RunRecord.replay(finished)
	_check(replayed.ok, "接出来的一局的记录能重演：%s" % replayed)
	_clean()


## 读档时没有 current.json（这个功能之前开的一局）：读回来的是回合开始就从这一回合记起，已经选了对手就从下一回合记起
func _test_resume_fresh() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(46)
	_play(run, 3)
	DirAccess.remove_absolute(RunRecord.current_path())
	run = AdventureRun.resume()
	_same(RunRecord.read(RunRecord.current_path()).rounds.map(func(r): return r.turn), [3], "回合开始时读档：从这一回合记起")
	RunBot.new(run.player).play(run)
	DirAccess.remove_absolute(RunRecord.current_path())
	run = AdventureRun.resume()
	_same(RunRecord.read(RunRecord.current_path()).rounds, [], "选了对手之后读档：这一回合不记")
	run.battle()
	run.settle()
	_play(run, 6)
	var record := RunRecord.read(RunRecord.current_path())
	_same(record.rounds.map(func(r): return r.turn), [4, 5, 6], "从下一回合记起")
	_same(RunRecord.replay(record).ok, true, "从第 4 回合记起的也能重演")
	AdventureRun.current = null
	_clean()


## 选定天赋之后存一次档（AdventureRun.SAVE_OPS、is_save_point）：run.json、current.json 都写，连同选定之前的买卖；选定之前退出回到回合开始，
## 之后退出回到选定那一刻；对局记录里读档退回到最近的存档点（RunRecord.effective），整局重演对得上。
## 不接记录的另一局：一个回合里选两次各存一次；全场进化这种选定时随机的，读档之后和选定时一样、接着打也一样；
## 选定对手之后不存（重来这回合读的选定对手那一刻不会被盖掉）
func _test_talent_save_point() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(48)
	_play(run, 3)
	var round_start: Variant = _json(run.snapshot)
	_check(run.round_info().talent and not run.player.talent_offer().is_empty(), "第 3 回合有天赋要选")
	run.player.debug_gold(20)
	_buy(run.player)
	run = AdventureRun.resume()
	_same(_json(run.to_dict()), round_start, "选定之前退出：回到回合开始，天赋还没选")
	run.player.debug_gold(20)
	_buy(run.player)
	run.player.choose_talent(0)
	var chosen: Variant = _json(run.to_dict())
	_same([_json(run.snapshot), _json(RunSave.load_run().to_dict())], [chosen, chosen], "选定天赋时存档：天赋、金币、手牌、商店都是选定之后的，连同之前的买卖")
	var ops: Array = RunRecord.read(RunRecord.current_path()).rounds[-1].ops
	_same(ops.slice(-3).map(func(e): return e.op), ["debug_gold", "buy", "choose_talent"], "选定天赋时也写 current.json")
	_buy(run.player)
	run = AdventureRun.resume()
	_same(_json(run.to_dict()), chosen, "选定之后退出：回到选定天赋那一刻")
	_play(run)
	var record := RunRecord.read(records_dir.path_join(_finished()[-1]))
	# 存档点之后没写进 current.json 的操作本来就不在记录里；第 3 回合记下的是：第一次读档、选定天赋（和之前的买卖）、第二次读档、之后的
	var third: Array = record.rounds.filter(func(r): return int(r.turn) == 3)[0].ops
	_same([third.slice(0, 5).map(func(e): return e.op), RunRecord.effective(third).slice(0, 3).map(func(e): return e.op)],
		[["resume", "debug_gold", "buy", "choose_talent", "resume"], ["debug_gold", "buy", "choose_talent"]],
		"记录里选定天赋之后读档：退回选定那一刻，选定和之前的操作都算数")
	_same(RunRecord.effective([{"op": "buy"}, {"op": "choose_talent"}, {"op": "pick_opponent"}, {"op": "battle"}, {"op": "retry"}, {"op": "buy"},
		{"op": "resume"}]).map(func(e): return e.op), ["buy", "choose_talent", "pick_opponent"], "重来、读档之后还是退回选定对手那一刻")
	_same(RunRecord.effective([{"op": "pick_opponent"}, {"op": "choose_talent"}, {"op": "resume"}]).map(func(e): return e.op), ["pick_opponent"],
		"选定对手之后的选定天赋不算存档点（同 AdventureRun.is_save_point，记录里那一笔不带 save）")
	var replayed := RunRecord.replay(record)
	_check(replayed.ok and replayed.rounds == record.rounds.size(), "选定天赋之后读档过的一局，重演都对上：%s" % replayed)
	AdventureRun.current = null
	_clean()
	# 不接记录的一局（只写 run.json）：一个回合里选两次（再摆一项，像天赋给的天赋），各存一次
	run = AdventureRun.new(RunConfig.for_adventure(49))
	run.persist = true
	run.begin()
	_play(run, 3)
	_same(run.can_pick(0), "pending_talent", "有天赋没选时不能选对手（选定天赋的存档点总在选定对手之前）")
	run.player.choose_talent(0)
	var first: Variant = _json(run.to_dict())
	_same(_json(RunSave.load_run().to_dict()), first, "第一次选定存一次")
	run.player.offer_talents(2)
	run.player.choose_talent(1)
	var second: Variant = _json(run.to_dict())
	_check(second != first and _json(RunSave.load_run().to_dict()) == second, "第二次选定再存一次")
	# 全场进化（选定时随机）：读档之后的阵容和选定时一样，两边接着打到底也一样
	var stars := func(r: AdventureRun) -> Array:
		return r.player.lineup_slots.filter(func(u): return not u.is_empty()).map(func(u): return CardDB.card(u.card).star)
	var before: Array = stars.call(run)
	_offer(run.player, "t164", 2)
	run.player.choose_talent(0)
	var loaded := RunSave.load_run()
	_check(stars.call(run) != before and _json(loaded.to_dict()) == _json(run.to_dict()), "全场进化：读档之后和选定时一样（%s → %s）" % [before, stars.call(run)])
	for r in [run, loaded]:
		_play(r)
	_same([_json(loaded.to_dict()), loaded.results, loaded.end], [_json(run.to_dict()), run.results, run.end], "读回来的和没读档的接着打，结果逐项相同")
	# 选定对手之后不存：重来这回合读的选定对手那一刻不会被盖掉（正常选定对手之后没有天赋要选，这里硬摆一项）
	run = AdventureRun.new(RunConfig.for_adventure(50))
	run.persist = true
	run.begin()
	_play(run, 3)
	run.player.choose_talent(0)
	RunBot.new(run.player).play(run)
	var at_pick: Variant = _json(run.to_dict())
	_offer(run.player, "t001", 1)
	run.player.choose_talent(0)
	_same([_json(run.snapshot), _json(RunSave.load_run().to_dict())], [at_pick, at_pick], "选定对手之后选天赋不存档")
	# 场上只留一个士兵，打输了好重来（重来会把这些都退回去）
	for i in RunState.LINEUP_SIZE:
		run.player.lineup_slots[i] = {}
	run.player.lineup_slots[0] = RunState.new_item("soldier")
	run.battle()
	at_pick.retries_used = 1.0
	_same([run.retry().reason, _json(run.to_dict())], ["", at_pick], "重来这回合读回选定对手那一刻（带着之前选定的天赋；用掉的次数另记）")
	RunSave.clear()


## 摆出一项只有 id 这一张的待选的天赋（第 stage 次），从天赋池拿出
func _offer(state: RunState, id: String, stage: int) -> void:
	state.talent_pool.take(id)
	state.pending_talents.append({"stage": stage, "quality": int(state.config.talents[id].quality), "slots": [[id], [], []]})


## 买商店里第一张买得起的（对局记录里是一步 buy）
func _buy(state: RunState) -> void:
	for slot in state.shop.size():
		if state.can_buy(slot) == "":
			state.buy(slot)
			return


## 带加成的一局：场上的牌带着标签、有全队的加成的天赋，从这一回合记起；每次开战的单位记下全部标签，
## 重演都对上；看战斗按记录里的阵容和标签重算，和记的一样
func _test_tagged_record() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(47)
	_play(run, 3)
	var tag := {"kind": "strength", "amount": 5, "source": "t001"}
	for unit in run.player.lineup_slots:
		if unit:
			unit.tags = [tag]
	TalentEngine.take(run.player, "t139", 1)  # 全队的加成：上场的角色战斗力各 +5
	run._save()
	DirAccess.remove_absolute(RunRecord.current_path())
	run = AdventureRun.resume()
	_play(run, 6)
	var record := RunRecord.read(RunRecord.current_path())
	var fights := []
	for r in record.rounds:
		fights.append_array(r.battles)
	var team := {"kind": "strength", "amount": 5, "source": "t139"}
	_check(fights.any(func(f): return f.mine.any(func(u): return tag in u.tags)), "开战时的单位记着牌自己的标签")
	_check(fights.all(func(f): return f.mine.all(func(u): return team in u.tags)), "开战时的单位记着全队的加成")
	_same(RunRecord.replay(record).ok, true, "带标签的一局能重演")
	var watched: Array = record.rounds.filter(func(r): return r.battles).map(func(r): return [RunRecord.watchable(record, r),
		RunRecord.same_fight(r.battles[-1], BattleSim.simulate(RecordFiles.lineup_of(r.battles[-1].enemy), RecordFiles.lineup_of(r.battles[-1].mine)))])
	_check(watched.size() == 3 and watched.all(func(w): return w == ["", true]), "看战斗按标签重算，和记的一样：%s" % [watched])
	AdventureRun.current = null
	_clean()


## 待选的牌拖到场上、手牌里（choose_card 带 to，issue #83）：记的参数带着放到哪，读出来重演对得上；只带一个参数的（以前的记录、点选）
## 照样重演（记录的格式不升）
func _test_choose_drop() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(48)
	var state := run.player
	for target in [[RunState.LINEUP, state.first_empty_slot()], [RunState.HAND, 0], []]:
		state.debug_item("star_1")
		state.use(state.hand.size() - 1)
		_check(state.choose_card(0, target).ok(), "选待选的牌放到 %s" % [target])
	_play(run, 3)
	var record := RunRecord.read(RunRecord.current_path())
	var args: Array = record.rounds[0].ops.filter(func(e): return e.op == "choose_card").map(func(e): return e.args)
	_same(args.slice(0, 3), [[0, [RunState.LINEUP, 0]], [0, [RunState.HAND, 0]], [0]], "记的参数：拖的带着放到哪，点的只有一个")
	_check(args.slice(3).all(func(a): return a.size() == 1), "机器人点选的只有一个参数")
	_same([int(record.header.format), RunRecord.replay(record).ok], [RunRecord.FORMAT, true], "格式不升；拖到场上的、只带一个参数的都能重演")
	AdventureRun.current = null
	_clean()


## 插入、下场不拆装备（issue #108）：insert 和多一个参数 false 的 drop 记进记录，重演对得上；以前写法的 drop（两个参数）
## 重演照样是拆开装备（记录的格式不升）
func _test_insert_split_ops() -> void:
	_groups += 1
	_clean()
	var run := AdventureRun.start(49)
	var state := run.player
	var H := RunState.HAND
	var L := RunState.LINEUP
	var at := func(id: String) -> Array: return [H, state.hand.find_custom(func(item): return item.card == id)]
	for id in ["tiger", "soldier", "minotaur", "lionheart"]:
		state.debug_card(id)
	var steps := [state.drop(at.call("tiger"), [L, 0]), state.drop(at.call("soldier"), [L, 1]), state.drop(at.call("lionheart"), [L, 0]),
		state.drop([L, 0], [H, 0])]
	_same(state.hand.slice(0, 2).map(func(item): return [item.card, RunState.equip_id(item)]), [["tiger", ""], ["lionheart", ""]], "以前写法的 drop：拆开")
	steps.append_array([state.drop(at.call("tiger"), [L, 0]), state.drop(at.call("lionheart"), [L, 0]), state.drop([L, 0], [H, 0], false),
		state.drop(at.call("minotaur"), [L, 2]), state.insert(at.call("tiger"), 2), state.insert([L, 3], 2)])
	_check(steps.all(func(out): return out.ok()), "每一步都做成：%s" % [steps.map(func(out): return out.reason)])
	_same(state.lineup_slots.slice(0, 4).map(func(item): return [item.get("card", ""), RunState.equip_id(item)]),
		[["", ""], ["soldier", ""], ["minotaur", ""], ["tiger", "lionheart"]], "不拆下场、插入之后的阵容")
	_play(run, 3)
	var record := RunRecord.read(RunRecord.current_path())
	var ops: Array = record.rounds[0].ops.filter(func(e): return e.op in ["drop", "insert"]).slice(0, 10)
	_same(ops.map(func(e): return [e.op, e.args.size(), e.card]), [["drop", 2, "tiger"], ["drop", 2, "soldier"], ["drop", 2, "lionheart"],
		["drop", 2, "tiger"], ["drop", 2, "tiger"], ["drop", 2, "lionheart"], ["drop", 3, "tiger"], ["drop", 2, "minotaur"], ["insert", 2, "tiger"],
		["insert", 2, "minotaur"]], "记的操作：不拆的 drop 多一个参数，插入记从哪、第几个卡位前面")
	_same([int(record.header.format), RunRecord.replay(record).ok], [RunRecord.FORMAT, true], "格式不升；两种写法的 drop、插入都能重演")
	AdventureRun.current = null
	_clean()


## 留最近 100 局，更早的删掉；标记了"留着"（文件名结尾 -keep）的不删，也不算在 100 局里；标记和取消是改名
func _test_limit() -> void:
	_groups += 1
	_clean()
	var count := RecordFiles.LIMIT + 4
	var kept := [0, 50, RecordFiles.LIMIT - 1]  # 都在超过 100 局之前标记
	for i in count:
		var ended := "2026-01-01T%02d:%02d:00" % [i / 60, i % 60]
		var path := RunRecord._store({"header": {"format": RunRecord.FORMAT, "end": "out", "ended": ended}, "rounds": [{"turn": 1, "ops": []}]})
		if i in kept:
			RecordFiles.set_kept(path, true)
	var names := _finished()
	_same(names.size(), RecordFiles.LIMIT + kept.size(), "留 100 局加上留着的")
	_check("20260101-0000-out-keep.json.gz" in names, "最早的一局留着：不删")
	_check(not "20260101-0001-out.json.gz" in names and "20260101-0002-out.json.gz" in names, "没留着的最早一局删掉了")
	var path := records_dir.path_join("20260101-0002-out.json.gz")
	var marked := RecordFiles.set_kept(path, true)
	_same([marked.get_file(), RecordFiles.kept(marked), RecordFiles.set_kept(marked, true), RunRecord.read(marked).is_empty()],
		["20260101-0002-out-keep.json.gz", true, marked, false], "标记留着：改名，文件照样读得出")
	var unmarked := RecordFiles.set_kept(marked, false)
	_same([unmarked, RecordFiles.kept(unmarked), FileAccess.file_exists(marked)], [path, false, false], "取消留着：改回来")
	# 同一分钟结束的另一局：不和留着的那个重名
	var again := RunRecord._store({"header": {"end": "out", "ended": "2026-01-01T00:00:30"}, "rounds": [{"turn": 1, "ops": []}]})
	_same(again.get_file(), "20260101-0000-out-2.json.gz", "和留着的同名时加 -2")
	# 同一分钟结束的、结果不同的：接着数，排序按先后（新的在前），不按结果的字母
	_clean()
	for c in [["out", "00:10"], ["stop", "00:20"], ["abandon", "00:30"], ["clear", "01:00"]]:
		RunRecord._store({"header": {"end": c[0], "ended": "2026-01-01T10:" + c[1]}, "rounds": [{"turn": 1, "ops": []}]})
	_same(RunRecord.files(), ["20260101-1001-clear.json.gz", "20260101-1000-abandon-3.json.gz", "20260101-1000-stop-2.json.gz",
		"20260101-1000-out.json.gz"], "同一分钟的接着数、按先后排，新的在前")
	_clean()
