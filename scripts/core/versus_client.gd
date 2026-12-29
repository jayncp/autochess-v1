class_name VersusClient
extends RefCounted
## 多人的客户端（docs/plans/multiplayer.md 3.2）：手里是房主给的状态（整份的加上之后的变化），页面只读它；操作发给房主。纯逻辑，
## 只认连接的接口（VersusLink）。房主自己的界面用的也是它。
##
## 用法：new(自己是谁)，connect_to(连接)，一直喂 advance(现在的秒数)。断了之后再 connect_to 一个新的连接就是重连。
## 页面读 view()（等于房主的 VersusRun.view_for(自己)）、state（所看的座位的 RunState，备战页面的各种查询都问它）、room、seconds()。
##
## 预演：act 先在 state 的一份拷贝上做一遍。拷贝的牌库、天赋池、随机数、天赋的品质都是占位的（Unknown）：碰了哪一样，这一步要等房主，
## 只发请求；一样都没碰，结果就是准的，马上做到 state 上，把操作和做完的校验值发过去。所以不用列哪些操作能预演，
## 平时能预演的操作触发了带随机的天赋时也自己改成等房主。还有没回的请求在等房主时，后面的也只发请求（不知道会在什么状态上做）。
## 房主说对不上、做不了，就照它给的整份状态重来。

## act 的原因：发出去了，等房主的结果（replied）
const WAIT := "wait"
## 断开了，这个请求作废（不重发，以房主之后发来的状态为准）
const LOST := "lost"
## 隔了这么久才走一次钟：是这台设备自己停过（手机切到后台、卡住了），不是房主没有声音
const GAP := VersusWire.BEAT
## 停过之后这么久之内收到的，当作停着的时候就到了、一直没看的
const CATCH_UP := 0.2

## 状态变了（view、room 都看这个）
signal changed
## 一个请求有结果了：第几个（act、ask 之后的 last_seq）、操作、原因（"" 是做成了）、发生了什么（预演过的是空的：做的时候已经给了）
signal replied(seq: int, op: String, reason: String, events: Array)
## 一条通知（房主那边的表：bid、talent、out……），只管提示和演出
signal noticed(notice: Dictionary)
## 进了房间；进不去、断开了的原因（refused、bye 的 reason，没有说的是 LOST）
signal entered
signal left(reason: String)

## 占位的牌库、天赋池：不知道里面还有什么、会抽到什么，一问就记下 touched。拿出、放回不影响自己看到的，牌库的不算（天赋池的也算：
## 那时盖着的天赋要露出来）。counts 是房主给的每种还剩几张，页面照样能问
class Unknown extends CardPool:
	var touched := false
	var strict := false

	func left(id: String) -> int:
		touched = true
		return super.left(id)

	func has_any(keep := Callable()) -> bool:
		touched = true
		return super.has_any(keep)

	func draw(_keep := Callable(), _weight := Callable()) -> String:
		touched = true
		return ""

	func draw_table(_weights: Array, _available := Callable()) -> int:
		touched = true
		return -1

	func take(_id: String, _n := 1) -> void:
		touched = touched or strict

	func put(_id: String, _n := 1, _to := RETURN) -> void:
		touched = touched or strict


## 发出去还没回的一个请求
class Request:
	var seq: int
	var op: String
	## 预演过的：做完之后的状态；等房主的是空的
	var after := {}
	## 预演过，但是后来状态被房主换掉了
	var stale := false


## 对不上时（开发模式）两边的状态存在这里：<第几个请求>_client.json、_host.json
static var mismatch_dir := "user://versus_mismatch"

var who: String
var name: String
var avatar: String
var password := ""
## 进了房间没有；自己的公开的号
var inside := false
var no := 0
## 进不去、断开了的原因；版本不一样时差在哪（VersusWire.differences）
var reason := ""
var differs: Array = []
var room := {}
## 所看的座位（坐着就是自己的）的状态，还没开始是 null
var state: RunState
var last_seq := 0
## 一个来回多少秒（最近一次量的）
var round_trip := 0.0
## 对不上、被校正了几次
var mismatches := 0
## 停着的时候阶段的时间变过：不知道那条消息是多久以前的，钟会慢。重新连一次、拿整份的状态就对了（VersusSession）
var stale := false

