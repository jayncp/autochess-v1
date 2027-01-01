class_name VersusHost
extends RefCounted
## 多人的房主（docs/design/versus.md 2.8、2.9、3.2）：房间（谁坐哪、观战位、密码、准备）和一局（VersusRun），把客户端的请求转过去，
## 把变了的发出去。纯逻辑，只认连接的接口（VersusLink）；房主自己的界面也是一个客户端（编号是 owner 的那个人）。
##
## 用法：new(连接, 房主的编号, 一场回放多久)，或者 resume 读存档；之后一直喂 advance(现在的秒数)。收到消息马上做、马上回。
## 谁能做什么在这一层查：座位的操作先按编号找到自己的座位再转给 VersusRun.act；房间的操作见 ROOM_OPS。
##
## 房间的阶段（stage）：PREP 准备房间；RESUME 读了存档的准备房间（座位按存档列着，等原来的人回来）；GAME 对局中（含打完了）；CLOSED 关了。
## 打完了房主可以 to_room：回到 PREP，座位照着打完的样子（见 _seats_after），这一局丢掉，再开始是新的种子。
## 一个人（Person）记着编号和一个公开的号 no：发给别人的东西里只有 no，编号（who）只在这里和存档里。
##
## 只发变化：每个人手里现在是什么记在 Person.sent，每次和新的 view_for 比，不一样的才发（VersusWire.diff），所以客户端合起来一直等于
## view_for。例外是别人的公开信息、牌库还剩几张：最多每秒一次（_hold），换阶段时一起补上。
## 整份的在连上、重连、每回合开始、校验对不上、请求晚了时发。
##
## 原因（reply 的 reason；座位的操作是 VersusRun 的那些）：late 这时候不能做；not_owner 只有房主能做；unknown、invalid 没有这个操作、参数不对；
## taken 座位有人；empty_seat 没坐满；not_ready 有真人没准备（或者掉线了）；full 观战位满了；same 已经是这样；seated 已经坐着活着的座位。
## 进不来（refused 的 reason）：version（differs 说差在哪）、password、full、invalid（参数不对，或者就是房主那台设备）。
## 断开（bye 的 reason）：kicked 被踢、replaced 同一个编号又连上来一个、room_closed 房间关了。

const PREP := "prep"
const RESUME := "resume"
const GAME := "game"
const CLOSED := "closed"
const MAX_WATCHERS := 6
## 同一个人的公开信息、牌库还剩几张，最多隔这么久发一次（秒）
const PUBLIC_GAP := 1.0
## 房间的操作：[哪几个阶段能做, 是不是只有房主能做, 各个参数的样子（VersusRun.args_ok）…]。no 是人的公开的号，座位是第几个
const ROOM_OPS := {
	"sit": [[PREP], false, "int"],
	"stand": [[PREP], false],
	"ready": [[PREP, RESUME], false, "bool"],
	"add_bot": [[PREP], true, "int"],
	"remove_bot": [[PREP], true, "int"],
	"set_players": [[PREP], true, "int"],
	"set_password": [[PREP, RESUME], true, "text"],
	"start": [[PREP, RESUME], true],
	"kick": [[PREP, RESUME, GAME], true, "int"],
	"to_bot": [[RESUME, GAME], true, "int"],
	"give": [[RESUME, GAME], true, "int", "int"],
	"claim": [[RESUME, GAME], false, "int"],
	"answer": [[RESUME, GAME], true, "int", "bool"],
	"watch": [[GAME], false, "int"],
	"pause": [[GAME], true],
	"unpause": [[GAME], true],
	"finish": [[GAME], true],
	"to_room": [[GAME], true],
}


## 连进来过的一个人：坐着的（掉线了也留着）或者在观战位上的
class Person:
	var no: int
	var who: String
	var name: String
	var avatar: String
	## 第几个连接，掉线是 -1
	var conn := -1
	## 准备房间里点了准备
	var ready := false
	## 观战看第几个座位，没选是 -1
	var watching := -1
	## 这个客户端手里现在的 view_for、房间；没有是空的
	var sent := {}
	var room := {}
	## 每个座位的公开信息、牌库还剩几张上次什么时候发的；压着没发的什么时候能发（没有是 INF）
	var public_at := {}
	var stock_at := 0.0
	var due := INF


