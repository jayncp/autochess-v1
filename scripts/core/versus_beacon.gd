class_name VersusBeacon
extends RefCounted
## 房主在局域网里报自己的房间：隔 VersusLan.EVERY 秒用 UDP 广播一次（内容见 VersusLan.encode）。房间关了就不再调它。
## 这台设备的地址也由它看（addresses，准备房间里显示），换了 Wi-Fi 会变，隔 LOOK 秒看一次。

const LOOK := 3.0

## 别的设备能用来连这台的地址
var addresses: Array = []

var _udp := PacketPeerUDP.new()
var _at := -INF
var _looked := -INF


func _init() -> void:
	_udp.set_broadcast_enabled(true)
	addresses = VersusLan.addresses(IP.get_local_interfaces())


## now 是现在的秒数；到时候了就发一次 info（问它要的函数，没到时候不算）
func advance(now: float, info: Callable) -> void:
	if now - _looked >= LOOK:
		_looked = now
		addresses = VersusLan.addresses(IP.get_local_interfaces())
	if now - _at < VersusLan.EVERY:
		return
	_at = now
	var bytes := VersusLan.encode(info.call())
	for target in VersusLan.targets(addresses):
		if _udp.set_dest_address(target, VersusLan.PORT) == OK:
			_udp.put_packet(bytes)  # 这一段网不通时发不出去，不要紧，还有别的几个
