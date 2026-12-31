class_name VersusHostLink
extends VersusLink
## 房主那头的连接共用的一半：把内存里的（房主自己的界面，local）和网络上的（VersusWsHost 局域网、VersusRelayHost 中转）并成一个，
## VersusHost 只看到一个 VersusLink。连接的号：内存里的照它自己的，网络上的从 FIRST 起。
## 网络上的由子类写 _send_far、_close_far。

const FIRST := 1000

var _local: VersusLink


func _init(local: VersusLink) -> void:
	_local = local
	local.opened = _local_opened
	local.closed = _local_closed
	local.received = _local_received


## 关房间：最后发的照样送到；之后接着 poll 到 idle()
func stop() -> void:
	pass


func close(conn: int) -> void:
	if conn < FIRST:
		_local.close(conn)
	else:
		_close_far(conn)


func _send(conn: int, bytes: PackedByteArray) -> void:
	if conn < FIRST:
		_local._send(conn, bytes)
	else:
		_send_far(conn, bytes)


func _close_far(_conn: int) -> void:
	pass


func _send_far(_conn: int, _bytes: PackedByteArray) -> void:
	pass


func _local_opened(conn: int) -> void:
	opened.call(conn)


func _local_closed(conn: int) -> void:
	closed.call(conn)


func _local_received(conn: int, message: Dictionary) -> void:
	received.call(conn, message)
