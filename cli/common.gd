## 命令行脚本共用的小工具（preload 进来用，不是一个命令）：胜平负和结束方式的中文、读文件的参数、对手是哪一种、对手的看法、
## 效果牌或卡牌的名字

## 一个回合的结果（"" 是还没打完）
const RESULTS := {"win": "胜", "draw": "平", "loss": "负", "": "（没打完）"}
## 一局怎么结束的（"" 是还在打）
const ENDS := {"out": "出局", "clear": "通关", "stop": "止步", "abandon": "放弃（没打完）", "": "正在打"}
## 对手的两类
const KINDS := {"meta": "均衡的", "built": "凑出来的"}


## 命令行给的文件：参数的第一个是运行命令的目录，第二个是文件（相对路径从那个目录算）；没给是 ""
static func path_arg(args: PackedStringArray) -> String:
	if args.size() < 2 or args[1] == "":
		return ""
	return args[1] if args[1].is_absolute_path() else args[0].path_join(args[1])


## 对手是精英、强的还是弱的
static func foe_kind(foe: Dictionary) -> String:
	return "精英" if foe.get("elite", "") else "强" if foe.strong else "弱"


## 对手的看法（当时玩家看得到多少）：全部是 ""，别的是"· 只看得到前一半"这样的一段
static func view_note(foe: Dictionary) -> String:
	return "" if foe.view == "all" else " · " + TranslationServer.translate("ui.difficulty.view_" + foe.view)


## 效果牌或卡牌的名字（当前语言；不认得的写原样）
static func name_of(id: String) -> String:
	if ItemDB.has(id):
		return ItemDB.item_name(id)
	return CardDB.card_name(id) if CardDB.has(id) else id
