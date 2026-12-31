extends SceneTree
## 多人一局的演示（just versus-demo）：几个人机（RunBot）按正式的数据打完一局，打印每回合的配对、拍卖、每场的结果、结算、出局和最后的名次。
## 中途（第 SAVE_AT 回合开始时）存一次（经过 JSON）读回来，接着打，每个回合开始时和不存读的那一局核对全部状态。
## 另记一份对局记录（VersusRecord，写在这个进程的临时目录里，跑完删掉），打完读回来重演核对。对不上时退出码是 1。
## 战斗的时长是假的（versus_common.gd 的 fake_seconds）。规则见 docs/plans/multiplayer.md 第 2 节。
## 用法：just versus-demo [种子] [人数（8 或 6，默认 8）]

const Common := preload("res://cli/common.gd")
const Versus := preload("res://cli/versus_common.gd")
const TestFiles := preload("res://tests/test_files.gd")
const QUALITY := {1: "银", 2: "金", 3: "彩"}
const PHASES := {"auction": "拍卖", "auction_result": "拍卖的结果", "build": "备战", "battle": "战斗"}
const SAVE_AT := 6

var run: VersusRun


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := int(args[0]) if args.size() > 0 else 1
	var players := int(args[1]) if args.size() > 1 else 8
	var config := RunConfig.for_versus(seed_value, players)
	if not players in config.versus.players:
		printerr("人数要是 %s" % [config.versus.players])
		quit(1)
		return
	run = VersusRun.new(config, Versus.fake_seconds)
	print("多人的演示：种子 %d，%d 个人机，天赋 %d 条，三次的品质：%s" % [seed_value, players, config.talents.size(),
		"、".join(config.talent_order.map(func(q): return QUALITY[q]))])
	TestFiles.reset("versus_demo")
	VersusRecord.dir = TestFiles.path("records", "versus_demo")
	var record := VersusRecord.begin(run)
	var copy: VersusRun
	var copy_now := 0.0
	var differs := 0
	var wrong := false
	_print(run.begin())
	var now := 0.0
	run.advance(now)
	while run.phase != VersusRun.OVER:
		if copy == null and run.turn == SAVE_AT:
			copy = VersusRun.from_dict(JSON.parse_string(JSON.stringify(run.snapshot)), Versus.fake_seconds)
			copy.begin()
			copy.advance(copy_now)
			print("\n  【存档】第 %d 回合开始时存的那份（经过 JSON）读回来，另打一遍，每回合核对" % SAVE_AT)
		var turn := run.turn
		var fights := []
		while run.turn == turn and run.phase != VersusRun.OVER:
			now += 1
			var log := run.advance(now)
			if run.fights:
				fights = run.fights
			_print(log, fights)
		if copy:
			while copy.turn == turn and copy.phase != VersusRun.OVER:
				copy_now += 1
				copy.advance(copy_now)
			if JSON.stringify(copy.snapshot) != JSON.stringify(run.snapshot) or copy.phase == VersusRun.OVER != (run.phase == VersusRun.OVER):
				differs += 1
				print("  【核对】第 %d 回合之后和存读的那一局不一样！" % turn)
		var problem := Versus.count_problem(run)
		if problem:
			wrong = true
			print("  【核对】牌的张数不对：%s" % problem)
	print("\n========== 名次（%d 个回合，%s）==========" % [run.turn, _clock(run.time)])
	for seat in run.standings():
		print("第 %d 名  %s  生命 %d%s  赢 %s  %s" % [seat.rank, seat.name, seat.life, "，第 %d 回合出局" % seat.out_turn if seat.out_turn else "",
			"%d 连胜" % seat.streak if seat.streak > 0 else "—", LineupCode.write(seat.lineup)])
		print("        %s" % Versus.final_line(record.data.header.seats[seat.index]))
	if copy:
		var same: bool = differs == 0 and copy.standings().map(func(s): return [s.index, s.rank, s.life]) == run.standings().map(func(s): return [s.index, s.rank, s.life])
		wrong = wrong or not same
		print("中途存读：%s" % ("接着打的逐回合和不存读的一样，名次一样" if same else "不一样！"))
	var checked := Versus.check_record(record.path)
	print(checked[1])
	TestFiles.remove("versus_demo")
	quit(0 if checked[0] and not wrong else 1)


func _print(log: Array, fights: Array = []) -> void:
	for e in log:
		match e.type:
			"round":
				print("\n========== 第 %d 回合 ==========" % e.turn)
			"pairing":
				var text := "，".join(e.pairs.map(func(p): return "%s 对 %s" % [_name(p[0]), _name(p[1])]))
				print("  配对：%s%s" % [text, "；%s 打 %s 的镜像" % [_name(e.mirror[0]), _name(e.mirror[1])] if e.mirror else ""])
			"phase":
				print("  %s，%s 秒" % [PHASES[e.phase], str(snappedf(e.seconds, 0.1))])
				if e.phase == VersusRun.BATTLE:
					_print_fights(run.fights)
			"auto":
				print("    到点替 %s 选（%s）" % [_name(e.seat), e.op])
			"award":
				print("    %s 拿到 %s（%s）" % [_name(e.seat), Common.name_of(e.card), "出价 %d" % e.price if e.price else "没花钱"])
			"settle":
				print("    %s：%s%s，生命 %d%s" % [_name(e.seat), Common.RESULTS[e.result], " −%d" % e.loss if e.loss else "", e.life, "，金币 +%d" % e.gold if e.gold else ""])
			"out":
				print("  出局：%s，第 %d 名" % [_name(e.seat), e.rank])


func _print_fights(fights: Array) -> void:
	for f in fights:
		print("    %s %s %s%s（%s 秒）" % [_name(f.a), Common.RESULTS[f.result], _name(f.b), " 的镜像" if f.mirror else "", str(snappedf(f.ends, 0.1))])
		print("      %s\n      %s" % [LineupCode.write(f.lineups[0]), LineupCode.write(f.lineups[1])])


func _name(i: int) -> String:
	return run.seats[i].name


func _clock(seconds: float) -> String:
	return "%d 分 %02d 秒" % [int(seconds) / 60, int(seconds) % 60]
