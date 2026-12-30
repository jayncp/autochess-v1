## 命令行脚本共用的小工具（preload 进来用，不是一个命令）：胜平负和结束方式的中文、为什么不能重演、读文件的参数、对手是哪一种、对手的看法、
## 效果牌或卡牌的名字

## 一个回合的结果（"" 是还没打完）
const RESULTS := {"win": "胜", "draw": "平", "loss": "负", "": "（没打完）"}
## 一局怎么结束的（"" 是还在打）
const ENDS := {"out": "出局", "clear": "通关", "stop": "止步", "over": "打完了", "abandon": "放弃（没打完）", "": "正在打"}
## 为什么不能重演（RunRecord、VersusRecord 的 replayable）
const NO_REPLAY := {"battle": "战斗规则的版本不一样", "state": "对局状态的版本不一样",
	"content": "有现在没有的内容来源", "empty": "一个回合都没有", "mixed": "中途换过数据", "data": "数据和现在的不一样"}
## 对手的两类
const KINDS := {"meta": "均衡的", "built": "凑出来的"}
## 对手是哪一种（AdventureRun.foe_kind）
const TIERS := {"weak": "弱", "strong": "强", "elite": "精英", "boss": "首领"}


## 命令行给的文件：参数的第一个是运行命令的目录，第二个是文件（相对路径从那个目录算）；没给是 ""
static func path_arg(args: PackedStringArray) -> String:
	if args.size() < 2 or args[1] == "":
		return ""
	return args[1] if args[1].is_absolute_path() else args[0].path_join(args[1])


## 不能重演的一句；版本不一样时写出记录的和现在的
static func no_replay(why: String, header: Dictionary) -> String:
	return "不能重演：%s%s" % [NO_REPLAY.get(why, why), "（记录：战斗规则 %s、对局状态 %s；现在：%d、%d）" % [header.battle_version, header.state_version,
		BattleSim.VERSION, RunState.VERSION] if why in ["battle", "state"] else ""]


## 对手是首领、精英、强的还是弱的（AdventureRun.foe_kind）
static func foe_kind(foe: Dictionary) -> String:
	return TIERS[AdventureRun.foe_kind(foe)]


## 对手身上带着的：卡包和金币（弱的、强的），精英的奖励，首领（给不给按结果，见 pay_text）
static func foe_offer(foe: Dictionary) -> String:
	match AdventureRun.foe_kind(foe):
		"boss":
			return "首领"
		"elite":
			return "精英的奖励"
	return "卡包 %s%s" % [name_of(foe.pack), "、%d 金币" % foe.gold if foe.gold else ""]


## 结算给什么、扣什么（AdventureRun.payout 的结果）写成一句，如"2★ 包、4 金币""生命 −1、7 金币""通关"
static func pay_text(pay: Dictionary) -> String:
	var parts := []
	if pay.end != "":
		parts.append(ENDS[pay.end])
	if pay.reward:
		parts.append("精英的奖励")
	if pay.pack != "":
		parts.append(name_of(pay.pack))
	if pay.gold:
		parts.append("%d 金币" % pay.gold)
	if pay.life:
		parts.append("生命 −%d" % pay.life)
	if pay.comp:
		parts.append("%d 金币" % pay.comp)
	return "、".join(parts) if parts else "什么都没有"


## 一个对手赢了、没赢（选继续）各给什么（AdventureRun.payout）
static func foe_reward(run: AdventureRun, foe: Dictionary) -> String:
	return "赢了：%s；没赢：%s" % [pay_text(run.payout(foe, "win")), pay_text(run.payout(foe, "loss"))]


## 对手的看法（当时玩家看得到多少）：全部是 ""，别的是"· 只看得到前一半"这样的一段
static func view_note(foe: Dictionary) -> String:
	return "" if foe.view == "all" else " · " + TranslationServer.translate("ui.difficulty.view_" + foe.view)


## 效果牌或卡牌的名字（当前语言；不认得的写原样）
static func name_of(id: String) -> String:
	if ItemDB.has(id):
		return ItemDB.item_name(id)
	return CardDB.card_name(id) if CardDB.has(id) else id
