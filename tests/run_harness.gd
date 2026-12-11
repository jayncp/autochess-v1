extends RefCounted
## 逻辑测试（对局状态、冒险模式、对局记录、天赋、加成的标签、效果牌、特殊事件、调试工具）共用的最底下一层：
## 记失败（失败信息的前缀按文件分）、数组数，小的经济规则和小卡池，摆牌、张数守恒，换对局记录的目录。
## 各测试文件还是一条继承链（run_state_tests ← adventure_tests ← talent_tests ← …，run_state_tests ← run_record_tests ← event_tests），
## 链上各自的辅助留在各自的文件里；两条分支都要用的放在这里。由 run_tests.gd 调用各文件的 run()。

const TestFiles := preload("res://tests/test_files.gd")

## 小的经济规则：1 级只出 1★，2 级 1★、2★ 各半，3 级只出 3★；商店 2 个角色格、1 个装备格
const ECONOMY := {
	"odds": [[1, 0, 0, 0, 0], [0.5, 0.5, 0, 0, 0], [0, 0, 1, 0, 0], [0, 0, 0, 1, 0], [0, 0, 0, 0, 1], [0.2, 0.2, 0.2, 0.2, 0.2], [0.2, 0.2, 0.2, 0.2, 0.2]],
	"slots": [2, 3, 3, 4, 5, 6, 7],
	"xp": [2, 4, 6, 8, 10, 12],
	"copies": {"character": [3, 2, 2, 2, 1], "equipment": [3, 2, 2, 2, 1]},
	"shop": {"character": 2, "equipment": 1},
	"start_gold": 5,
	"round_gold": 4,
	"round_xp": 2,
	"refresh": 1,
	"sell": 1,
	"interest_step": 10,
	"interest_cap": 2,
}
## 小卡池：1★ 角色两种、2★、3★ 角色各一种，1★、2★ 装备各一种
const CARDS := ["tiger", "soldier", "tiger_man", "minotaur", "lionheart", "venom_sac"]

var failures: Array[String] = []
var _groups := 0
## 失败信息的前缀（[文件名]），各文件的 _init 给
var _prefix: String
## 对局记录写在这个进程的临时目录里（_use_records 设，用到记录的测试才有）
var records_dir := ""
var _dir_before := ""


func _init(prefix: String) -> void:
	_prefix = prefix


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(_prefix + label)


func _same(actual: Variant, expected: Variant, label: String) -> void:
	if var_to_str(actual) != var_to_str(expected):
		failures.append(_prefix + "%s：%s，应为 %s" % [label, var_to_str(actual), var_to_str(expected)])


## 经过一次 JSON（数都变成浮点），比较存档的内容用
func _json(data: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(data))


func _types(events: Array) -> Array:
	return events.map(func(e): return e.type)


## events 里某种事的数（按 key 取）
func _values(events: Array, type: String, key: String) -> Array:
	return events.filter(func(e): return e.type == type).map(func(e): return e[key])


func _state(seed_value := 1, economy := ECONOMY, cards := CARDS) -> RunState:
	var state := RunState.new(RunConfig.new(seed_value, economy.duplicate(true), cards))
	state.start_round()
	return state


## 一张牌（RunState 里的一项），equip 是带的装备的 id
func _item(card: String, equip := "") -> Dictionary:
	var item := RunState.new_item(card)
	if equip != "":
		item.equip = RunState.new_item(equip)
	return item


## 手里放上指定的牌（从牌库拿出），张数守恒
func _deal(state: RunState, hand: Array, lineup := {}) -> void:
	for item in hand + lineup.values():
		if not CardDB.has(item.get("card", "")):
			continue
		state.pool.take(CardDB.base_id(item.card), 3 if CardDB.is_awakened(item.card) else 1)
		if RunState.equip_id(item):
			state.pool.take(RunState.equip_id(item))
	state.hand = hand.duplicate(true)
	for k in lineup:
		state.lineup_slots[k] = lineup[k].duplicate()


## 把场上换成 ids（几种不同的，从牌库拿、不够就欠着，放得下几个放几个）；场上原来的和手牌里的牌放回牌库，效果牌留着
func _field(state: RunState, ids: Array) -> void:
	for i in RunState.LINEUP_SIZE:
		if state.lineup_slots[i]:
			state._lose([RunState.LINEUP, i], CardPool.RETURN)
	for i in range(state.hand.size() - 1, -1, -1):
		if not ItemDB.has(state.hand[i].card):
			state._lose([RunState.HAND, i], CardPool.RETURN)
	for i in mini(ids.size(), state.slots()):
		state.gain(ids[i])
		state.drop([RunState.HAND, state.hand.size() - 1], [RunState.LINEUP, i])


## 商店摆上指定的牌（先把原来的放回牌库，再从牌库拿出），张数守恒
func _stock_shop(state: RunState, ids: Array) -> void:
	for id in state.shop:
		if id != "":
			state.pool.put(id)
	for id in ids:
		if id != "":
			state.pool.take(id)
	state.shop = ids.duplicate()


## 张数守恒：牌库（含负数）+ 这一局移除的 + 商店 + 摆出来等着选的 + 手里的（觉醒算 3 张，带的装备也算）等于开局的总数；
## 效果牌、衍生卡（成长装备）不在牌库里，不算
func _conserved(state: RunState, label: String) -> void:
	var count := {}
	for id in state.pool.counts:
		count[id] = count.get(id, 0) + state.pool.counts[id]
	for id in state.pool.removed:
		count[id] = count.get(id, 0) + state.pool.removed[id]
	for id in state.shop:
		if id != "":
			count[id] = count.get(id, 0) + 1
	for entry in state.pending_cards:
		for id in entry.cards:
			var base := CardDB.base_id(id)
			count[base] = count.get(base, 0) + (3 if CardDB.is_awakened(id) else 1)
	for item in state.hand + state.lineup_slots:
		if CardDB.has(item.get("card", "")) and not CardDB.is_derived(item.card):
			var base := CardDB.base_id(item.card)
			count[base] = count.get(base, 0) + (3 if CardDB.is_awakened(item.card) else 1)
		var equip := RunState.equip_id(item)
		if equip and not CardDB.is_derived(equip):
			count[equip] = count.get(equip, 0) + 1
	var full := state.config.full_pool()
	for id in count.keys() + full.keys():
		if count.get(id, 0) != full.get(id, 0):
			failures.append(_prefix + "%s：%s 一共 %d 张，应为 %d" % [label, id, count.get(id, 0), full.get(id, 0)])
			return


## 对局记录换到这个进程的临时目录下的 dir 里（原来的目录记下，_restore_records 换回去）
func _use_records(dir: String) -> void:
	records_dir = TestFiles.path(dir)
	_dir_before = RunRecord.dir
	RunRecord.dir = records_dir


func _restore_records() -> void:
	RunRecord.dir = _dir_before


## 清掉一局的存档和记录目录里的文件
func _clean() -> void:
	RunSave.clear()
	if DirAccess.dir_exists_absolute(records_dir):
		for name in DirAccess.get_files_at(records_dir):
			DirAccess.remove_absolute(records_dir.path_join(name))
