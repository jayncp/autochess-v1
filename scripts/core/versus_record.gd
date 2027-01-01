class_name VersusRecord
extends RefCounted
## 多人的对局记录（格式见 docs/design/save-data.md 第 5 节，做法见 docs/design/versus.md 3.6）：只在房主那边，一局一个文件，边打边记。
## 文件的规矩（起名、清理、留着、压缩读写）和冒险的（RunRecord）共用 RecordFiles，目录分开。
##
## 接在 VersusRun 的 on_op、on_point 上（这一局拿着它，它不拿这一局：WeakRef；原来的 on_op 照样先调）。每做成一步记一笔
## {seat, op, args, …}，到点替人选的、拍卖分的带 auto。每个回合记：配对、开始时能重演的状态、每一步、开战时每个座位的阵容、
## 每场的结果、打完之后每个座位的样子、谁出局。
## 不记任何真人的编号：编号在记的时候换成这份记录里的代号 p1、p2……（人机是 ""），所以同一个人离开又回来认得出是他，别处对不上。
##
## 什么时候写 <dir>/current.json：每个回合开始、谁坐哪变了（同 versus.json），另外开战时。已经打完的回合的文字留着（_past），
## 每次只重新编这一回合的。一局结束写成 <时间>-over.json.gz；没打完的（开了新的一局、存档接不上了）是 <时间>-abandon.json.gz。
## 房主重开之后接着同一份记：先记一笔 resume（回到这一回合的开头，之前的几步不算数），见 resume。
##
## 重演（replay）：不看时间，照记录里的先后一步一步做，人机的步子也照记录做，不让它自己再走一遍：
## - 人机的步子由它的算法、间隔和时钟一起定，算法改了旧的记录就对不上，可是规则、数据的版本都没变；
## - 步子的先后（共用的牌库，谁先买有关系）已经在记录里，不用再算一遍时间，房主暂停过、切过后台、重开过都一样。
## 到点替人选的、拍卖分的是种子定的，重演时让它自己发生，和记录里的核对。一场演到第几秒是当时的演出定的（同生命时排名次用），照记录里的。

## 记录格式的版本：文件的结构变了加一
const FORMAT := 1
## 打完了、没打完
const OVER := "over"
const ABANDON := "abandon"
## 重演时不用做的：只跟时间有关，不改这一局的状态
const TIMING_OPS := ["ready", "pause", "unpause", "finish"]
## 座位换人的（VersusRun 的几个函数），别的非自动的操作都走 act
const PEOPLE_OPS := ["take_over", "to_bot", "leave", "rejoin"]

## 记录的目录；测试和截图改成各自的
static var dir := "user://records/versus"

## {header, rounds}
var data := {}
var persist := true
## 写成的正式文件（打完之后；没写文件是 ""）
var path := ""
var _run: WeakRef
## 房主的编号（文件头的 mine：哪几个座位是他的）
var _owner: String
## 编号 → 这份记录里的代号
var _labels := {}
## 已经打完的回合的 JSON 文字
var _past: Array[String] = []


func _init(run: VersusRun, owner: String, write: bool) -> void:
	_run = weakref(run)
	_owner = owner
	persist = write
	data = {"header": {
		"format": FORMAT,
		"game_version": GameVersion.number(),
		"battle_version": BattleSim.VERSION,
		"state_version": RunState.VERSION,
		"fingerprint": GameVersion.versus_fingerprint(),
		"protocol": VersusWire.PROTOCOL,
		"mode": "versus",
		"platform": RecordFiles.platform(),
		"seed": str(run.config.rng_seed),
		"players": run.seats.size(),
		"started": RecordFiles.now(),
		"ended": "",
		"end": "",
		"turn": 0,
		"people": 0,
		"mine": [],
		"seats": [],
	}, "rounds": []}
	var before := run.on_op
	run.on_op = func(seat: int, op: String, args: Array, events: Array, auto: bool) -> void:
		if before.is_valid():
			before.call(seat, op, args, events, auto)
		_on_op(seat, op, args, events, auto)
	run.on_point = func(point: String) -> void: _on_point(point)


## 新的一局（还没 begin）；没打完的上一局先写成文件
static func begin(run: VersusRun, owner := "", write := true) -> VersusRecord:
	if write:
		abandon()
	return VersusRecord.new(run, owner, write)