var _link: VersusLink
var _now := 0.0
var _heard := 0.0
var _beat := 0.0
var _hello_at := 0.0
## 上次停过之后醒来的时刻
var _woke := -INF
## 房主确认过的状态
var _base := {}
## 收到阶段的时间的时刻、那时是第几秒
var _clock := [0.0, 0.0]
var _pending: Array[Request] = []
var _config: RunConfig


func _init(my_id: String, my_name: String, my_avatar: String) -> void:
	who = my_id
	name = my_name
	avatar = my_avatar


## 用一个新的连接进房间（第一次、断了之后重连都是它）；原来的连接还开着就先断开
func connect_to(link: VersusLink) -> void:
	_gone(LOST)
	stale = false
	_woke = -INF
	_link = link
	_heard = _now
	link.opened = _on_opened
	link.received = _on_received
	link.closed = _on_closed


## 现在是第 now 秒：发心跳，查房主断了没有
func advance(now: float) -> void:
	if _link and now - _now > GAP:
		_woke = now
		_heard = now
	_now = now
	if _link == null:
		return
	if now - _heard >= VersusWire.LOST:
		_gone(LOST)
	elif now - _beat >= VersusWire.BEAT:
		_beat = now
		_link.send(VersusLink.HOST, {"type": "beat", "at": now})


# ---- 查询 ----

## 能看到的全部（VersusView.view_for 的样子），还没开始是 {}；elapsed 是现在的，state 是先做了的那些之后的
func view() -> Dictionary:
	if _base.is_empty():
		return {}
	var now := _base.duplicate()
	now.elapsed = seconds()
	for request in _pending:
		if request.after and not request.stale:
			now.state = request.after
	return now


## 现在是阶段的第几秒（战斗页的 versus.clock 接它）；阶段什么时候换以房主的消息为准，之前停在最后一秒
func seconds() -> float:
	if _base.is_empty():
		return 0.0
	return _clock[1] if _base.paused else minf(_clock[1] + _now - _clock[0], maxf(_base.total, _clock[1]))


## 有连接（连上了，或者正在连）
func linked() -> bool:
	return _link != null


## 还有没回的请求
func waiting() -> bool:
	return not _pending.is_empty()


# ---- 操作 ----

## 座位的操作（VersusRun.OPS）。能预演的马上做完，返回发生了什么；要等房主的返回 WAIT，结果在 replied 里；自己就知道做不了的返回原因、不发
func act(op: String, args: Array = []) -> RunState.Outcome:
	if not inside:
		return RunState.Outcome.new(LOST)
	if _base.is_empty() or _base.me < 0:
		return RunState.Outcome.new("out")
	if _base.paused:
		return RunState.Outcome.new("paused")
	if op in RunState.PLAYER_OPS and _base.phase == VersusRun.BUILD and _pending.all(func(r): return r.after and not r.stale):
		var trial := _load_state(VersusView.private_state(state))
		var out := _try(trial, op, args)
		if not _touched(trial):
			if not out.ok():
				return out
			out = _try(state, op, args)
			var after := VersusView.private_state(state)
			_request("act", op, args, after)
			return out
	_request("act", op, args)
	return RunState.Outcome.new(WAIT)


## 房间的操作（VersusHost.ROOM_OPS），结果在 replied 里
func ask(op: String, args: Array = []) -> void:
	if inside:
		_request("room", op, args)


## 退出房间（房主是关房间）
func leave() -> void:
	if _link:
		_link.send(VersusLink.HOST, {"type": "leave"})
		_gone("")


func _request(type: String, op: String, args: Array, after := {}) -> void:
	last_seq += 1
	var request := Request.new()
	request.seq = last_seq
	request.op = op
	request.after = after
	_pending.append(request)
	var message := {"type": type, "seq": last_seq, "op": op, "args": args}
	if after:
		message.check = VersusWire.check(after)
	_link.send(VersusLink.HOST, message)


# ---- 预演 ----

static func _try(on: RunState, op: String, args: Array) -> RunState.Outcome:
	return on.callv(op, args.duplicate(true))


## 占位的那几样碰过没有
static func _touched(trial: RunState) -> bool:
	return trial.pool.touched or trial.talent_pool.touched or trial.rng.state != 0 or trial.talent_order.any(func(q): return q != 0)


