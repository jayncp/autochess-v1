extends SceneTree
## 多人的统计（just versus-stats）：全是人机打几百局（种子 1、2、3……），打印打了几个回合、每个名次出局的回合、平局、镜像、拍卖的成交价，
## 每回合各阶段的平均秒数、一局多少分钟（战斗的时长是假的，versus_common.gd；没有真人就没人点准备，备战走满，所以是上限）。
## 每个阶段核对全桌的牌；对不上、没打完都报出来。分给几个进程同时跑（一半的核心），结果和一个进程跑的一样。
## 用法：just versus-stats [局数，默认 200] [人数，默认 8]

const Versus := preload("res://cli/versus_common.gd")


## 收集的数：都是能直接相加、接起来的，几个进程各跑一段再合并
const EMPTY := {"turns": [], "minutes": [], "outs": {}, "battle": {}, "prices": {}, "build_s": 0.0, "auction_s": 0.0, "battle_s": 0.0,
	"fights": 0, "draws": 0, "tied": 0, "all_out": 0, "pairs": 0, "rematch": 0, "bad": []}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 4:  # 分出来的一段：局数、人数、第一个种子、结果写到哪
		var file := FileAccess.open(args[3], FileAccess.WRITE)
		file.store_string(JSON.stringify(_play(int(args[2]), int(args[0]), int(args[1]))))
		file.close()
		quit()
		return
	var games := int(args[0]) if args.size() > 0 else 200
	var players := int(args[1]) if args.size() > 1 else 8
	var began := Time.get_ticks_msec()
	var data := _play_split(games, players)
	_report(data, games, players, (Time.get_ticks_msec() - began) / 1000.0)
	quit(1 if data.bad else 0)


## 分给几个进程同时跑（一半的核心），合并结果；一段没跑完也算出错
func _play_split(games: int, players: int) -> Dictionary:
	var parts := clampi(OS.get_processor_count() / 2, 1, ceili(games / 5.0))
	var running := []
	for k in parts:
		var first := games * k / parts
		var path := OS.get_temp_dir().path_join("versus_stats_%d_%d.json" % [OS.get_process_id(), k])
		var count := games * (k + 1) / parts - first
		running.append([OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "res://cli/versus_stats.gd", "--", str(count), str(players), str(first + 1), path]), path])
	var data := EMPTY.duplicate(true)
	for part in running:
		while OS.is_process_running(part[0]):
			OS.delay_msec(100)
		var got = JSON.parse_string(FileAccess.get_file_as_string(part[1])) if FileAccess.file_exists(part[1]) else null
		if got == null:
			data.bad.append("有一段没跑完")
			continue
		DirAccess.remove_absolute(part[1])
		for key in data:
			if data[key] is Dictionary:
				for k in got[key]:
					data[key].get_or_add(k, []).append_array(got[key][k])
			else:
				data[key] += got[key]
	return data


## 种子 first 起的 count 局
func _play(first: int, count: int, players: int) -> Dictionary:
	var data := EMPTY.duplicate(true)
	for seed_value in range(first, first + count):
		var run := VersusRun.new(RunConfig.for_versus(seed_value, players), Versus.fake_seconds)
		var logs := run.begin()
		run.advance(0)
		var now := 0.0
		while run.phase != VersusRun.OVER and run.turn < 100:
			for e in logs:
				_note(data, run, e)
			var problem := Versus.count_problem(run)
			if problem:
				data.bad.append("种子 %d：%s" % [seed_value, problem])
			# 一次走到这个阶段结束（冻结在中间，顺带做掉）
			now += run.deadline - run.time
			logs = run.advance(now)
		if run.phase != VersusRun.OVER:
			data.bad.append("种子 %d：100 个回合没打完" % seed_value)
			continue
		data.turns.append(run.turn)
		data.minutes.append(run.time / 60)
		var ranks := run.seats.map(func(s): return s.rank)
		data.tied += 1 if ranks.any(func(r): return ranks.count(r) > 1) else 0
		data.all_out += 1 if run.alive().is_empty() else 0
		for seat in run.seats:
			if seat.out_turn:
				data.outs.get_or_add(str(seat.rank), []).append(seat.out_turn)
	return data


func _note(data: Dictionary, run: VersusRun, e: Dictionary) -> void:
	match e.type:
		"phase":
			data[{"build": "build_s", "battle": "battle_s"}.get(e.phase, "auction_s")] += e.seconds
			if e.phase == VersusRun.BATTLE:
				data.battle.get_or_add(str(run.turn), []).append(e.seconds)
				data.fights += run.fights.size()
				data.draws += run.fights.filter(func(f): return f.result == "draw").size()
		"award":
			data.prices.get_or_add(str(run.turn), []).append(e.price)
		"pairing":
			if run.history.size() > 1 and run.alive().size() > 3:
				data.pairs += e.pairs.size()
				data.rematch += e.pairs.filter(func(p): return p in run.history[-2].pairs).size()


func _report(data: Dictionary, games: int, players: int, used: float) -> void:
	for text in data.bad:
		printerr(text)
	print("多人的统计：%d 局，%d 人，全是人机（用时 %.1f 秒），出错 %d 处" % [games, players, used, data.bad.size()])
	if data.turns.is_empty():
		return
	print("回合数：%s" % _spread(data.turns))
	print("一局的分钟（没人点准备）：%s" % _spread(data.minutes))
	print("平均一局：备战 %.1f 分，拍卖 %.1f 分，战斗 %.1f 分" % [data.build_s / games / 60, data.auction_s / games / 60, data.battle_s / games / 60])
	print("平局 %.1f%%，有并列名次的 %d 局，最后一起出局的 %d 局；还有 4 人以上时，和上一回合打同一个人的 %d / %d 对" % [
		100.0 * data.draws / data.fights, data.tied, data.all_out, data.rematch, data.pairs])
	_table("每个名次出局的回合：", "  第 %s 名：%s（%d 个）", data.outs)
	_table("战斗阶段的秒数（假的时长）：", "  第 %s 回合：%s（%d 局）", data.battle)
	_table("拍卖付的价：", "  第 %s 回合：%s（%d 张）", data.prices)


func _table(title: String, line: String, lists: Dictionary) -> void:
	print(title)
	var keys := lists.keys()
	keys.sort_custom(func(a, b): return int(a) < int(b))
	for key in keys:
		print(line % [key, _spread(lists[key]), lists[key].size()])


func _spread(list: Array) -> String:
	list.sort()
	var mean: float = list.reduce(func(a, b): return a + b, 0.0) / list.size()
	return "平均 %.1f，最少 %.0f，P10 %.0f，中位 %.0f，P90 %.0f，最多 %.0f" % [mean, list[0], list[list.size() / 10], list[list.size() / 2],
		list[int(list.size() * 0.9)], list[-1]]
