extends SceneTree
## 多人的对局记录（just versus-record <文件>，文件见 docs/design/save-data.md 第 5 节）：打印这一局的概要（文件头、每回合一段、名次），
## 版本和数据指纹都和现在的游戏一样时重演一遍（VersusRecord.replay），每回合核对，对不上就停下来报是第几回合、哪个座位。
## 文件是 .json.gz（打完的、没打完的）或 .json（正在打的 current.json）。重演对不上时退出码是 1。
## 用法：just versus-record <文件>（相对路径从运行命令的目录算）

const Common := preload("res://cli/common.gd")
const Versus := preload("res://cli/versus_common.gd")
const PEOPLE := {"take_over": "接管", "to_bot": "换成人机", "leave": "掉线", "rejoin": "回来"}

## 每个座位现在的名字（中途换人）
var names: Array = []


func _initialize() -> void:
	var path := Common.path_arg(OS.get_cmdline_user_args())
	if path == "":
		print("用法：just versus-record <文件>")
		quit(2)
		return
	var record := VersusRecord.read(path)
	if record.is_empty():
		var format := VersusRecord.format_of(path)
		if format:
			printerr("记录格式是 %d，现在是 %d，只读当前格式的记录：%s" % [format, VersusRecord.FORMAT, path])
		else:
			printerr("读不了这个文件（没有、不是多人的对局记录）：%s" % path)
		quit(2)
		return
	print("多人的对局记录：%s\n" % path)
	_print_header(record, RecordFiles.kept(path))
	for round in record.rounds:
		_print_round(round)
	_print_ranks(record.header)
	print("")
	var why := VersusRecord.replayable(record)
	if why:
		print(Common.no_replay(why, record.header))
		quit(0)
		return
	var result := VersusRecord.replay(record)
	if result.ok:
		print("重演：%d 个回合、%d 场战斗都对上了" % [result.rounds, result.fights])
	else:
		print("重演：" + Versus.replay_problem(record, result))
	quit(0 if result.ok else 1)


func _print_header(record: Dictionary, keep: bool) -> void:
	var h: Dictionary = record.header
	print("记录格式 %s · 游戏 %s · 战斗规则 %s · 对局状态 %s · 协议 %s · 数据 %s" % [h.format, h.game_version, h.battle_version, h.state_version, h.protocol, h.fingerprint])
	print("多人 · %d 人场 · %d 个真人 · 种子 %s · %s · %s → %s" % [h.players, h.people, h.seed, "手机" if h.platform == "mobile" else "PC",
		h.started.replace("T", " "), h.ended.replace("T", " ") if h.ended else "（没结束）"])
	print("%s · 到第 %d 回合%s%s" % [Common.ENDS.get(h.end, h.end), h.turn,
		"" if record.rounds.is_empty() or record.rounds[0].turn == 1 else "（从第 %d 回合记起）" % record.rounds[0].turn, " · 留着" if keep else ""])
	if not record.rounds.is_empty():
		var people: Array = record.rounds[0].start.people
		names = people.map(func(p): return p.name)
		# 文件头的 mine 是房主现在的座位（中途接管过别的座位就不是开局的了），开局的按他的代号认
		var owner: String = h.seats[h.mine[0]].who if h.mine else ""
		print("座位：%s" % "，".join(range(names.size()).map(func(i):
			return "%d %s（%s%s）" % [i + 1, names[i], people[i].who if people[i].who else "人机", "，房主" if owner != "" and people[i].who == owner else ""])))
	var prints := VersusRecord.fingerprints(record)
	if prints.size() > 1:
		print("中途换过数据：%s" % " → ".join(prints))
	print("现在的游戏：%s，数据 %s" % [GameVersion.number(), GameVersion.versus_fingerprint()])


func _print_round(round: Dictionary) -> void:
	names = round.start.people.map(func(p): return p.name)
	print("\n第 %d 回合" % round.turn)
	var pairs: Array = round.pairing.pairs.map(func(p): return "%s 对 %s" % [names[p[0]], names[p[1]]])
	if round.pairing.mirror:
		pairs.append("%s 打 %s 的镜像" % [names[round.pairing.mirror[0]], names[round.pairing.mirror[1]]])
	print("  配对：%s" % "，".join(pairs))
	var steps := {}
	var won := []
	for entry in round.ops:
		match entry.op:
			"resume":
				# 重开之后从这一回合的开头重打，之前的不算
				steps = {}
				won = []
				names = entry.people.map(func(p): return p.name)
				print("  房主重开，回到这一回合的开头")
			"take_over", "to_bot", "leave", "rejoin":
				var before: String = names[entry.seat]
				if entry.op == "take_over":
					names[entry.seat] = entry.args[1]
				elif entry.op == "to_bot":
					names[entry.seat] = entry.name
				print("  %d 号座位：%s%s" % [entry.seat + 1, before if names[entry.seat] == before else "%s → %s，" % [before, names[entry.seat]], PEOPLE[entry.op]])
			"pause", "unpause", "finish":
				print("  房主%s" % {"pause": "暂停", "unpause": "继续", "finish": "提前结束"}[entry.op])
			"auction_award":
				won.append("%s 拿到 %s（%s）" % [names[entry.seat], Common.name_of(entry.card), "随机" if entry.random else "%d 金币" % entry.args[1]])
			_:
				if not entry.get("auto", false):
					steps[entry.seat] = steps.get(entry.seat, 0) + 1
	if won:
		print("  拍卖：%s" % "，".join(won))
	print("  步数：%s" % ("，".join(range(names.size()).filter(func(i): return steps.has(i)).map(func(i): return "%s %d" % [names[i], steps[i]])) if steps else "没有"))
	if round.fights.is_empty():
		print("  （没打到开战）")
		return
	for f in round.fights:
		print("  %s %s %s%s：%s" % [names[f.a], Common.RESULTS[f.result], names[f.b], " 的镜像" if f.mirror else "",
			" ｜ ".join([f.a, f.b].map(func(i): return LineupCode.write(RecordFiles.lineup_of(round.lineups[i]))))])
	if round.after.is_empty():
		print("  （没打到结算）")
		return
	print("  生命：%s" % "，".join(range(names.size()).filter(func(i): return round.lineups[i] or round.after[i].rank == 0 or round.outs.any(func(o): return o.seat == i))
		.map(func(i): return "%s %d" % [names[i], round.after[i].life])))
	for out in round.outs:
		print("  出局：%s，第 %d 名" % [names[out.seat], out.rank])


func _print_ranks(h: Dictionary) -> void:
	print("\n名次")
	for i in VersusRecord.ranking(h.seats):
		var s: Dictionary = h.seats[i]
		print("  %s  %s  生命 %d%s  %s" % ["第 %d 名" % s.rank if s.rank else "没出局", s.name, s.life, "，第 %d 回合出局" % s.out_turn if s.out_turn else "",
			LineupCode.write(RecordFiles.lineup_of(s.lineup))])
		print("        %s" % Versus.final_line(s))