## 一个连接
class Conn:
	## 上次收到消息、上次发心跳的时刻
	var heard: float
	var beat: float
	## 对面上一次心跳里它自己的时刻、什么时候收到的（回给它，它算来回要多久）
	var echo := 0.0
	var echo_at := 0.0
	## 握过手的是谁
	var person: Person


var stage := PREP
var run: VersusRun
## 这一局的对局记录（VersusRecord）；persist 为假时只在内存里记。打完了还在，回到准备房间才丢掉
var record: VersusRecord
var password := ""
## 这一局的种子；不改是随机的
var seed_value := randi()
## 要不要写存档（VersusSave）、对局记录的文件
var persist := false
## 等房主同意的申请 [{no, seat}]，一个人最多一个
var asks: Array = []

var _link: VersusLink
var _owner: String
var _seconds: Callable
var _rules := RunConfig.load_versus()
## 准备房间的座位：{who, name, avatar}，人机的 who 是 ""，空位是 {}；有了 run 之后看 run.seats
var _seats: Array = []
var _people: Array[Person] = []
var _conns := {}
var _next_no := 1
var _now := 0.0
## 有变化要发；VersusRun 上次的样子（只跟时间有关的变化靠它发现）
var _dirty := false
var _stamp := []
## 这一次要发的 view_for 里所有人都一样的那部分（VersusView.common_of），_flush 发完就清掉
var _common := {}
## 等着发的通知：[座位（-1 是所有人）, 给这个座位的, 给别人的（没有是 {}）]
var _notices: Array = []


## owner 是房主的编号，battle_seconds 是一场的结果 → 回放 1 倍速多少秒（VersusRun）
func _init(link: VersusLink, owner: String, battle_seconds: Callable) -> void:
	_link = link
	_owner = owner
	_seconds = battle_seconds
	_seats.resize(_rules.players[0])
	_seats.fill({})
	link.opened = _on_opened
	link.received = _on_received
	link.closed = _on_closed


## 房主重开：读存档，先进准备房间，存档里的真人都列着、当作掉线；不能接着打时是 null（VersusSave.check）
static func resume(link: VersusLink, owner: String, battle_seconds: Callable) -> VersusHost:
	var saved := VersusSave.load_run(battle_seconds)
	if saved == null:
		return null
	var host := VersusHost.new(link, owner, battle_seconds)
	host.stage = RESUME
	host.persist = true
	host._take_run(saved)
	host.record = VersusRecord.resume(saved, owner)
	for seat in saved.seats:
		if not seat.is_bot() and host._find(seat.who) == null:
			host._add_person(seat.who, seat.name, seat.avatar)
	return host


## 现在是第 now 秒：走这一局的钟，发心跳、查谁断了，把变了的发出去
func advance(now: float) -> void:
	_now = now
	if stage == CLOSED:
		return
	if stage == GAME:
		_heard_run(run.advance(now))
	for conn in _conns.keys():
		var c: Conn = _conns[conn]
		if now - c.heard >= VersusWire.LOST:
			_link.close(conn)
			_lost(conn)
		elif now - c.beat >= VersusWire.BEAT:
			c.beat = now
			_link.send(conn, {"type": "beat", "echo": c.echo, "held": now - c.echo_at})
	_flush()


## 房主的设备停过一会儿（切到后台又回来）：停着的那一段不算在阶段里，但是各端的钟自己走到前面去了，给每个人发一次整份的状态对上
func resync() -> void:
	for person in _people:
		person.sent = {}
	_dirty = true


## 关房间（房主退出）：告诉所有人，断开。存档留着，以后能重开
func close() -> void:
	for conn in _conns.keys():
		_drop(conn, "room_closed")
	stage = CLOSED


# ---- 连接 ----

func _on_opened(conn: int) -> void:
	if stage == CLOSED:
		_link.close(conn)
		return
	var c := Conn.new()
	c.heard = _now
	c.beat = _now
	_conns[conn] = c


func _on_closed(conn: int) -> void:
	_lost(conn)
	_flush()


