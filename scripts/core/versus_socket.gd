class_name VersusSocket
extends RefCounted
## 一条 WebSocket（docs/plans/multiplayer.md 3.3），房主那头（VersusWsHost）每个客户端一条、客户端那头（VersusWsClient）一条，两边共用收发和关闭的规矩：
## - 两个方向的缓冲区默认各 65535 字节，比最大的一条消息（VersusLink.MAX_BYTES）还小一点，所以开大；
## - 对面一收到关闭，还没读的消息就取不出来了：自己关的时候，最后发的一条（退出、被踢、房间关了）发完等 LINGER 再真的关；
## - 发不出去（对面不收，缓冲区满了）就当断了：消息不能漏，漏一条后面的变化就合不上。

## 两个方向的缓冲区多大：放得下最大的一条，再留几条的余量
const BUFFER := VersusLink.MAX_BYTES * 4
## 自己关的时候等多久才真的关、再等多久对面还没答应就不等了（毫秒，真实时间）
const LINGER := 500
const GIVE_UP := 1500
## 连进来的人多久没握完手就不要了
const HANDSHAKE := 5000

var peer := WebSocketPeer.new()
## 握完手了
var open := false
## 自己关的（或者已经告诉上层断开了）：不再收发
var closing := false
## 真的关了
var done := false
var _broken := false
## 从什么时候起等：建的时候；关的时候
var _since := Time.get_ticks_msec()


func _init() -> void:
	peer.inbound_buffer_size = BUFFER
	peer.outbound_buffer_size = BUFFER


func send(bytes: PackedByteArray) -> void:
	if open and not closing and peer.send(bytes) != OK:
		_broken = true


func close() -> void:
	if not closing:
		closing = true
		_since = Time.get_ticks_msec()


## 收发一次，发生的事告诉 link（它的第 conn 个连接）
func step(link: VersusLink, conn: int) -> void:
	peer.poll()
	var state := peer.get_ready_state()
	var waited := Time.get_ticks_msec() - _since
	if closing:
		if state == WebSocketPeer.STATE_OPEN and waited >= LINGER:
			peer.close()
		done = state == WebSocketPeer.STATE_CLOSED or waited >= GIVE_UP or not open
		return
	if state == WebSocketPeer.STATE_OPEN and not open:
		open = true
		peer.set_no_delay(true)
		if link.opened.is_valid():
			link.opened.call(conn)
	while not closing and peer.get_available_packet_count() > 0:
		link._got(conn, peer.get_packet())
	if not closing and (state == WebSocketPeer.STATE_CLOSED or _broken or not open and link is VersusWsHost and waited >= HANDSHAKE):
		closing = true
		done = true
		if link.closed.is_valid():
			link.closed.call(conn)
