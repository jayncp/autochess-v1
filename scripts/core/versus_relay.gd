class_name VersusRelay
## 线上联机（docs/design/versus.md 3.7）经过的中转服务 game-bridge：协议里的常量、体验码和房间码的写法、加入信息、错误怎么分。都是纯函数。
## 协议以 game-bridge 仓库的协议文档为准（在哪见 docs/design/versus.md 3.7）。到服务的一条连接是 VersusRelaySocket，两头是 VersusRelayHost、VersusRelayClient。
## 服务器写成 {address, port, code}：地址、端口、自己的体验码（GameSettings.relay_server）；加入时另有 room。

const VERSION := 1
const APP := "magicqueue"
const PORT := 46100
const CODE_LENGTH := 12
const ROOM_LENGTH := 6
## 体验码、房间码用的字符
const LETTERS := "23456789ABCDEFGHJKMNPQRSTUVWXYZ"

## 关闭码 → 原因（协议第 6 节）；4000 的原因是握手的答复里的。没有写的（1006、连不上）看连上过没有
const CLOSED := {4001: "handshake_timeout", 4002: "bad_frame", 4003: "too_fast", 4004: "too_slow", 4005: "no_reply", 4010: "kicked",
	4011: "room_closed", 4012: "host_gone", 4013: "replaced", 4014: "code_removed"}
## 自己这边的两种原因：没连上（地址不对、没有网、对面不是中转服务）；连上过，没有说为什么就断了
const UNREACHABLE := "unreachable"
const LOST := "lost"
## 断了之后不用再试的（协议第 6 节）；别的过一秒再试。kicked 不在里面：房主真的踢人时先发 bye，不会走到重连；
## 没有 bye 的是房主那边几秒没听到他（网卡了一下），和局域网一样自己连回去
const FINAL := ["bad_request", "bad_code", "expired", "bad_room", "busy", "room_closed", "replaced", "code_removed"]


## 体验码的标准写法 XXXX-XXXX-XXXX；大小写、横线、空白随便写，不对的是 ""
static func code_of(text: String) -> String:
	var plain := _plain(text)
	if not _fits(plain, CODE_LENGTH):
		return ""
	return "-".join([plain.substr(0, 4), plain.substr(4, 4), plain.substr(8, 4)])


## 房间码的标准写法（大写）；不对的是 ""
static func room_of(text: String) -> String:
	var plain := _plain(text)
	return plain if _fits(plain, ROOM_LENGTH) else ""


## 一段话里的体验码（前后有别的字也行），没有是 ""
static func find_code(text: String) -> String:
	var whole := code_of(text)
	if whole:
		return whole
	for found in RegEx.create_from_string("(?<![0-9A-Za-z])[0-9A-Za-z]{4}[- ]?[0-9A-Za-z]{4}[- ]?[0-9A-Za-z]{4}(?![0-9A-Za-z])").search_all(text):
		if code_of(found.get_string()):
			return code_of(found.get_string())
	return ""


## 一段话里的加入信息（协议第 8 节）：{address, port, room}，没有是 {}
static func find_invite(text: String) -> Dictionary:
	for found in RegEx.create_from_string("gb://(\\[[0-9A-Fa-f:.]+\\]|[A-Za-z0-9.-]+):([0-9]{1,5})/([0-9A-Za-z]{6})").search_all(text):
		var where := VersusLan.parse("%s:%s" % [found.get_string(1), found.get_string(2)])
		var room := room_of(found.get_string(3))
		if where and room:
			return where.merged({"room": room})
	return {}


## 加入信息的那一段：gb://地址:端口/房间码
static func invite(where: Dictionary) -> String:
	return "gb://%s/%s" % [VersusLan.join(where.address, where.port), where.room]


static func _plain(text: String) -> String:
	return RegEx.create_from_string("[\\s\\-－—]").sub(text, "", true).to_upper()


static func _fits(plain: String, length: int) -> bool:
	return plain.length() == length and range(length).all(func(i): return plain[i] in LETTERS)