func _on_received(conn: int, m: Dictionary) -> void:
	if not _conns.has(conn):
		return
	var c: Conn = _conns[conn]
	c.heard = _now
	match m.type:
		"hello":
			if c.person == null:
				_hello(conn, m)
		"beat":
			if m.get("at") is float:
				c.echo = m.at
				c.echo_at = _now
		"leave":
			_leave(conn)
		"act", "room":
			if c.person and m.get("seq") is int and m.get("op") is String and m.get("args") is Array:
				if m.type == "act":
					_act(c.person, m)
				else:
					_link.send(conn, {"type": "reply", "seq": m.seq, "reason": _room_op(c.person, m.op, m.args)})
	_flush()


## 进房间：先核对版本，再是密码（座位还留着的人回来不用再对一次），再给位置
func _hello(conn: int, m: Dictionary) -> void:
	var fields := ["who", "name", "avatar", "password"]
	if not m.get("versions") is Dictionary:
		_refuse(conn, "invalid")
		return
	var differs := VersusWire.differences(m.versions)
	if differs:
		_refuse(conn, "version", differs)
		return
	if fields.any(func(k): return not m.get(k) is String) or m.who == "" or m.name == "":
		_refuse(conn, "invalid")
		return
	if password != "" and m.password != password and _seat_of(m.who) < 0:
		_refuse(conn, "password")
		return
	var old := _find(m.who)
	if old and old.conn >= 0 and m.who == _owner:  # 同一台设备上又开了一个游戏：顶掉房主自己的界面，房间就没人管了
		_refuse(conn, "invalid")
		return
	if old and old.conn >= 0:
		_drop(old.conn, "replaced")
	var seat := _seat_of(m.who)
	var mine := _stood_in(m.who)
	if seat < 0:
		seat = _free_seat()
	if seat < 0 and mine < 0 and watchers().size() >= MAX_WATCHERS:
		_refuse(conn, "full")
		return
	var person := _find(m.who)
	if person == null:
		person = _add_person(m.who, m.name, m.avatar)
	if stage == PREP:
		person.name = m.name
		person.avatar = m.avatar
	person.conn = conn
	person.due = INF
	_conns[conn].person = person
	if stage == PREP and seat >= 0:
		_seats[seat] = {"who": person.who, "name": person.name, "avatar": person.avatar}
	elif run:
		for s in _seats_of(person.who):
			run.rejoin(s)
		if mine >= 0:
			run.take_over(mine, person.who, person.name, person.avatar)
	_link.send(conn, {"type": "welcome", "no": person.no})
	_tidy()


func _refuse(conn: int, reason: String, differs: Array = []) -> void:
	_link.send(conn, {"type": "refused", "reason": reason, "differs": differs})
	_link.close(conn)
	_conns.erase(conn)


## 退出房间：准备房间里把座位空出来，对局中同掉线；房主退出就是关房间
func _leave(conn: int) -> void:
	var person: Person = _conns[conn].person
	if person and person.who == _owner:
		close()
		return
	if person and stage == PREP and _seat_of(person.who) >= 0:
		_seats[_seat_of(person.who)] = {}
	_link.close(conn)
	_lost(conn)


func _drop(conn: int, reason: String) -> void:
	_link.send(conn, {"type": "bye", "reason": reason})
	_link.close(conn)
	_lost(conn)


## 一个连接没了：座位留着、准备取消，对局里记成掉线；没有座位的人不留
func _lost(conn: int) -> void:
	if not _conns.has(conn):
		return
	var person: Person = _conns[conn].person
	_conns.erase(conn)
	if person == null:
		return
	person.conn = -1
	person.ready = false
	person.sent = {}
	person.room = {}
	if run:
		for s in _seats_of(person.who):
			run.leave(s)
	_tidy()


# ---- 房间 ----

## 房间现在的样子（发给每个人的）：{stage, password: 有没有密码, owner: 房主的号,
## seats: [{} 空位 | {name, avatar, bot, online, ready, no: 坐着的人的号（人机是 0）}], watchers: [{no, name, avatar}], asks: [{no, seat}]}。
## 继续上次的房间时（RESUME，这时还没有 view_for）另有 turn（第几回合），每个座位另有 rank（出局的第几名，没出局是 0）
func room() -> Dictionary:
	var owner := _find(_owner)
	var info := {
		"stage": stage,
		"password": password != "",
		"owner": owner.no if owner else 0,
		"seats": _sitting().map(_seat_row),
		"watchers": watchers().map(func(p): return {"no": p.no, "name": p.name, "avatar": p.avatar}),
		"asks": asks.duplicate(true),
	}
	if stage == RESUME:
		info.turn = run.turn
		for i in run.seats.size():
			info.seats[i].rank = run.seats[i].rank
	return info


