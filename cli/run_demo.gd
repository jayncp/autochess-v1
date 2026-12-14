extends SceneTree
## 冒险模式一局的演示（just run-demo）：固定的种子、正式的数据，机器人（RunBot）从第 1 回合打到通关或出局。
## 每一步打印操作、发生了什么和之后的金币、等级、生命：进入回合（发钱、利息、商店、两个对手和卡包、天赋的回合摆出的 6 张、
## 事件的回合摆出的两个事件）、选天赋、天赋触发了什么、选事件和办了什么、开卡包和选哪张、买卖摆阵、选哪个对手、战斗结果、
## 结算（财富、生命、卡包进手牌）；
## 回合开始和开战前打印商店、手牌、队列。
## 规则见 docs/design/adventure.md。
## 中途（第 rounds/2 回合开始时）存一次档（经过 JSON）读回来，接着用同样的打法打，最后核对和不存读的那一局逐项相同。
## 用法：just run-demo [种子] [回合数（默认打完）] [strong（打得过就选强的；默认一直选弱的）] [难度（easy、medium、hard；默认 easy）]

const Common := preload("res://cli/common.gd")
const QUALITY := {1: "银", 2: "金", 3: "彩"}

var run: AdventureRun
var bot: RunBot
var _step := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := int(args[0]) if args.size() > 0 else 1
	var levels := Array(args).filter(func(a): return RunConfig.has_difficulty(a))
	var difficulty: String = levels[0] if levels else "easy"
	run = AdventureRun.new(RunConfig.for_adventure(seed_value, difficulty))
	var rounds := int(args[1]) if args.size() > 1 else run.rounds()
	bot = RunBot.new(run.player, _do)
	bot.on_fight = func(_r: AdventureRun) -> void: _print_board()
	bot.pick_mode = RunBot.STRONG if "strong" in args else RunBot.WEAK
	print("冒险模式的演示：种子 %d，%s难度，%d 条命，最多 %d 个回合；选对手：%s" % [seed_value, tr("ui.records.difficulty_" + difficulty),
		run.player.max_life, rounds,
		"打得过就选强的" if bot.pick_mode == RunBot.STRONG else "一直选弱的"])
	print("（对手库 %d 套，正式的经济规则，全部 %d 种原卡，天赋 %d 条；这一局三次天赋的品质：%s）" % [run.config.opponents.meta.size()
		+ run.config.opponents.built.size(),
		run.config.cards.size(), run.config.talents.size(), "、".join(run.config.talent_order.map(func(q): return QUALITY[q]))])
	print("\n========== 第 1 回合 ==========")
	_do("开局，进入第 1 回合", run.begin())
	var copy: AdventureRun
	var copy_bot: RunBot
	var save_at := maxi(2, rounds / 2)
	while run.end == "" and run.player.turn <= rounds:
		if copy == null and run.player.turn == save_at:
			var data = JSON.parse_string(JSON.stringify(run.to_dict()))
			copy = AdventureRun.from_dict(data, RunConfig.for_adventure(seed_value, difficulty))
			copy_bot = RunBot.new(copy.player)
			copy_bot.pick_mode = bot.pick_mode
			print("\n  【存档】第 %d 回合开始时存一次（经过 JSON）读回来，之后用同样的打法再打一遍，最后核对" % save_at)
		_play_round(run, bot, true)
		if copy:
			_play_round(copy, copy_bot, false)
	print("\n========== 结束 ==========")
	var info := run.summary()
	var ending: String = {"": "停在第 %d 回合（没打完）" % info.turn, "out": "出局（第 %d 回合）" % info.turn,
		"clear": "通关", "stop": "止步第 %d 回合" % info.turn}[info.end]
	print("%s；赢了 %d 场，生命 %d/%d" % [ending, info.wins, info.life, info.max_life])
	print("每个回合：%s" % " ".join(info.results.map(func(r): return Common.RESULTS[r])))
	print("拿到的天赋：%s" % ("；".join(info.talents.map(func(id): return TalentDB.desc(id))) if info.talents else "（没有）"))
	print("最后的阵容：%s" % LineupCode.write(info.lineup))
	var gems: Dictionary = info.diamonds
	print("钻石：进度 %d、强对手 %d、通关 %d，合计 %d" % [gems.progress, gems.strong, gems.clear, run.diamond_total()])
	if copy:
		var same: bool = _json(copy.to_dict()) == _json(run.to_dict()) and copy.end == run.end and copy.results == run.results
		print("中途存读：%s" % ("接着打的结果和不存读的逐项相同" if same else "不一样！"))
	quit()


