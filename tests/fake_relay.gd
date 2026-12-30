extends RefCounted
## 内存里的假中转：照 game-bridge 的协议写的最小的一个，不占端口。测试用 install() 把 VersusRelaySocket 底下的线换成它的，用完 remove()。
## 一帧马上到对面的收件箱，对面 step 时才取。体验码在 codes 里；时间不走：房间码留到 drop_rooms() 为止。

const OK_CODE := "K7M2-QD4X-8WPN"
const SERVER := {"address": "203.0.113.5", "port": 46100, "code": OK_CODE}

## 体验码（没有横线的）→ {expires, max: 同时几条，0 是不限}
var codes := {"K7M2QD4X8WPN": {"expires": 0, "max": 0}}
## 房间码 → {app, most, token, host: End 或 null, members: {号: End}, next}
var rooms := {}
## 连不上
var down := false
## 不管什么握手都答这个错误（查提示用）
var answer_with := ""
## 收到过的握手
var hellos := []
var _count := 0


## 一条连接的客户端那一头
class End extends VersusRelaySocket.Pipe:
	var relay: WeakRef
	var state := "open"
	var inbox := []
	var close_code := -1
	## 握过手之后：哪个房间、第几号（房主是 0）、用的码、token
	var room := ""
	var peer := 0
	var used := ""
	var token := ""
	## 线断了，两边都还不知道（换了网络）
	var dead := false

	func dial(_url: String, _buffer: int) -> void:
		if relay.get_ref().down:
			state = "closed"

	func watch() -> void:
		pass

	func poll() -> void:
		pass

	func is_open() -> bool:
		return state == "open"

	func is_closed() -> bool:
		return state == "closed" and inbox.is_empty()

	func code() -> int:
		return close_code

	func take() -> Variant:
		return inbox.pop_front()

	func put(what: Variant) -> bool:
		if state == "open" and not dead:
			relay.get_ref()._on_frame(self, what)
		return true

	func close() -> void:
		if state == "open" and not dead:
			relay.get_ref()._end(self, 1000)

	func push(what: Variant) -> void:
		if not dead:
			inbox.append(what if what is PackedByteArray else JSON.stringify(what))


func install() -> void:
	codes.K7M2QD4X8WPN.expires = int(Time.get_unix_time_from_system()) + 23 * 86400 - 3600
	var mine: WeakRef = weakref(self)
	VersusRelaySocket.fake_pipe = func() -> VersusRelaySocket.Pipe:
		var end := End.new()
		end.relay = mine
		return end


static func remove() -> void:
	VersusRelaySocket.fake_pipe = Callable()


## 60 秒过了：房主不在的房间没了
func drop_rooms() -> void:
	for name in rooms.keys():
		if rooms[name].host == null:
			rooms.erase(name)


## 服务断开一条连接（code 是 -1 就是突然断了）
func cut(end: End, code := -1) -> void:
	_end(end, code)


func _on_frame(end: End, what: Variant) -> void:
	if end.room == "":
		_hello(end, JSON.parse_string(what))
	elif what is String:
		_control(rooms[end.room], end, JSON.parse_string(what))
	elif end.peer == 0:
		var to: int = what[0] << 8 | what[1]
		if rooms[end.room].members.has(to):
			rooms[end.room].members[to].push(what.slice(2))
	elif rooms[end.room].host:
		rooms[end.room].host.push(VersusRelayHost.frame(end.peer, what))


func _control(room: Dictionary, end: End, m: Dictionary) -> void:
	if end.peer != 0:
		_end(end, 4002)
	elif m.op == "kick" and room.members.has(int(m.peer)):
		_end(room.members[int(m.peer)], 4010)
	elif m.op == "close":
		for member in room.members.values():
			_end(member, 4011)
		var name := end.room
		_end(end, 4011)
		rooms.erase(name)


func _hello(end: End, m: Dictionary) -> void:
	hellos.append(m)
	var error := _refusal(end, m)
	if error:
		end.push({"ok": false, "error": error})
		_end(end, 4000)
		return
	end.used = _plain(m.code)
	var said := {"ok": true, "expires": codes[end.used].expires}
	if m.op == "check":
		end.push(said)
		_end(end, 1000)
		return
	_count += 1
	end.token = "token-%d" % _count
	if m.op == "create":
		end.room = "K7M2Q" + VersusRelay.LETTERS[_count]
		rooms[end.room] = {"app": m.app, "most": int(m.most), "token": end.token, "host": end, "members": {}, "next": 1}
	else:
		end.room = _plain(m.room)
		var room: Dictionary = rooms[end.room]
		if m.op == "resume":
			end.token = room.token
			if room.host:
				_end(room.host, 4013)
			room.host = end
		else:
			end.peer = room.next
			room.next += 1
			room.members[end.peer] = end
	end.push(said.merged({"room": end.room, "peer": end.peer, "token": end.token}))
	if end.peer:
		rooms[end.room].host.push({"ev": "join", "peer": end.peer})


func _refusal(end: End, m: Dictionary) -> String:
	if answer_with:
		return answer_with
	if m.get("v") != 1.0 or not m.get("op") in ["check", "create", "join", "resume"] or m.op == "create" and not m.get("most") is float:
		return "bad_request"
	var code := _plain(m.code)
	if not codes.has(code):
		return "bad_code"
	if codes[code].expires <= Time.get_unix_time_from_system():
		return "expired"
	if m.op == "check":
		return ""
	var room: Dictionary = rooms.get(_plain(m.get("room", "")), {})
	if m.op != "create" and (room.is_empty() or room.app != m.app or m.op == "resume" and room.token != m.token):
		return "bad_room"
	if m.op == "join":
		for member in room.members.values():
			if member.token == m.get("old", ""):
				_end(member, 4013)
	var same: int = codes[code].max
	var using := 0
	for each in rooms.values():
		using += ([each.host] + each.members.values()).filter(func(e): return e and e.used == code and not (m.op == "resume" and e == room.host)).size()
	if same and using >= same:
		return "code_full"
	if m.op == "join":
		if room.host == null:
			return "no_host"
		if room.members.size() >= room.most:
			return "full"
	return ""


## 一条连接没了：告诉房主；是房主的话成员都断开，房间码留着
func _end(end: End, code: int) -> void:
	if end.state == "closed":
		return
	end.state = "closed"
	end.close_code = code
	var room: Dictionary = rooms.get(end.room, {})
	if room.is_empty():
		return
	if end.peer:
		room.members.erase(end.peer)
		if room.host:
			room.host.push({"ev": "leave", "peer": end.peer})
	else:
		room.host = null
		for member in room.members.values():
			_end(member, 4012)


static func _plain(text: String) -> String:
	return text.replace("-", "").to_upper()
