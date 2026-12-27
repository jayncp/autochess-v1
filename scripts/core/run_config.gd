class_name RunConfig
extends RefCounted
## 对局设定：一局开始时定下来、中途不变的东西。纯逻辑。
## 有经济规则、卡池、种子；冒险模式（AdventureRun）另有难度、回合表、对手库、天赋和特殊事件的定义、这一局三次天赋的品质；
## 多人（VersusRun）另有人数、多人的规则、天赋的定义和品质。
## 以后的挑战条件、规则版本都加在这里。多人时所有玩家相同的东西放这里，每个玩家不同的放 RunState。
## 经济规则不进存档（读档时按现在的数），天赋改数走 RunState 的改数的条目，不改它。

const ECONOMY_PATH := "res://data/economy.json"
const ADVENTURE_PATH := "res://data/adventure.json"
const OPPONENTS_PATH := "res://data/opponents.json"
## 多人的规则的两个文件：从经济表导出的、手写的（字段不重名，读出来合成一份）
const VERSUS_PATHS := ["res://data/versus_economy.json", "res://data/versus.json"]
## 对手的两类：均衡的、凑出来的
const OPPONENT_KINDS := ["meta", "built"]

## 回合表文件读一次之后的内容（整数已经变回整数），只读：要改的拿 load_adventure 的副本
static var _adventure_file := {}
## 对手库读一次之后的内容（by_kind 排好的），只读
static var _opponents_file := {}
## 多人的规则读一次之后的内容，只读：要改的拿 load_versus 的副本
static var _versus_file := {}

## 经济规则（data/economy.json，字段见 data/README.md）；测试可以整个换成别的数
var economy: Dictionary
## 卡池：会进牌库、出现在商店里的牌（原卡 id），默认全部原卡
var cards: Array
## 种子：牌库、玩家、对手的随机数都从它来
var rng_seed: int
## 冒险模式的难度（data/adventure.json 的 difficulties 里的键）；不是冒险模式时为空
var difficulty := ""
## 这个难度的规则：{life, retries, share, harder, talent_comp, mask, rounds, pack_groups, talent_orders, diamonds, loss_gold}
## （字段见 data/README.md）；测试可以换成小的
var adventure := {}
## 对手库（data/opponents.json）：{meta: [...], built: [...]}，两类各自按强度分从低到高排好，每项 {code, rating, kind}；
## 只读（几局共用一份）。测试可以换成小的（by_kind）
var opponents := {}
## 天赋的定义：id -> 数据（TalentDB 的格式），每个玩家的天赋池就是这些；不是冒险模式时是空的。测试可以换成几条测试用的
var talents := {}
## 特殊事件的定义：id -> 数据（EventDB 的格式），事件的回合从这些里抽；不是冒险模式时是空的。测试可以换成几个测试用的
var events := {}
## 多人的规则（data/versus_economy.json 和 data/versus.json 合在一起，字段见 data/README.md）；不是多人时是空的。测试可以改
var versus := {}
## 多人一局几个人；不是多人时是 0
var players := 0
## 这一局三次天赋的品质（1 银、2 金、3 彩），开局时由流程从 talent_orders 里抽一种（AdventureRun、VersusRun）；玩家看不到
var talent_order: Array = []


func _init(seed_value := 0, economy_rules := {}, card_ids := []) -> void:
	rng_seed = seed_value
	economy = economy_rules if economy_rules else load_economy()
	cards = card_ids if card_ids else CardDB.all().keys()


## 冒险模式一局的设定：正式的经济规则、全部原卡，读这个难度的回合表、对手库，单人的天赋，特殊事件
static func for_adventure(seed_value: int, difficulty_name := "easy") -> RunConfig:
	var config := RunConfig.new(seed_value)
	config.difficulty = difficulty_name
	config.adventure = load_adventure(difficulty_name)
	config.opponents = load_opponents()
	config.talents = TalentDB.solo()
	config.events = EventDB.all()
	return config


