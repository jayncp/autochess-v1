class_name RunConfig
extends RefCounted
## 对局设定（docs/plans/run-state.md 3.2）：一局开始时定下来、中途不变的东西。纯逻辑。
## 现在有经济规则、卡池、种子；以后的难度、挑战条件、天赋池、规则版本都加在这里。
## 规则不直接读这里的经济规则：开局时 RunState 复制一份（按玩家存的数），以后天赋改的是那一份。

const ECONOMY_PATH := "res://data/economy.json"

## 经济规则（data/economy.json，字段见 data/README.md）；测试可以整个换成别的数
var economy: Dictionary
## 卡池：会进牌库、出现在商店里的牌（原卡 id），默认全部原卡
var cards: Array
## 种子：牌库和玩家的随机数都从它来
var rng_seed: int


func _init(seed_value := 0, economy_rules := {}, card_ids := []) -> void:
	rng_seed = seed_value
	economy = economy_rules if economy_rules else load_economy()
	cards = card_ids if card_ids else CardDB.all().keys()


static func load_economy() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ECONOMY_PATH))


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
