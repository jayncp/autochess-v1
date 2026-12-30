class_name VersusLink
extends RefCounted
## 多人的连接的接口（docs/plans/multiplayer.md 3.3）：发给某个连接一条消息，收到一条消息、连上了、断开了。房主（VersusHost）、
## 客户端（VersusClient）只认它，不知道底下是内存（VersusMemoryHub）、WebSocket（VersusWsHost、VersusWsClient）还是中转。
## 连接用一个整数认；客户端那一头只有一个连接，就是房主，写成 HOST。
## 实现的写 _send、close，收到字节调 _got，连上、断开调 opened、closed。消息可靠、按发的先后到。
##
## 一条消息是一个字典，type 是哪一类（VersusWire 开头的表），用 var_to_bytes（不带对象）编成字节。超过 PACK_OVER 的再用 zstd 压（pack、unpack）：
## 第一个字节是 PACKED，后面 4 个字节是压之前多大，再后面是压过的。没压的字典编出来第一个字节总是 27，所以认得出来。
## 握手的几条（hello、refused）都很小、不压：版本不一样的两边也看得懂，能告诉玩家哪边旧。

const HOST := 0
## 一条消息最多这么多字节（压之前），超了是写错了
const MAX_BYTES := 64 * 1024
## 超过这么多字节才压：再小的压了省不了多少
const PACK_OVER := 1024
const PACKED := 0xff

## 开发时的开关：把收发的每条消息打印出来
static var trace := false

## 发过的最大的一条压之前多少字节（just versus-lan 打印它）
var largest := 0
## 收到一条消息：received.call(连接, 消息)
var received := Callable()
## 连上了：opened.call(连接)
var opened := Callable()
## 对面断开了：closed.call(连接)；自己 close 的不调
var closed := Callable()


## 发一条消息；太大时报错、不发，返回假
func send(conn: int, message: Dictionary) -> bool:
	var bytes := var_to_bytes(message)
	if not fits(bytes):
		push_error("消息太大：%s 有 %d 字节" % [message.type, bytes.size()])
		return false
	largest = maxi(largest, bytes.size())
	if trace:
		print("发 → %d  %s  %d 字节" % [conn, message.type, bytes.size()])
	_send(conn, pack(bytes))
	return true


static func fits(bytes: PackedByteArray) -> bool:
	return bytes.size() <= MAX_BYTES


## 编好的字节 → 真的发出去的
static func pack(bytes: PackedByteArray) -> PackedByteArray:
	if bytes.size() <= PACK_OVER:
		return bytes
	var out := PackedByteArray([PACKED, 0, 0, 0, 0])
	out.encode_u32(1, bytes.size())
	out.append_array(bytes.compress(FileAccess.COMPRESSION_ZSTD))
	return out


## 收到的字节 → 一条消息；不是消息、解不开、解出来会超过 MAX_BYTES 的是 {}（先看写着多大再解，坏的消息撑不爆内存）
static func unpack(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty() or not fits(bytes):
		return {}
	if bytes[0] == PACKED:
		var size := bytes.decode_u32(1) if bytes.size() > 5 else 0
		if size == 0 or size > MAX_BYTES:
			return {}
		bytes = bytes.slice(5).decompress(size, FileAccess.COMPRESSION_ZSTD)
		if bytes.size() != size:
			return {}
	var message = bytes_to_var(bytes)
	return message if message is Dictionary and message.get("type") is String else {}


## 断开一个连接（已经发出去的照样送到）
func close(_conn: int) -> void:
	pass


func _send(_conn: int, _bytes: PackedByteArray) -> void:
	pass


## 收到一条消息的字节：解开交给上层；不是消息的样子就不理
func _got(conn: int, bytes: PackedByteArray) -> void:
	var message := unpack(bytes)
	if message.is_empty():
		return
	if trace:
		print("收 ← %d  %s  %d 字节" % [conn, message.type, bytes.size()])
	if received.is_valid():
		received.call(conn, message)