## 观战位上的人（出局的人坐过的座位还记着他，不占观战位）
func watchers() -> Array:
	return _people.filter(func(p): return p.conn >= 0 and _seat_of(p.who) < 0)


func _seat_row(seat: Dictionary) -> Dictionary:
	if seat.is_empty():
		return {}
	var person := _find(seat.who) if seat.who != "" else null
	return {"name": seat.name, "avatar": seat.avatar, "bot": seat.who == "", "online": person == null or person.conn >= 0,
		"ready": person == null or person.ready, "no": person.no if person else 0}


## 每个座位是谁 {who, name, avatar}，空位是 {}
func _sitting() -> Array:
	return run.seats.map(func(s): return {"who": s.who, "name": s.name, "avatar": s.avatar}) if run else _seats


## 做一个房间的操作，返回原因（"" 是做成了）
func _room_op(person: Person, op: String, args: Array) -> String:
	if not ROOM_OPS.has(op):
		return "unknown"
	var rule: Array = ROOM_OPS[op]
	if not stage in rule[0]:
		return "late"
	if rule[1] and person.who != _owner:
		return "not_owner"
	if not VersusRun.args_ok(rule.slice(2), args):
		return "invalid"
	var why: String = callv("_do_" + op, [person] + args)
	if why == "":
		_dirty = true
		_tidy()
	return why


func _do_sit(person: Person, i: int) -> String:
	if i < 0 or i >= _seats.size():
		return "invalid"
	var from := _seat_of(person.who)
	if from == i:
		return "same"
	if _seats[i] and _seats[i].who != "":
		return "taken"
	if from >= 0:
		_seats[from] = {}
	_seats[i] = {"who": person.who, "name": person.name, "avatar": person.avatar}
	person.ready = false
	return ""


func _do_stand(person: Person) -> String:
	var from := _seat_of(person.who)
	if from < 0:
		return "same"
	if watchers().size() >= MAX_WATCHERS:
		return "full"
	_seats[from] = {}
	person.ready = false
	return ""


func _do_ready(person: Person, on: bool) -> String:
	if _live_seat(person) < 0:
		return "invalid"
	if person.ready == on:
		return "same"
	person.ready = on
	return ""


func _do_add_bot(_person: Person, i: int) -> String:
	if i < 0 or i >= _seats.size():
		return "invalid"
	if _seats[i]:
		return "taken"
	var used := _seats.map(func(s): return s.get("name", ""))
	var bots := VersusRun.bot_people(_rules)
	var free := bots.filter(func(b): return not b.name in used)
	_seats[i] = free[0] if free else bots[0]
	return ""


func _do_remove_bot(_person: Person, i: int) -> String:
	if i < 0 or i >= _seats.size() or not _is_bot(_seats[i]):
		return "invalid"
	_seats[i] = {}
	return ""


## 切几人场：变少时去掉的座位要是空的或者人机
func _do_set_players(_person: Person, count: int) -> String:
	if not count in _rules.players:
		return "invalid"
	if count == _seats.size():
		return "same"
	if _seats.slice(count).any(func(s): return s and not _is_bot(s)):
		return "taken"
	while _seats.size() < count:
		_seats.append({})
	_seats.resize(count)
	return ""


func _do_set_password(_person: Person, text: String) -> String:
	password = text
	return ""


## 开始：坐满、真人都准备了；读了存档的不等没回来的（按掉线算）
func _do_start(_person: Person) -> String:
	if _sitting().any(func(s): return s.is_empty()):
		return "empty_seat"
	for person in _people:
		if _live_seat(person) >= 0 and not person.ready and (stage == PREP or person.conn >= 0):
			return "not_ready"
	if stage == PREP:
		_take_run(VersusRun.new(RunConfig.for_versus(seed_value, _seats.size()), _seconds, _seats))
		run.persist = persist
		run.bots = VersusRun.NEW_BOTS if GameSettings.new_bots_on() else ""
		record = VersusRecord.begin(run, _owner, persist)
	stage = GAME
	for person in _people:
		person.ready = false
	var log := run.begin()
	log.append_array(run.advance(_now))
	_heard_run(log)
	return ""