## 房主重开（从存档读回来、还没 begin 的一局）：current.json 是这一局的（种子、人数、回合对得上）就接着记，先记一笔 resume；
## 不是就把它记成没打完，从这一回合重新记
static func resume(run: VersusRun, owner := "", write := true) -> VersusRecord:
	var record := VersusRecord.new(run, owner, write)
	var saved := read(RecordFiles.current_path(dir)) if write else {}
	if not _continues(saved, run):
		if write:
			abandon()
		record._open_round()
		record._save()
		return record
	record.data = saved
	for round in saved.rounds.slice(0, -1):
		record._past.append(JSON.stringify(round))
	record._learn(run)
	var round: Dictionary = saved.rounds[-1]
	round.merge({"lineups": [], "fights": [], "after": [], "outs": []}, true)
	round.ops.append({"seat": -1, "op": "resume", "args": [], "people": record._people(run.snapshot.people), "fingerprint": GameVersion.versus_fingerprint()})
	return record


## 正在打的那一局写成没打完的文件；没有就什么都不做，读不了的删掉
static func abandon() -> void:
	var current := RecordFiles.current_path(dir)
	if not FileAccess.file_exists(current):
		return
	var saved := RecordFiles.parse_any(RecordFiles.text(current))
	if saved.is_empty():
		push_warning("多人的对局记录读不了，删掉：%s" % current)
		DirAccess.remove_absolute(current)
		return
	saved.header.end = ABANDON
	saved.header.ended = RecordFiles.now()
	RecordFiles.store(dir, saved)


## 存档接不上了（没有、坏了、版本变了），正在打的那一份也就打不完了：写成没打完的。不在房间里的时候调（多人的入口、对局记录的列表）
static func sweep() -> void:
	if FileAccess.file_exists(RecordFiles.current_path(dir)) and VersusSave.check() != "":
		abandon()


## 记录目录里的记录的文件名（新的在前）
static func files() -> Array:
	return RecordFiles.files(dir)


## 读一个记录（.json.gz 或 .json）：只读当前格式的；没有、读不了、不是多人的记录、别的格式的都是 {}
static func read(file: String) -> Dictionary:
	var record := RecordFiles.parse_any(RecordFiles.text(file))
	return record if record and _known(record.header) else {}


## 只读文件头（列表、名次表用），规则同 read
static func read_header(file: String) -> Dictionary:
	var header := RecordFiles.read_header(file)
	return header if _known(header) else {}


## 一个多人的记录是哪个格式；没有、读不了、不是多人的记录是 0
static func format_of(file: String) -> int:
	var header: Dictionary = RecordFiles.read_header(file) if file.ends_with(".gz") else RecordFiles.parse_any(RecordFiles.text(file)).get("header", {})
	return int(header.get("format", 0)) if header.get("mode") == "versus" else 0


static func _known(header: Dictionary) -> bool:
	return header.get("mode") == "versus" and int(header.get("format", 0)) == FORMAT


## 房主自己第几名：出局过又接管了别的座位的取最好的；有座位还活着（没打完）是 0，从头到尾都在观战是 -1
static func my_rank(header: Dictionary) -> int:
	var ranks: Array = header.mine.map(func(i): return header.seats[i].rank)
	return ranks.min() if ranks else -1


## 名次表从上到下的座位号：还没定名次的（没打完、还活着）在前面、按生命从高到低，别的按名次
static func ranking(seats: Array) -> Array:
	var key := func(i: int) -> Array: return [seats[i].rank, 0 if seats[i].rank else -seats[i].life, i]
	var order := range(seats.size())
	order.sort_custom(func(a, b): return key.call(a) < key.call(b))
	return order


## 名次表（VersusResult）要的那几项，写法同 VersusView.view_for
static func view_of(header: Dictionary) -> Dictionary:
	return {"turn": header.turn, "seats": header.seats.map(func(s): return {"name": s.name, "avatar": s.avatar, "bot": s.who == "", "life": s.life,
		"rank": s.rank, "out_turn": s.out_turn, "level": s.level, "talents": s.talents.map(func(id): return {"id": id}), "earned": s.earned,
		"value": s.value, "tally": s.tally, "lineup": RecordFiles.lineup_of(s.lineup)})}


# ---- 重演 ----

## 这一局里出现过的数据指纹（回合开始时的、重开时的），按先后，不重复
static func fingerprints(record: Dictionary) -> Array:
	var found := []
	for round in record.rounds:
		for value in [round.fingerprint] + round.ops.filter(func(e): return e.op == "resume").map(func(e): return e.fingerprint):
			if not value in found:
				found.append(value)
	return found