## 一个回合（RunBot.play_round）：开卡包、运营、选对手，开战，结算（进入下一回合）；出声的那一局先打印对手，开战前打印阵容（on_fight），
## 每一步由机器人的 on_step 打印
func _play_round(r: AdventureRun, b: RunBot, loud: bool) -> void:
	if loud:
		_print_foes()
	var settled := b.play_round(r)
	if loud and settled.ok() and r.end == "":
		print("\n========== 第 %d 回合 ==========" % r.player.turn)


# ---- 打印 ----

func _do(label: String, out: RunState.Outcome) -> void:
	_step += 1
	print("\n%d. %s" % [_step, label])
	if not out.ok():
		print("  没做成：%s" % out.reason)
		return
	for e in out.events:
		var text := _event(e)
		if text:
			print("  · " + text)
	var s := run.player
	var level := "%d 级（经验 %d/%d）" % [s.level, s.xp, s.xp_needed()] if s.level < RunState.MAX_LEVEL else "%d 级（满级）" % s.level
	print("  金币 %d · %s · 利息 %d · 生命 %d/%d" % [s.gold, level, s.interest(), s.life, s.max_life])


func _event(e: Dictionary) -> String:
	match e.type:
		"round":
			return "进入第 %d 回合" % e.turn
		"interest":
			return "利息 +%d" % e.gold
		"income":
			return "每回合的金币 +%d" % e.gold
		"xp":
			return "经验 +%d" % e.amount
		"level_up":
			var why: String = {"xp": "经验够了", "buy": "花 %d 金币" % e.cost, "item": "快速升级"}[e.source]
			return "升到 %d 级（%s）" % [e.level, why]
		"free_refreshes":
			return "免费刷新 +%d（现在 %d 次）" % [e.count, run.player.free_refreshes]
		"refresh":
			var how: String = {"auto": "进入回合，不收钱", "manual": "花 %d 金币" % e.cost, "free": "用了一次免费刷新",
				"talent": "天赋刷的"}[e.source]
			return "商店换一批（%s）" % how
		"lock":
			return "锁定商店" if e.locked else "解锁商店"
		"buy":
			return "买了商店第 %d 格的 %s，花 %d 金币" % [e.slot + 1, Common.name_of(e.card), e.cost]
		"sell":
			return "卖了%s的 %s，得 %d 金币" % [_place(e.from), Common.name_of(e.card), e.price]
		"gain":
			return "得到 %s，放在%s" % [Common.name_of(e.card), _place(e.to)]
		"lose":
			return "失去%s的 %s" % [_place(e.from), Common.name_of(e.card)]
		"unequip":
			return "装备 %s 从%s回到%s" % [Common.name_of(e.card), _place(e.from), _place(e.to)]
		"move":
			return "%s：%s → %s" % [Common.name_of(e.card), _place(e.from), _place(e.to)]
		"equip":
			return "装备 %s 装到%s的角色身上" % [Common.name_of(e.card), _place(e.at)]
		"awaken":
			return "三张合成 %s，落在%s" % [Common.name_of(e.card), _place(e.at)]
		"use":
			if e.has("cards"):
				return "打开%s的 %s，摆出：%s" % [_place(e.from), Common.name_of(e.card), "、".join(e.cards.map(_star_name))]
			if e.has("at"):
				return "用了%s的 %s，对着%s的 %s" % [_place(e.from), Common.name_of(e.card), _place(e.at), Common.name_of(run.player.item_at(e.at).get("card", ""))]
			return "用了%s的 %s" % [_place(e.from), Common.name_of(e.card)]
		"replace":
			return "%s的 %s 换成 %s" % [_place(e.at), Common.name_of(e.old), Common.name_of(e.card)]
		"choose":
			if e.kind == "talent":
				return "选了第 %d 个位置的天赋，其余放回天赋池" % (e.index + 1)
			if e.kind == "event" and not e.has("card"):
				return "选了事件：%s" % EventDB.event_name(e.event)
			return "选了第 %d 张 %s，其余放回牌库" % [e.index + 1, Common.name_of(e.card)]
		"offer":
			if e.kind == "pick":
				return "天赋摆出：%s，选 1 张" % "、".join(e.cards.map(_star_name))
			if e.kind == "swap":
				return "置换摆出：%s，选 1 张换掉它" % "、".join(e.cards.map(_star_name))
			if e.kind == "event" and e.has("events"):
				return "摆出两个事件：%s" % "、".join(e.events.map(EventDB.event_name))
			if e.kind == "event":
				return "事件摆出：%s，选 1 张" % "、".join(e.cards.map(_star_name))
			var lines := ["第 %d 次天赋（%s色），摆出 6 张：" % [e.stage, QUALITY[e.quality]]]
			for i in e.slots.size():
				var slot: Array = e.slots[i]
				lines.append("    位置 %d：%s%s" % [i + 1, TalentDB.desc(slot[0]) if slot else "（空）",
					"（下面盖着：%s）" % TalentDB.desc(slot[1]) if slot.size() > 1 else ""])
			return "\n".join(lines)
		"discard":
			return "删掉第 %d 个位置的天赋" % (e.index + 1)
		"talent":
			var giver := ""
			match e.source.get("kind", ""):
				"talent":
					giver = TalentDB.desc(e.source.id)
				"event":
					giver = EventDB.event_name(e.source.id)
				"debug":
					giver = "调试"
			return "拿到天赋：%s%s" % [TalentDB.desc(e.talent), "（%s给的）" % giver if giver else ""]
		"trigger":
			return "天赋触发：%s" % TalentDB.desc(e.talent)
		"gold":
			return "金币 %+d" % e.gold
		"take":
			return "从商店第 %d 格拿走 %s（不花钱）" % [e.slot + 1, Common.name_of(e.card)]
		"talent_quality":
			return "第 %d 次天赋的品质变成%s色" % [e.stage, QUALITY[e.quality]]
		"tag":
			return "%s的 %s：%s" % [_place(e.at), Common.name_of(e.card), CardTags.text(e.tag)]
		"foes":
			return "抽了两个对手和各自的卡包"
		"pick":
			return "选定%s的对手" % ("强" if run.foes[e.foe].strong else "弱")
		"battle":
			var text: String = {"win": "赢了", "draw": "平局", "loss": "输了"}[e.result]
			return text + ("，财富 %d 金币（结算时给）" % e.fortune if e.fortune else "")
		"result":
			return ""
		"fortune":
			return "财富的金币 +%d" % e.gold
		"life":
			return "生命 %d → %d%s" % [e.life - e.change, e.life, "，上限 %d" % e.max_life if e.has("max_life") else ""]
		"event_step":
			var on := "，对着%s" % "、".join(e.at.map(_place)) if e.at else ""
			return "办事件 %s%s%s%s" % [EventDB.event_name(e.event), _option_name(e.event, e.option), on, "，花 %d 金币" % e.cost if e.cost else ""]
		"event_end":
			return "事件 %s %s" % [EventDB.event_name(e.event), {"done": "办完了", "skip": "放弃了"}[e.end]]
		"end":
			return {"out": "生命到 0，出局", "clear": "打赢最后一个回合，通关", "stop": "最后一个回合没打赢，结束这一局"}[e.end]
	return str(e)


