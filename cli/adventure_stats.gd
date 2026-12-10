extends SceneTree
## 冒险模式的统计（just adventure-stats）：机器人（RunBot）按四种打法各打几百局（种子 1、2、3……），
## 打印每个回合的胜率、平均生命、平均金币，出局的回合的分布、通关和止步的比例、选强对手的比例。
## 四种打法：选对手（一直选弱的 / 打得过就选强的）× 花钱（照常花 / 存钱，留 30 金币吃满利息）。天赋都选第一张、不删；
## 事件用最简单的选法（RunBot.handle_event）。
## 机器人打得笨，这张表只看曲线的形状（哪里陡、哪里平），和"存钱打弱的"是不是稳赚，不当作真人的胜率。
## 规则见 docs/plans/adventure-logic.md 3.10。用法：just adventure-stats [局数，默认 200]

const PLANS := [
	["弱·花钱", RunBot.WEAK, 0],
	["强·花钱", RunBot.STRONG, 0],
	["弱·存钱", RunBot.WEAK, 30],
	["强·存钱", RunBot.STRONG, 30],
]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 200
	var rules := RunConfig.load_adventure("easy")
	var opponents := RunConfig.load_opponents()
	var talents := TalentDB.solo()
	var events := EventDB.all()
	var rounds: int = rules.rounds.size()
	print("冒险模式的统计：简单难度，%d 条命，%d 个回合；每种打法 %d 局（种子 1–%d）" % [rules.life, rounds, games, games])
	var started := Time.get_ticks_msec()
	var stats := []
	for plan in PLANS:
		stats.append(_play(plan, games, rules, opponents, talents, events))
	print("（用时 %.1f 秒）\n" % ((Time.get_ticks_msec() - started) / 1000.0))
	_print_rounds(stats, rules)
	_print_ends(stats, rounds, games)
	quit()


## 一种打法打 games 局，按回合记：打到这个回合的局数、胜平负、回合开始时的生命和金币、选了强的；怎么结束的
func _play(plan: Array, games: int, rules: Dictionary, opponents: Array, talents: Dictionary, events: Dictionary) -> Dictionary:
	var rounds: int = rules.rounds.size()
	var s := {"name": plan[0], "reached": [], "win": [], "draw": [], "life": [], "gold": [], "strong": [],
		"out": [], "clear": 0, "stop": 0, "wins": 0}
	for key in ["reached", "win", "draw", "life", "gold", "strong", "out"]:
		s[key].resize(rounds)
		s[key].fill(0)
	for game in games:
		var config := RunConfig.new(game + 1)
		config.difficulty = "easy"
		config.adventure = rules
		config.opponents = opponents
		config.talents = talents
		config.events = events
		var run := AdventureRun.new(config)
		var bot := RunBot.new(run.player)
		bot.pick_mode = plan[1]
		bot.reserve = plan[2]
		bot.on_fight = func(r: AdventureRun) -> void: s.strong[r.player.turn - 1] += 1 if r.foes[r.picked].strong else 0
		run.begin()
		while run.end == "":
			var r := run.player.turn - 1
			s.reached[r] += 1
			s.life[r] += run.player.life
			s.gold[r] += run.player.gold
			var out := bot.play_round(run)
			if not out.ok():
				push_error("%s 第 %d 局第 %d 回合：开不了战（%s）" % [plan[0], game + 1, r + 1, out.reason])
				break
			var result: String = run.results[-1]
			if result != "loss":
				s[result][r] += 1
		s.wins += run.results.count("win")
		match run.end:
			"out":
				s.out[run.player.turn - 1] += 1
			"clear", "stop":
				s[run.end] += 1
	return s


func _print_rounds(stats: Array, rules: Dictionary) -> void:
	print("每个回合（打到这个回合的局里）：胜率、平局、回合开始时的平均生命和金币、选强的比例")
	var head := "回合  档 "
	for s in stats:
		head += " | %-26s" % s.name
	print(head)
	for r in rules.rounds.size():
		var line := "%3d  %3d " % [r + 1, rules.rounds[r].tier]
		for s in stats:
			var n: int = s.reached[r]
			if n == 0:
				line += " | %-26s" % "—"
				continue
			line += " | 胜%3d%% 平%2d%% 命%4.1f 金%3d 强%3d%%" % [_pct(s.win[r], n), _pct(s.draw[r], n), s.life[r] / float(n),
				roundi(s.gold[r] / float(n)), _pct(s.strong[r], n)]
		print(line)


func _print_ends(stats: Array, rounds: int, games: int) -> void:
	print("\n结束：")
	for s in stats:
		var outs := []
		for r in rounds:
			if s.out[r]:
				outs.append("%d:%d" % [r + 1, s.out[r]])
		print("  %s：通关 %d%%、止步 %d%%、出局 %d%%，平均赢 %.1f 场；出局的回合（回合:局数）%s" % [s.name, _pct(s.clear, games),
			_pct(s.stop, games), _pct(games - s.clear - s.stop, games), s.wins / float(games), " ".join(outs) if outs else "—"])


func _pct(a: int, b: int) -> int:
	return roundi(100.0 * a / b) if b else 0