## 能不能重演：""（能）、battle（战斗规则的版本不一样）、state（对局状态的版本不一样）、empty（一个回合都没有）、mixed（中途换过数据）、
## data（数据和现在的不一样）
static func replayable(record: Dictionary) -> String:
	if int(record.header.battle_version) != BattleSim.VERSION:
		return "battle"
	if int(record.header.state_version) != RunState.VERSION:
		return "state"
	if record.rounds.is_empty():
		return "empty"
	var prints := fingerprints(record)
	if prints.size() > 1:
		return "mixed"
	return "" if prints[0] == GameVersion.versus_fingerprint() else "data"


## 重演：从记录的第一个回合打起，照记录里的先后做每一步。每回合核对开始时的全部状态（每个座位的、牌库、配对、随机数）、
## 自动的那几笔、开战时的阵容、每场的结果、打完之后每个座位的样子、谁出局第几名，最后核对打没打完。
## 返回 {ok, turn: 对不上的回合（0 是还没开始）, seat: 哪个座位（-1 是说不上哪个）, reason, rounds: 核对了几个回合, fights: 几场}
static func replay(record: Dictionary) -> Dictionary:
	var why := replayable(record)
	if why:
		return {"ok": false, "turn": 0, "seat": -1, "reason": "不能重演（%s）" % why, "rounds": 0, "fights": 0}
	return Replay.new(record).go()


# ---- 记 ----

func _on_op(seat: int, op: String, args: Array, events: Array, auto: bool) -> void:
	if data.rounds.is_empty():
		return
	var run: VersusRun = _run.get_ref()
	var made := _entry(run, seat, op, args, events, auto)
	match op:
		"take_over":
			made.args[0] = _label(args[0])
		"to_bot":
			made.name = run.seats[seat].name
	data.rounds[-1].ops.append(made)
	if op in ["take_over", "to_bot"]:
		_save()


func _on_point(point: String) -> void:
	var run: VersusRun = _run.get_ref()
	match point:
		"round":
			_open_round()
			_save()
		"battle":
			data.rounds[-1].merge(_battle(run), true)
			_save()
		"settle":
			data.rounds[-1].merge(_settled(run), true)
			if run.phase == VersusRun.OVER:
				_finish()


## 开一个回合（这一局正在回合开始的事做完的那一刻）
func _open_round() -> void:
	var run: VersusRun = _run.get_ref()
	if persist and data.rounds:
		_past.append(JSON.stringify(data.rounds[-1]))
	data.rounds.append({
		"turn": run.turn,
		"fingerprint": GameVersion.versus_fingerprint(),
		"pairing": run.history[-1].duplicate(true),
		"start": run.snapshot.merged({"people": _people(run.snapshot.people)}, true),
		"ops": [],
		"lineups": [],
		"fights": [],
		"after": [],
		"outs": [],
	})


func _finish() -> void:
	data.header.end = OVER
	data.header.ended = RecordFiles.now()
	_sum_up()
	if persist:
		path = RecordFiles.store(dir, data)


func _save() -> void:
	_sum_up()
	if persist:
		JsonIO.write(RecordFiles.current_path(dir), ('{"header":%s,"rounds":[%s]}' % [JSON.stringify(data.header),
			",".join(_past + [JSON.stringify(data.rounds[-1])])]).to_utf8_buffer())


## 文件头里跟着变的几项：第几回合、几个真人坐过、哪几个座位是房主的、每个座位现在是谁、什么样（列表和名次表只读文件头）
func _sum_up() -> void:
	var run: VersusRun = _run.get_ref()
	var people := _people(run._people())
	data.header.turn = run.turn
	data.header.mine = run.seats.filter(func(s): return _owner != "" and s.who == _owner).map(func(s): return s.index)
	data.header.seats = run.seats.map(func(s): return people[s.index].merged({"life": s.life, "rank": s.rank, "out_turn": s.out_turn,
		"level": s.state.level, "talents": s.state.talents.map(func(t): return t.id),
		"lineup": RecordFiles.units(s.state.lineup() if s.alive else s.lineup)}).merged(VersusView.final_info(s)))


## 谁坐哪（VersusRun 的存档里那一段）：编号换成代号
func _people(people: Array) -> Array:
	return people.map(func(p):
		var shown := {"who": _label(p.who), "name": p.name, "avatar": p.avatar}
		if p.get("was"):
			shown.was = {"who": _label(p.was.who), "name": p.was.name, "avatar": p.was.avatar}
		return shown)