func _print_foes() -> void:
	print("  这个回合的对手（回合表的目标分：弱 %.2f、强 %.2f；天赋的补偿 %+.2f 分）：" % [run.round_info().weak, run.round_info().strong,
		run.talent_shift()])
	for i in run.foes.size():
		var foe: Dictionary = run.foes[i]
		var reward := "精英的奖励" if foe.get("elite", "") else Common.name_of(foe.pack) + ("、%d 金币" % foe.gold if foe.gold else "")
		print("    %s · %.2f 分 · %s%s · 赢了给 %s：%s" % [Common.foe_kind(foe), foe.rating, Common.KINDS[foe.kind], Common.view_note(foe),
			reward, LineupCode.write(AdventureRun.lineup_of(foe.code))])


func _print_board() -> void:
	var s := run.player
	var shop := []
	for id in s.shop:
		shop.append(_star_name(id) if id != "" else "（空）")
	print("  商店：%s" % " | ".join(shop))
	print("  手牌：%s" % ("、".join(s.hand.map(_item)) if s.hand else "（空）"))
	print("  阵容：%s" % (LineupCode.write(s.lineup()) if s.lineup() else "（空）"))


## 事件的第 option 个选项的名字（前面带冒号）；只有一种做法的是 ""
func _option_name(event: String, option: int) -> String:
	var options: Array = EventDB.event(event).get("options", [])
	return "：" + TranslationServer.translate("event_option.%s.%s" % [event, options[option].id]) if option < options.size() else ""


func _place(at: Array) -> String:
	var equip := "身上的装备" if at.size() > 2 else ""
	match at[0]:
		RunState.HAND:
			return "手牌第 %d 张%s" % [at[1] + 1, equip]
		RunState.LINEUP:
			return "卡位第 %d 格%s" % [at[1] + 1, equip]
	return "商店第 %d 格" % (at[1] + 1)


func _star_name(id: String) -> String:
	return "%s %d★" % [Common.name_of(id), CardDB.card(id).star]


func _item(item: Dictionary) -> String:
	var text := Common.name_of(item.card)
	return text + "+" + Common.name_of(RunState.equip_id(item)) if RunState.equip_id(item) else text


func _json(data: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(data))
