extends "res://tests/page_harness.gd"
## 多人的页面测试（versus_page_tests.gd）和截图（tests/tools/capture_versus.gd）共用的：从主菜单建一个房间、自己当房主，
## 钟由测试拨（session.manual）；再连几个假的玩家（Guest：和房主同一个 VersusMemoryHub 的客户端，没有页面）；
## 把一局直接摆成样稿的那个样子（mockup）。

const VersusCommon := preload("res://cli/versus_common.gd")


## 一个假的玩家
class Guest:
	var client: VersusClient
	var conn := 0


## 样稿里的八个人：名字、头像、生命、等级、金币、手牌的张数、连胜连败、天赋、场上的牌（真实的站位）
const PEOPLE := [
	["小满", "star_mage", 64, 5, 23, 4, 2, ["t001", "t020"], [["tiger_man", "war_banner"], ["soldier", ""], ["shield_guard", "holy_shield"], ["fairy", "halo"], ["half_elf", ""]]],
	["阿橘", "tiger", 87, 6, 8, 2, 4, ["t001", "t010", "t030", "t040", "t050", "t060"], [["minotaur", "iron_sword"], ["griffin_knight", "war_drum"], ["shield_guard", ""], ["tiger", "wooden_sword"], ["fairy", "halo"], ["dryad", ""]]],
	["北风吹", "fairy", 71, 5, 41, 6, -1, ["t001", "t040"], [["star_mage", "oracle_book"], ["holy_monk", "silver_sword"], ["half_elf", "butterfly_wings"], ["pixie", ""], ["fairy", ""]]],
	["糯米团子", "minotaur", 52, 5, 12, 3, -2, ["t001", "t030"], [["naga", "thorns"], ["sludge", "venom_sac"], ["dryad", ""], ["butterfly", ""], ["porcupine", ""]]],
	["", "", 45, 5, 30, 5, 1, ["t001", "t070"], [["celestial_soldier", "legion_shield"], ["envoy", "angel_wings"], ["holy_lion", ""], ["soldier", "lionheart"], ["soldier", ""]]],
	["夜猫子", "medusa", 38, 6, 3, 1, -3, ["t001", "t060", "t070", "t080", "t090"], [["medusa", "venom_sac"], ["knight_king", "war_horn"], ["tiger_man", ""], ["half_elf", ""], ["soldier", ""], ["pixie", ""]]],
	["豆包", "monkey_king", 17, 4, 52, 7, -4, ["t001", "t020"], [["monkey_king", "thorns"], ["tiger", ""], ["tiger", ""], ["porcupine", ""]]],
	["青柠", "dryad", -4, 4, 0, 0, 0, ["t001"], [["dryad", ""], ["butterfly", ""], ["sludge", ""], ["pixie", ""]]],
]
const SHOP := ["soldier", "half_elf", "tiger", "holy_lion", "lionheart", "spiked_gauntlet"]
const HAND := ["tiger", "holy_water", "porcupine", "wooden_sword"]

## 广播里收到的房间（加入房间的页面）：等着的、有密码的、打到第 4 回合的、房主旧、自己旧、只有数据不一样；versions 只写和这里不同的
const ROOMS := [
	{"id": "a", "name": "阿橘的房间", "owner": "阿橘", "avatar": "tiger", "people": 5, "seats": 8, "password": false, "turn": 0, "port": 46010, "versions": {}},
	{"id": "b", "name": "北风吹的房间", "owner": "北风吹", "avatar": "fairy", "people": 3, "seats": 6, "password": true, "turn": 0, "port": 46010, "versions": {}},
	{"id": "c", "name": "豆包的房间", "owner": "豆包", "avatar": "monkey_king", "people": 8, "seats": 8, "password": false, "turn": 4, "port": 46011, "versions": {}},
	{"id": "d", "name": "夜猫子的房间", "owner": "夜猫子", "avatar": "medusa", "people": 2, "seats": 8, "password": false, "turn": 0, "port": 46010, "versions": {"game": "0.1.0", "protocol": 1}},
	{"id": "e", "name": "青柠的房间", "owner": "青柠", "avatar": "以后的卡", "people": 1, "seats": 8, "password": false, "turn": 0, "port": 46010, "versions": {"game": "99.0.0"}},
	{"id": "f", "name": "糯米团子的房间", "owner": "糯米团子", "avatar": "minotaur", "people": 4, "seats": 8, "password": false, "turn": 0, "port": 46010, "versions": {"data": "0123456789abcdef"}},
]