## 踢人：断开，准备房间里座位也空出来；被踢的人可以再进来
func _do_kick(person: Person, no: int) -> String:
	var found := _people.filter(func(p): return p.no == no and p != person)
	if found.is_empty() or found[0].conn < 0 and stage != PREP:
		return "invalid"
	var target: Person = found[0]
	if stage == PREP and _seat_of(target.who) >= 0:
		_seats[_seat_of(target.who)] = {}
	if target.conn >= 0:
		_drop(target.conn, "kicked")
	return ""


func _do_to_bot(_person: Person, i: int) -> String:
	return run.to_bot(i).reason


## 房主把座位交给观战的人（第 no 号）
func _do_give(_person: Person, no: int, i: int) -> String:
	var found := _people.filter(func(p): return p.no == no and p.conn >= 0)
	return _take_seat(found[0], i) if found else "invalid"


## 观战的人申请接管一个人机的、掉线的座位，等房主同意；房主自己的马上就给
func _do_claim(person: Person, i: int) -> String:
	if _live_seat(person) >= 0:
		return "seated"
	if not _claimable(i):
		return "taken"
	if person.who == _owner:
		return _take_seat(person, i)
	asks = asks.filter(func(a): return a.no != person.no)
	asks.append({"no": person.no, "seat": i})
	_notify(_find(_owner), {"what": "claim", "no": person.no, "name": person.name, "seat": i})
	return ""


func _do_answer(_person: Person, no: int, yes: bool) -> String:
	var found := asks.filter(func(a): return a.no == no)
	if found.is_empty():
		return "invalid"
	var asker: Person = _people.filter(func(p): return p.no == no)[0]
	if yes:
		return _take_seat(asker, found[0].seat)
	asks.erase(found[0])
	_notify(asker, {"what": "claim_refused", "seat": found[0].seat})
	return ""


func _do_watch(person: Person, i: int) -> String:
	if _live_seat(person) >= 0:
		return "seated"
	if i < 0 or i >= run.seats.size() or not run.seats[i].alive:
		return "invalid"
	person.watching = i
	return ""


func _do_pause(_person: Person) -> String:
	return run.pause().reason


func _do_unpause(_person: Person) -> String:
	return run.unpause().reason


func _do_finish(_person: Person) -> String:
	var out := run.finish()
	_heard_run(out.events)
	return out.reason


## 打完了回到准备房间：座位留着，这一局的东西全部丢掉（存档也清掉），真人重新准备，新的种子
func _do_to_room(_person: Person) -> String:
	if run.phase != VersusRun.OVER:
		return "late"
	_seats = _seats_after()
	run = null
	record = null
	stage = PREP
	seed_value = randi()
	asks = []
	_notices = []
	_stamp = []
	if persist:
		VersusSave.clear()
	for person in _people:
		person.ready = false
		person.watching = -1
		person.sent = {}
		person.public_at = {}
		person.stock_at = 0.0
		person.due = INF
	return ""


## 打完之后每个座位给谁：真人坐自己的座位，出局之后又接管过别的座位的人回最早出局的那个（他原来的），接管的那个变回人机；
## 不在的真人（掉线、退出了）座位空出来；人机留着
func _seats_after() -> Array:
	var home := {}
	for seat in run.seats:
		var best = home.get(seat.who)
		# 还活着的（out_turn 是 0）是最后坐的
		if not seat.is_bot() and (best == null or best.out_turn == 0 or 0 < seat.out_turn and seat.out_turn < best.out_turn):
			home[seat.who] = seat
	var names := run.seats.map(func(s): return s.name)
	var spare := VersusRun.bot_people(_rules).filter(func(b): return not b.name in names)
	return run.seats.map(func(seat) -> Dictionary:
		var who := {"who": seat.who, "name": seat.name, "avatar": seat.avatar}
		if seat.is_bot():
			return who
		if home[seat.who] != seat:
			return spare.pop_front()
		return who if _find(seat.who).conn >= 0 else {})


func _take_seat(person: Person, i: int) -> String:
	if _live_seat(person) >= 0:
		return "seated"
	person.ready = false
	return run.take_over(i, person.who, person.name, person.avatar).reason


