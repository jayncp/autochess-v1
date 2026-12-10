extends SceneTree
## 构造对局（just run-build <脚本.json>，docs/plans/debug-tools.md 第 6 节）：按脚本跑一局（RunBuild，脚本的写法见它的开头），
## 写成一份对局记录放进玩家的对局记录目录（user://records/adventure/）、标上"留着"，打印文件的位置和每个回合的概要。
## 哪一步没做成就停下，报是第几步、为什么，不写文件（退出码 1）；读不了脚本退出码 2。
## 用法：just run-build <脚本.json>（相对路径从运行命令的目录算；tests/builds/ 里有几份）

const RESULTS := {"win": "胜", "draw": "平", "loss": "负", "": "（没打完）"}
const ENDS := {"out": "出局", "clear": "通关", "stop": "止步", "abandon": "停在回合里（没打完）"}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args[1] == "":
		print("用法：just run-build <脚本.json>")
		quit(2)
		return
	var path: String = args[1] if args[1].is_absolute_path() else args[0].path_join(args[1])
	var script = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not script is Dictionary:
		printerr("读不了这个脚本（没有、不是 JSON 的对象）：%s" % path)
		quit(2)
		return
	var built := RunBuild.run(script)
	if not built.ok:
		printerr("第 %d 步没做成：%s" % [built.step, built.reason] if built.step else "脚本不对：%s" % built.reason)
		quit(1)
		return
	var record: Dictionary = built.record.data
	var file := RunRecord.store_kept(record)
	if file == "":
		printerr("对局记录写不成")
		quit(1)
		return
	print("构造对局：%s（种子 %s，%s）" % [record.header.built, record.header.seed, ENDS.get(record.header.end, record.header.end)])
	print("对局记录：%s（标了留着）\n" % ProjectSettings.globalize_path(file))
	for round in record.rounds:
		_print_round(round)
	var adventure: AdventureRun = built.run
	print("\n停下时：第 %d 回合，金币 %d，%d 级，生命 %d/%d%s" % [adventure.player.turn, adventure.player.gold, adventure.player.level,
		adventure.player.life, adventure.player.max_life, _waiting(adventure)])
	print("详细的概要和重演：just run-record \"%s\"" % ProjectSettings.globalize_path(file))
	quit(0)


func _print_round(round: Dictionary) -> void:
	var picked: int = round.picked
	var foe: String = ("选了%s的" % ("精英" if round.foes[picked].get("elite", "") else "强" if round.foes[picked].strong else "弱")) if picked >= 0 else "还没选对手"
	var marks := []
	if round.get("debug", false):
		marks.append("调试的结果，没开战")
	if round.talents:
		marks.append("天赋 " + "、".join(round.talents))
	if round.event.event != "":
		marks.append("事件 %s%s" % [EventDB.event_name(round.event.event), "（没办完）" if round.event.end == "" else ""])
	elif round.event.offer:
		marks.append("事件摆出 %s" % "、".join(round.event.offer.map(EventDB.event_name)))
	var a: Dictionary = round.at_start
	print("第 %d 回合：%s → %s；开始时金币 %d、%d 级、生命 %d；操作 %d 步%s" % [round.turn, foe, RESULTS.get(round.result, round.result),
		a.gold, a.level, a.life, round.ops.size(), "；" + "；".join(marks) if marks else ""])


## 停下时还有什么等着处理
func _waiting(adventure: AdventureRun) -> String:
	var state := adventure.player
	if state.talent_offer():
		return "，天赋没选"
	if state.event_offer():
		return "，事件%s" % ("没选（%s）" % "、".join(state.event_offer().offer.map(EventDB.event_name)) if state.event_offer().event == "" \
			else " %s 没办完" % EventDB.event_name(state.event_offer().event))
	if state.card_offer():
		return "，有待选的牌"
	return "，选了对手" if adventure.picked >= 0 else ""