## 从房主给的状态（private_state）读出 RunState，看不到的放占位的
func _load_state(data: Dictionary) -> RunState:
	if _config == null:
		_config = RunConfig.for_versus(0)
	var order: Array = _config.versus.talent_turns.map(func(_t): return 0)
	var pool := Unknown.new(_base.stock)
	var blank := {"next_event": "", "next_talent": "", "talent_pool": CardPool.new().to_dict(), "talent_order": order, "rng": {"seed": 0, "state": 0}}
	var loaded := RunStateCodec.from_dict(data.merged(blank), _config, -1, pool)
	var talents := Unknown.new()
	talents.strict = true
	loaded.talent_pool = talents
	return loaded


# ---- 收到的 ----

func _on_opened(_conn: int) -> void:
	_heard = _now
	_beat = _now
	_hello_at = _now
	_link.send(VersusLink.HOST, {"type": "hello", "who": who, "name": name, "avatar": avatar, "password": password, "versions": VersusWire.versions()})


func _on_closed(_conn: int) -> void:
	_gone(LOST)


func _on_received(_conn: int, m: Dictionary) -> void:
	_heard = _now
	match m.type:
		"welcome":
			inside = true
			no = m.no
			reason = ""
			differs = []
			round_trip = _now - _hello_at
			entered.emit()
		"refused":
			differs = m.differs
			_gone(m.reason)
		"bye":
			_gone(m.reason)
		"beat":
			if m.echo > 0 and not _catching_up():
				round_trip = maxf(_now - m.echo - m.held, 0.0)
		"room":
			room = m.room
			if room.stage == VersusHost.PREP:
				_forget()
			changed.emit()
		"view", "changes":
			_absorb(m)
			changed.emit()
		"notice":
			noticed.emit(m.notice)
		"reply":
			_on_reply(m)


func _on_reply(m: Dictionary) -> void:
	if _pending.is_empty() or _pending[0].seq != m.seq:
		return
	var request: Request = _pending.pop_front()
	if request.after and m.reason == "" and not m.has("view"):
		_base.state = request.after
	if m.get("wrong", false):
		mismatches += 1
		if GameSettings.dev_mode:
			_save_mismatch(request, m.view.state)
	if not _absorb(m) and request.stale:
		state = _load_state(_base.state)
	replied.emit(request.seq, request.op, m.reason, m.get("events", []))
	changed.emit()


## 合上房主发来的（整份的，或者变化）；所看的座位的状态被换了就照它重来，返回真
func _absorb(m: Dictionary) -> bool:
	var mine := false
	if m.has("view"):
		_base = m.view
		mine = true
	elif m.has("changes"):
		VersusWire.apply(_base, m.changes)
		mine = m.changes.any(func(c): return c[0][0] in ["state", "seat"])
		if state:
			state.pool.counts = _base.stock
	if m.has("view") or m.has("elapsed"):
		stale = stale or _catching_up()
		_clock = [_now, (m.elapsed if m.has("elapsed") else _base.elapsed) + (0.0 if _base.paused else round_trip / 2)]
	if mine:
		for request in _pending:
			request.stale = true
		state = _load_state(_base.state)
	return mine


func _catching_up() -> bool:
	return _now - _woke < CATCH_UP


## 回到准备房间了：上一局的状态丢掉。还没回的请求照样等结果，只是预演的那些不再算数
func _forget() -> void:
	_base = {}
	state = null
	for request in _pending:
		request.after = {}
		request.stale = false


## 断开了：没回的请求都作废；手里的状态留着给页面看，重连之后换成新的
func _gone(why: String) -> void:
	if _link == null:
		return
	_link.received = Callable()
	_link.opened = Callable()
	_link.closed = Callable()
	_link.close(VersusLink.HOST)
	_link = null
	inside = false
	reason = why
	var lost := _pending
	_pending = []
	for request in lost:
		replied.emit(request.seq, request.op, LOST, [])
	left.emit(why)


func _save_mismatch(request: Request, theirs: Dictionary) -> void:
	for side in [["client", request.after], ["host", theirs]]:
		JsonIO.write(mismatch_dir.path_join("%d_%s.json" % [request.seq, side[0]]), JSON.stringify(side[1], "\t", true).to_utf8_buffer())
