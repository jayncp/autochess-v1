extends SceneTree
## 冒险模式的对局记录（just run-record <文件>，docs/plans/run-record.md）：打印这一局的概要（文件头、每回合一段），
## 版本和数据指纹都和现在的游戏一样时重演一遍（RunRecord.replay）：每回合核对开始时的状态、每次开战的结果，对不上就停下来报是第几回合。
## 文件是 .json.gz（打完的）或 .json（正在打的 current.json）。重演对不上时退出码是 1。
## 用法：just run-record <文件>（相对路径从运行命令的目录算）

const RESULTS := {"win": "胜", "draw": "平", "loss": "负", "": "（没打完）"}
const ENDS := {"out": "出局", "clear": "通关", "stop": "止步", "abandon": "放弃（没打完）", "": "正在打"}
const WHY := {"format": "记录格式的版本不一样", "battle": "战斗规则的版本不一样", "state": "对局状态的版本不一样",
	"content": "有现在没有的内容来源", "empty": "一个回合都没有", "mixed": "中途换过数据", "data": "数据和现在的不一样"}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args[1] == "":
		print("用法：just run-record <文件>")
		quit(2)
		return
	var path: String = args[1] if args[1].is_absolute_path() else args[0].path_join(args[1])
	var record := RunRecord.read(path)
	if record.is_empty():
		printerr("读不了这个文件（没有、不是对局记录）：%s" % path)
		quit(2)
		return
	print("对局记录：%s\n" % path)
	_print_header(record, RunRecord.kept(path))
	for round in record.rounds:
		_print_round(round)
	print("")
	var why := RunRecord.replayable(record)
	if why:
		print("不能重演：%s%s" % [WHY.get(why, why), _versions(record.header) if why in ["battle", "state", "format"] else ""])
		quit(0)
		return
	var replayed := RunRecord.replay(record)
	if replayed.ok:
		print("重演：%d 个回合开始时的状态、%d 次开战的结果都对上了%s" % [replayed.rounds, replayed.battles,
			"，结束的方式一样" if record.header.end in ["out", "clear", "stop"] else ""])
		quit(0)
	else:
		print("重演：第 %d 回合对不上：%s" % [replayed.turn, replayed.reason])
		quit(1)


func _print_header(record: Dictionary, keep: bool) -> void:
	var h: Dictionary = record.header
	var sources: Array = h.content.map(func(c): return "%s %s（数据 %s）" % [c.name, c.version, c.fingerprint])
	print("记录格式 %s · 游戏 %s · 战斗规则 %s · 对局状态 %s · 内容：%s" % [h.format, h.game_version, h.battle_version, h.state_version,
		"、".join(sources)])
	var rounds: Array = record.rounds
	var last: int = rounds[-1].turn if rounds else 0
	var wins := rounds.filter(func(r): return r.result == "win").size()
	var marks := []
	if h.debug:
		marks.append("用过调试入口")
	if keep:
		marks.append("留着")
	print("%s · 难度 %s · 种子 %s · %s · %s → %s" % [tr("ui.menu.adventure") if h.mode == "adventure" else h.mode, h.difficulty, h.seed,
		"手机" if h.platform == "mobile" else "PC", h.started.replace("T", " "), h.ended.replace("T", " ") if h.ended else "（没结束）"])
	print("%s · 记到第 %d 回合（%s）· 赢了 %d 场%s" % [ENDS.get(h.end, h.end), last,
		"从第 1 回合记起" if rounds and rounds[0].turn == 1 else "从第 %d 回合记起" % rounds[0].turn if rounds else "没有回合",
		wins, " · " + "、".join(marks) if marks else ""])
	var prints := RunRecord.fingerprints(record)
	if prints.size() > 1:
		print("中途换过数据：%s" % " → ".join(prints))
	print("现在的游戏：%s，数据 %s" % [GameVersion.number(), GameVersion.fingerprint()])


func _print_round(round: Dictionary) -> void:
	var picked: int = round.picked
	var foe := ""
	if picked >= 0:
		var f: Dictionary = round.foes[picked]
		foe = "选了%s的（第 %d 档 · %s · 卡包 %s）" % ["强" if f.strong else "弱", f.tier, f.system, _name(f.pack)]
	else:
		foe = "还没选对手"
	var again := []
	if round.rewinds:
		again.append("调整阵容 %d 次" % round.rewinds)
	if round.retries:
		again.append("重来这回合 %d 次" % round.retries)
	var result: String = RESULTS.get(round.result, round.result) + ("（调试的结果，没开战）" if round.get("debug", false) else "")
	print("\n第 %d 回合：%s→ %s%s" % [round.turn, foe, result, "；" + "、".join(again) if again else ""])
	var a: Dictionary = round.at_start
	var b: Dictionary = round.at_battle
	if b:
		print("  开始 → 开战：金币 %d → %d · 等级 %d → %d · 经验 %d → %d · 生命 %d" % [a.gold, b.gold, a.level, b.level, a.xp, b.xp, a.life])
	else:
		print("  开始：金币 %d · 等级 %d · 经验 %d · 生命 %d" % [a.gold, a.level, a.xp, a.life])
	if round.talents:
		print("  天赋：%s" % "；".join(round.talents.map(func(id): return TalentDB.desc(id) if TalentDB.has(id) else id)))
	if round.packs:
		print("  卡包：%s" % "、".join(round.packs.map(func(p): return "%s 选了 %s" % [_name(p.item), _name(p.card)])))
	if round.lineup:
		print("  阵容：%s" % LineupCode.write(RunRecord.lineup_of(round.lineup)))
	print("  操作 %d 步，开战 %d 次，数据 %s" % [round.ops.size(), round.battles.size(), round.fingerprint])


func _versions(h: Dictionary) -> String:
	return "（记录：格式 %s、战斗规则 %s、对局状态 %s；现在：%d、%d、%d）" % [h.format, h.battle_version, h.state_version,
		RunRecord.FORMAT, BattleSim.VERSION, RunState.VERSION]


func _name(id: String) -> String:
	if ItemDB.has(id):
		return ItemDB.item_name(id)
	return CardDB.card_name(id) if CardDB.has(id) else id
