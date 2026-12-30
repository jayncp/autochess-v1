class_name VersusLan
## 局域网里找房间、填地址（docs/plans/multiplayer.md 3.3）：广播的内容怎么编怎么解，"地址:端口"怎么解，这台设备有哪些地址。都是纯函数。
## 发广播的是 VersusBeacon，收的、列出来的是 VersusFinder。

## 广播用的 UDP 端口，隔几秒发一次，几秒没再收到算没有了
const PORT := 46000
const EVERY := 1.0
const EXPIRE := 4.0
## 认是不是这个游戏的广播；内容的写法变了（不是多一个字段）才换。版本不一样的房间也要能列出来，所以这个和 VersusWire.PROTOCOL 无关
const MAGIC := "magicqueue-room-1"
const MAX_BYTES := 1200


## 广播的内容 {id: 这个房间这一次开的随机的号（同一个房间从两个地址收到只列一条）, name: 房间名, owner, avatar, people: 几个真人, seats: 几人场,
## password, turn: 第几回合（准备房间是 0）, port, versions}。没有任何人的编号
static func encode(info: Dictionary) -> PackedByteArray:
	return JSON.stringify(info.merged({"magic": MAGIC})).to_utf8_buffer()


## 解开；不是这个游戏的、缺了字段、数不对的是 {}（谁都能往这个端口发东西）
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MAX_BYTES or bytes[0] != ord("{"):
		return {}
	var data = JsonIO.parse(bytes.get_string_from_utf8())
	if not data is Dictionary or not is_same(data.get("magic"), MAGIC):
		return {}
	var info: Dictionary = JsonIO.ints(data)
	for key in ["id", "name", "owner", "avatar"]:
		if not info.get(key) is String:
			return {}
	for key in ["people", "seats", "turn", "port"]:
		if not info.get(key) is int or info[key] < 0:
			return {}
	if info.id == "" or not info.get("password") is bool or not info.get("versions") is Dictionary or info.port < 1 or info.port > 65535:
		return {}
	info.owner = GameSettings.fit_name(info.owner)
	info.name = info.name.left(30)
	return info


## 玩家填的房主的地址：IPv4、名字、IPv6（带端口时用方括号），后面可以有 ":端口"，没写是 port_else。中文输入法的冒号、句号也认。
## 解出来 {address, port}，看不懂是 {}
static func parse(text: String, port_else := VersusWsHost.PORT) -> Dictionary:
	var plain := text.strip_edges().replace("：", ":").replace("。", ".").trim_prefix("ws://").trim_suffix("/")
	var address := plain
	var port := ""
	if plain.begins_with("["):
		var end := plain.find("]")
		if end < 0 or plain.length() > end + 1 and plain[end + 1] != ":":
			return {}
		address = plain.substr(1, end - 1)
		port = plain.substr(end + 2) if plain.length() > end + 1 else str(port_else)
		if not ":" in address:
			return {}
	elif plain.count(":") == 1:
		address = plain.get_slice(":", 0)
		port = plain.get_slice(":", 1)
	else:
		port = str(port_else)
	if not port.is_valid_int() or int(port) < 1 or int(port) > 65535:
		return {}
	if ":" in address:
		return {"address": address, "port": int(port)} if address.is_valid_ip_address() else {}
	# 只有数字和点的要是完整的 IPv4；别的当名字，交给系统去查
	var name := RegEx.create_from_string("^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$")
	if name.search(address) == null or RegEx.create_from_string("^[0-9.]+$").search(address) and not address.is_valid_ip_address():
		return {}
	return {"address": address, "port": int(port)}


## 写成"地址:端口"（IPv6 带方括号），parse 能解回来
static func join(address: String, port: int) -> String:
	return ("[%s]:%d" if ":" in address else "%s:%d") % [address, port]


## 别的设备能用来连这台的地址，IPv4 在前。interfaces 是 IP.get_local_interfaces()。不列：回环、链路本地地址（IPv6 的 fe80，
## IPv4 的 169.254.*：没拿到地址时系统自己配的），还有 198.18.*、198.19.*（代理软件的虚拟网卡用的，别的设备连不过来）
static func addresses(interfaces: Array) -> Array:
	var four := []
	var six := []
	for interface in interfaces:
		for address: String in interface.addresses:
			var low := address.to_lower()
			if address.begins_with("127.") or low in ["::1", "0:0:0:0:0:0:0:1"] or RegEx.create_from_string("^fe[89ab]").search(low) \
					or address.begins_with("169.254.") or address.begins_with("198.18.") or address.begins_with("198.19."):
				continue
			var list := six if ":" in address else four
			if not address in list:
				list.append(address)
	return four + six


## 广播发到哪：整个网的 255.255.255.255，加上每个 IPv4 地址那一段的（按 /24 算，系统不告诉掩码）。只发前一个的话，手机开着热点时
## 它可能从移动网络那边出去，连热点的人收不到
static func targets(list: Array) -> Array:
	var out := ["255.255.255.255"]
	for address: String in list:
		if not ":" in address:
			var there := address.get_basename() + ".255"
			if not there in out:
				out.append(there)
	return out