func _claimable(i: int) -> bool:
	return i >= 0 and i < run.seats.size() and run.seats[i].alive and not run.seats[i].manned()


static func _is_bot(seat: Dictionary) -> bool:
	return seat.get("who") == ""


## 新来的人自动坐哪：第一个空位，没有就顶掉第一个人机，都没有是 -1；只在准备房间
func _free_seat() -> int:
	if stage != PREP:
		return -1
	var empty := _seats.find({})
	return empty if empty >= 0 else _seats.find_custom(_is_bot)


## 编号是 who 的人的座位：活着的先算，没有是 -1
func _seat_of(who: String) -> int:
	var mine := _seats_of(who)
	if run:
		for i in mine:
			if run.seats[i].alive:
				return i
	return mine[0] if mine else -1


## 人机正在替他打的座位（房主把他掉线的座位换成了人机，还活着），他回来就还给他，不用谁同意；没有、或者他有别的活着的座位是 -1
func _stood_in(who: String) -> int:
	if run == null or run.phase == VersusRun.OVER or run.seats.any(func(s): return s.alive and s.who == who):
		return -1
	return run.seats.find_custom(func(s): return s.alive and s.is_bot() and s.was.get("who", "") == who)


## 他的全部座位（出局之后接管了别的座位的人有两个）
func _seats_of(who: String) -> Array:
	var seats := _sitting()
	return range(seats.size()).filter(func(i): return seats[i].get("who", "") == who)


## 他坐着的、还能打的座位，没有（观战、出局了）是 -1
func _live_seat(person: Person) -> int:
	var i := _seat_of(person.who)
	return -1 if run and i >= 0 and not run.seats[i].alive else i


func _find(who: String) -> Person:
	for person in _people:
		if person.who == who:
			return person
	return null


func _add_person(who: String, name: String, avatar: String) -> Person:
	var person := Person.new()
	person.no = _next_no
	_next_no += 1
	person.who = who
	person.name = name
	person.avatar = avatar
	_people.append(person)
	return person


## 人和座位变了之后：掉线又没有座位的人去掉；做不成了的申请去掉
func _tidy() -> void:
	_people = _people.filter(func(p): return p.conn >= 0 or _seat_of(p.who) >= 0)
	asks = asks.filter(func(a): return _claimable(a.seat) and _people.any(func(p): return p.no == a.no and p.conn >= 0 and _live_seat(p) < 0))
	_dirty = true


# ---- 对局 ----

func _take_run(new_run: VersusRun) -> void:
	run = new_run
	run.on_op = _on_op


## 座位的操作：转给 VersusRun，回结果。带校验值的是客户端已经先做了的：一样就只回一个确认，对不上、做不了就给整份状态
func _act(person: Person, m: Dictionary) -> void:
	var reply := {"type": "reply", "seq": m.seq, "reason": "late"}
	if stage == GAME:
		var seat := _seat_of(person.who)
		var out := run.act(seat, m.op, m.args)
		var guessed: bool = m.get("check") is int
		var full := out.reason == "late" or guessed and not out.ok()
		reply.reason = out.reason
		if not guessed:
			reply.events = VersusView.private_events(out.events)
		elif out.ok():
			var state := VersusView.private_state(run.seats[seat].state)
			if VersusWire.check(state) == m.check:
				person.sent.state = state
			else:
				full = true
				reply.wrong = true
		reply.merge(_news(person, full))
	_link.send(person.conn, reply)


## 一个人手里的要变成现在的 view_for，差什么：整份的 {view}，或者 {changes, elapsed（时间的走法变了才有）}，没变是 {}
func _news(person: Person, full := false) -> Dictionary:
	if _common.is_empty():
		_common = VersusView.common_of(run)
	var view := VersusView.view_for(run, person.who, person.watching, _common)
	var old := person.sent
	person.sent = view
	if full or old.is_empty() or old.turn != view.turn:
		_all_public(person)
		return {"view": view}
	if old.phase != view.phase:
		_all_public(person)
	else:
		_hold(person, old, view)
	var moved: bool = old.phase != view.phase or old.total != view.total or old.paused != view.paused
	old.elapsed = view.elapsed
	var changes := VersusWire.diff(old, view)
	if changes.is_empty():
		return {}
	return {"changes": changes, "elapsed": view.elapsed} if moved else {"changes": changes}


