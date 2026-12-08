class_name RunConfig
extends RefCounted
## 对局设定（docs/plans/run-state.md 3.2）：一局开始时定下来、中途不变的东西。纯逻辑。
## 有经济规则、卡池、种子；冒险模式（AdventureRun）另有难度、回合表、对手库（docs/plans/adventure-logic.md 3.1）。
## 以后的挑战条件、天赋池、规则版本都加在这里。多人时所有玩家相同的东西放这里，每个玩家不同的放 RunState。
## 规则不直接读这里的经济规则：开局时 RunState 复制一份（按玩家存的数），以后天赋改的是那一份。

const ECONOMY_PATH := "res://data/economy.json"
const ADVENTURE_PATH := "res://data/adventure.json"
const OPPONENTS_PATH := "res://data/opponents.json"

## 经济规则（data/economy.json，字段见 data/README.md）；测试可以整个换成别的数
var economy: Dictionary
## 卡池：会进牌库、出现在商店里的牌（原卡 id），默认全部原卡
var cards: Array
## 种子：牌库、玩家、对手的随机数都从它来
var rng_seed: int
## 冒险模式的难度（data/adventure.json 的 difficulties 里的键）；不是冒险模式时为空
var difficulty := ""
## 这个难度的规则：{life, strong_gap, talent_comp, rounds, pack_groups}（字段见 data/README.md）；测试可以换成小的
var adventure := {}
## 对手库（data/opponents.json）：[{code, tier, system}]；测试可以换成小的
var opponents: Array = []


func _init(seed_value := 0, economy_rules := {}, card_ids := []) -> void:
	rng_seed = seed_value
	economy = economy_rules if economy_rules else load_economy()
	cards = card_ids if card_ids else CardDB.all().keys()


## 冒险模式一局的设定：正式的经济规则、全部原卡，读这个难度的回合表和对手库
static func for_adventure(seed_value: int, difficulty_name := "easy") -> RunConfig:
	var config := RunConfig.new(seed_value)
	config.difficulty = difficulty_name
	config.adventure = load_adventure(difficulty_name)
	config.opponents = load_opponents()
	return config


static func load_economy() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ECONOMY_PATH))


## 一个难度的规则，卡包的分组（pack_groups）并进来
static func load_adventure(difficulty_name: String) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ADVENTURE_PATH))
	var rules: Dictionary = data.difficulties[difficulty_name]
	rules.pack_groups = data.pack_groups
	rules.life = int(rules.life)
	rules.strong_gap = int(rules.strong_gap)
	for r in rules.rounds:
		r.tier = int(r.tier)
	return rules


static func load_opponents() -> Array:
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(OPPONENTS_PATH))
	for o in list:
		o.tier = int(o.tier)
	return list


## 一种牌在牌库里一共几张（按类型、星级查经济规则）
func copies(id: String) -> int:
	if not CardDB.has(id):
		return 0
	var c := CardDB.card(id)
	return int(economy.copies[c.type][c.star - 1])


## 开局的牌库：卡池里每种牌按类型、星级的张数
func full_pool() -> Dictionary:
	var counts := {}
	for id in cards:
		counts[id] = copies(id)
	return counts