## 编号 → 代号 "p1"、"p2"……，按第一次见到的先后；人机是 ""
func _label(who: String) -> String:
	if who == "":
		return ""
	if not _labels.has(who):
		data.header.people += 1
		_labels[who] = "p%d" % data.header.people
	return _labels[who]


## 接着记时把编号和代号重新对上：同一个座位上、名字一样的就是他（代号对应谁不能写进文件）
func _learn(run: VersusRun) -> void:
	for i in run.seats.size():
		var seat := run.seats[i]
		var shown: Dictionary = data.header.seats[i]
		for pair in [[{"who": seat.who, "name": seat.name}, shown], [seat.was, shown.get("was", {})]]:
			if pair[0].get("who", "") and pair[1].get("who", "") and pair[0].name == pair[1].name:
				_labels[pair[0].who] = pair[1].who


static func _continues(saved: Dictionary, run: VersusRun) -> bool:
	return not saved.is_empty() and not saved.rounds.is_empty() and saved.header.end == "" and saved.header.seed == str(run.config.rng_seed) \
		and saved.header.seats.size() == run.seats.size() and int(saved.rounds[-1].turn) == run.turn


# ---- 记和重演共用的 ----

static func _entry(run: VersusRun, seat: int, op: String, args: Array, events: Array, auto: bool) -> Dictionary:
	var made := {"seat": seat}.merged(RecordFiles.entry(op, args, events))
	if auto:
		made.auto = true
	if op == "auction_award":
		var card: Dictionary = run.auction.cards[args[0]]
		made.merge({"card": card.card, "random": card.random}, true)
	return made


## 开战：每个座位锁定的阵容（出局的是空的）、每场的结果（a 的）、各扣几点生命、战斗阶段的第几秒演完
static func _battle(run: VersusRun) -> Dictionary:
	return {
		"lineups": run.seats.map(func(s): return RecordFiles.units(s.lineup) if s.alive else []),
		"fights": run.fights.map(func(f): return {"a": f.a, "b": f.b, "mirror": f.mirror, "result": f.result, "losses": f.losses.duplicate(), "ends": f.ends}),
	}


## 结算之后：每个座位的生命、金币、连胜连败、名次（没定是 0），这一回合谁出局、第几名
static func _settled(run: VersusRun) -> Dictionary:
	return {
		"after": run.seats.map(func(s): return {"life": s.life, "gold": s.state.gold, "streak": s.streak, "rank": s.rank}),
		"outs": run.seats.filter(func(s): return s.out_turn == run.turn).map(func(s): return {"seat": s.index, "rank": s.rank}),
	}