## 别人的公开信息、牌库还剩几张：离上次发不到一秒的先压着（view 里改回他手里的那份），记下什么时候能发。
## 刚冻结的那一下公开信息不压：不然先说冻结了、对手的阵容过一会儿又变一次
func _hold(person: Person, old: Dictionary, view: Dictionary) -> void:
	person.due = INF
	var at_once: bool = view.frozen and not old.frozen
	for i in view.seats.size():
		if i == view.seat:
			continue
		var before := {}
		for key in VersusView.PUBLIC:
			if old.seats[i][key] != view.seats[i][key]:
				before[key] = old.seats[i][key]
		if before.is_empty():
			continue
		if not at_once and _now < person.public_at[i] + PUBLIC_GAP:
			view.seats[i] = view.seats[i].merged(before, true)  # 这一项几个人共用，换成自己的一份
			person.due = minf(person.due, person.public_at[i] + PUBLIC_GAP)
		else:
			person.public_at[i] = _now
	if old.stock != view.stock:
		if _now < person.stock_at + PUBLIC_GAP:
			view.stock = old.stock
			person.due = minf(person.due, person.stock_at + PUBLIC_GAP)
		else:
			person.stock_at = _now


func _all_public(person: Person) -> void:
	person.due = INF
	person.stock_at = _now
	for i in run.seats.size():
		person.public_at[i] = _now


## 把变了的发给每个人：先是房间，再是状态，最后是通知
func _flush() -> void:
	if stage == CLOSED:
		return
	if stage == GAME:
		var stamp := [run.turn, run.phase, run.frozen.is_empty(), run.paused, run.deadline,
			run.fights.filter(func(f): return run.time - run.phase_start >= f.ends).size()]
		if stamp != _stamp:
			_stamp = stamp
			_dirty = true
	var now_room := room() if _dirty else {}
	for person in _people:
		if person.conn < 0:
			continue
		if _dirty and now_room != person.room:
			person.room = now_room
			_link.send(person.conn, {"type": "room", "room": now_room})
		if stage == GAME and (_dirty or person.due <= _now):
			var news := _news(person)
			if news:
				_link.send(person.conn, {"type": "view" if news.has("view") else "changes"}.merged(news))
	_dirty = false
	_common = {}
	var notices := _notices
	_notices = []
	for notice in notices:
		for person in _people:
			var what: Dictionary = notice[1] if notice[0] < 0 or person.sent.get("seat", -1) == notice[0] else notice[2]
			if what:
				_notify(person, what)


# ---- 通知（只管提示和演出，漏了不影响状态）----

func _notify(person: Person, what: Dictionary) -> void:
	if person and person.conn >= 0:
		_link.send(person.conn, {"type": "notice", "notice": what})


func _on_op(seat: int, op: String, args: Array, events: Array, is_auto: bool) -> void:
	_dirty = true
	var notice := {"what": op, "seat": seat}
	match op:
		"bid":
			notice.merge({"index": args[0], "price": args[1], "beaten": events[0].beaten})
		"choose_talent":
			# 最后几秒里选的别人看不到；到点替人选的是锁定阵容时，马上就放出来了
			if run.frozen and not is_auto:
				return
			notice.what = "talent"
			notice.talent = events[0].talent
		"take_over", "to_bot":
			notice.name = run.seats[seat].name
		"leave", "rejoin", "pause", "unpause", "finish":
			pass
		_:
			return
	_notices.append([-1, notice, {}])


## VersusRun 自己走出来的事：座位上发生了什么（events）只给看着这个座位的人
func _heard_run(log: Array) -> void:
	for e in log:
		_dirty = true
		match e.type:
			"round_start", "auto", "award", "settle":
				var mine: Dictionary = e.duplicate()
				mine.erase("type")
				mine.what = e.type
				mine.events = VersusView.private_events(e.events)
				var others := {}
				if e.type in ["award", "settle"]:
					others = mine.duplicate()
					others.erase("events")
				_notices.append([e.seat, mine, others])
			"out":
				_notices.append([-1, {"what": "out", "seat": e.seat, "rank": e.rank}, {}])
				_tidy()
			"over":
				_notices.append([-1, {"what": "over"}, {}])