## 多人一局的设定：正式的经济规则、全部原卡，多人的规则，多人的天赋（去掉规则里 no_talents 列的）；没有特殊事件
static func for_versus(seed_value: int, player_count := 8) -> RunConfig:
	var config := RunConfig.new(seed_value)
	config.players = player_count
	config.versus = load_versus()
	config.talents = TalentDB.multi()
	for id in config.versus.no_talents:
		config.talents.erase(id)
	return config


## 存着的一局（AdventureRun.to_dict 的结果）、对局记录的文件头：按里面的种子（写成文字）和难度现读这一局的设定
static func for_saved(info: Dictionary) -> RunConfig:
	return for_adventure(str(info.seed).to_int(), info.difficulty)


static func load_economy() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ECONOMY_PATH))


## 多人的规则（一份新的，可以改）
static func load_versus() -> Dictionary:
	if _versus_file.is_empty():
		for path in VERSUS_PATHS:
			_versus_file.merge(JsonIO.ints(JSON.parse_string(FileAccess.get_file_as_string(path))))
	return _versus_file.duplicate(true)


## 回合表里有没有这个难度
static func has_difficulty(difficulty_name: String) -> bool:
	return _adventure_data().difficulties.has(difficulty_name)


## 全部难度，从易到难（回合表文件里的先后）
static func difficulties() -> Array:
	return _adventure_data().difficulties.keys()


## 一个难度的规则（一份新的，可以改）：三档共用的回合表（rounds）、卡包的分组（pack_groups）、天赋品质的几种顺序（talent_orders）、
## 钻石（diamonds，通关给的换成这一档的数）、战斗没赢扣生命时给的金币（loss_gold）并进来
static func load_adventure(difficulty_name: String) -> Dictionary:
	var data := _adventure_data()
	var rules: Dictionary = data.difficulties[difficulty_name].duplicate(true)
	for key in ["rounds", "pack_groups", "talent_orders", "diamonds"]:
		rules[key] = data[key].duplicate(true)
	rules.loss_gold = data.loss_gold
	rules.diamonds.clear = data.diamonds.clear[difficulty_name]
	return rules


## 卡包的分组（回合表文件里的 pack_groups，事件的写法检查用；只读）
static func load_pack_groups() -> Dictionary:
	return _adventure_data().pack_groups


## 从几种卡包里抽一个：写的是分组（groups 里的）时在组里再抽，组里还可以是组（同一个写几遍就是多几成的机会）
static func draw_pack(options: Array, groups: Dictionary, rng: RandomNumberGenerator) -> String:
	var pick: String = options[rng.randi_range(0, options.size() - 1)]
	return draw_pack(groups[pick], groups, rng) if groups.has(pick) else pick


## 回合表文件（data/adventure.json）：第一次用时读，之后都用这一份
static func _adventure_data() -> Dictionary:
	if _adventure_file.is_empty():
		_adventure_file = JsonIO.ints(JSON.parse_string(FileAccess.get_file_as_string(ADVENTURE_PATH)))
	return _adventure_file


## 对手库（第一次用时读，之后都用这一份；只读）
static func load_opponents() -> Dictionary:
	if _opponents_file.is_empty():
		_opponents_file = by_kind(JSON.parse_string(FileAccess.get_file_as_string(OPPONENTS_PATH)))
	return _opponents_file


## 对手的列表（{code, rating, kind}）按类分开、各自按强度分从低到高排好（抽的时候二分）
static func by_kind(list: Array) -> Dictionary:
	var out := {}
	for kind in OPPONENT_KINDS:
		var part := list.filter(func(o): return o.kind == kind)
		part.sort_custom(func(a, b): return a.rating < b.rating)
		out[kind] = part
	return out


## 一种牌在牌库里一共几张（按类型、星级查经济规则）
func copies(id: String) -> int:
	if not CardDB.has(id) or CardDB.is_derived(id):
		return 0
	var c := CardDB.card(id)
	return int(economy.copies[c.type][c.star - 1])


## 开局的牌库：卡池里每种牌按类型、星级的张数
func full_pool() -> Dictionary:
	var counts := {}
	for id in cards:
		counts[id] = copies(id)
	return counts