var manager: Node
var flow: VersusFlow
var session: VersusSession
var guests: Array[Guest] = []


## 自己是谁
func _name_card(name := "小满", avatar := "star_mage") -> void:
	GameSettings.ensure_player()
	GameSettings.set_player(name, avatar)


## 建一个房间（走 SceneManager 的入口，不点按钮），钟由测试拨
func _open_room(players := 8, password := "") -> void:
	_name_card()
	guests = []
	_take(manager.start_versus(VersusSession.create(players, password)))
	await _tick(0.1)


func _take(flow_: VersusFlow) -> void:
	flow = flow_
	session = flow.session
	session.manual = true


## 钟走 seconds 秒，每次 step；每次之后等一帧（页面在 _process 里重画）
func _tick(seconds: float, step := 0.25) -> void:
	var left := seconds
	while left > 0 and is_instance_valid(session) and not session.is_queued_for_deletion():
		var now := session.now + minf(step, left)
		for guest in guests:
			guest.client.advance(now)
		session.advance(minf(step, left))
		left -= step
		await _frames(1)
	await _frames(1)


## 又来一个玩家：PEOPLE 的第 i 个人
func _join(i: int) -> Guest:
	var guest := Guest.new()
	guest.client = VersusClient.new("guest-%d" % i, PEOPLE[i][0], PEOPLE[i][1])
	guest.client.advance(session.now)
	_connect_guest(guest)
	guests.append(guest)
	await _tick(0.1)
	return guest


func _connect_guest(guest: Guest) -> void:
	var link := session.hub.join()
	guest.conn = VersusMemoryHub.conn_of(link)
	guest.client.connect_to(link)


func _drop_guest(guest: Guest) -> void:
	session.hub.cut(guest.conn)


## 样稿那一局的人：阿橘、北风吹、糯米团子、夜猫子、豆包、青柠，第 5 个座位是人机；都准备好、开始
func _open_mockup() -> void:
	await _open_room()
	for i in [1, 2, 3]:
		await _join(i)
	session.client.ask("add_bot", [4])
	for i in [5, 6, 7]:
		await _join(i)
	session.client.ask("ready", [true])
	for guest in guests:
		guest.client.ask("ready", [true])
	await _tick(0.2)
	session.client.ask("start")
	await _tick(0.2)
	_deal()
	await _tick(0.1)


## 把房主那边的一局摆成样稿的样子：第 turn 回合的备战；mirror 是这一回合打的是阿橘的镜像。
## 原来拿着的牌先放回牌库，摆上的再从牌库里拿出来：商店牌上写的"还剩几张"和全桌拿着的对得上
func _deal(turn := 9, mirror := false) -> void:
	var run := session.host.run
	run.turn = turn
	for i in run.seats.size():
		var seat := run.seats[i]
		var info: Array = PEOPLE[i]
		var state := seat.state
		state.turn = turn
		# 前两条是自己选的，后面的是别的天赋给的；给的东西、金币后面都改掉
		state.talents = []
		for k in info[7].size():
			TalentEngine.take(state, info[7][k], mini(k + 1, 2), {} if k < 2 else {"kind": "talent", "id": info[7][0]})
		state.give_back()
		state.level = info[3]
		state.xp = 14
		for k in info[5]:
			state.hand.append(RunState.new_item(HAND[k % HAND.size()]))
		for k in RunState.LINEUP_SIZE:
			state.lineup_slots[k] = {}
			if k < info[8].size():
				state.lineup_slots[k] = RunState.new_item(info[8][k][0])
				if info[8][k][1]:
					state.lineup_slots[k].equip = RunState.new_item(info[8][k][1])
		state.gold = info[4]
		_stock_shop(state, SHOP)
		for item in state.hand + state.lineup_slots:
			for id in [item.get("card", ""), RunState.equip_id(item)]:
				if CardDB.has(id):
					state.pool.take(id)
		state.life = maxi(info[2], 0)
		seat.life = info[2]
		seat.life_since = [turn - 1, 10.0]
		seat.streak = info[6]
		seat.earned = 90 + info[2]
		seat.alive = info[2] > 0
		seat.rank = 0 if seat.alive else 8
		seat.out_turn = 0 if seat.alive else turn - 1
		seat.lineup = state.lineup()
		if not seat.alive:
			state.give_back()
	_deal_results(run, turn)
	run.history[-1] = {"pairs": [[2, 5], [3, 4], [1, 6]], "mirror": [0, 1]} if mirror else {"pairs": [[0, 1], [2, 5], [3, 4]], "mirror": [6, 0]}
	run._start_build()
	var wrong := VersusCommon.count_problem(run)
	if wrong:
		_fail("摆成样稿的那一局，全桌的牌对不上：" + wrong)
	for seat in run.seats:
		seat.bot_at = INF
	session.host._dirty = true