## 重演的一遍
class Replay:
	var record: Dictionary
	var run: VersusRun
	var result := {"ok": false, "turn": 0, "seat": -1, "reason": "", "rounds": 0, "fights": 0}
	## 自己发生的、还没和记录核对的几笔
	var _autos := []
	## 这一回合结算之后的样子
	var _after := {}


	func _init(record_: Dictionary) -> void:
		record = record_


	func go() -> Dictionary:
		var header: Dictionary = record.header
		var first: Dictionary = record.rounds[0]
		if int(first.turn) == 1:
			var config := RunConfig.for_versus(str(header.seed).to_int(), header.seats.size())
			_take(VersusRun.new(config, _no_seconds, first.start.people))
			run.bots = first.start.get("bots", "")
			run.begin()
		else:
			_take(VersusRun.from_dict(first.start, _no_seconds))
		for k in record.rounds.size():
			var round: Dictionary = record.rounds[k]
			result.turn = int(round.turn)
			if not _round(round, k == record.rounds.size() - 1):
				return result
			result.rounds += 1
		if header.end == OVER and run.phase != VersusRun.OVER:
			_fail("记录里打完了，重演还没结束")
			return result
		result.merge({"ok": true, "turn": 0}, true)
		return result


	static func _no_seconds(_sim: Dictionary) -> float:
		return 0.0


	func _take(new_run: VersusRun) -> void:
		run = new_run
		run.by_hand = true
		_autos = []
		var me: WeakRef = weakref(self)  # 这一局不留住重演的这个对象
		run.on_op = func(seat, op, args, events, auto):
			if auto:
				var replay: Replay = me.get_ref()
				replay._autos.append(VersusRecord._entry(replay.run, seat, op, args, events, true))
		run.on_point = func(point):
			if point == "settle":
				me.get_ref()._after = VersusRecord._settled(me.get_ref().run)


	func _fail(reason: String, seat := -1) -> bool:
		result.reason = reason
		result.seat = seat
		return false


	## 一个回合；最后一个回合可以只记到一半（没打完的）
	func _round(round: Dictionary, last: bool) -> bool:
		if not _same_start(round.start):
			return false
		if RecordFiles.norm(run.history[-1]) != RecordFiles.norm(round.pairing):
			return _fail("配对不一样")
		for entry in round.ops:
			if not _step(entry):
				return false
		if last and round.fights.is_empty():
			return true
		while run.phase != VersusRun.BATTLE:
			_skip()
		if _autos:
			return _fail("多出一笔自动的 %s" % _autos[0].op, _autos[0].seat)
		if not _same_battle(round):
			return false
		if last and round.after.is_empty():
			return true
		run.skip()
		for i in run.seats.size():
			if RecordFiles.norm(_after.after[i]) != RecordFiles.norm(round.after[i]):
				return _fail("打完之后不一样（记录是 %s，重演是 %s）" % [round.after[i], _after.after[i]], i)
		return RecordFiles.norm(_after.outs) == RecordFiles.norm(round.outs) or _fail("出局的不一样")


	func _same_start(start: Dictionary) -> bool:
		var now := run.snapshot
		for i in run.seats.size():
			if RecordFiles.norm(now.seats[i]) != RecordFiles.norm(start.seats[i]):
				return _fail("回合开始时的状态不一样", i)
			if _who(now.people[i]) != _who(start.people[i]):
				return _fail("坐着的人不一样", i)
		for key in start:
			if not key in ["seats", "people"] and RecordFiles.norm(now.get(key)) != RecordFiles.norm(start[key]):
				return _fail("回合开始时的 %s 不一样" % key)
		return true


	## 名字不比：人机的名字跟着语言
	static func _who(person: Dictionary) -> Array:
		return [person.who, person.get("was", {}).get("who", "")]


	func _step(entry: Dictionary) -> bool:
		var seat: int = entry.seat
		var op: String = entry.op
		var args: Array = entry.args
		if op == "resume":
			_take(VersusRun.from_dict(run.snapshot.merged({"people": entry.people}, true), _no_seconds))
			return true
		if op in TIMING_OPS:
			return true
		if entry.get("auto", false):
			while _autos.is_empty():
				if run.phase in [VersusRun.BATTLE, VersusRun.OVER]:
					return _fail("自动的 %s 没有发生" % op, seat)
				_skip()
			var got: Dictionary = _autos.pop_front()
			return RecordFiles.norm(got) == RecordFiles.norm(entry) or _fail("自动的一笔不一样（记录是 %s，重演是 %s）" % [entry, got], seat)
		var out: RunState.Outcome
		if op in PEOPLE_OPS:
			out = run.callv(op, [seat] + args)
		elif VersusRun.OPS.has(op):
			while run.phase != VersusRun.OPS[op][0]:
				if run.phase == VersusRun.BATTLE:
					return _fail("%s 的时候已经开战了" % op, seat)
				_skip()
			if _autos:
				return _fail("多出一笔自动的 %s" % _autos[0].op, _autos[0].seat)
			out = run.act(seat, op, args)
		else:
			return _fail("不认得的操作 %s" % op, seat)
		return out.ok() or _fail("%s 没做成（%s）" % [op, out.reason], seat)


	## 换到下一个阶段；重开之后的第一步是从这一回合的开头接着走
	func _skip() -> void:
		if run.phase == VersusRun.START:
			run.begin()
		else:
			run.skip()


	func _same_battle(round: Dictionary) -> bool:
		var now := VersusRecord._battle(run)
		for i in run.seats.size():
			if RecordFiles.norm(now.lineups[i]) != RecordFiles.norm(round.lineups[i]):
				return _fail("开战时的阵容不一样", i)
		if now.fights.size() != round.fights.size():
			return _fail("开战的场数不一样")
		for k in now.fights.size():
			var fight: Dictionary = round.fights[k]
			run.fights[k].ends = float(fight.ends)
			now.fights[k].ends = fight.ends
			if RecordFiles.norm(now.fights[k]) != RecordFiles.norm(fight):
				return _fail("战斗的结果不一样（记录是 %s，重演是 %s）" % [fight, now.fights[k]], fight.a)
		result.fights += now.fights.size()
		return true
