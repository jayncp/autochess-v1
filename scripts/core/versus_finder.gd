class_name VersusFinder
extends RefCounted
## 找局域网里的房间：收房主的广播（VersusBeacon），列出来，几秒没再收到的去掉。"加入房间"的页面开着时每帧 advance。
## 端口被占着（这台设备上还开着另一个游戏也在找）时先收不到，隔一会儿再试。

const RETRY := 2.0
## 最多列这么多个
const MOST := 30

## 现在有的房间，先收到的在前：VersusLan.decode 的内容，加上 address（从哪个地址收到的）、at（上次收到的时刻）、
## differs（版本差在哪，VersusWire.differences；空的能进）
var rooms: Array = []

var _udp := PacketPeerUDP.new()
var _tried := -INF


func advance(now: float) -> void:
	if not _udp.is_bound() and now - _tried >= RETRY:
		_tried = now
		_udp.set_broadcast_enabled(true)  # Android 上要开了才收得到别人的广播
		_udp.bind(VersusLan.PORT)
	while _udp.is_bound() and _udp.get_available_packet_count() > 0:
		var bytes := _udp.get_packet()
		hear(bytes, _udp.get_packet_ip(), now)
	rooms = rooms.filter(func(r): return now - r.at < VersusLan.EXPIRE)


## 收到一个广播。同一个房间从别的地址又收到时，还用第一个地址（那个地址几秒没有声音了才换）
func hear(bytes: PackedByteArray, address: String, now: float) -> void:
	var info := VersusLan.decode(bytes)
	if info.is_empty():
		return
	info.address = address
	info.at = now
	info.differs = VersusWire.differences(info.versions, true)
	var i := rooms.find_custom(func(r): return r.id == info.id)
	if i < 0:
		if rooms.size() < MOST:
			rooms.append(info)
	elif rooms[i].address == address or now - rooms[i].at > 2 * VersusLan.EVERY:
		rooms[i] = info


func stop() -> void:
	_udp.close()
	rooms = []