## 每个座位打过的回合：八个人两两轮着打；自己赢、输、平都有，第 6 回合打的是镜像
func _deal_results(run: VersusRun, turn: int) -> void:
	var mine := ["win", "loss", "draw", "win", "win", "loss", "win", "win"]
	for seat in run.seats:
		seat.results = []
		for t in range(1, turn):
			var foe := seat.index ^ ((t - 1) % 7 + 1)
			var first := mini(seat.index, foe)
			var result: String = mine[(t - 1 + first) % mine.size()]
			if seat.index != first:
				result = {"win": "loss", "loss": "win", "draw": "draw"}[result]
			seat.results.append({"turn": t, "foe": foe, "mirror": seat.index == 0 and t == 6, "result": result})


## 几份样子固定的对局记录（样稿的那几个人）：没打完的（第 9 回合）、自己第 3 名、第 1 名、从头到尾在观战、别的格式的（新的在前）。
## 只有文件头是完整的：列表、名次表只看它
func _write_records() -> void:
	var seats := range(8).map(func(i):
		var info: Array = PEOPLE[i]
		return {"who": "p%d" % (i + 1) if i != 4 else "", "name": info[0] if i != 4 else "星尘", "avatar": info[1] if i != 4 else "holy_lion", "life": info[2],
			"rank": 0 if info[2] > 0 else 8, "out_turn": 0 if info[2] > 0 else 8, "lineup": RecordFiles.units(info[8]),
			"level": info[3], "talents": info[7], "earned": 190 + info[2], "value": VersusRun.lineup_value(info[8]), "tally": {"win": 12 - i, "loss": 4 + i, "draw": i % 3}})
	var over := func(ranks: Array) -> Array:
		return range(8).map(func(i): return seats[i].merged({"rank": ranks[i], "life": 34 if ranks[i] == 1 else 1 - ranks[i],
			"out_turn": [0, 21, 19, 17, 16, 14, 12, 9][ranks[i] - 1]}, true))
	var base := {"format": VersusRecord.FORMAT, "mode": "versus", "players": 8, "people": 7, "turn": 22, "end": VersusRecord.OVER, "mine": [0]}
	for more in [{"format": VersusRecord.FORMAT + 1, "ended": "2026-12-25T20:10:00"},
			{"ended": "2026-12-26T21:35:00", "mine": [], "seats": over.call([3, 1, 2, 6, 5, 4, 7, 8])},
			{"ended": "2026-12-27T22:04:00", "seats": over.call([1, 3, 2, 6, 5, 4, 7, 8])},
			{"ended": "2026-12-28T20:48:00", "seats": over.call([3, 1, 2, 6, 5, 4, 7, 8])},
			{"ended": "2026-12-29T19:20:00", "end": VersusRecord.ABANDON, "turn": 9, "seats": seats}]:
		RecordFiles.store(VersusRecord.dir, {"header": base.merged(more, true), "rounds": [{"turn": 1}]})


## 名次表最挤的样子：八个人，名字六个汉字，都带人机的记号，七个带装备的觉醒牌，天赋 count 条，数都是最宽的
func _crowded(count: int) -> VersusResult:
	var ids := TalentDB.all().keys().slice(0, count)
	var lineup := range(RunState.LINEUP_SIZE).map(func(k): return [CardDB.awakened_id(PEOPLE[1][8][k % 6][0]), "holy_shield"])
	var view := {"turn": 28, "phase": VersusRun.OVER, "seats": range(8).map(func(i): return {"name": "魔法队列玩家", "avatar": PEOPLE[i][1] if PEOPLE[i][1] else "holy_lion", "bot": true, "life": -10,
		"rank": i + 1, "out_turn": 28 - i if i else 0, "level": 7, "talents": ids.map(func(id): return {"id": id}), "earned": 1234, "value": VersusRun.lineup_value(lineup),
		"tally": {"win": 14, "loss": 13, "draw": 10}, "lineup": lineup})}
	return VersusResult.create(view, {"seats": range(8).map(func(i): return {"no": i})}, 3, true, "摆出来的")


## 备战页（现在的页面）
func _build() -> VersusBuild:
	return manager.current_scene as VersusBuild
